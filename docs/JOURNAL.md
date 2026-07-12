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
- **NEXT STEP:** user obtains Apple Developer account + a Mac (or cloud Mac); then run `ios/build-on-mac.sh`
  and the `docs/MAKE_OR_BREAK.md` §6 device test (App Clip card fires → PhotosPicker → hotspot join → NWConnection
  bytes arrive). That single test is the go/no-go for the whole project. Until then, no Android work.

## Open unknowns (need Mac + 2 devices — cannot close on this box)
- Does the App Clip **card** fire from our QR/NFC universal link vs Safari fallback (region/iOS/registration)?
- Can the clip **hold a hotspot TCP link** long enough to push N photos foreground, within the ≤15 MB clip size?
- Exact `NEHotspotConfiguration` behavior joining an Android LocalOnlyHotspot (WPA2) from a clip.

## Parked
- Receive-to-iPhone "save workaround" the user recalls — my verified read says clip save is blocked; re-research
  when building receive (does not affect send). See MAKE_OR_BREAK §7.
- Android receiver (foreground hotspot + ServerSocket + MediaStore + QR/NFC emitter) — build AFTER send is green.
