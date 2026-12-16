"""Synthetic wire checks for the one-use Mac transfer receiver."""

import base64
import hashlib
import http.client
import io
import queue
import socket
import ssl
import threading
import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from unittest.mock import MagicMock, patch

from saturday.pairing import present
from saturday.receiver import MAX_BODY, _certificate, _receive


class ReceiverTests(unittest.TestCase):
    def test_pairing_is_terminal_only_and_small_windows_have_a_fallback(self):
        with patch("sys.stdout", new_callable=io.StringIO) as redirected:
            with self.assertRaises(ValueError):
                present("synthetic-code")
            self.assertEqual(redirected.getvalue(), "")

        library = MagicMock()
        qr = library.QRCode.return_value
        qr.get_matrix.return_value = [None] * 57
        with patch.dict("sys.modules", qrcode=library), patch("sys.stdout") as terminal:
            terminal.isatty.return_value = True
            with patch("shutil.get_terminal_size", return_value=(80, 24)):
                present("synthetic-code")
                qr.print_ascii.assert_not_called()
                terminal.write.assert_any_call("synthetic-code")
            with patch("shutil.get_terminal_size", return_value=(100, 50)):
                present("synthetic-code")
                qr.print_ascii.assert_called_once_with(tty=True)

    def start_receiver(self, accept=lambda body: b'{"version":1}', lifetime=8):
        ready = queue.Queue()
        errors = queue.Queue()
        def run():
            try:
                _receive("127.0.0.1", "-", accept, ready.put, allow_loopback=True, lifetime=lifetime)
            except Exception as exc:
                errors.put(exc)
        thread = threading.Thread(target=run, daemon=True)
        thread.start()
        pairing = ready.get(timeout=5)
        fields = pairing.split("|")
        self.assertEqual((fields[0], fields[1], fields[5]), ("saturday1", "127.0.0.1", "-"))
        self.addCleanup(thread.join, lifetime + 2)
        return fields, thread, errors

    def post(self, fields, token=None, body=b'{}', **headers):
        _, host, port, fingerprint, secret, _ = fields
        context = ssl._create_unverified_context()
        connection = http.client.HTTPSConnection(host, int(port), context=context, timeout=3)
        connection.connect()
        actual = base64.b64encode(hashlib.sha256(connection.sock.getpeercert(binary_form=True)).digest()).decode()
        self.assertEqual(actual, fingerprint)
        outgoing = {"Authorization": "Bearer " + (secret if token is None else token),
                    "Content-Type": "application/json"}
        outgoing.update(headers)
        connection.request("POST", "/update", body=body, headers=outgoing)
        response = connection.getresponse()
        data = response.read()
        connection.close()
        return response.status, data

    def test_encrypted_transfer_and_one_use(self):
        received = []
        fields, thread, errors = self.start_receiver(lambda body: received.append(body) or b'{"version":1}')
        self.assertEqual(self.post(fields, body=b'{"samples":[]}'), (200, b'{"version":1}'))
        thread.join(timeout=3)
        self.assertFalse(thread.is_alive())
        self.assertTrue(errors.empty())
        self.assertEqual(received, [b'{"samples":[]}'])
        with self.assertRaises((ConnectionRefusedError, OSError)):
            self.post(fields)

    def test_rejects_wrong_secret_and_large_body(self):
        received = []
        fields, thread, errors = self.start_receiver(lambda body: received.append(body) or b'{}')
        self.assertEqual(self.post(fields, token="incorrect")[0], 401)
        self.assertEqual(self.post(fields, **{"Content-Length": str(MAX_BODY + 1)})[0], 413)
        self.assertEqual(self.post(fields)[0], 200)
        thread.join(timeout=3)
        self.assertEqual(received, [b'{}'])
        self.assertTrue(errors.empty())

    def test_invalid_address_and_revision(self):
        for host in ("127.0.0.1", "8.8.8.8", "::1"):
            with self.subTest(host=host), self.assertRaises(ValueError):
                _receive(host, "-", lambda body: b'{}', lambda pairing: None)
        with self.assertRaises(ValueError):
            _receive("192.168.1.2", "bad", lambda body: b'{}', lambda pairing: None)

    def test_new_pairings_have_distinct_certificate_pins(self):
        with TemporaryDirectory() as first, TemporaryDirectory() as second:
            *_, first_pin = _certificate(Path(first), "127.0.0.1")
            *_, second_pin = _certificate(Path(second), "127.0.0.1")
        self.assertNotEqual(first_pin, second_pin)
        self.assertEqual(len(base64.b64decode(first_pin)), 32)

    def test_error_response_does_not_expose_payload(self):
        def reject(body):
            raise ValueError("secret sensitive sample " + body.decode())
        fields, thread, errors = self.start_receiver(reject)
        code, body = self.post(fields, body=b'{"private":"test"}')
        self.assertEqual(code, 400)
        self.assertNotIn(b'private', body)
        self.assertNotIn(b'secret', body)
        thread.join(timeout=3)
        self.assertIsInstance(errors.get_nowait(), ValueError)

    def test_unclaimed_pairing_expires(self):
        _, thread, errors = self.start_receiver(lifetime=1)
        thread.join(timeout=3)
        self.assertIsInstance(errors.get_nowait(), TimeoutError)
