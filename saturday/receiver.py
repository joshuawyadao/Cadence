"""One-use, locally paired TLS receiver for iPhone HealthKit changes."""

import base64
import hashlib
import hmac
from http.server import BaseHTTPRequestHandler, HTTPServer
from ipaddress import IPv4Address, IPv4Network
import os
from pathlib import Path
import secrets
import socket
import ssl
import subprocess
from tempfile import TemporaryDirectory
from threading import Timer
import time
from uuid import UUID

MAX_BODY = 64 * 1024 * 1024
_PRIVATE = tuple(IPv4Network(net) for net in ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16"))


def _certificate(folder, address):
    config = folder / "openssl.cnf"
    config.write_text("[req]\ndistinguished_name=subject\nx509_extensions=v3_req\nprompt=no\n"
                      "[subject]\nCN=Saturday one-use transfer\n"
                      "[v3_req]\nsubjectAltName=IP:" + address + "\n")
    key, cert = folder / "key.pem", folder / "cert.pem"
    subprocess.run(["/usr/bin/openssl", "req", "-x509", "-newkey", "rsa:2048", "-sha256",
                    "-nodes", "-days", "1", "-config", str(config), "-extensions", "v3_req",
                    "-keyout", str(key), "-out", str(cert)],
                   check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    key.chmod(0o600)
    digest = hashlib.sha256(ssl.PEM_cert_to_DER_cert(cert.read_text())).digest()
    return key, cert, base64.b64encode(digest).decode("ascii")


def _receive(address, revision, accept, present, *, allow_loopback=False, lifetime=300):
    ip = IPv4Address(address)
    if not (any(ip in network for network in _PRIVATE) or (allow_loopback and ip.is_loopback)):
        raise ValueError("Choose a private IPv4 address assigned to this Mac.")
    if revision != "-" and str(UUID(revision)) != revision:
        raise ValueError("Invalid revision.")
    token = base64.b64encode(secrets.token_bytes(32)).decode("ascii")
    deadline = time.monotonic() + lifetime

    class Receiver(HTTPServer):
        allow_reuse_address = False

        def server_bind(self):
            self.socket.bind(self.server_address)
            self.server_address = self.socket.getsockname()
            self.server_name = address
            self.server_port = self.server_address[1]

        def handle_error(self, _request, _client_address):
            # The standard handler prints request tracebacks to stderr.
            pass

        def get_request(self):
            connection, peer = self.socket.accept()
            connection.settimeout(min(3, max(0.1, deadline - time.monotonic())))
            try:
                wrapped = self.context.wrap_socket(connection, server_side=True, do_handshake_on_connect=False)
                wrapped.do_handshake()
                return wrapped, peer
            except Exception:
                connection.close()
                raise

    class Handler(BaseHTTPRequestHandler):
        protocol_version = "HTTP/1.1"

        def handle(self):
            # A trickle of bytes must not extend the pairing window indefinitely.
            def close_idle():
                try:
                    self.connection.shutdown(socket.SHUT_RDWR)
                except OSError:
                    pass

            self.expiry = Timer(max(0, deadline - time.monotonic()), close_idle)
            self.expiry.start()
            try:
                super().handle()
            finally:
                self.expiry.cancel()

        def log_message(self, *_args):
            pass

        def respond(self, code, body=b""):
            self.send_response(code)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Cache-Control", "no-store")
            self.send_header("Connection", "close")
            self.end_headers()
            try:
                self.wfile.write(body)
            except OSError:
                pass
            self.close_connection = True

        def do_POST(self):
            if self.path != "/update" or time.monotonic() >= deadline:
                self.respond(404)
                return
            supplied = self.headers.get("Authorization", "")
            if not supplied.isascii() or not hmac.compare_digest(supplied, "Bearer " + token):
                self.respond(401)
                return
            if self.headers.get("Transfer-Encoding") or len(self.headers.get_all("Content-Length", [])) != 1:
                self.respond(400)
                return
            try:
                size = int(self.headers["Content-Length"])
            except (TypeError, ValueError):
                self.respond(400)
                return
            if size < 1 or size > MAX_BODY or self.headers.get("Content-Type", "").split(";", 1)[0].strip() != "application/json":
                self.respond(413 if size > MAX_BODY else 400)
                return
            try:
                body = self.rfile.read(size)
                if len(body) != size or time.monotonic() >= deadline:
                    raise ValueError("Incomplete request")
                self.expiry.cancel()
                result = accept(body)
                if not isinstance(result, bytes):
                    raise TypeError("Expected an encoded review")
            except Exception:
                self.server.failed = True
                self.respond(400, b'{"error":"Unable to apply update"}')
                return
            self.server.complete = True
            self.respond(200, result)

    with TemporaryDirectory(prefix="saturday-receiver-") as temporary:
        os.chmod(temporary, 0o700)
        try:
            key, cert, fingerprint = _certificate(Path(temporary), address)
        except subprocess.CalledProcessError as exc:
            raise RuntimeError("Could not create a one-time TLS certificate.") from exc
        context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
        context.minimum_version = ssl.TLSVersion.TLSv1_2
        context.load_cert_chain(certfile=cert, keyfile=key)
        with Receiver((address, 0), Handler) as server:
            server.context = context
            server.complete = server.failed = False
            server.timeout = 1
            pairing = "|".join(("saturday1", address, str(server.server_port), fingerprint, token, revision))
            present(pairing)
            while not server.complete and not server.failed and time.monotonic() < deadline:
                try:
                    server.handle_request()
                except (OSError, ssl.SSLError):
                    # A peer that cannot finish TLS must not end the pairing window.
                    pass
            if server.failed:
                raise ValueError("Could not apply update. Check your local history and pair again.")
            if not server.complete:
                raise TimeoutError("The pairing window ended without a successful update.")


def receive(address: str, revision: str, accept, present) -> None:
    """Show one pairing string and accept one authenticated update within five minutes."""
    _receive(address, revision, accept, present)
