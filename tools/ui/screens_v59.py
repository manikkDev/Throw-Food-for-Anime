"""UI v5.9 (design/plan/15-hub-districts-v2.md, section 4), on top of screens_v58. Two world GUIs:

  StationTag   ONE tag for every hub station (replaces the builders' emoji pills): a round icon well (ink
               outline + Bevel) holding the station's v4 icon, the name in the display font (TextShade) on a navy
               plate, and a status chip under it (READY, a time left, "3 TO CLAIM", "6 HEROES"; hidden when there
               is nothing to say). A BillboardGui sized in STUDS (Scale 10 x 2.8), so it shrinks with distance like
               a sign in the world; the client scales the 400 x 112 canvas to it (WorldUiController). The well's
               colour, the icon, the name and the chip are set per station by WorldUiController's STATIONS.
  Leaderboard  v2, LANDSCAPE: 1000 x 700 on a 20 x 14 stud face (50 px a stud). The v4 board was 800 x 1000 on
               10 x 13 with 28 px rows: a glyph 0.36 studs, unreadable from 20 studs (plan section 1). Now a 92 px
               header with the viewer's own value at its right (YOU), 10 rows of 50 px with names and scores at
               40 px (0.8 studs), ranks 1 to 3 on gold / silver / bronze medals. Empty rows stay up with a dim "-".
"""

from __future__ import annotations

import mangapop as mp
import mp4
import screens_v4 as v4
import screens_v42 as v42
import screens_v58 as v58
from mp4 import PANEL_EDGE, T
from screens_v4 import frame, ico

# =================================================================== StationTag
# v3 (owner, 2026-11-28, after v2 in play: "those buttons looks ass ... poorly animated, styled ... unprofessional;
# make them look even more advanced and better and small and not buggy, and it should be visible"). v2's big coloured
# banner, medallion and spinning sunburst covered the buildings and read as cheap. v3 is a FLOATING LABEL, the way the
# best simulators mark a station: no plate over the building, just
#   * the station's v4 ICON, free-standing, with a soft drop shadow (IconShadow) for depth, a soft glow behind it
#     (IconGlow) and the HUD's own red "!" badge on its corner (ReadyBadge) while something is READY there;
#   * the NAME under it in the display font, 34 px, a heavy ink outline and a shade from white to the station's own
#     light colour (the client tints the TextShade gradient);
#   * a compact STATUS PILL under the name (18 px: READY green with a light sweeping across it, a time left in slate,
#     a count in the station's colour), hidden when there is nothing to say.
# The client (WorldUiController) sizes it from the camera every frame (never from AbsoluteSize: v2 flickered), lets
# it float gently, and when READY the icon breathes, the badge bobs, the glow pulses and the sweep crosses the pill.
TAG_W, TAG_H = 340, 164
# The billboard is part studs, part screen pixels: TAG_STUDS studs (it grows as you walk up, like a sign) plus
# TAG_PIXELS px (it stays readable across the plaza): about 245 px wide at 30 studs, 435 at 10, 200 at 60 on a 770 px
# tall view, the name at about 24 px at 30 studs (4.2 + 120 read small in play). Both parts keep the canvas's aspect.
TAG_STUDS, TAG_PIXELS = 5.2, 150
ICON, ICON_CY = 72, 56  # the icon's size and centre (room above it for the glow, never past the canvas's top)
GLOW = 112
TITLE_PX, TITLE_Y = 34, 90
PILL_H, PILL_Y = 28, 134
STATION_NAMES = ["DAILY REWARD", "HERO INDEX", "FOOD SHOP", "MY SQUAD", "SUMMON", "GIFTS"]
STATUS_SAMPLES = ["3 TO CLAIM", "23:59:59", "6 HEROES", "2 READY", "READY", "NEW"]
assert PILL_Y + PILL_H <= TAG_H and ICON_CY - GLOW // 2 >= 0 and TITLE_Y >= ICON_CY + ICON // 2 - 2


def station_tag():
    """Over every hub station, standing on the anchor's TagY (WorldUiController). Names are the stations', never the
    district's: a district's name lives only on its architecture (plan 4.1)."""
    glow = ico("FxGlow", GLOW, name="IconGlow", pos=[0.5, 0, 0, ICON_CY], anchor=[0.5, 0.5])
    glow.update({"tint": "#FFFFFF", "alphaImg": 0.45, "z": 0, "mockHide": True, "overhang": True})
    shadow = ico("IconGiftBig", ICON, name="IconShadow", pos=[0.5, 0, 0, ICON_CY + 4], anchor=[0.5, 0.5])
    shadow.update({"tint": "#0B0D2B", "alphaImg": 0.55, "z": 1, "overhang": True})
    icon = {**ico("IconGiftBig", ICON, name="StationIcon", pos=[0.5, 0, 0, ICON_CY], anchor=[0.5, 0.5]), "z": 2}
    badge = mp.chip("ReadyBadge", "ReadyBadgeText", None, 26, 26, "danger", px=18, static="!",
                    pos=[0.5, ICON // 2 - 10, 0, ICON_CY - ICON // 2 - 4], anchor=[0, 0], overhang=True, z=4,
                    corner=13, mockHide=True)
    title = {**T("StationName", None, TAG_W - 20, TITLE_PX, font="display", samples=STATION_NAMES,
                 pos=[0.5, 0, 0, TITLE_Y], anchor=[0.5, 0]), "z": 3}
    title["textStroke"] = 3.5
    cell = mp4.pill_auto("StatusChip", "StatusText", STATUS_SAMPLES, "#1FB46A", px=18, h=PILL_H,
                         pos=[0.5, 0, 0, PILL_Y], anchor=[0.5, 0], z=5)
    cell["children"][0]["keyline"] = mp4.INK
    return {"name": "StationTag", "theme": "theme.json", "resolution": [TAG_W, TAG_H], "kind": "world",
            "rootClass": "BillboardGui", "children": [glow, shadow, icon, badge, title, cell],
            "rootProps": {"Size": {"UDim2": [[TAG_STUDS, TAG_PIXELS],
                                             [round(TAG_STUDS * TAG_H / TAG_W, 3), round(TAG_PIXELS * TAG_H / TAG_W)]]},
                          "MaxDistance": 160, "AlwaysOnTop": False, "LightInfluence": 0,
                          "ClipsDescendants": False}}


# =================================================================== Leaderboard v3
# Owner's review of v2 in play (2026-11-28): the 40 px text spilled over its 50 px rows, the avatar floated without a
# frame, the score sat far from the name with an empty stretch between, and YOU was a cramped chip. v3, same 1000 x 700
# canvas on the 20 x 14 face:
#   * TEN PLAYER CARDS in two columns (1-5 left, 6-10 right): a rank medal, the avatar in a ring (a dark well inside a
#     coloured rim, ink outline, like the plot badge), the name, and right UNDER it the value in a pill with the
#     board's icon: name and value read as one
#   * the TOP 3 are dressed: gold / silver / bronze rims, rings and an accent strip; #1 wears a crown on its ring and
#     twinkles
#   * an empty card is an empty ring with a "?" and OPEN SPOT (#1: BE THE FIRST!), not a dash
#   * a full YOU BAR along the bottom, on one line: the YOU tag, your avatar ring, your name, your rank (RANK #4 /
#     NOT IN TOP 10) and your value in a big pill
# Owner's second look (2026-11-28): the money pill sat on the card's border. THE RULE NOW: every element keeps PAD
# inside its card. A card's inner rim (its Bevel) is drawn 4 to 6 px in from the edge and an element's own ink outline
# reaches 2 to 3 px out of its box, so 12 px keeps both clear; nothing hangs outside a card (the crown sits inside the
# ring's corner, the twinkles in the card's empty right end). Checked in Roblox's own layout by
# tools/ui/board_fit_check.luau with the longest names and values each board shows.
BOARD_W, BOARD_H = 1000, 700
PANEL_W, PANEL_H = 984, 684
EDGE = 12  # from the board panel's edge to the header, the cards and the YOU bar
PAD = 12  # from a card's edge to anything in it
HEAD_H, YOU_H = 74, 68
CARD_W, CARD_H, CARD_GAP, COL_GAP = 474, 90, 10, 12
GRID_Y = EDGE + HEAD_H + 12
assert EDGE + HEAD_H + 12 + 5 * CARD_H + 4 * CARD_GAP + 16 + YOU_H + EDGE == PANEL_H
MEDAL = v4.MEDAL  # 1 gold, 2 silver, 3 bronze (KEEP_KEYLINE colours: mp4 keeps them as the outer line)
RING = {1: ["#FFE680", "#F5A524"], 2: ["#FFFFFF", "#AEB9CE"], 3: ["#FFC08A", "#C8692A"]}
RING_PLAIN = ["#9AA3F5", "#4B53B8"]
FACE = {1: ["#46386E", "#261D48"], 2: ["#3A3F78", "#20244E"], 3: ["#43386A", "#241E44"]}
FACE_PLAIN = [["#2E3480", "#1C2058"], ["#293075", "#191D52"]]
WELL = ["#262B6E", "#121433"]
PILL = ["#141947", "#0C1036"]
NAMES = ["xX_SuperLongName_Xx", "SakuraNinja77", "OPEN SPOT", "BE THE FIRST!"]
SCORES = ["999.99Qi yen", "1 in 48,400,000", "12,345"]
# a card's columns: the medal, the ring, then the name and its value pill on one left edge
BADGE, RING_SIDE = 44, 66
RING_X = PAD + BADGE + 10
TEXT_X = RING_X + RING_SIDE + 12
TEXT_W = CARD_W - TEXT_X - PAD - 18  # the medal's accent strip (6 wide) keeps the card's right end


def avatar_ring(side, colours, image_name, mark_name, crown=False):
    """A round avatar frame: a coloured rim (ink outline) round a dark well holding the headshot (the client rounds it)
    and a "?" shown only when the spot is empty. The crown (#1) sits INSIDE the ring's top right corner."""
    well = side - 12
    kids = [{"type": "frame", "name": "AvatarWell", "colour": WELL, "corner": 1, "outline": False,
             "size": [0, well, 0, well], "pos": [0.5, 0, 0.5, 0], "anchor": [0.5, 0.5], "z": 2, "children": [
                 {**ico("PlayerHeadshot", well, name=image_name, pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 3},
                 {**T(mark_name, "?", well - 8, 26, colour="soft", font="display", pos=[0.5, 0, 0.5, 0],
                      anchor=[0.5, 0.5]), "z": 4, "overhang": True}]}]
    if crown:
        kids.append({**ico("IconCrownBig", 24, name="Crown", pos=[1, -10, 0, 10], anchor=[0.5, 0.5]),
                     "rotation": 20, "overhang": True, "z": 5})
    return {"type": "frame", "name": "AvatarRing", "colour": colours, "keyline": mp4.INK, "corner": 1,
            "noBevel": True, "size": [0, side, 0, side], "children": kids}


def value_pill(cell, pill, icon_name, label_name, samples, px, h, icon, **kw):
    """The value in a dark pill with the board's icon: it grows with its text in game (AutomaticSize X)."""
    lab = mp4.auto_label(label_name, samples, px, colour="yen")
    lab["pos"], lab["anchor"] = [0, 0, 0.5, 0], [0, 0.5]
    w = icon + 8 + lab["size"][1] + 24
    body = {"type": "frame", "name": pill, "colour": PILL, "paint": PILL[0], "keyline": mp4.INK, "corner": h // 2,
            "size": [0, w, 0, h], "autoW": 12, "layout": mp.row(8, "center"),
            "children": [ico("IconCrownBig", icon, name=icon_name), lab]}
    return {"type": "frame", "name": cell, "transparent": True, "size": [0, w, 0, h], "autoW": 0,
            "children": [body], **kw}


def board_card(rank, player, score):
    medal = MEDAL.get(rank)
    face = FACE.get(rank) or FACE_PLAIN[rank % 2]
    badge = {"type": "panel", "name": "RankBadge", "colour": [mp4.light(medal or "#3A4196", 0.3), medal or "#3A4196"],
             "selfFace": True, "paintable": True, "depth": 0, "corner": BADGE // 2,
             "keyline": "#FFFFFF" if medal else PANEL_EDGE, "size": [0, BADGE, 0, BADGE], "pos": [0, PAD, 0.5, 0],
             "anchor": [0, 0.5], "children": [
                 {**mp.dyn("RankText", [str(rank), "10"], BADGE - 6, 32, px=22, font="display", stroke=2,
                           pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "maxText": 22}]}
    ring = {**avatar_ring(RING_SIDE, RING.get(rank, RING_PLAIN), "Avatar", "EmptyMark", crown=rank == 1),
            "pos": [0, RING_X, 0.5, 0], "anchor": [0, 0.5], "z": 2}
    kids = [badge, ring,
            {**mp.dyn("PlayerName", [player] + NAMES, TEXT_W, 32, px=26, font="display", stroke=2, align="left",
                      pos=[0, TEXT_X, 0, PAD]), "maxText": 26, "z": 2},
            value_pill("ScoreCell", "ScorePill", "ScoreIcon", "Score", [score] + SCORES, 20, 28, 22,
                       pos=[0, TEXT_X, 1, -PAD], anchor=[0, 1])]
    if medal:
        # the top three: an accent strip down the card's right end in the medal's colour, inside the padding
        kids.append({"type": "frame", "name": "Accent", "colour": [mp4.light(medal, 0.25), medal], "outline": False,
                     "corner": 3, "size": [0, 6, 1, -2 * PAD], "pos": [1, -PAD, 0.5, 0], "anchor": [1, 0.5], "z": 2})
    if rank == 1:
        kids.append(v42.twinkle("Twinkle1", 16, [1, -44, 0, 26], z=6))
        kids.append(v42.twinkle("Twinkle2", 12, [1, -62, 1, -26], z=6))
    col, row_i = (rank - 1) // 5, (rank - 1) % 5
    return {"type": "panel", "name": f"Row{rank}", "colour": face, "paintable": True, "depth": 0,
            "keyline": medal or PANEL_EDGE, "corner": 16, "size": [0, CARD_W, 0, CARD_H],
            "pos": [0, EDGE + col * (CARD_W + COL_GAP), 0, GRID_Y + row_i * (CARD_H + CARD_GAP)], "children": kids}


def leaderboard():
    people = [("Builderman", "999.99Qi yen"), ("SakuraNinja77", "512.4Qi yen"), ("xX_SuperLongName_Xx", "88.1Qi yen"),
              ("RamenLord", "3.2Qa yen"), ("TitanTosser", "940T yen"), ("LuckyCatFan", "201T yen"),
              ("OnigiriKid", "48T yen"), ("ZoneRunner", "9.9T yen"), ("OPEN SPOT", ""), ("OPEN SPOT", "")]
    cards = [board_card(i, p, s) for i, (p, s) in enumerate(people, 1)]
    head = {"type": "frame", "name": "BoardHeader", "colour": ["#FFD45C", "#FF7A3D"], "paint": "#FFB13D",
            "corner": 20, "keyline": "#FFF1B8", "size": [0, PANEL_W - 2 * EDGE, 0, HEAD_H], "pos": [0.5, 0, 0, EDGE],
            "anchor": [0.5, 0], "props": {"ClipsDescendants": True},
            "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.14, "tile": 96}, "children": [
                v4.sheen(corner=20, opacity=0.25, z=1),
                {"type": "frame", "name": "IconWell", "colour": WELL, "keyline": mp4.INK, "corner": 1,
                 "noBevel": True, "size": [0, 56, 0, 56], "pos": [0, PAD, 0.5, 0], "anchor": [0, 0.5], "z": 2,
                 "children": [{**ico("IconCrownBig", 42, name="BoardIcon", pos=[0.5, 0, 0.5, 0],
                                     anchor=[0.5, 0.5]), "z": 3}]},
                {**mp.dyn("BoardTitle", ["TOP YEN EARNED", "MOST HEROES CAUGHT", "RAREST CATCH"], 560, 40, px=34,
                          font="display", stroke=2.5, align="left", pos=[0, PAD + 56 + 14, 0, 3]), "maxText": 34,
                 "z": 2},
                {**T("BoardSub", "TOP 10 PLAYERS", 520, 18, colour="#3A1A00", font="display", align="left",
                     pos=[0, PAD + 56 + 16, 1, -6], anchor=[0, 1]), "z": 2},
                {**mp4.chip("TopTag", "TopText", None, "#1E225A", px=22, h=40, static="TOP 10",
                            pos=[1, -PAD - 4, 0.5, 0], anchor=[1, 0.5]), "z": 2},
                v42.twinkle("Twinkle3", 14, [1, -170, 0, 18], z=3),
                v42.twinkle("Twinkle4", 10, [1, -150, 1, -18], z=3),
            ]}
    # the viewer's own line, centred on one line: everything the client knows, no server call
    you_ring = {**avatar_ring(48, RING[1], "YouAvatar", "YouEmpty"), "pos": [0, PAD + 84, 0.5, 0], "anchor": [0, 0.5],
                "z": 2}
    you = {"type": "panel", "name": "YouRow", "colour": ["#3B3478", "#221D50"], "paintable": True, "depth": 0,
           "keyline": "#FFC93C", "corner": 20, "size": [0, PANEL_W - 2 * EDGE, 0, YOU_H],
           "pos": [0.5, 0, 1, -EDGE], "anchor": [0.5, 1], "children": [
               {**mp4.chip("YouTag", "YouLabel", None, "#FFC93C", px=22, h=36, static="YOU",
                           pos=[0, PAD + 4, 0.5, 0], anchor=[0, 0.5]), "z": 2},
               you_ring,
               {**T("YouName", None, 270, 26, align="left", font="display", samples=NAMES,
                    pos=[0, PAD + 84 + 48 + 12, 0.5, 0], anchor=[0, 0.5]), "z": 2},
               {**mp4.chip("YouRankChip", "YouRank", ["NOT IN TOP 10", "RANK #10"], "#5B64C9", px=18, h=30,
                           pos=[0, 446, 0.5, 0], anchor=[0, 0.5]), "z": 2},
               value_pill("YouScoreCell", "YouScorePill", "YouScoreIcon", "YouScore", SCORES, 24, 40, 28,
                          pos=[1, -PAD - 4, 0.5, 0], anchor=[1, 0.5], z=2),
           ]}
    board = {"type": "panel", "name": "Board", "colour": ["#2C3280", "#161944"], "keyline": PANEL_EDGE, "depth": 0,
             "corner": 26, "size": [0, PANEL_W, 0, PANEL_H], "pos": [0.5, 0, 0.5, 0], "anchor": [0.5, 0.5],
             "pattern": {"name": "dots", "colour": "#FFFFFF", "opacity": 0.06, "tile": 28},
             "children": [head, *cards, you]}
    return {"name": "Leaderboard", "theme": "theme.json", "resolution": [BOARD_W, BOARD_H], "kind": "world",
            "rootClass": "SurfaceGui", "children": [board],
            "rootProps": {"SizingMode": "FixedSize", "CanvasSize": {"Vector2": [BOARD_W, BOARD_H]}, "Face": "Front",
                          "LightInfluence": 0, "AlwaysOnTop": False}}


# =================================================================== the set

_REPLACE = {"leaderboard": leaderboard}
SCREENS = [_REPLACE.get(getattr(fn, "__name__", ""), fn) for fn in v58.SCREENS]
SCREENS.append(station_tag)
TEMPLATES = list(v58.TEMPLATES)
