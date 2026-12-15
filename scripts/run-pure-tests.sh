#!/usr/bin/env bash
# Compiles and runs the console test programs for the pure-logic units with
# Free Pascal in Delphi mode. This is a COMPATIBILITY CHECK on a modern
# toolchain (Free Pascal 3.2.x), not a Delphi 7 build. It covers only units
# with no VCL, IBX or Windows dependency. See docs/STATUS.md.
#
# Usage (from WSL or Linux):  bash scripts/run-pure-tests.sh
# Build output goes to a scratch folder, never into the project.

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${NS_BUILD_DIR:-/tmp/ns_build}"
rm -rf "$OUT"
mkdir -p "$OUT"

overall=0
# Pass program names as arguments, or set PROGRAMS, to run a subset.
if [ "$#" -gt 0 ]; then PROGRAMS="$*"; fi
PROGRAMS="${PROGRAMS:-TestCryptoMoney TestRules}"

for name in $PROGRAMS; do
  src="$HERE/tests/$name.dpr"
  if [ ! -f "$src" ]; then
    echo "skip $name (no such test program)"
    continue
  fi
  echo "##### compile $name"
  if ! fpc -Mdelphi -Sh -vewn -FU"$OUT" -FE"$OUT" \
        -Fu"$HERE/src" -Fu"$HERE/tests" "$src" > "$OUT/$name.compile.log" 2>&1; then
    echo "COMPILE FAILED: $name"
    cat "$OUT/$name.compile.log"
    overall=1
    continue
  fi
  grep -E "Warning|Error|Fatal" "$OUT/$name.compile.log" || true
  echo "##### run $name"
  "$OUT/$name"
  code=$?
  echo "exit code: $code"
  [ "$code" -ne 0 ] && overall=1
done
exit $overall
