#!/usr/bin/env python3
"""fake_android_peer.py — stands in for the Android phone in the Simulator transfer test.

WHAT: mimics the Android side of the App Clip flow exactly as specified in docs/PROTOCOL.md
("App Clip reverse rendezvous" + "Receive sub-mode") and android/.../ReverseBootstrapServer.kt:
  1. builds a fresh invocation URL (host/port/code/name/mode + bp/ba/bt bootstrap credentials),
  2. serves POST /clipdrop/v0/bootstrap (54-byte CDB0 envelope, HMAC-SHA256 checked, one use),
  3. replies 202, then DIALS BACK to the clip's listener at the HTTP peer address,
  4. runs protocol v0 on that socket:
       --mode recv : Android RECEIVES (iPhone sends)  -> reuses reference_receiver.handle()
       --mode send : Android SENDS (iPhone receives)  -> HI/OK, META+raw per file, DONE, final OK.
WHY: GitHub's macOS Simulator has no Android phone, no hotspot and no NFC; this lets the REAL App Clip
code run its real send/receive path end to end against a peer that follows the same contract.
USED BY: .github/workflows/clip-sim-transfer.yml. Also `make-pngs` writes test images for the
Simulator photo library (stdlib only, no PIL).
STATUS: written 2026-12-07; first exercised by the clip-sim-transfer workflow.
"""
import argparse
import signal
import base64
import hashlib
import hmac
import json
import mimetypes
import os
import secrets
import socket
import struct
import sys
import time
import urllib.parse
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import reference_receiver as rr  # noqa: E402  (same folder; v0 framing + receiver)

ENVELOPE_SIZE = 54
MAX_HEADER = 8 * 1024


def log(msg: str) -> None:
    print(f"[fake-android {time.strftime('%H:%M:%S')}] {msg}", flush=True)


def sha256_file(path: str) -> str:
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 16), b""):
            h.update(chunk)
    return h.hexdigest()


# ---------------------------------------------------------------- test images
def write_png(path: str, w: int, h: int, rgb: tuple) -> None:
    rows = []
    for y in range(h):
        row = bytearray(b"\x00")
        for x in range(w):
            row += bytes(((rgb[0] + x) % 256, (rgb[1] + y) % 256, rgb[2]))
        rows.append(bytes(row))
    raw = b"".join(rows)

    def chunk(tag: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    with open(path, "wb") as f:
        f.write(png)


def cmd_make_pngs(args) -> None:
    os.makedirs(args.dir, exist_ok=True)
    colors = [(200, 40, 40), (40, 160, 60), (40, 80, 200), (220, 180, 30)]
    for i in range(args.count):
        p = os.path.join(args.dir, f"{args.prefix}{i}.png")
        write_png(p, 320, 240, colors[i % len(colors)])
        log(f"made {p} {os.path.getsize(p)}B sha256={sha256_file(p)}")


# ---------------------------------------------------------------- bootstrap HTTP
def read_header(conn: socket.socket) -> bytes:
    data = bytearray()
    while b"\r\n\r\n" not in data:
        if len(data) > MAX_HEADER:
            raise ValueError("header too large")
        b = conn.recv(1)
        if not b:
            raise ConnectionError("closed during header")
        data += b
    return bytes(data)


def respond(conn: socket.socket, code: int, reason: str) -> None:
    conn.sendall(f"HTTP/1.1 {code} {reason}\r\nContent-Length: 0\r\nConnection: close\r\n\r\n".encode("latin-1"))


def authenticate(body: bytes, attempt: bytes, secret: bytes):
    """Byte-exact port of authenticateBootstrapEnvelope (ReverseBootstrapServer.kt)."""
    if len(body) != ENVELOPE_SIZE or body[:4] != b"CDB0":
        return None, "bad size/magic"
    if not hmac.compare_digest(body[4:20], attempt):
        return None, "attempt mismatch"
    port = int.from_bytes(body[20:22], "big")
    if port == 0:
        return None, "port 0"
    mac = hmac.new(secret, body[:22], hashlib.sha256).digest()
    if not hmac.compare_digest(mac, body[22:54]):
        return None, "bad mac"
    return port, "ok"


# ---------------------------------------------------------------- v0 sessions
def session_android_receives(sock: socket.socket, code: str, out_dir: str,
                             behavior: str = "normal", consent_delay: float = 2.0) -> dict:
    """mode=recv: iPhone sends. reference_receiver.handle owns HELLO/META/raw/DONE validation.
    Like the real Android, the HELLO OK waits for the recipient's consent (consent_delay seconds);
    behavior=decline answers ERR:declined instead (PROTOCOL.md consent gate)."""
    before = set(os.listdir(out_dir)) if os.path.isdir(out_dir) else set()

    def consent() -> bool:
        log(f"waiting {consent_delay}s for recipient consent (behavior={behavior})")
        time.sleep(consent_delay)
        return behavior != "decline"

    rejected = rr.handle(sock, code, out_dir, False, consent=consent)
    files = []
    for name in sorted(set(os.listdir(out_dir)) - before):
        p = os.path.join(out_dir, name)
        if os.path.isfile(p) and not name.startswith(".clipdrop_"):
            files.append({"name": name, "size": os.path.getsize(p), "sha256": sha256_file(p)})
    return {"rejected_hello": rejected, "received": files}


def session_android_sends(sock: socket.socket, code: str, paths: list, behavior: str = "normal") -> dict:
    """mode=send: iPhone receives. PROTOCOL.md 'Receive sub-mode (mode=send, normative)'.
    behavior=drop sends half of the first file and closes, like an Android dropping mid-transfer."""
    sock.settimeout(60)
    hello = rr.recv_frame(sock)
    log(f"HELLO {hello!r}")
    if not hmac.compare_digest(hello, f"HI:{code}".encode()):
        rr.send_frame(sock, b"ERR:badcode")
        return {"hello": "badcode"}
    rr.send_frame(sock, b"OK")
    sent = []
    for i, p in enumerate(paths):
        with open(p, "rb") as f:
            data = f.read()
        mime = mimetypes.guess_type(p)[0] or "application/octet-stream"
        meta = {"v": 0, "name": os.path.basename(p), "mime": mime, "size": len(data),
                "index": i, "count": len(paths)}
        rr.send_frame(sock, json.dumps(meta).encode())
        if behavior == "drop":
            sock.sendall(data[: len(data) // 2])
            log(f"DROP after {len(data) // 2}/{len(data)}B of {meta['name']}")
            return {"hello": "ok", "dropped_after": len(data) // 2, "dropped_file": meta["name"]}
        if behavior == "slow":
            # Trickle 8 KiB every 0.4 s (~20 KB/s) so the clip can be sent to the background mid-file
            # (background/resume probe, user 2026-12-08). A blocked send past the 60 s socket timeout
            # raises and lands in result["error"].
            for off in range(0, len(data), 8192):
                sock.sendall(data[off:off + 8192])
                time.sleep(0.4)
            log(f"slow-sent {meta['name']} {len(data)}B")
        else:
            sock.sendall(data)
        sent.append({"name": meta["name"], "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
        log(f"sent {meta['name']} {len(data)}B")
    if behavior == "nodone":
        # Every byte arrives but DONE never does: the clip must NOT show completion (Codex plan review P1-3).
        log("NODONE: all files sent, closing without DONE")
        return {"hello": "ok", "sent": sent, "withheld_done": True}
    sock.sendall(b"\x00\x00\x00\x00")  # DONE
    final = rr.recv_frame(sock)
    log(f"final reply {final!r}")
    return {"hello": "ok", "sent": sent, "final_reply": final.decode("utf-8", "replace")}


# ---------------------------------------------------------------- serve
def cmd_serve(args) -> None:
    attempt = secrets.token_bytes(16)
    secret = secrets.token_bytes(32)
    send_paths = sorted(args.send_files or [])
    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind((args.ip, 0))
    srv.listen(4)
    bp = srv.getsockname()[1]
    q = {"ssid": "ClipDropSim", "pass": "simhotspot1", "host": args.ip, "port": "9999",
         "code": args.code, "name": args.name, "mode": args.mode, "bp": str(bp),
         "ba": attempt.hex(), "bt": base64.urlsafe_b64encode(secret).rstrip(b"=").decode()}
    if args.mode == "send":
        q["n"] = str(len(send_paths))
        q["bytes"] = str(sum(os.path.getsize(p) for p in send_paths))
    url = "https://clipdrop.example/s?" + urllib.parse.urlencode(q, quote_via=urllib.parse.quote)  # %20 like the app's InvocationUrl.enc
    # behavior=badauth: the link carries one secret but the server checks another -> every POST is 403.
    if args.behavior == "badauth":
        secret = secrets.token_bytes(32)
    # behavior=badcode: the link carries args.code but the receiver expects a different code.
    check_code = "999999" if args.behavior == "badcode" else args.code
    # SIGTERM from the workflow must still write the result JSON (finally block below).
    signal.signal(signal.SIGTERM, lambda *_: (_ for _ in ()).throw(SystemExit(0)))
    with open(args.url_file, "w") as f:
        f.write(url)
    log(f"bootstrap listening {args.ip}:{bp} mode={args.mode} (url written; secret not logged)")

    result = {"mode": args.mode, "bootstrap_port": bp, "requests": [], "session": None, "error": None}
    deadline = time.time() + args.timeout
    try:
        while time.time() < deadline:
            srv.settimeout(max(1.0, deadline - time.time()))
            try:
                conn, addr = srv.accept()
            except socket.timeout:
                break
            peer_ip = addr[0]
            req = {"from": peer_ip}
            try:
                conn.settimeout(8)
                header = read_header(conn)
                lines = header.decode("latin-1").split("\r\n")
                req["request_line"] = lines[0]
                req["header_names"] = [l.split(":", 1)[0] for l in lines[1:] if ":" in l]
                length = None
                for l in lines[1:]:
                    if ":" in l and l.split(":", 1)[0].strip().lower() == "content-length":
                        length = int(l.split(":", 1)[1].strip())
                if lines[0] != "POST /clipdrop/v0/bootstrap HTTP/1.1":
                    respond(conn, 404, "Not Found"); req["status"] = 404; continue
                if length != ENVELOPE_SIZE:
                    respond(conn, 400, "Bad Request"); req["status"] = 400; continue
                body = rr.recv_exact(conn, length)
                port, why = authenticate(body, attempt, secret)
                req["auth"] = why
                if port is None:
                    respond(conn, 403, "Forbidden"); req["status"] = 403; continue
                respond(conn, 202, "Accepted")
                req["status"] = 202
                req["listener_port"] = port
            except Exception as exc:  # keep the attempt usable on a malformed request
                req["error"] = repr(exc)
                continue
            finally:
                result["requests"].append(req)
                log(f"bootstrap request {req}")
                conn.close()
            # Authenticated: dial back exactly like ReverseBootstrapServer.runSession.
            log(f"dialing back {peer_ip}:{port}")
            sock = socket.create_connection((peer_ip, port), timeout=8)
            sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
            try:
                if args.mode == "recv":
                    result["session"] = session_android_receives(sock, check_code, args.out,
                                                                 args.behavior, args.consent_delay)
                else:
                    result["session"] = session_android_sends(sock, check_code, send_paths, args.behavior)
            finally:
                sock.close()
            break
    except Exception as exc:
        result["error"] = repr(exc)
        log(f"error {exc!r}")
    finally:
        srv.close()
        with open(args.result, "w") as f:
            json.dump(result, f, indent=2)
        log(f"result {json.dumps(result)}")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    sub = ap.add_subparsers(dest="cmd", required=True)
    mk = sub.add_parser("make-pngs")
    mk.add_argument("dir")
    mk.add_argument("count", type=int)
    mk.add_argument("--prefix", default="clipdrop_seed_")
    sv = sub.add_parser("serve")
    sv.add_argument("--ip", required=True)
    sv.add_argument("--mode", choices=["recv", "send"], required=True)
    sv.add_argument("--code", default="428913")
    sv.add_argument("--name", default="Fake Android")
    sv.add_argument("--out", default="out/android-received")
    sv.add_argument("--send-files", nargs="*")
    sv.add_argument("--url-file", required=True)
    sv.add_argument("--result", required=True)
    sv.add_argument("--timeout", type=float, default=300)
    sv.add_argument("--behavior", default="normal", choices=["normal", "decline", "badcode", "badauth", "drop", "nodone", "slow"],
                    help="normal | decline (recv: ERR:declined) | badcode (ERR:badcode) | "
                         "badauth (bootstrap always 403) | drop (send: close mid-file) | "
                         "nodone (send: all bytes, then close without DONE) | slow (send: ~20 KB/s trickle)")
    sv.add_argument("--consent-delay", type=float, default=2.0,
                    help="seconds the Android 'recipient' takes to accept before the HELLO OK")
    args = ap.parse_args()
    if args.cmd == "make-pngs":
        cmd_make_pngs(args)
    else:
        os.makedirs(args.out, exist_ok=True)
        cmd_serve(args)


if __name__ == "__main__":
    main()
