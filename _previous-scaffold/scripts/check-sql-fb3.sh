#!/usr/bin/env bash
# Applies the project's SQL scripts to a THROWAWAY database on Firebird 3.0 in
# WSL/Linux to catch DDL and DML errors. This is NOT the Firebird 1.5 target:
# it proves only that the statements parse and run on Firebird 3.0, not that
# they work on 1.5. See docs/STATUS.md.
#
# The database is created under a scratch folder, titled with a marker row,
# and deleted at the end. Nothing in the project folder is modified.
#
# Applies every database/0*.sql file in name order, then any extra .sql files
# given as arguments (for example tests/sql/*.sql).
#
# Usage: bash scripts/check-sql-fb3.sh [extra .sql files]

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK="$(mktemp -d /tmp/ns_fb3.XXXXXX)"
DB="$WORK/northstar_demo_check.fdb"
ISQL="${ISQL:-isql-fb}"
chmod 777 "$WORK"

run_sql() {
  # $1 = file to apply
  echo "##### apply $(basename "$1")"
  "$ISQL" -q -b -user SYSDBA -i "$1" "$DB" 2>&1
  return $?
}

echo "##### create throwaway database $DB"
printf "CREATE DATABASE '%s' USER 'SYSDBA' PAGE_SIZE 8192 DEFAULT CHARACTER SET WIN1252;\nQUIT;\n" "$DB" > "$WORK/create.sql"
if ! "$ISQL" -q -b -user SYSDBA -i "$WORK/create.sql" 2>&1; then
  echo "CREATE DATABASE FAILED (embedded access may need SYSDBA password or sudo)"
  rm -rf "$WORK"
  exit 2
fi

status=0
for f in "$HERE"/database/0*.sql "$@"; do
  if ! run_sql "$f"; then
    echo "FAILED: $f"
    status=1
    break
  fi
done

if [ "$status" -eq 0 ]; then
  echo "##### object counts"
  printf "SET HEADING OFF;\nSELECT 'tables=' || COUNT(*) FROM RDB\$RELATIONS WHERE RDB\$SYSTEM_FLAG = 0 AND RDB\$VIEW_BLR IS NULL;\nSELECT 'generators=' || COUNT(*) FROM RDB\$GENERATORS WHERE RDB\$SYSTEM_FLAG = 0;\nSELECT 'indexes=' || COUNT(*) FROM RDB\$INDICES WHERE RDB\$SYSTEM_FLAG = 0;\nQUIT;\n" > "$WORK/count.sql"
  "$ISQL" -q -user SYSDBA -i "$WORK/count.sql" "$DB" 2>&1
fi

rm -rf "$WORK"
exit $status
