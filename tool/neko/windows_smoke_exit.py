"""The other side of windows_smoke.ps1: the subscription and the exit.

One port on 127.0.0.1 does both. ``GET /profile.yaml`` is the subscription,
the way the bot serves it (Cascade inside VPN), except that only the smoke page
goes through it: the runner keeps its own way out. Any ``CONNECT`` is the exit, which answers every page itself, so a page that says
"through the exit" went app -> core -> exit and nowhere else.
"""

import asyncio
import json
import sys

PORT = int(sys.argv[1])
PAGE = b'through the exit'
PROFILE = json.dumps({
    'proxies': [{'name': 'smoke-exit', 'type': 'http',
                 'server': '127.0.0.1', 'port': PORT}],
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


async def serve(reader, writer):
    try:
        line = await request(reader)
        print(line, flush=True)
        if line.startswith('CONNECT '):
            writer.write(b'HTTP/1.1 200 Connection established\r\n\r\n')
            print('  inside: ' + await request(reader), flush=True)
            writer.write(answer(PAGE, 'Content-Type: text/plain'))
        elif line.startswith('GET /profile.yaml'):
            writer.write(answer(
                PROFILE, 'Content-Type: text/yaml',
                'Content-Disposition: attachment; filename=NekoVPN',
                'Subscription-Userinfo: upload=0; download=1073741824; '
                'total=10737418240'))
        else:
            writer.write(b'HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n')
        await writer.drain()
    except (asyncio.IncompleteReadError, ConnectionError):
        pass
    finally:
        writer.close()


async def main():
    server = await asyncio.start_server(serve, '127.0.0.1', PORT)
    async with server:
        await server.serve_forever()


asyncio.run(main())
