# Plan 19: loading screen (owner, 2026-11-29)

Owner: new players join and the characters, the map and the tutorial are not loaded. Make a loading
screen like professional games: research first, show progress and info, let players skip, never start
the tutorial half-loaded, and do not cause lag.

## 1. What the research says

Roblox's own docs (create.roblox.com, read 2026-11-29):

- `players/loading-screens`: the screen lives in **ReplicatedFirst** (it replicates before everything
  else), is built by a LocalScript, calls `ReplicatedFirst:RemoveDefaultLoadingScreen()`, and leaves when
  `game:IsLoaded()`.
- `ContentProvider`: "Only preload essential assets, not the entire Workspace"; good candidates are the
  loading screen, the UI and the starting area. "Let players skip the loading screen, or automatically
  skip it after a certain amount of time." Do NOT build a bar from `RequestQueueSize` (it goes up and
  down); count the assets you asked for.
- `performance-optimization/improve#load-times`: keep ReplicatedFirst lean (basic UI, no big textures or
  models, no heavy scripts); preload only loading-screen images, important menu images and the spawn
  area; "if you must load a large number of assets, provide a Skip Loading button"; defer everything a
  player has not reached yet. Preloading the whole Workspace is called out as the common mistake.
- `PreloadAsync` on instances that are not visible only fills the disk cache and may unload again;
  SurfaceAppearance is not supported.

What shipped games and DevForum threads do (pattern, not one game): a branded screen at once; a real
bar with a short stage line ("Loading interface 24 / 61"); rotating gameplay tips; a slow camera
fly-through of the lobby or stills behind the bar; SKIP appearing after a few seconds; a time cap so
nobody is ever stuck; a short fade into the game.

## 2. What our game needs

Measured in the place: ReplicatedStorage holds ~79,000 instances (Anims 33.8k, Characters 19k, Ui 11k,
Auras 7k) which must arrive before `game.Loaded`; streaming is on (target 1024), so the hub around the
spawn arrives first. Nothing waited for any of it: the HUD, the guide and the heroes popped in.

## 3. The design

- `src/first/` -> `ReplicatedFirst.Loading` (LocalScript) + `Screen` (ModuleScript). Code-built GUI, no
  dependency on ReplicatedStorage, so it shows in the first frame.
- Stages (weights): CONNECT 0.30 (until `game.Loaded`; no honest number exists, so the bar creeps and
  never fills), DATA 0.10 (first state snapshot + own plot present), INTERFACE 0.25 (images of the HUD,
  guide, throw meter), WORLD 0.20 (meshes and textures of the own plot, its heroes, the hub by the
  spawn; capped), SOUND 0.15 (the sounds and clips of the first minutes). Each preload stage counts
  batches it asked for itself.
- Behind the bar: stills of the worlds with a slow pan (while the 3D world is not there), then a slow
  camera tour of the hub (hub, Sanctuary, the player's own base, throw stage, rankings), with a
  caption per place. The player cannot move or press prompts meanwhile.
- SKIP shows after 3 s. It skips only the nice-to-have preloads (they carry on in the background).
  The CRITICAL set is never skipped: game loaded, Knit started, state arrived, own plot present, the
  guide's own images. Hard caps: 12 s for the critical set after a skip, 35 s overall.
- The guide (TutorialController) and anything else that must not start early waits on
  `Shared/Boot.wait()` (player attribute `TFALoaded`). If the loader is missing, nothing waits.
- Existing background preloads (all sounds, all VFX textures, clips) stay as they are: they are not on
  the bar and do not hold the player.
- Studio test: workspace attribute `TFALoadSlow` (seconds per batch) slows the preloads so the bar
  can be watched.
