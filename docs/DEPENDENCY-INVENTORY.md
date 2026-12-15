# Dependency and Network Inventory

| Component | Target version | Purpose | License/support |
|---|---|---|---|
| Delphi 7 | 7.x | DCC32, VCL, IDE | Proprietary; licensed product required |
| Borland IBX | Delphi 7 distribution | Firebird/InterBase direct database access | Distribution/license terms apply |
| Firebird 1.5.6 | 1.5.6.5026 | Historical database target | Firebird open-source licensing; final series release |
| Firebird 3.0.11 | Compatibility machine only | Executed schema/seed compatibility | Not the historical target |
| Free Pascal | 3.2.2 | Pure Pascal compatibility execution | Open source |
| Python | 3.8+ seed tool target | Seed/check/reset tooling | System Python |

No third-party application packages are bundled. Database credentials must
remain external and are not committed.

## Network matrix

| Connection | Protocol | Default endpoint | Status |
|---|---|---|---|
| VCL client to Firebird | Firebird wire protocol | loopback, server-configured | Configurable; no fixed HTTP port |
| Seed tool to isql | local process | local database file | No network required |
| Batch tool to Firebird | Firebird wire protocol | loopback | No fixed additional port |
| External integration | None | None | Not implemented |

The historical profile is direct 2-tier access, not a web or application server.
