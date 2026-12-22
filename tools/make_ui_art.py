#!/usr/bin/env python3
"""Generate the pixel-art UI kit for the shop, the arena and the menu.

    python3 tools/make_ui_art.py

This is the Balatro-ish look: chunky bevelled panels in saturated colours,
gold buttons you can see the edge of, a patterned felt floor, a coin you
can count, and ribbons instead of plain labels.

## Why the frames look the way they do

Every panel and button is drawn as a NINE-SLICE. Godot's StyleBoxTexture
stretches the middle of the texture and repeats the edges, so the middle of
a panel must be a FLAT colour and the edges must be EVEN BANDS — otherwise
the border smears into the fill when the panel is resized.

The layout, from the outside in, is the same on all four sides:

    4px  INK    the dark outline
    4px  bevel  light on the top/left, dark on the bottom/right
   rest  fill    flat, stretches

So a panel is 64x64 with the fill from 8..55, and Godot's texture margins
are 8 on every side. The rounded corners live in the 8x8 corner patches,
which Godot draws 1:1, so they stay round no matter how wide the panel
gets. Get the margins wrong and the corners smear into an oval — which is
exactly what the first version of this kit did.

The kit is drawn here rather than clicked out by hand because the border,
the bevel and the flat centre have to agree with each other exactly. The
.aseprite sources in art/ui/src/ are made from these PNGs with LibreSprite,
so the art can still be edited by hand.

Output:
    art/ui/<name>.png    the kit
    art/ui/_sheet.png    a contact sheet, for reviewing it at size
"""

import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

# The drawing helpers live with the dice art, so both generators agree on
# how a pixel is written and how a colour is converted.
from make_die_art import (  # noqa: E402
    mix,
    rounded_rect_test,
    shade,
    write_png,
)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, "art", "ui")
SHEET = os.path.join(OUT_DIR, "_sheet.png")


# --------------------------------------------------------------------------
# Palette — Balatro-ish: a dark room, cream cards, saturated accents
# --------------------------------------------------------------------------

BG_DEEP = (26, 28, 46, 255)
BG_DEEP_LIGHT = (36, 39, 62, 255)
BG_DEEP_DARK = (16, 17, 30, 255)

CREAM = (238, 228, 205, 255)
INK = (22, 20, 34, 255)

BLUE = (54, 118, 214, 255)
GREEN = (60, 168, 106, 255)
PURPLE = (134, 92, 200, 255)
RED = (206, 58, 74, 255)
GOLD = (240, 190, 70, 255)

# The panels are DARKER versions of the accents than the buttons are.
# A mid-bright blue with a cream label on it is unreadable once the bevel
# lightens the top edge; these are dark enough that cream text has
# contrast everywhere, which is what the shop's section panels need.
DEEP_BLUE = (34, 66, 150, 255)
DEEP_GREEN = (28, 96, 60, 255)
DEEP_PURPLE = (78, 46, 134, 255)
DEEP_RED = (140, 42, 52, 255)
DEEP_GOLD = (176, 130, 32, 255)

# The slate the shop's cards and the HUD panels are cut from.
SLATE = (48, 60, 90, 255)

BLIND_SMALL = (54, 118, 214, 255)
BLIND_BIG = (206, 58, 74, 255)
BLIND_BOSS = (134, 92, 200, 255)

# The frame geometry, in pixels. Godot's texture margins are set to
# BORDER + BEVEL so the flat centre is the only thing that stretches.
BORDER = 4
BEVEL = 4
MARGIN = BORDER + BEVEL  # 8
PANEL_SIZE = 64
BUTTON_SIZE = 48
CORNER_RADIUS = 8


def blank(width, height):
    return [[(0, 0, 0, 0) for _ in range(width)] for _ in range(height)]


# --------------------------------------------------------------------------
# Frames
# --------------------------------------------------------------------------


def draw_frame(size, fill, border=INK, radius=CORNER_RADIUS, bevel_light=0.30,
               bevel_dark=0.34, alpha=255):
    """A nine-slice panel face.

    `fill` must be flat and must reach the centre of the texture, because
    that is the part Godot stretches. The four corners are cut to a radius
    so the panel reads as a rounded card.

    Returns (pixels, centre_colour).
    """
    px = blank(size, size)
    fill_px = (fill[0], fill[1], fill[2], alpha)
    light = shade(fill_px, bevel_light)
    dark = shade(fill_px, bevel_dark)

    inner = size - 1
    for y in range(size):
        for x in range(size):
            if not rounded_rect_test(x, y, 0, 0, inner, inner, radius):
                continue
            # Distance from the shape's edge, measured in bands.
            if x < BORDER or x >= size - BORDER or y < BORDER or y >= size - BORDER:
                px[y][x] = (border[0], border[1], border[2], alpha)
                continue
            on_top = y < BORDER + BEVEL
            on_bottom = y >= size - BORDER - BEVEL
            on_left = x < BORDER + BEVEL
            on_right = x >= size - BORDER - BEVEL
            if on_top or on_left:
                px[y][x] = light
            elif on_bottom or on_right:
                px[y][x] = dark
            else:
                px[y][x] = fill_px
    return px, fill_px


def draw_panel(fill, **kwargs):
    px, _ = draw_frame(PANEL_SIZE, fill, **kwargs)
    return px


def draw_button(fill, **kwargs):
    px, _ = draw_frame(BUTTON_SIZE, fill, radius=6, **kwargs)
    return px


def draw_coin(size=28):
    """A gold chip with a pip on it, so it reads as money at a glance."""
    px = blank(size, size)
    cx = (size - 1) / 2.0
    radius = size / 2.0 - 1.0
    for y in range(size):
        for x in range(size):
            d = ((x - cx) ** 2 + (y - cx) ** 2) ** 0.5
            if d > radius:
                continue
            if d > radius - 1.4:
                px[y][x] = shade(GOLD, -0.42)
            elif d > radius - 3.0:
                px[y][x] = GOLD
            else:
                px[y][x] = shade(GOLD, 0.16)
    pip = shade(GOLD, -0.55)
    c = size // 2
    for y in range(c - 3, c + 3):
        for x in range(c - 3, c + 3):
            if abs(x - c) + abs(y - c) <= 3:
                px[y][x] = pip
    return px


def draw_pattern(size=32):
    """A tileable felt for the shop's background.

    The weave is built from modulo arithmetic on the tile size, so it
    repeats without a seam.
    """
    px = blank(size, size)
    for y in range(size):
        for x in range(size):
            colour = BG_DEEP
            if (x + y) % 8 == 0:
                colour = BG_DEEP_LIGHT
            elif (x - y) % 8 == 0:
                colour = BG_DEEP_DARK
            px[y][x] = colour
    return px


def draw_badge(fill, size=32):
    """A blind badge — Small is blue, Big is red, Boss is purple.

    These are the three colours Balatro uses for its blinds, so the colour
    alone tells you what kind of blind you are up against.
    """
    px, _ = draw_frame(size, fill, radius=6, bevel_light=0.34, bevel_dark=0.34)
    return px


def draw_ribbon(width=256, height=48, fill=GOLD):
    """A ribbon with swallow-tail ends, for the screen title.

    The notch is a triangle bitten OUT of each end, apex pointing inward.
    The first version of this drew the triangles sticking out, which read
    as a bowtie.
    """
    px = blank(width, height)
    notch = 20
    for y in range(height):
        for x in range(width):
            # Cut the V out of the ends.
            if x < notch:
                if abs(y - (height - 1) / 2.0) < notch - x:
                    continue
            if x > width - 1 - notch:
                if abs(y - (height - 1) / 2.0) < notch - (width - 1 - x):
                    continue
            if y < BORDER or y >= height - BORDER or x < BORDER or x >= width - BORDER:
                px[y][x] = INK
                continue
            if y < BORDER + BEVEL or x < BORDER + BEVEL:
                px[y][x] = shade(fill, 0.28)
            elif y >= height - BORDER - BEVEL or x >= width - BORDER - BEVEL:
                px[y][x] = shade(fill, -0.30)
            else:
                px[y][x] = fill
    return px


def draw_divider(width=128, height=12, fill=GOLD):
    """A small ornamental rule — a line with a diamond in the middle."""
    px = blank(width, height)
    mid = width // 2
    for x in range(width):
        if x < mid - 6 or x > mid + 6:
            for y in (5, 6):
                px[y][x] = shade(fill, -0.25)
    for y in range(height):
        for x in range(mid - 4, mid + 5):
            if abs(x - mid) + abs(y - 5) <= 4:
                px[y][x] = fill
    return px


def draw_sparkle(size=10, fill=GOLD):
    """A four-point sparkle, for scattering around a header."""
    px = blank(size, size)
    c = (size - 1) // 2
    for i in range(size):
        px[c][i] = fill
        px[i][c] = fill
    for d in (-1, 1):
        px[c + d][c + d] = shade(fill, 0.45)
    return px


def draw_card_back(size=64):
    """The back of a playing card, for the shop's empty loadout slots."""
    px = blank(size, size)
    fill = (44, 62, 96, 255)
    px, _ = draw_frame(size, fill, radius=8, bevel_light=0.26, bevel_dark=0.30)
    # A little lattice inside the frame.
    for y in range(12, size - 12):
        for x in range(12, size - 12):
            if (x + y) % 8 == 0:
                px[y][x] = shade(fill, 0.16)
    return px


# --------------------------------------------------------------------------
# Contact sheet
# --------------------------------------------------------------------------


def build_sheet(items, scale=2, cols=6):
    """A contact sheet of everything in the kit, at a readable size."""
    pad = 12
    cell_w = max(len(s[0]) for _, s, _ in items) * scale + pad
    cell_h = max(len(s) for _, s, _ in items) * scale + pad + 12
    rows = (len(items) + cols - 1) // cols
    width = cols * cell_w + pad
    height = rows * cell_h + pad
    sheet = [[(44, 46, 62, 255) for _ in range(width)] for _ in range(height)]

    for index, (_, sprite, _) in enumerate(items):
        sw = len(sprite[0])
        sh = len(sprite)
        ox = pad + (index % cols) * cell_w
        oy = pad + (index // cols) * cell_h
        for y in range(sh):
            for x in range(sw):
                r, g, b, a = sprite[y][x]
                if a == 0:
                    continue
                for sy in range(scale):
                    for sx in range(scale):
                        py = oy + y * scale + sy
                        px = ox + x * scale + sx
                        if 0 <= py < height and 0 <= px < width:
                            sheet[py][px] = (r, g, b, 255)
    return sheet


# --------------------------------------------------------------------------


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    items = []

    def emit(name, sprite):
        path = os.path.join(OUT_DIR, "%s.png" % name)
        write_png(path, len(sprite[0]), len(sprite), sprite)
        items.append((name, sprite, len(sprite[0])))
        print("wrote %s" % os.path.relpath(path, ROOT))

    # The felt of the shop.
    emit("pattern", draw_pattern(32))

    # Panels. The cream one is for cards and text; the saturated ones are
    # for sections, and they are where the colour comes from.
    emit("panel_cream", draw_panel(CREAM))
    emit("panel_blue", draw_panel(DEEP_BLUE))
    emit("panel_green", draw_panel(DEEP_GREEN))
    emit("panel_purple", draw_panel(DEEP_PURPLE))
    emit("panel_red", draw_panel(DEEP_RED))
    emit("panel_gold", draw_panel(DEEP_GOLD))
    emit("panel_dark", draw_panel(SLATE))

    # Buttons. One art per colour; Godot's StyleBoxTexture.modulate_color
    # gives the hover and pressed variants for free.
    emit("button_gold", draw_button(GOLD))
    emit("button_blue", draw_button(BLUE))
    emit("button_green", draw_button(GREEN))
    emit("button_red", draw_button(RED))
    emit("button_dark", draw_button(BG_DEEP))

    # The blind badges.
    emit("blind_small", draw_badge(BLIND_SMALL))
    emit("blind_big", draw_badge(BLIND_BIG))
    emit("blind_boss", draw_badge(BLIND_BOSS))

    # Loose pieces.
    emit("coin", draw_coin(28))
    emit("ribbon", draw_ribbon())
    emit("divider", draw_divider())
    emit("sparkle", draw_sparkle())
    emit("card_back", draw_card_back())

    sheet = build_sheet(items)
    write_png(SHEET, len(sheet[0]), len(sheet), sheet)
    print("wrote %s" % os.path.relpath(SHEET, ROOT))


if __name__ == "__main__":
    main()
