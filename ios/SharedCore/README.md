# ios/SharedCore

This folder contains code shared by the parent app and the App Clip: invocation parsing, the
v0 file sender, hotspot join, staging, diagnostics (moved here from `ios/AppClip/` in Phase 2,
docs/ROADMAP.md step 11). Keep `@main` entry points (`Parent/ParentApp.swift`,
`AppClip/ClipApp.swift`) out of this folder.
