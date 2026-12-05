#!/usr/bin/env python3
"""Generate the PistisAI agent avatar: a Greek-helmeted robot.

Run from the repo root:  python3 tool/brand/agent_avatar.py
Writes assets/images/agent_avatar{,_64,_128}.png. Requires Pillow.

The agent's face is a Corinthian silhouette (plume, dome, almond eye holes,
T nose guard, flared cheek plates) with robot cues (lenses, temple hinges,
forehead sensor, mouth grille). The product logo is the Stoa mark; this is
the agent only."""
import pathlib

from PIL import Image, ImageDraw

S = 1024
GOLD = (255, 215, 0, 255)
BRIGHT = (255, 228, 77, 255)
BRONZE = (176, 132, 18, 255)
DARK = (20, 22, 28, 255)
CREAM = (245, 230, 200, 255)

img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(img)


def sc(v):
    return v * S / 512


def poly(pts, fill):
    d.polygon([(sc(x), sc(y)) for x, y in pts], fill=fill)


def sym(pts, fill):
    poly(pts, fill)
    poly([(512 - x, y) for x, y in pts], fill)


def box(x0, y0, x1, y1, fill, r=0):
    bb = [sc(x0), sc(y0), sc(x1), sc(y1)]
    if r:
        d.rounded_rectangle(bb, radius=sc(r), fill=fill)
    else:
        d.rectangle(bb, fill=fill)


# ---------------- plume: tall, solid, serrated top -----------------------
poly([(196, 146), (202, 60), (216, 24), (244, 12), (268, 12), (296, 24),
      (310, 60), (316, 146)], BRONZE)
# three bristle cuts in the top edge
for x0 in (216, 246, 276):
    poly([(x0, 66), (x0 + 8, 44), (x0 + 16, 66), (x0 + 16, 100), (x0, 100)], DARK)
# plume base rail
box(186, 140, 326, 162, GOLD, r=8)

# ---------------- helmet silhouette -------------------------------------
poly([(256, 152), (330, 164), (362, 202), (374, 262), (372, 306),
      (358, 348), (352, 404), (344, 452), (168, 452), (160, 404),
      (154, 348), (140, 306), (138, 262), (150, 202), (182, 164)], GOLD)

# brow ridge (wide, bronze)
box(138, 292, 374, 318, BRONZE, r=10)
# dome top rim
poly([(256, 166), (322, 178), (348, 210), (356, 258), (256, 268),
      (156, 258), (164, 210), (190, 178)], BRIGHT)
poly([(256, 182), (312, 192), (336, 220), (342, 256), (256, 262),
      (170, 256), (176, 220), (200, 192)], GOLD)

# ---------------- eye holes: wide almonds -------------------------------
sym([(152, 322), (200, 312), (244, 326), (244, 356), (200, 370), (152, 356)], DARK)
# glow slit inside each almond
sym([(162, 330), (198, 324), (232, 332), (232, 348), (198, 356), (162, 348)], CREAM)
sym([(196, 340), (198, 324), (200, 340), (198, 356)], DARK)

# ---------------- T nose: brow band down to mouth -----------------------
poly([(238, 300), (274, 300), (268, 430), (244, 430)], BRONZE)
poly([(250, 310), (262, 310), (258, 420), (254, 420)], BRIGHT)

# ---------------- mouth: wide slot + grille -----------------------------
box(190, 430, 322, 452, DARK, r=9)
box(204, 458, 308, 466, BRONZE, r=4)
box(216, 472, 296, 478, BRONZE, r=3)

# ---------------- cheek plates: flared, closing the jaw -----------------
sym([(138, 318), (200, 318), (206, 372), (204, 430), (196, 452),
      (152, 452), (136, 404), (132, 348)], GOLD)
sym([(146, 336), (180, 336), (186, 380), (182, 424), (160, 424), (148, 380)], BRONZE)

# ---------------- chin bar closes the silhouette ------------------------
box(150, 452, 362, 474, BRONZE, r=10)
box(232, 458, 280, 468, DARK, r=5)

# ---------------- robot cues -------------------------------------------
for cx in (160, 352):
    d.ellipse([sc(cx - 12), sc(330), sc(cx + 12), sc(354)], fill=DARK)
    d.ellipse([sc(cx - 5), sc(337), sc(cx + 5), sc(347)], fill=CREAM)
# forehead sensor
d.ellipse([sc(242), sc(210), sc(270), sc(238)], fill=DARK)
d.ellipse([sc(250), sc(218), sc(262), sc(230)], fill=CREAM)

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "assets" / "images"
OUT.mkdir(parents=True, exist_ok=True)
out = img.resize((512, 512), Image.LANCZOS)
out.save(OUT / "agent_avatar.png")
out.resize((128, 128), Image.LANCZOS).save(OUT / "agent_avatar_128.png")
out.resize((64, 64), Image.LANCZOS).save(OUT / "agent_avatar_64.png")
print(f"wrote {OUT}/agent_avatar{{,_64,_128}}.png")
