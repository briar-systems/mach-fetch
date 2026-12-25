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


## Streaming a response

A streamed request has its response ready as soon as the status and header
fields have arrived. The body is then pulled a piece at a time, for as long as
the peer sends one.

```mach
val ask: client.Request = client.request_streamed(method.GET, view.view("https://example.com/events", 26));
if (client.fetch(?loop, ?exchange, ask) != client.OK) { ret 3; }

var piece:  view.View;
var status: client.Status = client.fetch_body(?loop, ?exchange, ?piece);
for (status == client.OK) {
    # piece is decoded body bytes, lent until the next fetch_body
    status = client.fetch_body(?loop, ?exchange, ?piece);
}
# client.END after a whole body, or client.FAILED with client.cause(?exchange)
client.finish(?exchange);
```

- **The response buffer is a window.** A body of any size passes through it.
  Nothing is read from the socket while the caller holds a piece or has yet to
  ask for the next, so a slow caller slows the peer and memory stays bounded.
  `max_response_bytes` limits the body, and a stream has no limit unless it is
  set.
- **Silence ends a stream, length does not.** `idle_timeout_ns` is how long the
  exchange may go without progress while it waits on the peer, one minute
  unless set. Time the caller spends holding a piece does not count. `timeout_ns`
  still bounds the whole exchange, and `request_streamed` sets it to
  `clock.UNBOUNDED_NS`, which is none.
- **An end is not a failure.** `END` means the body arrived whole. A body cut
  short gives what arrived first and then `FAILED`. Over TLS, a body framed by
  the close ends only with the peer's own close, so a dropped socket is a cut.
- **Giving up.** `finish` ends a stream at any point. Its connection is kept
  for the next request only when the message was read to its end, and is closed
  otherwise.

`body` is the form that never waits, beside `begin`, `poll` and `turn`. `poll`
reports `OK` once the head has arrived, and `body` reports `PENDING` when it has
nothing to give yet. Deliver the runtime's completions with `turn` before
asking.


## Server-sent events

`fetch.events` decodes `text/event-stream` from pieces of any size. It does no
io, so the bytes can come from a stream or from anywhere else.

```mach
var storage: [65536]u8;
var decoder: events.Decoder;
if (!events.make(?decoder, ?storage[0], 65536)) { ret 4; }

var piece: view.View;
var event: events.Event;
for (client.fetch_body(?loop, ?exchange, ?piece) == client.OK) {
    var status: events.Status = events.next(?decoder, ?piece, ?event);
    for (status == events.EVENT) {
        # event.name, event.data and event.id, until the next events.next
        status = events.next(?decoder, ?piece, ?event);
    }
    if (status == events.TOO_LARGE) { brk; }
}
```

The storage holds the last event id and the event being read. An event that does
not fit is `TOO_LARGE`, never cut. An event the stream leaves unfinished is
dropped, as the standard asks.

To reconnect, wait `events.retry_ms` when the server gave one, send
`events.last_id` as `last-event-id`, and call `events.restart` for the new
stream.


## Design

A **loop** (`client.Loop`) is an io runtime, name resolution and one client,
opened on the thread that drives it. An **exchange** (`client.Exchange`)
carries one request at a time in buffers the caller owns. `fetch` runs one
request until its response is ready. `begin`, `poll` and `turn` do the same in
steps that never wait, for a thread with other work.

- **Trust.** An `https` request is verified against the anchors the loop was
  opened with, for the host the URL names. Without anchors it is refused,
  never sent unverified.
- **Requests.** The client writes `host`, `content-length` and, unless the
  request carries one, `user-agent`. A request that supplies a field framing
  depends on, a body on a `GET` or `HEAD`, or more than the request buffer
  holds is refused with `CAUSE_REQUEST`. `secret_header` puts a secret-typed
  credential into a header, and is the one place a secret is declassified.
- **Responses.** Framing is mach-http's: `content-length`, chunked, decoded
  in place, or the peer closing. Interim `1xx` responses are passed over. A
  size limit and a timeout fail with their own causes. A whole response and a
  streamed one are read the same way, and differ in who empties the buffer: a
  whole body stays in it, so it has to fit.
- **Connections.** A connection is kept after a response that delimits
  itself and reused by the next exchange to the same host, port and scheme.
  A kept connection the peer closed is found out by the exchange that reuses
  it, which reconnects once when its request is safe to send twice and nothing
  of a response has arrived.

- **Routes.** `route` sends one host's requests to a fixed endpoint. They are
  still verified for the URL's host, or go in cleartext to a front end that
  terminates TLS for it.
- **Failures.** `cause` tells what went wrong: `CAUSE_ADDRESS`, `CAUSE_CONNECT`,
  `CAUSE_TRUST` without anchors, `CAUSE_UNTRUSTED` for a peer that does not
  verify, `CAUSE_HANDSHAKE` for any other failure of TLS, `CAUSE_PROTOCOL` for
  a malformed response, `CAUSE_TOO_LARGE` for one past a limit and
  `CAUSE_TIMEOUT`.
- **Memory.** A loop and its exchanges stay where they were made while in use,
  and the anchors stay unchanged while the loop is open. What a request points
  at, its headers included, lives until the exchange completes. A response
  points into the exchange's buffers and is valid until `finish`.
- **Closing.** A connection that was cancelled may write into the exchange's
  buffers until its operations land, so `destroy_exchange` refuses until `idle`
  says they have. Finish every exchange, then call `close_loop` until it stops
  answering `PENDING`.

HTTP/2 and HTTP/3 are not spoken yet.


## Using fetch

```sh
mach dep add . fetch --git https://github.com/briar-systems/mach-fetch
```


## License

MIT. See [LICENSE](LICENSE).
