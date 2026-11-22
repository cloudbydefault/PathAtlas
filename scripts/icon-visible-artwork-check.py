#!/usr/bin/env python3
"""Fail if a PNG appears blank (mostly uniform / fully transparent)."""
from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image


def check(path: Path, min_opaque_ratio: float = 0.02, min_color_variance: float = 120.0) -> None:
    im = Image.open(path).convert("RGBA")
    pixels = list(im.getdata())
    total = len(pixels)
    opaque = [p for p in pixels if p[3] > 16]
    if len(opaque) / total < min_opaque_ratio:
        raise SystemExit(f"{path}: too transparent ({len(opaque)}/{total} opaque pixels)")
    # Center 50% crop — icon artwork should vary in color
    w, h = im.size
    x0, y0 = w // 4, h // 4
    crop = im.crop((x0, y0, x0 + w // 2, y0 + h // 2)).convert("RGB")
    hist = crop.histogram()
    # crude variance proxy: count of bins with meaningful mass
    active = sum(1 for i in range(0, 256 * 3, 256) for v in hist[i : i + 256] if v > (crop.size[0] * crop.size[1] // 500))
    if active < 8:
        raise SystemExit(f"{path}: center appears uniform/blank (active_bins={active})")
    rg = crop.resize((1, 1)).getpixel((0, 0))
    if sum(rg) < 15:
        raise SystemExit(f"{path}: center pixel nearly black — likely blank icon")


def main() -> None:
    if len(sys.argv) < 2:
        print("Usage: icon-visible-artwork-check.py <png> ...", file=sys.stderr)
        sys.exit(1)
    for arg in sys.argv[1:]:
        check(Path(arg))


if __name__ == "__main__":
    main()