#!/usr/bin/env python3
"""Pillow fallback for the ImageMagick operations generate_android_icons.sh
needs, for environments without ImageMagick installed.

Usage:
  android_icon_helpers.py pad <in.png> <out.png> <size>
  android_icon_helpers.py silhouette <in.png> <out.png>
"""

import sys

from PIL import Image


def pad(in_path, out_path, size):
    """Shrink `in_path` to fit within size x size (preserving aspect ratio,
    matching ImageMagick's `-resize WxH`) and center it on a transparent
    size x size canvas (matching `-gravity center -background transparent
    -extent WxH`)."""
    size = int(size)
    src = Image.open(in_path).convert("RGBA")
    src.thumbnail((size, size), Image.LANCZOS)
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    offset = ((size - src.width) // 2, (size - src.height) // 2)
    canvas.paste(src, offset, src)
    canvas.save(out_path)


def silhouette(in_path, out_path):
    """Recolor `in_path`'s alpha shape as solid white, same size as the
    input (matching ImageMagick's alpha-extract + copy-opacity composite)."""
    src = Image.open(in_path).convert("RGBA")
    alpha = src.getchannel("A")
    white = Image.new("RGBA", src.size, (255, 255, 255, 255))
    white.putalpha(alpha)
    white.save(out_path)


def main(argv):
    if argv[:1] == ["pad"] and len(argv) == 4:
        pad(*argv[1:])
    elif argv[:1] == ["silhouette"] and len(argv) == 3:
        silhouette(*argv[1:])
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main(sys.argv[1:])
