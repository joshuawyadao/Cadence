#!/bin/sh
# Exercise the iPhone transfer code against a real one-use TLS receiver on loopback.
set -eu
output=$(mktemp -d "${TMPDIR:-/tmp}/SaturdaySync.XXXXXX")
swiftc -D SYNC_TESTING Dashboard/History.swift Dashboard/HealthSync.swift Dashboard/HealthTransfer.swift \
    Dashboard/PeerTransport.swift Dashboard/SyncLink.swift \
    tests/CheckHealthSync.swift -o "$output/check"
python3 -B - "$output" <<'PY'
from contextlib import closing
from datetime import date
from pathlib import Path
from subprocess import Popen, PIPE
import sys
from tempfile import TemporaryDirectory

from saturday.__main__ import _generate
from saturday.healthkit import revision
from saturday.receiver import _receive
from saturday.review import review
from saturday.store import connect

end = date(2024, 3, 30)
with TemporaryDirectory() as tmp, closing(connect(":memory:")) as db:
    root = Path(tmp)
    with Popen([str(Path(sys.argv[1]) / "check"), str(root / "progress")],
               stdin=PIPE, text=True) as client:
        def present(pairing):
            print(pairing, file=client.stdin, flush=True)

        def accept(body):
            result = _generate(db, end, root / "Saturday.html", root / "Saturday.json", body)
            if index == 1:
                assert review(db, end)["trends"]["steps"]["recent"]["average"] == 310
                return b"{}"  # Commit succeeded but the phone cannot decode the receipt.
            return result

        for index in range(3):
            _receive("127.0.0.1", revision(db), accept, present, allow_loopback=True, lifetime=15)
        assert client.wait(timeout=10) == 0
        assert db.execute("SELECT count(*) FROM health_updates").fetchone()[0] == 3
PY
