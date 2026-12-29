# Changelog

## [Unreleased]

## [0.9.5] - 2026-12-29

### Fixed

- A host with more than eight addresses is reached. It failed with `CAUSE_ADDRESS`, as if it had no address (#62).
- The addresses tried of such a host are of both kinds where it has both, not its first eight, which could all be IPv6 on a network without it (#62).

## [0.9.4] - 2026-12-29

### Added

- `client.cause_text` says in words why an exchange failed, for a message to a person (#59).

### Changed

- A response cut short by the end of its connection fails with `CAUSE_READ`, over every version of HTTP. It was `CAUSE_PROTOCOL` where the peer had closed the connection in order, which now means a malformed response only (#59).

### Fixed

- A request that is `replay_safe` and has `retries` is sent again after its peer was silent for `idle_timeout_ns`, and after a whole response was lost or went silent part way through its body. Both were final before. A streamed response is still final once its head has arrived (#59).
- A connection whose peer went silent for `idle_timeout_ns` takes no more requests. Over HTTP/2 and HTTP/3 it was used again when the peer had said anything since the request began (#59).

## [0.9.3] - 2026-12-28

### Dependencies

- mach-tls `^0.21.5` (briar-systems/mach-tls#216). The check of a server's Finished message now keeps the expected value secret until it is compared. No leak was observed. Applications that pin mach-tls must refresh their pin too.

## [0.9.2] - 2026-12-28

### Fixed

- When an empty trust store prevents a loop from opening, fetch now stops the resolver and releases the runtime. Each failed attempt on Linux left a worker thread and two file descriptors behind (#55).

## [0.9.1] - 2026-12-28

### Fixed

- Closing a fetch loop now releases the I/O runtime. On Linux, each loop left two file descriptors open, so long-running programs could run out of them (#52).

## [0.9.0] - 2026-12-26

### Changed

- **Breaking:** http `^0.35.0` is required, so a project that also depends on http moves with it.

## [0.8.0] - 2026-12-26

### Changed

- **Breaking:** http `^0.34.0` and quic `^0.35.0` are required, so a project that also depends on them moves with it. A call that is given up while its answer is on its way over HTTP/2 no longer fails the other calls on its connection.

## [0.7.0] - 2026-12-26

### Added

- Opt-in `Content-Encoding` response decompression (`gzip`, `x-gzip`, `deflate` zlib/raw, `zstd`) enabled via `Request.decompress`, bounded by `Request.max_response_bytes` (`CAUSE_TOO_LARGE` when exceeded, `CAUSE_PROTOCOL` on malformed or unsupported payloads). #44
- Optional per-hop `fn_allow` callback and `allow_ctx` on `redirect.Policy`, evaluated before connecting to each redirect target (`CAUSE_REDIRECT` when denied). #45

## [0.6.2] - 2026-12-25

The first published release since 0.4.1. The changes of 0.5.0, 0.6.0 and 0.6.1 are in it.

### Fixed

- On Windows a connection that fails as it is begun, such as one to an IPv6 address where there is no IPv6, fails at once. It took until the exchange timed out, or until the next address had its turn. Needs mach-std 11.12.1. #42

## [0.6.1] - 2026-12-25

### Added

- A new connection resumes TLS with a ticket the origin or proxy gave out before, over TCP and over QUIC, which spares both sides the certificate and its verification. Tickets are kept in memory for each peer and each way of reaching it, belong to one client, and are forgotten when it is given other anchors. A ticket that is refused costs a full handshake on the same connection. `client.resumptions` counts them. #36

## [0.6.0] - 2026-12-25

### Changed

- **Breaking.** Needs mach-http 0.33. Nothing of the client's own changes.

### Fixed

- The answer to a `HEAD` over HTTP/2 that states a length and ends with an empty DATA frame is taken, where the exchange failed.

## [0.5.0] - 2026-12-25

### Added

- HTTP/2. An `https` origin that offers it is spoken to over it, and exchanges that run at once share a connection up to the peer's limit. A caller does nothing differently. `Response.version` says which version carried a response, `Request.version` asks for one only, and `CAUSE_VERSION` is an origin that does not speak it. #17
- HTTP/3, over mach-quic. The client learns from a response's `alt-svc` that an origin speaks it, and tries it for the next connection there. Where QUIC is slow to answer TCP is tried beside it, and what was learned either way is remembered for a bounded time. `Request.version` asks for it by name. #18
- Every address of a host is tried, each a moment after the one before or as soon as that has failed, and the first to connect is used (RFC 8305). A host was reached at one address only, and never over IPv6 when it had both kinds. #21
- Redirects are followed when a request asks for it, up to a limit. `Request.redirects` is the policy, `fetch.client.redirect.up_to` makes one, `Response.url` says which url answered, and `CAUSE_REDIRECT` is a redirect that was not followed. #19
- A request is sent again when its origin cannot be reached, loses the connection or is too busy, when it asks for it. `Request.retries` is the policy and `fetch.client.retry.up_to` makes one. The wait doubles, keeps to `retry-after`, and shows as the stage `WAITING`. #19
- Requests go through a proxy when the client is given one with `client.set_proxies`. `fetch.client.proxy` describes them, by hand or `from_environment`. An `https` origin is reached through a tunnel and an `http` one by handing the request over, the proxy itself may be spoken to over TLS, and `CAUSE_PROXY` with `client.proxy_status` is one that refused. #20
- `client.set_addresses` gives a client that was made before its runtime the names that resolve on it.
- `fetch.client.url` splits urls and resolves references.
- A request that the peer says it did not process is sent again on another connection, whatever its method.
- A request body may be longer than the request buffer, and is sent from where the caller has it.
- `test/live` runs the client against a hedge.

### Changed

- **Breaking:** `client.MAX_CONNECTIONS` is gone. A client opens as many connections as its exchanges need, and keeps up to `MAX_KEPT` of them.
- **Breaking:** `client.ResolveFun` gives a list of endpoints, `fetch.client.endpoints.List`, as `names.resolve_host` does.
- **Breaking:** `fetch.client.wire.split_url` and `Target` are `fetch.client.url.split` and `Target`, and `wire` takes a request as one `Message`.
- **Breaking:** `client.resolve_now` is gone. It held up its thread for one IPv4 address, which a program then kept for as long as it ran. A client with `system_addresses` asks when it connects.
- `proxy-authorization` is the client's to write, and a request that carries it is refused.
- A connection that ends before any of a response fails with `CAUSE_READ`, where it was `CAUSE_PROTOCOL`.
- An exchange past its deadline fails with `CAUSE_TIMEOUT` at once, where it waited for its cancelled read to land.
- http `^0.32.4`, tls `^0.21.1`, std `^11.11.0`, quic `^0.34.1` and encoding `^0.2.0` are required.

### Fixed

- An `https` origin that does not use ALPN, as many do not, is spoken to over HTTP/1.1. It could not be reached, since mach-tls refused it (briar-systems/mach-tls#188).
- An origin that refuses the one version a request asks for fails it with `CAUSE_VERSION`, where the refusal came as a TLS alert and was `CAUSE_HANDSHAKE`.
- `client.close_loop` cancels a name lookup under way, where it waited for the system to give up on it.
- A url with an IPv6 address, such as `http://[::1]:8080/`, is reached. A target's host is the address without its brackets. #34

## [0.4.1] - 2026-12-25

### Fixed

- A response's header fields are held to every limit `make_exchange` was given, and carry those limits. Only the count was used, so a longer field got through, and a caller that checked the fields against its own limits refused every response. A field too many is a limit reached, where it was an invalid response. #26
- The default `user-agent` is `mach-fetch`, which was cut to `mach-`.

## [0.4.0] - 2026-12-25

### Changed

- **Breaking:** `fetch.wake`, `fetch.operation` and `fetch.context` are gone. std has them as `std.io.wake` and `std.io.route`, so a program and the client it uses share one queue, one way to deliver completions and one clock that tests can freeze. `client.attach` takes a `std.io.wake.Waker`, and a program that drives its own runtime delivers completions with `std.io.route.deliver`.
- **Breaking:** `fetch.clock` keeps `instant`, `after`, `between_ns` and `UNBOUNDED_NS`. The rest is in `std.chrono.time` and `std.chrono.monotonic`.
- std `^11.10.0`, crypto `^0.31.2`, tls `^0.21.0` and http `^0.32.0` are required. mach-http's parser keeps a head's lines in one storage, so a reader no longer has a line buffer beside it, and takes the same memory as before.

### Fixed

- `client.open_loop` opens a loop in memory that was used before (#23). It refused where the byte that marks a wake queue as made was not zero.

## [0.3.0] - 2026-12-23

### Added

- A response body can be pulled as it arrives. `client.request_streamed` makes a request whose response is ready at its head, and `client.body` or `client.fetch_body` lends the body a piece at a time (#12).
- `fetch.events` decodes server-sent events from pieces of any size (#12).
- `Request.idle_timeout_ns` bounds how long an exchange waits on a silent peer (#12).

### Changed

- Only the body counts against `max_response_bytes` and the response buffer, no longer the head and the chunk framing.
- A connection the peer closed along with its response is not kept.

### Fixed

- A TLS exchange that times out while reading reports `CAUSE_TIMEOUT`.
- Over TLS, a body framed by the close needs the peer's close_notify (RFC 9112 section 9.8). A socket that just closes is a cut, `CAUSE_PROTOCOL`.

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
