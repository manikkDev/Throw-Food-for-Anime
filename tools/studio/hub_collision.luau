--!strict
-- hub_collision.luau - the hub's BUILDINGS are solid (owner, 2026-11-29: "in the buildings add collision in the map
-- like the stores and stuffs"). Rerunnable; run it in Studio edit mode AFTER any hub district builder
-- (tools/studio/hub/district_*.luau), which lay their pieces non-solid.
--
-- What turns solid: every visible part of at least MIN_SIZE studs on its longest side inside the listed buildings.
-- What stays as it is: trees and statues (a canopy's hull would block the walk under it; heroes are never solid),
-- the lobby walls and keeps (their invisible colliders already do the job), small props (a lantern or a coin on the
-- floor would trip a player), anything invisible (prompt anchors).
--
-- Dry run first: `_G.HubCollision = { apply = false }` lists what would change.

local MIN_SIZE = 2

local BUILDINGS = {
	"Hub.Districts.RamenAlley.NoodleShop",
	"Hub.Districts.RamenAlley.SweetShop",
	"Hub.Districts.RamenAlley.MarketStall",
	"Hub.Districts.RamenAlley.VendingRow",
	"Hub.Districts.RamenAlley.FoodYatai",
	"Hub.Districts.RamenAlley.Gateway",
	"Hub.Districts.HallOfLegends.HallFront",
	"Hub.Districts.HallOfLegends.HeroRegistry",
	"Hub.Districts.HallOfLegends.Gateway",
	"Hub.Districts.Rewards.Kura",
	"Hub.Districts.Rewards.LotteryStall",
	"Hub.Districts.Rewards.EmaWall",
	"Hub.Districts.Rewards.DailyDais",
	"Hub.Districts.Rankings.Kosatsu_Caught",
	"Hub.Districts.Rankings.Kosatsu_Yen",
	"Hub.Districts.Rankings.Kosatsu_Rarest",
	"Hub.Sanctuary.Hall",
	"Hub.Sanctuary.HallFittings",
	"Hub.Sanctuary.Altar",
	"Hub.Sanctuary.Temizuya",
	"Hub.Sanctuary.EmaRack",
	"HubV2.CursedShrine",
}

local options = (_G :: any).HubCollision or {}
local apply = options.apply ~= false

local map = workspace:FindFirstChild("Map")
assert(map, "no Workspace.Map")

local function resolve(path: string): { Instance }
	local found: { Instance } = { map }
	for name in string.gmatch(path, "[^%.]+") do
		local nextFound = {}
		for _, at in found do
			for _, child in at:GetChildren() do
				if child.Name == name then
					table.insert(nextFound, child)
				end
			end
		end
		found = nextFound
	end
	return found
end

local changed, models, missing = 0, 0, {}
for _, path in BUILDINGS do
	local list = resolve(path)
	if #list == 0 then
		table.insert(missing, path)
	end
	for _, model in list do
		models += 1
		local pieces = model:GetDescendants()
		table.insert(pieces, model)
		for _, part in pieces do
			if
				part:IsA("BasePart")
				and not part.CanCollide
				and part.Transparency < 1
				and math.max(part.Size.X, part.Size.Y, part.Size.Z) >= MIN_SIZE
			then
				changed += 1
				if apply then
					part.CanCollide = true
				end
			end
		end
	end
end

local verb = if apply then "made solid" else "would make solid"
local report = `hub_collision: {models} buildings, {changed} parts {verb}`
if #missing > 0 then
	report ..= `; not found: {table.concat(missing, ", ")}`
end
print(report)
return report
