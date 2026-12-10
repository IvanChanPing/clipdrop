// QrEncoder.kt — ClipDrop Android host (Phase 2)
//
// WHAT: renders the six-line manual connection text as a square QR Bitmap for the full iPhone app's
// Scan QR action. Uses ZXing core 3.5.3, UTF-8 byte mode, correction M and a four-module quiet zone.
// WHERE: MainActivity's Show QR code dialog, above the identical readable fields. NFC retains its URL.
// Verification: ManualConnectTextTest exercises the production matrix on the JVM; physical scans
// and the Android Bitmap/dialog require a device UI run.
package com.clipdrop.host

import android.graphics.Bitmap
import android.graphics.Color
import com.google.zxing.BarcodeFormat
import com.google.zxing.EncodeHintType
import com.google.zxing.common.BitMatrix
import com.google.zxing.qrcode.QRCodeWriter
import com.google.zxing.qrcode.decoder.ErrorCorrectionLevel

object QrEncoder {
    /** Purpose: render [text] as a [sizePx] square black-on-white QR Bitmap.
     * Invocation: MainActivity.showReceiveQr, at 220dp above the six readable fields.
     * Contract: use encodeMatrix unchanged; no payload logging or NFC publication.
     * Verification: matrix round trips are JVM-tested; Bitmap/UI needs a device run. */
    fun encode(text: String, sizePx: Int): Bitmap {
        val matrix = encodeMatrix(text, sizePx)
        val bmp = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.RGB_565)
        for (x in 0 until sizePx) {
            for (y in 0 until sizePx) {
                bmp.setPixel(x, y, if (matrix.get(x, y)) Color.BLACK else Color.WHITE)
            }
        }
        return bmp
    }

    /** Purpose: keep the production QR writer directly exercisable without Android Bitmap stubs.
     * Invocation: encode and ManualConnectTextTest.
     * Contract: preserve newlines/UTF-8 through byte mode and ECI, M correction, standard quiet zone;
     * ZXing chooses the fitting version and scales whole modules to the requested panel.
     * Verification: exact decoded text/bytes, both modes and bounded credentials at 220/440px. */
    internal fun encodeMatrix(text: String, sizePx: Int): BitMatrix {
        val hints = mapOf(
            EncodeHintType.MARGIN to 4,
            EncodeHintType.ERROR_CORRECTION to ErrorCorrectionLevel.M,
            EncodeHintType.CHARACTER_SET to "UTF-8",
        )
        return QRCodeWriter().encode(text, BarcodeFormat.QR_CODE, sizePx, sizePx, hints)
    }
}
