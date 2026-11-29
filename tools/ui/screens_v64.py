"""UI v6.4 (owner, 2026-11-29), on top of screens_v63:

  HUD    INDEX joins the RIGHT column (owner: "at the left hand side when the chat is open we cant see some buttons,
         so we need to close chat always to open them"). Roblox's chat window opens over the top-left corner, where
         SHOP / SQUAD / INDEX stood. The right column is now STORE, DAILY, GIFT, INDEX, REBIRTH.

         Five buttons have to fit between two house rules at 1280 x 720: under the Store window's close button
         (it ends at y 105: hud_close) and above the touch jump button's zone (y > 489: safe_zone), with the
         house gap of 14 between buttons. That is 376 px: five 72 px buttons need 416. So the column is AUTHORED
         at 64 px a button (RIGHT_K = 64 / 72 of every size in it: y 113..489) and Ui/Screens draws it at 72
         (x 72/64) wherever there is room: always with a mouse (no jump button), and on a touch screen as far as
         Roblox's REAL jump button allows (measured at run time; a phone's lies lower than the gate's zone).
         The left column keeps SHOP and SQUAD; the stat rows under it move up by the cell INDEX left (72 + its
         gap) less STATS_DROP, which stays as room under SQUAD.
         THROW (2026-11-30): 90 % of its size (158 x 50) and 6 px lower, 10 px over the hotbar.
  Guide  seven progress pips (the guide has seven steps since 2026-11-29: one throw, no backpack lesson). The
         dialogue line (StepDetail) is in the theme's FREDOKA ONE instead of Luckiest Guy (owner: "a font even
         better and suitable" for the message box): Luckiest Guy is all capitals and heavy, hard to read as two
         lines of speech on a phone; Fredoka is rounded, friendly and reads in mixed case. The title, the name tag
         and the chip keep Luckiest Guy (the punch).
"""

from __future__ import annotations

import copy

import screens_v61 as v61
import screens_v63 as v63
from screens_v4 import find

PITCH = 72
RIGHT_K = 64 / 72    # the right column as authored; Ui/Screens RIGHT_GROW = 1 / RIGHT_K draws it at 72
RIGHT_GAP = 14       # the house gap between HUD buttons (fit_gate "gap")
RIGHT_Y = 113        # 8 under the Store window's close button (it ends at y 105)
RIGHT_ORDER = ("BtnStoreCell", "BtnDailyCell", "BtnGiftCell", "BtnIndexCell", "BtnRebirthCell")
THROW_K = 0.9       # the THROW button against its v6.3 size (176 x 56)
THROW_Y = -94       # its foot over the canvas bottom (was -100; the hotbar's top is at -84)
LEFT_STATS = ("FoodChip", "PowerCounter", "YenCounter", "LuckChip")
STATS_DROP = 40      # px of the freed cell kept between SQUAD and the food chip

DETAIL_PX, DETAIL_H = 23, 54

# the guide's pips are built from this module-level count (screens_v61.pips reads it when the screen is built)
v61.STEPS = 7


def _scaled(node, k):
    """A copy of `node` with every pixel measure times `k` (offsets, corners, text caps); strokes keep their
    weight. Scale components (the 0.5 of a centred anchor) are untouched."""
    node = copy.deepcopy(node)

    def walk(n):
        if not isinstance(n, dict):
            return
        for key in ("size", "pos"):
            v = n.get(key)
            if isinstance(v, list) and len(v) == 4:
                n[key] = [v[0], round(v[1] * k), v[2], round(v[3] * k)]
        for key in ("corner", "maxText"):
            if isinstance(n.get(key), (int, float)):
                n[key] = round(n[key] * k)
        for c in n.get("children") or []:
            walk(c)
    walk(node)
    return node


def hud():
    spec = _base_hud()
    root = {"children": spec["children"]}
    left = find(root, "LeftColumn")
    right = find(root, "RightColumn")
    index = next(c for c in left["children"] if c.get("name") == "BtnIndexCell")
    left_gap = (left["size"][3] - len(left["children"]) * PITCH) // max(len(left["children"]) - 1, 1)
    left["children"] = [c for c in left["children"] if c is not index]
    n_left = len(left["children"])
    freed = left["size"][3] - (n_left * PITCH + (n_left - 1) * left_gap)
    left["size"] = [0, left["size"][1], 0, n_left * PITCH + (n_left - 1) * left_gap]
    # the stat rows close most of the hole INDEX left; STATS_DROP of it stays as room under SQUAD (owner,
    # 2026-11-29: "bring the luck, coin, the strength info bit down so the ui icons above get enough space")
    for name in LEFT_STATS:
        part = find(root, name)
        pos = part["pos"]
        part["pos"] = [pos[0], pos[1], pos[2], pos[3] - freed + STATS_DROP]
    cells = {c.get("name"): c for c in right["children"]}
    cells["BtnIndexCell"] = index
    # (the builder numbers LayoutOrder by child order)
    right["children"] = [_scaled(cells[name], RIGHT_K) for name in RIGHT_ORDER]
    n = len(right["children"])
    cell = round(PITCH * RIGHT_K)
    right["size"] = [0, round(right["size"][1] * RIGHT_K), 0, n * cell + (n - 1) * RIGHT_GAP]
    right["pos"] = [1, -20, 0, RIGHT_Y]
    layout = right.get("layout")
    if isinstance(layout, dict):
        layout["gap"] = RIGHT_GAP
    # THROW a little smaller and a little lower (owner, 2026-11-30): 90 % of every size in it, its foot 6 px nearer
    # the hotbar (10 px clear of the bar's top instead of 16). Ui/Screens still lifts it with the bar on a phone.
    for i, k in enumerate(spec["children"]):
        if k.get("name") == "ThrowButton":
            small = _scaled(k, THROW_K)
            small["pos"] = [0.5, 0, 1, THROW_Y]
            spec["children"][i] = small
    return spec


def guide():
    spec = v61.guide()
    detail = find({"children": spec["children"]}, "StepDetail")
    detail.pop("font", None)  # the theme's font (Fredoka One)
    # a rounded face reads smaller than Luckiest Guy at the same size: 23 px over the two lines (was 20), still
    # inside the 130-tall box (y 70..124)
    detail.update({"maxText": DETAIL_PX, "size": [0, detail["size"][1], 0, DETAIL_H],
                   "textScale": round(DETAIL_PX / DETAIL_H, 4)})
    return spec


def _base_hud():
    fn = next(f for f in v63.SCREENS if getattr(f, "__name__", "") == "hud")
    return fn()


_REPLACE = {"hud": hud, "guide": guide}
SCREENS = [_REPLACE.get(getattr(fn, "__name__", ""), fn) for fn in v63.SCREENS]
TEMPLATES = list(getattr(v63, "TEMPLATES", []))
