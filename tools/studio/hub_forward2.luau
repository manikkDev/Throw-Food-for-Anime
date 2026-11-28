-- hub_forward2.luau - Studio EDIT mode. The hub 20 MORE studs closer to the lane (owner, 2026-11-28: "reduce the
-- space from the players' plots and the entrance, but don't make it too compact"; with the smaller throw stage
-- of stage_slim.luau the courts end 25 studs before the stage instead of 39).
--
-- The same pieces as hub_forward.luau (the bases, Scenery.Plots, Lanes.Aprons, HubV2's hub pieces, Map.Hub but
-- its walls, the hub barrier) move DZ toward the lane; NOT the throw stage, the ledge, the lane or the walls
-- (lobby_wall.luau rebuilds the back wall at IN_Z -96 to follow). The terrain of the plaza and the bases'
-- paving (z -124..64) is copied DZ forward ONCE (attribute HubForward2Terrain).
-- Rerunnable: each moved piece remembers where this script left it (attribute HubZAt2).
-- The config's hub numbers (PlotBackZ, PlotFrontZ, PedestalCenterZ, SlotSignZ, CourtZ, HomeZ) moved DZ with it.
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --file tools/studio/hub_forward2.luau
local DZ = 20 -- a whole number of 4-stud voxels
local LIMIT_Z = 130 -- hub pieces end before this (the throw stage starts at 135)
local map = workspace.Map
local T = workspace.Terrain
local moved, skipped = 0, 0

local function zOf(inst: Instance): number
	if inst:IsA("Model") then
		return inst:GetPivot().Position.Z
	end
	return (inst :: BasePart).Position.Z
end
local function extent(inst: Instance): (number, number)
	local lo, hi = math.huge, -math.huge
	local list = if inst:IsA("BasePart") then { inst } else {}
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	for _, p in list do
		local b = p :: BasePart
		local h = b.Size.Magnitude / 2
		lo, hi = math.min(lo, b.Position.Z - h), math.max(hi, b.Position.Z + h)
	end
	return lo, hi
end
local function move(inst: Instance)
	if inst:IsA("Folder") then
		for _, c in inst:GetChildren() do
			move(c)
		end
		return
	end
	if not (inst:IsA("Model") or inst:IsA("BasePart")) then
		return
	end
	local at = inst:GetAttribute("HubZAt2")
	if typeof(at) == "number" and math.abs(zOf(inst) - at) < 0.05 then
		skipped += 1
		return
	end
	if inst:IsA("Model") then
		inst:PivotTo(inst:GetPivot() + Vector3.new(0, 0, DZ))
	else
		local root = inst :: BasePart
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") then
				d.CFrame += Vector3.new(0, 0, DZ)
			end
		end
		root.CFrame += Vector3.new(0, 0, DZ)
	end
	inst:SetAttribute("HubZAt2", zOf(inst))
	moved += 1
end

-- 1. the pieces
for _, plot in map.Plots:GetChildren() do
	move(plot)
end
move(map.Scenery.Plots)
move(map.Lanes.Aprons)
local KEEP_V2 = { ThrowStage = true, LedgeWall = true, LedgeFloor = true }
for _, c in map.HubV2:GetChildren() do
	if not KEEP_V2[c.Name] then
		local _, hi = extent(c)
		if hi < LIMIT_Z then
			move(c)
		end
	end
end
for _, c in map.Hub:GetChildren() do
	if c.Name ~= "Walls" then
		move(c)
	end
end
move(map.Barriers.Barrier_Hub)

-- 2. the terrain, once: the cobbled plaza and the bases' paving (z -124..64) come DZ forward over the front
-- of the lawn; the lawn behind the courts and the cobbled strip before the stage (z 122..160) stay
local terrainNote = "already copied"
if not map:GetAttribute("HubForward2Terrain") then
	local region = Region3.new(Vector3.new(-264, -52, -124), Vector3.new(264, 28, 64))
	local mats, occ = T:ReadVoxels(region, 4)
	T:WriteVoxels(
		Region3.new(Vector3.new(-264, -52, -124 + DZ), Vector3.new(264, 28, 64 + DZ)),
		4,
		mats,
		occ
	)
	map:SetAttribute("HubForward2Terrain", DZ)
	terrainNote = "copied z -124..64 to -104..84"
end
map:SetAttribute("HubForward2", DZ)
return string.format(
	"hub forward 2 (%d): moved %d, already there %d; terrain %s",
	DZ,
	moved,
	skipped,
	terrainNote
)
