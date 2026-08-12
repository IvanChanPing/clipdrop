package com.bridge.share.proto;

import java.io.IOException;
import java.io.InputStream;

/** Reassembles BridgeProtocol frames from a byte stream (length-prefixed; via FrameCodec.decodeOne). */
public final class FrameReader {
    private final InputStream in;
    private byte[] buf = new byte[0];

    public FrameReader(InputStream in) { this.in = in; }

    /** Block until the next complete frame; returns null at end-of-stream. */
    public BridgeProtocol.Frame next() throws IOException {
        while (true) {
            Object[] r = BridgeProtocol.decodeOne(buf, 0, buf.length);
            if (r != null) {
                BridgeProtocol.Frame f = (BridgeProtocol.Frame) r[0];
                int consumed = (Integer) r[1];
                byte[] rem = new byte[buf.length - consumed];
                System.arraycopy(buf, consumed, rem, 0, rem.length);
                buf = rem;
                return f;
            }
            byte[] tmp = new byte[64 * 1024];
            int n = in.read(tmp);
            if (n < 0) return null;
            byte[] nb = new byte[buf.length + n];
            System.arraycopy(buf, 0, nb, 0, buf.length);
            System.arraycopy(tmp, 0, nb, buf.length, n);
            buf = nb;
        }
    }
}
