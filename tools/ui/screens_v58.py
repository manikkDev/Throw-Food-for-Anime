"""UI v5.8 (owner's third review, 2026-11-28), on top of screens_v56. What the owner named:

  HUD          ThrowButton  a little smaller (M, not L). StoreButton the same.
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
    # THE NOTICE CARD in the TOP-LEFT CORNER (owner, 2026-11-28, second pass: "put it to the top corner", with a
    # bar "which reduces and makes it disappear when it's fully gone"): beside the left column, under Roblox's
    # own buttons (the client drops it below GuiService.TopbarInset), clear of the toast lane at the top centre.
    # Stacked: icon + title + body, a full-width button, the draining bar along the bottom inside the card.
    nc = v4.find(root, "NoticeCard")
    nw, nh = 260, 162
    nc.update({"size": [0, nw, 0, nh], "pos": [0, 108, 0, 62], "anchor": [0, 0]})
    v4.find(nc, "NoticeIcon").update({"size": [0, 48, 0, 48], "pos": [0, 12, 0, 12], "anchor": [0, 0]})
    v4.find(nc, "NoticeTitle").update({"size": [0, 160, 0, 24], "pos": [0, 70, 0, 12]})
    v4.find(nc, "NoticeBody").update({"size": [0, 176, 0, 40], "pos": [0, 70, 0, 42], "textScale": 0.4,
                                      "maxText": 16})
    nb = mp4.vbtn("NoticeButton", "confirm", "S", icon="IconShop", samples=["SHOP", "BUY"],
                  text_name="NoticeButtonText", w=nw - 28, pos=[0.5, 0, 1, -24], anchor=[0.5, 1])
    nc["children"] = [nb if k.get("name") in ("NoticeButton", "NoticeButtonCell") else k for k in nc["children"]]
    fill = {"type": "frame", "name": "Fill", "colour": ["#FFE38A", "#FFC21A"], "corner": 1, "outline": False,
            "size": [1, 0, 1, 0], "pos": [0, 0, 0, 0], "children": [], "overhang": True}
    nc["children"].append({"type": "frame", "name": "NoticeTimer", "colour": ["#070920", "#070920"], "alpha": 0.35,
                           "corner": 1, "outline": False, "size": [1, -28, 0, 6], "pos": [0, 14, 1, -9],
                           "anchor": [0, 1], "z": 7, "overhang": True, "children": [fill]})
    # THE TOASTS at the very top centre, over everything (owner: "it should always come on top of the screen");
    # the client moves the hint and the announcement down under them while they show
    toasts = v4.find(root, "Toasts")
    toasts.update({"pos": [0.5, 0, 0, 12], "anchor": [0.5, 0]})
    return spec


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


# =================================================================== ThrowMeter: the tube, wider

TUBE_W = 84        # the tube (was 64; the owner: "the old test tube was better ... make it a bit wider")
TUBE_CORNER = 18   # less round than the old pill (30)
GAP = 14           # nothing touches the tube: every neighbour keeps this much clear


def throw_meter():
    """(owner, 2026-11-28: "the old test tube was better, this has a very thick border; bring back the old one,
    a bit wider with less rounded corners; the perfect spot should be better; other stuff should not stick to it")
    The old gradient tube with its ruler lines, 84 wide, corner 18, NO case round it. The PERFECT zone is a gold
    glow across the tube's top with a star, its word in a gold chip GAP to the left; the marker sits inside the
    tube (4 px in from each side) with the luck it is worth GAP to the right; the food icon moved off the tube's
    right foot to the left, above ODDS. Nothing touches the tube."""
    spec = next(fn for fn in v56.SCREENS if getattr(fn, "__name__", "") == "throw_meter")()
    root = {"children": spec["children"]}
    bar = v4.find(root, "MeterBar")
    centre = bar["pos"][1] + bar["size"][1] // 2
    bar["size"] = [0, TUBE_W, 0, bar["size"][3]]
    bar["pos"] = [0, centre - TUBE_W // 2, bar["pos"][2], bar["pos"][3]]
    bar["corner"] = TUBE_CORNER
    left, top, height = bar["pos"][1], bar["pos"][3], bar["size"][3]
    perfect = v4.find(bar, "PerfectBand")
    perfect.update({"colour": ["#FFF3B0", "#FFC21A"], "alpha": 0.0, "corner": TUBE_CORNER, "z": 4, "children": [
        {**ico("IconStar", 24, name="PerfectStar", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 5},
        {"type": "frame", "name": "PerfectChip", "colour": ["#FFE066", "#FF9F1A"], "keyline": mp4.INK,
         "corner": 1, "size": [0, 104, 0, 30], "pos": [0, -GAP, 0.5, 0], "anchor": [1, 0.5], "z": 6,
         "overhang": True, "noBevel": True, "children": [
             {**T("PerfectLabel", "PERFECT", 92, 18, font="display", pos=[0.5, 0, 0.5, 0],
                  anchor=[0.5, 0.5]), "z": 7, "overhang": True}]}]})
    marker = v4.find(bar, "MeterMarker")
    bonus = v4.find(marker, "BonusLabel")
    marker.clear()
    marker.update({"type": "frame", "name": "MeterMarker", "colour": ["#FFFFFF", "#DDE3F5"], "keyline": mp4.INK,
                   "corner": 7, "size": [1, -8, 0, 14], "pos": [0.5, 0, 0.38, 0], "anchor": [0.5, 0.5], "z": 8,
                   "overhang": True, "noBevel": True, "children": [
                       {**bonus, "pos": [1, GAP + 4, 0.5, 0], "anchor": [0, 0.5], "z": 9, "overhang": True}]})
    # the close X straight above the zone arrow ">" (owner, 2026-11-28): same centre line, a clear gap over it
    further = v4.find(root, "AimFurther")
    exit_ = v4.find(root, "ExitButton")
    arrow_cx = further["pos"][1] + further["size"][1] // 2
    arrow_top = further["pos"][3] - further["size"][3] // 2
    exit_.update({"pos": [0, arrow_cx, 0, arrow_top - 10], "anchor": [0.5, 1]})
    # ODDS beside the tube's foot: its bottom on the tube's bottom, GAP to its left (owner, 2026-11-28)
    odds = v4.find(root, "OddsButton")
    # (+3: the tube's ink outline reaches 3 px past its edge; the two outlines' bottoms meet)
    odds.update({"pos": [0, left - GAP, 0, top + height + 3], "anchor": [1, 1]})
    # the food that will be thrown: above ODDS, its right edge on ODDS's, GAP over it
    food = v4.find(root, "FoodIcon")
    food.update({"size": [0, 48, 0, 48], "pos": [0, left - GAP - 48, 0, top + height - odds["size"][3] - GAP - 48]})
    # THE LUCK BOOST, on sale where the player throws (owner, 2026-11-28, after the reference's "100x LUCK" card; NOT
    # the game pass): one Lucky Throw (the next throw x12 luck, Epic or better) for a few Robux. A flashy card in
    # the strip right of the luck label (which sweeps x 880..1080), under the close X: a big clover on a turning
    # gold sunburst with a glow and twinkles, the multiplier in big gold, a shining green Robux button, DETAILS.
    card_w, card_h = 190, 344
    buy = mp4.vbtn("LuckBoostBuy", "confirm", "S", icon="IconRobuxBig", samples=["999", "9"],
                   text_name="LuckBoostPrice", w=card_w - 28, pos=[0.5, 0, 0, 218], anchor=[0.5, 0], z=6)
    details = mp4.vbtn("LuckBoostDetails", "info", "S", text="DETAILS", w=card_w - 28, px=18,
                       pos=[0.5, 0, 1, -12], anchor=[0.5, 1], z=6)
    card = {"type": "panel", "name": "LuckBoostCard", "colour": ["#A64DFF", "#4B1FB8"], "keyline": "#FFD24A",
            "depth": 0, "corner": 22, "size": [0, card_w, 0, card_h], "pos": [0, 1268, 0, 146], "anchor": [1, 0],
            "z": 6, "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.1, "tile": 64},
            "children": [
                # every turning sprite stays INSIDE the card: Roblox does not draw a rotated image that crosses
                # a clipping edge (the first rays, 250 wide on a 190 card, never showed)
                v42.fx("FxSunburst", 178, "Rays", tint="#FFE680", alpha=0.05, pos=[0.5, 0, 0, 98],
                       anchor=[0.5, 0.5], z=2, turn=28),
                v42.fx("FxStarburst", 140, "Rays2", tint="#FFFFFF", alpha=0.2, pos=[0.5, 0, 0, 98],
                       anchor=[0.5, 0.5], z=2, turn=-40),
                v42.fx("FxGlow", 128, "Glow", tint="#9CFFB8", alpha=0.0, pos=[0.5, 0, 0, 98],
                       anchor=[0.5, 0.5], z=3),
                {**T("LuckBoostHead", "LUCKY THROW", card_w - 24, 18, font="display", colour="onDark",
                     pos=[0.5, 0, 0, 12], anchor=[0.5, 0]), "z": 5},
                {**ico("IconLuckBig", 84, name="LuckBoostIcon", pos=[0.5, 0, 0, 98], anchor=[0.5, 0.5]), "z": 4},
                v42.twinkle("Twinkle1", 18, [0, 28, 0, 62], z=5),
                v42.twinkle("Twinkle2", 14, [1, -24, 0, 128], z=5),
                v42.twinkle("Twinkle3", 12, [1, -36, 0, 56], z=5),
                {**T("LuckBoostTitle", None, card_w - 20, 34, font="display", colour="buy",
                     samples=["x12 LUCK", "x100 LUCK"], pos=[0.5, 0, 0, 146], anchor=[0.5, 0]), "z": 5},
                {**T("LuckBoostSub", "NEXT THROW: EPIC+", card_w - 24, 14, font="display", colour="onDark",
                     pos=[0.5, 0, 0, 194], anchor=[0.5, 0]), "z": 5},
                buy, details]}
    spec["children"].append(card)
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
_TEMPLATE_REPLACE = {"food_card_template": food_card_template}
TEMPLATES = [(_TEMPLATE_REPLACE.get(getattr(f, "__name__", ""), f), o) for f, o in v56.TEMPLATES]
_ = (WHITE, v43, page)
