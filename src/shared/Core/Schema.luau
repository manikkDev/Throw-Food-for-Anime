--!strict
-- Schema - the saved profile: its default shape and how old saves reach it.
-- Pure. DataService is the only code that loads or stores one.
--
-- Rules for anything added here:
--   * string keys only (a DataStore turns mixed tables into garbage)
--   * no Instances, no functions, no NaN or infinity
--   * a new field gets a default below and old saves pick it up in `reconcile`
--   * a changed MEANING gets a version bump and a migration step

local Schema = {}

Schema.VERSION = 3

export type Profile = {
	v: number,
	yen: number,
	yenLifetime: number,
	power: number,
	powerRecord: number,
	bestZone: number,
	dry: number,
	aim: number,
	rebirth: number,
	foods: { [string]: boolean },
	food: string,
	autoFood: boolean,
	cookbook: { [string]: boolean },
	gear: number,
	slots: number,
	bonusSlots: number,
	heroes: { [string]: any },
	nextUid: number,
	index: { [string]: any },
	zonesClaimed: { [string]: boolean },
	luckyThrows: number,
	grantedPasses: { [string]: boolean },
	receipts: { string },
	-- the last receiver a gift purchase was approved for (StoreService): Roblox may retry the receipt after a
	-- rejoin or a crash, and the gift must still know who it is for. userId 0 = none.
	giftTarget: { userId: number, key: string, name: string, at: number },
	-- ids of inbox gifts this player has opened (Core/Gifts), newest last: a gift is never opened twice
	giftsClaimed: { string },
	daily: { day: number, streak: number },
	gifts: { day: number, claimed: { [string]: boolean } },
	codes: { [string]: boolean },
	tutorial: number,
	-- the beginner guide (plan 18): steps done, and switched off by SKIP
	guide: number,
	guideOff: boolean,
	settings: { [string]: any },
	-- caught, rarestOneIn, rarestId, playSeconds, sessions, firstJoin, lastJoin, longestSession,
	-- robuxSpent, purchases, passesBought (see Schema.default)
	stats: { [string]: any },
	lastSeen: number,
	away: { yen: number, seconds: number },
	starterPack: boolean,
	groupReward: boolean,
	doubleYenUntil: number,
	-- a timed 2x Training (the TrainBoost product), os.time() it ends; stacks with the pass
	doubleTrainUntil: number,
}

--- A brand-new profile.
function Schema.default(cfg: any): Profile
	local starter = cfg.Foods[1].Id
	return {
		v = Schema.VERSION,
		yen = 0,
		yenLifetime = 0,
		power = cfg.Training.StartPower,
		-- the highest Power ever held: training is faster below it (muscle memory)
		powerRecord = cfg.Training.StartPower,
		-- the furthest zone ever reached: gear, foods and plot slots unlock by it
		bestZone = 1,
		-- throws in a row without an Epic or better (the dry-streak luck)
		dry = 0,
		-- the zone the player aims at; 0 = as far as their Power reaches
		aim = 0,
		rebirth = 0,
		foods = { [starter] = true },
		-- the pinned food; with autoFood on, every throw uses the best owned food for its world
		food = starter,
		-- OFF for a new player (owner, 2026-11-28): the beginner guide has them switch it on in the Food Shop;
		-- skipping the guide switches it on for them (StateService:_guide). Buying a food equips it either way.
		autoFood = false,
		-- worlds whose three dishes are all owned and rewarded (zone id -> true)
		cookbook = {},
		gear = 1,
		slots = cfg.Plot.StartSlots,
		bonusSlots = 0,
		heroes = {},
		nextUid = 1,
		index = {},
		zonesClaimed = {},
		luckyThrows = 0,
		grantedPasses = {},
		receipts = {},
		giftTarget = { userId = 0, key = "", name = "", at = 0 },
		giftsClaimed = {},
		daily = { day = 0, streak = 0 },
		gifts = { day = 0, claimed = {} },
		codes = {},
		-- the old objective line's progress (before plan 18); read only to spot veterans
		tutorial = 0,
		-- the beginner guide (Core/Guide): steps done (0 .. Guide.COUNT), and SKIP
		guide = 0,
		guideOff = false,
		settings = {
			music = 0.6,
			sfx = 0.8,
			fastReveal = false,
			lowDetail = false,
			-- (plan 17) Low detail was switched on ONCE by the frame-rate watch (DetailController): never again
			autoLow = false,
			hideOthers = false,
			autoSellCommon = false,
			autoSellUncommon = false,
			autoSellRare = false,
		},
		-- lifetime numbers about the player (counters and unix times only, never a growing log: per-event detail
		-- goes to AnalyticsService). Kept in this one record so a right-to-erasure request deletes them with it.
		stats = {
			caught = 0,
			rarestOneIn = 0,
			rarestId = "",
			playSeconds = 0, -- total time in the game (the income tick adds each second played)
			sessions = 0, -- joins
			firstJoin = 0, -- os.time() of the first join
			lastJoin = 0, -- os.time() of the latest join
			longestSession = 0, -- seconds
			robuxSpent = 0, -- developer products, Roblox's own CurrencySpent per receipt
			purchases = 0, -- developer product receipts granted
			passesBought = 0, -- game passes bought inside the game (their price is Roblox's, not recorded)
		},
		lastSeen = 0,
		-- offline earnings banked but not claimed yet (saved, so leaving
		-- without tapping Claim does not throw them away)
		away = { yen = 0, seconds = 0 },
		starterPack = false,
		groupReward = false,
		doubleYenUntil = 0,
		doubleTrainUntil = 0,
	}
end

-- Keys whose VALUE is a player-built map: never filled from the default,
-- because their keys are data (hero uids, hero ids, codes), not fields.
local OPAQUE = {
	foods = true,
	cookbook = true,
	heroes = true,
	index = true,
	zonesClaimed = true,
	grantedPasses = true,
	receipts = true,
	giftsClaimed = true,
	codes = true,
}

local function fill(target: any, template: any, depth: number)
	for key, value in template do
		local current = target[key]
		if type(value) == "table" and type(current) == "table" then
			local opaque = (depth == 0 and OPAQUE[key]) or key == "claimed"
			if not opaque then
				fill(current, value, depth + 1)
			end
		elseif current == nil or type(current) ~= type(value) then
			-- missing, or a field whose type is wrong in a bad save: take the default
			target[key] = if type(value) == "table" then table.clone(value) else value
		end
	end
end

-- migrations[v] upgrades a save FROM version v to v + 1.
local migrations: { [number]: (any) -> () } = {}

-- v1 -> v2 (economy v2, plan 12): a rebirth no longer wipes anything but Power
-- and Yen, so the new fields only need sane starts. `powerRecord` and
-- `bestZone` are raised to what the save already shows in `upgrade` below
-- (they need the config).
migrations[1] = function(data: any)
	data.dry = 0
	data.aim = 0
end

-- v2 -> v3 (owner, 2026-11-29): the beginner guide went from NINE steps (stage, throw, place, catch3, train,
-- food, squad, daily, index) to SEVEN (stage, throw, place, train, daily, food, index; Core/Guide). `guide`
-- counts steps done, so an old count is read in the new list: only steps surely done count (old 6 and 7 =
-- food done, daily not known); the client moves on at once past any whose fact is already on the save.
local GUIDE_FROM_NINE = { 1, 2, 3, 3, 4, 4, 4, 6, 7 }
migrations[2] = function(data: any)
	local old = tonumber(data.guide)
	if old and old >= 1 then
		data.guide = GUIDE_FROM_NINE[math.min(math.floor(old), #GUIDE_FROM_NINE)]
	end
end

--- Bring any stored table up to the current shape, in place, and return it.
--- Unknown keys are kept (a newer server may have written them).
function Schema.upgrade(data: any, cfg: any): Profile
	if type(data) ~= "table" then
		return Schema.default(cfg)
	end
	local version = if type(data.v) == "number" then data.v else 0
	while version < Schema.VERSION do
		local step = migrations[version]
		if step then
			step(data)
		end
		version += 1
	end
	-- never stamp a NEWER save down (after a code rollback): that would run its
	-- migrations a second time when the newer code comes back
	data.v = math.max(version, Schema.VERSION)
	fill(data, Schema.default(cfg), 0)
	-- values the rest of the game may assume
	if data.slots < cfg.Plot.StartSlots then
		data.slots = cfg.Plot.StartSlots
	end
	if data.gear < 1 then
		data.gear = 1
	end
	if data.gear > #cfg.Training.Equipment then
		data.gear = #cfg.Training.Equipment
	end
	if data.powerRecord < data.power then
		data.powerRecord = data.power
	end
	-- the furthest zone the save can show it reached: by its record Power and
	-- the zones its rebirth tier has opened
	for i, zone in cfg.Zones do
		if
			i > data.bestZone
			and data.powerRecord >= zone.PowerReq
			and (zone.RebirthReq or 0) <= data.rebirth
		then
			data.bestZone = i
		end
	end
	data.bestZone = math.clamp(data.bestZone, 1, #cfg.Zones)
	if data.aim < 0 or data.aim > #cfg.Zones then
		data.aim = 0
	end
	if not data.foods[data.food] then
		data.food = cfg.Foods[1].Id
		data.foods[data.food] = true
	end
	for _, hero in data.heroes do
		if type(hero.stars) ~= "number" then
			hero.stars = 0
		end
		if type(hero.slot) ~= "number" or hero.slot > data.slots then
			hero.slot = 0
		end
	end
	return data
end

--- A new hero record and its uid. Advances `nextUid`. `src` is where it came from ("throw",
--- "summon", "store", "gift", "dev", ...): the hotbar shows the thrown ones only.
function Schema.newHero(
	profile: any,
	id: string,
	mut: string?,
	size: string?,
	src: string?
): (string, any)
	local uid = "h" .. tostring(profile.nextUid)
	profile.nextUid += 1
	local hero = { id = id, mut = mut, size = size, stars = 0, slot = 0, src = src }
	profile.heroes[uid] = hero
	return uid, hero
end

return Schema
