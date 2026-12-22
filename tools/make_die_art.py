#!/usr/bin/env python3
"""Generate the pixel-art die icons.

    python3 tools/make_die_art.py

The art is generated from the game's OWN colour data — dice_variants.gd — so
a variant's icon can never disagree with its 3D die. Nothing here is a blob
of hand-tuned hex: change a colour in the game and re-run this.

Output:
    art/dice/<variant>.png   32x32 RGBA, the icon the game uses
    art/dice/_sheet.png      a contact sheet, for reviewing them at size

The PNGs are the source the game imports. Editable .aseprite sources live
beside them in art/dice/src/ — see tools/make_die_art.sh, which turns the
PNGs into .aseprite with LibreSprite so they can be edited by hand.

Everything is stdlib only: PNG is written by hand with zlib.
"""

import os
import re
import struct
import sys
import zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, "art", "dice")
SHEET = os.path.join(OUT_DIR, "_sheet.png")

SIZE = 32
BODY = (4, 4, 27, 27)  # x0, y0, x1, y1
RADIUS = 5
PIP = 4


# --------------------------------------------------------------------------
# PNG output
# --------------------------------------------------------------------------


def write_png(path, width, height, rows):
    """Write an RGBA PNG. `rows` is a list of rows, each a list of (r,g,b,a)."""
    raw = bytearray()
    for row in rows:
        raw.append(0)  # filter type: none
        for r, g, b, a in row:
            raw += bytes((r, g, b, a))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(
            ">I", zlib.crc32(body) & 0xFFFFFFFF
        )

    out = b"\x89PNG\r\n\x1a\n"
    out += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    out += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    out += chunk(b"IEND", b"")
    with open(path, "wb") as handle:
        handle.write(out)


# --------------------------------------------------------------------------
# Colour helpers
# --------------------------------------------------------------------------


def parse_colour(text):
    """Parse a Godot Color(r, g, b) or Color(r, g, b, a) literal."""
    parts = [float(p) for p in re.findall(r"-?\d*\.?\d+", text)]
    if len(parts) == 3:
        parts.append(1.0)
    return tuple(parts[:4])


def linear_to_srgb(c):
    if c <= 0.0031308:
        return 12.92 * c
    return 1.055 * (c ** (1 / 2.4)) - 0.055


def to_bytes(colour):
    """Godot float colour -> an (r,g,b,a) byte tuple, through sRGB.

    The values in dice_variants.gd are linear, and the pixels the player sees
    in the 3D arena go through the same conversion. Doing it here too is what
    makes the icon match the die.
    """
    r, g, b, a = colour
    return (
        max(0, min(255, int(round(linear_to_srgb(r) * 255)))),
        max(0, min(255, int(round(linear_to_srgb(g) * 255)))),
        max(0, min(255, int(round(linear_to_srgb(b) * 255)))),
        max(0, min(255, int(round(a * 255)))),
    )


def mix(a, b, t):
    """Blend two byte colours. Kept as ints — PNG pixels are bytes."""
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(4))


def shade(colour, amount):
    """Lighten (amount > 0) or darken (amount < 0) a colour."""
    if amount >= 0:
        return mix(colour, (255, 255, 255, colour[3]), amount)
    return mix(colour, (0, 0, 0, colour[3]), -amount)


# --------------------------------------------------------------------------
# Drawing
# --------------------------------------------------------------------------


def blank():
    return [[(0, 0, 0, 0) for _ in range(SIZE)] for _ in range(SIZE)]


def rounded_rect_test(x, y, x0, y0, x1, y1, radius):
    """Is (x, y) inside a rounded rectangle?

    Only the corner region the point is actually in matters. Testing the
    distance to ALL four corners collapses the shape into an hourglass,
    because a point near the top-left is also far from the top-right.
    """
    if x < x0 or x > x1 or y < y0 or y > y1:
        return False
    cx = None
    if x < x0 + radius:
        cx = x0 + radius
    elif x > x1 - radius:
        cx = x1 - radius
    if cx is None:
        return True
    cy = None
    if y < y0 + radius:
        cy = y0 + radius
    elif y > y1 - radius:
        cy = y1 - radius
    if cy is None:
        return True
    return (x - cx) ** 2 + (y - cy) ** 2 <= radius * radius


def draw_die(body, pip, emission=None):
    """Draw one die icon: a rounded body with a bevel and six pips."""
    px = blank()
    x0, y0, x1, y1 = BODY

    body_px = to_bytes(body)
    pip_px = to_bytes(pip)
    # The body needs to survive a dark background. A near-black die gets a
    # brighter edge so its shape still reads in the shop.
    darkness = (body_px[0] + body_px[1] + body_px[2]) / 3.0
    edge = body_px if darkness > 42 else shade(pip_px, 0.25)
    outline = shade(edge, -0.55) if darkness > 42 else shade(edge, -0.2)

    for y in range(SIZE):
        for x in range(SIZE):
            if not rounded_rect_test(x, y, x0, y0, x1, y1, RADIUS):
                continue
            # Outline: the ring just inside the shape.
            on_edge = not (
                rounded_rect_test(x, y, x0 + 1, y0 + 1, x1 - 1, y1 - 1, RADIUS)
            )
            if on_edge:
                px[y][x] = outline
                continue
            # Bevel: light on the top and left, dark on the bottom and right.
            on_top = y <= y0 + 1
            on_left = x <= x0 + 1
            on_bottom = y >= y1 - 1
            on_right = x >= x1 - 1
            if on_top or on_left:
                px[y][x] = shade(body_px, 0.22)
            elif on_bottom or on_right:
                px[y][x] = shade(body_px, -0.28)
            else:
                px[y][x] = body_px

    # A soft glow behind the pips for the dice that emit light.
    if emission is not None:
        glow = to_bytes(emission)
        for y in range(SIZE):
            for x in range(SIZE):
                if px[y][x][3] == 0:
                    continue
                px[y][x] = mix(px[y][x], glow, 0.22)

    # Six pips: two columns, three rows — the classic face. Each pip is a
    # 4x4 block with its corners dropped, which is as round as a pip gets at
    # this size.
    pip_cols = (8, 20)
    pip_rows = (8, 14, 20)
    for cy in pip_rows:
        for cx in pip_cols:
            for y in range(cy, cy + PIP):
                for x in range(cx, cx + PIP):
                    is_corner = (x in (cx, cx + PIP - 1)) and (
                        y in (cy, cy + PIP - 1)
                    )
                    if is_corner:
                        continue
                    px[y][x] = pip_px

    return px


# --------------------------------------------------------------------------
# Read the game's own variant data
# --------------------------------------------------------------------------


def load_variants():
    """Pull the colour data straight out of dice_variants.gd."""
    path = os.path.join(ROOT, "dice_variants.gd")
    with open(path, "r") as handle:
        text = handle.read()

    variants = {}
    block = re.search(r"const SPECS := \{(.*?)\n\}", text, re.S)
    if not block:
        print("could not find SPECS in dice_variants.gd")
        sys.exit(1)

    # Each entry starts with "\t\"name\": \"...\","
    for match in re.finditer(
        r'\t"(\w+)": \{\n(.*?)\n\t\},', block.group(1), re.S
    ):
        variant_id = match.group(1)
        body = match.group(2)
        entry = {}
        for key in ("body_color", "pip_color", "accent"):
            found = re.search(r'"%s": (Color\([^)]*\))' % key, body)
            if found:
                entry[key] = parse_colour(found.group(1))
        found = re.search(r'"pip_emission": (Color\([^)]*\))', body)
        if found:
            entry["pip_emission"] = parse_colour(found.group(1))
        variants[variant_id] = entry

    ids = re.search(r"const VARIANT_IDS := \[(.*?)\]", text, re.S)
    order = re.findall(r'"(\w+)"', ids.group(1)) if ids else sorted(variants)
    return order, variants


# --------------------------------------------------------------------------
# Contact sheet
# --------------------------------------------------------------------------


def build_sheet(order, sprites, scale=3):
    """A contact sheet, so the icons can be reviewed at a readable size."""
    cols = 6
    rows = (len(order) + cols - 1) // cols
    cell = SIZE * scale + 10
    width = cols * cell + 10
    height = rows * cell + 10
    sheet = [[(18, 18, 22, 255) for _ in range(width)] for _ in range(height)]

    for index, variant_id in enumerate(order):
        sprite = sprites[variant_id]
        cx = 10 + (index % cols) * cell
        cy = 10 + (index // cols) * cell
        for y in range(SIZE):
            for x in range(SIZE):
                r, g, b, a = sprite[y][x]
                if a == 0:
                    continue
                for sy in range(scale):
                    for sx in range(scale):
                        py = cy + y * scale + sy
                        px = cx + x * scale + sx
                        if 0 <= py < height and 0 <= px < width:
                            sheet[py][px] = (r, g, b, 255)
    return sheet


# --------------------------------------------------------------------------


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    order, variants = load_variants()

    sprites = {}
    for variant_id in order:
        spec = variants.get(variant_id, {})
        body = spec.get("body_color", (0.65, 0.65, 0.65, 1.0))
        pip = spec.get("pip_color", (0.0, 0.0, 0.0, 1.0))
        emission = spec.get("pip_emission")

        # Glass is nearly invisible in the game; an icon that is nearly
        # invisible in the shop would be no use at all.
        if body[3] < 0.5:
            body = (body[0], body[1], body[2], 0.82)

        sprite = draw_die(body, pip, emission)
        sprites[variant_id] = sprite
        path = os.path.join(OUT_DIR, "%s.png" % variant_id)
        write_png(path, SIZE, SIZE, sprite)
        print("wrote %s" % os.path.relpath(path, ROOT))

    sheet = build_sheet(order, sprites)
    write_png(SHEET, len(sheet[0]), len(sheet), sheet)
    print("wrote %s" % os.path.relpath(SHEET, ROOT))


if __name__ == "__main__":
    main()
