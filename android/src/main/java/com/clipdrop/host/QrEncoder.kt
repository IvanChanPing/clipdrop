// QrEncoder.kt — ClipDrop Android host (Phase 2)
//
// WHAT: renders an invocation URL (from InvocationUrl.build) to a square QR-code Bitmap the user's
// iPhone camera scans to launch the App Clip. Uses zxing core (com.google.zxing:core:3.5.3), error
// correction level M, 1-module quiet margin. WHY: the QR is the primary out-of-band channel that
// hands the {ssid,pass,host,port,code} to the iPhone (NFC is the optional Phase-4 alternative).
// WHERE: shown on the ClipDrop "arm hotspot" screen. Android-only (android.graphics.Bitmap), so it is
// NOT in the JVM unit tests; the URL it encodes IS tested (InvocationUrlTest). STATUS: compile-only;
// on-screen render + real iPhone scan are physical-phone-only.
package com.clipdrop.host

import android.graphics.Bitmap
import android.graphics.Color
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

object QrEncoder {
    /** Encode [text] as a [sizePx] x [sizePx] black-on-white QR Bitmap. */
    fun encode(text: String, sizePx: Int): Bitmap {
        val hints = mapOf(
            EncodeHintType.MARGIN to 1,
            EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M,
            EncodeHintType.CHARACTER_SET to "UTF-8",
        )
        val matrix = QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, sizePx, sizePx, hints)
        val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.RGB_565)
        for (x in 0 until sizePx) {
            for (y in 0 until sizePx) {
                bmp.setPixel(x, y, if (matrix.get(x, y)) Color.BLACK else Color.WHITE)
            }
        }
        return bmp
    }
}
