#!/usr/bin/env python3
"""Generate the game's wordmarks and light effects.

    python3 tools/make_title_art.py

The menu title is the one thing on screen that has to be STYLIZED rather
than merely legible, so it is drawn as a logo instead of being typed:

  * a soft drop shadow, so the wordmark sits on the background;
  * a dark extrusion below the letters, giving them thickness;
  * a heavy ink outline in the Balatro chunky style;
  * a vertical gold gradient inside the letters;
  * a pale highlight along the top of every glyph, like the bevel on the
    UI kit's panels.

Output:
    art/ui/title_logo.png    "DICE ROLL", the main menu wordmark
    art/ui/options_logo.png  "OPTIONS", the same treatment, smaller
    art/ui/shop_logo.png     "SHOP", the shop's header wordmark
    art/ui/logo_glow.png     a soft radial halo that sits behind the logo
    art/ui/vignette.png      a dark edge that focuses the eye on the middle

This one needs Pillow (the UI kit generator is stdlib-only, but a logo
needs real font rasterisation and gradient fills). The PNGs are committed,
so the game itself never needs Pillow -- only re-running this tool does.
"""

import os
import sys

try:
    from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops
except ImportError:
    print("make_title_art.py needs Pillow: pip install Pillow")
    sys.exit(1)

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_DIR = os.path.join(ROOT, "art", "ui")
FONT_PATH = os.path.join(ROOT, "fonts", "lato-bold.ttf")

# The palette, matching the UI kit (art/ui/*.png are made from the same
# colours -- see tools/make_ui_art.py).
INK = (22, 20, 34, 255)
GOLD_TOP = (255, 246, 212, 255)
GOLD_MID = (247, 199, 66, 255)
GOLD_BOT = (186, 118, 18, 255)
EXTRUDE = (112, 72, 12, 255)
SHADOW = (6, 5, 12, 170)

# How far the letters are extruded downwards, and how thick the ink
# outline is. Both are in pixels at the logo's native size.
EXTRUDE_DROP = 16
OUTLINE = 10


def tracked_width(text, font, tracking):
    """The width of `text` when drawn with `tracking` pixels between glyphs."""
    if not text:
        return 0.0
    return sum(font.getlength(ch) for ch in text) + tracking * (len(text) - 1)


def draw_tracked(draw, xy, text, font, fill, tracking, stroke=0, stroke_fill=None):
    """Draw `text` glyph by glyph with extra space between the glyphs."""
    x, y = xy
    for ch in text:
        draw.text(
            (x, y), ch, font=font, fill=fill,
            stroke_width=stroke, stroke_fill=stroke_fill,
        )
        x += font.getlength(ch) + tracking
    return x


def text_mask(text, font, tracking, stroke=0, pad=60):
    """A mask of the drawn text, optionally with a stroke around it.

    `pad` is the room left around the glyphs. It is passed in rather than
    derived from the stroke width so that every mask for one logo is the
    SAME SIZE -- the layers get pasted together, and Pillow refuses to
    paste mismatched images.
    """
    width = int(tracked_width(text, font, tracking)) + pad * 2
    ascent, descent = font.getmetrics()
    height = ascent + descent + pad * 2
    mask = Image.new("L", (max(width, 8), max(height, 8)), 0)
    draw = ImageDraw.Draw(mask)
    draw_tracked(draw, (pad, pad), text, font, 255, tracking,
                 stroke=stroke, stroke_fill=255)
    return mask


def vertical_gradient(size, stops):
    """A vertical gradient. `stops` is a list of (position 0-1, colour)."""
    width, height = size
    image = Image.new("RGBA", (width, height))
    pixels = image.load()
    for y in range(height):
        t = y / max(height - 1, 1)
        lower = stops[0]
        upper = stops[-1]
        for i in range(len(stops) - 1):
            if stops[i][0] <= t <= stops[i + 1][0]:
                lower, upper = stops[i], stops[i + 1]
                break
        span = max(upper[0] - lower[0], 1e-6)
        f = min(max((t - lower[0]) / span, 0.0), 1.0)
        colour = tuple(
            int(round(lower[1][c] + (upper[1][c] - lower[1][c]) * f))
            for c in range(4)
        )
        for x in range(width):
            pixels[x, y] = colour
    return image


def render_logo(text, size, tracking, out_path):
    """Draw one logo and write it out as a PNG."""
    font = ImageFont.truetype(FONT_PATH, size)

    pad = OUTLINE + 60
    fill_mask = text_mask(text, font, tracking, pad=pad)
    stroke_mask = text_mask(text, font, tracking, stroke=OUTLINE, pad=pad)
    # The ring is the stroke with the plain glyphs punched back out of it.
    ring_mask = ImageChops.subtract(stroke_mask, fill_mask)

    w, h = stroke_mask.size
    canvas = Image.new("RGBA", (w, h), (0, 0, 0, 0))

    # --- drop shadow -------------------------------------------------------
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    shadow.paste(SHADOW[:3] + (255,), (0, 0), fill_mask)
    shadow = shadow.filter(ImageFilter.GaussianBlur(12))
    alpha = shadow.getchannel("A").point(lambda v: v * SHADOW[3] // 255)
    shadow.putalpha(alpha)
    canvas.alpha_composite(shadow, (0, 20))

    # --- extrusion: the letters have thickness ----------------------------
    silhouette = ImageChops.lighter(fill_mask, ring_mask)
    extrude_layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    extrude_layer.paste(EXTRUDE, (0, 0), silhouette)
    canvas.alpha_composite(extrude_layer, (0, EXTRUDE_DROP))

    # --- the ink outline ---------------------------------------------------
    ring = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ring.paste(INK, (0, 0), ring_mask)
    canvas.alpha_composite(ring)

    # --- the gold face -----------------------------------------------------
    gradient = vertical_gradient((w, h), [
        (0.0, GOLD_TOP),
        (0.42, GOLD_MID),
        (1.0, GOLD_BOT),
    ])
    face = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    face.paste(gradient, (0, 0), fill_mask)
    canvas.alpha_composite(face)

    # --- the bevel highlight along the top of the glyphs -------------------
    highlight = vertical_gradient((w, h), [
        (0.0, (255, 255, 255, 210)),
        (0.16, (255, 255, 255, 80)),
        (0.38, (255, 255, 255, 0)),
        (1.0, (255, 255, 255, 0)),
    ])
    bevel = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    bevel.paste(highlight, (0, 0), fill_mask)
    canvas.alpha_composite(bevel)

    canvas = canvas.crop(canvas.getbbox())
    canvas.save(out_path)
    print("wrote %s (%dx%d)" % (out_path, canvas.width, canvas.height))


def render_glow(size=256, out_path=None):
    """A soft radial halo, gold, fading to nothing at the edge.

    The menu puts one of these behind the wordmark so the title sits in a
    pool of light instead of on a flat wall. A radial falloff is what
    makes it read as light rather than as a yellow blob.
    """
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    pixels = image.load()
    centre = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            dx = (x - centre) / centre
            dy = (y - centre) / centre
            # The falloff is a smooth curve out to the edge, so the halo
            # has no visible rim.
            dist = (dx * dx + dy * dy) ** 0.5
            alpha = max(0.0, 1.0 - dist)
            alpha = alpha ** 2.2
            pixels[x, y] = (255, 214, 130, int(round(alpha * 255)))
    image.save(out_path)
    print("wrote %s (%dx%d)" % (out_path, image.width, image.height))


def render_vignette(size=256, out_path=None):
    """A vignette: clear in the middle, dark around the edges.

    The shop is a full screen of panels, and a flat lit background makes
    all of them shout equally. Darkening the edges pulls the eye into the
    middle of the screen, where the decision is.

    The alpha falls off from the CENTRE outwards and the image is
    stretched to the whole window, so the falloff becomes an ellipse --
    which is the shape a real lamp above a table throws.
    """
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    pixels = image.load()
    centre = (size - 1) / 2.0
    for y in range(size):
        for x in range(size):
            dx = (x - centre) / centre
            dy = (y - centre) / centre
            dist = (dx * dx + dy * dy) ** 0.5
            # Nothing at all across the middle third, then a smooth
            # climb to the corners.
            t = max(0.0, (dist - 0.42) / 0.80)
            alpha = int(round(min(t, 1.0) ** 1.7 * 210))
            pixels[x, y] = (3, 3, 9, alpha)
    image.save(out_path)
    print("wrote %s (%dx%d)" % (out_path, image.width, image.height))


def main():
    if not os.path.exists(FONT_PATH):
        print("missing font: %s" % FONT_PATH)
        sys.exit(1)
    os.makedirs(OUT_DIR, exist_ok=True)

    render_logo("DICE ROLL", 210, 22,
                os.path.join(OUT_DIR, "title_logo.png"))
    render_logo("OPTIONS", 160, 20,
                os.path.join(OUT_DIR, "options_logo.png"))
    render_logo("SHOP", 190, 26,
                os.path.join(OUT_DIR, "shop_logo.png"))
    render_glow(out_path=os.path.join(OUT_DIR, "logo_glow.png"))
    render_vignette(out_path=os.path.join(OUT_DIR, "vignette.png"))


if __name__ == "__main__":
    main()
