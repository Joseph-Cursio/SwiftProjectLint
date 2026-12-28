#!/usr/bin/env bash
# Runs one of SwiftLint's analyzer rules, from the log of a `swift build --build-tests -v` that compiled every file,
# and fails unless SwiftLint analyzed every file it was given: it drops one the log has no compile command for with
# only a warning. Scripts/check.sh runs it for each rule.
#
#   Scripts/swiftlint-analyze.sh <build.log> <rule> all [--jobs N]
#   Scripts/swiftlint-analyze.sh <build.log> <rule> changed-since <commit> [--jobs N]
#
# `changed-since` takes only the files changed or added since <commit>, committed or not.
# --jobs N analyzes batches of 10 files, N at once. It is only for a rule that looks at one file at a time, as
# unused_import does, whose process also grows with every file. capture_variable and unused_declaration need every
# file in one process.
set -euo pipefail

die() { echo "error: $*" >&2; exit 2; }

[ $# -ge 3 ] || die "usage: $0 <build.log> <rule> all|changed-since <commit> [--jobs N]"
[ -f "$1" ] || die "no build log at $1."
log="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
rule=$2
scope=$3
shift 3
base=""
case $scope in
    all) ;;
    changed-since) [ $# -ge 1 ] || die "changed-since needs a commit."; base=$1; shift ;;
    *) die "the scope is all or changed-since, not $scope." ;;
esac
jobs=""
if [ $# -gt 0 ]; then
    [ "$1" = --jobs ] && [ $# = 2 ] || die "unexpected: $*"
    jobs=$2
    case $jobs in "" | *[!0-9]* | 0) die "--jobs takes a whole number, at least 1." ;; esac
    case $rule in capture_variable | unused_declaration) die "$rule needs every file in one process." ;; esac
fi

cd -P "$(dirname "$0")/.."
shared="$(cd .. && pwd)/SwiftLintConfig/.swiftlint.yml"
[ -f "$shared" ] || die "no shared SwiftLint configuration at $shared."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Dies of Ctrl-C rather than exiting, so that Scripts/check.sh stops too instead of going on to the next rule.
trap 'rm -rf "$work"; trap - INT; kill -INT $$' INT
# `included` in .swiftlint.yml would replace the paths given on the command line, so this has the shared rules alone.
echo "parent_config: $shared" > "$work/analyze.yml"

# The entries of a list in .swiftlint.yml, without its comments and quotes.
listed() {
    awk -v key="$1:" '$1 == key { f = 1; next } /^[^ #]/ { f = 0 } f && $1 == "-" { gsub(/"/, "", $2); print $2 }' \
        .swiftlint.yml
}

# The files SwiftLint lints: those git doesn't ignore under `included`, less those under `excluded`. An excluded
# glob, such as **/.build, only names folders git ignores. Of several links to one file, SwiftLint lints one. The
# count below is what checks all this.
included=()
while read -r path; do included+=("$path"); done < <(listed included)
listed excluded > "$work/excluded"
git -c core.quotePath=false ls-files --cached --others --exclude-standard -- "${included[@]}" |
    awk 'NR == FNR { out[$0]; next } /\.swift$/ { for (e in out) if (index($0, e "/") == 1) next; print }' \
        "$work/excluded" - |
    while read -r file; do
        if [ -L "$file" ]; then target=$(realpath "$file"); else target="$PWD/$file"; fi
        if [ -f "$file" ]; then printf '%s\t%s\n' "$target" "$file"; fi
    done | LC_ALL=C sort | awk -F '\t' '!seen[$1]++' > "$work/targets"
cut -f 2 "$work/targets" | LC_ALL=C sort > "$work/lintable"
listing=$(wc -l < "$work/lintable" | tr -d ' ')
linted=$(swiftlint lint --only-rule trailing_newline 2>&1 > /dev/null |
    sed -n 's/^Done linting!.* in \([0-9]*\) files*\.$/\1/p' | tail -n 1 || true)
[ "$linted" = "$listing" ] || die "swiftlint lint lints ${linted:-no} files, and this script listed $listing."

# Linted, but in no target that `swift build` compiles, so the analyzer can't read them: the manifests of the packages
# under Packages/, and three test files in no target of Package.swift or the Xcode project.
grep -vE '^Packages/[^/]+/Package\.swift$|^Tests/UITests/|^SwiftProjectLintTests/' "$work/lintable" > "$work/compiled"
mv "$work/compiled" "$work/lintable"

if [ "$scope" = all ]; then
    cp "$work/lintable" "$work/files"
else
    {
        git -c core.quotePath=false diff --name-only --diff-filter=d "$base"
        git -c core.quotePath=false ls-files --others --exclude-standard
    } > "$work/changed"
    # A file linted through a link counts as changed when the file itself is, though git names only the file.
    awk -F '\t' -v root="$PWD/" 'FILENAME == ARGV[1] { changed[root $0]; next } FILENAME == ARGV[2] { lintable[$0]; next }
        $2 in lintable && ($1 in changed || (root $2) in changed) { print $2 }' \
        "$work/changed" "$work/lintable" "$work/targets" | LC_ALL=C sort > "$work/files"
fi
count=$(wc -l < "$work/files" | tr -d ' ')
if [ "$count" = 0 ]; then
    echo "$rule: no Swift file to analyze."
    exit 0
fi

size=$count
[ -z "$jobs" ] || size=10
split -l "$size" -a 4 "$work/files" "$work/batch."

analyze() {
    local files=() file code=0
    while read -r file; do files+=("$PWD/$file"); done < "$1"
    swiftlint analyze --config "$work/analyze.yml" --strict --reporter xcode --compiler-log-path "$log" \
        --only-rule "$rule" -- "${files[@]}" > "$1.out" 2> "$1.err" || code=$?
    echo "$code" > "$1.status"
}
export -f analyze
export work log rule
# shellcheck disable=SC2016
find "$work" -name 'batch.????' -print0 | xargs -0 -n 1 -P "${jobs:-1}" bash -c 'analyze "$1"' _

status=0
total=0
for batch in "$work"/batch.????; do
    code=$(cat "$batch.status" 2> /dev/null || echo none)
    [ "$code" = 0 ] || status=1
    cat "$batch.out"
    given=$(wc -l < "$batch" | tr -d ' ')
    analyzed=$(sed -n 's/^Done analyzing!.* in \([0-9]*\) files*\.$/\1/p' "$batch.err" | tail -n 1)
    total=$((total + ${analyzed:-0}))
    if [ "$analyzed" != "$given" ]; then
        echo "error: $rule analyzed ${analyzed:-none} of $given files (exit status: $code). SwiftLint said:"
        grep -vE "^(Analyzing|Collecting) " "$batch.err" | tail -n 20 || true
        status=1
    fi
    # SwiftLint counts a file as analyzed even when SourceKit couldn't read it, and says so only in a warning.
    if grep -E '^warning: (Cannot (index file|get cursor info from file|open or read file) at path|Attempted to lint file at path|SourceKit-based rules will be skipped)' "$batch.err" > "$batch.unread"; then
        echo "error: $rule couldn't check everything. SwiftLint said:"
        head -n 20 "$batch.unread"
        status=1
    fi
done
echo "$rule: analyzed $total of $count files."
exit $status
