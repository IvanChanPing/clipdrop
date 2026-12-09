// OShareStrings.swift — ClipDrop SharedUI (Phase 1, docs/ROADMAP.md step 8)
//
// WHAT: the exact O+ Connect UI copy, verbatim from the OnePlus decompile
// res/values/strings.xml (keys cited per constant; extraction record: docs/UX_SOURCE.md §4).
// HARD RULE: no invented copy — ClipDrop UI text comes from these constants only.
// Android positional placeholders (%1$s …) are kept verbatim; use `formatted(_:_:)`
// to substitute them.
// STATUS: compile-only until macOS CI runs.

import Foundation

public enum OShareStrings {
    // — Transfer states (the state machine driving `oshare_user_status`) —
    /// `main_oshare_state_waiting_send`
    public static let pending = "Pending"
    /// `ios_hotspot_connecting`
    public static let connecting = "Connecting…"
    /// `ios_hotspot_connecting_sub`
    public static let connectingSub = "The recipient is connecting to your hotspot."
    /// `has_received_percent` — substitute %1$s with the percent string.
    public static let hasReceivedPercent = "%1$s received"
    /// `oshare_canceling`
    public static let canceling = "Canceling…"
    /// `main_oshare_state_cancel`
    public static let canceled = "Canceled"
    /// `main_oshare_state_cancel_wait` (three ASCII dots in the source, unlike `oshare_canceling`)
    public static let cancelingWait = "Canceling..."
    /// `connect_interruption`
    public static let disconnected = "Disconnected"

    // — Accept / decline —
    /// `receive_ack_positive`
    public static let accept = "Accept"
    /// `receive_ack_negative`
    public static let decline = "Decline"
    /// `confirm_capsule_wait_receive`
    public static let confirmCapsuleWaitReceive = "Accept"
    /// `receive_ack_wait`
    public static let receiveAckWait = "Pending"
    /// `receive_ack_message_one` — %1$s sender, %2$s first file, %3$s count, %4$s total.
    public static let receiveAckMessageOne =
        "\"%1$s\" would like to send you %3$s files including \"%2$s\". %4$s files in total"
    /// `receive_cancel_title_common`
    public static let receiveCancelTitle = "Receiving is not complete. Cancel receiving?"
    /// `receive_continue`
    public static let receiveContinue = "Continue"
    /// `receive_cancel`
    public static let receiveCancel = "Cancel"

    // — iPhone flow —
    /// `ios_app_name`
    public static let iosAppName = "O+ Connect"
    /// panelTitle — the clip's own send/receive panel title (user choice 2026-12-07: "ClipDrop" wording,
    /// O+ panel layout kept). iosAppName above stays the verbatim decompile record.
    public static let panelTitle = "ClipDrop"
    /// receiveBannerSubtitle — top-banner offer subtitle (COINED 2026-12-08, OShare card wording
    /// `1 file from "OnePlus 15R"`): %1$s = count, %2$s = sender.
    public static let receiveBannerSubtitle = "%1$s files from \"%2$s\""
    /// `ios_intro_title`
    public static let introTitle = "Share with iPhone"
    /// `ios_intro_content`
    public static let introContent = "Share images, videos, documents, and more with an iPhone."
    /// `ios_share_iPhone`
    public static let sendToIPhone = "Send to iPhone?"
    /// `ios_share_current_device` — %1$s device name, %2$s model.
    public static let currentDevice = "Current device: %1$s (%2$s)"
    /// `ios_share_other_device`
    public static let otherDevices = "Other devices"
    /// `ios_share_remind_hotspot`
    public static let remindHotspot =
        "After the recipient agrees to receive the files, they'll be connected to your hotspot."
    /// `ios_share_sharing_page`
    public static let sharingPage = "Share with nearby devices without using mobile data."
    /// `ios_intro_btn_start_app`
    public static let startSending = "Start sending"
    /// Clip chooser button — opens the photo picker. COINED (chooser label; no O+ source).
    public static let clipSend = "Choose Photos"
    /// Clip chooser button — starts receiving. COINED (O+ tab says "Accept"; user asked for "Receive").
    public static let clipReceive = "Receive"
    /// File-picker page title. COINED (O+ iOS string, from the user's screenshot).
    public static let clipSelectFiles = "Select files to send"
    /// File-picker card — opens the system PhotosPicker. COINED (O+ iOS string).
    public static let clipPhotosOrVideos = "Photos or videos"
    /// File-picker card — opens the system document picker. COINED (O+ iOS string).
    public static let clipFiles = "Files"
    /// Send/receive progress screen header — from the real O+ Connect iOS web UI (connect.oppo.com),
    /// user-supplied screenshots 2026-08-04 ("File transfer").
    public static let fileTransfer = "File transfer"
    /// Send-progress status — the send-direction form of O+ Connect's "Receiving…" (same screen).
    public static let sending = "Sending…"
    /// Completed-transfer heading — from the O+ Connect iOS web UI screenshots ("Transfer completed").
    public static let transferCompleted = "Transfer completed"
    // — O+ Connect iOS send flow, VERBATIM from the real app's screens (user screenshots 2026-08-05) —
    /// Nav title on every send-flow screen.
    public static let sendFiles = "Send files"
    /// Consent-wait headline (peer-link screen).
    public static let waitingForRecipient = "Waiting for the recipient to accept"
    /// Consent-wait subtitle.
    public static let stayOnThisPage = "Stay on this page."
    /// Hotspot-join subtitle under "Connecting…".
    public static let connectingToHotspot = "You are connecting to the other party's hotspot."
    /// Completed-screen primary button.
    public static let done = "Done"
    /// Completed-screen text link — start another send without leaving.
    public static let keepSending = "Keep sending"
    /// `ios_intro_known`
    /// `ios_intro_setting_link`
    public static let howToInstall = "How to install?"
    /// `ios_intro_title2` (strings.xml:282) — %1$s app name. Install-offer card title (D-OQ6).
    public static let introTitle2 = "Install \"%1$s\" on iPhone"
    /// `ios_intro_content3` (strings.xml:264). Install-offer "why" line (D-OQ6).
    public static let introContent3 =
        "Install the app on the iPhone to share files using the app or by holding the iPhone near another device."
    /// `color_runtime_storage_permission_description` (strings.xml) — save-received-files subtitle (D-OQ4/D-OQ6).
    public static let saveReceivedFiles = "Save the files you receive."
    /// clip_tap_again_hint — COINED (D-OQ1): O+ has NO string for the NFC tap-2 "go" gesture, so this
    /// is O+-styled on the "hold near" copy. A non-verbatim string (see the clip_* coined strings
    /// below — O+ has no picker/retry copy for the clip flow); flagged.
    public static let clipTapAgainHint = "Hold near the other device to send"
    /// clip_choose_photos — COINED: O+ picks files in the host app, so it has no in-clip picker copy. Flagged.
    public static let clipChoosePhotos = "Choose photos"
    /// clip_photos_selected — COINED (%1$s = count). Flagged.
    public static let clipPhotosSelected = "%1$s selected"
    /// clip_try_again — COINED: retry a failed/cancelled send; O+ has no equivalent. Flagged.
    public static let clipTryAgain = "Try again"
    /// clip_tap_again — COINED: the link's one-time code is used up; a new send needs a new tap. Flagged.
    public static let clipTapAgain = "Tap the phones together again to send more."
    /// receive_ack_message, no first-file name — COINED: the invocation link carries only count + bytes,
    /// the first file's name arrives after Accept. %1$s sender, %3$s count. Flagged.
    public static let receiveAckMessageNoName = "\"%1$s\" would like to send you %3$s files"
    /// `ios_click_to_qr`
    public static let scanToDownload = "Scan to download"
    /// `ios_intro_detail_new_title1`
    public static let introStep1 = "Step 1: The other party scans the code"
    /// `ios_intro_detail_title2`
    public static let introStep2 = "Step 2: The recipient opens the app"
    /// `ios_intro_detail_title3`
    public static let introStep3 = "Step 3: Tap the recipient's profile picture"
    /// `ios_single_tip_title`
    public static let iphoneNotFound = "iPhone not found?"

    // — Panel / misc —
    /// `my_device`
    public static let myDevice = "My device"
    /// `searching_device`
    public static let searchingDevice = "Searching for nearby devices…"
    /// `share_panel_title`
    public static let deviceNotFound = "Device not found?"
    /// `ios_tips_hint`
    public static let quickGuide = "Quick guide"
    /// `oplus_share_panel_title`
    public static let turnOnSharing = "Turn on sharing"
    /// `cannot_send`
    public static let cannotSendZeroByte = "Unable to send a zero-byte file"
    /// `cancel`
    public static let cancel = "Cancel"
    /// `hint_transfer_big_file_wlan_disconnect`
    public static let bigFileWlanDisconnectHint =
        "Wi-Fi temporarily disconnected to enable fast transfer of large files"

    /// Substitutes Android positional placeholders %1$s, %2$s, … in order.
    /// e.g. `formatted(hasReceivedPercent, "42%")` -> "42% received".
    public static func formatted(_ template: String, _ args: String...) -> String {
        var out = template
        for (i, arg) in args.enumerated() {
            out = out.replacingOccurrences(of: "%\(i + 1)$s", with: arg)
        }
        return out
    }
}
