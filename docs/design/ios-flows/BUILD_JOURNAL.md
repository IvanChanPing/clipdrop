# Build journal — DESIGN_FLOWS.md spec (started 2026-12-09)

## CURRENT STATE / NEXT STEP
- Pushed to GitHub through 740fe9a (2026-12-09 ~19:45, user "Ye"): cb12459 receive-prompt tests + 740fe9a lint fix.
- Pushed through 4f5fddc: emulator harness (91288bd) + push trigger (4f5fddc, GitHub needs a new workflow to run once
  before `gh workflow run --ref` works). Hand session run 48395286504 (Android 14 emulator) DONE 2026-12-09 20:16-20:33.
- EMULATOR FINDINGS (see log 20:35): (1) BUG main screen has no ScrollView -> "Keep on all the time" unreachable on a
  small screen; (2) BUG accept after the iPhone already hung up -> REPLY_OK write outside try in ClipDropSession.handle,
  ClipDropServer swallows it, onSessionResult never fires -> stuck "Receiving...", no re-arm (off/on clears it);
  (3) re-arm right after a session: createGroup 0/ERROR x3 then "starts on the tap instead" (cause unverified);
  (4) two prompt notifications (ClipDrop status "iPhone wants to send you files" + "Receive files?"), tapping the
  collapsed group opens the main screen, not the sheet; (5) unanswered prompt logs error=declined (timeout).
- 21:30 ALL FINDINGS FIXED locally (research receipts in log 21:30), 49/49 JVM tests, not pushed, not re-run on the emulator.
- 2026-12-09 21:00 emulator re-run 48401767593 (pushed 81f958c): VERIFIED on screen/log: permission dialogs + titles
  say ClipDrop; main screen scrolls at 320x640; status "Waiting for your answer"; tapping the grouped notification
  opens the receive sheet; Accept -> stand-in OK, "2 files received."; re-arm after an ACCEPTED transfer waited for
  removeGroup and came up; unanswered request -> result error=timeout (wire ERR:declined).
  STILL FAILED: re-arm after the TIMED-OUT request (createGroup 0/ERROR x2): closing the app's channel made
  WifiP2pService remove the client and deinit p2p-dev-wlan0. Fix f32bb08 (LOCAL, push refused by the permission
  check): one shared channel kept open. 49/49 tests.
- 2026-12-09 user OK -> f32bb08 PUSHED (origin = f32bb08, APK in commit has sharedChannel in classes5.dex); emulator run
  48405192010 (api 34) DONE 2026-12-09 21:09-21:16, every tap by hand. VERIFIED (logcat + screen):
  unanswered request -> 21:12:32 result error=timeout, stand-in got ERR:declined; 10 s later (RESULT_VISIBLE_MS, on
  purpose) re-arm: "createGroup onSuccess", P2P-GROUP-STARTED p2p-wlan0-1, "network + listeners ready" port 52171, no
  ERROR, no "Client is removed". Then a 2nd request: notification -> sheet -> Accept -> "2 files received." (screenshot),
  stand-in OK, files in Pictures/ClipDrop; re-arm after it also clean (p2p-wlan0-2, port 57508). ALL emulator findings
  from run 48395286504 now pass on the emulator. Session quit (seq 129).
- 2026-12-09 22:20 user listed: "3 photos" label ("M it matc"), old lint errors, Aware piece 2/3, QR start, Bluetooth B.
  DONE LOCAL (not pushed): 9cec627 count label photos/videos/files (Android 50/50 tests; iOS COMPILE-ONLY -> needs push +
  ios-build CI); 9503e40 lint 51 -> 0 errors (two real bugs: VIBRATE missing, COARSE location missing; not emulator-run).
  RESEARCHED, NOT BUILT (asked user): Aware piece 2 = Android NAN/P2P concurrency timing (untestable here: emulator has no
  Aware, OnePlus 12 Aware off); piece 3 = settings text (small); QR start = QrEncoder.kt has NO callers, needs a screen
  (reuse rule -> O+ ios_qr_dialog.xml) + "showing QR starts the network"; Bluetooth B = backup only if option A (iPhone joins
  DIRECT-) fails on real phones; Android CredsBleServer.java exists, iOS CoreBluetooth would be new, Simulator has no BT.
- 22:20 user: "get this done more quick" -> BUILT QR start (MainActivity showReceiveQr: O+ ios_qr_dialog layout, link =
  ClipDropService.armedUrl, ACTION_SHOW_QR -> onTap()) + Aware piece 3 line (ClipAwareSupport.isSupported). lint 0, 50/50.
  HELD (untestable here): Bluetooth B, Aware piece 2.
- NEXT: user OK to push 1e7b527..HEAD -> ios-build CI (label tests) + emulator re-check (permission paths,
  receive still works); user decision on QR / Bluetooth B / Aware 2-3.
- "Test as much as you can" pass 2026-12-09 19:30 (no phones): Android 46/46 JVM tests; lint 0 issues in changed files;
  Simulator hand session 48382763951 = send 2 photos + receive 3 files, hashes match both ways, gate logged Wi-Fi Direct.
- NOT testable here: Wi-Fi Aware itself (real iPhone 12+/iOS 26 + Android 14 with Aware pairing + Apple capability);
  the aw=1 path in the Simulator (fake peer's link has no aw; needs a workflow change + push); Android receive screens
  at runtime (no Android run yet: would need a GitHub emulator harness + fake iPhone sender, also a push).
- NEXT: user OK to push the 2 local commits; then optionally the Android emulator harness; piece 2 (Aware vs Wi-Fi
  Direct timing) and piece 3 (settings text) after that.
- RULES: 3-search receipt before fixes; never touch android/docs/PUBLIC_RELEASE_HEADSUP_JOURNAL.md; commits authored
  IvanChanPing noreply, no Claude trailer; push only on the user's OK; check API levels against the compileSdk jar.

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

## 2026-12-09 — User: "3 research on every part, no more runs until everything is fixed". Audit of piece-2 code
- A share sheet inside SwiftUI .sheet: S1 forum 690742/687512 (blank first show), 691106 (share sheet in sheet); S2 present from UIKit/ActivityView pkg, wrapper-in-modal crash reports; S3 present from top presented VC of active windowScene. -> do NOT host UIActivityViewController in .sheet (empty host sheet stays after Files save, hides "Saved").
- B save confirmation: Apple doc CompletionWithItemsHandler = activityType + completed (also false on dismiss) + error; forum 77776 completed can be wrong, 671744 Save-to-Files completed=NO + error; S2 share sheet gives no proof file stored; S3 Apple doc documentPicker(_:didPickDocumentsAt:) export mode = "new copies of the exported documents at the selected destination" -> real proof.
- C files in App Group: forum 780136/726977 device-only permission errors writing App Group (we only read); forum 854134 asCopy default flipped to false in iOS 27, 772053 asCopy:true fixes empty picker -> pass asCopy:true explicitly (originals stay for the full app).
- D install overlay: Apple docs appStoreOverlay + SKOverlay.AppClipConfiguration correct; SKOverlay fetches from App Store (forum 660213), fails in TestFlight (662866/702104); SKOverlayDelegate.storeOverlayDidFailToLoad -> present via UIKit SKOverlay + delegate, log failure (app not published yet = expected fail).
- E tests: Apple element doc multiple-match fails; forum 716416 export picker shows "Save" with asCopy:true; duplicate labels also hurt VoiceOver -> unique accessibilityIdentifier on the control itself (banner pills get flowPill.<title>); recvSave id on FlowCapsuleButton already resolved to the Button in run 48217977335.
- Screens 13/14 (ios-build 48213145313) viewed: layout OK; page line still says "saved in ClipDrop".
DECISION PENDING (user): share sheet (current, user's earlier pick) vs direct Files export picker (proof of save, one less tap).
- 2026-12-09 user chose: "Files screen directly". Built (local, compile UNVERIFIED until CI):
  - NEW ios/SharedUI/ClipSaveExporter.swift: TopPresenter (foreground scene key window -> top presented VC), ClipFileExporter (UIDocumentPickerViewController forExporting asCopy:true, delegate kept alive by static, logs present/copies/cancel), ClipAppOffer + ClipAppOfferWatcher (UIKit SKOverlay AppClipConfiguration, logs shown/dismissed/failed-to-load).
  - ReceiveRootView: removed SwiftUI .sheet + FileShareSheet + .appStoreOverlay; Save -> ClipFileExporter, Get app -> ClipAppOffer.
  - ReceiveCoordinator.markSaved(copies:): Saved only if copies >= files received.
  - IOSFlowKit pill(): accessibilityIdentifier flowPill.<title> (unique test ids; labels unchanged).
  - UI test saveToFiles(): tap recvSave -> Files screen -> tap hittable "Save" without recv/flowPill id -> log whether Saved appears (not asserted).
  - Not changed: page line "from X · saved in ClipDrop" (still accurate: files are in ClipDrop's storage).
  Residual unknowns (only a run can show): Files export screen inside an App Clip on the Simulator; whether its Save is enabled on an empty "On My iPhone"; SKOverlay outcome for an unpublished app (expected: failed-to-load, logged).
- 2026-12-09 run 48224413520 ios-build SUCCESS (BUILD SUCCEEDED, 51 tests 0 failures) -> ClipSaveExporter etc. compile. Run 48224413449 clip-sim FAIL x4 at test line 168: "Failed to get matching snapshot: No matches found for Element at index 1" inside saveToFiles() (iterating allElementsBoundByIndex + isHittable right after tapping recvSave). App side reached the complete screen (labels: Save to Files / Get ClipDrop… / Close / Save). Files screen appearance NOT observed (test died first).
  Receipt: S1 exact (forums 133026, 741983, 812307: index snapshot stale), S2 broad (wait for destination element with hittable predicate), S3 XCTNSPredicateExpectation "exists == true AND hittable == true" on firstMatch (key is hittable). Fix: single live predicate query excluding recv*/flowPill* ids, firstMatch + XCTWaiter 20 s; no index enumeration. Other allElementsBoundByIndex uses (alert labels L31, picker labels L115) are pre-existing, static screens, left as is.
- 2026-12-09 USER RULE: no scripted button taps; start the sim, wait, hand-click each step. Decisions: clip-sim-transfer = manual start only; hand-click harness = EXISTING clip-sim-remote.yml + ios/ClipUITests/ClipRemoteTests.swift (db7388d, Dec 7; command file box tracker-bridge/static/simclip.txt, replies uploads/clrc-<seq>.jpg/.txt, verbs launch send|recv, tap, label, id, swipe, wait, shot, quit). Not rebuilt in iosmaps-rea-macos: the box address is already in this public repo (clip-sim-remote + clip-sim-transfer LOG_URL).
  Both workflows now workflow_dispatch only. Dispatch from this branch VERIFIED possible (runs 47923347896/47921414831 event=workflow_dispatch; workflow ids 444700454/444693288). Box helper: /mnt/HC_Volume_105518598/coord/clipdrop-sim/cl.sh "<verb args>" (one action -> reply + shot).
  NEXT: push, `gh workflow run clip-sim-remote.yml --ref claude/appclip-sim-transfer`, wait for clrc "session start", then by hand: launch recv -> Accept -> wait -> Save to Files -> (Files screen) Save -> look for Saved.
- 2026-12-09 HAND-CLICK SESSION run 48230725543 (clip-sim-remote, every tap chosen from the screenshot; shots box coord/clipdrop-sim/shots/0032-0040):
  OBSERVED: launch recv -> dark offer banner (Decline/Accept) | Accept -> "Connecting…" banner + red Cancel | ~6 s -> "3 photos received", 2 thumbnails + grey (3rd file is .bin), banner Close/Save, page "Save to Files" + "Get ClipDrop…" link.
  OBSERVED: Save to Files -> Apple Files export screen INSIDE the clip after ~1-3 s ("On My iPhone", Browse, Save, footer "3 Items"). Tapped Files Save (by position 0.911,0.115; not in the clip's element tree) -> shot 0037 shows from_android_1… and from_android_blob.bin being written, "3 items" -> screen closed.
  PROBLEM: clip still shows "Save to Files" (no "Saved") after the copy. Cause UNKNOWN: the clip's export:/receive saved log lines are queued in DiagLog (flush only called by transfer code) and the remote workflow does not dump the Simulator log. No guess made.
  OBSERVED: "Get ClipDrop to save straight to Photos" -> StoreKit overlay at bottom: "Get the full app / App Store / ClipDropClip / Developer Preview".
  NEXT: make the export log readable (research first), then find why Saved did not appear.
- 2026-12-09 ROOT CAUSE of missing "Saved" (VERIFIED, same session): clip log (collector diagnostics/phone-ai/imelog.log, flushed by relaunch) = "04:53:54 export: presenting Files export files=3" then "04:54:18 export: cancelled" right after tapping Files Save; yet Files app > On My iPhone shows all 3 files (from_android_0, _1, _blob.bin, 4:53 AM) — shot 0050. So iOS (Simulator, export asCopy) called documentPickerWasCancelled although the copy succeeded. Matches Dropbox forum report (cancel instead of pick) + Apple forum 705166/120493 (callback unreliable).
  Also: DiagLog lines only upload on flush (transfer code / clip launch) — relaunch the clip to read them.
  NEXT (needs search 3 + user OK): decide how "Saved" is confirmed when iOS reports cancel.
- 2026-12-09 user: "Honest hint", natural customer language. Receipt: S1 Apple community (open photo -> Share -> Save Image; multi: select -> Share -> "Save ## Images"), S2 HIG writing/offering-help search, S3 read HIG pages (plain words, 1-2 sentences, no "we", "tap", <=3 actions).
  Built (local, compile UNVERIFIED): export cancel -> coord.markSaveUnconfirmed() -> page shows under Save to Files: "If you saved them, you'll find your photos in the Files app." / "To add one to Photos, open it, tap Share, then Save Image." (id recvSaveHint). Export callbacks now DiagLog.flush() immediately. Screenshot 15-clip-receive-save-hint.
  Also VERIFIED by hand in session: Files -> open from_android_0 -> Share -> Save Image -> Photos gained a 4th gradient image (3 seeded before).

## 2026-12-09 — after-save guide + Open Files (user approved the wording: "Ye")
- Before saving: "Save to Files" (blue) and "Get the full app" (glass) side by side.
- After the Files screen closes (iOS confirmed OR reported "cancelled", which it does even after saving): "Photos saved to
  the Files app" / "They're not in your Photos yet. To add them:" / 1. Tap Open Files below / 2. Tap a photo / 3. Tap
  Share (the square with an arrow), then Save Image / big blue "Open Files" / "Save to Files again" / get-app link.
- Open Files = `UIApplication.shared.open(shareddocuments://)` in ClipFilesOpener; logs "open files: result=<bool>" + flush.
- Research receipt: (1) exact "shareddocuments:// URL scheme open Files app iOS" -> developer.apple.com/forums/thread/86475,
  /699609, macstories FS Bookmarks: scheme opens Files, undocumented. (2) broad "how can an iOS app open the Files app to a
  folder" -> forums 86475, 712773, 769792: no official API, only this scheme. (3) follow-up "App Clip UIApplication open URL
  scheme other app allowed restrictions" -> Apple doc launching-another-app-s-app-clip, forums 706266/749164: no documented
  rule for a clip opening this scheme -> UNVERIFIED, hand test in the Simulator next.
- Screenshots 14/15 now show the guide. CI + hand test pending.
- 13:18 UTC: pushed 9a6cf70 + 941101f (user OK). NEXT: ios-build CI on 941101f -> view screenshots 13–15 -> dispatch clip-sim-remote and hand-click Open Files (read 'open files: result=' in imelog).
- CI 48310785434 green; shot 14: step 3 truncated 'th…' + black check -> fixedSize vertical on steps + green check (receipt: forums 823675/132489, fatbobman, Apple fixedSize doc).
- 13:52–13:57 UTC hand-click run 48314083219 (build 0f2db38), all taps by hand (seq 67–86):
  VERIFIED: launch recv -> Accept -> complete screen with "Save to Files" | "Get the full app" side by side.
  VERIFIED: Save to Files -> Files export -> On My iPhone -> Save: clip log "export: iOS returned copies=1 of 3", yet
    On My iPhone then listed ALL 3 files (from_android_0.png, from_android_1.png, from_android_blob.bin). BUG (mine):
    markSaved needs copies >= 3, so after a real save NO guide appeared (screen kept the two buttons).
  VERIFIED: closing the export with Cancel -> "export: cancelled" -> guide + Open Files + Save again shown.
  VERIFIED: Open Files from the clip -> log "open files: result=true"; Files app came up with "◀ ClipDropClip" back link,
    BUT on the Recents tab showing "No Recents" — guide step 2 "Tap a photo" does not match; real path is
    Browse -> (folder they picked, e.g. On My iPhone) -> photo.
  SEEN: on the guide screen the top banner overlaps the top of the photo thumbnails (shot 0086).
  HARNESS LIMIT: a coordinate tap brings the clip back to front, so Files-app steps cannot be driven from this session;
    "home" also did not leave the clip, and `label Files` matched the clip's "Save to Files" (substring).
  NEXT (needs user OK on wording): show the guide whenever the Files screen closes after a save (any copies count),
    fix step 2 wording, banner overlap. 3-search receipt before each change.
- USER 2026-12-09: guide screen as shown (current wording, banner overlap) is fine — no wording/layout change. Open: guide not shown after a real save (copies=1 of 3).
- USER "Fix al bugs" -> fixing all 3 product bugs from run 48314083219 (wording kept where it is now true).
  Receipts: B1 exact "forExporting didPickDocumentsAt returns only one URL" / broad "document picker export copies delegate urls count"
  (Apple: "selected a document or a destination") / follow-up -> Apple didPickDocumentAt doc: URL "refers to the new copy … at the
  selected destination … passed only to indicate success". B2 exact "shareddocuments opens Recents instead of folder" / broad "open
  Files app folder from iOS app" (Apple support: Browse tab -> location; forum 86475: swap a file URL's scheme to shareddocuments) /
  follow-up "shareddocuments file URL On My iPhone folder" (MacStories FS Bookmarks: scheme + encoded path reopens the folder).
  B3 exact "ZStack top overlay banner overlaps VStack hardcoded top padding" (safeAreaInset / measured header) / broad "content
  under floating header" / follow-up "ViewThatFits ScrollView fallback" (pitfall: Spacer layouts may fool it -> hand check).
  FIX: (1) markSaved: any export callback = saved (no copies>=count). (2) exporter logs every returned URL + remembers its folder;
  Open Files opens shareddocuments://<that folder>, falls back to plain if iOS says no; step 2 = "Tap a photo" only when the
  folder is known, else "Tap Browse, then the folder you picked". (3) banner height measured (PreferenceKey) -> top Spacer
  minLength keeps the page 12pt below it; ViewThatFits falls back to a ScrollView when the page is too tall.
  UNVERIFIED until CI + hand run: compile; whether the folder URL opens that folder from a clip; ViewThatFits branch choice;
  screenshot renderer may not apply the measured banner height (hand run is the real check). No DBG lines added.
- 14:24–14:35 UTC hand-click run 48321638251 (build 77080c3, CI 48319381410 green), all taps by hand (seq 88–116):
  VERIFIED bug 1 fixed: Save to Files -> On My iPhone -> Save: log "copies=1 of 3", "returned[0] dir=false .../File Provider
    Storage/from_android_blob.bin", "receive saved copies=1 files=3" -> guide shown (recvSaveGuide/recvOpenFiles/recvSaveAgain).
  VERIFIED bug 3 fixed: shot 0096 — thumbnails ~12pt below the banner, whole guide fits down to the get-app link.
  VERIFIED bug 2 fixed: Open Files -> "open files: requesting shareddocuments:///…/File%20Provider%20Storage/" result=true ->
    Files opened ON "On My iPhone" showing the 3 files (shot 0098), "◀ ClipDropClip" back link. Step 2 "Tap a photo" matches.
  VERIFIED rest of the guide: tap photo -> opened full screen with the toolbar hidden (one extra tap showed it) -> Share ->
    "Save Image" -> Photos app: newest item = from_android_0, "Recent Days" card with the saved badge (shot 0116).
  Harness note: once another app is in front, front() = springboard and coordinate taps DO reach that app (Files/Photos);
    Photos is only in the App Library (System group) on this Simulator.
  NEXT: full app (one-tap save to Photos), reminder notification, then piece 3 (Android).

## 2026-12-09 — PIECE 3 (Android tap / connect) — map BEFORE code (user: "Now buil andr sid")
Spec = DESIGN_FLOWS.md "Android side": receive by default (always listening), tap OR QR, tap carries a session ID,
option A = Wi-Fi Direct with name+password chosen while idle, network starts only after the tap.
VERIFIED prerequisites (this session):
- Baseline android/ never compiled before: FAILED (manifest launcher + ClipDropTileService pointed at a never-added
  BridgeShareLauncherActivity, introduced by 15da43e). Fixed -> back to existing .ui.MainActivity. Now BUILD SUCCESSFUL,
  29/29 JVM tests (log /mnt/HC_Volume_105518598/tmp/clipdrop-build/baseline2.log). Worktree moved to the volume
  (/mnt/HC_Volume_105518598/agent-work/clipsim-wt, /tmp/clipsim-wt is a symlink). Signer = ~/.android/debug.keystore EE:B7:99:52.
- FGS background start (developer.android.com restrictions-bg-start, READ): no HCE exemption; allowed from user UI
  (activity/tile/notification) and after BOOT_COMPLETED. Android 15 boot list forbids dataSync/camera/mediaPlayback/
  phoneCall/mediaProjection/microphone only -> connectedDevice OK at boot. => "receive by default" = one quiet FGS
  started from the app/tile and re-armed at boot; the HCE tap only signals the already-running service (same process).
- HCE: SharedNdefHceService requireDeviceUnlock=false; Android forwards SELECT/READ to it when screen on.
- iOS Invocation parser ignores unknown query keys -> adding `sid` is safe. ClipDropServer takes a fixed port;
  ReverseBootstrapServer always binds 0 -> needs a port param.
- Wi-Fi Direct: WiDiNetworkManager.createGroup(WifiP2pConfig networkName/passphrase, persistent off) exists (SHAREit port);
  Android doc: createGroup "creates an access point" legacy clients join with name+passphrase. GO ip 192.168.49.1 per
  ENGINE_SPEC (checked at runtime + logged).
- DiagLog is default-OFF + points at a dead trycloudflare tunnel -> new bounded ClipLog -> imelog/clipdrop-android
  (collector probe landed in diagnostics/phone-ai/imelog.log).
ORDERED FLOW (Android):
 1 ARM (FGS "Ready to receive from iPhone"): mint sid(16 hex), ssid "DIRECT-xy-<name>" (<=32B, ASCII), pass 12 alnum,
   code 6 digits, ports p (TCP) + bp (bootstrap) random 40000-59999, ba/bt, host 192.168.49.1 -> URL mode=recv + sid ->
   SharedNdefHceService.publishClipDrop. No radio is touched.
 2 TAP: iPhone reads the NDEF file -> SharedNdefHceService (main thread) calls the service's tap listener once per armed session.
 3 NETWORK: createGroup with the pre-chosen name/pass (2.4 GHz) -> group ready -> check name/pass/GO ip -> bind
   ClipDropServer(p) + ReverseBootstrapServer(bp) with the pre-minted code/ba/bt. Timeout 120 s with no consent -> re-arm.
 4 RECEIVE: existing consent notification (Accept/Decline) -> MediaStoreSink -> result.
 5 END: tear down group+servers, show result 10 s, then RE-ARM with fresh creds (never reuse a URL).
 Entry points changed together: MainActivity button + ClipDrop QS tile -> arm/disarm toggle (pref, survives reboot);
 BootReceiver re-arms; Android->iPhone send (Share) still uses LOHS and re-arms after if receive-by-default is on.
UNVERIFIED (device only, all logged): iPhone background-reads Android HCE tag; iPhone joins DIRECT- network;
group-up time vs clip open; whole tap on real phones. NOT in this slice: Android receive SCREEN (still notifications),
QR start (QR needs "showing QR = start network"), option B Bluetooth.
- 2026-12-09 ~15:10 UTC PIECE 3 slice 1 BUILT (local commit below, not pushed):
  VERIFIED: assembleDebug + testDebugUnitTest green, 35 tests (6 new ArmedCredentialsTest); APK at repo root
  clipdrop-debug.apk, signer eeb79952…cf7 (fixed key), package com.clipdrop.app, launcher com.bridge.share.ui.MainActivity.
  Files: ClipLog.kt, ArmedCredentials.kt (+test), ClipDropService (arm/onTap/finishSession/receiveListener/setReceiveByDefault/
  rearmAfterBoot, sticky restart re-arms, startForeground refusal logged), ClipDropHostController.startArmed,
  WiDiNetworkManager.startWithCredentials, SharedNdefHceService.TapListener (first NDEF READ per SELECT), InvocationUrl sid,
  ReverseBootstrapServer.start(port), MainActivity "Receive from iPhone: ON/OFF", tile labels, BootReceiver.
  NOT VERIFIED (needs real phones; no device here, redroid forbidden, emulator has no NFC/P2P): every runtime step.
  Device test also needs the clip on a real iPhone = Apple development signing + Settings > Developer > Local Experience
  (reference_appclip_testing_without_review) — the existing Apple Team ID blocker.
  NEXT: user OK to push; then slice 2 = Android receive SCREEN (no Android design exists yet — ask) + QR start.

## 2026-12-09 — User: (1) receive option "as it does now OR all the time", (2) Wi-Fi Aware when available, (3) "not allowed to build the receive screen from scratch — pick from what we already built"
Interpretation of (1): a Wi-Fi setting — "start Wi-Fi when an iPhone taps" (current) vs "keep Wi-Fi ready all the time".
Existing pieces found in the app (com.bridge.share.ui): ReceiveUi -> OverlayReceiver/OverlayCard (floating card + island pill,
needs "Display over other apps") or ReceiveBottomSheetActivity/ReceiveCard (sheet), both driven by the ReceiveController
interface (EngineReceiveController = Bridge's live one). Bridge ReceivePrefs Off/Always/10-min = Bridge's own receiver.
conn/WifiAwareConnection.java (Bridge Aware publish/subscribe, PSK data path) also exists.
Research receipts (sources opened; WebFetch unavailable -> curl/r.jina.ai):
- Topic A always-on network. S1 "WifiP2pManager createGroup from foreground service background": WifiP2pManager ref + Wi-Fi Direct
  guide READ: no app-state rule stated. AOSP main WifiP2pServiceImpl (extra, not a search): CREATE_GROUP checks only
  NEARBY_WIFI_DEVICES; autonomous groups get NO idle timeout (setP2pGroupIdle only if !mAutonomousGroup); GroupCreatedState
  exit -> DetailedState.DISCONNECTED + CONNECTION_CHANGED broadcast (= group gone). S2 "Wi-Fi Direct group owner keep running
  background battery": GO acts as an AP (beacons, DHCP); S3 (from S2 "GO power-save services") TI e2e 302670 READ:
  Opportunistic Power Save only saves when all clients sleep, GO wakes for a CTWindow after every beacon -> always-on costs battery.
- Topic B Wi-Fi Aware. S1 "iOS 26 WiFiAware App Clip": Apple App Clip functionality doc READ — WiFiAware not in the
  "no functionality" list, nothing says the clip may hold the wifi-aware entitlement (UNRESOLVED). WiFiAware doc READ: pairing
  first via AccessorySetupKit or DeviceDiscoveryUI, then connections. Entitlement doc READ: array Publish/Subscribe.
  S2 "Wi-Fi Aware iPhone Android interoperability pairing 2026": forum 801280 READ (Sep 2025, S25 both sides): iOS drops
  Android publish "missing DCEA attribute"; 6-digit PIN pairing -> status 15; DTS: talk to the Android vendor.
  S3 (from S2 "DCEA/PASN"): forum 845528 READ (Sep 12 2026): Android<->iOS Aware still unvalidated publicly.
  Memory: user reported iPhone->Android Aware working first-hand (2026-07-13); user's OnePlus 12 has Aware disabled by OPLUS.
  => NOT built: needs the managed Apple entitlement (paid account + Apple approval), a one-time pairing UI on the iPhone, and an
  Android with Aware pairing (Wi-Fi Aware 4.0). Wi-Fi Direct stays the path.
- Topic C prompt from background. S1 "start activity from foreground service background ... SYSTEM_ALERT_WINDOW": BAL doc READ —
  a foreground service is NOT an exemption; exemptions = visible window, notification-tap PendingIntent, SYSTEM_ALERT_WINDOW granted.
  S2 "show accept prompt from background service incoming file": time-sensitive notification doc READ (POST_NOTIFICATIONS, channel);
  AOSP Bluetooth OPP pattern = notification that opens the accept screen. S3 (from S2 "full-screen intent"): source.android.com
  fsi-limits READ — Android 14+ FSI default only for calling/alarm apps; denied -> heads-up for 60 s.
  => Prompt = existing floating card when overlay is granted; else a HIGH-importance notification (Accept/Decline + tap opens the
  existing bottom sheet). Never startActivity from the service.
PRE-BUILD RISK PASS
- Assumptions: createGroup from FGS allowed (AOSP main VERIFIED, OEM UNVERIFIED -> ClipLog shows failures); group stays up with
  no client (AOSP VERIFIED); overlay add from service with permission (Bridge code path, device-proven per its comments).
- Unknowns: system hotspot / cast may tear our group down (HalDeviceManager priority, memory 2026-11-03) -> new onGroupLost
  callback ends the session and re-arms; 3 network failures in a row in always-on -> wait for a tap that round.
- Preconditions: NEARBY_WIFI_DEVICES (checked, logged), POST_NOTIFICATIONS (MainActivity requests), overlay optional.
- Entry points: every arm goes through armNow (button, tile, boot, sticky restart, finishSession, REARM); both receive
  flows' consent goes through receiveListener -> showPrompt.
- Cancel must be real: ClipDropServer/ReverseBootstrapServer stop() now close the live socket.
- Stale callbacks: receiveListener checks controller === owner (a late result from a canceled session can't kill the next one).
- Verification: JVM tests + build here; device UI + iPhone join UNVERIFIED (no phone; no NFC/P2P in any test device I may use).

## 2026-12-09 — USER: "Wi-Fi Aware = the MAIN option, Wi-Fi Direct = fallback; we can set up what it needs";
## "don't research limits our own apps already handle — take an app we already made and make it work"
Reuse inventory (VERIFIED by reading):
- iOS: aware-bridge `ios/BridgeShare/Transport/AwareTransport.swift` (217 lines): WACapabilities gate, publish via
  NetworkListener(.wifiAware(.connecting(to: service, from: paired))), subscribe via NetworkBrowser -> NetworkConnection,
  .bulk mode, TLS() (ClipDrop must use TCP: Android side is a plain socket). Pairing UI NOT built there.
- Android: this app's `com.bridge.share.conn.WifiAwareConnection` (attach/publish/subscribe/requestNetwork, PSK, Android
  <-> Android only; no Aware pairing). aware-bridge/android has no Aware code.
Docs read (only for what no app of ours covers = the iPhone<->Android pairing):
- Apple "Building peer-to-peer apps" + "Connecting paired devices": pair FIRST with DeviceDiscoveryUI
  DevicePicker(.wifiAware(.connecting(to: .userSpecifiedDevices, from: service))) on the subscriber (iPhone) /
  DevicePairingView on the publisher; then NetworkBrowser .matching(predicate on WAPairedDevice) -> NetworkConnection.
  Entitlement com.apple.developer.wifi-aware = ["Publish","Subscribe"]; Info.plist WiFiAwareServices {"_clipdrop._tcp":
  {Subscribable:{}}}; no Simulator support (real iPhone 12+ on iOS 26 only).
- Android (API 34+): PublishConfig.Builder.setPairingConfig(AwarePairingConfig.Builder().setPairingSetupEnabled(true)
  .setPairingVerificationEnabled(true).setPairingCacheEnabled(true).setBootstrappingMethods(PIN_CODE_DISPLAY|...)
  .setSupportedCipherSuites(...)); callbacks onBootstrappingSucceeded(peer, method), onPairingSetupRequestReceived(peer,
  requestId) -> DiscoverySession.acceptPairingRequest(requestId, peer, alias, cipherSuite, password=PIN),
  onPairingSetupSucceeded(peer, alias), onPairingVerificationSucceed(peer, alias); gate Characteristics
  .isAwarePairingSupported() + getSupportedPairingCipherSuites().
- AOSP main (reference read, not a search): WifiAwareStateManager passes the pairing NIK only to publish/subscribe;
  WifiAwareDataPathStateManager has NO pairing/NPK use -> the data link's security on Android is app-supplied
  (PMK / passphrase / open), not derived from the pairing.
MAKE-OR-BREAK (device-only, flag before building on top): which data-link security the iPhone uses toward a PAIRED
Android, and whether Android's public API can answer it. Built observable: every step logs on both sides (ClipLog /
clip DiagLog); any failure or timeout -> Wi-Fi Direct fallback (already built).
PLAN (slices, riskiest first):
 1. PROBE slice in the real apps: Android publishes _clipdrop._tcp with pairing (PIN shown on the existing receive card),
    accepts pairing, requests the data link as responder, runs the ClipDrop protocol on it; tag carries aw=1 + an=<alias>.
    iOS (full app + clip, #available(iOS 26)): if aw=1 and WACapabilities -> paired device named <alias>? connect : show
    DevicePicker once (PIN) then connect; else / on failure / after timeout -> existing DIRECT- join. Pass check = both
    logs show "aware connected" + a file received over Aware.
 2. Timing between the two: Android keeps Aware published for the iPhone's Aware window, then brings up the Wi-Fi Direct
    group (P2P and NAN may not run together on some phones); iPhone tries Aware first, then joins DIRECT-.
 3. Settings: Wi-Fi Aware shows as the main option, Wi-Fi Direct as fallback (Android screen + both logs).
USER SETUP NEEDED: Apple Developer Program (paid) + Wi-Fi Aware capability on the app AND App Clip identifiers (Xcode
"Wi-Fi Aware" capability; managed per our 2026-07-13 notes) + signing for a device build; an iPhone 12+ on iOS 26; an
Android 14+ phone with Wi-Fi Aware pairing (OnePlus 12 has Aware switched off -> it will always use Wi-Fi Direct).
UNKNOWN still open: whether an App Clip may use WiFiAware/DeviceDiscoveryUI (not in Apple's "no functionality" list;
no doc says yes) -> first device run of the clip answers it; the full app path does not depend on it.

## 2026-12-09 — Wi-Fi Aware piece 1 built
- Contracts read from Apple JSON docs: WASubscriberBrowser.makeDescriptor()/configureParameters(_:)/makeEndpoint(from:),
  BrowserProvider.wifiAware(_:active:), WASubscriberBrowser.Devices.allPairedDevices/userSpecifiedDevices/matching,
  DevicePicker.init(NWBrowser.Descriptor, onSelect:(NWEndpoint)->Void, label:, fallback:, parameters:),
  NWEndpoint.wifiAware, NWParameters.wifiAware, WACapabilities.Feature.wifiAware, WAPairedDevice.name.
- Android pairing signatures read with javap from the API 35 jar (compileSdk 35) AFTER a failed build: I first checked
  the API 37 jar; AwarePairingConfig.Builder.setSupportedCipherSuites is API 36 -> compile error. Receipt: S1 api_diff/36
  (added in 36; default NCS_PK_PASN_128), S2 Characteristics doc + api_diff/36 AwarePairingConfig (getSupportedCipherSuites
  also 36), S3 AOSP AwarePairingConfig.java (Builder default mCipherSuites = PASN_128). Fix: drop the call.
- Design choices: iPhone connects only to PAIRED Androids (Apple API); pairing via a small "Pair with Android" button
  (only on Aware iPhones); Android shows the code as a heads-up; both run Aware next to Wi-Fi Direct (timing = piece 2).

## 2026-12-09 — USER: "one gate at the beginning that checks both devices have Wi-Fi Aware, not an error when it tries to
## connect and then has to do it again"
- ClipAwareConnector.gate(androidAware:) runs ONCE before any connection: Android aware (tag aw=1) AND iPhone aware
  (WACapabilities) AND a paired device exists (first snapshot of WAPairedDevice.allDevices, 2 s cap) -> Wi-Fi Aware only;
  otherwise Wi-Fi Direct only. runSend no longer falls back after an Aware failure: it shows the failure instead.
- Android unchanged: it cannot learn the iPhone's capability before the tap (NFC is one-way), so it keeps offering both;
  the iPhone, which knows both answers at the start, decides. Logged as "transport gate: ... -> <path>".

## 2026-12-09 — iOS test for the gate (user: "Ye")
- ios/Tests/ClipAwareGateTests.swift: no aw / aw=0 -> awareAvailable false; aw=1 -> true; gate(androidAware:false) == false;
  Simulator (no Aware) + aw=1 -> false. Runs in ios-build CI. First ios-build for c77e6a5 (48352264017) never started:
  "job was not acquired by Runner" (macos-15 arm64 capacity / Free plan 5 concurrent macOS jobs shared with other
  sessions' sim runs); re-run superseded by this push.
### 2026-12-09 ios-build 48356265920 (f7c4e20) passed
- 55 tests / 0 failures; ClipAwareGateTests 4/4 passed (log: /mnt/HC_Volume_105518598/tmp/ios-build-48356265920.full.log).

### 2026-12-09 19:30 test pass (user: "Tes as much as u c")
- VERIFIED Android (box): new ClipDropReceiveControllerTest 9/9; all 46 JVM tests pass (gradle testDebugUnitTest).
- VERIFIED lint finding + fix: lintDebug flagged NewApi in my code (ClipDropService:203/208 called isSupported /
  supportSummary in the companion of @RequiresApi(34) ClipAwareHost; ClipDropHostController:269 aware?.stop()) and
  MissingPermission at ClipAwareHost publish(). Receipt: S1 exact NewApi Companion query -> developer.android.com
  RequiresApi ref + AndroidX compat.md (annotation = requirement on the caller, NewApi enforces it, @SuppressLint
  discouraged); S2 broad "NewApi RequiresApi version check older devices" -> compat.md delegation + xckevin minSdk
  article (SDK_INT guard + small annotated holder); discovery @ChecksSdkIntAtLeast -> S3 -> ChecksSdkIntAtLeast ref +
  dev.to/vtsen (fix callers with inline SDK_INT checks). Fix: ClipAwareSupport object (no annotation), stop() guard,
  NEARBY_WIFI_DEVICES check in publish() (SDK annotations.zip: publish @RequiresPermission ACCESS/CHANGE_WIFI_STATE +
  conditional FINE_LOCATION/NEARBY_WIFI_DEVICES). After: 0 lint issues in changed files; lintDebug still fails on OLDER
  errors (GlowView/RippleShader NewApi 33, Bridge conn MissingPermission, ClipDropHostController:72/125 from Aug/Sep).
  APK rebuilt to root, signer eeb79952...cf7 unchanged.
- VERIFIED Simulator hand session (clip-sim-remote run 48382763951, every tap by hand via
  /mnt/HC_Volume_105518598/coord/clipdrop-sim/cl2.sh = cl.sh with inotify instead of sleep): launch send -> picker ->
  2 photos -> Add -> "Sent / 2 photos sent to Fake Android"; clip log "transport gate: android aware=false iphone
  aware=false paired=false -> Wi-Fi Direct"; launch recv -> Accept -> "3 photos received"; run checks: Android got
  the clip's 2 sha256 exactly, clip inbox has the 3 sent files exactly; run conclusion success. No "Pair with Android"
  button shown (Simulator has no Wi-Fi Aware).
- OBSERVED (pre-existing, not changed): receive offer/complete say "3 photos" although one file is a .bin; its
  thumbnail is a blank grey tile.
### 2026-12-09 20:35 Android emulator hand session (run 48395286504, API 34, every tap by hand)
- VERIFIED: install + permission dialogs (location, nearby, notifications, media, photos); arm on API 34 logs
  wifiAware=[sdk=34 feature=false] (lint fix path, no crash); "Keep on all the time" -> listeners + Wi-Fi Direct
  group ready; fake iPhone (heap-dump link) -> notification prompt; floating card (after granting Display over other
  apps in Settings by hand) -> Accept -> stand-in got OK, app ok=true files=2, /sdcard/Pictures/ClipDrop/IMG_0000/0001
  sha256 == sent files; pill with green check; Decline -> ERR:declined; wrong code -> ERR:badcode, no prompt.
- Screen was 320x640: had to `wm size 1080x2400` (test device change) to reach the Wi-Fi radio -> finding (1).
- Stand-in mimic_sender.py socket timeout 30 s < human tap time; real FileSender.helloReplyTimeout=120 s, Android
  CONSENT_TIMEOUT_MS=110 s (consistent). Queuing several taps at once was refused by the permission check.
- Shots: /mnt/HC_Volume_105518598/coord/clipdrop-sim/shots-android/ ; helper an.sh (inotify, no sleep).
### 2026-12-09 21:30 fixes for the emulator findings (user: "Do extensive research to fix all of them")
- Research (3 searches each, sources opened): ScrollView (developer.android.com ScrollView ref: one direct child,
  setFillViewport; codepath guide); socket (JDK-4493377: first write to a closed peer succeeds, 2nd throws; Oracle
  connection-release guide); Wi-Fi Direct (Briar #2379 removeGroup->wait->createGroup; AOSP Wifi d4eb9d10bc
  supplicant keeps the group; SO 13252573 BUSY until the old group is removed; WifiP2pListener.onGroupRemoved);
  notifications (Android group docs: auto-group, summary; Android Authority: Android 16 force-groups per app;
  Google Nav SDK shared notifications); timeout (CountDownLatch.await false = elapsed; approval-pattern sources).
- VERIFIED repro: ClipDropSessionDisconnectTest.senderLeavesBeforeAccept failed on the old code (no result), passes
  after the fix. All 49 JVM tests pass. Lint: no new error class (WiDi MissingPermission moved lines, 4 -> 3).
- UNVERIFIED until an emulator re-run: Wi-Fi Direct re-arm after a session, sheet opening from the grouped
  notification, ScrollView on 320x640.

### 2026-12-09 22:00 count label matches the file types (user: "the 3 photos label … M it matc")
- OBSERVED before (Simulator run 48382763951 + hand session 48230725543): "3 photos received" when file 3 was a .bin.
- Research receipt: S1 exact (AirDrop mixed-type alert wording: nothing documented; Apple discussions fetch empty);
  S2 broad (Quick Share receive-count wording: android.com page; discovery = MediaProvider typed plurals);
  S3 derived (AOSP MediaProvider main strings.xml READ: permission_write_image "photos", _video "videos", _audio
  "audio files", _generic "items"). Ground truth O+ Connect ConfirmSeedlingCard.n0 (smali READ): default
  receive_success_file_count "N files received."; receive_success_picture_count only if batch type contains "image".
- DECISION (mine, named): all image/x -> "photos" (approved iOS word), all video/x -> "videos" (AOSP), else "files" (O+).
- iOS: FlowItemKind + flowItemCount (IOSFlowKit) replace flowPhotoCount; Offer.kind (link), state.itemKind (link until
  DONE, then real committed MIME types, logged "receive kind="), Invocation.incomingKind (`kind`, absent = files),
  send state pickedKind from the picked items' first content type (same type staging sends). Tests: UIStateTests,
  CoreInvocationTests, ReceiveTests (.bin -> files at DONE). COMPILE-ONLY: no Swift on the box -> ios-build CI.
- Android: InvocationUrl.kindOf + `kind` for mode=send; 50/50 JVM tests VERIFIED; APK rebuilt, same signer.
- NOT changed (noted): the clip's save guide text ("Photos saved to the Files app", "Save Image") is photo-specific.

### 2026-12-09 22:15 Android lint clean (user: "older lint errors") — 51 errors -> 0 (85 warnings left)
- Receipts (3 searches each, sources opened, files /mnt/HC_Volume_105518598/tmp/clipkind/*.md):
  VIBRATE: S1 exact SecurityException "Requires VIBRATE" (AOSP throw site) -> S2 broad haptics permission (haptics-apis
  READ: "Playing any VibrationEffect requires the VIBRATE permission") -> S3 VIBRATE protection level normal (install-time).
  Location: S1 exact "must be requested with ACCESS_COARSE_LOCATION" (runtime doc READ) -> S2 broad approximate/precise
  (codelab READ: app should still work with approximate) -> S3 Wi-Fi Direct + approximate (wifi-permissions: <=12 uses FINE).
  Band: S1 setGroupOperatingBand WrongConstant -> S2 band constants -> S3 constant values; javap android-35: 2GHZ=1 5GHZ=2.
  Tile: S1 StartActivityAndCollapseDeprecated (behavior-changes-14 READ: Intent version throws) -> S2 tile launch older
  versions (discovery TileServiceCompat) -> S3 TileServiceCompat ref READ (core 1.12.0); bytecode: >=34 PendingIntent, 24-33 Intent.
  NewApi: S1 RuntimeShader null-check guard -> S2 lint SDK_INT detection (AOSP compat.md READ: @RequiresApi enforced by
  NewApi; @SuppressLint NewApi "strongly discouraged") -> S3 class extends RuntimeShader @RequiresApi pattern.
  MissingPermission: S1 startLocalOnlyHotspot/createGroup perms (wifi-permissions READ) -> S2 lint fix options -> S3
  RequiresPermission anyOf/conditional; SDK annotations.zip READ: createGroup/connect allOf {NEARBY, FINE} conditional.
  AppCompatCustomView: S1 lint message (Mozilla 1409550 READ) -> S2 AppCompatImageView vs ImageView (ref READ: extends
  ImageView + tint) -> S3 AppCompat widget outside AppCompat theme; appcompat 1.7.0 bytecode: checkAppCompatTheme -> Log.e;
  app theme = @android:style/Theme.Material.Light -> keep ImageView, suppress with reason.
- VERIFIED: lintDebug 0 errors, testDebugUnitTest 50/50, assembleDebug OK, APK has VIBRATE + ACCESS_COARSE_LOCATION,
  signer eeb79952...cf7. NOT run on the emulator yet (runtime permission paths compile-checked only).
### 2026-12-09 22:35 pushed d37a80e; ios-build 48419213355 PASSED (58 tests, 0 fail, incl. 3 new label tests); emulator 48419214076
- VERIFIED on emulator by hand: COARSE+FINE+VIBRATE granted; Aware line shown; Show QR (off -> toast, on -> dialog, network ready 0.5 s); Accept -> 2 files.
- User: "when installed, tapping again should open the app, like OShare". READ: AASA already has applinks (parent, /*) + appclips like
  OShare; ParentApp handles the same link (onContinueUserActivity -> send/receive). GAPS: Android LINK_DOMAIN=example.invalid vs iOS
  entitlements example.com (mismatch); AASA TEAMID + com.example bundle placeholders; no hosted ClipDrop link file. Needs user's Apple
  Team ID + domain choice (box sslip.io already serves LocalSend's AASA; 3W7H4PYMCV is LocalSend upstream's team, NOT the user's).
### 2026-12-10 00:00 app-link-sim run 48433517794 (d43b41b): link opened in SAFARI both times (shots uploads/linksim-1/2)
- Box test host clipdrop.204-168-163-118.sslip.io serves AASA appIDs CLPDRP0001.com.example.clipdrop /s* (Caddy block at end of
  /etc/caddy/Caddyfile; backup tmp/clipkind/Caddyfile.bak-1796859911). Runner fetched it fine.
- codesign -d --entitlements on the installed Simulator app printed an EMPTY dict; swcd log has no lines for our domain.
  UNRESOLVED: whether Simulator builds keep entitlements in the __TEXT,__entitlements section instead (codesign would not show
  them) or the unsigned build dropped associated-domains. Not a mechanism verdict yet. Next run must print the binary's
  __entitlements section + swcd state before concluding.
### 2026-12-10 00:56 app-link-sim run 2 48441945300 (07369f9): still Safari, but now explained by data
- VERIFIED: binary __TEXT,__entitlements holds application-identifier CLPDRP0001.com.example.clipdrop + applinks:clipdrop.204-168-163-118.sslip.io
  (codesign shows nothing for Simulator builds). swcd read them; "Developer mode enabled: YES" in the Simulator.
- VERIFIED: swcd only began fetching our link file at the first openurl (00:54:04, route: cdn = via Apple's CDN) and never logged
  a finish; the 2nd open hit "Already downloading". Runner `sudo swcutil dl -d <host>` -> SWCErrorDomain error 7 (meaning not verified).
- NEXT (3rd and last try per 3-tries rule): applinks:<host>?mode=developer (direct fetch from our server, no CDN; Simulator reports
  developer mode YES), open the link only after swcd logs the download finished.

## 2026-12-10 — Link test STOPPED by user
User: "No we've run enough... Enough." No run 3. Tap-to-open-installed-app on the Simulator stays UNPROVEN
(run 2: claim in binary OK, swcd never finished fetching the link file via Apple CDN, Safari opened).
Do NOT re-run app-link-sim.yml or try ?mode=developer unless the user asks. Next real check = signed build once an Apple team exists.

## 2026-12-10 — Link test ROOT CAUSE (from run-2 evidence, no new run)
VERIFIED: `curl -D- https://app-site-association.cdn-apple.com/a/v1/clipdrop.204-168-163-118.sslip.io` (v4+v6) ->
404, Apple-Failure-Reason: SWCERR00301 Timeout, cause "Connection timed out". No Apple 17.x IP in any Caddy log;
box firewall only tarpits port 22; DNS A-only 204.168.163.118. So Apple's crawler cannot reach the host; the
Simulator's swcd (route: cdn) never got the file -> Safari. Apple DTS (forum 821908) recommends ?mode=developer to
bypass the CDN; forum 793261 reports it works on Simulator; run 2 logged "Developer mode enabled: YES".
FIX committed locally (not pushed, awaiting user OK): entitlement applinks:$HOST?mode=developer.
NOTE: real devices without developer mode always use Apple's CDN -> the real link domain must be reachable by Apple's crawler.

## 2026-12-10 — Run 3 (48449911762, b63ba6f, ?mode=developer): no answer
VERIFIED: the built binary carries applinks:...?mode=developer. `simctl openurl` itself timed out after ~30 s
(NSPOSIXErrorDomain 60); in runs 1-2 it returned at once and opened Safari. The step runs with bash -e, so it
stopped there: no screenshot, no swcd log, no report (harness flaw, mine). Our Caddy block for the test host has
no access log, so we can't see whether the Simulator fetched the file directly. Next (needs user OK): openurl `|| true`,
always capture screenshot + swcd log, add a `log` line to the Caddy test-host block.

## 2026-12-10 — Link test DISABLED (user: "disable whatever new features are breaking, go with what worked")
`gh workflow disable app-link-sim.yml` -> disabled_manually. App code unchanged since last green ios-build +
android-emu-remote (d37a80e): the only later changes are app-link-sim.yml + this journal. Tap-to-open stays untested;
do not re-enable without the user asking.

## 2026-12-10 — SCOPE DECISION (user): the App Clip is the product
"Forget the full app... we just need the clip to work. If the clip works it's a success." The full app only matters
for saving photos the clip received. Tap-to-open-installed-app is DROPPED (not deferred). Do not work on universal
links / the full app opening from a tap.

## 2026-12-10 — Steps 1-4 built + pushed; iOS build 48534615735 green (83 tests, 0 failures)
Commits on claude/appclip-sim-transfer: 069d3ee typed boxes; d81d235 Scan QR engine; 77e4266 App Clip URL per
CLIP_URL_DESIGN (Android clipLinkHost default = clipdrop.204-168-163-118.sslip.io in gradle.properties); ccdd335
Android QR = six-line text (NFC keeps URL); 2242cdd boxes hidden + auto-Connect after scan. Codex (gpt-6.1-sol) wrote
all code from specs in docs/design/ios-flows/*_SPEC.md; Android unit tests 60/60.
NOT yet done: any real scan -> connect -> transfer run (Simulator has no camera; needs real devices or an injected QR).
