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
    p = subprocess.Popen(args, stderr=subprocess.PIPE, text=True)
    for line in p.stderr:  # block on the receiver's own "listening" line (no throwaway connection)
        if "listening" in line:
            return p
    raise RuntimeError("receiver did not come up")


def send(port: int, use_code: str, files: list) -> str:
    return subprocess.run(
        [sys.executable, os.path.join(HERE, "mimic_sender.py"),
         "--host", "127.0.0.1", "--port", str(port), "--code", use_code, "--files", *files],
        capture_output=True, text=True).stdout.strip()


def main() -> int:
    work = tempfile.mkdtemp(prefix="clipdrop_test_")
    receivers = []
    try:
        src = [os.path.join(work, n) for n in ("photo0.jpg", "photo1.heic", "empty2.png")]
        open(src[0], "wb").write(os.urandom(200_000))       # ~200 KB
        open(src[1], "wb").write(os.urandom(3_000_000))     # ~3 MB (multi-chunk)
        open(src[2], "wb").write(b"")                        # 0-byte edge case
        code = "428913"

        # happy path: 3 files incl 0-byte, sha256 byte-compare
        out = os.path.join(work, "recv"); port = free_port()
        receivers.append(start_receiver(port, out, code))
        if send(port, code, src) != "OK":
            print("FAIL happy: sender did not get OK"); return 1
        got = sorted(os.path.join(out, f) for f in os.listdir(out))
        if len(got) != 3:
            print(f"FAIL happy: expected 3 files, got {got}"); return 1
        for s, g in zip(src, got):  # IMG_0000<IMG_0001<IMG_0002 == photo0<photo1<empty2 order
            if sha(s) != sha(g):
                print(f"FAIL happy: sha mismatch {s} vs {g}"); return 1

        # wrong-code reject: receiver has the correct code -> exercises the real hello== compare
        port = free_port()
        receivers.append(start_receiver(port, os.path.join(work, "recv2"), code))
        if send(port, "000000", [src[0]]) != "ERR:badcode":
            print("FAIL reject: expected ERR:badcode"); return 1

        # zero-file session: HELLO -> DONE with no files
        port = free_port()
        receivers.append(start_receiver(port, os.path.join(work, "recv3"), code))
        if send(port, code, []) != "OK":
            print("FAIL zero-file: expected OK"); return 1

        print("PROTOCOL-PASS: happy(3 files incl 0-byte, sha256 match) + reject(ERR:badcode) + zero-file(OK)")
        return 0
    finally:
        for p in receivers:
            p.terminate()
            try:
                p.wait(timeout=5)
            except subprocess.TimeoutExpired:
                p.kill()
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
