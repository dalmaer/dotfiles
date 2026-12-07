#!/usr/bin/env bash
# shellcheck disable=SC2034 # out and rc are read inside expect's eval
# Tests for the "Which one?" picker: numbers, names, several, ranges, a y.
# Runs in a scratch RUNME_DIR, never the real queue.
#
#   bash tests/runme-pick.sh        exits 0 when every case passes
set -uo pipefail

RUNME="$(cd "$(dirname "$0")/.." && pwd)/bin/runme"
fails=0
pass() { echo "ok   $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
expect() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

# setup: a fresh queue of four checked scripts; "three" fails when asked to.
setup() {
  T="$(mktemp -d)"; export RUNME_DIR="$T/q" NO_COLOR=1; mkdir -p "$RUNME_DIR"
  add 20260101-0800 one; add 20260101-0900 two; add 20260101-1000 three; add 20260101-1100 four
}
teardown() { rm -rf "$T"; }
add() {
  local f="$RUNME_DIR/$1-$2.sh" code=0
  [ "$2" = "${FAILS:-}" ] && code=1
  printf '#!/usr/bin/env bash\n# why: test script %s\nset -euo pipefail\necho "%s" >> "%s/ran.txt"\nexit %s\n' "$2" "$2" "$T" "$code" > "$f"
  shasum -a 256 "$f" | awk '{print $1}' > "$f.ok"
}
ran() { tr '\n' ' ' < "$T/ran.txt" 2>/dev/null; }
pick() { out="$(printf '%s\n' "$1" | "$RUNME" 2>&1)"; rc=$?; }

setup; pick "2"
expect "a number runs that one"                 '[ "$rc" = 0 ] && [ "$(ran)" = "two " ]'
teardown

setup; pick "three"
expect "a name runs that one"                   '[ "$rc" = 0 ] && [ "$(ran)" = "three " ]'
teardown

setup; pick "1 y"
expect "1 y runs the first"                     '[ "$rc" = 0 ] && [ "$(ran)" = "one " ] && ! grep -q "Run it?" <<<"$out"'
teardown

setup; pick "y four"
expect "y before a name works too"              '[ "$rc" = 0 ] && [ "$(ran)" = "four " ]'
teardown

setup; pick "3 1"
expect "1 3 runs both, in the order typed"      '[ "$rc" = 0 ] && [ "$(ran)" = "three one " ] && grep -q "Summary" <<<"$out"'
teardown

setup; pick "1, 2,4"
expect "commas separate picks"                  '[ "$rc" = 0 ] && [ "$(ran)" = "one two four " ]'
teardown

setup; pick "2-4"
expect "a range runs each in it"                '[ "$rc" = 0 ] && [ "$(ran)" = "two three four " ]'
teardown

setup; pick "1 four 1 y"
expect "mixing numbers and names; repeats run once" '[ "$rc" = 0 ] && [ "$(ran)" = "one four " ]'
teardown

FAILS=three setup; pick "2 3 4"
expect "several stop at the first failure"      '[ "$rc" = 1 ] && [ "$(ran)" = "two three " ] && grep -q "not reached *.*four" <<<"$out"'
expect "the failed one and the rest stay queued" 'ls "$RUNME_DIR" | grep -q three.sh && ls "$RUNME_DIR" | grep -q four.sh && ! ls "$RUNME_DIR" | grep -q two.sh'
teardown

setup; echo "# edited" >> "$RUNME_DIR/20260101-1000-three.sh"; pick "1 3"
expect "if any pick is unchecked, none runs"    '[ "$rc" = 1 ] && [ ! -f "$T/ran.txt" ] && grep -q "none was run" <<<"$out"'
teardown

setup; pick "all"
expect "all runs every one, oldest first"       '[ "$rc" = 0 ] && [ "$(ran)" = "one two three four " ] && grep -q "Summary" <<<"$out"'
teardown

setup; pick "ALL y"
expect "ALL y works too"                        '[ "$rc" = 0 ] && [ "$(ran)" = "one two three four " ]'
teardown

setup; echo "# edited" >> "$RUNME_DIR/20260101-0900-two.sh"; pick "all"
expect "all leaves out a changed one, runs the rest" '[ "$rc" = 0 ] && [ "$(ran)" = "one three four " ] && grep -q "skipped *two" <<<"$out" && ls "$RUNME_DIR" | grep -q two.sh'
teardown

setup; for f in "$RUNME_DIR"/*.sh; do echo "# edited" >> "$f"; done; pick "all"
expect "all with nothing checked runs nothing"  '[ "$rc" = 1 ] && [ ! -f "$T/ran.txt" ] && grep -q "none of them" <<<"$out"'
teardown

FAILS=two setup; pick "all"
expect "all stops at the first failure"         '[ "$rc" = 1 ] && [ "$(ran)" = "one two " ]'
teardown

setup; pick "9"
expect "a number past the list is refused"      '[ "$rc" = 1 ] && [ ! -f "$T/ran.txt" ]'
pick "nosuch"
expect "an unknown name is refused"             '[ "$rc" = 1 ] && grep -q "no waiting script called .nosuch." <<<"$out"'
pick "y"
expect "a lone y picks nothing"                 '[ "$rc" = 1 ] && [ ! -f "$T/ran.txt" ]'
pick "0"
expect "0 is refused"                           '[ "$rc" = 1 ] && [ ! -f "$T/ran.txt" ]'
pick "3-1"
expect "a backwards range is refused"           '[ "$rc" = 1 ] && [ ! -f "$T/ran.txt" ]'
teardown

echo
if [ "$fails" = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
