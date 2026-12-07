#!/usr/bin/env python3
"""A smarthost stand-in: STARTTLS, then AUTH PLAIN, then one logged message per DATA (deployment/FR-368)."""
import base64
import socket
import ssl
import sys

port, cert, key, log = int(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
accept = sys.argv[5] == "accept"
context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
context.load_cert_chain(cert, key)


def record(line):
    with open(log, "a", encoding="utf-8") as out:
        out.write(line + "\n")


def serve(conn):
    reader = conn.makefile("rwb", buffering=0)

    def say(text):
        reader.write((text + "\r\n").encode())

    def line():
        return reader.readline().decode().rstrip("\r\n")

    say("220 smarthost.test ESMTP")
    authed = False
    tls = False
    while True:
        cmd = line()
        if not cmd:
            return
        word = cmd.split(" ")[0].upper()
        if word == "EHLO":
            say("250-smarthost.test")
            say("250-STARTTLS" if not tls else "250-AUTH PLAIN")
            say("250 8BITMIME")
        elif word == "STARTTLS":
            say("220 go ahead")
            conn = context.wrap_socket(conn, server_side=True)
            reader = conn.makefile("rwb", buffering=0)
            tls = True
        elif word == "AUTH":
            _, user, secret = base64.b64decode(cmd.split(" ")[2]).decode().split("\0")
            authed = accept and tls
            record(f"AUTH {user}" if authed else "AUTH refused")
            say("235 2.7.0 ok" if authed else "535 5.7.8 authentication failed")
        elif word in ("MAIL", "RCPT"):
            say("250 ok" if authed else "530 5.7.0 authentication required")
        elif word == "DATA":
            say("354 end with .")
            while line() != ".":
                pass
            record("MESSAGE")
            say("250 queued")
        elif word == "QUIT":
            say("221 bye")
            return
        else:
            say("250 ok")


listener = socket.socket()
listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
listener.bind(("127.0.0.1", port))
listener.listen(5)
while True:
    client, _ = listener.accept()
    try:
        serve(client)
    except (OSError, ssl.SSLError, ValueError):
        pass
    finally:
        client.close()
