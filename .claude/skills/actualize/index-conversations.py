# /// script
# requires-python = ">=3.11"
# dependencies = ["google-genai>=1.0.0", "sqlite-vec>=0.1.6", "numpy>=1.24.0"]
# ///
"""Index Claude Code conversations into Vector Memory (SQLite-vec).

Reads JSONL conversation files from ~/.claude/projects/ and stores
per-conversation summaries as searchable memories in the same SQLite-vec
database used by vector-memory-mcp.

Usage:
    uv run .claude/skills/actualize/index-conversations.py sync [--dry-run] [--force] [--batch-size N]
    uv run .claude/skills/actualize/index-conversations.py stats
"""

from __future__ import annotations

import argparse
import hashlib
import json
import logging
import os
import sqlite3
import sys
import time
from dataclasses import dataclass, field
from datetime import datetime, date, timezone
from pathlib import Path

import numpy as np
import sqlite_vec
from google import genai

# ---------------------------------------------------------------------------
# Config
# ---------------------------------------------------------------------------

CLAUDE_PROJECTS_DIR = Path.home() / ".claude" / "projects"
GEMINI_EMBEDDING_MODEL = os.getenv("GEMINI_EMBEDDING_MODEL", "gemini-embedding-001")
GEMINI_EMBEDDING_DIM = 3072
DAILY_API_LIMIT = 1400  # leave 100 buffer for regular vm_store
DEFAULT_BATCH = 100
MAX_DOC_CHARS = 2000

SKIP_TYPES = frozenset({
    "file-history-snapshot",
    "progress",
    "system",
})

logging.basicConfig(
    format="%(asctime)s %(levelname)-7s %(message)s",
    datefmt="%H:%M:%S",
    level=logging.INFO,
)
log = logging.getLogger("index-conversations")

# ---------------------------------------------------------------------------
# Data classes
# ---------------------------------------------------------------------------


@dataclass
class ParsedConversation:
    session_id: str
    project_cwd: str
    git_branch: str
    timestamp_start: str
    timestamp_end: str
    summary: str
    user_queries: list[str] = field(default_factory=list)
    assistant_texts: list[str] = field(default_factory=list)
    tools_used: set[str] = field(default_factory=set)
    exchange_count: int = 0


# ---------------------------------------------------------------------------
# Conversation parser
# ---------------------------------------------------------------------------


def parse_conversation(filepath: Path) -> ParsedConversation | None:
    """Stream-parse a JSONL conversation file.

    Returns None if the conversation is empty / trivial (< 2 exchanges).
    """
    session_id = filepath.stem
    project_cwd = ""
    git_branch = ""
    ts_start = ""
    ts_end = ""
    summary = ""
    user_queries: list[str] = []
    assistant_texts: list[str] = []
    tools: set[str] = set()
    exchange_count = 0

    with open(filepath, "r", encoding="utf-8") as f:
        for raw_line in f:
            raw_line = raw_line.strip()
            if not raw_line:
                continue
            try:
                obj = json.loads(raw_line)
            except json.JSONDecodeError:
                continue

            msg_type = obj.get("type", "")

            if msg_type in SKIP_TYPES:
                continue

            # --- summary record (usually last line) ---
            if msg_type == "summary":
                summary = obj.get("summary", "")
                continue

            # --- user message ---
            if msg_type == "user":
                # capture metadata from first user message
                if not project_cwd:
                    project_cwd = obj.get("cwd", "")
                    git_branch = obj.get("gitBranch", "")
                if not ts_start:
                    ts_start = obj.get("timestamp", "")
                ts_end = obj.get("timestamp", "") or ts_end

                msg = obj.get("message", {})
                content = msg.get("content", "")
                text = _extract_user_text(content)
                if text:
                    user_queries.append(text)
                    exchange_count += 1
                continue

            # --- assistant message ---
            if msg_type == "assistant":
                ts_end = obj.get("timestamp", "") or ts_end
                msg = obj.get("message", {})
                content = msg.get("content", [])
                if isinstance(content, list):
                    for block in content:
                        if not isinstance(block, dict):
                            continue
                        if block.get("type") == "text":
                            t = block.get("text", "").strip()
                            if t:
                                assistant_texts.append(t)
                        elif block.get("type") == "tool_use":
                            name = block.get("name", "")
                            if name:
                                tools.add(name)
                continue

    if exchange_count < 2:
        return None

    return ParsedConversation(
        session_id=session_id,
        project_cwd=project_cwd,
        git_branch=git_branch,
        timestamp_start=ts_start,
        timestamp_end=ts_end,
        summary=summary,
        user_queries=user_queries,
        assistant_texts=assistant_texts,
        tools_used=tools,
        exchange_count=exchange_count,
    )


def _extract_user_text(content) -> str:
    """Extract plain text from user message content."""
    if isinstance(content, str):
        # strip command tags
        text = content
        if "<command-name>" in text:
            return ""
        return text.strip()
    if isinstance(content, list):
        parts = []
        for block in content:
            if isinstance(block, dict):
                if block.get("type") == "text":
                    parts.append(block.get("text", ""))
                # skip tool_result blocks
            elif isinstance(block, str):
                parts.append(block)
        return " ".join(parts).strip()
    return ""


# ---------------------------------------------------------------------------
# Document builder
# ---------------------------------------------------------------------------


def build_document(conv: ParsedConversation) -> str:
    """Build a compact text document for embedding (~MAX_DOC_CHARS)."""
    parts: list[str] = []

    # Title / summary
    if conv.summary:
        parts.append(conv.summary)
    elif conv.user_queries:
        parts.append(conv.user_queries[0][:500])

    parts.append("")

    # Top user queries
    queries_text = _join_truncated(conv.user_queries[:5], max_each=500, sep=" | ")
    if queries_text:
        parts.append(f"Queries: {queries_text}")

    # Top assistant responses (shorter)
    responses_text = _join_truncated(conv.assistant_texts[:3], max_each=300, sep=" | ")
    if responses_text:
        parts.append(f"Responses: {responses_text}")

    # Tools
    if conv.tools_used:
        parts.append(f"Tools: {', '.join(sorted(conv.tools_used))}")

    # Footer
    project = Path(conv.project_cwd).name if conv.project_cwd else "unknown"
    dt = conv.timestamp_start[:10] if conv.timestamp_start else "?"
    branch = conv.git_branch or "?"
    parts.append(
        f"Project: {project} | Branch: {branch} | Date: {dt} | Exchanges: {conv.exchange_count}"
    )

    doc = "\n".join(parts)
    if len(doc) > MAX_DOC_CHARS:
        doc = doc[:MAX_DOC_CHARS]
    return doc


def build_memory_content(conv: ParsedConversation, doc: str) -> str:
    """Build structured content for VM store (includes metadata header)."""
    project = Path(conv.project_cwd).name if conv.project_cwd else "unknown"
    tools_str = ", ".join(sorted(conv.tools_used)) if conv.tools_used else "(none)"
    ts_start = conv.timestamp_start[:10] if conv.timestamp_start else "?"
    ts_end = conv.timestamp_end[:10] if conv.timestamp_end else "?"

    return (
        f"Conversation Episode [{conv.session_id[:8]}]\n"
        f"Project: {project} | Branch: {conv.git_branch or '?'}\n"
        f"Period: {ts_start} — {ts_end}\n"
        f"Exchanges: {conv.exchange_count}\n\n"
        f"{doc}\n\n"
        f"Tools: {tools_str}"
    )


def _join_truncated(items: list[str], max_each: int, sep: str) -> str:
    truncated = []
    for item in items:
        clean = item.replace("\n", " ").strip()
        if not clean:
            continue
        if len(clean) > max_each:
            clean = clean[:max_each] + "..."
        truncated.append(clean)
    return sep.join(truncated)


# ---------------------------------------------------------------------------
# Sync state
# ---------------------------------------------------------------------------


@dataclass
class SyncState:
    version: int = 2
    last_sync: str = ""
    daily_api_calls: dict[str, int] = field(default_factory=dict)
    indexed: dict[str, dict] = field(default_factory=dict)

    @classmethod
    def load(cls, path: Path) -> SyncState:
        if path.exists():
            with open(path, "r") as f:
                data = json.load(f)
            state = cls()
            state.version = data.get("version", 1)
            state.last_sync = data.get("last_sync", "")
            state.daily_api_calls = data.get("daily_api_calls", {})
            state.indexed = data.get("indexed", {})
            return state
        return cls()

    def save(self, path: Path) -> None:
        path.parent.mkdir(parents=True, exist_ok=True)
        data = {
            "version": self.version,
            "last_sync": self.last_sync,
            "daily_api_calls": self.daily_api_calls,
            "indexed": self.indexed,
        }
        with open(path, "w") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)

    def get_today_calls(self) -> int:
        today = date.today().isoformat()
        return self.daily_api_calls.get(today, 0)

    def increment_calls(self, n: int = 1) -> None:
        today = date.today().isoformat()
        self.daily_api_calls[today] = self.daily_api_calls.get(today, 0) + n

    def can_call_api(self) -> bool:
        return self.get_today_calls() < DAILY_API_LIMIT


# ---------------------------------------------------------------------------
# Embedding helper
# ---------------------------------------------------------------------------


def generate_embedding(client: genai.Client, text: str) -> list[float]:
    """Generate a single 3072-dim embedding via Gemini API, L2-normalized."""
    result = client.models.embed_content(
        model=GEMINI_EMBEDDING_MODEL,
        contents=[text],
        config={"output_dimensionality": GEMINI_EMBEDDING_DIM},
    )
    vec = np.array(result.embeddings[0].values, dtype=np.float32)
    norm = np.linalg.norm(vec)
    if norm > 0:
        vec = vec / norm
    return vec.tolist()


def generate_content_hash(content: str) -> str:
    """Generate content hash (same as VM MCP server)."""
    return hashlib.sha256(content.encode()).hexdigest()[:16]


# ---------------------------------------------------------------------------
# Indexer
# ---------------------------------------------------------------------------


class ConversationIndexer:
    def __init__(self, project_path: Path):
        self.project_path = project_path
        self.db_path = project_path / "memory" / "vector_memory.db"
        self.sync_state_path = project_path / ".vector_memory" / "conversation_sync.json"
        self.state = SyncState.load(self.sync_state_path)
        self._genai_client = None

    @property
    def genai_client(self) -> genai.Client:
        if self._genai_client is None:
            api_key = os.environ.get("GEMINI_API_KEY")
            if not api_key:
                log.error("GEMINI_API_KEY not set in environment")
                sys.exit(1)
            self._genai_client = genai.Client(api_key=api_key)
        return self._genai_client

    def _get_connection(self) -> sqlite3.Connection:
        conn = sqlite3.connect(str(self.db_path))
        conn.enable_load_extension(True)
        sqlite_vec.load(conn)
        conn.enable_load_extension(False)
        return conn

    def find_conversation_dirs(self) -> list[Path]:
        """Find all project directories under ~/.claude/projects/."""
        if not CLAUDE_PROJECTS_DIR.exists():
            return []
        return [d for d in CLAUDE_PROJECTS_DIR.iterdir() if d.is_dir()]

    def scan(self, force: bool = False) -> list[Path]:
        """Find JSONL files that need indexing."""
        pending: list[Path] = []
        project_str = str(self.project_path)

        for proj_dir in self.find_conversation_dirs():
            for jsonl_file in proj_dir.glob("*.jsonl"):
                session_id = jsonl_file.stem

                # Skip already indexed (unless force)
                if not force and session_id in self.state.indexed:
                    mtime = jsonl_file.stat().st_mtime
                    indexed_mtime = self.state.indexed[session_id].get("file_mtime", 0)
                    if mtime <= indexed_mtime:
                        continue

                # Quick check: does this conversation belong to our project?
                cwd = self._read_cwd(jsonl_file)
                if cwd and os.path.realpath(cwd) == os.path.realpath(project_str):
                    pending.append(jsonl_file)

        return sorted(pending, key=lambda p: p.stat().st_mtime)

    def _read_cwd(self, filepath: Path) -> str:
        """Read the cwd from the first user message in a JSONL file."""
        with open(filepath, "r", encoding="utf-8") as f:
            for raw_line in f:
                raw_line = raw_line.strip()
                if not raw_line:
                    continue
                try:
                    obj = json.loads(raw_line)
                except json.JSONDecodeError:
                    continue
                if obj.get("type") == "user" and obj.get("cwd"):
                    return obj["cwd"]
        return ""

    def index_conversation(self, filepath: Path) -> int | None:
        """Parse and store a single conversation. Returns memory_id or None."""
        conv = parse_conversation(filepath)
        if conv is None:
            log.debug("Skipping %s (trivial)", filepath.name)
            return None

        # Delete old memory if re-indexing
        old_entry = self.state.indexed.get(conv.session_id)
        if old_entry and old_entry.get("memory_id"):
            self.delete_memory(old_entry["memory_id"])

        doc = build_document(conv)
        content = build_memory_content(conv, doc)
        content_hash = generate_content_hash(content)
        project_name = Path(conv.project_cwd).name if conv.project_cwd else "unknown"
        now = datetime.now(timezone.utc).isoformat()
        tags = json.dumps(["conversation", "episode", project_name])

        # Generate embedding
        embedding = generate_embedding(self.genai_client, content)
        emb_blob = sqlite_vec.serialize_float32(embedding)

        conn = self._get_connection()
        try:
            # Check for content_hash collision (dedup)
            existing = conn.execute(
                "SELECT id FROM memory_metadata WHERE content_hash = ?",
                (content_hash,),
            ).fetchone()
            if existing:
                log.info("Dedup: content already exists as id=%d", existing[0])
                conn.close()
                return existing[0]

            cursor = conn.execute(
                "INSERT INTO memory_metadata "
                "(content_hash, content, category, tags, created_at, updated_at, access_count) "
                "VALUES (?, ?, ?, ?, ?, ?, 0)",
                (content_hash, content, "other", tags, now, now),
            )
            memory_id = cursor.lastrowid

            conn.execute(
                "INSERT INTO memory_vectors (rowid, embedding) VALUES (?, ?)",
                (memory_id, emb_blob),
            )
            conn.commit()
        except Exception:
            conn.rollback()
            raise
        finally:
            conn.close()

        # Update sync state
        stat = filepath.stat()
        self.state.indexed[conv.session_id] = {
            "file_mtime": stat.st_mtime,
            "file_size": stat.st_size,
            "indexed_at": now,
            "memory_id": memory_id,
        }
        self.state.increment_calls()

        return memory_id

    def delete_memory(self, memory_id) -> None:
        """Delete a memory from SQLite-vec by id."""
        try:
            mid = int(memory_id)
        except (ValueError, TypeError):
            # Old UUID-style memory_id from ChromaDB era — can't delete, skip
            return
        try:
            conn = self._get_connection()
            conn.execute("DELETE FROM memory_metadata WHERE id = ?", (mid,))
            conn.execute("DELETE FROM memory_vectors WHERE rowid = ?", (mid,))
            conn.commit()
            conn.close()
        except Exception as e:
            log.warning("Failed to delete %s: %s", memory_id, e)

    def sync(
        self,
        batch_size: int = DEFAULT_BATCH,
        force: bool = False,
        dry_run: bool = False,
    ) -> None:
        """Run the sync process."""
        log.info("Scanning conversations for project: %s", self.project_path)

        if not self.db_path.exists():
            log.error("Vector Memory DB not found: %s", self.db_path)
            sys.exit(1)

        pending = self.scan(force=force)
        log.info("Found %d conversations to index", len(pending))

        if not pending:
            log.info("Nothing to do.")
            return

        if dry_run:
            for p in pending[:20]:
                log.info("  [dry-run] %s", p.name)
            if len(pending) > 20:
                log.info("  ... and %d more", len(pending) - 20)
            return

        indexed = 0
        skipped = 0
        errors = 0

        for filepath in pending[:batch_size]:
            if not self.state.can_call_api():
                log.warning(
                    "Daily API limit reached (%d). Run again tomorrow.",
                    DAILY_API_LIMIT,
                )
                break

            try:
                mid = self.index_conversation(filepath)
                if mid:
                    indexed += 1
                    log.info(
                        "Indexed: %s -> id=%d (API calls today: %d)",
                        filepath.name[:40],
                        mid,
                        self.state.get_today_calls(),
                    )
                else:
                    skipped += 1
            except Exception as e:
                errors += 1
                log.error("Failed to index %s: %s", filepath.name, e)
                time.sleep(1)

        self.state.last_sync = datetime.now(timezone.utc).isoformat()
        self.state.version = 2
        self.state.save(self.sync_state_path)

        log.info(
            "Done: indexed=%d, skipped=%d, errors=%d, api_calls_today=%d",
            indexed,
            skipped,
            errors,
            self.state.get_today_calls(),
        )

    def get_stats(self) -> dict:
        """Return statistics about the index."""
        total_indexed = len(self.state.indexed)
        today_calls = self.state.get_today_calls()

        # Count pending (new/modified) conversations
        pending = len(self.scan(force=False))

        # Count conversation episodes in VM
        episode_count: int | str = "?"
        try:
            conn = self._get_connection()
            row = conn.execute(
                "SELECT COUNT(*) FROM memory_metadata WHERE tags LIKE '%conversation%'"
            ).fetchone()
            episode_count = row[0] if row else 0
            conn.close()
        except Exception:
            pass

        return {
            "project": str(self.project_path),
            "indexed": total_indexed,
            "pending": pending,
            "vm_episodes": episode_count,
            "api_calls_today": today_calls,
            "daily_limit": DAILY_API_LIMIT,
            "last_sync": self.state.last_sync or "never",
        }


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def main():
    parser = argparse.ArgumentParser(
        description="Index Claude Code conversations into Vector Memory (SQLite-vec)"
    )
    sub = parser.add_subparsers(dest="command", required=True)

    # sync
    sync_p = sub.add_parser("sync", help="Sync conversations to Vector Memory")
    sync_p.add_argument("--dry-run", action="store_true", help="Show what would be indexed")
    sync_p.add_argument("--force", action="store_true", help="Re-index all conversations")
    sync_p.add_argument(
        "--batch-size", type=int, default=DEFAULT_BATCH, help=f"Max conversations per run (default: {DEFAULT_BATCH})"
    )
    sync_p.add_argument("--project", type=str, default=None, help="Project path (default: cwd)")

    # stats
    stats_p = sub.add_parser("stats", help="Show indexation statistics")
    stats_p.add_argument("--project", type=str, default=None, help="Project path (default: cwd)")

    args = parser.parse_args()
    project = Path(args.project) if args.project else Path.cwd()

    indexer = ConversationIndexer(project)

    if args.command == "sync":
        indexer.sync(
            batch_size=args.batch_size,
            force=args.force,
            dry_run=args.dry_run,
        )
    elif args.command == "stats":
        stats = indexer.get_stats()
        print(json.dumps(stats, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
