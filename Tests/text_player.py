#!/usr/bin/env python3
"""The player at the sidebar's foot (TextPlayer) in the optimised build, not
muted, drawn again and again: paused, played, the column folded, tabs picked.

Build first (`./build.sh`), then `python3 Tests/text_player.py`. It uses the
split suite's harness. An earlier player crashed only in the optimised build
and only unmuted, and every other player test mutes its tabs. Nothing is
heard all the same: the tone is samples of zero, checked in the page.
"""
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import split_view as sv  # noqa: E402

sv.use("text-player")
t = sv.T()
TONE = """(function () {
  var n = 8000 * 60, b = new ArrayBuffer(44 + n * 2), d = new DataView(b);
  function s(o, x) { for (var i = 0; i < x.length; i++) d.setUint8(o + i, x.charCodeAt(i)) }
  s(0, 'RIFF'); d.setUint32(4, 36 + n * 2, true); s(8, 'WAVEfmt '); d.setUint32(16, 16, true);
  d.setUint16(20, 1, true); d.setUint16(22, 1, true); d.setUint32(24, 8000, true); d.setUint32(28, 16000, true);
  d.setUint16(32, 2, true); d.setUint16(34, 16, true); s(36, 'data'); d.setUint32(40, n * 2, true);
  for (var i = 0; i < n; i++) if (d.getInt16(44 + i * 2, true) !== 0) throw 'not silent';
  var a = document.createElement('audio'); a.id = 't'; a.loop = true;
  a.src = URL.createObjectURL(new Blob([b], { type: 'audio/wav' }));
  document.body.appendChild(a); a.play().catch(function () {}); return 1 })()"""


def draw(): sv.cmd({"do": "agents", "action": "draw"}); time.sleep(0.25)
def tab(id): return next(x for x in sv.cmd({"do": "tabs"})["tabs"] if x["id"] == id)
def alive():
    try: return bool(sv.pids()) and "tabs" in sv.cmd({"do": "tabs"})
    except Exception: return False


try:
    sv.setup(**{"sidebar": True, "sidebar.player": True, "float.leave": False})
    sv.launch()
    a = sv.page("a"); b = sv.page("b")
    sv.cmd({"do": "select", "id": a}); time.sleep(1)
    sv.cmd({"do": "wait", "id": a, "seconds": 5})
    sv.ev(a, TONE); time.sleep(2); draw()
    t.ok("playing, not muted", tab(a)["noisy"], tab(a))
    done = 0
    try:
        for n in range(12):
            sv.cmd({"do": "select", "id": b if n % 2 == 0 else a}); draw()
            if n % 2 == 0:  # the bench's player is for a tab out of sight
                sv.cmd({"do": "player", "act": "still"}); draw()
                sv.cmd({"do": "player", "act": "play"}); time.sleep(0.6); draw()
            for wide in (False, True):
                sv.cmd({"do": "press", "code": 1, "chars": "s", "mods": ["cmd"]}); draw()
            done += 1
        t.ok("still playing with its sound on at the end", tab(a)["noisy"], tab(a))
        sv.cmd({"do": "mute", "id": a}); draw()
    except Exception as fault: print("stopped:", repr(fault)[:200])
    t.ok("paused, muted, folded and picked, over and over: still running", alive() and done == 12, done)
finally:
    t.done(); sv.finish()
sys.exit(1 if t.failed else 0)
