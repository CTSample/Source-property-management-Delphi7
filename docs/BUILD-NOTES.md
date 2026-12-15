# Build notes (working document, kept current during the build)

Project: `PropertyInsurance-Delphi7` — Delphi 7 / VCL / IBX / Firebird 1.5 profile, era 2000-2005.
User choices (asked 2026-12-14): technology **Delphi (VCL)**, era **2000-2005**,
delivery **source-complete, not run** (no Delphi on this machine), data layer **IBX + Firebird 1.5**.

## Architecture decision

Direct client-to-database (era-typical 2-tier thick client). No application server.
**All business rules, authorization, audit and atomic updates live in Firebird stored
procedures** (the trusted boundary). The Delphi client only calls procedures and shows results.

- Every mutating procedure takes a session token as its first parameter and calls
  `SP_AUTHZ(token, action)`. `SP_AUTHZ` checks session expiry, user active, role permission
  (table `ROLE_PERMISSION`) and writes a DENIED audit row itself.
- Mutating procedures return `(OK_FLAG, MSG, ...)` instead of raising, so DENIED/FAILED audit
  rows survive. Unexpected faults raise exceptions, which roll the whole call back.
- Selectable (read) procedures raise `E_ACCESS_DENIED` / `E_SESSION_INVALID`. A raised exception
  rolls back the call, so denied reads are not audited (limitation of this design).
  `CREATE EXCEPTION ... 'text'` is used; the 1.5 page for that statement was not verified.
- Passwords: client fetches salt+iterations (`SP_LOGIN_PARAMS`), computes PBKDF2-HMAC-SHA1
  in Pascal (`NsCrypto`), sends only the hash to `SP_LOGIN`. Password-strength policy is
  therefore enforced client-side only. The hash is password-equivalent on the wire
  (pass-the-hash) - a documented limitation of 2-tier direct database access.
- Money: `BIGINT` minor units (cents) in the database (`D_MONEY`), `TCents` (Int64) in Pascal.
  Chosen over `NUMERIC(18,2)` because NUMERIC scale support on Firebird 1.5 is not verified and
  integer arithmetic avoids float/decimal conversion. Deductibles: 50000/100000/250000/500000 cents.
  Rate factors are integer basis points in `RATING_FACTOR`; the premium is computed in SQL
  (`SP_RATE`) and cross-checked against `NsRules.RatePolicy` by test vectors (see docs/STATUS.md).
- Business date: table `APP_CLOCK.AS_OF_DATE` (seeded 2005-09-30) so sample data is dated
  in the 2005 era. Session expiry and audit times use the real clock.
- Fault injection for rollback tests: `SYS_CONFIG` key `FAULT_INJECT` (empty by default).

## Verification tiers (never mix them up)

1. **Verified by execution, Free Pascal 3.2.2 (not Delphi 7):** pure units `NsMoney`,
   `NsCrypto`, `NsRules` + console tests (`tests/TestCryptoMoney.dpr`, `tests/TestRules.dpr`),
   run with `scripts/run-pure-tests.sh` in WSL Ubuntu 24.04.
2. **Verified by execution, Firebird 3.0.11 (not Firebird 1.5):** schema, procedures, seed,
   SQL tests (`scripts/check-sql-fb3.sh`, `tests/sql/*.sql`).
3. **Statically checked only:** Delphi/IBX/VCL units (`src/NsDb.pas` ... `ui/*.pas`).
4. **Not run:** anything needing Delphi 7, IBX, VCL, Windows XP, Firebird 1.5.

## WSL tooling (this machine)

Ubuntu 24.04 in WSL2: `fp-compiler` 3.2.2, `firebird3.0-server` 3.0.11 (isql-fb). Git Bash
rewrites `/mnt/c/...` unless `MSYS_NO_PATHCONV=1` is set. Run WSL scripts as
`MSYS_NO_PATHCONV=1 wsl -d Ubuntu -u root -- bash /mnt/c/.../script.sh`.

## Firebird 1.5 syntax rules used in SQL (everything else is avoided)

Confirmed in the 1.5.6 release notes: SUBSTRING (constant args), UPPER, CASE/COALESCE/NULLIF,
CURRENT_TIMESTAMP, ROW_COUNT, SQLCODE/GDSCODE, `SELECT FIRST (n) SKIP (m)`, LEAVE, WITH LOCK,
EXECUTE STATEMENT, CREATE OR ALTER (triggers/procedures), `RECREATE`.
**Not in 1.5 (believed absent, not page-verified):** `INSERT ... RETURNING`, `EXECUTE BLOCK`,
derived tables, built-in LOWER/TRIM/CHAR_LENGTH/MOD/ROUND/DATEADD/POSITION.
**Used but NOT page-verified for 1.5** (first real run on 1.5 will settle these): `CREATE EXCEPTION`
with message text, `EXECUTE PROCEDURE ... RETURNING_VALUES`, `CAST(varchar AS BIGINT)`,
`TIMESTAMP + (number / 1440.0)` (fractional-day arithmetic), `NOT LIKE` with `_` wildcards,
`CURRENT_TIMESTAMP`-based comparisons on `NULL`. Unverified against 1.5 pages and flagged in
`docs/RESEARCH-AND-PROFILE.md`: DATE + integer arithmetic, integer `/` truncation in dialect 3,
`CAST(string AS DATE)`, EXTRACT.

## Open items

See `docs/STATUS.md`.
