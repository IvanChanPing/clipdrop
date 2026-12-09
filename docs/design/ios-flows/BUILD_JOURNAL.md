# Build journal — DESIGN_FLOWS.md spec (started 2026-12-09)

## CURRENT STATE / NEXT STEP
- Order (user chose "all 3, in order"): 1) iPhone screens restyle, 2) saving flow, 3) Android tap/connect.
- Piece 1 code written (no Mac here: compile happens in CI). Pushed to claude/appclip-sim-transfer;
  ios-build (unit tests + ScreenshotTests 08-12) and clip-sim-transfer (Simulator send/receive) run on push.
- RULE (user 2026-12-09): 3-stage web research receipt BEFORE EVERY change (piece 1 was pushed without it).
- NEXT: read both runs; look at ScreenshotTests images 00/01/08-12 and the UI-test screenshots; then piece 2.

## Log
### 2026-12-09 piece 1 — iPhone screens to the approved design
- New `ios/SharedUI/IOSFlowKit.swift`: FlowBackground, FlowStatusPill, FlowHalo, FlowThumbStrip,
  FlowCapsuleButton, FlowBanner, FlowSmallRing, FlowThumbnail (ImageIO downsample).
- `ClipSendingView`: pill "Connected to X", thumbnails above halo ring, "Sending to X · 42% · 3 photos",
  green check "Sent"; kept labels/ids sendDone, tapAgainDone, canceledDone, Try again, Keep sending.
- `ClipSendCoordinator`: `thumbnails` (first 3 image picks / image files, off-main).
- `ClipHomeView`: option C "Ready to Send"; params autoOpenPicker / offersInstall / showFilesButton
  (full app uses Files | Photos via .fileImporter -> coord.pickedFiles). String clipSend -> "Choose Photos".
- `OShareReceiveScreen`: glass-hero page + FlowBanner (offer / progress / complete), default style banner,
  title id `recvComplete` when done, Done capsule after cancel/disconnect. `OShareReceiveScreenState`
  gained fileCount/totalBytes (filled from the offer). `ReceiveCoordinator.thumbnails` after each image file.
- `ParentApp`: Home = option C with grey "Not connected" pill, Files | Photos dimmed until a tap;
  `.send` route = ClipHomeView(full-app flags) instead of the old O+ OShareSendScreen.
- UI test: fallback button "Choose Photos"; receive success = label "100% received" OR id recvComplete.
- Known gaps: progress line has no per-photo/byte detail (coordinators don't track it yet);
  complete banner "Open" is hidden until piece 2 wires it; clip's banner "Close" does nothing yet (piece 2).
### 2026-12-09 banner motion "like iOS native" (user request) — research receipt
- S1 exact "iOS notification banner slide down animation duration damping SwiftUI replicate": no Apple values; community copies use 0.4–0.5 s slide-down + small bounce (opened theswiftk.it / motion.dev: stub/paywalled, no numbers).
- S2 broad "iOS notification appear animation": iOS 26 banners described as bouncy pop-ups from the top (Apple thread redirected, not read).
- S3 derived "WWDC23 animate with springs duration bounce presets": transcript READ — iOS motion = duration ~0.5 s + bounce; 15% = "not very bouncy, brisk tail"; avoid >0.4.
- Applied (user bans physics springs): FlowMotion in IOSFlowKit — in: move from top + scale 0.92→1 + fade, timingCurve(0.22,1.12,0.36,1.0) 0.5 s (slight overshoot); out: move up + fade, easeIn 0.25 s. UNVERIFIED vs a real iOS banner side by side; a Simulator screen recording of a real local notification would pin it.
