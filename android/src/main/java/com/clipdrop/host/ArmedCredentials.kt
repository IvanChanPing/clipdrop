// ArmedCredentials.kt — ClipDrop tap-to-receive session, chosen while idle (piece 3, 2026-12-09)
//
// WHAT: everything the NFC tag must carry BEFORE the tap, minted while the phone is idle: a session ID,
// a Wi-Fi Direct network name ("DIRECT-xy-<device>") and passphrase, the 6-digit code, the two listener
// ports, the App Clip reverse-bootstrap attempt/secret, and the group-owner address. The tap then only
// has to bring up a group with exactly these values (docs/design/ios-flows/DESIGN_FLOWS.md "Android side",
// option A: "details chosen in advance ... the network starts only after the tap").
// WHY: Android's LocalOnlyHotspot picks a random name/password at start-up, so the old flow had to start
// the hotspot first and publish the tag after. Wi-Fi Direct lets us pick name + passphrase ourselves
// (WifiP2pConfig.Builder setNetworkName/setPassphrase, API 29+, minSdk 29 here).
// CONTRACT: name = "DIRECT-" + 2 alphanumerics + "-" + ASCII device body, <= 32 chars (WiDiNetworkManager /
// SsidHelper rule); passphrase 12 alphanumerics (8..63 allowed); ports distinct in 40000..59999;
// host = 192.168.49.1, Android's Wi-Fi Direct group-owner address (ENGINE_SPEC; re-checked at runtime).
// toString() never prints the passphrase, code or bootstrap secret. PURE KOTLIN -> JVM-tested.
package com.clipdrop.host

import java.security.SecureRandom

class ArmedCredentials(
    val sessionId: String,
    val ssid: String,
    val passphrase: String,
    val code: String,
    val port: Int,
    val bootstrapPort: Int,
    val bootstrapAttempt: String,
    val bootstrapSecret: String,
    val host: String,
    val deviceName: String,
    /** Wi-Fi Aware with pairing is available: the tag carries aw=1 and the iPhone tries Aware first. */
    val aware: Boolean = false,
) {
    /** Purpose: publish the preset session through the bounded URL owner (recv: iPhone sends).
     * Invocation: armNow/startArmed; tests inject their website host.
     * Contract: never mint credentials for rendering; missing deployment configuration rejects publication.
     * Verification: ArmedCredentialsTest checks parity of all serialized preset fields. */
    fun invocationUrl(linkHost: String = InvocationUrl.LINK_DOMAIN): String = InvocationUrl.build(
        ssid, passphrase, host, port, code, deviceName, mode = "recv",
        bootstrapPort = bootstrapPort, bootstrapAttempt = bootstrapAttempt,
        bootstrapSecret = bootstrapSecret, sessionId = sessionId, aware = aware, linkHost = linkHost,
    )

    override fun toString(): String = "sid=$sessionId ssid=$ssid port=$port bp=$bootstrapPort host=$host aw=$aware"

    companion object {
        const val GROUP_OWNER_IP = "192.168.49.1"
        private const val ALNUM = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
        private const val MAX_NAME = 32
        private const val PORT_MIN = 40000
        private const val PORT_SPAN = 20000

        fun mint(deviceName: String, random: SecureRandom = SecureRandom(), aware: Boolean = false): ArmedCredentials {
            val sid = ByteArray(8).also(random::nextBytes).joinToString("") { "%02x".format(it) }
            val port = PORT_MIN + random.nextInt(PORT_SPAN)
            var bootstrapPort = PORT_MIN + random.nextInt(PORT_SPAN)
            while (bootstrapPort == port) bootstrapPort = PORT_MIN + random.nextInt(PORT_SPAN)
            val (attempt, secret) = InvocationUrl.newBootstrapCredentials()
            return ArmedCredentials(
                sessionId = sid,
                ssid = networkName(deviceName, random),
                passphrase = alnum(12, random),
                code = InvocationUrl.newCode(),
                port = port,
                bootstrapPort = bootstrapPort,
                bootstrapAttempt = attempt,
                bootstrapSecret = secret,
                host = GROUP_OWNER_IP,
                deviceName = deviceName,
                aware = aware,
            )
        }

        /** "DIRECT-xy-<body>": body = the device name's ASCII letters/digits (spaces -> '-'), else "ClipDrop". */
        fun networkName(deviceName: String, random: SecureRandom): String {
            val body = deviceName.trim().replace(' ', '-')
                .filter { it in 'a'..'z' || it in 'A'..'Z' || it in '0'..'9' || it == '-' }
                .trim('-').ifEmpty { "ClipDrop" }
            return "DIRECT-${alnum(2, random)}-$body".take(MAX_NAME).trimEnd('-')
        }

        private fun alnum(n: Int, random: SecureRandom): String =
            String(CharArray(n) { ALNUM[random.nextInt(ALNUM.length)] })
    }
}
