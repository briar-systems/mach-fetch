"""A proxy for the live run: proxy.py <port> [<certificate> <key>]

It opens a tunnel for CONNECT, and passes any other request on as it came to the
host its url names. Both take the credentials `live` with the password `run`.
"""

import asyncio
import base64
import ssl
import sys
from urllib.parse import urlsplit

WANTED = b"proxy-authorization: basic " + base64.b64encode(b"live:run").lower()


async def carry(source, target):
    """Carry one direction to its end. Where the target takes no more, the rest is
    read and dropped, so that its answer still gets through the other way."""
    taking = True
    try:
        while data := await source.read(65536):
            if taking:
                try:
                    target.write(data)
                    await target.drain()
                except OSError:
                    taking = False
        if taking and target.can_write_eof():
            target.write_eof()
    except OSError:
        pass


async def serve(reader, writer):
    origin = None
    try:
        head = await reader.readuntil(b"\r\n\r\n")
        method, url = head.split(b" ", 2)[:2]
        if WANTED not in head.lower():
            writer.write(b"HTTP/1.1 407 Proxy Authentication Required\r\ncontent-length: 0\r\n\r\n")
            await writer.drain()
            return

        where = urlsplit(b"//" + url if method == b"CONNECT" else url)
        answer, origin = await asyncio.open_connection(where.hostname.decode(), where.port or 80)
        if method == b"CONNECT":
            writer.write(b"HTTP/1.1 200 Connection established\r\n\r\n")
        else:
            origin.write(head)

        # the origin's side ends the connection, whatever the client still sends
        sent = asyncio.create_task(carry(reader, origin))
        await carry(answer, writer)
        await asyncio.wait([sent], timeout=1)
        sent.cancel()
    except (OSError, asyncio.IncompleteReadError):
        pass
    finally:
        for side in (writer, origin):
            if side:
                side.close()


async def main():
    context = None
    if len(sys.argv) > 2:
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.load_cert_chain(sys.argv[2], sys.argv[3])
    server = await asyncio.start_server(serve, "127.0.0.1", int(sys.argv[1]), ssl=context)
    await server.serve_forever()


asyncio.run(main())
