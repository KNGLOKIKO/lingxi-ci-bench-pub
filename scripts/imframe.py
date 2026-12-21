#!/usr/bin/env python3
"""Extract the input-method window frame from `dumpsys window windows`.

Fallback geometry source, used only when the uiautomator hierarchy does
not expose KeyView nodes. Prints "x1 y1 x2 y2" of the IME window.

Run #7 lesson: on API 34 the dumpsys output contains NO
"containing=[x1,y1][x2,y2]" field at all (0 occurrences in the real
capture), so the old containing-only parser always failed and every
key coordinate came back empty. The usable geometry is the
InputMethod window block's touchable region:

    touchable region=SkRegion((0,1436,1080,2400))

which is exactly the calibrated keyboard frame. The same block's
"Frames: ... frame=[0,136][1080,2400]" is NOT the keyboard touch area
(it starts below the status bar) and must not be substituted.

Other windows also carry a touchable region (e.g. ScreenDecorOverlay
SkRegion((480,0,625,136))), so only the InputMethod block's region
counts. Blocks are split on the "Window #N" headers first; a lazy
".*?InputMethod" scan would swallow every preceding window block.
"""
import re
import sys

text = sys.stdin.read()

# Split into per-window blocks; each block starts at its header line.
blocks = re.split(r"(?=^  Window #\d+ )", text, flags=re.M)
im_blocks = [b for b in blocks
             if b.startswith("  Window #") and "InputMethod" in b.split("\n", 1)[0]]

best = None
for block in im_blocks:
    # Preferred: the IME window's touchable region (keyboard touch area).
    f = re.search(r"touchable region=SkRegion\(\((\d+),(\d+),(\d+),(\d+)\)\)", block)
    if f:
        cand = tuple(map(int, f.groups()))
        if cand[2] > cand[0] and cand[3] > cand[1]:
            best = cand
            break
    # Compatibility fallback: older dumpsys format.
    f = re.search(r"containing=\[(\d+),(\d+)\]\[(\d+),(\d+)\]", block)
    if f:
        best = tuple(map(int, f.groups()))
        break
if best is None:
    # Last resort: any containing frame that spans the full width and
    # sits in the bottom half with a plausible keyboard height.
    frames = [tuple(map(int, m.groups())) for m in
              re.finditer(r"containing=\[(\d+),(\d+)\]\[(\d+),(\d+)\]", text)]
    cands = [f for f in frames if f[0] == 0 and f[2] >= 1000 and 400 <= (f[3] - f[1]) <= 1100]
    if cands:
        best = max(cands, key=lambda f: f[1])
if best is None:
    sys.exit(1)
print(*best)
