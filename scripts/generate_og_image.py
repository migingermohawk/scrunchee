#!/usr/bin/env python3
"""Generate the website's Open Graph / social-card image from the app logo.

Renders assets/scrunchee.svg (via resvg) and composites it with a wordmark
and tagline onto a 1200x630 canvas matching the website's dark theme
(see website/src/routes/layout.css: --color-bg, --color-text).

Usage: scripts/generate_og_image.py
"""

import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
SVG_SOURCE = REPO_ROOT / "assets" / "scrunchee.svg"
FONT_PATH = REPO_ROOT / "assets" / "go-noto-current-regular.ttf"
OUTPUT = REPO_ROOT / "website" / "static" / "og" / "scrunchee-social.png"

CANVAS_SIZE = (1200, 630)
BG_COLOR = (0x0E, 0x0F, 0x12)  # --color-bg
TEXT_COLOR = (0xED, 0xED, 0xED)  # --color-text
MUTED_COLOR = (0x9C, 0xA3, 0xAF)  # --color-text-muted
GLOW_COLOR = (0xFF, 0x6B, 0x45)  # --color-accent

TAGLINE = "A modern client for Plex and Jellyfin"

# The logo's own viewBox (0 0 512 512) clips part of the artwork (content
# actually extends to roughly x:-51..503, y:56..548) - render from a padded
# viewBox instead so nothing gets cut off, then crop tightly to content.
RENDER_SCALE = 2  # render at 2x for a crisp result at the placement size below
PADDED_VIEWBOX = "-100 -100 712 712"
LOGO_PLACEMENT_HEIGHT = 380  # final on-canvas height of the cropped logo


def render_logo(tmp_dir: Path) -> Image.Image:
    padded_svg = tmp_dir / "scrunchee_padded.svg"
    svg_text = SVG_SOURCE.read_text()
    padded_svg.write_text(svg_text.replace('viewBox="0 0 512 512"', f'viewBox="{PADDED_VIEWBOX}"'))

    render_size = 712 * RENDER_SCALE
    rendered_png = tmp_dir / "scrunchee_rendered.png"
    subprocess.run(
        ["resvg", "-w", str(render_size), "-h", str(render_size), str(padded_svg), str(rendered_png)],
        check=True,
    )

    logo = Image.open(rendered_png)
    bbox = logo.getbbox()
    if bbox is None:
        raise RuntimeError("rendered logo has no visible content")
    return logo.crop(bbox)


def draw_radial_glow(canvas: Image.Image, center: tuple[int, int], radius: int) -> None:
    glow = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(glow)
    draw.ellipse(
        [center[0] - radius, center[1] - radius, center[0] + radius, center[1] + radius],
        fill=(*GLOW_COLOR, 90),
    )
    glow = glow.filter(ImageFilter.GaussianBlur(radius // 2))
    canvas.alpha_composite(glow)


def main() -> None:
    import tempfile

    with tempfile.TemporaryDirectory() as tmp:
        logo = render_logo(Path(tmp))

    canvas = Image.new("RGBA", CANVAS_SIZE, (*BG_COLOR, 255))

    logo_scale = LOGO_PLACEMENT_HEIGHT / logo.height
    logo_resized = logo.resize(
        (max(1, round(logo.width * logo_scale)), LOGO_PLACEMENT_HEIGHT), Image.LANCZOS
    )

    margin_left = 110
    logo_x = margin_left
    logo_y = (CANVAS_SIZE[1] - logo_resized.height) // 2

    draw_radial_glow(
        canvas,
        center=(logo_x + logo_resized.width // 2, CANVAS_SIZE[1] // 2),
        radius=int(LOGO_PLACEMENT_HEIGHT * 0.75),
    )

    canvas.alpha_composite(logo_resized, (logo_x, logo_y))

    draw = ImageDraw.Draw(canvas)
    text_x = logo_x + logo_resized.width + 70

    title_font = ImageFont.truetype(str(FONT_PATH), 96)
    tagline_font = ImageFont.truetype(str(FONT_PATH), 34)

    title_bbox = draw.textbbox((0, 0), "Scrunchee", font=title_font)
    title_height = title_bbox[3] - title_bbox[1]
    tagline_bbox = draw.textbbox((0, 0), TAGLINE, font=tagline_font)
    tagline_height = tagline_bbox[3] - tagline_bbox[1]

    block_gap = 28
    block_height = title_height + block_gap + tagline_height
    block_top = (CANVAS_SIZE[1] - block_height) // 2

    draw.text((text_x, block_top - title_bbox[1]), "Scrunchee", font=title_font, fill=TEXT_COLOR)
    draw.text(
        (text_x, block_top + title_height + block_gap - tagline_bbox[1]),
        TAGLINE,
        font=tagline_font,
        fill=MUTED_COLOR,
    )

    canvas.convert("RGB").save(OUTPUT)
    print(f"Wrote {OUTPUT} ({CANVAS_SIZE[0]}x{CANVAS_SIZE[1]})")


if __name__ == "__main__":
    if not SVG_SOURCE.exists():
        print(f"Error: {SVG_SOURCE} not found", file=sys.stderr)
        sys.exit(1)
    main()
