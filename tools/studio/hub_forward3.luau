-- hub_forward3.luau - Studio EDIT mode. The hub 12 MORE studs toward the lane (owner, 2026-11-28, after the stage
-- was made shallower by stage_low.luau: "bring the players' bases and the entrance closer, not much, only a little;
-- the entire thing behind them shifted along with them so the map won't feel bigger"). The same pieces as
-- hub_forward.luau / hub_forward2.luau move DZ (attribute HubZAt3); the terrain of the plaza, the bases and the
-- courts' lawn (z -104..124) is copied DZ forward ONCE (attribute HubForward3Terrain); lobby_wall.luau then stands
-- the back wall at IN_Z -84. Config: PlotBackZ, PlotFrontZ, PedestalCenterZ, SlotSignZ, CourtZ, HomeZ moved DZ.
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --file tools/studio/hub_forward3.luau
local DZ = 12 -- a whole number of 4-stud voxels
local LIMIT_Z = 132 -- hub pieces end before this (the throw stage starts at 135, at 149 after stage_low.luau)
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
	local at = inst:GetAttribute("HubZAt3")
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
	inst:SetAttribute("HubZAt3", zOf(inst))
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

-- 2. the terrain, once: the cobbled plaza, the bases' paving and the courts' lawn (z -104..124) come DZ forward;
-- the cobbled strip before the stage keeps its front part
local terrainNote = "already copied"
if not map:GetAttribute("HubForward3Terrain") then
	local region = Region3.new(Vector3.new(-264, -52, -104), Vector3.new(264, 28, 124))
	local mats, occ = T:ReadVoxels(region, 4)
	T:WriteVoxels(
		Region3.new(Vector3.new(-264, -52, -104 + DZ), Vector3.new(264, 28, 124 + DZ)),
		4,
		mats,
		occ
	)
	map:SetAttribute("HubForward3Terrain", DZ)
	terrainNote = "copied z -104..124 to -92..136"
end
map:SetAttribute("HubForward3", DZ)
return string.format(
	"hub forward 3 (%d): moved %d, already there %d; terrain %s",
	DZ,
	moved,
	skipped,
	terrainNote
)
