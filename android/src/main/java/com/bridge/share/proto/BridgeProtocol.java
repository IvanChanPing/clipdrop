package com.bridge.share.proto;

import java.io.ByteArrayOutputStream;

/**
 * BridgeProtocol — the wire contract, ported 1:1 from the iOS BridgeProtocol.swift so the Android app and
 * the iPhone speak identical bytes. FRAME: magic(4 'BSHR') | version(1) | type(1) | length(4 big-endian)
 * | payload. Control payloads are JSON (org.json, built in the channel); FILE_CHUNK is raw bytes.
 * Keep byte-identical with the Swift side + docs/WIRE_PROTOCOL.md.
 */
public final class BridgeProtocol {
    public static final byte[] MAGIC = {'B','S','H','R'};
    public static final int VERSION = 1;
    private BridgeProtocol() {}

    /** On-wire type byte — DO NOT renumber (iOS depends on these exact values). */
    public enum Type {
        HELLO(0x01), CAPS(0x02), READY(0x03),
        PREPARE(0x10), APPROVE(0x11), REJECT(0x12),
        FILE_META(0x20), FILE_CHUNK(0x21), FILE_DONE(0x22),
        ACK(0x30), DONE(0x40), CANCEL(0x41), ERROR(0x42);
        public final int raw;
        Type(int r) { this.raw = r; }
        public static Type from(int b) { for (Type t : values()) if (t.raw == (b & 0xFF)) return t; return null; }
    }

    public static final class Frame {
        public final Type type; public final byte[] payload;
        public Frame(Type t, byte[] p) { this.type = t; this.payload = p; }
    }

    public static byte[] encode(Type type, byte[] payload) {
        ByteArrayOutputStream out = new ByteArrayOutputStream(10 + payload.length);
        out.write(MAGIC, 0, 4);
        out.write(VERSION);
        out.write(type.raw);
        int len = payload.length;
        out.write((len >>> 24) & 0xFF); out.write((len >>> 16) & 0xFF);
        out.write((len >>> 8) & 0xFF);  out.write(len & 0xFF);       // 4-byte big-endian length
        out.write(payload, 0, payload.length);
        return out.toByteArray();
    }

    /** Decode ONE frame from buf[off .. off+len). Returns {Frame, Integer consumed} or null if incomplete. */
    public static Object[] decodeOne(byte[] buf, int off, int len) {
        final int header = 4 + 1 + 1 + 4;
        if (len < header) return null;
        for (int i = 0; i < 4; i++) if (buf[off + i] != MAGIC[i]) return null;   // caller handles resync
        Type type = Type.from(buf[off + 5]);
        if (type == null) return null;
        int plen = ((buf[off+6] & 0xFF) << 24) | ((buf[off+7] & 0xFF) << 16)
                 | ((buf[off+8] & 0xFF) << 8)  |  (buf[off+9] & 0xFF);
        int total = header + plen;
        if (len < total) return null;
        byte[] payload = new byte[plen];
        System.arraycopy(buf, off + header, payload, 0, plen);
        return new Object[]{ new Frame(type, payload), total };
    }
}
