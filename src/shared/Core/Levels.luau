--!strict
-- Levels - the training LEVEL shown on the training bar (owner, 2026-11-27: "they increase levels
-- in short duration but the title they get after a certain limit"). A level is only a way to SHOW
-- Power: nothing is saved and no rule reads it. Every rank (a title: Rookie, Trainee, ...) is cut
-- into PER_RANK levels whose steps start small and grow (a square curve), so a level-up comes every
-- few reps right after a new title and the title itself is the big one, every PER_RANK levels.

local Levels = {}

Levels.PER_RANK = 10

export type Level = {
	level: number, -- 1, 2, 3 ... (rank 1 holds levels 1 to PER_RANK)
	rank: number, -- index in Training.Ranks
	title: string,
	from: number, -- Power this level began at
	to: number, -- Power the next level begins at
	progress: number, -- 0..1 through this level
	nextTitle: string?, -- the next rank's name
	nextTitleLevel: number?, -- the level it is given at
}

--- The level for `power`.
function Levels.of(cfg: any, power: number): Level
	local ranks = cfg.Training.Ranks
	local n = Levels.PER_RANK
	local index = 1
	for i, rank in ranks do
		if power >= rank.Power then
			index = i
		end
	end
	local lo = ranks[index].Power
	local nextRank = ranks[index + 1]
	-- past the last title the levels go on at the ladder's own pace
	local hi = if nextRank then nextRank.Power else math.max(lo, 1) * 12
	local span = hi - lo
	local function at(k: number): number
		return lo + span * (k / n) ^ 2
	end
	local k = math.clamp(math.floor(math.sqrt(math.max(power - lo, 0) / span) * n), 0, n - 1)
	while k < n - 1 and power >= at(k + 1) do
		k += 1
	end
	while k > 0 and power < at(k) do
		k -= 1
	end
	local from, to = at(k), at(k + 1)
	return {
		level = (index - 1) * n + k + 1,
		rank = index,
		title = ranks[index].Name,
		from = from,
		to = to,
		progress = math.clamp((power - from) / (to - from), 0, 1),
		nextTitle = if nextRank then nextRank.Name else nil,
		nextTitleLevel = if nextRank then index * n + 1 else nil,
	}
end

--- The Power at which `level` begins (the inverse of Levels.of for a level's first point).
function Levels.start(cfg: any, level: number): number
	local ranks = cfg.Training.Ranks
	local n = Levels.PER_RANK
	local index = math.clamp(math.ceil(level / n), 1, #ranks)
	local k = math.clamp(level - (index - 1) * n - 1, 0, n - 1)
	local lo = ranks[index].Power
	local nextRank = ranks[index + 1]
	local hi = if nextRank then nextRank.Power else math.max(lo, 1) * 12
	return lo + (hi - lo) * (k / n) ^ 2
end

return Levels
