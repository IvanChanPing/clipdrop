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
- **NEXT STEP (2026-08-01):** execute `docs/EXECUTION_PLAN.md` — ordered on-box steps
  A0 (read IOS_IMPL_PLAN + source) → A1 PROTOCOL.md v0 → A2 Swift hardening one-pass (items 1-4,6,7)
  → A3 Python loopback receiver+test (only runnable on-box proof) → A4 entitlements split + parent
  target in project.yml → A5 CI workflow (RUN gated on user approving GitHub push) → A6 placeholder
  inventory. HARD STOP after A6/CI-green: no Android (item 20), no items 13-19/21, until §6 green.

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
