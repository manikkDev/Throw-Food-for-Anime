-- lane_raise.luau - Studio EDIT mode, ONE-OFF (2026-11-28). Owner: "it feels like the zones are too much below the
-- level, can you bring them a little bit higher; don't crash the game or any features". The lane and all 17 zones
-- come up DY = 12 studs: 36 below the hub instead of 48 (config World.LaneY -48 -> -36).
--   * PARTS: every BasePart of Map.Lanes' Zone_* models (floor kits, gates, plaques, thresholds), Map.Scenery's
--     Zone_* folders, LaneBorder and Finale, and the lane's barriers move up DY; a Model without a PrimaryPart has
--     its WorldPivot moved too (zone_gates.luau and the builders read pivots).
--     EXCEPT at zone 1's entrance, where the lane meets the lobby: the GreatWall models (the lobby's), the banners
--     and rods hanging on the ledge's face and the LedgeWingCaps stay; the LedgePiers and LedgeWings (lane floor up
--     to the lip) keep their tops and lose DY at the bottom, like HubV2.LedgeWall; HubV2.LedgeFloor moves up.
--   * TERRAIN: x -180..180 (inside the lane's border walls), z 164..6424 (from just past the ledge's rock to past
--     the end wall), y -100..80 is copied DY up, in 400-stud slices. The ledge's rock (z < 164), the lobby's lawn
--     and the sea outside the border walls are not touched.
-- Guarded by Map attribute "LaneRaised". Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau
-- --file tools/studio/lane_raise.luau
local map = workspace.Map
assert(map:GetAttribute("LaneRaised") == nil, "the lane was already raised")
local DY = 12 -- a whole number of 4-stud voxels
local UP = Vector3.new(0, DY, 0)
local moved, pivots, stayed, cut = 0, 0, 0, 0

local function moveTree(root: Instance)
	local list = root:GetDescendants()
	table.insert(list, root)
	for _, d in list do
		if d:IsA("BasePart") then
			d.CFrame += UP
			moved += 1
		end
	end
	for _, d in list do
		if d:IsA("Model") and d.PrimaryPart == nil then
			d.WorldPivot += UP
			pivots += 1
		end
	end
end

-- keep the top, raise the bottom: a wall from the lane floor up to the hub's lip
local function shortenFromBelow(part: BasePart)
	local top = part.Position.Y + part.Size.Y / 2
	local bottom = part.Position.Y - part.Size.Y / 2 + DY
	if top - bottom < 0.5 then
		return
	end
	part.Size = Vector3.new(part.Size.X, top - bottom, part.Size.Z)
	part.CFrame = part.CFrame.Rotation + Vector3.new(part.Position.X, (top + bottom) / 2, part.Position.Z)
	cut += 1
end

local STAY_AT_ENTRANCE = { GreatWall = true, Banner = true, BannerRod = true, LedgeWingCap = true }
local SHORTEN = { LedgePier = true, LedgeWing = true }

-- 1. the lane's own models (floor kits, gates)
for _, c in map.Lanes:GetChildren() do
	if c.Name:sub(1, 5) == "Zone_" then
		moveTree(c)
	end
end

-- 2. the zones' dressing, the border walls, the finale
for _, c in map.Scenery:GetChildren() do
	local n = c.Name
	if n == "Zone_sakura_schoolyard" then
		local function walk(folder: Instance)
			for _, item in folder:GetChildren() do
				if STAY_AT_ENTRANCE[item.Name] then
					stayed += 1
				elseif SHORTEN[item.Name] and item:IsA("BasePart") then
					shortenFromBelow(item)
				elseif item:IsA("Folder") or (item:IsA("Model") and item.Name == "LodChunk") then
					walk(item)
				else
					moveTree(item)
				end
			end
			if folder:IsA("Model") and folder.PrimaryPart == nil and folder.Name == "LodChunk" then
				folder.WorldPivot += UP
			end
		end
		walk(c)
	elseif n:sub(1, 5) == "Zone_" or n == "LaneBorder" or n == "Finale" then
		moveTree(c)
	end
end

-- 3. the lane's barriers (not the hub's, not LaneBlock at the mouth)
local barriers = map:FindFirstChild("Barriers")
for _, name in { "Barrier_West", "Barrier_East", "Barrier_End" } do
	local b = barriers and barriers:FindFirstChild(name)
	if b and b:IsA("BasePart") then
		b.CFrame += UP
		moved += 1
	end
end

-- 4. the ledge
local hub = map.HubV2
local wall = hub:FindFirstChild("LedgeWall")
if wall and wall:IsA("BasePart") then
	shortenFromBelow(wall)
end
local foot = hub:FindFirstChild("LedgeFloor")
if foot and foot:IsA("BasePart") then
	foot.CFrame += UP
	moved += 1
end

-- 5. the terrain, slice by slice (each slice read before it is written; slices do not overlap in z)
local T = workspace.Terrain
local X0, X1, Y0, Y1 = -180, 180, -100, 80
local z, Z_END, slices = 164, 6424, 0
while z < Z_END do
	local z1 = math.min(z + 400, Z_END)
	local mats, occ = T:ReadVoxels(Region3.new(Vector3.new(X0, Y0, z), Vector3.new(X1, Y1, z1)), 4)
	T:WriteVoxels(Region3.new(Vector3.new(X0, Y0 + DY, z), Vector3.new(X1, Y1 + DY, z1)), 4, mats, occ)
	slices += 1
	z = z1 -- always moves on: the loop ends at Z_END
end

map:SetAttribute("LaneRaised", DY)
return string.format(
	"lane raised %d: %d parts moved, %d pivots, %d kept at the entrance, %d walls shortened, %d terrain slices",
	DY,
	moved,
	pivots,
	stayed,
	cut,
	slices
)
