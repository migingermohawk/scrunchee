#!/usr/bin/env python3
"""Generate density-qualified raster overrides for the adaptive-icon layers.

android/app/src/main/res/drawable/ic_launcher_foreground.xml and
ic_launcher_monochrome.xml are Android vector drawables, which can't express
the new logo's SVG drop-shadow filters or CSS mix-blend-mode, and hand-porting
the 5 nested transform levels risks a subtly wrong result with no way to
render/check it here.

Instead, this generates density-qualified PNG overrides
(drawable-{density}/ic_launcher_foreground.png and
.../ic_launcher_monochrome.png) at the same 5 standard densities Android
itself defines. Per Android's resource resolution rules, a density-qualified
drawable-hdpi/name.png etc. takes precedence over the density-independent
drawable/name.xml for matching devices - this is the same mechanism Android
uses for per-density bitmap variants generally, so the vector XML remains
untouched as a harmless fallback for any device outside these 5 buckets.

ic_launcher_foreground.png is the full-color logo (rendered directly, so
its drop shadows/blend modes come through correctly - no vector-drawable
limitation). ic_launcher_monochrome.png is a white silhouette of the same
(the OS re-tints monochrome icons itself; only the alpha shape matters).

Usage: scripts/generate_adaptive_icon_layers.py
"""

import subprocess
import sys
from pathlib import Path

from PIL import Image

REPO_ROOT = Path(__file__).resolve().parent.parent
FOREGROUND_SVG = REPO_ROOT / "assets" / "scrunchee_adaptive_foreground.svg"
ANDROID_RES = REPO_ROOT / "android" / "app" / "src" / "main" / "res"

# 108dp base, matching the existing adaptive-icon/monochrome convention in
# generate_android_icons.sh's MONO_SIZES.
DENSITY_SIZES = {
    "mdpi": 108,
    "hdpi": 162,
    "xhdpi": 216,
    "xxhdpi": 324,
    "xxxhdpi": 432,
}


def render_foreground(size: int, out_path: Path) -> None:
    subprocess.run(
        ["resvg", "-w", str(size), "-h", str(size), str(FOREGROUND_SVG), str(out_path)],
        check=True,
    )


def to_white_silhouette(in_path: Path, out_path: Path) -> None:
    src = Image.open(in_path).convert("RGBA")
    alpha = src.getchannel("A")
    white = Image.new("RGBA", src.size, (255, 255, 255, 255))
    white.putalpha(alpha)
    white.save(out_path)


def main() -> None:
    for density, size in DENSITY_SIZES.items():
        out_dir = ANDROID_RES / f"drawable-{density}"
        out_dir.mkdir(parents=True, exist_ok=True)

        foreground_path = out_dir / "ic_launcher_foreground.png"
        render_foreground(size, foreground_path)

        monochrome_path = out_dir / "ic_launcher_monochrome.png"
        to_white_silhouette(foreground_path, monochrome_path)

        print(f"  ✓ Generated {foreground_path.relative_to(REPO_ROOT)} and {monochrome_path.name} ({size}x{size}px)")


if __name__ == "__main__":
    if not FOREGROUND_SVG.exists():
        print(f"Error: {FOREGROUND_SVG} not found", file=sys.stderr)
        sys.exit(1)
    main()
