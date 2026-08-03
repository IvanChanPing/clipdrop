# ClipDrop Asset Policy — decision record (ROADMAP step 4)

**Selected policy: `copy-verbatim-for-private-builds`** — decided by the user 2026-08-03
("D1 — OnePlus artwork: APPROVED. I want it using the stuff from o+", `docs/ROADMAP.md`
USER DECISIONS block). ClipDrop reuses the REAL decompiled OnePlus O+ Connect assets from
`/root/agent-work/projects/oneplus_share_fixed/res/` — vectors, Lottie JSON, dimens, colours,
strings. Re-drawing, substituting SF Symbols for an existing O+ asset, or inventing values is
forbidden. Scope: private on-box builds and personal device testing. Shipping these assets
publicly (App Store, public GitHub) remains a separate user/legal decision — re-ask before any
public distribution.

**D2 — animation renderer: Lottie APPROVED** (user, 2026-08-03). Both O+ animations ship as the
real JSON (`device_not_found.json`, `anim_send_complete_for_ios.json` from
`oneplus_share_fixed/res/raw/`), rendered by `lottie-ios` (SPM `https://github.com/airbnb/lottie-spm.git`
from 4.6.1, per the lottie-ios README). The App Clip size impact must be measured and reported at
ROADMAP step 19; do not silently drop an animation to save bytes.

## Affected source assets (from docs/UI_REUSE_ROADMAP.md §A)

Converted into `ios/SharedUI/Assets.xcassets` by `tools/convert_oplus_vector_assets.py`
(provenance + sha256 in `ios/SharedUI/OnePlusAssetManifest.md`):

- `res/drawable/icon_arrow_back.xml`
- `res/drawable/oshare_has_closed.xml` (+ `drawable-night/` override)
- `res/drawable/icon_mobile.xml` (+ night)
- `res/drawable/icon_pad.xml` (+ night)
- `res/drawable/icon_macbook.xml` (+ night)
- `res/drawable/icon_imac.xml` (+ night)
- `res/drawable/oshare_icon_default.xml`
- `res/drawable/oshare_icon_default_bg.xml`
- `res/drawable/card_bg.xml` (shape; colours/radius resolved from `values{,-night}` resources)
- `res/drawable/tips_icon_ios.xml` (+ night)
- `res/drawable/tips_icon_info.xml` (+ night)
- `res/raw/device_not_found.json` (Lottie, D2)
- `res/raw/anim_send_complete_for_ios.json` (Lottie, D2)

Further `oshare_icon_*` brand glyphs (full inventory in `docs/UI_REUSE_ROADMAP.md`) are covered by
the same policy and get added to the converter's asset list + manifest when a screen needs them.
