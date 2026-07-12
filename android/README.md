# Android side — DEFERRED until the iOS make-or-break is proven.

Only after the App Clip send spike works on a real iPhone do we build the Android receiver:
a foreground service that starts a LocalOnlyHotspot, shows a QR/NFC invocation URL carrying
{ssid, pass, host, port, code}, runs a ServerSocket, receives the framed photo, saves via MediaStore.
Buildable on THIS box (Kotlin/Compose). For the make-or-break test a throwaway TCP listener suffices.
