# Changelog

## [Unreleased]

### Fixed

- The secret memory sources fill in `SecretSource.fn_ready`, which std 11 added, so a caller that asks one for woken accounts gets them. Nothing in fetch asks yet.

## [0.2.0] - 2026-12-22

### Changed

- **Breaking:** the std dependency moves to `^11.0.0`, so a project that also depends on std moves with it. Building needs mach 8.23.0 or later.
- crypto `^0.31.0`, pki `^0.6.0`, tls `^0.20.0`, http `^0.27.0` are required.

## [0.1.4] - 2026-12-11

### Added

- The `windows-aarch64` target, so the library builds and tests on the Windows arm64 host its release runs on.

## [0.1.3] - 2026-12-11

### Changed

- The compiler range is `^8`, and dependencies are pinned in `mach.toml` (mach#5311).

## [0.1.2] - 2026-12-11

### Changed

- The compiler range admits mach 8: `mach = ">=7.17.0, <9"`, and dependencies move to releases that admit it.

## [0.1.1] - 2026-12-10

### Changed

- Requires mach-tls `^0.19.0`, so a consumer can use `cert.system.anchors` alongside fetch.

## [0.1.0] - 2026-12-09

### Added

- `fetch.client`: an HTTP/1.1 client over TCP and TLS, with `Loop` for a thread that drives nothing else, `Exchange` for one request at a time, kept connections per host, a size limit, a timeout and peer verification against caller-chosen anchors. It started as hedge's outbound client.
- Requests are written with mach-http's `h1.serializer` and responses read with its `h1.parser`, so fetch carries no HTTP framing of its own.
