package com.bridge.share.proto;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.Arrays;
import java.util.List;

/**
 * BridgeSender — the SEND side of BridgeProtocol (Android -> iPhone), mirror of the iOS FileSender:
 * HELLO/CAPS/PREPARE -> await APPROVE -> per file FILE_META + FILE_CHUNK(64KB) + FILE_DONE(sha256) -> DONE.
 * Android-agnostic + JVM-testable (an Item provides its bytes via a StreamSource).
 */
public final class BridgeSender {

    public static final class Item {
        public final String id, name, mime; public final long size; public final StreamSource src;
        public Item(String id, String name, String mime, long size, StreamSource src) {
            this.id = id; this.name = name; this.mime = mime; this.size = size; this.src = src;
        }
    }
    public interface StreamSource { InputStream open() throws IOException; }
    public interface Progress { void on(int idx, int count, String name, long sent, long total, boolean done); }

    private final int maxChunk = 64 * 1024;

    public void send(List<Item> items, String deviceId, String name,
                     InputStream in, OutputStream out, Progress cb) throws Exception {
        FrameReader fr = new FrameReader(in);
        long total = 0; for (Item it : items) total += it.size;

        out.write(BridgeProtocol.encode(BridgeProtocol.Type.HELLO, new JSONObject()
                .put("deviceId", deviceId).put("name", name).put("platform", "android")
                .put("protocolVersion", BridgeProtocol.VERSION).toString().getBytes("UTF-8")));
        out.write(BridgeProtocol.encode(BridgeProtocol.Type.CAPS, new JSONObject()
                .put("maxChunk", maxChunk).put("supportsResume", false).toString().getBytes("UTF-8")));
        JSONArray files = new JSONArray();
        for (Item it : items) files.put(new JSONObject().put("id", it.id).put("name", it.name)
                .put("size", it.size).put("mime", it.mime));
        out.write(BridgeProtocol.encode(BridgeProtocol.Type.PREPARE,
                new JSONObject().put("files", files).toString().getBytes("UTF-8")));
        out.flush();

        JSONObject approve = null; BridgeProtocol.Frame f;
        while ((f = fr.next()) != null) {
            if (f.type == BridgeProtocol.Type.APPROVE) { approve = new JSONObject(new String(f.payload, "UTF-8")); break; }
            if (f.type == BridgeProtocol.Type.REJECT) throw new IOException("receiver declined");
            if (f.type == BridgeProtocol.Type.ERROR) throw new IOException("receiver error");
        }
        if (approve == null) throw new IOException("stream closed before APPROVE");
        JSONObject tokens = approve.getJSONObject("tokens");

        long sent = 0; int index = 0;
        for (Item it : items) {
            String token = tokens.getString(it.id);
            out.write(BridgeProtocol.encode(BridgeProtocol.Type.FILE_META, new JSONObject()
                    .put("fileId", it.id).put("token", token).put("name", it.name)
                    .put("size", it.size).put("mime", it.mime).toString().getBytes("UTF-8")));
            MessageDigest md = MessageDigest.getInstance("SHA-256");
            InputStream fin = it.src.open(); byte[] buf = new byte[maxChunk]; int n;
            while ((n = fin.read(buf)) > 0) {
                byte[] chunk = (n == buf.length) ? buf : Arrays.copyOf(buf, n);
                md.update(chunk);
                out.write(BridgeProtocol.encode(BridgeProtocol.Type.FILE_CHUNK, chunk));
                sent += n; cb.on(index, items.size(), it.name, sent, total, false);
            }
            fin.close();
            out.write(BridgeProtocol.encode(BridgeProtocol.Type.FILE_DONE, new JSONObject()
                    .put("fileId", it.id).put("sha256", toHex(md.digest())).toString().getBytes("UTF-8")));
            out.flush(); index++;
        }
        out.write(BridgeProtocol.encode(BridgeProtocol.Type.DONE, "{}".getBytes("UTF-8"))); out.flush();
        cb.on(items.size(), items.size(), "", sent, total, true);
    }

    private static String toHex(byte[] b) {
        StringBuilder s = new StringBuilder(b.length * 2);
        for (byte x : b) s.append(String.format("%02x", x));
        return s.toString();
    }
}
