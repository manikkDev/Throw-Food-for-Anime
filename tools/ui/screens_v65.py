"""UI v6.5 (owner, 2026-11-29/30), on top of screens_v64:

  LuckDetails  NEW page: LUCKY THROW, opened by the luck boost card's DETAILS on the throw spot (it opened the
               Store). The owner showed another game's "Super Lucky Throw" odds sheet ("normal throw" next to
               "lucky throw" for every mutation and size) and asked for the same idea in our look, with the rarity
               words flashy and shiny. Two parts in one window:

                 LuckHero   the product on a green face: the clover on turning light (LuckRays, LuckGlow, LuckIcon),
                            LuckMult "x12 LUCK", FloorChip "NEVER BELOW EPIC", the player's luck before and after
                            (LuckFrom > LuckTo), OwnedChip "YOU OWN 3", and LuckBuy: "BUY 1" over the live Robux
                            price (LuckPrice, Ui/Prices).
                 the table  LuckZone (the zone the next throw is aimed at) over two column pills NORMAL / LUCKY
                            THROW, then LuckRows: LuckRowTemplate rows written by the client (Pages/LuckDetails)
                            for every rarity the zone holds, every mutation and every size, under gold section rows.
                              a row:   Gem (tinted)  Name (the word in its tier's moving colours + a light
                                       sweeping across it)  Normal  Arrow  LuckyCell > Lucky  BoostChip ("x3.8",
                                       "SKIP" for a rarity a Lucky Throw never gives, "SAME" for sizes)
                              a section row: Name only, in gold, across the whole row
                            LuckNote under it.
               Every number is the server's own rule (Core/Roll at the player's luck, x LuckyThrowLuck, floor
               LuckyFloor), so the sheet and the roll cannot disagree.

  v2 (owner 2026-11-30, "polish the ui even better, place texts properly without going out of their box, think
  like a professional ui/ux designer"): the first build filled a 720p screen edge to edge (960 x 470 body) and
  covered the HUD, its secondary text was 14-15 px (8 px on a phone: cut off), the NORMAL numbers sat right-
  aligned off their column's pill, and "YOU HAVE NO LUCKY THROWS" was a sentence where a chip will do. Now: a
  860 x 410 body, nothing under 16 px, every number column CENTRED under its own pill (same x, same width), the
  owned count a chip, the buy button two lines (BUY 1 / price).
"""

from __future__ import annotations

import mp4
import screens_v42 as v42
import screens_v64 as v64
from mangapop import col, frame, ico, sample
from mp3 import vscroll
from mp4 import T, vbtn2, window
from screens import RARITY, page

BODY_W, BODY_H = 860, 410
HERO_W = 240
GAP = 14
TABLE_W = BODY_W - HERO_W - GAP          # 606
ROW_PAD = 6                              # the scroller's left pad: the rows start 6 in
ROW_W, ROW_H = TABLE_W - 20, 44          # 586: the scroller keeps 6 left + 14 for its bar
HEAD_H = 38
NOTE_H = 20
LIST_H = BODY_H - HEAD_H - 8 - NOTE_H - 8

# the row's columns, from its RIGHT edge (the client never moves them)
BOOST_W = 66
BOOST_RIGHT = 8
LUCKY_W = 124
LUCKY_RIGHT = BOOST_RIGHT + BOOST_W + 8   # 82: the lucky cell ends here, left of the boost chip
ARROW_X = LUCKY_RIGHT + LUCKY_W + 18      # 224: the arrow's centre
NORMAL_W = 96
NORMAL_RIGHT = ARROW_X + 18               # 242
NAME_X = 36
NAME_W = ROW_W - NORMAL_RIGHT - NORMAL_W - NAME_X - 16   # 196


def luck_row_template(name="LuckRowTemplate", label="Legendary", normal="0.25%", lucky="3%", boost="x12",
                      hexcol=None, header=False):
    hexcol = hexcol or RARITY["Legendary"]
    hide = {"visible": False, "mockHide": True} if header else {}
    gem = {"type": "panel", "name": "Gem", "colour": [hexcol, hexcol], "paintable": True, "depth": 0,
           "keyline": "#FFFFFF", "corner": 7, "size": [0, 18, 0, 18], "pos": [0, 18, 0.5, 0],
           "anchor": [0.5, 0.5], "rotation": 45, "children": [], **hide}
    lucky_cell = {"type": "frame", "name": "LuckyCell", "colour": ["#FFD95A", "#F59E0B"], "alpha": 0.78,
                  "outline": False, "corner": 10, "size": [0, LUCKY_W, 1, -12], "pos": [1, -LUCKY_RIGHT, 0.5, 0],
                  "anchor": [1, 0.5], "children": [
                      T("Lucky", None, LUCKY_W - 12, 21, font="display", samples=[lucky, "100%", "0.0001%"],
                        pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5])], **hide}
    boost_chip = mp4.chip("BoostChip", "BoostText", [boost, "x999", "SKIP", "SAME"], "confirm", px=16, h=28,
                          w=BOOST_W, pos=[1, -BOOST_RIGHT, 0.5, 0], anchor=[1, 0.5], **hide)
    kids = [
        gem,
        T("Name", None, NAME_W if not header else ROW_W - 32, 21 if not header else 18, font="display",
          align="left", colour="gold" if header else "onDark",
          samples=[label, "LEGENDARY", "LIGHTNING x8", "NO MUTATION"],
          pos=[0, 16 if header else NAME_X, 0.5, 0], anchor=[0, 0.5]),
        T("Normal", None, NORMAL_W, 18, font="display", colour="soft",
          samples=[normal, "100%", "0.0001%"], pos=[1, -NORMAL_RIGHT, 0.5, 0], anchor=[1, 0.5], **hide),
        {**ico("IconArrow", 18, name="Arrow", pos=[1, -ARROW_X, 0.5, 0], anchor=[0.5, 0.5]), **hide},
        lucky_cell,
        boost_chip,
    ]
    tint = ["#161A4E", "#161A4E"] if header else ["#2A3088", "#232870"]
    return {"type": "panel", "name": name, "colour": tint, "paintable": True, "depth": 0,
            "keyline": "#3A4196", "corner": 12, "size": [0, ROW_W, 0, ROW_H], "children": kids}


def _hero():
    cx = HERO_W // 2
    icon_y = 72
    face_kids = [
        v42.fx("FxSunburst", 200, "LuckRays", tint="#FFFFFF", alpha=0.16, pos=[0.5, 0, 0, icon_y],
               anchor=[0.5, 0.5], z=3),
        v42.fx("FxGlow", 170, "LuckGlow", tint="#F4FF9E", alpha=0.35, pos=[0.5, 0, 0, icon_y], anchor=[0.5, 0.5],
               z=3),
        {**ico("IconLuckBig", 96, name="LuckIcon", pos=[0.5, 0, 0, icon_y], anchor=[0.5, 0.5]), "z": 5},
        {**mp4.sparkle("Sparkle1", 20, [0, cx - 66, 0, 36], rot=12), "z": 6},
        {**mp4.sparkle("Sparkle2", 15, [0, cx + 64, 0, 104], rot=-8), "z": 6},
        {**mp4.sparkle("Sparkle3", 13, [0, cx + 56, 0, 34]), "z": 6},
        {**T("LuckMult", None, HERO_W - 24, 40, font="display", colour="gold", samples=["x12 LUCK", "x100 LUCK"],
             pos=[0.5, 0, 0, 128], anchor=[0.5, 0]), "z": 5},
        {**mp4.chip("FloorChip", "FloorText", ["NEVER BELOW EPIC", "NEVER BELOW MYTHIC"], "violet", px=16, h=30,
                    w=HERO_W - 36, pos=[0.5, 0, 0, 186], anchor=[0.5, 0]), "z": 5},
        {**T("LuckYoursTitle", "YOUR LUCK", HERO_W - 40, 16, colour="soft", font="display",
             pos=[0.5, 0, 0, 224], anchor=[0.5, 0]), "z": 5},
        {**frame("LuckYours", HERO_W - 24, 32, [
            T("LuckFrom", None, 86, 22, font="display", align="right", samples=["x1.40", "x999.9"],
              pos=[0.5, -18, 0.5, 0], anchor=[1, 0.5], centre=False),
            {**ico("IconArrow", 20, name="LuckYoursArrow", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5])},
            T("LuckTo", None, 86, 24, font="display", align="left", colour="gold", samples=["x16.8", "x1,000"],
              pos=[0.5, 18, 0.5, 0], anchor=[0, 0.5], centre=False),
        ], pos=[0.5, 0, 0, 250], anchor=[0.5, 0]), "z": 5},
        {**mp4.chip("OwnedChip", "OwnedText", ["YOU OWN 999", "NONE OWNED YET", "ON: NEXT THROW"], "slate",
                    px=16, h=28, w=HERO_W - 60, pos=[0.5, 0, 0, 290], anchor=[0.5, 0]), "z": 5},
        {**vbtn2("LuckBuy", "confirm", "L", "BUY 1", "IconRobuxBig", ["9,999", "...", "9"], price_name="LuckPrice",
                 top_name="LuckBuyTop", w=HERO_W - 56, pos=[0.5, 0, 1, -10], anchor=[0.5, 1]), "z": 6},
        mp4.sheen("LuckShine", angle=-24, opacity=0.4, bands=((0.46, 0.04), (0.5, 0.08)), corner=20, z=4),
    ]
    return {"type": "panel", "name": "LuckHero", "colour": ["#2FD07F", "#0B6B46"], "keyline": mp4.INK, "depth": 0,
            "corner": 20, "size": [0, HERO_W, 0, BODY_H], "pos": [0, 0, 0, 0], "anchor": [0, 0],
            "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.10, "tile": 64},
            "children": face_kids}


def luck_details():
    data = [
        ("HEROES IN THIS ZONE", "", "", "", None, True),
        ("Common", "56.3%", "0%", "SKIP", RARITY["Common"], False),
        ("Rare", "11.1%", "0%", "SKIP", RARITY["Rare"], False),
        ("Epic", "2%", "96.9%", "x48", RARITY["Epic"], False),
        ("Legendary", "0.25%", "3%", "x12", RARITY["Legendary"], False),
        ("Mythic", "0.01%", "0.12%", "x12", RARITY["Mythic"], False),
        ("MUTATIONS", "", "", "", None, True),
        ("Galaxy x20", "0.1%", "0.38%", "x3.75", "#7C5CFF", False),
    ]
    rows = [sample(luck_row_template(label=a, normal=b, lucky=c, boost=d, hexcol=e, header=f), i + 1)
            for i, (a, b, c, d, e, f) in enumerate(data)]
    lx = HERO_W + GAP
    # each pill stands centred over its own column (the numbers are centred in the same box)
    normal_x = ROW_PAD + ROW_W - NORMAL_RIGHT - NORMAL_W // 2
    lucky_x = ROW_PAD + ROW_W - LUCKY_RIGHT - LUCKY_W // 2
    head = frame("LuckHead", TABLE_W, HEAD_H, [
        T("LuckZone", None, normal_x - NORMAL_W // 2 - ROW_PAD - 16, 20, font="display", align="left",
          samples=["Planet of the Gods", "Hidden Leaf Village"], pos=[0, ROW_PAD + 4, 0.5, 0], anchor=[0, 0.5]),
        mp4.chip("NormalHead", "NormalHeadText", ["NORMAL"], "slate", px=16, h=30, w=NORMAL_W,
                 pos=[0, normal_x, 0.5, 0], anchor=[0.5, 0.5]),
        {**mp4.chip("LuckyHead", "LuckyHeadText", ["LUCKY"], "gold", px=16, h=30, w=LUCKY_W,
                    pos=[0, lucky_x, 0.5, 0], anchor=[0.5, 0.5]), "z": 3},
    ], pos=[0, lx, 0, 0], anchor=[0, 0])
    lines = vscroll("LuckRows", TABLE_W, LIST_H, rows, col(8, "start"), pad=ROW_PAD,
                    pos=[0, lx, 0, HEAD_H + 8], anchor=[0, 0])
    note = T("LuckNote", None, TABLE_W, 16, colour="soft", align="center",
             samples=["Chances are rounded, so they may not add up to exactly 100%."],
             pos=[0, lx, 1, 0], anchor=[0, 1])
    return page("LuckDetails", window("LUCKY THROW", BODY_W, BODY_H, [_hero(), head, lines, note], colour="green",
                                      icon="IconLuckBig"), displayOrder=12)


SCREENS = list(v64.SCREENS) + [luck_details]
TEMPLATES = list(getattr(v64, "TEMPLATES", [])) + [(luck_row_template, "LuckDetails")]
