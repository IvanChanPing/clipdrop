// AppLinks.swift — ClipDrop SharedCore (fable whole-flow review #7)
//
// WHAT: the one place that knows where "Install the full app" / "How to install?" should send the
// user. WHY: the install-offer card's `onHowToInstall` was a dead no-op everywhere it was rendered —
// the link looked tappable and did nothing. Callers now open `AppLinks.fullApp`.
// HOW IT FITS: OShareInstallOfferCard (shown by ClipSendingView after a completed send, and by
// OShareSendScreen post-success) → onHowToInstall → openURL(AppLinks.fullApp).
// STATUS: the URL is a PLACEHOLDER — ClipDrop has no App Store listing yet, so `appStoreID` is nil
// and we fall back to an App Store *search* for the app name, which resolves to a real page. Set
// `appStoreID` the moment the app is on Connect; nothing else has to change.
// TEST: tap "How to install?" on the completed-send screen — the App Store should open. Compile-only
// here (no Mac / no device); the tap path is UNVERIFIED on hardware.
import Foundation

enum AppLinks {
    /// App Store numeric ID for the full ClipDrop app. nil until the app is listed.
    static let appStoreID: String? = nil

    /// Where "How to install?" / the install-offer card sends the user.
    static var fullApp: URL {
        if let id = appStoreID, let u = URL(string: "https://apps.apple.com/app/id\(id)") { return u }
        // Fallback while unlisted: an App Store search rather than a dead link.
        return URL(string: "https://apps.apple.com/search?term=ClipDrop")!
    }
}
