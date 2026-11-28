# Roblox monetization research brief (as of 2026-11-28)

Scope: Robux pricing and micro-transactions for an idle/collect game (throw food, catch heroes, yen/s on a plot,
5-player servers, rebirths, "1 in N" luck rolls, Power training). Every claim carries a source number ([n], list at
the end) and a confidence note. "Live API" means I called Roblox's public endpoints myself on 2026-11-28.

---

## 1. How Roblox monetization works for developers (2025-2026)

**Passes vs developer products** [1][2]
- Pass: one-time purchase, permanent perk (2x, VIP, auto, storage). Roblox records ownership.
- Developer product: can be bought again and again (currency, boosts, eggs, skips, luck). The game has to grant and
  record it (ProcessReceipt and DataStore). Roblox does not keep a per-player record.
- Subscriptions (in-experience): a monthly perk. Since 2026-04-01 they can be priced in **Robux, from 49 R$**, or in
  local currency. Creators get 70% of month 1 and of every renewal. The price can change once every 60 days, and
  subscribers get 30 days' notice of an increase. Regional pricing is forced on for Robux subscriptions, which
  developers objected to [3].
- Private servers: a monthly Robux subscription (can be free). It is regionalized automatically [4]. Roblox Plus
  subscribers' time in **paid** private servers earns the creator up to 100 R$ per subscriber per server per renewal [5].

**Revenue split.** Creators "generally earn 70%" of Robux spent in their game. Roblox's 30% Marketplace Fee applies
to passes and products alike, and Premium no longer changes it [1][6]. The 2026 avatar-item changes (2D clothing) do not
touch passes or products [7]. *Confidence: high.*

**DevEx (official page) [8][9]**
- Standard rate: **$0.0038 per Earned Robux**. 30,000 R$ is the minimum and pays $114. Robux earned before
  2025-09-05 10am PT still cash out at the old $0.0035 rate, first.
- **U.S. 18+ rate: $0.0054**, since 2026-06-08 (+42%). It covers passes, developer products, subscriptions and
  private servers bought by **age-checked U.S. adults**, and only in games whose player characters are **R15 for
  100% of active playtime**. A game that lets players spawn or switch to R6 is ineligible.
- Worked example: a 99 R$ item nets 69 R$ for the creator, which is about $0.26 at the standard rate. The buyer paid
  about $1.24 at the 400-pack rate.
- *Confidence: high (official docs).*

**Regional pricing, price optimization and Managed Pricing [4][10][11][12][13][14]**
- *Regional pricing* (passes since 2025-04, developer products since 2025-10-01). Roblox lowers the price per country
  from purchasing power and exchange rates, staying between 30% and 100% of the base price (example: 1,000 R$ in the US
  is 700 in Brazil and 500 in India). Users on a VPN get the default price. For trades and gifts, use the User Price
  Level API (`GetUsersPriceLevelsAsync`). Roblox's own early numbers:
  - Paying users up 17% in Mexico, 26% in Brazil, 52% in the Philippines (median +26%).
  - Later, for the top 2,500 games in 2025: total Robux spend up 4-10%, players and playtime up 1-6%, and pass
    purchases in discounted regions up 43-52%.
- *Price optimization*: two-week A/B tests run by Roblox.
  - It needs **dynamic prices**: the client reads them through `MarketplaceService:GetProductInfo` or
    `GetDeveloperProductsAsync`. Hard-coded prices block it.
  - It is gated on transactions: 100k a month at launch (2024-10), later 60k a month.
  - Result: **median +4% earnings**. Roblox says "most creators price … too high", so recommendations are often
    **cuts**. Slap Battles reported more than +15%.
- *Managed Pricing* (2026-06-15) merges the two into one opt-in. Tests run at least every 90 days, and a new price is
  adopted only if it shows positive incremental revenue. New games and new items are enrolled **by default**.
- Developer complaints:
  - Players are not told a test is running (one saw 100 R$ one day and 150 the next).
  - Tiered items cannot be linked to move together.
  - Tests cannot be started on demand.
- **Should we enable it?** Regional pricing: yes. It has a positive, Roblox-measured effect, and it is on by default
  anyway. Price optimization can only run once the game passes the transaction threshold. **Prerequisite today: make
  every price in our shop dynamic, not hard-coded.**
- *Confidence: high on the mechanics; the uplift figures are Roblox's own, not independently checked.*

**Rewarded video ads [15][16][17]**
- Launched to games with 100k+ average DAU in Aug 2025, then widened to "tens of thousands more" creators.
- Shown only to users 13+.
- Roblox's estimate: up to about 3% of earnings at first, with a long-term goal of 5-10% from all ad products.
- Third-party rewarded-video SDKs have been banned since 2026-05-04.
- Rewarded-video earnings now count in Ads Manager ROAS (2026-10).
- The current eligibility threshold is not published in what I found.
- *Confidence: medium.*

**Creator Rewards (replaced Premium Payouts / engagement payouts, live 2025-07-24/25) [18][19]**
- Daily Engagement pays **5 R$ per day** per "Active Spender" (spent $9.99 or more in the last 60 days) when the game is
  among the first three that user plays for 10+ minutes that day.
- Audience Expansion rewards bringing in new or returning users (rates not published).
- The Robux are held 60 days.
- *Confidence: high on Daily Engagement, low on Audience Expansion rates.*

**Roblox Plus (2026-04-30, $4.99/month, replaced Premium) [5][20]**
- The creator gets **250 R$ a month (up to 750 R$) per new subscriber** who signs up through the game's own prompt.
- The 10% Robux purchase bonus was removed on 2026-05-30.
- More than 300M R$ was paid to creators in Plus incentives in its first four months [21].
- *Confidence: high.*

**Other 2025-2026 changes that matter**
- **Roblox-funded discounts (2026-09-09).** Some users see Roblox-funded offers on in-game passes and products. The
  creator is **paid on the undiscounted price**. There is no per-item opt-out [22].
- **Cross-game sales of passes and products** stop from May 29, 2026 [23]. This comes from a search summary of
  secondary coverage and is not verified against a Roblox post.
- **All-ages publishing (from 2026-05-19).** It needs ID verification, 2FA, and Roblox Plus (or a refundable 1,000 R$ fee
  per game). The game is first evaluated with age-checked 16+ players and reaches under-16s only after it passes [24][25].
- **Minimum prices.** I found no 2025-2026 change for passes or products.
  - Robux subscriptions: 49 R$ minimum [3].
  - Live API data shows products at 1-2 R$ (e.g. Throw Food for Animals' 2 R$ product), so the floor is about 1 R$.
  - *Confidence: medium.*

---

## 2. Price psychology on Roblox

**What players pay for Robux (US) [26][27][28]**

| Pack (app store) | USD | USD per R$ | Web / gift card (where stated) |
|---|---|---|---|
| 80 R$ | $0.99 (mobile only) | 0.0124 | n/a |
| 400 R$ | $4.99 | 0.0125 | ~500 R$ on web |
| 800 R$ | $9.99 | 0.0125 | ~1,000 R$ on web |
| 1,700 R$ | $19.99 | 0.0118 | same |
| 4,500 R$ | $49.99 | 0.0111 | same |
| 10,000 R$ | $99.99 | 0.0100 | same |
| 22,500 R$ | $199.99 (web) | 0.0089 | n/a |

- Since the 2026-05-30 change, Plus/Premium members no longer get the 10% bonus.
- *Confidence: medium-high on 400/800/1,700/4,500/10,000 (several 2026 sources agree); medium on the web bonus and the
  80 R$ pack. Roblox's own purchase page renders client-side and could not be fetched.*

**Price-point frequency (large 2026 scrapes of public pass listings) [29][30]**

Statroblox (127,803 passes in 14,537 games, refreshed 2026-11-28):
- Most common: 99 (9.1%), 199 (7.4%), 149 (5.2%), 299 (5.1%), 399 (4.4%), 49 (3.9%), 249 (3.2%), 499 (3.0%),
  79 (2.9%), 29, 19, 39.
- Median pass 150 R$. The middle half sits at 79-349 R$, and 96% of passes are under 1,000 R$.
- **Median 6 passes per game; the top-100 games have a typical pass of 199 R$, 7 passes, and a priciest pass of 680 R$.**
- Simulation genre: typical pass 149 R$, middle half 99-249 R$, 7 passes.
- By pass type: luck 199 (99-299), 2x 149 (89-299), VIP 219 (125-399), auto 99, extra slots 145, skip 99,
  revive 229, admin 399.

BloxFast (21,300 passes, 2,905 charted games, 2026-11-09):
- 66% of prices end in 9. Median pass 199 R$, median VIP 299 R$.
- **A typical top game's cheapest pass is 79 R$ and its priciest 499 R$** (top earners: priciest about 800 R$). The top
  pass is a median 8.1x the cheapest.
- Its suggested ladder: impulse 49-99, core 149-299, VIP 299-499, top 799-1,499.
- VIP in top games: Toilet Tower Defense 229, Sol's RNG 249, Steal a Brainrot 375 (live API today: 281), Pet Sim 99 400,
  Adopt Me 480.

*Confidence: high that these are the observed distributions. They are scrapes of what developers charge, not proof of
what sells.*

**Why 99 / 149 / 199 / pack-fit prices**
- Ending in 9 is the norm (66% of passes) [30]. There is **no Roblox-published test of 99 vs 100**. A developer asked
  whether price optimization tests that; it went unanswered [13].
- Forum anecdotes conflict: 60 R$ passes outsold 100 R$ ones but earned less in total. One developer's study found the
  most profitable passes clustered near 250, 750 and 5,000 R$ [31]. *Low confidence.*
- **Pack-fit pricing is visible in the live data.**
  - Bee Swarm prices most products at exactly 400 / 800 / 1,700 / 4,500 R$ (the pack sizes).
  - Grow a Garden's most-used prices include 1,699 (27 products) and 4,999 (16).
  - Throw Food for Animals' tops are 499 and 799, and its 640 Ultra Pack sits under the 800 pack.
  - The reasoning (one pack buys exactly one item, or the leftover nudges the next buy) is developer practice, not a
    measured effect. *Observed: high. Causal effect: unproven.*
- Rule of thumb from these figures: **99 is the impulse step (one 80/$0.99 pack does not cover it, a 400 pack buys four)**,
  199 or 249 is the core step, and 399 or 499 fits a single 400 or 500 pack.

---

## 3. What top simulator / collect games sell (live API, 2026-11-28)

**Endpoints.** `apis.roblox.com/game-passes/v1/universes/{id}/game-passes?passView=Full` and
`/developer-products/v2/universes/{id}/developerproducts` both **answered HTTP 200 with no auth**. This contradicts a
pricing site that calls developer products "not public" [29].

**Caveats**
- The product list includes legacy, test and A/B items still flagged IsForSale; a listing does not prove the item is
  shown in game.
- 999,999,999 R$ entries are disabled placeholders.
- These are default (US) prices; regional and test prices differ per player.

### Throw Food for Animals (Goofy Chupacabra, universe 10766972131)
Created 2026-09-18. **344,083 playing**, 502M visits, 5-player servers, 258k up / 16k down votes.

**Passes: only 2**
- x2 Cash: 99
- x2 Training Power: 149
- Gift versions are sold as products at the same price.

**Products (54 listed)**

| Group | Items and prices |
|---|---|
| Server luck (doubling ladder; each +15 min for the whole server; at 16x it extends the time) | 2x: 19 · 4x: 39 · 8x: 79 · 16x: 159 |
| Lucky throws, "100x luck", stored | 5: 39 (7.8 each) · 10: 69 (6.9) · 50: 299 (6.0) · 100: 499 (5.0) |
| Lucky throws, single | Super Lucky Throw: 9 |
| Lucky throws, older "best of 30 rolls" set (probably legacy or a test) | 3: 27 · 35: 299 · 60: 499 |
| Money (time skip: "as much as your animals make in X") | 3 min: 24 · 18 min: 59 · 90 min: 79 · 5 h: 199 (value per R$ rises about 12x from smallest to largest) |
| Training (two overlapping sets, probably an A/B or reprice) | 5 m: 39 · 15 m: 99 · 30 m: 179, and also 2 m: 39 · 5 m: 99 · 15 m: 179 |
| Training boost | 2x for 30 s: 49 |
| Offline | 2x Offline Earnings: 49 |
| Throw Power | +5: 2 · +30: 9 · +150: 39 · +500: 99 |
| Eggs, current ladder | x1: 99 · x3: 249 · x10: 799 (x3 about 17% off, x10 about 20% off) |
| Eggs, older ladders | Magma: 60 / 150 · Rainbow: 99 / 249 · Enchanted: 79 / 199 / 649 |
| Halloween eggs | 80 / 200 |
| **"% of your best animal" items** | Mammoth 150%: 199 · Giant Squid 300%: 299 · Pumpkin Monster 900%: 499 · Halloween / Enchanted eggs "up to 900% / 1200% of your best" |
| Limited-time animals (named by income) | 40 · 156 · 4,400 · 12,000 |
| Ultra Pack (cash + 2 animals) | 640 |
| Gingerbread holiday base skin (+3% cash) | 399 |

### Steal a Brainrot (universe 7709344486, about 57.7k playing)
- **Passes:** VIP 281, 2x Money 224, Admin 5,999. 281 and 224 are odd values that look like price-optimized ones; a
  guide on 2026-11-10 saw 375 and 299 [32].
- **Products:**
  - Skip Timer on eggs: 19 / 49 / 99 / 199.
  - Wheel spins: 1x 99 (49 "DISCOUNT"), 3x 199, 10x 499.
  - Server luck: 2x 249 · 4x 999 · 8x 2,999.
  - Lucky blocks: Mythic 131, God 299, Secret 1,124, 3 Secret 3,373, 8 Secret 8,994, a mixed trio 1,555.
  - Cash packs: 59 / 379 / 659 / 1,249 / 2,499.
  - StarterPack 189.
  - Base unlocks / floors 39 each.
  - **Every pass and item has two [GIFT] twins at the same price.**

### Pet Simulator 99 (universe 3317771874, about 161k playing)
- **Passes (13 on sale, 175 to 3,250):** Auto Farm 175, Lucky 275, Auto Tap 350, +15 Pets 375, VIP 400, +15 Eggs 625,
  Daycare Slots 625, Ultra Lucky 800, Magic Eggs 1,200, Super Shiny Hunter 1,600, Super Drops 2,400,
  Double Stars 2,400, Huge Hunter 3,250.
- **Products:**
  - Lucky Noob eggs: 1 / 3 / 10 / 100 for 90 / 185 / 485 / 3,950 (the 100-pack is 56% off per egg).
  - "Expert Starter Pack! Incredible one-time deal!" 399.
  - Restocks 29 / 79.
  - Booth and hoverboard cosmetics at 200.
  - Enchants up to 2,900.

### Fisch (universe 5750914919, about 96k playing)
- **Passes (9 on sale, 99 to 399):** Supporter 169, Double XP 289, Enchant / Spawn Boat / Appraisers Luck 299,
  Sell / Appraise Anywhere 399, Emote and Bobber packs 99.
- **Timed luck products:**
  - 2x Luck: 1 h 59 · 3 h 119 · 10 h 299.
  - Extend 4x / 8x / 16x luck: +15 min 149 / 299 / 699; +30 min 279 / 559 / 1,299.
- Potion "Skip" 29 / 79 / 249.
- Refresh Daily Shop 35, Refresh quests 25-29.
- **"Credit Pack 5 [First Time Offer]" 789.**
- Gift versions of passes.

### Bee Swarm Simulator (universe 601130232, about 60k playing)
- Its pass perks are sold as **tradable vouchers (products)**: x2 Convert 250, x2 Gather 400, Bear Bee 800.
- Bundles priced at the pack sizes 400 / 800 / 1,700 / 4,500.
- Holiday "Black Friday / Cyber Monday" deals.
- Ticket value packs: 25 for 200, 100 for 400, 1,800 for 4,500.

### Others, brief
- **99 Nights in the Forest** (about 320k playing):
  - Diamonds 20 / 100 / 250 / 700 for 99 / 400 / 900 / 2,500, each with a "Gift" twin.
  - **Revives: self 55, again 95, a friend 95, everyone 230.**
  - Class rerolls 99-400.
- **Rivals** (about 216k playing):
  - Bundle passes 59-1,425, some marked "[30% OFF]" / "[40% OFF]".
  - A "Super Starter Bundle" 67.
  - Daily skin shop (rotating) 299-479.
  - Gift twins.
- **Anime Vanguards:**
  - Passes: VIP 299, Extra Unit Storage 149, Display All Units 599, Cosmetic Recolor 799, Shiny Hunter 1,299.
  - Products: versioned "Value Bundles" 74-99 next to 749-1,499 bundles; trait reroll 1 for 149, 10 for 999;
    30-Day Login Pass 499.
- **Anime Defenders:** VIP 299, 3x Speed 799, 50x Unboxing 799, battle passes 699-799, Luck Potion 99,
  Super Luck Potion 149.
- **Grow a Garden:**
  - 499 products listed, mostly seeds, eggs and cosmetics.
  - "+1 Premium <event> Egg" 149, Auto Restock 79, Event Shop Restock 79.
  - Season 1 premium pass was 749, tier skip 49, whole pass 1,699 [33].

*Confidence: high for prices as listed today; medium for which items are actually shown in each game.*

---

## 4. Micro-transaction patterns, fairness and policy

**Patterns seen in the live data (section 3)**
- **Server-wide luck.** A doubling ladder with time stacking (TFfA 19 / 39 / 79 / 159; Steal a Brainrot 249 / 999 / 2,999).
  It is social (everyone in the server benefits and sees who bought it), cheap to enter, and in a 5-player server the
  buyer's money visibly helps 4 others. I found no measured data on why it works. *Low confidence on effect.*
- **Lucky-roll bundles** with a steep volume discount (TFfA 7.8 down to 5.0 R$ per throw; Pet Sim 99's 100-egg pack at
  56% off per egg).
- **Time skips scaled to the player's own income** ("as much as you make in 3 min / 18 min / 90 min / 5 h"), and
  **"% of your best" pets** (150% / 300% / 900%). Both stay useful at any progress level and survive rebirths.
- **Short timed boosts:** Fisch 2x Luck 1 h 59 R$, extensions +15 / +30 min; TFfA 2x training 30 s for 49 R$.
- **Starter packs / first-time offers:** TFfA none found; Steal a Brainrot 189; Pet Sim 99 399 "one-time deal";
  Fisch "First Time Offer" 789; Rivals 59-67.
  - Roblox's design doc: starter packs **raise conversion** and give an average **+2-10% revenue**. Show them
    when a new player first spawns, not behind a tutorial [34].
  - Community norm: price at total value minus a discount, typically under 30% off [35].
- **Bundles with "save X%":** TFfA egg x3 / x10 at 17-20% off; Rivals labels "[30% OFF]".
- **Gifting:** gift twins of every pass and item are near-universal in the top games (Steal a Brainrot, TFfA, Fisch,
  99 Nights, Rivals, Anime Vanguards).
  - With regional pricing on, use the User Price Level API so a low-price region cannot gift to a high one [12].
- **Restock / skip-timer / shop refresh:** Grow a Garden 79, Fisch 35, Steal a Brainrot skip timers 19-199, Dig's
  traveling-merchant reroll 45.
- **Revives / continue:** 99 Nights 55 / 95 / 230. Revive passes typically sell at 229 [29].
- **Limited-time items and rotating shops:** TFfA limited animals and holiday skin; Rivals' daily skins; Bee Swarm's
  holiday bundles.
- **Private servers.** I could not read their prices from the public APIs. They are regionalized automatically, and
  Plus subscribers' time in paid private servers earns up to 100 R$ per subscriber per server [4][5].
  *Confidence: low on typical prices.*

**Fair vs predatory: what critics name [36][37][38][39][40]**
- Academic and advocacy work (2025-2026) names these as problems:
  - Chance-based paid rewards.
  - False urgency (countdowns, limited-time offers).
  - Fake or inflated "worth" and fake discounts.
  - Spending prompts after a loss.
  - "Near-miss" visuals.
  - Pay-to-progress framed as necessary.
  - Layered currencies that hide the real price.
- Evidence behind that:
  - U. Sydney (2026-05) found these in 14 of 15 games studied.
  - A UW crawl found "predatory monetization" in over 50% of 82 worlds.
  - Pet Simulator 99 was named for chance-based spending (Sydney, 2025).
  - A former Square Enix executive called Grow a Garden "somewhat evil" for pay-to-grow and pay-to-steal.
  - Fairplay and NCOSE asked the **FTC** to investigate Roblox kid spending (2026-05-20). The complaint cites false
    scarcity, loot boxes and wheels, and currency obfuscation.
- What reads as fair: permanent passes with clear effects, true descriptions, odds shown, timers that are real, and
  discounts that are genuinely temporary. *Confidence: medium (critics' framing, not a ruling).*

**Roblox policy (binding)**
- **Paid random items [41]:** anything random bought with Robux, or with currency bought with Robux, counts: eggs,
  wheels, chests, **luck boosts, pity, rate-ups**. The rules:
  - Show all outcomes with **actual numerical odds as percentages that sum to exactly 100%**. Long decimals may be
    rounded with a disclaimer.
  - Put the odds behind a visible "Info" / "Details" button **before purchase**; a bare (i) icon is not enough.
  - **Explain a luck boost's numerical effect before purchase**, and update the shown odds live while it is active.
  - If `PolicyService:GetPolicyInfoForPlayerAsync().ArePaidRandomItemsRestricted` is true, the game must do one of:
    offer a free path, use a fixed disclosed order, sell the outcome directly at its expected value, hide the item,
    block it with a message, or keep the player away from it.
  - `IsPaidItemTradingAllowed` governs whether paid outcomes may be traded.
  - **Implication for us:** paid Lucky Throws, Summon Scrolls and Server Luck all fall under this. A card showing only
    "1 in N" base odds is likely **not sufficient**: the policy asks for percentages and for the player's boosted odds.
  - *Confidence: high (official).*
- **Pressure tactics, from Roblox's monetization docs [2]:**
  - Don't claim an item is almost out of stock or only briefly available if that isn't true.
  - Don't use a countdown that is inaccurate or **restarts for the same item**.
  - Discounts must be real: a permanent "sale" isn't, and a discount lasting only a very short time is called unfair
    pressure.
  - Never mislead, confuse or pressure.
  - For minors, avoid urgent copy: use "View Item" rather than "GET IT NOW", and "Open Shop" rather than
    "BUY BEFORE IT'S GONE".
  - *Confidence: high (official guidance; enforcement is unclear).*
- **Under-13 and ads.**
  - The 2023 rule kept ads from under-13s. It was loosened 2026-05-04 for age-appropriate formats [42][43].
  - Passes and products inside a game are **not** "advertising" [42].
  - Rewarded video is shown to 13+ only [15].
  - Kids (5-8) / Select (9-15) accounts (2026-06) gate which games under-16s see. They add no specific spending-prompt
    rules that I found [24].
  - Parents can set spending limits, down to $0 [44].
  - *Confidence: medium. I found no 2025-2026 rule aimed specifically at purchase-prompt frequency.*

---

## 5. Conversion, ARPPU / ARPDAU benchmarks, and passes vs products

**Platform level**
- Roblox told Fortune that **only 1.4% of DAU were payers in Q1 2026** (daily payer share, platform-wide) [37].
- Q3 2026: 30.3M monthly unique payers against 138M DAU; bookings per DAU $12.29 for the quarter (−3%); bookings per
  monthly payer $18.69 (+5%) [45]. These figures include avatar-shop spend.
- *Confidence: medium (a company statement in the press, and secondary earnings summaries).*

**GameAnalytics 2025 Roblox report [46]**
- ARPPU (USD per paying user per day) across all games: 25th percentile $0.13, **median $0.72**, 75th $3.00,
  90th $9.91.
- It rises with session length: median $0.48 at 0-3 min sessions, $2.12 at 25+ min.
- The report gives no conversion or genre split.
- *Confidence: medium-high (a large SDK dataset, but biased toward games that use the GA SDK).*

**Payer conversion "benchmarks"**
- A third-party guide says 1-3% is average, 3-5% strong and 5-8% excellent, "based on data across hundreds of games",
  with no method shown [47].
- *Confidence: low.*

**ARPDAU**
- One blog estimates developer-net ARPDAU of $0.003-0.006 for conservative monetization and $0.015-0.025 for
  well-monetized games. These are the author's estimates [48].
- An analytics PM on the DevForum said low conversion can come from geography (where the game is promoted) [49].
- *Confidence: low.*

**Passes vs products share**
- **No published Roblox or genre data found.** Opinion holds that repeatable products carry recurring revenue in
  simulators [50].
- A guide suggests 60-70% of the shop *surface* go to passes and 30-40% to products, with no basis given [47].
- Observation: the leading collect games lean heavily on products. Throw Food for Animals has 2 passes and 54 products;
  Steal a Brainrot 3 passes against 114+ products; Grow a Garden 0 passes on sale against hundreds of products.
  Pet Sim 99 is the pass-heavy exception, with 13 passes up to 3,250.
- *Confidence: low on share; high on the observed catalog shape.*
- Use the Creator Hub (Monetization > Overview: conversion, ARPPU, ARPDAU by product and region) for real numbers once live.

---

## 6. Lowering prices: evidence and risks

**Evidence that cuts can raise revenue**
- Roblox's price-optimization tests found "most creators price in-experience items **too high**". Many
  recommendations were cuts, and the median result was **+4% earnings** (Slap Battles more than +15%) [10][11][14].
- Regional (lower) prices raised paying users 14-52% in tested countries and total spend 4-10% [11][12][14].
- Price optimization keeps a new price only when the test shows positive incremental revenue. Roblox does not claim
  that cuts always win [14].
- Forum anecdotes cut both ways: cheaper passes sold more units but did not always earn more [31].
- *Confidence: medium-high that modest, tested cuts help on average; there is no evidence for blanket cuts.*

**Risks of discounting**
- **Players who already paid feel cheated.** Price changes are allowed, but buyers get angry. The forum consensus is no
  Robux refunds (Roblox support handles refunds); give earlier buyers a perk or cosmetic instead [51].
  - Outside Roblox, Rocket League and Spectre Divide refunded the difference after backlash [51].
- **Anchoring and expectation.** Developers worry Roblox-funded discounts teach players to wait for sales, and that
  those discounts stack with their own [22].
- **A test shows different players different prices with no notice**, which confuses them (100 R$ one day, 150 the
  next) [13].
- **Unfair-pressure rules.** A permanent "sale" or a very short discount breaks Roblox's guidance [2].
- **Currency devaluation.** Cheap repeatable products (luck, skips) devalue earned progress. The research names the
  "pay-to-progress framed as necessary" pattern [36].
- *Confidence: medium.*

---

## Our list against the reference game (observation, not a recommendation)

- **Passes.**
  - Ours: six, from 79 to 299 (2x Yen 99, 2x Training 149, VIP 249, Auto Throw 199, Lucky Aura 299, Big Bench 79).
  - Reference (TFfA): two (99 / 149).
  - Market: median 6 per game; simulation typical 149, middle half 99-249.
  - Our count and range sit at the market median.
- **Server Luck.** Ours is one tier at 29. The reference uses a 4-step doubling ladder at 19 / 39 / 79 / 159.
- **Lucky Throws.**
  - Ours: 1 / 5 / 25 for 9 / 39 / 149 (9.0, 7.8, 6.0 R$ each).
  - Reference: 5 / 10 / 50 / 100 for 39 / 69 / 299 / 499, ending at 5.0 R$ each; it has no 25-pack and goes to 100.
- **Yen packs.**
  - Ours: 29 / 99 / 299 for 15 min / 2 h / 12 h.
  - Reference: 24 / 59 / 79 / 199 for 3 min / 18 min / 90 min / 5 h. Its steps are cheaper, and value rises steeply.
- **Gaps against the reference:**
  - No "% of best" heroes or eggs (its 150% / 300% / 900% at 199 / 299 / 499).
  - No limited-time hero ladder.
  - No holiday base skin.
  - No Throw Power packs (reach is Power in our game).
- **Policy gaps to check:**
  - Odds shown as percentages, plus live boosted odds for luck items.
  - Handling of `ArePaidRandomItemsRestricted` for Lucky Throws, Summon Scrolls and Server Luck.
  - Dynamic prices, so Managed Pricing can test them.
  - R15-only avatars for the 18+ DevEx rate.

---

## Sources

1. Roblox Creator Hub, Turn your creativity into income (economics): https://create.roblox.com/docs/production/monetization/economics
2. Roblox Creator Hub, Monetization overview (practices to avoid): https://create.roblox.com/docs/production/monetization
3. DevForum, Let Your Players Pay for Subscriptions within Experiences in Robux (2026-04-01): https://devforum.roblox.com/t/let-your-players-pay-for-subscriptions-within-experiences-in-robux/4552995
4. Roblox Creator Hub, Managed pricing: https://create.roblox.com/docs/production/monetization/managed-pricing
5. DevForum, Introducing Roblox Plus: https://devforum.roblox.com/t/introducing-roblox-plus/4567894 ; Creator Hub, Roblox Plus: https://create.roblox.com/docs/production/monetization/roblox-plus
6. DevForum, Unified Marketplace Fee for Dev Products and Game Passes: https://devforum.roblox.com/t/unified-marketplace-fee-for-dev-products-and-game-passes/507109
7. DevForum, Unifying 2D and 3D Avatar Item Publishing: https://devforum.roblox.com/t/building-stronger-protections-and-a-more-consistent-marketplace-unifying-2d-and-3d-avatar-item-publishing/4722717
8. Roblox Creator Hub, Developer Exchange: https://create.roblox.com/docs/production/monetization/developer-exchange
9. Roblox Creator Hub, U.S. 18+ exchange rate: https://create.roblox.com/docs/en-us/production/monetization/18-plus-devex-rate ; Roblox newsroom (2026-04-30): https://about.roblox.com/newsroom/2026/04/roblox-fuels-high-fidelity-games-over-18-players-increases-qualifying-devex-rate-42
10. DevForum, Introducing Price Optimization (2024-10-07): https://devforum.roblox.com/t/introducing-price-optimization-find-the-best-prices-for-in-experience-items-and-passes/3186081
11. Roblox newsroom, Roblox launches regional pricing (2025-04-22): https://about.roblox.com/newsroom/2025/04/roblox-launches-regional-pricing-for-in-experience-items
12. DevForum, Introducing Regional Pricing for Developer Products (2025-10-01): https://devforum.roblox.com/t/introducing-regional-pricing-for-developer-products/3971235
13. DevForum, Price Optimization Now Includes Item-Level Price Recommendations (2025-08-22): https://devforum.roblox.com/t/price-optimization-now-includes-item-level-price-recommendations/3894427
14. DevForum, Managed Pricing: One System for Better Pricing and Earnings Growth (2026-06-15): https://devforum.roblox.com/t/managed-pricing-one-system-for-better-pricing-and-earnings-growth/4684738 ; Creator Hub, Price optimization: https://create.roblox.com/docs/production/monetization/price-optimization
15. DevForum, More Creators Can Now Use Rewarded Video Ads (2025-08): https://devforum.roblox.com/t/more-creators-can-now-use-rewarded-video-ads/3838678
16. DevForum, Ads for Creators: RDC Recap: https://devforum.roblox.com/t/ads-for-creators-rdc-recap-and-what%E2%80%99s-next/3929106
17. DevForum, Ads Manager RDC Recap (2026-10-02): https://devforum.roblox.com/t/ads-manager-rdc-recap-earnings-roas-reporting-incrementality/4909790 ; New Advertising Policies & Standards: https://devforum.roblox.com/t/new-advertising-policies-standards/4527365
18. Roblox Creator Hub, Creator Rewards: https://create.roblox.com/docs/creator-rewards
19. DevForum, Introducing Creator Rewards: https://devforum.roblox.com/t/introducing-creator-rewards-earn-more-by-growing-the-community/3777628 ; Tubefilter (2025-06-24): https://www.tubefilter.com/2025/06/24/roblox-creator-rewards-program-robux-for-engagement-retention/amp/
20. Roblox newsroom, Introducing Roblox Plus: https://about.roblox.com/newsroom/2026/04/introducing-roblox-plus-subscription ; Tubefilter: https://tubefilter.com/2026/04/13/roblox-plus-creator-payouts
21. Tubefilter, RDC 2026 (2026-09-11): https://www.tubefilter.com/2026/09/11/roblox-developers-conference-2026-game-apps-creator-payouts-roblox-wallet-roblox-card/
22. DevForum, Roblox-Provided Discounts on In-Game Items (2026-09-09): https://devforum.roblox.com/t/roblox-provided-discounts-on-in-game-items/4861443
23. PiunikaWeb (cross-game pass sales ending, 2026-05-05): https://piunikaweb.com/2026/05/05/roblox-disable-gamepasses-sales-players-furious/
24. Roblox Creator Hub, Kids and Select: https://create.roblox.com/docs/production/publishing/kids-and-select
25. DevForum, New Publishing Requirements & Evaluation Process (2026-04-13): https://devforum.roblox.com/t/new-publishing-requirements-evaluation-process-for-games/4573166
26. RoWatcher, Robux prices 2026: https://rowatcher.com/news/robux-prices-bundles-2026-guide
27. Axeetech, Robux packages by platform (2026-05-20): https://axeetech.com/robux-packages-for-all-platforms/ ; Coingate: https://coingate.com/en/gift-cards/articles/article/robux-prices-how-much-is-robux-in-dollars-euros-and-more ; Timesaver: https://timesaver.gg/blog/robux-to-usd
28. PocketGamer.biz, up to 25% more Robux on web: https://www.pocketgamer.biz/tim-sweeney-praises-roblox-fighting-the-apple-tax-as-it-gives-up-to-25-more-robux-for-web-purchases
29. Statroblox, Roblox Game Pass Prices (127,803 passes): https://statroblox.com/guides/roblox-game-pass-pricing
30. BloxFast, Roblox gamepass prices (21,300 passes, 2026-11-09): https://bloxfa.st/guides/roblox-gamepass-prices
31. DevForum threads: https://devforum.roblox.com/t/would-you-rather-put-low-or-high-gamepass-prices/2536365 ; https://devforum.roblox.com/t/is-it-best-to-put-your-prices-for-game-passes-developer-products-high-or-low/594287 ; https://devforum.roblox.com/t/the-economic-guide-to-gamepass-price-optimization-maximize-profit/717775
32. Buffget, Steal a Brainrot game pass prices 2026: https://buffget.com/news/steal-a-brainrot-game-pass-prices-robux-2026
33. Sportskeeda, Grow a Garden Season 1 Pass: https://www.sportskeeda.com/roblox-news/grow-garden-season-1-pass-all-tier-rewards-premium-price
34. Roblox Creator Hub, Starter pack design: https://create.roblox.com/docs/production/game-design/starter-pack-design ; Monetization foundations: https://create.roblox.com/docs/production/game-design/monetization-foundations
35. DevForum, Poll: starter pack price points: https://devforum.roblox.com/t/poll-starter-pack-price-points/397653
36. University of Sydney, Misleading and Deceptive Monetisation in Roblox (2026-05-17): https://www.sydney.edu.au/news-opinion/news/2026/05/17/inside-the-pay-to-play-world-of-roblox-targeting-children-.html ; 2025 study: https://sydney.edu.au/content/corporate/news-opinion/news/2025/03/24/literally-just-child-gambling-study-urges-swift-regulation-of-roblox.html
37. Fortune, advocacy groups' FTC complaint (2026-05-20): https://fortune.com/2026/05/20/exclusive-advocacy-groups-file-complaint-roblox-manipulative-design/
38. USENIX SOUPS 2025, How Predatory Monetization Designs Manifest in Child-Friendly Video Games: https://www.usenix.org/conference/soups2025/presentation/song
39. IEEE ConPro 2025 (UW crawl of 82 worlds): https://ieee-security.org/TC/SPW2025/ConPro/papers/eiger-conpro25.pdf
40. GamesRadar, ex-Square Enix exec on Grow a Garden: https://www.gamesradar.com/games/simulation/former-square-enix-exec-says-viral-roblox-hit-grow-a-garden-is-somewhat-evil-do-you-wanna-pay-to-grow-this-faster-do-you-wanna-pay-to-steal-this-from-someones-garden
41. Roblox Creator Hub, Paid random items policy: https://create.roblox.com/docs/production/monetization/paid-random-items
42. DevForum, Simplifying Community Standards & Introducing Advertising Standards: https://devforum.roblox.com/t/simplifying-community-standards-introducing-advertising-standards/2219042
43. The Star, Roblox to overhaul ad policies (2026-03-21): https://www.thestar.com.my/tech/tech-news/2026/03/21/roblox-to-overhaul-ad-policies-introduce-revenue-sharing-in-2027
44. Roblox newsroom, Kids and Select accounts: https://about.roblox.com/newsroom/2026/04/introducing-roblox-kids-and-select-accounts
45. Q3 2026 earnings coverage: https://gaming.net/roblox-q3-revenue-rises-16-as-bookings-fall-12-to-1-7-billion ; https://quartr.com/events/roblox-rblx-q3-2026_ozGBemPh
46. GameAnalytics, 2025 Roblox report: https://www.gameanalytics.com/cn/reports/2025-roblox-report
47. RoLearn, Monetization fundamentals: https://rolearn.dev/guidance/monetization-fundamentals
48. RoWatcher, DevEx math in 2026: https://rowatcher.com/news/devex-math-in-2026-what-you-actually-take-home-per-1-000-players
49. DevForum, Super Low Payer Conversion Rate: https://devforum.roblox.com/t/super-low-payer-conversion-rate/3411035
50. RoWatcher, Developer Products vs Game Passes: https://rowatcher.com/news/developer-products-vs-game-passes-you-re-using-both-wrong ; DevForum, Which will earn the most robux?: https://devforum.roblox.com/t/which-will-earn-the-most-robux/889411
51. DevForum, Is making a gamepass cheaper allowed?: https://devforum.roblox.com/t/is-making-a-gamepass-cheaper-allowed/1174333 ; Players ask for refund after gamepass nerf: https://devforum.roblox.com/t/players-ask-for-refund-after-gamepass-nerf/1156739 ; Kotaku (Rocket League refunds): https://kotaku.com/the-prices-for-items-in-rocket-league-s-new-microtransa-1840374624
52. Live Roblox public APIs, called 2026-11-28 with no authentication (all HTTP 200):
    - `https://apis.roblox.com/game-passes/v1/universes/{universeId}/game-passes?passView=Full&pageSize=100`
    - `https://apis.roblox.com/developer-products/v2/universes/{universeId}/developerproducts?limit=100`
    - `https://games.roblox.com/v1/games?universeIds=...`
    - Universe ids: Throw Food for Animals 10766972131, Steal a Brainrot 7709344486, Pet Sim 99 3317771874,
      Fisch 5750914919, Bee Swarm 601130232, Grow a Garden 7436755782, 99 Nights 7326934954, Rivals 6035872082,
      Anime Vanguards 5578556129, Anime Defenders 5836869368.
