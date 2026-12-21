# Security policy

## Supported versions

| Version | Supported |
| --- | --- |
| 1.8.x | Yes |
| 1.7.x | No, please upgrade to 1.8 (source-compatible) |
| 1.6.x | No, please upgrade to 1.8 (source-compatible) |
| 1.5.x | No, please upgrade to 1.8 (source-compatible) |
| 1.4.x | No, please upgrade to 1.8 (source-compatible) |
| 1.3.x | No, please upgrade to 1.8 (source-compatible) |
| 1.2.x | No, please upgrade to 1.8 (source-compatible) |
| 1.1.x | No, please upgrade to 1.8 (source-compatible) |
| 1.0.x | No, please upgrade to 1.8 |

## Reporting a vulnerability

Please do not open a public issue for security problems. Report them privately
through GitHub: **Security** tab → **Report a vulnerability**
(<https://github.com/ThorFuchs/Swift-Typst/security/advisories/new>).
Include the affected version, platform, a minimal Typst source or project that
reproduces the problem, and its impact. You will receive an answer within
seven days.

## Scope

Swift-Typst runs the Typst compiler in your process. It does not read host
files, fetch packages or access the network, but it is **not a sandbox**:
the byte limits in `TypstResourceLimits` do not bound peak memory or execution
time, and cancellation is cooperative. Applications that compile untrusted
documents with strict time or memory requirements should do so in an isolated
process. Issues in upstream Typst or its dependencies are best reported to the
respective projects as well; please mention them in your report.
