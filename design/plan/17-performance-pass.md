# 17 - Performance pass before publishing (2026-11-28)

The owner's request: optimize the whole game "without making it lose anything" and "make sure low end device users
dont face any lagging issues". Research first, measure, then change only what the numbers call for, in small steps,
re-measured after each. Nothing in this pass was saved to Roblox, committed or published.

Status: BUILT and measured in Studio; awaiting the owner's look. Not saved (`save_place`), not committed.

## 1. Research (official Roblox docs, read 2026-11-28)

The full brief with a source URL per point is in the session notes (`perf-research.md`). What decided this pass:

- **Streaming** (we already follow the recommended set): target radius 1024, min 64, `StreamOutBehavior`
  Opportunistic, `PauseOutsideLoadedArea`. A camera far from the character is covered by moving the server's
  `Player.ReplicationFocus` (ThrowService `_focus` does this) plus a `RequestStreamAroundAsync` at the landing
  (ThrowSequence does this). **SLIM is the only documented way for streamed-out models to stay visible**, and is what
  draws the far lane. Frustum streaming turns itself off on low-end clients (draw distance <= target radius), so it
  is no help where it matters; predictive streaming mainly helps teleports into unloaded areas, and our teleport
  targets (hub, plots) are Persistent. Neither was switched on.
- **Persistent models** never stream out and use memory permanently ("not intended to circumvent streaming").
  Ours: `Map.Hub` (2,181 parts), `Map.Plots` (1,560) and the 17 `Map.Lanes.Zone_*` floor-kit models (3,455). Kept,
  see section 5.
- **What the engine already scales with quality** (so the game must not duplicate it): draw distance (never below
  500 studs), shading, mesh LOD (`RenderFidelity` Automatic: 250 / 500 studs), texture resolution, particle limits,
  post effects; shadows are turned off at low quality. The docs warn against changing visuals by
  `SavedQualityLevel`: Low detail is the player's own switch (and the automatic switch below acts on measured frame
  rate, not on the quality setting).
- **Draw calls are the main lever** ("~600 draw calls and ~800k triangles is where most devices hold 60 fps"):
  each `UIStroke`/`UIGradient` breaks UI batching; a `CanvasGroup` draws its whole subtree as ONE texture (only
  under `ZIndexBehavior` Sibling; over the quality level's memory cap it draws blank).
- **Load and memory**: everything in ReplicatedStorage replicates to every client before play; each instance costs
  memory and join time. ~65% of players are on Android, ~60% of those with 2-4 GB of RAM.

## 2. Measured before any change (Studio, i5-12400F + RTX 3060, Play Solo)

Tools: `SceneAnalysisService` (triangles / draw calls per pass, instance composition) and the MicroProfiler through
LibMP (main-thread and GPU work per frame). Draw calls and triangles are engine counters and repeat exactly; the
millisecond numbers move whenever Studio loses focus (it drops to 15 fps), so they are context only.

**The map** (`Workspace.Map`, edit mode): 13,975 parts (3,151 MeshParts, 123 unions), 106 lights (none cast
shadows), 41 particle emitters (rate sum 272), 376 SurfaceGuis, 6,016 shadow-casting parts, 2,911 models of which
1,993 SLIM. Per area: hub 4,165 parts (1,934 MeshParts, 60 lights, 109 SurfaceGuis), each lane zone 381-986 parts,
finale 661. A client at its base holds 9,673 parts (9,387 of the map's 13,975).

**The client** holds 115,673 instances; ReplicatedStorage 79,356 of them, and **33,843 are the animation sources in
`ReplicatedStorage.Assets.Anims`** (49 KeyframeSequences, 31,749 Poses) that a live game never plays (all 49 clips
play from uploaded ids). Other big shares: hero templates 19,048, auras 7,181, training grounds 4,471, UI
templates 10,904, the Food Shop page 6,508.

**Frame at the base** (camera behind the player at base 1 facing the deck, the hub behind it):

| | Q21 (max) | Q1 (lowest) |
|---|---|---|
| main thread / GPU per frame | 5.0 ms / 5.5 ms (GPU: scene 4.2, GUI 1.3) | 3.5 ms / - |
| triangles / draw calls | 1,280k / 1,555 | 525k / 1,030 |
| of which UI (world GUIs) | 609 draws | 610 draws |
| shadows | 692k / 293 | 0 |

**The three leaderboards cost 514 of those 610 UI draw calls** (measured by switching them off one at a time):
~170 each, from 150-175 studs away, where their rows cannot be read. The whole 3D scene in that view is 164 opaque
draws. ScreenGuis (HUD) draw in their own pass and are not in these counts.

**Frame on the throw spot** (looking down the lane), by quality level:

| Q | 1 | 3 | 5 | 8 | 10 | 13 | 16 | 21 |
|---|---|---|---|---|---|---|---|---|
| triangles (k) | 419 | 569 | 596 | 733 | 806 | 931 | 1,505 | 1,553 |
| draw calls | 291 | 648 | 839 | 937 | 1,021 | 1,290 | 2,475 | 2,693 |
| of which shadows | - | - | - | 57 | 104 | 177 | 403 | 433 |
| of which terrain | 108 | 230 | 258 | 258 | 258 | 306 | 406 | 386 |

The engine's own scaling does most of the work here: what a low-end device draws from the stage (Q1-Q5) is within
the reference budget. Terrain (the sea, lawns, harbour water) is 25-40% of the draws at every level.

**The Food Shop** opens by itself at join on this save (51 cards, 51 ViewportFrames, ~1,300 gradients): +0.5 ms of
GUI layout while open, no extra draw calls (the off-screen cards are clipped). Left as it is.

## 3. The lane at throw time (low-end profile)

The camera chases the food up to 6,000 studs in 3-5 s. Tested at quality level 1, on the PC profile and on the
**Samsung Galaxy A06 profile** (Device Simulator: 705 x 338, touch only, so the game's phone paths run), with a real
throw to zone 3 and replays of a zone-17 throw (the server's focus glides exactly like `ThrowService:_focus`, the
camera follows the same arc and chase offset as `ThrowSequence`), starting with the far lane streamed out (only the
1,228 persistent floor parts past z 4000 on the client):

- Mid-flight every zone is drawn with its sides, gates and plaques (zone 5, zone 9 to 10, zone 13 captured on both
  profiles). The renderer's own counters show 42k-170k opaque triangles per frame all the way down, never an empty
  frame.
- At the landing in zone 17 the sealed gate, the dragons and the harbour are fully drawn within about 1-2 s of the
  camera's arrival (the first capture after arrival is already complete).
- Captures: `img/17-flight-pc-q1-zone5.jpg`, `img/17-flight-pc-q1-zone9.jpg`, `img/17-landing-pc-q1-zone17.jpg`,
  `img/17-a06-q1-throwspot.jpg`, `img/17-a06-q1-flight-zone5.jpg`, `img/17-a06-q1-flight-zone9.jpg`,
  `img/17-a06-q1-flight-zone13.jpg`, `img/17-a06-q1-landing-zone17.jpg`.

So streaming + the server focus + SLIM already make the far lane draw completely; nothing there needed fixing.
Limits of this test: Studio Play Solo has no network latency, and the Device Simulator does not slow the CPU/GPU or
limit memory. The first real check on a phone over mobile data is after the owner's publish (section 6).

## 4. What was changed (build log)

### 4.1 Far leaderboards drawn as one texture (`src/client/Controllers/WorldUiController.luau`)
Further than 70 studs from the camera, a board's whole face is moved into one `CanvasGroup` (`FlatBoard`); nearer
than 55 studs it is the live GUI again (hysteresis, checked 4 times a second). Repaints reach the rows through the
group (Screens' lookups search by name), so the boards keep updating while flat.

| base view | before | after |
|---|---|---|
| UI draw calls (Q21 / Q10 / Q1) | 609 / - / 610 | 99 / 103 / 99 |
| total draw calls Q21 | 1,555 | 1,000 |
| total draw calls Q1 | 1,030 | 530 (-49%) |

Look: identical from the bases (`img/17-base-before-q21.jpg` vs `img/17-base-after-q21.jpg`); up close the boards are
the live, crisp GUI as approved (`img/17-boards-near-live.jpg`). At quality level 1, with the two side boards
flattened next to the live centre board, all three looked the same and the flat ones kept updating
(`img/17-boards-flat-sides-live-centre-q1.jpg`), and all three flattened at once at quality level 1 draw fully, avatars
and text included (`img/17-boards-all-flat-q1.jpg`, camera 80 studs away, zoomed in). The CanvasGroup memory cap
is per quality level, and three 1000 x 700 boards fit under the lowest one.

### 4.2 Animation sources no longer sent to players (`src/server/init.server.luau`)
A live server (not Studio) destroys every KeyframeSequence in `ReplicatedStorage.Assets.Anims` whose clip has an
uploaded id (`Config/Animations`) before anyone joins. Studio keeps them (Fx/Motion's fallback for a clip not
uploaded yet still works there). `Workspace.GroundLab` (dev) joined the server's dev-scenery list.
Checked in a Studio play with the test attribute `TFAStripAnims`: **client instances 115,673 -> 81,796 (-29%)**,
ReplicatedStorage 79,356 -> 45,513, hero idles and every clip still play from their ids.

### 4.3 Low detail made a real saving (`src/client/Controllers/DetailController.luau`, new)
The Settings switch already thinned auras and effects (Fx/Vfx, Fx/VfxKit) and pulled the heroes' view distance in
with idles off (HeroController). It now also, on this client only and fully undone when switched off:
shadows off (`Lighting.GlobalShadows`), bloom and sun rays off (colour grade and atmosphere stay), every map
particle emitter at half rate (none disappears).

| | Low detail OFF | Low detail ON |
|---|---|---|
| base Q21 (tris / draws) | 1,179k / 1,004 | 573k / 696 |
| base Q10 | 1,076k / 957 | 623k / 732 |
| base Q1 | 515k / 530 | 519k / 430 (aura transparents 114 -> 6) |
| throw spot Q21 | 1,551k / 2,745 | 764k / 2,309 |
| throw spot Q10 | 810k / 1,037 | 647k / 931 |
| throw spot Q5 | 600k / 853 | 600k / 850 (the engine has no shadows at Q5) |

Look: `img/17-base-lowdetail-q21.jpg` against `img/17-base-after-q21.jpg`: the same colours, HUD and heroes; no
shadows under the pedestals, softer glow, thinner auras. Switching off restored shadows, bloom, sun rays and all 23
thinned emitters' rates exactly (checked).

### 4.4 Automatic low detail for a device that lags (same controller; `Schema` + `StateService`: `settings.autoLow`)
After 45 s in the game, the client counts frames while its window has focus; two 20 s windows in a row under 25 fps
switch Low detail on ONCE (through the normal `SettingSet`, so the Settings page shows it) with the toast "Low detail
on for smoother play (Settings)". `settings.autoLow` remembers it: a player who switches it off keeps it off. 25 fps
sits under a 30 fps cap, so a phone held at 30 by its own settings is not caught; a device at 60, or one that just
loses focus, never is. Studio never switches by itself (an unfocused Studio runs at 15 fps); workspace attribute
`TFAAutoLowTest` = grace seconds tests it. Tested: at 56 fps nothing happened; with the client held at ~18 fps and
Studio focused it switched after the two windows, the toast showed; reverted on the dev save afterwards.

## 5. Looked at and left as it is (and why)

- **Persistent lane floors, hub and plots** (7,196 parts always on every client). The lane floors are what is under
  the camera on every throw, and the hub/plots are where players return after each throw; making them stream would
  trade memory for pop-in risk on slow networks, and the flight test shows no problem today. Revisit only if real
  phones show memory crashes (Creator Hub > Performance: crash rate above 2-3%).
- **Opaque draws looking down the lane at high quality** (1,794 at Q21): only reached on strong devices; the engine
  scales it down by quality (544 at Q5). Cutting it would mean merging the zones' meshes: a look risk for no gain on
  the devices that matter.
- **Terrain** (230-400 draws): the sea, lawns and water are the map's look.
- **Lights** (106, none casting shadows): switching all off changed no draw call; small shading cost only.
- **Small shadow casters** in the hub/plots: few (55 under 3 studs in the plots); the shadow pass is handled whole by
  Low detail and by the engine at low quality.
- **UI animation**: UiFx already runs on a throttled loop only while a page or HUD moment holds it; the measured GUI
  work was spread over the HUD, the hero nameplates and the boards, with no single animation behind it.
- **The hub districts** (plan 15, another session): nothing rebuilt or changed; only the boards' client-side drawing.
- **Map particle emitters** at normal detail: 41 emitters, 1 draw call.

## 6. For the owner

1. Look at the boards from a base and up close, and at Low detail on/off (Settings) in the game.
2. If approved: commit, then `save_place`, then publish when you decide (Game Settings max players 5 still applies).
3. After publishing, play once on a real low-end Android phone over mobile data: throw to the furthest zone you can
   reach and watch the lane; check the Creator Hub's Performance page (memory, crash rate, frame rate by device)
   after a few days of players.

## 7. Traps found in this pass (also in CLAUDE.md)

- `video_capture` showed empty sky for a far landing that `screen_capture` and the renderer's own counters showed
  fully drawn: do not judge rendering from that video.
- `screen_capture` frames can arrive seconds late and out of order while Studio is throttled: label captures by
  where the camera was, not by when they were asked for.
- A remote-only exit from the throw spot (`ThrowPad false`) leaves the client's throw camera running; leave with
  Backspace (the real input) before scripting the camera.
- The MicroProfiler's millisecond numbers are only valid with Studio in front; draw calls and triangles
  (`SceneAnalysisService:GetTriangleCompositionAsync`) are not affected and are the numbers to compare.
