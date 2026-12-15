# Bring-up Request for Delphi 7 / Firebird 1.5

**Status:** source complete; historical environment not available.

## Ordered steps

1. Obtain licensed Delphi 7 through an authorized channel.
2. Obtain Firebird 1.5.6 Win32 packages from the official Firebird archive or
   an organization's approved media.
3. Isolate the workstation and block external database network access.
4. Install Firebird, then confirm `isql` can create a test file locally.
5. Run `scripts\Initialize-Demo.ps1`.
6. Run `tools\ns_seed.py create-demo`.
7. Open `northstar.ini` and point the VCL application at only this demo file.
8. Open the `.dpr` in Delphi 7 and run DCC32.
9. Launch the executable and execute `ACCEPTANCE.md`.

Likely first errors are IBX API differences, TIBQuery selectable procedure
syntax, D7-era Int64/Variant syntax, and Firebird 1.5 procedure features not
page-verified. The first real compiler/linker or database error should be
reported and fixed against the actual output.

