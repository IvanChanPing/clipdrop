package com.clipdrop.host

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
}
