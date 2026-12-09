// OShareUIState.swift — ClipDrop SharedUI (docs/UI_BUILD_PLAN.md §2)
//
// WHAT: the single value-type state tree that every O+ view renders from. This is the seam of the
// UI-first build: the views are pure functions of these structs, and wiring later (Phase D) is just
// producing them from TapSession/FileSender/the receive path. Pure Equatable data — NO logic, NO
// networking, NO SwiftUI. String mapping for the transfer state machine lives in ONE place
// (OShareTransferState.statusText) so no copy ever appears in a view.
//
// WHY: the user asked for the complete UI first (previewable with fake state), logic wired in after.
// These types are what a #Preview feeds and what a coordinator will emit.
// SOURCES: §4 transfer strings = UX_SOURCE.md §4 / OShareStrings; SendPhase mirrors
// TapSession.TapPhase 1:1 (ios/SharedCore/TapSession.swift) so the wiring map is trivial.
// STATUS: compile-only until macOS CI runs.

import Foundation

/// §4 transfer state machine (UX_SOURCE.md §4/§5) — drives the device-tile status line + progress ring.
public enum OShareTransferState: Equatable {
    case idle                     // no run — status line empty
    case pending                  // main_oshare_state_waiting_send  "Pending"
    case connecting               // ios_hotspot_connecting          "Connecting…"
    case receiving(percent: Int)  // has_received_percent            "42% received" + ring
    case canceling                // oshare_canceling                "Canceling…"
    case canceled                 // main_oshare_state_cancel        "Canceled"
    case disconnected             // connect_interruption            "Disconnected"
    case done                     // ring full + anim_send_complete overlay

    /// The ONLY place a transfer state becomes user-visible copy — all from OShareStrings (verbatim O+).
    public var statusText: String {
        switch self {
        case .idle:                 return ""
        case .pending:              return OShareStrings.pending
        case .connecting:           return OShareStrings.connecting
        case .receiving(let pct):   return OShareStrings.formatted(OShareStrings.hasReceivedPercent, "\(pct)%")
        case .canceling:            return OShareStrings.canceling
        case .canceled:             return OShareStrings.canceled
        case .disconnected:         return OShareStrings.disconnected
        // stand-in: O+'s real completion status line is unextracted; "100% received" (has_received_percent
        // at 100) is consistent with ringProgress=1 and keeps the line non-empty under the success badge.
        case .done:                 return OShareStrings.formatted(OShareStrings.hasReceivedPercent, "100%")
        }
    }

    /// 0…1 for the OShareDeviceTile progress ring.
    public var ringProgress: Double {
        switch self {
        case .receiving(let pct):   return min(max(Double(pct) / 100.0, 0), 1)
        case .done:                 return 1
        default:                    return 0
        }
    }

    /// Whether to overlay the send-complete Lottie on the avatar.
    public var showsSuccess: Bool { self == .done }
}

/// One tile in the list (renders via OShareDeviceTile).
public struct OShareDeviceTileState: Equatable, Identifiable {
    public let id: String
    public let name: String
    /// Asset name for the device glyph (Assets.xcassets: icon_mobile/pad/macbook/imac /
    /// oshare_icon_default). OShareDeviceTile renders it directly over the oshare_icon_default_bg plate.
    public let glyphAsset: String
    public var transfer: OShareTransferState
    /// 135°/28pt badge asset — nil until a subscript-badge drawable is extracted (GAP-5).
    public var subscriptAsset: String?

    public init(id: String, name: String, glyphAsset: String = "oshare_icon_default",
                transfer: OShareTransferState = .idle, subscriptAsset: String? = nil) {
        self.id = id; self.name = name; self.glyphAsset = glyphAsset
        self.transfer = transfer; self.subscriptAsset = subscriptAsset
    }
}

/// §1b — the three mutually exclusive content states (share.xml FrameLayout).
public enum OSharePanelState: Equatable {
    case searching                                                     // view_empty (default)
    case deviceList(my: [OShareDeviceTileState], other: [OShareDeviceTileState])  // layout_device
    case sharingOff                                                    // view_close
}

/// §1c tips row.
public struct OShareTipsState: Equatable {
    public var showQuickGuide: Bool     // tips_click hidden by default (UX_SOURCE §1c)
    public var showTipCard: Bool        // view_single_tap_with_apple
    public init(showQuickGuide: Bool = false, showTipCard: Bool = false) {
        self.showQuickGuide = showQuickGuide; self.showTipCard = showTipCard
    }
}

/// The §1 share-panel shell, complete.
public struct OSharePanelViewState: Equatable {
    public var title: String            // sendToIPhone / iosAppName per screen
    public var localDeviceName: String  // %1$s of currentDevice
    public var localDeviceModel: String // %2$s of currentDevice
    public var panel: OSharePanelState
    public var tips: OShareTipsState
    public init(title: String, localDeviceName: String, localDeviceModel: String,
                panel: OSharePanelState = .searching, tips: OShareTipsState = .init()) {
        self.title = title; self.localDeviceName = localDeviceName
        self.localDeviceModel = localDeviceModel; self.panel = panel; self.tips = tips
    }
}

/// Send flow (mirrors TapSession.TapPhase 1:1 so wiring is a pure map).
public struct OShareSendScreenState: Equatable {
    public enum SendPhase: Equatable { case launched, picking, ready, transferring, done, failed }
    public var panel: OSharePanelViewState
    public var pickedCount: Int
    public var phase: SendPhase
    /// True while blocked on the (held-until-tap-2) HELLO reply — drives the transferring "hold near" hint.
    /// No free-form status line exists: the receiver tile's OShareTransferState (§4) carries all status copy.
    public var waitingForSecondTap: Bool
    public var showInstallOffer: Bool    // clip-only, post-success
    /// True once the Android accepted this invocation's one-time bootstrap (ReverseBootstrapServer stops
    /// after one use): any further send needs a fresh tap/scan, so Try again / Keep sending are hidden.
    public var needsNewTap: Bool
    /// What was picked, for "3 photos sent" vs "2 videos" / "3 files" (2026-12-09). The coordinator sets it on
    /// every pick; the default only matters for previews and tests.
    public var pickedKind: FlowItemKind
    public init(panel: OSharePanelViewState, pickedCount: Int = 0, phase: SendPhase = .launched,
                waitingForSecondTap: Bool = false, showInstallOffer: Bool = false, needsNewTap: Bool = false,
                pickedKind: FlowItemKind = .photos) {
        self.panel = panel; self.pickedCount = pickedCount; self.phase = phase; self.pickedKind = pickedKind
        self.waitingForSecondTap = waitingForSecondTap; self.showInstallOffer = showInstallOffer
        self.needsNewTap = needsNewTap
    }
}

/// Receive flow (full app; clip variant = preview + install offer, D-OQ4).
public struct OShareReceiveScreenState: Equatable {
    public struct Offer: Equatable {
        public var sender: String; public var firstFile: String
        public var count: Int; public var totalBytes: Int64
        /// What the link says the files are (`kind`, 2026-12-09); .files when unknown or mixed.
        public var kind: FlowItemKind
        public init(sender: String, firstFile: String, count: Int, totalBytes: Int64, kind: FlowItemKind = .files) {
            self.sender = sender; self.firstFile = firstFile
            self.count = count; self.totalBytes = totalBytes; self.kind = kind
        }
    }
    public var panel: OSharePanelViewState
    public var offer: Offer?             // accept/decline sheet; nil once answered
    /// AUTHORITATIVE transfer state for the receive run. The Phase-D coordinator that produces this
    /// state MUST also set the sender tile's `.transfer` inside `panel.panel` to the same value (the view
    /// renders tiles as-is) — keep them in sync from the one producer, never set two independently.
    public var transfer: OShareTransferState
    public var showCancelConfirm: Bool   // receiveCancelTitle dialog
    /// Offered file count / bytes, kept after the offer is answered so the page can still say
    /// "3 photos received" (approved design 2026-12-08). 0 = unknown (old links without count/bytes).
    public var fileCount: Int
    public var totalBytes: Int64
    /// "3 photos" vs "3 files" (2026-12-09, "make it match"): the link's kind until DONE, then the real MIME
    /// types of the files that arrived (ReceiveCoordinator), so the complete label matches what was received.
    public var itemKind: FlowItemKind
    public init(panel: OSharePanelViewState, offer: Offer? = nil,
                transfer: OShareTransferState = .idle, showCancelConfirm: Bool = false,
                fileCount: Int? = nil, totalBytes: Int64? = nil, itemKind: FlowItemKind? = nil) {
        self.panel = panel; self.offer = offer
        self.transfer = transfer; self.showCancelConfirm = showCancelConfirm
        self.fileCount = fileCount ?? offer?.count ?? 0
        self.totalBytes = totalBytes ?? offer?.totalBytes ?? 0
        self.itemKind = itemKind ?? offer?.kind ?? .files
    }
}
