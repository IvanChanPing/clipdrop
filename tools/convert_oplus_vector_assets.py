#!/usr/bin/env python3
"""Deterministic O+ Connect -> iOS asset pipeline (ClipDrop Phase 1, ROADMAP step 6).

Converts the REAL decompiled OnePlus O+ Connect drawables at
/root/agent-work/projects/oneplus_share_fixed/res/ into the ClipDrop iOS asset
catalog `ios/SharedUI/Assets.xcassets` (PDF imagesets, light + dark variants where
the decompile ships a `drawable-night/` override), copies the approved Lottie JSON
into `ios/SharedUI/Animations/`, and regenerates `ios/SharedUI/OnePlusAssetManifest.md`
with per-source sha256 provenance.

Approved by docs/ASSET_POLICY.md (D1 copy-verbatim-for-private-builds, D2 Lottie).

Behaviour rules:
  * REFUSES to run if any source file is absent (no silent substitution).
  * REFUSES to convert any Android vector feature it has not been written for
    (only the feature set actually present in the 11 approved assets is
    implemented: path fill/stroke attrs, fillType evenOdd, attribute-less
    <group> containing <clip-path>). Anything else raises, so an upstream asset
    change can never be converted silently-wrong.
  * Android vector `pathData` is emitted verbatim (same grammar as SVG path data).
  * PDF rendering is done by rsvg-convert (present on this box at /usr/bin/rsvg-convert).

Usage:
  python3 tools/convert_oplus_vector_assets.py --check   # verify sources + tooling only
  python3 tools/convert_oplus_vector_assets.py           # full conversion + manifest
"""

import argparse
import hashlib
import json
import re
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

A = "{http://schemas.android.com/apk/res/android}"
SRC = Path("/root/agent-work/projects/oneplus_share_fixed/res")
REPO = Path(__file__).resolve().parent.parent
XCASSETS = REPO / "ios/SharedUI/Assets.xcassets"
ANIM_DIR = REPO / "ios/SharedUI/Animations"
MANIFEST = REPO / "ios/SharedUI/OnePlusAssetManifest.md"
SELF_CMD = "python3 tools/convert_oplus_vector_assets.py"

# (asset name, has drawable-night override). Verified 2026-08-03: every listed
# night file exists AND byte-differs from its light twin (cmp -s).
VECTOR_ASSETS = [
    ("icon_arrow_back", False),
    ("oshare_has_closed", True),
    ("icon_mobile", True),
    ("icon_pad", True),
    ("icon_macbook", True),
    ("icon_imac", True),
    ("oshare_icon_default", False),
    ("oshare_icon_default_bg", False),
    ("tips_icon_ios", True),
    ("tips_icon_info", True),
]
# card_bg is an Android <shape> drawable (rounded rect), not a vector; its
# radius/stroke/colours are resource references resolved from values/ files.
SHAPE_ASSETS = ["card_bg"]
# D2 APPROVED: real O+ Lottie JSON, rendered by lottie-ios at runtime.
LOTTIE_ASSETS = ["device_not_found.json", "anim_send_complete_for_ios.json"]

ALLOWED_VECTOR_ATTRS = {"width", "height", "viewportWidth", "viewportHeight", "autoMirrored"}
ALLOWED_PATH_ATTRS = {
    "pathData", "fillColor", "fillAlpha", "fillType",
    "strokeColor", "strokeWidth", "strokeAlpha", "strokeLineCap", "strokeLineJoin",
}


def die(msg: str) -> None:
    print(f"CONVERT-FAIL: {msg}", file=sys.stderr)
    sys.exit(2)


def sha256(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def num(s: str) -> str:
    """'24.0dip' / '24.0' -> '24' ; keeps non-integral values exact-ish."""
    v = float(s.replace("dip", "").replace("dp", ""))
    return f"{v:.10g}"


def android_attrs(el) -> dict:
    out = {}
    for k, v in el.attrib.items():
        if not k.startswith(A):
            die(f"non-android attribute {k!r} in <{el.tag}>")
        out[k[len(A):]] = v
    return out


def split_argb(c: str):
    """Android colour '#AARRGGBB' or '#RRGGBB' -> ('#rrggbb', alpha 0..1)."""
    c = c.strip()
    if not c.startswith("#"):
        die(f"non-literal colour {c!r} (resource refs only supported for card_bg)")
    h = c[1:]
    if len(h) == 8:
        return "#" + h[2:].lower(), int(h[:2], 16) / 255.0
    if len(h) == 6:
        return "#" + h.lower(), 1.0
    die(f"unsupported colour literal {c!r}")


def fmt_opacity(v: float) -> str:
    return f"{v:.6g}"


def path_to_svg(el, clip_rule_only: bool = False) -> str:
    at = android_attrs(el)
    unknown = set(at) - ALLOWED_PATH_ATTRS
    if unknown:
        die(f"unsupported <path> attributes {sorted(unknown)}")
    d = at["pathData"]
    parts = [f'd="{d}"']
    if clip_rule_only:
        if at.get("fillType") == "evenOdd":
            parts.append('clip-rule="evenodd"')
        return "<path " + " ".join(parts) + " />"
    fill = at.get("fillColor")
    if fill is None:
        parts.append('fill="none"')
    else:
        rgb, a = split_argb(fill)
        a *= float(at.get("fillAlpha", "1"))
        if a <= 0.0:
            parts.append('fill="none"')
        else:
            parts.append(f'fill="{rgb}"')
            if a < 1.0:
                parts.append(f'fill-opacity="{fmt_opacity(a)}"')
    if at.get("fillType") == "evenOdd":
        parts.append('fill-rule="evenodd"')
    stroke = at.get("strokeColor")
    if stroke is not None:
        rgb, a = split_argb(stroke)
        a *= float(at.get("strokeAlpha", "1"))
        parts.append(f'stroke="{rgb}"')
        if a < 1.0:
            parts.append(f'stroke-opacity="{fmt_opacity(a)}"')
        parts.append(f'stroke-width="{num(at.get("strokeWidth", "1"))}"')
        cap = at.get("strokeLineCap")
        if cap:
            parts.append(f'stroke-linecap="{cap}"')
        join = at.get("strokeLineJoin")
        if join:
            parts.append(f'stroke-linejoin="{join}"')
    return "<path " + " ".join(parts) + " />"


def vector_to_svg(xml_path: Path) -> str:
    root = ET.parse(xml_path).getroot()
    if root.tag != "vector":
        die(f"{xml_path}: expected <vector>, got <{root.tag}>")
    at = android_attrs(root)
    unknown = set(at) - ALLOWED_VECTOR_ATTRS
    if unknown:
        die(f"{xml_path}: unsupported <vector> attributes {sorted(unknown)}")
    w, h = num(at["width"]), num(at["height"])
    vw, vh = num(at["viewportWidth"]), num(at["viewportHeight"])
    defs, body = [], []
    clip_n = 0
    for child in root:
        if child.tag == "path":
            body.append(path_to_svg(child))
        elif child.tag == "group":
            if android_attrs(child):
                die(f"{xml_path}: <group> with attributes is not supported")
            clips, inner = [], []
            for g in child:
                if g.tag == "clip-path":
                    clips.append(g)
                elif g.tag == "path":
                    inner.append(path_to_svg(g))
                else:
                    die(f"{xml_path}: unsupported <group> child <{g.tag}>")
            if len(clips) != 1:
                die(f"{xml_path}: expected exactly one <clip-path> per group, got {len(clips)}")
            clip_n += 1
            cid = f"clip{clip_n}"
            defs.append(f'<clipPath id="{cid}">{path_to_svg(clips[0], clip_rule_only=True)}</clipPath>')
            body.append(f'<g clip-path="url(#{cid})">' + "".join(inner) + "</g>")
        else:
            die(f"{xml_path}: unsupported <vector> child <{child.tag}>")
    defs_s = f"<defs>{''.join(defs)}</defs>" if defs else ""
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" '
            f'viewBox="0 0 {vw} {vh}">{defs_s}{"".join(body)}</svg>')


def resolve_res(path: Path, kind: str, name: str) -> str:
    m = re.search(rf'<{kind} name="{re.escape(name)}">([^<]+)</{kind}>', path.read_text())
    if not m:
        die(f"{path}: {kind} {name!r} not found")
    return m.group(1)


def card_bg_svg(dark: bool) -> str:
    """card_bg.xml is `<shape rectangle>` with corners/solid/stroke by reference.

    An Android <shape> has no intrinsic size (it stretches to its view), so the
    canvas below is a RENDER CANVAS ONLY, derived as 4x the O+ corner radius; it
    is NOT an O+ layout dimension. Runtime code should draw the card natively
    from OShareTokens (tipCardCornerRadius / tipCardStrokeWidth / card colours);
    this PDF exists so the catalog carries the approved asset per ROADMAP step 6.
    """
    radius = float(num(resolve_res(SRC / "values/dimens.xml", "dimen", "tip_card_bg_radius")))          # 8.0dip, dimens.xml:2214
    stroke_w = float(num(resolve_res(SRC / "values/dimens.xml", "dimen", "tip_card_bg_stroke_width")))  # 0.33000004dip, dimens.xml:2215
    colors = SRC / ("values-night/colors.xml" if dark else "values/colors.xml")
    solid_rgb, solid_a = split_argb(resolve_res(colors, "color", "card_solid_color"))    # #fffafafa / night #ff2e2e2e
    stroke_rgb, stroke_a = split_argb(resolve_res(colors, "color", "card_stroke_color"))  # #1f000000 / night #33ffffff
    side = radius * 4.0
    inset = stroke_w / 2.0
    rect_side = side - stroke_w
    opac = ""
    if solid_a < 1.0:
        opac += f' fill-opacity="{fmt_opacity(solid_a)}"'
    if stroke_a < 1.0:
        opac += f' stroke-opacity="{fmt_opacity(stroke_a)}"'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" width="{side:.10g}" height="{side:.10g}" '
            f'viewBox="0 0 {side:.10g} {side:.10g}">'
            f'<rect x="{inset:.10g}" y="{inset:.10g}" width="{rect_side:.10g}" height="{rect_side:.10g}" '
            f'rx="{radius:.10g}" fill="{solid_rgb}" stroke="{stroke_rgb}" '
            f'stroke-width="{stroke_w:.10g}"{opac} /></svg>')


def svg_to_pdf(svg: str, out_pdf: Path) -> None:
    with tempfile.NamedTemporaryFile("w", suffix=".svg", delete=False) as tf:
        tf.write(svg)
        tmp = Path(tf.name)
    try:
        subprocess.run(["rsvg-convert", "-f", "pdf", "-o", str(out_pdf), str(tmp)], check=True)
    finally:
        tmp.unlink()


def write_imageset(name: str, has_dark: bool) -> Path:
    d = XCASSETS / f"{name}.imageset"
    d.mkdir(parents=True, exist_ok=True)
    images = [{"filename": f"{name}.pdf", "idiom": "universal"}]
    if has_dark:
        images.append({
            "appearances": [{"appearance": "luminosity", "value": "dark"}],
            "filename": f"{name}_dark.pdf",
            "idiom": "universal",
        })
    (d / "Contents.json").write_text(json.dumps({
        "images": images,
        "info": {"author": "xcode", "version": 1},
        "properties": {"preserves-vector-representation": True},
    }, indent=2, sort_keys=True) + "\n")
    return d


def gather_sources():
    """Return [(ios asset, source path, night source path|None)] and lottie list."""
    rows = []
    for name, has_night in VECTOR_ASSETS:
        light = SRC / "drawable" / f"{name}.xml"
        night = SRC / "drawable-night" / f"{name}.xml" if has_night else None
        rows.append((name, light, night))
    rows.append(("card_bg", SRC / "drawable/card_bg.xml", None))  # night = colour refs, not a night drawable
    lottie = [(j, SRC / "raw" / j) for j in LOTTIE_ASSETS]
    return rows, lottie


def check(rows, lottie) -> None:
    missing = [str(p) for _, p, n in rows for p in ([p] + ([n] if n else [])) if not p.is_file()]
    missing += [str(p) for _, p in lottie if not p.is_file()]
    if missing:
        die("missing source files:\n  " + "\n  ".join(missing))
    if shutil.which("rsvg-convert") is None:
        die("rsvg-convert not on PATH (needed for SVG->PDF)")
    for name, p, n in rows:
        print(f"OK  {name:24s} {sha256(p)[:16]}  {p}")
        if n:
            print(f"OK  {name + ' (dark)':24s} {sha256(n)[:16]}  {n}")
    for j, p in lottie:
        print(f"OK  {j:24s} {sha256(p)[:16]}  {p}")
    print("CONVERT-CHECK-PASS")


def emit(rows, lottie) -> None:
    XCASSETS.mkdir(parents=True, exist_ok=True)
    (XCASSETS / "Contents.json").write_text(json.dumps(
        {"info": {"author": "xcode", "version": 1}}, indent=2, sort_keys=True) + "\n")
    manifest_rows = []
    for name, light, night in rows:
        d = write_imageset(name, has_dark=(night is not None or name == "card_bg"))
        if name == "card_bg":
            svg_to_pdf(card_bg_svg(dark=False), d / f"{name}.pdf")
            svg_to_pdf(card_bg_svg(dark=True), d / f"{name}_dark.pdf")
            manifest_rows.append((f"{name}.imageset ({name}.pdf + {name}_dark.pdf)",
                                  "res/drawable/card_bg.xml (+ values/dimens.xml, values/colors.xml, values-night/colors.xml)",
                                  sha256(light)))
        else:
            svg_to_pdf(vector_to_svg(light), d / f"{name}.pdf")
            manifest_rows.append((f"{name}.imageset ({name}.pdf)",
                                  str(light.relative_to(SRC.parent)), sha256(light)))
            if night:
                svg_to_pdf(vector_to_svg(night), d / f"{name}_dark.pdf")
                manifest_rows.append((f"{name}.imageset ({name}_dark.pdf, dark)",
                                      str(night.relative_to(SRC.parent)), sha256(night)))
        print(f"WROTE {d}")
    ANIM_DIR.mkdir(parents=True, exist_ok=True)
    for j, p in lottie:
        shutil.copyfile(p, ANIM_DIR / j)
        manifest_rows.append((f"Animations/{j}", str(p.relative_to(SRC.parent)), sha256(p)))
        print(f"WROTE {ANIM_DIR / j}")
    write_manifest(manifest_rows)
    print(f"WROTE {MANIFEST}")
    print("CONVERT-PASS")


def write_manifest(rows) -> None:
    lines = [
        "# OnePlus Asset Manifest — ClipDrop iOS SharedUI",
        "",
        "Generated by `" + SELF_CMD + "` — do not hand-edit. Every asset below is the REAL",
        "decompiled OnePlus O+ Connect artwork (decompile root `/root/agent-work/projects/oneplus_share_fixed/`),",
        "converted deterministically (Android vector XML -> SVG -> PDF via rsvg-convert, `pathData` verbatim;",
        "Lottie JSON copied byte-for-byte). Approved by docs/ASSET_POLICY.md",
        "(D1 = copy-verbatim-for-private-builds, D2 = Lottie approved).",
        "",
        "Notes:",
        "- Dark variants come from the decompile's own `res/drawable-night/` overrides (all byte-differ from light).",
        "- `card_bg` is an Android `<shape>` (no intrinsic size); its PDF uses a render canvas of 4x the O+ corner",
        "  radius. Runtime code should draw the card natively from `OShareTokens` (tipCardCornerRadius 8pt,",
        "  tipCardStrokeWidth 0.33pt, cardSolid/cardStroke colours) — the O+ values, not the canvas.",
        "- `icon_arrow_back` is `android:autoMirrored=\"true\"` in the source; RTL mirroring must be applied at",
        "  the SwiftUI call site if RTL is supported (asset catalogs do not auto-mirror).",
        "",
        "| iOS asset | source path | source sha256 | conversion command | approved by |",
        "|---|---|---|---|---|",
    ]
    for asset, src, digest in rows:
        cmd = "copy" if asset.startswith("Animations/") else SELF_CMD
        lines.append(f"| `{asset}` | `{src}` | `{digest}` | `{cmd}` | docs/ASSET_POLICY.md (D1/D2) |")
    MANIFEST.write_text("\n".join(lines) + "\n")


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--check", action="store_true", help="verify sources + tooling, convert nothing")
    args = ap.parse_args()
    rows, lottie = gather_sources()
    check(rows, lottie)
    if not args.check:
        emit(rows, lottie)


if __name__ == "__main__":
    main()
