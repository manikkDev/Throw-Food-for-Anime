--!strict
local Pricing = require("../src/shared/Core/Pricing")

return {
	["levels read Roblox's list form"] = function()
		local levels = Pricing.levels({
			{ UserId = 10, PriceLevel = 1000 },
			{ UserId = 20, PriceLevel = 420 },
		})
		assert(levels[10] == 1000 and levels[20] == 420)
	end,

	["levels read the map form keyed by user id strings"] = function()
		local levels = Pricing.levels({ ["10"] = 1000, ["20"] = 300 })
		assert(levels[10] == 1000 and levels[20] == 300)
	end,

	["malformed or missing levels are left out"] = function()
		local levels = Pricing.levels({
			{ UserId = 10 },
			{ UserId = "x", PriceLevel = 500 },
			{ UserId = 30, PriceLevel = 0 },
			{ UserId = 40, PriceLevel = 0 / 0 },
		})
		assert(next(levels) == nil)
		assert(next(Pricing.levels(nil)) == nil)
		assert(next(Pricing.levels("oops")) == nil)
	end,

	["a gift goes across or down a price level"] = function()
		local levels = { [1] = 1000, [2] = 1000, [3] = 400 }
		assert(Pricing.canGift(levels, 1, 2) == true)
		assert(Pricing.canGift(levels, 1, 3) == true)
	end,

	["a gift never goes up a price level"] = function()
		local ok, why = Pricing.canGift({ [1] = 400, [2] = 1000 }, 1, 2)
		assert(ok == false and why == "region")
	end,

	["an unknown level refuses the gift"] = function()
		local ok, why = Pricing.canGift({ [1] = 1000 }, 1, 2)
		assert(ok == false and why == "unknown")
		local ok2, why2 = Pricing.canGift({ [2] = 1000 }, 1, 2)
		assert(ok2 == false and why2 == "unknown")
	end,

	["bulk shows the single price times the amount and the saving"] = function()
		local was, save = Pricing.bulk(5, 39, 1, 9)
		assert(was == 45 and save == 13)
	end,

	["bulk follows the prices the player pays"] = function()
		-- a regional player paying 4 a single and 18 for five: was 20, saves 10%
		local was, save = Pricing.bulk(5, 18, 1, 4)
		assert(was == 20 and save == 10)
	end,

	["no strike-through without a real saving"] = function()
		assert(Pricing.bulk(5, 45, 1, 9) == nil)
		assert(Pricing.bulk(5, 50, 1, 9) == nil)
		-- a 0.4% saving rounds to 0: no claim
		assert(Pricing.bulk(250, 2249, 1, 9) == nil)
	end,

	["no strike-through on the base size or an unknown price"] = function()
		assert(Pricing.bulk(1, 9, 1, 9) == nil)
		assert(Pricing.bulk(5, nil, 1, 9) == nil)
		assert(Pricing.bulk(5, 39, 1, nil) == nil)
		assert(Pricing.bulk(5, 39, 0, 9) == nil)
	end,
}
