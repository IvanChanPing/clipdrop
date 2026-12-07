// LottieView.swift — ClipDrop SharedUI (Phase 1, docs/ROADMAP.md step 7, D2 APPROVED)
//
// WHAT: `OShareLottieView`, a small SwiftUI wrapper rendering the bundled O+ Connect
// Lottie JSON (ios/SharedUI/Animations/) via lottie-ios. The type is named
// OShareLottieView (not LottieView) to avoid colliding with Lottie's own SwiftUI type.
// API verified 2026-08-03 against airbnb/lottie-ios master
// Sources/Public/Animation/LottieAnimationView.swift: `LottieAnimationView`,
// `animation` property, `LottieAnimation.named(_:)`, `loopMode` (`LottieLoopMode`
// cases playOnce/loop/autoReverse/repeat/repeatBackwards), `play()`.
// Playback replays the O+ authored keyframes — no physics specs (project rule).
//
// USED BY: searching state (device_not_found, loops — matches ShareActivity's looping
// EffectiveAnimationView) and the tile send-complete overlay (anim_send_complete_for_ios,
// plays once). STATUS: compile-only until macOS CI runs.

import Lottie
import SwiftUI

public struct OShareLottieView: UIViewRepresentable {
    /// Bundle resource name without extension, e.g. `OShareLottieView.deviceNotFound`.
    public let name: String
    public let loopMode: LottieLoopMode

    /// `res/raw/device_not_found.json` — the searching-state scan animation (161×115pt slot).
    public static let deviceNotFound = "device_not_found"
    /// `res/raw/anim_send_complete_for_ios.json` — the 20×20pt tile success check.
    public static let sendCompleteForIOS = "anim_send_complete_for_ios"

    public init(name: String, loopMode: LottieLoopMode = .loop) {
        self.name = name
        self.loopMode = loopMode
    }

    // Returns a plain container with the animation pinned to its edges, so SwiftUI's .frame sizes the
    // container and the animation scales into it. Returning LottieAnimationView directly let its intrinsic
    // (authored) size leak into layout: the 20pt tile tick drew ~60pt wide (live Sim run 47921414831).
    public func makeUIView(context: Context) -> UIView {
        let view = LottieAnimationView()
        view.animation = LottieAnimation.named(name)
        view.contentMode = .scaleAspectFit
        view.loopMode = loopMode
        view.play()
        let container = UIView(frame: .zero)
        container.clipsToBounds = true
        view.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(view)
        NSLayoutConstraint.activate([
            view.topAnchor.constraint(equalTo: container.topAnchor),
            view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
        ])
        return container
    }

    public func updateUIView(_ uiView: UIView, context: Context) {
        (uiView.subviews.first as? LottieAnimationView)?.loopMode = loopMode
    }
}
