// ReceiveRootView.swift — ClipDrop Parent (docs/PLAN_NFC_RECEIVE_STEPS.md R2 wiring)
//
// WHAT: hosts a `ReceiveCoordinator` and renders the O+ `OShareReceiveScreen` from its state — the
// full-app RECEIVE screen (accept/decline COUI dialog → progress → done). WHY: R2's "wire OShareReceiveScreen"
// seam — the screen is a pure function of coord.state; the coordinator produces it. The real transport (R3)
// is gated on D-NFC1, so today the coordinator is fed a `FakeByteSource` (via `ReceiveCoordinator.demo()`);
// once R3 lands, only the source injected here changes. Routing `mode=send` invocations to this view is N2/R4.
// STATUS: compile-UNVERIFIED (no Mac).
import SwiftUI

struct ReceiveRootView: View {
    @StateObject private var coord: ReceiveCoordinator
    /// Dismiss the receive screen. Without this the clip's receive cover was a DEAD END — it had no
    /// back affordance at all, so the only exit was killing the clip (fable whole-flow review #1).
    private let onClose: () -> Void
    /// The App Clip can't save to Photos (PhotoKit is off in clips; 2026-12-07 probe), so in the clip the
    /// complete screen offers "Save to Files" (Apple's Files export screen, user choice 2026-12-09) plus a
    /// polite get-the-app link. Both are presented from UIKit (ClipSaveExporter.swift). The full app's
    /// Photos save is wired separately.
    private let isClip: Bool

    init(coordinator: ReceiveCoordinator, isClip: Bool = false, onClose: @escaping () -> Void = {}) {
        _coord = StateObject(wrappedValue: coordinator)
        self.isClip = isClip
        self.onClose = onClose
    }

    var body: some View { screen }

    /// The panel title bar's own "<" is the ONE back arrow (a second overlaid chevron used to sit on top
    /// of it, wired to nothing useful). Offer showing → decline; transfer running → ask to cancel
    /// (same confirm as the Cancel button); finished → close.
    private func back() {
        if coord.state.offer != nil { coord.decline(); onClose() }
        else if coord.isActive { coord.requestCancel() }
        else { onClose() }
    }

    /// Which offer style to show. The approved design is the dark banner (2026-12-09); the Simulator test
    /// can still pick popup / sheet through CLIPDROP_OFFER_STYLE (clip-sim-transfer.yml).
    private static var offerStyle: OShareReceiveScreen.OfferStyle {
        #if targetEnvironment(simulator)
        let raw = ProcessInfo.processInfo.environment["CLIPDROP_OFFER_STYLE"] ?? ""
        return OShareReceiveScreen.OfferStyle(rawValue: raw) ?? .banner
        #else
        return .banner
        #endif
    }

    /// Clip only (nil hides the buttons in the full app). Typed explicitly so the ternary never trips inference.
    private var saveAction: (() -> Void)? {
        guard isClip else { return nil }
        let coord = self.coord
        return {
            ClipFileExporter.present(urls: coord.receivedFileURLs,
                                     onSaved: { copies in coord.markSaved(copies: copies) },
                                     onClosed: { coord.markSaveUnconfirmed() })
        }
    }
    private var getAppAction: (() -> Void)? { isClip ? { ClipAppOffer.present() } : nil }
    private var openFilesAction: (() -> Void)? { isClip ? { ClipFilesOpener.open() } : nil }

    private var screen: some View {
        OShareReceiveScreen(state: coord.state,
                            offerStyle: Self.offerStyle,
                            thumbnails: coord.thumbnails,
                            onBack: back,
                            onAccept: { coord.startAccept() },
                            onDecline: { coord.decline() },
                            onRequestCancel: { coord.requestCancel() },
                            onConfirmCancel: { coord.confirmCancel() },
                            onDismissCancel: { coord.dismissCancel() },
                            onSave: saveAction,
                            saved: coord.savedToFiles,
                            saveHint: coord.saveUnconfirmed,
                            onGetApp: getAppAction,
                            onOpenFiles: openFilesAction,
                            guideOpensFolder: isClip && coord.savedToFiles && ClipFilesOpener.savedFolder != nil)
    }
}

struct ReceiveRootView_Previews: PreviewProvider {
    static var previews: some View { ReceiveRootView(coordinator: .demo()) }
}
