#!/usr/bin/env python3
"""Generate the legacy (pre-API-26) mipmap-*/ic_launcher.png launcher icons.

These predate Android's adaptive-icon system, so unlike
ic_launcher_foreground.xml (~66/108 safe zone), the existing convention here
is near-full-bleed artwork on a transparent canvas (the current xxxhdpi icon
fills 90-100% of its 192x192 canvas). This renders the same corrected/
unclipped logo used by generate_og_image.py at that same near-full-bleed
scale, for each legacy density.

Usage: scripts/generate_legacy_launcher_icons.py
"""

import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
SVG_SOURCE = REPO_ROOT / "assets" / "scrunchee.svg"
ANDROID_RES = REPO_ROOT / "android" / "app" / "src" / "main" / "res"

# assets/scrunchee.svg's own viewBox="0 0 512 512" clips part of the artwork
# (real content spans roughly x:-51..503, y:56..548) - render from a padded
# viewBox instead, then crop tightly to actual content. Same approach as
# generate_og_image.py.
PADDED_VIEWBOX = "-100 -100 712 712"
RENDER_SIZE = 712 * 2  # supersample for a crisp crop/resize

# mdpi=1x base sizes for launcher icons; matches the existing mipmap-* set.
DENSITY_SIZES = {
    "mdpi": 48,
    "hdpi": 72,
    "xhdpi": 96,
    "xxhdpi": 144,
    "xxxhdpi": 192,
}

# Matches the existing icon's ~90-100% fill (near full-bleed, not the
# adaptive-icon safe zone) - a small margin so the crop edge doesn't touch
# the canvas edge exactly.
CONTENT_SCALE = 0.94


def render_cropped_logo() -> Image.Image:
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = Path(tmp)
        padded_svg = tmp_dir / "scrunchee_padded.svg"
        svg_text = SVG_SOURCE.read_text()
        padded_svg.write_text(svg_text.replace('viewBox="0 0 512 512"', f'viewBox="{PADDED_VIEWBOX}"'))

        rendered_png = tmp_dir / "scrunchee_rendered.png"
        subprocess.run(
            ["resvg", "-w", str(RENDER_SIZE), "-h", str(RENDER_SIZE), str(padded_svg), str(rendered_png)],
            check=True,
        )

        logo = Image.open(rendered_png)
        bbox = logo.getbbox()
        if bbox is None:
            raise RuntimeError("rendered logo has no visible content")
        return logo.crop(bbox).copy()


def make_icon(logo: Image.Image, size: int) -> Image.Image:
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    target_dim = round(size * CONTENT_SCALE)
    scale = min(target_dim / logo.width, target_dim / logo.height)
    resized = logo.resize((max(1, round(logo.width * scale)), max(1, round(logo.height * scale))), Image.LANCZOS)

    offset = ((size - resized.width) // 2, (size - resized.height) // 2)
    canvas.alpha_composite(resized, offset)
    return canvas


def main() -> None:
    logo = render_cropped_logo()

    for density, size in DENSITY_SIZES.items():
        icon = make_icon(logo, size)
        output = ANDROID_RES / f"mipmap-{density}" / "ic_launcher.png"
        icon.save(output)
        print(f"  ✓ Generated {output.relative_to(REPO_ROOT)} ({size}x{size}px)")


if __name__ == "__main__":
    if not SVG_SOURCE.exists():
        print(f"Error: {SVG_SOURCE} not found", file=sys.stderr)
        sys.exit(1)
    main()
