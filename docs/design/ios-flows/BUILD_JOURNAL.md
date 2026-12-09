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
### 2026-12-09 piece 2 research receipt (saving flow) — CONFLICT FOUND, waiting on user
- S1 exact "SwiftUI appStoreOverlay App Clip SKOverlay.AppClipConfiguration": Apple docs READ (SKOverlay, AppClipConfiguration, appStoreOverlay, recommending-your-app-to-app-clip-users): clip shows the system App Store card via `.appStoreOverlay(isPresented:) { SKOverlay.AppClipConfiguration(position: .bottom) }`; may only recommend its own full app; doc note: "Don't require users to install your app to complete a task." Forums: overlay may not show in TestFlight builds.
- S2 broad "App Clip limitations user data how long stays on device": iOS deletes an unused clip AND its data; Apple support pages disagree (7/10/30 days).
- S3 derived "App Clip removed after inactivity shared app group container ...": Apple DTS (forum): the shared App Group moves to the full app ONLY if the clip hasn't been deleted yet. HIG app-clips (READ): "Don't require people to install the full app ... to complete a task"; "Push notifications aren't a good way to ask people to install the app"; "Don't send purely promotional notifications"; "don't rely on the availability of data you previously stored".
- => Approved design (install-to-save card + 'install the app' reminder notification) conflicts with HIG -> App Review risk + photos can be lost if the clip is removed before install. Proposed fix: clip completes the task itself via share sheet "Save to Files" (offered in clip per 12-07 probe; tap UNTESTED), app install = optional polite card; reminder notification task-focused ("3 photos waiting — tap to save") opening the clip, not the App Store.

## 2026-12-09 — Piece 2 slice 1: clip "Save to Files" (user choice "Clip saves too")
Research receipt:
- S1 exact ("SwiftUI ShareLink multiple file URLs Save to Files App Clip UIActivityViewController"): ShareLink+Transferable has Save-to-Files bugs; plain URLs fine. Apple doc read: UIDocumentPickerViewController init(forExporting:asCopy:) exports/copies several files.
- S2 broad ("save files to Files app from iOS app"): standard share sheet has Save to Files; or document picker export.
- S3 derived (App Clip + UIActivityViewController Save to Files): no App Clip source on the web (forum 115029/130381 are normal apps: file must be local, not iCloud). Our own 12-07 Simulator probe: clip share sheet lists Save to Files (no Save Image). Tapping it UNTESTED -> the new UI test taps it.
Built (local commit, compile UNVERIFIED until CI):
- ReceiveCoordinator: receivedFileURLs (committed files in the App Group), savedToFiles, markSaved().
- OShareReceiveScreen: onSave/saved/onGetApp; complete page shows "Save to Files" (id recvSave) -> "Saved" (recvSaved); "Get ClipDrop to save straight to Photos" link (recvGetApp); banner right pill "Save" in the clip.
- ReceiveRootView(isClip:): share sheet over plain file URLs (FileShareSheet, marks saved only on completed), appStoreOverlay SKOverlay.AppClipConfiguration. ClipApp passes isClip: true.
- UI test saveToFiles(): asserts share sheet offers Save to Files, taps it + Files "Save", logs whether "Saved" appears. Screenshots 13/14.
Next: ephemeral reminder notification (research first), then full-app welcome + Photos save.
CI: piece-1 ios-build 48207699322 = success; clip-sim 48207699190 still running at this point.
- 2026-12-09: piece-1 clip-sim 48207699190 = VERDICT PASS (0 failed; send/recv ok, declined, badcode, badauth, drop, nodone, sheet, banner, real-Android send/recv). d8f3415 + d577aa3 local, awaiting user OK to push.
- 2026-12-09: clip-sim run 48213145236 = FAIL (recv-ok/sheet/banner/real-recv rc=65). Cause (log): test tapped app.buttons["Save to Files"] = OUR capsule (id recvSave) behind the sheet -> kAXErrorCannotComplete. Share sheet DID open with Save to Files (cell type 75) in 3/4 runs. Receipt: S1 exact AX error (forum 24856), S2 broad share-sheet XCUITest (items are collection-view cells), S3 cells "Save to Files" (no ids, forum 822736). Fix: wait for/tap app.cells["Save to Files"] only. ios-build 48213145313 = success.
- 2026-12-09: clip-sim 48217977335 = FAIL rc=65 x4 but PROGRESS: share-sheet cell tap opened Files picker in clip (labels Browse / On My iPhone / Save). New fail: app.buttons["Save"] multiple matches (line 180). Receipt: S1 'Multiple matching elements' (Apple element doc, SO 39448630), S2 sheet nav-bar scoping (iOS26 nav-bar buttons missing, forum 804726/767517), S3 matching(NSPredicate). Fix: log all 'Save' buttons, tap hittable one whose id lacks recv prefix.
