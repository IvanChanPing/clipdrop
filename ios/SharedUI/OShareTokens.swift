// OShareTokens.swift — ClipDrop SharedUI (Phase 1, docs/ROADMAP.md step 8)
//
// WHAT: the O+ Connect design tokens — every colour, dimension and text style the ClipDrop
// UI is allowed to use. HARD RULE (docs/UX_SOURCE.md): every value here was read out of the
// OnePlus O+ Connect decompile at /root/agent-work/projects/oneplus_share_fixed/res/ —
// nothing invented. Each constant cites its source resource (file + resource name).
// Android dp/sp map 1:1 to iOS pt.
//
// USED BY: OShareStrings.swift copy is styled with OShareFont; the Phase-1b views
// (OSharePanelView, OShareDeviceTile, …) consume OShareColor/OShareDim.
// STATUS: compile-only until macOS CI runs; visual parity is device/simulator-gated.

import SwiftUI
import UIKit

/// Android colour resources are #AARRGGBB literals.
private func argb(_ v: UInt32) -> UIColor {
    UIColor(red: CGFloat((v >> 16) & 0xff) / 255.0,
            green: CGFloat((v >> 8) & 0xff) / 255.0,
            blue: CGFloat(v & 0xff) / 255.0,
            alpha: CGFloat((v >> 24) & 0xff) / 255.0)
}

/// Light/dark dynamic colour, mirroring Android `values/` vs `values-night/` qualifiers.
private func dyn(light: UInt32, dark: UInt32) -> Color {
    Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? argb(dark) : argb(light) })
}

private func fixed(_ v: UInt32) -> Color { Color(uiColor: argb(v)) }

/// O+ Connect colours. Sources: res/values/colors.xml and res/values-night/colors.xml
/// of the oneplus_share_fixed decompile (line numbers from the 2026-08-03 read).
public enum OShareColor {
    /// `share_app_text_color` #d9000000 — colors.xml:1679. Panel title. No values-night override, but
    /// AppTheme sets android:forceDarkAllowed=true (styles.xml:204) so Android auto-inverts it in dark;
    /// the iOS equivalent is the inverted white-alpha dark value.
    public static let shareAppText = dyn(light: 0xd900_0000, dark: 0xd9ff_ffff)
    /// `help_usage_color` — colors.xml:1412 #8c000000 / values-night/colors.xml:439 #73ffffff.
    /// Subtitle (`@id/local_device_name`) + tips hint text.
    public static let helpUsage = dyn(light: 0x8c00_0000, dark: 0x73ff_ffff)
    /// `share_title_color` #8c000000 — colors.xml:1680. Section labels. force-dark-inverted in dark
    /// (AppTheme forceDarkAllowed=true, styles.xml:204).
    public static let shareTitle = dyn(light: 0x8c00_0000, dark: 0x8cff_ffff)
    /// `tips_click_color` — colors.xml:1720 #ff0066ff / values-night/colors.xml:448 #ff5c9dff.
    /// The tappable "Quick guide" link.
    public static let tipsClick = dyn(light: 0xff00_66ff, dark: 0xff5c_9dff)
    /// `background_progress_color` #2c000000 — colors.xml:139. Progress-ring track; force-dark-inverted
    /// in dark (AppTheme forceDarkAllowed=true).
    public static let backgroundProgress = dyn(light: 0x2c00_0000, dark: 0x2cff_ffff)
    /// `coui_popup_list_background_color_no_blur` — colors.xml:1200 #ffffffff /
    /// values-night/colors.xml:395 #ff1e1e1e. Title-bar background (`@id/title_bar`, res/layout/share.xml).
    public static let titleBarBackground = dyn(light: 0xffff_ffff, dark: 0xff1e_1e1e)
    /// `card_solid_color` — colors.xml:153 #fffafafa / values-night/colors.xml:5 #ff2e2e2e.
    /// Fill of the tip card (res/drawable/card_bg.xml `<solid>`).
    public static let cardSolid = dyn(light: 0xfffa_fafa, dark: 0xff2e_2e2e)
    /// `card_stroke_color` — colors.xml:154 #1f000000 / values-night/colors.xml:6 #33ffffff.
    /// Border of the tip card (res/drawable/card_bg.xml `<stroke>`).
    public static let cardStroke = dyn(light: 0x1f00_0000, dark: 0x33ff_ffff)
    /// `#000000` textColor of `@id/oshare_user_name` / `@id/oshare_user_status` (device_adapter.xml).
    /// force-dark-inverted in dark (AppTheme forceDarkAllowed=true).
    public static let deviceLabelText = dyn(light: 0xff00_0000, dark: 0xffff_ffff)
    /// O+ accent = couiBlueTintControlNormal (the colorful button reads drawableColor
    /// ?couiColorContainerTheme, which the default Blue overlay maps to this) — colors.xml:208 #ff006aff /
    /// values-night/colors.xml:37 #ff1875f5. The O+ accent + colorful-button fill.
    public static let primary = dyn(light: 0xff00_6aff, dark: 0xff18_75f5)
    /// coui_btn_default_text_normal_color #ffffffff — text on the colorful button.
    public static let onPrimary = fixed(0xffff_ffff)
    /// buttonGray — neutral gray fill for the .gray button (Receive). COINED (no O+ gray-button token;
    /// user asked for a gray Receive button). ~systemGray5 light / systemGray5-dark.
    public static let buttonGray = dyn(light: 0xffe5_e5ea, dark: 0xff3a_3a3c)
    /// `coui_color_label_primary` #e6000000 — colors.xml:920 / _dark #e6ffffff (colors.xml:921).
    /// The borderless (secondary) button's label — Widget.COUI.Button.Large.Borderless text is
    /// ?couiColorLabelPrimary (color/coui_btn_secondary_text_color.xml), i.e. black/white, NOT the blue.
    public static let labelPrimary = dyn(light: 0xe600_0000, dark: 0xe6ff_ffff)
    /// Borderless-button disabled label: couiBtnSecondaryTextColorDisable — GrayOpacity26 #42000000
    /// (colors.xml:35) light / #28ffffff dark (coui_btn_secondary_text_color_disable_dark, colors.xml:619).
    public static let labelPrimaryDisabled = dyn(light: 0x4200_0000, dark: 0x28ff_ffff)
    /// `coui_color_surface` #ffffffff — colors.xml:1067 / _dark #ff1e1e1e (colors.xml:1068).
    /// The COUI alert-dialog surface (receive-ack dialog background).
    public static let dialogSurface = dyn(light: 0xffff_ffff, dark: 0xff1e_1e1e)
    /// `coui_alert_dialog_content_text_color` #ff000000 — colors.xml:553 / _dark #ffffffff (colors.xml:554).
    public static let dialogContentText = dyn(light: 0xff00_0000, dark: 0xffff_ffff)
    // — O+ send-flow radar/pair colours (from the REAL O+ Connect iOS screenshots, 2026-08-05).
    //   Sampled from the screenshots, not the Android decompile (that flow is web UI) — flagged.
    /// radarRing — soft grey concentric plate behind the device picker + the connecting halo.
    public static let radarRing = dyn(light: 0x1400_0000, dark: 0x14ff_ffff)
    /// radarSelfFill — light grey circle for THIS iPhone (picker centre / left device of the pair).
    public static let radarSelfFill = dyn(light: 0xffe8_e8ed, dark: 0xff3a_3a3c)
    /// radarPeerFill — near-black circle for an OPPO-style peer avatar.
    public static let radarPeerFill = dyn(light: 0xff1c_1c1e, dark: 0xff48_484a)
    /// radarPeerAlt — red peer avatar (the O+ shot shows OnePlus 13 in red).
    public static let radarPeerAlt = fixed(0xffd0_2b2b)
}

/// O+ Connect dimensions (pt). Source: res/values/dimens.xml of the decompile
/// (line numbers from the 2026-08-03 read); layout-literal values cite their layout XML.
public enum OShareDim {
    // — Title bar (res/layout/share.xml §1a of docs/UX_SOURCE.md) —
    /// `head_padding` 2dp — dimens.xml:1340. Title-bar paddingTop/Bottom.
    public static let headPadding: CGFloat = 2
    /// `title_right_margin` 16dp — dimens.xml:2245. Title-bar marginRight.
    public static let titleRightMargin: CGFloat = 16
    /// `arrow_back_padding` 12dp — dimens.xml:111. Padding around `icon_arrow_back`.
    public static let arrowBackPadding: CGFloat = 12

    // — Content area (res/layout/share.xml §1b) —
    /// `share_content_height` 222dp — dimens.xml:2093. Fixed height of `@id/share_content`.
    public static let shareContentHeight: CGFloat = 222
    /// `scan_width` 161dp — dimens.xml:2089. Searching/closed-state art width.
    public static let scanWidth: CGFloat = 161
    /// `scan_height` 115dp — dimens.xml:2087.
    public static let scanHeight: CGFloat = 115
    /// `scan_text_margin_top` 16dp — dimens.xml:2088. Gap art → "Searching…" label.
    public static let scanTextMarginTop: CGFloat = 16
    /// `share_margin_left` 30dp — dimens.xml:2097. Section-label leading margin.
    public static let shareMarginLeft: CGFloat = 30
    /// `share_device_list_margin` 16dp — dimens.xml:2095. Device-list left/right margin.
    public static let shareDeviceListMargin: CGFloat = 16
    /// `share_list_margin_title` 8dp — dimens.xml:2096. Gap section label → list.
    public static let shareListMarginTitle: CGFloat = 8
    /// `share_recent_margin_bottom` 24dp — dimens.xml:2099. Below the "My device" block.
    public static let shareRecentMarginBottom: CGFloat = 24
    /// `help_button_width` 220dp — dimens.xml:1341. "Turn on sharing" COUIButton width.
    public static let helpButtonWidth: CGFloat = 220
    /// `share_more_margin_top` 16dp — dimens.xml:2098. Gap message → button in closed state.
    public static let shareMoreMarginTop: CGFloat = 16

    // — Tips container (res/layout/share.xml §1c) —
    /// `tips_container_margin` 16dp — dimens.xml:2241.
    public static let tipsContainerMargin: CGFloat = 16
    /// `tips_container_margin_bottom` 8dp — dimens.xml:2242.
    public static let tipsContainerMarginBottom: CGFloat = 8
    /// `tips_hint_margin` 16dp — dimens.xml:2243. "Device not found?" paddingStart.
    public static let tipsHintMargin: CGFloat = 16
    /// `tips_hint_padding` 8dp — dimens.xml:2244. "Device not found?" paddingTop/Bottom.
    public static let tipsHintPadding: CGFloat = 8

    // — Receive-ack COUI alert dialog (res/layout/receive.xml + AlertDialog.COUI) —
    /// `receive_dialog_image_width`/`_height` 164dp — dimens.xml:2053-2054. Centered thumbnail.
    public static let receiveThumbSize: CGFloat = 164
    /// `receive_dialog_margin_bottom` 24dp — dimens.xml:2055. Gap below the thumbnail.
    public static let receiveThumbMarginBottom: CGFloat = 24
    /// `coui_alert_dialog_bg_radius` 22dp — dimens.xml:179. Alert-dialog corner radius.
    public static let dialogCornerRadius: CGFloat = 22

    // — Tip card (res/layout/view_single_tap_with_apple.xml + res/drawable/card_bg.xml) —
    /// `tip_card_padding` 12dp — dimens.xml:2221.
    public static let tipCardPadding: CGFloat = 12
    /// `tip_card_bg_radius` 8dp — dimens.xml:2214. card_bg corner radius.
    public static let tipCardCornerRadius: CGFloat = 8
    /// `tip_card_bg_stroke_width` 0.33000004dp — dimens.xml:2215. card_bg border width.
    public static let tipCardStrokeWidth: CGFloat = 0.33000004
    /// `tip_card_icon_width` / `tip_card_icon_height` 20dp — dimens.xml:2217-2218.
    /// tips_icon_ios / tips_icon_info render size.
    public static let tipCardIconSize: CGFloat = 20

    // — Device tile (res/layout/device_adapter.xml §2 of docs/UX_SOURCE.md) —
    /// `progress_circle_width` 62dp — dimens.xml:2052. COUICircleProgressBar square.
    public static let progressCircleWidth: CGFloat = 62
    /// `device_icon_width` / `device_icon_height` 64dp — dimens.xml:1321/1319. Avatar plate.
    public static let deviceIconWidth: CGFloat = 64
    /// `device_icon_padding` 6dp — dimens.xml:1320. Avatar bg/fg padding.
    public static let deviceIconPadding: CGFloat = 6
    /// `device_icon_anim_width` / `device_icon_anim_height` 20dp — dimens.xml:1318/1316.
    /// The send-complete animation overlay.
    public static let deviceIconAnimWidth: CGFloat = 20
    /// `device_icon_anim_margin` 20dp — dimens.xml:1317.
    public static let deviceIconAnimMargin: CGFloat = 20
    /// `device_subscript_radius` 28dp — dimens.xml:1325. Badge orbit radius around the avatar.
    public static let deviceSubscriptRadius: CGFloat = 28
    /// Badge angle 135° — literal on `@id/oshare_device_subscript` in res/layout/device_adapter.xml
    /// (docs/UX_SOURCE.md §2).
    public static let deviceSubscriptAngleDegrees: Double = 135
    /// `device_name_margin_top` 2dp — dimens.xml:1322.
    public static let deviceNameMarginTop: CGFloat = 2
    /// `device_name_max_width` 70dp — dimens.xml:1323. Name/status label width cap.
    public static let deviceNameMaxWidth: CGFloat = 70
    /// `status_margin_bottom` 10dp — dimens.xml:2107.
    public static let statusMarginBottom: CGFloat = 10

    // — COUI colorful button (couiButtonColorfulDefaultStyle -> Widget.COUI.Button.Large) —
    /// coui_btn_large_height_min 44dp — dimens.xml:317.
    public static let buttonHeight: CGFloat = 44
    /// coui_btn_drawable_radius_large 21.5dp — dimens.xml:311 (pill on a 44dp button).
    public static let buttonRadius: CGFloat = 21.5
    /// coui_btn_padding_horizontal 12dp — dimens.xml:319.
    public static let buttonHPadding: CGFloat = 12
}

/// O+ Connect text styles. Sizes from res/values/dimens.xml; weight `sans-serif-medium`
/// from res/values/styles.xml (OSharePannelTitleStyle / OShareContentTitleStyle,
/// docs/UX_SOURCE.md §1). Android sp maps to pt at 1x.
public enum OShareFont {
    /// OSharePannelTitleStyle — `share_title_size` 18sp (dimens.xml:2103), sans-serif-medium.
    public static let panelTitle = Font.system(size: 18, weight: .medium)
    /// OSharePannelSubtitleStyle — `share_subtitle_size` 14sp (dimens.xml:2101), regular.
    public static let panelSubtitle = Font.system(size: 14)
    /// OShareContentTitleStyle — `share_scanning_text_size` 16sp (dimens.xml:2100), sans-serif-medium.
    public static let contentTitle = Font.system(size: 16, weight: .medium)
    /// TipsHintStyle — `share_tip_text_size` 12sp (dimens.xml:2102), regular. The "Device not found?" hint.
    public static let tips = Font.system(size: 12)
    /// TipsTitleStyle — `tip_title_text_size` 14sp (dimens.xml:2240), regular; colour `shareAppText`
    /// (styles.xml:7543-7546). Tip-card title ("iPhone not found?"). GAP-1 resolved 2026-08-04:
    /// this is a DISTINCT style from TipsHintStyle (14sp vs 12sp), not a conflict.
    public static let tipTitle = Font.system(size: 14)
    /// Device tile name/status — `status_size` 10sp (dimens.xml:2108), regular.
    public static let status = Font.system(size: 10)
    /// couiButtonColorfulDefaultStyle label — coui_btn_text_size 16sp (dimens.xml:324), medium.
    public static let button = Font.system(size: 16, weight: .medium)
    /// `couiTextAppearanceSmallButton` 12sp sans-serif-medium — styles.xml:10540. Device-list section
    /// labels ("My device" / "Other devices"), textAppearance=?couiTextAppearanceSmallButton in share.xml.
    public static let sectionLabel = Font.system(size: 12, weight: .medium)
    /// `ios_intro_title_text_size` 18sp + IntroTitleStyle sans-serif-medium (styles.xml:4582,
    /// dimens.xml:1370). The install/intro card title (ios_intro_title2).
    public static let introTitle = Font.system(size: 18, weight: .medium)
}
