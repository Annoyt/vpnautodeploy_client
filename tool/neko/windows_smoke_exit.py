"""The other side of windows_smoke.ps1: the subscription, the exit, a stranger.

Three ports on 127.0.0.1, from ``windows_smoke_exit.py PORT TAKEN``:

* PORT is the subscription, the way the bot serves it (Cascade inside VPN),
  except that only the smoke page goes through it: the runner keeps its own
  way out.
* PORT + 1 is the exit behind a server-first front, the one path that still
  lives under the filter in Russia. It listens first: a client that says a
  word before the banner is cut off, as the filter does. After the banner any
  ``CONNECT`` is answered by the page itself, so a page that says "through the
  exit" went app -> core -> helper -> exit and nowhere else.
* TAKEN is a port another program holds all along, as FlClash would.
"""

import asyncio
import json
import sys

PORT, TAKEN = int(sys.argv[1]), int(sys.argv[2])
EXIT = PORT + 1
BANNER = b'SSH-2.0-OpenSSH_9.6\r\n'
PAGE = b'through the exit'
PROFILE = json.dumps({
    'proxies': [{'name': 'smoke-exit', 'type': 'http', 'server': '127.0.0.1',
                 'port': EXIT, 'neko-server-first': True}],
    'proxy-groups': [
        {'name': 'VPN', 'type': 'select', 'proxies': ['Cascade', 'smoke-exit']},
        {'name': 'Cascade', 'type': 'fallback', 'proxies': ['smoke-exit'],
         'url': 'http://smoke.neko.example/probe', 'interval': 300},
    ],
    'dns': {'enable': True, 'enhanced-mode': 'fake-ip',
            'nameserver': ['1.1.1.1', '8.8.8.8']},
    'rules': ['DOMAIN,smoke.neko.example,VPN', 'MATCH,DIRECT'],
}).encode()


def answer(body: bytes, *headers: str) -> bytes:
    head = ['HTTP/1.1 200 OK', f'Content-Length: {len(body)}',
            'Connection: close', *headers]
    return '\r\n'.join(head).encode() + b'\r\n\r\n' + body


async def request(reader) -> str:
    head = await reader.readuntil(b'\r\n\r\n')
    return head.split(b'\r\n', 1)[0].decode('latin-1')


async def subscription(reader, writer):
    line = await request(reader)
    print('subscription: ' + line, flush=True)
    if line.startswith('GET /profile.yaml'):
        writer.write(answer(
            PROFILE, 'Content-Type: text/yaml',
            'Content-Disposition: attachment; filename=NekoVPN',
            'Subscription-Userinfo: upload=0; download=1073741824; '
            'total=10737418240'))
    else:
        writer.write(b'HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n')


async def exit_server(reader, writer):
    try:
        early = await asyncio.wait_for(reader.read(64), 0.3)
    except asyncio.TimeoutError:
        writer.write(BANNER)
    else:
        print(f'exit: cut off, the client spoke first: {early[:16]!r}', flush=True)
        return
    line = await request(reader)
    print('exit: ' + line, flush=True)
    if not line.startswith('CONNECT '):
        return
    writer.write(b'HTTP/1.1 200 Connection established\r\n\r\n')
    print('exit, inside: ' + await request(reader), flush=True)
    writer.write(answer(PAGE, 'Content-Type: text/plain'))


async def stranger(reader, writer):
    print('another program: ' + await request(reader), flush=True)
    writer.write(answer(b'another program', 'Content-Type: text/plain'))


def serve(handler):
    async def connection(reader, writer):
        try:
            await handler(reader, writer)
            await writer.drain()
        except (asyncio.IncompleteReadError, ConnectionError):
            pass
        finally:
            writer.close()
    return connection


async def main():
    await asyncio.gather(*[
        (await asyncio.start_server(serve(handler), '127.0.0.1', port)).serve_forever()
        for handler, port in ((subscription, PORT), (exit_server, EXIT), (stranger, TAKEN))])


asyncio.run(main())
