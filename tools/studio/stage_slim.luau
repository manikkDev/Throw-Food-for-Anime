-- stage_slim.luau - Studio EDIT mode, safe to run again. The throw stage cut down (owner, 2026-11-28: "reduce the
-- log like thingy at the entrance, it's too big"): from 148 x 28 (the lane's whole width) to 76 x 22, still
-- centred on the one throw spot (x 0, z 148) and still reaching the ledge's lip (z 161). Its parts keep their
-- names (Rim, Deck, Trim x2), so nothing that finds them changes. Config World.StageHalfWidth 36, StageBack 9,
-- StageFront 13 match it; lobby_wall.luau (STAGE_HALF 36) carries the ledge's low wall in to the stage's ends.
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --file tools/studio/stage_slim.luau
local stage = workspace.Map.HubV2.ThrowStage
local HALF = 36 -- the deck's half width
local BACK, FRONT = 141, 161 -- the deck's back and front edges (z)
local mid = (BACK + FRONT) / 2
local depth = FRONT - BACK

local trims = {}
for _, part in stage:GetChildren() do
	if part:IsA("BasePart") then
		local y = part.Position.Y
		if part.Name == "Rim" then
			part.Size = Vector3.new(2 * HALF + 4, part.Size.Y, depth + 2)
			part.CFrame = CFrame.new(0, y, mid)
		elseif part.Name == "Deck" then
			part.Size = Vector3.new(2 * HALF, part.Size.Y, depth - 2)
			part.CFrame = CFrame.new(0, y, mid)
		elseif part.Name == "Trim" then
			table.insert(trims, part)
		end
	end
end
table.sort(trims, function(a, b)
	return a.Position.Z < b.Position.Z
end)
local edges = { BACK + 1.4, FRONT - 1.4 }
for i, part in trims do
	part.Size = Vector3.new(2 * HALF, part.Size.Y, part.Size.Z)
	part.CFrame = CFrame.new(0, part.Position.Y, edges[i] or edges[2])
end
stage:SetAttribute("StageSlim", HALF)
local cf, size = stage:GetBoundingBox()
return string.format("stage slim: %s at %s, %d trims", tostring(size), tostring(cf.Position), #trims)
