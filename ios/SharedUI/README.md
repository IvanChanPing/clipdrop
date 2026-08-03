# ios/SharedUI

This folder implements the OnePlus O+ visual system from `docs/UX_SOURCE.md` — the ClipDrop UI
shared by the full app (`ClipDrop`), the App Clip (`ClipDropClip`), and the spike
(`ClipDropSpike`). Every colour/dimension/string comes from the O+ Connect decompile
(`OShareTokens.swift`, `OShareStrings.swift`); every image/animation is the real converted O+
asset (`Assets.xcassets`, `Animations/` — provenance in `OnePlusAssetManifest.md`, policy in
`docs/ASSET_POLICY.md`). Inventing UI here is forbidden.
