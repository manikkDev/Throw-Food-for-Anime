# Plan 15: the hub's districts, v2

**Status: APPROVED (D1-D7 as recommended, 2026-11-28). Step 0, step 1 (Sanctuary) and step 2 (Rankings) owner-approved (tag hub-sanctuary-rankings = place version 1058); step 3 (Rewards) and StationTag v2 owner-approved (tag hub-rewards-tags = place version 1066); the Hall of Legends (5.4) waits for the owner's go (section 11). After approval: ONE district at a
time, each ending with the owner's look in the game before the next starts.**

The owner's verdict on the hub plaza (in-game screenshots, 2026-11-28):

| District | Verdict | This plan |
|---|---|---|
| Ramen Alley (food shop) | "looks good" | **polish** in place: materials, lanterns, seating, the new tag |
| Sanctuary (summon shrine) | "looks so bad": pavilion, pylons and magic circle cartoony, low effort | **rebuild** as a real Shinto shrine precinct: torii, approach, worship hall, the summon altar, the six summon heroes on display |
| Wish dragon behind the shrine | remove it | **archive** to `ServerStorage.MapArchive` (never delete) |
| Rankings | boards too high, text unreadable; podium, carpet, searchlights, torii lame | **rebuild**: three roofed notice boards (kosatsu) at eye level in an arc, a new landscape board UI with 2x larger text, the #1 players as statues |
| Rewards (daily chest, gifts, hero index) | cartoony props, poor placement, lame tags and icons | **rebuild** round a white treasure storehouse (kura): a coin chest at its doors, a lottery-drum stall for the gifts, an ema plaque wall for the index |
| Hall of Legends (squad booth) | "looks ass", no detailing | **rebuild**: a proper temple hall front, the six statues on matched plinths along a stone path, the squad booth as a shrine office counter (juyosho) |
| Everything | "placed not here and there", "real decoration, not tea-break work" | one hub language (materials, palette, proportions), one station tag system, measured layouts, every result judged in the game |

## 1. What is there today (measured in the place, 2026-11-28)

All numbers are world studs, read from the place (Server datamodel of a running play test, read-only). The
plaza's ground is y -1, the district decks' tops y -0.6. The back (lobby) wall's inner face is z -84. The
plaza's walk runs z -18..28 in front of the districts; the bases start at z 28; `HubSpawn` is at (0, 0, -2) and
faces -Z, at the shrine. A standing R15 player's head is about 4.9 studs above their feet (measured on the
play-test character): eye level is about y 4.3 on a deck.

| District | Folder | Deck (x, z) | Pieces |
|---|---|---|---|
| Ramen Alley | `Hub.Districts.RamenAlley` (299 instances) | x -240..-144, z -66..-18 (`HubV2.RamenDeck`) | gateway z -17, noodle shop (-192, -55), sweet shop (-225, -51), market stall (-161, -52), vending row (-150, -63), the yatai (-192, -32) |
| Rankings | `Hub.Districts.Rankings` (106) | x -138..-54, z -72..-28 (`RankingsDeck`, `RankingsStage` z -72..-62) | gateway z -27; boards `Hub.BoardCaught` (-120), `BoardYen` (-96), `BoardRarest` (-72) at z -66.2, each **10 x 13 studs, centre y 13** (bottom 6.5, top 19.5); trophy on the middle frame at y 28.5 |
| Sanctuary | `Hub.Sanctuary` (200) | dais d 50 round (0, -28): z -53..-3 | pavilion 30 x 30 x 30, 4 pylons (+-26, -8), (+-36, -48), braziers (+-38, -62), circle + hexagram + 12 runes + motes; prompt anchor `Hub.Shrine` (0, 6.2, -28) |
| Wish dragon | `HubV2.WishDragon` (2 instances: one big mesh) | x -28..33, z -96..-36, 46 tall, tail into the back wall | |
| Rewards | `Hub.Districts.Rewards` (260) | x 54..138, z -72..-28 (`RewardsDeck`, `RewardsStage`) | gateway z -27; chest (76, -48), gift stack (116, -48), index shrine board (96, -68), star balls (68 / 124, -66) |
| Hall of Legends | `Hub.Districts.HallOfLegends` (186) | x 144..240, z -66..-18 (`LegendsDeck`) | gateway z -17; `HallFront` 84 wide at z -74; `HeroRegistry` (192, -35); `HubV2.CursedShrine` (192, -58) 33 x 26 x 32; six `HubV2.Statue_*` (10 to 13 tall) |
| Loose props round the shrine | `Hub.Plaza`, `Hub.Dressing` | | gongs (+-44, -74) and (38, -77), war banners (+-41, -12), lion statues (+-51, 7), two lantern strings and a stone lantern at z -80 |

Station anchors (the runtime finds these by NAME; their prompts carry `Action`):

| Anchor | Where | Prompt (`Action`, range) | Opens |
|---|---|---|---|
| `Hub.FoodCart` | (-192, 4.4, -33) | food, 14 | FoodShop |
| `Hub.SellBooth` | (192, 4.4, -33) | squad, 14 | Squad |
| `Hub.DailyChest` | (76, 4.3, -48) | daily, 12 | DailyRewards |
| `Hub.GiftBox` | (116, 4.3, -48) | gift, 12 | PlaytimeGifts |
| `Hub.IndexBoard` | (96, 4.4, -66) | index, 12 | HeroIndex |
| `Hub.Shrine` | (0, 6.2, -28) | summon, 16 | Store (the six Summon heroes are Robux) |
| `Hub.BoardYen` / `BoardCaught` / `BoardRarest` | above | none | `WorldUiController` mounts `Leaderboard` on the face the old `Board` SurfaceGui used; `LeaderboardService` writes the data |

Every anchor's floating title is a `BillboardGui` named `Title` made by the builders: a pill 15 x 3.6 studs with an
EMOJI icon (🍜 🛡️ 🎁 🎉 📖), at heights 12, 17, 17, 18, 18 and 28 over their anchors. That is the "lame tags and
icons" the owner sees: emoji (drawn by the platform's emoji font, not the game's icon family), six different heights,
and duplicated words (the HERO INDEX pill floats over a board that says HERO INDEX).

**Why the leaderboards cannot be read** (measured): the board canvas is 800 x 1000 px on a 10 x 13 stud face; a row's
name and score are capped at 28 px (`SizeCap`), so a glyph is 28 / 1000 x 13 = **0.36 studs** tall, its capitals about
0.26. From 20 studs that is about 10 px of capital on a 1080p screen, less on a phone, and the board's middle is
9 studs above the player's eye, so the camera looks up at it at a slant. Empty rows are hidden, so a quiet server
shows a near-black board (the owner's screenshot).

**Looked at in the game** (2026-11-28, a running play test, ClockTime 13.2, HUD hidden for the shot; camera 5 over
the ground, i.e. player eye level, except the overview):

![the hub from above](img/15-now-overview.jpg)

| District | Capture | What the picture shows |
|---|---|---|
| Sanctuary | ![](img/15-now-sanctuary.jpg) | From the spawn walk: the pavilion's flat yellow roof underside and yellow trim on every edge, a lavender pedestal, a toy-like neon circle; the dragon fills the pavilion's opening; the pylons are banded boxes; behind it all, the bare back wall. The left leaderboard and the gong are in the same frame: nothing separates the districts. |
| Rankings | ![](img/15-now-rankings.jpg) | From 30 studs on the stage: the board faces are navy, the content fills the top fifth; two rows, unreadable; yellow plastic frames with cyan Neon strips; a yellow slab stage in the foreground. The torii's sign and searchlights cut across the view from the walk. |
| Rewards | ![](img/15-now-rewards.jpg) | A lantern string hangs at eye level IN FRONT of the stations: a lantern hides the DAILY CHEST tag; the three tags sit at three heights; pastel Neon lanterns bloom; the gifts are pastel boxes; the index is a neon grid of "?" cards under its own HERO INDEX tag AND sign; two coloured light beams. |
| Hall of Legends | ![](img/15-now-legends.jpg) | The squad booth is a neon box with three empty neon frames under a neon sign under the MY SQUAD pill; statues on unmatched yellow-rimmed slabs, scattered; the hall front behind is a thin strip of parts against the wall. |
| Ramen Alley | ![](img/15-now-ramen.jpg) | Reads best (real store models: sweet shop, market stall), but pale yellow Neon lanterns bloom white, a lantern string crosses in front of the yatai at eye level, the stools are plain red cylinders, and the FOOD SHOP pill sits on top of the HOT RAMEN sign (two signs saying one thing). |

Common faults: yellow trim and Neon everywhere (bloom washes it out at max graphics), SmoothPlastic on everything,
lantern strings at eye level crossing the stations, 30-stud torii gateways in front of every district that frame the
view from the walk with their pillars, tags at random heights doubling the signs, and the bare back wall as every
district's backdrop.

Constraints the rebuild must keep (found in the code):
- `lobby_wall.luau` asserts `Hub.Districts.<RamenAlley|HallOfLegends|Rewards|Rankings>` exist and shifts each by
  `s.dx - ShiftX`: the new folders keep those names and carry `ShiftX` = 90 / -90 / -14 / 14, so a rerun is a no-op.
- `hub_forward.luau`, `hub_forward2.luau`, `hub_forward3.luau` move every `Hub` child (recursing into folders) whose
  `HubZAt` / `HubZAt2` / `HubZAt3` does not equal its z: every new top-level piece is stamped with all three = its z.
- `plaza_districts.luau` DESTROYS `Hub.Districts` and rebuilds all four at the 2026-11-22 positions; `sanctuary.luau`
  rebuilds `Hub.Sanctuary` at the old centre (0, -100). Once a district is rebuilt, rerunning either would wreck the
  hub: both go to `tools/studio/retired/` with a "do NOT run" head before the first build.
- `finale.luau` takes its gold dragon from `StoreAssets.HubV2.WishDragon`, not from the hub: archiving the hub's
  dragon does not touch the finale.
- Nothing in `src/` refers to `Districts`, `Sanctuary` or `WishDragon`; prompts are found by `Action`, boards by the
  anchor names. Ramen's `FoodCart` and every other anchor keep name, prompt and attributes; only their CFrame moves.

## 2. Research

A web research pass on 2026-11-28 (the fandom wikis refused automated reading, so some placements come from search
snippets and are marked). **No source publishes the sizes or heights of the reference games' stations**: the numbers
in this plan come from Roblox's documentation, real Japanese buildings and sightline arithmetic. They can be checked
against frames of the reference games' walkthrough videos if the owner wants that.

**How the genre stages its hub stations**
- Summon areas are STAGES with the current units on show: Anime Vanguards has a screen over its summon area with the
  three Mythic units of the hour, and E opens the odds [droidgamers, allthings.how]. Anime Defenders shows its secret
  units as silhouettes on the banner [gamezebo]. In Anime Last Stand the summon area is marked from the spawn by huge
  coloured words, and its stations stand as a row of named attendants [itemlevel.net; alsroblox wiki snippet].
- Shops are told apart by ONE colour and ONE landmark, for example Grow a Garden's gear shop is "the only one with a
  green roof" and Steal a Brainrot's coin shop has a blue-and-white awning under a big sign. Each also has a NAMED
  attendant at the counter: Grow a Garden's Sam, Eloise and Raphael; Blox Fruits' dealer in a glowing ring
  [esports.gg, sportskeeda, techwiser].
- Leaderboards: few in the world, the rest in a menu. Bee Swarm shows 18 of its 64 in the world, each next to what it
  ranks [bee-swarm wiki snippet]. Pet Simulator 99 keeps shop, rewards, index and boards in one spawn hub [bloxodes].
- DevForum advice (opinion, not data): every shop near spawn; small lobbies feel full; shop buildings visible to all.

**Readable world UI on Roblox** (Creator Hub docs + DevForum)
- BillboardGui: the Scale part of `Size` is studs, so it shrinks with distance; the Offset part is pixels, constant on
  screen. Labels that must stay readable use Offset, and units are never mixed. Set `MaxDistance`. `AlwaysOnTop`
  draws over everything and ignores light (and in this game it did not draw at all in play: keep it off).
- SurfaceGui: text stops growing at 100 px, so big board text needs a lower PixelsPerStud instead. `LightInfluence` 0
  keeps a board's designed colours; outline the top rows' text. Text of 20 px and up stays readable on phones. Use few
  fonts and few sizes (a font atlas overflow flickers on mobile). TextScaled costs about 10x the layout work.
- Camera: vertical FOV 70. A stud at distance d covers about 771 / d px on a 1080-px screen, 514 / d on a 720-px
  phone. A 14-px capital needs about 0.018 d studs on a desktop, 0.027 d on a phone. So from 25 to 35 studs a row's
  text should be **0.8 to 1 stud** and a title 2.5 to 3. Keeping the look-up under about 20 degrees at 25 studs puts a
  board's top at most about 15 over the floor, its centre at 8 to 10 and its bottom at 3 to 4. **Today's boards are
  centred 14 over the ground with 0.36-stud text: both numbers are wrong by about 2x.**
- Environment art curriculum: modular pieces on a grid with sensible pivots; roofs in stacked layers (ceiling, roof,
  overhang, trim); a different floor inside and outside; colour-coded zones; SurfaceLights on walls and SpotLights
  over doorways; Neon only paired with a real light; slow dust motes. `Lighting.Technology` gives way to
  `LightingStyle`. Bloom acts like Neon on everything above its threshold, which is why pale Neon goes white here.

**Japanese architecture (the look)**
- A shrine is a SEQUENCE, in this order:
  - the torii and the sando approach;
  - the purification basin (temizuya);
  - the komainu pair (one mouth open, one closed) and the stone lanterns;
  - the worship hall (haiden), the offering hall, the closed main hall and its fence (tamagaki).
  Ema racks and a sacred tree wrapped in rope stand in the grounds. Halls are measured in bays (ken).
- Torii: myojin (upturned top beams) is the common form. It is vermilion, with black only on the top beam (kasagi) and
  the pillar feet, and a plaque between the beams; the pillars lean in slightly.
- Roofs carry the look:
  - irimoya (hip-and-gable) is the default for halls;
  - a karahafu (cusped, curved gable) marks prestige over an entrance;
  - chidorihafu are decorative gables;
  - deep eaves stand on bracket sets (tokyo), whose number of steps marks rank (three is common);
  - copper roofs weather to green.
- Stone lantern parts, top to bottom: jewel, lotus cup, roof with upturned corners, fire box, platform, post, base.
  Kasuga lanterns line approaches; bronze tsuri-doro hang from eaves.
- Ema: small wooden plaques (about 15 x 9 cm) hung on racks, a ready-made model for a collection wall.
- Kanban: shop signboards hung from the eaves. The later "yakata" kanban are small ROOFED boards on brackets; they and
  the Edo kosatsu notice board are ready-made models for a framed leaderboard.
- Kura: thick white plaster walls, tiles at the wall's foot (namako walls), heavy stepped plaster doors, small high
  windows with iron grilles, a tiled roof, often on a plinth.
- Festival street:
  - The yatai is a two-wheeled wooden cart about 3.5 x 2.5 x 2.5 m (about 12 x 9 x 9 studs), with a fold-down counter
    for about 8 on stools.
  - Noren curtains carry the dish's name, and red chochin lanterns are the sign.
  - Nobori (tall narrow flags on a cross-rod) line approaches.

**Japanese game worlds that read as crafted**
- Ghost of Tsushima: the team worked from tens of thousands of reference photos. Its "weenies" lead the player: tall
  flags on the skyline, short flags close up, small torii on the ground, and particles (smoke, leaves, birds).
  Sightlines were cleared on purpose.
- Genshin Impact's Inazuma: the Grand Narukami Shrine follows Fushimi Inari, with torii along the approach, a basin with
  rope, komainu, and halls that echo castle keeps.
- Okami: what reads as crafted is one consistent stylisation (ink brushwork, cel shading), not detail alone.

**What I take from it**
1. The summon area is a stage with the featured heroes ON SHOW (the genre's own pattern), set in the shrine sequence
   that the architecture gives for free.
2. Each district has one colour, one landmark seen from the spawn, its name on its architecture (kanban, noren,
   plaque), and an attendant at its counter.
3. Leaderboards sit at eye level, centred about 9 over the deck, with 0.8-stud text, under a small roof like a yakata
   kanban or a kosatsu.
4. Craft comes from layering (stone foot, timber, plaster, trim, a deep roof), three or more materials per building,
   the props that belong, and a little motion; not from gold edges and Neon.
5. Considered and set aside: putting each leaderboard next to what it ranks (the Bee Swarm pattern). The owner wants
   one Rankings district, and three boards together make a better landmark.

## 3. The hub language (rules every district follows)

These are what turn "cartoony" into "crafted". They come from the research (section 2) and from what already
works in this game (zones 1 and 2, the owner-approved bar).

### 3.1 Materials and palette
- **No SmoothPlastic on architecture.** Wood / WoodPlanks for timber, Plaster for white walls, Slate or Granite for
  stone, ClayRoofTiles or RoofShingles for roofs, Fabric for noren and banners, Metal / CorrodedMetal for bronze,
  Pebble for gravel beds, Cobblestone / Pavement for paths. SmoothPlastic only for lacquer (black, vermilion) and
  small trim.
- One palette for the whole hub: vermilion `#C53D2E` (shu-iro: torii, columns), black lacquer `#1E1A20`, white
  plaster `#EFE9DC`, cedar `#7A5236` / dark cedar `#4A3222`, granite `#9C968C`, roof tile `#3C4048`, verdigris
  copper `#5E9C8A` (one roof only: the summon hall), gold `#D8A740` **only on fittings** (ridge ends, ring bands,
  plaques: no gold edge on every part, which is what reads as toy-like today).
- Each district keeps ONE accent colour, carried only by its cloth (noren, nobori, cords) and its tag: Ramen orange
  `#FF8C32`, Rankings uses each board's own colour (yen `#FFB13D`, caught `#38BDF8`, rarest `#A855F7`, already in
  `WorldUiController`), Sanctuary violet `#8E5BFF`, Rewards gold, Legends deep blue `#3B5BDB`.
- **Neon rules** (from the known traps): Neon only small and saturated (lantern bodies, a seal's lines); never a
  pale Neon (it blooms white), never a Neon frame round a sign. Light comes from PointLights / SurfaceLights.

### 3.2 Proportions (a player is ~5.5 studs tall; eye ~4.8 above their feet)
- Doors and openings 8 to 10 tall; a counter top 3.2; a stall roof edge 9 to 11; a small hall's eave 13 to 16; the
  summon hall's ridge ~24. Nothing a player must read is above 16 or below 1.5 over the deck.
- A stage piece is set back from the walk so the player sees it whole from where they arrive: 20 to 30 studs.
- Japanese buildings are mostly ROOF: eaves overhang 25 to 35% of the wall height, roofs are dark and heavy, posts
  are slim. Today's pieces have thin flat roofs and fat posts: the main reason they read as toys.
- Layering: every district reads as foreground (lanterns, steles, fence), middle (the station), back (a building or
  a tree against the wall). The bare back wall is never the backdrop of a station.

### 3.3 Where the props come from
- **`generate_mesh`** for anything organic or ornate that parts cannot make well: komainu, kasuga lanterns, the
  summon hall's shell, the sacred tree, the coin chest, the lottery drum, bronze hanging lanterns, magatama. Rules
  from the zone work: one OBJECT per prompt, not a scene; square it after (`square_templates.luau`); measure
  (`run_zone.py inspect`), look at every result, regenerate until right; store under `StoreAssets.HubDistricts`
  (never delete) with `TrueSize`.
- **Part-built** for anything boxy that must be exact: the kura, the notice boards, platforms, steps, fences,
  torii (zone_gates.luau's torii is the proven recipe), counters, plaques. Parts are measured, so text faces and
  anchors line up to the stud.
- **StoreAssets reuse** where it already looks right: `Prop_store_StoneLantern`, `BambooFence`, `Bonsai`,
  `Zone01_Naruto.TreeBroad / KonohaTree`, the six `Statue_*`, the hero templates `Assets.Characters.Char_<id>`.

### 3.4 Light and effects
- ClockTime 13.2 daylight is the judging light: stations must read in sun, not only by their own glow.
- Per district at most 6 PointLights (range <= 16, warm `#FFC88A`), shadows off on small parts, at most 4 emitters,
  all low rate, cel sprites from the game's own textures (soft glow sprites fuse into a pale cloud at max graphics).
- Movement that matters (the summon orbit, a READY sparkle) is client-side and only near the player.

### 3.5 Landmarks and attendants (the genre's way to tell stations apart)
- One landmark per district, seen whole from the spawn and the walk: Sanctuary the torii framing the hall and the
  sacred tree; Rankings the three roofed boards with the #1 statues; Rewards the white kura and its tile roof;
  Hall of Legends the hall's deep roof; Ramen Alley its nobori and lantern strings.
- Attendants (decision D7): one hero from the game's own roster at each counter, using an existing template
  (`Assets.Characters.Char_<id>`) with an idle animation, played on the client for nearby players only. Examples: a
  hero whose favourite dish is ramen at the yatai, a priestess-like hero at the summon altar, a merchant at the
  lottery stall, a captain at the squad counter. Each gets a small name plate in the tag style, with no prompt of its
  own (the station's prompt stays on its anchor).

### 3.6 Placement
- Every district is built by a script that reads its DECK part's current position (no world constants), lays its
  pieces on a symmetry axis through the deck's centre, claims each footprint (refuses overlaps, like side_lib), and
  ends with an audit: overlaps, floating or buried, anything on the plaza walk (z -18..28) or on the spawn.
- One rule for heights: a station's tag hangs 1.5 studs above the station's own top (builder writes it on the anchor),
  and stations of one district share a tag height.

## 4. One tag and world-UI system (code)

### 4.1 Station tags
Replace the six builder-made emoji pills with ONE authored world UI, `StationTag`, mounted by the client like the
boards:
- Spec `design/ui/StationTag.json` -> `python tools/ui/build_ui.py --only StationTag` -> `src/ui/StationTag.model.json`.
  The mp4 look the UI already uses: a round icon well (ink outline + `Bevel`) holding the v4 rendered icon, the name
  in the display font with `TextShade`, and under it a status chip.
- Icons from the game's own family (`src/shared/Config/Icons.luau`): `IconShopBig` (food), `IconSquadBig` (squad),
  `IconDailyBig` (daily), `IconGiftBig` (gifts), `IconIndexBig` (index), and ONE new icon `IconSummonBig` (a
  magatama in the v4 style: `tools/ui/icons_v4_shapes.py` -> `icons_v4_blender.py` -> `icons_v4.py`, checked by
  `icon_fit_check.py`).
- Status chip, from state the client already has (the HUD's "!" badges in `MenuController`'s `BADGED`): daily
  "READY" (green) or the time left (grey); gifts "N READY" or the next one's time; index "N TO CLAIM"; food "NEW"
  when a food can be bought; summon "6 HEROES"; squad hidden. Hidden when there is nothing to say.
- `WorldUiController` gets a `STATIONS` table (anchor -> icon, title, colour, status) and mounts a tag on each anchor
  (`BillboardGui`, scale size ~10 x 2.6 studs, `MaxDistance` 100, `LightInfluence` 0, `AlwaysOnTop` false: the
  known trap), height from the anchor's `TagY` attribute. The map's own `Title` stays as an edit-mode fallback and is
  switched off locally, exactly as the boards do today.
- District names live ONLY on architecture-scale signs (a kanban board or a stone stele), never also as a tag.

### 4.2 Leaderboard v2
- New landscape tree in `design/ui/` (`Leaderboard` v2): canvas **1000 x 700** on a **20 x 14 stud** face. Header
  130 px (icon, title, subtitle in the board's colour); 10 rows of 54 px; names and scores at **40 px** (a glyph
  0.8 studs: 2.2x today's); ranks 1 to 3 with gold / silver / bronze medals and a larger avatar; a footer line.
- Empty rows show a dim "-" placeholder instead of hiding: a board never looks dead on a quiet server.
- A last row "YOU  1.2M" with the viewer's own value (the client knows it; no extra server call).
- `WorldUiController.mount` already keeps a tree's proportions on any face, so only the anchors' sizes change.
- Target, checked on a capture: capitals at least 14 px tall at 1080p from the viewing spot (28 studs).

### 4.3 The #1 players as statues (owner's decision D3)
`LeaderboardService` builds, for each board, the current #1's avatar from `Players:GetHumanoidDescriptionFromUserId`
(+ `CreateHumanoidModelFromDescription`), anchored, no scripts, on a gold-rimmed plinth on top of that board's roof,
with a name plate; refreshed when the #1 changes, all in `pcall` (a failure leaves the plinth with a gold trophy).
It is the strongest social hook a leaderboard has (players can SEE who is first), and it costs one model per board.

## 5. The districts

Coordinates are world studs today; the builder takes them relative to the deck centre, so a later hub move does not
break it. "Front" is +Z (toward the plaza), the back wall is at z -84.

### 5.1 Sanctuary: the summon shrine (rebuild; first)

**Concept.** A small Shinto shrine precinct read from the spawn as three layers: a vermilion torii framing the
approach, the worship hall with its summon altar, and behind it a great sacred tree hiding the wall. The summon is
the Imperial Regalia's mirror and jewels: a bronze mirror in a gold sunburst with three magatama circling it, on a
black and gold stand. The six Summon heroes stand on display either side, like a gacha banner in stone.

Space: x -48..48 (6 studs clear of the Rankings and Rewards decks), z -84..-6 (the spawn pad stays clear).

| Piece | Where | Size | Source |
|---|---|---|---|
| Approach (sando) | x -5..5, z -6..-28 | granite slabs 10 wide in two tones, kerbs; white gravel beds x 5..13 each side | part-built (Slate, Pebble) |
| Torii (myojin) | pillars x +-8, z -12 | kasagi top y 19, nuki y 14, plaque "召喚 SUMMON" | part-built from `zone_gates.luau`'s recipe at 0.16 of its height |
| Kasuga stone lanterns | x +-9, z -20 | 8 tall, warm light in the fire box | `generate_mesh` (or `Prop_store_StoneLantern` if it holds up) |
| Komainu pair | x +-10, z -27, on plinths 1.6 | 6 tall, facing the path, one mouth open one closed (a-un) | `generate_mesh` |
| Temizuya (purification basin) | x -26, z -20 | 8 x 6, stone basin, four posts, little gable roof, bamboo ladles | part-built + one generated basin |
| Ema rack | x 26, z -20 | 8 wide, ~40 small plaques with hero portraits | part-built, card art |
| Platform | x -22..22, z -30..-62 | two steps of 0.8 (top y 0.6), front stair 12 wide, red tamagaki fence round the sides | part-built (Granite) |
| Worship hall (haiden) | centre (0, -47) | footprint 26 x 18, open front and sides, eave y 15, ridge y 24, irimoya roof with a karahafu front gable, verdigris copper roof, vermilion columns, bracket sets, gold ridge ends | `generate_mesh` shell (3 or 4 candidates, best kept), part-built floor, steps, railing, offering box, bell rope |
| Summon altar | (0, -50) inside the hall | stand 4 x 4 x 3; mirror d 6 in a gold sunburst ring d 11; three magatama orbiting at r 4.5 | part-built stand and ring, generated mirror and magatama; the orbit is client-side |
| `Hub.Shrine` anchor | moved to (0, 4, -46), prompt range 16 kept | | moved, not rebuilt |
| Floor seal | hall floor, d 16 | gold line art inlaid (a Texture, not Neon); it flares when the local player buys a summon | uploaded texture (`tools/upload_tex.py`) |
| Featured heroes | x +-30, z -36 / -46 / -56 | the six Summon heroes (`starlight_idol`, `clockwork_butler`, `phantom_thief`, `demon_lord_heir`, `angel_commander`, `void_empress`) at scale 1.3 on granite plinths 6 x 6 x 1.6 with bronze plates, facing the approach | `Assets.Characters.Char_<id>` clones, anchored |
| Sacred tree (shinboku) | (0, -74) | ~55 tall, canopy ~50, shimenawa rope with shide round the trunk, a low red fence | `generate_mesh` (one tree, judged as an object), else `Zone01_Naruto.TreeBroad` scaled |

Light and motion: the two lanterns, one warm SpotLight on the mirror, motes only over the altar (cel sprites, rate
<= 6); the magatama orbit and the seal's flare are client-side (a small `HubAmbience` controller, nearest district
only). Signs: the torii plaque; the hall's gaku plaque; the summon tag on the anchor.

Archive (once) to `MapArchive.HubDistricts_v2.Sanctuary`: everything in `Hub.Sanctuary`, `HubV2.WishDragon`, and the
loose props inside x -48..48, z < -4 (`Hub.Plaza` gongs and war banners, `Hub.Dressing` lantern strings, stone
lantern, gong). The two lion statues at (+-51, 7) are on the walk, not in the sanctuary: kept.

### 5.2 Rankings: the notice boards (rebuild; second)

**Concept.** Edo-period towns posted official notices on a kosatsu: a wooden board under a small tiled gable on two
posts, on a stone base. The sumo world's ranking list is the banzuke (番付). Three kosatsu, each carrying one
leaderboard, stand in a shallow arc round a viewing spot, low enough to read without looking up.

| Piece | Where | Size | Source |
|---|---|---|---|
| Viewing spot | (-96, -34) | a round granite medallion d 6 inlaid in the paving with a 番付 crest | part-built |
| Three kosatsu | on an arc of r 28 round the spot: centre board face at (-96, -62) facing +Z; side boards at +-50 degrees: (-117.4, -52) and (-74.6, -52), each turned to face the spot | face **20 x 14** (bottom 2.0 over the deck, top 16.0, centre 9.0), black lacquer frame 0.8, cedar posts 1.2 to y 18, kirizuma roof 24 x 5 in clay tile, ridge ~y 20.5, granite base step | part-built |
| Board anchors | `BoardYen` centre, `BoardCaught` left, `BoardRarest` right (as today) | resized to 20 x 14 x 0.2 and set on the faces | moved and resized |
| Under-eave light | one SurfaceLight per board, down onto the face | brightness ~0.6, warm | |
| #1 statues (D3) | on each roof ridge | avatar on a gold-rimmed plinth with a name plate | `LeaderboardService` (4.3) |
| Paving | the deck | granite flagstones 4 x 4 in two tones, a gravel border, stone kerb | part-built |
| Back | z -68..-70, x -134..-58 | bamboo fence (`Prop_store_BambooFence`), two nobori banners per board in its colour | store + part-built |
| District mark | deck front corners (-134 / -58, -30) | two stone steles ~7 tall carved "番付 RANKINGS" | part-built (or generated stele) |
| Lanterns | arc ends | two stone lanterns | `Prop_store_StoneLantern` |

Sight check: from the spot the camera sits ~5.5 over the deck; a board's bottom is 3.5 below it and its top 10.5
above it, 28 studs away: -7 to +21 degrees, inside the default camera's view and at the research's ~20-degree limit.
A row's text is 0.8 studs: about 22 px at 1080p from 28 studs, about 15 px on a 720-px phone. Archive to `MapArchive.HubDistricts_v2.Rankings`: the
gateway, trophy, podium, carpet, searchlights, board frames and roofs, `HubV2.RankingsStage` and `RankingsStageRim`
(the deck and its rim stay).

### 5.3 Rewards: the treasure storehouse (rebuild; third)

**Concept.** A kura: the thick-walled white storehouse where Japanese merchants kept their treasure (white plaster,
a black tiled base with the diagonal white-jointed namako pattern, heavy iron-strapped doors, a dark tile gable with
ornamental ridge ends). Its doors stand open with warm light inside; the rewards are laid out in front of it.

| Piece | Where | Size | Source |
|---|---|---|---|
| Kura | (96, -70), back to the wall | 24 x 12 footprint, walls to y 16, ridge y 23, doors 8 wide open at 45 degrees, stone step | part-built (Plaster, Slate base with a namako Texture, WoodPlanks doors, clay tile) |
| Stone path | x 93..99, z -28..-64 | granite slabs; gravel beds either side; stone lanterns at the kura's corners | part-built + store |
| Daily: coin chest | (96, -55) on a two-step granite dais d 10 | an Edo coin chest (senryobako) ~5 x 3.5 x 3.5, iron bands, gold koban spilled round it; a sparkle only while the daily reward is READY (client) | `generate_mesh` chest, part-built coins |
| `Hub.DailyChest` | moved onto the chest | | moved |
| Gifts: lottery stall | (70, -46), turned 20 degrees to the path | a festival stall 14 x 7 with a red-and-white (kohaku) curtain, a hexagonal garapon lottery drum with its crank on the counter, shelves of furoshiki-wrapped prizes | part-built stall, generated drum (it spins once when a gift is claimed: client) |
| `Hub.GiftBox` | moved onto the drum | | moved |
| Index: ema wall | (122, -46), turned -20 degrees | a rack 18 x 10 under a small gable; 17 pentagonal plaques, one per zone, each with that zone's picture (`assets/ui/ids_zone_bg.json`, already uploaded); claimed = gold tassel, claimable = lit, locked = dim (client paints) | part-built, uploaded images |
| `Hub.IndexBoard` | moved onto the rack | | moved |

Archive to `MapArchive.HubDistricts_v2.Rewards`: the gateway, `TreasureChest`, `IndexShrine`, both `StarBalls`, the
gift stack, altar, light beam and coins, `HubV2.RewardsStage` and `RewardsStageRim`.

### 5.4 Hall of Legends: the squad (rebuild; fourth)

**Concept.** A temple courtyard: a stone path to a real hall front, the six legends on matched granite plinths either
side of it, and the squad booth as the shrine office (juyosho), the counter under its own little roof where a shrine
hands out charms: here, your heroes.

| Piece | Where | Size | Source |
|---|---|---|---|
| The hall | (192, -74), back to the wall | facade ~54 wide, 8 vermilion columns, white plaster panels, lattice doors, bracket sets, deep irimoya roof in clay tile with gold ridge ends, a gaku plaque 英雄殿 | `generate_mesh` shell or part-built facade (decided on a test build) |
| Path | x 188..196, z -18..-64 | granite slabs, gravel beds | part-built |
| Six statues | two rows facing +Z: (156, -36), (170, -36), (214, -36), (228, -36), (172, -54), (212, -54) | the existing `Statue_*` on matched plinths 7 x 7 x 2 (granite, bevelled cap, bronze name plate), a small stone lantern between pairs | moved + part-built |
| Squad booth (juyosho) | (192, -30), facing the plaza | 16 x 6: counter at 3.2 with lacquered trays, white noren with the squad icon, a tiered stand of framed hero cards (card art), kirizuma roof eave ~10 | part-built |
| `Hub.SellBooth` | moved onto the counter | | moved |
| Lanterns | the hall's eaves, path start | bronze hanging lanterns (tsuri-doro), two stone lanterns | generated + store |

`HubV2.CursedShrine` (the horned shrine standing behind the booth today): archived with the rest unless the owner
wants it kept (decision D4). Archive to `MapArchive.HubDistricts_v2.HallOfLegends`: the gateway, `HallFront`,
`HeroRegistry`, the statue pedestals and name plates (the statues themselves stay).

### 5.5 Ramen Alley: polish (last)

The layout, shops and yatai stay (approved). Changes in place:
- the yatai's SmoothPlastic to Wood / WoodPlanks / Fabric / Metal; its pale Neon menu frame to a lit wooden menu
  board with paper menu strips (menu-fuda);
- a seating counter on the plaza side: four stools, three bowls with chopsticks, a pot with cel-sprite steam;
- the lantern strings: raised so their lowest lantern clears y 12 and none crosses the line from the walk to the
  yatai; saturated red chochin with painted kanji (SurfaceGui), not pale Neon; PointLights only on every third one;
- the HOT RAMEN roof sign stays the alley's sign; the tag moves clear of it (no two signs on one line of sight);
- four orange nobori banners ("ラーメン") along the deck's front, a cobbled path with a stone gutter;
- the gateway: materials and the neon border only (it is the approved silhouette); the tag replaces the pill.

Nothing archived except the replaced parts (`MapArchive.HubDistricts_v2.RamenAlley`).

## 6. How it is built

- `tools/studio/hub/hub_lib.luau`: the shared helpers (parts with real materials, column, rod, kirizuma and irimoya
  roofs from wedges, torii, chochin, rope with shide, plaques with `words`, claim registry, audit, archive-once,
  `stamp` = `ShiftX` on the folder and `HubZAt` / `HubZAt2` / `HubZAt3` on every top-level piece).
- One builder per district: `tools/studio/hub/district_<name>.luau`, head `-- LIB: hub_lib`, rerunnable, builds in
  place from its deck part, moves (never rebuilds) its anchors, archives once.
- `tools/studio/hub/run_hub.py build <district> | audit <district> | look <view>`: the `run_zone.py` pattern (join lib
  + file, run in edit mode; named camera views per district for the acceptance shots). Generated meshes go through
  `run_zone.py store HubDistricts ...` / `inspect`.
- Code: `design/ui/StationTag.json` + `Leaderboard` v2 + `IconSummonBig`; `WorldUiController` (tags, painted
  status, ema plaques); `LeaderboardService` (#1 statues); a small client `HubAmbience` (magatama orbit, READY
  sparkles, the lottery drum's spin, the seal's flare). Gates green (`python tools/gate.py`) before Studio.
- Budget per district: <= 1,200 parts, <= 12 generated meshes, <= 6 PointLights, <= 4 emitters, 0 scripts in the map.

## 7. Order of work

| Step | What | Ends with |
|---|---|---|
| 0 | Retire `plaza_districts.luau` and `sanctuary.luau`; `hub_lib`, `run_hub.py`; `StationTag`, `IconSummonBig`, Leaderboard v2 in code (needed from step 1 on) | gates green; a play boot with the new tags on today's map |
| 1 | Sanctuary (+ the dragon's archive) | owner's look |
| 2 | Rankings (+ #1 statues if D3 = yes) | owner's look |
| 3 | Rewards | owner's look |
| 4 | Hall of Legends | owner's look |
| 5 | Ramen Alley polish | owner's look |
| 6 | Whole-hub pass: the walk from the spawn and from each base, phone check, `CLAUDE.md` entry updated, commit | owner's approval, then `save_place` only on the owner's word |

Peers: before any camera move or play test, check that no other session has a play test running and say so in the
shared notes. One district per session if context runs long.

## 8. Acceptance checks (every district)

1. **Look in the game.** Captures at max graphics (`EditQualityLevel` Level21 for edit shots, `QualityLevel` 21 in
   play, set back to Automatic after), ClockTime 13.2, at **player eye level** (camera 5.5 over the deck):
   from the plaza 30 studs out on the district's axis; at prompt range from the station; 45 degrees from each side;
   one from above (60 up) for the layout. Park with `run_hub.py look`, capture with NO camera position, reset the
   camera to Fixed after.
2. **Play capture** for what only exists in play (tags, boards, statues, status chips): Studio play, the character
   walked to each view.
3. **Readability.** Leaderboard capitals >= 14 px at 1080p from the viewing spot; tag text readable from 40 studs;
   checked on the captures, not assumed. A phone-sized capture (Device Simulator, landscape) of the boards.
4. **Function.** Every prompt opens its page; boards fill; tags show the right status (daily ready / not, a gift
   ready, an index claim); the #1 statues appear; 0 errors in the console; play boot "problems 0".
5. **Audit.** `run_hub.py audit`: 0 overlaps between claimed footprints, nothing floating or buried, nothing on the
   walk (z -18..28) or the spawn; nothing between the walk and an anchor below y 12 (sightline rays); parts and
   lights inside the budget; 0 scripts in `Workspace.Map`.
6. **Reruns are no-ops.** `lobby_wall.luau` and `hub_forward3.luau` report nothing moved for the district.
7. The owner looks, and says go before the next district.

## 9. Risks

- `generate_mesh` gives wrong proportions or broken parts often (zone lessons): budget 3 to 4 tries for the hall and
  the tree, and keep a part-built fallback for the hall.
- A generated mesh has no inside: the open-fronted hall may need a part-built interior.
- The #1 statue needs avatar data from Roblox's web; in Studio it works for real user ids only. It is in `pcall`
  with a trophy fallback.
- Hero models on display carry their auras only if `Fx/HeroAura` is told about them; at first they stand without.
- Shared Studio: another session's play test blocks captures (this plan's own captures were taken inside an idle
  play test, with its camera and GUI handed back afterwards).
- Lantern strings and banners must never cross a station's sightline below y 12 (today's worst fault in Rewards and
  Ramen); the audit checks a ray from the plaza's walk to each anchor for anything in between.

## 10. Decisions for the owner

| # | Decision | Recommended |
|---|---|---|
| D1 | The concepts: Sanctuary = shrine precinct with the six summon heroes on display; Rankings = three kosatsu notice boards; Rewards = treasure storehouse (kura) with a coin chest, a lottery-drum stall and an ema wall; Hall of Legends = temple courtyard with a shrine-office squad counter | yes |
| D2 | The backdrop where the dragon stood: a great sacred tree (recommended) / a five-storey pagoda / nothing (the wall) | sacred tree |
| D3 | The #1 player of each board as a statue on its roof | yes |
| D4 | The horned `CursedShrine` behind the squad booth: archive (recommended) / keep as the hall | archive |
| D5 | The 30-stud torii gateways of Rankings, Rewards and Legends go (each district gets its own landmark instead); Ramen keeps its approved gateway, restyled | yes |
| D6 | Order: Sanctuary, Rankings, Rewards, Hall of Legends, Ramen polish | yes |
| D7 | A roster hero as the attendant at each counter (idle animation, client-side, no prompt of its own) | yes |

## Sources

Roblox games:
- https://www.droidgamers.com/guides/anime-vanguards-banner/
- https://www.gamezebo.com/walkthroughs/anime-defenders-banner/
- https://www.droidgamers.com/guides/anime-defenders-banners-guide/
- https://itemlevel.net/anime-last-stand-complete-beginners-guide/
- https://alsroblox.fandom.com/wiki/Summoning_Banners (search snippet only)
- https://bee-swarm-simulator.fandom.com/wiki/All-Time_Top_Sticker-Seekers (search snippet only)
- https://bloxodes.com/wiki/pet-simulator-99/areas
- https://www.sportskeeda.com/roblox-news/steal-brainrot-map-guide
- https://esports.gg/news/roblox/where-to-find-the-gear-shop-in-grow-a-garden
- https://www.sportskeeda.com/roblox-news/all-merchants-in-grow-a-garden
- https://techwiser.com/blox-fruits-npc-locations-guide/
- https://devforum.roblox.com/t/creating-lobbies-engagement-and-what-to-include/328575
- https://devforum.roblox.com/t/a-beginners-guide-to-simulators-chapter-2-map-building/630444

Roblox docs and DevForum:
- https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md
- https://create.roblox.com/docs/reference/engine/classes/SurfaceGui.md
- https://create.roblox.com/docs/reference/engine/classes/Camera.md
- https://create.roblox.com/docs/tutorials/curriculums/environmental-art/develop-polished-assets
- https://create.roblox.com/docs/tutorials/curriculums/environmental-art/construct-your-world
- https://create.roblox.com/docs/reference/engine/classes/Lighting.md
- https://create.roblox.com/docs/reference/engine/classes/BloomEffect.md
- https://devforum.roblox.com/t/all-about-text-best-practices/1515743
- https://devforum.roblox.com/t/large-surfacegui-text-for-simulator-display/3083555
- https://devforum.roblox.com/t/how-can-i-get-my-billboardgui-text-to-be-a-certain-size-in-3d-space/835168

Architecture:
- https://en.wikipedia.org/wiki/Torii
- https://en.wikipedia.org/wiki/Shinto_shrine
- https://en.wikipedia.org/wiki/Karahafu
- https://www.aisf.or.jp/~jaanus/deta/i/irimoyazukuri.htm
- https://en.wikipedia.org/wiki/Tokyō
- https://en.wikipedia.org/wiki/Tōrō
- https://en.wikipedia.org/wiki/Komainu
- https://en.wikipedia.org/wiki/Ema_(Shinto)
- https://projects.mcah.columbia.edu/jaanus/node/3418 (kanban)
- https://en.wikipedia.org/wiki/Kura_(storehouse)
- https://en.wikipedia.org/wiki/Yatai_(food_cart)
- https://en.wikipedia.org/wiki/Noren
- https://en.wikipedia.org/wiki/Chōchin
- https://en.wikipedia.org/wiki/Nobori
- https://en.wikipedia.org/wiki/Japanese_pagoda

Games:
- https://gamedeveloper.com/design/a-taxonomy-of-weenies-the-landmarks-that-define-i-ghost-of-tsushima-i-
- https://www.dualshockers.com/ghost-of-tsushima-lead-environment-artist-details-how-they-crafted-the-world/
- https://en.wikipedia.org/wiki/Inazuma_(Genshin_Impact)
- https://en.wikipedia.org/wiki/Ōkami

## 11. Build log

### 2026-11-28: approved, step 0 and step 1 (the Sanctuary)

The owner approved D1 to D7 as recommended (sacred tree for the dragon, #1 statues on the board roofs, CursedShrine
archived, the 30-stud torii of Rankings / Rewards / Legends dropped, Ramen keeps its restyled gateway, roster heroes as
attendants). Nothing saved, committed or published: that waits for the owner's word.

**Step 0 (done, except the play boot).**
- `plaza_districts.luau` and `sanctuary.luau` moved to `tools/studio/retired/`, each with a "do NOT run" head and an
  `error()` on its first line.
- `tools/studio/hub/hub_lib.luau`: the frame (`origin`, `W`, `C`, `L`), parts with real materials, `post` / `rod` /
  `beam` / `ball`, `gable` (kirizuma) and `gableEnd`, the small myojin `torii` (zone_gates' recipe), `shimenawa` with
  shide, `words`, the claim registry (`reserve`, `claimFor`, `place`, `make`; a claimed piece carries `ClaimRel`),
  `archiveOnce` (MapArchive.HubDistricts_v2.<District>; each piece keeps `ArchivedFrom`), `stamp` / `stampOne`
  (ShiftX on a district folder, HubZAt / HubZAt2 / HubZAt3 on every top-level piece and every moved anchor), `report`.
- `tools/studio/hub/run_hub.py`: `build` (hands the drawn textures' ids to the builder as `HUB_TEX`), `audit`
  (claimed overlaps; floating or buried against terrain and the district's `Floor` parts; the walk and the spawn;
  sightline rays from the walk to each anchor; budget; scripts in the map), `look <district> <view>` (eye level 5.5
  over the ground or the platform), `camera` (Fixed again), `quality max|auto`, `store`, `inspect`.
  `square_templates.luau` now also squares `StoreAssets.HubDistricts`.
- UI v5.9 (`tools/ui/screens_v59.py`; `build_ui.py` imports it): `StationTag` (a BillboardGui sized in studs, 10 x 2.8,
  MaxDistance 100, LightInfluence 0, not AlwaysOnTop; its 400 x 112 canvas is scaled to it by the client) and the
  landscape `Leaderboard` v2 (1000 x 700: a 92 px header with the viewer's own value at its right (YOU), 10 rows of
  50 px with names and scores at 40 px, empty rows keep their rank and a dim "-"). Built with
  `--only StationTag,Leaderboard`: 0 failures, fit gate 0. The YOU value sits in the header because a 100 px header,
  ten 54 px rows and a YOU row do not fit 700 px with the fit gate's 8 px gaps.
- `IconSummon` / `IconSummonBig`: a violet magatama (a tomoe silhouette, `icons_v4_shapes.py` `magatama`) with a gold
  sparkle (`icons_v4_blender.py` `b_summon`), framed by `icons_v4.py`; `icon_fit_check` ok (83 images). Uploaded once
  (the hash cache found every other image byte-identical) -> 103981204767252; `Icons.luau` regenerated.
- Client: `WorldUiController` mounts a `StationTag` on each station anchor (`STATIONS`: Shrine, FoodCart, SellBooth,
  DailyChest, GiftBox, IndexBoard) at its `TagY` (else the old title's height), switches the map's `Title` off
  locally, paints the status chip from `MenuController:StationStatus()` (daily READY or the time to the next day,
  gifts N READY or the next gift's time, index N TO CLAIM, food NEW, summon 6 HEROES, squad nothing), and fits each
  tag's canvas every frame. The boards paint the v2 rows and YOU (from state: `yenLifetime`, `stats.caught`,
  `stats.rarestOneIn`).
- `python tools/gate.py`: all gates green.
- The play boot with the new tags was folded into the Sanctuary's play check (below): Studio held a 64-minute play
  test when this session began, and the owner first declined a new play start.

**Step 1, the Sanctuary (built; edit-mode checks done).** `tools/studio/hub/district_sanctuary.luau`
(`run_hub.py build sanctuary`), in the hub spawn's frame (local z = today's world z + 2).
- Archived once to `MapArchive.HubDistricts_v2.Sanctuary` (10 pieces): the old `Hub.Sanctuary` folder (pavilion,
  pylons, circle, braziers), `HubV2.WishDragon`, the two war banners and two gongs of `Hub.Plaza`, the two lantern
  strings, the stone lantern and the gong of `Hub.Dressing`. The lions at (+-51, 7) stay. A rerun finds the archive
  done and moves nothing.
- Generated (StoreAssets.HubDistricts, squared, TrueSize): HallA (the one kept of three halls: a closed hall with a
  stone base, railings, steps, white walls, vermilion bracket sets and a copper irimoya roof with a front gable;
  HallB came out too low, HallC an open roof on columns), KasugaLantern, KomainuOpen, KomainuClosed, Basin (came back
  round; used under the temizuya), Magatama (a pastel texture: used as a mesh with its texture stripped and a deep
  violet colour), SacredTreeB (a clean broad crown). Rejected and removed (generated this session, used nowhere):
  SacredTreeA (a boxy canopy with a paper band round the leaves), MagatamaV (a blob end-on), HallB, HallC.
  Drawn and uploaded: `HubSeal` (`tools/studio/hub/make_textures.py`, white line art tinted gold by its Decal)
  -> 137935329073271 (`assets/hub/ids_hub_textures.json`).
- Built:
  - a granite sando (two-tone slabs on a dark bed, kerbs) in one white gravel field (x +-46, from the walk's edge to
    the wall, kerbed);
  - the myojin torii (pillars +-8, top 20, nuki 15, d 1.7, plaque 召喚) and kasuga lanterns at +-9 with lit fire boxes;
  - the komainu pair on plinths (open mouth right, closed left, turned 20 degrees in);
  - the temizuya and the ema rack in the FRONT CORNERS (x +-38, z -16): at +-26 they hid the heroes from the walk;
  - the platform (x +-22, z -29.6 to -64, top 1.6, coping, a 12-wide two-step stair, a red tamagaki round its sides
    and back);
  - the hall at scale 1.6 (30 x 29, ridge about 32; at 1.4 it read small behind the torii from the walk), with
    invisible collision for its cell floor, a ramp up its steps and its walls; a purple maku with three white mon and
    a shimenawa across its front; two bell ropes either side of the mirror (one in the middle split the mirror as
    seen from the approach); the offering box at the steps' foot;
  - inside, the altar: a lacquer stand with gold bands, a bronze mirror (d 4.8, a gold inner ring and boss) in a gold
    sunburst (rings d 7.8 and 5.6, 16 rays), three violet magatama at r 4.6 (they orbit on the client), the seal
    (d 9.2) on the cell floor, motes (`star_cel_01`, rate 5), a SpotLight on the mirror and a soft light in the cell.
    The plan's ring (d 11) and seal (d 16) do not fit the measured cell (about 11 wide): both were sized to it;
  - the six summon heroes (scale 1.3, named `Char_<id>`, only the root anchored so their idle can play) on granite
    plinths with bronze name plates at x +-30, z -34 / -44 / -54, turned to the approach;
  - the sacred tree at scale 1.35 (about 70 tall) against the wall, with its rope and a red fence arc; two cedars
    (zone 2's) in the back corners so the bare wall is not the backdrop beside the hall; cedar side fences from the
    walk to the wall.
- `Hub.Shrine` MOVED (not rebuilt) over the seal; its prompt (`summon`, range 16) is untouched. Its tag hangs in front
  of the hall, under the curtain and just above the mirror's sunburst (attribute `TagOffset` (0, 7.5, 12.1), `TagY`
  7.5; `WorldUiController` reads `TagOffset` first): the one place the torii's beams leave clear from the walk, the
  spawn and the approach (see the play check). Its old `Title` hangs there too, as the edit-mode fallback. Stamped.
- `HubAmbienceController` (client): the magatama orbit (0.35 rad/s, within 140 studs), the featured heroes' idle via
  `HeroController:Animate` near the player, the seal's flare on the local player's summon or character purchase.
- Numbers: 910 parts (budget 1,200), 4 lights (6), 1 emitter (4), 0 scripts; 18 pieces placed, 0 refused.
- `run_hub.py audit sanctuary`: 19 claimed pieces, 0 overlaps, 0 ground faults, 0 on the walk or the spawn, 0
  sightline blockers, 0 scripts in the map. The hall is a hollow generated shell in the sightline, judged by eye: its
  open front shows the altar (captures below).
- Reruns:
  - `hub_forward3.luau`, run for real: "moved 0, already there 493".
  - `lobby_wall.luau`, run for real: archived 0, no district moved. Its clash check names the sacred tree's crown
    over the wall (intended: the trunk stands at the wall's face so the crown hides the wall, as the dragon's tail
    did) and Rankings' BackKeep (not this district's). The cedars were pulled 4.5 forward and now clear the wall.
  - TRAP FOUND: a dry run of `hub_forward.luau` and `hub_forward2.luau` (their own test, nothing moved) says each would
    move 479 pieces today (the Plots and Scenery.Plots fences and LodChunks, rebuilt after those scripts without
    their stamps), none of them the Sanctuary's. DO NOT rerun those two.
- Looked at in edit mode (Level21, ClockTime 13.2, eye level; camera parked with `run_hub.py look`, captured with no
  camera position; the camera back to Fixed and the graphics to Automatic after):

| View | Capture |
|---|---|
| From the walk, on the axis | ![](img/15-sanctuary-front.jpg) |
| From the spawn | ![](img/15-sanctuary-spawn.jpg) |
| At the prompt's range (on the stair) | ![](img/15-sanctuary-prompt.jpg) |
| The altar and the seal | ![](img/15-sanctuary-altar.jpg) |
| 45 degrees left and right | ![](img/15-sanctuary-left.jpg) ![](img/15-sanctuary-right.jpg) |
| Under the sacred tree | ![](img/15-sanctuary-tree.jpg) |
| From above | ![](img/15-sanctuary-top.jpg) |

- **Play check (2026-11-28, after the owner closed Premiere: 14.3 GB free; QualityLevel 21, back to Automatic after):**
  - Boot: "players 1, character true, problems 0". Console: only the known `rbxassetid://203785492` line (three times;
    pre-existing, in the section 3 to 5 handoffs, excluded by `boot_check.luau`): 0 new errors.
  - Tags: all six mounted with their names and v4 icons, the map's old titles off. Chips: SUMMON "6 HEROES", DAILY
    REWARD "READY", FOOD SHOP "NEW", GIFTS "2:16" (the next gift), HERO INDEX and MY SQUAD hidden (nothing to say).
  - The summon prompt fires from the moved anchor (15.3 studs away, on the stair) and the Store opens.
  - The seal flare, through the real Studio purchase path (AdminCommand "product" SummonScroll1: the TEST menu's grant,
    one summon added to the dev save): 0.4 s after the Purchased event the seal was pale gold (1, 0.96, 0.78) at
    transparency 0 with its glow light at brightness 4; 3.4 s after, gold again and the light gone.
  - The magatama orbit: all three on their r 4.6 circle, about 0.35 rad/s.
  - The featured heroes play their own idles (one track each) near the player.
  - FOUND AND FIXED in play: (1) from the walk the heroes were grey arms-out figures: past the 64-stud streaming
    minimum they were streamed out and drawn as their low-detail stand-ins; their stands and the altar are now
    `ModelStreamingMode` Persistent with `LevelOfDetail` Disabled, and they show in colour from the walk. (2) The
    SUMMON tag over the ridge was above the play camera's view (it looks down at the character: the screen ends about
    20 degrees above it), and on the front eave it sat behind the torii's beams, which fill everything from about 5 to
    14 degrees above the camera seen from the walk. Tested live (a client-only attribute) and then built: under the
    curtain at y 15, where it shows inside the torii's frame from the walk and the spawn, above the sunburst.
  - Leaderboard v2 on today's boards: the tree fills each 10 x 13 anchor as designed (canvas 1000 x 1300, the board
    centred, "-" rows shown), but the anchors are small inside the old builder's big black frames, so it reads small:
    the anchors' 20 x 14 size comes with step 2 (Rankings).

| Play view | Capture |
|---|---|
| From the walk (tag inside the torii's frame, heroes in colour) | ![](img/15-sanctuary-play-walk.jpg) |
| From the spawn | ![](img/15-sanctuary-play-spawn.jpg) |
| The heroes' idles, close | ![](img/15-sanctuary-play-heroes.jpg) |
| The summon prompt opened the Store | ![](img/15-sanctuary-play-store.jpg) |
| Leaderboard v2 on today's anchors (interim) | ![](img/15-play-boards-v2-interim.jpg) |

- Not done: a phone-sized capture (the Device Simulator was not used this session); the plan asks for one with the
  boards, so it fits step 2 (Rankings).

### 2026-11-28: step 2, the Rankings (built; edit and play checks done)

The owner approved the Sanctuary ("yes start"). `tools/studio/hub/district_rankings.luau` (`run_hub.py build
rankings`), in the RankingsDeck's frame (its top centre; +z the plaza).
- Archived once to `MapArchive.HubDistricts_v2.Rankings` (57 pieces): every child of `Hub.Districts.Rankings` (the
  black-and-gold frames, roofs, crests, podium, carpet, searchlights, the gateway and the trophy) and
  `HubV2.RankingsStage` + `RankingsStageRim`. The folder itself stays (lobby_wall.luau needs it; ShiftX 14 kept); the
  deck and its rim stay. The old trophy was first copied to `StoreAssets.HubDistricts.Trophy` (squared, TrueSize): the
  #1 statue's stand-in.
- Built: three kosatsu on an arc of r 28 round a viewing spot (a granite medallion with a bronze ring and the 番付 crest)
  at the deck's front third. Each: a granite step, cedar posts to the eave (18.2), a cedar top beam and lower rail, a
  black lacquer backing and frame with gold corner fittings round the 20 x 14 face (2.0 to 16.0 over the deck, middle
  9), a clay-tile kirizuma roof 24 x 5 (ridge about 20.5) with gold ridge ends, a warm SurfaceLight under the eave, a
  gold-rimmed granite plinth on the ridge, and two nobori in the board's colour with its kanji (捕獲番付 blue, 長者番付
  gold, 珍品番付 purple). The side boards stand at +-55 degrees, not the plan's +-50: at 50 their roofs crossed the middle
  board's by about 0.2. Two-tone granite flagstones (4 x 4) on a dark bed, a kerb, a gravel border to the deck's edge,
  the store bamboo fence along the back (open rails), stone steles carved 番付 / RANKINGS at the front corners, store
  stone lanterns at the arc's ends.
- The anchors `BoardYen` (middle), `BoardCaught` (left), `BoardRarest` (right) MOVED onto the faces, resized to
  20 x 14 x 0.2, looking at the reader (their Board gui faces Front), attribute `StatueOffset` (the plinth's top in the
  anchor's axes), stamped.
- Numbers: 356 parts (budget 1,200), 3 lights, 0 emitters, 0 scripts; 12 placed, 0 refused.
  `run_hub.py audit rankings`: 0 overlaps, 0 ground faults, 0 on the walk, 0 sightline blockers.
- Reruns: `hub_forward3.luau` "moved 0, already there 445"; `lobby_wall.luau` archived 0, the district and its anchors
  unmoved (ShiftX 14), and its clash list lost the old Rankings keep (only the sacred tree's crown is left, intended).
- `LeaderboardService`: the #1 STATUES (D3). Each board's first place is built from
  `GetHumanoidDescriptionFromUserId` + `CreateHumanoidModelFromDescription` (R15, scale 1.3), only its root anchored
  (anchoring every part of a fresh avatar froze its head and accessories 60 studs from the body: found in play),
  Persistent, set on the plinth by its lowest point, facing the board's way, with a "#1 <name>" BillboardGui; rebuilt
  only when the first place changes; the trophy when there is none or the avatar fails; all in pcall. A game script
  may not write `Model.LevelOfDetail` (needs plugin rights: every statue failed on it at first, inertly); removed.
- Text faces fixed after the first look: the medallion's crest read upside down from the plaza (it was turned 180), the
  steles' carving faced the wall (it was on the Back face of a part turned 180).
- `run_hub.py look` now parks the camera again in a task that runs after execute_luau restores the camera type: once
  the camera was back on Fixed, Studio's edit camera took the view back and the capture showed somewhere else.
- **Play check** (QualityLevel 21, Automatic after): boot "problems 0", console only the known 203785492 line. The v2
  boards fill the faces (titles in the board colours, medals, the avatar, "-" rows, YOU in the header). The three
  statues stand on the roofs as the tester's avatar (RealSwertz is #1 on all three dev boards), centred on the plinths
  within 0.1, with their plates.
- **Readability, measured** (a row is 40 px on 1000 px over 20 studs: capitals about 0.56 studs, i.e. 432 / d px at
  1080p from a camera d studs away): with the PLAYER on the medallion the play camera is about 40 from the middle board
  -> about 11 px (the plan's >= 14 px needs d <= 31, i.e. the player about 10 studs nearer); the side boards are nearer
  and pass. On the phone (iPhone 17 Pro, 750 x 381 viewport) from the medallion the middle board's rows are too small
  to read and the HUD's side buttons cover parts of the side boards: a phone player reads a board by walking up to it.
  Not changed without the owner: a tighter arc (r 22, the medallion 6 nearer) would give about 14 px from the medallion
  on a desktop.

| View | Capture |
|---|---|
| From the plaza (edit) | ![](img/15-rankings-front.jpg) |
| From the viewing spot (edit) | ![](img/15-rankings-spot.jpg) |
| 45 degrees right (edit) | ![](img/15-rankings-right.jpg) |
| The west stele (edit) | ![](img/15-rankings-stele.jpg) |
| From above (edit) | ![](img/15-rankings-top.jpg) |
| Play: from behind the medallion | ![](img/15-rankings-play-spot.jpg) |
| Play: from the plaza, the #1 statues | ![](img/15-rankings-play-front.jpg) |
| Play: iPhone 17 Pro, landscape | ![](img/15-rankings-play-phone.jpg) |

### 2026-11-28: Leaderboard v3 (owner's review of v2 in play)

Owner, looking at the boards up close: the texts were "kinda out of the frame" (40 px text in 50 px rows: the scores
spilled past the row borders), the avatar's picture was "not inside a frame like an icon", "too much gap between the
username and the text info beside it", YOU not shown professionally; "take your time and work on it properly".
- `tools/ui/screens_v59.py` `leaderboard()` rewritten (same 1000 x 700 canvas on the 20 x 14 face):
  - ten player CARDS in two columns (1-5 left, 6-10 right), 474 x 86, every text with room round it (names 32 px,
    values 24 px);
  - each card: a rank medal; the avatar in a RING (a coloured rim with an ink outline round a dark well; the client
    rounds the headshot); the name; and directly UNDER the name the value in a dark pill with the board's own icon and
    colour (no stretch between name and value);
  - the top three: gold / silver / bronze rims, rings and an accent strip; #1 a crown on its ring and two twinkles;
  - an empty card: an empty ring with "?" and OPEN SPOT (the first: BE THE FIRST!);
  - the header: the board's icon in a round well, the title, the subtitle, a TOP 10 pill, two twinkles;
  - the YOU bar along the bottom, one line: the YOU tag, your avatar ring, your name, your rank chip (RANK #n in
    green, else NOT IN TOP 10), your value in a big pill.
- `WorldUiController:_paintBoard`: paints the cards (EmptyMark, ScoreCell, the board's icon and colour on every pill,
  round avatars at 150 px), the YOU bar (name, headshot, rank found among the ten rows, value).
- Built with `--only Leaderboard`: 0 project failures, fit gate 0. All gates green.
- In play (QualityLevel 21, back to Automatic): close up the headshots sit round in their gold (crowned) and silver
  rings, the values in pills under the names, OPEN SPOT cards, YOU with RANK #1. From the medallion the side boards
  read; the middle board's rows are smaller than in v2 (names 32 px against 40): its readability from the medallion
  is the arc question still open with the owner (r 22).

| View | Capture |
|---|---|
| Mockup | ![](img/15-leaderboard-v3-mockup.png) |
| Play: close up | ![](img/15-leaderboard-v3-close.jpg) |
| Play: from the medallion | ![](img/15-leaderboard-v3-spot.jpg) |

### 2026-11-28: Leaderboard v3.1 (owner: "the money button is moving out of the box and on top of the border")

- Cause, measured: the value pill sat 5 px from its card's bottom edge, and its own ink outline (2 px, drawn outside its
  box) put it on the card's inner rim (the Bevel, drawn 4 to 6 px inside every card). The #1 crown also hung 2 px
  above its card.
- `screens_v59.py` restructured on ONE rule: every element keeps `PAD` = 12 px inside its card (clear of the rim and of
  its own outline). Cards 474 x 90 (name 26 px over the value pill 28 tall, both on one left edge `TEXT_X`; ring 66;
  medal 44); the header 74 tall; the YOU bar 68 tall, on one line; the crown inside the ring's corner; the twinkles in
  the #1 card's empty right end. The layout gates: 0 failures.
- NEW CHECK, in Roblox's own layout engine: `python tools/ui/board_fit_check.py` (Studio in edit mode) mounts the
  real Leaderboard tree three times, fills each board the way WorldUiController does with its LONGEST strings (a
  20-character "WWWW..." name, "999.99Qi yen" / "1,234,567" / "1 in 48,400,000"), and measures every element: inside its
  card's inner rim (its own Border stroke included), its text fitting (TextFits, and the glyphs inside the card).
  Result: 333 elements on 3 boards, 0 past a rim or not fitting. At a stricter 10 px rim only the avatar rings' outlines
  come within 9 px of an edge; the pills and every text keep 10 px or more. (Its first run also flagged the cards' own
  skins (Face, Pattern, Sheen), which fill a card on purpose: it skips those now.)
- Found in play and fixed: the YOU bar read "-" (it was painted before the viewer's state arrived): `_paintYou` now also
  runs on every state change. And on the board the YOU value shows exactly what the viewer's own card shows (the
  board's log-encoded value reads "1 in 9,999,999" where the save says "1 in 10,000,000").
- Play (QualityLevel 21, Automatic after): every pill inside its card with room to the rim, on all three boards; YOU
  shows RANK #1 and the value. The boot's single problem line was not the boards': twice a transient asset download
  failure, and once `rbxassetid://14053540413` "not approved for the requester", the Fire texture in
  `Assets.Auras.H_slime_lord` (passed to the aura session).

| View | Capture |
|---|---|
| Play: the yen board, close up | ![](img/15-leaderboard-v31-close.jpg) |

### 2026-11-28: step 3, the Rewards (built, play-checked, owner-approved: tag hub-rewards-tags = place version 1066)

- Before: `place version 1058` = tag `hub-sanctuary-rankings` (Sanctuary + Rankings + Leaderboard v3.1, saved, committed
  and pushed on the owner's word).
- `tools/studio/hub/district_rewards.luau` (rerunnable; `run_hub.py build rewards`), frame = the RewardsDeck's top
  centre. Archived once to `MapArchive.HubDistricts_v2.Rewards`: the district's 132 old pieces and
  `HubV2.RewardsStage(+Rim)` (134).
  - **The kura** 26 x 13, walls to 19 (first build 24 x 12 to 15 looked squat against the 44-stud lobby wall),
    clay-tile gable (ridge about 27), dark ridge-end tiles with gold discs, the tiled base with the drawn
    `HubNamako` texture (`make_textures.py namako`: a seamless diagonal lattice, the joints laid in layers over both
    directions; uploaded 135814716647108), a plaster lip in strips round the walls (one slab across the footprint
    showed through the doorway as a bar), barred windows in projecting frames, the doors open 110 degrees (45 hid the
    room), a gold noren 宝 蔵, a 宝蔵 / REWARDS board, a lit treasure room (koban heaps, iron-bound chests).
    Its middle at z -17.5 (plan: -20): its roof clears the lobby wall's back keep (x 106..134 from z -77).
  - **Daily**: a granite path through white gravel to a two-step dais (d 10) with the generated coin chest
    (`StoreAssets.HubDistricts.CoinChest`, a senryobako) and spilled koban; `DailyDais.ReadySparkle` (star_cel_01).
  - **Gifts**: the lottery stall (14 x 7, turned 20 degrees to the path): kohaku curtain, 福引 on the counter, two
    shelves of furoshiki prizes, the generated lucky cat (`LuckyCat`), and the garapon (`Garapon`: generated LYING
    FLAT, laid on its side in its template, attribute `Turned`, which `square_templates.luau` now leaves alone;
    depth stretched 1.03 -> 1.55) on a stand fitted to its measured width, with gold bosses, an axle and a crank,
    and a prize tray. The drum turns about its attribute `Axle`.
  - **Index**: the ema wall (turned -20 degrees): 17 pentagonal plaques on two bars, one per zone (attribute ZoneId),
    each with the zone's picture (`Icons.ZoneBg_<id>`, dim as shipped), a red cord, a hidden gold tassel and glow.
  - Two Kasuga lanterns (the Sanctuary's, lit fireboxes; the Kit's read blocky) and two red nobori at the path's
    start, 開運招福.
  - The anchors MOVED (rotation kept): `DailyChest` into the chest, `GiftBox` onto the drum, `IndexBoard` in front of
    the rack. Their tags' TagY: see StationTag v2 below.
- Client: `HubAmbienceController` paints the plaques from the player's index (dim until the zone's heroes are all
  found, a pulsing glow while its reward waits, the gold tassel once claimed), switches the chest's sparkle on while
  the daily reward is READY (near only), and turns the garapon twice when a gift is claimed (a gift count that rises
  in a state snapshot).
- Audit: 7 claimed pieces, 0 overlaps, 0 ground faults (the kura's plinth has `SunkOk` 1.6: the ground falls away
  behind the deck), 0 on the walk, 0 sightline blockers (the chest, the drum and its axle stand round their own
  anchors: `SightOk`); 385 parts (budget 1200), 4 lights (6), 1 emitter (4), 0 scripts.
- Play (QualityLevel 21, Automatic after): after `resetdaily` the sparkle is on and the tag says READY; the daily
  prompt (9 studs, range 12) opens DAILY REWARDS; claiming switches the sparkle off and the tag counts to tomorrow;
  the gift prompt (9.3 studs) opens the gifts; at 3:00 a claimed gift turned the drum through 180+ degrees and back
  to rest, and the tag moved on to the next gift; all 17 plaques painted. Console: only the known 14053540413 (aura
  session's) and 203785492 lines. Not done: a fresh account with a completed zone to see a glowing / tasselled plaque.
- Also removed `Workspace.Quarantine` (viewing copies of HubDistricts templates left by the Sanctuary's `store`).

| View | Capture |
|---|---|
| The meshes (chest, garapon on its side, lucky cat) | ![](img/15-rewards-meshes.jpg) |
| Edit: from the plaza | ![](img/15-rewards-front.jpg) |
| Edit: on the path | ![](img/15-rewards-path.jpg) |
| Edit: the stall | ![](img/15-rewards-stall.jpg) |
| Edit: the ema wall | ![](img/15-rewards-ema.jpg) |
| Edit: from above | ![](img/15-rewards-top.jpg) |
| Play: on the path, READY | ![](img/15-rewards-play-path.jpg) |

### 2026-11-28: StationTag v2 (owner: "create a better ui label for them, rn it still looks ass ... do it like a professional")

- v1 (a thin navy pill, the icon in a small well at its end, a 20 px status chip) is replaced by a tag built like the
  game's own window headers (`screens_v59.py` `station_tag`): a gradient BANNER in the station's own colour (the
  header gradients: DAILY gold, GIFTS pink, HERO INDEX teal, SUMMON violet, FOOD SHOP orange, MY SQUAD blue) with the
  header stripes, gloss, ink outline and a pale inner rim, the name at 40 px in the display font; a round MEDALLION
  on the banner's top edge (a ring in the station's gradient round a navy well, the v4 icon); a STATUS PILL hanging
  from the banner's foot (26 px: READY green, a time left slate, a count in the station's colour) with a POINTER.
  WorldUiController fits the banner to the name, paints both gradients, and animates: a slow bob, and when READY the
  pill pulses and a sunburst (`Glow`) turns behind the medallion.
- Size: part studs, part pixels (`Size` 5.5 studs + 160 px wide): about 260 px wide at 30 studs, 460 at 10, 210 at
  60, so it reads across the plaza and does not swamp a building up close. 4.4 + 220 made far tags cover whole
  buildings (14 studs tall at 50).
- The tag stands ON its point: `SizeOffset (0, 0.5)`, the pointer's tip at TagY. One shared height (v1's rule) put
  the near tags off the top of the screen, so each tip now just clears what it marks: the chest (+1.6), the stall's
  ridge, the ema rack's ridge; the SUMMON tag hangs ON THE TORII as the gate's sign (`district_sanctuary.luau`:
  tag point (0, 11.5, -8) in its frame, written to the place); FoodCart and SellBooth have an interim TagY (tip at
  y 16.5, written in the place: their builders, Ramen polish 5.5 and the Hall of Legends 5.4, will own it).
- Found on the way: Rojo's live sync KEEPS a property the JSON stops naming (v1's Plate shipped BackgroundTransparency
  1, v2's banner rendered hollow until the spec named 0).
- Gates: build_ui 0 fail, fit gate 0, verify_labels PASS (495 labels), check.py green.

| View | Capture |
|---|---|
| Mockup | ![](img/15-tags-v2-mockup.png) |
| Play: the Rewards from the plaza (DAILY READY, GIFTS, HERO INDEX) | ![](img/15-tags-v2-rewards.jpg) |
| Play: SUMMON on the torii | ![](img/15-tags-v2-summon.jpg) |
| Play: FOOD SHOP | ![](img/15-tags-v2-food.jpg) |
| Play: MY SQUAD | ![](img/15-tags-v2-squad.jpg) |

### 2026-11-28: StationTag v2 flicker fixed (owner: the tags "zooming in all of a sudden for a fraction of seconds")

- Cause, measured in the owner's play session: the tag's UIScale was set from the billboard's `AbsoluteSize`, which
  is last frame's and is computed for tags that are not drawn (0 out of range; 945 px for the shrine's tag just off
  the screen at depth 4; 1505 px for the food cart's 1,000 studs away). A tag coming back into view (the camera
  turning, walking into range, returning from a throw) drew a frame or more at that stale scale.
- Fix: `WorldUiController:_fitTags` works the size out from THIS frame's camera: `Size.X.Scale * focal / depth +
  Size.X.Offset`, with focal = ViewportSize.Y / (2 tan(FieldOfView / 2)) and depth along the camera's look; bound
  with `BindToRenderStep` at Camera priority + 1. Checked against the engine: the visible food-cart tag 187.1 px
  computed, 187.0 px drawn (the engine uses depth, not distance: distance gave 184.7).

### 2026-11-28: StationTag v3 (owner, after v2 in play: "those buttons looks ass ... poorly animated, styled ... unprofessional; make them look even more advanced and better and small and not buggy, and it should be visible")

- v2's big coloured banner, medallion and spinning sunburst covered the buildings. v3 (`screens_v59.py`
  `station_tag`) is a FLOATING LABEL: the station's v4 icon free-standing with a soft drop shadow, the name in the
  display font (34 px, ink outline 3.5, shaded from white to the station's own light colour), a compact 18 px status
  pill (READY green, a time left slate, a count in the station's colour). Nothing behind it: the building shows.
- While READY: the HUD's own red "!" badge on the icon's corner (bobbing), the icon breathes (6%), a soft glow
  (`FxGlow`) pulses behind it, a light sweeps across the pill every 2.6 s. Otherwise only a slow float (0.1 studs).
- Size 5.2 studs + 150 px (about 245 px wide at 30 studs); the pixel part holds to 60 studs and is gone by 120
  (`WorldUiController` `TAG_NEAR` / `TAG_FAR`): from the bases, about 100 studs off, DAILY REWARD and HERO INDEX ran
  into each other; now far tags shrink like signs. The canvas stands on the billboard's foot, so the far fade does
  not lift it. Sized from the camera every frame (the flicker fix above).
- Placement: DAILY over the kura's door board on the white plaster (over the chest it sat on the dark board and
  the player's head hid it; `district_rewards.luau`); FoodCart / SellBooth interim TagY raised to clear their own
  neon signs (tips at y 20.1 and 21.6: v3 has no banner, so a name over HOT RAMEN / HEROES clashed).
- Checked in play at all six stations (QualityLevel 21, Automatic after), from the plaza, near, and from the bases;
  console only the known 14053540413 and 203785492 lines. Gates green, verify_labels PASS.

| View | Capture |
|---|---|
| Mockup | ![](img/15-tags-v3-mockup.png) |
| Play: the Rewards (GIFTS 2:35, DAILY REWARD READY, HERO INDEX) | ![](img/15-tags-v3-rewards.jpg) |
| Play: SUMMON at the torii | ![](img/15-tags-v3-summon.jpg) |
| Play: FOOD SHOP over HOT RAMEN | ![](img/15-tags-v3-food.jpg) |
| Play: MY SQUAD over HEROES | ![](img/15-tags-v3-squad.jpg) |
| Play: from the bases (far tags small, no overlap; the map still streaming in) | ![](img/15-tags-v3-far.jpg) |
