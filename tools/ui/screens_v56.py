"""UI v5.6 (owner's second polish review, 2026-11-27), on top of screens_v55. The look itself (the ink outline
and the light rim inside it, heavier text strokes) is mp4's, so EVERY screen has it; this layer redoes the
three things the owner named, after his reference shots:

  HUD          HeroBar      a plain hotbar, no box round it: five square tiles. On a tile: the hero, what it
                            earns a second (Earn, green, on top), its key (Key, 1 to 5), and where it is:
                            OnPlot (green tick) on the base, InBag (the backpack) in the backpack. A tap, or
                            its number key, moves it between the two. PagePrev / PageNext when there are more.
               ThrowButton  centred over the bar. StoreButton ("PUT IN BACKPACK") takes its place while a
                            hero is in the hands.
  TrainingBar  the reference's training screen: one wide LevelBar across the bottom (LevelText left, LevelCount
               right, Fill), a big STOP (StopButton) over it, TitleChip (the rank, a title earned every ten
               levels) on its left end and RepChip (power per rep) on its right, UPGRADE READY a small pill
               over STOP. The game has NO card behind it: TimingRing is one glossy TAP button the ring
               closes onto, Focus is five stars under it. RepPop is a hidden template: the client floats a copy by the trainee for
               every rep. The round X is gone (STOP, Backspace or X leave).
  Rebirth      the reward card is four tiles (yen, training, luck, lucky throws): a big number and a caption
               each, instead of two crowded lines.
"""

from __future__ import annotations

import math

import mangapop as mp
import mp4
import screens_v4 as v4
import screens_v43 as v43
import screens_v44 as v44
import screens_v55 as v55
from mp4 import T
from screens_v4 import WHITE, frame, ico, row

CX, CY = v55.CX, v55.CY
TILE = 72
TILES = 5
GAP = 14
PAGER = 34
BAR_W = TILES * TILE + 2 * PAGER + (TILES + 1) * GAP


# =================================================================== HUD: the hotbar

def hero_tile(index):
    # v5.7, after the owner's reference: a translucent slate tile in an ink outline with a pale bevel, the hero
    # filling it, the income in green on the top edge, the key bottom-left, the mutation (or the rarity from Rare
    # up) bottom-right. On the base: a small green tick badge; in the backpack: a small backpack badge and the
    # hero dimmed.
    node = {"type": "button", "name": f"HeroTile{index}", "colour": ["#6E7486", "#3C404C"],
            "size": [0, TILE, 0, TILE], "corner": 14, "depth": 3, "sizeClass": "HUD", "centre": False,
            "children": [
                {"type": "frame", "name": "Thumb", "transparent": True, "cls": "ViewportFrame",
                 "size": [1, 0, 1, 0], "pos": [0.5, 0, 0.5, 4], "anchor": [0.5, 0.5], "children": [], "z": 2,
                 "overhang": True},
                {**T("Earn", None, TILE + 10, 20, colour="confirm", font="display",
                     samples=["999.9Qi/s", "720K/s"], pos=[0.5, 0, 0, 2], anchor=[0.5, 0]), "z": 5,
                 "overhang": True},
                {**T("Key", str(index), 20, 22, font="display", align="left", pos=[0, 5, 1, 0], anchor=[0, 1]),
                 "z": 5, "overhang": True},
                {**T("Tag", None, TILE - 24, 14, colour="buy", font="display", align="right",
                     samples=["GALAXY", "EPIC"], pos=[1, -5, 1, -2], anchor=[1, 1]), "z": 5, "overhang": True},
                {"type": "frame", "name": "OnPlot", "colour": ["#7BF0A8", "#1FB866"], "keyline": "#0B0D2B",
                 "corner": 1, "size": [0, 20, 0, 20], "pos": [1, 5, 0, -5], "anchor": [1, 0], "z": 6,
                 "overhang": True, "noBevel": True,
                 "children": [{**ico("IconTick", 13, pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 7}]},
                {**ico("IconBench", 24, name="InBag", pos=[1, 6, 0, -6], anchor=[1, 0]), "z": 6, "overhang": True,
                 "visible": False, "mockHide": True},
            ]}
    node["attrs"] = {**node.get("attrs", {}), "PressLip": 3}
    return node


def hud():
    spec = v55.hud()
    kids = [k for k in spec["children"] if k.get("name") not in ("HeroBar", "ThrowButton", "StoreButton")]
    bar = frame("HeroBar", BAR_W, TILE,
                [v55.pager("PagePrev", "<")] + [hero_tile(i) for i in range(1, TILES + 1)]
                + [v55.pager("PageNext", ">")],
                layout=row(GAP, "center"), pos=[0.5, 0, 1, -12], anchor=[0.5, 1])
    for p in (bar["children"][0], bar["children"][-1]):
        p["size"] = [0, PAGER, 0, TILE - 12]
    over = -(TILE + 12 + 16)
    throw = mp4.vbtn("ThrowButton", "coral", "L", icon="IconThrow", text="THROW", minw=210,
                     pos=[0.5, 0, 1, over], anchor=[0.5, 1], z=3)
    store = {**mp4.vbtn("StoreButton", "info", "L", icon="IconBench", text="PUT IN BACKPACK",
                        pos=[0.5, 0, 1, over], anchor=[0.5, 1], z=3), "visible": False, "mockHide": True}
    spec["children"] = kids + [bar, throw, store]
    return spec


# =================================================================== TrainingBar

BAR_LW, BAR_LH = 680, 46


def training():
    spec = v55.training()
    root = {"children": spec["children"]}
    drop = {"TrainingPanel", "UpgradeReady", "ExitButton", "RepPop", "TapHint", "FocusBar", "Combo"}
    kids = [k for k in spec["children"] if k.get("name") not in drop]

    # ---- the bottom: the level bar, STOP over it, the title and the power per rep on its ends
    fill = mp.fill_frame("Fill", "#38BDF8", size=[0.6, -6, 1, -6], pos=[0, 3, 0.5, 0], anchor=[0, 0.5],
                         outline=False, corner=13, overhang=True)
    fill["children"] = [mp4.sheen(corner=13, opacity=0.34, angle=-90, bands=((0.58, 0.12), (0.70, 0.06)))]
    level = {"type": "frame", "name": "LevelBar", "colour": ["#0B0D29", "#1B2058"], "size": [0, BAR_LW, 0, BAR_LH],
             "corner": 16, "keyline": "#3A4196", "pos": [0.5, 0, 1, -12], "anchor": [0.5, 1], "children": [
                 fill,
                 {**T("LevelText", None, 250, 26, font="display", align="left", samples=["LEVEL 170", "LEVEL 1"],
                      pos=[0, 18, 0.5, 0], anchor=[0, 0.5]), "z": 3, "overhang": True},
                 {**T("LevelCount", None, 330, 22, font="display", align="right",
                      samples=["999.99Qi / 999.99Qi", "1,877 / 2,003"], pos=[1, -18, 0.5, 0], anchor=[1, 0.5]),
                  "z": 3, "overhang": True},
             ]}
    row_y = -(12 + BAR_LH + 10)
    stop = mp4.vbtn("StopButton", "premium", "L", text="STOP", w=200, px=34, pos=[0.5, 0, 1, row_y],
                    anchor=[0.5, 1], z=3)
    title = {**v43.icon_chip("TitleChip", "TitleName", "IconStar", ["TRANSCENDENT", "ROOKIE"], "#1B1F4B", px=18,
                             h=36, keyline=mp4.PANEL_EDGE),
             "pos": [0.5, -BAR_LW // 2, 1, row_y - 2], "anchor": [0, 1]}
    rep = {**v43.icon_chip("RepChip", "PowerPerRep", "IconPower", ["+999.99Qi / REP  X4", "+560 / REP"], "#1B1F4B",
                           px=18, h=36, keyline=mp4.PANEL_EDGE),
           "pos": [0.5, BAR_LW // 2, 1, row_y - 2], "anchor": [1, 1]}
    ready = v4.find(root, "UpgradeReady")
    ready.update({"pos": [0.5, 0, 1, row_y - 68 - 10]})

    # ---- the game. NO card behind it (owner: the box hid the ground) and no bar under it:
    #   TimingRing  is one glossy round button (TapFace, the word TapWord on it: TAP! / HOLD / LET GO); the
    #               white Shrink ring closes onto its rim (the tapped game), or the Fill disc swells over
    #               it (the held game). The ring-and-dumbbell picture is gone.
    #   FocusBar    is five stars under the game: Focus lights them one by one; all five = the awakening.
    #               FocusText only counts the awakening down.
    hint = T("TapHint", "TAP AS THE RING LANDS", 360, 20, font="display", pos=[0, CX, 0, CY - 150],
             anchor=[0.5, 0])
    # Focus: twenty segments on a dark track round the TAP button's rim (owner: show the progress round the
    # button's border); the client lights them. For the games without the button the same ring is moved beside
    # the picture, scaled down, round the FocusDial.
    box, r, n = 220, 79, 20
    segs = []
    for i in range(n):
        th = 2 * math.pi * i / n
        segs.append({"type": "frame", "name": f"Seg{i + 1}", "colour": ["#FFFFFF", "#FFFFFF"], "outline": False,
                     "corner": 4, "size": [0, 17, 0, 9],
                     "pos": [round(0.5 + r * math.sin(th) / box, 4), 0, round(0.5 - r * math.cos(th) / box, 4), 0],
                     "anchor": [0.5, 0.5], "rotation": round(math.degrees(th), 2), "z": 3, "overhang": True,
                     "children": []})
    dial = {"type": "frame", "name": "FocusDial", "colour": ["#2C3280", "#161A48"], "keyline": "#0B0D2B",
            "corner": 1, "size": [0, 136, 0, 136], "pos": [0.5, 0, 0.5, 0], "anchor": [0.5, 0.5], "z": 1,
            "overhang": True, "visible": False, "mockHide": True, "children": [
                {**T("DialWord", "FOCUS", 120, 26, font="display", colour="buy", pos=[0.5, 0, 0.5, 0],
                     anchor=[0.5, 0.5]), "z": 2}]}
    track = {**mp4.ring("FocusTrack", 2 * (r - 7), "#0B0D2B", 14, pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5], z=2),
             "overhang": True}
    focus = {**frame("FocusRing", box, box, [dial, track] + segs, pos=[0, CX, 0, CY], anchor=[0.5, 0.5]),
             "z": 1}
    focus_text = {**T("FocusText", None, 260, 22, colour="buy", font="display", samples=["AWAKENED! 8s"],
                      pos=[0, CX, 0, CY + 98], anchor=[0.5, 0]), "visible": False, "mockHide": True}
    combo = {**T("Combo", None, 260, 32, colour="buy", font="display", samples=["x3 COMBO", "x12 COMBO"],
                 pos=[0, CX, 0, CY - 158], anchor=[0.5, 1], z=5), "visible": False}
    ring = v4.find(root, "TimingRing")
    old = {k.get("name"): k for k in ring["children"]}
    face = {"type": "frame", "name": "TapFace", "colour": ["#FFE066", "#FF9A1A"], "paint": "#FFC93C",
            "keyline": "#3A4196", "corner": 1, "size": [0.62, 0, 0.62, 0], "pos": [0.5, 0, 0.5, 0],
            "anchor": [0.5, 0.5], "overhang": True, "z": 1, "children": [
                mp4.sheen(corner=1, opacity=0.34, angle=-90, bands=((0.56, 0.14), (0.70, 0.05)))]}
    mp4.mp3.gloss(face, "#FFC21A")
    word = {**T("TapWord", None, 130, 38, font="display", samples=["LET GO", "TAP!"], pos=[0.5, 0, 0.5, 0],
                anchor=[0.5, 0.5]), "z": 4, "overhang": True}
    old["Fill"]["z"] = 2
    ring["children"] = [face, old["Fill"], old["Shrink"], word]
    # every rep: the power icon and "+N" by the trainee; the client floats a copy of this each time
    pop = {**frame("RepPop", 260, 40, [
        ico("IconPower", 36, name="RepIcon"),
        mp4.auto_label("RepPower", ["+999.99Qi", "+120"], 34, colour="power"),
    ], layout=row(6, "start"), pos=[0, CX - 600, 0, CY - 96]), "autoW": 0, "z": 5, "visible": False,
        "mockHide": True}
    # the level-up moment (client: TrainingController:_levelUp): a white screen flash, LEVEL UP! slammed in over a
    # turning sunburst with the new level under it
    flash = {"type": "frame", "name": "ScreenFlash", "colour": ["#FFFFFF", "#FFFFFF"], "outline": False, "alpha": 1,
             "size": [1, 0, 1, 0], "z": 9, "children": [], "visible": False, "mockHide": True}
    burst = {**frame("LevelBurst", 420, 220, [
        {**mp4.sunburst(360, "#FFE066", 0.35, name="BurstRays", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 10},
        {**T("LevelUpTitle", "LEVEL UP!", 420, 72, colour="buy", font="display", pos=[0.5, 0, 0.5, -14],
             anchor=[0.5, 0.5]), "z": 11, "overhang": True},
        {**T("LevelUpNum", None, 300, 34, font="display", samples=["LEVEL 170", "LEVEL 18"],
             pos=[0.5, 0, 0.5, 48], anchor=[0.5, 0.5]), "z": 11, "overhang": True},
    ], pos=[0.4, 0, 0.3, 0], anchor=[0.5, 0.5]), "z": 10, "visible": False, "mockHide": True}
    spec["children"] = [focus] + kids + [flash, burst, hint, focus_text, combo, pop, ready, level, title, rep, stop]
    return spec


# =================================================================== Rebirth: four reward tiles

def rebirth():
    spec = v44.rebirth()
    reward = v4.find({"children": spec["children"]}, "Rewards")
    keep = [k for k in reward["children"] if k.get("name") not in ("IncomeLine", "LuckLine", "ForeverChip")]
    w, h = v44.REW_W, v44.R1_H
    tile_w, tile_h, gap = (w - 2 * 14 - 10) // 2, 58, 10

    def tile(name, icon, value_name, samples, caption, i):
        x = 14 + (i % 2) * (tile_w + gap)
        y = 44 + (i // 2) * (tile_h + gap)
        return {"type": "frame", "name": name, "colour": ["#8A3B0A", "#B4520C"], "alpha": 0.25, "keyline": "#FFF1B8",
                "corner": 14, "size": [0, tile_w, 0, tile_h], "pos": [0, x, 0, y], "z": 3, "children": [
                    {**ico(icon, 36, name=f"{name}Icon", pos=[0, 8, 0.5, 0], anchor=[0, 0.5]), "z": 4},
                    {**T(value_name, None, tile_w - 54, 22, font="display", align="left", samples=samples,
                         pos=[0, 50, 0, 4]), "z": 4},
                    {**T(f"{name}Caption", caption, tile_w - 54, 16, font="display", align="left", colour="soft",
                         pos=[0, 50, 1, -3], anchor=[0, 1]), "z": 4},
                ]}
    forever = next(k for k in reward["children"] if k.get("name") == "ForeverChip")
    forever.update({"pos": [1, -14, 0, v44.TITLE_Y - 2], "anchor": [1, 0]})
    title = next(k for k in keep if k.get("name") == "RewardTitle")
    title.update({"pos": [0, 16, 0, v44.TITLE_Y + 2], "anchor": [0, 0], "align": "left", "size": [0, 150, 0,
                                                                                                    title["size"][3]]})
    title.setdefault("props", {})["TextXAlignment"] = "Left"
    reward["children"] = keep + [
        forever,
        tile("YenTile", "IconYenBig", "RewardIncome", ["+150%", "MAX"], "YEN", 0),
        tile("TrainTile", "IconPowerBig", "RewardTrain", ["+150%", "MAX"], "TRAIN", 1),
        tile("LuckTile", "IconLuckBig", "RewardLuck", ["+30%", "MAX"], "LUCK", 2),
        tile("ThrowsTile", "IconLuckyThrowBig", "RewardThrows", ["+12", "MAX"], "THROWS", 3),
    ]
    assert 44 + 2 * tile_h + gap <= h - 10, h
    return spec


_REPLACE = {"hud": hud, "training": training, "rebirth": rebirth}
SCREENS = [_REPLACE.get(getattr(fn, "__name__", ""), fn) for fn in v55.SCREENS]
TEMPLATES = list(v55.TEMPLATES)
