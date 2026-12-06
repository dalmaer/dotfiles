#!/usr/bin/env bash
# shellcheck disable=SC2034 # out and rc are read inside expect's eval
# Tests for `runme -y`: the person's yes given up front. Runs in a scratch
# RUNME_DIR, never the real queue. stdin is /dev/null throughout, so any
# prompt that still asks reads nothing and declines.
#
#   bash tests/runme-yes.sh        exits 0 when every case passes
set -uo pipefail

RUNME="$(cd "$(dirname "$0")/.." && pwd)/bin/runme"
fails=0
pass() { echo "ok   $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
expect() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

setup() { T="$(mktemp -d)"; export RUNME_DIR="$T/q" NO_COLOR=1; mkdir -p "$RUNME_DIR"; }
teardown() { rm -rf "$T"; }
# add <stamp> <name> [checked|changed]
add() {
  local f="$RUNME_DIR/$1-$2.sh"
  printf '#!/usr/bin/env bash\n# why: test script %s\nset -euo pipefail\necho "%s" >> "%s/ran.txt"\n' "$2" "$2" "$T" > "$f"
  shasum -a 256 "$f" | awk '{print $1}' > "$f.ok"
  [ "${3:-checked}" = changed ] && echo "# edited" >> "$f"
  return 0
}
ran() { tr '\n' ' ' < "$T/ran.txt" 2>/dev/null; }

setup
add 20260101-0800 one
add 20260101-0900 two
out="$("$RUNME" -y one </dev/null 2>&1)"; rc=$?
expect "-y <name> runs without asking"          '[ "$rc" = 0 ] && [ "$(ran)" = "one " ] && ! grep -q "Run it?" <<<"$out"'
out="$("$RUNME" run -y two </dev/null 2>&1)"; rc=$?
expect "run -y <name> runs without asking"      '[ "$rc" = 0 ] && [ "$(ran)" = "one two " ]'
teardown

setup
add 20260101-0800 one
out="$("$RUNME" one </dev/null 2>&1)"; rc=$?
expect "without -y it still asks"               'grep -q "Run it?" <<<"$out" && [ ! -f "$T/ran.txt" ]'
out="$("$RUNME" -s -y one </dev/null 2>&1)"; rc=$?
expect "-s -y shows the script, then runs it"   '[ "$rc" = 0 ] && grep -q "# why: test script one" <<<"$out" && [ "$(ran)" = "one " ]'
teardown

setup
add 20260101-0800 one
add 20260101-0900 two
add 20260101-1000 loose changed
out="$("$RUNME" -y --all </dev/null 2>&1)"; rc=$?
expect "-y --all runs every checked one"        '[ "$rc" = 0 ] && [ "$(ran)" = "one two " ] && ! grep -q "Run all" <<<"$out"'
expect "-y never runs a changed script"         '! grep -qx loose "$T/ran.txt" && grep -q "skipped *loose" <<<"$out"'
teardown

setup
add 20260101-0800 one
add 20260101-1000 edited changed
out="$("$RUNME" --all -y </dev/null 2>&1)"; rc=$?
expect "--all -y works in either order"         '[ "$rc" = 0 ] && [ "$(ran)" = "one " ]'
out="$("$RUNME" -y edited </dev/null 2>&1)"; rc=$?
expect "-y still refuses a changed script"      '[ "$rc" = 1 ] && grep -q "hasn.t passed" <<<"$out"'
teardown

echo
if [ "$fails" = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
