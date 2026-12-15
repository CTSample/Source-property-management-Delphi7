# Architecture

```text
VCL TMainForm
  -> TNsDatabase (IBX)
  -> Firebird stored procedures
  -> tables, constraints, transactions, audit
```

No application server or remote HTTP service is used. Each mutating stored
procedure takes a session token and calls `SP_AUTHZ` before changing data.
The UI calls procedures only; it does not implement authorization or money rules
as the trusted boundary.

## Main modules

| Area | Artifact | Responsibility |
|---|---|---|
| UI shell | `src/NsDesktop.pas` | login, navigation, grids, search, actions |
| Database boundary | `src/NsDb.pas` | IBX connection, login, sessions, procedure calls |
| Rules | `src/NsRules.pas` | portable rating and validation vectors |
| Crypto | `src/NsCrypto.pas` | PBKDF2-HMAC-SHA1 compatibility implementation |
| Money | `src/NsMoney.pas` | minor-unit integer money |
| Schema | `database/01-schema.sql` | tables, constraints, indexes, generators |
| Procedures | `database/02-07*.sql` | auth, policies, claims, billing, support, jobs |
| Seed | `tools/ns_seed.py` | isolated synthetic database creation |
| Batch | `batch/NsBatch.dpr` | repeatable batch entry point |

