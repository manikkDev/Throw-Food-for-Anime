# 18 - The beginner guide (2026-11-28)

The owner's request: "create a detailed beginner guide tutorial for new players with proper arrows, walking arrow
directions ... very detailed and precise and really good ... not too long but not too short. all necessary stuffs
should be covered properly with proper visuals, interactions and stuffs". The reference game's tutorial (OBS
recording of 2026-11-28 22:00) was judged "very ass, not even detailed": this one must be clearly better, in our
own look and words.

Status: BUILT, version 2 (the owner's review of v1 is section 11; section 10 is the build log). Sections 3 and 4 describe v1's steps and card; where they differ, section 11 is what is in the game. Nothing saved to Roblox, committed or published.

## 1. What the reference does, and what it misses

Watched frame by frame (84 s, one frame a second):

| Beat | What it shows |
|---|---|
| Spawn | A glowing gold line on the ground from the player to the lane, a small yellow down-arrow over the end. No text at all. |
| Throw | A meter, "TAP TO THROW!", "PERFECT!", "+20 POWER". Nothing says where to tap or what perfect gives. |
| Catch | The animal is revealed letter by letter, a NEW tag. |
| Place | Plain white text at the top, "Place your animal"; yellow chevrons on the grass to the pen, a down-arrow over a pedestal. |
| Train | "Buy a pull-up bar": a dashed circle round the station, a down-arrow. Then a level bar and STOP. "Press STOP". |
| Food | "Buy new food": chevrons to the stall, the shop opens, a down-arrow over the next food's price. "Bought Apple!" |
| End | "Throw again", a gold line back to the lane. A "NEW EQUIPMENT!" card. Then nothing. |

What it gets right (genre conventions we keep, in our own look): a line on the ground to the target, an arrow over
the target, a short objective line, one verb at a time, the shop's next item pointed at.

What it misses (what ours adds):

- **No why.** Nothing says that income comes from pedestals, that perfect = luck, that Power = distance, that
  better food = rarer heroes. Ours says the reason in one short line after each step ("Your hero earns yen!").
- **No step count, no progress.** Ours shows STEP n/9 and counters ("1/3 heroes", "312/520 yen", "64/200 power").
- **Bare white text** over the world, hard to read on grass. Ours is a card in the game's UI style.
- **No pointers on buttons** (only world arrows). Ours points at the HUD/page button that does the step, with a
  ring round it and TAP / CLICK under the arrow.
- **No off-screen help.** If the target is behind the player there is nothing. Ours puts an arrow on the screen
  edge with the distance.
- **Same words on phone and PC** ("Press STOP"). Ours words every step for touch, keyboard or gamepad.
- **No skip, no reward, no end.** Ours has SKIP (with a confirm), a reward at the end and a clear "GUIDE COMPLETE".
- **Black screens** between steps; ours never takes the screen.
- **Hotbar, backpack, aiming, daily, index, rebirth** never shown. Ours covers them, the last three lightly.

## 2. Research (Roblox creator docs, DevForum, GDC talks; brief with links in the session notes)

The full brief is `tutorial-ftue-research.md` in the session notes folder. What decided this design:

1. **Get to the fun in minutes; the first verb is where most players leave** (Roblox's example funnel lost ~70%
   before the first action). The guide starts with the throw, not with menus.
2. **Teach the core loop by doing, one verb at a time** (throw > catch > place > earn), and the rest just in
   time. Steps are the game's own actions; nothing is a quiz.
3. **A trail on the ground and an arrow over the target**, local to the player, never taking control.
4. **Point at the one button**, ring it, say the input: "Tap" / "Click" / "Press E".
5. **~8 words a line, a banner that stays until the step is done.**
6. **Word each step for the device** (`UserInputService.PreferredInput`, falling back to the last input type).
7. **Keep phones' thumbstick (bottom left) and jump (bottom right) zones clear.**
8. **The first throw cannot fail**: the first catch is already at least Uncommon (`Throw.FirstThrowRarity`); the
   guide also slows the first meter sweep so the gold band is easy to hit.
9. **Feedback on every success**, a "moment of joy" at the end and a first reward.
10. **Never block**: no modal, no forced camera, input passes through everything the guide draws except its own
    card's SKIP. Progress is saved, steps already done count as done, a rejoin resumes.
11. **Log one onboarding-funnel step per verb** (`AnalyticsService:LogOnboardingFunnelStepEvent`) to find the
    worst drop-off.
12. **Don't call it THE TUTORIAL**; it is a guide that can be skipped.

## 3. The steps

Nine steps, about 5 to 7 minutes for a new player: the same minutes the pacing gate gives zone 2 (1.5 to 5 min) plus
the shop. Steps 6 and 8 wait on Yen and Power; their card shows the progress and points the player at training
meanwhile, so the guide never stalls.

| # | Step (funnel name) | Where the player is | What they see | Done when (who checks) | Then |
|---|---|---|---|---|---|
| 0 | Welcome (no step) | Spawn, in front of their base | Card: "WELCOME, {name}!" / "Throw food, catch anime heroes!" 4 s; the trail is already drawn | - | step 1 |
| 1 | GO TO THE THROW STAGE (`ThrowStage`) | Anywhere on the hub | Trail from the feet to the stage's spot, gold ring + light column + arrow "THROW HERE" over it; pointer on THROW (TAP / CLICK). Detail: "Follow the arrows, or tap THROW" | Standing on the throw spot (client) | - |
| 2 | STOP IN THE GOLD! (`FirstCatch`) | Held on the throw spot | Pointer + ring on the meter's gold PERFECT band. Detail: "Tap when the marker hits the gold" / "Press SPACE when ..." / "Press X ...". The first sweep is 1.6x slower | First catch: `stats.caught >= 1` (server) | Perfect: card flashes "PERFECT! +10% LUCK". Home with the hero: "YOU CAUGHT {HERO}!" / "In your hands and on your HOTBAR", pointer on hotbar tile 1 |
| 3 | PLACE YOUR HERO (`PlacedHero`) | In front of their base, the hero on the shoulder | Trail to the nearest free pedestal, ring + "PLACE HERE". Detail: "Walk to a glowing pedestal, press E" (touch: "tap PLACE HERO"). Not carrying but on the hotbar: pointer on its tile, "Tap your hero on the HOTBAR" / "Press 1 to hold your hero" | A hero on a pedestal (server: a hero with slot > 0) | "YOUR HERO EARNS YEN!" / "+2.5/s while it stands there", pointer on the Yen counter |
| 4 | CATCH 3 HEROES (`ThreeHeroes`) | Base / stage | Chip "1/3". Off the stage: trail + THROW pointer, "Throw again: rarer heroes earn more". On the spot: the gold band again. Carrying: the place view | `stats.caught >= 3` (server) | - |
| 5 | TRAIN TO THROW FURTHER (`Trained`) | Base | Trail to the open training court's post, "TRAIN HERE". Detail: "Walk to the Striking Post, press E". Training: chip "+12/20 POWER", detail "Tap as the ring lands: PERFECT = 2x", pointer on the TAP button | Power record >= start + 20 (server) | "POWER UP!" / "More POWER = your food flies further", pointer on the Power counter |
| 6 | BUY BETTER FOOD (`BoughtFood`) | Base / training | Short of Yen: chip "312/520", "Train while you save up", trail to the court when not training. Enough: pointer on SHOP, "Tap SHOP: buy Tricolor Dango". Shop open: pointer + ring on that food's BUY button, "x1.45 LUCK = rarer heroes" | Owns 2 foods (server) | Shop open: pointer on AUTO PICK, "Your best food is thrown for you. Tap one to PIN it" |
| 7 | MEET YOUR SQUAD (`OpenedSquad`) | Anywhere | Pointer on SQUAD, "See every hero you own". Page open: pointer on the BACKPACK tab, "Heroes off your plot wait here" (5 s) | Squad page seen (client) | - |
| 8 | REACH {ZONE 2} (`ReachedZone2`) | Court / stage | Short of Power: chip "64/200 POWER", "Train to throw that far", trail to the court. Enough: trail to the stage + THROW pointer, "Your throw reaches it now!"; on the spot: ring on "Lands in: ...", "Use < > to pick a zone: further = rarer". Aimed short: pointer on > | Best zone >= 2 (server) | - |
| 9 | YOU'RE READY! (`Completed`) | Anywhere, normal HUD | Three short pointers, 3.5 s each: DAILY "Free reward every day", INDEX "Catch a whole world for a bonus", REBIRTH "Later: rebirth opens new worlds" | Tour shown (client) | Reward card "GUIDE COMPLETE! +1 LUCKY THROW" (server grants it once) |

Words are kept to about 8 per line (the card's detail line holds ~40 characters at 16 px). Gamepad text uses the
prompts' ButtonX and the throw's X / R2.

**Skip.** A small X on the card asks "Turn off the beginner guide?" (the game's Confirm dialog). Yes switches it off
for good (`guideOff`); it is logged as a custom event, not a funnel step, and gives no reward.

**Returning and veteran players.** Progress is saved (`profile.guide`). A rejoin resumes at the first step not done;
a step whose fact is already true (a hero already placed, a food already owned) passes at once. Saves from before
the guide that are clearly past it (the old tutorial finished, a rebirth, zone 3 reached, or 25+ catches) are marked
done on load, without the reward.

## 4. Visuals (cheap, in the game's own look)

**World guide** (`src/client/Fx/GuidePath.luau`, local to the player, nothing replicates):

- **Trail.** A DESIGNED route along the hub's own layout (config `World`), never a search (the owner rejected the
  first pathfinding version: it "rebuilt from random locations" and wandered): out along the base's walk, one
  rounded turn across the forecourt, onto the stage's near end; or along a deck aisle to a pedestal; or out of the
  walk's end and into a court from its open side (the walk is railed: 1.5-stud collidable rails, measured). Every
  route point sits on the first VISIBLE surface (the walk paving is non-collidable over the real floor), one point
  every 5 studs. Each frame only the part behind the player is cut away; a player off the route gets a straight
  lead-in to it. One flat `Beam` per run, 0.28 over the ground, the upright chevron strip `GuidePath`
  (`tools/ui/guide_art.py`) pointing and sliding toward the target, gold with the game's ink outline, unlit and
  NOT additive (any LightEmission erased the ink: a pale smear on the yellow walk).
- **Target.** A flat ring (`FxRing`, already uploaded) that breathes, a faint light column (one Beam, no texture) so
  the target reads from across the hub, and a bobbing arrow (`IconArrow`) with a one-word label ("THROW HERE",
  "PLACE HERE", "TRAIN HERE") in a BillboardGui (AlwaysOnTop OFF: this build does not draw always-on-top
  billboards).
- **Off-screen arrow.** When the target is behind the camera or off the screen, an arrow on the screen's edge points
  to it, with the distance ("38m"). It keeps clear of the phone's control corners.

**UI guide** (`Guide` screen, `tools/ui/screens_v61.py`, DisplayOrder 16: over the pages (10-12), Confirm (14) and
HudFx (15), under the toasts (40) and the screen fade (45)):

- **Card** (`GuideCard`, top centre, 560 x 54 at y 8, the mp4 look: navy face, ink outline, bevel): a gold step
  medallion with the number (a tick when a step is done), the title (gold, 18), the detail line (white, 16), an
  optional progress chip on the right, the SKIP X. It replaces the old one-line objective pill (`TutorialHint`). It
  steps down under the toasts, like the hint did. Hidden during the throw's cinematic and the screen fades.
- **Pointer** (`PointerHand` + `PointerRipple`): a cartoon glove (`GuideHand`, drawn by `tools/ui/guide_art.py`, the
  game's ink outline and a soft shadow) that TAPS the one button: it eases in, presses (squash), sends one gold
  ripple out from its fingertip, eases back. No text and no border round the button (the owner rejected the first
  version's "CLICK" label and pulsing ring). It stands on the side of the target that has room (left column -> on
  its right; bottom -> above; the hotbar tile and the meter's PERFECT pill by hand-picked sides so it never covers
  another button). Placed every frame from the target's AbsolutePosition.
- **Spotlight** for pure button steps (SHOP, SQUAD, the closing tour): the rest of the screen dims to 35% (four
  frames round the target, `Active` off, so every tap still goes through).
- **Done.** The medallion turns to a tick, the card flashes green, a short sound, then the next step slides in.

Performance: nothing is drawn while the guide is off or finished. Running, it is one ScreenGui (~25 objects), at most
~12 beams and 3 parts. Pathfinding runs on the client, at most every 2 s. The per-frame work is placing one pointer
and one edge arrow.

## 5. Phone and PC

- Landscape only (the game already locks it). The card is at the top centre; pointers avoid the thumbstick and jump
  corners; every pointer target is a real button (all at least the HUD's 56 px).
- Wording: touch "Tap", keyboard "Press E / SPACE", "Click THROW", gamepad "Press X". Taken from
  `UserInputService.PreferredInput` (pcall, it is new) or the last input type, and re-read when it changes.
- Proximity prompts already show the right key on each device (PromptController); the guide's words match them.

## 6. Code layout

| Piece | File | Role |
|---|---|---|
| Rules | `src/shared/Core/Guide.luau` (+ `tests/Guide.spec.luau`) | The step list, each server-checkable step's fact on the profile, `allowed`, `veteran`. Pure. |
| Save | `src/shared/Core/Schema.luau` | `guide` (steps done, 0..9), `guideOff` (skipped). The old `tutorial` field stays, unused. |
| Server | `src/server/Services/StateService.luau` | `SettingSet("guide", n)`: only forward, only if every server-checkable step up to n is TRUE on the profile; funnel events; the reward at 9; `"skip"`. Veterans marked on load. |
| Test command | `AdminService` `guide <n>` + TEST menu GUIDE RESTART | Studio only. |
| Config | `design/game.json` `config.Guide` | `RewardLuckyThrows` 1, `TrainPower` 20, `FirstSweepScale` 1.6. |
| Brain | `src/client/Controllers/TutorialController.luau` (rewritten) | Works out the step and its view from state every 0.2 s; beats; input wording; sends progress. |
| World | `src/client/Fx/GuidePath.luau` | Trail, ring, light column, arrow. |
| UI | `src/client/Ui/GuideUi.luau` | Card, pointer, spotlight, edge arrow, done flash. |
| Hooks | `ThrowController:SetSweepScale`, `HudController:ToastHeight` | The slow first sweep; the card stepping under toasts. |
| Art | `tools/ui/guide_art.py` -> `assets/ui/guide/*.png` -> upload -> `assets/ui/ids_guide.json` -> `tools/gen_icons.py` | The chevron strip. |

## 7. Edge cases

- Leaving the spot mid-step, respawning, a hero dropped back to the hotbar, a page open, training: every step's view
  is derived from the live state each tick, so it always shows the right thing; nothing is a one-way script.
- A purchase dialog, a reveal, a rebirth cinematic, a fade: the guide hides and comes back.
- Two plots of the same player? No: one plot each. Another player on the spot: the spot is shared and the server
  holds whoever is on it; the guide's view is the same.
- The client can only claim the three client-only steps (stage, squad, tour); every other step is checked on the
  server against the save, and the reward needs step 9 reached through all of them.

## 8. Test plan

Studio play test (after "PLAY start" to the other sessions; TEST menu `wipe` gives a brand-new profile):

1. PC: every step from spawn to the reward, captures of each; skip; rejoin mid-guide (resume).
2. Device Simulator phone (landscape): the card, the pointers, the touch wording, no overlap with the thumbstick.
3. Gates: `python tools/gate.py`, `python tools/ui/build_ui.py --only Guide` (fit gate), the dead-label gate.

## 9. Not in this pass

- A "replay the guide" button in Settings (the TEST menu has GUIDE RESTART for now).
- Just-in-time one-shot lessons for later systems (the first fuse, the first rebirth, the first sealed gate): the
  sealed-gate toast and the REBIRTH notice already exist.

## 10. Build log

**2026-11-28, first build.** Rules `Core/Guide` + 6 specs; `profile.guide` / `guideOff`; StateService checks every
server step against the save, funnels each step, grants 1 Lucky Throw at the end; veterans marked on load; TEST menu
GUIDE RESTART / jump to a step (`AdminService guide <n>`); `config.Guide`. Art: `GuidePath` (108864996725341),
`GuideHand` (89313750724327). Screen `Guide` (`tools/ui/screens_v61.py`, build_ui now imports v61). Client
`Controllers/TutorialController` (rewritten), `Fx/GuidePath`, `Ui/GuideUi`; hooks `ThrowController:SetSweepScale /
Locked / Playing`, `HudController:ToastHeight`. All gates green.

**Play test 1 (PC, Studio, wiped profile).** Seen working: welcome, step 1 card + trail + THROW pointer + off-screen
arrow, step 2 on the spot (slowed meter, pointer), the throw's sequence hides the guide, arrival home with the
"YOU CAUGHT ..." beat, step 3 place (ring on the nearest free pedestal), the income beat (+5 yen/s on the Yen
counter), step 4 on the spot and carrying, three catches placed, and RESUME after a rejoin straight into step 5 with
its chip. Fixed from what was seen: chevrons pointed backwards (texture runs from Attachment0; measured), the trail
under the raised walk (non-collidable paving), the trail washed out (additive LightEmission), the off-screen arrow
on the REBIRTH button (now clear of both HUD columns, "turn left / right" when behind), the hand covering the
PERFECT pill and PUT IN BACKPACK, the progress chip hidden in its `Cell`, the court route cutting through the walk's
rail, the court's name. Owner's review mid-test: pathfinding trail, backwards arrows, the CLICK text and the pulsing
border all replaced (above). Also fixed a pre-existing bug the guide exposed: "Plot full! Press E on a hero to swap
it" was toasted after EVERY hand catch since UI v5.8 (catches wait on the hotbar, slot 0); now only when every slot
is taken (`CarryController`).

Not yet seen in the game: steps 5 to 9 (training view, the shop pointer, the squad step, zone 2 aim, the closing tour
and the reward), the phone (Device Simulator). The owner is play testing from a fresh profile next.

## 11. Version 2: the guide character (owner's review after playing v1, 2026-11-28)

The owner played v1 and asked for a rebuild "like a professional": the spotlight "kinda bugged", the trail "half
submerged", the hand on the PERFECT tag instead of the gold, a hand on the hotbar after a catch ("it's already
equipped"), a hand "in some random position" after placing, a bigger box "with my avatar next to it ... it should
feel like I am guiding them", a typewriter with sound, no duplicate "walk to a pedestal" alert, no boost products
during the guide, train to a level then stop, AUTO PICK off so the player turns it on, close buttons pointed at,
the squad's backpack explained, the daily reward claimed, the index, then good luck.

**The guide.** A character guides the player: the owner's avatar, FROZEN as a picture. Roblox's bust render of
user 3540923881 was fetched on 2026-11-28 and is kept in the repo (`assets/ui/guide/src/guide_avatar_bust.png`);
`tools/ui/guide_art.py` composes it into a round badge (`GuidePortrait`, uploaded 88834919587183). It never
follows a later avatar change: to change the guide's look, replace that source picture and run
`python tools/ui/guide_art.py --upload --force`, then `python tools/gen_icons.py`. The name on the box is
`config.Guide.Name` ("Swertz").

**The box** (`GuideCard`, 560 x 112, top centre; top LEFT on the throw spot, where the meter's "Lands in" line has
the centre): the portrait hanging off its left end (it nods while it talks), a name tag, nine progress pips (done
gold, now white, to come dim), the title, a two-line body typed out at 46 letters a second with a soft blip
(`dialogue_blip`), a progress chip ("1/3", "LV 3/5", "312/520"), the SKIP X. A new line lifts the face for a
moment; a finished step flashes it green. While it shows, open pages lay themselves out UNDER it
(`Screens.setTopReserve`), and the HUD's notices and announcement step down under it (`HudController:SetGuide`).

**The spotlight.** ONE rounded hole in a dim sheet: a transparent frame with a 4000 px UIStroke (no seams, round
corners) and a thin bright rim. It opens wide and closes onto its target, and glides from one target to the next.
For the shop it frames the whole dish card while the hand taps its price button. (The frames must have a positive
ZIndex: at -2 the sheet drew far too faint. Measured.)

**The steps** (`Core/Guide`, still nine; funnel names in brackets):

| # | Step | What the guide says and points at | Done when |
|---|---|---|---|
| 0 | Welcome | "WELCOME, {name}! I'm Swertz. Throw food, catch anime heroes, build your squad. Follow me!" | - |
| 1 | To the stage (`ThrowStage`) | Trail to the stage, hand on THROW | On the throw spot |
| 2 | Throw (`FirstCatch`) | Hand on the GOLD band at the top of the meter itself; the meter runs 1.6x slower | First catch (server) |
| - | | "YOU CAUGHT {HERO}! It's in your hands now. Let's take it home." No hand: the hero is already held | |
| 3 | Place (`PlacedHero`) | Trail + "PLACE HERE" on the nearest free pedestal | A hero on a pedestal (server) |
| - | | "IT EARNS YEN! +5 yen every second ..."; the hand is already on THROW | |
| 4 | Catch 3 (`ThreeHeroes`) | Chip 1/3; THROW, the gold, the pedestal in turn | 3 catches (server) AND the third set down |
| - | | "GREAT PROGRESS! Three heroes are earning for you. Now let's make YOU stronger." | |
| 5 | Train (`Trained`) | Trail to the court; training: "TRAIN TO LEVEL 5", chip "LV 3/5", the hand shows TAP until the first rep | Power record at training level `Guide.TrainLevel` (5 = 32 power; server) |
| - | | "LEVEL 5! More power throws food into further zones ..." | |
| 6 | Food (`BoughtFood`) | "NICE WORKOUT!" hand on STOP; hand + light on SHOP; light on the dish card, hand on its price; then "TURN ON AUTO PICK", hand on AUTO | The dish owned (server) AND Auto Pick on |
| 7 | Squad (`OpenedSquad`) | "ALL SET!" hand on the shop's X; hand on SQUAD; in the page: "YOUR BACKPACK: heroes that are not on a pedestal wait in the BACKPACK. Place them to earn!" | The backpack tab tapped, or 6 s of reading |
| 8 | Daily (`ClaimedDaily`) | Hand on the X; hand on DAILY; "CLAIM IT!" hand on CLAIM | A daily reward claimed (server: `daily.day` > 0) |
| - | | "NICE! That is free yen just for showing up. Don't miss a day!" | |
| 9 | Index (`Completed`) | Hand on the X; hand on INDEX; "COLLECT THEM ALL ..." (6 s); hand on the X; "YOU'RE READY! Next goal: train to 200 power to reach Demon Slayer Corps. Good luck!" | Index read and the goodbye said |
| | | Reward card "GUIDE COMPLETE! +1 LUCKY THROW" | |

Zone 2 and aiming are no longer steps (the owner: "then they can play however they want"); the goodbye names zone 2
as the next goal. Rebirth is not mentioned.

**Rules that changed.** A new profile starts with AUTO PICK OFF (`Schema.autoFood = false`), so the guide can have
the player switch it on; SKIP switches it on for them. The server's check for step 8 is a daily reward claimed,
ever. The training target is a LEVEL (the one the training bar shows; `Levels.start`), not a power number.

**One voice at a time.** While the guide runs: no notice cards (NEW FOOD, REBIRTH READY: they come back after), no
"Walk to a pedestal and press E" toast, no Lucky Throw card on the throw spot and no 2x Training card on the
training screen.

**The trail** floats 0.7 studs over the ground (0.28 read as half sunk).

**Play test 2 (PC, Studio, wiped profile, the real flow).** Seen in the game, in order: the welcome, step 1 (box,
trail, hand on THROW), the throw spot (box top-left, hand on the gold, no luck card), the catch line with no hand
on the hotbar and no second alert, the pedestal ring, the income line with the hand on THROW, three catches placed,
the training screen (no boost card, LV chip), level 5 and the STOP prompt, the shop under the box with the dish
card lit, AUTO PICK, every close button, the squad's backpack, the daily claim, the index, the goodbye and the
reward card (+1 Lucky Throw in the boosts tray). GUIDE RESTART in the same session works. Captures:
`design/plan/img/18-*.jpg`. Not seen: the phone (Device Simulator) and a gamepad; the typing sound was not heard
(captures carry no audio).

