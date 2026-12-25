#!/bin/sh
# Tests that every source book of the imported items is named in the notice of its license. Run it after
# scripts/import-items.sh; without the items it fails. The other tests run before the import, where this one is skipped.
set -eu

cd "$(dirname "$0")/.."

LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
# With coverage, as scripts/coverage.sh builds, so that nothing is compiled twice.
ITEMS_REQUIRED=1 swift test --explicit-target-dependency-import-check error --enable-code-coverage \
    --filter bundledSourcesAreAttributed > "$LOG" 2>&1 || { cat "$LOG"; exit 1; }
# A filter that finds no test passes too.
grep -q "Test run with 1 test .*passed" "$LOG" || {
    cat "$LOG"
    echo "Testing the notices failed: bundledSourcesAreAttributed didn't run." >&2
    exit 1
}
echo "Every source of the imported items is in the notice of its license."
