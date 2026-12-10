package com.clipdrop.host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ManualConnectTextTest {
    @Test fun fieldsMatchQrWithSpecialCharactersAndLeadingZeroes() {
        val url = InvocationUrl.build(" My Net & Café 🚀 ", " p@ss w/+&= ", "192.168.49.1",
            49152, "000042", "Pixel", bootstrapPort = 49153,
            bootstrapAttempt = "00112233445566778899aabbccddeeff",
            bootstrapSecret = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", linkHost = "clipdrop.example")
        val text = InvocationUrl.manualConnectText(url)
        assertEquals("SSID:  My Net & Café 🚀 \nPassword:  p@ss w/+&= \nHost: 192.168.49.1\n" +
            "Port: 49152\nCode: 000042\nMode: recv", text)
        assertFalse(text.contains("private"))
        assertEquals(6, text.lines().size)
    }

    @Test fun androidSendModeIsShownWithoutReversingRoles() {
        val text = InvocationUrl.manualConnectText(InvocationUrl.build("Network", "password12",
            "192.168.43.1", 65535, "123456", "Pixel", mode = "send", n = 3, bytes = 999, kind = "photos",
            bootstrapPort = 49153, bootstrapAttempt = "00112233445566778899aabbccddeeff",
            bootstrapSecret = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", linkHost = "clipdrop.example"))
        assertEquals("SSID: Network\nPassword: password12\nHost: 192.168.43.1\n" +
            "Port: 65535\nCode: 123456\nMode: send", text)
    }

    /** Purpose: prove the displayed QR's production matrix preserves the six-line payload.
     * Invocation: testDebugUnitTest; both modes with Unicode and maximum credential lengths.
     * Contract: normal ZXing detector, no pure-image bypass; compare text and byte-mode bytes.
     * Verification: generated raster only, not a physical camera/display acceptance test. */
    @Test fun qrPayloadEqualsManualConnectTextForBothModesAtCurrentSize() {
        for (mode in listOf("recv", "send")) {
            for ((ssid, password) in listOf(" My Net & Café 🚀 " to " p@ss w/+&= ",
                "🚀".repeat(8) to "p".repeat(63))) {
                val url = InvocationUrl.build(ssid, password, "192.168.255.255", 65535,
                    "000042", "Pixel", mode = mode,
                    n = if (mode == "send") 3 else null,
                    bytes = if (mode == "send") 999 else null,
                    bootstrapPort = 49153, bootstrapAttempt = "00112233445566778899aabbccddeeff",
                    bootstrapSecret = "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA", linkHost = "clipdrop.example")
                val payload = InvocationUrl.manualConnectText(url)
                for (size in listOf(220, 440)) {
                    val matrix = QrEncoder.encodeMatrix(payload, size)
                    assertEquals(size, matrix.width)
                    assertEquals(size, matrix.height)
                    val pixels = IntArray(size * size) { index ->
                        if (matrix.get(index % size, index / size)) 0xff000000.toInt() else 0xffffffff.toInt()
                    }
                    val image = com.google.zxing.BinaryBitmap(com.google.zxing.common.HybridBinarizer(
                        com.google.zxing.RGBLuminanceSource(size, size, pixels)))
                    val decoded = com.google.zxing.qrcode.QRCodeReader().decode(image)
                    assertEquals(payload, decoded.text)
                    assertEquals(6, decoded.text.lines().size)
                    assertArrayEquals(payload.toByteArray(Charsets.UTF_8),
                        (decoded.resultMetadata[com.google.zxing.ResultMetadataType.BYTE_SEGMENTS]
                            as List<*>).single() as ByteArray)
                    assertEquals("M", decoded.resultMetadata[com.google.zxing.ResultMetadataType.ERROR_CORRECTION_LEVEL])
                    assertTrue(matrix.getTopLeftOnBit()[0] >= 4)
                }
            }
        }
    }
}
