#!/usr/bin/env python3
"""⌘S: only the page's width changes, following the column on every frame.

Build first (`./build.sh`), then `python3 Tests/fold_follows.py`. A hidden
probe in a world of its own (split_view.py's harness), its window staged far
off every screen (Bench "foldframes", "track"). The page keeps its height,
its gap from the window's far sides and its round corners from the first
frame to the last, folded away too, and its near edge never goes back on
itself. Turned off (Resize the page as it slides), the page takes its width
in one step, as before.
"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

sv.use("fold-follows")
t = sv.T()
GAP = 8


def press(live, right=False):
    sv.cmd({"do": "settings", "set": "sidebar.liveReflow", "value": live})
    time.sleep(0.5)
    for p in sv.cmd({"do": "foldframes", "times": 2, "slides": False, "track": True, "span": 0.9})["presses"]:
        yield ("show" if p["was"] else "hide"), p["track"], p["pageWidths"]


try:
    sv.setup(sidebar=True); sv.launch()
    sv.cmd({"do": "resize", "width": 1440, "height": 900, "steps": 1})
    sv.page("follow")
    time.sleep(0.6)
    sv.cmd({"do": "foldframes", "times": 2, "slides": False})  # staged, warmed up
    for side in ("left", "right"):
        sv.cmd({"do": "settings", "set": "tabs.layout", "value": side}); time.sleep(0.8)
        for way, track, _ in press(True):
            name = f"{side} {way}"
            cards = [f["card"] for f in track]
            w = track[0]["window"][2]; h = track[0]["window"][3]
            lefts = [round(c[0]) for c in cards]; rights = [round(w - c[0] - c[2]) for c in cards]
            near, far = (lefts, rights) if side == "left" else (rights, lefts)
            t.ok(f"{name}: the gap on the far side never changes", all(abs(x - GAP) <= 1 for x in far), sorted(set(far)))
            t.ok(f"{name}: nor the one at the foot", all(abs(h - c[1] - c[3] - GAP) <= 1 for c in cards), sorted({h - c[1] - c[3] for c in cards}))
            t.ok(f"{name}: nor the height", max(c[3] for c in cards) - min(c[3] for c in cards) <= 1, sorted({c[3] for c in cards}))
            radii = {round(f["radius"], 1) for f in track}
            t.ok(f"{name}: nor the round corners", len(radii) == 1 and min(radii) > 0, radii)
            steps = [b - a for a, b in zip(near, near[1:]) if a != b]
            t.ok(f"{name}: the near edge goes one way, in many steps",
                 len(steps) >= 8 and (all(s < 1 for s in steps) or all(s > -1 for s in steps)), steps)
            t.ok(f"{name}: and none of them a jump", max(map(abs, steps), default=999) <= 80, steps)
            t.ok(f"{name}: the page is as wide as its card all the way",
                 all(abs(f["page"][2] - f["card"][2]) <= 1.5 for f in track), [(f["page"][2], f["card"][2]) for f in track][:12])
            if way == "hide":
                t.ok(f"{name}: folded away, the same gap on the near side", abs(near[-1] - GAP) <= 1, near[-1])
    sv.cmd({"do": "settings", "set": "tabs.layout", "value": "left"}); time.sleep(0.8)
    for way, track, widths in press(False):
        t.ok(f"off, {way}: the page takes its width in one step", len(set(widths)) <= 2, widths)
finally:
    t.done(); sv.finish()
sys.exit(1 if t.failed else 0)
