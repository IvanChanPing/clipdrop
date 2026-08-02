# ClipDrop UI Reuse Roadmap

Source rule: ClipDrop's UI is pulled from OnePlus O+ Connect / OnePlus Share, not designed from scratch. The current UX source says this explicitly in `clipdrop/docs/UX_SOURCE.md:1-5`; it also says the App Clip sends and the full app uses the same UI family in `clipdrop/docs/UX_SOURCE.md:10-15`.

## Evidence Read

- ClipDrop UX/spec docs: `clipdrop/docs/UX_SOURCE.md`, `IOS_CHECKLIST.md`, `MAKE_OR_BREAK.md`, `PROTOCOL.md`.
- iOS project and Swift files: `clipdrop/ios/project.yml`; `clipdrop/ios/AppClip/ClipApp.swift`, `ClipSendView.swift`, `DiagLog.swift`, `FileSender.swift`, `HotspotJoiner.swift`, `Invocation.swift`; `clipdrop/ios/Parent/ParentApp.swift`.
- O+ Connect decompile resources: `oneplus_share_fixed/res/layout*`, `res/values/{dimens,styles,colors,strings}.xml`, `res/values-night/colors.xml`, `res/drawable*`, `res/raw*`, `assets/`.
- Code-bound resource selection was checked in smali where XML only had empty `EffectiveAnimationView` or dynamic image views: `oneplus_share_fixed/smali_classes2/com/oplus/oshare/ui/ShareActivity.smali:1738-1786`, `oneplus_share_fixed/smali_classes2/com/oplus/oshare/ui/a.smali:1728-1784`, and `oneplus_share_fixed/smali_classes2/com/oplus/oshare/ui/a.smali:2024-2166`.

## A. Asset Inventory

Budget facts:

- App Clip uncompressed budget: 15 MB = 15,728,640 bytes, from `clipdrop/docs/MAKE_OR_BREAK.md:27`.
- Candidate O+ UI asset subset below, including all `oshare_icon_*` glyphs, named panel/tip assets, dark-mode overrides found under `res/drawable-night/`, raw Lottie JSON, and both `.upk` card packages: 543,781 bytes. That is 3.46% of the 15 MB limit before iOS conversion overhead and before any runtime dependency such as `lottie-ios`.
- The current iOS project has no asset catalog yet; `clipdrop/ios` contains `AppClip/` and `Parent/` source trees only, plus project/config files, from the file inventory under `clipdrop/ios/`.

### Share Panel Assets

| Asset | Size | Format | Referenced by | iOS reuse | Conversion / note |
|---|---:|---|---|---|---|
| `oneplus_share_fixed/res/drawable/icon_arrow_back.xml` | 494 | Android vector XML | `share_back_arrow` in `res/layout/share.xml:5`; public ID in `res/values/public.xml:7661` | Convert | Convert vector XML to SVG/PDF asset or SwiftUI `Shape`; preserve 24 dp viewport and `autoMirrored`. |
| `oneplus_share_fixed/res/drawable/oshare_has_closed.xml` | 6,465 | Android vector XML | `iv_closed` in `res/layout/share.xml:25` | Convert | Convert vector XML to SVG/PDF asset; display at 161 x 115 pt equivalent from `scan_width/height` in `res/values/dimens.xml:2087-2089`. |
| `oneplus_share_fixed/res/drawable-night/oshare_has_closed.xml` | 6,465 | Android vector XML | Dark override for same resource name | Convert | Include if the closed-state art differs under iOS dark mode. |
| `oneplus_share_fixed/res/raw/device_not_found.json` | 6,785 | Lottie JSON | `ShareActivity` sets `0x7f10000e` on `animation_view` in `ShareActivity.smali:1773-1780`; public ID maps to `device_not_found` in `res/values/public.xml:9251` | Reuse via Lottie | Bundle JSON and render with `lottie-ios`; keep looping/repeat behavior from `ShareActivity.smali:1785-1786`. |
| `oneplus_share_fixed/res/raw/device_not_found_pad.json` | 6,774 | Lottie JSON | Pad branch sets `0x7f10000f` in `ShareActivity.smali:1757-1766`; public ID maps in `res/values/public.xml:9252` | Optional convert/reuse | Not required for iPhone portrait send unless iPad-specific App Clip layout is added. |

The `share.xml` state/layout facts are direct XML: title bar and back arrow at `oneplus_share_fixed/res/layout/share.xml:4-8`, fixed content and three states at `res/layout/share.xml:13-31`, and tips stubs at `res/layout/share.xml:34-41`.

### Device Tile Assets

| Asset | Size | Format | Referenced by | iOS reuse | Conversion / note |
|---|---:|---|---|---|---|
| `oneplus_share_fixed/res/raw/anim_send_complete.json` | 1,482 | Lottie JSON | Non-iOS branch in `DeviceAdapter.kt` smali sets `0x7f100008` in `a.smali:1770-1784`; public ID in `res/values/public.xml:9245` | Reuse via Lottie | Bundle JSON and render with `lottie-ios` in the tile overlay. |
| `oneplus_share_fixed/res/raw/anim_send_complete_for_ios.json` | 1,498 | Lottie JSON | iOS branch sets `0x7f100009` in `a.smali:1745-1762`; public ID in `res/values/public.xml:9246` | Reuse via Lottie | Preferred for ClipDrop because ClipDrop sends from iPhone. |
| `oneplus_share_fixed/res/drawable/user_pic_mask.xml` | 287 | Android shape XML | `a.smali:2062-2075` sets public ID `0x7f080419`; public name is `user_pic_mask` in `res/values/public.xml:7841` | Rebuild | SwiftUI `Circle().fill(.black)` mask/plate; exact XML is a black oval sized from `device_icon_anim_*`, `user_pic_mask.xml:1-6`. |
| `oneplus_share_fixed/res/drawable/icon_mobile.xml` | 1,379 | Android vector XML | Default subscript glyph: `a.smali:2123-2130`, public name in `res/values/public.xml:7668` | Convert | Convert to SVG/PDF asset. |
| `oneplus_share_fixed/res/drawable-night/icon_mobile.xml` | 1,379 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/icon_pad.xml` | 1,379 | Android vector XML | Device type 2 subscript: `a.smali:2150-2166`, public name in `res/values/public.xml:7670` | Convert | Convert to SVG/PDF asset. |
| `oneplus_share_fixed/res/drawable-night/icon_pad.xml` | 1,379 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/icon_macbook.xml` | 1,546 | Android vector XML | Device type 3 subscript: `a.smali:2141-2148`, public name in `res/values/public.xml:7667` | Convert | Convert to SVG/PDF asset. |
| `oneplus_share_fixed/res/drawable-night/icon_macbook.xml` | 1,544 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/icon_imac.xml` | 1,419 | Android vector XML | Device type 4 subscript: `a.smali:2132-2139`, public name in `res/values/public.xml:7662` | Convert | Convert to SVG/PDF asset. |
| `oneplus_share_fixed/res/drawable-night/icon_imac.xml` | 1,325 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |

No separate filename containing `subscript` or `badge` was found under `res/drawable*`. The subscript view is `@id/oshare_device_subscript` in `device_adapter.xml:11`; the code sets it to `icon_mobile`, `icon_pad`, `icon_macbook`, or `icon_imac` in `a.smali:2110-2166`. The holder binds that image view from ID `0x7f090212` in `a$b.smali:203-225`, and public ID/name is in `res/values/public.xml:8484`.

The tile structure is direct XML: progress ring and avatar stack are in `oneplus_share_fixed/res/layout/device_adapter.xml:4-12`; labels are in `device_adapter.xml:13-14`. Exact metrics are in `res/values/dimens.xml:1316-1326`, `2052`, `2107-2108`.

### Full Device Glyph Set

These are the decompiled `oshare_icon_*` foreground/background/vector variants found under `res/drawable/`. They are all Android vector XML and are not directly consumable by iOS asset catalogs without conversion. For the first ClipDrop App Clip, keep only the exact receiver families needed by the Android receiver name/type mapping; the full set is still only 129,870 bytes.

| Path | Size | Format | iOS reuse |
|---|---:|---|---|
| `oneplus_share_fixed/res/drawable/oshare_icon_apple.xml` | 5,093 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_apple_bg.xml` | 394 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_apple_imac.xml` | 3,879 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_apple_macbook.xml` | 4,093 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_apple_pad.xml` | 4,500 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_asus.xml` | 3,231 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_asus_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_asus_pad.xml` | 3,231 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_black_shark.xml` | 2,008 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_black_shark_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_black_shark_pad.xml` | 2,008 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_brandplus.xml` | 1,975 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_brandplus_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_brandplus_pad.xml` | 1,975 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_default.xml` | 809 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_default_bg.xml` | 360 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_hisense.xml` | 4,831 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_hisense_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_hisense_pad.xml` | 4,831 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_lenovo.xml` | 3,505 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_lenovo_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_lenovo_pad.xml` | 3,505 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_meizu.xml` | 3,415 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_meizu_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_meizu_pad.xml` | 3,415 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_mi.xml` | 2,315 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_mi_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_mi_pad.xml` | 2,315 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_motorola.xml` | 3,005 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_motorola_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_motorola_pad.xml` | 3,005 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nio.xml` | 2,428 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nio_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nio_pad.xml` | 2,428 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nubia.xml` | 3,837 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nubia_bg.xml` | 394 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nubia_pad.xml` | 3,837 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nubia_red.xml` | 3,158 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nubia_red_bg.xml` | 394 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_nubia_red_pad.xml` | 3,158 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_oppo.xml` | 5,138 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_oppo_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_oppo_pad.xml` | 5,138 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_realme.xml` | 6,715 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_realme_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_realme_pad.xml` | 6,715 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_rog_eye.xml` | 5,512 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_rog_eye_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_rog_eye_pad.xml` | 5,512 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_samsung.xml` | 4,708 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_samsung_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_samsung_pad.xml` | 4,708 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_t.xml` | 1,828 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_t_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_t_pad.xml` | 1,828 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_vivo.xml` | 3,759 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_vivo_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_vivo_pad.xml` | 3,759 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_zte.xml` | 5,034 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_zte_bg.xml` | 336 | Android vector XML | Convert |
| `oneplus_share_fixed/res/drawable/oshare_icon_zte_pad.xml` | 5,034 | Android vector XML | Convert |

### iPhone / Tips Screen Assets

| Asset | Size | Format | Referenced by | iOS reuse | Conversion / note |
|---|---:|---|---|---|---|
| `oneplus_share_fixed/res/drawable/card_bg.xml` | 359 | Android shape XML | `view_single_tap_with_apple.xml:2`, `tap_with_ios_recommend_card_view.xml:2`, `layout_with_apple_share.xml:12` | Rebuild | SwiftUI rounded rectangle with `tip_card_bg_radius=8dp` and stroke/solid colors from `card_bg.xml:4-6`, `dimens.xml:2214-2215`, `colors.xml:153-154`, `values-night/colors.xml:5-6`. |
| `oneplus_share_fixed/res/drawable/tips_icon_ios.xml` | 3,060 | Android vector XML | `view_single_tap_with_apple.xml:5`; code also sets ID `0x7f08040d` in `q9/l.smali:2254-2259` | Convert | Convert to SVG/PDF asset; keep 20 x 20 dp from `dimens.xml:2217-2218`. |
| `oneplus_share_fixed/res/drawable-night/tips_icon_ios.xml` | 3,060 | Android vector XML | Dark override for same resource name | Convert | Include only if the iOS design tokens support dark-mode image overrides. |
| `oneplus_share_fixed/res/drawable/tips_icon_info.xml` | 1,006 | Android vector XML | `view_single_tap_with_apple.xml:7`, `tap_with_ios_recommend_card_view.xml:9` | Convert | Convert to SVG/PDF asset. |
| `oneplus_share_fixed/res/drawable-night/tips_icon_info.xml` | 1,006 | Android vector XML | Dark override for same resource name | Convert | Include only if visual diff warrants it. |
| `oneplus_share_fixed/res/drawable/tips_icon_arrow.xml` | 503 | Android vector XML | More icon in `SingleTapWithCardView`, set by `q9/l.smali:2264-2269`; public name in `public.xml:7827` | Convert | Use if retaining the arrow affordance rather than info affordance. |
| `oneplus_share_fixed/res/drawable-night/tips_icon_arrow.xml` | 502 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_icon_share.xml` | 1,523 | Android vector XML | `tap_with_ios_recommend_card_view.xml:6`; public name in `public.xml:7831` | Convert | Needed for the non-iOS quick guide card. |
| `oneplus_share_fixed/res/drawable-night/tips_icon_share.xml` | 1,547 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_icon_nfc.xml` | 1,602 | Android vector XML | Code sets ID `0x7f08040e` in `q9/l.smali:1350-1355`; public name in `public.xml:7830` | Convert | Only needed if NFC help card ships in the clip. |
| `oneplus_share_fixed/res/drawable-night/tips_icon_nfc.xml` | 1,626 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/ios_single_tip_sample.xml` | 3,392 | Android vector XML | `layout_with_apple_share.xml:19`, `tap_with_ios_share_tips_layout.xml:18` | Convert | Use for expanded iOS tip illustration; not needed for the 48 dp single-line card. |
| `oneplus_share_fixed/res/drawable-night/ios_single_tip_sample.xml` | 3,392 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/ios_single_tips_sample_pad.xml` | 11,529 | Android vector XML | Pad variant found in drawable inventory | Convert | Only for iPad-specific guide UI. |
| `oneplus_share_fixed/res/drawable-night/ios_single_tips_sample_pad.xml` | 10,847 | Android vector XML | Dark pad variant | Convert | Only for iPad-specific guide UI. |
| `oneplus_share_fixed/res/drawable/tips_sample_ios.xml` | 15,558 | Android vector XML | Public name in `public.xml:7834`, code assigns `0x7f080412` in `q9/l.smali:3672-3682` | Convert | Optional expanded guide art. |
| `oneplus_share_fixed/res/drawable-night/tips_sample_ios.xml` | 15,543 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_sample_ios_single.xml` | 15,480 | Android vector XML | Public name in `public.xml:7835`, code assigns `0x7f080413` in `q9/l.smali:4498-4503` | Convert | Optional expanded guide art. |
| `oneplus_share_fixed/res/drawable-night/tips_sample_ios_single.xml` | 15,514 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_sample_share.xml` | 6,208 | Android vector XML | `tap_with_ios_recommend_card_view.xml:11`; public name in `public.xml:7837` | Convert | Optional share-guide sample art. |
| `oneplus_share_fixed/res/drawable-night/tips_sample_share.xml` | 6,208 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_sample_nfc.xml` | 3,560 | Android vector XML | Code assigns `0x7f080414` in `q9/l.smali:1350-1365`; public name in `public.xml:7836` | Convert | Optional NFC-guide sample art. |
| `oneplus_share_fixed/res/drawable-night/tips_sample_nfc.xml` | 3,560 | Android vector XML | Dark override for same resource name | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_pad_share.xml` | 11,190 | Android vector XML | Public name in `public.xml:7833`; code assigns `0x7f080411` in `q9/l.smali:1873-1878` | Convert | Optional pad guide art. |
| `oneplus_share_fixed/res/drawable-night/tips_pad_share.xml` | 13,372 | Android vector XML | Dark pad guide art | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_pad_nfc.xml` | 11,804 | Android vector XML | Public name in `public.xml:7832`; code assigns `0x7f080410` in `q9/l.smali:2139-2154` | Convert | Optional pad NFC guide art. |
| `oneplus_share_fixed/res/drawable-night/tips_pad_nfc.xml` | 10,888 | Android vector XML | Dark pad NFC guide art | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/drawable/tips_single_pad_share.xml` | 11,018 | Android vector XML | Public name in `public.xml:7838`; used by `recommend_single_card_view.xml:8` | Convert | Optional single-card pad sample. |
| `oneplus_share_fixed/res/drawable-night/tips_single_pad_share.xml` | 10,868 | Android vector XML | Dark single-card pad sample | Convert | Optional dark-mode override. |
| `oneplus_share_fixed/res/raw/anim_ios_tips.json` | 97,189 | Lottie JSON | Public name in `res/values/public.xml:9243` | Optional via Lottie | Not referenced by the base share panel XML; include only if implementing the full iOS help animation. |
| `oneplus_share_fixed/res/drawable/app_ios_version_icon.png` | 4,391 | PNG | Found in drawable inventory; not referenced by the layouts read above | Direct | Do not ship until a referencing screen is implemented. |
| `oneplus_share_fixed/res/drawable/ios_app_icon.png` | 3,698 | PNG | Public name in `res/values/public.xml:7671`; not referenced by the layouts read above | Direct | Candidate only; legal review first. |

### UPK / Seedling Card Packages

| Asset | Size | Format | Contents | iOS reuse | Conversion / note |
|---|---:|---|---|---|---|
| `oneplus_share_fixed/assets/OShareSending2.0.upk` | 21,470 | ZIP/APK-like UPK | Contains `assets/lottie/{success,success_capsule,fail,fail_capsule}.json`, SVG logos/process art, `pages/index.json`, config, and signature files | Extract only | iOS cannot render Pantanal/Seedling templates directly. Extract Lottie/SVG if the send card look is required; rebuild container in SwiftUI. |
| `oneplus_share_fixed/assets/OShareConfirm2.0.upk` | 21,612 | ZIP/APK-like UPK | Contains cancel/download SVG, same success/fail Lottie set, `pages/index.json`, config, and signature files | Extract only | Receive/confirm card is not on the App Clip send path, but can inform full app receive UI later. |

## B. Reuse vs Rebuild Table

| UX element from `UX_SOURCE.md` | Evidence | Decision | iOS equivalent | Why |
|---|---|---|---|---|
| Share panel root / vertical regions | `UX_SOURCE.md:19-21`; `share.xml:2-13`, `34-41` | Must reimplement | `OSharePanelView` SwiftUI layout | Android `RelativeLayout`, `ShareScrollView`, `FrameLayout`, and `ViewStub` have no iOS equivalent, but exact structure/metrics are reusable. |
| Title bar background and spacing | `share.xml:4`; `dimens.xml:111`, `1340`, `2245`; `colors.xml:1200`; `values-night/colors.xml:395` | Rebuild with exact tokens | SwiftUI `HStack` | Background and padding are metrics/colors, not assets. |
| Back arrow | `share.xml:5`; `icon_arrow_back.xml` | Convert | Asset catalog PDF/SVG or SwiftUI shape | Real OnePlus vector exists; do not use SF Symbol unless the user rejects the asset. |
| App name / local device subtitle | `share.xml:7-8`; `styles.xml:4700-4709`; strings in `strings.xml:36`, `284` | Rebuild text with exact copy/style | SwiftUI `Text` | Text rendering must be native, but copy, sizes, weights, colors are from O+ resources. |
| Device list state | `share.xml:14-22`; labels in `strings.xml:452`, `287` | Must reimplement | SwiftUI sectioned horizontal/vertical list | `COUIRecyclerView` cannot be reused. Reuse metrics/copy/device tile assets. |
| Searching empty state | `share.xml:29-31`; `ShareActivity.smali:1738-1786`; raw JSON sizes above | Convert/reuse animation | `LottieView` wrapper using `lottie-ios` | `EffectiveAnimationView` is Android-only; JSON is reusable. |
| Sharing-off state | `share.xml:24-27`; `oshare_has_closed.xml`; `strings.xml:454` | Convert + rebuild button | SVG/PDF asset + SwiftUI button | COUI button style must be approximated with exact OnePlus colors/metrics unless COUI internals are separately ported. |
| Tips title row | `share.xml:35-37`; `styles.xml:7537-7541`; strings `579`, `304` | Rebuild | SwiftUI `HStack` | Text/spacing/colors reused, container rebuilt. |
| `view_single_tap_with_apple` card | `view_single_tap_with_apple.xml:2-7`; `card_bg.xml:4-6` | Convert + rebuild | SwiftUI rounded row with converted icons | Exact files exist; Android constraint layout and custom card view do not. |
| Expanded Apple guide cards | `layout_with_apple_share.xml:4-19`; `tap_with_ios_share_tips_layout.xml:4-19` | Convert assets, rebuild container | SwiftUI cards | Use only if product scope includes quick guide; App Clip size can handle assets but UX should stay focused. |
| Device tile ring | `device_adapter.xml:4-5`; `dimens.xml:2052`; `colors.xml:139` | Must reimplement | SwiftUI `Circle().trim(...).stroke(...)` | `COUICircleProgressBar` is Android-only. |
| Device avatar plate / glyph | `device_adapter.xml:6-9`; `a.smali:2024-2075`; `oshare_icon_*` inventory | Convert | Asset catalog vector/PDF layered in SwiftUI | Real glyph vectors exist; native SwiftUI stacks reproduce layering. |
| Send-complete check | `device_adapter.xml:9`; `a.smali:1728-1784`; raw JSON above | Reuse via Lottie | `LottieView` overlay | JSON is small; prefer `anim_send_complete_for_ios.json` for iPhone branch. |
| Subscript glyph | `device_adapter.xml:11`; `a.smali:2110-2166`; `public.xml:7662`, `7667`, `7668`, `7670` | Convert | Asset catalog vector/PDF positioned by polar offset | No named badge asset found; glyphs are code-selected device-type icons. |
| Device name/status text | `device_adapter.xml:13-14`; `dimens.xml:1322-1323`, `2107-2108`; state strings in `UX_SOURCE.md:101-112` | Rebuild text | SwiftUI `Text` | Native text, exact copy/style. |
| iOS QR dialog | `ios_qr_dialog.xml:2-7`; `dimens.xml:1361-1370`, `2205`; styles `4574-4588` | Must reimplement | SwiftUI scroll view + generated QR image | `ImageView` sample has no static `src`; QR is runtime generated. |
| Existing ClipDrop send controls | `ClipSendView.swift:33-80`; superseded by `UX_SOURCE.md:165-167` | Replace presentation only | O+ panel/tile state machine | Keep behavior and protocol wiring; remove invented visible controls where O+ panel covers them. |

## C. Ordered Build Steps

These are roadmap steps only. Do not write app code in this phase.

1. Create a shared UI source group.
   - Edit `clipdrop/ios/project.yml`.
   - Current state: parent target uses `sources: [Parent]` at `project.yml:17`, clip uses `sources: [AppClip]` at `project.yml:32`, spike uses `sources: [AppClip]` at `project.yml:44`.
   - Roadmap edit: add `SharedUI` to `ClipDrop`, `ClipDropClip`, and `ClipDropSpike` sources so both full app and App Clip compile the same O+ UI module. Keep `@main` files in `Parent/ParentApp.swift:5-15` and `AppClip/ClipApp.swift:13-49` out of `SharedUI`.
   - Verification: `cd ios && xcodegen generate`; CI already runs this in `.github/workflows/ios-build.yml:16-17`.

2. Add an asset catalog and provenance manifest.
   - Create `clipdrop/ios/SharedUI/Assets.xcassets` and `clipdrop/ios/SharedUI/OnePlusAssetManifest.md` or equivalent provenance file inside the iOS tree.
   - Convert Android vector XML assets above to single-scale PDF or SVG-backed image sets. Keep Lottie JSON as data resources if `lottie-ios` is approved.
   - Do not copy the full decompiled `res/` tree into the clip. Copy only the selected assets, preserving original path references in the manifest.
   - Verification: `find ios/SharedUI/Assets.xcassets -type f` lists only selected assets; total copied byte count remains below the budget target before CI.

3. Add optional Lottie dependency only after measuring.
   - Needed for `device_not_found.json` and `anim_send_complete_for_ios.json`.
   - Roadmap choice: either vendor only the required renderer dependency or replace Lottie with a static first frame only if the user rejects dependency size. Replacing with a hand-drawn animation would violate the reuse rule unless explicitly approved.
   - Verification: build unsigned and inspect App Clip product size; budget is required by `IOS_CHECKLIST.md:45-46` and `MAKE_OR_BREAK.md:27`.

4. Build the shared O+ design tokens.
   - Create `clipdrop/ios/SharedUI/OShareTokens.swift` with constants copied from `res/values/dimens.xml`, `styles.xml`, `colors.xml`, and `values-night/colors.xml`.
   - Source lines: core panel dimensions at `dimens.xml:111`, `1340-1341`, `2087-2103`, `2205-2245`; styles at `styles.xml:4574-4588`, `4695-4709`, `7531-7548`; colors at `colors.xml:139-154`, `1200`, `1412`, `1679-1680`, `1720`, `1726`, and night colors at `values-night/colors.xml:5-6`, `395`, `439`, `448`.
   - Verification: unsigned CI compile catches Swift syntax; visual verification waits for Mac/iPhone or simulator screenshot.

5. Build the device tile module.
   - Create `clipdrop/ios/SharedUI/OShareDeviceTile.swift`.
   - Inputs: receiver display name, receiver type, transfer state, byte progress, completion flag.
   - Reuse: converted `oshare_icon_*` foreground/background assets, subscript glyphs `icon_mobile`, `icon_pad`, `icon_macbook`, `icon_imac`, and `anim_send_complete_for_ios.json`.
   - Reimplement: `COUICircleProgressBar` as SwiftUI circle stroke; 135 degree subscript placement with 28 pt radius from `device_adapter.xml:11` and `dimens.xml:1324-1326`.
   - Verification: unit-preview compile on CI; later screenshot compare against `device_adapter.xml:4-14` metrics.

6. Build the share panel module.
   - Create `clipdrop/ios/SharedUI/OSharePanel.swift`.
   - Implement title bar, content state switch, device-list sections, searching state, closed state, and tips container from `share.xml:4-41`.
   - Reuse: `icon_arrow_back`, `oshare_has_closed`, `device_not_found.json`, exact copy from `strings.xml:36`, `452`, `550`, `579`, `304`, and `284`.
   - Reimplement: `ShareScrollView`, `ViewStub`, `COUIRecyclerView`, `COUIButton` as SwiftUI containers/control styles with exact metrics.
   - Verification: unsigned CI compile; screenshot check on Mac/simulator for layout overflow; no device networking needed.

7. Build the Apple tips / QR screens only to the depth needed by the send flow.
   - Create `clipdrop/ios/SharedUI/OShareTips.swift` and `OShareQRIntro.swift` only if the clip exposes quick guide or QR intro.
   - Reuse `view_single_tap_with_apple.xml:2-7` assets first: `card_bg`, `tips_icon_ios`, `tips_icon_info`.
   - Use expanded `layout_with_apple_share.xml:4-19` and `tap_with_ios_share_tips_layout.xml:4-19` only after the main send panel is complete.
   - Verification: CI compile plus screenshot on Mac/simulator.

8. Wire `ClipSendView` presentation to the O+ panel, preserving existing protocol behavior.
   - Current behavior source: `ClipSendView.swift:87-190` stages photos, joins hotspot via `HotspotJoiner`, connects `FileSender`, sends frames, and updates progress; `FileSender.swift:83-100` sends `HI:<code>`, META/raw data, DONE, and waits for replies per `PROTOCOL.md:20-44`.
   - Roadmap edit: keep send behavior, but replace visible invented controls in `ClipSendView.swift:33-80` with O+ panel state: idle/searching, pending, connecting, percent received/sent, canceled, disconnected.
   - Copy state strings from `strings.xml:255`, `257`, `239`, `350-351`, `469`, `126` and from `UX_SOURCE.md:101-112`.
   - Verification: existing protocol tests remain command-level only; true click-path and transfer still require device test from `MAKE_OR_BREAK.md:60-73`.

9. Update parent app to share the same UI family without sending.
   - Current parent is a 15-line placeholder in `ParentApp.swift:5-15`; `UX_SOURCE.md:13-15` says it is a real deliverable.
   - Roadmap edit: parent can show the same O+ share/receive family shell and installed-app receive messaging, but the App Clip remains the sender.
   - Verification: `.github/workflows/ios-build.yml:23-27` builds the parent app plus clip embed unsigned.

10. Run CI and size checks.
   - CI commands are already defined: App Clip unsigned build in `.github/workflows/ios-build.yml:18-22`; parent unsigned build in `.github/workflows/ios-build.yml:23-27`.
   - Add a later CI step to print uncompressed App Clip product size after assets/dependencies land.
   - Do not claim end-to-end success from CI. CI proves compile only.

## D. Risks and Mac/iPhone Gaps

- Legal/provenance risk: all copied art from `oneplus_share_fixed/` is OnePlus artwork. The user must decide asset-by-asset whether to copy verbatim, trace/convert, or substitute.
- Lottie dependency size risk: JSON assets are tiny, but `lottie-ios` size must be measured in an actual Xcode build. The 326,290 byte asset total does not include dependency code.
- Visual fidelity risk: Android vector XML to iOS PDF/SVG conversion can change fills, stroke caps, clipping, and viewport scaling. Needs screenshot comparison on Mac/simulator.
- COUI behavior risk: `COUIButton`, `COUICircleProgressBar`, `COUIRecyclerView`, `ShareScrollView`, and `EffectiveAnimationView` are Android widgets. They cannot be reused on iOS; only their resources and measured output can be ported.
- Device-test gaps: App Clip card invocation, PhotosPicker, hotspot join, route pinning, TCP send, and real foreground transfer are device-gated by `MAKE_OR_BREAK.md:60-73`.
- App Clip size gap: only the `.ipa`/product size from Xcode can close the 15 MB check; `IOS_CHECKLIST.md:45-46` calls this out.
- Current visible UI is known to be superseded: `UX_SOURCE.md:165-167` says the invented `ClipSendView.swift` presentation is replaced while behavior is kept.

## E. Legal / Provenance Flag

The following roadmap steps copy or convert OnePlus proprietary artwork verbatim:

- Step 2: copying/converting `icon_arrow_back`, `oshare_has_closed`, `tips_icon_ios`, `tips_icon_info`, `tips_icon_arrow`, `tips_icon_share`, `tips_icon_nfc`, `icon_mobile`, `icon_pad`, `icon_macbook`, `icon_imac`, `user_pic_mask`, and selected `oshare_icon_*` vectors from `oneplus_share_fixed/res/drawable/`.
- Step 3: copying `device_not_found.json`, `anim_send_complete.json`, `anim_send_complete_for_ios.json`, and optionally `anim_ios_tips.json` from `oneplus_share_fixed/res/raw/`.
- Step 7: copying expanded guide illustration vectors such as `ios_single_tip_sample.xml`, `tips_sample_ios.xml`, and `tips_sample_ios_single.xml`.
- Optional UPK extraction: copying Lottie/SVG contents from `oneplus_share_fixed/assets/OShareSending2.0.upk` or `OShareConfirm2.0.upk`.

This roadmap does not decide whether those assets may ship. It identifies exactly where verbatim OnePlus artwork would be copied so the user can make the per-asset decision.
