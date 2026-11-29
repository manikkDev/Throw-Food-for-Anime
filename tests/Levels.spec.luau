--!strict
local Support = require("./Support")
local Levels = require("../src/shared/Core/Levels")

local C = Support.Config
local RANKS = C.Training.Ranks
local N = Levels.PER_RANK

return {
	["a new title starts a new block of levels"] = function()
		for i, rank in RANKS do
			local l = Levels.of(C, rank.Power)
			assert(l.rank == i and l.title == rank.Name, `rank {i}`)
			assert(l.level == (i - 1) * N + 1, `rank {i} starts at level {l.level}`)
			assert(l.progress == 0, `rank {i} starts mid level`)
		end
	end,
	["levels never go down as power goes up, and never skip"] = function()
		local last = Levels.of(C, 0).level
		local power = 0
		for _ = 1, 4000 do
			power = power * 1.012 + 1
			local l = Levels.of(C, power)
			assert(l.level >= last, `level fell at {power}`)
			assert(
				power >= l.from and (power < l.to or l.progress == 1),
				`outside its level at {power}`
			)
			last = l.level
		end
	end,
	["the first levels of a title come quickly"] = function()
		-- the first step of a rank is a hundredth of the rank, the last about a fifth
		local l = Levels.of(C, RANKS[2].Power)
		local span = RANKS[3].Power - RANKS[2].Power
		assert(math.abs((l.to - l.from) - span / (N * N)) < 1e-6, "first step")
		assert(l.nextTitle == RANKS[3].Name and l.nextTitleLevel == 2 * N + 1, "next title")
	end,
	["the last title still levels"] = function()
		local top = RANKS[#RANKS].Power
		local a, b = Levels.of(C, top), Levels.of(C, top * 5)
		assert(a.nextTitle == nil and b.level > a.level, "top rank")
	end,
}
