#!/usr/bin/env python3
"""Flatten app-icon PNG alpha onto an opaque background for macOS Icon Services."""
from __future__ import annotations

import sys
from pathlib import Path

try:
    from PIL import Image
except ImportError as exc:  # pragma: no cover
    print(f"ERROR: Pillow required for flatten-app-icon.py ({exc})", file=sys.stderr)
    sys.exit(1)


def dominant_background_color(im: Image.Image) -> tuple[int, int, int]:
    """Pick a dark blue from opaque edge pixels, else PathAtlas-style fallback."""
    pixels = im.convert("RGBA").load()
    w, h = im.size
    samples: list[tuple[int, int, int]] = []
    for x in range(w):
        for y in (0, h - 1):
            r, g, b, a = pixels[x, y]
            if a > 200:
                samples.append((r, g, b))
    for y in range(h):
        for x in (0, w - 1):
            r, g, b, a = pixels[x, y]
            if a > 200:
                samples.append((r, g, b))
    if samples:
        r = sum(s[0] for s in samples) // len(samples)
        g = sum(s[1] for s in samples) // len(samples)
        b = sum(s[2] for s in samples) // len(samples)
        return (r, g, b)
    return (20, 46, 95)


def flatten(src: Path, dst: Path) -> None:
    im = Image.open(src).convert("RGBA")
    bg = Image.new("RGBA", im.size, dominant_background_color(im) + (255,))
    flat = Image.alpha_composite(bg, im).convert("RGB")
    flat.save(dst, format="PNG")


def main() -> None:
    if len(sys.argv) != 3:
        print("Usage: flatten-app-icon.py <source.png> <output.png>", file=sys.stderr)
        sys.exit(1)
    flatten(Path(sys.argv[1]), Path(sys.argv[2]))


if __name__ == "__main__":
    main()