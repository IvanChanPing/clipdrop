#!/usr/bin/env python3
"""On-box loopback test for PROTOCOL.md v0 — the only runnable proof on this Linux box.

Proves: happy path (2 files + a 0-byte file, sha256 byte-compare sent-vs-received), the wrong-code
reject path (ERR:badcode), a zero-file session, META violations (out-of-order index, missing
index/count), the multibyte-name 255-UTF-8-byte cap, and that 5 bad codes close only their own
connections — a good-code transfer still succeeds after them (no global lockout).
Prints PROTOCOL-PASS on success; exits non-zero on any failure.

RUN:  python3 tools/test_protocol.py
STATUS: this IS the verification — run it, read PROTOCOL-PASS.
"""
import hashlib
import json
import os
import shutil
import socket
import subprocess
import sys
import tempfile
import threading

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


def _drain(pipe) -> None:
    for _ in pipe:
        pass


def start_receiver(port: int, out: str, code: str) -> subprocess.Popen:
    args = [sys.executable, os.path.join(HERE, "reference_receiver.py"),
            "--host", "127.0.0.1", "--port", str(port), "--code", code, "--out", out]
    p = subprocess.Popen(args, stderr=subprocess.PIPE, text=True)
    for line in p.stderr:  # block on the receiver's own "listening" line (no throwaway connection)
        if "listening" in line:
            threading.Thread(target=_drain, args=(p.stderr,), daemon=True).start()
            return p
    p.terminate()
    try:
        p.wait(timeout=5)
    except subprocess.TimeoutExpired:
        p.kill()
        p.wait()
    raise RuntimeError("receiver did not come up")


def raw_session(port: int, code: str, entries: list[tuple[bytes, bytes]], done: bool = True) -> str:
    """Raw-socket client: valid HELLO, custom META/body entries, optional DONE marker, then reply."""
    s = socket.socket()
    try:
        s.settimeout(10)
        s.connect(("127.0.0.1", port))
        hello = f"HI:{code}".encode()
        s.sendall(len(hello).to_bytes(4, "big") + hello)
        reply = _rx_frame(s)
        if reply != b"OK":
            return "no-OK-after-HELLO"
        for meta, body in entries:
            s.sendall(len(meta).to_bytes(4, "big") + meta + body)
        if done:
            s.sendall((0).to_bytes(4, "big"))
        return _rx_frame(s).decode()
    finally:
        s.close()


def raw_reply(port: int, code: str, meta: bytes, body: bytes = b"", done: bool = False) -> str:
    """Raw-socket client: valid HELLO, then one custom META frame (+ optional body and DONE
    marker) — returns the receiver's next reply frame (e.g. "OK" or "ERR:...")."""
    return raw_session(port, code, [(meta, body)], done=done)


def _rx_frame(s: socket.socket) -> bytes:
    n = int.from_bytes(_rx(s, 4), "big")
    return _rx(s, n)


def _rx(s: socket.socket, n: int) -> bytes:
    buf = bytearray()
    while len(buf) < n:
        c = s.recv(n - len(buf))
        if not c:
            raise ConnectionError("peer closed")
        buf.extend(c)
    return bytes(buf)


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

        # META enforcement: first file claiming index=1 must be rejected (ordering rule)
        port = free_port()
        receivers.append(start_receiver(port, os.path.join(work, "recv4"), code))
        bad = b'{"v":0,"name":"x.bin","mime":"application/octet-stream","size":1,"index":1,"count":2}'
        reply = raw_reply(port, code, bad)
        if not reply.startswith("ERR:"):
            print(f"FAIL meta: expected ERR:* for out-of-order index, got {reply!r}"); return 1

        # META enforcement: index/count are REQUIRED — a META without them must be rejected
        port = free_port()
        receivers.append(start_receiver(port, os.path.join(work, "recv5"), code))
        reply = raw_reply(port, code, b'{"v":0,"name":"x.bin","size":0}')
        if not reply.startswith("ERR:"):
            print(f"FAIL meta-required: expected ERR:* for missing index/count, got {reply!r}"); return 1

        # bad-code retry: 5 bad codes close only those connections; the legitimate sender then
        # connects with the right code and transfers — the listener never shuts down (no lockout)
        port = free_port()
        receivers.append(start_receiver(port, os.path.join(work, "recv6"), code))
        for _ in range(5):
            if send(port, "000000", []) != "ERR:badcode":
                print("FAIL retry: expected ERR:badcode"); return 1
        if send(port, code, [src[0]]) != "OK":
            print("FAIL retry: good code rejected after 5 bad codes (listener down?)"); return 1

        # multibyte name: 300 two-byte chars (600 B) -> saved name capped at <=255 UTF-8 bytes,
        # decodable (no split code point), file content intact
        port = free_port(); out_mb = os.path.join(work, "recv7")
        receivers.append(start_receiver(port, out_mb, code))
        mb_meta = json.dumps({"v": 0, "name": "é" * 300, "mime": "application/octet-stream",
                              "size": 3, "index": 0, "count": 1}).encode("utf-8")
        reply = raw_reply(port, code, mb_meta, body=b"abc", done=True)
        if reply != "OK":
            print(f"FAIL mbname: expected OK, got {reply!r}"); return 1
        names = os.listdir(out_mb)
        if len(names) != 1 or len(names[0].encode("utf-8")) > 255:
            print(f"FAIL mbname: bad saved name(s) {names!r}"); return 1
        if open(os.path.join(out_mb, names[0]), "rb").read() != b"abc":
            print("FAIL mbname: content mismatch"); return 1

        # duplicate long multibyte names: de-dupe suffix is also inside the 255-byte basename cap
        port = free_port(); out_dupe = os.path.join(work, "recv8")
        receivers.append(start_receiver(port, out_dupe, code))
        dupe_name = "é" * 300
        dupe_entries = [
            (json.dumps({"v": 0, "name": dupe_name, "mime": "application/octet-stream",
                         "size": 1, "index": 0, "count": 2}).encode("utf-8"), b"a"),
            (json.dumps({"v": 0, "name": dupe_name, "mime": "application/octet-stream",
                         "size": 1, "index": 1, "count": 2}).encode("utf-8"), b"b"),
        ]
        reply = raw_session(port, code, dupe_entries)
        if reply != "OK":
            print(f"FAIL dupename: expected OK, got {reply!r}"); return 1
        names = os.listdir(out_dupe)
        if len(names) != 2 or any(len(n.encode("utf-8")) > 255 for n in names):
            print(f"FAIL dupename: bad saved name(s) {names!r}"); return 1
        bodies = sorted(open(os.path.join(out_dupe, n), "rb").read() for n in names)
        if bodies != [b"a", b"b"]:
            print(f"FAIL dupename: content mismatch {bodies!r}"); return 1

        print("PROTOCOL-PASS: happy(3 files incl 0-byte, sha256 match) + reject(ERR:badcode) "
              "+ zero-file(OK) + meta-violations(ERR: out-of-order, missing index/count) "
              "+ bad-code-then-good-code retry (listener stays up) + multibyte-name 255-byte cap "
              "+ duplicate-name suffix cap")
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
