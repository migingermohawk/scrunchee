#!/usr/bin/env python3
"""Generate windows/runner/resources/app_icon.ico from the app logo.

The existing icon only embeds a single 48x48 size and is near-full-bleed
(fills ~92-100% of its canvas, transparent background - no adaptive-icon-
style safe zone, since Windows doesn't mask app icons). This renders the
same corrected/unclipped logo used by the other icon-generation scripts at
that same near-full-bleed scale, and writes a proper multi-resolution .ico
(16/32/48/256px) instead of just the one size.

Usage: scripts/generate_windows_icon.py
"""

import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
SVG_SOURCE = REPO_ROOT / "assets" / "scrunchee.svg"
OUTPUT = REPO_ROOT / "windows" / "runner" / "resources" / "app_icon.ico"

# assets/scrunchee.svg's own viewBox="0 0 512 512" clips part of the artwork
# (real content spans roughly x:-51..503, y:56..548) - render from a padded
# viewBox instead, then crop tightly to actual content. Same approach as
# generate_og_image.py / generate_legacy_launcher_icons.py.
PADDED_VIEWBOX = "-100 -100 712 712"
RENDER_SIZE = 712 * 2

ICO_SIZES = [16, 32, 48, 256]
CONTENT_SCALE = 0.94  # matches the existing icon's near-full-bleed fill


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

    # Build each size explicitly (rather than letting Pillow downsample a
    # single base image for every entry) so small sizes get their own
    # centering/rounding rather than inheriting artifacts from a much
    # larger base image.
    frames = [make_icon(logo, size) for size in ICO_SIZES]
    largest = frames[-1]
    largest.save(OUTPUT, format="ICO", sizes=[(s, s) for s in ICO_SIZES], append_images=frames[:-1])
    print(f"Wrote {OUTPUT.relative_to(REPO_ROOT)} with sizes {ICO_SIZES}")


if __name__ == "__main__":
    if not SVG_SOURCE.exists():
        print(f"Error: {SVG_SOURCE} not found", file=sys.stderr)
        sys.exit(1)
    main()
