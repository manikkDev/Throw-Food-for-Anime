"""UI v6.2 (plan 21, design/plan/21-mobile-hud-gift-aim.md, owner 2026-11-29), on top of screens_v61:

  AimPicker  NEW page: THROW TARGET. Opened by the gear the HUD puts beside the Power number (HudController
             clones BtnSettings into PowerCounter as AimGear). One row per choice in AimRows:
               AimRowTemplate  ThumbWell (the zone's picture, AUTO's throw icon), ZoneChip ("ZONE 3" / "AUTO"),
                               ZoneName, ZoneNeed ("IN REACH", "NEEDS 1.2K POWER", "SEALED: REBIRTH 2", or
                               AUTO's "As far as your Power reaches"), AimSelect (AIM / AIMED / LOCKED).
             AimHead: the player's Power (AimPower) and how far it reaches (AimReach). AimNote under the list.

  Gift       NEW page: GIFT A FRIEND (the Store's GIFT A FRIEND opens it; owner: "a proper gift UI ... with proper
             details and information about the players available and the gamepasses"). Two views in one window:
               PickView   "Who do you want to gift?": GiftPlayerTemplate rows in PlayerRows (Avatar in a gold ring,
                          DisplayName, UserName "@name", FriendTag, OwnsLine "Owns 2 of 6 passes", PickButton
                          GIFT). NoPlayers is the empty state.
               ItemView   BackButton, the receiver (TargetAvatar, TargetName, TargetStatus: the server's price
                          check), then GiftItemTemplate rows in GiftItems (ItemIcon in a well, ItemName, ItemDesc
                          on two lines, OwnedTag, GiftBuy with the live price in GiftPrice).
"""

from __future__ import annotations

import mangapop as mp
import mp4
import screens_v61 as v61
from mangapop import col, frame, ico, sample
from mp3 import vscroll
from mp4 import T, vbtn, window
from screens import page

# =================================================================== AimPicker

AIM_W, AIM_ROW_H = 700, 78


def aim_row_template(name="AimRowTemplate", zone="ZONE 3", title="Grand Line", need="IN REACH", aimed=False):
    well = {"type": "panel", "name": "ThumbWell", "colour": ["#141846", "#0E1136"], "depth": 0, "corner": 12,
            "keyline": "#3A4196", "size": [0, 112, 0, 62], "pos": [0, 8, 0.5, 0], "anchor": [0, 0.5],
            "children": [ico("IconThrowBig", 44, name="Thumb", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5])]}
    chip = mp4.chip("ZoneChip", "ZoneChipText", ["ZONE 17", "AUTO"], "violet", px=16, h=26,
                    pos=[0, 134, 0, 8], anchor=[0, 0])
    kids = [
        well,
        chip,
        T("ZoneName", None, 330, 24, font="display", align="left", samples=[title, "Planet of the Gods"],
          pos=[0, 134, 0, 42], anchor=[0, 0]),
        T("ZoneNeed", None, 250, 16, colour="soft", align="left",
          samples=[need, "SEALED: REBIRTH 10", "As far as your Power reaches"], pos=[0, 248, 0, 10], anchor=[0, 0]),
        vbtn("AimSelect", "confirm", "S", samples=["AIMED", "AIM", "LOCKED"], text_name="AimSelectText", w=124,
             pos=[1, -12, 0.5, 0], anchor=[1, 0.5], z=3),
    ]
    tint = ["#3A2E8C", "#2A2270"] if aimed else ["#2A3088", "#232870"]
    return {"type": "panel", "name": name, "colour": tint, "paintable": True, "depth": 0,
            "keyline": "#3A4196", "corner": 14, "size": [0, AIM_W, 0, AIM_ROW_H], "children": kids}


def aim_picker():
    data = [("AUTO", "Furthest zone", "As far as your Power reaches", True),
            ("ZONE 1", "Hidden Leaf Village", "IN REACH", False),
            ("ZONE 2", "Demon Slayer Corps", "IN REACH", False),
            ("ZONE 3", "Grand Line", "NEEDS 1.2K POWER", False)]
    rows = [sample(aim_row_template(zone=a, title=b, need=c, aimed=d), i + 1) for i, (a, b, c, d) in enumerate(data)]
    head = frame("AimHead", AIM_W, 34, [
        T("AimPower", None, 340, 24, font="display", align="left", colour="power",
          samples=["POWER 245", "POWER 999.9M"], pos=[0, 4, 0.5, 0], anchor=[0, 0.5]),
        T("AimReach", None, 340, 20, font="display", align="right", colour="soft",
          samples=["REACHES ZONE 2", "REACHES ZONE 17"], pos=[1, -4, 0.5, 0], anchor=[1, 0.5]),
    ], pos=[0.5, 0, 0, 0], anchor=[0.5, 0])
    lines = vscroll("AimRows", AIM_W + 20, 372, rows, col(8, "start"), pad=6, pos=[0.5, 0, 0, 42], anchor=[0.5, 0])
    note = T("AimNote", None, AIM_W, 16, colour="soft", align="center",
             samples=["Deeper zones hold rarer heroes. AUTO always throws as far as you can."],
             pos=[0.5, 0, 0, 422], anchor=[0.5, 0])
    return page("AimPicker", window("THROW TARGET", AIM_W + 40, 446, [head, lines, note], colour="violet",
                                    icon="IconThrowBig"), displayOrder=12)


# =================================================================== Gift

GIFT_W, GIFT_H = 940, 470
PLAYER_H, ITEM_H = 96, 112


def avatar(name, side):
    """A round avatar picture (the client writes an rbxthumb headshot) inside a gold ring."""
    return {"type": "panel", "name": f"{name}Well", "colour": ["#20256A", "#141846"], "depth": 0,
            "corner": side // 2, "keyline": "#FFC93C", "size": [0, side, 0, side], "children": [
                ico("IconSquadBig", side - 10, name=name, pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5])]}


def gift_player_template(name="GiftPlayerTemplate", display="NavyaPindari", user="@Navya64793", owns="Owns 1 of 6",
                         friend=True):
    well = avatar("Avatar", 72)
    well.update({"pos": [0, 12, 0.5, 0], "anchor": [0, 0.5]})
    tag = mp4.chip("FriendTag", "FriendText", ["FRIEND"], "confirm", px=14, h=24, pos=[0, 100, 0, 68],
                   anchor=[0, 0], **({} if friend else {"visible": False}))
    kids = [
        well,
        T("DisplayName", None, 440, 26, font="display", align="left", samples=[display, "SuperLongDisplayName20"],
          pos=[0, 100, 0, 6], anchor=[0, 0]),
        T("UserName", None, 300, 18, colour="soft", align="left", samples=[user, "@averyveryverylongname"],
          pos=[0, 100, 0, 42], anchor=[0, 0]),
        tag,
        T("OwnsLine", None, 220, 16, colour="soft", align="left", samples=[owns, "Has every pass"],
          pos=[0, 192, 0, 70], anchor=[0, 0]),
        vbtn("PickButton", "info", "M", icon="IconGift", text="GIFT", w=156, pos=[1, -14, 0.5, 0],
             anchor=[1, 0.5], z=3),
    ]
    return {"type": "panel", "name": name, "colour": ["#2A3088", "#232870"], "paintable": True, "depth": 0,
            "keyline": "#3A4196", "corner": 16, "size": [0, GIFT_W - 20, 0, PLAYER_H], "children": kids}


def gift_item_template(name="GiftItemTemplate", title="2x Yen", desc="Every hero earns double Yen, forever.",
                       price="99", owned=False):
    well = {"type": "panel", "name": "ItemWell", "colour": ["#FFD86B", "#F59E1B"], "depth": 0, "corner": 18,
            "keyline": "#FFFFFF", "size": [0, 88, 0, 88], "pos": [0, 12, 0.5, 0], "anchor": [0, 0.5],
            "children": [ico("IconYenBig", 66, name="ItemIcon", pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5])]}
    owned_tag = mp4.chip("OwnedTag", "OwnedText", ["THEY OWN IT"], "slate", px=14, h=24, pos=[1, -204, 0, 10],
                         anchor=[1, 0], **({} if owned else {"visible": False}))
    kids = [
        well,
        T("ItemName", None, 440, 26, font="display", align="left", samples=[title, "Lucky Aura (forever)"],
          pos=[0, 116, 0, 38], anchor=[0, 1]),
        owned_tag,
        T("ItemDesc", None, 500, 17, colour="soft", align="left", lines=2,
          samples=[desc, "Your heroes earn twice the Yen. Stacks with every other boost you have."],
          pos=[0, 116, 0, 46], anchor=[0, 0]),
        vbtn("GiftBuy", "confirm", "M", icon="IconRobuxBig", samples=["9,999", "OWNED", price], text_name="GiftPrice",
             w=176, pos=[1, -14, 0.5, 0], anchor=[1, 0.5], z=3),
    ]
    return {"type": "panel", "name": name, "colour": ["#2A3088", "#232870"], "paintable": True, "depth": 0,
            "keyline": "#3A4196", "corner": 16, "size": [0, GIFT_W - 20, 0, ITEM_H], "children": kids}


def gift():
    # --- the players
    people = [("NavyaPindari", "@Navya64793", "Owns 1 of 6", True), ("pro_isW", "@sybxhkhd", "Owns 0 of 6", False)]
    prow = [sample(gift_player_template(display=a, user=b, owns=c, friend=d), i + 1) for i, (a, b, c, d) in
            enumerate(people)]
    pick = frame("PickView", GIFT_W, GIFT_H, [
        T("PickTitle", "WHO DO YOU WANT TO GIFT?", GIFT_W, 26, font="display", pos=[0.5, 0, 0, 0], anchor=[0.5, 0]),
        vscroll("PlayerRows", GIFT_W, GIFT_H - 46, prow, col(10, "start"), pad=6, pos=[0.5, 0, 0, 44],
                anchor=[0.5, 0]),
        T("NoPlayers", None, GIFT_W - 120, 22, colour="soft", lines=2,
          samples=["Nobody else is in this server yet. Invite a friend and gift them a pass!"],
          pos=[0.5, 0, 0.5, 0], anchor=[0.5, 0.5], visible=False, overhang=True),
    ], pos=[0.5, 0, 0, 0], anchor=[0.5, 0])
    # --- the passes for the chosen player
    items = [("2x Yen", "Every hero earns double Yen, forever.", "99", False),
             ("VIP", "x1.5 Yen, a VIP tag and a gold name.", "219", True),
             ("Auto Throw", "Throws for you while you are on the spot.", "149", False)]
    irow = [sample(gift_item_template(title=a, desc=b, price=c, owned=d), i + 1) for i, (a, b, c, d) in
            enumerate(items)]
    target = avatar("TargetAvatar", 56)
    target.update({"pos": [0, 140, 0, 0], "anchor": [0, 0]})
    item_view = frame("ItemView", GIFT_W, GIFT_H, [
        vbtn("BackButton", "slate", "S", icon="IconArrow", text="BACK", pos=[0, 0, 0, 4], anchor=[0, 0], z=3),
        target,
        T("TargetName", None, 560, 26, font="display", align="left",
          samples=["Gift to NavyaPindari", "Gift to SuperLongDisplayName20"], pos=[0, 210, 0, 0], anchor=[0, 0]),
        T("TargetStatus", None, 640, 16, colour="soft", align="left",
          samples=["Checking prices...", "Gifts allowed: the price is the one Roblox shows you"],
          pos=[0, 210, 0, 38], anchor=[0, 0]),
        vscroll("GiftItems", GIFT_W, GIFT_H - 70, irow, col(10, "start"), pad=6, pos=[0.5, 0, 0, 68],
                anchor=[0.5, 0]),
    ], pos=[0.5, 0, 0, 0], anchor=[0.5, 0], visible=False, mockHide=True, overhang=True)
    return page("Gift", window("GIFT A FRIEND", GIFT_W, GIFT_H, [pick, item_view], colour="pink",
                               icon="IconGiftBig"), displayOrder=13)


# =================================================================== HUD: the hotbar, v6.2

def hud():
    """(owner, 2026-11-29, a capture of the hotbar: "make these hotbar icons lil bigger and also make sure the texts
    don't go out of the box, both the money and below") The income sits INSIDE the tile's top (it was a label 10 px
    wider than the tile, on its edge), the key and the tag share the bottom inside it, the hero between them; the
    client sets both labels to TextScaled under their caps, so a long "$230Qa/s" or "LIGHTNING" shrinks instead of
    spilling. The tiles stay 72 here: at 16:9 the bar may not reach the thumbstick zone (left 30%); Ui/Screens grows
    the bar at runtime as far as the screen's width allows (a wide phone, a desktop). The rarity / mutation rim is
    the client's (HeroBarController)."""
    from screens_v4 import find
    import screens_v56 as v56
    spec = v61.hud()
    root = {"children": spec["children"]}
    tile_side = v56.TILE
    for i in range(1, v56.TILES + 1):
        t = find(root, f"HeroTile{i}")
        # the money across the top, the mutation / rarity across the bottom, the hero between
        find(t, "Thumb").update({"size": [1, -10, 1, -37], "pos": [0.5, 0, 1, -17], "anchor": [0.5, 1]})
        earn = find(t, "Earn")
        # as wide as the tile's outline (the face is inset by its stroke): the longest "999.9Qi/s" stays legible
        earn.update({"size": [1, 6, 0, 18], "pos": [0.5, 0, 0, 1], "anchor": [0.5, 0], "overhang": True})
        tag = find(t, "Tag")
        tag.update({"size": [1, -6, 0, 15], "pos": [0.5, 0, 1, -2], "anchor": [0.5, 1], "align": "center"})
        tag.pop("overhang", None)
        # the key a small number at the bottom-left of the picture, just over the tag (the reference's place);
        # the "in hand" tick on the tile's right edge, off the money line
        key = find(t, "Key")
        key.update({"size": [0, 16, 0, 18], "pos": [0, 5, 1, -16], "anchor": [0, 1], "overhang": True})
        find(t, "OnPlot").update({"pos": [1, 7, 0.5, 0], "anchor": [1, 0.5]})
    return spec

SCREENS = [*[hud if getattr(fn, "__name__", "") == "hud" else fn for fn in v61.SCREENS], aim_picker, gift]
TEMPLATES = list(getattr(v61, "TEMPLATES", [])) + [
    (aim_row_template, "AimPicker"),
    (gift_player_template, "Gift"),
    (gift_item_template, "Gift"),
]
