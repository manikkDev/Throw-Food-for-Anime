--!strict
-- The beginner guide (plan 18): the step list, the facts the server checks,
-- and who never sees it.
local Support = require("./Support")
local Guide = require("../src/shared/Core/Guide")
local Levels = require("../src/shared/Core/Levels")
local Schema = require("../src/shared/Core/Schema")

local C = Support.Config

local function fresh(): any
	return Schema.default(C)
end

return {
	["seven steps, each with a funnel name; the client-only ones are where they belong"] = function()
		assert(Guide.COUNT == 7)
		local names: { [string]: boolean } = {}
		for index, step in Guide.STEPS do
			assert(
				step.funnel ~= "" and not names[step.funnel],
				`step {index} has its own funnel name`
			)
			names[step.funnel] = true
			assert(Guide.indexOf(step.id) == index)
		end
		assert(not Guide.STEPS[1].server and not Guide.STEPS[Guide.COUNT].server)
		-- owner, 2026-11-29: ONE throw, no backpack lesson; the daily reward pays for the food
		assert(Guide.indexOf("catch3") == nil and Guide.indexOf("squad") == nil)
		assert((Guide.indexOf("daily") :: number) < (Guide.indexOf("food") :: number))
		assert(Guide.indexOf("nope") == nil)
	end,

	["a new profile starts the guide with nothing done"] = function()
		local p = fresh()
		assert(p.guide == 0 and p.guideOff == false)
		assert(p.autoFood == false, "AUTO PICK starts off: the guide has the player switch it on")
		assert(Guide.active(p))
		assert(not Guide.veteran(C, p))
		assert(Guide.allowed(C, p, 1), "the stage step is the client's word")
		assert(not Guide.allowed(C, p, 2), "no catch yet")
	end,

	["every server step needs its fact on the save"] = function()
		local p = fresh()
		p.stats.caught = 1
		assert(Guide.allowed(C, p, 2))
		assert(not Guide.allowed(C, p, 3), "the hero is still in the hands")
		local _, hero = Schema.newHero(p, C.Characters[1].Id, nil, nil, "throw")
		hero.slot = 1
		assert(Guide.allowed(C, p, 3))
		assert(not Guide.allowed(C, p, 4), "no training yet")
		p.power = Guide.trainTarget(C)
		assert(Guide.allowed(C, p, 4))
		p.power = C.Training.StartPower -- a rebirth: the record keeps it
		p.powerRecord = Guide.trainTarget(C)
		assert(Guide.allowed(C, p, 4))
		assert(not Guide.allowed(C, p, 5), "no daily reward claimed yet")
		p.daily.day = 20000
		assert(Guide.allowed(C, p, 5))
		assert(not Guide.allowed(C, p, 6), "one food")
		p.foods[C.Foods[2].Id] = true
		assert(Guide.allowed(C, p, 6))
		assert(Guide.allowed(C, p, Guide.COUNT), "the index step is the client's word")
		assert(not Guide.allowed(C, p, Guide.COUNT + 1) and not Guide.allowed(C, p, 0))
		assert(not Guide.allowed(C, p, 2.5))
	end,

	["a step skipped in order is still refused (no jumping past an unmet one)"] = function()
		local p = fresh()
		p.stats.caught = 5
		p.daily.day = 20000
		p.foods[C.Foods[2].Id] = true
		p.powerRecord = 1000
		-- nobody placed a hero
		assert(not Guide.allowed(C, p, Guide.COUNT))
		assert(Guide.allowed(C, p, 2))
	end,

	["saves clearly past the guide are veterans; skipping or finishing ends it"] = function()
		local p = fresh()
		p.tutorial = 6
		assert(Guide.veteran(C, p))
		p = fresh()
		p.rebirth = 1
		assert(Guide.veteran(C, p))
		p = fresh()
		p.bestZone = 3
		assert(Guide.veteran(C, p))
		p = fresh()
		p.stats.caught = C.Guide.VeteranCatches
		assert(Guide.veteran(C, p))
		p = fresh()
		p.guideOff = true
		assert(not Guide.active(p))
		p = fresh()
		p.guide = Guide.COUNT
		assert(not Guide.active(p))
	end,

	["the training step ends on a training level a little above the start, well under the zone 2 gate"] = function()
		assert(Guide.trainTarget(C) > C.Training.StartPower)
		assert(Guide.trainTarget(C) == Levels.start(C, C.Guide.TrainLevel))
		assert(Levels.of(C, Guide.trainTarget(C)).level == C.Guide.TrainLevel)
		assert(Levels.of(C, C.Training.StartPower).level < C.Guide.TrainLevel)
		assert(C.Zones[2].PowerReq > Guide.trainTarget(C), "zone 2 is the later goal")
		assert(
			C.Foods[2].Cost > 0 and C.Foods[1].Cost == 0,
			"the second food is the first one bought"
		)
		assert(C.Guide.RewardLuckyThrows >= 0 and C.Guide.FirstSweepScale >= 1)
	end,

	["the first daily reward buys the guide's dish (one catch earns too little): nothing else pays for it"] = function()
		-- RewardsService: yen = MinutesOfIncome(DailyYenMinutes[1]), whose income has a floor of 5x zone 1's base
		local floor = C.Zones[1].BaseIncome * 5
		assert(math.floor(floor * C.Rewards.DailyYenMinutes[1] * 60) >= C.Foods[2].Cost)
	end,

	["an old nine-step save keeps only the steps it surely did"] = function()
		local function from(old: number): number
			local data = Schema.default(C)
			data.v = 2
			data.guide = old
			return Schema.upgrade(data, C).guide
		end
		assert(from(0) == 0 and from(1) == 1 and from(3) == 3)
		assert(from(4) == 3, "three catches done is still only placed")
		assert(from(5) == 4, "trained")
		assert(from(6) == 4 and from(7) == 4, "food done, the daily not known")
		assert(from(8) == 6 and from(9) == Guide.COUNT and from(40) == Guide.COUNT)
		local fresh3 = Schema.default(C)
		fresh3.guide = 5
		assert(Schema.upgrade(fresh3, C).guide == 5, "a v3 save is not remapped")
	end,
}
