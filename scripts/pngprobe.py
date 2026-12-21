#!/usr/bin/env python3
"""Pixel probe for bench screenshots (stdlib only, no PIL on runner).

Usage: pngprobe.py <png> <x0> <y0> <x1> <y1> [<x0> <y0> <x1> <y1> ...]
Prints one line per band: mean=<lum> stdev=<lum> white=<frac> blue=<frac>
sampled on a coarse grid inside the region. Multiple bands decode
the PNG once (run #53: per-band full decodes in pure Python were a
material part of the visual segment eating the job budget).

Why: uiautomator never sees IME window nodes, and screenshot sha
changes for unrelated reasons (Chrome suggestion rows, clock), so
navigation gates (grid open? panel open?) need a content probe.
Calibrated 2026-12-11 on real bench screenshots, region
(60,1950)-(1020,2250) of 1080x2400:
  grid page (run #9 layout_grid):      stdev=0  white=0.00
  keyboard  (run #18 hw_grid):         stdev=32 white=0.46
  keyboard  (run #9 layout_idle_zh):   stdev=30 white=0.45
  keyboard  (run #17 vintage theme):   stdev=47 white=0.32
Grid/panel surfaces are uniform there; keyboards never are.
"""
import struct
import sys
import zlib


def read_png(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a png"
    pos = 8
    idat = b""
    width = height = bitdepth = colortype = None
    while pos < len(data):
        (length,) = struct.unpack(">I", data[pos:pos + 4])
        ctype = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        if ctype == b"IHDR":
            width, height, bitdepth, colortype = struct.unpack(">IIBB", chunk[:10])
        elif ctype == b"IDAT":
            idat += chunk
        elif ctype == b"IEND":
            break
        pos += 12 + length
    assert bitdepth == 8 and colortype in (2, 6), f"unsupported png {bitdepth}/{colortype}"
    bpp = 3 if colortype == 2 else 4
    raw = zlib.decompress(idat)
    stride = width * bpp
    out = bytearray(height * stride)
    prev = bytearray(stride)
    p = 0
    for y in range(height):
        f = raw[p]
        p += 1
        row = bytearray(raw[p:p + stride])
        p += stride
        if f == 1:  # Sub
            for i in range(bpp, stride):
                row[i] = (row[i] + row[i - bpp]) & 0xFF
        elif f == 2:  # Up
            for i in range(stride):
                row[i] = (row[i] + prev[i]) & 0xFF
        elif f == 3:  # Average
            for i in range(stride):
                left = row[i - bpp] if i >= bpp else 0
                row[i] = (row[i] + ((left + prev[i]) >> 1)) & 0xFF
        elif f == 4:  # Paeth
            for i in range(stride):
                a = row[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                pp = a + b - c
                pa, pb, pc = abs(pp - a), abs(pp - b), abs(pp - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                row[i] = (row[i] + pr) & 0xFF
        out[y * stride:(y + 1) * stride] = row
        prev = row
    return width, height, bpp, out


def band_stats(w, h, bpp, px, x0, y0, x1, y1):
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(w, x1), min(h, y1)
    lums = []
    white = blue = n = 0
    for y in range(y0, y1, 10):
        base = y * w * bpp
        for x in range(x0, x1, 10):
            i = base + x * bpp
            r, g, b = px[i], px[i + 1], px[i + 2]
            lum = (r + g + b) / 3
            lums.append(lum)
            if lum > 240:
                white += 1
            if b > 180 and b - r > 60:
                blue += 1
            n += 1
    mean = sum(lums) / n
    var = sum((v - mean) ** 2 for v in lums) / n
    return f"mean={mean:.0f} stdev={var ** 0.5:.0f} white={white / n:.2f} blue={blue / n:.3f}"


def toolbar_y(path):
    """Measured toolbar icon-row centre (run55): keyboard content
    shifts ~120px up when no autofill/candidate strip renders
    (hw_grid toolbar centre y=1373 vs kb_white 1495), so fixed
    bottom-anchored y tapped the Q row. Vote across the first
    three toolbar columns: first dark-icon cluster in the upper
    keyboard band, excluding the Q-row cluster below it."""
    w, h, bpp, px = read_png(path)
    centres = []
    for seg in range(3):
        x0, x1 = seg * w // 6, (seg + 1) * w // 6
        rows = {}
        for y in range(h // 2, h * 68 // 100):
            n = 0
            base = y * w * bpp
            for x in range(x0, x1, 2):
                i = base + x * bpp
                if (px[i] + px[i + 1] + px[i + 2]) / 3 < 90:
                    n += 1
            if n >= 4:
                rows[y] = n
        clusters = []
        for y in sorted(rows):
            if clusters and y - clusters[-1][-1] <= 8:
                clusters[-1].append(y)
            else:
                clusters.append([y])
        for c in clusters:
            if 25 <= c[-1] - c[0] <= 75 and sum(rows[y] for y in c) >= 150:
                centres.append((c[0] + c[-1]) // 2)
                break
    if len(centres) < 2:
        return ""
    centres.sort()
    # Run #56: segment votes that disagree are not a toolbar row
    # (dark background page voted 1212, autofill/candidate clusters
    # vote above the plate). Reject spread > 30px; the caller
    # re-measures instead of tapping a phantom row.
    if centres[-1] - centres[0] > 30:
        return ""
    return str(centres[len(centres) // 2])


def kb_locate(path):
    """Run #60: over the in-app test-input overlay the IME window
    renders at the TOP of the screen (blue enter key y748..906 of
    2400, plate uniform 245 below), so every bottom-band probe
    read mean=245 stdev=0 blue=0 while the host shot plainly
    showed the keyboard. Locate the blue return key anywhere:
    largest blue cluster in the right quarter + dark key-letter
    texture above it. Calibrated: host shot blue_n=3832 (step-2
    sample) cx=1026 top=748 bot=906; kb_white blue_n=4668
    cx=1008 top=2090 bot=2248; no-keyboard white page blue_n=0.
    Toolbar centre = blue_top - 595*(h/2400) in both geometries
    (host 748-595=153, kb_white 2090-595=1495)."""
    w, h, bpp, px = read_png(path)
    rows = {}
    for y in range(0, h, 2):
        n = sx = 0
        base = y * w * bpp
        for x in range(w * 3 // 4, w, 2):
            i = base + x * bpp
            r, b = px[i], px[i + 2]
            if b > 180 and b - r > 60:
                n += 1; sx += x
        if n:
            rows[y] = (n, sx)
    clusters = []
    for y in sorted(rows):
        if clusters and y - clusters[-1][-1] <= 20:
            clusters[-1].append(y)
        else:
            clusters.append([y])
    if not clusters:
        return "blue_n=0 blue_cx=0 blue_top=0 blue_bot=0 dark_n=0"
    # Run #67: on the colour background page the blue page
    # itself is the largest blue cluster (n=42795, y286..1052)
    # and shadowed the real enter key below it (y2090..2248),
    # so kb_color read pos=none with the keyboard plainly up.
    # The enter key is 80..280px tall at 2400; prefer clusters
    # in that height band, largest first. Fall back to the
    # largest cluster only when none qualifies (log shows it).
    lo, hi = 60 * h // 2400, 300 * h // 2400
    keylike = [c for c in clusters if lo <= c[-1] - c[0] <= hi]
    pool = keylike or clusters
    best = max(pool, key=lambda c: sum(rows[y][0] for y in c))
    n = sum(rows[y][0] for y in best)
    cx = sum(rows[y][1] for y in best) // max(n, 1)
    top, bot = best[0], best[-1]
    dark = 0
    for y in range(max(0, top - 560 * h // 2400), max(0, top - 40 * h // 2400), 4):
        base = y * w * bpp
        for x in range(w // 20, w * 19 // 20, 4):
            i = base + x * bpp
            if (px[i] + px[i + 1] + px[i + 2]) / 3 < 110:
                dark += 1
    return f"blue_n={n} blue_cx={cx} blue_top={top} blue_bot={bot} dark_n={dark}"


def main():
    if len(sys.argv) >= 3 and sys.argv[1] == "--kb-locate":
        print(kb_locate(sys.argv[2]))
        return
    if len(sys.argv) >= 3 and sys.argv[1] == "--toolbar-y":
        print(toolbar_y(sys.argv[2]))
        return
    path = sys.argv[1]
    coords = [int(v) for v in sys.argv[2:]]
    assert len(coords) >= 4 and len(coords) % 4 == 0, "bands of 4 coords"
    w, h, bpp, px = read_png(path)
    for i in range(0, len(coords), 4):
        print(band_stats(w, h, bpp, px, *coords[i:i + 4]))


if __name__ == "__main__":
    main()
