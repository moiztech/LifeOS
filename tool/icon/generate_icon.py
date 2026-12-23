"""Draws the LifeOS icon set from one geometry.

Run from the project root:  python tool/icon/generate_icon.py
Outputs PNGs into assets/icon/. The in-app mark (lib/core/widgets/
lifeos_mark.dart) uses the same proportions.

The design: an obsidian glass tile, a polished silver ring (the "orbit" of a
life) with an opening at the upper right, where a glowing white orb sits.
"""

import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

SS = 4  # supersampling factor
OUT = os.path.join("assets", "icon")

# Geometry, as fractions of the tile size.
RING_RADIUS = 0.245
RING_WIDTH = 0.078
GAP_START = -78.0  # degrees, PIL convention (0 = +x, clockwise)
GAP_END = -12.0
ORB_ANGLE = -45.0
ORB_RADIUS = 0.064


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(len(a)))


def linear_gradient(size, top, bottom, angle_deg=90.0):
    """A gradient image; angle 90 runs top to bottom, 45 runs top-left to bottom-right."""
    w = h = size
    grad = Image.new("RGBA", (w, h))
    px = grad.load()
    a = math.radians(angle_deg)
    dx, dy = math.cos(a), math.sin(a)
    # Projection range over the square.
    corners = [(0, 0), (w, 0), (0, h), (w, h)]
    proj = [x * dx + y * dy for x, y in corners]
    lo, hi = min(proj), max(proj)
    for y in range(h):
        for x in range(w):
            t = ((x * dx + y * dy) - lo) / (hi - lo)
            px[x, y] = lerp(top, bottom, t)
    return grad


def fast_vertical_gradient(size, top, bottom):
    col = Image.new("RGBA", (1, 256))
    for i in range(256):
        col.putpixel((0, i), lerp(top, bottom, i / 255))
    return col.resize((size, size), Image.BICUBIC)


def fast_diagonal_gradient(size, a, b):
    small = linear_gradient(64, a, b, 45.0)
    return small.resize((size, size), Image.BICUBIC)


def radial_glow(size, center, radius, color, blur):
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center
    d.ellipse([cx - radius, cy - radius, cx + radius, cy + radius], fill=color)
    return layer.filter(ImageFilter.GaussianBlur(blur))


def ring_mask(size, scale=1.0):
    """Mask of the open ring with round caps, centred in a square canvas."""
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    c = size / 2
    r = RING_RADIUS * size * scale
    w = RING_WIDTH * size * scale
    box = [c - r, c - r, c + r, c + r]
    # Draw the long arc from the end of the gap round to its start.
    d.arc(box, start=GAP_END, end=GAP_START + 360, fill=255, width=int(w))
    # PIL draws the arc stroke inside the box; recentre the caps on the stroke.
    mid = r - w / 2
    for ang in (GAP_START, GAP_END):
        a = math.radians(ang)
        x, y = c + mid * math.cos(a), c + mid * math.sin(a)
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=255)
    return m


def orb_center(size, scale=1.0):
    c = size / 2
    r = RING_RADIUS * size * scale
    w = RING_WIDTH * size * scale
    mid = r - w / 2
    a = math.radians(ORB_ANGLE)
    return c + mid * math.cos(a), c + mid * math.sin(a)


def draw_mark(size, scale=1.0, glow=True, mono=False):
    """The ring and orb on a transparent canvas."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    mask = ring_mask(size, scale)
    if mono:
        white = Image.new("RGBA", (size, size), (255, 255, 255, 255))
        canvas.paste(white, (0, 0), mask)
    else:
        # Polished silver: bright top-left, cooler steel bottom-right.
        silver = fast_diagonal_gradient(size, (255, 255, 255, 255), (150, 152, 160, 255))
        # Soft shadow under the ring for depth.
        shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        shadow.paste(Image.new("RGBA", (size, size), (0, 0, 0, 150)), (0, int(size * 0.012)), mask)
        canvas = Image.alpha_composite(canvas, shadow.filter(ImageFilter.GaussianBlur(size * 0.014)))
        ring = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        ring.paste(silver, (0, 0), mask)
        # A thin specular line along the upper edge of the ring.
        inner = mask.filter(ImageFilter.GaussianBlur(size * 0.006))
        spec = ImageChops.subtract(mask, ImageChops.offset(inner, 0, int(size * 0.008)))
        spec_layer = Image.new("RGBA", (size, size), (255, 255, 255, 0))
        spec_layer.putalpha(spec.point(lambda v: int(v * 0.85)))
        canvas = Image.alpha_composite(canvas, ring)
        canvas = Image.alpha_composite(canvas, spec_layer)

    ox, oy = orb_center(size, scale)
    orb_r = ORB_RADIUS * size * scale
    if glow and not mono:
        canvas = Image.alpha_composite(
            canvas, radial_glow(size, (ox, oy), orb_r * 2.6, (255, 255, 255, 70), orb_r * 1.4)
        )
        canvas = Image.alpha_composite(
            canvas, radial_glow(size, (ox, oy), orb_r * 1.5, (255, 255, 255, 150), orb_r * 0.6)
        )
    d = ImageDraw.Draw(canvas)
    d.ellipse([ox - orb_r, oy - orb_r, ox + orb_r, oy + orb_r], fill=(255, 255, 255, 255))
    return canvas


def obsidian_background(size, rounded):
    bg = fast_vertical_gradient(size, (58, 58, 64, 255), (6, 6, 8, 255))
    # Upper-left sheen, like light caught in thick glass.
    sheen = radial_glow(size, (size * 0.28, size * 0.12), size * 0.55, (255, 255, 255, 46), size * 0.16)
    bg = Image.alpha_composite(bg, sheen)
    # Faint cool reflection at the bottom edge.
    low = radial_glow(size, (size * 0.5, size * 1.05), size * 0.45, (190, 200, 220, 26), size * 0.12)
    bg = Image.alpha_composite(bg, low)
    if rounded:
        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=int(size * 0.2237), fill=255)
        # Hairline highlight around the rim.
        rim = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        ImageDraw.Draw(rim).rounded_rectangle(
            [size * 0.004, size * 0.004, size * 0.996, size * 0.996],
            radius=int(size * 0.22),
            outline=(255, 255, 255, 40),
            width=max(2, int(size * 0.004)),
        )
        bg = Image.alpha_composite(bg, rim)
        out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        out.paste(bg, (0, 0), mask)
        return out
    return bg


def save(img, name, final):
    img.resize((final, final), Image.LANCZOS).save(os.path.join(OUT, name))
    print("wrote", name)


def main():
    os.makedirs(OUT, exist_ok=True)
    big = 1024 * SS

    # Full icon (legacy launchers and in-app use).
    icon = Image.alpha_composite(obsidian_background(big, True), draw_mark(big))
    save(icon, "app_icon.png", 1024)

    # Adaptive layers: the launcher masks the tile; keep the mark in the safe zone.
    save(obsidian_background(big, False), "adaptive_background.png", 1024)
    save(draw_mark(big, scale=0.84), "adaptive_foreground.png", 1024)
    save(draw_mark(big, scale=0.84, glow=False, mono=True), "adaptive_monochrome.png", 1024)

    # Android 12+ splash: a glossy disc that fits the 768px circle of 1152.
    s = 1152 * SS
    disc = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    tile = obsidian_background(s, False)
    dmask = Image.new("L", (s, s), 0)
    pad = int(s * 0.19)
    ImageDraw.Draw(dmask).ellipse([pad, pad, s - pad, s - pad], fill=255)
    disc.paste(tile, (0, 0), dmask)
    disc = Image.alpha_composite(disc, draw_mark(s, scale=0.62))
    save(disc, "splash_android12.png", 1152)

    # Pre-Android 12 splash: the rounded tile on its own.
    save(icon, "splash_logo.png", 512)


if __name__ == "__main__":
    main()
