#!/usr/bin/env python3
"""ClipDrop sender-mimic — reproduces FileSender.swift's exact PROTOCOL.md v0 byte framing.

WHY: the Swift FileSender cannot compile or run on this Linux box, so this stands in for it to prove
the wire contract on-box and to drive tools/test_protocol.py. It is also a template for what the Swift
must emit (HELLO -> read ACK -> per file META+raw bytes -> DONE -> read ACK).

RUN:  python3 mimic_sender.py --host 127.0.0.1 --port 9999 --code 428913 --files a.jpg b.heic
STATUS: on-box runnable + tested (PROTOCOL-PASS).
"""
import argparse
import json
import mimetypes
import os
import socket
import sys


def send_frame(sock: socket.socket, payload: bytes) -> None:
    sock.sendall(len(payload).to_bytes(4, "big") + payload)


def recv_exact(sock: socket.socket, n: int) -> bytes:
    buf = bytearray()
    while len(buf) < n:
        chunk = sock.recv(n - len(buf))
        if not chunk:
            raise ConnectionError("peer closed")
        buf.extend(chunk)
    return bytes(buf)


def recv_frame(sock: socket.socket) -> bytes:
    n = int.from_bytes(recv_exact(sock, 4), "big")
    if n > 64 * 1024:  # enforce PROTOCOL.md's control-frame cap (both sides enforce it)
        raise ValueError(f"control frame too large: {n}")
    return recv_exact(sock, n) if n > 0 else b""


CHUNK = 64 * 1024  # matches the Swift's 64 KB disk reads; invisible on the wire


def send(host: str, port: int, code: str, files: list[str]) -> str:
    with socket.create_connection((host, port), timeout=30) as s:
        # Wait as long as the real iPhone does for the HELLO reply (FileSender.helloReplyTimeout = 120 s; the
        # Android consent window is 110 s). 30 s was shorter than a person tapping Accept (emulator 2026-12-09).
        s.settimeout(130)
        send_frame(s, f"HI:{code}".encode())
        reply = recv_frame(s)
        if reply != b"OK":
            return reply.decode(errors="replace")  # e.g. "ERR:badcode"
        for idx, path in enumerate(files):
            size = os.path.getsize(path)
            ext = os.path.splitext(path)[1].lstrip(".") or "bin"
            meta = {
                "v": 0,
                "name": f"IMG_{idx:04d}.{ext}",
                "mime": mimetypes.guess_type(path)[0] or "application/octet-stream",
                "size": size,
                "index": idx,
                "count": len(files),
            }
            send_frame(s, json.dumps(meta).encode("utf-8"))
            remaining = size  # send EXACTLY `size` bytes (the value in META), even if the file grew
            with open(path, "rb") as f:  # stream from disk, never whole file in RAM
                while remaining > 0:
                    b = f.read(min(CHUNK, remaining))
                    if not b:
                        raise IOError(f"{path} shrank below its stated size")
                    s.sendall(b)
                    remaining -= len(b)
        send_frame(s, b"")            # DONE (0-length control frame)
        return recv_frame(s).decode(errors="replace")  # "OK" or "ERR:<reason>"


def main() -> None:
    ap = argparse.ArgumentParser(description="ClipDrop sender-mimic (PROTOCOL.md v0)")
    ap.add_argument("--host", default="127.0.0.1")
    ap.add_argument("--port", type=int, default=9999)
    ap.add_argument("--code", default="428913")
    ap.add_argument("--files", nargs="*", default=[])  # 0 files allowed: HELLO -> DONE
    args = ap.parse_args()
    result = send(args.host, args.port, args.code, args.files)
    print(result)
    sys.exit(0 if result == "OK" else 1)


if __name__ == "__main__":
    main()
