# Defense-in-Depth Validation

## Core Concept

Validate at EVERY layer data passes through. Make the bug structurally impossible.

A single validation checkpoint can be circumvented through different code paths, refactoring, or test mocks.

## The Four-Layer Framework

### Layer 1: Entry Point Validation
Reject invalid input at API boundaries.
```python
def create_project(name: str, directory: str) -> Project:
    if not directory or not directory.strip():
        raise ValueError("directory cannot be empty")
    if not os.path.exists(directory):
        raise FileNotFoundError(f"directory does not exist: {directory}")
```

### Layer 2: Business Logic Validation
Ensure data semantics are appropriate for the specific operation.
```python
def init_workspace(project_dir: str):
    if not os.path.isabs(project_dir):
        raise ValueError(f"expected absolute path, got: {project_dir}")
```

### Layer 3: Environment Guards
Prevent dangerous operations in particular contexts.
```python
def git_init(directory: str):
    if os.environ.get("TESTING") and not directory.startswith(tempfile.gettempdir()):
        raise RuntimeError(f"Refusing git init outside tmpdir during tests: {directory}")
```

### Layer 4: Debug Instrumentation
Capture contextual information for forensic analysis when other layers fail.
```python
import logging
logger = logging.getLogger(__name__)

def critical_operation(path: str):
    logger.debug(f"critical_operation: path={path}, cwd={os.getcwd()}, pid={os.getpid()}")
```

## Implementation Strategy

When encountering a bug:
1. Trace the complete data flow
2. Identify all checkpoints where validation should occur
3. Add checks across all four layers
4. Test that each layer independently catches violations

All four layers are necessary — each catches issues the others miss.
