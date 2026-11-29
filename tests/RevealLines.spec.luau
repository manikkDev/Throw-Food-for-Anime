--!strict
local Support = require("./Support")
local RevealLines = require("../src/shared/Core/RevealLines")

local C = Support.Config
local MIN = RevealLines.MIN_SLOT

return {
	["every line is said in order, evenly spaced, when there is time"] = function()
		local cues = RevealLines.schedule({ "a", "b", "c" }, 9)
		assert(#cues == 3, "three cues")
		for index, cue in cues do
			assert(cue.text == ({ "a", "b", "c" })[index], `order {index}`)
			assert(math.abs(cue.at - (index - 1) * 3) < 1e-9, `spacing {index}`)
		end
	end,
	["short on time: the middle lines go, the first and the last stay"] = function()
		local cues = RevealLines.schedule({ "a", "b", "c", "d" }, MIN * 2.5)
		assert(#cues == 2 and cues[1].text == "a" and cues[2].text == "d", "first and last")
		local one = RevealLines.schedule({ "a", "b" }, MIN * 1.2)
		assert(#one == 1 and one[1].text == "b", "the payoff alone")
		assert(#RevealLines.schedule({ "a", "b" }, MIN * 0.5) == 0, "no time, no lines")
	end,
	["every line is on screen for at least MIN_SLOT"] = function()
		for seconds = 0, 20, 0.25 do
			local cues = RevealLines.schedule({ "a", "b", "c", "d" }, seconds)
			for index = 2, #cues do
				assert(cues[index].at - cues[index - 1].at >= MIN - 1e-9, `gap at {seconds}`)
			end
			if #cues > 0 then
				assert(seconds - cues[#cues].at >= MIN - 1e-9, `last line cut at {seconds}`)
			end
		end
	end,
	["the heroes' own lines are 2 to 4 short lines, from the speaking rarities only"] = function()
		local from = C.Rarities[C.RevealLines.FromRarity].Order
		local speakers = 0
		for _, hero in C.Characters do
			local lines = (hero :: any).Lines
			if lines then
				speakers += 1
				assert(#lines >= 2 and #lines <= 4, `{hero.Id} has {#lines} lines`)
				assert(
					C.Rarities[hero.Rarity].Order >= from,
					`{hero.Id} is below FromRarity: never shown`
				)
				for _, line in lines do
					assert(#line > 0 and #line <= 34, `{hero.Id}: "{line}"`)
				end
			end
		end
		assert(speakers > 0, "no hero has its own lines")
	end,
}
