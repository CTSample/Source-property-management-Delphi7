#!/usr/bin/env python3
"""ns_fb.py - shared helpers for the Northstar demo tools.

Drives Firebird's own isql command-line tool through generated script files, so
it needs no third-party Python packages. Used by ns_seed.py (create, seed,
reset) and by tests/sql/ns_sqltest.py.

SYNTHETIC DEMO ONLY. Every entry point that changes data first checks that the
target is a local file and carries the exact demo marker (see DEMO_MARKER).
Passwords are never taken as arguments and never written to a script file: the
Firebird password, if the server needs one, is read by isql itself from the
ISC_PASSWORD environment variable.

Target: Python 3.8 or later. This tool runs on the operator's machine; it is not
part of the Delphi application.
"""
from __future__ import annotations

import datetime
import hashlib
import os
import re
import secrets
import shutil
import subprocess
import tempfile

DEMO_MARKER = "NORTHSTAR PROPERTY INSURANCE - SYNTHETIC DEMO DATABASE"
LOCAL_HOSTS = ("", "localhost", "127.0.0.1")
PBKDF2_ITERATIONS = 10000
HASH_BYTES = 20
SALT_BYTES = 16

# Lines isql prints when a statement or the connection fails. They are matched at
# the start of a line, so a result value that happens to contain the words (a
# message, a name) cannot trigger them: in LIST mode every value line starts
# with its column name.
ERROR_LINE = re.compile(
    r"^(Statement failed|Use CONNECT or CREATE DATABASE|Unable to complete network request"
    r"|Dynamic SQL Error|SQL error code|Error: )",
    re.MULTILINE,
)

# RFC 6070 test vectors for PBKDF2-HMAC-SHA1 (password "password", salt "salt").
# The Pascal unit NsCrypto is tested against the same published values.
RFC6070 = (
    (1, "0c60c80f961f0e71f3a9b524af6012062fe037a6"),
    (2, "ea6c014dc72d6f8ccd1ed92ace1d41f0d8de8957"),
    (4096, "4b007901b765489abead49d926f721d065a429c1"),
)


class GuardError(Exception):
    """A safety check refused the request. Nothing was changed."""


class IsqlError(Exception):
    """isql reported an error or could not be run."""


# --------------------------------------------------------------------------
# guards
# --------------------------------------------------------------------------

def _is_remote_drive(path: str) -> bool:
    """True if path is on a Windows network drive. Always False elsewhere."""
    if os.name != "nt":
        return False
    import ctypes  # imported here: only meaningful on Windows
    drive = os.path.splitdrive(path)[0] + "\\"
    drive_remote = 4  # DRIVE_REMOTE in the Windows API
    return ctypes.windll.kernel32.GetDriveTypeW(drive) == drive_remote


def check_local(db_path: str, host: str = "") -> None:
    """Refuse anything that is not a local database file on this machine."""
    if host not in LOCAL_HOSTS:
        raise GuardError("host %r is not local; only localhost or 127.0.0.1 is accepted" % host)
    if db_path.startswith(("\\\\", "//")):
        raise GuardError("network paths are refused: %s" % db_path)
    if re.match(r"^[^:/\\]{2,}:", db_path):
        raise GuardError("a host:path connection string is refused; give a local file path "
                         "(and --host localhost if the server needs a network connection)")
    if not os.path.isabs(db_path):
        raise GuardError("the database path must be absolute")
    if "'" in db_path:
        raise GuardError("a quote character in the database path is refused")
    if _is_remote_drive(db_path):
        raise GuardError("the database is on a network drive; refused")


def find_isql(explicit: str | None = None) -> str:
    """Locate Firebird's isql. On Linux the plain name 'isql' is unixODBC's tool,
    so only isql-fb is searched for there unless the operator names the file."""
    if explicit:
        return explicit
    env = os.environ.get("NS_ISQL")
    if env:
        return env
    found = shutil.which("isql-fb")
    if found:
        return found
    if os.name == "nt":
        return shutil.which("isql") or "isql"
    raise GuardError("isql-fb was not found; pass --isql PATH or set NS_ISQL")


# --------------------------------------------------------------------------
# SQL text helpers
# --------------------------------------------------------------------------

def lit(value) -> str:
    """Render a Python value as a SQL literal. ASCII only; quotes are doubled."""
    if value is None:
        return "NULL"
    if isinstance(value, bool):
        raise TypeError("booleans are not used in these scripts")
    if isinstance(value, int):
        return str(value)
    if isinstance(value, (datetime.date, datetime.datetime)):
        return "'%s'" % value.strftime("%Y-%m-%d")
    text = str(value)
    text.encode("ascii")  # raises UnicodeEncodeError on anything else
    return "'" + text.replace("'", "''") + "'"


def parse_list_output(text: str) -> list:
    """Parse isql 'SET LIST ON' output into a list of {COLUMN: value} rows.
    A blank line ends a row. A SQL NULL shows as the text <null>; it is returned
    as None."""
    rows, current = [], {}
    for line in text.splitlines():
        if not line.strip():
            if current:
                rows.append(current)
                current = {}
            continue
        match = re.match(r"^(\S+)\s*(.*)$", line.rstrip("\r\n"))
        if not match:
            continue
        value = match.group(2).rstrip()   # CHAR columns come padded with blanks
        if match.group(1) == "MARK":
            # A MARK line always starts a new group, whether or not isql put a
            # blank line after the previous row.
            if current:
                rows.append(current)
                current = {}
            rows.append({"MARK": value})
            continue
        key = match.group(1)
        if key in current:
            # The same column again means a new row began without a blank line.
            rows.append(current)
            current = {}
        current[key] = None if value == "<null>" else value
    if current:
        rows.append(current)
    return rows


def group_by_marks(rows: list) -> dict:
    """Group rows under the MARK row that precedes them: {'#3': [row, ...]}."""
    groups, key = {}, None
    for row in rows:
        if "MARK" in row and len(row) == 1:
            key = row["MARK"]
            groups[key] = []
        elif key is not None:
            groups[key].append(row)
    return groups


# --------------------------------------------------------------------------
# running isql
# --------------------------------------------------------------------------

class Isql:
    """One local demo database reached through isql."""

    def __init__(self, isql_exe: str, db_path: str, host: str = "",
                 user: str = "SYSDBA", timeout: int = 600, bail: bool = True):
        db_path = os.path.abspath(db_path)
        check_local(db_path, host)
        self.exe = isql_exe
        self.db_path = db_path
        self.host = host
        self.user = user
        self.timeout = timeout
        # -b stops a script at its first error. Firebird 1.5's isql may not know
        # the switch (not confirmed); then pass --no-bail and rely on the output scan.
        self.bail = bail

    @property
    def connect_string(self) -> str:
        return self.db_path if not self.host else "%s:%s" % (self.host, self.db_path)

    def _run_file(self, script_path: str, with_database: bool) -> str:
        cmd = [self.exe, "-q"]
        if self.bail:
            cmd.append("-b")
        cmd += ["-user", self.user, "-i", script_path]
        if with_database:
            cmd.append(self.connect_string)
        try:
            done = subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                  stderr=subprocess.STDOUT, timeout=self.timeout, check=False)
        except FileNotFoundError as exc:
            raise IsqlError("cannot run isql (%s): %s" % (self.exe, exc)) from exc
        except subprocess.TimeoutExpired as exc:
            raise IsqlError("isql did not finish within %d seconds" % self.timeout) from exc
        out = done.stdout.decode("latin-1", errors="replace").replace("\x00", "")
        if ERROR_LINE.search(out):
            raise IsqlError(out.strip()[-1500:])
        if done.returncode != 0:
            raise IsqlError("isql exited with code %d\n%s" % (done.returncode, out.strip()[-1500:]))
        return out

    def run(self, script: str) -> str:
        """Run SQL text against the database and return isql's output."""
        script.encode("ascii")
        tmp = tempfile.mkdtemp(prefix="ns_isql_")
        try:
            path = os.path.join(tmp, "script.sql")
            with open(path, "w", encoding="ascii", newline="\n") as handle:
                handle.write(script)
            return self._run_file(path, True)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def run_file(self, sql_path: str) -> str:
        """Run an existing .sql file (schema, procedures, reference data)."""
        return self._run_file(sql_path, True)

    def create_database(self) -> None:
        """Create an empty database file. Refuses to touch an existing file."""
        if os.path.exists(self.db_path):
            raise GuardError("%s already exists; refusing to create over it" % self.db_path)
        if not self.db_path.lower().endswith(".fdb"):
            raise GuardError("a demo database file must end in .fdb")
        # SET SQL DIALECT 3 must come BEFORE CREATE DATABASE: isql creates the file
        # with the dialect it is running in, and Firebird 1.5's isql starts in
        # dialect 1, where BIGINT is not available.
        script = ("SET SQL DIALECT 3;\n"
                  "CREATE DATABASE '%s' USER '%s' PAGE_SIZE 8192 DEFAULT CHARACTER SET WIN1252;\n"
                  "COMMIT;\n" % (self.connect_string, self.user))
        tmp = tempfile.mkdtemp(prefix="ns_isql_")
        try:
            path = os.path.join(tmp, "create.sql")
            with open(path, "w", encoding="ascii", newline="\n") as handle:
                handle.write(script)
            self._run_file(path, False)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def query(self, sql: str) -> list:
        """Run one SELECT and return its rows as dictionaries."""
        out = self.run("SET LIST ON;\n%s\n" % sql.rstrip().rstrip(";") + ";\n")
        return parse_list_output(out)

    def scalar(self, sql: str, column: str):
        rows = self.query(sql)
        return rows[0].get(column) if rows else None


class Calls:
    """A numbered batch of stored-procedure calls run in one isql process.
    Each call is its own transaction (COMMIT after it), like the Delphi client."""

    def __init__(self) -> None:
        self.parts = ["SET LIST ON;"]
        self.items = []
        self.refused = []   # filled by run(): "call n (proc): message"

    def _mark(self) -> int:
        number = len(self.items) + 1
        self.parts.append("SELECT '#%d' AS MARK FROM RDB$DATABASE;" % number)
        return number

    def add(self, proc: str, *args, must_ok: bool = True) -> int:
        """EXECUTE PROCEDURE with its own commit. The procedure must return
        OK_FLAG and MSG; with must_ok a result other than 1 raises in run()."""
        number = self._mark()
        self.parts.append("EXECUTE PROCEDURE %s(%s);" % (proc, ", ".join(lit(a) for a in args)))
        self.parts.append("COMMIT;")
        self.items.append((proc, must_ok, "exec"))
        return number

    def add_quiet(self, proc: str, *args) -> int:
        """EXECUTE PROCEDURE for a procedure that returns nothing."""
        number = self._mark()
        self.parts.append("EXECUTE PROCEDURE %s(%s);" % (proc, ", ".join(lit(a) for a in args)))
        self.parts.append("COMMIT;")
        self.items.append((proc, False, "none"))
        return number

    def add_select(self, proc: str, *args) -> int:
        """SELECT * FROM a selectable procedure; its result is a list of rows."""
        number = self._mark()
        self.parts.append("SELECT * FROM %s(%s);" % (proc, ", ".join(lit(a) for a in args)))
        self.parts.append("COMMIT;")
        self.items.append((proc, False, "select"))
        return number

    def __len__(self) -> int:
        return len(self.items)

    def run(self, isql: Isql, strict: bool = True) -> list:
        """Run the batch. Returns one result per call: a dict for add(), an empty
        dict for add_quiet(), a list of dicts for add_select(). A call added with
        must_ok=True whose OK_FLAG is not 1 is listed in self.refused; with
        strict=True it also raises IsqlError naming the call and the procedure's
        message. Note that the whole batch has already run by then: the
        procedures that were accepted have committed."""
        self.refused = []
        if not self.items:
            return []
        out = isql.run("\n".join(self.parts) + "\n")
        groups = group_by_marks(parse_list_output(out))
        results = []
        refused = []
        for number, (proc, must_ok, kind) in enumerate(self.items, 1):
            rows = groups.get("#%d" % number, [])
            if kind == "none":
                results.append({})
            elif kind == "select":
                results.append(rows)
            else:
                if not rows:
                    raise IsqlError("call %d (%s) returned no row" % (number, proc))
                res = rows[0]
                if must_ok and res.get("OK_FLAG") != "1":
                    refused.append("call %d (%s): %s" % (number, proc, res.get("MSG")))
                results.append(res)
        self.refused = refused
        if refused and strict:
            raise IsqlError("%d call(s) were refused (calls accepted in the same batch are "
                            "committed):\n  %s" % (len(refused), "\n  ".join(refused[:10])))
        return results


# --------------------------------------------------------------------------
# demo marker and emptiness checks
# --------------------------------------------------------------------------

def read_marker(isql: Isql):
    """Return the DEMO_MARKER stored in the database, or None if it has none or
    the table does not exist."""
    try:
        rows = isql.query("SELECT CFG_VALUE FROM SYS_CONFIG WHERE CFG_KEY = 'DEMO_MARKER'")
    except IsqlError:
        return None
    return rows[0].get("CFG_VALUE") if rows else None


def require_demo_marker(isql: Isql) -> None:
    """Refuse unless the database carries exactly the demo marker."""
    found = read_marker(isql)
    if found != DEMO_MARKER:
        raise GuardError("%s is not the labelled demo database (marker found: %r)"
                         % (isql.db_path, found))


def table_count(isql: Isql, table: str) -> int:
    value = isql.scalar("SELECT COUNT(*) AS N FROM %s" % table, "N")
    return int(value or 0)


def table_counts(isql: Isql, tables) -> dict:
    """Row counts for several tables in one isql run. Table names must be plain
    upper-case identifiers (they come from constants, never from input)."""
    parts = ["SET LIST ON;"]
    for table in tables:
        if not re.fullmatch(r"[A-Z][A-Z_0-9]*", table):
            raise ValueError("not a plain table name: %r" % table)
        parts.append("SELECT '#%s' AS MARK FROM RDB$DATABASE;" % table)
        parts.append("SELECT COUNT(*) AS N FROM %s;" % table)
    groups = group_by_marks(parse_list_output(isql.run("\n".join(parts) + "\n")))
    counts = {}
    for table in tables:
        rows = groups.get("#" + table)
        if not rows:
            raise IsqlError("no count came back for table %s" % table)
        counts[table] = int(rows[0]["N"])
    return counts


# The scripts that build a demo database, in order.
SQL_FILES = ("01-schema.sql", "02-core.sql", "03-policy.sql", "04-claims.sql",
             "05-billing.sql", "06-support.sql", "07-batch.sql", "08-reference.sql")


def default_sql_dir() -> str:
    return os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)),
                                         "..", "database"))


def build_schema(isql: Isql, sql_dir: str) -> None:
    """Create a NEW empty database and load schema, procedures and reference data.
    create_database() refuses a file that already exists, so this can never
    overwrite an existing database."""
    # Read every script first (nothing is created if one is missing or not ASCII),
    # then load them all in ONE isql run: one process instead of eight.
    parts = []
    for name in SQL_FILES:
        path = os.path.join(sql_dir, name)
        if not os.path.isfile(path):
            raise GuardError("missing script %s in %s" % (name, sql_dir))
        try:
            with open(path, "r", encoding="ascii") as handle:
                parts.append(handle.read())
        except UnicodeDecodeError as exc:
            raise GuardError("%s is not plain ASCII: %s" % (name, exc)) from exc
    isql.create_database()
    isql.run("\n".join(parts) + "\n")
    require_demo_marker(isql)


def require_unseeded(isql: Isql) -> None:
    """Refuse a seed target that already holds data."""
    counts = table_counts(isql, ("APP_USER", "CUSTOMER", "PROPERTY", "POLICY", "CLAIM",
                                 "INVOICE", "AUDIT_LOG", "ROLE_PERMISSION", "APP_CLOCK"))
    for table in ("APP_USER", "CUSTOMER", "PROPERTY", "POLICY", "CLAIM", "INVOICE", "AUDIT_LOG"):
        if counts[table]:
            raise GuardError("%s already holds %d row(s); refusing to seed it" % (table, counts[table]))
    if counts["ROLE_PERMISSION"] == 0 or counts["APP_CLOCK"] == 0:
        raise GuardError("the reference data (database/08-reference.sql) has not been loaded")


# --------------------------------------------------------------------------
# passwords
# --------------------------------------------------------------------------

def derive_hash_hex(password: str, salt_hex: str, iterations: int = PBKDF2_ITERATIONS) -> str:
    """PBKDF2-HMAC-SHA1 exactly as NsCrypto.DeriveStoredHash: the password bytes
    as the key, the raw bytes of the decoded hex salt, a 20-byte result."""
    return hashlib.pbkdf2_hmac("sha1", password.encode("ascii"), bytes.fromhex(salt_hex),
                               iterations, HASH_BYTES).hex()


def selftest_pbkdf2() -> None:
    """Check this machine's PBKDF2 against the published RFC 6070 vectors."""
    for iterations, expected in RFC6070:
        got = hashlib.pbkdf2_hmac("sha1", b"password", b"salt", iterations, HASH_BYTES).hex()
        if got != expected:
            raise GuardError("PBKDF2 self-test failed for %d iterations" % iterations)


PASSWORD_ALPHABET = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789"


def generate_password(length: int = 16) -> str:
    """A random password with at least one letter and one digit."""
    while True:
        text = "".join(secrets.choice(PASSWORD_ALPHABET) for _ in range(length))
        if any(c.isdigit() for c in text) and any(c.isalpha() for c in text):
            return text


def new_salt_hex() -> str:
    return secrets.token_hex(SALT_BYTES)


def new_token() -> str:
    """A session token: exactly 32 characters, as SP_LOGIN requires."""
    return secrets.token_hex(16)
