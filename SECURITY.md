# Security Policy

## Supported Versions

Security fixes are applied to the latest release only. Older releases are not patched.

## Reporting a Vulnerability

Please report security vulnerabilities privately through GitHub's
[private vulnerability reporting](https://github.com/briar-systems/mach-fetch/security/advisories/new)
rather than opening a public issue.

mach-fetch talks to servers it does not control by design: every response, its status line, fields and body, comes from the peer. A response that makes fetch crash, hang, or read or write out of bounds, or a connection fetch reuses for a host other than the one it was opened to, is a vulnerability and is welcome as a report. Flaws in parsing or the TLS handshake itself belong to mach-http and mach-tls, though a report here is fine and will be moved.

Expect an acknowledgement within a few days. If the report is confirmed we will
prepare a fix and coordinate disclosure with you. If it is declined we will
explain why.
