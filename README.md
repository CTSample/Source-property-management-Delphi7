# Northstar Property Insurance - Delphi 7

**Source-complete, not run on this machine.** The requested Delphi 7 / VCL /
IBX / Firebird 1.5 historical profile is not installed. No historical build
result is claimed.

## Status

- **Verified by execution:** Free Pascal 3.2.2 compatibility tests for
  `NsCrypto`, `NsMoney`, and `NsRules`; Firebird 3.0.11 schema and procedure
  execution; isolated seed and repeatable seed checks.
- **Statically checked:** VCL/IBX units and the new `PropertyInsurance-Delphi7.dpr`.
- **Not run:** Delphi 7 compilation, IBX runtime, VCL launch, Windows UI
  acceptance, and Firebird 1.5 execution.

This folder began as a partial scaffold. It was preserved at
[`_previous-scaffold/`](_previous-scaffold/) before the project was completed.

## Technology profile

Delphi 7 VCL, Borland Pascal, IBX 7-era direct client-to-Firebird access,
Firebird 1.5.6 target, Firebird dialect 3, Windows XP/2000 era workstation,
and synthetic 2005 business date. The compatibility machine is Windows 11 /
WSL2 Ubuntu 24.04 for Free Pascal and Firebird 3.0.11 only.

See [RESEARCH-AND-PROFILE.md](docs/RESEARCH-AND-PROFILE.md) for source links,
licensing caveats, and the compatibility boundary.

## Architecture

The VCL client calls Firebird stored procedures. Authorization, status
transitions, rating, money checks, audit, and atomic mutations are enforced in
the database procedures. Direct database access means an authorized database
account can bypass application menus; it cannot be made safer without moving
the boundary to an application server.

## Source layout

- `src/` pure Pascal rules, crypto, money, and IBX data boundary
- `ui/` native VCL surface area
- `database/` Firebird schema and procedures
- `tests/` Free Pascal console tests and SQL fixtures
- `tools/` local database seed and isql integration
- `batch/` transaction batch entry point
- `scripts/` initialization, test, and LOC tooling
- `docs/` build, operations, acceptance, status, and HTML summaries

## Bring up on the historical workstation

1. Install licensed Delphi 7 and Firebird 1.5.6 on an isolated Windows XP/2000
   compatibility workstation; do not expose Firebird to untrusted networks.
2. Configure `config\northstar.ini` from the template. Never commit a real
   password.
3. Run `scripts\Initialize-Demo.ps1` to create an isolated database file.
4. Run `tools\ns_seed.py` only against the exact demo marker.
5. Open `PropertyInsurance-Delphi7.dpr` in Delphi 7 or compile it with DCC32.
6. Use a synthetic demo account and a generated password recorded outside source.

The exact bring-up sequence and likely failure points are in
[BRING-UP-1.5.md](docs/BRING-UP-1.5.md).

## Verified compatibility commands

```text
wsl -d Ubuntu -u root -- bash -lc 'cd /mnt/c/DeliveryCurator/sonar_skill/PropertyInsurance-Delphi7 && bash scripts/run-pure-tests.sh'
wsl -d Ubuntu -u root -- bash -lc 'cd /mnt/c/DeliveryCurator/sonar_skill/PropertyInsurance-Delphi7 && bash scripts/check-sql-fb3.sh'
wsl -d Ubuntu -u root -- bash -lc 'cd /mnt/c/DeliveryCurator/sonar_skill/PropertyInsurance-Delphi7 && bash scripts/run-seed-wsl.sh'
powershell -NoProfile -ExecutionPolicy Bypass -File scripts\Measure-Loc.ps1
```

## Seed evidence

The latest executed Firebird 3.0 seed run reported:

- 11 APP_USER rows
- 120 CUSTOMER rows
- 150 PROPERTY rows
- 175 POLICY rows
- 1435 operational records across 18 tables
- 1059 AUDIT_LOG rows
- 0 BATCH_LOG rows (no batch run was part of the seed)

These are recorded run results, not targets.

