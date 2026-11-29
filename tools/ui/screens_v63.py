"""UI v6.3 (owner, 2026-11-29), on top of screens_v62:

  TrainingBar  UpgradeCard REPLACES the UPGRADE READY pill (owner: "looks very lame, feels like made without any
               effort ... place it somewhere better so it won't cause trouble viewing, noticeable, proper smooth
               effects and animation instead of that lame jittery float"). The pill sat in the bottom row over STOP
               (it pushed the beginner guide's box and the game up) and scaled itself 1 -> 1.05 on a loop, which
               snapped its text a pixel at a time.

               Now a gold card in the open space RIGHT of the game, x 934..1170, y 430..530 (the guide box ends at x 920):
                 * clear of the TAP ring (x 690..910) and, in the games with a picture, of the Focus dial moved
                   beside the picture (its lowest edge y 408);
                 * clear of the bottom row and of the guide's box (which spans x <= 920);
                 * left of the HUD's right column (x >= 1184) and above a phone's jump button.
               What it says: a green ribbon UPGRADE READY! on its top edge, the next gear's icon in a round well with
               light rays turning behind it, the gear's name and its power per rep in a green pill, and a green
               arrow badge on the corner. The whole card is a button (UpgradeCard): STOP training and open the
               upgrade's confirmation. The motion is the client's (Pages/TrainingBar): it slides in with a flash,
               then only the light moves (rays turn, the glow breathes, a shine sweeps across, a ring pulses out of
               the arrow): nothing with text on it is scaled or moved while it rests.
"""

from __future__ import annotations

import mp4
import screens_v42 as v42
import screens_v43 as v43
import screens_v62 as v62
from mangapop import frame, ico
from mp4 import T

UP_W, UP_H = 236, 100
UP_LEFT, UP_TOP = 934, 430
WELL_C = 39          # the icon well's centre from the card's left edge
TEXT_X = 75          # where the words start
TEXT_W = UP_W - TEXT_X - 10


def upgrade_card():
    well = {"type": "frame", "name": "UpgradeWell", "colour": ["#4B2A9E", "#1E1250"], "keyline": "#FFF3B8",
            "corner": 1, "size": [0, 56, 0, 56], "pos": [0, WELL_C, 0.5, 0], "anchor": [0.5, 0.5], "z": 4,
            "noBevel": True, "children": [
                {**ico("IconTrainBig", 40, name="UpgradeIcon", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 5}]}
    gain = v43.icon_chip("UpgradeGain", "UpgradeGainText", "IconPower", ["+999.99Qi / REP", "+5 / REP"], "#166534",
                         px=14, h=28, keyline="#86EFAC")
    gain.update({"pos": [0, TEXT_X, 0, 58], "anchor": [0, 0], "z": 5})
    arrow = {"type": "frame", "name": "UpgradeArrow", "colour": ["#4ADE80", "#15803D"], "keyline": mp4.INK,
             "corner": 1, "size": [0, 34, 0, 34], "pos": [1, 6, 0, -10], "anchor": [1, 0], "z": 9,
             "overhang": True, "noBevel": True, "children": [
                 {**ico("IconArrow", 20, name="UpgradeArrowIcon", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5]), "z": 10}]}
    face = {"type": "panel", "name": "UpgradeFace", "colour": ["#FFE066", "#FF8F1F"], "keyline": mp4.INK, "depth": 0,
            "corner": 20, "size": [1, 0, 1, 0], "pos": [0, 0, 0, 0], "anchor": [0, 0], "z": 2,
            "pattern": {"name": "stripes", "colour": "#FFFFFF", "opacity": 0.12, "tile": 64},
            "children": [
                # the light behind the icon: kept INSIDE the card (a rotated image crossing a clip edge is not drawn)
                v42.fx("FxSunburst", 96, "UpgradeRays", tint="#FFFFFF", alpha=0.12, pos=[0, WELL_C, 0.5, 0],
                       anchor=[0.5, 0.5], z=3),
                v42.fx("FxGlow", 84, "UpgradeIconGlow", tint="#FFF6C2", alpha=0.3, pos=[0, WELL_C, 0.5, 0],
                       anchor=[0.5, 0.5], z=3),
                well,
                {**T("UpgradeName", None, TEXT_W, 18, font="display", align="left",
                     samples=["Iron Dumbbell", "Thunder Rod Lv3", "Celestial Orb Lv3"], pos=[0, TEXT_X, 0, 24],
                     anchor=[0, 0]), "z": 5},
                gain,
                mp4.sheen("UpgradeShine", angle=-24, opacity=0.55, bands=((0.46, 0.04), (0.5, 0.08)), corner=20, z=6),
                arrow,
            ]}
    ribbon = mp4.ribbon_tag("UpgradeRibbon", "UPGRADE READY!", colour="confirm", text_name="UpgradeRibbonText",
                            h=28, px=16)
    ribbon.update({"pos": [0.5, 0, 0, -14], "anchor": [0.5, 0], "z": 9})
    # the soft gold halo behind the card (breathes)
    halo = v42.fx("FxGlow", UP_H + 90, "UpgradeHalo", tint="#FFC83D", alpha=0.45, w=UP_W + 110,
                  pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5], z=1)
    return {**frame("UpgradeCard", UP_W, UP_H, [halo, face, ribbon], cls="TextButton", pos=[0, UP_LEFT, 0, UP_TOP],
                    anchor=[0, 0]), "z": 6, "visible": False, "overhang": True}


def training():
    spec = _base_training()
    spec["children"] = [k for k in spec["children"] if k.get("name") != "UpgradeReady"] + [upgrade_card()]
    return spec


def _base_training():
    for fn in v62.SCREENS:
        if getattr(fn, "__name__", "") == "training":
            return fn()
    raise AssertionError("screens_v62 has no training screen")


SCREENS = [training if getattr(fn, "__name__", "") == "training" else fn for fn in v62.SCREENS]
TEMPLATES = list(getattr(v62, "TEMPLATES", []))
