package com.bridge.share.proto;

import org.json.JSONArray;
import org.json.JSONObject;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.security.MessageDigest;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;

/**
 * BridgeReceiver — drives the RECEIVE side of BridgeProtocol over a connected socket's streams. The exact
 * mirror of the iOS FileReceiver: await PREPARE -> consent -> APPROVE(tokens) -> per file FILE_META +
 * FILE_CHUNK... + FILE_DONE (SHA-256 verify, strict abort on mismatch) -> DONE.
 * Android-agnostic + JVM-testable: the caller supplies a Store (writes bytes; the Android impl saves via
 * MediaStore in ReceiveService), a Consent gate (the accept sheet), and a Progress callback.
 */
public final class BridgeReceiver {

    public interface Store {
        OutputStream begin(String fileId, String name) throws IOException;
        void complete(String fileId, boolean verified);
    }
    public interface Consent { boolean approve(JSONArray files); }
    public interface Progress { void on(int fileIndex, int fileCount, String name, long received, long total, boolean done); }

    public void receive(InputStream in, OutputStream out, Consent consent, Store store, Progress cb) throws Exception {
        FrameReader fr = new FrameReader(in);

        // 1) await PREPARE (ignore the peer's HELLO/CAPS/READY).
        JSONObject prepare = null;
        BridgeProtocol.Frame f;
        while ((f = fr.next()) != null) {
            if (f.type == BridgeProtocol.Type.PREPARE) { prepare = new JSONObject(new String(f.payload, "UTF-8")); break; }
            if (f.type == BridgeProtocol.Type.CANCEL || f.type == BridgeProtocol.Type.ERROR) throw new IOException("peer aborted before transfer");
        }
        if (prepare == null) throw new IOException("stream closed before PREPARE");
        JSONArray files = prepare.getJSONArray("files");
        long total = 0;
        for (int i = 0; i < files.length(); i++) total += files.getJSONObject(i).getLong("size");

        // 2) consent.
        if (!consent.approve(files)) {
            out.write(BridgeProtocol.encode(BridgeProtocol.Type.REJECT, "{}".getBytes("UTF-8"))); out.flush();
            return;
        }

        // 3) APPROVE with a session + per-file tokens (echoed back in each FILE_META).
        Map<String, String> tk = new HashMap<>();
        JSONObject tokens = new JSONObject();
        for (int i = 0; i < files.length(); i++) {
            String id = files.getJSONObject(i).getString("id");
            String t = UUID.randomUUID().toString();
            tokens.put(id, t); tk.put(id, t);
        }
        JSONObject approve = new JSONObject().put("sessionId", UUID.randomUUID().toString()).put("tokens", tokens);
        out.write(BridgeProtocol.encode(BridgeProtocol.Type.APPROVE, approve.toString().getBytes("UTF-8"))); out.flush();

        // 4) stream files to the Store.
        long received = 0; int index = -1;
        OutputStream cur = null; String curId = null, curName = null; MessageDigest md = null;
        while ((f = fr.next()) != null) {
            switch (f.type) {
                case FILE_META: {
                    JSONObject m = new JSONObject(new String(f.payload, "UTF-8"));
                    String id = m.getString("fileId");
                    if (!m.getString("token").equals(tk.get(id))) throw new IOException("bad token for " + m.getString("name"));
                    index++; curId = id; curName = m.getString("name");
                    cur = store.begin(curId, curName); md = MessageDigest.getInstance("SHA-256");
                    break;
                }
                case FILE_CHUNK: {
                    if (cur == null) throw new IOException("chunk before meta");
                    cur.write(f.payload); md.update(f.payload); received += f.payload.length;
                    cb.on(index, files.length(), curName, received, total, false);
                    break;
                }
                case FILE_DONE: {
                    if (cur == null) throw new IOException("done before meta");
                    JSONObject d = new JSONObject(new String(f.payload, "UTF-8"));
                    cur.close();
                    boolean ok = toHex(md.digest()).equalsIgnoreCase(d.getString("sha256"));
                    store.complete(curId, ok); cur = null;
                    if (!ok) throw new IOException("SHA-256 mismatch: " + curName);   // strict: integrity failure aborts
                    break;
                }
                case DONE:
                    cb.on(files.length(), files.length(), "", received, total, true);
                    return;
                case CANCEL:
                    if (cur != null) cur.close();
                    throw new IOException("peer cancelled mid-transfer");
                case ERROR:
                    throw new IOException("peer error");
                default:
                    break;   // ignore stray control frames
            }
        }
    }

    private static String toHex(byte[] b) {
        StringBuilder s = new StringBuilder(b.length * 2);
        for (byte x : b) s.append(String.format("%02x", x));
        return s.toString();
    }
}
