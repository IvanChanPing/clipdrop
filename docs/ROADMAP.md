# ClipDrop — Canonical Project Roadmap

One document, executed top-to-bottom. Written 2026-08-03, grounded in files read this session:
`docs/PROTOCOL.md` (FROZEN v0), `docs/UX_SOURCE.md` (HARD UX rule), `docs/UI_REUSE_ROADMAP.md`
(asset inventory), `docs/IOS_IMPL_PLAN.md`, `docs/IOS_CHECKLIST.md`, `docs/MAKE_OR_BREAK.md`,
`docs/DEVICE_TEST.md`, `docs/PLACEHOLDERS.md`, `ios/project.yml`, `ios/AppClip/*.swift`,
`ios/configure.sh`, `.github/workflows/ios-build.yml`, `tools/reference_receiver.py`,
`tools/test_protocol.py`.

## Non-negotiable constraints (do not re-litigate inside any step)

1. **UX = O+ Connect.** Every visual value comes from `docs/UX_SOURCE.md` (extracted from the
   decompile at `/root/agent-work/projects/oneplus_share_fixed/res/`). Inventing UI is forbidden.
   If a needed value is missing, extract it from the decompile and add it to UX_SOURCE.md **first**.
2. **Protocol v0 is FROZEN** (`docs/PROTOCOL.md`). `tools/reference_receiver.py` +
   `tools/test_protocol.py` are the executable spec. The Android receiver matches them **exactly**
   — including: 64 KiB frame cap, 4 GiB size cap, 10000-file cap, 255-BYTE name sanitizer with
   de-dupe-inside-the-cap, per-file temp-then-atomic-rename, constant-time code compare, and
   **no listener lockout on bad codes** (bad code closes only that connection —
   `tools/test_protocol.py:161-169` proves the listener stays up; the "MAX_BAD_HELLOS lockout"
   note at `docs/IOS_IMPL_PLAN.md:300` is STALE and superseded by the frozen PROTOCOL.md).
3. **iPhone SENDS. No direction flip.** The App Clip is the sender; the full (parent) app ships
   because a clip cannot exist without one, and hosts the future receive phase.
4. **Compile ≠ works.** macOS CI proves compilation only. Anything user-visible is "device-UNVERIFIED"
   until `docs/DEVICE_TEST.md` runs on hardware. No step below may claim more than its Verification
   line proves.
5. **Animations:** tween + easing only; physics bounce specs forbidden (project rule).
6. **NFC tap flow = `docs/NFC_FLOW_ROADMAP.md` (canonical, doc-verified 2026-08-03).** Tap 1 launches
   the clip/full app from a single NDEF URI record (RTD `U`) carrying the `https://…/s?…` URL. The
   **second tap ("tap again to go") is detected on the ANDROID side** (Route 0): the Android HCE
   Type-4 NDEF emitter's `SELECT AID` callback flips the session to GO, and the frozen-v0 receiver
   simply **withholds the `HELLO` reply until GO** — no wire change. iOS-side Core NFC re-read
   (Route 2) is a fallback gated on an unverified `[user]` portal check; a **rewritable NTAG215/216
   tag** is the hardware fallback if HCE→iOS read fails. **Android decides role** (Send/Receive) and
   encodes it in a `mode` URL param; the iPhone never chooses a role. Clip must stay **under 15 MB**
   (physical-invocation cap; the 100 MB demo-link tier forbids URL params, which we require).
7. **iPhone RECEIVE = the App-Group handoff way (doc-verified).** A clip **cannot** save to Photos or
   Files (PhotoKit + File Provider dead in a clip). The one documented durable path: the clip
   receives + previews the bytes, writes them to the **shared App Group container**, and offers
   **"Install ClipDrop to keep these"** (StoreKit overlay); the **full app** reads the container and
   saves to Photos/Files. Nothing is lost — the clip does the transfer and stashes the data. Source:
   memory `reference_app_clip_card_editability_receive_2026_06_30` + `docs/NFC_FLOW_ROADMAP.md` §B.

**Gating legend:** `[on-box]` doable now on this Linux box · `[CI]` verifiable only by the macOS
GitHub Actions run (needs a push, which needs user approval + git-push-proxy) · `[Mac]` needs
Mac/Xcode · `[device]` needs real iPhone/Android hardware · `[user]` needs the user (Apple account,
Team ID, domain, or a decision).

---

## Conflicts resolved during merge

- **Bad-code lockout:** `docs/IOS_IMPL_PLAN.md:300-301` says `MAX_BAD_HELLOS=5` and listener shutdown after five bad-code HELLOs. That is superseded. Evidence read during this merge: `docs/PROTOCOL.md:69-72` says a bad-code HELLO closes only that connection and rejects global lockout as a denial-of-service vector; `tools/test_protocol.py:161-169` sends five bad codes and then requires a good-code transfer to succeed; `tools/reference_receiver.py:192-199` accepts connections in a loop and has no `MAX_BAD_HELLOS` state. Canonical roadmap rule: Android receiver must keep the listener up after bad codes.
- **Android package/applicationId:** `docs/MASTER_PROJECT_ROADMAP.md` planned `com.clipdrop` paths and launch commands; `docs/ROADMAP.md:252-253` and D3 planned `io.clipdrop.receive`. Evidence read during this merge: the current repo has only `android/README.md` and no existing Gradle namespace/applicationId, so this is a planning conflict, not an implemented fact. Canonical choice: `io.clipdrop.receive`, with D3 left as the user decision point.
- **Android NFC route:** `docs/MASTER_PROJECT_ROADMAP.md` planned writing a URL to a physical NFC tag; `docs/ROADMAP.md` requires a research-gated HCE Type 4 NDEF route before building dynamic tap invocation. Evidence read during this merge: the repo currently has no Android NFC implementation, so this is a planning conflict. Canonical choice: ROADMAP's research-first HCE-NDEF step, with QR-only fallback if documentation says it is not viable.
- **Protocol v1 timing:** `docs/MASTER_PROJECT_ROADMAP.md` listed post-v0 protocol hardening as a decision point; `docs/ROADMAP.md` explicitly parks Protocol v1 in Phase 11. Canonical choice: v0 remains frozen; v1 is future-only and requires explicit user decision to unfreeze.

## Phase 0 — Keep the existing contract and gates honest `[on-box]`

### 1. Establish `docs/ROADMAP.md` as the canonical plan

**Goal:** Keep one canonical roadmap that future work follows instead of scattered partial plans.

**Files:**

- Edit `docs/ROADMAP.md`.
- Edit `README.md`.
- Edit `docs/JOURNAL.md`.

**Contents:**

- `docs/ROADMAP.md`: this canonical merged roadmap.
- `README.md`: add one sentence near the status section: `Build plan: docs/ROADMAP.md`.
- `docs/JOURNAL.md`: update the current-state block to point to this roadmap as the next executable plan.

**Depends-on:** Current repo docs exist: `docs/PROTOCOL.md`, `docs/UX_SOURCE.md`, `docs/UI_REUSE_ROADMAP.md`, `docs/DEVICE_TEST.md`.

**Verification:**

```bash
test -f docs/ROADMAP.md
rg -n 'ROADMAP|ClipDrop — Canonical Project Roadmap' README.md docs/JOURNAL.md docs/ROADMAP.md
```

**Gating:** `[on-box]`

### 2. Preserve the frozen v0 protocol tests

**Goal:** Keep the Python receiver as the normative v0 behavior while Android and iOS implementations are added.

**Files:**

- Edit `tools/test_protocol.py`.
- Edit `tools/mimic_sender.py`.
- Edit `tools/reference_receiver.py`.

**Contents:**

- Keep all existing v0 cases: happy path with byte comparison, wrong code, zero-file session, out-of-order META, missing `index`/`count`, bad-code retry, multibyte 255-byte filename cap, duplicate suffix cap.
- Add a top-of-file comment to `tools/test_protocol.py` stating that every Android receiver change must preserve `PROTOCOL-PASS`.
- Do not change the v0 wire sequence in `docs/PROTOCOL.md`.

**Depends-on:** None.

**Verification:**

```bash
python3 tools/verify_fixes.py
python3 tools/test_protocol.py
```

Expected protocol output includes `VERIFY-PASS` and `PROTOCOL-PASS`. If the current sandbox blocks local sockets, rerun `python3 tools/test_protocol.py` in a shell profile that permits local TCP sockets before treating the protocol gate as passed.

**Gating:** `[on-box]`

### 3. Add a reusable protocol fixture layer for Android parity

**Goal:** Make Android tests use the same edge cases as the Python reference without changing the frozen wire contract.

**Files:**

- Create `tools/protocol_cases.py`.
- Edit `tools/test_protocol.py`.
- Create `tools/test_android_protocol_cli.py`.

**Contents:**

- `tools/protocol_cases.py`: shared case builders for the existing Python tests: valid file set, wrong-code HELLO, zero-file session, invalid META cases, long multibyte name, duplicate long name.
- `tools/test_protocol.py`: import `protocol_cases.py` and keep printing `PROTOCOL-PASS` on success.
- `tools/test_android_protocol_cli.py`: start an externally supplied receiver command, run the same case builders against its host/port, and require the same pass/fail outcomes. It should accept:
  - `--host`
  - `--port`
  - `--code`
  - `--receiver-cmd`
  - `--out`

**Depends-on:** Step 2.

**Verification:**

```bash
python3 tools/test_protocol.py
python3 tools/test_android_protocol_cli.py --help
```

**Gating:** `[on-box]`

## Phase 1 — iOS SharedUI foundation: O+ assets, tokens, and source groups `[on-box → CI]`

### 4. User decision: proprietary OnePlus asset policy

**STATUS: COMPLETE (2026-08-03).** D1/D2 decided by the user (see USER DECISIONS below); policy
`copy-verbatim-for-private-builds` recorded in `docs/ASSET_POLICY.md`.

**Goal:** Decide how far ClipDrop may go in copying OnePlus proprietary artwork and Lottie JSON.

**Files:**

- Edit `docs/ROADMAP.md`.
- Create `docs/ASSET_POLICY.md`.

**Contents:**

- `docs/ASSET_POLICY.md`: one decision record with one selected policy:
  - `copy-verbatim-for-private-builds`
  - `convert-for-internal-prototype-only`
  - `use-measured-layout-and-approved-substitutes`
- List every affected source asset from `docs/UI_REUSE_ROADMAP.md`: `icon_arrow_back`, `oshare_has_closed`, `device_not_found.json`, `anim_send_complete_for_ios.json`, `card_bg`, `tips_icon_ios`, `tips_icon_info`, `icon_mobile`, `icon_pad`, `icon_macbook`, `icon_imac`, and selected `oshare_icon_*` glyphs.
- `docs/ROADMAP.md`: mark this step complete once the user chooses.

**Depends-on:** User has reviewed legal/provenance risk in `docs/UI_REUSE_ROADMAP.md`.

**Verification:**

```bash
test -f docs/ASSET_POLICY.md
rg -n 'copy-verbatim-for-private-builds|convert-for-internal-prototype-only|use-measured-layout-and-approved-substitutes' docs/ASSET_POLICY.md
```

**Gating:** `[user]`

### 5. Add the shared iOS source groups to XcodeGen

**Goal:** Let the full iOS app, App Clip, and standalone spike compile the same O+ UI and shared send core.

**Files:**

- Edit `ios/project.yml`.
- Create `ios/SharedUI/README.md`.
- Create `ios/SharedCore/README.md`.

**Contents:**

- `ios/project.yml`:
  - `ClipDrop` target sources become `[Parent, SharedCore, SharedUI]`.
  - `ClipDropClip` target sources become `[AppClip, SharedCore, SharedUI]`.
  - `ClipDropSpike` target sources become `[AppClip, SharedCore, SharedUI]`.
  - Keep `Parent/ParentApp.swift` and `AppClip/ClipApp.swift` out of shared folders because each has an `@main`.
- `ios/SharedUI/README.md`: states this folder implements the OnePlus O+ visual system from `docs/UX_SOURCE.md`.
- `ios/SharedCore/README.md`: states this folder contains code shared by the parent app and App Clip.

**Depends-on:** Step 4.

**Verification:**

```bash
python3 - <<'PY'
import yaml
doc=yaml.safe_load(open('ios/project.yml'))
for t in ['ClipDrop','ClipDropClip','ClipDropSpike']:
    print(t, doc['targets'][t]['sources'])
PY
```

Then CI compile:

```bash
cd ios && xcodegen generate
xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDropClip -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""
xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDrop -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""
```

**Gating:** `[on-box]` for authoring, `[CI]` for compile.

### 6. Convert the required OnePlus assets into the iOS asset catalog

**Goal:** Reuse the real O+ assets rather than inventing ClipDrop artwork.

**Files:**

- Create `ios/SharedUI/Assets.xcassets/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/icon_arrow_back.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/icon_arrow_back.imageset/icon_arrow_back.pdf`.
- Create `ios/SharedUI/Assets.xcassets/oshare_has_closed.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/oshare_has_closed.imageset/oshare_has_closed.pdf`.
- Create `ios/SharedUI/Assets.xcassets/icon_mobile.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/icon_mobile.imageset/icon_mobile.pdf`.
- Create `ios/SharedUI/Assets.xcassets/icon_pad.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/icon_pad.imageset/icon_pad.pdf`.
- Create `ios/SharedUI/Assets.xcassets/icon_macbook.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/icon_macbook.imageset/icon_macbook.pdf`.
- Create `ios/SharedUI/Assets.xcassets/icon_imac.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/icon_imac.imageset/icon_imac.pdf`.
- Create `ios/SharedUI/Assets.xcassets/oshare_icon_default.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/oshare_icon_default.imageset/oshare_icon_default.pdf`.
- Create `ios/SharedUI/Assets.xcassets/oshare_icon_default_bg.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/oshare_icon_default_bg.imageset/oshare_icon_default_bg.pdf`.
- Create `ios/SharedUI/Assets.xcassets/card_bg.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/card_bg.imageset/card_bg.pdf`.
- Create `ios/SharedUI/Assets.xcassets/tips_icon_ios.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/tips_icon_ios.imageset/tips_icon_ios.pdf`.
- Create `ios/SharedUI/Assets.xcassets/tips_icon_info.imageset/Contents.json`.
- Create `ios/SharedUI/Assets.xcassets/tips_icon_info.imageset/tips_icon_info.pdf`.
- Create `ios/SharedUI/OnePlusAssetManifest.md`.
- Create `tools/convert_oplus_vector_assets.py`.

**Contents:**

- `tools/convert_oplus_vector_assets.py`: deterministic converter or wrapper instructions for converting Android vector XML from `/root/agent-work/projects/oneplus_share_fixed/res/drawable*` into iOS PDF/SVG assets. It must refuse to run if the source file is absent.
- Asset catalog files: converted assets from the exact OnePlus source paths recorded in `docs/UI_REUSE_ROADMAP.md`.
- `ios/SharedUI/OnePlusAssetManifest.md`: table with columns `iOS asset`, `source path`, `source sha256`, `conversion command`, `approved by docs/ASSET_POLICY.md`.

**Depends-on:** Steps 4 and 5.

**Verification:**

```bash
python3 tools/convert_oplus_vector_assets.py --check
find ios/SharedUI/Assets.xcassets -type f | sort
rg -n 'oneplus_share_fixed/res/drawable|oneplus_share_fixed/res/raw|sha256' ios/SharedUI/OnePlusAssetManifest.md
```

CI compile verifies asset catalog syntax after `ios/project.yml` includes `SharedUI`.

**Gating:** `[on-box]` for conversion/check, `[CI]` for compile.

### 7. User decision: Lottie renderer or static converted frames

**Goal:** Decide whether the App Clip ships `lottie-ios` for O+ animation JSON, or uses approved static frames.

**Files:**

- Edit `docs/ASSET_POLICY.md`.
- If approved, edit `ios/project.yml`.
- If approved, create `ios/SharedUI/LottieView.swift`.
- If approved, create `ios/SharedUI/Animations/device_not_found.json`.
- If approved, create `ios/SharedUI/Animations/anim_send_complete_for_ios.json`.
- If rejected, create `ios/SharedUI/Assets.xcassets/device_not_found_static.imageset/Contents.json`.
- If rejected, create `ios/SharedUI/Assets.xcassets/device_not_found_static.imageset/device_not_found_static.pdf`.
- If rejected, create `ios/SharedUI/Assets.xcassets/send_complete_static.imageset/Contents.json`.
- If rejected, create `ios/SharedUI/Assets.xcassets/send_complete_static.imageset/send_complete_static.pdf`.

**Contents:**

- Approved path:
  - `ios/project.yml`: add Swift Package Manager package for `lottie-ios` and add the dependency only to targets that need it.
  - `ios/SharedUI/LottieView.swift`: small SwiftUI wrapper for rendering bundled JSON by name, with explicit non-physics tween/fade behavior only if needed.
  - JSON files copied from:
    - `/root/agent-work/projects/oneplus_share_fixed/res/raw/device_not_found.json`
    - `/root/agent-work/projects/oneplus_share_fixed/res/raw/anim_send_complete_for_ios.json`
- Rejected path:
  - Static PDF assets generated from approved still frames.
  - `docs/ASSET_POLICY.md` must explicitly say static frames were a user decision.

**Depends-on:** Step 4.

**Verification:**

```bash
rg -n 'lottie-ios|device_not_found|anim_send_complete_for_ios|static frames' ios/project.yml ios/SharedUI docs/ASSET_POLICY.md
```

Mac size check later in Step 19 is mandatory before shipping the App Clip.

**Gating:** `[user]`, `[on-box]`, `[CI]`, `[Mac]`

### 8. Add shared O+ design tokens

**Goal:** Centralize the O+ dimensions, text styles, and colors extracted in `docs/UX_SOURCE.md`.

**Files:**

- Create `ios/SharedUI/OShareTokens.swift`.
- Create `ios/SharedUI/OShareStrings.swift`.

**Contents:**

- `OShareTokens.swift`:
  - Colors: `share_app_text_color`, `help_usage_color`, `share_title_color`, `tips_click_color`, `background_progress_color`, title-bar light/dark backgrounds.
  - Dimensions: `head_padding`, `title_right_margin`, `share_content_height`, `scan_width`, `scan_height`, `tips_container_margin`, `progress_circle_width`, `device_icon_width`, `device_icon_padding`, `device_icon_anim_width`, `device_subscript_radius`, `device_name_max_width`, `status_size`, `tip_card_padding`.
  - Typography helpers matching O+ styles: title 18 pt medium, subtitle 14 pt, content title 16 pt medium, tips 12 pt, status 10 pt.
- `OShareStrings.swift`:
  - Exact UI copy from `docs/UX_SOURCE.md` section 4, including `Pending`, `Connecting…`, `%1$s received`, `Canceling…`, `Canceled`, `Disconnected`, `My device`, `Other devices`, `Searching for nearby devices…`, `Device not found?`, `Quick guide`, `Current device: %1$s (%2$s)`, `Start sending`, and `iPhone not found?`.

**Depends-on:** Steps 5 to 7.

**Verification:**

```bash
rg -n 'shareContentHeight|progressCircleWidth|deviceSubscriptRadius|Connecting|Pending|Quick guide' ios/SharedUI/OShareTokens.swift ios/SharedUI/OShareStrings.swift
```

CI compile:

```bash
cd ios && xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDropClip -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""
```

**Gating:** `[on-box]`, `[CI]`

### 9. Build the shared O+ device tile

**Goal:** Implement the avatar/progress tile from `res/layout/device_adapter.xml` for iOS.

**Files:**

- Create `ios/SharedUI/OShareDeviceTile.swift`.
- Create `ios/SharedUI/OShareTransferState.swift`.
- Create `ios/SharedUI/OShareProgressRing.swift`.

**Contents:**

- `OShareTransferState.swift`: enum cases `searching`, `pending`, `connecting`, `transferring(progress: Double)`, `canceling`, `canceled`, `disconnected`, `complete`.
- `OShareProgressRing.swift`: SwiftUI `Circle`-based progress ring, 62 pt square, track color `#2c000000`, progress color from the O+ token theme.
- `OShareDeviceTile.swift`:
  - Avatar plate: background and foreground assets from `oshare_icon_default_bg` and `oshare_icon_default`.
  - Progress ring around the avatar.
  - Completion overlay using `anim_send_complete_for_ios` or static approved fallback.
  - Subscript glyph at angle 135 degrees and radius 28 pt using `icon_mobile` by default.
  - Device name and status labels capped to 70 pt width, single line, 10 pt status style.
  - No invented copy. Status text comes from `OShareStrings`.

**Depends-on:** Steps 6 to 8.

**Verification:**

```bash
rg -n 'OShareDeviceTile|OShareProgressRing|deviceSubscriptRadius|anim_send_complete_for_ios|oshare_icon_default' ios/SharedUI
```

CI compile, then visual check on Mac/simulator:

```bash
cd ios && xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDropClip -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""
```

Visual verification is not complete until a screenshot is compared against `docs/UX_SOURCE.md` section 2.

**Gating:** `[on-box]`, `[CI]`, `[Mac]`

### 10. Build the shared O+ share panel

**Goal:** Implement `res/layout/share.xml` as the iOS send/receive shell.

**Files:**

- Create `ios/SharedUI/OSharePanelView.swift`.
- Create `ios/SharedUI/OSharePanelModel.swift`.
- Create `ios/SharedUI/OShareTipsView.swift`.
- Create `ios/SharedUI/OShareClosedStateView.swift`.
- Create `ios/SharedUI/OShareSearchingStateView.swift`.

**Contents:**

- `OSharePanelModel.swift`: value model for local device name/model, discovered devices, panel state, selected receiver, progress, and primary action availability.
- `OSharePanelView.swift`:
  - Title bar from O+: transparent root, title-bar background, back arrow, app-name label, local-device subtitle.
  - Fixed 222 pt content area with mutually exclusive states: device list, sharing off, searching.
  - Device list sections: `My device` and `Other devices`.
  - Bottom tips container with `Device not found?` and `Quick guide`.
- `OShareSearchingStateView.swift`: 161 x 115 animation/static asset plus `Searching for nearby devices…`.
- `OShareClosedStateView.swift`: `oshare_has_closed` art plus O+ "Turn on sharing" button style.
- `OShareTipsView.swift`: base tips row and single Apple tip card using `card_bg`, `tips_icon_ios`, and `tips_icon_info`.

**Depends-on:** Steps 6 to 9.

**Verification:**

```bash
rg -n 'OSharePanelView|shareContentHeight|Searching for nearby devices|Device not found|Quick guide|My device|Other devices' ios/SharedUI
```

CI compile and Mac/simulator screenshot inspection are required. Compile is not visual proof.

**Gating:** `[on-box]`, `[CI]`, `[Mac]`

## Phase 2 — Shared iOS send core and App Clip sender `[on-box → CI → device]`

### 11. Move reusable sender behavior into `SharedCore`

**Goal:** Let both the App Clip and full app use the same invocation, hotspot, sender, staging, and diagnostics behavior.

**Files:**

- Move `ios/AppClip/Invocation.swift` to `ios/SharedCore/Invocation.swift`.
- Move `ios/AppClip/FileSender.swift` to `ios/SharedCore/FileSender.swift`.
- Move `ios/AppClip/HotspotJoiner.swift` to `ios/SharedCore/HotspotJoiner.swift`.
- Move `ios/AppClip/DiagLog.swift` to `ios/SharedCore/DiagLog.swift`.
- Create `ios/SharedCore/PhotoStager.swift`.
- Create `ios/SharedCore/SendCoordinator.swift`.
- Edit `ios/AppClip/ClipSendView.swift`.
- Edit `ios/project.yml`.

**Contents:**

- `Invocation.swift`: unchanged URL fields: `ssid`, `pass`, `host`, `port`, `code`, `name`. Keep `port != 0`.
- `FileSender.swift`: unchanged v0 behavior: Wi-Fi route pin, `HI:<code>`, HELLO reply, per-file META JSON, raw `size` bytes, DONE frame, DONE reply.
- `HotspotJoiner.swift`: unchanged `NEHotspotConfiguration` join/remove wrapper.
- `DiagLog.swift`: unchanged bounded buffer and auto-upload endpoint.
- `PhotoStager.swift`: stages `PhotosPickerItem` to temp files before Wi-Fi join, preserving ext, MIME, size, temp URL.
- `SendCoordinator.swift`: single main-actor coordinator for `prepare -> join hotspot -> connect -> send META/raw -> wait DONE OK -> cleanup`; exposes state needed by O+ UI.
- `ClipSendView.swift`: becomes a thin App Clip view that passes `Invocation` and selected photos into `SendCoordinator`.

**Depends-on:** Step 5.

**Verification:**

```bash
test ! -f ios/AppClip/FileSender.swift
test -f ios/SharedCore/FileSender.swift
rg -n 'HI:|sendMeta|awaitReply|NEHotspotConfiguration|clipdrop-appclip|PhotoStager|SendCoordinator' ios/SharedCore ios/AppClip
```

CI compile:

```bash
cd ios && xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDropClip -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""
```

**Gating:** `[on-box]`, `[CI]`

### 12. Replace the App Clip invented presentation with the O+ panel

**Goal:** Preserve App Clip send behavior while replacing the visible UI with the O+ derived UI.

**Files:**

- Edit `ios/AppClip/ClipSendView.swift`.
- Create `ios/AppClip/AppClipSendScreen.swift`.
- Edit `ios/SharedCore/SendCoordinator.swift`.
- Edit `ios/SharedUI/OSharePanelModel.swift`.

**Contents:**

- `ClipSendView.swift`: remove the invented visible `VStack` presentation with `Choose photos`, `Send`, `Cancel`, `Try again`, freeform progress, and `SKOverlay` placement. Keep behavior by delegating to `AppClipSendScreen`.
- `AppClipSendScreen.swift`:
  - Owns `PhotosPicker` selection.
  - Shows `OSharePanelView`.
  - Maps send coordinator states:
    - no picks -> searching or pending panel state.
    - staging -> O+ pending state.
    - hotspot join / TCP connect -> `Connecting…`.
    - byte progress -> O+ `%1$s received` status text and progress ring.
    - cancel requested -> `Canceling…` then `Canceled`.
    - network failure -> `Disconnected`.
    - DONE `OK` -> completion animation and full-app overlay only after receiver ACK.
  - Keeps idle-timer hold during send.
  - Keeps cancel and retry behavior as actions, but presents them through O+ panel/tile affordances, not invented buttons.
- `SendCoordinator.swift`: expose progress and cancel/retry actions to the panel model.
- `OSharePanelModel.swift`: add action closures for tap receiver, cancel, retry, choose photos.

**Depends-on:** Steps 9 to 11.

**Verification:**

```bash
rg -n 'OSharePanelView|SendCoordinator|appStoreOverlay|Canceling|Disconnected|Connecting' ios/AppClip ios/SharedCore ios/SharedUI
! rg -n 'Try again|Choose photos|Photos only|Send photos to' ios/AppClip/ClipSendView.swift
```

CI compile verifies syntax. Mac/simulator screenshot verifies only presentation shape. Real App Clip send remains `[device]`.

**Gating:** `[on-box]`, `[CI]`, `[Mac]`, `[device]`

### 13. Keep App Clip invocation diagnostics and failure screens

**Goal:** Preserve launch observability while updating visual presentation.

**Files:**

- Edit `ios/AppClip/ClipApp.swift`.
- Create `ios/AppClip/AppClipLaunchDiagnosticsView.swift`.

**Contents:**

- `ClipApp.swift`: keep `LaunchState` routing via `onContinueUserActivity` and `onOpenURL`; keep no-activity timeout and password redaction.
- `AppClipLaunchDiagnosticsView.swift`: replace the current invented diagnostic view with O+ token typography and colors. It may use a simple native warning symbol because no equivalent O+ error asset has been extracted yet; if a matching O+ asset is later identified, add it to the asset manifest first.

**Depends-on:** Steps 8 and 10.

**Verification:**

```bash
rg -n 'LaunchState|onContinueUserActivity|onOpenURL|parseFailureDetail|pass' ios/AppClip/ClipApp.swift ios/AppClip/AppClipLaunchDiagnosticsView.swift
```

CI compile. Malformed URL behavior needs a Mac/iPhone Local Experience test.

**Gating:** `[on-box]`, `[CI]`, `[device]`

## Phase 3 — Full iOS parent app `[on-box → CI → Mac]`

### 14. Build the full app shell from the same O+ UI family

**Goal:** Make the parent app a real deliverable instead of a placeholder.

**Files:**

- Edit `ios/Parent/ParentApp.swift`.
- Create `ios/Parent/ParentRootView.swift`.
- Create `ios/Parent/ParentHomeView.swift`.
- Create `ios/Parent/InstalledAppSendView.swift`.
- Create `ios/Parent/ReceivePlaceholderView.swift`.
- Edit `ios/Parent/Info.plist`.

**Contents:**

- `ParentApp.swift`: `@main` app routes to `ParentRootView`.
- `ParentRootView.swift`: tab or segmented root with Send and Receive views. Use restrained O+ panel styling, not a marketing landing page.
- `ParentHomeView.swift`: O+ share panel shell showing local device and quick guide.
- `InstalledAppSendView.swift`: full-app sender using `OSharePanelView` and `SendCoordinator`.
- `ReceivePlaceholderView.swift`: receive path status screen. Full-app receive saves to Photos/Files directly; the clip's receive path is receive-and-preview + App-Group handoff ("Install ClipDrop to keep these") per constraint 7. Parked until the receive phase. Use O+ copy where available; no invented promotional copy.
- `Info.plist`: add `NSCameraUsageDescription` only when QR scanning is implemented in Step 15. Keep version fields aligned with App Clip.

**Depends-on:** Steps 10 to 12.

**Verification:**

```bash
rg -n 'ParentRootView|InstalledAppSendView|ReceivePlaceholderView|OSharePanelView|NSCameraUsageDescription' ios/Parent
```

CI compile parent scheme:

```bash
cd ios && xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDrop -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" DEVELOPMENT_TEAM=""
```

**Gating:** `[on-box]`, `[CI]`, `[Mac]`

### 15. Add full-app QR/manual invocation entry

**Goal:** Let the installed full app send to Android even when the App Clip card path is unavailable.

**Files:**

- Create `ios/Parent/QRScannerView.swift`.
- Create `ios/Parent/ManualInvocationView.swift`.
- Create `ios/Parent/InvocationEntryView.swift`.
- Edit `ios/Parent/InstalledAppSendView.swift`.
- Edit `ios/Parent/Info.plist`.

**Contents:**

- `QRScannerView.swift`: AVFoundation QR scanner that reads the same URL format parsed by `Invocation.swift`. It must not introduce a second parameter format.
- `ManualInvocationView.swift`: developer/manual entry for `ssid`, `pass`, `host`, `port`, `code`, and display `name`.
- `InvocationEntryView.swift`: chooser between QR scanner and manual entry.
- `InstalledAppSendView.swift`: accepts an `Invocation` from QR/manual entry and uses the same `SendCoordinator` as the App Clip.
- `Info.plist`: `NSCameraUsageDescription` text: `Scan the ClipDrop code shown on the receiving device.`

**Depends-on:** Step 14.

**Verification:**

```bash
rg -n 'AVCaptureSession|metadataObjectTypes|qr|ManualInvocationView|Invocation\\(url:' ios/Parent ios/SharedCore
```

Compile in CI. QR camera path requires Mac/iPhone or physical iPhone.

**Gating:** `[on-box]`, `[CI]`, `[device]`

### 16. Keep iOS placeholder configuration explicit

**Goal:** Make user-supplied Apple values replaceable in one pass without mismatched entitlements.

**Files:**

- Edit `ios/configure.sh`.
- Edit `docs/PLACEHOLDERS.md`.
- Edit `aasa/apple-app-site-association`.
- Edit `ios/project.yml`.
- Edit `ios/AppClip/AppClip.entitlements`.
- Edit `ios/Parent/Parent.entitlements`.

**Contents:**

- `configure.sh`: continue replacing `TEAMID`, `com.example.clipdrop`, `example.com`, and `group.com.example.clipdrop` across all files. Add any new parent-app files from Steps 14 and 15 if placeholders are introduced there.
- `PLACEHOLDERS.md`: regenerate from:

```bash
rg -n 'TEAMID|com\\.example\\.clipdrop|example\\.com|group\\.com\\.example\\.clipdrop' ios aasa
```

- `apple-app-site-association`: keep parent `applinks` and clip `appclips` entries aligned with configured bundle IDs.

**Depends-on:** Steps 14 and 15.

**Verification:**

Before user values:

```bash
rg -n 'TEAMID|com\\.example\\.clipdrop|example\\.com|group\\.com\\.example\\.clipdrop' ios aasa docs/PLACEHOLDERS.md
```

After user values:

```bash
ios/configure.sh <TEAM_ID> <BUNDLE_ROOT> <DOMAIN>
! rg -n 'TEAMID|com\\.example\\.clipdrop|example\\.com|group\\.com\\.example\\.clipdrop' ios aasa
```

**Gating:** `[on-box]`, `[user]`, `[Mac]`

## Phase 4 — Configuration, provisioning, signing, App Clip card, and size `[user] [Mac] [device]`

### 17. User provisioning setup

**Goal:** Create the Apple IDs/capabilities that local device tests need.

**Files:**

- Edit `docs/DEVICE_TEST.md`.
- Edit `docs/PLACEHOLDERS.md`.

**Contents:**

- `docs/DEVICE_TEST.md`: keep ordered setup:
  - Apple Developer Program membership.
  - Parent App ID: `<BUNDLE_ROOT>` with Associated Domains and App Groups.
  - App Clip App ID: `<BUNDLE_ROOT>.Clip` with App Clips, Associated Domains, Hotspot Configuration, and App Groups.
  - App Group: `group.<BUNDLE_ROOT>`.
  - Domain for production associated domains. Local Experience can still test without public AASA.
- `docs/PLACEHOLDERS.md`: note the actual values once supplied, or leave placeholders if user has not supplied them.

**Depends-on:** Step 16.

**Verification:**

Manual checks in Apple Developer portal and Xcode Signing & Capabilities. No on-box command can verify portal state.

**Gating:** `[user]`, `[Mac]`

### 18. Build signed iOS apps on Mac

**Goal:** Build and install the parent app, App Clip, and standalone spike on a real iPhone.

**Files:**

- Edit `ios/build-on-mac.sh`.
- Create `ios/ExportOptions.plist`.
- Create `docs/MAC_BUILD.md`.

**Contents:**

- `build-on-mac.sh`: run `xcodegen generate`, list schemes, build `ClipDrop`, `ClipDropClip`, and `ClipDropSpike` with automatic signing when user values are configured.
- `ExportOptions.plist`: export settings for ad hoc/development export and app thinning report.
- `docs/MAC_BUILD.md`: exact Xcode and CLI steps for:
  - generate project
  - build unsigned for sanity
  - build signed with `-allowProvisioningUpdates`
  - install to connected iPhone
  - register Local Experience

**Depends-on:** Step 17.

**Verification:**

```bash
cd ios
./build-on-mac.sh
xcodebuild build -project ClipDrop.xcodeproj -scheme ClipDrop -destination 'generic/platform=iOS' -allowProvisioningUpdates
```

Then Xcode install to real iPhone. Do not claim runtime behavior from this compile/install alone.

**Gating:** `[Mac]`, `[device]`

### 19. Measure App Clip size

**Goal:** Confirm the App Clip stays within the 15 MB uncompressed budget after O+ assets and any animation renderer.

**Files:**

- Create `docs/APP_CLIP_SIZE.md`.
- Edit `.github/workflows/ios-build.yml`.

**Contents:**

- `docs/APP_CLIP_SIZE.md`: record date, commit, Xcode version, asset policy, renderer decision, and App Thinning Size Report line for `ClipDropClip`.
- `.github/workflows/ios-build.yml`: optionally add a non-blocking product-size print after unsigned build. The authoritative size remains the Mac/Xcode export report.

**Depends-on:** Steps 6, 7, and 18.

**Verification:**

On Mac:

```bash
cd ios
xcodebuild archive -project ClipDrop.xcodeproj -scheme ClipDrop -archivePath build/ClipDrop.xcarchive -allowProvisioningUpdates
xcodebuild -exportArchive -archivePath build/ClipDrop.xcarchive -exportPath build/export -exportOptionsPlist ExportOptions.plist
find build/export -name 'App Thinning Size Report.txt' -print -exec sed -n '1,220p' {} \\;
```

The report must show the thinned App Clip under 15 MB for QR/NFC invocation.

**Gating:** `[Mac]`

## Phase 5 — Android receiver: scaffold and protocol core `[on-box]`

### 20. Create the Android Gradle project

**Goal:** Replace the Android README stub with a buildable Android receiver project.

**Files:**

- Edit `android/README.md`.
- Create `android/settings.gradle.kts`.
- Create `android/build.gradle.kts`.
- Create `android/gradle.properties`.
- Create `android/app/build.gradle.kts`.
- Create `android/app/src/main/AndroidManifest.xml`.
- Create `android/app/src/main/java/io/clipdrop/receive/MainActivity.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/ClipDropApplication.kt`.
- Create `android/app/src/main/res/values/strings.xml`.
- Create `android/app/src/main/res/values/colors.xml`.
- Create `android/app/src/main/res/values/dimens.xml`.
- Create `android/app/src/main/res/mipmap-hdpi/ic_launcher.png`.
- Create `android/app/src/main/res/mipmap-mdpi/ic_launcher.png`.
- Create `android/app/src/main/res/mipmap-xhdpi/ic_launcher.png`.
- Create `android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png`.
- Create `android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png`.

**Contents:**

- Gradle files: Android application module, Kotlin, Java 21 compatibility, min SDK chosen explicitly, compile SDK from installed `/opt/android-sdk`.
- `AndroidManifest.xml`: declare `MainActivity`, receiver foreground service placeholder, permissions needed later:
  - `android.permission.INTERNET`
  - `android.permission.ACCESS_WIFI_STATE`
  - `android.permission.CHANGE_WIFI_STATE`
  - `android.permission.FOREGROUND_SERVICE`
  - `android.permission.POST_NOTIFICATIONS`
  - `android.permission.NEARBY_WIFI_DEVICES` for Android 13+
- `MainActivity.kt`: launches a minimal receiver shell; no networking until later steps.
- `strings.xml`, `colors.xml`, `dimens.xml`: copy O+ strings/tokens already extracted into `docs/UX_SOURCE.md`, adjusted only for resource naming.

**Depends-on:** None, but do not build Android product features before iOS send device test is green unless the user explicitly overrules that gate.

**Verification:**

```bash
cd android && ./gradlew :app:assembleDebug
```

Compile only. This does not prove hotspot or receiving behavior.

**Gating:** `[on-box]`

### 21. Port the v0 receiver into pure Kotlin with no Android dependencies

**Goal:** Implement the protocol in a JVM-testable class before adding services or MediaStore.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/protocol/ProtocolConstants.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/protocol/FrameIo.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/protocol/MetaFrame.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/protocol/NameSanitizer.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/protocol/StorageSink.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/protocol/ClipDropReceiver.kt`.
- Create `android/app/src/test/java/io/clipdrop/receive/protocol/NameSanitizerTest.kt`.
- Create `android/app/src/test/java/io/clipdrop/receive/protocol/ClipDropReceiverTest.kt`.
- Edit `tools/test_android_protocol_cli.py`.

**Contents:**

- `ProtocolConstants.kt`: `MAX_CTRL = 64 * 1024`, `MAX_FILE = 4 GiB`, `MAX_FILES = 10000`, `MAX_NAME = 255`, `MAX_MIME = 255`.
- `FrameIo.kt`: exact `[4-byte big-endian length][payload]` control frame reader/writer, with cap enforcement.
- `MetaFrame.kt`: JSON model requiring `v=0`, `name` string, `mime` optional string <=255, `size` integer non-negative <=4 GiB, required integer `index` and `count`, stable count, monotonic index.
- `NameSanitizer.kt`: strip control chars and backslash, basename, UTF-8 byte cap without splitting multibyte code points, fallback for empty/`.`/`..`, de-dupe suffix within 255 bytes.
- `StorageSink.kt`: interface that writes a temp file and atomically commits after exact byte count.
- `ClipDropReceiver.kt`: accepts an already-connected `Socket`, compares `HI:<code>` without early global lockout, sends `OK` or `ERR:<reason>`, streams file bytes to `StorageSink`, sends final `OK` only after all expected files are saved.
- Unit tests: cover every case from `tools/test_protocol.py` that can run in-process.
- `tools/test_android_protocol_cli.py`: can run against a JVM CLI or device-forwarded receiver.

**Depends-on:** Step 20 and `docs/PROTOCOL.md`.

**Verification:**

```bash
cd android && ./gradlew :app:testDebugUnitTest
python3 tools/test_protocol.py
```

For parity against a running Android/JVM receiver:

```bash
python3 tools/test_android_protocol_cli.py --host 127.0.0.1 --port 9999 --code 428913 --receiver-cmd '<android receiver cli command>'
```

**Gating:** `[on-box]`

### 22. Add Android storage sinks

**Goal:** Save received files like a real Android receiver, while keeping on-box tests possible.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/storage/AppPrivateStorageSink.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/storage/MediaStoreStorageSink.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/storage/ReceivedFile.kt`.
- Create `android/app/src/androidTest/java/io/clipdrop/receive/storage/MediaStoreStorageSinkTest.kt`.

**Contents:**

- `AppPrivateStorageSink.kt`: debug/test sink under app-private files directory, using temp-file then atomic rename. Used for redroid and JVM-style receiver tests.
- `MediaStoreStorageSink.kt`: production sink using `MediaStore`:
  - `RELATIVE_PATH = Pictures/ClipDrop`
  - `DISPLAY_NAME = sanitized final name`
  - `MIME_TYPE = META mime`
  - `IS_PENDING = 1` while writing
  - clear `IS_PENDING` only after exact byte count succeeds
  - delete pending item on failure
- `ReceivedFile.kt`: saved path/URI/name/mime/size metadata.
- Android instrumented test: write a small file through `MediaStoreStorageSink` and assert a URI exists. This test needs emulator/device storage support.

**Depends-on:** Step 21.

**Verification:**

```bash
cd android && ./gradlew :app:testDebugUnitTest
```

Device/emulator storage check:

```bash
cd android && ./gradlew :app:connectedDebugAndroidTest
```

**Gating:** `[on-box]` for unit tests, `[device]` or redroid for instrumented storage.

### 23. Add the receiver foreground service

**Goal:** Run the receiver while the Android device hosts transfer state.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/receiver/ReceiverService.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/receiver/ReceiverSession.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/receiver/ReceiverState.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/receiver/ReceiverRepository.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/receiver/ReceiverNotifications.kt`.
- Edit `android/app/src/main/AndroidManifest.xml`.

**Contents:**

- `ReceiverService.kt`: foreground service that opens a `ServerSocket`, accepts one sender at a time, passes each socket to `ClipDropReceiver`, and publishes state.
- `ReceiverSession.kt`: generated `code`, `port`, receiver display `name`, current mode, saved files.
- `ReceiverState.kt`: sealed state for idle, starting, waiting, connected, receiving progress, done, failed, canceled.
- `ReceiverRepository.kt`: app-level state holder consumed by UI.
- `ReceiverNotifications.kt`: notification channel and foreground notification text.
- Manifest: service declaration with foreground-service type where required by target SDK.

**Depends-on:** Steps 21 and 22.

**Verification:**

```bash
cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest
```

Protocol-level app-private receiver test through emulator/redroid:

```bash
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n io.clipdrop.receive/.MainActivity --es clipdrop_mode manual --ei clipdrop_port 9999 --es clipdrop_code 428913
adb forward tcp:9999 tcp:9999
python3 tools/mimic_sender.py --host 127.0.0.1 --port 9999 --code 428913 --files README.md
```

This verifies receiver protocol path only. It does not verify Wi-Fi hotspot mode.

**Gating:** `[on-box]`, `[device]` for real service lifecycle confidence.

## Phase 6 — Android system integration, QR/NFC, and O+ UI `[on-box code; device verify]`

### 24. Add Android LocalOnlyHotspot controller and manual network fallback

**Goal:** Support production hotspot mode on real Android and manual mode on this box/redroid.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/network/NetworkMode.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/network/LocalOnlyHotspotController.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/network/ManualNetworkController.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/network/IpAddressResolver.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/network/WifiPermissionGate.kt`.
- Edit `android/app/src/main/AndroidManifest.xml`.

**Contents:**

- `NetworkMode.kt`: `Hotspot` and `Manual` modes.
- `LocalOnlyHotspotController.kt`: wraps `WifiManager.startLocalOnlyHotspot`; captures SSID, passphrase, security type, and gateway/host IP. On Android 13+, request/use WPA2 or transition security where APIs permit. It must log actual security type.
- `ManualNetworkController.kt`: no radio APIs. Uses user-entered or detected host IP and existing network, suitable for redroid/ADB-forward tests.
- `IpAddressResolver.kt`: finds local address for the active listener mode; never guesses silently.
- `WifiPermissionGate.kt`: checks permissions and reports missing/denied state to UI.
- Manifest: add or refine `NEARBY_WIFI_DEVICES`, location permission if target SDK/OEM path still requires it, and foreground service permissions.

**Depends-on:** Step 23.

**Verification:**

```bash
cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest
```

Manual mode protocol test uses ADB forward command from Step 23. `LocalOnlyHotspotController` cannot be exercised on this headless box/redroid due missing real Wi-Fi radio.

**Gating:** `[on-box]`, `[device]`

### 25. Generate the App Clip invocation URL and QR

**Goal:** Android receiver shows the exact URL that `ios/SharedCore/Invocation.swift` parses.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/invocation/InvocationPayload.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/invocation/InvocationUrlBuilder.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/invocation/QrCodeRenderer.kt`.
- Create `android/app/src/test/java/io/clipdrop/receive/invocation/InvocationUrlBuilderTest.kt`.
- Edit `ios/SharedCore/Invocation.swift` only if the parser needs comments, not new fields.

**Contents:**

- `InvocationPayload.kt`: `ssid`, `pass`, `host`, `port`, `code`, `name`.
- `InvocationUrlBuilder.kt`: builds `https://<domain>/s?ssid=<SSID>&pass=<PASS>&host=<HOST>&port=<PORT>&code=<CODE>&name=<NAME>` using URL encoding.
- `QrCodeRenderer.kt`: renders QR bitmap for the URL. Use a small QR library only if approved and size is acceptable; otherwise use a compact in-repo QR implementation with tests.
- Unit test: generated URL round-trips through equivalent parser expectations, including spaces/special chars in SSID/pass/name.

**Depends-on:** Steps 16 and 24.

**Verification:**

```bash
cd android && ./gradlew :app:testDebugUnitTest
```

Device check:

```bash
adb shell am start -n io.clipdrop.receive/.MainActivity --es clipdrop_mode manual --ei clipdrop_port 9999 --es clipdrop_code 428913
```

Then visually confirm a QR is shown. Visual confirmation requires a screenshot or device/browser observation.

**Gating:** `[on-box]`, `[device]`

### 26. Android NFC tap: HCE emitter (canonical) + physical tag writer (fallback)

**Goal:** Deliver the tap-1 launch + tap-2 GO flow per constraint 6 / `docs/NFC_FLOW_ROADMAP.md` §C.
The **HCE Type-4 NDEF emitter** (`NdefHostApduService`) is the canonical path (its `SELECT AID`
callback also drives Route-0 second-tap detection); the **physical-tag writer** below is the
first-class hardware fallback for when HCE→iOS read fails. Both emit the identical single-URI-record
URL, so no iOS change is needed to switch between them. Detailed ordered build steps (HCE emitter,
Route-0 wiring, `mode` grammar, second-tap state machine) live in `docs/NFC_FLOW_ROADMAP.md` §C
Steps 1–9 and are canonical for this step.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/nfc/NfcTagWriter.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/nfc/NdefUrlRecord.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/nfc/NfcWriteActivity.kt`.
- Edit `android/app/src/main/AndroidManifest.xml`.
- Create `android/app/src/test/java/io/clipdrop/receive/nfc/NdefUrlRecordTest.kt`.

**Contents:**

- `NdefUrlRecord.kt`: creates a single NDEF URI record for the invocation URL.
- `NfcTagWriter.kt`: writes the record to a user-presented NTAG215/216 tag.
- `NfcWriteActivity.kt`: UI that prompts for tag tap and reports success/error.
- Manifest: NFC permission, feature declaration, and activity intent setup.
- Unit test: parse bytes to confirm one URI record and exact URL payload.

**Depends-on:** Step 25.

**Verification:**

```bash
cd android && ./gradlew :app:testDebugUnitTest
```

Real tag write verification requires Android hardware with NFC and a writable tag.

**Gating:** `[on-box]`, `[device]`

### 27. Build the Android O+ receiver UI

**Goal:** Give the Android receiver the same O+ visual language, reusing Android resources directly where approved.

**Files:**

- Create `android/app/src/main/res/layout/activity_main.xml`.
- Create `android/app/src/main/res/layout/clipdrop_share_panel.xml`.
- Create `android/app/src/main/res/layout/clipdrop_device_tile.xml`.
- Create `android/app/src/main/res/layout/clipdrop_qr_panel.xml`.
- Create `android/app/src/main/res/layout/clipdrop_manual_mode_panel.xml`.
- Create `android/app/src/main/res/drawable/icon_arrow_back.xml`.
- Create `android/app/src/main/res/drawable/oshare_has_closed.xml`.
- Create `android/app/src/main/res/drawable/icon_mobile.xml`.
- Create `android/app/src/main/res/drawable/icon_pad.xml`.
- Create `android/app/src/main/res/drawable/icon_macbook.xml`.
- Create `android/app/src/main/res/drawable/icon_imac.xml`.
- Create `android/app/src/main/res/drawable/oshare_icon_default.xml`.
- Create `android/app/src/main/res/drawable/oshare_icon_default_bg.xml`.
- Create `android/app/src/main/res/drawable/card_bg.xml`.
- Create `android/app/src/main/res/drawable/tips_icon_ios.xml`.
- Create `android/app/src/main/res/drawable/tips_icon_info.xml`.
- Create `android/app/src/main/res/raw/device_not_found.json`.
- Create `android/app/src/main/res/raw/anim_send_complete_for_ios.json`.
- Create `android/app/src/main/java/io/clipdrop/receive/ui/MainActivityController.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/ui/OSharePanelBinder.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/ui/OShareDeviceTileBinder.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/ui/ReceiverUiStateMapper.kt`.

**Contents:**

- XML layouts: derived from `share.xml` and `device_adapter.xml` in structure and metrics, replacing unavailable COUI classes with standard Android views only where necessary.
- Drawables/raw files: copied or converted from OnePlus sources allowed by `docs/ASSET_POLICY.md`.
- `OSharePanelBinder.kt`: binds receiver state to the O+ panel states: waiting/searching, manual mode, QR visible, connected, receiving, done, disconnected.
- `OShareDeviceTileBinder.kt`: binds avatar ring/progress/completion animation.
- `ReceiverUiStateMapper.kt`: maps `ReceiverState` to O+ copy and visual state. No invented state labels.

**Depends-on:** Steps 4, 20, 23, and 25.

**Verification:**

```bash
cd android && ./gradlew :app:assembleDebug
rg -n 'clipdrop_share_panel|clipdrop_device_tile|OSharePanelBinder|ReceiverUiStateMapper|Searching for nearby devices' android/app/src/main
```

Real visual verification requires emulator/device screenshot. Compile is not visual proof.

**Gating:** `[on-box]`, `[device]`

### 28. Add Android diagnostics that upload to a box-readable sink

**Goal:** Make Android receiver failures readable without the user copying logs.

**Files:**

- Create `android/app/src/main/java/io/clipdrop/receive/diag/DiagLog.kt`.
- Create `android/app/src/main/java/io/clipdrop/receive/diag/DiagUploader.kt`.
- Edit `android/app/src/main/java/io/clipdrop/receive/receiver/ReceiverService.kt`.
- Edit `android/app/src/main/java/io/clipdrop/receive/network/LocalOnlyHotspotController.kt`.
- Edit `android/app/src/main/java/io/clipdrop/receive/protocol/ClipDropReceiver.kt`.

**Contents:**

- `DiagLog.kt`: bounded queue, max line length, timestamps, level filter.
- `DiagUploader.kt`: POST logs to `https://204-168-163-118.sslip.io/imelog/clipdrop-android-receiver` on an internet-capable network after the hotspot/session ends. It must not depend on user copy/paste.
- Instrument receiver start/stop, hotspot details, permission denial, generated invocation URL minus passphrase, socket accepts, HELLO result, per-file META, save commit, DONE reply, and error paths.

**Depends-on:** Steps 23 and 24.

**Verification:**

```bash
cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest
rg -n 'clipdrop-android-receiver|DiagUploader|DiagLog.log' android/app/src/main/java/io/clipdrop/receive
```

Runtime upload verification requires emulator/device network access:

```bash
curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-android-receiver
```

**Gating:** `[on-box]`, `[device]`

## Phase 7 — On-box Android integration proof `[on-box]`

### 29. Verify Android receiver against the Python sender on-box

**Goal:** Prove Android's receiver protocol behavior matches the Python reference in manual mode.

**Files:**

- Edit `tools/test_android_protocol_cli.py`.
- Create `docs/ANDROID_ON_BOX_TEST.md`.

**Contents:**

- `docs/ANDROID_ON_BOX_TEST.md`: exact redroid/emulator test sequence:
  - build APK
  - install APK
  - start app in manual mode
  - `adb forward tcp:9999 tcp:9999`
  - run `tools/mimic_sender.py`
  - inspect app-private or MediaStore output
  - pull Android diagnostics from imelog
- `tools/test_android_protocol_cli.py`: supports app/device receiver by using an already-forwarded host/port.

**Depends-on:** Steps 21 to 28.

**Verification:**

```bash
cd android && ./gradlew :app:assembleDebug
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb shell am start -n io.clipdrop.receive/.MainActivity --es clipdrop_mode manual --ei clipdrop_port 9999 --es clipdrop_code 428913
adb forward tcp:9999 tcp:9999
python3 tools/mimic_sender.py --host 127.0.0.1 --port 9999 --code 428913 --files README.md
```

This is not a real hotspot test. It verifies Android receiver protocol handling only.

**Gating:** `[on-box]`

## Phase 8 — iPhone App Clip to reference receiver device test `[user] [Mac] [device]`

### 30. Run the iPhone App Clip to Android reference receiver device test

**Goal:** Close the make-or-break App Clip sender path using the Python reference receiver on real Android/Termux.

**Files:**

- Edit `docs/DEVICE_TEST.md`.
- Edit `docs/JOURNAL.md`.

**Contents:**

- `docs/DEVICE_TEST.md`: keep the exact a-e test:
  - App Clip card appears, not Safari.
  - Open launches clip and parses URL params.
  - PhotosPicker returns bytes.
  - `NEHotspotConfiguration` joins Android hotspot.
  - `NWConnection` sends v0 frames and receiver prints DONE `OK`.
- `docs/JOURNAL.md`: record date, devices, OS versions, code, pass/fail for each of a-e, and imelog URL pulled by the agent.

**Depends-on:** Steps 12, 17, 18, and a real Android hotspot/Termux reference receiver.

**Verification:**

On Android in Termux:

```bash
python3 tools/reference_receiver.py --host 0.0.0.0 --port 9999 --code 428913 --out ~/clipdrop_in
```

On iPhone: run the Local Experience QR/NFC flow from `docs/DEVICE_TEST.md`.

On box after user says the flow was run:

```bash
curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-appclip
```

Do not mark this complete unless the real UI was opened and the real user actions were performed.

**Gating:** `[user]`, `[Mac]`, `[device]`

## Phase 9 — Full product device test `[user] [device]`

### 31. Run the iPhone App Clip to Android app device test

**Goal:** Replace the Termux reference receiver with the real Android app and prove the full v0 product path on hardware.

**Files:**

- Create `docs/FULL_DEVICE_TEST.md`.
- Edit `docs/JOURNAL.md`.
- Edit `README.md`.

**Contents:**

- `docs/FULL_DEVICE_TEST.md`: exact test matrix:
  - Android hotspot mode.
  - Android manual mode.
  - App Clip sender.
  - Full iOS app sender.
  - bad-code rejection.
  - cancel mid-transfer.
  - zero-file session if UI can produce it.
  - large photo batch.
  - duplicate names and long names from protocol tests where applicable.
- `docs/JOURNAL.md`: record proven/unproven separately.
- `README.md`: update status only after real device evidence exists.

**Depends-on:** Steps 24 to 30.

**Verification:**

Device flow:

1. Install Android receiver app on real Android.
2. Start receiver in hotspot mode.
3. Scan Android QR with iPhone.
4. Open App Clip card.
5. Pick files and send.
6. Confirm Android UI shows saved files and diagnostics upload.
7. Repeat with full iOS app QR scanner.

On box:

```bash
curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-appclip
curl -s https://204-168-163-118.sslip.io/imelog/clipdrop-android-receiver
```

Real device UI click-path proof is required before saying the product path works.

**Gating:** `[user]`, `[device]`

## Phase 10 — Production hardening (post-green) `[Mac] [user]`

### 32. Host and verify AASA

**Goal:** Move from Local Experience to production universal-link/App Clip invocation.

**Files:**

- Edit `aasa/apple-app-site-association`.
- Create `docs/AASA_DEPLOYMENT.md`.
- Edit `docs/DEVICE_TEST.md`.

**Contents:**

- `apple-app-site-association`: tighten `applinks.details.components` to the `/s*` path once production domain is known; keep `appclips.apps` with `<TEAMID>.<BUNDLE_ROOT>.Clip`.
- `docs/AASA_DEPLOYMENT.md`:
  - host path `https://<domain>/.well-known/apple-app-site-association`
  - content type `application/json`
  - HTTPS
  - no redirect
  - Apple CDN check with `https://app-site-association.cdn-apple.com/a/v1/<domain>`
  - App Store Connect advanced App Clip experience setup for `/s`
- `docs/DEVICE_TEST.md`: separate Local Experience tests from production AASA tests.

**Depends-on:** Steps 16 to 19 and user domain.

**Verification:**

```bash
curl -i https://<domain>/.well-known/apple-app-site-association
curl -i https://app-site-association.cdn-apple.com/a/v1/<domain>
```

Then fresh iPhone without Local Experience scans production QR and gets the App Clip card. Safari fallback means this step is not complete.

**Gating:** `[user]`, `[Mac]`, `[device]`

### 33. Add CI gates for Android and protocol

**Goal:** Prevent protocol and Android compile regressions.

**Files:**

- Create `.github/workflows/android-build.yml`.
- Edit `.github/workflows/ios-build.yml`.
- Create `.github/workflows/protocol.yml`.

**Contents:**

- `android-build.yml`: run `cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest`.
- `protocol.yml`: run `python3 tools/verify_fixes.py` and `python3 tools/test_protocol.py`.
- `ios-build.yml`: keep existing unsigned builds for `ClipDropClip` and `ClipDrop`; add path filters for `ios/**`, `docs/UX_SOURCE.md`, and `docs/UI_REUSE_ROADMAP.md` if UI tokens are generated from docs.

**Depends-on:** Steps 20 and 21.

**Verification:**

```bash
python3 tools/verify_fixes.py
python3 tools/test_protocol.py
cd android && ./gradlew :app:assembleDebug :app:testDebugUnitTest
```

GitHub Actions must run green after push. Do not infer device behavior from CI.

**Gating:** `[on-box]`, `[CI]`

### 34. Release documentation and handoff

**Goal:** Make the project executable by another developer without transcript context.

**Files:**

- Edit `README.md`.
- Create `docs/RELEASE_CHECKLIST.md`.
- Create `docs/OPERATIONS.md`.
- Edit `CHANGELOG.md`.

**Contents:**

- `README.md`: current product status, three deliverables, links to master roadmap, protocol doc, device tests, Android test, Mac build.
- `docs/RELEASE_CHECKLIST.md`: compile gates, protocol gates, App Clip size, AASA CDN, signed iOS build, Android APK build, real device test pass evidence.
- `docs/OPERATIONS.md`: how to read diagnostics:
  - `https://204-168-163-118.sslip.io/imelog/clipdrop-appclip`
  - `https://204-168-163-118.sslip.io/imelog/clipdrop-android-receiver`
- `CHANGELOG.md`: timestamped entry for each completed phase and proof level.

**Depends-on:** Steps 1 to 33 as applicable.

**Verification:**

```bash
rg -n 'ROADMAP|PROTOCOL|DEVICE_TEST|ANDROID_ON_BOX_TEST|RELEASE_CHECKLIST|imelog' README.md docs CHANGELOG.md
```

**Gating:** `[on-box]`

## Phase 11 — Protocol v1 (FUTURE — only by explicit user decision to unfreeze) `[user]`

Not scheduled. Scope is already written at `docs/PROTOCOL.md` §v1 and `docs/IOS_IMPL_PLAN.md` item 18: TLS-PSK using HKDF-SHA256 of the code, `CDP1:` hello, per-file sha256 plus `FILE_OK`, and OFFER/ACCEPT on the wire. Touches: `docs/PROTOCOL.md`, `ios/SharedCore/FileSender.swift`, `tools/reference_receiver.py`, `android/app/src/main/java/io/clipdrop/receive/protocol/*`, and `tools/test_protocol.py`. Do not start any of it without the user unfreezing v0.

**Goal:** Park the next protocol version so v0 implementation cannot drift while the product path is being proven.

**Files:** Edit only after explicit user decision: `docs/PROTOCOL.md`, `ios/SharedCore/FileSender.swift`, `tools/reference_receiver.py`, `tools/test_protocol.py`, and Android protocol files under `android/app/src/main/java/io/clipdrop/receive/protocol/`.

**Contents:** TLS-PSK, versioned hello, per-file integrity, file-level ACK, and wire-level offer/accept. Keep v0 `HI:<code>` compatibility only if the user approves a transition plan.

**Depends-on:** Phase 10 complete and explicit user decision to unfreeze v0.

**Verification:** Python v1 receiver/sender tests first, then iOS/Android compile, then the same real-device transfer matrix as Phase 9. Do not infer v1 behavior from v0 tests.

**Gating:** `[user]`, `[on-box]`, `[CI]`, `[device]`

## File Tree After Completion

The tree below shows the expected repo layout after the roadmap is fully implemented. Existing files are included for orientation; new planned files are listed in place. Branch-specific asset files for the Lottie/static-frame decision are both shown so the executor can keep only the user-approved branch.

```text
.
├── .github/
│   └── workflows/
│       ├── android-build.yml
│       ├── ios-build.yml
│       └── protocol.yml
├── README.md
├── CHANGELOG.md
├── aasa/
│   └── apple-app-site-association
├── android/
│   ├── README.md
│   ├── build.gradle.kts
│   ├── gradle.properties
│   ├── settings.gradle.kts
│   └── app/
│       ├── build.gradle.kts
│       └── src/
│           ├── androidTest/
│           │   └── java/io/clipdrop/receive/storage/
│           │       └── MediaStoreStorageSinkTest.kt
│           ├── main/
│           │   ├── AndroidManifest.xml
│           │   ├── java/io/clipdrop/receive/
│           │   │   ├── ClipDropApplication.kt
│           │   │   ├── MainActivity.kt
│           │   │   ├── diag/
│           │   │   │   ├── DiagLog.kt
│           │   │   │   └── DiagUploader.kt
│           │   │   ├── invocation/
│           │   │   │   ├── InvocationPayload.kt
│           │   │   │   ├── InvocationUrlBuilder.kt
│           │   │   │   └── QrCodeRenderer.kt
│           │   │   ├── network/
│           │   │   │   ├── IpAddressResolver.kt
│           │   │   │   ├── LocalOnlyHotspotController.kt
│           │   │   │   ├── ManualNetworkController.kt
│           │   │   │   ├── NetworkMode.kt
│           │   │   │   └── WifiPermissionGate.kt
│           │   │   ├── nfc/
│           │   │   │   ├── NdefUrlRecord.kt
│           │   │   │   ├── NfcTagWriter.kt
│           │   │   │   └── NfcWriteActivity.kt
│           │   │   ├── protocol/
│           │   │   │   ├── ClipDropReceiver.kt
│           │   │   │   ├── FrameIo.kt
│           │   │   │   ├── MetaFrame.kt
│           │   │   │   ├── NameSanitizer.kt
│           │   │   │   ├── ProtocolConstants.kt
│           │   │   │   └── StorageSink.kt
│           │   │   ├── receiver/
│           │   │   │   ├── ReceiverNotifications.kt
│           │   │   │   ├── ReceiverRepository.kt
│           │   │   │   ├── ReceiverService.kt
│           │   │   │   ├── ReceiverSession.kt
│           │   │   │   └── ReceiverState.kt
│           │   │   ├── storage/
│           │   │   │   ├── AppPrivateStorageSink.kt
│           │   │   │   ├── MediaStoreStorageSink.kt
│           │   │   │   └── ReceivedFile.kt
│           │   │   └── ui/
│           │   │       ├── MainActivityController.kt
│           │   │       ├── OShareDeviceTileBinder.kt
│           │   │       ├── OSharePanelBinder.kt
│           │   │       └── ReceiverUiStateMapper.kt
│           │   └── res/
│           │       ├── drawable/
│           │       │   ├── card_bg.xml
│           │       │   ├── icon_arrow_back.xml
│           │       │   ├── icon_imac.xml
│           │       │   ├── icon_macbook.xml
│           │       │   ├── icon_mobile.xml
│           │       │   ├── icon_pad.xml
│           │       │   ├── oshare_has_closed.xml
│           │       │   ├── oshare_icon_default.xml
│           │       │   ├── oshare_icon_default_bg.xml
│           │       │   ├── tips_icon_info.xml
│           │       │   └── tips_icon_ios.xml
│           │       ├── layout/
│           │       │   ├── activity_main.xml
│           │       │   ├── clipdrop_device_tile.xml
│           │       │   ├── clipdrop_manual_mode_panel.xml
│           │       │   ├── clipdrop_qr_panel.xml
│           │       │   └── clipdrop_share_panel.xml
│           │       ├── mipmap-hdpi/ic_launcher.png
│           │       ├── mipmap-mdpi/ic_launcher.png
│           │       ├── mipmap-xhdpi/ic_launcher.png
│           │       ├── mipmap-xxhdpi/ic_launcher.png
│           │       ├── mipmap-xxxhdpi/ic_launcher.png
│           │       ├── raw/
│           │       │   ├── anim_send_complete_for_ios.json
│           │       │   └── device_not_found.json
│           │       └── values/
│           │           ├── colors.xml
│           │           ├── dimens.xml
│           │           └── strings.xml
│           └── test/
│               └── java/io/clipdrop/receive/
│                   ├── invocation/
│                   │   └── InvocationUrlBuilderTest.kt
│                   ├── nfc/
│                   │   └── NdefUrlRecordTest.kt
│                   └── protocol/
│                       ├── ClipDropReceiverTest.kt
│                       └── NameSanitizerTest.kt
├── docs/
│   ├── AASA_DEPLOYMENT.md
│   ├── ANDROID_ON_BOX_TEST.md
│   ├── APP_CLIP_SIZE.md
│   ├── ASSET_POLICY.md
│   ├── DEVICE_TEST.md
│   ├── EXECUTION_PLAN.md
│   ├── FIX_LIST.md
│   ├── FULL_DEVICE_TEST.md
│   ├── IOS_CHECKLIST.md
│   ├── IOS_IMPLEMENTATION_PLAN.md
│   ├── IOS_IMPL_PLAN.md
│   ├── JOURNAL.md
│   ├── MAC_BUILD.md
│   ├── MAKE_OR_BREAK.md
│   ├── ROADMAP.md
│   ├── NEXT_STEPS.md
│   ├── OPERATIONS.md
│   ├── PLACEHOLDERS.md
│   ├── PROTOCOL.md
│   ├── RELEASE_CHECKLIST.md
│   ├── RESEARCH_FINDINGS.md
│   ├── UI_REUSE_ROADMAP.md
│   └── UX_SOURCE.md
├── ios/
│   ├── AppClip/
│   │   ├── AppClip.entitlements
│   │   ├── AppClipLaunchDiagnosticsView.swift
│   │   ├── AppClipSendScreen.swift
│   │   ├── AppClipSpike.entitlements
│   │   ├── ClipApp.swift
│   │   ├── ClipSendView.swift
│   │   └── Info.plist
│   ├── ExportOptions.plist
│   ├── Parent/
│   │   ├── Info.plist
│   │   ├── InstalledAppSendView.swift
│   │   ├── InvocationEntryView.swift
│   │   ├── ManualInvocationView.swift
│   │   ├── Parent.entitlements
│   │   ├── ParentApp.swift
│   │   ├── ParentHomeView.swift
│   │   ├── ParentRootView.swift
│   │   ├── QRScannerView.swift
│   │   └── ReceivePlaceholderView.swift
│   ├── SharedCore/
│   │   ├── DiagLog.swift
│   │   ├── FileSender.swift
│   │   ├── HotspotJoiner.swift
│   │   ├── Invocation.swift
│   │   ├── PhotoStager.swift
│   │   ├── README.md
│   │   └── SendCoordinator.swift
│   ├── SharedUI/
│   │   ├── Animations/
│   │   │   ├── anim_send_complete_for_ios.json
│   │   │   └── device_not_found.json
│   │   ├── Assets.xcassets/
│   │   │   ├── Contents.json
│   │   │   ├── card_bg.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── card_bg.pdf
│   │   │   ├── icon_arrow_back.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── icon_arrow_back.pdf
│   │   │   ├── icon_imac.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── icon_imac.pdf
│   │   │   ├── icon_macbook.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── icon_macbook.pdf
│   │   │   ├── icon_mobile.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── icon_mobile.pdf
│   │   │   ├── icon_pad.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── icon_pad.pdf
│   │   │   ├── oshare_has_closed.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── oshare_has_closed.pdf
│   │   │   ├── oshare_icon_default.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── oshare_icon_default.pdf
│   │   │   ├── oshare_icon_default_bg.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── oshare_icon_default_bg.pdf
│   │   │   ├── send_complete_static.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── send_complete_static.pdf
│   │   │   ├── device_not_found_static.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── device_not_found_static.pdf
│   │   │   ├── tips_icon_info.imageset/
│   │   │   │   ├── Contents.json
│   │   │   │   └── tips_icon_info.pdf
│   │   │   └── tips_icon_ios.imageset/
│   │   │       ├── Contents.json
│   │   │       └── tips_icon_ios.pdf
│   │   ├── LottieView.swift
│   │   ├── OnePlusAssetManifest.md
│   │   ├── OShareClosedStateView.swift
│   │   ├── OShareDeviceTile.swift
│   │   ├── OSharePanelModel.swift
│   │   ├── OSharePanelView.swift
│   │   ├── OShareProgressRing.swift
│   │   ├── OShareSearchingStateView.swift
│   │   ├── OShareStrings.swift
│   │   ├── OShareTipsView.swift
│   │   ├── OShareTokens.swift
│   │   ├── OShareTransferState.swift
│   │   └── README.md
│   ├── build-on-mac.sh
│   ├── configure.sh
│   └── project.yml
└── tools/
    ├── build_fix_list.py
    ├── convert_oplus_vector_assets.py
    ├── fixlist_data.py
    ├── mimic_sender.py
    ├── protocol_cases.py
    ├── reference_receiver.py
    ├── test_android_protocol_cli.py
    ├── test_protocol.py
    └── verify_fixes.py
```

## Decision points for the user (nothing below is decided silently)

- **D1 — Shipping OnePlus proprietary artwork.** Steps 4, 6, 7, and 27 copy/convert OnePlus vectors and Lottie JSON. Per-asset choice: copy verbatim / trace-convert / substitute. Building converters and private on-box prototypes is separate from shipping or pushing public artifacts.
- **D2 — Animation renderer.** Approve `lottie-ios`, or reject it and use approved static frames generated from the O+ animations. **D2b — Android animation renderer:** approve `lottie-android` or use static resources/native tweens.
- **D3 — Android applicationId.** Canonical roadmap assumes `io.clipdrop.receive`; say if you want another before Step 20 creates Gradle files.
- **D4 — Apple and GitHub gates.** Apple Developer Team ID, bundle root, App Group, and domain are user-supplied values before signing/configuration. Every GitHub push needed for `[CI]` verification also requires explicit user approval and uses the git-push-proxy.
- **D5 — NFC emit route.** Step 26/5.5 must research whether iOS background NFC reading accepts an Android HCE-emulated Type 4 NDEF tag before building it. If not viable, the decision is QR-only vs physical pre-written tag.
- **D6 — Accept/decline hold semantics.** Frozen v0 has no OFFER/ACCEPT frame. If consent ships in v0, it must hold the connection after HELLO `OK` and before first META without changing wire frames; alternatively, v0 can auto-accept like the reference receiver.
- **Protocol v1 is not a D-step inside v0.** TLS-PSK, per-file sha256, `FILE_OK`, and wire-level OFFER/ACCEPT are parked in Phase 11 and require an explicit user decision to unfreeze v0.

## Open Risks / Cannot Be Verified On-Box

- **App Clip card invocation:** Local Experience and production AASA card behavior require a real iPhone. CI cannot verify it.
- **PhotosPicker in App Clip:** source says the project uses PhotosPicker/PHPicker path, but only a real App Clip session proves selected bytes are returned.
- **Android hotspot join:** `NEHotspotConfiguration` joining a real Android `LocalOnlyHotspot` and routing TCP over Wi-Fi requires real phones.
- **Android `LocalOnlyHotspot`:** redroid has no real Wi-Fi/BLE radio, so hotspot APIs cannot be exercised on this box. Use manual mode for on-box protocol tests.
- **Visual fidelity:** reading Swift/Kotlin/XML proves what code says, not what rendered. O+ visual parity needs screenshots on simulator/device and comparison against `docs/UX_SOURCE.md`.
- **App Clip size:** only a Mac/Xcode archive/export thinning report can close the 15 MB budget.
- **Proprietary asset legality:** the repo can identify and convert assets, but shipping them is a user/legal decision.
- **Compile-only CI:** macOS and Android CI compile/test gates do not prove end-to-end product behavior.

---

## USER DECISIONS (given 2026-08-03 — these are SETTLED, do not re-ask)
- **D1 — OnePlus artwork: APPROVED.** "I want it using the stuff from o+". Reuse the real decompiled
  O+ Connect assets (vectors, Lottie JSON, dimens, colours, strings). Do NOT substitute or re-draw.
- **D2 — Lottie: APPROVED** for both platforms, because the user requires EVERY pulled UI element
  including the `device_not_found` searching animation and `anim_send_complete_for_ios`. Measure the
  clip size impact and report it; do not silently drop an animation to save bytes.
- **BUILD ORDER (user, 2026-08-03):** fable implements from this roadmap; codex refines the finer
  details; the two cross-review each other's work every two steps. Do not stop until every UI element
  in docs/UX_SOURCE.md exists in the app.
