# Plan 22: the owner's admin panel

Owner, 2026-11-29: a small admin button in the bottom-right corner that opens a proper, professional panel with
sections. It is for testing, for fun, and for helping players: pick a player by name, then give them things, nerf
them, or restrict them for a while. It must be available ONLY to the owner, and it must not be buggy or look mid.

Research: established Roblox admin systems (HD Admin, Adonis, Kohl's) group their tools as moderation (kick, timed
and permanent ban, unban, freeze / thaw), giving, player targeting, and server-wide messages. Roblox's own Ban API
(`Players:BanAsync`) gives real bans across servers, with a duration (seconds, -1 = forever), a reason shown to the
player and a private one.

## 1. Who can use it
- The server decides, every time. Owner = `Config.Server.AdminUserIds` (only 3540923881). In Studio every tester
  may use it too (local multiplayer tests need a second "player"); a live server refuses everyone else.
- The client shows the corner button only when the snapshot says `admin` (or Studio). The code ships to every
  client, as all client code does; that gives nothing away, because the server checks every action.
- Every action is written to an audit log (this server's last 200 lines; the panel's LOGS section, and the server
  output). Kicks and bans carry a reason.

## 2. The panel (`Ui/AdminPanel`, code-built like the TEST panel, but a designed look)
A crown button in the bottom-right corner (above Studio's TEST button). F3 also opens it. The window is docked
bottom-right, draggable, and scales to the screen. A section rail runs down the left:

| Section | What it holds |
|---|---|
| DASHBOARD | Server: players n/5, uptime, server luck, Festival time left, place version, server id. Quick levers: Festival 5 / 15 / 30 min, server luck +1, Lucky Throws for everyone, a server-wide announcement (filtered). |
| PLAYERS | Everyone in the server as a card: avatar, name, Power, rebirth, best zone. Tapping one SELECTS it (a target chip in the header follows you to every section). Under it, the selected player's profile: Yen, Power, rebirth, best zone, heroes, Lucky Throws, passes, playtime, account age, and what they are doing. |
| GIVE | For the target: Yen, Power and Lucky Throws (preset amounts plus a custom amount with K / M / B / T); a random hero of a rarity, with mutation and size; reach zone n; rebirth ready / rebirth now; all foods; +1 slot; reset the daily reward; toggle any game pass. |
| NERF | For the target: take Yen or Power (an amount, or a percentage); a TIMED lock on training gains, on throwing, or on movement (freeze), each for 1 / 5 / 15 / 60 minutes, with a lift-all; drop what they carry. Shows each active lock's time left. |
| MODERATE | For the target: send to their base, bring them to you, go to them, kick (with a reason), ban 1 hour / 1 day / 7 days / forever (with a reason, by Roblox's Ban API), and unban by user id. Destructive actions ask for confirmation. |
| ME | For the owner's own character, on the client only: fly, noclip, speed, jump height, invisible to yourself (a preview), go to the throw spot / your base / any zone's gate. |
| LOGS | The audit log, newest first: time, action, target, result. |

## 3. Server (`OwnerService`)
- Remote `OwnerAction` (client -> server: action, targetUserId?, arg?), rate-limited and checked for owner on every
  call. Remote `OwnerReply` (server -> owner): `{ kind = "result" | "players" | "server" | "log", ... }`.
- Locks are player attributes with an end time (`TFALockTrain`, `TFALockThrow`, `TFAFrozen`). TrainingService and
  ThrowService refuse while a lock runs; a freeze holds the character's WalkSpeed / JumpPower at 0 and gives
  them back when it ends. Nothing is saved: a rejoin clears them, so a mistake can never stick.
- Gives and nerfs go through the same service functions the game uses (EconomyService, TrainingService,
  SquadService, StoreService, ProgressService), so snapshots, saves and leaderboards follow.

## 4. Checks
Gates, then a Studio play test: every section opened, every action fired at yourself, at PC and phone sizes, and a
refusal test (a non-owner request in a live-like check is ignored).

## 5. Build log

2026-11-29: built and checked in Studio, at desktop (1356 x 841) and phone size (Galaxy S25 Ultra, 685 x 338).
Not yet approved or committed.

- Server: `src/server/Services/OwnerService.luau`, remotes `OwnerAction` / `OwnerReply`.
  - TrainingService refuses to start, and refuses training gains, under `TFALockTrain`.
  - ThrowService refuses throws under `TFALockThrow`.
  - Every targeted action was fired at the owner in a play test:
    - These were all done: Yen, Power, Lucky Throws, a hero with a mutation and size, reach zone, all foods,
      +1 slot, daily reset, pass grant / take back, take 10% / 100, the three locks, drop carried hero, send to
      base, Festival, Lucky Throws for all, an announcement.
    - These were refused: kicking the owner, a player not in the server, an unknown action.
  - Freeze holds WalkSpeed at 0, and LIFT ALL gives 16 back.
- Client: `src/client/Ui/AdminPanel.luau`, built by MenuController's `AdminPanel.update(state)` when
  `state.admin` (or Studio).
  - The crown sits bottom-right: above TEST in Studio, at the corner live, and left of the jump button on a phone.
    F3 also opens it.
  - Checked in play:
    - Every section opens; SELECT sets the target.
    - The confirm dialog -> TAKE YEN path works.
    - FLY on and off, and the log shows the action.
  - On a phone the window is 720 x 420 at 0.6x, below Roblox's top bar, and the rail scrolls.
- Not checked: kick and ban on a second real player (a solo test only has the owner, who cannot be kicked or
  banned), and `BanAsync` / `UnbanAsync` in a live server (Studio may refuse them; the panel then shows the error).

### v2 (owner, 2026-11-29: "bring it to the center ... the ui ux of it is so ass ... only accessible by me")

- ACCESS: `src/shared/Core/Owner.luau`, RealSwertz's user id 3540923881, is the only key. OwnerService no longer lets
  Studio testers in, and no longer reads `Config.Server.AdminUserIds`. The client builds the crown for that account
  alone.
- UI v2 (`Ui/AdminPanel`):
  - Layout: a centred modal over a dimmed backdrop (a tap on it closes), sitting in the middle of the room under
    Roblox's top bar. 920 x 600 (a phone: 780 x 440), scaled to fit.
  - Window: a turning gold / violet / cyan rim, a drifting star field, a gold header with a sweeping shine and a
    bobbing crown.
  - Sidebar: icon wells and a highlight that slides to the section picked; the owner's card sits at its foot.
  - Cards: an accent edge and an icon badge; they slide in one after another.
  - Buttons: icon + words, a hover lift, a press dip and a ripple.
  - Other controls: fields glow gold when focused, and the stat tiles have icons (a 4-column grid).
  - Results: every answer lands in the STATUS BAR (it flashes, the icon pops), never over the cards.
  - Keys: Esc closes (or cancels a confirm).
  - New: a player search, and a hero given by NAME (search, rarity-coloured results).
- Checked in Studio at 1356 x 770 and on a Galaxy S25 Ultra (685 x 338): every section opens; selecting a target
  works; a hero was given by name ("Give Hero: done ... (Rain God)"); the phone window sits under Roblox's buttons
  with no overlap.

### The TEST panel in a live game (owner, 2026-11-29: "bring the test to the live game too, for my account only")

- AdminService: the TEST panel's commands (yen, power, hero, next rarity, rebirth, passes, wipe ...) now run in a
  live server for the owner's account ALONE (`Core/Owner`), and in Studio for testers as before. `receipt`,
  `restricted` and `trailerfocus` stay Studio-only: they would fake purchases and policy on a live server.
- DevPanel: every tab for the owner in a live server. The bar reads "LIVE - your real save", and the Wipe heading
  warns that it wipes the real save.
- Placement: on a PC the crown always sits above TEST. On a phone TEST sits above the crown, left of the jump
  button, at 48 x 22 so its word fits.
- Checked on a Galaxy S25 Ultra in Studio: TEST at y 193..214 above the crown (222..266), no overlap, text fits.
  A live server cannot be tested from Studio: the owner check there is the same `Owner.is` the admin panel uses.
