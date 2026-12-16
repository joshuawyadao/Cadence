"""Keep one-time pairing credentials off disk and out of redirected output."""

import shutil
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
    print("On iPhone, open Saturday → Sync Apple Health.")
    print("Keep this code private. It grants access to the review for five minutes.")
    try:
        import qrcode
    except ImportError:
        print("Install the packages in requirements.txt for a QR code, or paste this code.")
    else:
        qr = qrcode.QRCode(border=4)
        qr.add_data(pairing)
        side = len(qr.get_matrix())
        width, height = shutil.get_terminal_size()
        rows = (side + 1) // 2 + 6
        if width >= max(80, side) and height >= rows:
            qr.print_ascii(tty=True)
        else:
            print(f"Paste the code below, or resize to 80 columns × {rows} rows and restart for QR.")
    print(pairing, flush=True)
