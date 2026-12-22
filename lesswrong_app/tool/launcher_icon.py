#!/usr/bin/env python3
"""Draws the launcher icons: the compass rose of CompassMarkPainter.

    python3 tool/launcher_icon.py

Needs rsvg-convert, for the pictures that Android 7 uses.
"""

import math
import pathlib
import subprocess

ROOT = pathlib.Path(__file__).parent.parent
RES = ROOT / "android/app/src/main/res"
GREEN = "#588F27"
SHADE = 0.72  # How opaque the facets in the shade are.
DENSITIES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def facets(size, radius):
    """The lit and the shaded facets, as two paths centred in a square."""

    def point(angle, reach):
        return "%.2f,%.2f" % (
            size / 2 + math.cos(angle) * radius * reach,
            size / 2 + math.sin(angle) * radius * reach,
        )

    lit, shaded = "", ""
    for index in range(8):
        angle = index * math.pi / 4 - math.pi / 2
        tip = point(angle, 0.58 if index % 2 else 1)
        centre = point(0, 0)
        lit += f"M{tip}L{point(angle - math.pi / 8, 0.16)}L{centre}z"
        shaded += f"M{tip}L{point(angle + math.pi / 8, 0.16)}L{centre}z"
    return lit, shaded


def android(radius=31):
    lit, shaded = facets(108, radius)
    return f"""<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#FFFFFF"
        android:pathData="{lit}" />
    <path
        android:fillAlpha="{SHADE}"
        android:fillColor="#FFFFFF"
        android:pathData="{shaded}" />
</vector>
"""


def svg(size, radius, colour, background=""):
    lit, shaded = facets(size, radius)
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{size}" height="{size}" '
        f'viewBox="0 0 {size} {size}">{background}'
        f'<path fill="{colour}" d="{lit}"/>'
        f'<path fill="{colour}" fill-opacity="{SHADE}" d="{shaded}"/></svg>\n'
    )


def main():
    (RES / "drawable/ic_launcher_foreground.xml").write_text(android())
    backgrounds = {
        "ic_launcher": f'<rect x="4" y="4" width="88" height="88" rx="16" fill="{GREEN}"/>',
        "ic_launcher_round": f'<circle cx="48" cy="48" r="44" fill="{GREEN}"/>',
    }
    for density, pixels in DENSITIES.items():
        for name, background in backgrounds.items():
            subprocess.run(
                ["rsvg-convert", "-w", str(pixels), "-o",
                 RES / f"mipmap-{density}/{name}.png"],
                input=svg(96, 34, "#FFFFFF", background).encode(),
                check=True,
            )
    store = f'<rect width="96" height="96" fill="{GREEN}"/>'
    subprocess.run(
        ["rsvg-convert", "-w", "512", "-o",
         RES.parent / "ic_launcher-playstore.png"],
        input=svg(96, 34, "#FFFFFF", store).encode(),
        check=True,
    )
    for logo in ROOT.glob("*os/**/AppIcon*.icon/Assets/Logo.svg"):
        logo.write_text(svg(500, 215, GREEN))


if __name__ == "__main__":
    main()
