#!/usr/bin/env python3
"""UI-hierarchy helpers for the Lingxi CI bench.

Everything is derived from `uiautomator dump` XML at run time. There are
NO hardcoded pixel coordinates anywhere: nodes are located by text,
content-description, resource-id, or - for the keyboard - by the geometry
of the KeyView node set itself.

Keyboard geometry (jevglass qwerty layout, from the theme definition):
  row 1: q w e r t y u i o p            (10 keys)
  row 2: (spacer) a s d f g h j k l    (9 keys)
  row 3: Shift z x c v b n m BackSpace (9 keys)  <- BackSpace = rightmost
  row 4: Mode_switch, Schema_zh_en (中/英 toggle, 2nd from left), symbols,
         comma, space (widest), period, slash, Return

KeyView labels are drawn on canvas, so key nodes carry bounds but no
text; rows are recovered by clustering node centers on y.
"""
import json
import re
import sys
import xml.etree.ElementTree as ET


def load(path):
    return ET.parse(path).getroot()


def all_nodes(root):
    return list(root.iter("node"))


def center_of(bounds):
    m = re.match(r"\[(\d+),(\d+)\]\[(\d+),(\d+)\]", bounds or "")
    if not m:
        return None
    x1, y1, x2, y2 = map(int, m.groups())
    return ((x1 + x2) // 2, (y1 + y2) // 2, x1, y1, x2, y2)


def label_of(node):
    return ((node.get("text") or "") + " " + (node.get("content-desc") or "")).strip()


def _node_matches(n, rx, clickable_only):
    # Run #4 lesson: uiautomator dump nodes include non-clickable labels
    # (e.g. a "Done" TextView with clickable="false"). A tap helper that
    # returns such a node sends 43 futile taps at a dead label. Tapping
    # must only ever target clickable nodes; detection-only callers use
    # the plain (non-clickable-filtered) variant.
    if clickable_only and n.get("clickable") != "true":
        return False
    return rx.search(label_of(n)) is not None


def find_text(path, pattern, clickable_only=False):
    # Case-insensitive: run #4 proved the real wizard button text is
    # "NEXT" (R.string.setup__next) while a synthetic-dump guess said
    # "Next"; a case-sensitive pattern can never be trusted for button
    # wording. Real-device dumps are the only evidence for wording.
    rx = re.compile(pattern, re.IGNORECASE)
    for n in all_nodes(load(path)):
        if _node_matches(n, rx, clickable_only):
            c = center_of(n.get("bounds"))
            if c:
                print(f"{c[0]} {c[1]}")
                return
    sys.exit(1)


def find_text_clickable(path, pattern):
    find_text(path, pattern, clickable_only=True)


def _parent_map(root):
    return {c: p for p in root.iter() for c in p}


def _tap_center(node, parents):
    # Tap target for a matched node: the node itself when clickable, else
    # its nearest clickable ancestor (max 6 levels up). The ancestor must
    # be row-sized (height <= 800px) so a full-screen container can never
    # be returned as a tap target. Returns (x, y) or None.
    #
    # Run #5: the diagnostics row "View JevLog (diagnostics)" is a
    # clickable=false TextView inside a clickable=true LinearLayout row
    # ([0,1835][1080,2070], centre 540,1952). The run #4 strict
    # clickable-only filter rejected the text and the row was never tapped
    # in 12 passes. The run #4 "Done" label (done_text, clickable=false)
    # has NO clickable ancestor at all, so the same rule still rejects it.
    # The "JEV log diagnostics" section header above the row is likewise
    # unclickable all the way up. All three behaviours are verified
    # against the real run #4 / run #5 dumps, not synthetic ones.
    cur = node
    depth = 0
    while cur is not None and depth <= 6:
        if cur.get("clickable") == "true":
            c = center_of(cur.get("bounds"))
            if c and (c[5] - c[3]) <= 800:
                return (c[0], c[1])
            return None
        cur = parents.get(cur)
        depth += 1
    return None


def find_text_tap(path, pattern):
    # First node whose text/content-desc matches (case-insensitive) that
    # resolves to a tap target. Nodes that match but resolve to nothing
    # (dead labels) are skipped, not returned - the scan continues to the
    # next matching node.
    root = load(path)
    parents = _parent_map(root)
    rx = re.compile(pattern, re.IGNORECASE)
    for n in all_nodes(root):
        if rx.search(label_of(n)) is not None:
            xy = _tap_center(n, parents)
            if xy:
                print(f"{xy[0]} {xy[1]}")
                return
    sys.exit(1)


def find_rid_tap(path, suffix):
    root = load(path)
    parents = _parent_map(root)
    for n in all_nodes(root):
        if (n.get("resource-id") or "").endswith(suffix):
            xy = _tap_center(n, parents)
            if xy:
                print(f"{xy[0]} {xy[1]}")
                return
    sys.exit(1)


def find_rid(path, suffix, clickable_only=False):
    for n in all_nodes(load(path)):
        if (n.get("resource-id") or "").endswith(suffix):
            if clickable_only and n.get("clickable") != "true":
                continue
            c = center_of(n.get("bounds"))
            if c:
                print(f"{c[0]} {c[1]}")
                return
    sys.exit(1)


def find_rid_clickable(path, suffix):
    find_rid(path, suffix, clickable_only=True)


def text_by_rid(path, suffix):
    # Run #38 hardening: the old first-suffix-match could bind to a
    # lookalike id (e.g. omnibox_url_bar also ends with url_bar) if
    # Chrome ever ships both. Prefer an exact id segment match
    # (":id/<suffix>"), then a focused node (the live omnibox is
    # focused while typing), then document order. The placeholder
    # hint of an empty EditText is exposed as its text by
    # uiautomator; that is genuine empty-field evidence ONLY when
    # the dump itself is fresh (lib.sh dump_ui now guarantees no
    # stale file is ever pulled).
    cands = [n for n in all_nodes(load(path))
             if (n.get("resource-id") or "").endswith(suffix)]
    if not cands:
        sys.exit(1)
    exact = [n for n in cands
             if (n.get("resource-id") or "").endswith(":id/" + suffix)]
    pool = exact or cands
    focused = [n for n in pool if n.get("focused") == "true"]
    node = (focused or pool)[0]
    print(node.get("text") or "")


def cmd_rid_nodes(path, needle):
    # Diagnostic: every node whose resource-id contains needle,
    # one line each (rid, focused, bounds, text). Lets a field
    # reader log WHY it read what it read instead of a bare value.
    for n in all_nodes(load(path)):
        rid = n.get("resource-id") or ""
        if needle in rid:
            print(f"rid={rid} focused={n.get('focused')} "
                  f"bounds={n.get('bounds')} text=[{n.get('text') or ''}]")


def key_rows(path):
    keys = []
    for n in all_nodes(load(path)):
        if (n.get("class") or "").endswith("KeyView"):
            c = center_of(n.get("bounds"))
            if c:
                keys.append(c)
    keys.sort(key=lambda c: ((c[3] + c[5]) // 2, c[2]))
    rows = []
    for c in keys:
        cy = (c[3] + c[5]) // 2
        for r in rows:
            rcy = (r[0][3] + r[0][5]) // 2
            if abs(cy - rcy) < 24:
                r.append(c)
                break
        else:
            rows.append([c])
    rows.sort(key=lambda r: (r[0][3] + r[0][5]) // 2)
    for r in rows:
        r.sort(key=lambda c: c[2])
    return rows


def cmd_rows(path):
    rows = key_rows(path)
    print(json.dumps([
        {"count": len(r),
         "keys": [{"cx": k[0], "cy": k[1], "w": k[4] - k[2], "h": k[5] - k[3]} for k in r]}
        for r in rows]))


def cmd_key(path, which):
    rows = key_rows(path)
    if len(rows) < 4:
        print(f"ERROR: only {len(rows)} KeyView rows in dump", file=sys.stderr)
        sys.exit(2)
    if which == "backspace":
        nine = [r for r in rows if len(r) == 9]
        row = nine[-1] if nine else rows[2]
        k = row[-1]
    elif which == "schema_toggle":
        k = rows[-1][1]
    elif which == "space":
        k = max(rows[-1], key=lambda k: k[4] - k[2])
    else:
        sys.exit(2)
    print(f"{k[0]} {k[1]}")


def cmd_all_text(path):
    for n in all_nodes(load(path)):
        t = (n.get("text") or "").strip()
        if t:
            print(t)


def cmd_edit_nodes(path):
    # Run #58 deep-dive: measure the overlay EditText from the
    # dump itself - class, bounds, centre, focused/clickable -
    # plus the overlay title/pill nodes, so the tap target is
    # evidence, not geometry folklore. Empty dump prints a
    # marker instead of crashing the caller.
    try:
        nodes = all_nodes(load(path))
    except Exception as e:
        print(f"EDIT_NODES dump-unreadable: {e}")
        return
    shown = 0
    for n in nodes:
        cls = n.get("class") or ""
        label = label_of(n)
        if cls.endswith("EditText") or re.search(
                r"Test input|Type text|测试输入|输入文本", label, re.I):
            c = center_of(n.get("bounds"))
            centre = f"{c[0]},{c[1]}" if c else "none"
            print(f"EDIT_NODE class={cls} bounds={n.get('bounds')} "
                  f"centre={centre} focused={n.get('focused')} "
                  f"clickable={n.get('clickable')} "
                  f"rid={n.get('resource-id')} text=[{label}]")
            shown += 1
    if not shown:
        print("EDIT_NODES none (no EditText / overlay nodes in dump)")


if __name__ == "__main__":
    cmd, args = sys.argv[1], sys.argv[2:]
    if cmd == "find-text":
        find_text(args[0], args[1])
    elif cmd == "find-text-clickable":
        find_text_clickable(args[0], args[1])
    elif cmd == "find-text-tap":
        find_text_tap(args[0], args[1])
    elif cmd == "find-rid":
        find_rid(args[0], args[1])
    elif cmd == "find-rid-clickable":
        find_rid_clickable(args[0], args[1])
    elif cmd == "find-rid-tap":
        find_rid_tap(args[0], args[1])
    elif cmd == "text-by-rid":
        text_by_rid(args[0], args[1])
    elif cmd == "rid-nodes":
        cmd_rid_nodes(args[0], args[1])
    elif cmd == "rows":
        cmd_rows(args[0])
    elif cmd == "key":
        cmd_key(args[0], args[1])
    elif cmd == "edit-nodes":
        cmd_edit_nodes(args[0])
    elif cmd == "all-text":
        cmd_all_text(args[0])
    else:
        sys.exit(2)
