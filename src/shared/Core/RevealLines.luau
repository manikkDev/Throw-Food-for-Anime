--!strict
-- RevealLines - WHEN a caught hero's own lines are said in the throw reveal (pure, no Roblox).
-- A hero with its own `Lines` (design/characters/reveal_lines.json) speaks them one after another
-- while its black silhouette walks up to the food: from just after its own eyes open to the
-- pick-up, each line given an even share of that time. When the time is too short for every line
-- to be read (a line needs MIN_SLOT seconds: typed out in about one, read in the rest), the middle
-- ones are dropped: the first sets the scene and the last is the payoff.

local RevealLines = {}

RevealLines.MIN_SLOT = 1.6 -- seconds a line is on screen at the least

export type Cue = {
	at: number, -- seconds after the window opens
	text: string,
}

--- The lines that fit `seconds`, each with the time it is said, in order.
function RevealLines.schedule(lines: { string }, seconds: number): { Cue }
	local fit = math.clamp(math.floor(seconds / RevealLines.MIN_SLOT), 0, #lines)
	if fit == 0 then
		return {}
	end
	local kept: { string } = {}
	if fit >= #lines then
		kept = table.clone(lines)
	elseif fit == 1 then
		kept = { lines[#lines] }
	else
		for index = 1, fit - 1 do
			table.insert(kept, lines[index])
		end
		table.insert(kept, lines[#lines])
	end
	local slot = seconds / #kept
	local cues: { Cue } = {}
	for index, text in kept do
		table.insert(cues, { at = (index - 1) * slot, text = text })
	end
	return cues
end

return RevealLines
