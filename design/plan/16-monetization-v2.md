# 16 Monetization v2: gentler pass prices, three new small purchases, gifts for every pass

Date 2026-11-28. Owner's brief: "reduce the price of all the gamepasses a little, not much; find ways to
insert micro-transactions; study how Roblox monetization works, how similar games and the real Throw Food
for Animals do it; don't let the economy or the value of the game collapse."

Evidence: `design/research/05-monetization-2026.md` (52 sources; live Roblox catalogues of Throw Food for
Animals and 10 top games read on 2026-11-28; the reference's raw lists in `design/research/data/`).
Earlier teardown: `design/research/01-reference-game.md` section 10.

STATUS (2026-11-28): LIVE ON ROBLOX. The 7 products were created (ids in `config.Monetization`), the 6
passes and 2 gift products were repriced, and `--prices` reads "same" on all 30 rows. It was looked at in
a play test: the new cards, the Festival grant with its HUD row and odds header, and the stacking 2x Yen
(a pass owner's income went from 245K/s to 490K/s). GIFT mode was NOT seen: it needs a second player.
The published place (private) still shows the old prices on its cards until the next publish.

## 1. What the research says (the parts that decide the numbers)

- **Our six passes already sit at the market median.** Median game: 6 passes. Simulation genre: typical
  pass 149, middle half 99-249. A top game's cheapest pass is typically 79 and its priciest 499. 66% of
  prices end in 9. Our passes were 79-299.
- **Roblox's own price tests: most creators price too high.** Its recommendations are mostly cuts, and the
  median gain was +4%. Regional (lower) prices raised paying users 14-52% in the countries tested. So a
  small, broad cut is the evidence-backed direction. A big cut is not: cheaper items sell more copies but
  do not always earn more.
- **The money is in repeatable products, not passes.** The reference sells 2 passes and 54 products;
  Steal a Brainrot 3 and 114+; Grow a Garden 0 and hundreds. The ones that work are small, social,
  self-scaling buys: server luck, luck-roll bundles, time skips worth "N minutes of YOUR income", short
  timed boosts, and gift copies of every pass.
- **Robux packs:** 80 R$ = $0.99 (mobile), 400 = $4.99, 800 = $9.99. A 79 R$ item fits the smallest pack;
  99 needs the 400 pack.
- **We net about 26 US cents on a 99 R$ sale** (70% share, DevEx $0.0038). The 18+ US rate of $0.0054
  needs R15-only avatars, which this game already is.
- **Policy (binding):**
  - Paid random items must show percentage odds before purchase.
  - A luck boost must state its effect, and the odds on screen must follow it while it runs.
  - No fake scarcity, no restarting countdowns, no permanent "sales"; calm wording for minors.
  - The game already meets this: SummonOdds and ThrowOdds show percentages, `PolicyService` hides the
    scrolls, and the stickers are derived from real per-unit prices.
  - One gap was found and fixed (section 4): the odds page did not follow Festival's mutation boost.

## 2. Pass prices, first pass (SUPERSEDED the same day by the owner's list, section 7)

| Pass | Was | Now | Cut | Why this number |
|---|---|---|---|---|
| 2x Yen | 99 | **79** | 20% | the first purchase for most players; 79 fits the 80 R$ ($0.99) pack, and undercuts the reference's x2 Cash (99) |
| 2x Training | 149 | **129** | 13% | still under the genre's typical 149 |
| Auto Throw | 199 | **179** | 10% | the market's "auto" passes sit lower (median 99); kept above 2x Yen and 2x Training because it plays for you |
| VIP | 249 | **219** | 12% | exactly the market median VIP (219) |
| Lucky Aura | 299 | **259** | 13% | luck passes: median 199, middle half 99-299; still the top pass |
| Big Backpack | 79 | **69** | 13% | the cheapest pass, a convenience; still fits the 80 R$ pack |

- All six together: 1,074 -> 934 R$.
- The order of value is kept: Big Backpack < 2x Yen < 2x Training < Auto Throw < VIP < Lucky Aura.
- Gift copies follow their pass exactly.
- Products were NOT repriced. The brief was the passes, and the products' per-minute and per-throw values
  are already at or better than the reference's (our 12 h yen is 0.42 R$/min against its 5 h at 0.66).

**Why the economy does not move.** A price is only what a player pays: no pass gives more or less. The
pacing sim (`tools/economy/econ_v3.py sim`) is unchanged and green:

| | free | all passes | all passes + 2x Yen boost always on |
|---|---|---|---|
| zone 17 | 27h43m | 14h37m | 12h13m |

So paying stays about 1.9x faster than free (2.3x if a spender keeps boosts up nonstop). Power, from
training, still gates the zones.

Values between items stay sane:
- A permanent 2x Yen (79) is cheaper than 2 h of yen (99), as a pass should be.
- Lucky Aura (259) is above 25 Lucky Throws (149).
- Every bundle still costs less per unit than its single.

## 3. New small purchases (all reuse systems the game already has)

| Key | R$ | What | Why |
|---|---|---|---|
| `LuckyThrow3` | 25 | 3 Lucky Throws (8.3 each) | an impulse step between 1 (9) and 5 (39); the cheapest bundle, sold in the same card grid |
| `Festival10m` | 19 | 2x mutation chance for EVERYONE in the server for 10 min, buyer named in an announcement | the social buy, like Server Luck: in a 5-player server one purchase visibly helps four others; reuses Festival Hour (HUD row, music, odds) |
| `YenBoost30m` | 25 | x2 income for 30 min, STACKS with the 2x Yen pass (x4 for pass owners) | a short timed boost (the genre's most common micro-buy). It stacks so it is worth buying to the players who already paid. Worth about 30 min of the buyer's income, the same as the yen packs |
| `GiftVip`, `GiftAutoThrow`, `GiftLuckyAura`, `GiftBigBench` | 219 / 179 / 259 / 69 | gift that pass to a player in the server | nearly every top game gifts every pass; ours gifted only two. The store's GIFT A FRIEND mode already handles any pass with a gift product, so no new UI |

Fair-play line kept: no zone, food, gear or hero catch is behind Robux. Every boost states its exact
effect, and every timer is real.

## 4. What changed in the code

- `Core/Income`: `Mods.boostYen` (the timed 2x) multiplies on top of `doubleYen` (the pass). The spec
  covers alone and stacked. `StateService:IncomeMods` sends them apart, so the starter pack's 30 min of
  2x Yen now also stacks for pass owners.
- `StoreService:GrantProduct`: kinds `boostyen` (adds to `profile.doubleYenUntil`, after any boost
  already running) and `festival` (`EventService:BuyFestival`: the minutes start after the festival that
  is running, so none are swallowed by it).
- `ThrowOdds`: the MUTATIONS table now follows a running Festival (`Events.FestivalMutationMult`), as
  the server's roll does. **This was a policy gap before; it is required now that Festival is sold.**
- `HudController`: the 2x YEN boost row shows for pass owners too (it now does something for them).
- Store / StoreText / Celebrate: names, exact descriptions, section (Festival in LUCK & BOOSTS, 2x Yen in
  YEN PACKS) and the purchase card for the new kinds.
- `tools/mint_monetization.py`: names and icons for the new kinds; `--prices` compares config prices
  with Roblox's live ones, and `--prices --apply` sets Roblox's (Open Cloud PATCH).

## 5. Not done, recommended next (in order of value)

1. **Read prices from Roblox, not the config.** Have the Store read each price with
   `MarketplaceService:GetProductInfo`, falling back to the config. That unlocks two things:
   - Regional pricing, now on by default for new items: Roblox measured +14-52% paying users. Our items
     were minted with it OFF, because hard-coded prices would show the wrong number.
   - Managed Pricing (Roblox's own A/B price tests) once the game passes the transaction threshold.
2. **Server Luck as a ladder** (the reference's best seller: 2x / 4x / 8x / 16x at 19 / 39 / 79 / 159)
   instead of one 29 step. Cheaper to start, pricier at the top; a design call for the owner.
3. **"% of your best" heroes at fixed prices** (the reference's 150% / 300% / 900% at 199 / 299 / 499).
   Ours exist only inside the summon scroll and as the limited hero. A fixed-price ladder is also the
   compliant path for players under the paid-random-items restriction.
4. **Contextual offers, shown once, calm wording:**
   - "5 min Training" on the toast when a zone is sealed by Power.
   - "Big Backpack" when the backpack is full.
   - Both open the Store's card ("View"); neither prompts a purchase by itself.
5. **Private servers** at a low monthly price (Game Settings, the owner's call). With Roblox Plus,
   subscribers' time in paid private servers earns the creator up to 100 R$ per subscriber.

## 6. How it went live (done 2026-11-28, owner's go-ahead)

1. LOOK at the Store in the game (new cards in LUCK & BOOSTS and YEN PACKS; GIFT mode on all six passes;
   the Festival odds header).
2. `python tools/mint_monetization.py --create` makes the 7 new products and writes their ids.
3. `python tools/mint_monetization.py --prices --apply` sets the 6 passes and 2 gift products to the new
   prices.
4. `python ~/.claude/skills/create-roblox-game/scripts/gen_config.py --dir .`, `python tools/gate.py`,
   then `python tools/mint_monetization.py --prices`: it must print "same" on every line.

## 7. Owner's revision (2026-11-28, second pass): LIVE

**Prices set by the owner** (pushed to Roblox; `--prices` reads "same" on all 31 rows):

| Item | Was | Now |
|---|---|---|
| 2x Yen (pass, and its gift) | 79 | 99 |
| 2x Training (pass, and its gift) | 129 | 99 |
| Auto Throw (pass, and its gift) | 179 | 149 |
| VIP (pass, and its gift) | 219 | 219 |
| Lucky Aura (pass, and its gift) | 259 | 199 |
| Big Backpack (pass, and its gift) | 69 | 49 |
| First Sun Swordsman (limited hero, 3x your best) | 399 | 199 |
| Summon Scroll x1 / x3 / x10 | 79 / 199 / 599 | 49 / 119 / 369 (save 19% / 25%) |

VIP is now the top pass. Summon x1 costs the same as the Starter Pack (49), which still holds more:
- a 1.5x hero,
- 5 Lucky Throws,
- 30 min of 2x Yen.

**New: 2x Training 5 min, 9 R$** (`TrainBoost5m`, kind `boosttrain`):
- x2 Power per rep for 5 min.
- STACKS with the pass (x4).
- Buying again adds 5 min (`profile.doubleTrainUntil`).
- It does NOT double the instant training packs (`TrainingService:_perRep(..., packed)`), or a 9 R$ boost
  would halve their price.
- Offered in two places:
  - the Store's new TRAINING section;
  - a card on the training screen (`TrainBoostCard`, UI v6.0 `tools/ui/screens_v60.py`). It slides in 1.5 s
    after a session starts, in the open space left of the trainee, and counts down while the boost runs. Its
    X hides it until the next session.
- A fifth boosts-tray row (`BuffDoubleTrain`).

**Store look:**
- Card names sit on a dark navy plate with a gold rim and gold gems (pass and product cards), not on a band
  in the card's own colour.
- **Bulk buys show the one-by-one price struck through and the saving:**
  - "~~225~~ -34%" over the 149 button.
  - The "one-by-one" price is the kind's smallest size times the amount (`Store.luau` `bulk()`).
  - It is a permanent volume price, never a "sale", so it is within Roblox's rules on discounts.
  - It shows on the Lucky Throw, yen and training packs and on the x3 / x10 scroll tiles.

**Pacing (econ_v3 sim), zone 17:**

| Profile | Time |
|---|---|
| free | 27h43m |
| the timed 2x Training kept on | 21h19m |
| all passes | 14h37m |
| all passes + both boosts nonstop | 8h36m |

The last row costs about 1,400 R$ over those hours. It is the ceiling: 3.2x faster than free, and Power still
gates every zone.
