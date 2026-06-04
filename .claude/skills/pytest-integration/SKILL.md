---
name: pytest-integration
description: "Generate integration tests with dynamic structure mirroring and mocking"
effort: high
paths:
  - "**/*.py"
  - "tests/**"
  - "conftest.py"
  - "pyproject.toml"
  - "pytest.ini"
user_invocable: true
tier: tool
tools_used: [Bash, Read, Edit, Write, Grep, Glob]
rules_consulted: []
produces: [code-edit]
---

Create or update integration tests for the project using pytest.

## Requirements
1. Use latest versions of pytest libraries (check via PyPI before installing)
2. Test structure MUST dynamically mirror the project structure
3. Fixtures MUST be in separate conftest.py files, NOT in test files
4. Use mocks instead of real databases - MANDATORY
5. Get user approval on test plan before writing tests

## Steps

### Step 1: Check latest pytest library versions
```bash
# Check latest versions on PyPI
curl -s https://pypi.org/pypi/pytest/json | jq -r '.info.version'
curl -s https://pypi.org/pypi/pytest-asyncio/json | jq -r '.info.version'
curl -s https://pypi.org/pypi/pytest-mock/json | jq -r '.info.version'
curl -s https://pypi.org/pypi/httpx/json | jq -r '.info.version'
```

### Step 2: Dynamically analyze project structure
Scan app/ directory to discover ALL modules:
```bash
# Find all Python packages (directories with __init__.py)
find app -name "__init__.py" -exec dirname {} \;

# Find all Python modules (excluding __init__.py)
find app -name "*.py" ! -name "__init__.py" ! -name "__pycache__"
```

For EACH discovered module:
- Read the file content
- Identify classes, functions, and async functions
- Identify external dependencies that need mocking
- Determine what integration tests are needed

### Step 3: Generate dynamic test structure mapping
Create a mapping from app/ to tests/integration/:
```
app/<module>/<submodule>.py -> tests/integration/<module>/test_<submodule>.py
app/<module>/conftest fixtures -> tests/integration/<module>/conftest.py
```

### Step 4: Create test plan and get approval
Present to user:
1. **Discovered modules** - list all app/ modules found
2. **Test mapping** - show app/ -> tests/integration/ mapping
3. **Test cases per module** - specific test scenarios
4. **Mocking strategy** - what will be mocked for each module
5. **New vs existing** - which test files will be created vs updated

**CRITICAL: Wait for user approval before proceeding!**

### Step 5: Ensure test dependencies in pyproject.toml
Check if test dependencies exist, add if missing:
```toml
[project.optional-dependencies]
test = [
    "pytest>=X.X.X",        # Use discovered latest version
    "pytest-asyncio>=X.X.X",
    "pytest-mock>=X.X.X",
    "httpx>=X.X.X",
]
```

### Step 6: Create/update directory structure
For each app/ subdirectory, ensure corresponding tests/integration/ subdirectory exists.

### Step 7: Create/update conftest.py hierarchy
Create conftest.py at each level:
- `tests/integration/conftest.py` - root fixtures (settings mock, common mocks)
- `tests/integration/<module>/conftest.py` - module-specific fixtures

### Step 8: Create/update test files
For each module in app/:
1. Check if test file exists
2. If exists - analyze and add missing test cases
3. If not exists - create with full test coverage

## Mocking Strategy (by dependency type)
| Dependency | Mock approach |
|------------|---------------|
| Database | MagicMock with query responses |
| VectorStore | Mock retriever.invoke() |
| LLM | Mock .invoke() responses |
| httpx.AsyncClient | Mock with respx or httpx MockTransport |
| External APIs | Mock HTTP responses |
| Settings | Override with test values |

## Test naming convention
```
test_<method>_<scenario>_<expected>
```

## Update mode behavior
When tests already exist:
1. Parse existing test file
2. Identify tested vs untested functions
3. Propose only NEW test cases for untested code
4. Never overwrite existing tests without explicit approval

---

> **Project customizations:** Check if `project.md` exists alongside this SKILL.md. If found, read and apply those instructions — they may extend, modify, or override the defaults above.
