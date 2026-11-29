# Throw Food for Anime: agent guide

Roblox game built almost entirely by AI agents with the SyphoDev Roblox skills
(`~/.claude/skills/*`). This file is loaded automatically in every session. Keep it short and true.

## How work is driven

- Front door: the `create-roblox-game` skill, **one section per session**
  (1 research+design, 2 code+loop, 3 world+visuals, 4 motion+sound, 5 assembly+playtest, 6 publish).
  First command of every later session:
  `python ~/.claude/skills/create-roblox-game/scripts/section.py resume --game "throw food"`
- `new_game.py` was ALREADY run for this game on 2026-11-13 (scaffold + `design/game.json` full of
  TODOs). Section 1 must NOT run it again; it fills `design/game.json` instead.
- `design/game.json` is the contract. `publish.place_id` = 106586376894468,
  `publish.universe_id` = 10776373502 (owner: user 3540923881). The place has Team Create on.

## Toolchain (all verified 2026-11-13)

| Thing | Version / location |
|---|---|
| Rojo CLI + Studio plugin | 7.7.1 both (Creator Store plugin). Never mix versions: 7.6 plugin cannot talk to 7.7 server |
| Rokit tools (`rokit.toml`) | rojo 7.7.1, wally 0.3.2, selene 0.32.0, stylua 2.6.0, lune 0.11.1 |
| Gates | `python ~/.claude/skills/roblox-code/scripts/check.py` (rojo build, lune tests, selene, stylua) |
| Blender for skill scripts | 4.5.16 LTS: env `BLENDER` (`D:\Roblox Studio Games\_RobloxAI\tools\...`) |
| Blender for MCP / by hand | 5.2 (`C:\Program Files\Blender Foundation\Blender 5.2`). Never run skill scripts on 5.x |
| MCP servers (user scope) | `Roblox_Studio` (built-in Studio MCP), `blender` (`mcp-for-blender@2.2.7`) |
| Shared toolkit | `D:\Roblox Studio Games\_RobloxAI` (rigs, Kiln, VFX library, bootstrap scripts) |

## Hard rules

1. **Disk is the source of truth for code.** Edit `src/`, sync with `rojo serve`. Never edit scripts
   in Studio and never write script source over MCP. MCP is for geometry, inspection, playtests.
2. **Gates green before Studio.** A project hook (`.claude/hooks/luau_gate.py`) runs `check.py`
   after every `.luau` edit and reports failures back; fix them before moving on, never bypass it.
3. **Exactly one Studio MCP, one Rojo connection, one Studio window with the place.** Two of any of
   these duplicates modules or deadlocks. Never `open_application` Roblox Studio with computer-use
   when it is already running (it launches a second Studio).
4. **Secrets never appear in chat, files, logs or commits.** Keys live in user env vars
   (`ROBLOX_API_KEY`, `HF_TOKEN`, `CF_API_TOKEN`, ...). Check presence only, e.g.
   `python -c "import os;print(bool(os.environ.get('ROBLOX_API_KEY')))"`. Never print, echo, or
   pass a key on a command line. To set or rotate one, the user runs
   `D:\Roblox Studio Games\_RobloxAI\bootstrap\set-secret.ps1` themselves.
5. **Saving is not publishing.** `mcp__Roblox_Studio__save_place` saves a new place VERSION to
   Roblox (Team Create) and never publishes. Publishing (players see it) is section 6 and needs
   the user's go-ahead. Do not save after every edit: each save adds a version.
6. **No AI slop.** Real meshes, not stand-ins; VFX judged frame by frame in the sim; animations judged
   on rendered frames; every generated asset must be wired into the game (an unused asset is a failed stage).
7. **Git:** commit at the end of each approved section; push only when the user says so.
   Never commit `*.rbxl`, `Packages/`, `work/`, or anything secret (see `.gitignore`).
8. **Snapshot every approved section** (rollback point for code AND place, matched):
   gates green -> `git commit` -> `git tag section-<N>` -> `save_place` with
   notes `"Section <N> approved (git section-<N>)"`. Push only when the user says, and push the tag explicitly (`git push origin main section-<N>`;
   `--follow-tags` skips these lightweight tags).
   Roll back: `git checkout section-<N>` + Creator Hub > place > Version History > restore that version.
   Baseline: tag `setup-baseline` = place version 6. Tag `section-1` = place version 34.
   Tag `section-2` = place version 57. Tag `section-3` = place version 121. Tag `section-4` = place version 271. Tag `section-5` = place version 284. Tag `section-6` = place version 284 too (published, private; section 6 changed no place content).
   Tag `economy-v2` = place version 903 (plan 12 phases A to F, owner-approved 2026-11-26; NOT published).
   Tag `food-training-v2` = place version 978 (plan 13 phases A to F, six training grounds, owner-approved 2026-11-27; NOT published).
   Tag `hub-sanctuary-rankings` = place version 1058 (plan 15: step 0, the Sanctuary, the Rankings, Leaderboard v3.1; owner-approved 2026-11-28; NOT published).
   Tag `hub-rewards-tags` = place version 1066 (plan 15 step 3, the Rewards, and StationTag v2; owner-approved 2026-11-28; NOT published).

## Where the game's pieces live (since section 2)

- Code: `src/` (16 server services, 15 client controllers + `src/client/Ui/` (Screens, Pages), 16 pure Core modules with specs in `tests/`).
  `src/shared/Config/GameConfig.luau` is GENERATED from `design/game.json`: edit the JSON, then
  `python ~/.claude/skills/create-roblox-game/scripts/gen_config.py --dir .`. Pacing gate:
  `python tools/economy/econ_v2.py check` (the old `balance_sim.py` is retired). Server-only tunables (promo codes) live in `server_config`
  in the same JSON: `python tools/gen_server_config.py` writes `src/server/Config/ServerConfig.luau`.
  Never put a code in `config` (it is sent to every client). Every gate at once: `python tools/gate.py`.
- Hero templates: `ReplicatedStorage.Assets.Characters.Char_<id>` (in the place, not in Rojo).
  Rebuilt from `ServerStorage.CharacterSources.R15_Final` by `tools/studio/bake_characters.luau`.
  The user's imports are archived in `ServerStorage.CharacterSources.R6_Originals` (31) and
  `.Originals_Batch2` (12) and `.Originals_Batch3` (16): never delete. New avatars: `tools/studio/build_r15.luau` rebuilds them to
  the standard rig, `python tools/studio/run_bake.py` bakes the whole roster (180 heroes: 172 lane + 8 premium, ALL in `config.Characters` / `PremiumCharacters` since economy v2, 2026-11-26).
  Roster map: `design/characters/roster.json`; rules and traps: `design/characters/README.md`.
- The map is `Workspace.Map` in the place: **hub v2 since 2026-11-21** (about 12,800 parts): FIVE bases (since
  2026-11-22, `tools/studio/base_layout.luau`, rerunnable, reads the synced config: a config edit + a rerun re-lays them)
  65 x 65 square decks with an even 6-stud border round 6 rows of 7 pedestals (`PedestalSpacingZ` 9.6 makes the grid
  square), 92 apart (x -184..184), the spawn and slot sign on the walk in front of the deck, one training court each side
  of the walk, no bushes along the sides (archived in `MapArchive.BaseLayout_v1`), ONE
  shared food cart (`Hub.FoodCart`, before the RAMEN ALLEY sign) and squad booth (`Hub.SellBooth`, before HALL OF LEGENDS)
  since `tools/studio/base_cleanup.luau` (owner: one per base was unnecessary; it also took away the bases' small torii,
  koi windsocks, lantern strings and the props in their back gates, all in `MapArchive.BaseDressing_v1`), a plaza in five districts, store models in `Map.HubV2`. It was made by
  `tools/studio/rework_hub_v2.luau` (rebuilds a copy `Workspace.MapV2` from the old map) + `tools/studio/swap_hub_v2.luau`
  (one-off: installs it, re-lays the old zones for five tracks). The old 6-base map is archived in
  `ServerStorage.MapArchive.Map_v1_6lanes`: never delete. **Do NOT run `python tools/map/build_in_studio.py`**: the old
  generator (`design/map.json` + `tools/map/`) still describes the 6-base map and would overwrite the hub. There is ONE lane
  (`tools/studio/single_lane.luau`, one-off), centred on x = 0: since 2026-11-22 (`tools/studio/lane_slim.luau`, one-off,
  attribute `LaneSlim` 60) three tracks, and since 2026-11-23 (`tools/studio/lane_two.luau`, one-off, attribute
  `LaneTwo` 28; design/plan/11 phase 3) 144 wide (x +-72) with TWO tracks at x -28 and 28. Bases 1-2 share the left
  track, 4-5 the right (each on its own half), base 3 throws down the seam: config `World.PlotTrack` {1,1,1.5,2,2},
  `PlotTrackSide` {-1,1,0,-1,1}, `TrackSideOffset` 12, so the stage spots and landings are x -40, -16, 0, 16, 40
  (+- `LandingJitterX` 6) (`World.trackX`, `World.laneX`). The zones' sides were REBUILT 28 in (side_lib's `SHIFT`, below);
  the torii, lane border, finale and the ledge's parapets were rebuilt narrower by their own scripts. The lane lies 48 studs BELOW the hub (`World.LaneY` -48: 24 from `lane_ledge.luau`, 24 more from `tools/studio/lane_deeper.luau`, both one-off) from z 160 (`World.LaneStartZ`;
  `tools/studio/lane_ledge.luau`, one-off): a paved funnel forecourt runs from the bases to a ledge, one 247-tall gate
  stands at the start of every zone, and anything placed in the lane uses `LaneY`, not `GroundY`. Everyone throws from the middle: since 2026-11-23 there is NO pad at the bases (archived in
  `MapArchive.ThrowPads_v1`); the player walks to their own coloured circle on `Map.HubV2.ThrowStage` (`World.throwPad`
  = `World.throwSpot`, `World.StageZ` 148) and is held there; letting go sets them down on the lawn behind the stage.
  `tools/studio/throw_spots.luau` (rerunnable) places the spots from config and the hidden "YOUR SPOT" signs
  (`ThrowStage.SpotHint<i>`); ThrowController shows only the player's own. The zone CONTENT is still the old six zones; the anime zones replace them 3 at a time (`design/plan/09-single-lane-rework.md`,
  `design/zones/anime_zones.json`). `Blockout.luau` only builds a grey fallback when the place has no `Workspace.Map`.
- Creator Store models (free, the owner's request): cleaned sources in `ServerStorage.StoreAssets` (61, never delete; buildings assembled by `tools/studio/assemble_store_buildings.luau`; tags `design/store_assets.json` feed the map generator's pools) ->
  `python tools/studio/install_store_assets.py` -> `ReplicatedStorage.Assets.Kit.Prop_store_<Name>` and
  `assets/meshes/manifest-store.json`. Take a new one in through a quarantine folder: strip every script, GUI, sound,
  constraint and effect, count its parts (reject thousands), look at it, then add it to `StoreAssets`.
- Models: `design/kit.json` (art bible + sizes) -> Kiln sources `assets/meshes/src/` -> `tools/publish_meshes.py`
  (upload) -> `tools/studio/install_models.py` (templates in `ReplicatedStorage.Assets.{Kit,Gear,Foods}`) ->
  `tools/merge_manifest.py`. Parts are coloured from the hex at the end of their name.
- UI v3: one button system (`tools/ui/mp3.py`, screens `tools/ui/screens_v3.py`), checked by `tools/ui/fit_gate.py`; client side
  `Screens.setButtonState` and `Theme.BUTTON`. Icons v4: ONE rendered family for base and `...Big` keys (`tools/ui/icons_v4_shapes.py` -> `icons_v4_blender.py`
  (Blender 4.5) -> `icons_v4.py`, one thin ink outline, never a white keyline; gate `tools/ui/icon_fit_check.py`);
  `assets/ui/ids_icons_v4.json` is read last and overrides the older maps. `icon_post.py` is retired.
  A UI change is only done when it has been looked at IN THE GAME (the mockups do not have Roblox's font metrics).
- UI: specs `design/ui/` -> `python tools/ui/build_ui.py` -> `src/ui/*.model.json` (`ReplicatedStorage.Ui`) and
  `design/ui/BINDINGS.md`; icon ids: `python tools/gen_icons.py` -> `src/shared/Config/Icons.luau` (GENERATED).
  Dead-label gate: `python ~/.claude/skills/roblox-ui/scripts/verify_labels.py --ui src/ui --client src/client`.
- Motion and sound (section 4): clips `assets/animations/` -> `ReplicatedStorage.Assets.Anims` + uploaded ids -> `python tools/gen_anim_ids.py`
  (`src/shared/Config/Animations.luau`, GENERATED); effects `assets/vfx/` -> `python assets/vfx/tools/pack_all.py` -> run
  `work/vfx/build_templates.luau` in Studio -> `ReplicatedStorage.Assets.Vfx`; sounds `assets/sfx/manifest.json` -> roblox-sfx
  `emit_bank.py` -> `src/shared/Config/SoundBank.luau`. Play them only through `Fx/Motion`, `Fx/Vfx`, `SoundController`.
- Hero auras: the owner's imported packs are archived in `ServerStorage.ImportedVfx` (`HandPicked` = the owner's picks,
  `AuraPacksAll`, `ParticlePacks`; never delete, nothing in them runs). `design/auras.json` (who wears what, tiers, caps,
  footprint, runtime budget) -> `python tools/gen_auras.py` (`src/shared/Config/Auras.luau` + `work/auras/build.luau`, run
  that in Studio edit mode -> `ReplicatedStorage.Assets.Auras`); runtime `src/client/Fx/HeroAura.luau` via `Fx/Vfx` (nearest
  heroes only, phones get the low-detail budget). Clock / purple flare / landing impact: `tools/studio/build_fx_imports.luau`
  -> `ReplicatedStorage.Assets.FxImported`, played by `Fx/ImportedFx`.
- APPROVED AURAS IN THE GAME (plan 12 phase E, 2026-11-26): who wears what is the owner's assignment on the preview
  yard (`tools/aura_assign.py`, `design/aura_assignments.json`). `python tools/aura_to_game.py` (Studio edit mode, yard
  built; `--only=<ids>` for some) keeps the 25 hand-built auras and captures every other stand as it stands
  (`tools/studio/export_preview_auras.luau`) into `Assets.Auras.H_<heroId>`, then rewrites `design/auras.json` (130 hero
  lines; never hand-edit an `H_` line; `by_rarity` is EMPTY on purpose: Common and Uncommon wear none) and runs
  gen_auras.py. After the owner changes an aura on the yard: rerun it for that hero, then judge it (next line).
- JUDGE AN AURA WHERE IT IS WORN, AT MAXIMUM GRAPHICS. Studio's edit view draws about 40% of an emitter's rate and
  little bloom; a player at max graphics gets all of it (Gojo's approved blue sphere was a white ball in play).
  `python tools/aura_judge.py row <n>` (or `show <ids>`, `--raw`, `id=0.3`, `clear`) stands heroes on Plot5 with the
  game's own aura code; set `settings().Rendering.EditQualityLevel` to Level21 to look and back to Automatic after.
  An aura that washes out gets a mark in `design/auras.json` "hot" (hero id -> share of its rate it may be drawn at;
  0.4 = the approved density) -> `Auras.Hot`; `Core/AuraDensity` + `Fx/Vfx` thin it on high graphics only. White-clothed
  heroes glare at max graphics with no aura at all: that is `MapBloom` on white cloth, not an aura fault.
- Aura showcase (owner's view of who wears what): `python tools/studio/aura_showcase.py build` -> `Workspace.AuraShowcase`
  (dev only, deleted by the server on start). The owner renames a dummy in `AuraShowcase.Auras` to a hero's name; then
  `python tools/studio/aura_showcase.py sync` records it in `design/auras.json` and rebuilds.
- Heroes in the hands (Player attr `Carrying`, `PlotService:SetCarry`, client `Controllers/CarryController`) are set
  on a pedestal with E. Since UI v5.8 a hand throw's catch goes to the HOTBAR, not the hands (see UI V5.8).
- Robux purchases: server `StoreService:ShowPurchase` -> remote `Purchased` -> client `Ui/Celebrate` (closes the Store, waits
  for Roblox's purchase dialog to close) + `Ui/CardReveal` (tap-to-reveal card, one tier per tap; a single item then slides
  aside for the PerkList details panel). Card art: `tools/ui/cards_art.py` -> `assets/ui/cards/` + `assets/ui/ids_cards.json`
  (`--upload-only`, then `tools/gen_icons.py`). Screens are now `tools/ui/screens_v50.py` (imported by `build_ui.py`).
- STORE CARDS v6 (2026-11-28, owner: the heroes' REAL auras on the store cards, heroes displayed properly; NOT yet approved):
  the Store screen is still `tools/ui/screens_store_v5.py` (passed through by screens_v43; `build_ui.py --only Store`; an
  AssertionError in that module makes build_ui SILENTLY fall back to the old v3 store: import it alone to check). Featured
  cards 468 tall, hero stage 282 x 244 with a `StandGlow` at the feet, the title on a `TitlePlate` across the stage's foot;
  the summon viewport covers its whole stage. `Ui/CardAura` puts the hero's own `Assets.Auras` template on the card hero
  (via `HeroAura.attach`) and replays it: SurfaceGui plates as Decals in the viewport, every ParticleEmitter as GUI sprites
  in `AuraBack` / `AuraFront` layers (scale units, so UIScale-proof), stepped by StoreFx's loop. Framing: Store.luau
  `FEAT_LOOK` / `SUMMON_LOOK` (`Viewports.Look`: feet, lift, sway). Additive-only textures (no alpha) need a `STAND_IN`.
- FUSE MOMENT (owner 2026-11-28, committed at the owner's word): a fuse that lands (stars rise in a snapshot, `Pages/Squad`) plays
  `Ui/FuseMoment` (own ScreenGui, DisplayOrder 55): the identical cards deal in, charge, burst, the FUSED card (rank
  AWAKENED / ASCENDED / TRANSCENDENT = 1/2/3 stars: gold / platinum / prism rim, holo foil, the hero posing in his aura,
  stars slam on, income counts up), then it flies onto the row's star badge. A fused row keeps a turning rim in its
  rank's colours (`fusedLook`). The server no longer toasts "Fused!". Test: TEST menu FUSE SET (`fuseset <heroId>`).
- PREMIUM ROWS (owner 2026-11-28, committed): `UiFx.premiumFace(card, rarity)` after `styleCard` paints a card's whole face in its
  rarity's colour (`FACES`: fill gradient, glass gloss, light bevel, a shine sweep from Rare, `Sparkle<n>` stars from Epic);
  Squad rows use it. The shines run on UiFx's loop (`sheens`), only while the page shows.
- Gear and slot purchases go through a client confirmation (`Controllers/UpgradeController`, `HudController:Confirm`); prompts never spend. Prompts are drawn by `Controllers/PromptController` (Style Custom).
- ROBUX PRICES (monetization v2, `design/plan/16-monetization-v2.md`, live 2026-11-28; MANAGED PRICING ready
  2026-11-29, commit 714dc46; switching it on in Creator Hub is the owner's): Roblox owns what each player pays (regional 30-100% of the default,
  price tests, Roblox Plus -10%). EVERY price on screen comes from `src/client/Ui/Prices.luau`
  (`GetProductInfoAsync` on the client = `PriceInRobux`, what the dialog charges THIS player; `Prices.bind` /
  `text` / `value`; "..." while loading, the default if Roblox never answers): never write `row.Robux` into a
  label. Bulk strike-throughs and BEST VALUE stickers use the same live prices (`Core/Pricing.bulk`). Gifts:
  the server asks `GetUsersPriceLevelsAsync` (server only) on every `StoreGiftTarget` and answers the client
  (`giftKey, ok, userId`); a gift goes only to the same or a LOWER price level, unknown = no
  (`Core/Pricing.canGift`); the client opens the dialog only on ok. config `Robux` = the DEFAULT price:
  `mint_monetization.py --prices` compares, `--prices --pull` copies Roblox's into the config (optimization may
  change it), and `--apply` refuses without `--override-managed` (it would undo optimized prices). Turning it
  on is the owner's: Creator Hub > Monetization > Managed Pricing (ON since 2026-11-29). ICONS (owner's art,
  2026-11-29): ONE picture per pass and product, the same on Roblox and in the game:
  `python tools/ui/store_icons.py build <folder>` (the owner's file names -> config keys in its `FILES`, 512 px
  into `assets/ui/store_icons/<Key>.png`) -> `upload` (`assets/ui/ids_store_icons.json`, keys `StoreIcon_<Key>`)
  -> `python tools/gen_icons.py` -> `listing` (sets each item's icon ON ROBLOX). In game `StoreText.icon(row,
  fallback)` picks it: Store cards, the purchase celebration, the luck and 2x Training boost cards. A timed 2x Yen (`boostyen`, `profile.doubleYenUntil`) STACKS with the pass
  (`Income.Mods.boostYen`); a bought Festival is `EventService:BuyFestival`, and ThrowOdds follows it.
  A timed 2x Training (`boosttrain`, `profile.doubleTrainUntil`, 9 R$ / 5 min) stacks with its pass but NOT with
  the instant training packs (`TrainingService:_perRep(..., packed)`); it is offered on the training screen by
  `TrainBoostCard` (UI v6.0 `tools/ui/screens_v60.py`, build_ui imports it). Store bulk buys show the smallest
  size's price x the amount struck through (`Store.luau` `bulk()` / `dressWas`).
- The throw spot (the old pad's code and names) is held by the server (`ThrowService:SetPad`, remote `ThrowPad`), like training.
- Training: two courts per base, each showing one training GROUND (see TRAINING GROUNDS below; the old stations and
  gear models are gone since plan 13 phase D). Power per rep is the gear's, not the ground's; the server snaps and locks
  the trainee and judges every beat (`TrainTap`); client `Controllers/TrainingController`. The throw pad locks the player
  too (`ThrowController:_lock`, exit by the meter's X / Backspace); one invisible wall (`Map.Barriers.LaneBlock`) closes
  the lane mouth behind the throw stage.
- Studio sessions use their own stores (`Profiles_Dev`, `LB_*_Dev`); test commands are the TEST menu.
- Hub v2 store models (cherry trees, dragon, summoning circle, horned shrine, torii, stone lantern, pagoda) are kept clean in
  `ServerStorage.StoreAssets.HubV2` (never delete). Servers hold 5 players (`config.Server.MaxPlayers`); the place's own
  max-players setting in Game Settings must be set to 5 by the owner before the next publish.

- LOBBY WALL (2026-11-22, owner: the map felt too big, "remove the outer part of the lobby completely", little space
  between the outer bases and the wall): `tools/studio/lobby_wall.luau` (rerunnable, run after base_layout.luau and lane_slim.luau) builds
  `Map.Hub.Walls.Lobby`: ONE wall in zone 1's great-wall dress (top 44, foot down to -44 in the sea), inner faces x +-248
  and z -116, outer x +-262 and z -130: the MAP'S END (the back was -156/-170 until the hub moved 40 forward, below). The sides run straight on into zone 1's great wall (z 192; between the wall and zone 1's gate
  tower a lawn corner): one line from the back corner to the lane. Keeps at the corners, z -40, z 86 and x +-120 on the back; stone lanterns on
  the lawn strip beside the outer bases. Outside: the sea (water to -4 on a sand bed) out to x 560 and z -660. The back
  districts moved in with it (attribute `ShiftX` on each district folder: Hall of Legends and Ramen Alley 90, Rewards and
  Rankings 14, with their decks, statues, stations and boards). Zone 1's great wall (z 189..203) and turret got a stone
  foot to the sea bed. The walled town (`Scenery.LobbyTown`), its town wall, the old lobby and entrance walls and the side
  lawns' props are in `MapArchive.LobbyTown_v1` (never delete); its builder is retired to
  `tools/studio/retired/lobby_town_v1.luau` (do NOT run it: it would rebuild the town). The `LedgeParapet`s (x 76..129,
  top 15, a `LedgePost` at each end; lobby_wall.luau's `STAGE_HALF` 72 and `TOWER_IN` 132) close the lawn beside the throw stage.
  zone_01_naruto.luau restyles HubV2 funnel walls only if they exist, so a rerun of it is safe.
- LANE BORDER (2026-11-22, owner: the lane's sides looked "weird", "keep the map minimal"): `tools/studio/lane_border.luau`
  (rerunnable; run AFTER lobby_wall.luau and after any zone builder) builds `Map.Scenery.LaneBorder`: the town's outer
  wall (same dress, top 52) down both sides of the lane at x +-306..320 (`SLIM` 60 in the script; +-366..380 before) from zone 1's turret (z 213) to an end wall
  behind the finale (z 6380..6394), a keep at every zone gate (z 205 + 360 k); the end wall and its corners are finale.luau's. Outside it there
  is no land: terrain from x 372 out is cleared and the sea laid (sand bed, water to -4) to x 548; inside the end walls
  the lane ends in water at zone 17's level (-49.5). The zone builders only write x 160..368, so a zone rebuild keeps
  this. Zones' content ends by x 360; the old hill props outside went to `ServerStorage.MapArchive.LaneHills_v1`. Mirrored about x 0, placed by footprint with a claim registry that refuses overlaps; the run ends
  with a built-clash check. Old walls, `HubBackdrop` and hill props: `ServerStorage.MapArchive.Lobby_v1` (never delete).
  `Zone14_Bleach.Pine` is a POTTED pine (courtyards only, never on a hill); `HubV2.DojoGate` (torii) and `HubV2.SakuraSoft`
  have their pivots mid-height (`make` stands any non-TrueSize template on its feet).
- Anime zones (since 2026-11-22): one builder per zone in `tools/studio/zones/`, run in Studio edit mode and safe to run
  again. `zone_01_naruto.luau` = zone 1 "Hidden Leaf Village": it rebuilds `Map.Scenery.Zone_sakura_schoolyard` (643 parts:
  a BUILT entrance of great wall + two gate keeps round the torii, the gate leaves on their own posts, the Hokage Rock,
  the village), the terrain canyon walls either side of z 160..520 (56 and 80 studs above the lobby), restyles that zone's
  floor kit and gate, and the lobby's two funnel walls. Its templates live in `ServerStorage.StoreAssets.Zone01_Naruto`
  (never delete): buildings from `harvest_naruto.luau` + `harvest_naruto_store.luau` (quarantined store packs); the stone
  heads, trees, bush, gate keep and rock outcrop are Studio `generate_mesh` results. The old zone-1 dressing is in
  `ServerStorage.MapArchive.Zone1_sakura_schoolyard_v1` (never delete). Since economy v2 (2026-11-26) the game's zone DATA is the 17 anime zones too (the config ids are still the old map ids).
  `zone_02_demon_slayer.luau` = zone 2 "Demon Slayer Corps" (z 520..880, config id still `pirate_harbor`): checkered
  floor, the Mugen Train, a Taisho mansion, wisteria; templates in `ServerStorage.StoreAssets.Zone02_DemonSlayer` (never
  delete, all `generate_mesh`), old dressing in `MapArchive.Zone2_pirate_harbor_v1`. A zone's walls JOIN the previous
  zone's at its start (its `PREV` table holds the neighbour's numbers) and fall to the lobby's level at its far end until
  the next zone is built: when zone N+1 lands, remove zone N's end fall and rerun zone N first.
  `zone_03_one_piece.luau` = zone 3 "Grand Line" (z 880..1240, config id still `ninja_village`): the lane as the sea,
  real terrain WATER either side between quays and cliffs, ships, piers, a town on stilts; rewritten on `zone_lib` in the
  rework below. Templates in `StoreAssets.Zone03_OnePiece`, old dressing in `MapArchive.Zone3_ninja_village_v1`. Owner's bar for a zone (2026-11-22): the entrance must be built
  architecture, never terrain mounds; walls must not tower over the lobby; no lollipop trees.
- HUB FORWARD (2026-11-23, owner: less space between the bases and the zone entrance, not congested): the whole hub
  (bases, yards, courts, lanterns, sakura, spawn, plaza, districts, sanctuary, statues, dragon, hub barrier, its terrain)
  is 40 studs closer to the lane; the stage, ledge and lane did not move. AGAIN 2026-11-28 (owner: closer, "but not
  too compact"): `tools/studio/hub_forward2.luau` (20 more, attribute `HubZAt2`, terrain z -124..64 copied once),
  `tools/studio/stage_low.luau` (the stage keeps its full WIDTH 148 (the owner rejected a narrower one), is 14 DEEP:
  z 149..163, the lane's lip at its front, the throw spot in its middle (StageZ 156, StageBack/Front 7) and LOW: deck
  top 0.35 over the ground), then `tools/studio/hub_forward3.luau` (12 more, `HubZAt3`) and lobby_wall.luau at IN_Z
  -84 (STAGE_HALF 72). Bases now z 28..93, courts 106..128, the back wall's inner face -84; the wish dragon's tail
  runs into the back wall (as before). Rollback points: place versions 1001 (before hub 2) and 1007 (before hub 3
  and the lane raise).
- LANE RAISED (2026-11-28, owner: "the zones are too much below the level"): `tools/studio/lane_raise.luau`
  (one-off, Map attribute `LaneRaised`) moved every lane/zone part, LaneBorder, Finale, the lane barriers and the
  terrain x +-180, z 164..6424 up 12: config World.LaneY -48 -> -36. Zone 1's GreatWall, the ledge banners and
  LedgeWingCaps stayed; LedgePiers, LedgeWings and HubV2.LedgeWall lost 12 at the bottom. WARNING: the zone builders
  (side_lib / zone_lib numbers, every zone_NN file), lane_border, finale, zone_gates, lane_thresholds still write
  the OLD heights (terrace -46, shelf -14, floor -52 ...): rerunning one builds 12 too LOW. Add the 12 to that
  builder first (runtime code reads LaneY from config and is fine). `tools/studio/hub_forward.luau` (each piece
  remembers where it left it, attribute `HubZAt`; the terrain copy runs once, attribute `HubForwardTerrain`).
  DO NOT RERUN hub_forward.luau OR hub_forward2.luau: a dry run (2026-11-28) shows each would move 479 pieces (the
  plots, rebuilt since without their stamps); hub_forward3.luau is a no-op. plaza_districts.luau and sanctuary.luau
  are RETIRED (`tools/studio/retired/`, plan 15): the hub districts are rebuilt by `tools/studio/hub/` (HUB DISTRICTS
  V2 below). Config's hub z numbers (PlotBackZ -4, PlotFrontZ 61,
  PedestalCenterZ 28.5, SlotSignZ 66, CourtZ 85, stations Z 80) moved with it. Bases z -4..61, courts 74..96, stage 135.
- PLAZA DISTRICTS (2026-11-22, owner: stalls, gifts, boards "look ass", make them flashy and professional):
  `tools/studio/plaza_districts.luau` (RETIRED by plan 15: never rerun) built `Map.Hub.Districts`: a lit gateway per district (top 30, sign in
  the district's colour) and RAMEN ALLEY (the food cart as a yatai: wheels, steaming pot, noren, striped awning; noodle
  shop, sweet shop, market stall, vending row, lantern strings), HALL OF LEGENDS (hall front with 英雄殿, the six hub
  statues on lit pedestals with gold name plates, the squad booth as a hero registry with glowing cards), REWARDS (daily
  chest = zone 3's chest on a lit altar with a light beam and coins, a gift stack with confetti, the hero index as a
  framed board of glowing cards, star-ball pedestals), RANKINGS (boards raised to y 13 in black/gold frames with crests,
  the trophy on the middle frame, a low podium, red carpet, searchlights). Station anchors (Hub.FoodCart, SellBooth,
  DailyChest, GiftBox, IndexBoard) were MOVED into the new pieces with their prompts; each Title is now a coloured pill
  (label still named Text). Leaderboard anchors keep names/sizes/faces. Old props and signs: `MapArchive.Plaza_v1`.
- HUB DISTRICTS V2 (plan `design/plan/15-hub-districts-v2.md`, approved 2026-11-28, one district at a time, the owner
  looks after each; build log in its section 11): `tools/studio/hub/hub_lib.luau` + `district_<name>.luau`, run by
  `python tools/studio/hub/run_hub.py build|audit|look|camera|quality|store <district>`. Builders work in a frame read
  from the place (deck or spawn), move (never rebuild) the station anchors, archive once to
  `MapArchive.HubDistricts_v2.<District>`, stamp ShiftX / HubZAt / HubZAt2 / HubZAt3. Templates
  `StoreAssets.HubDistricts` (never delete). DONE: the Sanctuary (`district_sanctuary.luau`: torii, sando, komainu,
  temizuya, ema rack, platform, generated hall at 1.6 with the mirror altar, seal and orbiting magatama, the six summon
  heroes on plinths (Persistent, LOD off: streamed out they drew as grey stand-ins), the sacred tree; `Hub.Shrine`
  moved over the seal, its tag at `TagOffset` (0, 7.5, 12.1): under the curtain, the only place the torii leaves
  clear from the walk and the spawn; the wish dragon is archived). The Rankings (`district_rankings.luau`: three
  kosatsu with the 20 x 14 board anchors, attribute `StatueOffset` = the roof plinth where `LeaderboardService`
  stands each board's #1 avatar, or `StoreAssets.HubDistricts.Trophy`). A game script cannot write
  `Model.LevelOfDetail`; anchor only a fresh avatar's root, or its head stays where the model was made.
  The Rewards (`district_rewards.luau`, owner-approved 2026-11-28): a kura (base = drawn texture
  `HubNamako`), the coin chest on a dais (`DailyDais.ReadySparkle` on while the daily is READY), the lottery stall
  (`Garapon` turns about its attribute `Axle` on a claimed gift; its template is laid on its side: attribute
  `Turned`, which square_templates.luau leaves alone) and the ema wall (`EmaWall.Plaques.Plaque<i>`, attribute
  ZoneId: the client paints the zone picture, dim / pulsing glow / gold tassel); client `HubAmbienceController`.
  World UI: `StationTag` v3 over every station (owner 2026-11-28, NOT yet approved; v1 and v2 rejected: a navy pill,
  then a big coloured banner): a FLOATING LABEL, no plate (the station's icon with a drop shadow, the name 34 px
  shaded to the station's colour, `WorldUiController.STATIONS` top/bottom, a compact status pill; while READY the
  HUD's red "!" badge, a breathing icon, a glow and a light sweeping the pill); 5.2 studs + 150 px, the pixel part
  gone by 120 studs (`TAG_NEAR` / `TAG_FAR`), sized from the camera every frame (never from AbsoluteSize). It
  STANDS ON its point (SizeOffset (0, 0.5), canvas on the billboard's foot): the anchor's `TagY`, or `TagOffset`
  (Vector3), which wins; set it just above what the station is AND clear of the station's own signs (a name over a
  neon sign clashes), never one shared height. SUMMON hangs on the torii; FoodCart / SellBooth have an interim
  TagY (tips at y 20.1 / 21.6, over HOT RAMEN / HEROES) until their builders run. Status from `MenuController:StationStatus()`. Landscape `Leaderboard` v3 (1000 x 700, UI v5.9 `tools/ui/screens_v59.py`: ten cards in two columns, the
  avatar in a ring, the value in a pill under the name, a YOU bar; the owner rejected v2's thin rows; every
  element keeps PAD 12 inside its card, clear of the card's inner Bevel rim: after any change run
  `python tools/ui/board_fit_check.py` (edit mode: Roblox's own layout, the longest strings, 0 past a rim)),
  client `Controllers/HubAmbienceController`. The two entries below describe what the Sanctuary replaced.
- SANCTUARY (2026-11-22, superseded by plan 15; builder retired) (owner: make the summon plaza "even better"): `tools/studio/sanctuary.luau` builds
  `Map.Hub.Sanctuary` round the untouched prompt anchor `Hub.Shrine` (summon prompt, reach raised to 16, title lifted
  to +28): a gold-rimmed stone dais (d 50, top 0.2, level with HubSpawn's edge), a magic circle of gold/cyan light with a
  hexagram, runes and rising motes, an ornate pavilion (scaled 1.35: red pillars, corner-wedge pyramid roof with gold hips,
  a floating violet orb in halos), four pylons with light orbs, two burning braziers by the wish dragon. The old rings,
  decal, benches, two lanterns and kit shrine: `MapArchive.Sanctuary_v1`.
- FINALE (2026-11-22, owner: make the lane's end anime and professional; the reference game has no ending, its lane just
  grows): `tools/studio/finale.luau` (rerunnable; run after lane_border.luau) rebuilds `Map.Scenery.Finale` as THE SEALED
  GATE: a pier over the end bay from the lane's end (z 6278) with a small torii and glowing stone lanterns, two zone-17
  guardian dragons on plinths, and the END ITSELF (owner: "bigger and majestic"): a two-storey end wall (stone foot,
  plaster storeys with lattice windows, two tile roofs, top ~106, red 龍 banners), four towers to y 122 with large keeps,
  and the sealed gate (doors 128 x 111, black and gold, chained in an X behind a glowing seal with the kanji 封, a "TO BE
  CONTINUED" arrow banner, a two-tier gate roof). Behind it a layered light pillar (core + two faint sheaths, a ray
  burst on the water, five tilted halo rings, rising spark particles) with the hub's golden wish dragon coiled round it
  (the StoreAssets copy is Glass: the script recolours it gold). lane_border.luau no longer builds the end wall or its
  corner keeps. Its corner towers stand on the border (`CORNER_X` 185), the end wall 104..165; the guardian dragons at x +-47 in the bay. New zones "unseal" it. Old finale props: `MapArchive.Finale_v1`.
- ZONE GATES (2026-11-22, owner: the old torii mesh was "too big and fat", no detail): `tools/studio/zone_gates.luau`
  (rerunnable) builds a part-made myojin torii (`Torii`) in every `Map.Lanes.Zone_*.Gate_*` model: slim vermilion pillars
  at x +-87 (`PX`; 115 with three tracks, 175 with five: just outside the lane's kerb; owner: it must span the lane, not
  beyond) on black bases, a stone komainu on a pedestal beside each (x +-114, z gate-18), gold rings, nuki/shimaki/curved kasagi with gold
  caps, a framed plaque front and back, a sagging shimenawa with shide, two glowing lanterns; top about y 125 (was 198).
  Parts named `Accent` (plaque frame, lantern bands) and the plaque's TextLabel keep the zone builders' recolour/retitle
  working. Deleting a gate model's old mesh reset its pivot: the script reads and restores `WorldPivot`. Old meshes:
  `MapArchive.ZoneGates_v1`.
- ALL 17 ZONES ARE BUILT (2026-11-22), the lane runs z 160..6280. `tools/studio/lane_extend.luau` (one-off, run) cloned
  zone 6's floor kit eleven times; `tools/studio/lane_thresholds.luau` (rerunnable) lays the stone slot between kits.
  **SLIM ZONES (phase 3 of design/plan/10-slim-map.md, one zone at a time):** a rewritten zone's file starts with
  `-- LIB: side_lib`; `run_zone.py build <n>` then joins `tools/studio/zones/side_lib.luau` (not zone_lib) and runs one
  pass. side_lib's table `P` IS the cross-section (change a number, rebuild the slim zones), written in the
  THREE-track frame (lane edge 100) like every zone file: kerb x 100..104, terrace y -46 to x 172 (street 104..116,
  buildings facing the lane), a battered stone revetment 168..178 up to the shelf y -14 (178..206), the border wall
  206..220. **`P.SHIFT` 28 (two tracks, 2026-11-23): side_lib moves everything a zone builds 28 toward the lane** (terrain
  in `fill`, parts in `markSlim`; whatever stands inside the old lane stays, particle boxes are cut to the lane), so in
  the WORLD: kerb 72..76, terrace to 144, revetment 140..150, shelf 150..178, border wall 178..192 (lane_border.luau,
  top 26), the sea outside. A zone file's x numbers are 28 off the world's; never write `workspace.Terrain` in a zone
  file (use `fill`, which shifts). Zone 1's great wall reaches the lobby wall by `LOBBY_OUT = 262 + P.SHIFT`. Ground: thin flat terrain lawn;
  streets, kerbs, walls are parts. Placement by `front`/`put` with a claim registry (refusals and anything in the lane
  are reported). A slim zone sets attributes SlimZ0/SlimZ1/SlimWall* on its Scenery folder; lane_border.luau reads them,
  stands the wall on the zone's edge there and steps out to the old line (a cross wall) where it meets an old zone.
  After a slim zone: run lane_border.luau, and for zone 1 lobby_wall.luau. DONE: zone 1 (v2, 2026-11-22; v1 archived in
  `MapArchive.Zone1_v1_canyon`), zone 2 (v2: train with a station canopy, estate with wisteria trellises, farmhouses,
  shrines and bamboo on the shelves; v1 in `MapArchive.Zone2_v1_canyon`), zone 3 (v2: the terrace is a HARBOUR of real
  water behind a stone quay, ships at 1.45-1.5 scale, piers, a town on a deck, waterfalls; v1 in `MapArchive.Zone3_v1_canyon`,
  its zone_lib builder in `tools/studio/retired/`), zone 4 (v2: campus +X, city -X, towers and billboards on the shelves;
  everything resized to the terrace and under the wall), zone 5 (v2: touchline and two grandstands against the
  revetment, end plazas with the trophy and the striker, name boards and floodlights on the shelves), zone 6 (v2: the
  capital on cobbles +X, the village by a dirt road -X, floating grimoires, cottages on the shelves), zone 7 (v2: the
  exam +X with the testing gate across its end, the wild -X with the world tree and a pond; a light forest floor),
  zone 8 (v2: ice-blue Glacier walls, the starting town +X with the portal across its end, the monsters -X), zone 9
  (v2: the revetment IS the Wall: masonry, merlons, cannons and banners on the shelf; the Colossus over a -X bastion).
  Zone 10 (v2: a Tokyo street each side, road with parked cars, poles and wires; the chainsaw and the dog on plinths).
  Zone 11 (v2: an Italian town on cobbles, limestone walls with terracotta caps, the menacing katakana over the shelves).
  Zone 12 (v2: chessboard terraces, basalt walls with neon ember seams, a back rank of giant pieces -X, the throne +X).
  Zone 13 (v2: the standing city +X, the ghost town -X with the meteor, the crab monster, wrecks and rubble).
  Zone 14 (v2: the court +X, the outer town -X, the white city wall with an orange cap down both shelves, butterflies).
  Zone 15 (v2: purple basalt walls with neon rune seams, dark flagstones with rune lines, the hunters +X, the dungeon -X).
  Zone 16 (v2: the Shibuya crossing +X, the sorcerers -X, roads with zebra crossings and signals, neon screens).
  Zone 17 (v2, the last: a harbour with islands like zone 3, the arena, lookout and star balls +X, the corporation, dragon
  and fighter -X; its sides run on past the lane's end to the end wall, opening into the finale's bay). ALL 17 ZONES ARE SLIM
  (phase 3 complete, place version 683); since two tracks (plan 11 phase 3, place version 690) the border wall stands
  at x +-178..192 the whole way.
  After a Studio restart generated meshes load late: a capture can show them grey or missing; wait and look again. The retired zone_lib builders of rebuilt zones are in
  `tools/studio/retired/` (content and numbers to port). side_lib also has deck, afloat, sheetFall, floorKit, words, sign, paint, fence, scatter, and revetment
  options buttress (spacing) and wet (waterline). zone_lib (below) is now used by no zone; its numbers (x 160..368, terraces, gate
  pillars) are the OLD layout and the place is 60 in.
  Zones 3 to 17 share `tools/studio/zones/zone_lib.luau` (terrain profile, placement helpers, `floor{}`, `words`) and are
  driven by `python tools/studio/zones/run_zone.py`: `build <n> [--no-terrain]`, `store <Folder> "Key=prompt prefix" ...`
  (squares the generated models lying in Workspace and files them under `StoreAssets.<Folder>` with `TrueSize`),
  `inspect <Folder>` (mesh numbers), `check <map id>` (scripts), `audit <map id>` (overlaps, ground faults, anything in
  the lane), `look x y z tx ty tz` (parks the camera for a screenshot). Each `zone_NN_*.luau` is a `begin{}` spec
  (its `prev` table = the previous zone's `now`), placements, `floor{}`, `return finish()`; only zone 17 has `fall`.
  Map ids: 4 samurai_castle (Hero Academy), 5 hero_city (Blue Lock), 6 realm_of_legends (Clover Kingdom), 7 hunter_exam,
  8 isekai_crossroads, 9 wall_maria, 10 public_safety, 11 bizarre_streets, 12 shadow_council, 13 city_z, 14 soul_society,
  15 gate_of_shadows, 16 shibuya, 17 planet_of_gods (real water, like zone 3). Templates: `StoreAssets.Zone04_MHA` ..
  `Zone17_DragonBall` (never delete, all `generate_mesh`); old dressing of zones 4-6 in `MapArchive.Zone<n>_<id>_v1`.
  Terrain material colours are GLOBAL and every zone owns some: before recolouring one, grep the zone files for it.
  Since economy v2 (2026-11-26) all 17 are in `config.Zones` and every hero is catchable; zones past the player's rebirth
  band are SEALED (see ECONOMY V2 below). Their gate plaques and seal visuals still need phase D of plan 12.
- ZONE REWORK (2026-11-22): the owner rejected the first, fast build of zones 3-17 ("too vague without any details",
  "poorly made", buildings "not even placed properly") and ordered them redone ONE BY ONE, quality over speed. Zones 3 to
  17 were each rewritten: 12 to 20 unique generated models, paved streets and plazas, a set piece on a plinth facing the
  throw stage at each terrace's far end, dressed ledges and rims, and `audit` at 0 overlaps / 0 ground faults / 0 in the
  lane. The standard, the per-zone log and every lesson are in `design/zones/REWORK_PROGRESS.md`: READ IT before touching
  a zone. Zones 1 and 2 are the owner-approved bar and were not touched. Rules that came out of it:
  the gates' pillars stand IN the terraces (x 171..236, 35 either side of the gate's pivot, 45 studs into its zone), so a
  terrace is usable from Z0+82 to Z1+10; place with `place` / `try` / `row{}` / `scatter{}` / `plant` (they claim ground and
  report crossings), never by hand; a terrace's real ground is `TERRACE` = LY + 2 (-46), not LY; `pave` IS the ground (it
  cuts the terrain away under its slab), so rebuild WITH terrain after changing a paving layout; `floor{}` lays a kerbstone
  down the lane's edge of every non-sea zone; wait for `store` to print a model's real size before writing a row.

- ECONOMY V2 (plan `design/plan/12-gameplay-economy-v2.md`, owner approved 2026-11-26; build log in its section 15).
  Numbers: design inputs at the top of `tools/economy/econ_v2.py` -> `gen` -> `apply` (writes zones, rarities, gear,
  foods, slots, rebirths, pacing into `design/game.json`) -> `python tools/gen_characters.py` (heroes from
  `design/characters/lineup.json`: THE truth for a hero's zone and rarity) -> gen_config.py -> `python tools/gate.py`.
  Rules (pure, `src/shared/Core`): Roll = "1 in N" bands rarest first, luck divides N, the score on the card is BASE odds;
  Luck = food x depth x perfect x (1 + added free bonuses) x passes x server x lucky, capped at `Luck.Max`; Throw = the
  player AIMS at a zone (5th argument of ThrowRequest), the meter decides depth, zones past `RebirthReq` are sealed;
  Progress = gear / food / slots unlock by `profile.bestZone`, rebirth resets Power and Yen ONLY, training x4 below
  `profile.powerRecord`. Saves: `Profiles_v2` / `Profiles_Dev_v2`. Test panel: "Reach a zone", "Ready + rebirth".
  UI layer `tools/ui/screens_v51.py` (aim arrows, ODDS button, the ThrowOdds page). World: gate plaques by
  `tools/studio/zone_gate_plaques.luau` (rerun after a gate's Power moves); the SEAL on a closed zone is a
  client-local clone of `ReplicatedStorage.Assets.World.ZoneSeal` (`tools/studio/zone_seal.luau`,
  `Controllers/SealController`), never part of the map. Index zone pictures: `tools/ui/zone_shots.py`.
  Phases A to F are done (F = the playtest through all ten rebirths, log in section 15) and snapshotted: git tag
  `economy-v2` = place version 903. Not published: that needs the owner's word (and Game Settings max players 5). Phones are landscape-only (`init.client.luau` +
  `StarterGui.ScreenOrientation` LandscapeSensor). On the stage the HUD is hidden: anything the player must know
  there goes through a toast from ThrowController (`_sealHint` is the example), and a toast holds ~48 characters.
- FOOD AND TRAINING V2 (plan `design/plan/13-food-and-training-v2.md`, owner approved 2026-11-26; build log in its
  section 11; phases A (rules and wiring), B (the 51 food models and icons), C (throw feel; commit 3f88e12 = place version 939)
  and D (the training framework + grounds 1 and 2; commit 224c9e1 = place version 954; awaiting the owner's play) are built;
  E is DONE with SIX grounds (owner, 2026-11-27: keep six, no grounds 7 and 8; pair 1 commit a8184f9 = place version 964, pair 2 commit c4d74da = place version 972, six-ground share-out commit 5f76005 = place version 974); F (the playtest) is done; owner-approved and snapshotted: tag `food-training-v2` = place version 978 (not published). Numbers:
  `tools/economy/econ_v3.py` (`gen`, `apply`, `check` = the pacing gate, `cadence`, `table`), then gen_characters.py,
  gen_config.py, gate.py. Rules: 51 foods = 3 per world (Snack, Meal, Signature); food gives LUCK only (reach = Power);
  a food counts half in a world later than its own (`Core/Foods`); the throw auto-picks the best owned food for the
  landing world unless the player pinned one (`profile.autoFood`); each hero has a `Favourite` dish (not a flavour;
  iconic pairs in `design/characters/favourites.json`). Training: 57 rows = 19 tiers x 3 levels (`Model` = the tier's
  template); `Core/Beat` grades one tap per jittered beat (Perfect / Good), Focus 40 = an 8 s awakening; leaving it
  running is x1. Client: `Ui/FoodLook` is the one place that says which food is thrown and how it is drawn (every
  food has its own model and icon since 2026-11-27). Food art: `design/foods.json` (size, turn, throw class) ->
  generate_mesh with the prompt starting `FOOD_<id>:` -> `tools/studio/foods/food_lab.luau` (judging row) ->
  `install_foods.py` -> `tools/ui/food_icons_v2.py` (then `--sheet` and LOOK, then `--upload`). Flight by the
  template's `Throw` attribute: heave = level, spin = end over end, else a slow tumble. Saves: `Profiles_v3` (live) / `Profiles_Dev_v4` (Studio). NEVER rename a live store: real players' bases are in it (see PLAYER STATS + LAUNCH DATA).
- THROW FEEL (plan 13 phase C, 2026-11-27; log in the plan's section 11). `src/client/Fx/FoodFx.luau` is the ONE
  place that says how a food is thrown: Snack = `ThrowTrail_Basic` + `Land_Impact`; Meal = `ThrowTrail_Meal` +
  `Land_Meal` + `Aroma_Meal`; Signature = its own `Sig_<id>_Trail` / `Sig_<id>_Land` + `Aroma_Signature`, a sting
  and an accent sound; a favourite dish adds `Favourite_Burst`. Per-food data: `design/foods.json` (`throw`,
  `land`, `accent`) -> `python tools/gen_food_feel.py` -> `src/shared/Config/FoodFeel.luau` (GENERATED; also the
  dish's own colour, taken from its icon; `--check` is a gate step and fails if a Signature dish lacks an effect
  or a sound). Effects: `assets/vfx/builders/build_food.py` (+ `tools/make_food_tex.py`) -> `tools/upload_tex.py`
  (new textures -> `ids.json`) -> `tools/pack_all.py` -> run `work/vfx/build_templates.luau` in edit mode.
  A FLIGHT EFFECT MUST RIDE WITH THE FOOD (`LockedToPart`, born behind the food): at 125 to 2,100 studs a second
  nothing left in the world is seen and a Trail's texture never reads. JUDGE IN THE GAME with
  `tools/studio/foods/fx_judge.luau` (client datamodel of a play session: `_G.FxJudge.fly(id)`, `.land(id, t)`
  freezes the burst, `.rest(id)`, `.stop()`), at QualityLevel 21: soft glow / "hot" flame sprites that look fine
  in the sim fuse into a pale cloud in the game (use the cel sprites), and a flipbook laid flat on the floor
  draws as a broken arc (use a ring sprite). The food in the hands on the throw spot: `ThrowController:_tickHeld`
  + `Fx/FoodHold` (the aiming camera is BEHIND the player: holds must read from behind). Sounds were picked from
  measured loudness curves, never heard: `SoundController` `STARTS` (skip a clip's lead-in) and `CAPS`.
- TRAINING GROUNDS (plan 13 phase D, 2026-11-27; log in the plan's section 11). A base's two courts each show one
  ground (`Core/Grounds`: the two newest opened by rebirth; before rebirth 1 the right court shows the Waterfall
  LOCKED). Built: ground 1 Striking Post (game `ring`: tap as the ring lands), ground 2 Waterfall Focus (game
  `breath`: hold, let go on the gold), ground 3 Boulder Breaker (`sweep`: tap as the needle crosses the gold zone)
  and ground 4 Thunder Peak (`reflex`: tap the rod the lightning marks; `Lanes`, `Lead`, `React`, `LaneClips`),
  ground 5 Gravity Chamber (`rhythm`: tap the notes, leave the REST, `Rests`) and ground 6 Spirit Orb (`charge`:
  a long hold, `MinHold` 2; the orb rides on the trainee's hands; a piece's colour is its attribute `Energy`);
  there are no more (the owner dropped grounds 7 and 8). The 19 gear tiers are shared out 3 / 3 / 3 / 3 / 3 / 4
  (`econ_v3.py` `GEAR_GROUND`; templates post T1-3, falls T4-6, boulder T7-9, peak T10-12, gravity T13-15, orb T16-19)
  and a ground opens at the rebirth tier where its first tier's world is reached (0, 1, 2, 4, 5, 7), so the gear's own
  ground is always on show (a ground with no template shows nothing and its prompts are off). Per-ground data is in `tools/economy/econ_v3.py` `GROUND_FEEL` (clips, `Marks` = the clip's rep
  times, `Contact`, `MinHold`, `Hint`) -> `apply` -> gen_config. Rules: `Core/Beat` (`gradeHold`, `focus` scaled by
  beat length, `upcoming`, `clipAt` = the clip run so its reps fall on the jittered beats, `lane` + `gradeReflex`). Server: `TrainingService`
  (a session per court, stand point from the set piece's `Stand`, attributes `TrainPlot` / `TrainCourt` / `TrainAwake`
  on the character); `PlotService:_showGrounds` stands `Assets.Grounds.Ground_<id>_T<tier>` on the anchor `Ground<court>`
  (removes `L2` / `L3` below that level and `Lock` when open, moves the prompt holders `TrainSpot<court>` and
  `GearSign<court>` onto `Stand` and `Sign`, writes the board). Client: `Controllers/TrainingController` (camera,
  clip sync, tap / hold / lane input, Focus bar; UI v5.4 `tools/ui/screens_v54.py`), `Controllers/GroundController` (the
  awakening show for EVERY player from the attributes, the reps (`STRIKE` = the grounds where a blow lands on a
  target), the rod marks, the boulder's cracks, the waterfall's sound), `Ui/GroundLook` (the card
  model `Show_<id>_T<tier>`). Set pieces: `tools/studio/grounds/` (`ground_lab.luau` gathers generated `GROUND_<key>`
  models -> `python tools/studio/grounds/run_build.py` clears and builds EVERY template with the effect texture ids;
  `preview.luau` stands two on a base, take them away before a play test; `court_setup.luau` was the one-off that
  made the anchors). Effects `assets/vfx/builders/build_train.py`, judged with `tools/studio/grounds/fx_judge.luau`;
  sounds measured with `python tools/studio/sfx_probe.py <candidates.json>` (play session). `python tools/ui/build_ui.py
  --only TrainingBar` rebuilds one screen (a full run rewrites every screen's sample text from today's config).
- FINAL POLISH (owner, 2026-11-27, after playing; NOT yet approved or saved). ONE throw spot for everyone in the
  middle of the open stage (config `World.PlotTrack` all 1.5; the five spots, rings and signs are in
  `MapArchive.ThrowSpots_v1`): stepping onto the stage (`World.onStage`) glides the player there
  (`ThrowController:_enter`), the HUD's THROW button brings them from anywhere (`ThrowController:GoThrow`, remote
  ThrowPad "go"), whoever stands on the spot is hidden from the others (character attribute `OnThrowSpot`,
  `_tickGhosts`), and after a catch the server sets the player down in front of their own base (ThrowPad "home",
  `World.home`) with the hero in their hands. Flight 3.2 to 5.6 s; a reveal can be skipped only
  `Throw.SkipAfterLandSeconds` after the food lands (`deps.landed`). UI v5.5 (`tools/ui/screens_v55.py`): the hero
  bar (`Controllers/HeroBarController`: five tiles + page buttons, a tap stores a placed hero or places a stored
  one; NO sideways scrollers, the fit gate forbids them), THROW, and STORE HERO while a hero is carried; the
  training screen hides the HUD (`SetCinematic("training")`), has a slim strip, a small UPGRADE READY pill, a
  floating "+N" with the power icon (`_repPop`) and star bursts on a grade (`_burst`). World:
  `tools/studio/final_polish_world.luau` (rerunnable: archives the spots and the hub's cherry trees with their beds
  to `MapArchive.HubSakura_v1`, and gives every pedestal ONE body: 15 to 28 had two, 29 to 42 none). The bases
  were NOT moved closer: the THROW button and the trip home replace the walk.
- UI V5.6 (owner's second polish review, 2026-11-27; NOT yet approved or saved). THE LOOK is mp4's: every button,
  card, window, bar and tile has ONE dark ink outline (`mp4.INK`), cards and windows a light rim just inside it (`Rim`
  frame, never under a layout), text strokes half a pixel heavier; buttons no longer carry the `Rim` attribute.
  Screens are `tools/ui/screens_v56.py`: the hotbar (five dark tiles in a rim of the rarity colour: `Earn`, `Key`,
  `OnPlot` / `InBag`; keys 1 to 5; no box, no count), THROW centred over it; the training screen after the owner's
  reference (`LevelBar` + `StopButton` + `TitleChip` + `RepChip`; the HUD STAYS while training, only the hotbar and
  THROW hide: `HudController:SetTraining`); the game picture is ONE glossy `TapFace` button the `Shrink` ring closes
  onto, Focus is five stars (`FocusBar.Star1..5`), with NO card behind them (the owner rejected a panel there);
  `RepPop` is a hidden template the client clones per rep. LEVELS (`Core/Levels`, display only): ten to a title, a
  square curve inside each rank. "Bench" is BACKPACK in everything the player reads (keys, remotes and `IconBench`
  keep their names; the icon's picture is a backpack; the game pass on Roblox is still named Big Bench).
- UI V5.7 (plan `design/plan/14-ui-polish-v57.md`, 2026-11-27; NOT yet approved or saved): every button and card
  face has TWO strokes, the ink `Stroke` and an inner `Bevel` (`BorderStrokePosition` Inner + `BorderOffset`, a
  white top-lit gradient on buttons, a pale ring with a gap on cards); code that recolours a face's outline must
  skip the stroke named `Bevel`. Display text of 18 px and up carries a `TextShade` gradient. Training: Focus is
  `FocusRing.Seg1..20` round the TAP button (beside the picture, scaled, round `FocusDial` in the other games);
  `TrainingController:_shock` (Perfect / Good), `_screenFlash` (every 5th combo), `_levelUp` (zoom, flash,
  `LevelBurst`, `PowerUp_Burst`). Hotbar tiles: slate, `Earn` / `Key` / `Tag` (mutation or rarity from Rare).
- UI V5.8 (owner's third review, 2026-11-28; NOT yet approved or saved): screens are `tools/ui/screens_v58.py`.
  HOTBAR / BACKPACK / PLOT (owner 2026-11-28, the reference's tool bar): a hero is on the plot (slot > 0), on the
  HOTBAR (slot 0 and `hero.bar`, at most `Config.Plot.HotbarSlots` 10, `Core/Squad.onBar`) or in the BACKPACK
  (slot 0, no `bar`). A HAND throw's catch goes on the hotbar (`Grant(..., source, toBag)`; the backpack when the
  bar is full) AND into the hands (`SetCarry(..., keep)`), and under a fade the player is set down at their base's
  entrance facing it (ThrowPad "home"). A hero never caught before (`result.isNew`) cannot be skipped
  (`ThrowController._revealNew`, ThrowSequence `noSkip`). Other players' throws are NOT sent (no ThrowSeen).
  Stepping on the stage or THROW: the screen goes dark FIRST, then the player is set on the spot (ScreenFade.dip's
  `midway`); no glide. A hand catch's reveal ENDS on a fade to dark from the hero (ThrowSequence `exitFade`,
  `ScreenFade.cover`); the controller moves the player home in the dark and lifts it (`ScreenFade.uncover`).
  The flight camera stays above the hub's floor while it is over the hub/stage (zone-1 throws were filmed from
  below the ground). THROW METER v5.8: the OLD gradient tube (the owner rejected a framed case), 84 wide, corner 18, a gold
  `PerfectBand` with a star and a `PerfectChip` 14 px to its left, `MeterMarker` inside the tube (4 px in),
  `FoodIcon` left of the tube above ODDS: nothing touches the tube (`GAP` 14). ODDS beside the tube's foot, the
  close X above the zone arrow. LUCK BOOST CARD (`LuckBoostCard`, right strip under the X; owner: "just the
  normal luck", NOT the game pass): sells ONE Lucky Throw (product `LuckyThrow1`, x`Throw.LuckyThrowLuck`, floor
  `Throw.LuckyFloor`), always up; clover on turning rays (UiFx, Epic pace), a spinning gold shimmer on the face's
  Bevel, a Robux button (`MenuController:Prompt(row, false)`) and DETAILS (opens the Store, lifting the spot's page
  block). A bought throw switches LUCKY on at once (`_luckSeen`). `IconRobux` now points at IconRobuxBig's upload (the small one's upload
  drew BLANK on every Robux button). A tile or key 1-5 sends SquadAction "hold" (hotbar heroes only,
  into the hands, `PlotService:SetCarry(..., keep)` = no timeout), the held tile again "drop"; PUT IN BACKPACK
  ("bench") takes it off the bar; the Squad page's EQUIP ("equip") brings a backpack hero onto the bar (UNEQUIP =
  "bench"). Placing from the bar clears `bar`; a swapped-out hero takes its place on the bar. Going to the throw
  spot with a hero in hand puts it away (ThrowService SetPad). Auto Throw still seats. Hero `src` records where a
  hero came from. Portraits: `Viewports.framePortrait` finds the tile up to one holder frame above the viewport
  (the Squad cards' PortraitTile > Content > Thumb), insets the picture inside it and draws a thin outline over it.
  PLOT BADGE: `WorldUiController:_badge` hangs `PlotBadge` (avatar headshot via rbxthumb, name,
  income) 30 studs over every owned plot. Training boards say three short lines (name, "+N / REP", "UPGRADE x"). STOP AUTO
  (`HudFx.AutoStop`, its CELL is shown/hidden) stays up while Auto Throw runs, also over the cinematic; X /
  Backspace stops auto too. Stepping on the stage or THROW fades the screen (`Fx/ScreenFade`, its own ScreenGui)
  and starts on the spot behind the shoulder (`_snapCamera`). Training: FocusFull 20 (was 40), PerfectWindow 0.16,
  GoodWindow 0.32 (`econ_v3.py` BEAT; TAP_TYPICAL / TAP_PERFECT follow `Beat.rate`); the TAP button is lime just
  before the beat and green through it, and the Focus ring's track lights green (`FocusTrack` stroke). Toasts and
  FoodShop: a category rail (`Cat<All|Snack|Meal|Signature|Owned>`) and AUTO
  PICK (`AutoPick`). Rebirth keep/lose are tiles (`LoseYen` / `LosePower`; tile colours set by `Pages/Rebirth`).
  The SlotSign canvas is 736 x 964 = the anchor's face (the cream board is 6.24 x 4 of it).
  NO TIMER BARS (the owner tried them on toasts, announcements and the NEW FOOD card and rejected them, 2026-11-28):
  the older toast pill (v44 template; HudController makes it hug its words), TOAST_SECONDS 5 (was 3.2),
  NOTICE_SECONDS 12; TOASTS hold the very TOP centre (`TOAST_TOP` 12, over everything; owner: "always on top of the screen"); the hint, the announcement and the notice card step down under them while any shows (`_placeToasts`, attribute `BaseHome`; the announcement's entrance reads `HomePosition`). The NEW FOOD / REBIRTH READY NOTICE CARD is the old wide one (400 x 124, top centre, y 106; the owner rejected a narrow top-left corner card) with a gold `NoticeTimer` bar along its bottom that drains over NOTICE_SECONDS and takes the card with it; it waits out an announcement (the banner is 760 wide) and gets its full time again after. While a purchase or its celebration is up (`Celebrate.busy()`) the throw spot neither throws nor keeps its full-screen tap area (it ate the reveal card's taps and threw). FoodShop shows ALL 51 foods (locked ones name their zone), `WORLD n`
  chips, `CategoryHint` over the cards, kind chips painted by role (Snack green, Meal blue, Signature gold),
  `LuckText` "x1.45 LUCK" + a `HalfTag`. Hotbar: "$150/s", the tile's face gradient in its rarity colour, the tag
  = mutation, else size, else rarity. Hero Index location cards: `Ui/ZoneStyle` (a palette per zone; a turning
  gradient outline, the fill, a wash, motes and a shine, animated only while the Index is open).
- LANE GROUND (owner 2026-11-28: the two tracks "feel weird", only the ground; NOT yet saved): the lane has NO
  visible tracks. `tools/studio/lane_ground.luau` (rerunnable, dry by default via `_G.LaneGround`) took every floor
  kit's strips, distance bands and signs, red kerbs and narrow pavings to `MapArchive.LaneTracks_v1` (850 parts,
  never delete) and laid ONE slab per zone named `Paving` (attribute `LaneGround`; a clone of that zone's paving:
  its colour, material and texture), 144 x 4.06 x 354, top -35.64 = the old pavings' top, in its own SLIM LodChunk.
  Gates, thresholds and the zones' own edge kerbstones are untouched; landings still use `World.trackX`/`laneX`
  (nothing reads the kit's parts at runtime). Zone builders' `floorKit()` still recolours `Paving` and skips the
  missing strips. Checked: 4,590 downward rays over the lane all hit -35.64.
- PERF PASS (plan `design/plan/17-performance-pass.md`, 2026-11-28; NOT yet approved or saved): `WorldUiController`
  flattens a leaderboard into ONE CanvasGroup (`FlatBoard`) when the camera is over 70 studs away (live GUI again
  under 55): the three boards were 514 of the 610 UI draw calls seen from the bases. `Controllers/DetailController`
  is the world side of Low detail (shadows, bloom, sun rays off; map emitters at half rate) and switches Low detail
  on ONCE for a device under 25 fps for 2 x 20 s (`settings.autoLow`; Studio test: workspace attribute
  `TFAAutoLowTest` = grace seconds). A live server drops `ReplicatedStorage.Assets.Anims` KeyframeSequences whose
  clip has an uploaded id (`init.server.luau`; Studio keeps them, attribute `TFAStripAnims` tests it): ~34k
  instances no player downloads. Compare draw calls / triangles (`SceneAnalysisService:GetTriangleCompositionAsync`):
  they repeat exactly; MicroProfiler milliseconds are only valid with Studio in front.
- Driving a playtest over MCP: move the character on the SERVER datamodel (a client-side teleport does not
  replicate; the throw is then refused "not on own throw pad", printed only with workspace attribute `TFADebug`),
  then fire the remotes from the Client datamodel in a `task.spawn` and log into a StringValue (output from a
  yielding call is dropped). In the Device Simulator `user_mouse_input` clicks off-target: hit-test with
  `PlayerGui:GetGuiObjectsAtPosition` instead.

- BEGINNER GUIDE (plan `design/plan/18-beginner-tutorial.md`, 2026-11-28; NOT yet approved or saved): a guide
  character (the owner's avatar FROZEN as the picture `GuidePortrait`: `assets/ui/guide/src/guide_avatar_bust.png` ->
  `python tools/ui/guide_art.py --upload [--force]` -> `tools/gen_icons.py`; name `config.Guide.Name`) talks a new
  player through SEVEN steps (`Core/Guide`, owner 2026-11-29: stage, ONE throw, place, train to level
  `Guide.TrainLevel`, claim daily, buy food + AUTO PICK on, index; no backpack lesson; the daily comes before the
  food because its yen (5 min at the 5 yen/s floor) pays for the dish; old nine-step counts are remapped by
  Schema v3). `profile.guide` / `guideOff`; the server only moves it
  past steps whose fact is on the save (`StateService:_guide`) and gives 1 Lucky Throw at the end. Client:
  `Controllers/TutorialController` (the step's view is worked out from live state every 0.2 s), `Ui/GuideUi` (the
  dialogue box with typewriter, the tapping hand, the one-hole spotlight; screen `Guide`, `tools/ui/screens_v61.py`,
  which build_ui imports), `Fx/GuidePath` (the ground trail along DESIGNED routes, never pathfinding). A new profile
  starts with AUTO PICK OFF. While the guide runs: no notice cards, no pedestal toast, no Lucky Throw / 2x Training
  cards; pages open under the box (`Screens.setTopReserve`). Test: TEST menu > GUIDE RESTART, or `wipe`.
  Traps found: a Beam's texture TOP lies at Attachment0; any Beam LightEmission draws it additively (dark outlines
  vanish); the hub walk's paving is non-collidable (raycast for the first VISIBLE part); a frame with ZIndex below 0
  on a ScreenGui drew far too faint. SPOTLIGHT (2026-11-30): a 4000-px UIStroke cut-out draws MISPLACED on a phone
  (and its rim not at all); it is four plain sheets round ONE hole, in the Guide canvas like the hand, every edge
  on WHOLE canvas units (a UDim offset is an integer: a position and a size rounded apart left a hairline), and the
  Guide ScreenGui has ClipToDeviceSafeArea off so the dim reaches under a notch. The dialogue line is Fredoka One.

- OWNER FIXES (2026-11-29; NOT yet approved or committed): the training "+N" pop rises from the screen's middle
  (`TrainingController` `POP_HEIGHT`, sides alternate). A court shows the ground of the gear's NEXT upgrade when the
  gear lags behind the rebirths (`Grounds.shown(cfg, rebirth, gear)`, every caller passes the gear) and its prompt
  offers only its own ground (`Grounds.offer`: next / max / ahead; the confirm dialog's `blocked` shows MAX LEVEL or
  NEEDS TIER n). Store-card-only aura trims: design/auras.json `card` (hero -> emitter -> share, 0 = off) ->
  `Auras.Card`, read only by `Ui/CardAura` (Aizen's pressure streaks are off on the card). Gravity Chamber notes:
  beat n keeps frame Note((n-1)%6+1) (re-assigning all six at once drew a frame half-updated: the hit note flashed
  back); a hit pops and fades on the Hit ring, its stars and shockwave come from there. The Sanctuary statues wear
  their aura via `Vfx.aura` (HubAmbienceController, the normal budget). Throw release: `Fx/ThrowRelease` (own
  ScreenGui, ONE fixed spot mid-screen; owner rejected the burst at the marker: PERFECT = white blink + gold word
  slammed and shaken + one hit sound, NICE = a small word), hand throws only. A hand catch always goes into the
  hands AND onto the hotbar (ThrowService `held`): a full bar sends its weakest hero to the backpack (`Squad.weakestOnBar`, never premium,
  never the held one; result field `bumped`, toast). Food Shop: WORLD tag text in `ZoneStyle.tag(world)`; a locked
  food wears a veil + gold-ringed padlock + "REACH WORLD n" over its art (FoodShop `setLocked`). Previewing locks
  needs powerRecord lowered too: Schema raises bestZone from powerRecord on load. Trap: a TweenService tween made
  with a delay CANCELS a running tween on the same property at once; start late tweens with task.delay.

- LOADING SCREEN (plan `design/plan/19-loading-screen.md`, 2026-11-29; NOT yet approved or committed): `src/first/`
  -> `ReplicatedFirst.Loading` (LocalScript, the boot + watchdog) + `Screen` (ModuleScript: the code-built GUI, bar,
  tips, stills, hub camera tour, SKIP, the hold on the player; NO ReplicatedStorage dependency, keep it lean).
  `Controllers/LoadController` reports the stages (data, ui, world, sound) and ends it; CRITICAL work (state, own
  plot, Guide/HUD pictures) is never skipped, the rest carries on in the background after SKIP or a cap. Anything
  that must not start under it waits on `Shared/Boot.wait()` (player attrs `TFALoading` / `TFALoaded`; the guide
  does). The HUD is hidden by `SetCinematic("loading")`. Studio tests: workspace attributes `TFALoadSlow` (seconds
  per batch) and `TFALoadConnect` (seconds of pretend connect, shows the stills): REMOVE both before saving.
  The title is the owner's LOGO (`assets/ui/logo/logo.png`, id in `assets/ui/logo/ids.json`, Screen `LOGO_ID`).
  v2 (owner 2026-11-29): glass panel + step chips + rice ball on the bar; loading music = Creator Store id in
  Screen (`MUSIC_ID`, APM "Bells and Harp (b)"), the home music waits for `Boot.ready()` (SoundController
  `_wantMusic`); the end is a curtain wipe: `Released` fires under the curtains (camera, HUD back), `Reveal` when
  they lift, `TFALoaded` when they are gone (the guide then waits 0.9 s more). A UIGradient on a TextButton tints
  its own Text: put the words in a child label.
  Trap: `rojo serve` does not pick up a change to default.project.json: restart it and press Connect in the plugin.
  Trap (2026-11-30): the Rojo PLUGIN can drop its connection (a WebSocket error in its panel) while `rojo serve`
  keeps running: nothing syncs, and play tests run OLD code. Check `netstat -ano | grep :34872` shows ESTABLISHED,
  or read a new line of your script's Source in Studio, before trusting a play test; press Okay, then it reconnects.

- UI V6.4 (owner 2026-11-29, `tools/ui/screens_v64.py`): INDEX is in the RIGHT column (chat covers the top-left).
  The right column (STORE, DAILY, GIFT, INDEX, REBIRTH, y 113) is AUTHORED at 64 px a button so five fit between the
  Store's close button and the jump zone at 1280 x 720; `Ui/Screens` draws it x 72/64 (`RIGHT_GROW`), on a touch
  screen only as far as Roblox's REAL jump button allows (`jumpTop`). A carried hero of ANOTHER player is not drawn
  while that player stands hidden on the throw spot (CarryController, character attribute `OnThrowSpot`).
- MOBILE HUD, PLOT BADGE, GIFT, ZONE PICKER (plan `design/plan/21-mobile-hud-gift-aim.md`, 2026-11-29; NOT yet
  approved or committed). `Ui/Screens.coreArea` = Roblox's top-left buttons in canvas px (TopbarInset is SCREEN px,
  AbsolutePosition counts from under the bar: add GetGuiInset; measure on the HUD's ScreenGui, a closed page's box
  is stale); the HUD's left stack starts under it and page windows keep its room free. On a touch screen under 600
  px tall `layoutHud` grows the HUD (UIScale `PhoneScale`: buttons 1.18, stats 1.06, hotbar/THROW 1.12). The 2x
  TRAINING card is placed from the HUD's real LeftColumn. Plot badge: 18 studs, clamped by screen height, tap =
  `ThrowPad("base", i)` under a fade. Aim gear (clone of BtnSettings in PowerCounter) -> `Pages/AimPicker`,
  `SettingSet("aim")`. Gift screen `Pages/Gift` (+ remote `StoreGiftInfo`), screens `tools/ui/screens_v62.py`.
  Studio tests: `Players.LocalPlayer.UiTestOpen:Fire("<Page>")` opens a page (simulator taps land off target),
  player attribute `TFAGiftSelf` (true / "items") lists yourself on the Gift screen.
  HOTBAR v6.2: tiles keep 72 in the spec (16:9 thumbstick rule); `layoutHud` grows the bar (phone 1.3, mouse 1.15,
  touch: left edge right of 27%); money / tag TextScaled inside the tile; `HeroBarController` `TierRim` = a turning
  gradient in the mutation's colours, else the rarity's from Rare up, plus a light sweep from Legendary / any mutation.

- OWNER ADMIN PANEL (plan `design/plan/22-owner-admin-panel.md`, 2026-11-29; NOT yet approved or committed):
  - Server: `OwnerService` (remotes `OwnerAction` / `OwnerReply`) checks the owner ALONE (`Core/Owner`: RealSwertz's
    user id; no Studio testers, not the config's AdminUserIds) on EVERY call and keeps an audit log (last 200).
  - Client: `Ui/AdminPanel` v2 (code-built, a centred modal; Esc closes), opened by the gold crown bottom-right or F3. Sections: DASHBOARD,
    PLAYERS (target), GIVE, NERF, MODERATE, ME, LOGS.
  - Timed locks are player attributes (`TFALockTrain` / `TFALockThrow` / `TFAFrozen`), never saved; Training- and
    ThrowService refuse under them.
  - The TEST panel (DevPanel / AdminService dev commands) also works in a LIVE server for the owner alone (their real
    save!); receipt / restricted / trailerfocus stay Studio-only.
  - Bans use `Players:BanAsync`. Test clicks with `user_mouse_input` x/y are in GUI-inset space (screen y - 58):
    use instance paths (`Window.Rail.Rail_<key>`) where you can.

- TAB PLAYER LIST (plan `design/plan/23-player-list.md`, v3 2026-11-30; NOT yet approved or committed; the owner
  rejected v1's centred window and v2's left drawer in my own style): `Controllers/PlayerListController` is a
  code-built DRAWER that slides in from the RIGHT, stops just left of the HUD's `RightColumn` and no lower than its
  foot (ScreenGui `PlayerList` DisplayOrder 17, `Drawer`; plus a `PlayersChip` in Roblox's top bar). Built from the
  game's own look (Luckiest Guy + ink outline + Nudge + TextShade, Cell -> Face insets so no outline leaves its box,
  glossy buttons with lip and bevel, #232870 row cards). Ranks by Income / Yen / Rebirth / Caught; a tap opens a row
  (six tiles + VISIT BASE / ADD FRIEND / PROFILE); open places carry their own INVITE. Data: server `RosterService`
  writes public Player attributes `TFA_*` once a second. AFTER ANY CHANGE run `tools/studio/playerlist_fit_check.luau`
  in the Client datamodel of a play session (bounds incl. outlines, text fit, overlaps, other screens covering it,
  place): it must say 0 problems, on desktop AND in the phone emulator. Studio hook:
  `LocalPlayer.PlayerListTest:Fire("open" | "close" | "sort", i | "pick", userId)`.
- PLAYER STATS + LAUNCH DATA (2026-11-29): the LIVE stores are `Profiles_v3`, `LB_Yen_v1`, `LB_Caught_v1`,
  `LB_Rarest_v2` (Studio: `Profiles_Dev_v4`, `LB_*_Dev`). A switch to fresh stores was made and UNDONE the same day
  before it was published (owner: real players had already built their bases): NEVER rename a live store; a save's
  shape changes through `Core/Schema` (VERSION + a migration step), never a new store. Lifetime
  stats live in the profile's `stats` (Schema): playSeconds (EconomyService tick), sessions / firstJoin / lastJoin
  (StateService OnLoaded), longestSession (OnReleasing), robuxSpent (Roblox's CurrencySpent) / purchases (StoreService
  receipts), passesBought. Counters and unix times only, never a growing log; per-event detail goes to AnalyticsService
  (TelemetryService). RIGHT TO ERASURE: everything about a player is the key `p_{UserId}` in `Profiles_v3` plus the key
  `{UserId}` in the three LB stores, plus `g_{UserId}` in `GiftInbox_v1`; the owner sets those as Creator Hub
  erasure templates (Data stores manager > RTBF Deletion).
- GIFTS (2026-11-29, launch): a gift whose receiver is not in the buyer's server goes to their GIFT INBOX
  (`GiftInbox_v1` / `GiftInbox_Dev_v1`, Core/Gifts, StoreService `_sendGift` / `_claimGifts`: opened on join
  or at once via MessagingService `TFAGiftInbox`); entries carry the purchase id, opened ids live in
  `profile.giftsClaimed`. The approved receiver is saved on the buyer (`profile.giftTarget`) so a retried
  receipt still knows them. A receiver who already owns the pass, or no receiver, = Lucky Throws worth the
  price (`Gifts.compensation`). Touch: `Screens.touchPad` gives small buttons a 44 px tap area on touch
  screens (containers grow + UIPadding; painted buttons get a `TouchHit` sibling). Thunder Peak's lanes take
  the D-pad and X / Y / B. Pre-release test hooks
  (TFADataFail, receipt, restricted) and the trailer Director were removed before launch (git history has them).

## Known traps on this machine

- STUDIO DIES WHEN THE PC RUNS OUT OF MEMORY (2026-11-27: another app held 36 GB; "paging file is too small", then
  Studio was gone mid play test at graphics level 21). Team Create had kept every edit. Check first
  (`(Get-CimInstance Win32_OperatingSystem).FreeVirtualMemory`, under ~3 GB is too little for a play test at level
  21), tell the owner what is holding the memory, and relaunch with
  `RobloxStudioBeta.exe -task EditPlace -placeId 106586376894468 -universeId 10776373502` (the MCP gets a NEW studio
  id; the Rojo plugin reconnected by itself). `settings().Rendering.QualityLevel` is a Studio setting and survives:
  set it back to Automatic after judging.
- An Attachment's `WorldCFrame` set BEFORE it has a parent is taken as its local CFrame (the waterfall's beams stood
  13 studs up in the sky). A Beam's width lies along its attachments' Y axis, not Z. A generated mesh with a texture
  cannot be tinted through `Color`.
- A script tab left open in Studio makes `screen_capture` return a blank dark frame with only the corner axes (the
  3D view is not the active tab): close the tabs (`ScriptEditorService:GetScriptDocuments()`, `doc:CloseAsync()` in a
  `task.spawn`) and capture again. A test command that jumps rebirths (`best <n>`) plays the rebirth cinematic for
  several seconds: wait about 10 s before starting a training session, or the cinematic's end takes the camera.
- `VirtualInputManager` is closed to `execute_luau` ("lacking capability RobloxScript"): to play a training game in a
  test, fire `Players.LocalPlayer.TrainTestInput` (a BindableEvent TrainingController makes only in Studio:
  `Fire("press", lane?)` / `Fire("release")`) from the Client datamodel when the HUD shows the moment; it goes through
  the real input path. A `screen_capture` lands several seconds after the call that precedes it: to catch a moment,
  read the time left from an attribute, return about 4 s early and take five or six captures in one message.
- A ROTATED GUI image that crosses a clipping edge (an ancestor's ClipsDescendants, or the screen) is NOT DRAWN at
  all (the luck card's 250-wide turning rays on a 190 card never showed): keep every turning sprite inside its card.
- A Neon part in a pale colour blooms to white (and a Neon ball draws as a flat disc): give Neon a saturated colour and
  build a glowing ball as a lit ball under a transparent Neon shell. A particle is always SQUARE, and VelocityParallel
  runs the texture's UP along its travel: a line that must fall or rise straight needs an upright line in a square
  image (`tfa/speed_line`), not the library's slanted streak. A ProximityPrompt can be pressed with `prompt:InputHoldBegin()` / `InputHoldEnd()`.
- VIEWPORTS AND PARTICLES (measured 2026-11-28): a ViewportFrame draws no ParticleEmitter, Beam or SurfaceGui; a Decal
  draws in one only on a part with Transparency below 1 (0.999 works), and `Decal.Color3` above 1 brightens it. A particle
  of Size s is drawn 2 s studs across; Squash q scales width by 2^-q, height by 2^q. In this Studio build a CanvasGroup
  did NOT clip its children at all, while a plain Frame's ClipsDescendants clipped rotated children and rounded corners.

- A `GeometryService:UnionAsync` result keeps its FIRST part's CFrame: its Position and Size do not say where the geometry
  is. Measure a model BEFORE merging (attribute `TrueSize`, pivot at the base centre) and place it by its pivot, never by
  its parts' boxes (the zone-1 houses floated 8 studs until this was fixed).
- Studio's `generate_mesh` is the best source of hero props here (keeps, trees, statues beat every free store model
  tried) but it makes one OBJECT, not scenery: ask for one stone head, not "a cliff with five faces" (that came
  back as a pillar ringed with heads). The word "ninja" tripped its moderation filter.
- `generate_mesh` inserts its model TURNED TO FACE THE CAMERA: a template stored as it comes carries that yaw (zone 2's
  were 15 degrees off: a skewed mansion, carriages pointing off the rails). After storing generated meshes run
  `tools/studio/zones/square_templates.luau`; squared, a generated mesh fronts to -Z. Two meshes generated apart do not
  share a scale either (the locomotive's and the carriage's wheel gauges differed): measure, do not assume.
- Every zone's floor kit stops 6 studs short of the next (`tools/studio/lane_thresholds.luau` lays a stone threshold in
  each slot); anything that deepens the trench exposes such slots as void.
- Terrain written from a height map comes out as stairs on anything steeper than 45 degrees: fill each voxel by its
  distance to the surface, not its depth under it (see `zone_01_naruto.luau`).

- FREE MODELS CAN CARRY MALWARE. The owner's aura/VFX packs held a hidden `Runtime` Script +
  `ScreenBuilder` LocalScript (deep under `RuntimeInput.RuntimeInputContext...`) that runs only in Studio
  and shows an "overlay window" asking the developer to paste code into the command bar (a backdoor
  installer). Removed 2026-11-15 (8 copies). Before using any imported model: list every LuaSourceContainer
  in it, delete anything you did not write, and never run code a model's UI tells you to.
- The lane is 6,120 studs; streaming radius 1024 (min 64, `StreamOutBehavior` Opportunistic, since plan 11 phase 4):
  anything shown far down the lane needs the server's `ReplicationFocus` moved there (ThrowService `_focus`), or the
  map behind it is half missing.
- LOAD / SLIM (plan 11 phase 4): `tools/studio/lod_chunks.luau` (rerunnable; RERUN IT after any zone, lane_border,
  finale or lane_thresholds run) groups the loose parts of `Map.Scenery` and `Map.Lanes` into 64-stud `LodChunk`
  models and sets `LevelOfDetail = SLIM` on every static model there (models over 100 across are opened up, merged
  meshes and `Gate_*` stay whole), turns light shadows off and sets the streaming numbers. Tools that read a floor kit
  use `kitItems` (side_lib, lane_thresholds) to see inside the chunks. The Hub, HubV2 and Plots are NOT chunked: runtime
  code finds anchors there by name. SLIM copies are built in Roblox's cloud from a SAVED place (Team Create).

- This Roblox build has NO `PlayerModule` in `PlayerScripts`: never `WaitForChild` it (a 5 s stall per call, which delayed the pad lock and the rebirth). Hold a character by its humanoid (WalkSpeed/JumpHeight 0) or, better, on the server (anchor), like training and the throw pad.
- `BillboardGui.StudsOffsetWorldSpace` is in the ADORNEE's axes: on a cylinder lying on its side (station mats, stands) "up" goes sideways. Hang labels from an unrotated invisible anchor part. An always-on-top BillboardGui did not draw at all in play (on the mats, and again for the custom prompt card on any part): draw world labels with AlwaysOnTop off, and anything that must stay on top (prompt cards) in a ScreenGui placed with WorldToViewportPoint (`PromptController`).
- A `screen_capture` while Studio is not the foreground window can return the SAME stale frame: bring the window to the front (ShowWindow 3 + SetForegroundWindow after an Alt tap) before judging anything.
- Studio MCP drops every 5-15 min and its "Enable Studio as MCP server" toggle can turn off after a
  Studio update: re-enable it (Assistant > ... > Manage MCP Servers), don't debug your code.
- `execute_luau` output is capped at 100 KB: dump big data in groups.
- `video_capture` showed only sky at a far-lane landing that `screen_capture` and the renderer's counters showed fully
  drawn: never judge rendering from it. While Studio is throttled, `screen_capture` frames can arrive seconds late and
  out of order: label a capture by where the camera was. Leaving the throw spot by the remote alone (`ThrowPad`
  false) leaves the client's throw camera running: use Backspace before scripting the camera.
- A BillboardGui's `AbsoluteSize` is LAST frame's and is computed for a billboard that is not drawn (0 out of
  range, hundreds of px just off the screen): never scale a billboard's content from it (StationTag v2 flickered
  huge). Work the size out from the camera: studs x focal / depth + offset px, focal = ViewportSize.Y / (2 tan(FOV/2)),
  depth along the camera's look; bind it after the camera (`BindToRenderStep`, Camera + 1).
- ROJO'S LIVE SYNC KEEPS A PROPERTY THE JSON STOPS NAMING (2026-11-28: StationTag v1's `Plate` shipped
  BackgroundTransparency 1; v2's Plate, a frame with no such key, synced in still transparent and drew hollow). When a
  rebuilt tree reuses a name, state such properties explicitly in the spec (`props`).
- `require` in execute_luau is CACHED for the whole Studio session: a config edited and synced by Rojo after the
  first require is NOT seen (lane_slim's first run read the old lane width: stage, spots, margins wrong). Builders
  that read config require a clone: `require(module:Clone())`.
- An endless loop in a builder freezes Studio until it CRASHES (2026-11-22: a `while z < limit` whose step
  `z = zz - 1` never passed the limit, twice: the request seemed to run again when Studio came back). Every
  `while` in a builder must provably end (break on the last step); after a crash, send one trivial call first.
- `execute_luau` drops all output if the script yields: split the call or use `task.delay`.
- Direct Studio calls without the client: `python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py`
  (`luau --code ...`, `--dm Server` reaches the running playtest server).
- `screen_capture` returns a blank dark frame (or a black world behind live GUI) whenever the Studio
  window is minimised. Restore the window (Win32 ShowWindow on the running process), never
  `open_application`.
- During Play, `execute_luau` cannot see the game's Knit services or controllers (its `require` is a
  separate copy). Read state through instances and GUI text, fire remotes from the Client datamodel,
  and hook remotes to log what the server answered.
- `tools/studio/front.ps1` can bring a ROBLOX PLAYER window to the front instead of Studio when the owner has the game
  open (2026-11-23): check the foreground process before trusting an fps reading. To test SLIM, park the play camera
  over a zone ~3000 studs from the player and count that zone's parts on the client: 0 parts and the zone drawn = SLIM.
- Studio renders at about 15 fps whenever its window is not in front: a frame-rate reading is only valid with
  Studio focused (measured: 15 fps with the whole world hidden, 60 fps a minute later in front).
- A locked or sleeping screen stops Studio rendering: `screen_capture` times out and a RenderStepped probe never returns.
  Check `Get-Process LogonUI`; building the map still works. The same happens when Windows blanks the display (its
  timeout was 1 minute): a key tap wakes it, so run `tools/studio/front.ps1` (Alt tap + foreground) before each batch
  of captures. `screen_capture` takes `camera_position` / `look_at_position`: no camera script needed.
- A scaled TextLabel stops growing at 100 px: on a SurfaceGui size the canvas so 100 px is the face's short side
  (`zone_lib.words`), or a glyph on a 24-stud board comes out 5 studs tall.
- Workspace is itself a Model: `FindFirstAncestorWhichIsA("Model")` is always true. Filter on the parent's class.
- `screen_capture` WITH a camera position is taken at once, while the terrain is still in its coarse far-away form: flat
  ground then shows as raised blocks that swallow paving and plinths. For anything about the ground, park the camera
  first (`python tools/studio/zones/run_zone.py look ...`, which also wakes the display) and capture with NO position.
- NEVER leave the edit camera Scriptable (`run_zone.py look` sets it). Studio's execute_luau records the camera type at
  the start of each call and RESTORES it afterwards, so once it is Scriptable it cannot be fixed over MCP and the owner
  loses right-click rotate. Fix: Command Bar (Window > Script > Command Bar):
  `workspace.CurrentCamera.CameraType = Enum.CameraType.Fixed` (Fixed is Studio's normal edit camera).
  It CAN be fixed over MCP with a delayed task that runs after the restore:
  `task.delay(1, function() workspace.CurrentCamera.CameraType = Enum.CameraType.Fixed end)` (worked 2026-11-22).
  `screen_capture` with a camera position also leaves the camera Scriptable: after a batch of such shots, run that.
- Level smooth terrain shows (and collides) 2 studs above the height it was written at; grass is drawn swollen higher
  still and comes up through a thin part laid on it. Lay paving with `zone_lib.pave`.
- Two terrain materials banded on a cliff face render as blotches; Asphalt tinted navy renders olive-brown. One rock
  material per wall. Studio's `generate_material` gave noisy small-tile textures (rejected).
- `generate_mesh` moderation refuses prompts with injuries or weapons on a creature (a blade "out of its forehead", a
  target "on its neck"); reword tamely. Meshes often have a flat unfinished BACK: stand them against a wall or pillar.
- A `generate_mesh` result can come back with the wrong proportions (a squat box for a tall request) or a broken part
  (a tree with a flat slab for a canopy): `run_zone.py inspect` catches the first, only a look catches the second.
- A UIStroke under a TextLabel must be `Contextual` to outline the letters; `Border` draws a box round the label.
- Roblox's importer delivers an uploaded glTF model turned half a turn about Y (front authored at -Z arrives at +Z).
  `tools/studio/install_models.py` turns every template back and puts its pivot at the base centre; a GUI adorned to a
  kit `Face_<hex>` MeshPart goes on `NormalId.Back`, a GUI on a plain anchor Part in front of a model on `Front`.
- `user_mouse_input` / `character_navigation` need the exact instance path: get it from a probe, never guess.
- The Luau gate hook auto-runs the formatter on format-only failures and reports only failing lines.
- After reinstalling the skills, re-apply local fixes:
  `python "D:\Roblox Studio Games\_RobloxAI\bootstrap\patch_skills.py"`.
- After improving a skill (a correction written back into it), version it in the toolkit repo:
  `python "D:\Roblox Studio Games\_RobloxAI\bootstrap\sync_skills.py" export`, then commit there.
