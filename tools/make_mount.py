#!/usr/bin/env python3
"""Draws the wide Mount picture for the Alt bar's Space key (a macro named Mount, Jobs.lua): a Felsteed's head in purple
fel fire charging right, its burning mane streaming back across the key as a fire trail. His Purple to pink colours
(#BD93F9 to #FF79C6). Drawn at 2048 x 512, saved as a 512 x 128 TGA (4:1, the Space key's shape).
Usage: make_mount.py <icons_dir> [preview_dir]"""
import math
import random
import sys
from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H = 2048, 512
OUT = sys.argv[1]
PREVIEW = sys.argv[2] if len(sys.argv) > 2 else OUT
random.seed(7)  # (the same flames every run)


def blank():
    return Image.new("L", (W, H), 0)


def solid(rgb, a=255):
    return Image.new("RGBA", (W, H), rgb + (a,))


def paint(base, mask, fill):
    base.alpha_composite(Image.composite(fill, Image.new("RGBA", (W, H), (0, 0, 0, 0)), mask))


def hgrad(stops):
    """A left to right gradient through (x fraction, rgb) stops."""
    g = Image.new("RGBA", (W, H))
    d = ImageDraw.Draw(g)
    for x in range(W):
        t = x / (W - 1)
        for (t0, c0), (t1, c1) in zip(stops, stops[1:]):
            if t0 <= t <= t1:
                u = (t - t0) / max(1e-6, t1 - t0)
                d.line([(x, 0), (x, H)], fill=tuple(int(c0[i] + (c1[i] - c0[i]) * u) for i in range(3)) + (255,))
                break
    return g


def background():
    img = Image.new("RGB", (W, H))
    px = img.load()
    cx, cy = W * 0.78, H * 0.5
    for y in range(H):
        for x in range(W):
            d = math.hypot((x - cx) / 2.2, y - cy) / (W * 0.42)
            t = min(1.0, d) ** 1.1
            inner, outer = (58, 22, 84), (8, 4, 14)
            px[x, y] = tuple(int(inner[i] + (outer[i] - inner[i]) * t) for i in range(3))
    return img.convert("RGBA")


def catmull(points, steps=14):
    """A smooth closed curve through the points."""
    out = []
    n = len(points)
    for i in range(n):
        p0, p1, p2, p3 = points[i - 1], points[i], points[(i + 1) % n], points[(i + 2) % n]
        for s in range(steps):
            t = s / steps
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                                    + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3) for k in range(2)))
    return out


# The head and neck, facing right, in a 512 box (x right, y down); placed and scaled below.
HEAD = [(-70, 570), (-30, 480), (20, 380), (70, 280), (120, 190), (168, 122), (200, 96), (212, 60), (232, 8),
        (250, 58), (262, 94), (300, 130), (352, 190), (404, 256), (450, 318), (484, 366), (500, 396), (494, 426),
        (474, 442), (446, 442), (452, 458), (426, 472), (392, 468), (350, 456), (316, 450), (276, 446), (240, 428),
        (216, 396), (204, 364), (188, 384), (160, 450), (130, 570)]
EAR2 = [(168, 112), (180, 40), (192, 22), (204, 70), (206, 100)]  # (the far ear, behind)
# where the mane grows: the back of the neck, from the poll down
MANE = [(196, 100), (168, 122), (140, 160), (112, 204), (86, 250), (60, 298), (36, 346), (12, 396), (-12, 446)]
EYE, NOSTRIL = (296, 178), (470, 394)
CHEEK = (268, 372)
HX, HY, HS = 1538, 0, 0.9  # (where the head sits: x, y, scale)


def place(p):
    return (HX + p[0] * HS, HY + p[1] * HS)


def flame(mask, x0, y0, length, thick, wobble, freq, phase, rise):
    """One tongue of fire from (x0, y0) streaming left, tapering to a point."""
    top, bottom = [], []
    n = 60
    for i in range(n + 1):
        t = i / n
        x = x0 - length * t
        y = y0 - rise * t * t + wobble * math.sin(freq * t * math.pi * 2 + phase) * t
        w = thick * (1 - t) ** 0.85 * (0.75 + 0.25 * math.sin(t * 9 + phase))
        top.append((x, y - w))
        bottom.append((x, y + w))
    ImageDraw.Draw(mask).polygon(top + bottom[::-1], fill=255)


def fire():
    """The mane and the trail: three layers (glow, flame, hot core) of the same tongues."""
    outer, core = blank(), blank()
    for i, p in enumerate(MANE):
        x, y = place(p)
        for k in range(2):
            length = random.uniform(900, 1650) * (1.15 - i / len(MANE) * 0.4)
            thick = random.uniform(30, 46)
            wob = random.uniform(10, 26)
            freq = random.uniform(0.8, 1.8)
            ph = random.uniform(0, math.tau)
            rise = random.uniform(-40, 90)
            yy = y + random.uniform(-10, 10)
            flame(outer, x + 20, yy, length, thick, wob, freq, ph, rise)
            flame(core, x + 14, yy, length * 0.6, thick * 0.42, wob, freq, ph, rise * 0.6)
    # a crest of fire licking up between the ears and down the neck
    for p in MANE[:5]:
        x, y = place(p)
        for k in range(2):
            L = random.uniform(120, 260)
            flame(outer, x + 10, y - 4, L, random.uniform(14, 22), random.uniform(10, 30), 1.2, random.uniform(0, 6), L * 0.6)
    return outer, core


def head_mask():
    m = blank()
    ImageDraw.Draw(m).polygon([place(p) for p in catmull(HEAD)], fill=255)
    return m


def shift(mask, dx, dy):
    return ImageChops.offset(mask, dx, dy)


def main():
    img = background()
    outer, core = fire()
    hm = head_mask()

    # speed streaks behind it, faint
    streaks = blank()
    d = ImageDraw.Draw(streaks)
    for _ in range(16):
        y = random.uniform(60, H - 60)
        x1 = random.uniform(80, 900)
        d.line([(x1, y), (x1 + random.uniform(200, 520), y)], fill=255, width=random.choice((3, 4, 6)))
    paint(img, streaks.filter(ImageFilter.GaussianBlur(3)).point(lambda v: v * 60 // 255), solid((210, 160, 255)))

    # the fire: wide glow, the flame in purple to pink, the hot core
    paint(img, outer.filter(ImageFilter.GaussianBlur(40)), solid((150, 60, 230)))
    flame_fill = hgrad([(0.0, (90, 30, 170)), (0.35, (189, 147, 249)), (0.62, (255, 121, 198)), (1.0, (255, 170, 225))])
    paint(img, outer.filter(ImageFilter.GaussianBlur(9)), flame_fill)
    core_fill = hgrad([(0.0, (200, 160, 255)), (0.5, (255, 200, 235)), (1.0, (255, 245, 252))])
    paint(img, core.filter(ImageFilter.GaussianBlur(10)), core_fill)

    # the head: a glow behind it, the dark steed, a pink rim where the fire lights it from behind, an inner rim of purple
    paint(img, hm.filter(ImageFilter.GaussianBlur(28)), solid((255, 121, 198), 200))
    ear2 = blank()
    ImageDraw.Draw(ear2).polygon([place(p) for p in EAR2], fill=255)
    paint(img, ear2.filter(ImageFilter.GaussianBlur(2)), solid((12, 5, 18)))
    paint(img, ImageChops.subtract(ear2, shift(ear2, 8, 4)).filter(ImageFilter.GaussianBlur(2)), solid((189, 147, 249)))
    body = Image.new("RGBA", (W, H))
    bd = ImageDraw.Draw(body)
    for y in range(H):
        t = y / (H - 1)
        bd.line([(0, y), (W, y)], fill=(int(34 - 20 * t), int(14 - 8 * t), int(48 - 28 * t), 255))
    paint(img, hm, body)
    rim = ImageChops.subtract(hm, shift(hm, 12, 6)).filter(ImageFilter.GaussianBlur(2))
    paint(img, rim, solid((255, 150, 215)))
    rim2 = ImageChops.subtract(hm, shift(hm, -8, -10)).filter(ImageFilter.GaussianBlur(3))
    paint(img, rim2.point(lambda v: v * 150 // 255), solid((189, 147, 249)))

    # the round jaw catches a little purple light, so the head reads as a head; a faint arc along its edge
    cx, cy = place(CHEEK)
    ch = blank()
    ImageDraw.Draw(ch).ellipse([cx - 78, cy - 66, cx + 78, cy + 66], fill=255)
    ch = ImageChops.multiply(ch.filter(ImageFilter.GaussianBlur(26)), hm)
    paint(img, ch.point(lambda v: v * 70 // 255), solid((189, 147, 249)))
    arc = blank()
    ImageDraw.Draw(arc).arc([cx - 70, cy - 62, cx + 70, cy + 62], 120, 330, fill=255, width=5)
    paint(img, ImageChops.multiply(arc.filter(ImageFilter.GaussianBlur(2)), hm).point(lambda v: v * 110 // 255),
          solid((189, 147, 249)))

    # the mane burns over the crest of the neck, so the fire grows out of it
    crest, crest_core = blank(), blank()
    for p in MANE[:-1]:
        x, y = place(p)
        L = random.uniform(160, 300)
        ph = random.uniform(0, 6)
        flame(crest, x + 30, y + 4, L, random.uniform(20, 30), random.uniform(8, 18), 1.3, ph, L * 0.35)
        flame(crest_core, x + 22, y + 4, L * 0.55, 9, 8, 1.3, ph, L * 0.2)
    paint(img, crest.filter(ImageFilter.GaussianBlur(14)), solid((200, 90, 240)))
    paint(img, crest.filter(ImageFilter.GaussianBlur(5)), flame_fill)
    paint(img, crest_core.filter(ImageFilter.GaussianBlur(5)), core_fill)

    # the eye and the nostril burn white-pink
    for (p, r, glow) in ((EYE, 17, 46), (NOSTRIL, 10, 30)):
        x, y = place(p)
        g = blank()
        ImageDraw.Draw(g).ellipse([x - r * 1.5, y - r, x + r * 1.5, y + r], fill=255)
        paint(img, g.filter(ImageFilter.GaussianBlur(glow)), solid((255, 121, 198)))
        paint(img, g.filter(ImageFilter.GaussianBlur(3)), solid((255, 235, 250)))

    # a soft dark edge all round, as the game's icons have
    v = blank()
    vd = ImageDraw.Draw(v)
    for i in range(40):
        a = int(150 * (1 - i / 40) ** 2)
        vd.rectangle([i, i, W - 1 - i, H - 1 - i], outline=a, width=1)
    paint(img, v, solid((0, 0, 0)))

    img.save(f"{PREVIEW}/mount-2048.png")
    small = img.resize((512, 128), Image.LANCZOS).convert("RGBA")
    small.save(f"{OUT}/mount.tga")
    small.save(f"{PREVIEW}/mount-preview.png")
    print("ok")


main()
