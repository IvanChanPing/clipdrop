package com.clipdrop.proto

import java.io.InputStream
import java.io.OutputStream

/**
 * Purpose: common one-connection contract for the two protocol-v0 data directions.
 * Invocation: ClipDropServer and ReverseBootstrapServer create a fresh receiver or sender session.
 * Contract: all I/O is blocking on the owning socket thread; true means only a bad-code HELLO.
 * Verification: the existing receiver implementation is loopback-tested; sender test execution awaits
 * an authorized Android test compile. Android device transport remains unverified.
 */
fun interface SocketSession {
    fun handle(inp: InputStream, out: OutputStream, remote: String): Boolean
}
