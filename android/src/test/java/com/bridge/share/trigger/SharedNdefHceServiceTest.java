package com.bridge.share.trigger;

import org.junit.Test;

import java.nio.charset.StandardCharsets;

import static org.junit.Assert.assertArrayEquals;
import static org.junit.Assert.assertEquals;

/** Host-side byte-contract coverage for the URI NDEF file served to an iPhone. */
public final class SharedNdefHceServiceTest {

    @Test
    public void shortUriUsesSingleBytePayloadLength() {
        String uri = "https://example.invalid/s?code=123456";
        byte[] file = SharedNdefHceService.buildUriNdefFile(uri);
        int messageLength = ((file[0] & 0xff) << 8) | (file[1] & 0xff);

        assertEquals(file.length - 2, messageLength);
        assertEquals(0xD1, file[2] & 0xff);
        assertEquals(1, file[3] & 0xff);
        assertEquals(uri.getBytes(StandardCharsets.UTF_8).length + 1, file[4] & 0xff);
        assertEquals('U', file[5]);
        assertEquals(0, file[6]);
        assertArrayEquals(uri.getBytes(StandardCharsets.UTF_8), slice(file, 7));
    }

    @Test
    public void longUriUsesFourBytePayloadLength() {
        String uri = "https://example.invalid/s?value=" + repeat('x', 300);
        byte[] file = SharedNdefHceService.buildUriNdefFile(uri);
        int payloadLength = ((file[4] & 0xff) << 24) | ((file[5] & 0xff) << 16)
                | ((file[6] & 0xff) << 8) | (file[7] & 0xff);

        assertEquals(0xC1, file[2] & 0xff);
        assertEquals(uri.getBytes(StandardCharsets.UTF_8).length + 1, payloadLength);
        assertEquals('U', file[8]);
        assertEquals(0, file[9]);
        assertArrayEquals(uri.getBytes(StandardCharsets.UTF_8), slice(file, 10));
    }

    /** Purpose: lock the short/long transition and full App Clip budget to actual NDEF bytes.
     * Invocation: host-side unit suite. Contract: one U record, absolute URI identifier, correct NLEN;
     * a 1024-byte URL occupies a 1034-byte Type-4 file. Verification: exact payload round-trip. */
    @Test
    public void invocationBudgetAndShortRecordBoundary() {
        String prefix = "https://clipdrop.example/s?future=";
        for (int length : new int[] {254, 255, 1024}) {
            String uri = prefix + repeat('x', length - prefix.length());
            byte[] file = SharedNdefHceService.buildUriNdefFile(uri);
            boolean shortRecord = length == 254;
            int payloadOffset = shortRecord ? 7 : 10;
            int nlen = ((file[0] & 0xff) << 8) | (file[1] & 0xff);
            assertEquals(file.length - 2, nlen);
            assertEquals(shortRecord ? 0xD1 : 0xC1, file[2] & 0xff);
            assertEquals(1, file[3] & 0xff);
            assertEquals('U', file[payloadOffset - 2]);
            assertEquals(0, file[payloadOffset - 1]);
            int payloadLength = shortRecord ? file[4] & 0xff
                    : ((file[4] & 0xff) << 24) | ((file[5] & 0xff) << 16)
                        | ((file[6] & 0xff) << 8) | (file[7] & 0xff);
            assertEquals(length + 1, payloadLength);
            assertArrayEquals(uri.getBytes(StandardCharsets.UTF_8), slice(file, payloadOffset));
            if (length == 1024) assertEquals(1034, file.length);
        }
    }

    private static byte[] slice(byte[] source, int from) {
        byte[] result = new byte[source.length - from];
        System.arraycopy(source, from, result, 0, result.length);
        return result;
    }

    private static String repeat(char value, int count) {
        StringBuilder out = new StringBuilder(count);
        for (int i = 0; i < count; i++) out.append(value);
        return out.toString();
    }
}
