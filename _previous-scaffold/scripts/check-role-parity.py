#!/usr/bin/env python3
"""check-role-parity.py - static check that the Pascal permission table and the
SQL grants list the same role/action pairs.

Reads database/08-reference.sql (INSERT INTO ROLE_PERMISSION ...) and the
PermissionTable constant in src/NsRules.pas, then compares them as sets and
as ordered lists. It also checks that every action the stored procedures ask
for (SP_AUTHZ / SP_REQUIRE calls in database/*.sql) is granted to some role
and that every ACT_* constant in NsRules.pas appears in the SQL.

Usage:  python -I scripts/check-role-parity.py
Exit code 0 = no difference, 1 = differences printed.
This is a text comparison ("Statically checked"); it runs nothing.
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, ".."))


def read(*parts):
    with open(os.path.join(ROOT, *parts), "r", encoding="ascii") as handle:
        return handle.read()


def sql_pairs():
    text = read("database", "08-reference.sql")
    found = re.findall(
        r"INSERT INTO ROLE_PERMISSION \(ROLE_CODE, ACTION_CODE\) VALUES \('([A-Z_]+)', '([A-Z_]+)'\);", text)
    return ["%s/%s" % pair for pair in found]


def pascal_pairs():
    text = read("src", "NsRules.pas")
    block = re.search(r"PermissionTable: array\[[^\]]*\] of string = \((.*?)\n  \);", text, re.S)
    if not block:
        raise SystemExit("could not find PermissionTable in src/NsRules.pas")
    body = re.sub(r"\{[^}]*\}", "", block.group(1))
    return re.findall(r"'([A-Z_]+/[A-Z_]+)'", body)


def pascal_action_constants():
    text = read("src", "NsRules.pas")
    return sorted(set(re.findall(r"ACT_[A-Z_]+\s*=\s*'([A-Z_]+)';", text)))


def sql_requested_actions():
    actions = set()
    for name in sorted(os.listdir(os.path.join(ROOT, "database"))):
        if not name.endswith(".sql"):
            continue
        text = read("database", name)
        actions.update(re.findall(r"SP_(?:AUTHZ|REQUIRE)\(:P_TOKEN, '([A-Z_]+)'\)", text))
    return sorted(actions)


def main():
    problems = []
    sql, pas = sql_pairs(), pascal_pairs()
    print("SQL grants: %d   Pascal table: %d" % (len(sql), len(pas)))
    for pair in sorted(set(sql) - set(pas)):
        problems.append("in SQL but not in NsRules.PermissionTable: " + pair)
    for pair in sorted(set(pas) - set(sql)):
        problems.append("in NsRules.PermissionTable but not in SQL: " + pair)
    if len(set(sql)) != len(sql):
        problems.append("duplicate grant in 08-reference.sql")
    if len(set(pas)) != len(pas):
        problems.append("duplicate entry in NsRules.PermissionTable")
    if not problems and sql != pas:
        problems.append("same pairs, different order (keep the same order so a diff stays readable)")

    granted = {pair.split("/")[1] for pair in sql}
    requested = sql_requested_actions()
    print("actions requested by stored procedures: %d (%s)" % (len(requested), ", ".join(requested)))
    for action in requested:
        if action not in granted:
            problems.append("a procedure asks for %s but no role is granted it" % action)
    consts = pascal_action_constants()
    for action in sorted(granted - set(consts)):
        problems.append("granted in SQL but no ACT_ constant in NsRules.pas: " + action)
    for action in sorted(set(consts) - granted):
        problems.append("ACT_ constant with no grant in SQL: " + action)

    count = re.search(r"PERMISSION_COUNT\s*=\s*(\d+);", read("src", "NsRules.pas"))
    if not count or int(count.group(1)) != len(pas):
        problems.append("PERMISSION_COUNT (%s) does not equal the number of table entries (%d)"
                        % (count.group(1) if count else "missing", len(pas)))

    if problems:
        for line in problems:
            print("DIFFERENCE: " + line)
        print("%d difference(s)" % len(problems))
        return 1
    print("no differences")
    return 0


if __name__ == "__main__":
    sys.exit(main())
