# mach-fetch

An HTTP/1.1 client for [Mach](https://machlang.org), over TCP and over TLS for
an `https` URL.

mach-http writes every request and parses every response, mach-tls runs the
handshake and verifies the peer, and std resolves names and moves the bytes.
fetch is the part between them: it connects, drives an exchange from request
to response, and keeps connections open per host for the next request.

```mach
var anchors: bundle.Loaded;
if (bundle.load(?a, "/etc/ssl/certs/ca-certificates.crt", ?anchors) != bundle.OK) { ret 1; }

var loop: client.Loop;
if (!client.open_loop(?loop, ?anchors.bundle.store)) { ret 2; }

var request:  [4096]u8;
var response: [16384]u8;
var items:    [64]field.Field;
var exchange: client.Exchange;
client.make_exchange(?exchange, ?request[0], 4096, ?response[0], 16384,
    ?items[0], 64, field.limits(64, 16384, 128, 4096));

val zen: client.Request = client.request(method.GET, view.view("https://api.github.com/zen", 26));
if (client.fetch(?loop, ?exchange, zen) == client.OK) {
    val answer: client.Response = client.response(?exchange);
    # answer.status is 200 and answer.body is one line of zen
}
client.finish(?exchange);
```


## Design

A **loop** (`client.Loop`) is an io runtime, name resolution and one client,
opened on the thread that drives it. An **exchange** (`client.Exchange`)
carries one request at a time in buffers the caller owns. `fetch` runs one
request to its end. `begin`, `poll` and `turn` do the same in steps that never
wait, for a thread with other work.

- **Trust.** An `https` request is verified against the anchors the loop was
  opened with, for the host the URL names. Without anchors it is refused,
  never sent unverified.
- **Requests.** The client writes `host`, `content-length` and, unless the
  request carries one, `user-agent`. A request that supplies a field framing
  depends on is refused.
- **Responses.** Framing is mach-http's: `content-length`, chunked, decoded
  in place, or the peer closing. Interim `1xx` responses are passed over. A
  size limit and a timeout fail with their own causes.
- **Connections.** A connection is kept after a response that delimits
  itself and reused by the next exchange to the same host, port and scheme.
  A kept connection the peer closed is found out by the exchange that reuses
  it, which reconnects once when its request is safe to send twice.

HTTP/2 and HTTP/3 are not spoken yet.


## Using fetch

```sh
mach dep add . fetch --git https://github.com/briar-systems/mach-fetch
```


## License

MIT. See [LICENSE](LICENSE).
