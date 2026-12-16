"""Keep one-time pairing credentials off disk and out of redirected output."""

import subprocess
import sys


def wifi_address():
    result = subprocess.run(["/usr/sbin/ipconfig", "getifaddr", "en0"],
                            capture_output=True, text=True, check=False)
    if result.returncode or not result.stdout.strip():
        raise ValueError("Specify your Mac’s local address with --receive MAC_IP.")
    return result.stdout.strip()


def present(pairing):
    if not sys.stdout.isatty():
        raise ValueError("Run --receive in a private terminal without redirecting its output.")
    print("\033[?1049h\033[H", end="")
    print("On your iPhone, open Saturday → Apple Health → Scan code.")
    print("Only pair your own devices. This code gives access to the review for five minutes.")
    try:
        import qrcode
    except ImportError:
        print("Install the packages in requirements.txt for a QR code, or paste this code.")
    else:
        qr = qrcode.QRCode(border=4)
        qr.add_data(pairing)
        qr.print_ascii(tty=True)
    print(pairing, flush=True)
