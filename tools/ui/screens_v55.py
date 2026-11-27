"""UI v5.5 (owner's final polish, 2026-11-27), on top of screens_v54.

  HUD          HeroBar      bottom centre: the player's heroes as a row of portrait tiles (BarScroll, built by
                            code from the hidden HeroTile). A tile on the plot wears the green OnPlot tick; a tap
                            stores a placed hero or places a stored one. BarCount says how many are stored.
               ThrowButton  beside the bar: takes the player to the throw spot from anywhere.
               StoreButton  over the bar, only while a hero is in the hands: keep it in storage instead of
                            placing it.
  TrainingBar  the bottom panel is a slim strip (rank, bar, power per rep), UPGRADE READY is a small pill, and the
               "+N POWER" of every rep is RepPop: the power icon and the number, floated up and faded by code.
"""

from __future__ import annotations

import mp4
import screens_v4 as v4
import screens_v54 as v54
from mp4 import T
from screens_v4 import WHITE, frame, ico, row

CX, CY = v54.CX, v54.CY
TILE = 58
TILES = 5
GAP = 14
PAGER = 36
BAR_W, BAR_H = TILES * TILE + 2 * PAGER + (TILES + 1) * GAP + 28, 102


def hero_tile(index):
    return {"type": "button", "name": f"HeroTile{index}", "colour": "info", "size": [0, TILE, 0, TILE], "corner": 14,
            "depth": 3, "sizeClass": "HUD", "centre": False, "children": [
                {"type": "frame", "name": "Thumb", "transparent": True, "cls": "ViewportFrame",
                 "size": [1, -8, 1, -10], "pos": [0.5, 0, 0.5, -2], "anchor": [0.5, 0.5], "children": [], "z": 2},
                {"type": "frame", "name": "OnPlot", "colour": ["#7BF0A8", "#1FB866"], "keyline": WHITE, "corner": 9,
                 "size": [0, 18, 0, 18], "pos": [1, -2, 0, 2], "anchor": [1, 0], "z": 4, "overhang": True,
                 "children": [{**ico("IconTick", 12, pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 5}]},
            ]}


def pager(name, glyph):
    node = {"type": "button", "name": name, "colour": "grey", "size": [0, PAGER, 0, TILE], "corner": 12, "depth": 3,
            "sizeClass": "HUD", "centre": False, "children": [
                {**T("Glyph", glyph, 24, 26, font="display", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 3}]}
    return node


def hud():
    spec = next(fn for fn in v54.SCREENS if fn.__name__ == "hud")()
    # (no sideways scroller: six tiles and two page buttons)
    tiles = frame("BarTiles", TILES * TILE + 2 * PAGER + (TILES + 1) * GAP, TILE,
                  [pager("PagePrev", "<")] + [hero_tile(i) for i in range(1, TILES + 1)] + [pager("PageNext", ">")],
                  layout=row(GAP, "center"), pos=[0.5, 0, 1, -9], anchor=[0.5, 1])
    count = {"type": "frame", "name": "BarCountChip", "colour": ["#3A4196", "#262B6E"], "keyline": "#5A63C8",
             "corner": 11, "size": [0, 190, 0, 22], "pos": [0.5, 0, 0, 6], "anchor": [0.5, 0], "z": 3,
             "children": [T("BarCount", None, 176, 14, font="display", samples=["HEROES  42 + 12 STORED", "NO HEROES YET"],
                            pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5])]}
    bar = {"type": "panel", "name": "HeroBar", "colour": ["#262B6E", "#161A48"], "keyline": "#5A63C8", "depth": 0,
           "corner": 20, "size": [0, BAR_W, 0, BAR_H], "pos": [0.5, 0, 1, -10], "anchor": [0.5, 1],
           "children": [tiles, count]}
    # over the bar, clear of the thumbstick and jump zones in the corners
    throw = mp4.vbtn("ThrowButton", "coral", "L", icon="IconThrow", text="THROW",
                     pos=[0.5, BAR_W // 2, 1, -(BAR_H + 18)], anchor=[1, 1], z=3)
    store = {**mp4.vbtn("StoreButton", "info", "L", icon="IconBench", text="STORE HERO",
                        pos=[0.5, -BAR_W // 2, 1, -(BAR_H + 18)], anchor=[0, 1], z=3),
             "visible": False, "mockHide": True}
    spec["children"] += [bar, throw, store]
    return spec


def training():
    spec = v54.training()
    kids = spec["children"]
    # the bottom panel: one slim strip (it was 600 x 124 and stood over the ground)
    pw = 430
    panel = v4.card("TrainingPanel", pw, 58, ["#262B6E", "#161A48"], [
        T("RankName", None, 150, 17, colour="power", font="display", align="left", samples=["CHAMPION", "ROOKIE"],
          pos=[0, 14, 0, 6]),
        {**frame("RepRow", 220, 20, [
            ico("IconPower", 16, name="PowerIcon"),
            mp4.auto_label("PowerPerRep", ["+999.99Qi / REP  X4", "+560 / REP"], 15, colour="power"),
        ], layout=row(5, "end"), pos=[1, -14, 0, 6], anchor=[1, 0]), "autoW": 0},
        mp4.track("ProgressBar", pw - 24, 22, 0.58, "#38BDF8", text_name="ProgressText",
                  samples=["999.99Qi / 999.99Qi -> LEGEND", "9.01K / 70K -> ELITE"], px=14, pos=[0.5, 0, 0, 30],
                  anchor=[0.5, 0]),
    ], pos=[0.5, 0, 1, -10], anchor=[0.5, 1])
    # UPGRADE READY: a small pill over the strip
    ready = {"type": "panel", "name": "UpgradeReady", "colour": ["#FFE066", "#FFA41B"], "paintable": True,
             "keyline": WHITE, "depth": 0, "corner": 17, "size": [0, 236, 0, 34], "pos": [0.5, 0, 1, -76],
             "anchor": [0.5, 1], "visible": False, "children": [
                 {**ico("IconTrainBig", 26, name="ReadyIcon", pos=[0, 20, 0.5, 0], anchor=[0.5, 0.5]), "z": 3},
                 {**T("ReadyTitle", "UPGRADE READY!", 190, 17, font="display", align="left", pos=[0, 38, 0.5, 0],
                      anchor=[0, 0.5]), "z": 3},
             ]}
    # every rep: the power icon and "+N", floated and faded by code
    pop = {**frame("RepPop", 260, 38, [
        ico("IconPower", 34, name="RepIcon"),
        mp4.auto_label("RepPower", ["+999.99Qi", "+120"], 32, colour="power"),
    ], layout=row(6, "start"), pos=[0, CX + 118, 0, CY - 70]), "autoW": 0, "z": 5}
    out = []
    for k in kids:
        name = k.get("name")
        if name == "TrainingPanel":
            out.append(panel)
        elif name == "UpgradeReady":
            out.append(ready)
        elif name == "RepPower":
            out.append(pop)
        else:
            out.append(k)
    spec["children"] = out
    return spec


def _swap(fn):
    if fn.__name__ == "hud":
        return hud
    if fn.__name__ == "training":
        return training
    return fn


SCREENS = [_swap(fn) for fn in v54.SCREENS]
TEMPLATES = list(v54.TEMPLATES)
