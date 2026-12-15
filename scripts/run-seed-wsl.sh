#!/bin/bash
# Build and seed a NEW synthetic demo database on Firebird (the WSL test server)
# with tools/ns_seed.py, then check it again read-only and delete the scratch file.
# This checks the seed tool and the SQL on Firebird 3.0 in a scratch folder. It
# is NOT a Firebird 1.5 run and NOT a Delphi run.
# Usage (WSL, as root):  bash scripts/run-seed-wsl.sh [--keep]
set -u
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d /tmp/ns_seed_run.XXXXXX)"
chmod 777 "$work"
db="$work/northstar_demo_seed.fdb"
keep=0
[ "${1:-}" = "--keep" ] && keep=1
echo "scratch database: $db"
started=$(date +%s)
timeout 900 python3 -I "$here/tools/ns_seed.py" create-demo --db "$db" --no-passwords < /dev/null
code=$?
echo "ns_seed.py create-demo exit code: $code  ($(( $(date +%s) - started )) s)"
if [ -f "$db" ]; then
  timeout 300 python3 -I "$here/tools/ns_seed.py" check --db "$db" < /dev/null > "$work/check.out" 2>&1
  echo "ns_seed.py check exit code: $?  (first lines:)"
  head -3 "$work/check.out"
fi
if [ "$keep" = "0" ]; then rm -rf "$work"; echo "scratch folder deleted"; else echo "kept: $work"; fi
exit $code
