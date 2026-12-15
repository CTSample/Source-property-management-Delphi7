# Operations

## Database initialization

Create an isolated local database and apply all `database/0*.sql` files using
`scripts\Initialize-Demo.ps1 -DatabasePath C:\Northstar\northstar_demo.fdb`.
The script refuses existing files and mapped/network paths.

After the schema has been applied, use:

```text
python tools\ns_seed.py create-demo --db C:\Northstar\northstar_demo.fdb
```

The seed refuses existing files and targets without the exact demo marker.
Passwords are generated and shown once by the seed tool; do not write them into
source or commit them.

## Start/stop

Start Firebird first, then the VCL executable. On exit or sign-out, the client
deletes or expires its session through `SP_LOGOUT`. Stop the database only after
all client connections are closed.

## Jobs

Jobs are `RENEWAL`, `EXPIRATION`, `OVERDUE`, `FRAUD_SCAN`, and
`RESERVE_REVIEW`. `NsBatch.exe` begins a run, commits the running row, executes
the selected procedure in one transaction, and records failure in a separate
transaction after rollback.

## Backup and restore

Use Firebird `gbak` only on an isolated workstation backup. Confirm the demo
marker after restore and do not use seed/reset tools against a restored shared
database. Reset requires deleting the isolated demo file and recreating it;
no reset command is permitted to operate on a database without the exact marker.

## Troubleshooting

- `Database unavailable`: verify Firebird is listening only locally and
  `northstar.ini` has the correct file path.
- `Session is missing or expired`: sign in again; the session is configured for
  30 minutes in `SYS_CONFIG`.
- `Role may not perform`: use the synthetic role appropriate to the action.
- DCC32/IBX compile issue: preserve this status as not run until a real D7
  compiler produces an executable.

