#!/bin/bash
#
# The checks to pass before a push or a merge: build, tests, self-lint, doc drift.
# No GitHub workflow repeats them, so run this before every merge.
#
# Usage: Scripts/check.sh [--clean]
#   --clean   build from scratch; needed after adding or removing a RuleIdentifier case

set -euo pipefail
cd "$(dirname "$0")/.."

case "${1:-}" in
    "") ;;
    --clean) echo "==> Clean"; swift package clean ;;
    *) echo "Usage: Scripts/check.sh [--clean]" >&2; exit 2 ;;
esac

echo "==> Build"
swift build

echo "==> Tests, with the scenarios in Specs/"
swift test

# The linter on its own source as one unit: --include-nested-packages lets the cross-file rules span the
# packages under Packages/. Only an error fails it; the other findings are left out here.
echo "==> Self-lint"
findings=$(mktemp)
trap 'rm -f "$findings"' EXIT
if ! .build/debug/CLI . --include-nested-packages --threshold error > "$findings"; then
    grep -A1 ': error:' "$findings" || cat "$findings"
    echo "Self-lint failed." >&2
    exit 1
fi

echo "==> Doc drift"
tools/check-doc-drift.py

echo "All checks passed."
