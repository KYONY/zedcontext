# Condition-Based Waiting

## Core Concept

Wait for the actual condition you care about, not a guess about how long it takes.

Replace arbitrary `time.sleep()` / `setTimeout()` with condition polling.

## Implementation

### Python

```python
import time

def wait_for(condition, description: str, timeout: float = 5.0, interval: float = 0.01):
    """Wait until condition() returns a truthy value or timeout."""
    start = time.monotonic()
    while True:
        result = condition()
        if result:
            return result
        elapsed = time.monotonic() - start
        if elapsed >= timeout:
            raise TimeoutError(
                f"Timed out after {timeout}s waiting for: {description}"
            )
        time.sleep(interval)
```

### Usage Examples

```python
# Wait for file to appear
wait_for(lambda: os.path.exists("/tmp/output.json"), "output file to be created")

# Wait for queue to drain
wait_for(lambda: queue.qsize() == 0, "queue to be empty", timeout=10)

# Wait for process state
wait_for(lambda: process.status == "ready", "process to be ready")
```

## Common Mistakes

- **Too aggressive polling** (1ms) - wastes CPU
- **Missing timeout** - hangs forever on failure
- **Checking stale values** - ensure condition() reads fresh data

## When Arbitrary Timeouts Are Valid

Timed waits are appropriate ONLY:
- After confirming a triggering condition has occurred
- Based on known timing (not guessing)
- With documentation explaining the necessity
