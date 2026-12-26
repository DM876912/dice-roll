#!/usr/bin/env python3
"""Generate the felt wall the menu's dice fall in front of.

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
    art/ui/wall.png    the 3D felt wall, seamless and smooth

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


def make_wall():
    """Build the seamless wall texture.

    Every term is a sine of a period that divides SIZE exactly, which is
    what makes the whole thing wrap without a seam.
    """
    rows = []
    for y in range(SIZE):
        row = []
        for x in range(SIZE):
            # The diagonal weave: a wave along x+y. Period 32 divides 256
            # exactly, so it wraps.
            weave = math.sin(2.0 * math.pi * (x + y) / 32.0)
            # A second, finer wave along x-y keeps it from looking like
            # plain diagonal stripes.
            fine = math.sin(2.0 * math.pi * (x - y) / 64.0)
            # Slow blotches. Product of two waves, both period 64.
            mottle = math.sin(2.0 * math.pi * x / 64.0) * \
                math.sin(2.0 * math.pi * y / 64.0)
            amount = WEAVE_AMOUNT * (weave * 0.75 + fine * 0.25) + \
                MOTTLE_AMOUNT * mottle
            row.append((
                max(0, min(255, int(BASE[0] + amount))),
                max(0, min(255, int(BASE[1] + amount))),
                max(0, min(255, int(BASE[2] + amount))),
                255,
            ))
        rows.append(row)
    return rows


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    path = os.path.join(OUT_DIR, "wall.png")
    write_png(path, SIZE, SIZE, make_wall())
    print("wrote %s (%dx%d)" % (path, SIZE, SIZE))


if __name__ == "__main__":
    main()
