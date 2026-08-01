# ClipDrop — On-Box Execution Plan (2026-08-01)

Do-it plan for the autonomous agent on this Linux box (no Mac, no Apple hardware).
Companion to `IOS_CHECKLIST.md` (the 21 items) and `IOS_IMPL_PLAN.md` (per-item design).
Order is dependency-driven; each step names files, commands, and its on-box self-check.

## What is completable on Linux NOW
Checklist items **5, 1, 2, 3, 4, 6, 7** (Phase 0), **9, 10** (Phase 1), **11-as-authoring**
(project.yml parent-target + clip-type edits; compile-verified only by CI), **8-as-authoring**
(workflow file; running it is gated on user approving a GitHub push), and the **item-12 placeholder
inventory** (substitution waits on user values). Everything else is Mac/device/user.

## Track A — agent steps, in order

### A0. Ground (before any edit)
Read `docs/IOS_IMPL_PLAN.md` in full + the 5 Swift files + `ios/project.yml` +
`ios/AppClip/AppClip.entitlements` + `Info.plist` this session (know-before-changing). Where
IOS_IMPL_PLAN.md already fixes a design detail (e.g. exact frame layout), FOLLOW it — do not invent
a competing one.

### A1. `docs/PROTOCOL.md` v0 — the contract, FIRST (item 5)
New file. Must fully specify: HELLO + `code` validation, per-file META frame (name/mime/size),
length-prefixed DATA, DONE, receiver OK/ERR reply (the item-3 ACK), byte order, and error paths
(wrong code, short read). Every later step implements this file; it lands before any code.
Self-check: none executable yet — A3's loopback test is the executable check of this spec.

### A2. Swift hardening pass — ONE pass over the spike (items 1, 2, 3, 4, 6, 7)
- `ios/AppClip/FileSender.swift`:
  (a) one-shot continuation resume: `resumed` flag, all of `start`/`stateUpdateHandler`/timeout on
  ONE serial DispatchQueue; resume only on `.ready`/`.failed`/`.cancelled`; `.waiting` = log + keep
  waiting (verified transient). (b) connect timeout via `asyncAfter` → `conn.cancel()` (delivers
  `.cancelled`, reuses the one-shot). (c) `NWParameters.requiredInterfaceType = .wifi`; surface
  "joined but connect failed" vs "join failed" as distinct statuses. (d) remove the
  `NWEndpoint.Port(rawValue:)!` force-unwrap (guard + thrown error). (e) send the PROTOCOL.md META
  frame before each payload. (f) after DONE, `receive` one OK/ERR reply before reporting success.
- `ios/AppClip/ClipSendView.swift`: delete the `[Data]` accumulator; load each `PhotosPickerItem`
  inside the send loop and release after its frame; filenames `IMG_%04d.<ext>` from
  `supportedContentTypes.first?.preferredFilenameExtension` (+ `.preferredMIMEType`), fallbacks
  `jpg` / `application/octet-stream`; keep images-only and say so in the UI.
- `ios/AppClip/ClipApp.swift`: handle `.onOpenURL` in addition to `onContinueUserActivity`.
- Invocation/status: few-second "no invocation received" timeout with the Local-Experience hint;
  parse-failure shown distinctly.
Self-check: NO Swift/iOS SDK on Linux — every Edit chains a grep read-back of the injected anchor;
compile verification is deferred to A5 CI. Record "compile-unverified until CI" in the journal
(never in repo text, per the no-hedging rule).

### A3. Python reference receiver + loopback test (item 9) — the ONLY executable on-box proof
- `tools/reference_receiver.py` (~60 lines, stdlib only): listen, validate `HELLO:code`, parse
  META+DATA frames, write files to an outdir, reply OK/ERR per PROTOCOL.md.
- `tools/test_protocol.py`: a reference sender that drives it over 127.0.0.1 — happy path (2 files,
  bytes compared after write), wrong `code` → ERR, zero-byte file, oversize/short-read handling.
- Run: `python3 tools/test_protocol.py && echo PROTOCOL-PASS` (self-verifying command).
This pair is the executable spec; the future Android receiver and any protocol change re-runs it.

### A4. Entitlements split + real clip structure in project.yml (items 10 + 11 authoring)
- New `ios/AppClip/AppClipSpike.entitlements`: ONLY
  `com.apple.developer.networking.HotspotConfiguration` (a standalone spike target cannot hold
  `parent-application-identifiers`).
- `ios/project.yml`: spike target → spike entitlements; add near-empty parent app target
  (`ios/App/` with a minimal App.swift); flip the production clip target to the app-clip product
  type with the clip-embed in the parent (`$(CONTENTS_FOLDER_PATH)/AppClips`). Placeholders stay.
Self-check: `python3 -c "import yaml;yaml.safe_load(open('ios/project.yml'))"` chained onto the
edit; xcodegen/xcodebuild correctness is proven only by A5 CI.

### A5. CI workflow (item 8) — author now; RUNNING it is user-gated
- `.github/workflows/ios-build.yml`: `macos-15`, `brew install xcodegen`, `xcodegen generate`
  (in `ios/`), then `xcodebuild build -destination 'generic/platform=iOS' CODE_SIGN_IDENTITY=""
  CODE_SIGNING_REQUIRED=NO CODE_SIGNING_ALLOWED=NO` (all three flags — verified requirement) for
  spike + parent(+embedded clip) targets.
- GATE: needs a GitHub repo + push → explicit user approval first; then push via the
  `git-push-proxy` skill with Claude co-author trailers stripped, and watch the run with
  `gh run watch` (through the proxy). CI green retro-verifies A2 + A4 and kills
  "Mac-build-UNVERIFIED".

### A6. Placeholder inventory (item 12 prep)
`docs/PLACEHOLDERS.md`: grep-generated file:line list of every `DEVELOPMENT_TEAM`,
`com.example.clipdrop*`, `example.com`/`appclips:example.com`, app-group id — across project.yml,
entitlements, Info.plist, aasa, build-on-mac.sh. When the user supplies Team ID + bundle-id root +
domain: one sed pass + `grep -r example.com ios/ aasa/ || echo CLEAN` read-back (still on-box).

### A7. Per-unit wrap
After each complete unit (A1, A2, A3, A4, A5+A6): fire
`~/.claude/tools/hk/hk-finalize.sh <edited files>` in background, add the CHANGELOG entry, rewrite
the journal CURRENT-STATE/NEXT-STEP block.

### HARD STOP — where on-box work ends
After A6 (plus CI green if the push was approved). The agent must NOT:
- build the Android receiver (item 20 — explicitly gated on §6 device-test green);
- touch items 13–19 or 21 (Mac/device/post-green);
- attempt signing/provisioning, or push to GitHub without the explicit approval;
- claim anything "works" — max claim: "loopback protocol test passes on the box; Swift compiles in
  CI; device path untested."

## Track B — user hand-offs (what + when)
1. **NOW (unblocks A5):** yes/no — create the GitHub repo and push ClipDrop (CI is the only way to
   compile-verify Swift without a Mac).
2. **WHENEVER READY (unblocks A6 substitution):** Apple Team ID, real bundle-id root, real domain.
3. **AFTER CI GREEN:** enroll Apple Developer Program; get Mac access (cloud Mac ok for building;
   physical Mac + iPhone + one Android phone required for the device test); create App IDs
   (parent + `.Clip`) with App Clip + Associated Domains + Hotspot Configuration; run
   `ios/build-on-mac.sh`; register the Local Experience URL prefix.
4. **DEVICE TEST = GO/NO-GO (MAKE_OR_BREAK §6 a–e):** card fires (not Safari) → URL params → 
   PhotosPicker returns bytes inside the clip (#1 unknown) → hotspot join (Android side forced to
   WPA2-PSK) → frames land intact at `tools/reference_receiver.py` running on a laptop joined to
   the same hotspot. Report each of a–e pass/fail.
5. **ON GREEN:** agent resumes on-box with item 20 (Android receiver, tested against the same
   Python pair), then authors Phase 4 hardening (TLS-PSK, chunked progress, accept/decline) with CI
   as the compile gate. **ON RED at (d)/(e):** fallback decision (QR web-upload / full-app) BEFORE
   any Android work — user decision point.

## Why this order
Contract (A1) first because A2 and A3 both implement it and framing has no room to add later; the
Python loopback (A3) is the only runnable verification on Linux, so it precedes the CI gate; CI
(A5) last of the authoring because it retro-verifies everything Swift; placeholders (A6) are
mechanical and wait on user values without blocking anything.
