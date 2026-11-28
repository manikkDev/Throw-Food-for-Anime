--!strict
-- Guide - the beginner guide's steps and the facts that finish them. Pure.
-- (design/plan/18-beginner-tutorial.md, section 3.)
--
-- The guide is the game's own first verbs, in order (stage, throw, place, three catches, train, better food,
-- the squad, the daily reward, the index). A step is either:
--   * SERVER-checked: its fact is on the saved profile (a catch, a hero on a
--     pedestal, a second food, a Power record, the best zone). The server only
--     lets the saved progress move past it when the fact is true, so the end
--     reward cannot be had by sending numbers.
--   * client-only: something only the screen knows (standing on the throw spot,
--     the Squad page and the Index seen). Nothing of value hangs on
--     those alone.
--
-- `profile.guide` is the number of steps done (0 .. Guide.COUNT); `guideOff`
-- is set by SKIP. Both only ever move forward.

local Guide = {}

export type Step = {
	--- what the client calls the step
	id: string,
	--- its name in the onboarding funnel (AnalyticsService)
	funnel: string,
	--- true when the server checks its fact on the profile
	server: boolean,
}

Guide.STEPS = {
	{ id = "stage", funnel = "ThrowStage", server = false },
	{ id = "throw", funnel = "FirstCatch", server = true },
	{ id = "place", funnel = "PlacedHero", server = true },
	{ id = "catch3", funnel = "ThreeHeroes", server = true },
	{ id = "train", funnel = "Trained", server = true },
	{ id = "food", funnel = "BoughtFood", server = true },
	{ id = "squad", funnel = "OpenedSquad", server = false },
	{ id = "daily", funnel = "ClaimedDaily", server = true },
	{ id = "index", funnel = "Completed", server = false },
} :: { Step }

Guide.COUNT = #Guide.STEPS

-- the catches step 4 asks for
Guide.CATCHES = 3

--- The index of the step with this id (nil when there is none).
function Guide.indexOf(id: string): number?
	for index, step in Guide.STEPS do
		if step.id == id then
			return index
		end
	end
	return nil
end

--- Heroes standing on a pedestal (slot > 0).
function Guide.placed(profile: any): number
	local count = 0
	for _, hero in profile.heroes or {} do
		if type(hero.slot) == "number" and hero.slot > 0 then
			count += 1
		end
	end
	return count
end

--- Foods owned.
function Guide.foodsOwned(profile: any): number
	local count = 0
	for _, owned in profile.foods or {} do
		if owned == true then
			count += 1
		end
	end
	return count
end

--- Heroes caught, ever.
function Guide.caught(profile: any): number
	local stats = profile.stats
	return if type(stats) == "table" and type(stats.caught) == "number" then stats.caught else 0
end

--- The Power the training step asks for: where training LEVEL Guide.TrainLevel begins (the level the
--- training bar shows, Core/Levels).
--- (Core modules do not require each other: this is Levels.start for a first-rank level; the spec holds
--- the two together.)
function Guide.trainTarget(cfg: any): number
	local ranks = cfg.Training.Ranks
	local level = math.clamp(cfg.Guide.TrainLevel, 1, 10)
	local lo, hi = ranks[1].Power, ranks[2].Power
	return lo + (hi - lo) * ((level - 1) / 10) ^ 2
end

--- The highest Power the profile has held (the record survives a rebirth).
function Guide.powerRecord(profile: any): number
	local record = if type(profile.powerRecord) == "number" then profile.powerRecord else 0
	local now = if type(profile.power) == "number" then profile.power else 0
	return math.max(record, now)
end

--- Whether the saved FACT of a server-checked step is true on this profile. Nil for a
--- client-only step (the server cannot know it).
function Guide.met(cfg: any, profile: any, index: number): boolean?
	local step = Guide.STEPS[index]
	if not step or not step.server then
		return nil
	end
	local id = step.id
	if id == "throw" then
		return Guide.caught(profile) >= 1
	elseif id == "place" then
		return Guide.placed(profile) >= 1
	elseif id == "catch3" then
		return Guide.caught(profile) >= Guide.CATCHES
	elseif id == "train" then
		return Guide.powerRecord(profile) >= Guide.trainTarget(cfg)
	elseif id == "food" then
		return Guide.foodsOwned(profile) >= 2
	elseif id == "daily" then
		-- a daily reward claimed, ever (the day it was last claimed is saved)
		local daily = profile.daily
		return type(daily) == "table" and (tonumber(daily.day) or 0) > 0
	end
	return false
end

--- May the saved progress move to `upTo` steps done? Every server-checked step up to it must be
--- true on the profile (client-only steps are taken on trust).
function Guide.allowed(cfg: any, profile: any, upTo: number): boolean
	if upTo < 1 or upTo > Guide.COUNT or upTo ~= math.floor(upTo) then
		return false
	end
	for index = 1, upTo do
		if Guide.met(cfg, profile, index) == false then
			return false
		end
	end
	return true
end

--- A save from before the guide that is clearly past it: the old tutorial finished, a rebirth,
--- zone 3 reached, or many catches. Such a player is never shown the guide.
function Guide.veteran(cfg: any, profile: any): boolean
	return (tonumber(profile.tutorial) or 0) >= 6
		or (tonumber(profile.rebirth) or 0) > 0
		or (tonumber(profile.bestZone) or 1) >= 3
		or Guide.caught(profile) >= cfg.Guide.VeteranCatches
end

--- True while the guide still has something to show this profile.
function Guide.active(profile: any): boolean
	return profile.guideOff ~= true and (tonumber(profile.guide) or 0) < Guide.COUNT
end

return Guide
