"""Wrap a device screenshot in a phone frame for the README showcase.

Usage: python tool/frame_screenshots.py <screenshot> <out.png> [trim_bottom]

The screenshot is scaled to the frame width and padded to a 19.5:9 screen with
its own background colour, so nothing is cropped. `trim_bottom` drops that many
pixels off the source first, for screenshots that end mid-line of text.
"""

import sys
from PIL import Image, ImageDraw, ImageFilter

SS = 3                 # supersample factor
SCREEN_W = 460         # logical screen width
ASPECT = 19.5 / 9      # modern phone screen aspect
BEZEL = 13             # frame thickness around the screen
BTN = 4                # how far side buttons stick out
SCREEN_R = 46          # screen corner radius
PAD = 26               # room for the drop shadow

RIM = (58, 58, 66, 255)
BODY = (12, 12, 15, 255)


def edge_colour(img, y):
    """Dominant colour of one row - the page background, ignoring any text."""
    row = img.crop((0, y, img.width, y + 1))
    return max(row.getcolors(img.width), key=lambda c: c[0])[1]


def fit_to_screen(src, sw, sh):
    """Scale to the screen width and pad to the screen aspect with the
    screenshot's own edge colour, so nothing gets cropped."""
    w, h = src.size
    img = src.convert("RGB").resize((sw, max(1, round(h * sw / w))), Image.LANCZOS)
    extra = sh - img.height
    if extra <= 0:
        return img.crop((0, 0, sw, sh))
    top = int(extra * 0.6)
    canvas = Image.new("RGB", (sw, sh), edge_colour(img, 0))
    canvas.paste(Image.new("RGB", (sw, extra - top), edge_colour(img, img.height - 1)),
                 (0, top + img.height))
    canvas.paste(img, (0, top))
    return canvas


def render(src_path, out_path, trim_bottom=0):
    sw, sh = SCREEN_W * SS, round(SCREEN_W * ASPECT) * SS
    bz, btn, pad, r = BEZEL * SS, BTN * SS, PAD * SS, SCREEN_R * SS
    body_w, body_h = sw + 2 * bz, sh + 2 * bz
    W, H = body_w + 2 * (btn + pad), body_h + 2 * pad
    bx, by = btn + pad, pad
    outer_r = r + bz

    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle(
        (bx, by + 5 * SS, bx + body_w, by + body_h + 5 * SS), outer_r, fill=(0, 0, 0, 90))
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(9 * SS)))

    d = ImageDraw.Draw(canvas)
    # left buttons
    for top, ln in ((0.20, 0.055), (0.275, 0.055)):
        y0 = by + int(body_h * top)
        d.rounded_rectangle((bx - btn, y0, bx + 3 * SS, y0 + int(body_h * ln)),
                            btn, fill=RIM)
    # right button
    y0 = by + int(body_h * 0.235)
    d.rounded_rectangle((bx + body_w - 3 * SS, y0, bx + body_w + btn,
                         y0 + int(body_h * 0.085)), btn, fill=RIM)

    d.rounded_rectangle((bx, by, bx + body_w, by + body_h), outer_r, fill=RIM)
    d.rounded_rectangle((bx + 2 * SS, by + 2 * SS, bx + body_w - 2 * SS,
                         by + body_h - 2 * SS), outer_r - 2 * SS, fill=BODY)

    src = Image.open(src_path)
    if trim_bottom:
        src = src.crop((0, 0, src.width, src.height - trim_bottom))
    screen = fit_to_screen(src, sw, sh).convert("RGBA")
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, sw - 1, sh - 1), r, fill=255)
    canvas.paste(screen, (bx + bz, by + bz), mask)

    canvas.resize((W // SS, H // SS), Image.LANCZOS).save(out_path, optimize=True)
    print(out_path)


if __name__ == "__main__":
    render(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 0)
