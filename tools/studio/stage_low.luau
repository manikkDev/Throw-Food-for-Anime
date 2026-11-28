-- stage_low.luau - Studio EDIT mode, safe to run again. The throw stage LOWER, not smaller (owner, 2026-11-28:
-- "I just wanted to reduce the size of the wooden base log, it has too much height; the width was already
-- good"). The full footprint (148 x 28: x +-74, z 135..163, centred on the throw spot) with the deck's top at
-- 0.35 over the lobby's ground (y 0) instead of 1.4. Its parts keep their names (Rim, Deck, Trim x2).
-- (stage_slim.luau, its first version, had cut it to 76 x 22; config World.StageHalfWidth 70 and StageBack 11
-- and lobby_wall.luau's STAGE_HALF 72 are back with the full stage.)
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --file tools/studio/stage_low.luau
local stage = workspace.Map.HubV2.ThrowStage
local HALF = 72 -- the deck's half width
local BACK, FRONT = 135, 163 -- the stage's back and front edges (z)
local DECK_TOP, RIM_TOP, TRIM_TOP = 0.35, 0.25, 0.45
local mid = (BACK + FRONT) / 2
local depth = FRONT - BACK

local function sit(part: BasePart, top: number, size: Vector3, z: number)
	part.Size = size
	part.CFrame = CFrame.new(0, top - size.Y / 2, z)
end

local trims = {}
for _, part in stage:GetChildren() do
	if part:IsA("BasePart") then
		if part.Name == "Rim" then
			sit(part, RIM_TOP, Vector3.new(2 * HALF + 4, 3.6, depth), mid)
		elseif part.Name == "Deck" then
			sit(part, DECK_TOP, Vector3.new(2 * HALF, 4, depth - 4), mid)
		elseif part.Name == "Trim" then
			table.insert(trims, part)
		end
	end
end
table.sort(trims, function(a, b)
	return a.Position.Z < b.Position.Z
end)
local edges = { BACK + 2.4, FRONT - 2.4 }
for i, part in trims do
	sit(part, TRIM_TOP, Vector3.new(2 * HALF, part.Size.Y, part.Size.Z), edges[i] or edges[2])
end
stage:SetAttribute("StageSlim", nil)
stage:SetAttribute("StageLow", DECK_TOP)
local cf, size = stage:GetBoundingBox()
return string.format("stage low: %s at %s, %d trims", tostring(size), tostring(cf.Position), #trims)
