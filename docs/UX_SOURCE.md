# ClipDrop UX — SOURCE OF TRUTH = OnePlus O+ Connect / OnePlus Share

**HARD RULE (user, 2026-08-02): ClipDrop's UI is PULLED FROM O+ Connect. Inventing UI from scratch is
FORBIDDEN.** Every value below was read this session out of the decompiled app — no estimates, no
"design sense". If a value you need isn't here, go read it out of the decompile and add it here first.

**Decompile root:** `/root/agent-work/projects/oneplus_share_fixed/`
(`res/layout/`, `res/values/{dimens,styles,colors,strings}.xml`, `res/values-night/colors.xml`)

## Direction & scope (user, 2026-08-02)
- O+ Connect does **both** directions on the iPhone side. There is **no direction flip** — ClipDrop
  reuses the same UI with the **iPhone sending**.
- An App Clip cannot ship without a parent app, so ClipDrop builds **both the full iOS app and the
  App Clip**; the App Clip does the sending with a UI similar to the full app's.
  ⇒ `ios/Parent/ParentApp.swift` (today a 15-line stub) is a real deliverable, not a placeholder.

---

## 1. Share panel — `res/layout/share.xml`
Root `RelativeLayout`, transparent background. Three regions top→bottom.

### 1a. Title bar (`@id/title_bar`)
Horizontal, centre-vertical, background `coui_popup_list_background_color_no_blur`
(`#ffffffff` light / **`#ff1e1e1e` dark**), `paddingTop/Bottom = 2dp` (`head_padding`),
`marginRight = 16dp` (`title_right_margin`).
- `@id/share_back_arrow` — `icon_arrow_back`, `padding 12dp` (`arrow_back_padding`), fitCenter.
- Vertical text stack:
  - `@id/app_name` — style **OSharePannelTitleStyle**: `18sp` (`share_title_size`),
    `#d9000000` (`share_app_text_color`), `sans-serif-medium`.
  - `@id/local_device_name` — style **OSharePannelSubtitleStyle**: `14sp` (`share_subtitle_size`),
    `#8c000000` light / **`#73ffffff` dark** (`help_usage_color`), ellipsize end, single line.
    Content format = `ios_share_current_device` → `"Current device: %1$s (%2$s)"`.

### 1b. Content (`@id/share_content`) — fixed height **222dp** (`share_content_height`)
A `FrameLayout` holding **three mutually exclusive states**:

| State | id | Contents |
|---|---|---|
| Device list | `layout_device` | "My device" + "Other devices" sections |
| Sharing off | `view_close` | closed icon + message + enable button |
| Searching | `view_empty` | scan animation + "Searching for nearby devices…" |

- **`layout_device`** — two labelled sections, each a `COUIRecyclerView`:
  - `text_recent` = `my_device` → **"My device"**; `text_other` = `ios_share_other_device` →
    **"Other devices"**. Both: `couiTextAppearanceSmallButton`, colour `share_title_color` `#8c000000`,
    `marginStart 30dp` (`share_margin_left`).
  - Lists: `marginLeft/Right 16dp` (`share_device_list_margin`), `marginTop 8dp`
    (`share_list_margin_title`). Recent block `marginBottom 24dp` (`share_recent_margin_bottom`).
- **`view_empty`** (the default visible state): `EffectiveAnimationView` **161×115dp**
  (`scan_width`×`scan_height`, centerInside, `forceDarkAllowed=false`) + label `marginTop 16dp`
  (`scan_text_margin_top`), style **OShareContentTitleStyle** = `16sp` (`share_scanning_text_size`),
  `#d9000000`, sans-serif-medium. Text `searching_device` → **"Searching for nearby devices…"**.
- **`view_close`**: `oshare_has_closed` image at the same 161×115dp, same title style, then a
  `COUIButton` width **220dp** (`help_button_width`), `marginTop 16dp` (`share_more_margin_top`),
  style `couiButtonColorfulDefaultStyle`.

### 1c. Tips container (`@id/tips_container`) — pinned bottom
`marginLeft/Right 16dp` (`tips_container_margin`), `marginBottom 8dp`.
- `tips_hint` = `share_panel_title` → **"Device not found?"**, `paddingStart 16dp`
  (`tips_hint_margin`), style **TipsHintStyle** = `12sp` (`share_tip_text_size`), `#8c000000`
  light / `#73ffffff` dark, `paddingTop/Bottom 8dp` (`tips_hint_padding`).
- `tips_click` = `ios_tips_hint` → **"Quick guide"**, colour **`#ff0066ff`** (`tips_click_color`),
  aligned parent end. Hidden by default.
- Three `ViewStub`s: `share_tips_layout`, `tap_with_ios_share_tips_layout`, `layout_with_apple_share`.

---

## 2. Device tile — `res/layout/device_adapter.xml` (the core visual)
Vertical, centre-gravity. This is the "avatar ringed by a progress circle" tile.

- **`oshare_progress`** — `COUICircleProgressBar`, **62dp** (`progress_circle_width`) square,
  track colour `background_progress_color` **`#2c000000`**, progress colour `?couiColorContainerTheme`.
  Centred on the tile — the ring sits *around* the avatar.
- **`oshare_user_pic`** (FrameLayout, centred, `forceDarkAllowed=false`), layering:
  - `oshare_user_pic_bg` and `oshare_user_pic_fg` — both **64×64dp** (`device_icon_*`),
    `padding 6dp` (`device_icon_padding`), fitCenter. Two layers = tinted plate + device glyph.
  - `anim_send_complete` — **20×20dp** (`device_icon_anim_*`), `margin 20dp`, the success animation.
- **`oshare_device_subscript`** — 20×20dp badge positioned on a circle around the avatar at
  **angle 135°**, radius **28dp** (`device_subscript_radius`).
- **`oshare_user_name`** — `marginTop 2dp` (`device_name_margin_top`), `maxWidth 70dp`
  (`device_name_max_width`), single line, ellipsize end, `10sp` (`status_size`), `#000000`.
- **`oshare_user_status`** — same size/width rules, `marginBottom 10dp` (`status_margin_bottom`).
  This is the per-device state line (see §4).

---

## 3. iPhone screens — `ios_qr_dialog.xml`, `view_single_tap_with_apple.xml`
- **`ios_qr_dialog`**: scrollable; QR `ImageView` top-centred, then `title`
  (`marginTop = ios_intro_title_margin_top`) style **IntroTitleStyle** = `18sp`
  (`ios_intro_title_text_size`), `#e6000000` (`ios_intro_title_color`), centred; then `content`
  style **IntroContentStyle** = `14sp`, `#8c000000` (`ios_intro_content_color`), centre-horizontal.
- **`view_single_tap_with_apple`** (the tip card): `card_bg` drawable, `padding 12dp`
  (`tip_card_padding`); leading icon `tips_icon_ios` **20×20dp**; title
  (`paddingStart 8dp`, style **TipsTitleStyle** = `14sp`, `#d9000000`, single line) ; trailing
  `tips_icon_info` 20×20dp info affordance.

---

## 4. Copy — verbatim from `res/values/strings.xml` (use these, do not write new copy)

### Transfer states (the state machine)
| Key | Text |
|---|---|
| `main_oshare_state_waiting_send` | Pending |
| `ios_hotspot_connecting` | Connecting… |
| `ios_hotspot_connecting_sub` | The recipient is connecting to your hotspot. |
| `has_received_percent` | %1$s received |
| `oshare_canceling` | Canceling… |
| `main_oshare_state_cancel` | Canceled |
| `main_oshare_state_cancel_wait` | Canceling... |
| `connect_interruption` | Disconnected |

### Accept / decline
| Key | Text |
|---|---|
| `receive_ack_positive` | Accept |
| `receive_ack_negative` | Decline |
| `confirm_capsule_wait_receive` | Accept |
| `receive_ack_wait` | Pending |
| `receive_ack_message_one` | "%1$s" would like to send you %3$s files including "%2$s". %4$s files in total |
| `receive_cancel_title_common` | Receiving is not complete. Cancel receiving? |
| `receive_continue` / `receive_cancel` | Continue / Cancel |

### iPhone flow
| Key | Text |
|---|---|
| `ios_app_name` | O+ Connect |
| `ios_intro_title` | Share with iPhone |
| `ios_intro_content` | Share images, videos, documents, and more with an iPhone. |
| `ios_share_iPhone` | Send to iPhone? |
| `ios_share_current_device` | Current device: %1$s (%2$s) |
| `ios_share_other_device` | Other devices |
| `ios_share_remind_hotspot` | After the recipient agrees to receive the files, they'll be connected to your hotspot. |
| `ios_share_sharing_page` | Share with nearby devices without using mobile data. |
| `ios_intro_btn_start_app` | Start sending |
| `ios_intro_known` | Got it |
| `ios_intro_setting_link` | How to install? |
| `ios_click_to_qr` | Scan to download |
| `ios_intro_detail_new_title1` | Step 1: The other party scans the code |
| `ios_intro_detail_title2` | Step 2: The recipient opens the app |
| `ios_intro_detail_title3` | Step 3: Tap the recipient's profile picture |
| `ios_single_tip_title` | iPhone not found? |

### Panel / misc
| Key | Text |
|---|---|
| `my_device` | My device |
| `searching_device` | Searching for nearby devices… |
| `share_panel_title` | Device not found? |
| `ios_tips_hint` | Quick guide |
| `oplus_share_panel_title` | Turn on sharing |
| `cannot_send` | Unable to send a zero-byte file |
| `cancel` | Cancel |
| `hint_transfer_big_file_wlan_disconnect` | Wi-Fi temporarily disconnected to enable fast transfer of large files |

---

### Added 2026-08-04 (Phase A — GAP-1/GAP-2 resolved from the decompile)
| Key | Text | Where |
|---|---|---|
| `ios_intro_title2` | Install "%1$s" on iPhone | strings.xml:282 — install-offer card title (D-OQ6) |
| `ios_intro_content3` | Install the app on the iPhone to share files using the app or by holding the iPhone near another device. | strings.xml:264 — install-offer "why" line |
| `color_runtime_storage_permission_description` | Save the files you receive. | strings.xml — receive save subtitle (D-OQ4/D-OQ6) |
| `clip_tap_again_hint` (COINED) | Hold near the other device to send | D-OQ1 — no O+ source string for the NFC tap-2 gesture; O+-styled. |
| `clip_choose_photos` (COINED) | Choose photos | clip photo-picker — O+ picks files in the host app, no in-clip copy. |
| `clip_photos_selected` (COINED) | %1$s selected | clip picker count. |
| `clip_try_again` (COINED) | Try again | clip send retry — no O+ equivalent. |

- **GAP-1:** `TipsTitleStyle` = **14sp** (`tip_title_text_size`, dimens.xml:2240, colour
  `share_app_text_color`, styles.xml:7543-7546) is a DISTINCT style from `TipsHintStyle` (12sp
  `share_tip_text_size`) — not a conflict. Token `OShareFont.tipTitle` added.

## 5. Mapping to ClipDrop's iOS targets
The App Clip's send screen and the full app's send screen both use §1 + §2. The iPhone is the
sender, so the tile in §2 represents the **Android receiver**, and the §4 state machine drives
`oshare_user_status` under it:

`Pending` → `Connecting…` → `%1$s received` (progress ring in §2) → `Canceled` / `Disconnected`.

**Superseded:** the invented cancel/retry/progress UI in commit `96d1b84` (`ClipSendView.swift`).
Its *behaviour* (cancel, retry, idle-timer hold, DONE-ack) is kept; its *presentation* is replaced
by this spec.

## 6. Not yet extracted (do before using)
> **SUPERSEDED 2026-08-04:** the device glyphs, `oshare_icon_default_bg` plate, `card_bg`,
> `icon_arrow_back`, `oshare_has_closed`, `tips_icon_ios`/`tips_icon_info`, and both Lottie JSONs ARE
> extracted and present in `ios/SharedUI/Assets.xcassets` + `Animations/` (see OnePlusAssetManifest.md).
> Genuinely still missing: the 135°/28pt subscript-badge drawable (GAP-5) and the intro/QR tokens (GAP-4).
- `res/drawable*/` assets: `icon_arrow_back`, `oshare_has_closed`, `tips_icon_ios`, `tips_icon_info`,
  `card_bg`, the device glyphs, and the `EffectiveAnimationView` (Lottie) JSON for the scan + send
  animations. These are OnePlus assets — decide per-asset whether to reproduce or substitute.
- `ios_intro_title_margin_top`, `ios_intro_content_margin*` (only needed for the intro/QR screens).
- COUI component behaviour (`COUIButton`, `COUICircleProgressBar` easing) — read the COUI lib if a
  motion detail matters. **No physics bounce specs** — tween + easing only (project rule).
