#!/usr/bin/env python3
"""ClipDrop reference receiver — the executable spec for PROTOCOL.md v0.

WHAT: a stdlib TCP server that receives files from the iOS App Clip sender (or the Android receiver's
future ServerSocket, which must byte-match this). It is the on-box test listener for the §6 device
test (run it in Termux behind the Android hotspot) and the contract the Android receiver is verified
against.

WHY: proves the wire framing/META/ACK end-to-end on the box (no Mac needed), and gives the §6 test a
listener that actually validates the code + framing + ACK (unlike `nc`).

RUN:  python3 reference_receiver.py --port 9999 --code 428913 --out /tmp/clipdrop_recv [--reject-code]
STATUS: on-box runnable + tested via tools/test_protocol.py (PROTOCOL-PASS). Device path untested.
"""
import argparse
import hmac
import json
import os
import socket
import sys

MAX_CTRL = 64 * 1024                  # max HELLO/META/reply control-frame size
MAX_FILE = 4 * 1024 * 1024 * 1024     # 4 GiB per-file cap
MAX_FILES = 10000                     # max files per session (disk-fill guard)
MAX_NAME = 255                        # max filename bytes after sanitization


def recv_exact(sock: socket.socket, n: int) -> bytes:
    """Read exactly n bytes or raise — TCP may deliver a frame across several segments."""
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(min(65536, n - len(buf)))
        if not chunk:
            raise ConnectionError(f"peer closed with {len(buf)}/{n} bytes read")
        buf.extend(chunk)
    return bytes(buf)


def send_frame(sock: socket.socket, payload: bytes) -> None:
    sock.sendall(len(payload).to_bytes(4, "big") + payload)


def recv_frame(sock: socket.socket) -> bytes:
    """Read one control frame; returns b'' for the DONE (N==0) marker."""
    n = int.from_bytes(recv_exact(sock, 4), "big")
    if n > MAX_CTRL:
        raise ValueError(f"control frame too large: {n}")
    return recv_exact(sock, n) if n > 0 else b""


def handle(conn: socket.socket, expected_code: str, out_dir: str, reject_code: bool) -> None:
    conn.settimeout(30)  # a stalled peer must not hang the single-threaded accept loop forever
    hello = recv_frame(conn)
    print(f"[recv] HELLO {hello!r}", file=sys.stderr)
    ok = (not reject_code) and hmac.compare_digest(hello, f"HI:{expected_code}".encode())
    if not ok:
        send_frame(conn, b"ERR:badcode")
        print("[recv] rejected HELLO -> ERR:badcode", file=sys.stderr)
        return
    send_frame(conn, b"OK")

    os.makedirs(out_dir, exist_ok=True)
    saved = []
    try:
        while True:
            n = int.from_bytes(recv_exact(conn, 4), "big")
            if n == 0:  # DONE marker (a 0-length control frame)
                break
            if n > MAX_CTRL:
                raise ValueError(f"meta frame too large: {n}")
            if len(saved) >= MAX_FILES:
                raise ValueError("too many files")
            meta = json.loads(recv_exact(conn, n).decode("utf-8"))
            if not isinstance(meta, dict) or meta.get("v") != 0:
                raise ValueError("bad or unversioned META")
            size = meta.get("size")
            if not isinstance(size, int) or isinstance(size, bool) or size < 0 or size > MAX_FILE:
                raise ValueError(f"bad size: {size!r}")  # bool is an int subclass -> reject it too
            # sanitize name: drop control chars, treat "\\" as a separator, basename, cap length, fallback
            raw = "".join(c for c in str(meta.get("name", "")) if c >= " ").replace("\\", "/").strip()
            name = os.path.basename(raw)[:MAX_NAME]
            if name in ("", ".", ".."):
                name = f"file_{len(saved)}"
            path = os.path.join(out_dir, name)
            i = 1
            stem, ext = os.path.splitext(name)
            while os.path.exists(path):  # de-dupe like the OS: "IMG_0001 (1).heic"
                path = os.path.join(out_dir, f"{stem} ({i}){ext}")
                i += 1
            # stream to a .part temp, atomically rename onto the final path only after ALL size bytes
            # arrive -> a truncated/aborted transfer never leaves a partial file under the real name.
            tmp = path + ".part"
            remaining = size
            try:
                with open(tmp, "wb") as f:
                    while remaining > 0:
                        chunk = conn.recv(min(65536, remaining))
                        if not chunk:
                            raise ConnectionError("peer closed mid-file")
                        f.write(chunk)
                        remaining -= len(chunk)
                os.replace(tmp, path)  # atomic on POSIX
            except BaseException:
                try:
                    os.unlink(tmp)
                except OSError:
                    pass
                raise
            saved.append(path)
            print(f"[recv] file {meta.get('index')}/{meta.get('count')} "
                  f"{name} {size}B -> {path}", file=sys.stderr)
    except (OSError, ValueError, KeyError) as exc:
        send_frame(conn, f"ERR:{type(exc).__name__}".encode())
        print(f"[recv] failure -> ERR: {exc}", file=sys.stderr)
        return
    send_frame(conn, b"OK")
    print(f"[recv] DONE -> OK ({len(saved)} files)", file=sys.stderr)


def main() -> None:
    ap = argparse.ArgumentParser(description="ClipDrop reference receiver (PROTOCOL.md v0)")
    ap.add_argument("--port", type=int, default=9999)
    ap.add_argument("--code", default="428913")
    ap.add_argument("--out", default="/tmp/clipdrop_recv")
    ap.add_argument("--host", default="0.0.0.0")
    ap.add_argument("--once", action="store_true", help="handle one connection then exit")
    ap.add_argument("--reject-code", action="store_true", help="force ERR:badcode (test the reject path)")
    args = ap.parse_args()

    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((args.host, args.port))
    srv.listen(1)
    print(f"[recv] listening {args.host}:{args.port} code={args.code} out={args.out}", file=sys.stderr)
    while True:
        conn, addr = srv.accept()
        print(f"[recv] connection from {addr}", file=sys.stderr)
        try:
            handle(conn, args.code, args.out, args.reject_code)
        except (ConnectionError, ValueError, socket.timeout) as exc:
            print(f"[recv] connection error: {exc}", file=sys.stderr)
        finally:
            conn.close()
        if args.once:
            break


if __name__ == "__main__":
    main()
