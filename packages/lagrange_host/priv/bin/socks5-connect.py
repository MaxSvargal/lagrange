#!/usr/bin/env python3
"""An ssh ProxyCommand: joins stdin and stdout to HOST PORT through a SOCKS5 proxy.

usage: socks5-connect.py HOST PORT
The proxy, with any credential, is the URL in LAGRANGE_HOST_PROXY, never an argument.
"""
import os
import select
import socket
import sys
from urllib.parse import unquote, urlsplit


def exact(sock, count):
    data = b""
    while len(data) < count:
        chunk = sock.recv(count - len(data))
        if not chunk:
            sys.exit("socks5-connect: the proxy closed the connection")
        data += chunk
    return data


def text(value):
    raw = unquote(value).encode()
    if len(raw) > 255:
        sys.exit("socks5-connect: a proxy credential is longer than 255 bytes")
    return bytes([len(raw)]) + raw


def authenticate(sock, proxy):
    method = 2 if proxy.username else 0
    sock.sendall(bytes([5, 1, method]))
    if exact(sock, 2) != bytes([5, method]):
        sys.exit("socks5-connect: the proxy refused the authentication method")
    if method == 2:
        sock.sendall(b"\x01" + text(proxy.username) + text(proxy.password or ""))
        if exact(sock, 2)[1] != 0:
            sys.exit("socks5-connect: the proxy refused the credential")


def connect(sock, host, port):
    sock.sendall(b"\x05\x01\x00\x03" + text(host) + port.to_bytes(2, "big"))
    reply = exact(sock, 4)
    if reply[1] != 0:
        sys.exit(f"socks5-connect: the proxy could not reach {host}:{port} (code {reply[1]})")
    size = {1: 4, 4: 16}.get(reply[3]) or exact(sock, 1)[0]
    exact(sock, size + 2)


def pump(sock):
    stdin, stdout = sys.stdin.fileno(), sys.stdout.fileno()
    sources = [sock, stdin]
    while sock in sources:
        for ready in select.select(sources, [], [])[0]:
            if ready == stdin:
                data = os.read(stdin, 65536)
                if data:
                    sock.sendall(data)
                else:
                    sock.shutdown(socket.SHUT_WR)
                    sources.remove(stdin)
            else:
                data = sock.recv(65536)
                if not data:
                    return
                while data:
                    data = data[os.write(stdout, data):]


def main():
    host, port = sys.argv[1], int(sys.argv[2])
    proxy = urlsplit(os.environ["LAGRANGE_HOST_PROXY"])
    with socket.create_connection((proxy.hostname, proxy.port)) as sock:
        authenticate(sock, proxy)
        connect(sock, host, port)
        pump(sock)


if __name__ == "__main__":
    main()
