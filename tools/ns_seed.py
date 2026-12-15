#!/usr/bin/env python3
"""ns_seed.py - create, seed, check and reset the Northstar synthetic demo database.

SYNTHETIC DEMO ONLY. Every name, address, amount and date this tool writes is
made up. It works only on a LOCAL database file that this tool creates (or that
already carries the exact demo marker), through Firebird's own isql.

  create-demo  make a NEW database file, load the schema, procedures and reference
               data (database/01..08), create the demo users, then seed business
               data by calling the stored procedures as real signed-in users.
  check        read-only: show the marker and the row counts of a demo database.
  reset        delete the named demo file and build and seed a new one. It needs the
               typed phrase  DELETE DEMO DATABASE <file name>  and refuses any
               database without the exact demo marker.

Rules this tool follows (also in docs/OPERATIONS.md):
  * it never opens an existing database for seeding: create-demo refuses a file that
    already exists, and a seed target that already holds data;
  * the Firebird password, if needed, is read by isql from ISC_PASSWORD;
  * demo user passwords are generated at random, shown once on stderr, and never
    written to a file or to a script (only salted PBKDF2 hashes are stored);
  * all business data goes through the stored procedures, so the same rules,
    authorisation and audit rows apply as for the Delphi client.

Python 3.8 or later. This tool runs on the operator's machine; it is not part of
the Delphi application.
"""
from __future__ import annotations

import argparse
import datetime
import os
import random
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ns_fb import (  # noqa: E402
    Calls, GuardError, Isql, IsqlError, PBKDF2_ITERATIONS, build_schema, default_sql_dir,
    derive_hash_hex, find_isql, generate_password, group_by_marks, lit, new_salt_hex,
    new_token, parse_list_output, read_marker, require_demo_marker, require_unseeded,
    selftest_pbkdf2, table_counts,
)

D = datetime.date
DAY = datetime.timedelta(days=1)
AS_OF = D(2005, 9, 30)          # the business date stored in APP_CLOCK by 08-reference.sql

ALL_TABLES = (
    "SYS_CONFIG", "APP_USER", "CUSTOMER", "PROPERTY", "POLICY", "ENDORSEMENT", "UW_REFERRAL",
    "CLAIM", "CLAIM_PAYMENT", "CLAIM_RECOVERY", "INVOICE", "PAYMENT", "PAYMENT_PLAN", "REFUND",
    "COMMISSION", "TREATY", "CESSION", "MORATORIUM", "DOCUMENT", "WORK_TASK", "NOTIFICATION",
    "APP_SESSION", "ROLE_PERMISSION", "APP_CLOCK", "RATING_FACTOR", "CLAIM_NOTE", "AUDIT_LOG",
    "BATCH_LOG",
)
OPERATIONAL_TABLES = (
    "CUSTOMER", "PROPERTY", "POLICY", "ENDORSEMENT", "UW_REFERRAL", "CLAIM", "CLAIM_PAYMENT",
    "CLAIM_RECOVERY", "CLAIM_NOTE", "INVOICE", "PAYMENT", "PAYMENT_PLAN", "REFUND", "COMMISSION",
    "CESSION", "DOCUMENT", "WORK_TASK", "NOTIFICATION",
)

# Targets from the project brief. They are targets, not results: the real numbers
# are printed from the database after a run.
TARGETS = {"CUSTOMER": 100, "POLICY": 150, "APP_USER": 10}
TARGET_OPERATIONAL_RECORDS = 500

USER_ROWS = (
    (1, "admin", "Avery Admin (demo)", "ADMIN"),
    (2, "uwriter1", "Una Underwood (demo)", "UNDERWRITER"),
    (3, "uwriter2", "Uri Underhill (demo)", "UNDERWRITER"),
    (4, "claims1", "Cora Claymore (demo)", "CLAIMS"),
    (5, "claims2", "Carl Cresswell (demo)", "CLAIMS"),
    (6, "claims3", "Cleo Culpepper (demo)", "CLAIMS"),
    (7, "billing1", "Bea Bramwell (demo)", "BILLING"),
    (8, "agent1", "Ada Ainsley (demo)", "AGENT"),
    (9, "agent2", "Abe Ashford (demo)", "AGENT"),
    (10, "viewer1", "Vera Vance (demo)", "VIEWER"),
    (11, "batch1", "Batch Runner (demo)", "BATCH"),
)

LAST_NAMES = (
    "Alder", "Brightwater", "Calloway", "Dunmore", "Easterly", "Fairbanks", "Galloway", "Hartwell",
    "Ingram", "Jessup", "Kingsley", "Larkspur", "Marlowe", "Northcott", "Oakhurst", "Penhallow",
    "Quillfeather", "Rutherford", "Stanhope", "Thistlewood", "Underhill", "Valence", "Whitcombe",
    "Yardley", "Zeller", "Ashbourne", "Belmont", "Cresswell", "Delacroix", "Ellsworth", "Fenwick",
    "Granger", "Holloway", "Islington", "Jarvis", "Kirkwood", "Lockhart", "Montrose", "Netherby",
    "Ormsby",
)
FIRST_NAMES = (
    "Alma", "Boyd", "Cyrus", "Dora", "Elias", "Fiona", "Gideon", "Hazel", "Isaac", "Joanna",
    "Karl", "Lena", "Milo", "Nora", "Owen", "Petra", "Quinn", "Rosa", "Silas", "Tessa",
    "Ulric", "Vera", "Walt", "Xena", "Yusuf", "Zora", "Arlo", "Bree", "Cole", "Dana",
)
STREETS = ("Maple", "Cedar", "Willow", "Harbor", "Ridge", "Meadow", "Sunset", "Lakeview",
           "Orchard", "Highland", "Birch", "Prairie")
STREET_TYPES = ("St", "Ave", "Ct", "Ln", "Dr")
PLACES = {
    "FL": (("Tampa", "33602"), ("Orlando", "32801"), ("Miami", "33101")),
    "TX": (("Austin", "78701"), ("Dallas", "75201"), ("Houston", "77002")),
    "CA": (("Fresno", "93701"), ("San Diego", "92101")),
    "OH": (("Columbus", "43215"), ("Toledo", "43604")),
    "NY": (("Albany", "12207"), ("Buffalo", "14202")),
    "IL": (("Peoria", "61602"), ("Chicago", "60601")),
    "GA": (("Atlanta", "30303"), ("Savannah", "31401")),
    "WA": (("Spokane", "99201"), ("Tacoma", "98402")),
}
STATE_WEIGHTS = ("FL", "FL", "FL", "TX", "TX", "TX", "CA", "CA", "OH", "OH", "NY", "IL", "GA", "GA", "WA")
CAUSES = {
    "FIRE": "Kitchen fire damaged cabinets and walls (synthetic)",
    "WATER": "Burst pipe flooded the lower floor (synthetic)",
    "WIND": "Storm winds removed roof shingles (synthetic)",
    "THEFT": "Break-in; electronics and tools taken (synthetic)",
    "FLOOD": "Rising water entered the basement (synthetic)",
    "OTHER": "Fallen tree struck the garage (synthetic)",
}
CAUSE_CHOICES = ("WATER", "WATER", "WIND", "WIND", "FIRE", "THEFT", "FLOOD", "OTHER")
DEDUCTIBLES = (50000, 100000, 250000, 500000)
METHODS = ("CHEQUE", "CARD", "BANK")


def referral_level(construction, year, flood, limit) -> bool:
    """Python copy of the referral rules in SP_RATE_CORE, used only to compare with
    what the database answered. The database is the authority."""
    return limit > 100_000_000 or (construction == "FRAME" and year < 1960) \
        or (flood == "A" and limit > 50_000_000)


# --------------------------------------------------------------------------
# users
# --------------------------------------------------------------------------

def make_users() -> dict:
    users = {}
    for uid, name, full, role in USER_ROWS:
        password = generate_password(16)
        while name in password.lower():
            password = generate_password(16)
        salt = new_salt_hex()
        users[name] = {"id": uid, "name": name, "full": full, "role": role, "pw": password,
                       "salt": salt, "hash": derive_hash_hex(password, salt)}
    return users


def insert_users(isql: Isql, users: dict) -> None:
    """Direct INSERT: SP_USER_SAVE needs a signed-in administrator, and none exists
    yet. Only salts and hashes go into the script, never a password."""
    lines = ["SET SQL DIALECT 3;"]
    for u in users.values():
        lines.append(
            "INSERT INTO APP_USER (USER_ID, USERNAME, FULL_NAME, ROLE_CODE, PWD_SALT_HEX, "
            "PWD_HASH_HEX, PWD_ITERATIONS) VALUES (%s, %s, %s, %s, %s, %s, %s);"
            % (lit(u["id"]), lit(u["name"]), lit(u["full"]), lit(u["role"]), lit(u["salt"]),
               lit(u["hash"]), lit(PBKDF2_ITERATIONS)))
    lines.append("SET GENERATOR GEN_USER TO %d;" % len(users))
    lines.append("COMMIT;")
    isql.run("\n".join(lines) + "\n")


# --------------------------------------------------------------------------
# the seed
# --------------------------------------------------------------------------

class Seeder:
    def __init__(self, isql: Isql, rng: random.Random, users: dict, log):
        self.isql, self.rng, self.users, self.log = isql, rng, users, log
        self.cust, self.props, self.claims = [], [], []
        self.expected_refusals = []     # (what, confirmed, message)
        self.notes = []                 # differences worth reporting
        self.phase_seconds = []

    # ----- plumbing -----

    def batch(self, names):
        calls, tokens = Calls(), {}
        for name in names:
            tokens[name] = new_token()
            calls.add("SP_LOGIN", name, self.users[name]["hash"], tokens[name])
        return calls, tokens

    def run(self, title: str, calls: Calls, skip: int = 0) -> list:
        started = time.time()
        results = calls.run(self.isql, strict=False)
        seconds = time.time() - started
        self.phase_seconds.append((title, len(calls), seconds))
        self.log("  %-30s %4d calls %6.1f s  refused: %d" % (title, len(calls), seconds,
                                                            len(calls.refused)))
        if calls.refused:
            raise IsqlError("%s: %d call(s) refused (accepted calls are committed):\n  %s"
                            % (title, len(calls.refused), "\n  ".join(calls.refused[:10])))
        return results[skip:]

    # ----- data generation -----

    def generate(self) -> None:
        rng = self.rng
        combos = [(l, f) for l in LAST_NAMES for f in FIRST_NAMES]
        for i, (last, first) in enumerate(rng.sample(combos, 120)):
            self.cust.append({
                "last": last, "first": first,
                "dob": D(1930, 1, 1) + datetime.timedelta(days=rng.randrange(0, 20000)),
                "email": "%s.%s@example.org" % (first.lower(), last.lower()),
                "phone": "555-01%02d" % (i % 100),
            })
        owners = list(range(len(self.cust)))
        owners += rng.sample(range(len(self.cust)), 30)      # 30 customers own a second property
        for k, ci in enumerate(owners):
            state = rng.choice(STATE_WEIGHTS)
            city, zipcode = rng.choice(PLACES[state])
            construction = rng.choices(("FRAME", "MASONRY", "FIRE_RESISTIVE"), (45, 40, 15))[0]
            year = rng.randrange(1900, 1960) if rng.random() < 0.35 else rng.randrange(1960, 2005)
            flood = "A" if rng.random() < (0.30 if state in ("FL", "TX", "GA") else 0.08) else "X"
            repl = rng.randrange(60, 1600) * 100_000                     # cents: $60k .. $1.6M
            limit = max(5_000_000, min(100_000_000, int(repl * rng.uniform(0.7, 1.0)) // 1_000_000 * 1_000_000))
            self.props.append({
                "ci": ci, "address": "%d %s %s" % (100 + rng.randrange(0, 890), rng.choice(STREETS), rng.choice(STREET_TYPES)),
                "city": city, "state": state, "zip": zipcode, "construction": construction,
                "year": year, "flood": flood, "repl": repl, "limit": limit,
                "deduct": rng.choice(DEDUCTIBLES), "early": False, "k": k,
            })
        # A few large risks: above the referral limit, and ceded to the excess treaty.
        for p in rng.sample(self.props, 8):
            p["limit"] = rng.randrange(110, 400) * 1_000_000
            p["repl"] = int(p["limit"] * rng.uniform(1.0, 1.3))
        # Ten policies whose terms have already ended on the business date: material
        # for the EXPIRATION and OVERDUE batch jobs. Not referral-level, not Florida.
        early_pool = [p for p in self.props if p["state"] != "FL"
                      and not referral_level(p["construction"], p["year"], p["flood"], p["limit"])]
        for p in rng.sample(early_pool, 10):
            p["early"] = True
        for p in self.props:
            if p["early"]:
                start = D(2004, 4, 1) + datetime.timedelta(days=rng.randrange(0, 175))       # to 2004-09-21
            elif p["state"] == "FL":
                # Florida terms must avoid the two moratorium windows in 08-reference.sql
                start = D(2005, 1, 1) + datetime.timedelta(days=rng.randrange(0, 250))       # to 2005-09-07
            else:
                start = D(2004, 11, 1) + datetime.timedelta(days=rng.randrange(0, 305))      # to 2005-09-01
            p["start"] = start
            p["end"] = start + datetime.timedelta(days=365)

    # ----- phases -----

    def phase_customers(self) -> None:
        calls, tok = self.batch(["agent1", "agent2"])
        skip = len(calls)
        for i, c in enumerate(self.cust):
            calls.add("SP_CUSTOMER_SAVE", tok["agent1" if i % 2 == 0 else "agent2"], None,
                      c["last"], c["first"], c["dob"], c["email"], c["phone"])
        for c, res in zip(self.cust, self.run("customers", calls, skip)):
            c["id"] = int(res["OUT_ID"])

    def phase_properties(self) -> None:
        calls, tok = self.batch(["agent1", "agent2"])
        skip = len(calls)
        for k, p in enumerate(self.props):
            c = self.cust[p["ci"]]
            calls.add("SP_PROPERTY_SAVE", tok["agent1" if k % 2 == 0 else "agent2"], None, c["id"],
                      p["address"], p["city"], p["state"], p["zip"], p["construction"], p["year"],
                      p["repl"], p["flood"])
        count = len(self.props)
        for i in range(6):          # exercise the customer update path
            c = self.cust[i]
            calls.add("SP_CUSTOMER_SAVE", tok["agent1"], c["id"], c["last"], c["first"], c["dob"],
                      c["email"], "555-0199")
        results = self.run("properties and 6 updates", calls, skip)
        for p, res in zip(self.props, results[:count]):
            p["id"] = int(res["OUT_ID"])

    def phase_quotes(self) -> None:
        calls, tok = self.batch(["agent1", "agent2", "uwriter1"])
        skip = len(calls)
        for k, p in enumerate(self.props):
            calls.add("SP_QUOTE", tok["agent1" if k % 2 == 0 else "agent2"], p["id"], p["limit"],
                      p["deduct"], p["start"], p["end"])
        referral_slot = calls.add_select("SP_REFERRAL_LIST", tok["uwriter1"], "OPEN")
        results = self.run("quotes and referral list", calls, skip)
        for p, res in zip(self.props, results[:len(self.props)]):
            p["pid"], p["policy_no"], p["status"] = int(res["OUT_POLICY_ID"]), res["OUT_POLICY_NO"], res["OUT_STATUS"]
            predicted = "REFERRED" if referral_level(p["construction"], p["year"], p["flood"], p["limit"]) else "QUOTED"
            if predicted != p["status"]:
                self.notes.append("policy %s: seed predicted %s, the database answered %s"
                                  % (p["policy_no"], predicted, p["status"]))
        self.referral_of = {int(r["POLICY_ID"]): int(r["REFERRAL_ID"]) for r in results[len(self.props)]}
        assert referral_slot == skip + len(self.props) + 1

    def phase_bind(self) -> None:
        rng = self.rng
        calls, tok = self.batch(["uwriter1", "uwriter2"])
        skip = len(calls)
        uw = ("uwriter1", "uwriter2")
        for k, p in enumerate(self.props):
            who = tok[uw[k % 2]]
            if p["status"] == "QUOTED":
                if p["early"] or rng.random() < 0.85:
                    calls.add("SP_BIND", who, p["pid"])
                    p["final"] = "BOUND"
                else:
                    p["final"] = "QUOTED"
            elif p["status"] == "REFERRED":
                approve = rng.random() < 0.70
                calls.add("SP_REFERRAL_DECIDE", who, self.referral_of[p["pid"]],
                          "APPROVED" if approve else "DECLINED",
                          "Reviewed construction, age and limit (synthetic)")
                p["final"] = "BOUND" if approve else "DECLINED"
            else:
                p["final"] = p["status"]
        bound = [p for p in self.props if p["final"] == "BOUND"]
        for p in bound:
            calls.add_select("SP_POLICY_INVOICES", tok["uwriter1"], p["pid"])
        results = self.run("binds, decisions, invoices", calls, skip)
        invoice_results = results[len(results) - len(bound):]
        for p, rows in zip(bound, invoice_results):
            p["invoices"] = [{"id": int(r["INVOICE_ID"]), "due": int(r["AMOUNT_DUE"])} for r in rows]
            if len(p["invoices"]) != 1:
                self.notes.append("policy %s has %d invoice(s) after binding (expected 1)"
                                  % (p["policy_no"], len(p["invoices"])))

    def phase_changes_billing_claims(self) -> None:
        rng = self.rng
        calls, tok = self.batch(["admin", "uwriter1", "uwriter2", "billing1", "claims1", "claims2"])
        skip = len(calls)
        elig = [p for p in self.props if p.get("final") == "BOUND" and not p["early"] and p.get("invoices")]
        rng.shuffle(elig)
        cancel = elig[:10]
        rest = elig[10:]
        cancel_ids = {p["pid"] for p in cancel}

        # cancellations (one is reinstated)
        reasons = ("Insured request", "Non-payment of premium", "Property sold", "Property is vacant")
        for i, p in enumerate(cancel):
            calls.add("SP_CANCEL", tok["uwriter1"], p["pid"], reasons[i % len(reasons)])
        calls.add("SP_REINSTATE", tok["uwriter1"], cancel[0]["pid"], 15000, AS_OF + 10 * DAY)

        # endorsements: not referral-level before or after, limit change of about +10%
        endorsable = [p for p in rest if not referral_level(p["construction"], p["year"], p["flood"], p["limit"])
                      and p["limit"] <= 45_000_000]
        endorse = endorsable[:20]
        endorse_ids = {p["pid"] for p in endorse}
        for i, p in enumerate(endorse):
            new_limit = p["limit"] + max(1_000_000, p["limit"] // 10 // 1_000_000 * 1_000_000)
            new_deduct = DEDUCTIBLES[(DEDUCTIBLES.index(p["deduct"]) + 1) % 4]
            calls.add("SP_ENDORSE", tok["uwriter2" if i % 2 else "uwriter1"], p["pid"], new_limit,
                      new_deduct, AS_OF + 15 * DAY)

        # renewals (not Florida: no moratorium question)
        renew = [p for p in rest if p["pid"] not in endorse_ids and p["state"] != "FL"][:25]
        for i, p in enumerate(renew):
            calls.add("SP_RENEW", tok["uwriter2" if i % 2 else "uwriter1"], p["pid"], p["end"],
                      p["end"] + 365 * DAY)

        # billing: plans, payments, partial payments, refunds
        pool = [p for p in rest]
        rng.shuffle(pool)
        plan_set, full_set, part_set = pool[:15], pool[15:40], pool[40:50]
        for i, p in enumerate(plan_set):
            n = (2, 4, 12)[i % 3]
            calls.add("SP_PLAN_CREATE", tok["billing1"], p["pid"], n)
            first = p["invoices"][0]
            calls.add("SP_PAYMENT_RECORD", tok["billing1"], first["id"], first["due"] // (4 * n),
                      METHODS[i % 3])
        for i, p in enumerate(full_set):
            first = p["invoices"][0]
            calls.add("SP_PAYMENT_RECORD", tok["billing1"], first["id"], first["due"], METHODS[i % 3])
        for i, p in enumerate(part_set):
            first = p["invoices"][0]
            calls.add("SP_PAYMENT_RECORD", tok["billing1"], first["id"], first["due"] * 4 // 10, METHODS[i % 3])
        for i, p in enumerate(full_set[:6]):
            first = p["invoices"][0]
            calls.add("SP_REFUND_ISSUE", tok["billing1"], first["id"], first["due"] // 10,
                      ("Premium recalculated after survey", "Duplicate payment returned")[i % 2])

        # claims: normal ones, plus fraud-hold candidates (early loss, 85% of the limit)
        claim_pool = [p for p in elig if p["pid"] not in cancel_ids and p["start"] <= D(2005, 8, 25)]
        normal = claim_pool[:60]
        used = {p["pid"] for p in normal}
        # not endorsed: an endorsement raises the limit, and 85% of the old limit
        # would then fall under the 80% near-limit rule
        fraud = [p for p in elig if p["pid"] not in cancel_ids and p["pid"] not in used
                 and p["pid"] not in endorse_ids and p["start"] <= D(2005, 9, 5)][:8]
        claim_first = len(calls)
        specs = []
        for i, p in enumerate(normal):
            cause = rng.choice(CAUSE_CHOICES)
            span = (AS_OF - p["start"]).days
            loss = p["start"] + rng.randrange(31, min(300, span) + 1) * DAY
            if rng.random() < 0.4:
                claimed = rng.randrange(800, 5000) * 100                     # up to 4,999.00: no approval needed
            else:
                claimed = max(600_000, int(p["limit"] * rng.uniform(0.03, 0.35)) // 100 * 100)
            specs.append((p, cause, loss, claimed))
        for p in fraud:
            specs.append((p, "THEFT", p["start"] + 15 * DAY, p["limit"] * 85 // 100 // 100 * 100))
        for i, (p, cause, loss, claimed) in enumerate(specs):
            calls.add("SP_CLAIM_FILE", tok["claims1" if i % 2 == 0 else "claims2"], p["pid"], loss,
                      cause, CAUSES[cause], claimed)

        # documents and tasks on customers and policies
        docs = rng.sample(self.props, 24)
        for i, p in enumerate(docs):
            if i % 2 == 0:
                calls.add("SP_DOCUMENT_ADD", tok["uwriter1"], "POLICY", p["pid"], "Declarations summary",
                          "dec-%d.txt" % p["pid"],
                          "Synthetic declarations summary for policy %s. Limit %d cents." % (p["policy_no"], p["limit"]))
            else:
                calls.add("SP_DOCUMENT_ADD", tok["uwriter1"], "CUSTOMER", self.cust[p["ci"]]["id"],
                          "Proof of identity (synthetic)", "id-%d.txt" % self.cust[p["ci"]]["id"],
                          "Synthetic note: identity document sighted. No real document is stored.")
        assignees = [2, 3, 4, 5, 6, 7]
        titles = ("Call insured about survey", "Chase missing signature", "Review loss runs",
                  "Verify roof age", "Send renewal offer")
        creators = ("admin", "uwriter1", "billing1", "claims1")
        for i, p in enumerate(rng.sample(self.props, 20)):
            calls.add("SP_TASK_ADD", tok[creators[i % 4]], titles[i % 5], "POLICY", p["pid"],
                      assignees[i % 6], AS_OF + (5 + 3 * i) * DAY)

        results = self.run("changes, billing, claims, docs", calls, skip)
        # results are aligned with calls after the logins; find the claim-filing slice
        offset = claim_first - skip
        for (p, cause, loss, claimed), res in zip(specs, results[offset:offset + len(specs)]):
            self.claims.append({"id": int(res["OUT_CLAIM_ID"]), "no": res["OUT_CLAIM_NO"],
                                "status": res["OUT_STATUS"], "score": int(res["OUT_SCORE"]),
                                "policy": p, "claimed": claimed, "cause": cause, "paid": 0,
                                "pending": 0, "intended_fraud": p in fraud})
        for c in self.claims:
            want = "FRAUD_HOLD" if c["intended_fraud"] else "OPEN"
            if c["status"] != want:
                self.notes.append("claim %s: expected %s, the database answered %s (score %d)"
                                  % (c["no"], want, c["status"], c["score"]))
        self.counts_planned = {"cancelled": len(cancel), "endorsed": len(endorse), "renewals": len(renew),
                               "plans": len(plan_set), "paid_full": len(full_set), "paid_part": len(part_set)}

    def phase_claim_handling(self) -> None:
        rng = self.rng
        calls, tok = self.batch(["claims1", "claims2", "claims3"])
        skip = len(calls)
        names = ("claims1", "claims2")
        fraud_claims = [c for c in self.claims if c["status"] == "FRAUD_HOLD"]
        for i, c in enumerate(fraud_claims):
            calls.add("SP_CLAIM_NOTE_ADD", tok["claims1"], c["id"], "Fraud scan flagged this claim; documents requested")
            if i % 2 == 0:
                calls.add("SP_CLAIM_STATUS", tok["claims2"], c["id"], "OPEN", "Review cleared after document check")
                c["status"], c["no_pay"] = "OPEN", True
            else:
                calls.add("SP_CLAIM_STATUS", tok["claims2"], c["id"], "DENIED", "Denied after fraud review")
                c["status"] = "DENIED"
        open_claims = [c for c in self.claims if c["status"] == "OPEN" and not c.get("no_pay")]
        for j, c in enumerate(open_claims):
            who = tok[names[j % 2]]
            c["payer"] = names[j % 2]
            if j % 5 != 4:
                calls.add("SP_CLAIM_ASSIGN", who, c["id"], (4, 5, 6)[j % 3])
            if j % 2 == 0:
                calls.add("SP_CLAIM_NOTE_ADD", who, c["id"], "Adjuster inspected the loss; photos on file (synthetic)")
            if j % 10 < 7:
                calls.add("SP_CLAIM_RESERVE", who, c["id"], c["claimed"] * 6 // 10)
            if j % 10 < 6:
                amount = c["claimed"] if c["claimed"] <= 500_000 else c["claimed"] // 2
                if amount > 500_000:
                    c["pending"] = amount
                else:
                    c["paid"] = amount
                calls.add("SP_CLAIM_PAY", who, c["id"], amount, "Indemnity payment (synthetic)")
                if c["paid"] and j % 4 == 0:
                    calls.add("SP_RECOVERY_ADD", who, c["id"], "SALVAGE" if j % 8 == 0 else "SUBROGATION",
                              c["paid"] // 4, "Recovery from third party (synthetic)")
        for i, c in enumerate(rng.sample(self.claims, 15)):
            calls.add("SP_DOCUMENT_ADD", tok["claims1"], "CLAIM", c["id"], "Adjuster report",
                      "adjuster-%d.txt" % c["id"], "Synthetic adjuster report for claim %s." % c["no"])
        calls.add_select("SP_PENDING_APPROVALS", tok["claims3"])
        results = self.run("claim handling", calls, skip)
        self.pending = results[-1]
        self.claim_tokens = tok

    def phase_approvals(self) -> None:
        calls, tok = self.batch(["claims1", "claims2", "claims3"])
        skip = len(calls)
        pending = [{"payment": int(r["PAYMENT_ID"]), "claim": int(r["CLAIM_ID"]), "by": r["RAISED_BY"]}
                   for r in self.pending]
        by_id = {c["id"]: c for c in self.claims}
        keep_pending = pending[-4:]                         # leave a queue for the approval screen
        work = pending[:-4]
        reject, approve = work[:3], work[3:]
        names = ("claims1", "claims2", "claims3")
        for row in reject:
            other = [n for n in names if n != row["by"]][0]
            calls.add("SP_CLAIM_REJECT_PAYMENT", tok[other], row["payment"])
        for row in approve:
            other = [n for n in names if n != row["by"]][0]
            calls.add("SP_CLAIM_APPROVE", tok[other], row["payment"])
        refusal_slot = None
        if keep_pending:
            row = keep_pending[-1]                          # the payer tries to approve their own payment
            refusal_slot = calls.add("SP_CLAIM_APPROVE", tok[row["by"]], row["payment"], must_ok=False)
        settled = 0
        for c in self.claims:
            if c["status"] != "OPEN" or c.get("no_pay"):
                continue
            if c["paid"] and c["paid"] == c["claimed"]:
                calls.add("SP_CLAIM_STATUS", tok["claims1"], c["id"], "SETTLED", "Paid in full")
                settled += 1
                if settled % 2 == 0:
                    calls.add("SP_CLAIM_STATUS", tok["claims1"], c["id"], "CLOSED", "Closed after final payment")
        approved_claims = {row["claim"] for row in approve}
        for k, claim_id in enumerate(sorted(approved_claims)):
            c = by_id[claim_id]
            if k % 2 == 0 and c["status"] == "OPEN":
                calls.add("SP_CLAIM_STATUS", tok["claims2"], c["id"], "SETTLED", "Settled after approved payment")
        results = self.run("approvals and claim status", calls, skip)
        if refusal_slot is not None:
            res = results[refusal_slot - 1 - skip]
            self.expected_refusals.append(("payer approves own claim payment", res.get("OK_FLAG") == "0", res.get("MSG")))
        self.pending_left = len(keep_pending)

    # ----- verification -----

    def verify(self) -> list:
        """Invariants read back from the database. Each is (name, ok, detail)."""
        queries = (
            ("claim paid total equals PAID payments",
             "SELECT (SELECT COALESCE(SUM(PAID_AMOUNT), 0) FROM CLAIM) AS A, "
             "(SELECT COALESCE(SUM(AMOUNT), 0) FROM CLAIM_PAYMENT WHERE STATUS = 'PAID') AS B FROM RDB$DATABASE"),
            ("invoice paid total equals payments",
             "SELECT (SELECT COALESCE(SUM(AMOUNT_PAID), 0) FROM INVOICE) AS A, "
             "(SELECT COALESCE(SUM(AMOUNT), 0) FROM PAYMENT) AS B FROM RDB$DATABASE"),
            ("no invoice is overpaid",
             "SELECT (SELECT COUNT(*) FROM INVOICE WHERE AMOUNT_PAID > AMOUNT_DUE) AS A, 0 AS B FROM RDB$DATABASE"),
            ("no claim is paid above its claimed amount",
             "SELECT (SELECT COUNT(*) FROM CLAIM WHERE PAID_AMOUNT > CLAIMED_AMOUNT) AS A, 0 AS B FROM RDB$DATABASE"),
            ("every bound policy has an invoice",
             "SELECT (SELECT COUNT(*) FROM POLICY WHERE BOUND_AT IS NOT NULL) AS A, "
             "(SELECT COUNT(DISTINCT POLICY_ID) FROM INVOICE) AS B FROM RDB$DATABASE"),
            ("every BOUND policy has a commission",
             "SELECT (SELECT COUNT(*) FROM POLICY P WHERE P.BOUND_AT IS NOT NULL) AS A, "
             "(SELECT COUNT(DISTINCT POLICY_ID) FROM COMMISSION) AS B FROM RDB$DATABASE"),
        )
        script = ["SET LIST ON;"]
        for i, (_, sql) in enumerate(queries):
            script.append("SELECT '#%d' AS MARK FROM RDB$DATABASE;" % i)
            script.append(sql + ";")
        groups = group_by_marks(parse_list_output(self.isql.run("\n".join(script) + "\n")))
        out = []
        for i, (name, _) in enumerate(queries):
            rows = groups.get("#%d" % i)
            if not rows:
                out.append((name, False, "no answer"))
                continue
            a, b = int(rows[0]["A"]), int(rows[0]["B"])
            out.append((name, a == b, "%d vs %d" % (a, b)))
        return out


# --------------------------------------------------------------------------
# commands
# --------------------------------------------------------------------------

def seed_database(isql: Isql, rng_seed: int, log) -> tuple:
    """Seed a freshly built, empty demo database. Returns (Seeder, users)."""
    require_demo_marker(isql)
    require_unseeded(isql)
    users = make_users()
    insert_users(isql, users)
    seeder = Seeder(isql, random.Random(rng_seed), users, log)
    seeder.generate()
    seeder.phase_customers()
    seeder.phase_properties()
    seeder.phase_quotes()
    seeder.phase_bind()
    seeder.phase_changes_billing_claims()
    seeder.phase_claim_handling()
    seeder.phase_approvals()
    return seeder, users


def report(isql: Isql, seeder, log) -> bool:
    """Print real counts and checks read from the database. True if all is as targeted."""
    counts = table_counts(isql, ALL_TABLES)
    log("row counts (read from the database after the run):")
    for table in ALL_TABLES:
        log("  %-16s %6d" % (table, counts[table]))
    operational = sum(counts[t] for t in OPERATIONAL_TABLES)
    log("operational records (%d tables, audit log excluded): %d" % (len(OPERATIONAL_TABLES), operational))
    ok = True
    for table, want in TARGETS.items():
        met = counts[table] >= want
        ok = ok and met
        log("  target %-10s >= %4d : %s (%d)" % (table, want, "met" if met else "NOT MET", counts[table]))
    met = operational >= TARGET_OPERATIONAL_RECORDS
    ok = ok and met
    log("  target operational >= %d : %s (%d)" % (TARGET_OPERATIONAL_RECORDS, "met" if met else "NOT MET", operational))
    if seeder is not None:
        log("invariants:")
        for name, good, detail in seeder.verify():
            ok = ok and good
            log("  %-46s %s (%s)" % (name, "ok" if good else "FAILED", detail))
        for what, confirmed, msg in seeder.expected_refusals:
            ok = ok and confirmed
            log("expected refusal: %s -> %s (%s)" % (what, "refused" if confirmed else "NOT REFUSED", msg))
        for note in seeder.notes:
            log("note: " + note)
    return ok


def make_isql(args) -> Isql:
    return Isql(find_isql(args.isql), os.path.abspath(args.db), host=args.host or "",
                bail=not args.no_bail, timeout=args.timeout)


def cmd_create(args, log) -> int:
    isql = make_isql(args)
    selftest_pbkdf2()
    started = time.time()
    log("building a new demo database: %s" % isql.db_path)
    build_schema(isql, args.sql_dir or default_sql_dir())
    log("  schema, procedures and reference data loaded (%.1f s)" % (time.time() - started))
    seeder, users = seed_database(isql, args.seed, log)
    ok = report(isql, seeder, log)
    log("total %.1f s" % (time.time() - started))
    if not args.no_passwords:
        sys.stderr.write("\nDemo logins (generated now; shown once; not stored anywhere):\n")
        for u in users.values():
            sys.stderr.write("  %-9s %-12s %s\n" % (u["name"], u["role"], u["pw"]))
        sys.stderr.flush()
    return 0 if ok else 3


def cmd_check(args, log) -> int:
    isql = make_isql(args)
    require_demo_marker(isql)
    log("marker ok: %s" % read_marker(isql))
    report(isql, None, log)
    return 0


def cmd_reset(args, log) -> int:
    isql = make_isql(args)
    base = os.path.basename(isql.db_path)
    if not os.path.isfile(isql.db_path):
        raise GuardError("%s does not exist; use create-demo" % isql.db_path)
    if not base.lower().endswith(".fdb"):
        raise GuardError("only a .fdb file is reset")
    require_demo_marker(isql)
    phrase = "DELETE DEMO DATABASE " + base
    typed = args.phrase
    if typed is None:
        if not sys.stdin.isatty():
            raise GuardError("no terminal to type the phrase on; pass --phrase \"%s\"" % phrase)
        typed = input("This DELETES %s. Type exactly  %s  to continue: " % (isql.db_path, phrase))
    if typed != phrase:
        raise GuardError("the phrase does not match; nothing was deleted")
    os.remove(isql.db_path)
    log("deleted %s" % isql.db_path)
    return cmd_create(args, log)


def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="Northstar synthetic demo database: create, check, reset.")
    ap.add_argument("command", choices=("create-demo", "check", "reset"))
    ap.add_argument("--db", required=True, help="absolute path of the LOCAL demo .fdb file")
    ap.add_argument("--isql", help="path of Firebird's isql (else NS_ISQL, else isql-fb on PATH)")
    ap.add_argument("--host", default="", help="localhost or 127.0.0.1 only")
    ap.add_argument("--sql-dir", help="folder holding database/01..08 (default: ../database)")
    ap.add_argument("--seed", type=int, default=20050930, help="random seed for the synthetic data")
    ap.add_argument("--timeout", type=int, default=600, help="seconds allowed for one isql run")
    ap.add_argument("--no-bail", action="store_true", help="do not pass -b to isql (older isql)")
    ap.add_argument("--no-passwords", action="store_true", help="do not print the generated demo passwords")
    ap.add_argument("--phrase", help="the confirmation phrase for reset (else typed on the terminal)")
    args = ap.parse_args(argv)

    def log(text):
        try:
            sys.stdout.write(text + "\n")
            sys.stdout.flush()
        except BrokenPipeError:      # the reader (for example `head`) went away
            pass

    try:
        if args.command == "create-demo":
            return cmd_create(args, log)
        if args.command == "check":
            return cmd_check(args, log)
        return cmd_reset(args, log)
    except GuardError as exc:
        sys.stderr.write("REFUSED: %s\n" % exc)
        return 2
    except IsqlError as exc:
        sys.stderr.write("FAILED: %s\n" % exc)
        return 1


if __name__ == "__main__":
    sys.exit(main())
