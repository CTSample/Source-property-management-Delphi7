"""Static check: inside SELECT/INSERT/UPDATE/DELETE statements in the SQL
procedure files, PSQL variables and parameters (names starting P_ or V_) must
carry the ':' prefix, which Firebird 1.5 requires. Firebird 3 is more lenient,
so a clean run on 3.0 does not prove this. Usage: python -I check-psql-colons.py FILE..."""
import re, sys

STMT = re.compile(r"^\s*(?:FOR\s+)?(SELECT|INSERT|UPDATE|DELETE)\b", re.I)
IDENT = re.compile(r"(?<![:\w])((?:P|V)_[A-Z0-9_]+)\b")

def strip_quotes_comments(t):
    t = re.sub(r"/\*.*?\*/", lambda m: re.sub(r"[^\n]", " ", m.group(0)), t, flags=re.S)
    return re.sub(r"'[^']*'", lambda m: "'" + " " * (len(m.group(0)) - 2) + "'", t)

bad = 0
for fn in sys.argv[1:]:
    raw = open(fn, encoding="utf-8").read()
    t = strip_quotes_comments(raw)
    pos = 0
    for piece in t.split(";"):
        start = pos
        pos += len(piece) + 1
        # a piece may begin with BEGIN/END/IF text; look at each line start for a statement
        m = re.search(r"(?:^|\n)\s*(?:IF\b[^\n]*\bTHEN\s*)?(?:FOR\s+)?(SELECT|INSERT|UPDATE|DELETE)\b", piece, re.I)
        if not m:
            continue
        sql = piece[m.start(1):]
        # FOR SELECT ... DO: cut at DO so loop-body statements are checked on their own
        sql = re.split(r"\bDO\b", sql, maxsplit=1)[0] if re.match(r"SELECT", sql, re.I) and re.search(r"\bDO\b", sql) else sql
        for im in IDENT.finditer(sql):
            line = raw[: start + piece.index(sql) + im.start()].count("\n") + 1
            print("%s:%d: '%s' without ':'" % (fn, line, im.group(1)))
            bad += 1
print("check-psql-colons: %d finding(s) in %d file(s)" % (bad, len(sys.argv) - 1))
sys.exit(1 if bad else 0)
