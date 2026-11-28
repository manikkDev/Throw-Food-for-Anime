"""UI v6.0 (monetization v2, design/plan/16-monetization-v2.md, owner 2026-11-28), on top of screens_v59:

  TrainingBar  TrainBoostCard: the timed 2x Training (product TrainBoost5m: 9 R$, 5 min, stacks with the pass, can
               be bought again to add time) offered while the player trains. A compact card in the open space at
               the upper LEFT, between the HUD's left buttons (x 20..100) and the trainee (x ~400+): never over
               the game (the TAP ring, x 690..910), the bottom bar, the boosts tray (it opens down the right), or
               a phone's thumbstick / jump zones (bottom left / bottom right). The client
               (Pages/TrainingBar) slides it in a moment after a session starts; its X puts it away for that
               session. While the boost runs its sub line counts down ("ON  4:31 LEFT") and the button adds 5 min.
"""

from __future__ import annotations

import mp4
import screens_v42 as v42
import screens_v58 as v58
import screens_v59 as v59
from mp4 import T
from mangapop import col, frame
from screens_v4 import ico

CARD_W, CARD_H = 172, 190
# owner, 2026-11-28 ("properly place it and reduce its size a little"): the card's top on the HUD's left column's
# top (y 96, SHOP's top edge), 16 px right of the column (x 20..96): x 112..284, y 96..286
CARD_LEFT, CARD_TOP = 112, 96


def close_x():
    """A small round X on the card's corner (an S button shrunk to 34 px, the phone's touch minimum; icon 16)."""
    btn = mp4.vbtn("TrainBoostClose", "slate", "S", icon="IconClose", w=34, pos=[1, 8, 0, -8], anchor=[1, 0],
                   z=8, overhang=True)
    btn["size"] = [0, 34, 0, 34]
    btn["corner"] = 17
    for kid in btn["children"]:
        if kid.get("name") == "Icon":
            kid["size"] = [0, 16, 0, 16]
    return btn


def train_boost_card():
    buy = mp4.vbtn("TrainBoostBuy", "confirm", "S", icon="IconRobuxBig", samples=["99", "9"],
                   text_name="TrainBoostPrice", w=CARD_W - 24, pos=[0.5, 0, 1, -8], anchor=[0.5, 1], z=6)
    icon_y = 52
    return {"type": "panel", "name": "TrainBoostCard", "colour": ["#4FB8FF", "#1747C2"], "keyline": "#FFD24A",
            "depth": 0, "corner": 18, "size": [0, CARD_W, 0, CARD_H], "pos": [0, CARD_LEFT, 0, CARD_TOP],
            "anchor": [0, 0], "z": 6, "visible": False,
            "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.1, "tile": 64},
            "children": [
                # turning sprites stay INSIDE the card (a rotated image crossing a clipping edge is not drawn)
                v42.fx("FxSunburst", 104, "Rays", tint="#BFE8FF", alpha=0.05, pos=[0.5, 0, 0, icon_y],
                       anchor=[0.5, 0.5], z=2, turn=24),
                v42.fx("FxGlow", 84, "Glow", tint="#9EE6FF", alpha=0.0, pos=[0.5, 0, 0, icon_y],
                       anchor=[0.5, 0.5], z=3),
                {**T("TrainBoostHead", "2x TRAINING", CARD_W - 40, 16, font="display", colour="onDark",
                     pos=[0.5, 0, 0, 8], anchor=[0.5, 0]), "z": 5},
                {**ico("IconTrainBig", 44, name="TrainBoostIcon", pos=[0.5, 0, 0, icon_y], anchor=[0.5, 0.5]),
                 "z": 4},
                v42.twinkle("Twinkle1", 12, [0, 24, 0, 40], z=5),
                v42.twinkle("Twinkle2", 10, [1, -26, 0, 62], z=5),
                {**T("TrainBoostTitle", None, CARD_W - 16, 22, font="display", colour="buy",
                     samples=["x2 POWER", "x4 POWER"], pos=[0.5, 0, 0, 78], anchor=[0.5, 0]), "z": 5},
                {**T("TrainBoostSub", None, CARD_W - 20, 16, font="display", colour="onDark",
                     samples=["FOR 5 MIN", "ON  14:59 LEFT"], pos=[0.5, 0, 0, 108], anchor=[0.5, 0]), "z": 5},
                buy,
                close_x(),
            ]}


# =================================================================== HUD: the boosts tray, v6

# owner, 2026-11-28 (a screenshot of the open tray: "not even placed properly, the texts are too small, not
# aligned"): the header sat under the settings gear while the rows hung 84 px further left, the names were
# small, the clock floated at the far right. Now ONE dropdown left of the right column (whose left edge is
# x 1184; 8 px gap): the BOOSTS header and every row share one width and one left edge; each row is a round
# icon well, the name (16) over its value (18), and the time in its own chip at the right (hidden for a boost
# with no clock: HudController).
# owner, 2026-11-28 (second look): the BOOSTS header BESIDE the settings gear (BtnSettings: x 1204..1260,
# y 12..68), centred on its middle (y 40), 12 px to its left; the rows drop under it from the same LEFT edge
# and stop 8 px short of the right column (its left edge x 1184), so an open tray never covers STORE / DAILY.
GEAR_LEFT, GEAR_MID = 1280 - 20 - 56, 12 + 56 // 2
TRAY_W = 264                           # x 928..1192: clear of the TutorialHint (x 354..926)
HEAD_H, ROW_H, ROW_GAP = 42, 60, 6
TRAY_RIGHT = GEAR_LEFT - 12                       # the header's right edge
ROW_W = (1280 - 20 - 76 - 8) - (TRAY_RIGHT - TRAY_W)   # rows: header's left edge .. the right column's gap
WELL = 44
WELL_ICON = 26                         # inside the well with a clear ring of dark round it (32 bulged out)
CHIP_W, CHIP_H = 58, 30
ROWS = [
    ("BuffServerLuck", "IconLuckBig", "SERVER LUCK", ["x8 LUCK", "x2 LUCK"], ["14:59", "1:02:59"]),
    ("BuffFestival", "IconGiftBig", "FESTIVAL", ["2x MUTATIONS"], ["59:59"]),
    ("BuffDoubleYen", "IconYenBig", "2x YEN", ["x2 INCOME"], ["29:59", "1:59:59"]),
    ("BuffDoubleTrain", "IconTrainBig", "2x TRAINING", ["x2 POWER"], ["4:59", "1:04:59"]),
    ("BuffLucky", "IconLuckyThrowBig", "LUCKY THROWS", ["25 LEFT", "1 LEFT"], [""]),
]


def buff_row(name, icon, title, value_samples, time_samples):
    pad = 8
    text_x = pad + WELL + 10
    text_w = ROW_W - text_x - CHIP_W - pad - 6
    well = {"type": "frame", "name": f"{name}Well", "colour": ["#2B2370", "#110C36"], "keyline": mp4.INK,
            "corner": 1, "size": [0, WELL, 0, WELL], "pos": [0, pad, 0.5, 0], "anchor": [0, 0.5], "z": 3,
            "noBevel": True, "children": [
                {**ico(icon, WELL_ICON, name="Icon", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 4}]}
    words = frame(f"{name}Text", text_w, 46, pos=[0, text_x, 0.5, 0], anchor=[0, 0.5], z=3, children=[
                 {**T(f"{name}Name", title, text_w, 16, font="display", align="left"), "pos": [0, 0, 0, 0],
                  "z": 4},
                 {**T(f"{name}Value", None, text_w, 18, colour="luck", font="display", align="left",
                      samples=value_samples), "pos": [0, 0, 1, 0], "anchor": [0, 1], "z": 4}])
    times = [s for s in time_samples if s] or ["0:00"]
    chip = {"type": "frame", "name": f"{name}TimeChip", "colour": ["#161244", "#0B0926"], "keyline": "#3A4196",
            "corner": 1, "size": [0, CHIP_W, 0, CHIP_H], "pos": [1, -pad, 0.5, 0], "anchor": [1, 0.5], "z": 3,
            "noBevel": True, "children": [
                {**T(f"{name}Time", None, CHIP_W - 6, 16, font="display", samples=times),
                 "pos": [0.5, 0, 0.5, 0], "anchor": [0.5, 0.5], "z": 4}]}
    return mp4.card(name, ROW_W, ROW_H, "panel", [well, words, chip], visible=False)


def tray_head():
    count = mp4.card("BuffCount", 30, 26, "danger", [
        {**T("BuffCountText", None, 26, 16, font="display", samples=["5", "1"]), "pos": [0.5, 0, 0.5, 0],
         "anchor": [0.5, 0.5], "z": 4}], keyline="#FFFFFF", corner=13)
    count.update({"pos": [1, -44, 0.5, 0], "anchor": [1, 0.5], "z": 3})
    face = mp4.card("BuffHead", TRAY_W, HEAD_H, "panel", [
        {**ico("IconLuckBig", 28, name="Icon"), "pos": [0, 14, 0.5, 0], "anchor": [0, 0.5], "z": 3},
        {**T("BuffTitle", "BOOSTS", 120, 18, font="display", align="left"), "pos": [0, 52, 0.5, 0],
         "anchor": [0, 0.5], "z": 3},
        count,
        {**ico("IconArrow", 16, name="Chevron"), "pos": [1, -16, 0.5, 0], "anchor": [1, 0.5], "z": 3},
    ])
    return frame("BuffToggle", TRAY_W, HEAD_H, [face], cls="TextButton", pos=[0, 0, 0, 0])


def buff_tray():
    n = len(ROWS)
    rows_h = n * ROW_H + (n - 1) * ROW_GAP
    rows = frame("BuffRows", ROW_W, rows_h, [buff_row(*r) for r in ROWS], layout=col(ROW_GAP, "start"),
                 pos=[0, 0, 0, HEAD_H + 6], visible=False)
    return frame("BuffTray", TRAY_W, HEAD_H + 6 + rows_h, [tray_head(), rows],
                 pos=[0, TRAY_RIGHT, 0, GEAR_MID - HEAD_H // 2], anchor=[1, 0], visible=False, z=4)


def hud():
    spec = v58.hud()
    spec["children"] = [buff_tray() if k.get("name") == "BuffTray" else k for k in spec["children"]]
    return spec


def training():
    spec = v58.training()
    spec["children"].append(train_boost_card())
    return spec


# =================================================================== ThrowMeter: the luck card, v6

# owner, 2026-11-28: the Lucky Throw card "to the top corner, a little smaller (not much) so the screen shows
# properly". v5.8's card was 190 x 344 under the close X (y 146..490), down the middle of the right side. Now
# 164 x 304 (about 12% smaller; every element scaled to match, text never under 16) in the TOP-RIGHT corner on the
# HUD's corner margins (20 from the right, 12 from the top, like the settings gear): x 1096..1260, y 12..316,
# clear of the close X (x 996..1052) and the zone arrow (x 1000..1048).
LUCK_W, LUCK_H = 164, 304
LUCK_RIGHT, LUCK_TOP = 1280 - 20, 12


def luck_card():
    w = LUCK_W
    cy = 84                                     # the clover's centre
    buy = mp4.vbtn("LuckBoostBuy", "confirm", "S", icon="IconRobuxBig", samples=["999", "9"],
                   text_name="LuckBoostPrice", w=w - 24, pos=[0.5, 0, 0, 190], anchor=[0.5, 0], z=6)
    details = mp4.vbtn("LuckBoostDetails", "info", "S", text="DETAILS", w=w - 24, px=18,
                       pos=[0.5, 0, 1, -10], anchor=[0.5, 1], z=6)
    return {"type": "panel", "name": "LuckBoostCard", "colour": ["#A64DFF", "#4B1FB8"], "keyline": "#FFD24A",
            "depth": 0, "corner": 20, "size": [0, w, 0, LUCK_H], "pos": [0, LUCK_RIGHT, 0, LUCK_TOP],
            "anchor": [1, 0], "z": 6, "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.1, "tile": 64},
            "children": [
                # every turning sprite stays INSIDE the card (a rotated image crossing a clipping edge is not drawn)
                v42.fx("FxSunburst", 152, "Rays", tint="#FFE680", alpha=0.05, pos=[0.5, 0, 0, cy],
                       anchor=[0.5, 0.5], z=2, turn=28),
                v42.fx("FxStarburst", 120, "Rays2", tint="#FFFFFF", alpha=0.2, pos=[0.5, 0, 0, cy],
                       anchor=[0.5, 0.5], z=2, turn=-40),
                v42.fx("FxGlow", 110, "Glow", tint="#9CFFB8", alpha=0.0, pos=[0.5, 0, 0, cy],
                       anchor=[0.5, 0.5], z=3),
                {**T("LuckBoostHead", "LUCKY THROW", w - 24, 16, font="display", colour="onDark",
                     pos=[0.5, 0, 0, 10], anchor=[0.5, 0]), "z": 5},
                {**ico("IconLuckBig", 72, name="LuckBoostIcon", pos=[0.5, 0, 0, cy], anchor=[0.5, 0.5]), "z": 4},
                v42.twinkle("Twinkle1", 16, [0, 24, 0, 53], z=5),
                v42.twinkle("Twinkle2", 12, [1, -20, 0, 110], z=5),
                v42.twinkle("Twinkle3", 10, [1, -31, 0, 48], z=5),
                {**T("LuckBoostTitle", None, w - 16, 29, font="display", colour="buy",
                     samples=["x12 LUCK", "x100 LUCK"], pos=[0.5, 0, 0, 126], anchor=[0.5, 0]), "z": 5},
                {**T("LuckBoostSub", "NEXT THROW: EPIC+", w - 18, 16, font="display", colour="onDark",
                     pos=[0.5, 0, 0, 166], anchor=[0.5, 0]), "z": 5},
                buy, details]}


def throw_meter():
    spec = v58.throw_meter()
    spec["children"] = [luck_card() if k.get("name") == "LuckBoostCard" else k for k in spec["children"]]
    return spec


_REPLACE = {"training": training, "hud": hud, "throw_meter": throw_meter}
SCREENS = [_REPLACE.get(getattr(fn, "__name__", ""), fn) for fn in v59.SCREENS]
TEMPLATES = list(v59.TEMPLATES)
