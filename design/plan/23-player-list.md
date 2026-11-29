# Plan 23: the Tab player list (owner, 2026-11-29)

Owner: "make a professional leaderboard, the one that appears after we press Tab, where we can see players and
their details ... advanced layouts, styling, ranking ... it should update real data ... research how similar games
make theirs."

## Research (2026-11-29)

What the default list and the popular custom ones do, and what players ask for:

- Roblox's own list (CoreGui) cannot be styled, so games that want more turn it off and build their own
  (`SetCoreGuiEnabled(PlayerList, false)`; this game already does). Its strengths to keep: Tab toggles it, the
  local player is easy to find, friends / Premium / verified / game-owner marks, a click opens a player's
  actions (friend, inspect, block).
- Popular custom lists (Docket, PlayersListPlus, the "Vanilla" replica, Phantom Forces / Arsenal style boards)
  add: group or role icons, custom name colours, a smooth pop on Tab, extra action buttons, stat columns.
- Simulator and tycoon hits (Pet Simulator 99, Steal a Brainrot, Grow a Garden, Bee Swarm) rank a server by its
  money stat, show abbreviated numbers (1.2M, 3.4B), rebirths beside the name, and make the top three stand out.
- Shooter scoreboards (Arsenal, BedWars, Phantom Forces) are a centred window while Tab is pressed: a rank
  column, avatars, the sort column highlighted, the player's own row lit, columns you can sort.
- What players complain about: lists that are too big for the screen and lists that hide your OWN numbers.
  A custom list cannot offer Roblox's Report button: the Esc menu still does that, so PROFILE opens Roblox's
  inspect menu instead.

## What this list has

- Tab (or the PLAYERS chip in Roblox's top bar, for touch and gamepad) opens a centred window; Tab, Esc, the
  close button or a tap outside closes it. It never opens over a page or under the loading screen.
- RANK BY tabs: Income / Yen / Power / Rebirths / Caught. Rows move to their new place when the ranking changes,
  with a green or red arrow. Gold, silver and bronze medals for the top three; a bar under each value shows it
  against the leader's.
- A row: medal, avatar headshot, display name + badges (YOU, OWNER, FRIEND, PREMIUM, SUPPORTER = owns a pass,
  GLOBAL TOP 10), rebirths, the ranked value. The player's own row is lit gold. Open slots show the room left
  (servers hold 5) and an INVITE button asks Roblox's invite dialog.
- The PROFILE card (right side; on a short screen it replaces the list, with a BACK button): avatar bust, rank
  in this server, global top-10 places (from the Hall of Legends boards), twelve stat tiles (yen, income, power,
  rebirths, best world, caught, index, on base, time played, in this server, ...), the rarest catch in its
  rarity's colour, and VISIT BASE / ADD FRIEND / PROFILE.

## Data

`RosterService` (server) writes each player's public numbers as Player attributes once a second, only when they
change (`TFA_Yen`, `TFA_Income`, `TFA_Power`, `TFA_Rebirth`, `TFA_Zone`, `TFA_Caught`, `TFA_Index`, `TFA_OnBase`,
`TFA_RareId`, `TFA_RareIn`, `TFA_Played`, `TFA_Joined`, `TFA_Passes`; v2 keeps only Yen, Income, Power, Rebirth, Zone, Caught, Joined). Nothing private. The client
(`Controllers/PlayerListController`) reads them, the plots (which base is whose) and the global boards.

## v2: the left drawer (owner, 2026-11-30)

The owner turned the centred window down: "the leaderboard which acts like a slider, left hand side ... only with
necessary stuff ... the contents should be properly placed". v2 is a 360-wide glass drawer that slides in from the left
under Roblox's top bar (Tab / the top-bar chip / Esc / its X), not modal.

- Header: PLAYERS, a live dot with "n / 5 IN SERVER", close.
- RANK BY: Income / Yen / Rebirths / Caught (Power moved into the details).
- Rows (56 tall): medal, avatar, name, one short line (R<rebirths> · World <n> · YOU / FRIEND / OWNER), the ranked
  value (scaled to fit its box), a slim bar against the leader. Rank changes glide with an up / down arrow.
- A tap OPENS the row in place: six tiles (yen, per second, power, rebirths, best world, caught) and VISIT BASE /
  ADD FRIEND / PROFILE. The global top-10 places, account age, passes, time played and the rarest catch are gone
  (not necessary in a list).
- Open slots, then INVITE FRIENDS at the foot. The list scrolls when the screen is too short.
- Nothing can spill: every box clips, every changing number is TextScaled inside a fixed box.

## v3: right-side drawer in the game's own look (owner, 2026-11-30)

Owner on v2: put it on the RIGHT ("slide from right like every other game"); it "doesn't match the theme", "low
effort", "boxes are not fitting ... not structured, aligned, arranged ... overlapping". Think like a UI/UX designer.

What went wrong in v1/v2 (my mistakes, so they are not repeated): a palette and fonts of my own (Gotham at 9-12 px)
instead of the game's design system; outlines drawn OUTSIDE their boxes (a Border UIStroke sits outside the frame);
captions crammed under values; nothing measured in the game, only looked at.

Rules v3 is built to (research: the game's own system in `tools/ui/mp4.py` + `design/ui/theme.json` and the built
pages, e.g. `src/ui/LuckDetails.model.json`; the 8-point spacing practice, Material / Atlassian / UCLA design systems;
Roblox's adaptive-design guide and DevForum UI threads):
- THE GAME'S LOOK: Luckiest Guy for all text, an ink outline on every text (Contextual) with a small top nudge and the
  white-to-grey TextShade; window face = navy gradient #181B4C -> #2C3280, 4 px ink outline, a faint dot pattern; a
  coloured header band with a sheen and stripes; buttons = coloured face + darker lip + gloss + 3 px ink outline +
  white inner bevel; rows = #232870 cards with a 3 px ink outline and a #3A4196 inner bevel; medal colours are the
  game's own (gold #FFC93C, silver #C9D3E3, bronze #E8893A).
- EVERY BOX INSIDE ITS CELL: each card / button is a transparent CELL with its FACE inset by the outline width (the
  game's Cell -> Face pattern), so no outline leaves its box.
- ONE SPACING SCALE: 4 inside components, 8-10 between them; one 10 px margin line that every block aligns to.
- FIXED COLUMNS: rank, avatar, name block, value column are at the same x in every row; numbers right-aligned in one
  column with the stat's icon at its left; no caption words (the tab and icon say what the number is).
- TYPE: content text 16-28 at 1280 x 720 (game minimum 16; only tile captions go to 13), every changing value
  TextScaled with a cap, so a long number shrinks instead of spilling.
- PLACE: it slides in from the RIGHT edge, under the top bar, and stops just LEFT of the HUD's right button column
  (it slides out from behind it), so it covers none of the HUD's buttons.
- MEASURED, NOT EYEBALLED: `tools/studio/playerlist_fit_check.luau` (client datamodel of a play session) opens the
  drawer, opens a row, steps every tab and checks every visible element: text fits (TextFits / TextBounds), each box
  with its outline inside its clipping parent, no two content siblings overlap. It must report 0 problems.

v3 as built (2026-11-30): 420 x up to ~430 canvas px; header band (icon, PLAYERS, count chip, close), RANK BY tabs
(INCOME / YEN / REBIRTH / CAUGHT), rows 60 (rank medal | avatar | name + rebirth / world chips | icon hugging the
right-aligned value), a row opens to 222 (six tiles + three buttons); open places are 50-tall cards with their own
INVITE (the bottom INVITE bar was dropped so all five places fit beside the right column without scrolling).
DisplayOrder 17. The fit check found and drove out, in order: a world tile caption shrunk to 8.5 px, the HUD's prompt
card and the guide box drawn over the drawer (fixed by the layer order and the foot limit), the guide's pointer over
it, and a value icon far from its number. Result: 0 problems on desktop (1356 x 801) and on an iPhone 17 Pro
(750 x 381), every state (closed rows, a row opened, all four tabs). On a phone the right column and the jump button
end at the same height, so the drawer keeps a scrolling list there (two rows in view).
