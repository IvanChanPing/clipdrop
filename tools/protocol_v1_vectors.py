#!/usr/bin/env python3
"""ClipDrop protocol-v1 GOLDEN VECTOR generator (executable spec for the crypto layer).

WHAT: computes the byte-exact key schedule + a sample authenticated frame for ClipDrop protocol-v1,
so the iOS (CryptoKit) and Android (JCA) implementations can assert identical bytes.
SUITE (frozen 2026-08-12): X25519 (ephemeral ECDH) + HKDF-SHA256 + ChaCha20-Poly1305, per-direction
counter nonces. Session channel AND the one-shot bootstrap body use this one construction (bootstrap
gets its own derived key + single-use nonce; no HPKE). See docs/PROTOCOL.md §v1 and
memory reference_clipdrop_protocol_v1_crypto_2026_08_12.

Run: python3 tools/protocol_v1_vectors.py   -> prints hex vectors; --check re-derives and asserts.
Grounded in cryptography>=48 (RFC 7748 / 5869 / 8439 primitives). Fixed test inputs below are NOT
production keys; they exist only to pin the wire format.
"""
import hashlib, hmac, sys
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.kdf.hkdf import HKDFExpand
from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305

SUITE_ID = b"\x00\x01"                 # 0x0001 = X25519_HKDF_SHA256_CHACHA20POLY1305
PROTO    = b"clipdrop-v1"             # domain-separation label (version-bound)
VERSION  = 1

# ---- canonical binary encoding: every field = uint32_be length prefix || raw bytes (pitfall 4) ----
def lp(b: bytes) -> bytes:
    return len(b).to_bytes(4, "big") + b

def canon(*fields: bytes) -> bytes:
    return b"".join(lp(f) for f in fields)

# ---- HKDF: extract once (PRK), then labeled expands (pitfall 3) ----
def hkdf_extract(salt: bytes, ikm: bytes) -> bytes:
    return hmac.new(salt, ikm, hashlib.sha256).digest()

def hkdf_expand(prk: bytes, info: bytes, length: int) -> bytes:
    return HKDFExpand(algorithm=hashes.SHA256(), length=length, info=info).derive(prk)

# ---- nonce: 4-byte derived direction prefix || uint64_be counter (pitfall 5) ----
def nonce(prefix4: bytes, counter: int) -> bytes:
    assert len(prefix4) == 4 and 0 <= counter < 2**64
    return prefix4 + counter.to_bytes(8, "big")

# ---- fixed test inputs (pin the format; NOT secrets) ----
IOS_PRIV     = bytes(range(32))                              # 00..1f
AND_PRIV     = bytes(range(32, 64))                          # 20..3f
SID          = bytes.fromhex("0123456789abcdef0123456789abcdef")   # 16-byte session id
ATTEMPT_ID   = (1).to_bytes(4, "big")
TRANSPORT    = b"hotspot"
IOS_NONCE    = bytes([0xA1]) * 32
AND_NONCE    = bytes([0xB2]) * 32
TAP1_URL     = b"https://clip.example/s?sid=0123456789abcdef&aq=1"   # exact bytes hashed, not rebuilt

def derive():
    ios_sk = X25519PrivateKey.from_private_bytes(IOS_PRIV)
    and_sk = X25519PrivateKey.from_private_bytes(AND_PRIV)
    ios_pub = ios_sk.public_key().public_bytes_raw()        # RFC7748 raw 32B (pitfall 2)
    and_pub = and_sk.public_key().public_bytes_raw()
    shared  = ios_sk.exchange(X25519PublicKey.from_public_bytes(and_pub))
    if shared == bytes(32):                                 # reject all-zero / low-order (pitfall 2)
        raise ValueError("all-zero shared secret")

    # transcript hash TH (fixed field order; hash exact Tap-1 URL bytes)
    th = hashlib.sha256(canon(
        PROTO, SUITE_ID, SID, ATTEMPT_ID, TRANSPORT,
        TAP1_URL, and_pub, ios_pub, and_nonce := AND_NONCE, ios_nonce := IOS_NONCE,
    )).digest()

    prk = hkdf_extract(salt=th, ikm=shared)                 # PRK = HKDF-Extract(salt=TH, IKM=ECDH)
    def L(purpose: bytes) -> bytes:                          # labeled, version+suite-bound info
        return canon(PROTO, SUITE_ID, purpose)
    keys = {
        "K_c2s":        hkdf_expand(prk, L(b"key ios->android"), 32),
        "K_s2c":        hkdf_expand(prk, L(b"key android->ios"), 32),
        "K_boot":       hkdf_expand(prk, L(b"key bootstrap"), 32),
        "K_conf_ios":   hkdf_expand(prk, L(b"confirm ios"), 32),
        "K_conf_and":   hkdf_expand(prk, L(b"confirm android"), 32),
        "NP_c2s":       hkdf_expand(prk, L(b"nonce-prefix ios->android"), 4),
        "NP_s2c":       hkdf_expand(prk, L(b"nonce-prefix android->ios"), 4),
        "NP_boot":      hkdf_expand(prk, L(b"nonce-prefix bootstrap"), 4),
    }
    return th, prk, keys, ios_pub, and_pub, th

def sample_frame(keys, th):
    # first iOS->Android control frame: HELLO plaintext = version||frame_type||sid||transport-proof stub
    FRAME_HELLO = 0x01
    counter = 0
    pt = bytes([VERSION, FRAME_HELLO]) + SID + b"transcript-proof"
    n  = nonce(keys["NP_c2s"], counter)
    # AAD = canonical(direction, frame_type, counter, plaintext_len, TH)  (pitfall 4, 6)
    aad = canon(b"c2s", bytes([FRAME_HELLO]), counter.to_bytes(8, "big"),
                len(pt).to_bytes(4, "big"), th)
    ct = ChaCha20Poly1305(keys["K_c2s"]).encrypt(n, pt, aad)   # ct||16B tag; nonce NOT serialized
    return n, aad, pt, ct

def main():
    th, prk, keys, ios_pub, and_pub, _ = derive()
    n, aad, pt, ct = sample_frame(keys, th)
    out = {
        "suite_id": SUITE_ID.hex(), "ios_eph_pub": ios_pub.hex(), "and_eph_pub": and_pub.hex(),
        "TH": th.hex(), "PRK": prk.hex(),
        **{k: v.hex() for k, v in keys.items()},
        "frame_nonce": n.hex(), "frame_aad": aad.hex(), "frame_plaintext": pt.hex(),
        "frame_ciphertext_tag": ct.hex(),
    }
    for k, v in out.items():
        print(f"{k:22s} {v}")
    if "--check" in sys.argv:
        # round-trip decrypt proves the vector authenticates
        pt2 = ChaCha20Poly1305(keys["K_c2s"]).decrypt(bytes.fromhex(out["frame_nonce"]),
                bytes.fromhex(out["frame_ciphertext_tag"]), bytes.fromhex(out["frame_aad"]))
        assert pt2 == pt, "decrypt mismatch"
        print("CHECK ok: frame decrypts + authenticates under K_c2s")

if __name__ == "__main__":
    main()
