# Research and Historical Profile

## Selected profile

| Area | Selection |
|---|---|
| Technology | Delphi 7, Object Pascal, VCL |
| Era | 2000-2005; Windows XP/2000 workstation |
| IDE/build | Delphi 7 IDE / DCC32 |
| Database | Firebird 1.5.6, dialect 3, local/loopback test |
| Data access | Borland IBX with direct TIBDatabase/TIBTransaction |
| UI | Native VCL forms, 1024x768, TPageControl, TDBGrid |
| Architecture | Direct two-tier client/database |

Delphi 7 was a contemporary VCL IDE/toolchain for Windows client applications.
The Firebird 1.5.6 download archive identifies it as the final 1.5 series
release and provides Win32, Linux, Solaris, HP-UX, FreeBSD, and AIX packages:
https://firebirdsql.org/en/firebird-1-5/

Official Embarcadero docwiki now serves the current Alexandria documentation;
it is not treated as verified documentation for Delphi 7 syntax. The historical
source is kept in the D7-era constructs in this project and is explicitly
subject to a first real Delphi 7/1.5 compile/run.

## Compatibility evidence

Verified on this machine:

- Free Pascal 3.2.2, Delphi mode
- WSL Ubuntu 24.04
- Firebird 3.0.11 `isql-fb`

Not found or not run:

- DCC32 / Delphi 7 IDE
- Delphi/IBX license or runtime
- Firebird 1.5.6 server
- Windows XP/2000 historical host

Consequently, this project is historically aimed at Delphi 7 but
compatibility-tested only with Free Pascal and Firebird 3.

## Security and support limitations

The source is a non-production training system. SHA-1/PBKDF2-HMAC-SHA1 are
used for era compatibility and are not production-strength modern password
storage. The 2-tier protocol has a pass-the-hash limitation. Application checks
do not stop a database account with direct write access.
