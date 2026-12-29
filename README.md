# mach-fetch

An HTTP client for [Mach](https://machlang.org) that speaks HTTP/1.1, HTTP/2 and
HTTP/3, over TCP, TLS and QUIC.

mach-http writes every request and parses every response, mach-tls runs the
handshake and verifies the peer, mach-quic carries HTTP/3, and std resolves names
and moves the bytes.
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

- **The response buffer is a window.** A body of any size passes through it. No
  more than a window of it is taken in while the caller holds a piece or has yet
  to ask for the next, so a slow caller slows the peer and memory stays bounded.
  Over HTTP/2 and HTTP/3 that holds for each response by itself, and a slow
  reader of one does not hold back the others on its connection.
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
- **Giving up.** `finish` ends a stream at any point. Over HTTP/1.1 the
  connection is kept for the next request only when the message was read to its
  end. Over HTTP/2 and HTTP/3 the stream alone is given up.

`body` is the form that never waits, beside `begin`, `poll` and `turn`. `poll`
reports `OK` once the head has arrived, and `body` reports `PENDING` when it has
nothing to give yet. Deliver the runtime's completions with `turn` before
asking.


## Redirects and retries

Neither happens unless the request asks for it.

```mach
var ask: client.Request = client.request(method.GET, view.view("https://example.com/", 20));
ask.redirects = redirect.up_to(5);
ask.retries   = retry.up_to(3);
```

- **Redirects.** A 303 becomes a `GET`, as a 301 or 302 does for a `POST`, and a
  307 or 308 repeats the method and body. `authorization`, `cookie` and every
  field marked `sensitive` stay behind once a redirect leaves the origin the
  request was written for. One from `https` to `http` is refused unless
  `redirects.downgrade` allows it. One past the limit, refused, or to what is no
  http url fails with `CAUSE_REDIRECT`. `Response.url` says which url answered.
- **Retries.** A request is sent again when the origin could not be reached. If it
  is `replay_safe` it is also sent again when the answer was a 429 or 503, when the
  connection was lost, and when the peer went silent for `idle_timeout_ns`, which a
  request for a whole response has to set. A whole response may be lost part way, as
  its caller has seen none of it. A streamed one is final from its head on. A
  connection that went silent is not used again. The wait between two attempts
  doubles, and `retry-after` makes it longer. An answer that asks for more than
  `retries.longest_ns` is the caller's, as is the last one. The stage is `WAITING`
  meanwhile.
- **All of it within the request's timeout.** A wait that would outlast it is not
  begun. The url a redirect leads to is kept in the request
  buffer, beside the request itself.


## Proxies

A client goes through a proxy once it is given one, and looks for none by itself.

```mach
var proxies: proxy.Proxies;
if (!proxy.from_environment(?proxies))                   { ret 5; }
if (!client.set_proxies(client.client(?loop), ?proxies)) { ret 6; }
```

- **Which one.** `Proxies` has one for `http` origins, one for `https` origins and
  a list of hosts reached without. `from_environment` reads `http_proxy`,
  `https_proxy`, `all_proxy` and `no_proxy`, as curl does. `make`, `basic` and
  `except` build the same by hand.
- **How.** An `https` origin is reached through a tunnel, and verified and spoken
  to as if there were no proxy between, so the proxy sees its name and nothing
  else. A request to an `http` origin is handed to the proxy itself. HTTP/3 does
  not go through one. The proxy's own url may be `https`, and is then verified
  against the same anchors.
- **Refusals.** A proxy that opens no tunnel fails the exchange with `CAUSE_PROXY`,
  and `proxy_status` has what it answered, such as 407 for want of credentials.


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
- **Resuming.** A new connection offers the peer a ticket it gave out before,
  which spares both sides the certificate. A ticket stays with one client, one
  peer and the anchors that peer was verified against, is offered once, and is
  kept in memory alone. Where it is refused the handshake goes on in full.
- **Versions.** An `https` origin is offered HTTP/2 beside HTTP/1.1 and chooses.
  Once one of its responses has said, with `alt-svc`, that it speaks HTTP/3 too,
  the next connection to it is tried over QUIC. TCP is tried beside it when
  that is slow, and where TCP is through first HTTP/3 is left alone for a while. The caller
  does the same whichever it is, and `Response.version` says it.
  `Request.version` asks for one version only, HTTP/3 without being told of it
  first, and fails with `CAUSE_VERSION` where the origin does not speak it. An
  `http` origin is spoken to over HTTP/1.1, or over HTTP/2 when the request asks
  for it by name.
- **Requests.** The client writes `host`, `content-length` and, unless the
  request carries one, `user-agent`. A request that supplies a field framing
  depends on, a body on a `GET` or `HEAD`, or a head longer than the request
  buffer is refused with `CAUSE_REQUEST`. A body is sent from where the caller
  has it, so it may be longer than the buffer. `secret_header` puts a
  secret-typed credential into a header, and is the one place a secret is
  declassified.
- **Responses.** Framing is mach-http's: `content-length`, chunked, decoded
  in place, or the peer closing. Interim `1xx` responses are passed over. A
  size limit and a timeout fail with their own causes. A whole response and a
  streamed one are read the same way, and differ in who empties the buffer: a
  whole body stays in it, so it has to fit.
- **Connections.** The client owns its connections, and an exchange borrows a
  place on one to the same host, port and scheme. Over HTTP/2 and HTTP/3 the
  exchanges that run at once share a connection, up to what the peer allows, and
  exchanges begun while the first is still being opened wait for it. Over
  HTTP/1.1 each has its own, kept after a response that delimits itself.
- **Addresses.** A host with several addresses is tried at one after the other,
  each a moment after the one before or as soon as that has failed, and the first
  to connect is used. IPv6 and IPv4 take turns. The address that worked is the
  first to be tried the next time.
- **Sending again.** A request goes out a second time, on another connection,
  when the peer has said it did not process it, or when a kept connection turns
  out closed before anything of a response arrived and the request is safe to
  send twice. It is tried a few times at most, and within its timeout. More than
  that is up to the caller, see [below](#redirects-and-retries).
- **Routes.** `route` sends one host's requests to a fixed endpoint. They are
  still verified for the URL's host, or go in cleartext to a front end that
  terminates TLS for it.
- **Failures.** `cause` tells what went wrong: `CAUSE_ADDRESS`, `CAUSE_CONNECT`,
  `CAUSE_TRUST` without anchors, `CAUSE_UNTRUSTED` for a peer that does not
  verify, `CAUSE_HANDSHAKE` for any other failure of TLS, `CAUSE_READ` for a
  connection lost before the response ended, `CAUSE_PROTOCOL` for a malformed
  response, `CAUSE_TOO_LARGE` for one past a limit, `CAUSE_REDIRECT` for one not
  followed, `CAUSE_PROXY` for a proxy that opens no tunnel, `CAUSE_VERSION` and
  `CAUSE_TIMEOUT`. `cause_text` says it in words.
- **Memory.** A loop and its exchanges stay where they were made while in use,
  and the anchors stay unchanged while the loop is open. What a request points
  at, its headers included, lives until the exchange completes. A response
  points into the exchange's buffers and is valid until `finish`.
- **Closing.** A connection that was cancelled may write into the exchange's
  buffers until its operations land, so `destroy_exchange` refuses until `idle`
  says they have. Finish every exchange, then call `close_loop` until it stops
  answering `PENDING`.


## Testing

`mach test . --all` runs the client against peers in the test.
`HEDGE_BINARY=<path> test/live/run.sh` runs it against a
[hedge](https://github.com/briar-systems/hedge), over each version.


## Using fetch

```sh
mach dep add . fetch --git https://github.com/briar-systems/mach-fetch
```


## License

MIT. See [LICENSE](LICENSE).
