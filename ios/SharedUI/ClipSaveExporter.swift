// ClipSaveExporter.swift — ClipDrop SharedUI (saving flow, piece 2, 2026-12-09)
//
// WHAT: the App Clip's two system hand-offs on the receive-complete screen, presented from UIKit:
//   - ClipFileExporter: "Save to Files" opens Apple's Files export screen for the received files.
//   - ClipAppOffer: "Get ClipDrop…" shows the App Store overlay for the clip's own full app.
// WHY UIKit and not SwiftUI .sheet / .appStoreOverlay (research receipt in docs/design/ios-flows/BUILD_JOURNAL.md):
//   - A UIActivityViewController hosted in a SwiftUI .sheet leaves an empty sheet behind and has blank-first-show
//     reports (Apple forums 690742, 691106); presenting from the top UIKit controller avoids the host sheet.
//   - documentPicker(_:didPickDocumentsAt:) in export mode returns "new copies of the exported documents at the
//     selected destination" (Apple doc), so "Saved" is shown only when iOS confirms the copies. The share sheet's
//     completion handler only reports the chosen action (Apple doc; forum 77776).
//   - asCopy: true is passed explicitly: the default flipped to false in iOS 27 (forum 854134) and a move would take
//     the files out of the App Group, where the full app picks them up later.
//   - SKOverlay loads from the App Store and can fail (forums 660213, 662866); SKOverlayDelegate reports the failure,
//     which the SwiftUI modifier hides, so every outcome is written to DiagLog.
// STATUS: compile-UNVERIFIED until macOS CI; Files export inside an App Clip is Simulator-test only so far.
import UIKit
import StoreKit

/// The controller and scene to present system UI from: the foreground scene's key window, then the top of its
/// presented chain (SwiftUI may already be presenting something on the root).
@MainActor
enum TopPresenter {
    static var scene: UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    }

    static var controller: UIViewController? {
        guard let scene else { return nil }
        let window = scene.windows.first { $0.isKeyWindow } ?? scene.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}

/// Presents the Files export screen for `urls` (copies, originals stay put) and reports how many copies iOS made.
@MainActor
final class ClipFileExporter: NSObject, UIDocumentPickerDelegate {
    /// The picker's delegate is weak; this keeps the one active exporter alive until the picker finishes.
    private static var active: ClipFileExporter?
    private let expected: Int
    private let onSaved: (Int) -> Void
    private let onClosed: () -> Void

    private init(expected: Int, onSaved: @escaping (Int) -> Void, onClosed: @escaping () -> Void) {
        self.expected = expected
        self.onSaved = onSaved
        self.onClosed = onClosed
    }

    /// `onSaved(copies)` runs when iOS returns the exported copies. `onClosed` runs when iOS reports "cancelled":
    /// that report is NOT proof nothing was saved — hand-click run 48230725543 saw "cancelled" after Files had
    /// written all 3 files, and the cancel callback also covers refused saves (noop PR #2359, Uno PR #25670).
    static func present(urls: [URL], onSaved: @escaping (Int) -> Void, onClosed: @escaping () -> Void) {
        guard active == nil else { DiagLog.log("export: picker already open"); return }
        guard !urls.isEmpty else { DiagLog.log("export: no files to save"); return }
        guard let top = TopPresenter.controller else { DiagLog.log("export: no controller to present from"); return }
        let picker = UIDocumentPickerViewController(forExporting: urls, asCopy: true)
        let exporter = ClipFileExporter(expected: urls.count, onSaved: onSaved, onClosed: onClosed)
        picker.delegate = exporter
        active = exporter
        DiagLog.log("export: presenting Files export files=\(urls.count)")
        top.present(picker, animated: true)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        DiagLog.log("export: iOS returned copies=\(urls.count) of \(expected)")
        for (i, url) in urls.enumerated() { DiagLog.log("export: returned[\(i)] dir=\(url.hasDirectoryPath) \(url.path)") }
        // The returned URL is the copy (or folder) at the place the user picked: Open Files goes there.
        if let first = urls.first {
            ClipFilesOpener.savedFolder = first.hasDirectoryPath ? first : first.deletingLastPathComponent()
        }
        DiagLog.flush()
        Self.active = nil
        onSaved(urls.count)
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        DiagLog.log("export: cancelled (files may still have been saved)")
        DiagLog.flush()
        Self.active = nil
        onClosed()
    }
}

/// "Open Files" in the after-save guide. `shareddocuments://` is the Files app's URL scheme; it is NOT documented
/// by Apple (forums 86475, 699609; MacStories FS Bookmarks), and no Apple doc says whether an App Clip may open it,
/// so the result is logged and flushed for the hand test. Plain `shareddocuments://` lands on Files' Recents tab
/// (hand run 48314083219, "No Recents"); a file URL with its scheme swapped to `shareddocuments` opens that folder
/// (forum 86475, MacStories), so after a confirmed save it opens the folder the user picked, else plain Files.
@MainActor
enum ClipFilesOpener {
    /// Where the export copies went (from the picker callback); nil until a save was confirmed.
    static var savedFolder: URL?

    static func open() {
        guard let plain = URL(string: "shareddocuments://") else { return }
        var target = plain
        if let folder = savedFolder, var parts = URLComponents(url: folder, resolvingAgainstBaseURL: false) {
            parts.scheme = "shareddocuments"
            if let url = parts.url { target = url }
        }
        let requested = target   // a let, so the completion closure captures no mutable var (Swift 6)
        DiagLog.log("open files: requesting \(requested.absoluteString)")
        UIApplication.shared.open(requested, options: [:]) { ok in
            DiagLog.log("open files: result=\(ok)")
            DiagLog.flush()
            guard !ok, requested != plain else { return }
            Task { @MainActor in
                UIApplication.shared.open(plain, options: [:]) { ok in
                    DiagLog.log("open files: fallback plain result=\(ok)")
                    DiagLog.flush()
                }
            }
        }
    }
}

/// Shows the App Store overlay for the clip's own full app (the only app a clip may recommend, Apple docs).
@MainActor
enum ClipAppOffer {
    private static var overlay: SKOverlay?
    private static let watcher = ClipAppOfferWatcher()

    static func present() {
        guard let scene = TopPresenter.scene else { DiagLog.log("app offer: no scene"); return }
        let overlay = SKOverlay(configuration: SKOverlay.AppClipConfiguration(position: .bottom))
        overlay.delegate = watcher
        self.overlay = overlay
        DiagLog.log("app offer: presenting")
        overlay.present(in: scene)
    }
}

/// Logs the overlay's outcome. Before ClipDrop is on the App Store a load failure is the expected result.
final class ClipAppOfferWatcher: NSObject, SKOverlayDelegate {
    func storeOverlayDidFailToLoad(_ overlay: SKOverlay, error: Error) {
        DiagLog.log("app offer: failed to load \(error.localizedDescription)")
    }

    func storeOverlayDidFinishPresentation(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext) {
        DiagLog.log("app offer: shown")
    }

    func storeOverlayDidFinishDismissal(_ overlay: SKOverlay, transitionContext: SKOverlay.TransitionContext) {
        DiagLog.log("app offer: dismissed")
    }
}
