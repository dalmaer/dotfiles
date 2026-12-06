#!/usr/bin/env bash
# shellcheck disable=SC2034 # out and rc are read inside expect's eval
# Tests for `runme <name>`, the shortcut for `runme run <name>`. Runs in a
# scratch RUNME_DIR, never the real queue.
#
#   bash tests/runme-name.sh        exits 0 when every case passes
set -uo pipefail

RUNME="$(cd "$(dirname "$0")/.." && pwd)/bin/runme"
fails=0
pass() { echo "ok   $*"; }
fail() { echo "FAIL $*"; fails=$((fails + 1)); }
expect() { if eval "$2"; then pass "$1"; else fail "$1"; fi; }

T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export RUNME_DIR="$T/q" NO_COLOR=1
mkdir -p "$RUNME_DIR"

# add <stamp> <name> -- a checked script that records that it ran.
add() {
  local f="$RUNME_DIR/$1-$2.sh"
  printf '#!/usr/bin/env bash\n# why: test script %s\nset -euo pipefail\necho "%s" >> "%s/ran.txt"\n' "$2" "$2" "$T" > "$f"
  shasum -a 256 "$f" | awk '{print $1}' > "$f.ok"
}
add 20260101-0800 hello
add 20260101-0900 list
add 20260101-1000 other

out="$(echo y | "$RUNME" hello 2>&1)"; rc=$?
expect "a waiting script's name runs it"        '[ "$rc" = 0 ] && grep -qx hello "$T/ran.txt" && [ -f "$RUNME_DIR/done/20260101-0800-hello.sh" ]'
expect "it still asks to confirm"               'grep -q "Run it?" <<<"$out"'

out="$(echo n | "$RUNME" other 2>&1)"; rc=$?
expect "declining the bare name runs nothing"   '! grep -qx other "$T/ran.txt" && grep -q "Not run." <<<"$out"'

out="$("$RUNME" list 2>&1)"; rc=$?
expect "a command wins over a script's name"    '[ "$rc" = 0 ] && grep -q "waiting" <<<"$out" && ! grep -qx list "$T/ran.txt"'

out="$("$RUNME" nosuch 2>&1)"; rc=$?
expect "an unknown word is still an error"      '[ "$rc" = 1 ] && grep -q "unknown command .nosuch." <<<"$out"'

echo 'echo hi' > "$T/loose.sh"
out="$("$RUNME" "$T/loose.sh" 2>&1)"; rc=$?
expect "a path is never run by the shortcut"    '[ "$rc" = 1 ] && grep -q "unknown command" <<<"$out"'

f="$RUNME_DIR/20260101-1100-edited.sh"; add 20260101-1100 edited; echo "# edited" >> "$f"
out="$(echo y | "$RUNME" edited 2>&1)"; rc=$?
expect "a changed script still refuses to run"  '[ "$rc" = 1 ] && ! grep -qx edited "$T/ran.txt" && grep -q "hasn.t passed" <<<"$out"'

echo
if [ "$fails" = 0 ]; then echo "all passed"; else echo "$fails failed"; exit 1; fi
