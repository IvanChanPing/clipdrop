#!/usr/bin/env python3
"""On-box loopback test for PROTOCOL.md v0 — the only runnable proof on this Linux box.

Proves: happy path (2 files + a 0-byte file, sha256 byte-compare sent-vs-received), and the
wrong-code reject path (ERR:badcode). Prints PROTOCOL-PASS on success; exits non-zero on any failure.

RUN:  python3 tools/test_protocol.py
STATUS: this IS the verification — run it, read PROTOCOL-PASS.
"""
import hashlib
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))


def sha(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def free_port() -> int:
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def start_receiver(port: int, out: str, code: str, reject: bool = False) -> subprocess.Popen:
    args = [sys.executable, os.path.join(HERE, "reference_receiver.py"),
            "--host", "127.0.0.1", "--port", str(port), "--code", code, "--out", out]
    if reject:
        args.append("--reject-code")
    p = subprocess.Popen(args, stderr=subprocess.PIPE)
    for _ in range(50):  # wait until the port is actually accepting
        try:
            socket.create_connection(("127.0.0.1", port), timeout=0.1).close()
            return p
        except OSError:
            time.sleep(0.05)
    raise RuntimeError("receiver did not come up")


def main() -> int:
    work = tempfile.mkdtemp(prefix="clipdrop_test_")
    src = [os.path.join(work, n) for n in ("photo0.jpg", "photo1.heic", "empty2.png")]
    open(src[0], "wb").write(os.urandom(200_000))       # ~200 KB
    open(src[1], "wb").write(os.urandom(3_000_000))     # ~3 MB (multi-chunk)
    open(src[2], "wb").write(b"")                        # 0-byte edge case
    code = "428913"

    # --- happy path ---
    out = os.path.join(work, "recv")
    port = free_port()
    rx = start_receiver(port, out, code)
    result = subprocess.run(
        [sys.executable, os.path.join(HERE, "mimic_sender.py"),
         "--host", "127.0.0.1", "--port", str(port), "--code", code, "--files", *src],
        capture_output=True, text=True)
    rx.terminate()
    if result.stdout.strip() != "OK":
        print(f"FAIL happy: sender said {result.stdout.strip()!r}; rx: {rx.stderr.read().decode()}")
        return 1
    got = sorted(os.path.join(out, f) for f in os.listdir(out))
    if len(got) != 3:
        print(f"FAIL happy: expected 3 files, got {got}")
        return 1
    for s, g in zip(src, got):  # names sort IMG_0000<IMG_0001<IMG_0002 == photo0<photo1<empty2 order
        if sha(s) != sha(g):
            print(f"FAIL happy: sha mismatch {s} vs {g}")
            return 1

    # --- wrong-code reject path ---
    port = free_port()
    rx = start_receiver(port, os.path.join(work, "recv2"), code)  # correct code -> exercises the real hello== compare
    result = subprocess.run(
        [sys.executable, os.path.join(HERE, "mimic_sender.py"),
         "--host", "127.0.0.1", "--port", str(port), "--code", "000000", "--files", src[0]],
        capture_output=True, text=True)
    rx.terminate()
    if result.stdout.strip() != "ERR:badcode":
        print(f"FAIL reject: expected ERR:badcode, got {result.stdout.strip()!r}")
        return 1

    shutil.rmtree(work, ignore_errors=True)
    print("PROTOCOL-PASS: happy(3 files incl 0-byte, sha256 match) + reject(ERR:badcode)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
