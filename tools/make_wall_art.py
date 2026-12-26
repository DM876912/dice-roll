#!/usr/bin/env python3
"""Generate the felt walls the menu and the arena are built out of.

    python3 tools/make_wall_art.py

The main menu's background is a real 3D room now: the game's own dice
tumble down in front of a wall. That wall is tiled across the back of
the room, so it has to TILE SEAMLESSLY and it has to be SMOOTH.

Two things make that work, and both are deliberate:

  * The weave is built from sine waves whose periods divide the texture
    size exactly, so the pattern wraps with no seam. A hand-drawn weave
    would leave a visible join every 256 pixels.

  * It is LOW FREQUENCY. The sharp 1-pixel diagonal weave of the shop's
    2D felt (art/ui/pattern.png) is right for a flat background, but a
    tiled version of it at a distance shimmers badly without mipmaps.
    This is the same weave, softened, so the wall reads as cloth at any
    distance.

Output:
    art/ui/wall.png      the menu's wall, seamless and smooth
    art/ui/room_wall.png the arena's wall: the same weave, with the
                        room's light BAKED IN -- dark at the ceiling, a
                        warm pool at the height of the table. Baking the
                        light into the texture is what lets the arena's
                        walls be unlit quads and still read as a room:
                        a wall that is bright at the TOP and dark at the
                        bottom looks like a grey box, not like a room.

Stdlib only -- the PNG is written by hand with zlib, like the dice art.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

from make_die_art import write_png  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, "art", "ui")

SIZE = 256

# The felt's base colour. This is the shop's pattern colour, so the menu
# and the shop are unmistakably the same room.
BASE = (26, 28, 46)

# How much the weave and the mottle move the colour. Small: a wall that
# flutters draws the eye away from the dice in front of it.
WEAVE_AMOUNT = 7
MOTTLE_AMOUNT = 5

# The arena wall's light. The TOP of the texture is the ceiling and the
# BOTTOM is the skirting behind the table, so the texture goes from
# near-black down to a warm, dim wash.
#
# The room's lamp hangs over the table, so the wall is brightest at the
# height of the table and falls away above it. Getting this backwards is
# what made the arena look like a grey box.
ROOM_TOP = (11, 12, 20)
ROOM_BOTTOM = (62, 53, 52)

# How much of the weave survives into the lit end of the wall. A wall
# that is nearly black at the top cannot show much texture up there.
ROOM_WEAVE_AMOUNT = 5


def _weave_amount(x, y):
    """The weave and mottle offset at one pixel.

    Every term is a sine of a period that divides SIZE exactly, which is
    what makes the whole thing wrap without a seam.
    """
    # The diagonal weave: a wave along x+y. Period 32 divides 256
    # exactly, so it wraps.
    weave = math.sin(2.0 * math.pi * (x + y) / 32.0)
    # A second, finer wave along x-y keeps it from looking like plain
    # diagonal stripes.
    fine = math.sin(2.0 * math.pi * (x - y) / 64.0)
    # Slow blotches. Product of two waves, both period 64.
    mottle = math.sin(2.0 * math.pi * x / 64.0) * \
        math.sin(2.0 * math.pi * y / 64.0)
    return WEAVE_AMOUNT * (weave * 0.75 + fine * 0.25) + \
        MOTTLE_AMOUNT * mottle


def make_wall():
    """Build the menu's seamless wall texture."""
    rows = []
    for y in range(SIZE):
        row = []
        for x in range(SIZE):
            amount = _weave_amount(x, y)
            row.append((
                max(0, min(255, int(BASE[0] + amount))),
                max(0, min(255, int(BASE[1] + amount))),
                max(0, min(255, int(BASE[2] + amount))),
                255,
            ))
        rows.append(row)
    return rows


def make_room_wall():
    """Build the arena's wall: the same weave, lit by the room.

    The light is baked into the texture rather than coming from a lamp,
    because the wall quads are unlit -- a lamp cannot brighten an
    unlit quad, so a lit room needs its light in the pixels.

    The gradient runs down the texture: row 0 is the ceiling (dark) and
    the last row is the skirting behind the table (warm and dim). The
    texture is tiled HORIZONTALLY only, so the gradient is never broken
    by a repeat.
    """
    rows = []
    for y in range(SIZE):
        # 0 at the ceiling, 1 at the skirting. The curve puts most of
        # the falloff in the upper half, which is where the eye reads
        # "the room goes up and away".
        t = (float(y) + 0.5) / float(SIZE)
        k = t ** 1.5
        base = tuple(
            int(round(ROOM_TOP[i] + (ROOM_BOTTOM[i] - ROOM_TOP[i]) * k))
            for i in range(3)
        )
        row = []
        for x in range(SIZE):
            # The weave shows more where there is light to catch it.
            amount = _weave_amount(x, y) * (0.35 + 0.65 * k) \
                / WEAVE_AMOUNT * ROOM_WEAVE_AMOUNT
            row.append((
                max(0, min(255, int(base[0] + amount))),
                max(0, min(255, int(base[1] + amount))),
                max(0, min(255, int(base[2] + amount))),
                255,
            ))
        rows.append(row)
    return rows


def main():
    os.makedirs(OUT_DIR, exist_ok=True)

    path = os.path.join(OUT_DIR, "wall.png")
    write_png(path, SIZE, SIZE, make_wall())
    print("wrote %s (%dx%d)" % (path, SIZE, SIZE))

    room_path = os.path.join(OUT_DIR, "room_wall.png")
    write_png(room_path, SIZE, SIZE, make_room_wall())
    print("wrote %s (%dx%d)" % (room_path, SIZE, SIZE))


if __name__ == "__main__":
    main()
