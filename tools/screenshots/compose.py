#!/usr/bin/env python3
"""
Composite raw Flutter app captures into upload-ready marketing screenshots,
promotional banners, and store listing icons for the Apple App Store and
Google Play Store.

All outputs are validated as opaque 24-bit RGB PNGs (no alpha channel) < 8 MB.
"""

from __future__ import annotations

import json
import math
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Tuple

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[2]
SCRIPT_DIR = Path(__file__).resolve().parent
RAW_DIR = SCRIPT_DIR / "raw"
CONFIG_PATH = SCRIPT_DIR / "config.json"
OUT_DIR = ROOT / "supplemental" / "screenshots"
LOGO_DIR = ROOT / "supplemental" / "logo"
SOURCE_LOGO_PATH = LOGO_DIR / "logo_jc_fullbleed_1024.png"

# System font paths (macOS Avenir Next TTC indices verified:
# 0 Bold, 2 Demi Bold, 5 Medium, 7 Regular, 8 Heavy)
AVENIR_TTC = "/System/Library/Fonts/Avenir Next.ttc"
HELVETICA_TTC = "/System/Library/Fonts/HelveticaNeue.ttc"

# ---------------------------------------------------------------------------
# Tactile ScratchPaper Palette (matched to lib/app/theme.dart & app logo)
# ---------------------------------------------------------------------------

INK_PRIMARY = (28, 31, 36)       # #1C1F24
INK_SECONDARY = (87, 93, 103)    # #575D67
BRAND_BLUE = (43, 108, 176)      # #2B6CB0
CORAL_MARGIN = (217, 124, 115)   # #D97C73
LEADER_GOLD = (199, 141, 30)     # #C78D1E
RULE_LINE = (227, 221, 209)      # #E3DDD1
PAPER_BG = (250, 248, 243)       # #FAF8F3

THEMES = {
    "cream": {
        "bg_top": (252, 251, 247),
        "bg_bottom": (241, 236, 225),
        "rule_alpha": 125,
        "margin_alpha": 78,
        "glow": (43, 108, 176, 18),
    },
    "stone": {
        "bg_top": (251, 249, 244),
        "bg_bottom": (237, 232, 220),
        "rule_alpha": 130,
        "margin_alpha": 72,
        "glow": (43, 108, 176, 22),
    },
    "blush": {
        "bg_top": (253, 249, 245),
        "bg_bottom": (244, 234, 225),
        "rule_alpha": 120,
        "margin_alpha": 92,
        "glow": (199, 141, 30, 22),
    },
    "sage": {
        "bg_top": (250, 249, 245),
        "bg_bottom": (236, 234, 224),
        "rule_alpha": 125,
        "margin_alpha": 76,
        "glow": (199, 141, 30, 18),
    },
}

ACCENTS = {
    "blue": BRAND_BLUE,
    "coral": CORAL_MARGIN,
    "gold": LEADER_GOLD,
}


@dataclass(frozen=True)
class TargetSpec:
    name: str
    out_subdir: str
    raw_device: str
    size: Tuple[int, int]
    device_kind: str        # 'iphone', 'ipad', 'android_phone', 'android_tablet'
    screen_ratio: float     # screen height / width of raw capture
    status_height_frac: float  # top safe area height as fraction of screen height
    headline_size_frac: float  # headline font size relative to canvas width
    subtitle_size_frac: float  # subtitle font size relative to canvas width
    header_top_frac: float     # distance from top to headline
    device_top_frac: float     # distance from top to device frame
    device_bottom_pad_frac: float
    device_max_w_frac: float
    corner_radius_frac: float  # screen corner radius relative to screen width
    bezel_frac: float          # bezel thickness relative to screen width


TARGETS = [
    # Apple App Store
    TargetSpec(
        name="iphone_6.3",
        out_subdir="apple/iphone_6.3",
        raw_device="ios_phone",
        size=(1206, 2622),
        device_kind="iphone",
        screen_ratio=874 / 402,
        status_height_frac=59 / 874,
        headline_size_frac=0.092,
        subtitle_size_frac=0.039,
        header_top_frac=0.068,
        device_top_frac=0.205,
        device_bottom_pad_frac=0.032,
        device_max_w_frac=0.805,
        corner_radius_frac=0.135,
        bezel_frac=0.032,
    ),
    TargetSpec(
        name="iphone_duo_outer",
        out_subdir="apple/iphone_duo_outer",
        raw_device="ios_duo_outer",
        size=(1398, 2034),
        device_kind="iphone",
        screen_ratio=678 / 466,
        status_height_frac=46 / 678,
        headline_size_frac=0.072,
        subtitle_size_frac=0.031,
        header_top_frac=0.060,
        device_top_frac=0.222,
        device_bottom_pad_frac=0.038,
        device_max_w_frac=0.690,
        corner_radius_frac=0.115,
        bezel_frac=0.029,
    ),
    TargetSpec(
        name="ipad_13",
        out_subdir="apple/ipad_13",
        raw_device="ipad_13",
        size=(2064, 2752),
        device_kind="ipad",
        screen_ratio=917 / 688,
        status_height_frac=32 / 917,
        headline_size_frac=0.064,
        subtitle_size_frac=0.027,
        header_top_frac=0.056,
        device_top_frac=0.208,
        device_bottom_pad_frac=0.040,
        device_max_w_frac=0.730,
        corner_radius_frac=0.042,
        bezel_frac=0.030,
    ),
    # Google Play Store
    TargetSpec(
        name="play_phone",
        out_subdir="google_play/phone",
        raw_device="android_phone",
        size=(1080, 1920),
        device_kind="android_phone",
        screen_ratio=732 / 412,
        status_height_frac=38 / 732,
        headline_size_frac=0.080,
        subtitle_size_frac=0.034,
        header_top_frac=0.058,
        device_top_frac=0.214,
        device_bottom_pad_frac=0.034,
        device_max_w_frac=0.745,
        corner_radius_frac=0.085,
        bezel_frac=0.028,
    ),
    TargetSpec(
        name="play_tablet_7in",
        out_subdir="google_play/tablet_7in",
        raw_device="android_tablet_7in",
        size=(1080, 1920),
        device_kind="android_tablet",
        screen_ratio=960 / 540,
        status_height_frac=32 / 960,
        headline_size_frac=0.078,
        subtitle_size_frac=0.033,
        header_top_frac=0.058,
        device_top_frac=0.210,
        device_bottom_pad_frac=0.036,
        device_max_w_frac=0.760,
        corner_radius_frac=0.042,
        bezel_frac=0.028,
    ),
    TargetSpec(
        name="play_tablet_10in",
        out_subdir="google_play/tablet_10in",
        raw_device="android_tablet_10in",
        size=(1440, 2560),
        device_kind="android_tablet",
        screen_ratio=1280 / 720,
        status_height_frac=32 / 1280,
        headline_size_frac=0.078,
        subtitle_size_frac=0.033,
        header_top_frac=0.058,
        device_top_frac=0.210,
        device_bottom_pad_frac=0.036,
        device_max_w_frac=0.760,
        corner_radius_frac=0.040,
        bezel_frac=0.026,
    ),
]


# ---------------------------------------------------------------------------
# Font & Text Helpers
# ---------------------------------------------------------------------------

def load_font(size: int, weight: str = "regular") -> ImageFont.FreeTypeFont:
    avenir_index = {
        "regular": 7,
        "medium": 5,
        "demibold": 2,
        "bold": 0,
        "heavy": 8,
    }.get(weight, 7)
    try:
        return ImageFont.truetype(AVENIR_TTC, size=size, index=avenir_index)
    except OSError:
        helv_index = {"bold": 1, "heavy": 1, "demibold": 10, "medium": 10}.get(weight, 0)
        return ImageFont.truetype(HELVETICA_TTC, size=size, index=helv_index)


def measure_text(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont) -> Tuple[int, int]:
    bbox = draw.textbbox((0, 0), text, font=font)
    return bbox[2] - bbox[0], bbox[3] - bbox[1]


def draw_centered_text(
    draw: ImageDraw.ImageDraw,
    cx: float,
    y: float,
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: Tuple[int, ...],
) -> Tuple[int, int, int, int]:
    bbox = draw.textbbox((0, 0), text, font=font)
    w = bbox[2] - bbox[0]
    x = cx - w / 2 - bbox[0]
    top_y = y - bbox[1]
    draw.text((x, top_y), text, font=font, fill=fill)
    return (
        int(x + bbox[0]),
        int(top_y + bbox[1]),
        int(x + bbox[2]),
        int(top_y + bbox[3]),
    )


def draw_gold_brush_underline(
    canvas: Image.Image,
    x0: float,
    y: float,
    width: float,
    thickness: float,
    color: Tuple[int, int, int] = LEADER_GOLD,
) -> None:
    """Draw a subtle hand-drawn tapered brush stroke echoing the app logo."""
    ss = 2
    pad_x = max(8, int(thickness * 2))
    pad_y = max(8, int(thickness * 3))
    w_px = int((width + pad_x * 2) * ss)
    h_px = int((thickness * 6 + pad_y * 2) * ss)
    layer = Image.new("RGBA", (w_px, h_px), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    steps = 36
    mid_y = h_px / 2
    start_x = pad_x * ss
    stroke_w = width * ss
    base_t = thickness * ss

    top_pts = []
    bot_pts = []
    for i in range(steps + 1):
        t = i / steps
        px = start_x + t * stroke_w
        # Gentle organic arch (-1.5 deg tilt echo from logo underline)
        arch = -math.sin(t * math.pi) * (base_t * 0.45) + (0.5 - t) * (base_t * 0.55)
        # Slightly fuller in middle, rounded taper at ends
        taper = 0.62 + 0.38 * math.sin(t * math.pi)
        half_h = (base_t * taper) / 2
        top_pts.append((px, mid_y + arch - half_h))
        bot_pts.append((px, mid_y + arch + half_h))

    poly = top_pts + list(reversed(bot_pts))
    d.polygon(poly, fill=(*color, 238))
    # Round caps at both ends
    r0 = (base_t * 0.62) / 2
    d.ellipse([top_pts[0][0] - r0, top_pts[0][1], top_pts[0][0] + r0, bot_pts[0][1]], fill=(*color, 238))
    d.ellipse([top_pts[-1][0] - r0, top_pts[-1][1], top_pts[-1][0] + r0, bot_pts[-1][1]], fill=(*color, 238))

    layer = layer.resize((w_px // ss, h_px // ss), Image.Resampling.LANCZOS)
    canvas.alpha_composite(layer, (int(x0 - pad_x), int(y - (h_px / ss) / 2)))


# ---------------------------------------------------------------------------
# Background Paper Canvas
# ---------------------------------------------------------------------------

def make_paper_canvas(
    width: int,
    height: int,
    theme_key: str = "cream",
    margin_x_frac: float = 0.062,
    line_spacing_frac: float = 0.036,
    show_margin: bool = True,
    glow_center: Tuple[float, float] = (0.5, 0.58),
    glow_radius_frac: float = 0.55,
) -> Image.Image:
    theme = THEMES.get(theme_key, THEMES["cream"])
    top = theme["bg_top"]
    bot = theme["bg_bottom"]

    # Vertical gradient generated cleanly via 1-pixel column stretched horizontally
    grad_col = Image.new("RGB", (1, height))
    px = grad_col.load()
    for y in range(height):
        t = y / max(1, height - 1)
        px[0, y] = (
            int(top[0] + (bot[0] - top[0]) * t),
            int(top[1] + (bot[1] - top[1]) * t),
            int(top[2] + (bot[2] - top[2]) * t),
        )
    canvas = grad_col.resize((width, height), Image.Resampling.NEAREST).convert("RGBA")

    # Subtle radial warm/accent glow
    glow_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow_layer)
    gx, gy = width * glow_center[0], height * glow_center[1]
    gr = max(width, height) * glow_radius_frac
    glow_color = theme["glow"]
    gd.ellipse([gx - gr, gy - gr, gx + gr, gy + gr], fill=glow_color)
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(radius=max(20, int(min(width, height) * 0.14))))
    canvas.alpha_composite(glow_layer)

    # Subtle horizontal ruled-paper lines + vertical coral margin line
    lines_layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lines_layer)
    spacing = max(28, int(round(height * line_spacing_frac)))
    line_w = max(1, int(round(min(width, height) / 720)))
    rule_rgba = (*RULE_LINE, theme["rule_alpha"])
    y = spacing
    while y < height:
        ld.line([(0, y), (width, y)], fill=rule_rgba, width=line_w)
        y += spacing

    if show_margin:
        mx = int(round(width * margin_x_frac))
        margin_w = max(2, int(round(min(width, height) / 520)))
        ld.line([(mx, 0), (mx, height)], fill=(*CORAL_MARGIN, theme["margin_alpha"]), width=margin_w)

    canvas.alpha_composite(lines_layer)
    return canvas


# ---------------------------------------------------------------------------
# Vector Status Bar & Device Frame Rendering
# ---------------------------------------------------------------------------

def draw_status_bar(
    screen_w: int,
    screen_h: int,
    device_kind: str,
    status_height_frac: float,
) -> Image.Image:
    """Render a crisp 2x-supersampled status bar + Dynamic Island / punch hole."""
    ss = 2
    sh = max(24, int(round(screen_h * status_height_frac)))
    layer = Image.new("RGBA", (screen_w * ss, sh * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)

    ink = (*INK_PRIMARY, 240)
    ink_soft = (*INK_PRIMARY, 95)

    w = screen_w * ss
    h = sh * ss
    cy = h * 0.56 if device_kind == "iphone" else h * 0.54

    # Left: 9:41 time
    if device_kind == "iphone":
        font_sz = int(h * 0.30)
        pad_x = int(w * 0.088)
    elif device_kind == "android_phone":
        font_sz = int(h * 0.38)
        pad_x = int(w * 0.068)
    else:  # tablets
        font_sz = int(h * 0.44)
        pad_x = int(w * 0.038)
    font_sz = max(14, font_sz)
    time_font = load_font(font_sz, weight="demibold")
    tb = d.textbbox((0, 0), "9:41", font=time_font)
    th = tb[3] - tb[1]
    d.text((pad_x, cy - th / 2 - tb[1]), "9:41", font=time_font, fill=ink)

    # Center cutout: Dynamic Island on iPhone, punch-hole on Android phone
    if device_kind == "iphone":
        island_w = int(w * 0.285)
        island_h = int(h * 0.54)
        island_r = island_h // 2
        ix0 = (w - island_w) // 2
        iy0 = int(cy - island_h / 2)
        d.rounded_rectangle([ix0, iy0, ix0 + island_w, iy0 + island_h], radius=island_r, fill=(14, 15, 18, 255))
        # Subtle lens gleam
        lens_r = max(2, int(island_h * 0.16))
        lx = ix0 + island_w - int(island_h * 0.55)
        d.ellipse([lx - lens_r, cy - lens_r, lx + lens_r, cy + lens_r], fill=(32, 42, 62, 220))
    elif device_kind == "android_phone":
        hole_r = max(4, int(h * 0.17))
        hx = w // 2
        d.ellipse([hx - hole_r, cy - hole_r, hx + hole_r, cy + hole_r], fill=(16, 18, 22, 255))

    # Right cluster: battery, Wi-Fi, signal bars (right-to-left)
    icon_h = max(10, int(font_sz * 0.72))
    gap = max(6, int(icon_h * 0.48))
    rx = w - pad_x

    # Battery
    bat_w = int(icon_h * 1.95)
    bat_h = icon_h
    bx0 = rx - bat_w
    by0 = cy - bat_h / 2
    stroke = max(1, int(bat_h * 0.11))
    d.rounded_rectangle([bx0, by0, rx, by0 + bat_h], radius=max(2, int(bat_h * 0.26)), outline=ink_soft, width=stroke)
    # Battery cap
    cap_w = max(2, int(bat_h * 0.16))
    cap_h = int(bat_h * 0.42)
    d.rounded_rectangle([rx + stroke, cy - cap_h / 2, rx + stroke + cap_w, cy + cap_h / 2], radius=1, fill=ink_soft)
    # Battery charge fill (88%)
    fill_pad = stroke + max(1, int(bat_h * 0.10))
    fw = int((bat_w - fill_pad * 2) * 0.88)
    d.rounded_rectangle(
        [bx0 + fill_pad, by0 + fill_pad, bx0 + fill_pad + fw, by0 + bat_h - fill_pad],
        radius=max(1, int(bat_h * 0.15)),
        fill=ink,
    )
    rx = bx0 - gap

    # Wi-Fi arcs
    wifi_w = int(icon_h * 1.18)
    wx = rx - wifi_w / 2
    dot_r = max(1.5, icon_h * 0.13)
    d.ellipse([wx - dot_r, cy + icon_h * 0.32 - dot_r, wx + dot_r, cy + icon_h * 0.32 + dot_r], fill=ink)
    arc_stroke = max(1, int(icon_h * 0.14))
    for frac in (0.48, 0.78):
        r = icon_h * frac
        ay = cy + icon_h * 0.32
        d.arc([wx - r, ay - r, wx + r, ay + r], start=222, end=318, fill=ink, width=arc_stroke)
    rx = rx - wifi_w - gap

    # Cellular signal bars (4 ascending)
    bar_w = max(2, int(icon_h * 0.20))
    bar_gap = max(1, int(icon_h * 0.12))
    total_sig_w = 4 * bar_w + 3 * bar_gap
    sx = rx - total_sig_w
    bot_y = cy + icon_h * 0.42
    for i, frac in enumerate((0.36, 0.56, 0.78, 1.0)):
        bh = icon_h * frac
        bx = sx + i * (bar_w + bar_gap)
        d.rounded_rectangle([bx, bot_y - bh, bx + bar_w, bot_y], radius=max(1, bar_w // 2), fill=ink)

    return layer.resize((screen_w, sh), Image.Resampling.LANCZOS)


def draw_home_indicator(screen_w: int, screen_h: int, device_kind: str) -> Image.Image:
    ss = 2
    layer = Image.new("RGBA", (screen_w * ss, screen_h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    if device_kind == "iphone":
        ind_w = screen_w * 0.34 * ss
        ind_h = max(4, int(screen_w * 0.0125 * ss))
        y_bot = screen_h * ss - max(8, int(screen_h * 0.011 * ss))
    elif device_kind == "ipad":
        ind_w = screen_w * 0.24 * ss
        ind_h = max(4, int(screen_w * 0.0075 * ss))
        y_bot = screen_h * ss - max(8, int(screen_h * 0.010 * ss))
    elif device_kind == "android_phone":
        ind_w = screen_w * 0.28 * ss
        ind_h = max(3, int(screen_w * 0.010 * ss))
        y_bot = screen_h * ss - max(6, int(screen_h * 0.011 * ss))
    else:
        ind_w = screen_w * 0.20 * ss
        ind_h = max(3, int(screen_w * 0.0065 * ss))
        y_bot = screen_h * ss - max(6, int(screen_h * 0.009 * ss))

    x0 = (screen_w * ss - ind_w) / 2
    d.rounded_rectangle([x0, y_bot - ind_h, x0 + ind_w, y_bot], radius=ind_h / 2, fill=(28, 31, 36, 170))
    return layer.resize((screen_w, screen_h), Image.Resampling.LANCZOS)


def build_device_frame(
    raw_img: Image.Image,
    screen_w: int,
    device_kind: str,
    status_height_frac: float,
    corner_radius_frac: float,
    bezel_frac: float,
    include_status_bar: bool = True,
) -> Tuple[Image.Image, Tuple[int, int, int, int]]:
    """
    Wrap a raw Flutter screenshot in a realistic dark bezel frame with metallic
    rim, side buttons, status bar, and home indicator.
    Returns (frame_rgba, (screen_x, screen_y, screen_w, screen_h)).
    """
    scale = screen_w / raw_img.width
    screen_h = int(round(raw_img.height * scale))
    screen = raw_img.convert("RGBA").resize((screen_w, screen_h), Image.Resampling.LANCZOS)

    if include_status_bar:
        bar = draw_status_bar(screen_w, screen_h, device_kind, status_height_frac)
        screen.alpha_composite(bar, (0, 0))
        ind = draw_home_indicator(screen_w, screen_h, device_kind)
        screen.alpha_composite(ind, (0, 0))

    bezel = max(6, int(round(screen_w * bezel_frac)))
    outer_w = screen_w + bezel * 2
    outer_h = screen_h + bezel * 2
    screen_r = max(12, int(round(screen_w * corner_radius_frac)))
    outer_r = screen_r + bezel

    # Side buttons only for phones
    btn_pad = max(2, int(round(bezel * 0.24))) if "phone" in device_kind or device_kind == "iphone" else 0
    canvas_w = outer_w + btn_pad * 2
    canvas_h = outer_h

    # Render chassis at 2x for silky smooth corner anti-aliasing
    ss = 2
    chassis = Image.new("RGBA", (canvas_w * ss, canvas_h * ss), (0, 0, 0, 0))
    cd = ImageDraw.Draw(chassis)

    ox0 = btn_pad * ss
    ox1 = (btn_pad + outer_w) * ss
    oy0 = 0
    oy1 = outer_h * ss
    orr = outer_r * ss

    # Side hardware buttons
    if btn_pad > 0:
        btn_color = (42, 46, 54, 255)
        bw = btn_pad * ss
        # Left volume buttons
        for y_frac, h_frac in ((0.18, 0.042), (0.245, 0.072), (0.332, 0.072)):
            by0 = int(canvas_h * y_frac * ss)
            bh = int(canvas_h * h_frac * ss)
            cd.rounded_rectangle([0, by0, bw + 4, by0 + bh], radius=bw, fill=btn_color)
        # Right power button
        py0 = int(canvas_h * 0.27 * ss)
        ph = int(canvas_h * 0.105 * ss)
        cd.rounded_rectangle([ox1 - 4, py0, canvas_w * ss, py0 + ph], radius=bw, fill=btn_color)

    # Metallic outer titanium/aluminum rim
    cd.rounded_rectangle([ox0, oy0, ox1, oy1], radius=orr, fill=(58, 62, 70, 255))
    rim = max(2, int(ss * max(1.5, bezel * 0.16)))
    cd.rounded_rectangle([ox0 + rim, oy0 + rim, ox1 - rim, oy1 - rim], radius=max(4, orr - rim), fill=(18, 20, 24, 255))
    # Subtle inner highlight ring around screen bezel
    inner_rim = max(2, int(ss * max(1.2, bezel * 0.12)))
    cd.rounded_rectangle(
        [ox0 + rim + inner_rim, oy0 + rim + inner_rim, ox1 - rim - inner_rim, oy1 - rim - inner_rim],
        radius=max(4, orr - rim - inner_rim),
        fill=(24, 26, 31, 255),
    )

    frame = chassis.resize((canvas_w, canvas_h), Image.Resampling.LANCZOS)

    # Rounded screen alpha mask (2x supersampled)
    mask_2x = Image.new("L", (screen_w * ss, screen_h * ss), 0)
    md = ImageDraw.Draw(mask_2x)
    md.rounded_rectangle([0, 0, screen_w * ss - 1, screen_h * ss - 1], radius=screen_r * ss, fill=255)
    mask = mask_2x.resize((screen_w, screen_h), Image.Resampling.LANCZOS)

    screen_x = btn_pad + bezel
    screen_y = bezel
    frame.paste(screen, (screen_x, screen_y), mask)

    return frame, (screen_x, screen_y, screen_w, screen_h)


def composite_with_shadow(
    canvas: Image.Image,
    item: Image.Image,
    x: int,
    y: int,
    shadow_offset_y: int = 24,
    shadow_blur: int = 38,
    shadow_alpha: int = 62,
    ambient_alpha: int = 28,
) -> None:
    """Paste an RGBA image onto canvas with realistic two-layer drop shadow."""
    alpha = item.getchannel("A")
    pad = shadow_blur * 2 + abs(shadow_offset_y) + 12

    # Key shadow (soft directional)
    sh = Image.new("RGBA", (item.width + pad * 2, item.height + pad * 2), (0, 0, 0, 0))
    sh_alpha = alpha.point(lambda p: int(p * (shadow_alpha / 255.0)))
    sh_fill = Image.new("RGBA", item.size, (32, 28, 22, 255))
    sh.paste(sh_fill, (pad, pad + shadow_offset_y), sh_alpha)
    sh = sh.filter(ImageFilter.GaussianBlur(radius=shadow_blur))

    # Tight ambient contact shadow
    amb = Image.new("RGBA", (item.width + pad * 2, item.height + pad * 2), (0, 0, 0, 0))
    amb_alpha = alpha.point(lambda p: int(p * (ambient_alpha / 255.0)))
    amb_fill = Image.new("RGBA", item.size, (20, 18, 16, 255))
    amb.paste(amb_fill, (pad, pad + max(4, shadow_offset_y // 4)), amb_alpha)
    amb = amb.filter(ImageFilter.GaussianBlur(radius=max(6, shadow_blur // 3)))

    canvas.alpha_composite(amb, (x - pad, y - pad))
    canvas.alpha_composite(sh, (x - pad, y - pad))
    canvas.alpha_composite(item, (x, y))


def rotate_crisp(img: Image.Image, angle_deg: float) -> Image.Image:
    """Rotate an RGBA image with smooth bicubic resampling."""
    return img.rotate(angle_deg, resample=Image.Resampling.BICUBIC, expand=True)


def make_rounded_icon(icon_size: int) -> Image.Image:
    """Create a crisp rounded-square version of the ScratchPaper logo with hairline border."""
    src = Image.open(SOURCE_LOGO_PATH).convert("RGBA")
    icon = src.resize((icon_size, icon_size), Image.Resampling.LANCZOS)
    ss = 2
    r = int(round(icon_size * 0.22))
    mask_2x = Image.new("L", (icon_size * ss, icon_size * ss), 0)
    md = ImageDraw.Draw(mask_2x)
    md.rounded_rectangle([0, 0, icon_size * ss - 1, icon_size * ss - 1], radius=r * ss, fill=255)
    mask = mask_2x.resize((icon_size, icon_size), Image.Resampling.LANCZOS)

    out = Image.new("RGBA", (icon_size, icon_size), (0, 0, 0, 0))
    out.paste(icon, (0, 0), mask)

    # Subtle hairline border so cream logo separates cleanly from warm paper canvas
    border_2x = Image.new("RGBA", (icon_size * ss, icon_size * ss), (0, 0, 0, 0))
    bd = ImageDraw.Draw(border_2x)
    bw = max(2, int(ss * max(1.0, icon_size * 0.008)))
    bd.rounded_rectangle(
        [bw // 2, bw // 2, icon_size * ss - bw // 2 - 1, icon_size * ss - bw // 2 - 1],
        radius=r * ss,
        outline=(210, 202, 186, 220),
        width=bw,
    )
    out.alpha_composite(border_2x.resize((icon_size, icon_size), Image.Resampling.LANCZOS))
    return out


# ---------------------------------------------------------------------------
# Slide & Banner Builders
# ---------------------------------------------------------------------------

def draw_slide_header(
    canvas: Image.Image,
    slide: dict,
    spec: TargetSpec,
) -> float:
    """Draw centered headline, gold brush underline, and subtitle. Return bottom Y."""
    w, h = canvas.size
    draw = ImageDraw.Draw(canvas)
    accent = ACCENTS.get(slide.get("accent", "gold"), LEADER_GOLD)

    hl_size = int(round(w * spec.headline_size_frac))
    sub_size = int(round(w * spec.subtitle_size_frac))
    hl_font = load_font(hl_size, weight="bold")
    sub_font = load_font(sub_size, weight="medium")

    y = h * spec.header_top_frac
    hl_box = draw_centered_text(draw, w / 2, y, slide["headline"], hl_font, INK_PRIMARY)

    # Subtle gold/accent brush underline directly beneath the headline
    hl_w = hl_box[2] - hl_box[0]
    ul_w = min(w * 0.28, max(w * 0.14, hl_w * 0.36))
    ul_thickness = max(5.0, w * 0.0068)
    ul_y = hl_box[3] + h * 0.015
    draw_gold_brush_underline(canvas, w / 2 - ul_w / 2, ul_y, ul_w, ul_thickness, color=accent)

    sub_y = ul_y + ul_thickness + h * 0.016
    sub_box = draw_centered_text(draw, w / 2, sub_y, slide["subtitle"], sub_font, INK_SECONDARY)
    return sub_box[3]


def render_single_slide(slide: dict, spec: TargetSpec) -> Image.Image:
    w, h = spec.size
    canvas = make_paper_canvas(
        w,
        h,
        theme_key=slide.get("theme", "cream"),
        margin_x_frac=0.055 if spec.device_kind in ("ipad", "android_tablet") else 0.062,
        line_spacing_frac=0.036,
    )
    header_bottom = draw_slide_header(canvas, slide, spec)

    raw_path = RAW_DIR / spec.raw_device / f"{slide['id']}.png"
    raw_img = Image.open(raw_path).convert("RGBA")

    top_y = max(h * spec.device_top_frac, header_bottom + h * 0.036)
    avail_h = h - top_y - h * spec.device_bottom_pad_frac
    max_screen_h = avail_h / (1.0 + 2.0 * spec.bezel_frac / spec.screen_ratio)
    max_screen_w = (w * spec.device_max_w_frac) / (1.0 + 2.0 * spec.bezel_frac)

    screen_w = int(min(max_screen_w, max_screen_h / spec.screen_ratio))
    frame, _ = build_device_frame(
        raw_img=raw_img,
        screen_w=screen_w,
        device_kind=spec.device_kind,
        status_height_frac=spec.status_height_frac,
        corner_radius_frac=spec.corner_radius_frac,
        bezel_frac=spec.bezel_frac,
    )

    fx = (w - frame.width) // 2
    fy = int(top_y + (avail_h - frame.height) * 0.42)
    composite_with_shadow(
        canvas,
        frame,
        fx,
        fy,
        shadow_offset_y=int(h * 0.013),
        shadow_blur=int(min(w, h) * 0.034),
        shadow_alpha=68,
        ambient_alpha=28,
    )
    return canvas


def render_dual_slide(slide: dict, spec: TargetSpec) -> Image.Image:
    """Overlapping dual-device slide: presets sheet (back left) + history sheet (front right)."""
    w, h = spec.size
    canvas = make_paper_canvas(
        w,
        h,
        theme_key=slide.get("theme", "sage"),
        margin_x_frac=0.055 if spec.device_kind in ("ipad", "android_tablet") else 0.062,
        line_spacing_frac=0.036,
    )
    header_bottom = draw_slide_header(canvas, slide, spec)

    raw_back = Image.open(RAW_DIR / spec.raw_device / f"{slide['back_screen']}.png").convert("RGBA")
    raw_front = Image.open(RAW_DIR / spec.raw_device / f"{slide['front_screen']}.png").convert("RGBA")

    top_y = max(h * spec.device_top_frac, header_bottom + h * 0.034)
    avail_h = h - top_y - h * spec.device_bottom_pad_frac

    is_wide = spec.device_kind in ("ipad", "android_tablet") or spec.name == "iphone_duo_outer"
    # Back device slightly smaller, positioned upper-left; front device crisp & prominent lower-right
    front_h_budget = avail_h * (0.86 if not is_wide else 0.85)
    back_h_budget = avail_h * (0.80 if not is_wide else 0.79)

    front_w_budget = w * (0.68 if not is_wide else 0.62)
    back_w_budget = w * (0.60 if not is_wide else 0.56)

    def calc_screen_w(h_budget: float, w_budget: float) -> int:
        sw_h = (h_budget / (1.0 + 2.0 * spec.bezel_frac / spec.screen_ratio)) / spec.screen_ratio
        sw_w = w_budget / (1.0 + 2.0 * spec.bezel_frac)
        return int(min(sw_h, sw_w))

    back_frame, _ = build_device_frame(
        raw_img=raw_back,
        screen_w=calc_screen_w(back_h_budget, back_w_budget),
        device_kind=spec.device_kind,
        status_height_frac=spec.status_height_frac,
        corner_radius_frac=spec.corner_radius_frac,
        bezel_frac=spec.bezel_frac,
    )
    front_frame, _ = build_device_frame(
        raw_img=raw_front,
        screen_w=calc_screen_w(front_h_budget, front_w_budget),
        device_kind=spec.device_kind,
        status_height_frac=spec.status_height_frac,
        corner_radius_frac=spec.corner_radius_frac,
        bezel_frac=spec.bezel_frac,
    )

    # Slight horizontal offsets so both sheets' titles/chips/history are clearly visible
    side_margin = int(w * (0.048 if not is_wide else 0.062))
    bx = side_margin
    by = int(top_y + h * 0.008)

    fx = w - side_margin - front_frame.width
    fy = int(top_y + avail_h - front_frame.height - h * 0.004)

    # Place back device softly first
    composite_with_shadow(
        canvas,
        back_frame,
        bx,
        by,
        shadow_offset_y=int(h * 0.010),
        shadow_blur=int(min(w, h) * 0.026),
        shadow_alpha=48,
        ambient_alpha=20,
    )
    # Place front device sharply on top with deeper shadow for crisp depth separation
    composite_with_shadow(
        canvas,
        front_frame,
        fx,
        fy,
        shadow_offset_y=int(h * 0.016),
        shadow_blur=int(min(w, h) * 0.036),
        shadow_alpha=88,
        ambient_alpha=36,
    )
    return canvas


def render_feature_graphic(config: dict) -> Image.Image:
    """Google Play Feature Graphic — 1024 × 500 opaque RGB PNG."""
    w, h = 1024, 500
    canvas = make_paper_canvas(
        w,
        h,
        theme_key="cream",
        margin_x_frac=0.052,
        line_spacing_frac=0.095,
        glow_center=(0.76, 0.56),
        glow_radius_frac=0.52,
    )
    draw = ImageDraw.Draw(canvas)

    # Subtle outer warm hairline frame
    pad = 16
    draw.rounded_rectangle([pad, pad, w - pad, h - pad], radius=12, outline=(*RULE_LINE, 210), width=2)

    # Left column: icon + title + gold brush underline + 2-line tagline
    left_x = 84
    icon = make_rounded_icon(88)
    composite_with_shadow(canvas, icon, left_x, 90, shadow_offset_y=8, shadow_blur=14, shadow_alpha=44, ambient_alpha=18)

    title_font = load_font(62, weight="bold")
    title_y = 198
    tb = draw.textbbox((0, 0), config["app_name"], font=title_font)
    draw.text((left_x - tb[0], title_y - tb[1]), config["app_name"], font=title_font, fill=INK_PRIMARY)

    ul_y = title_y + (tb[3] - tb[1]) + 22
    draw_gold_brush_underline(canvas, left_x, ul_y, 132, 6.5, color=LEADER_GOLD)

    tag_font = load_font(25, weight="medium")
    tag_y = ul_y + 24
    for line in config["banner_tagline"].split("\n"):
        lb = draw.textbbox((0, 0), line, font=tag_font)
        draw.text((left_x - lb[0], tag_y - lb[1]), line, font=tag_font, fill=INK_SECONDARY)
        tag_y += (lb[3] - lb[1]) + 10

    # Right side: tilted hero iPhone showing real Rummy scorepad
    raw_scorepad = Image.open(RAW_DIR / "ios_phone" / "01_scorepad.png").convert("RGBA")
    phone, _ = build_device_frame(
        raw_img=raw_scorepad,
        screen_w=278,
        device_kind="iphone",
        status_height_frac=59 / 874,
        corner_radius_frac=0.135,
        bezel_frac=0.032,
    )
    tilted = rotate_crisp(phone, -7.5)
    px = w - tilted.width - 54
    py = 44
    composite_with_shadow(canvas, tilted, px, py, shadow_offset_y=16, shadow_blur=24, shadow_alpha=72, ambient_alpha=30)

    return canvas


def render_apple_header(config: dict) -> Image.Image:
    """Apple App Store 21:9 Product Page Header — 3840 × 1646 opaque RGB PNG."""
    w, h = 3840, 1646
    canvas = make_paper_canvas(
        w,
        h,
        theme_key="cream",
        margin_x_frac=0.048,
        line_spacing_frac=0.082,
        glow_center=(0.74, 0.56),
        glow_radius_frac=0.50,
    )
    draw = ImageDraw.Draw(canvas)

    # Subtle outer warm editorial border
    pad = 54
    draw.rounded_rectangle([pad, pad, w - pad, h - pad], radius=34, outline=(*RULE_LINE, 220), width=5)

    # Left column: icon + ScratchPaper + gold underline + tagline
    left_x = 300
    icon = make_rounded_icon(296)
    composite_with_shadow(canvas, icon, left_x, 300, shadow_offset_y=26, shadow_blur=42, shadow_alpha=46, ambient_alpha=20)

    title_font = load_font(224, weight="bold")
    title_y = 668
    tb = draw.textbbox((0, 0), config["app_name"], font=title_font)
    draw.text((left_x - tb[0], title_y - tb[1]), config["app_name"], font=title_font, fill=INK_PRIMARY)

    ul_y = title_y + (tb[3] - tb[1]) + 74
    draw_gold_brush_underline(canvas, left_x, ul_y, 440, 21.0, color=LEADER_GOLD)

    tag_font = load_font(86, weight="medium")
    tag_y = ul_y + 82
    for line in config["banner_tagline"].split("\n"):
        lb = draw.textbbox((0, 0), line, font=tag_font)
        draw.text((left_x - lb[0], tag_y - lb[1]), line, font=tag_font, fill=INK_SECONDARY)
        tag_y += (lb[3] - lb[1]) + 32

    # Right side: secondary tilted keypad phone behind + primary tilted Rummy scorepad in front
    raw_keypad = Image.open(RAW_DIR / "ios_phone" / "02_keypad.png").convert("RGBA")
    phone_back, _ = build_device_frame(
        raw_img=raw_keypad,
        screen_w=760,
        device_kind="iphone",
        status_height_frac=59 / 874,
        corner_radius_frac=0.135,
        bezel_frac=0.032,
    )
    tilted_back = rotate_crisp(phone_back, 8.5)
    composite_with_shadow(
        canvas,
        tilted_back,
        w - tilted_back.width - 150,
        150,
        shadow_offset_y=40,
        shadow_blur=64,
        shadow_alpha=52,
        ambient_alpha=24,
    )

    raw_scorepad = Image.open(RAW_DIR / "ios_phone" / "01_scorepad.png").convert("RGBA")
    phone_front, _ = build_device_frame(
        raw_img=raw_scorepad,
        screen_w=860,
        device_kind="iphone",
        status_height_frac=59 / 874,
        corner_radius_frac=0.135,
        bezel_frac=0.032,
    )
    tilted_front = rotate_crisp(phone_front, -6.5)
    composite_with_shadow(
        canvas,
        tilted_front,
        w - tilted_front.width - 900,
        118,
        shadow_offset_y=54,
        shadow_blur=84,
        shadow_alpha=80,
        ambient_alpha=34,
    )

    return canvas


def render_apple_search_results(config: dict) -> Image.Image:
    """Apple App Store 3:2 Search Results creative asset — 3840 × 2560 opaque RGB PNG."""
    w, h = 3840, 2560
    canvas = make_paper_canvas(
        w,
        h,
        theme_key="cream",
        margin_x_frac=0.048,
        line_spacing_frac=0.056,
        glow_center=(0.5, 0.64),
        glow_radius_frac=0.52,
    )
    draw = ImageDraw.Draw(canvas)

    # Subtle outer warm editorial border
    pad = 64
    draw.rounded_rectangle([pad, pad, w - pad, h - pad], radius=40, outline=(*RULE_LINE, 220), width=6)

    # Centered lockup: icon + ScratchPaper side-by-side
    icon_size = 204
    icon = make_rounded_icon(icon_size)
    title_font = load_font(196, weight="bold")
    tw, th = measure_text(draw, config["app_name"], title_font)
    lockup_gap = 56
    lockup_w = icon_size + lockup_gap + tw
    lockup_x = (w - lockup_w) // 2
    lockup_y = 178

    composite_with_shadow(canvas, icon, lockup_x, lockup_y, shadow_offset_y=18, shadow_blur=28, shadow_alpha=44, ambient_alpha=18)
    tb = draw.textbbox((0, 0), config["app_name"], font=title_font)
    title_y = lockup_y + (icon_size - th) / 2 - tb[1]
    draw.text((lockup_x + icon_size + lockup_gap - tb[0], title_y), config["app_name"], font=title_font, fill=INK_PRIMARY)

    # Gold brush underline centered below lockup
    ul_y = lockup_y + icon_size + 58
    ul_w = 340
    draw_gold_brush_underline(canvas, (w - ul_w) / 2, ul_y, ul_w, 19.0, color=LEADER_GOLD)

    # Single-line tagline centered
    tag_font = load_font(76, weight="medium")
    tag_box = draw_centered_text(draw, w / 2, ul_y + 60, config["banner_tagline_wide"], tag_font, INK_SECONDARY)

    # Three fanned phones below: Hearts (left), Rummy scorepad (center hero), Keypad (right)
    raw_left = Image.open(RAW_DIR / "ios_phone" / "03_win_mode.png").convert("RGBA")
    raw_center = Image.open(RAW_DIR / "ios_phone" / "01_scorepad.png").convert("RGBA")
    raw_right = Image.open(RAW_DIR / "ios_phone" / "02_keypad.png").convert("RGBA")

    side_sw = 760
    center_sw = 860

    left_phone, _ = build_device_frame(raw_left, side_sw, "iphone", 59 / 874, 0.135, 0.032)
    right_phone, _ = build_device_frame(raw_right, side_sw, "iphone", 59 / 874, 0.135, 0.032)
    center_phone, _ = build_device_frame(raw_center, center_sw, "iphone", 59 / 874, 0.135, 0.032)

    left_tilted = rotate_crisp(left_phone, 6.5)
    right_tilted = rotate_crisp(right_phone, -6.5)

    fan_y = max(tag_box[3] + 108, 740)
    cx = w // 2
    side_spread = 920

    composite_with_shadow(
        canvas,
        left_tilted,
        cx - side_spread - left_tilted.width // 2,
        fan_y + 120,
        shadow_offset_y=40,
        shadow_blur=64,
        shadow_alpha=54,
        ambient_alpha=24,
    )
    composite_with_shadow(
        canvas,
        right_tilted,
        cx + side_spread - right_tilted.width // 2,
        fan_y + 120,
        shadow_offset_y=40,
        shadow_blur=64,
        shadow_alpha=54,
        ambient_alpha=24,
    )
    composite_with_shadow(
        canvas,
        center_phone,
        cx - center_phone.width // 2,
        fan_y,
        shadow_offset_y=56,
        shadow_blur=86,
        shadow_alpha=84,
        ambient_alpha=36,
    )
    return canvas


def export_store_icons() -> list[Tuple[Path, Tuple[int, int]]]:
    src = Image.open(SOURCE_LOGO_PATH).convert("RGB")
    outputs = []

    appstore_path = LOGO_DIR / "logo_appstore_1024.png"
    icon_1024 = src.resize((1024, 1024), Image.Resampling.LANCZOS)
    save_rgb_png(icon_1024, appstore_path, (1024, 1024))
    outputs.append((appstore_path, (1024, 1024)))

    playstore_path = LOGO_DIR / "logo_playstore_512.png"
    icon_512 = src.resize((512, 512), Image.Resampling.LANCZOS)
    save_rgb_png(icon_512, playstore_path, (512, 512))
    outputs.append((playstore_path, (512, 512)))

    return outputs


# ---------------------------------------------------------------------------
# Save & Validation
# ---------------------------------------------------------------------------

def save_rgb_png(img: Image.Image, path: Path, expected_size: Tuple[int, int]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    # Flatten onto solid warm paper RGB to guarantee zero alpha channel
    if img.mode == "RGBA":
        flat = Image.new("RGB", img.size, PAPER_BG)
        flat.paste(img, mask=img.getchannel("A"))
        rgb = flat
    else:
        rgb = img.convert("RGB")

    if rgb.size != expected_size:
        raise ValueError(f"{path}: expected {expected_size}, got {rgb.size}")

    rgb.save(path, format="PNG", optimize=True)

    # Re-open to validate strictly
    size_bytes = path.stat().st_size
    with Image.open(path) as check:
        if check.mode != "RGB":
            raise ValueError(f"{path}: expected mode RGB, got {check.mode}")
        if check.size != expected_size:
            raise ValueError(f"{path}: saved size mismatch {check.size} != {expected_size}")
    if size_bytes >= 8 * 1024 * 1024:
        raise ValueError(f"{path}: file size {size_bytes} exceeds 8 MB store limit")


def main() -> int:
    if not CONFIG_PATH.exists():
        print(f"Missing config: {CONFIG_PATH}", file=sys.stderr)
        return 1
    if not SOURCE_LOGO_PATH.exists():
        print(f"Missing source logo: {SOURCE_LOGO_PATH}", file=sys.stderr)
        return 1

    config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    slides = config["slides"]
    exported = 0

    # 1. Store Icons
    for path, dims in export_store_icons():
        print(f"  icon     {path.relative_to(ROOT)} ({dims[0]}x{dims[1]} RGB, {path.stat().st_size // 1024} KB)")
        exported += 1

    # 2. Device Screenshots (Apple & Google Play)
    for spec in TARGETS:
        out_dir = OUT_DIR / spec.out_subdir
        for slide in slides:
            out_path = out_dir / f"{slide['id']}.png"
            if slide.get("mode") == "dual":
                img = render_dual_slide(slide, spec)
            else:
                img = render_single_slide(slide, spec)
            save_rgb_png(img, out_path, spec.size)
            print(f"  slide    {out_path.relative_to(ROOT)} ({spec.size[0]}x{spec.size[1]} RGB, {out_path.stat().st_size // 1024} KB)")
            exported += 1

    # 3. Wide Banners
    fg_path = OUT_DIR / "google_play" / "feature_graphic.png"
    save_rgb_png(render_feature_graphic(config), fg_path, (1024, 500))
    print(f"  banner   {fg_path.relative_to(ROOT)} (1024x500 RGB, {fg_path.stat().st_size // 1024} KB)")
    exported += 1

    header_path = OUT_DIR / "apple" / "header_3840x1646.png"
    save_rgb_png(render_apple_header(config), header_path, (3840, 1646))
    print(f"  banner   {header_path.relative_to(ROOT)} (3840x1646 RGB, {header_path.stat().st_size // 1024} KB)")
    exported += 1

    search_path = OUT_DIR / "apple" / "search_results_3840x2560.png"
    save_rgb_png(render_apple_search_results(config), search_path, (3840, 2560))
    print(f"  banner   {search_path.relative_to(ROOT)} (3840x2560 RGB, {search_path.stat().st_size // 1024} KB)")
    exported += 1

    print(f"\nValidated & exported {exported} opaque RGB PNG assets.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
