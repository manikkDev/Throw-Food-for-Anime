# Plan 20: the 30-second gameplay video

**Status: DRAFT for the owner (2026-11-29). Nothing is built.**

The owner wants one professional video for the experience page (Creator Dashboard > Places > Videos: one video,
3 uploads a month, mp4/mov, at most 100 MB and 60 s, 640x360 to 1920x1080, 16:9, about 15 Mbps).

## 1. What Roblox will accept (the rule that shapes everything)

Roblox wants a **gameplay preview, not a trailer**. In July 2026 a staff member told a developer whose upload was
rejected that cinematic trailers, dramatized gameplay, graphics better than players see, voice-overs, music with
lyrics, content no longer in the game and promotional text are all refused. Each rejection still uses up one of the
3 monthly uploads, and review takes about a day.

| Allowed | Refused |
|---|---|
| Any camera angle over **real** gameplay (Studio's free camera is suggested by Roblox itself) | A dramatized "movie trailer" feel, story cards, slow build-ups |
| A highlight reel: shots out of order, the best moments chosen | Effects, mechanics, UI or zones the game does not have, or no longer has |
| The game's own UI on screen: reveal cards, rarity names, PERFECT, menus | Graphics better than a player can get (no added bloom or depth of field) |
| Small brightness and contrast changes | Voice, narration, music with lyrics |
| Our own logo | Offers, prices, "FREE", "#1", calls to action, links, real-world footage |
| Music from Roblox's own audio library (licensed for Roblox) | A short context line is the most text allowed ("Throw food. Catch heroes.") |

So: real game footage, recorded at the best graphics setting a player can choose, cut as a tight highlight reel.
It must read when small and silent (Home tiles are small, and viewers often have sound off) and show the core loop
in the first seconds. Roblox measured +30% and +41% Home plays for two games with a good video.

Sources: [Roblox thumbnails and videos doc](https://create.roblox.com/docs/production/publishing/thumbnails),
[staff on a rejected trailer](https://devforum.roblox.com/t/roblox-game-page-trailer-keeps-getting-rejected/4768090),
[gameplay videos on Home](https://devforum.roblox.com/t/gameplay-videos-on-home-help-your-games-get-discovered/4842601),
[video previews announcement](https://devforum.roblox.com/t/video-previews-for-your-games-page/4068103),
[enhanced Freecam](https://devforum.roblox.com/t/full-release-enhanced-freecam-capabilities/4848482),
[trailer editing: Derek Lieu](https://www.pcgamer.com/the-art-of-making-effective-game-trailers),
[more editing is not better editing](https://derek-lieu-yrd2.squarespace.com/blog/2023/4/23/more-trailer-editing-is-not-better-trailer-editing),
[Unity video ad practice](https://docs.unity.com/acquire/en-us/manual/video-ads-best-practices).

## 2. The approach: the owner's idea, done properly

The owner's idea (temporary scripted camera moves and scenes that play on cue, recorded, then removed) is how
professional in-engine footage is made, and it fits Roblox's rules, as long as the script only **moves the camera
and triggers the game's real systems**. The game already contains its best shots: the throw (meter, PERFECT, the
chase camera through the zone gates, the landing, the silhouette, the reveal with its orbit), the fuse moment, the
training awakening, the rebirth, the auras. The TEST panel already stages any moment for real (next catch Secret /
Galaxy / Titan, reach any zone, grant and fuse heroes, festival, rebirth). So we do not fake anything: we stage real
moments and film them well.

Three parts:

1. **A Director (dev only, temporary).** A client module `src/client/Dev/TrailerDirector.luau` that never runs for
   players (it starts only in Studio or in the private recording copy, for the owner). Keys F1 to F9 play the shots:
   - Camera shots (the hub, the base, the zones, the sanctuary): smooth spline paths with eased timing, exact and
     repeatable, so every take is identical and can be recorded again.
   - Before each shot it stages the moment through the existing test commands (gives the heroes, sets the zone,
     sets the next catch), loads the area (the server's streaming focus is moved to it a few seconds before; the
     known lane trap), waits until it is drawn, then rolls: no pop-in, no delay on camera.
   - A CLEAN FRAME switch: hides the TEST panel, toasts, nameplates and the HUD where a shot needs it; fixes the time
     of day (13.2, the game's daylight); graphics at the maximum a player can pick.
   - Gameplay shots are NOT faked: the owner throws for real (the game's own cameras do the work); the Director only
     stages what the next catch will be.
2. **Recording:** OBS Studio (installed), 1920x1080, 60 fps, NVENC (the RTX 3060), CQP 16, MKV then remux to MP4.
   Each shot recorded as its own clip, several takes.
3. **Editing:** Premiere Pro (installed): cut to the shot list below on the music's beats, one light grade, export
   H.264 1920x1080, 30 or 60 fps, 15 Mbps (about 56 MB for 30 s).

When the video is approved, the Director is deleted (one git revert) and the recording copy can be deleted: the real
game never had it.

### Where to record (the one decision)

Studio's game view is smaller than the 1920x1080 screen (the toolbars take space), and the test commands only work
in Studio. Two ways:

| | A. A private recording copy (recommended) | B. Studio |
|---|---|---|
| How | Studio: File > Publish to Roblox As > a NEW private experience. The test commands and Director are switched on for the owner in that copy only (a check on its place id) | Record Studio's game view with every panel closed |
| Picture | Roblox Player full screen: exactly 1920x1080, the real client | About 1700x950, cropped to 16:9 and scaled up (Topaz Video AI is installed) |
| The real game | Never touched | Never touched |
| Cost | One publish of a copy (owner's action), a fresh save there (staged by the test commands) | None |

**Decision (2026-11-29): B, recorded by Claude.** ffmpeg with the RTX 3060's NVENC encoder is installed, so Claude
can drive Studio completely (staging, the Director's camera, the real throws, training and fuses over the MCP),
record the screen itself (ffmpeg, the game view's 16:9 area, 60 fps) and cut the draft with ffmpeg, then send the
file. With every Studio panel closed the game view's 16:9 area is about 1760x990, scaled 9% to 1920x1080: no
visible loss (and Roblox may show videos at 720p). Route A would need an extra publish and the owner joining by
hand, and Claude could not drive the Roblox Player. The owner: publishes the current game before uploading, leaves
the PC alone during a recording session (Studio in front, screen awake, heavy apps closed: 3.6 GB free memory was
measured, too little for max graphics), reviews the draft, and uploads.

Either way the video must show the game as it is LIVE when uploaded: publish the current game first (owner's word),
because new zones, heroes and auras that players cannot see yet would be "content not in the game".

## 3. The shot list (30 s, a gameplay preview)

Average shot about 1.5 s in the montage; longer where the viewer must understand the loop. No black cuts, no title
cards. Text: none, or one short line in the first two seconds ("Throw food. Catch heroes.").

| Time | Shot | Source | Staged by |
|---|---|---|---|
| 0.0 - 2.0 | **HOOK**: a Secret hero's reveal at its peak: the burst in the rarity colour, the card, the full aura, the orbit | the real reveal | next catch Secret + Galaxy + Titan |
| 2.0 - 6.0 | **THE LOOP** in one readable shot: on the throw stage the meter fills, PERFECT, the food leaves the hand, the chase camera follows it through two zone gates | real throw, the game's camera | owner throws |
| 6.0 - 7.5 | the landing, the silhouette stalking up, cut on the flash | real throw | (same throw) |
| 7.5 - 14.0 | **ESCALATION** montage, five shots of about 1.3 s: Signature food trails over the Grand Line harbour, Shibuya's neon, the Wall, the Hidden Leaf gate, the sealed finale gate | real throws + Director camera beside the flight | reach zones, own the Signature foods |
| 14.0 - 17.0 | the base full of heroes on their pedestals, income ticking, auras alive: a slow glide over it | Director camera | grant heroes |
| 17.0 - 20.0 | training: a PERFECT beat and the level-up burst (Thunder Peak or the Spirit Orb) | real training | gear tier |
| 20.0 - 23.0 | the summon sanctuary with its heroes, then a FUSE: the cards deal, charge and burst | Director camera + real fuse | fuse set |
| 23.0 - 27.5 | **PAYOFF**: the rarest catch, full aura, held for 1.5 s | real reveal | next catch Secret |
| 27.5 - 30.0 | the hub from above, the lane running into the distance; our logo | Director camera + logo | none |

Music: one instrumental from Roblox's audio library, no lyrics (the game's own playlist tracks qualify), the cuts on
its beats; the game's own sounds (throw whoosh, landing, reveal sting) mixed over it, so it also works silent. This
music is licensed for Roblox only: the same cut must not go to YouTube with it.

## 4. Order of work

| Step | Who | What |
|---|---|---|
| 1 | owner | choose recording A or B; publish the current game when ready (the video shows the live game) |
| 2 | Claude | build the Director (camera shots, staging, preload, clean frame), gated so players never get it; show each shot in Studio for the owner's approval |
| 3 | Claude + owner | rehearse: every shot plays without stutter at max graphics (Studio focused, memory checked first) |
| 4 | owner | record each shot in OBS, 3 takes each (settings in section 2) |
| 5 | owner (Claude can prepare the edit list and timings) | edit in Premiere to the shot list; self-check against section 1's table |
| 6 | owner | upload; if rejected, read why before using another of the 3 monthly uploads |
| 7 | Claude | delete the Director (git revert) |

## 5. Self-check before uploading

- Every effect, UI and zone on screen is in the live game, drawn by the game itself.
- No TEST panel, Studio overlay, toast about test commands, or cursor in frame.
- No text but the optional context line and the logo; no prices, offers or claims; no voice or lyrics.
- The first 2 seconds show a hero reveal and the loop is readable by second 6.
- It reads at 640 px wide with the sound off.
- 16:9, 1920x1080, 30 s, under 100 MB.

## 6. Build log

### 2026-11-29: the Director, rehearsed

- `src/client/Controllers/TrailerController.luau` (the Director; Studio only, workspace attribute `TFATrailer` set on
  the server in play) + `ThrowController:DirectorThrow` (a real tap in the PERFECT band) + `TrainingController:
  DirectorAuto` (taps each beat in its perfect window) + AdminService dev command `trailerfocus` (streams the map in
  round a far shot). All three marked TEMPORARY; delete with step 7.
- Studio layout for recording: View > Full Screen (F11) in edit mode hides the ribbon and panels; in play the game
  view is 1928x1040 from screen row 51. Recorded region: x 212, y 64, 1706x960 (16:9, clear of Roblox's top-left
  buttons, which no API hides, and of the Windows taskbar), scaled to 1920x1080 in the edit.
- Staging: `best 17` (all zones, plays the rebirth cinematic: wait 10 s), `allfoods` (raises a NEW FOOD card per
  food, 4 s each: stage first, let them drain), `rarityhero` x24 + SquadAction `equipBest`; `slots` max still to do
  (only about 8 pedestals filled); move the character off the base before the base shot (the proximity hero card).
- Tuned camera paths (2 keys each, 5 s, inOut, preroll 3):
  - Grand Line harbour: (42,-27,870)->(46,-25,950), look (115,-30,955)->(115,-30,1035), fov 60->58
  - Shibuya: (54,-29,5600)->(52,-27,5690), look (115,-20,5720)->(115,-18,5820), fov 64->62
  - Sealed finale gate: (0,-14,6120)->(0,-11,6175), look (0,40,6390)->(0,46,6390), fov 60->58
  - Hidden Leaf gate from the stage: (0,9,150)->(0,5,225), look (0,30,420)->(0,30,470), fov 60->58
  - Base (Plot 1): (-140,16,112)->(-184,20,118)->(-228,16,112), look (-184,2,60), 7 s
  - Sanctuary: (0,7,4)->(0,6,-14), look (0,10,-46)->(0,12,-56)
  - Hub aerial (end): (0,150,-170)->(0,110,-110)->(0,80,-40), look (0,0,120)->(0,-10,260)->(0,-20,600), 8 s
- A real Director throw (best 17, aim furthest) flew through Bizarre Streets and Shibuya to zone 17: works.
- Training: court 1 of Plot 1 (TrainSpot1 at -207.5, 2.6, 115.8); court 2 is the Spirit Orb (a hold game the
  auto-player skips). Not yet filmed: the session did not start in the rehearsal (the camera was stuck; fixed).

### 2026-11-29: recorded and cut (v1)

- Recording: `record.py` (scratchpad, copied to `D:\Adobe Pr Exports\Ai Edits\videos\2026-11-29-tffa-gameplay-preview\tools`):
  ffmpeg ddagrab of x 212, y 64, 1706x960 + NVENC CQP 16, with the PC's sound through WASAPI loopback (pyaudiowpatch,
  installed with the owner's OK) piped into the same ffmpeg. Studio at QualityLevel 21, back to Automatic after.
- Seven glides, five real throws (Secret x2, Mythic, Legendary, Epic; Signature foods; Director PERFECT taps), the
  music bed (Night Breeze from 1:20, played alone in a play test: Studio's edit mode does not advance a Sound).
- Training: NOT in v1 (a prompt pressed from a script did not start the session; the character held the last catch
  at first). The loop is shown by the throws, glides and the base.
- Lessons: the TEST panel re-enables itself (the clean frame holds it off every frame); `allfoods` and `rarityhero`
  queue a card per item (hidden by the clean frame, drained before shots); the throw screen's Lucky Throw card has a
  Robux price (kept hidden: Roblox refuses offers in the video); the hub's first glide caught a hero card from the
  staging queue (re-taken).
- The cut: `edl.py` (15 shots, 29.9 s), the game's sounds at 0.32 under the music, -13.9 LUFS. Output
  `TFFA-gameplay-preview-v1.mp4`, 1920x1080 60 fps 15 Mbps, 57 MB, plus every raw clip.
- Still to do: the owner reviews; the current game is published before uploading (the video must match the live
  game); then step 7 (delete the Director: TrailerController.luau, the DIRECTOR hooks in ThrowController and
  TrainingController, the `trailerfocus` dev command).

### 2026-11-29: step 7 done (before the public launch)

The Director is deleted: `TrailerController.luau`, `ThrowController:DirectorThrow`, `TrainingController:DirectorAuto` /
`_directorTap` and their tick hook, and the `trailerfocus` dev command. To record again, revert that commit
(`git log --oneline -- src/client/Controllers/TrailerController.luau` finds it).
