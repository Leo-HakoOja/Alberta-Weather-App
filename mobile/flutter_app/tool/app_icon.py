"""Draws the Alberta Weather app icon and writes every iOS and Android size.

Run from mobile/flutter_app:  python3 tool/app_icon.py [--preview DIR]

The scene is defined in icon units: (0, 0) to (1, 1) is the iOS icon square.
Android's adaptive layers are 108 dp with 72 dp visible, so they draw the same
scene from -0.25 to 1.25 and the edges carry on past the iOS frame.
Palette from docs/brand-alberta.md.
"""

import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ALBERTA_BLUE = (11, 58, 130)
PRAIRIE_SKY = (47, 111, 178)
GOLD = (242, 201, 76)
CREAM = (255, 249, 236)
NIGHT = (6, 30, 72)
RANGE = (7, 36, 82)  # Alberta Blue in shadow
FIELD_FAR = (232, 186, 82)
FIELD_NEAR = (190, 132, 38)
FURROW = (150, 98, 24)

SS = 4  # supersampling factor

SUN = (0.5, 0.53, 0.215)  # centre x, centre y, radius
HORIZON = 0.665  # the prairie is flat: one straight horizon

# The Rockies seen from the prairie: a low jagged band on the horizon.
RIDGE = [
    (-0.30, 0.655), (-0.05, 0.640), (0.06, 0.600), (0.12, 0.620), (0.20, 0.560),
    (0.27, 0.610), (0.34, 0.520), (0.40, 0.580), (0.45, 0.555), (0.52, 0.620),
    (0.60, 0.575), (0.66, 0.600), (0.74, 0.510), (0.82, 0.600), (0.90, 0.580),
    (1.00, 0.630), (1.30, 0.650),
]
# Snow on the two tallest peaks: (peak index, fraction of the way down).
SNOW = [(6, 0.30), (12, 0.30)]


class Canvas:
    def __init__(self, px, u0, u1):
        self.n = px * SS
        self.u0, self.u1 = u0, u1

    def p(self, u, v):
        k = self.n / (self.u1 - self.u0)
        return ((u - self.u0) * k, (v - self.u0) * k)

    def units(self, d):
        return d * self.n / (self.u1 - self.u0)

    def v_of_rows(self):
        return self.u0 + (np.arange(self.n) + 0.5) / self.n * (self.u1 - self.u0)

    def done(self, im, px):
        return im.resize((px, px), Image.LANCZOS)


def lerp(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


def gradient_rgb(c, stops):
    v = c.v_of_rows()
    rows = np.zeros((c.n, 3))
    for i in range(3):
        rows[:, i] = np.interp(v, [s for s, _ in stops], [col[i] for _, col in stops])
    img = np.repeat(rows[:, None, :], c.n, axis=1)
    return Image.fromarray(img.astype(np.uint8), "RGB")


def draw_background(c):
    """Sky and sun: everything behind the mountains."""
    sky = gradient_rgb(c, [
        (-0.25, NIGHT), (0.02, ALBERTA_BLUE), (0.32, PRAIRIE_SKY),
        (0.50, lerp(PRAIRIE_SKY, GOLD, 0.45)), (0.66, lerp(GOLD, CREAM, 0.45)),
        (1.25, lerp(GOLD, CREAM, 0.45)),
    ]).convert("RGBA")
    cx, cy, r = SUN
    halo = Image.new("RGBA", sky.size, (0, 0, 0, 0))
    hd = ImageDraw.Draw(halo)
    x, y = c.p(cx, cy)
    hr = c.units(r * 1.6)
    hd.ellipse([x - hr, y - hr, x + hr, y + hr], fill=lerp(GOLD, CREAM, 0.3) + (110,))
    halo = halo.filter(ImageFilter.GaussianBlur(c.units(0.08)))
    sky = Image.alpha_composite(sky, halo)
    d = ImageDraw.Draw(sky)
    rr = c.units(r)
    d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=GOLD + (255,))
    return sky


def ridge_polygon(c):
    pts = [c.p(u, v) for u, v in RIDGE]
    return pts + [c.p(1.3, HORIZON + 0.05), c.p(-0.3, HORIZON + 0.05)]


def draw_field(c, im):
    """Flat prairie below the horizon, furrows running to a vanishing point."""
    field = gradient_rgb(c, [(-0.25, FIELD_NEAR), (HORIZON, FIELD_FAR),
                             (1.25, FIELD_NEAR)]).convert("RGBA")
    mask = Image.new("L", im.size, 0)
    md = ImageDraw.Draw(mask)
    md.rectangle([c.p(-0.3, HORIZON), c.p(1.3, 1.3)], fill=255)
    lines = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ld = ImageDraw.Draw(lines)
    vx, vy = c.p(0.5, HORIZON - 0.03)
    for k in range(-60, 61):
        bx, by = c.p(0.5 + k * 0.13, 1.3)
        ld.line([(vx, vy), (bx, by)], fill=FURROW + (255,), width=max(1, int(c.units(0.010))))
    # Furrows fade out toward the horizon so they never bunch into a dark spot.
    v = c.v_of_rows()
    fade = np.clip((v - HORIZON) / 0.33, 0, 1) ** 1.4 * 0.55
    a = np.asarray(lines.getchannel("A"), dtype=float) * fade[:, None]
    lines.putalpha(Image.fromarray(a.astype(np.uint8), "L"))
    field = Image.alpha_composite(field, lines)
    im.paste(field, (0, 0), mask)
    ImageDraw.Draw(im).line([c.p(-0.3, HORIZON), c.p(1.3, HORIZON)],
                            fill=FIELD_FAR + (255,), width=max(1, int(c.units(0.006))))


def draw_foreground(c):
    """Mountains and the field: transparent above the ridge."""
    im = Image.new("RGBA", (c.n, c.n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon(ridge_polygon(c), fill=RANGE + (255,))
    for i, depth in SNOW:
        (pu, pv), (lu, lv), (ru, rv) = RIDGE[i], RIDGE[i - 1], RIDGE[i + 1]
        a = (pu + (lu - pu) * depth, pv + (lv - pv) * depth)
        b = (pu + (ru - pu) * depth, pv + (rv - pv) * depth)
        mid = ((a[0] + b[0]) / 2, max(a[1], b[1]) - 0.008)
        d.polygon([c.p(*a), c.p(pu, pv), c.p(*b), c.p(*mid)], fill=CREAM + (255,))
    draw_field(c, im)
    return im


def draw_monochrome(c):
    """Android 13 themed icon: one-colour silhouette, sun apart from the range."""
    im = Image.new("L", (c.n, c.n), 0)
    d = ImageDraw.Draw(im)
    cx, cy, r = SUN
    x, y = c.p(cx, cy)
    rr = c.units(r)
    d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=255)
    gap = Image.new("L", im.size, 0)
    ImageDraw.Draw(gap).polygon(ridge_polygon(c), fill=255)
    gap = gap.filter(ImageFilter.MaxFilter(int(c.units(0.04)) | 1))
    im.paste(0, mask=gap)
    d.rectangle([c.p(-0.3, HORIZON), c.p(1.3, 1.3)], fill=0)
    ridge = Image.new("L", im.size, 0)
    ImageDraw.Draw(ridge).polygon(ridge_polygon(c), fill=255)
    ImageDraw.Draw(ridge).rectangle([c.p(-0.3, HORIZON + 0.03), c.p(1.3, 1.3)], fill=0)
    im.paste(255, mask=ridge)
    out = Image.new("RGBA", im.size, (0, 0, 0, 0))
    out.putalpha(im)
    return out


def scene(px, u0=0.0, u1=1.0):
    c = Canvas(px, u0, u1)
    img = Image.alpha_composite(draw_background(c), draw_foreground(c))
    return c.done(img, px)


def write_ios(root):
    folder = root / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    master = scene(1024).convert("RGB")  # App Store rejects alpha
    for item in json.loads((folder / "Contents.json").read_text())["images"]:
        pt = float(item["size"].split("x")[0])
        px = round(pt * int(item["scale"][0]))
        img = master if px == 1024 else master.resize((px, px), Image.LANCZOS)
        img.save(folder / item["filename"])


DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def write_android(root):
    res = root / "android/app/src/main/res"
    for name, k in DENSITIES.items():
        folder = res / f"mipmap-{name}"
        folder.mkdir(exist_ok=True)
        layer = round(108 * k)
        c = Canvas(layer, -0.25, 1.25)
        c.done(draw_background(c), layer).save(folder / "ic_launcher_background.png")
        c.done(draw_foreground(c), layer).save(folder / "ic_launcher_foreground.png")
        c.done(draw_monochrome(c), layer).save(folder / "ic_launcher_monochrome.png")
        # Android 7.x has no adaptive icons: a rounded square of the iOS art.
        legacy = round(48 * k)
        art = scene(legacy)
        mask = Image.new("L", (legacy * SS, legacy * SS), 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, legacy * SS - 1, legacy * SS - 1], radius=legacy * SS * 0.18, fill=255)
        art.putalpha(mask.resize((legacy, legacy), Image.LANCZOS))
        art.save(folder / "ic_launcher.png")
    anydpi = res / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@mipmap/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        '</adaptive-icon>\n')
    # Play Console listing icon.
    scene(512).convert("RGB").save(root / "android/play-store-icon-512.png")


def preview(out):
    """Sheet: iOS mask, Android circle and squircle masks, small sizes, mono."""
    out.mkdir(parents=True, exist_ok=True)
    S = 360
    sheet = Image.new("RGB", (S * 4 + 50, S + 260), (236, 236, 236))
    ios = scene(S)
    m = Image.new("L", (S, S), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, S - 1, S - 1], radius=S * 0.225, fill=255)
    sheet.paste(ios, (10, 10), m)
    full = 540  # 108 dp layer at the same scale as the 72 dp window
    c = Canvas(full, -0.25, 1.25)
    android = Image.alpha_composite(draw_background(c), draw_foreground(c))
    android = c.done(android, full)
    crop = android.crop(((full - S) // 2,) * 2 + ((full + S) // 2,) * 2)
    circle = Image.new("L", (S, S), 0)
    ImageDraw.Draw(circle).ellipse([0, 0, S - 1, S - 1], fill=255)
    sheet.paste(crop, (S + 20, 10), circle)
    squircle = Image.new("L", (S, S), 0)
    ImageDraw.Draw(squircle).rounded_rectangle([0, 0, S - 1, S - 1], radius=S * 0.32, fill=255)
    sheet.paste(crop, (2 * S + 30, 10), squircle)
    mono = c.done(draw_monochrome(c), full).crop(((full - S) // 2,) * 2 + ((full + S) // 2,) * 2)
    tile = Image.new("RGB", (S, S), (220, 228, 214))
    ink = Image.new("RGB", (S, S), (38, 64, 40))
    tile.paste(ink, (0, 0), mono)
    sheet.paste(tile, (3 * S + 40, 10), circle)
    x = 10
    for px in (180, 120, 87, 60, 40, 29):
        small = scene(px)
        mm = Image.new("L", (px, px), 0)
        ImageDraw.Draw(mm).rounded_rectangle([0, 0, px - 1, px - 1], radius=px * 0.225, fill=255)
        sheet.paste(small, (x, S + 40), mm)
        x += px + 30
    sheet.save(out / "icon-preview.png")
    return out / "icon-preview.png"


if __name__ == "__main__":
    root = Path(__file__).resolve().parent.parent
    if "--preview" in sys.argv:
        print(preview(Path(sys.argv[sys.argv.index("--preview") + 1])))
    else:
        write_ios(root)
        write_android(root)
        print("icons written")
