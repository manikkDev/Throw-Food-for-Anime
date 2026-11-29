--!strict
-- The saved profile as the DataStore sees it (pre-release audit, phase 2). Fills the gaps the other
-- specs leave: saves from a NEWER server, wrong types, unknown keys, repeat upgrades, what a
-- DataStore can hold, and how big the largest possible profile is.
local serde = require("@lune/serde")
local Support = require("./Support")
local Collection = require("../src/shared/Core/Collection")
local Schema = require("../src/shared/Core/Schema")
local Session = require("../src/shared/Core/Session")

local C = Support.Config
local M = Support.Maps

-- Roblox's per-key limit is 4,194,304 bytes; a profile must stay far below it
local KEY_LIMIT = 4194304
local BUDGET = 256 * 1024

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not deepEqual(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- every key a string (or a plain array), every number finite: what a DataStore stores intact
local function storable(value: any, path: string)
	if type(value) == "number" then
		assert(value == value and math.abs(value) ~= math.huge, `{path} is NaN or infinite`)
	elseif type(value) == "table" then
		local count, stringKeys = 0, 0
		for key, child in value do
			count += 1
			if type(key) == "string" then
				stringKeys += 1
			else
				assert(type(key) == "number" and key % 1 == 0, `{path} has a {type(key)} key`)
			end
			storable(child, `{path}.{tostring(key)}`)
		end
		assert(stringKeys == 0 or stringKeys == count, `{path} mixes string and number keys`)
		if stringKeys == 0 and count > 0 then
			assert(#value == count, `{path} is a sparse array (a DataStore drops its holes)`)
		end
	else
		assert(type(value) == "string" or type(value) == "boolean", `{path} holds a {type(value)}`)
	end
end

-- the largest profile the game can build: every hero found in every look, a full plot, backpack and
-- hotbar of the heaviest records, the full receipt ring, every food, zone, pass and many codes
local function maxed(): any
	local p: any = Schema.default(C)
	p.yen, p.yenLifetime, p.power, p.powerRecord = 1e30, 1e31, 1e25, 1e25
	p.rebirth = #C.Rebirth.Tiers
	p.slots = C.Plot.MaxSlots
	for _, row in C.Characters do
		for _, mutation in C.Mutations do
			for _, size in C.Sizes do
				Collection.discover(p.index, row.Id, mutation.Name, size.Name)
			end
		end
	end
	local bench = C.Plot.BenchSlots
	local big = M.pass.BigBench
	if big and big.BenchSlots and big.BenchSlots > bench then
		bench = big.BenchSlots
	end
	local id = C.Characters[#C.Characters].Id
	for i = 1, C.Plot.MaxSlots + bench do
		local _, hero = Schema.newHero(p, id, C.Mutations[1].Name, C.Sizes[1].Name, "summon")
		hero.slot = if i <= C.Plot.MaxSlots then i else 0
		hero.stars = C.Plot.MaxStars
		hero.bar = if i > C.Plot.MaxSlots and i <= C.Plot.MaxSlots + C.Plot.HotbarSlots
			then true
			else nil
	end
	for i = 1, C.Server.ReceiptHistory + 20 do
		Collection.recordReceipt(
			p.receipts,
			`{i}_purchase_0123456789abcdef`,
			C.Server.ReceiptHistory
		)
	end
	for _, food in C.Foods do
		p.foods[food.Id] = true
	end
	for _, zone in C.Zones do
		p.zonesClaimed[zone.Id] = true
		p.cookbook[zone.Id] = true
	end
	for _, pass in C.Monetization.Passes do
		p.grantedPasses[pass.Key] = true
	end
	for i = 1, 200 do
		p.codes[`CODE{i}`] = true
	end
	-- years of play: the lifetime stats at large values (they are counters, so their size never grows)
	local stats = p.stats
	stats.playSeconds, stats.sessions, stats.longestSession = 9.9e8 + 0.123456789, 1e6, 86400 * 3
	stats.firstJoin, stats.lastJoin = 1795000000, 1895000000
	stats.robuxSpent, stats.purchases, stats.passesBought = 1e7, 1e5, 6
	return p
end

return {
	["a save written by a NEWER server keeps its version"] = function()
		local newer: any = Schema.default(C)
		newer.v = Schema.VERSION + 5
		local p = Schema.upgrade(newer, C)
		assert(p.v == Schema.VERSION + 5, "stamped down: its migrations would run again later")
	end,

	["fields of the wrong type take the default, good ones stay"] = function()
		local bad: any = Schema.default(C)
		bad.yen = "lots"
		bad.settings = "loud"
		bad.daily = 7
		bad.luckyThrows = 4
		local p = Schema.upgrade(bad, C)
		assert(p.yen == 0, "a string yen survived")
		assert(type(p.settings) == "table" and p.settings.music ~= nil)
		assert(type(p.daily) == "table" and p.daily.streak == 0)
		assert(p.luckyThrows == 4, "a good field was reset")
	end,

	["keys this server does not know are kept"] = function()
		local data: any = Schema.default(C)
		data.futureThing = { a = 1 }
		local p: any = Schema.upgrade(data, C)
		assert(p.futureThing and p.futureThing.a == 1)
	end,

	["player-built maps are never filled from the default"] = function()
		local data: any = Schema.default(C)
		data.heroes = { h9 = { id = "x", slot = 0, stars = 0 } }
		data.codes = { RELEASE = true }
		local p = Schema.upgrade(data, C)
		assert(p.heroes.h9 and p.heroes.h9.id == "x")
		local count = 0
		for _ in p.heroes do
			count += 1
		end
		assert(count == 1, "the heroes map gained keys")
		assert(p.codes.RELEASE == true)
	end,

	["an equipped food that is not owned is put back to the starter"] = function()
		local data: any = Schema.default(C)
		data.food = C.Foods[#C.Foods].Id
		local p = Schema.upgrade(data, C)
		assert(p.food == C.Foods[1].Id and p.foods[p.food])
	end,

	["an aim outside the zones goes back to as far as the Power reaches"] = function()
		for _, aim in { -1, #C.Zones + 1 } do
			local data: any = Schema.default(C)
			data.aim = aim
			assert(Schema.upgrade(data, C).aim == 0, `aim {aim} survived`)
		end
	end,

	["upgrading twice changes nothing more than upgrading once"] = function()
		local old: any = Schema.default(C)
		old.v = 1
		old.dry, old.aim, old.powerRecord = nil, nil, nil
		old.power = C.Zones[4].PowerReq
		old.heroes = { h1 = { id = C.Characters[1].Id, slot = 3 } }
		local once = Schema.upgrade(old, C)
		local copy = serde.decode("json", serde.encode("json", once))
		local twice = Schema.upgrade(copy, C)
		assert(deepEqual(once, twice), "a second load changed the save")
	end,

	["a new and a maxed profile hold only what a DataStore can store"] = function()
		storable(Schema.default(C), "default")
		storable(maxed(), "maxed")
	end,

	["the largest possible profile is far below the DataStore key limit"] = function()
		local bytes = #serde.encode("json", { data = maxed(), lock = { job = "x", t = 1 } })
		assert(BUDGET < KEY_LIMIT)
		assert(bytes < BUDGET, `a maxed profile is {bytes} bytes (budget {BUDGET})`)
		print(`        maxed profile: {bytes} bytes of {KEY_LIMIT}`)
	end,

	["a maxed profile survives a JSON round trip"] = function()
		local p = maxed()
		local back = serde.decode("json", serde.encode("json", p))
		assert(deepEqual(p, back), "something changed on the way through JSON")
	end,

	["a new profile starts every lifetime stat at zero"] = function()
		local stats = Schema.default(C).stats
		for _, key in
			{
				"playSeconds",
				"sessions",
				"firstJoin",
				"lastJoin",
				"longestSession",
				"robuxSpent",
				"purchases",
				"passesBought",
			}
		do
			assert(stats[key] == 0, `stats.{key} does not start at 0`)
		end
	end,

	["a save from before the lifetime stats gains them and keeps its own"] = function()
		local old: any = Schema.default(C)
		old.stats = { caught = 42, rarestOneIn = 900, rarestId = "x" }
		local p = Schema.upgrade(old, C)
		assert(
			p.stats.caught == 42 and p.stats.rarestOneIn == 900 and p.stats.rarestId == "x",
			"old stats lost"
		)
		assert(
			p.stats.playSeconds == 0 and p.stats.sessions == 0 and p.stats.robuxSpent == 0,
			"new stats missing"
		)
		local again = Schema.upgrade(p, C)
		assert(
			again.stats.caught == 42 and again.stats.sessions == 0,
			"a second load changed the stats"
		)
	end,

	["retries back off 1, 2, 4, 8 and stop growing"] = function()
		local seen = {}
		for attempt = 1, 6 do
			table.insert(seen, Session.backoff(attempt))
		end
		assert(deepEqual(seen, { 1, 2, 4, 8, 8, 8 }))
	end,
}
