# ClipDrop — Task Journal

## CURRENT STATE / NEXT STEP  (2026-07-12)
- **Goal:** fresh cross-platform share app. Seamless no-install magic = an **iOS App Clip** that grabs the
  iPhone's own photos and **SENDS** them to a nearby **Android** device. iOS App Clip is the make-or-break;
  Android is NOT built until the App Clip send flow is proven on a real iPhone.
- **User decisions (2026-07-12):** (1) focus = iPhone SENDS (Direction A); (2) will obtain Apple Developer
  account + a domain; (3) no Mac yet → I produce iOS source + a Mac build/test script.
- **DONE this session:** scaffolded `/root/agent-work/projects/clipdrop` — README, `docs/MAKE_OR_BREAK.md`
  (feasibility + spike + the device test that closes it), `aasa/apple-app-site-association` template,
  `android/README.md` (deferred), and the iOS App Clip **send spike** source in `ios/AppClip/`
  (Invocation, ClipApp, ClipSendView[PhotosPicker], HotspotJoiner[NEHotspotConfiguration],
  FileSender[NWConnection]) + `project.yml` (XcodeGen), `Info.plist`, `AppClip.entitlements`, `build-on-mac.sh`.
  All iOS is **Mac-build-UNVERIFIED** (no Mac on this box — cannot compile Swift here).
- **VERIFIED (Apple docs, read 2026-06-30, relied on this session):** clip CAN PhotosPicker + Network +
  NEHotspotConfiguration (send path is all-allowed); clip CANNOT save Photos/Files (so receive-to-iPhone =
  full-app only). Local-experience preview tests the card without App Store review or a live domain.
- **2026-08-01:** wrote `docs/IOS_IMPLEMENTATION_PLAN.md` — a per-item (1–21) concrete plan for the
  merged `docs/IOS_CHECKLIST.md`, grounded in the real spike source (verified line refs to
  FileSender/ClipSendView/ClipApp/Invocation.swift, project.yml, entitlements, Info.plist, AASA, build
  script). Phase 0 (items 1–7) + Phase 1 (8–10) are `[on-box]`-actionable NOW without a Mac.
- **2026-08-02: ALL 11 docs/NEXT_STEPS.md ON-BOX items APPLIED** — Swift hardening (1-7), CI
  workflow (8), spike-entitlement split (9), parent app + real App Clip target (10),
  `docs/PLACEHOLDERS.md` (11). Details in the 2026-08-02 log entry below. All Swift remains
  **compile-UNVERIFIED** (no Swift toolchain on this Linux box).
- **NEXT STEP (2026-08-02):** push DiagLog auto-upload branch → `.github/workflows/ios-build.yml`
  macOS CI compile-verifies the Swift + xcodegen project. Then placeholder substitution (needs Team ID /
  bundle root / domain — see `docs/PLACEHOLDERS.md`) and the §6 device test. HARD STOP unchanged:
  no Android (item 20), no items 13-19/21, until §6 green.

## Open unknowns (need Mac + 2 devices — cannot close on this box)
- Does the App Clip **card** fire from our QR/NFC universal link vs Safari fallback (region/iOS/registration)?
- Can the clip **hold a hotspot TCP link** long enough to push N photos foreground, within the ≤15 MB clip size?
- Exact `NEHotspotConfiguration` behavior joining an Android LocalOnlyHotspot (WPA2) from a clip.

## Parked
- Receive-to-iPhone "save workaround" the user recalls — my verified read says clip save is blocked; re-research
  when building receive (does not affect send). See MAKE_OR_BREAK §7.
- Android receiver (foreground hotspot + ServerSocket + MediaStore + QR/NFC emitter) — build AFTER send is green.

## 2026-08-01 — Per-item implementation plans written (docs/IOS_IMPL_PLAN.md)
Read the full spike source this session (FileSender/ClipSendView/ClipApp/Invocation/HotspotJoiner,
project.yml, entitlements, Info.plist, build-on-mac.sh, aasa, MAKE_OR_BREAK §6) and wrote a concrete
plan for every IOS_CHECKLIST.md item 1–21 → docs/IOS_IMPL_PLAN.md. Key design decisions recorded there:
serial-queue one-shot continuation + connect timeout (item 1); stage-to-tmp-BEFORE-hotspot-join
(iCloud originals can't download once on the no-internet hotspot) then chunked streaming (item 4);
PROTOCOL.md v0 framing = HELLO/META(JSON)/DATA-chunks/DONE + OK|ERR ACKs incl. HELLO ACK (items 3/5);
DiagLog buffered + flushed to imelog after hotspot removal (item 6/15); AppClipSpike.entitlements
Hotspot-only variant (item 10); xcodegen parent target w/ on-demand-install-capable clip embed (11).
CURRENT STATE: plan only — no code changed. NEXT STEP: implement Phase 0 items 1–7 in ios/AppClip/
per the plan, then Phase 1 items 9–10 on-box (item 8 CI needs the repo on GitHub = user approval).

## 2026-08-02 — NEXT_STEPS items 1-11 applied on-box (this session)
VERIFIED (read-back greps + `python3 yaml.safe_load` on both YAMLs this session):
- `FileSender.swift`: one-shot connect on serial `DispatchQueue("clipdrop.sender")` + 20 s timeout,
  `.waiting` = log-only transient; Wi-Fi route pin (`requiredInterfaceType=.wifi`, cellular
  prohibited); `Port(integerLiteral:)` (force-unwrap removed); HELLO + DONE replies read via new
  `receiveExact`/`receiveFrame`/`awaitReply` (30 s reply timeout, 64 KiB frame cap); `sendMeta`
  ({v,name,mime,size,index,count} JSON) + `sendRaw` chunks; `SendError` enum.
- `ClipSendView.swift`: two-phase send — stage picks to temp files BEFORE hotspot join (iCloud
  originals need internet), abort if none staged, skipped-count surfaced; after join+connect send
  META then 64 KiB chunks per file from `FileHandle`; names `IMG_%04d.<ext>` 0-based (matches
  `tools/mimic_sender.py:54`); temp cleanup + hotspot remove in defers; "Photos only" caption;
  connect/send failure copy = "Joined Wi-Fi but couldn't reach host:port".
- `ClipApp.swift`: `LaunchState` waiting/launched/noActivity/parseFailed; 5 s no-invocation timeout
  → Local-Experience-prefix hint; parse-failure detail names the missing key with `pass` redacted;
  `.onOpenURL` + `.onContinueUserActivity` share `handle(_:)`; `DiagView` warning screen.
- `Invocation.swift`: guard now rejects `port == 0`.
- `ios/project.yml`: 3 targets — `ClipDrop` parent (sources `Parent/`, `dependencies: embed: true`
  on the clip), `ClipDropClip` flipped to `application.on-demand-install-capable` with full
  `AppClip.entitlements`, `ClipDropSpike` standalone using new `AppClipSpike.entitlements`
  (HotspotConfiguration only).
- NEW files: `ios/AppClip/AppClipSpike.entitlements`, `ios/Parent/{ParentApp.swift,Info.plist,
  Parent.entitlements}`, `.github/workflows/ios-build.yml` (macos-15; xcodegen; unsigned xcodebuild
  of schemes ClipDropClip AND ClipDrop; triggers push+PR on `ios/**`), `docs/PLACEHOLDERS.md`
  (grep-generated file:line inventory incl. the two NEW Parent-entitlement placeholders).
- `HotspotJoiner.swift`: intentionally unchanged — no NEXT_STEPS item touches it.
- Wire contract untouched: `docs/PROTOCOL.md` + `tools/` not edited (frozen).

UNVERIFIED / hypotheses (compile-gated on macOS CI after the user-approved GitHub push):
- All Swift syntax/type correctness (no Swift compiler here). Highest-risk spots: the
  `withCheckedThrowingContinuation` generic annotations, `NWEndpoint.Port(integerLiteral:)`,
  `while let chunk = try handle.read(upToCount:)`, `String(format:"IMG_%04d.%@")`.
- xcodegen embedding the on-demand-install-capable dependency into
  `$(CONTENTS_FOLDER_PATH)/AppClips` (IOS_IMPL_PLAN item 11: confirm in generated pbxproj on Mac).
- DiagLog/imelog auto-upload from IOS_IMPL_PLAN item 6 was NOT built (NEXT_STEPS item 6 scoped it
  to launch state + timeout + redacted parse diagnostics only) — flag for a future pass.

##  — MILESTONE: macOS CI GREEN (Swift compiles)
CI run 30756734256 conclusion=success on commit c4725ef. Phase 0 (Swift harden items 1-7) + Phase 1 (CI item 8) COMPILE-VERIFIED on real macOS (Xcode 16.4, unsigned generic/iOS). Killed "Mac-build-UNVERIFIED". Fixed: ClipSendView try? double-unwrap; Once @unchecked Sendable. Repo IvanChanPing/clipdrop (private), pushed via proxy. NEXT: DiagLog auto-upload (codex, in progress) -> commit+push+CI. Device test (§6) remains user/hardware-gated.

## 2026-08-02 — DiagLog auto-upload implemented on-box
VERIFIED by file read/diff on this Linux box:
- NEW `ios/AppClip/DiagLog.swift`: bounded in-memory buffer (500 lines, 2000 chars per line),
  timestamped lines, `NSLock` for any-actor callers, `NSLog` mirror, foreground-only
  `URLSession.shared.dataTask` POST to `https://204-168-163-118.sslip.io/imelog/clipdrop-appclip`
  with `X-Device` from `UIDevice.current.model` or `iPhone`; failures ignored by design.
- `ClipApp.swift`: logs invocation parsed, parse failed (pass redacted by existing detail helper),
  no-webpageURL activity, and no-activity timeout; failure paths flush immediately because no hotspot
  has been joined.
- `ClipSendView.swift`: one send-flow defer now removes the hotspot config first, logs removal, then
  flushes once. Logs send start, staging skipped/failed/complete, no-photos error, hotspot join ok/fail,
  connect ok, each file sent, DONE ok, and final ERR.
- `FileSender.swift`: logs NWConnection waiting/ready/failed/cancelled, HELLO ok, DONE ok, receiver
  ERR replies, and unexpected reply payloads.
- Untouched per user constraint: `docs/PROTOCOL.md` and `tools/`.

UNVERIFIED: Swift compile/type-check remains macOS CI-gated; this Linux box has no `swift`/`xcodebuild`.

## CURRENT STATE (2026-08-02, session end) — iOS on-box slice COMPLETE + CI-green
- Repo: github.com/IvanChanPing/clipdrop (PRIVATE, branch main). Workflow `.github/workflows/ios-build.yml` GREEN on commit d6ce065 (macOS Xcode 16.4, unsigned `xcodebuild build`). Push via git-push-proxy (Decodo). Classic PAT reinstalled 2026-08-02 (repo+workflow scopes).
- DONE + macOS-CI-compile-verified: Phase 0 Swift harden (NEXT_STEPS items 1-7), Phase 1 (CI item 8, Python receiver item 9, spike/prod entitlements split item 10), Phase 2 (parent+clip App-Clip-type project item 11, placeholder inventory item 12), + DiagLog buffered auto-upload (IMPL_PLAN item 6) -> POSTs to https://204-168-163-118.sslip.io/imelog/clipdrop-appclip after hotspot teardown.
- Protocol v0 (docs/PROTOCOL.md + tools/reference_receiver.py + test_protocol.py) FROZEN + verified (13/13 machine gate + codex/fable dual review SAFE-TO-MOVE-ON).
- Swift COMPILES on real macOS (proven). App WORKING is NOT proven — needs the §6 on-device test.
- BLOCKED ON USER (the only path left): Apple Developer account + Team ID + domain (DEVICE_TEST Step 0 placeholder fill), and a Mac + iPhone + Android for the §6 device test.
- NEXT (when user has hardware): run docs/DEVICE_TEST.md Steps 0-4, say "done"; I curl the imelog collector to read the go/no-go. All-green -> build the real Android receiver (Phase 4).

## 2026-08-02 — NFC Local-Experience plan (no App Store) delivered
VERIFIED on disk this session: parent+clip targets real (`project.yml` clip = application.on-demand-install-capable), entitlements split done, CI builds both schemes, DiagLog + UX item 19 committed (96d1b84). Remaining for NFC tap test = placeholder substitution (TEAMID + bundle root only; domain NOT needed), portal App IDs/app-group/capabilities, Mac build+install, Local Experience registration, NDEF URI tag write (URL must string-prefix-match the registered prefix). Doc correction: MAKE_OR_BREAK §5 "Domain + AASA needed for the real NFC invocation" is WRONG for local-experience NFC — AASA only for Safari banner/Messages/production App-Store path. Plan delivered in chat 2026-08-02.
