# Delivery Status

**Project state: source-complete, not run.**

## Verified by execution

| Check | Result |
|---|---|
| Free Pascal 3.2.2 compile and run `TestCryptoMoney.dpr` | 45 passed, 0 failed |
| Free Pascal 3.2.2 compile and run `TestRules.dpr` | 112 passed, 0 failed |
| Firebird 3.0.11 schema/procedure apply | 28 tables, 23 generators, 92 indexes |
| Firebird 3.0.11 isolated seed | 11 users, 120 customers, 150 properties, 175 policies, 1435 operational records |
| Seed check and invariants | Passed |

## Statically checked

VCL, IBX, and Delphi project files were read and assembled, but no Delphi
compiler or IBX runtime executed them.

## Not run

Delphi 7 compile; DCC32 linking; IBX connection; VCL launch; Windows XP/2000
workstation launch; UI automation; Firebird 1.5.6 install/schema execution;
historical batch execution; historical UI acceptance.

