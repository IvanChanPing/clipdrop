# ClipDrop UI BUILD PLAN — complete O+ UI shell first, logic second

**Written 2026-08-04.** Scope: build the ENTIRE O+ Connect-derived UI as previewable SwiftUI with
fake/static state, then wire TapSession/InvocationRouter/FileSender + the receive path into named
seams. Sources read this session (every claim cites them):

- `docs/UX_SOURCE.md` (hard source of truth; §1 panel, §2 tile, §3 iPhone screens, §4 copy)
- `docs/DECISIONS.md` (D-OQ1…D-OQ7: modes, receive = app-required + "Install to keep")
- `ios/SharedUI/OShareTokens.swift`, `OShareStrings.swift`, `OShareDeviceTile.swift`, `LottieView.swift`
- `ios/SharedUI/OnePlusAssetManifest.md` + `Assets.xcassets/` (12 real O+ imagesets, 2 Lottie JSONs on disk)
- `ios/AppClip/ClipApp.swift`, `ClipSendView.swift` (the invented UI being replaced — behaviour kept)
- `ios/SharedCore/Invocation.swift`, `TapSession.swift`, `InvocationRouter.swift`, `ios/project.yml`

Hard rules honored throughout: no invented UI (UX_SOURCE.md:3-5), tokens/strings only, tween/easing
animation only, iOS 16 deployment target (project.yml:8).

---

## 1. Component / screen inventory — all in `ios/SharedUI/`

Ordered leaf → composite. "Consumes" lists only the load-bearing tokens/strings; every view uses
ONLY `OShareTokens` / `OShareStrings` / catalog assets — zero literals.

### Already built (REUSE, do not duplicate)
| File | Renders | Source |
|---|---|---|
| `OShareTokens.swift` | all colours/dims/fonts | UX_SOURCE §1-3 (48 decompile citations) |
| `OShareStrings.swift` | all verbatim copy + `formatted()` | UX_SOURCE §4 |
| `OShareDeviceTile.swift` | avatar + 62pt progress ring + name/status (§2 complete: ring, plate, success Lottie, subscript-badge slot, labels) | UX_SOURCE §2 / device_adapter.xml |
| `LottieView.swift` | `OShareLottieView` (device_not_found loop, anim_send_complete playOnce) | manifest rows 19-20 |

### To build — panel shell (UX_SOURCE §1, share.xml)
| File | Renders | UX_SOURCE | Consumes |
|---|---|---|---|
| `OSharePanelTitleBar.swift` | §1a title bar: `icon_arrow_back` asset (12pt padding, `arrowBackPadding`), vertical stack of app-name line (18sp medium `panelTitle`, `shareAppText`) + device line (`panelSubtitle`, `helpUsage`, single line, tail-truncated) on `titleBarBackground`, `headPadding` 2pt top/bottom, `titleRightMargin` 16pt. Back action = injected closure. | §1a | Dim: headPadding, titleRightMargin, arrowBackPadding · Str: `currentDevice` ("Current device: %1$s (%2$s)") + a title string passed in (`sendToIPhone` / `iosAppName` per screen) · Asset: `icon_arrow_back` |
| `OShareDeviceListView.swift` | §1b `layout_device`: "My device" + "Other devices" section labels (`shareTitle` colour, `shareMarginLeft` 30pt leading, `OShareFont.tips`-class small label — see GAP-1 for exact size), each above a horizontal row of `OShareDeviceTile`s (`shareDeviceListMargin` 16pt sides, `shareListMarginTitle` 8pt label→list, `shareRecentMarginBottom` 24pt under "My device" block). | §1b | Dim: shareMarginLeft, shareDeviceListMargin, shareListMarginTitle, shareRecentMarginBottom · Str: `myDevice`, `otherDevices` · reuses `OShareDeviceTile` |
| `OShareSearchingView.swift` | §1b `view_empty` (default state): `OShareLottieView(deviceNotFound)` at 161×115pt (`scanWidth`×`scanHeight`), label `searchingDevice` 16pt below at `scanTextMarginTop` gap, `contentTitle` font, `shareAppText` colour. | §1b | Dim: scanWidth/scanHeight/scanTextMarginTop · Font: contentTitle · Str: searchingDevice · Anim: device_not_found |
| `OShareSharingOffView.swift` | §1b `view_close`: `oshare_has_closed` asset at 161×115pt, same `contentTitle` message, then a 220pt-wide filled button (`helpButtonWidth`) `turnOnSharing`, `shareMoreMarginTop` 16pt above it. Button action injected. | §1b | Dim: scanWidth/scanHeight, helpButtonWidth, shareMoreMarginTop · Str: turnOnSharing · Asset: oshare_has_closed (has dark variant, manifest row 2-3) |
| `OShareContentArea.swift` | §1b the fixed-height **222pt** frame (`shareContentHeight`) that switches the three mutually-exclusive states above from `OSharePanelState` (see §2 below). State switch animated with `.animation(.easeInOut(duration:), value:)` tween ONLY. | §1b | Dim: shareContentHeight · sub-views above |
| `OShareTipsContainer.swift` | §1c pinned-bottom row: `deviceNotFound` hint ("Device not found?", `tips` 12sp font, `helpUsage` colour, `tipsHintMargin` 16pt paddingStart, `tipsHintPadding` 8pt top/bottom) + trailing `quickGuide` link (`tipsClick` colour), hidden by flag; slot below for the tip card. Whole row `tipsContainerMargin` 16pt sides / `tipsContainerMarginBottom` 8pt. | §1c | Dim: tipsContainerMargin/Bottom, tipsHintMargin, tipsHintPadding · Str: deviceNotFound, quickGuide · Color: helpUsage, tipsClick |
| `OShareTipCard.swift` | §3 `view_single_tap_with_apple`: natively-drawn card (`cardSolid` fill, `cardStroke` 0.33pt border, 8pt radius — per manifest note the card is drawn from tokens, NOT the card_bg PDF), `tipCardPadding` 12pt, leading `tips_icon_ios` 20pt, title (paddingStart 8pt, `iphoneNotFound`, single line — size per GAP-1), trailing `tips_icon_info` 20pt. | §3 | Dim: tipCardPadding, tipCardCornerRadius, tipCardStrokeWidth, tipCardIconSize · Color: cardSolid, cardStroke · Str: iphoneNotFound · Assets: tips_icon_ios, tips_icon_info |
| `OShareSharePanel.swift` | §1 whole shell: VStack of TitleBar → ContentArea → Spacer-pinned TipsContainer, transparent root (share.xml root is transparent, UX_SOURCE:20). Renders entirely from `OSharePanelViewState`. | §1 | composes all of the above |

### To build — flow screens (compositions)
| File | Renders | Source | Consumes |
|---|---|---|---|
| `OShareSendScreen.swift` | The send flow (iPhone sends, `mode=recv` — DECISIONS D-OQ2). `OShareSharePanel` whose device list holds the ONE Android receiver tile (tile status driven by the §4 state machine: Pending → Connecting… → "%1$s received" → Canceled/Disconnected, UX_SOURCE §5); below the panel: photo-pick affordance (count shown via picker closure), primary button `startSending` (D-OQ1) with the hold-near hint under it (GAP-2 string), and contextual `cancel` while transferring. Keeps ClipSendView's *behaviour* slots (cancel/retry/status — UX_SOURCE:165-167) as injected actions. | §1+§2+§4+§5, D-OQ1/D-OQ2 | Str: startSending, cancel, pending/connecting/hasReceivedPercent/canceled/disconnected, cannotSendZeroByte, bigFileWlanDisconnectHint · full panel |
| `OShareReceiveScreen.swift` | The receive flow (iPhone receives, `mode=send` — D-OQ2/D-OQ4). Panel shell + incoming-offer sheet: message `receiveAckMessageOne` formatted with (sender, first file, count, total — Invocation.swift:25-27 `incomingCount`/`incomingBytes`), buttons `accept`/`decline`, waiting state `receiveAckWait` ("Pending"); during transfer the sender's tile shows `hasReceivedPercent` + ring; cancel-confirm dialog `receiveCancelTitle` with `receiveContinue`/`receiveCancel`. | §4 accept/decline block, D-OQ4. **GAP-3: no O+ layout extracted for this sheet — strings verbatim, geometry flagged** | Str: accept, decline, receiveAckWait, receiveAckMessageOne, receiveCancelTitle, receiveContinue, receiveCancel, hasReceivedPercent |
| `OShareInstallOfferCard.swift` | D-OQ4/D-OQ6 clip-only "Install to keep": card titled `ios_intro_title2` ("Install \"%1$s\" on iPhone"), why-line `ios_intro_content3`, link `how_to_install` — **GAP-2: these three keys are cited in DECISIONS.md:74-78 but are NOT yet in UX_SOURCE §4 / OShareStrings.swift — extract first**. The StoreKit `appStoreOverlay` remains the actual install affordance (kept from ClipSendView.swift:78-80). | D-OQ6 | Str: GAP-2 keys · Color/Dim: card tokens (same card_bg family as tip card) |
| `OShareQRIntroScreen.swift` | §3 `ios_qr_dialog` (full-app only): scrollable, QR image top-centred (content injected; preview = placeholder box flagged as such), `introTitle` in IntroTitleStyle 18sp #e6000000, `introContent` in IntroContentStyle 14sp #8c000000 centre-horizontal, step lines `introStep1/2/3`, `scanToDownload`. **GAP-4: `ios_intro_title_color`/`ios_intro_content_color` + `ios_intro_title_margin_top` not yet in OShareTokens (UX_SOURCE §6/173) — extract before building.** | §3 | Str: introTitle, introContent, introStep1-3, scanToDownload, gotIt |

No other screens exist in the extracted UX. Anything further = go extract it into UX_SOURCE first.

---

## 2. The single UI STATE model — `ios/SharedUI/OShareUIState.swift`

One value-type tree the views render from; wiring later = producing this struct. Pure `Equatable`
data, zero imports beyond Foundation. (This file is state *data*, allowed in the UI-first phase —
it contains no logic.)

```swift
/// §4 transfer state machine (UX_SOURCE:101-112) — drives the tile status line + ring.
enum OShareTransferState: Equatable {
    case idle                    // no run — status line hidden/empty
    case pending                 // main_oshare_state_waiting_send   "Pending"
    case connecting              // ios_hotspot_connecting           "Connecting…" (+ connectingSub caption)
    case receiving(percent: Int) // has_received_percent             "42% received" + ring progress
    case canceling               // oshare_canceling                 "Canceling…"
    case canceled                // main_oshare_state_cancel         "Canceled"
    case disconnected            // connect_interruption             "Disconnected"
    case done                    // ring full + anim_send_complete overlay (showSuccess)

    var statusText: String { … maps to OShareStrings … }   // the ONLY string mapping, one place
    var ringProgress: Double { … 0 / percent/100 / 1 … }
    var showsSuccess: Bool { self == .done }
}

/// One tile in the list (renders via OShareDeviceTile).
struct OShareDeviceTileState: Equatable, Identifiable {
    let id: String
    let name: String
    let glyphAsset: String            // "icon_mobile" | "icon_pad" | "icon_macbook" | "icon_imac"
                                      //  | "oshare_icon_default" (all in Assets.xcassets)
    var transfer: OShareTransferState // = .idle for a merely-discovered device
    var subscriptAsset: String?       // 135°/28pt badge — nil until a badge asset is extracted (GAP-5)
}

/// §1b — the three mutually exclusive content states (share.xml FrameLayout).
enum OSharePanelState: Equatable {
    case searching                                    // view_empty (the default)
    case deviceList(my: [OShareDeviceTileState],
                    other: [OShareDeviceTileState])   // layout_device
    case sharingOff                                   // view_close
}

/// §1c tips row.
struct OShareTipsState: Equatable {
    var showQuickGuide: Bool = false    // tips_click hidden by default (UX_SOURCE:63)
    var showTipCard: Bool = false       // view_single_tap_with_apple stub
}

/// The §1 shell, complete.
struct OSharePanelViewState: Equatable {
    var title: String                   // sendToIPhone / iosAppName per screen
    var localDeviceName: String         // %1$s of currentDevice
    var localDeviceModel: String        // %2$s of currentDevice
    var panel: OSharePanelState = .searching
    var tips: OShareTipsState = .init()
}

/// Send flow (mirrors TapPhase 1:1 so wiring is a pure map — TapSession.swift:15-22).
struct OShareSendScreenState: Equatable {
    var panel: OSharePanelViewState
    var pickedCount: Int = 0
    var phase: SendPhase = .launched
    enum SendPhase: Equatable { case launched, picking, ready, transferring, done, failed }
    var statusLine: String = ""         // free-form diagnostics line (kept from ClipSendView)
    var showInstallOffer: Bool = false  // clip-only, post-success
}

/// Receive flow (full app; clip variant = preview + install offer, D-OQ4).
struct OShareReceiveScreenState: Equatable {
    var panel: OSharePanelViewState
    var offer: Offer?                   // the accept/decline sheet; nil once answered
    struct Offer: Equatable { var sender: String; var firstFile: String
                              var count: Int; var totalBytes: Int64 }
    var transfer: OShareTransferState = .idle
    var showCancelConfirm: Bool = false // receiveCancelTitle dialog
}
```

Coverage check against the ask: send flow ✓ (SendPhase + panel), receive flow ✓
(Offer + transfer), all §4 transfer states ✓ (Pending/Connecting…/received/Canceling/Canceled/
Disconnected/done), searching ✓ / sharing-off ✓ / tips ✓ (OSharePanelState + OShareTipsState).
Every string flows through `OShareTransferState.statusText` + `OShareStrings` — no copy in views.

---

## 3. Clip vs full-app composition (project.yml:19-78)

Both targets already compile `SharedUI` + `SharedCore` (project.yml:24-28, 44-49, 62-68), so **every
view and the state model above are shared**. Target-specific code is only the app entry + glue:

| | ClipDropClip / ClipDropSpike (`ios/AppClip/`) | ClipDrop parent (`ios/Parent/`) |
|---|---|---|
| Role | **Send only** (+ receive-preview → "Install to keep", D-OQ4) | **Both directions** (UX_SOURCE:11-14) |
| Entry | `ClipApp.swift` — keeps the existing LaunchState machine (waiting/launched/noActivity/parseFailed, ClipApp.swift:6-11) and Waiting/Diag views; `.launched` now switches on `invocation.mode` (Invocation.swift:23): `.recv` → `OShareSendScreen`, `.send` → clip receive-preview + `OShareInstallOfferCard` | `ParentApp.swift` (today a 15-line stub — UX_SOURCE:15) — hosts `OShareSendScreen`, `OShareReceiveScreen`, and `OShareQRIntroScreen`; same URL entry via onOpenURL/onContinueUserActivity |
| Target-specific UI | StoreKit `appStoreOverlay` (SKOverlay is clip-flavoured, ClipSendView.swift:78-80); Waiting/Diag launch screens | QR/intro screen; Photos-save UX (full app only, D-OQ4) |
| Deleted/replaced | `ClipSendView.swift` presentation (superseded per UX_SOURCE:165-167); its send() behaviour moves into the coordinator seam (§4 below) | — |

Rule of thumb encoded here: **SharedUI owns everything with pixels; targets own scene lifecycle,
entitlement-bound APIs (StoreKit overlay, Photos save), and the coordinator instances.**

---

## 4. Build order + wiring seams

Every step = one previewable view rendered ONLY from a hand-written fake state value. Previews use
`PreviewProvider` (iOS 16-safe); `#Preview` macro only if macOS CI accepts it at target 16.0 —
CI is the arbiter (no Mac on this box; compile-gating per SharedUI README pattern).

**Phase A — close the extraction gaps (no Swift):** resolve GAP-1…GAP-5 (below) in the decompile,
update `UX_SOURCE.md`, then append the new constants to `OShareTokens.swift`/`OShareStrings.swift`.
This is mandatory before the affected views (know-before-changing; UX_SOURCE:4-5).

**Phase B — leaves up (each with fake-state previews, light+dark):**
1. `OShareUIState.swift` — the model everything renders from (compile anchor, no UI).
2. `OSharePanelTitleBar` · 3. `OShareSearchingView` · 4. `OShareSharingOffView` — independent leaves.
5. `OShareDeviceListView` — previews: 1 tile idle · my+other rows · tile at 42% · done-with-success.
6. `OShareTipsContainer` + 7. `OShareTipCard`.
8. `OShareContentArea` — previews: one per `OSharePanelState` case + the tween state-switch.
9. `OShareSharePanel` — full-shell previews: searching / device-list-with-progress / sharing-off,
   each light + dark (dyn colours: OShareTokens.swift:25-27).

**Phase C — screens (fake state only):**
10. `OShareSendScreen` — previews walking SendPhase: launched → picking(3 picked) → ready →
    transferring(42%) → done(+install offer) → failed.
11. `OShareReceiveScreen` — previews: offer sheet ("Ivan" would like to send…) → receiving 42% →
    cancel-confirm → done.
12. `OShareInstallOfferCard` + 13. `OShareQRIntroScreen`.
14. Swap targets: `ClipApp` `.launched` → `OShareSendScreen(state: fake)`; `ParentApp` → tabs/nav of
    the three screens with fake state. **Delete ClipSendView.swift's body render path.** At this
    point the ENTIRE UI is previewable with zero logic. CI screenshot job (memory: simctl
    screenshot workflow) captures the states for eyes-on review.

**Phase D — wiring seams (named injection points, built AFTER the UI freeze):**
- **`SendScreenActions`** (struct of closures injected into `OShareSendScreen`): `onPick([PhotosPickerItem])`,
  `onStartSending`, `onCancel`, `onRetry`, `onBack`. The screen never imports Network/PhotosUI logic.
- **`ClipSendCoordinator`** (new, `ios/AppClip/`, `@MainActor ObservableObject`): owns `TapSession` +
  `FileSender` + `HotspotJoiner` + `DiagLog`; absorbs ClipSendView.send()'s staged-files/hotspot/
  progress behaviour (ClipSendView.swift:87-190) and **emits `OShareSendScreenState`**. Mapping is
  mechanical: `TapPhase` → `SendPhase` (1:1, TapSession.swift:15-22); FileSender byte progress →
  `.receiving(percent:)` on the receiver tile; `finish()` OK → `.done` (+`showInstallOffer` in clip).
- **URL entry seam:** `ClipApp.handle(_:)` (ClipApp.swift:53-63) becomes the ONLY caller of
  `InvocationRouter.route(url:phase:current:)` (InvocationRouter.swift:28): `.start` → `TapSession.start`
  + build initial state; `.commitGo` → `TapSession.commitGo()` → coordinator begins transfer;
  `.ignore(reason)` → transient status line. Same shape in `ParentApp`.
- **Receive seam:** `ReceiveCoordinator` (future, `ios/Parent/` + clip-preview variant) implements the
  D-OQ2 receive sub-mode (dial → `HI:<code>` → read v0 META+bytes) behind a
  `protocol ReceiveTransport` so previews/tests feed a fake source (D-OQ5 test plan) and the UI needs
  no change. It emits `OShareReceiveScreenState`; Photos/Files save + App-Group handoff
  (clip → full app) live behind `onAccept`/`onDecline`/`onCancelConfirm` closures.
- **Tests (D-OQ5):** `ClipDropTests` asserts the pure maps: TapPhase→SendPhase,
  transfer-state→statusText, router outcomes → state transitions.

---

## 5. Constraints + honest gaps

**Constraints honored by construction**
- iOS 16 deployment (project.yml:8); previews via PreviewProvider if `#Preview` fights the target.
- Tokens/strings only — no literals in views; the two known stand-ins remain *flagged, not silent*:
  ring stroke 3pt + accent arc colour (OShareDeviceTile.swift:22-24,50).
- Animations: `.easeInOut`/cubic-easing tweens for state switches + ring progress; Lottie replays
  authored keyframes (LottieView.swift:10-11). NO physics bounce specs anywhere.
- Clip lean (<15MB): SharedUI assets are small vector PDFs + 2 Lottie JSONs (manifest); the only
  dependency is lottie-spm (already in all targets, project.yml:15-18). Add nothing else to the clip.
  Verify the actual clip bundle size on the first CI archive — measured, not assumed.

**GAPS — extract from the decompile, do NOT invent (Phase A):**
- **GAP-1 (conflict):** UX_SOURCE:94 says TipsTitleStyle = **14sp**; OShareTokens.swift:152-153 maps
  TipsHintStyle/TipsTitleStyle to **12sp** (`share_tip_text_size`). Also the §1b section-label style
  (`couiTextAppearanceSmallButton`, UX_SOURCE:45) has no explicit size token. Re-read
  `res/values/styles.xml` and resolve BEFORE building OShareTipCard/OShareDeviceListView.
- **GAP-2:** D-OQ1's `clip_tap_again_hint` and D-OQ6's `ios_intro_title2` / `ios_intro_content3` /
  `how_to_install` / `color_runtime_storage_permission_description` are cited in DECISIONS.md:22-27,
  74-78 as "added to UX_SOURCE.md" — **they are NOT in the UX_SOURCE §4 tables or OShareStrings.swift
  as read this session.** Extract from `res/values/strings.xml` + append to both before
  OShareSendScreen (hint) and OShareInstallOfferCard.
- **GAP-3:** No O+ *layout* was extracted for the receive accept/decline sheet (UX_SOURCE has only
  the §4 strings). Find the O+ receive-dialog layout in the decompile (or the iOS IPA view) before
  claiming pixel fidelity for OShareReceiveScreen; until then its geometry is O+-styled, flagged.
- **GAP-4:** Intro/QR tokens missing (`ios_intro_title_color` #e6000000, `ios_intro_content_color`,
  `ios_intro_title_margin_top`, `ios_intro_content_margin*`) — UX_SOURCE:91-93,173. Needed only for
  OShareQRIntroScreen; extract with Phase A or defer that one screen.
- **GAP-5:** No subscript-badge drawable extracted (§2 badge at 135°/28pt — UX_SOURCE:78-79); the tile
  keeps its badge slot nil. Likewise `?couiColorContainerTheme` (theme attr) stays the flagged
  accent stand-in until the COUI theme value is read (UX_SOURCE:174-175).
- **GAP-6:** QR code *content/generation* is logic, not UX — preview shows a labelled placeholder.
