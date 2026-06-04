#!/usr/bin/env bash
# Bisection script to find which test creates unwanted files/state
# Adapted for pytest (Python) projects
#
# Usage: ./find-polluter.sh <file_or_dir_to_check> <test_path>
# Examples:
#   ./find-polluter.sh '.git' 'tests/'
#   ./find-polluter.sh 'unwanted_output/' 'tests/unit/'
#   ./find-polluter.sh 'leaked.db' 'tests/' '*.py'

set -e

if [ $# -lt 2 ]; then
  echo "Usage: $0 <file_to_check> <test_path> [file_pattern]"
  echo ""
  echo "Arguments:"
  echo "  file_to_check  - file or directory that shouldn't be created"
  echo "  test_path      - directory containing test files"
  echo "  file_pattern   - optional glob pattern (default: 'test_*.py')"
  echo ""
  echo "Examples:"
  echo "  $0 '.git' 'tests/'"
  echo "  $0 'leaked.db' 'tests/unit/' 'test_*.py'"
  exit 1
fi

POLLUTION_CHECK="$1"
TEST_PATH="$2"
FILE_PATTERN="${3:-test_*.py}"

echo "Searching for test that creates: $POLLUTION_CHECK"
echo "Test path: $TEST_PATH"
echo "File pattern: $FILE_PATTERN"
echo ""

# Get list of test files
TEST_FILES=$(find "$TEST_PATH" -name "$FILE_PATTERN" -type f | sort)
TOTAL=$(echo "$TEST_FILES" | wc -l | tr -d ' ')

echo "Found $TOTAL test files"
echo ""

COUNT=0
for TEST_FILE in $TEST_FILES; do
  COUNT=$((COUNT + 1))

  # Skip if pollution already exists
  if [ -e "$POLLUTION_CHECK" ]; then
    echo "Pollution already exists before test $COUNT/$TOTAL"
    echo "   Skipping: $TEST_FILE"
    continue
  fi

  echo "[$COUNT/$TOTAL] Testing: $TEST_FILE"

  # Run the test with pytest
  python -m pytest "$TEST_FILE" -x -q --no-header > /dev/null 2>&1 || true

  # Check if pollution appeared
  if [ -e "$POLLUTION_CHECK" ]; then
    echo ""
    echo "FOUND POLLUTER!"
    echo "   Test: $TEST_FILE"
    echo "   Created: $POLLUTION_CHECK"
    echo ""
    echo "Pollution details:"
    ls -la "$POLLUTION_CHECK"
    echo ""
    echo "To investigate:"
    echo "  python -m pytest $TEST_FILE -v    # Run just this test"
    echo "  cat $TEST_FILE                     # Review test code"
    exit 1
  fi
done

echo ""
echo "No polluter found - all tests clean!"
exit 0
