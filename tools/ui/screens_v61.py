"""UI v6.1 (the beginner guide, design/plan/18-beginner-tutorial.md, 2026-11-28), on top of screens_v60:

  Guide   ONE new ScreenGui, DisplayOrder 16: over the pages (10-12), Confirm (14) and HudFx (15), so a pointer can
          point INTO the Food Shop or the Squad page; under the toasts (40) and the screen fade (45). Shipped
          Enabled; every piece starts hidden and Ui/GuideUi shows what the current step needs:

          GuideCard     the guide's dialogue box, top centre (560 x 130): the guide's portrait (GuidePortrait, the
                        owner's avatar frozen as a picture) hanging off its left end, a name tag (GuideName), nine
                        progress pips (Pip1..9), the title (StepTitle, gold 20), a two-line body the client types
                        out (StepDetail), a progress chip (StepChip: "1/3", "312/520", "LV 4/5"), the SKIP X
                        (GuideSkip). DoneGlow flashes the face green (step done) or gold (a new line). The HUD's
                        one-line TutorialHint stays hidden; its notices and announcement step down under the box.
          PointerHand   a cartoon glove (GuideHand) that taps the ONE button the step needs: turned toward it,
                        it moves in, presses, eases back (owner, 2026-11-28: no CLICK text, no pulsing border).
          PointerRipple one gold ring (FxRing) sent out from the fingertip on each press.
          EdgeArrow     on the screen's edge when the world target is off screen: an arrow turned toward it and the
                        distance (EdgeText, "38m").
          (the spotlight, a rounded hole in a dim sheet, is made by the client: one frame with a very thick
          UIStroke cannot be written in a spec)

The pointer pieces are laid out in canvas units by the client (Ui/GuideUi converts the target's AbsolutePosition), so
they follow the HUD's edge hugging and the phone's scale. Nothing here is Active except the card's SKIP.
"""

from __future__ import annotations

import mangapop as mp
import mp4
import screens_v60 as v60
from mangapop import frame
from mp4 import T
from screens import page
from screens_v4 import ico

# THE GUIDE BOX (owner, 2026-11-28, after playing v1: "make the alert msg box bigger ... typewriter effect on it with
# sfx and also my avatar next to it ... it should feel like I am guiding them", "like how paimon guides"): a dialogue
# box. The guide's portrait (the owner's avatar, frozen: GuidePortrait) hangs off its left end; a name tag; nine
# progress pips (one per step: done gold, now white, to come dim); the title (gold) and a two-line body the client
# types out letter by letter; a progress chip; the SKIP X.
# v2.1 (owner, 2026-11-28: "the text in the message box bigger too"): the title 24 px (was 20), the body 20 px (was
# 16), the box 130 tall. The progress chip moved up beside the title, so the body always has the box's full width.
BOX_W, BOX_H, BOX_Y = 560, 130, 16
PORTRAIT = 132
TEXT_X = 92                     # past the portrait's inside part
SKIP = 34
CHIP_W = 84
TEXT_W = BOX_W - TEXT_X - 14    # the body's width, and the title's with no chip (the client narrows the title)
STEPS = 9
PIP_W, PIP_H, PIP_GAP = 15, 8, 4
GUIDE_NAME = "SWERTZ"           # the client writes config Guide.Name here
TITLES = ["TO THE THROW STAGE!", "YOU CAUGHT LIGHTNING AVENGER!", "TURN ON AUTO PICK"]
DETAILS = ["Follow the gold arrows, or tap THROW. I'll wait for you there!",
           "Heroes on pedestals pay you yen every second. Let's catch more!",
           "Tap as the ring lands. A PERFECT hit gives double power!"]
CHIPS = ["312/520", "1/3", "LV 4/5"]


def name_tag():
    return mp4.chip("GuideNameTag", "GuideName", [GUIDE_NAME, "GUIDE"], "coral", px=16, h=24,
                    pos=[0, TEXT_X, 0, 8], anchor=[0, 0], z=5)


def pips():
    w = STEPS * PIP_W + (STEPS - 1) * PIP_GAP
    kids = [{**mp.fill_frame(f"Pip{i + 1}", "#3A4196", PIP_W, PIP_H), "corner": PIP_H // 2, "outline": False,
             "pos": [0, i * (PIP_W + PIP_GAP), 0.5, 0], "anchor": [0, 0.5]} for i in range(STEPS)]
    return frame("StepPips", w, 12, kids, pos=[1, -(12 + SKIP + 10), 0, 14], anchor=[1, 0], z=5)


def skip_x():
    """A small round slate X: skip the guide (the client asks first, with the game's Confirm dialog)."""
    btn = mp4.vbtn("GuideSkip", "slate", "S", icon="IconClose", w=SKIP, pos=[1, -10, 0, 6], anchor=[1, 0], z=6)
    btn["size"] = [0, SKIP, 0, SKIP]
    btn["corner"] = SKIP // 2
    for kid in btn["children"]:
        if kid.get("name") == "Icon":
            kid["size"] = [0, 14, 0, 14]
    return btn


def guide_card():
    # (the portrait 8 px inside the box's top: it sways, and a turned image that crosses the screen's edge is not drawn)
    portrait = {**ico("GuidePortrait", PORTRAIT, name="GuidePortrait", pos=[0, -52, 0, -8], anchor=[0, 0]),
                "z": 8, "overhang": True}
    # (the title stops short of the SKIP X at the box's top right)
    title = {**T("StepTitle", None, TEXT_W - 40, 24, font="display", colour="gold", align="left", samples=TITLES),
             "pos": [0, TEXT_X, 0, 36], "z": 4}
    detail = {**T("StepDetail", None, TEXT_W, 20, font="display", colour="onDark", align="left", samples=DETAILS,
                  lines=2), "pos": [0, TEXT_X, 0, 70], "z": 4}
    chip = mp4.chip("StepChip", "StepChipText", CHIPS, "info", px=16, h=28, w=CHIP_W,
                    pos=[1, -12, 0, 37], anchor=[1, 0], z=5, visible=False, overhang=True)
    # the face turning green (a step done) or pale (a new line) for a moment: under the text, faded out by the client
    glow = {"type": "frame", "name": "DoneGlow", "colour": ["#5BE37D", "#1FB46A"], "outline": False, "corner": 16,
            "alpha": 1.0, "size": [1, 0, 1, 0], "z": 2, "children": [], "mockHide": True}
    return mp4.card("GuideCard", BOX_W, BOX_H, "panel", [glow, portrait, name_tag(), pips(), title, detail, chip,
                                                           skip_x()],
                    keyline="#FFC93C", pos=[0.5, 0, 0, BOX_Y], anchor=[0.5, 0], z=10, visible=False,
                    pattern={"name": "dots", "colour": "#FFFFFF", "opacity": 0.05, "tile": 28})


# THE FINALE (owner, 2026-11-28: "after the tut is done do smth of celebration and sfx too to give the proper
# suspense, along with the reward"): the screen dims while a riser builds, the guide's portrait comes up in the middle
# on turning gold rays, then a flash, confetti and GUIDE COMPLETE! slammed in; the reward card follows. Everything is
# inside the 1280 x 720 canvas (the rays turn: a turned image that crosses a clipping edge is not drawn). The dim
# sheet, the flash and the confetti are made by the client (Ui/GuideUi).
FIN_CY = 286                    # the portrait's centre


def finale():
    from screens_v42 import fx, twinkle
    rays = {**fx("FxSunburst", 520, "FinaleRays", tint="#FFD24A", alpha=0.25, pos=[0.5, 0, 0, FIN_CY],
                 anchor=[0.5, 0.5]), "z": 1}
    rays2 = {**fx("FxStarburst", 400, "FinaleRays2", tint="#FFFFFF", alpha=0.45, pos=[0.5, 0, 0, FIN_CY],
                  anchor=[0.5, 0.5]), "z": 2}
    glow = {**fx("FxGlow", 440, "FinaleGlow", tint="#FFE680", alpha=0.2, pos=[0.5, 0, 0, FIN_CY],
                 anchor=[0.5, 0.5]), "z": 3}
    face = {**ico("GuidePortrait", 250, name="FinalePortrait", pos=[0.5, 0, 0, FIN_CY], anchor=[0.5, 0.5]), "z": 5,
            "overhang": True}
    title = {**T("FinaleTitle", "GUIDE COMPLETE!", 900, 64, font="display", colour="gold"),
             "pos": [0.5, 0, 0, 432], "anchor": [0.5, 0], "z": 6}
    sub = {**T("FinaleSub", None, 900, 28, font="display", colour="onDark",
               samples=["You're ready, XX_LONGNAME_XX! Go catch them all!", "You're ready, Swertz! Go catch them all!"]),
           "pos": [0.5, 0, 0, 520], "anchor": [0.5, 0], "z": 6}
    stars = [twinkle(f"FinaleStar{i + 1}", side, [0.5, dx, 0, FIN_CY + dy], z=6)
             for i, (dx, dy, side) in enumerate([(-190, -120, 34), (200, -90, 26), (-230, 60, 22), (236, 84, 30),
                                                 (-120, -190, 20), (130, -196, 24)])]
    return frame("FinaleStage", 1280, 720, [rays, rays2, glow, face, title, sub, *stars], pos=[0.5, 0, 0.5, 0],
                 anchor=[0.5, 0.5], z=20, visible=False)


def pointer_hand():
    """The pointer (owner, 2026-11-28: no CLICK text, no pulsing border): a cartoon glove (GuideHand, tools/ui/
    guide_art.py) the client turns toward the ONE button a step needs and taps it with; each press sends one
    gold ripple (PointerRipple) out from the fingertip. Both are placed by the client in canvas units."""
    hand = {**ico("GuideHand", 76, name="PointerHand", pos=[0, 420, 0, 400], anchor=[0.5, 0.5]), "z": 13,
            "visible": False}
    ripple = {**ico("FxRing", 90, name="PointerRipple", pos=[0, 300, 0, 400], anchor=[0.5, 0.5]), "z": 12,
              "visible": False, "tint": "#FFD24A"}
    return [ripple, hand]


def edge_arrow():
    arrow = {**ico("IconArrow", 48, name="Arrow", pos=[0.5, 0, 0, 0], anchor=[0.5, 0]), "z": 13}
    text = {**T("EdgeText", None, 80, 16, font="display", colour="onDark", samples=["38m", "250m"]),
            "pos": [0.5, 0, 1, 0], "anchor": [0.5, 1], "z": 13}
    return frame("EdgeArrow", 80, 78, [arrow, text], pos=[0, 560, 0, 400], anchor=[0.5, 0.5], z=12, visible=False)


def guide():
    kids = [*pointer_hand(), edge_arrow(), guide_card(), finale()]
    return page("Guide", kids, kind="hud", displayOrder=16)


# =================================================================== HUD: the notice card's type, v6.1

def hud():
    """(owner, 2026-11-28, a capture of the NEW FOOD! card: "make the text of this bigger") the notice card's title
    22 px (was 18) and its body 20 px (was 18); the card 60 px wider (460) so the bigger words keep their room beside
    the SHOP button."""
    from screens_v4 import find
    spec = v60.hud()
    root = {"children": spec["children"]}
    nc = find(root, "NoticeCard")
    nc.update({"size": [0, 460, 0, 124]})
    find(nc, "NoticeTitle").update({"size": [0, 232, 0, 28], "textScale": round(22 / 28, 4), "maxText": 22,
                                    "pos": [0, 76, 0, 10]})
    find(nc, "NoticeBody").update({"size": [0, 232, 0, 50], "wrap": True, "textScale": round(20 / 50, 4),
                                   "maxText": 20, "pos": [0, 76, 0, 42]})
    return spec


_REPLACE = {"hud": hud}
SCREENS = [*[_REPLACE.get(getattr(fn, "__name__", ""), fn) for fn in v60.SCREENS], guide]
TEMPLATES = list(v60.TEMPLATES)
