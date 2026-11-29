# Plan 21: mobile HUD pass, plot badge, gift UI v2, zone picker

Owner, 2026-11-29, after playing on a phone (screenshots, plus a reference game's HUD): the buttons are small;
Roblox's own top-left buttons (logo, chat, mic) cut into the SHOP button, the 2x TRAINING card and the Food Shop
window; the plot badge is huge from far away; gifting is a bare "GIFT A FRIEND" toggle. Wanted: a proper gift
screen, and a gear by the Power counter to choose the zone to throw at.

## 1. Why it happens (measured in code)

- Every ScreenGui is `IgnoreGuiInset` + `DeviceSafeInsets` with a 1280 x 720 canvas scaled to fit
  (`Ui/Screens.fit`). Roblox's top bar is about 58 screen px tall whatever the device, but on a phone in landscape
  the canvas scale is about 0.55, so the bar covers about 105 canvas px, and the left column starts at y 96.
- On touch, a page window grows to 94% x 90% of the screen, so its top edge also ends up under the top bar.
- The training card lives in the TrainingBar screen, whose canvas stays 16:9 and centred, so on a wide phone it sits
  far from the HUD's left column (the HUD's left edge follows the screen edge).
- The plot badge is a BillboardGui with a FIXED pixel size (260 x 172): a far plot gets the same pixels as a near
  one, so it looks bigger than the base it names.

## 2. What changes

### A. The top-bar safe zone (all screens)
`Screens.coreClear()`: the canvas rectangle Roblox's top-left buttons cover, from `GuiService.TopbarInset`
(their right edge and the bar's bottom), recomputed on every fit. Every screen keeps its top-left content clear of it:
- **HUD**: the left stack (SHOP / SQUAD / INDEX, food, Power, Yen, Luck) starts under the bar.
- **Pages**: a page window lays itself out in the room under the bar (the same mechanism as the guide's reserve).
- **2x TRAINING card**: placed from the HUD's real left column, under the bar.

### B. Bigger buttons on phones, not crowded
On touch screens shorter than 600 px, the HUD lays itself out in code:
- the menu buttons grow about 18% and the stat rows about 6%;
- the dead gap between INDEX and the food chip closes, so the stack still fits above the bottom edge (scales are
  reduced if a short screen would not fit);
- the right column grows the same, the hotbar and THROW about 12%, and THROW stays clear of the hotbar.

Desktop and tablets keep the approved layout.

### C. Plot badge
- Sized like a real sign: 18 studs across, shrinking with distance.
- Clamped between a readable minimum and a near maximum, so it is never larger than the base under it.
- Tapping a badge fades the screen and sets the player down at that base's entrance; tapping your own badge takes
  you home.
- Server: `ThrowPad("base", index)` (rate limited, the player's own or any owned plot). It releases the throw spot
  and stops training first.

### D. Gift UI v2 (`Gift` page, opened by GIFT A FRIEND)
- **Step 1, who.** Every other player in the server: avatar, display name, @username, a FRIEND tag for Roblox
  friends, and how many of the game passes they already own. A refresh when people join or leave, and an empty
  state that says so.
- **Step 2, what.** The chosen player in a header (avatar, names), then one card per giftable pass: its icon, name,
  what it gives, the live price this player pays, and OWNED (disabled) when the receiver has it. A DETAILS line
  expands what the pass does, and GIFT opens Roblox's dialog once the server's check says yes.
- **Server.** New remote `StoreGiftInfo`: the client asks about a user id, and the server answers with that
  player's owned passes and whether a gift is allowed at all (price levels). It is rate limited and grants nothing:
  the grant stays in ProcessReceipt.
- The receiver keeps the existing "giftReceived" celebration; the buyer sees "Gift sent to X".

### E. Zone picker (gear by the Power counter)
- A round gear button right after the Power number opens the `AimPicker` page.
- AUTO (the furthest zone in reach), then every zone:
  - number, name and the zone's colours;
  - its Power requirement;
  - its state: AIMED, IN REACH, NEEDS n POWER, or SEALED (rebirth n).
- Choosing a zone sets `ThrowController`'s aim (the same aim the stage arrows step) and saves it
  (`SettingSet("aim", n)`, kept in `profile.aim`).
- While an aim is set, a small chip on the gear shows its number.

## 3. Checks
- Gates (`python tools/gate.py`), the UI fit gate, and new specs for the server pieces.
- In Studio at phone sizes (Device Simulator) with a script that lists every visible GUI object overlapping
  `coreClear()`: it must find none. Captures of the HUD, a page, training, the badge from near and far, the gift
  flow and the picker, judged in the game.

## 4. Build log

2026-11-29, built and checked in Studio (iPhone 17 Pro in the Device Simulator, 750 x 381 viewport; desktop
1356 x 770). Not yet approved by the owner, not committed.

- `Ui/Screens`: `coreArea` and `layoutHud` (the phone HUD, UIScale `PhoneScale` on each piece). Page windows
  keep the bar's room free, and a page re-fits when it opens. A Studio-only `Players.LocalPlayer.UiTestOpen`
  BindableEvent opens a page by name, because the simulator's taps land off target.
  - Trap: `TopbarInset` is in SCREEN px, while `AbsolutePosition` counts from under the bar (an IgnoreGuiInset gui
    reports y -58), so add `GuiService:GetGuiInset()`.
  - Trap: a CLOSED page's ScreenGui reports a zero or stale box, so measure on the HUD's.
- Measured on the phone:
  - The left stack runs from screen y 62 to 366: buttons x1.18, stats x1.06. The right column is x1.18, the
    hotbar and THROW x1.12.
  - Every page window has its top at y 64 (the bar ends at 58). Store, Squad and Index are drawn about 0.92-0.95
    of their touch size to fit.
  - A scan of every visible GUI piece over Roblox's buttons found nothing on the hub, in training or on the
    throw spot.
  - Desktop is unchanged.
- `Pages/TrainingBar`: the 2x TRAINING card is placed from the HUD's real left column (7 px right of it, same
  top).
- Plot badge (`WorldUiController`):
  - Size: 18 studs across, clamped to 0.3-0.42 of the screen's height (110-180 px floor) and kept small far
    away. About 115 px wide on the phone at 50-180 studs; it was a fixed 260.
  - Tapping a badge goes to that base: `ThrowController:GoBase` fades the screen, and `ThrowPad("base", i)` /
    `ThrowService:SendToBase` moves the player. Checked: bases 3 and 1 worked; base 99 was refused.
- Zone picker:
  - The HUD gear (`HudController:_mountAimGear`, a clone of BtnSettings) opens `Pages/AimPicker`. Its badge
    shows the aimed zone.
  - `ThrowController:Aim()` / `SetAim()` and `SettingSet("aim")` save `profile.aim`. Checked: 0 and 9 were
    saved; 99 was refused.
- Gift:
  - `Pages/Gift` (the screens are in `tools/ui/screens_v62.py`, and build_ui imports it); the remote is
    `StoreGiftInfo`.
  - The Store's GIFT A FRIEND opens the Gift screen, and the old cycle-through-players toggle is gone.
  - Checked with a Studio-only switch (player attribute `TFAGiftSelf` = true / "items" lists yourself; the server
    refuses a self-gift): the rows, live prices and the refused state.
  - Not checked with a real second player: that needs a two-player test.

### Hotbar v6.2 (owner, 2026-11-29: "make these hotbar icons lil bigger", texts out of the box, rarity / mutation borders)

- Spec (`screens_v62.hud`): tiles stay 72 so the 16:9 gate's thumbstick rule holds. Inside each tile:
  - the money across the top (as wide as the outline);
  - the mutation / size / rarity tag across the bottom;
  - the key number at the bottom-left of the picture;
  - the "in hand" tick on the right edge.
- Size, from `Ui/Screens.layoutHud` at runtime:
  - The bar grows up to 1.3x on a phone and 1.15x with a mouse.
  - On touch, the bar's left edge stays right of 27% of the screen (`BAR_SHARE` 0.46).
  - THROW grows at most 1.15x and stays clear of the bar.
- `HeroBarController`:
  - The money and the tag are TextScaled in their boxes. This is set on every render, because something at start-up
    reset TextScaled; its cause was not found.
  - THE TILE RIM: a `TierRim` UIStroke (inner, 4 px) with a turning gradient. A mutation's own colours win
    (Golden, Flame, Lightning, Galaxy); otherwise the rarity's tier colours from Rare up.
  - From Legendary up and on every mutation, a light sweeps the tile every 3.2 s; tiles run one after another
    (`UiFx.makeShine` / `sweep`). The rims turn on UiFx's loop, key "hotbar".
- Checked in Studio:
  - Galaxy S25 Ultra: bar 1.30x, tiles 43 px (were 33), clear of the stats column.
  - Desktop 1356 x 770: 1.15x.
  - Every money and tag label is inside its tile.
