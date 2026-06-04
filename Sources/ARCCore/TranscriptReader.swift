import Foundation

/// Computes context % and cost for a Claude Code session directly from its
/// transcript JSONL — used for sessions that don't fire the statusline (Zed
/// claude-acp and other ACP agents). Cost mirrors statusline-command.sh:
/// dedup by requestId across the main transcript + subagents, × pricing table.
/// Window size isn't in the transcript, so it's inferred (>200k context ⇒ 1M).
/// Returns a synthesized StatuslineState (no rate_limits) so the renderer and
/// SpendReader work unchanged. Cached by the transcript's mtime.
final class TranscriptReader {
    private var cache: [String: (mtime: Date, state: StatuslineState?)] = [:]

    func state(forTranscript url: URL) -> StatuslineState? {
        guard let mtime = url.mtime else { return nil }
        if let c = cache[url.path], c.mtime == mtime { return c.state }
        let s = Self.parse(url)
        cache[url.path] = (mtime, s)
        return s
    }

    private struct Row { let requestId: String?; let model: String; let usage: [String: Any] }

    private static func parse(_ url: URL) -> StatuslineState? {
        guard let data = try? Data(contentsOf: url),
              let text = String(data: data, encoding: .utf8) else { return nil }

        var rows: [Row] = []
        var cwd: String?
        var model: String?
        var lastUsage: [String: Any]?

        func ingest(_ line: Substring, mainFile: Bool) {
            guard let d = line.data(using: .utf8),
                  let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
            if mainFile, let c = o["cwd"] as? String { cwd = c }
            guard o["type"] as? String == "assistant",
                  let m = o["message"] as? [String: Any],
                  let mdl = m["model"] as? String,
                  let u = m["usage"] as? [String: Any] else { return }
            model = mdl
            if mainFile { lastUsage = u }
            rows.append(Row(requestId: o["requestId"] as? String, model: mdl, usage: u))
        }

        for line in text.split(separator: "\n") { ingest(line, mainFile: true) }

        // Subagents: <transcript-without-.jsonl>/subagents/*.jsonl
        let subDir = url.deletingPathExtension().appendingPathComponent("subagents")
        if let subs = try? FileManager.default.contentsOfDirectory(at: subDir, includingPropertiesForKeys: nil) {
            for f in subs where f.pathExtension == "jsonl" {
                if let t = try? String(contentsOf: f, encoding: .utf8) {
                    for line in t.split(separator: "\n") { ingest(line, mainFile: false) }
                }
            }
        }

        guard let last = lastUsage, let modelId = model else { return nil }

        // Cost: dedup by requestId, × pricing.
        var seen = Set<String>()
        var cost = 0.0
        for r in rows {
            if let rid = r.requestId { if seen.contains(rid) { continue }; seen.insert(rid) }
            let u = r.usage
            cost += Pricing.claudeCost(
                model: r.model,
                input: num(u["input_tokens"]), output: num(u["output_tokens"]),
                cacheWrite: num(u["cache_creation_input_tokens"]), cacheRead: num(u["cache_read_input_tokens"]))
        }

        // Context tokens = last main message (input + cache read + cache creation).
        let ctx = num(last["input_tokens"]) + num(last["cache_read_input_tokens"]) + num(last["cache_creation_input_tokens"])
        // Window not in transcript → infer: >200k context can only fit a 1M window.
        let window: Int = ctx > 200_000 ? 1_000_000 : 200_000
        let pct = window > 0 ? ctx * 100 / Double(window) : 0

        var s = StatuslineState()
        s.sessionId = url.deletingPathExtension().lastPathComponent
        s.model = .init(id: modelId)
        s.transcriptPath = url.path
        if let c = cwd { s.workspace = .init(projectDir: c) }
        s.contextWindow = .init(contextWindowSize: window, usedPercentage: pct)
        s.cost = .init(totalCostUsd: cost, totalDurationMs: nil)
        // rateLimits intentionally nil — only the live statusline stdin carries them.
        return s
    }

    private static func num(_ any: Any?) -> Double { JSONNum.double(any) ?? 0 }
}
