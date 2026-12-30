#!/usr/bin/env bash
# Runs `flutter test` against the given test paths (or the whole suite if
# none given), writes the full output to a log file, and prints only a
# one-line PASS/FAIL summary to stdout — so an agent/session driving this
# doesn't have to pull hundreds of lines of per-test output into its own
# context just to find out whether anything broke. On failure, the summary
# names the log path and greps out just the failing test lines so the next
# step (digging into the log) can jump straight to what broke.
#
# Usage:
#   scripts/run_tests_quiet.sh [flutter test args...]
#
# Examples:
#   scripts/run_tests_quiet.sh
#   scripts/run_tests_quiet.sh test/widgets/hub_section_test.dart test/screens/media_detail_screen_test.dart
set -uo pipefail

LOG_DIR="${TEST_LOG_DIR:-/tmp/scrunchee-test-logs}"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/flutter_test_$(date +%Y%m%d_%H%M%S).log"

flutter test "$@" >"$LOG_FILE" 2>&1
STATUS=$?

TOTAL_LINE=$(grep -E '^[0-9:]+ \+[0-9]+(: All tests passed!| \-[0-9]+:)?' "$LOG_FILE" | tail -1)

if [ "$STATUS" -eq 0 ]; then
  echo "PASS — $TOTAL_LINE"
  echo "log: $LOG_FILE"
else
  echo "FAIL — see log for details"
  echo "log: $LOG_FILE"
  echo "--- failing tests ---"
  grep -E '^[0-9:]+ \+[0-9]+ -[0-9]+:' "$LOG_FILE" || grep -B2 -iE 'error|exception|failed' "$LOG_FILE" | tail -40
fi

exit "$STATUS"
