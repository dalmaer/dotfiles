#!/usr/bin/env bash
# shellcheck disable=SC2034 # out and rc are read inside expect's eval
# Tests for `runme --all`. Runs entirely in a scratch RUNME_DIR, never the real
# queue: the scripts here only write marker files into that scratch directory.
#
#   bash tests/runme-all.sh        exits 0 when every case passes
set -uo pipefail

RUNME="$(cd "$(dirname "$0")/.." && pwd)/bin/runme"
fails=0
pass() { echo "ok   $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
expect() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

# A fresh queue per case. Each script appends its name to ran.txt, so the
# order and the set of scripts that ran can both be read back.
setup() {
  T="$(mktemp -d)"
  export RUNME_DIR="$T/q" NO_COLOR=1
  mkdir -p "$RUNME_DIR"
}
teardown() { rm -rf "$T"; }

# add <stamp> <name> <exit code> [checked|unchecked|changed]
add() {
  local f="$RUNME_DIR/$1-$2.sh"
  cat > "$f" <<EOF
#!/usr/bin/env bash
# why: test script $2
set -euo pipefail
echo "$2" >> "$T/ran.txt"
echo "==> $2 step"
exit $3
EOF
  case "${4:-checked}" in
    checked)   shasum -a 256 "$f" | awk '{print $1}' > "$f.ok" ;;
    changed)   shasum -a 256 "$f" | awk '{print $1}' > "$f.ok"; echo "# edited" >> "$f" ;;
    unchecked) ;;
  esac
}
ran() { cat "$T/ran.txt" 2>/dev/null | tr '\n' ' '; }

# 0. --all keeps going past a failure; the failed one stays queued.
setup
add 20260101-0800 first 0
add 20260101-0900 second 3
add 20260101-1000 third 0
add 20260101-1100 fourth 5
out="$(echo y | "$RUNME" --all 2>&1)"; rc=$?
expect "keeps going: runs every script"         '[ "$(ran)" = "first second third fourth " ]'
expect "keeps going: exits with first failure"  '[ "$rc" = 3 ]'
expect "keeps going: passed ones move to done"  '[ -f "$RUNME_DIR/done/20260101-1000-third.sh" ]'
expect "keeps going: failed ones stay queued"   '[ -f "$RUNME_DIR/20260101-0900-second.sh" ] && [ -f "$RUNME_DIR/20260101-1100-fourth.sh" ]'
expect "keeps going: summary names both fails" 'grep -q "failed *second (exit 3)" <<<"$out" && grep -q "failed *fourth (exit 5)" <<<"$out"'
expect "keeps going: nothing not reached"       '! grep -q "not reached" <<<"$out"'
teardown

# 1. --all-exit runs checked scripts oldest first and stops at the first failure.
setup
add 20260101-0900 second 3
add 20260101-0800 first 0
add 20260101-1000 third 0
add 20260101-0830 loose 0 unchecked
add 20260101-0930 edited 0 changed
out="$(echo y | "$RUNME" --all-exit 2>&1)"; rc=$?
expect "asks once for the batch"                 '[ "$(grep -c "Run all 3?" <<<"$out")" = 1 ]'
expect "exits with the failing script's code"   '[ "$rc" = 3 ]'
expect "runs oldest first, stops at failure"    '[ "$(ran)" = "first second " ]'
expect "unchecked and changed never run"        '! grep -qE "loose|edited" "$T/ran.txt"'
expect "passed script moves to done"            '[ -f "$RUNME_DIR/done/20260101-0800-first.sh" ]'
expect "failed script stays queued"             '[ -f "$RUNME_DIR/20260101-0900-second.sh" ]'
expect "not-reached script stays queued"        '[ -f "$RUNME_DIR/20260101-1000-third.sh" ]'
expect "each run gets its own log"              '[ -f "$RUNME_DIR/logs/20260101-0800-first.log" ] && grep -q "exit: 3" "$RUNME_DIR/logs/20260101-0900-second.log"'
expect "not-reached script has no log"          '[ ! -f "$RUNME_DIR/logs/20260101-1000-third.log" ]'
expect "summary: passed"                        'grep -q "passed *first" <<<"$out"'
expect "summary: failed with exit and log"      'grep -q "failed *second (exit 3)" <<<"$out" && grep -q "Log: $RUNME_DIR/logs/20260101-0900-second.log" <<<"$out"'
expect "summary: not reached"                   'grep -q "not reached *third" <<<"$out"'
expect "summary: skipped names both"            'grep -q "skipped *loose" <<<"$out" && grep -q "skipped *edited" <<<"$out"'

# 2. After the failure is fixed, --all carries on from it.
f="$RUNME_DIR/20260101-0900-second.sh"
sed -i.bak 's/^exit 3$/exit 0/' "$f" && rm -f "$f.bak"
shasum -a 256 "$f" | awk '{print $1}' > "$f.ok"
out="$(echo y | "$RUNME" -a 2>&1)"; rc=$?
expect "carries on from the failed script"      '[ "$rc" = 0 ] && [ "$(ran)" = "first second second third " ]'
expect "skipped ones are still queued"          '[ -f "$RUNME_DIR/20260101-0830-loose.sh" ] && [ -f "$RUNME_DIR/20260101-0930-edited.sh" ]'
teardown

# 3. Anything but y runs nothing.
setup
add 20260101-0800 first 0
out="$(echo n | "$RUNME" --all 2>&1)"; rc=$?
expect "declining runs nothing"                 '[ "$rc" = 0 ] && [ ! -f "$T/ran.txt" ] && grep -q "Not run." <<<"$out"'
teardown

# 4. -s prints each script before the confirmation, in either order.
setup
add 20260101-0800 first 0
add 20260101-0900 second 0
for args in "--all -s" "-s --all"; do
  # shellcheck disable=SC2086 # the flags are meant to split
  out="$(echo n | "$RUNME" $args 2>&1)"
  expect "$args shows the scripts first"        '[ "$(grep -c "# why: test script" <<<"$out")" = 2 ] && [ "$(grep -n "# why: test script second" <<<"$out" | cut -d: -f1)" -lt "$(grep -n "Run all 2?" <<<"$out" | cut -d: -f1)" ]'
done
out="$(echo n | "$RUNME" --all 2>&1)"
expect "without -s the scripts are not shown"  '! grep -q "# why: test script" <<<"$out"'
teardown

# 5. Nothing checked: nothing runs, the summary still names what was skipped.
setup
add 20260101-0800 loose 0 unchecked
out="$("$RUNME" --all </dev/null 2>&1)"; rc=$?
expect "only unchecked: no prompt, names it"    '[ "$rc" = 0 ] && ! grep -q "Run all" <<<"$out" && grep -q "skipped *loose" <<<"$out" && [ ! -f "$T/ran.txt" ]'
teardown

setup
out="$("$RUNME" --all </dev/null 2>&1)"; rc=$?
expect "empty queue: nothing waiting"           '[ "$rc" = 0 ] && grep -q "Nothing waiting" <<<"$out"'
teardown

echo
if [ "$fails" = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
