"""UI v5.8 (owner's third review, 2026-11-28), on top of screens_v56. What the owner named:

  HUD          ThrowButton  a little smaller (M, not L). StoreButton the same.
               Announcement a draining TimerBar along its bottom edge (the reference's "NEW EQUIPMENT!" card):
                            HudController runs its Fill from full to empty over the banner's time.
  ToastTemplate             the same TimerBar under every toast.
  HudFx        AutoStop     "STOP AUTO" bottom right, shown while Auto Throw runs, also over the throw's
                            cinematic and the reveal: the AUTO toggle on the meter is only up for a moment
                            between auto throws, so it could not be switched off.
  TrainingBar  TapGlow      a soft glow behind the TAP button, shown (pulsing) while the button is green.
  Rebirth      YOU KEEP is four icon tiles (heroes, gear, foods, plot slots) with a green tick each; YOU LOSE
               two wide tiles (yen, power) that show what the player has now going to 0, with a red cross.
  FoodShop     a CATEGORY RAIL on the left (ALL, SNACKS, MEALS, SIGNATURES, OWNED, each with how many are
               owned) and the AUTO PICK switch under it; the cards scroll on the right.
  SlotSign     sized to the sign's own face (the old 600 x 300 canvas was stretched over a tall face):
               PLOT SLOTS ribbon, SLOT n -> n+1, a bar of slots open out of the most, the price, and a pill
               that says BUY THIS SLOT (green) / NEED x MORE (red) / REACH <zone>.
"""

from __future__ import annotations

import mangapop as mp
import mp4
import screens_v4 as v4
import screens_v42 as v42
import screens_v43 as v43
import screens_v44 as v44
import screens_v56 as v56
from mp4 import T, measure
from screens import page
from screens_v4 import WHITE, frame, ico, row

CX, CY = v56.CX, v56.CY


# =================================================================== a draining timer bar

BAR_H = 4          # every timer bar: 4 px, gold on a dark track
BAR_BOTTOM = 9     # its bottom edge this far above its container's bottom
GOLD_FILL = ["#FFE38A", "#FFC21A"]


def timer_bar(x0, x1, **kw):
    """(owner, 2026-11-28: the bars "don't feel perfectly placed and aligned") ONE rule for every timer bar: it
    starts where the container's text column starts (`x0` px from its left edge) and ends where its content ends
    (`x1` px from its right edge), BAR_BOTTOM above the bottom, BAR_H thick, a gold fill on a dark track."""
    fill = {"type": "frame", "name": "Fill", "colour": list(GOLD_FILL), "corner": 1, "outline": False,
            "size": [1, 0, 1, 0], "pos": [0, 0, 0, 0], "children": [], "overhang": True}
    return {"type": "frame", "name": "TimerBar", "colour": ["#070920", "#070920"], "alpha": 0.35, "corner": 1,
            "outline": False, "size": [1, -(x0 + x1), 0, BAR_H], "pos": [0, x0, 1, -BAR_BOTTOM],
            "anchor": [0, 1], "z": 7, "overhang": True, "children": [fill], **kw}


# =================================================================== HUD

def hud():
    spec = v56.hud()
    root = {"children": spec["children"]}
    over = -(v56.TILE + 12 + 16)
    for name, colour, icon, text, minw in (("ThrowButton", "coral", "IconThrow", "THROW", 176),
                                           ("StoreButton", "info", "IconBench", "PUT IN BACKPACK", None)):
        old = v4.find(root, name)
        new = mp4.vbtn(name, colour, "M", icon=icon, text=text, minw=minw, pos=[0.5, 0, 1, over],
                       anchor=[0.5, 1], z=3)
        for key in ("visible", "mockHide"):
            if key in old:
                new[key] = old[key]
        old.clear()
        old.update(new)
    # the hero sits INSIDE its tile (owner: the pictures "moving out of the box"): the 3D view is inset from the
    # rounded edge, between the income on top and the tile's bottom, never past the tile
    for i in range(1, v56.TILES + 1):
        thumb = v4.find(v4.find(root, f"HeroTile{i}"), "Thumb")
        thumb.update({"size": [1, -12, 1, -24], "pos": [0.5, 0, 1, -6], "anchor": [0.5, 1]})
        thumb.pop("overhang", None)
    # the NEW FOOD / NEW GEAR notice card: a draining bar under its text (owner, 2026-11-28, after the reference's
    # NEW EQUIPMENT! card). The card is 6 px taller and its button lifted 6 px, so the bar runs from the text's
    # left edge (76) to the button's right edge (14 from the side) with clear space above it
    notice = v4.find(root, "NoticeCard")
    notice["size"] = [notice["size"][0], notice["size"][1], notice["size"][2], notice["size"][3] + 6]
    nbutton = v4.find(notice, "NoticeButton")
    nbutton["pos"] = [nbutton["pos"][0], nbutton["pos"][1], nbutton["pos"][2], nbutton["pos"][3] - 6]
    notice["children"].append(timer_bar(76, 14))
    # the announcement: 12 px taller, the two lines lifted to the top so the bar runs under them from the text's
    # left edge (94) to the meta row's right edge (24 from the side); the portrait and the meta stay centred
    banner = v4.find(root, "Announcement")
    banner["size"] = [banner["size"][0], banner["size"][1], banner["size"][2], banner["size"][3] + 12]
    column = v4.find(banner, "TextColumn")
    column.update({"pos": [0, column["pos"][1], 0, 6], "anchor": [0, 0]})
    banner["children"].append(timer_bar(94, 24))
    return spec


def toast_template(name="ToastTemplate", text=None, kind="info"):
    """(owner, 2026-11-28: the pill "comes from left to centre and the bar from right to centre", the bar hard to
    see) The bar lives INSIDE the pill now, along its bottom edge, so it slides and fades with it: the pill is a
    plain Face (no layout) holding the icon-and-text Row and the TimerBar, a gold fill on a dark track."""
    node = v44.toast_template(name, text, kind)
    face = node["children"][0]
    assert face["name"] == "Face"
    row_kids = face["children"]
    w = face["size"][1]
    row = {"type": "frame", "name": "Row", "transparent": True, "size": [0, w, 0, v44.TOAST_H],
           "pos": [0, 0, 0, 0], "autoW": 0, "layout": face.get("layout"), "children": row_kids}
    face.pop("layout", None)
    # the bar starts under the TEXT (padding 6 is outside the children's frame: icon well 28 + gap 10) and ends
    # where the text does (gap 10 + tail 4); the row is 38 tall at the top, so the text sits clear of the bar
    h = 38 + 3 + BAR_H + BAR_BOTTOM
    row["size"] = [0, w, 0, 38]
    bar = timer_bar(28 + 10, 10 + 4)
    face.update({"size": [0, w, 0, h], "corner": h // 2, "children": [row, bar]})
    node["size"] = [0, w, 0, h + 4]
    return node


# =================================================================== HudFx: STOP AUTO

def hud_fx():
    spec = next(fn for fn in v56.SCREENS if getattr(fn, "__name__", "") == "hud_fx")()
    stop = {**mp4.vbtn("AutoStop", "coral", "M", icon="IconAuto", text="STOP AUTO", pos=[1, -24, 1, -24],
                       anchor=[1, 1], z=9), "visible": False, "mockHide": True}
    spec["children"].append(stop)
    return spec


# =================================================================== TrainingBar: the glow

def training():
    spec = v56.training()
    ring = v4.find({"children": spec["children"]}, "TimingRing")
    glow = v42.fx("FxGlow", 100, "TapGlow", tint="#7CFF9E", alpha=0.0, pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5],
                  z=0)
    glow.update({"size": [1.25, 0, 1.25, 0], "visible": False, "mockHide": True})
    ring["children"].insert(0, glow)
    return spec


# =================================================================== Rebirth: keep / lose tiles

def rebirth():
    spec = v56.rebirth()
    root = {"children": spec["children"]}
    w, h = v44.KEEP_W, v44.R2_H
    y0 = 54
    th = h - y0 - 10

    def badge(good):
        return {"type": "frame", "name": "Badge", "colour": ["#7BF0A8", "#1FB866"] if good else ["#FF8A8A", "#D93A48"],
                "keyline": mp4.INK, "corner": 1, "size": [0, 22, 0, 22], "pos": [1, 6, 0, -6], "anchor": [1, 0],
                "z": 6, "overhang": True, "noBevel": True,
                "children": [{**ico("IconTick" if good else "IconClose", 13, pos=[0.5, 0, 0.5, 0],
                                    anchor=[0.5, 0.5]), "z": 7}]}

    def keep_tile(i, icon, caption, n):
        tw = (w - 2 * 12 - (n - 1) * 8) // n
        assert measure(caption, 15) + 8 <= tw, (caption, tw)
        return {"type": "frame", "name": f"Item{i}", "colour": ["#2F8F5B", "#1C5E3B"], "keyline": "#9BF5C0",
                "corner": 14, "size": [0, tw, 0, th], "pos": [0, 12 + (i - 1) * (tw + 8), 0, 0], "z": 3,
                "children": [
                    {**ico(icon, 38, name="ItemIcon", pos=[0.5, 0, 0, 6], anchor=[0.5, 0]), "z": 4},
                    {**T("Text", caption, tw - 6, 15, font="display", pos=[0.5, 0, 1, -4], anchor=[0.5, 1]),
                     "z": 4},
                    badge(True)]}

    def lose_tile(i, icon, caption, value_name, n):
        tw = (w - 2 * 12 - (n - 1) * 10) // n
        return {"type": "frame", "name": f"Item{i}", "colour": ["#8E2A36", "#5C1622"], "keyline": "#FFB1B1",
                "corner": 14, "size": [0, tw, 0, th], "pos": [0, 12 + (i - 1) * (tw + 10), 0, 0], "z": 3,
                "children": [
                    {**ico(icon, 40, name="ItemIcon", pos=[0, 10, 0.5, 0], anchor=[0, 0.5]), "z": 4},
                    {**T("Text", caption, tw - 64, 15, font="display", colour="soft", align="left",
                         pos=[0, 58, 0, 8]), "z": 4},
                    {**T(value_name, None, tw - 64, 22, font="display", align="left",
                         samples=["999.99Qi -> 0", "4.45M -> 0"], pos=[0, 58, 1, -8], anchor=[0, 1]), "z": 4},
                    badge(False)]}

    for name, items in (("Keeps", None), ("Resets", None)):
        card = v4.find(root, name)
        lst = next(k for k in card["children"] if k.get("name") == "List")
        card["children"].remove(lst)
    keeps = v4.find(root, "Keeps")
    keeps["children"].append(frame("List", w, th, [
        keep_tile(1, "IconSquadBig", "HEROES", 4), keep_tile(2, "IconTrainBig", "GEAR", 4),
        keep_tile(3, "IconShopBig", "FOODS", 4), keep_tile(4, "IconPlaceBig", "SLOTS", 4),
    ], pos=[0, 0, 0, y0]))
    resets = v4.find(root, "Resets")
    resets["children"].append(frame("List", w, th, [
        lose_tile(1, "IconYenBig", "YEN", "LoseYen", 2), lose_tile(2, "IconPowerBig", "POWER", "LosePower", 2),
    ], pos=[0, 0, 0, y0]))
    return spec


# =================================================================== FoodShop: categories

RAIL_W = 196
TAB_H = 56
SHOP_W = 1040
CARD_H = v4.FOOD_CARD_H
HINT_H = 30
CATEGORIES = [("All", "ALL", "IconShop"), ("Snack", "SNACKS", "IconShop"), ("Meal", "MEALS", "IconShop"),
              ("Signature", "SIGNATURES", "IconShop"), ("Owned", "OWNED", "IconTick")]


def cat_tab(key, label, icon, on):
    # (owner: the words "feel like they're coming out of the text box") a taller tab, the two lines centred as
    # one block with room above and below, the count a size smaller
    colour = ["#4C8DFF", "#2459D8"] if on else ["#343B8F", "#20255E"]
    node = {"type": "button", "name": f"Cat{key}", "colour": colour, "size": [0, RAIL_W, 0, TAB_H], "corner": 16,
            "depth": 3, "sizeClass": "M", "centre": False, "children": [
                {**ico(icon, 34, name="CatIcon", pos=[0, 12, 0.5, -1], anchor=[0, 0.5]), "z": 3},
                {**frame("CatText", RAIL_W - 80, 38, [
                    T("CatName", label, RAIL_W - 80, 17, font="display", align="left"),
                    T("CatCount", None, RAIL_W - 80, 13, font="display", align="left", colour="soft",
                      samples=["17 / 17 OWNED", "0 / 51 OWNED"])], layout=v4.col(1, "start"),
                         pos=[0, 56, 0.5, -1], anchor=[0, 0.5]), "z": 3},
            ]}
    mp4.mp3.gloss(node, colour[1])
    node["attrs"] = {**node.get("attrs", {}), "PressLip": 3}
    return node


def food_card_template(name="FoodCardTemplate", food=None, state="afford", nxt=False, dim=False):
    """(owner, 2026-11-28: "what is W1, W2", "better layouts for the meal and luck text") The world chip says
    WORLD 3; the dish's kind is a SOLID chip in its kind's colour (the client paints it: Snack green, Meal blue,
    Signature gold); the luck is one bold green line with the clover, and a small grey HALF tag when the dish
    is thrown in a later world than its own (it then counts half)."""
    food = food or v4.FOODS[2]
    node = v4.food_card_template(name=name, food=food, state=state, nxt=nxt, dim=dim)
    tier = v4.find(node, "TierTag")
    fresh = v4.rchip("TierTag", "TierText", ["WORLD 17", "WORLD 1"], "panel", pos=tier.get("pos"))
    tier.clear()
    tier.update(fresh)
    stat = v4.find(node, "StatRow")
    kind = {"type": "panel", "name": "PowerStat", "colour": ["#5BA8FF", "#2F6FE0"], "paintable": True,
            "keyline": mp4.INK, "depth": 0, "corner": 14, "size": [0, 150, 0, 30], "noBevel": True, "children": [
                {**ico("IconPower", 18, name="PowerIcon", pos=[0, 8, 0.5, 0], anchor=[0, 0.5]), "visible": False,
                 "mockHide": True},
                {**T("PowerText", None, 136, 17, font="display", samples=["SIGNATURE", "SNACK"],
                     pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 3}]}
    luck = frame("LuckStat", 196, 30, [
        ico("IconLuck", 24, name="LuckIcon"),
        mp4.auto_label("LuckText", ["x99.99 LUCK", "x1.45 LUCK"], 21, colour="luckInk"),
        {**mp4.chip("HalfTag", "HalfText", None, "#8A8FA8", px=13, h=20, static="HALF"), "visible": False,
         "mockHide": True},
    ], layout=row(6, "center"))
    stat.update({"children": [kind, luck], "layout": v4.col(8, "center"), "size": [0, 196, 0, 68]})
    return node


CATEGORY_HINTS = ["Every world has 3 dishes: a Snack, a Meal and its Signature", "Signatures: each world's star dish"]


def food_shop():
    body_h = CARD_H + 60 + HINT_H
    gap = 8
    tabs = [cat_tab(k, lab, icon, k == "All") for k, lab, icon in CATEGORIES]
    tabs_h = len(tabs) * TAB_H + (len(tabs) - 1) * gap
    rail = frame("CategoryRail", RAIL_W, tabs_h, tabs, layout=v4.col(gap, "start"), pos=[0, 0, 0, 0])
    auto_h = body_h - tabs_h - 12
    auto_btn = mp4.vbtn("AutoPick", "confirm", "S", icon="IconAuto", samples=["AUTO: ON", "AUTO: OFF"],
                        text_name="AutoText", w=RAIL_W - 20, pos=[0.5, 0, 1, -8], anchor=[0.5, 1], z=3)
    auto = {"type": "panel", "name": "AutoCard", "colour": "panelHi", "keyline": mp4.PANEL_EDGE, "depth": 0,
            "corner": 16, "size": [0, RAIL_W, 0, auto_h], "pos": [0, 0, 1, 0], "anchor": [0, 1], "children": [
                {**T("AutoTitle", "AUTO PICK", RAIL_W - 20, 18, font="display", pos=[0.5, 0, 0, 8],
                     anchor=[0.5, 0]), "z": 3},
                {**T("AutoHint", "ON: your best food for the world you aim at", RAIL_W - 24, 14,
                     colour="soft", lines=2, pos=[0.5, 0, 0, 34], anchor=[0.5, 0]), "z": 3},
                auto_btn]}
    assert auto_h >= 8 + 23 + 8 + mp4.SIZE_H["S"] + 8, auto_h
    cards_w = SHOP_W - RAIL_W - 14
    hint = {**T("CategoryHint", None, cards_w - 20, 18, font="display", colour="soft", samples=CATEGORY_HINTS,
                pos=[1, -(cards_w // 2), 0, 4], anchor=[0.5, 0]), "z": 3}
    cards = [mp.sample(food_card_template(food=v4.FOODS[0], state="equipped"), 1),
             mp.sample(food_card_template(food=v4.FOODS[1], state="equip"), 2),
             mp.sample(food_card_template(food=v4.FOODS[2], state="afford", nxt=True), 3),
             mp.sample(food_card_template(food=v4.FOODS[3], state="locked", dim=True), 4)]
    scroller = {"type": "frame", "name": "FoodScroller", "transparent": True, "cls": "ScrollingFrame", "scroll": "X",
                "scrollXok": True, "size": [0, cards_w, 0, body_h - HINT_H], "padding": 14,
                "layout": row(14, "start"),
                "props": {"ScrollBarThickness": 8, "HorizontalScrollBarInset": "ScrollBar"},
                "attrs": {"WheelScrollsX": True}, "pos": [1, 0, 0, HINT_H], "anchor": [1, 0], "children": cards}
    # the old flavour filter row: kept (hidden) so nothing that looks for it breaks
    filt = {**frame("FlavourFilter", 10, 10, [v4.vbtn(f"Filter{n}", "panelHi", "S", text=n.upper())
                                              for n in ("All", "Savory", "Sweet", "Spicy", "Seafood")],
                    layout=row(4, "start"), pos=[0, 0, 0, 0]), "visible": False, "mockHide": True}
    side = frame("Side", RAIL_W, body_h, [rail, auto], pos=[0, 0, 0, 0])
    return page("FoodShop", mp4.window("FOOD SHOP", SHOP_W, body_h, [side, hint, scroller, filt], colour="orange",
                                       icon="IconShopBig"))


# =================================================================== SlotSign: fitted to the sign's face

def slot_sign():
    # the anchor's face is 7.36 x 9.64 studs (100 px a stud); the sign's cream board is 6.24 x 4 of it, from
    # 2.04 studs under the top: the card covers the board and a little more
    cw, ch = 736, 964
    w, hgt, top = 660, 440, 184
    # (owner, 2026-11-28: "simple, readable") three things only, big: the slot to buy, its price, what to do
    ribbon = {"type": "frame", "name": "SignHeader", "colour": ["#6EE68E", "#1FB46A"], "corner": 22,
              "keyline": mp4.INK, "size": [0, w - 40, 0, 104], "pos": [0.5, 0, 0, 16], "anchor": [0.5, 0],
              "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.14, "tile": 96}, "children": [
                  mp4.sheen(corner=22, opacity=0.25, z=1),
                  {**T("FromTo", None, w - 80, 64, font="display",
                       samples=["NEW SLOT 24", "ALL SLOTS OPEN"],
                       pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 2}]}
    price = frame("PriceRow", w - 40, 130, [ico("IconYenBig", 104), mp4.auto_label("Price", ["999.9Qi", "1.5K"], 96,
                                                                                 colour="yen")],
                  layout=row(18, "center"), pos=[0.5, 0, 0, 140], anchor=[0.5, 0])
    pill = {"type": "panel", "name": "BuyPill", "colour": ["#4BE08A", "#14935A"], "paintable": True,
            "keyline": mp4.INK, "depth": 0, "corner": 36, "size": [0, w - 60, 0, 112], "pos": [0.5, 0, 1, -22],
            "anchor": [0.5, 1], "children": [
                mp4.sheen(corner=36, opacity=0.25),
                {**T("BuyPrompt", None, w - 100, 56, font="display",
                     samples=["PRESS E TO BUY", "NEED 999.9Qi", "OPENS AT ZONE 17", "MAX SLOTS"],
                     pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 3}]}
    sign = {"type": "panel", "name": "Sign", "colour": ["#2C3280", "#161944"], "keyline": mp4.INK, "depth": 0,
            "stroke": 6, "corner": 34, "size": [0, w, 0, hgt], "pos": [0.5, 0, 0, top], "anchor": [0.5, 0],
            "pattern": {"name": "dots", "colour": "#FFFFFF", "opacity": 0.06, "tile": 28},
            "children": [ribbon, price, pill]}
    return {"name": "SlotSign", "theme": "theme.json", "resolution": [cw, ch], "kind": "world",
            "rootClass": "SurfaceGui", "children": [sign],
            "rootProps": {"SizingMode": "FixedSize", "CanvasSize": {"Vector2": [cw, ch]}, "Face": "Front",
                          "LightInfluence": 0, "AlwaysOnTop": False}}


# =================================================================== ThrowMeter: a proper gauge

METER_W, METER_H = 80, 372   # the bar itself (was a 64 px pill: "it looks like a test tube")
CASE_PAD = 12


def throw_meter():
    """(owner, 2026-11-28: the bar "looks like a test tube", the PERFECT top "looks bad", things go "outside from
    the sides", "the test tube is slim") A framed gauge: a dark case with the ink outline and bevel round a wider
    bar with gently rounded corners; ruler ticks on its left edge only; the PERFECT zone a glowing gold block at the
    top with a star, its word in a gold chip to the left; the marker exactly the bar's width (no overhang) with a
    pointer on its left and the luck it is worth on its right; no zone lines poking out."""
    spec = next(fn for fn in v56.SCREENS if getattr(fn, "__name__", "") == "throw_meter")()
    root = {"children": spec["children"]}
    old = v4.find(root, "MeterBar")
    x, y = old["pos"][1], old["pos"][3]
    cx = x + old["size"][1] // 2
    bonus = v4.find(old, "BonusLabel")
    ticks = [{"type": "frame", "name": f"Segment{i}", "colour": [mp4.INK, mp4.INK], "alpha": 0.45, "outline": False,
              "size": [0, 22 if i % 5 == 0 else 14, 0, 3], "pos": [0, 6, i / 10, 0], "anchor": [0, 0.5], "corner": 1,
              "z": 2, "children": []} for i in range(1, 10)]
    perfect = {"type": "frame", "name": "PerfectBand", "colour": ["#FFF6C2", "#FFC21A"], "outline": False,
               "size": [1, 0, 0.08, 0], "corner": 10, "z": 4, "overhang": True, "children": [
                   {**ico("IconStar", 26, name="PerfectStar", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 5},
                   {"type": "frame", "name": "PerfectChip", "colour": ["#FFE066", "#FF9F1A"], "keyline": mp4.INK,
                    "corner": 1, "size": [0, 104, 0, 30], "pos": [0, -12, 0.5, 0], "anchor": [1, 0.5], "z": 6,
                    "overhang": True, "noBevel": True, "children": [
                        {**T("PerfectLabel", "PERFECT", 92, 18, font="display", pos=[0.5, 0, 0.5, 0],
                             anchor=[0.5, 0.5]), "z": 7, "overhang": True}]}]}
    marker = {"type": "frame", "name": "MeterMarker", "colour": ["#FFFFFF", "#DDE3F5"], "keyline": mp4.INK,
              "corner": 6, "size": [1, 0, 0, 14], "pos": [0.5, 0, 0.38, 0], "anchor": [0.5, 0.5], "z": 8,
              "overhang": True, "noBevel": True, "children": [
                  {**ico("IconArrow", 26, name="MarkerArrow", pos=[0, -4, 0.5, 0], anchor=[1, 0.5]), "z": 9,
                   "overhang": True, "rotation": 90},
                  {**bonus, "pos": [1, 12, 0.5, 0], "anchor": [0, 0.5], "z": 9, "overhang": True}]}
    sheen = {"type": "frame", "name": "Sheen", "colour": ["#FFFFFF", "#FFFFFF"], "alpha": 0.5, "outline": False,
             "size": [0, 10, 1, -28], "pos": [1, -14, 0.5, 0], "anchor": [0, 0.5], "corner": 5, "z": 2,
             "children": []}
    bar = {"type": "frame", "name": "MeterBar", "colour": old["colour"], "stops": old.get("stops"),
           "size": [0, METER_W, 0, METER_H], "corner": 12, "keyline": mp4.INK, "noBevel": True,
           "pos": [0.5, 0, 0.5, 0], "anchor": [0.5, 0.5], "z": 2,
           "children": [*ticks, sheen, perfect, {"type": "frame", "name": "ZoneBands", "transparent": True,
                                                   "size": [1, 0, 1, 0], "z": 3, "overhang": True, "children": []}, marker]}
    case = {"type": "panel", "name": "MeterCase", "colour": ["#2C3280", "#141742"], "keyline": mp4.INK, "depth": 0,
            "corner": 20, "size": [0, METER_W + 2 * CASE_PAD, 0, METER_H + 2 * CASE_PAD],
            "pos": [0, cx, 0, y + old["size"][3] // 2], "anchor": [0.5, 0.5], "z": 1, "overhang": True,
            "children": [bar]}
    spec["children"] = [case if k is old else k for k in spec["children"]]
    return spec


# =================================================================== PlotBadge: who owns a plot

def plot_badge():
    """Over every owned plot (owner, 2026-11-28, after the reference): the owner's avatar in a gold ring, their
    name, and what the plot earns a second. A BillboardGui the client hangs high over the middle of the pedestals."""
    ring = {"type": "frame", "name": "AvatarRing", "colour": ["#FFE066", "#FF9F1A"], "keyline": mp4.INK, "corner": 1,
            "size": [0, 100, 0, 100], "pos": [0.5, 0, 0, 4], "anchor": [0.5, 0], "noBevel": True, "children": [
                {"type": "frame", "name": "AvatarWell", "colour": ["#262B6E", "#121433"], "corner": 1,
                 "outline": False, "size": [0, 86, 0, 86], "pos": [0.5, 0, 0.5, 0], "anchor": [0.5, 0.5],
                 "z": 2, "children": [
                     {**ico("IconSquadBig", 86, name="Avatar", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 3}]}]}
    name = T("PlayerName", None, 250, 24, font="display", samples=["XX_SUPERLONGNAME_XX", "RealSwertz"],
             pos=[0.5, 0, 0, 108], anchor=[0.5, 0])
    yen = mp4.auto_label("YenPerSecond", ["+999.99Qi/s", "+6.03M/s"], 22, colour="luck")
    income = frame("IncomeRow", 250, 30, [ico("IconYenBig", 24, name="YenIcon"), yen], layout=row(5, "center"),
                   pos=[0.5, 0, 0, 138], anchor=[0.5, 0])
    return {"name": "PlotBadge", "theme": "theme.json", "resolution": [260, 172], "kind": "world",
            "rootClass": "BillboardGui", "children": [ring, name, income],
            "rootProps": {"Size": {"UDim2": [[0, 260], [0, 172]]}, "MaxDistance": 260, "AlwaysOnTop": False,
                          "LightInfluence": 0, "ClipsDescendants": False}}


# =================================================================== the set

_REPLACE = {"hud": hud, "hud_fx": hud_fx, "training": training, "rebirth": rebirth, "food_shop": food_shop,
            "slot_sign": slot_sign, "throw_meter": throw_meter}
SCREENS = [_REPLACE.get(getattr(fn, "__name__", ""), fn) for fn in v56.SCREENS]
SCREENS.append(plot_badge)
_TEMPLATE_REPLACE = {"toast_template": toast_template, "food_card_template": food_card_template}
TEMPLATES = [(_TEMPLATE_REPLACE.get(getattr(f, "__name__", ""), f), o) for f, o in v56.TEMPLATES]
_ = (WHITE, v43, page)
