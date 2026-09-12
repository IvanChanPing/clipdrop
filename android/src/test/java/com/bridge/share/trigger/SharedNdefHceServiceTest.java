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
