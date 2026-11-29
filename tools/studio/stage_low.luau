-- stage_low.luau - Studio EDIT mode, safe to run again. The throw stage LOW and SHALLOW (owner, 2026-11-28: the
-- deck had "too much height", and then: "the distance from the base to the entrance, that distance of the wooden
-- base is big, so reduce it"). Its full width (148: x +-74) is kept; it is 14 deep (z 149..163, the lane's lip at
-- its front; the throw spot in its middle, config World.StageZ 156) and its deck's top is 0.35 over the lobby's
-- ground (y 0). Its parts keep their names (Rim, Deck, Trim x2).
-- (stage_slim.luau, its first version, had cut it to 76 x 22; config World.StageHalfWidth 70 and StageBack 11
-- and lobby_wall.luau's STAGE_HALF 72 are back with the full stage.)
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --file tools/studio/stage_low.luau
local stage = workspace.Map.HubV2.ThrowStage
local HALF = 72 -- the deck's half width
local BACK, FRONT = 149, 163 -- the stage's back and front edges (z)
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
			-- 0.2 short of the lane's lip: its lane face sat exactly on HubV2.LedgeWall's (z 163) and the two
			-- fought, a dark flickering line along the top of the ledge seen from the lane (owner, 2026-11-29)
			sit(part, RIM_TOP, Vector3.new(2 * HALF + 4, 3.6, depth - 0.2), mid - 0.1)
		elseif part.Name == "Deck" then
			sit(part, DECK_TOP, Vector3.new(2 * HALF, 4, depth - 3), mid)
		elseif part.Name == "Trim" then
			table.insert(trims, part)
		end
	end
end
table.sort(trims, function(a, b)
	return a.Position.Z < b.Position.Z
end)
local edges = { BACK + 1.9, FRONT - 1.9 }
for i, part in trims do
	sit(part, TRIM_TOP, Vector3.new(2 * HALF, part.Size.Y, part.Size.Z), edges[i] or edges[2])
end
stage:SetAttribute("StageSlim", nil)
stage:SetAttribute("StageLow", DECK_TOP)
local cf, size = stage:GetBoundingBox()
return string.format("stage low: %s at %s, %d trims", tostring(size), tostring(cf.Position), #trims)
