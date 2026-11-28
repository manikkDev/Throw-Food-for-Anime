-- LIB: hub_lib
-- district_sanctuary.luau - Studio EDIT mode, safe to run again: the summon shrine (design/plan/15-hub-districts-v2.md,
-- section 5.1). Run: python tools/studio/hub/run_hub.py build sanctuary
--
-- Owner (2026-11-28): the old summon plaza "looks so bad" (a cartoony pavilion, banded pylons, a toy-like neon circle,
-- the wish dragon behind it). It is now a small Shinto shrine precinct read from the spawn in three layers:
--   * the approach (sando) of granite slabs between white gravel beds, under a vermilion myojin torii with a 召喚
--     plaque, past two kasuga stone lanterns and a komainu pair (open mouth right, closed left: a-un); a purification
--     basin (temizuya) on the left, an ema rack on the right
--   * a granite platform with a red tamagaki fence; on it the worship hall (a generated hall at 1.4: copper irimoya
--     roof, vermilion bracket sets, white walls, open front) with a violet curtain and a straw rope over its front,
--     the bell rope and the offering box at its steps; inside, the summon altar: a bronze mirror in a gold sunburst
--     with three violet magatama that circle it (client: Fx/HubAmbience), the floor seal under it (it flares when the
--     local player buys a summon), the summon prompt's anchor (Hub.Shrine, MOVED here, not rebuilt)
--   * the six Summon heroes on granite plinths either side, turned to the approach; behind the hall the sacred tree
--     (shinboku) with its rope and a low red fence, hiding the back wall
-- Generated templates: ServerStorage.StoreAssets.HubDistricts (HallA, KasugaLantern, KomainuOpen/Closed, Basin,
-- Magatama, SacredTreeB). The old plaza, the wish dragon and the loose props round it are archived ONCE in
-- ServerStorage.MapArchive.HubDistricts_v2.Sanctuary (never delete). The two lion statues on the walk stay.
--
-- FRAME: the hub spawn's position on the ground; local z = today's world z + 2 (the spawn is at world z -2); +z is
-- the plaza, the back wall's inner face is at local z -82.

local hub, hubV2 = workspace.Map.Hub, workspace.Map.HubV2
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig:Clone())
local spawnPart = hub:FindFirstChild("HubSpawn") :: BasePart
assert(spawnPart, "no Hub.HubSpawn")
do
	local sp = spawnPart.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { workspace.Terrain }
	local hit = workspace:Raycast(sp + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), params)
	origin(CFrame.new(sp.X, if hit then hit.Position.Y else sp.Y - 1, sp.Z))
end

-- the hall and the altar, from the measured mesh (HallA at native scale: cell floor 2.42 over its base, cell walls
-- x +-3.6..4, back wall 4.8 behind its middle, open front from about 5 in front of it)
local HALL_SCALE = 1.6 -- 1.4 read small behind the torii from the walk (first look, 2026-11-28)
local HALL_Z = -46 -- the hall's middle
local PLAT_Y = 1.6 -- the platform's top
local FLOOR_Y = PLAT_Y + 2.42 * HALL_SCALE -- the cell's floor
local CELL_X = 3.5 * HALL_SCALE
local CELL_BACK = HALL_Z - 4.8 * HALL_SCALE
local CELL_FRONT = HALL_Z + 5 * HALL_SCALE
local ALTAR_Z = CELL_BACK + 2.9 -- the stand's middle
local MIRROR_Y = FLOOR_Y + 6.3 -- the mirror's centre
local TREE_Z = -81 -- against the back wall (inner face -82): its canopy rises over the hall's roof
local PLAT_BACK = -64 -- the platform's back edge
local MAKU_Z = HALL_Z + 7.4 * HALL_SCALE -- the front column line (veranda), where the curtain and rope hang

-- ---------------------------------------------------------------------------------- 1. archive once
local loose = {}
for _, root in { hub:FindFirstChild("Plaza"), hub:FindFirstChild("Dressing") } do
	for _, c in (if root then root:GetChildren() else {}) do
		local named = c.Name == "Prop_samurai_castle_WarBanner"
			or c.Name == "Prop_store_GongB"
			or c.Name == "Prop_shared_LanternString"
			or c.Name == "Prop_store_StoneLantern"
		if named and (c:IsA("Model") or c:IsA("BasePart")) then
			local p = L(if c:IsA("Model") then c:GetPivot().Position else (c :: BasePart).Position)
			if math.abs(p.X) < 70 and p.Z < -2 then
				table.insert(loose, c)
			end
		end
	end
end
local archiveNote = archiveOnce("Sanctuary", {
	hub:FindFirstChild("Sanctuary"),
	hubV2:FindFirstChild("WishDragon"),
	table.unpack(loose),
}, "The summon plaza (sanctuary.luau), the hub's wish dragon and the gongs, war banners, lantern strings and stone lantern round it, before district_sanctuary.luau (2026-11-28).")

-- the new precinct, from scratch on every run
local old = hub:FindFirstChild("Sanctuary")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "Sanctuary"
root:SetAttribute("Note", "Built by tools/studio/hub/district_sanctuary.luau (plan 15, 5.1). Rerun the builder; do not edit by hand.")

local function solid(p: BasePart, query: boolean?)
	p.CanCollide = true
	p.CanQuery = query == true
	return p
end
local function floor(p: BasePart)
	solid(p, true)
	p:SetAttribute("Floor", true)
	p.CastShadow = false
	return p
end
-- an invisible wall or ramp that only stops players
local function blocker(parent: Instance, name: string, size: Vector3, cf: CFrame, class: string?)
	local p = Instance.new(class or "Part") :: BasePart
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = class == "WedgePart" -- a ramp is walked on: the humanoid must see it
	p.CanTouch = false
	p.CastShadow = false
	p:SetAttribute("SightOk", true)
	p.Parent = parent
	return p
end

-- nothing stands on the spawn or the approach
reserve(-4, 4, -4, 4, "the spawn")
reserve(-5.8, 5.8, -28, -4, "the approach")
reserve(-6.4, 6.4, -29.6, -28, "the front stair")

-- ---------------------------------------------------------------------------------- 2. the ground
local ground = group(root, "Ground")
-- white gravel (Pebble) over the whole precinct, from the walk's edge to the back wall, granite kerbs round it
floor(box(ground, "Gravel", -46, -5.8, -0.6, 0.15, -82, -4, PAL.GRAVEL, MAT.Pebble))
floor(box(ground, "Gravel", 5.8, 46, -0.6, 0.15, -82, -4, PAL.GRAVEL, MAT.Pebble))
floor(box(ground, "Gravel", -5.8, 5.8, -0.6, 0.15, -82, -28, PAL.GRAVEL, MAT.Pebble))
for _, s in { -1, 1 } do
	floor(box(ground, "Kerb", s * 5.8, s * 46.6, -0.6, 0.35, -4.6, -4, PAL.GRANITE_DARK, MAT.Granite))
	floor(box(ground, "Kerb", s * 46, s * 46.6, -0.6, 0.35, -82, -4, PAL.GRANITE_DARK, MAT.Granite))
	floor(box(ground, "SandoKerb", s * 5.2, s * 5.8, -0.6, 0.35, -28, -4, PAL.GRANITE_DARK, MAT.Granite))
end
-- the approach (sando): granite slabs, two across, in two tones, each row offset, on a dark bed
floor(box(ground, "SandoBed", -5.2, 5.2, -0.6, 0.1, -28, -4, PAL.GRANITE_DARK, MAT.Slate))
do
	local z, row = -4.1, 0
	while z > -27.9 do
		local depth = math.min(2.6, z + 27.9)
		local offset = if row % 2 == 0 then 0 else 1.6
		local x = -5.1
		local k = 0
		while x < 5.05 do
			local x1 = math.min(5.1, if k == 0 and offset > 0 then x + offset else x + 5.0)
			local tone = if (row + k) % 2 == 0 then PAL.GRANITE_LIGHT else PAL.GRANITE
			floor(box(ground, "SandoSlab", x + 0.05, x1 - 0.05, 0.1, 0.24, z - depth + 0.05, z - 0.05, tone, MAT.Granite))
			x = x1
			k += 1
		end
		z -= depth
		row += 1
	end
end

-- ---------------------------------------------------------------------------------- 3. the torii and the approach
local approach = group(root, "Approach")
local gate = torii(approach, { x = 0, z = -10, px = 8, top = 20, nuki = 15, d = 1.7, plaque = "召\n喚", plaqueW = 2.4 })
for _, p in gate:GetDescendants() do
	if p:IsA("BasePart") and (p.Name == "Footing" or p.Name == "Kamebara" or p.Name == "Pillar") then
		solid(p)
	end
end
for _, p in gate:GetChildren() do
	if p:IsA("BasePart") and p.Name == "Footing" then
		claimFor(p, p.Position.X - ORIGIN.X - 1.7, p.Position.X - ORIGIN.X + 1.7, -11.7, -8.3)
	end
end
gate:SetAttribute("SightOk", true) -- the torii frames the hall: its beams are above the sightline, its pillars aside

-- kasuga stone lanterns, a warm light in each fire box
local LANTERN = template("HubDistricts.KasugaLantern")
local KOMAINU_OPEN = template("HubDistricts.KomainuOpen")
local KOMAINU_CLOSED = template("HubDistricts.KomainuClosed")
local lights = 0
for _, s in { -1, 1 } do
	local m = place(approach, LANTERN, 1.55, 180, s * 9, -18, { name = "KasugaLantern", y = 0.15 })
	if m then
		local h = (LANTERN:GetAttribute("TrueSize") :: Vector3).Y * 1.55
		local glow = part(m, "FireBox", Vector3.new(0.9, 0.9, 0.9), C(s * 9, 0.15 + h * 0.63, -18), C3("FF8A2A"), MAT.Neon)
		glow.CastShadow = false
		light(glow, 12, 1.4)
		lights += 1
		blocker(m, "Solid", Vector3.new(2.4, h, 2.4), C(s * 9, 0.15 + h / 2, -18))
	end
end
-- the komainu pair on granite plinths, turned a little toward the approach: open mouth (a) on the right, closed (un)
-- on the left, as a visitor facing the shrine sees them
for _, s in { -1, 1 } do
	local m = group(approach, if s > 0 then "KomainuA" else "KomainuUn")
	local px, pz = s * 10, -25
	local plinth = solid(box(m, "Plinth", px - 2.1, px + 2.1, 0, 1.4, pz - 2.4, pz + 2.4, PAL.GRANITE, MAT.Granite))
	plinth:SetAttribute("Floor", true)
	box(m, "PlinthCap", px - 2.35, px + 2.35, 1.4, 1.75, pz - 2.65, pz + 2.65, PAL.GRANITE_LIGHT, MAT.Granite)
	box(m, "PlinthFoot", px - 2.5, px + 2.5, -0.4, 0.35, pz - 2.8, pz + 2.8, PAL.GRANITE_DARK, MAT.Granite)
	local statue = make(m, if s > 0 then KOMAINU_OPEN else KOMAINU_CLOSED, 1.25, C(px, 1.75, pz, if s > 0 then 160 else 200))
	statue.Name = "Statue"
	claimFor(m, px - 2.8, px + 2.8, pz - 2.8, pz + 2.8)
	m:PivotTo(m:GetPivot()) -- (a model's pivot is its first part's: the plinth)
end

-- the purification basin (temizuya), left: four posts, a gable roof, the basin on a stone plinth, a bamboo spout
local BASIN = template("HubDistricts.Basin")
do
	local m = group(root, "Temizuya")
	local cx, cz = -38, -16 -- the front corner: the heroes behind it stay in view from the walk
	floor(box(m, "Base", cx - 4.6, cx + 4.6, -0.2, 0.45, cz - 3.6, cz + 3.6, PAL.GRANITE, MAT.Granite))
	for _, dx in { -3.6, 3.6 } do
		for _, dz in { -2.6, 2.6 } do
			solid(post(m, "Post", 0.7, 0.45, 7.2, cx + dx, cz + dz, PAL.VERMILION, MAT.Wood))
			post(m, "PostFoot", 0.95, 0.45, 0.95, cx + dx, cz + dz, PAL.LACQUER)
		end
		box(m, "TieBeam", cx + dx - 0.3, cx + dx + 0.3, 6.4, 7.0, cz - 3.0, cz + 3.0, PAL.VERMILION, MAT.Wood)
	end
	for _, dz in { -2.6, 2.6 } do
		box(m, "Beam", cx - 4.2, cx + 4.2, 6.9, 7.5, cz + dz - 0.3, cz + dz + 0.3, PAL.VERMILION_DARK, MAT.Wood)
	end
	gable(m, "Roof", { cx = cx, cz = cz, eave = 7.4, len = 10.4, depth = 8.4, rise = 2.4, thick = 0.5, color = PAL.ROOF, barge = PAL.CEDAR_DARK, caps = true })
	-- the basin on its plinth, the water's surface just under the rim
	box(m, "BasinPlinth", cx - 2.0, cx + 2.0, 0.45, 1.9, cz - 1.6, cz + 1.6, PAL.GRANITE_DARK, MAT.Granite)
	make(m, BASIN, 1.4, C(cx, 1.9, cz, 0))
	-- a bamboo spout from the back post over the basin
	rod(m, "Spout", 0.28, Vector3.new(cx - 3.6, 4.2, cz - 2.6), Vector3.new(cx - 0.6, 3.4, cz - 0.4), C3("8C9A4E"), MAT.Wood)
	shimenawa(m, Vector3.new(cx - 3.6, 6.6, cz + 2.75), Vector3.new(cx + 3.6, 6.6, cz + 2.75), 0.45, 0.35, 2.2)
	claimFor(m, cx - 5.2, cx + 5.2, cz - 4.2, cz + 4.2)
end

-- the ema rack, right: two posts, a small gable, three rows of wooden wish plaques with red cords
do
	local m = group(root, "EmaRack")
	local cx, cz = 38, -16
	floor(box(m, "Base", cx - 4.8, cx + 4.8, -0.2, 0.4, cz - 1.6, cz + 1.6, PAL.GRANITE, MAT.Granite))
	for _, dx in { -4, 4 } do
		solid(box(m, "Post", cx + dx - 0.35, cx + dx + 0.35, 0.4, 7.4, cz - 0.35, cz + 0.35, PAL.CEDAR_DARK, MAT.Wood))
	end
	gable(m, "Roof", { cx = cx, cz = cz, eave = 7.3, len = 10, depth = 3.0, rise = 1.0, thick = 0.4, color = PAL.ROOF, barge = PAL.CEDAR_DARK })
	local WISH = { "願", "福", "勝", "運", "縁", "夢" }
	local rng = Random.new(15)
	local n = 0
	for r, y in { 6.0, 4.5, 3.0 } do
		box(m, "Bar", cx - 4, cx + 4, y + 0.55, y + 0.75, cz - 0.12, cz + 0.12, PAL.CEDAR, MAT.Wood)
		for i = 0, 11 do
			local x = cx - 3.55 + i * 0.645 + (if r == 2 then 0.32 else 0)
			if x < cx + 3.75 then
				local zf = cz + 0.18 + rng:NextNumber(0, 0.06)
				local tilt = CFrame.Angles(0, 0, math.rad(rng:NextNumber(-6, 6)))
				local plaque = part(m, "Ema", Vector3.new(0.52, 0.38, 0.06), C(x, y, zf) * tilt, PAL.CEDAR_LIGHT:Lerp(PAL.PAPER, rng:NextNumber(0, 0.25)), MAT.Wood)
				box(m, "Cord", x - 0.03, x + 0.03, y + 0.19, y + 0.6, zf - 0.03, zf + 0.03, PAL.VERMILION, MAT.Fabric)
				if r == 1 then
					words(plaque, Enum.NormalId.Back, WISH[rng:NextInteger(1, #WISH)], PAL.INK, Enum.Font.Antique, 0.8)
				end
				n += 1
			end
		end
	end
	claimFor(m, cx - 5.2, cx + 5.2, cz - 1.8, cz + 1.8)
	m:SetAttribute("Plaques", n)
end

-- ---------------------------------------------------------------------------------- 4. the platform and its fence
local platform = group(root, "Platform")
floor(box(platform, "Body", -22, 22, -0.6, PLAT_Y - 0.3, PLAT_BACK, -29.6, PAL.GRANITE, MAT.Granite))
floor(box(platform, "Top", -21.6, 21.6, PLAT_Y - 0.3, PLAT_Y, PLAT_BACK + 0.4, -30, PAL.GRANITE_LIGHT, MAT.Slate))
-- the coping round the top's edge
for _, e in {
	{ -22, 22, -30, -29.6 },
	{ -22, 22, PLAT_BACK, PLAT_BACK + 0.4 },
	{ -22, -21.6, PLAT_BACK, -29.6 },
	{ 21.6, 22, PLAT_BACK, -29.6 },
} do
	floor(box(platform, "Coping", e[1], e[2], PLAT_Y - 0.35, PLAT_Y + 0.05, e[3], e[4], PAL.GRANITE_DARK, MAT.Granite))
end
-- the front stair, 12 wide: two steps of 0.8
floor(box(platform, "Step", -6.4, 6.4, -0.6, 0.8, -28.8, -28, PAL.GRANITE_LIGHT, MAT.Granite))
floor(box(platform, "Step", -6.4, 6.4, -0.6, PLAT_Y, -29.6, -28.8, PAL.GRANITE_LIGHT, MAT.Granite))
for _, s in { -1, 1 } do
	box(platform, "StairCheek", s * 6.4, s * 7.2, -0.6, PLAT_Y + 0.4, -29.6, -28, PAL.GRANITE_DARK, MAT.Granite)
end
-- the tamagaki: a red fence round the platform's sides and back, open at the stair
local fenceM = group(platform, "Tamagaki")
local function tamagaki(x0: number, z0: number, x1: number, z1: number)
	local a, b = Vector3.new(x0, PLAT_Y, z0), Vector3.new(x1, PLAT_Y, z1)
	local len = (b - a).Magnitude
	local count = math.max(1, math.round(len / 2.8))
	for i = 0, count do
		local p = a:Lerp(b, i / count)
		solid(box(fenceM, "Post", p.X - 0.22, p.X + 0.22, PLAT_Y, PLAT_Y + 2.9, p.Z - 0.22, p.Z + 0.22, PAL.VERMILION, MAT.Wood))
		box(fenceM, "PostCap", p.X - 0.3, p.X + 0.3, PLAT_Y + 2.9, PLAT_Y + 3.15, p.Z - 0.3, p.Z + 0.3, PAL.LACQUER)
	end
	for _, y in { 1.0, 2.45 } do
		beam(fenceM, "Rail", 0.2, 0.3, a + Vector3.new(0, y, 0), b + Vector3.new(0, y, 0), PAL.VERMILION, MAT.Wood)
	end
	blocker(fenceM, "FenceSolid", Vector3.new(0.6, 3.2, len), CFrame.lookAt(W(a.X, PLAT_Y + 1.6, a.Z):Lerp(W(b.X, PLAT_Y + 1.6, b.Z), 0.5), W(b.X, PLAT_Y + 1.6, b.Z)))
end
tamagaki(-21.3, -30.3, -21.3, PLAT_BACK + 0.7)
tamagaki(21.3, -30.3, 21.3, PLAT_BACK + 0.7)
tamagaki(-21.3, PLAT_BACK + 0.7, 21.3, PLAT_BACK + 0.7)
tamagaki(-21.3, -30.3, -7.6, -30.3)
tamagaki(7.6, -30.3, 21.3, -30.3)

-- ---------------------------------------------------------------------------------- 5. the worship hall
local HALL = template("HubDistricts.HallA")
local hallModel = place(root, HALL, HALL_SCALE, 180, 0, HALL_Z, { name = "Hall", y = PLAT_Y })
assert(hallModel, "the hall's footprint was refused")
hallModel:SetAttribute("Shell", true) -- a hollow generated shell: the audit's sightline leaves it to the eye
local hall = group(root, "HallFittings")
-- what stops players: the cell's floor, a ramp up its steps, and the walls and railings round the cell
local hx = (HALL:GetAttribute("TrueSize") :: Vector3).X * HALL_SCALE / 2
local hz0, hz1 = HALL_Z - 9 * HALL_SCALE, HALL_Z + 9 * HALL_SCALE
floor(box(hall, "CellFloor", -CELL_X, CELL_X, FLOOR_Y - 0.6, FLOOR_Y, CELL_BACK, CELL_FRONT, PAL.CEDAR, MAT.WoodPlanks))
do
	local run, rise = hz1 - CELL_FRONT, FLOOR_Y - PLAT_Y
	local ramp = blocker(
		hall,
		"StepRamp",
		Vector3.new(6, rise, run),
		C(0, PLAT_Y + rise / 2, (hz1 + CELL_FRONT) / 2, 180),
		"WedgePart"
	)
	ramp:SetAttribute("Floor", true)
end
for _, s in { -1, 1 } do
	blocker(hall, "SideBlock", Vector3.new(hx - CELL_X, 13, hz1 - 1.6 - hz0), C(s * (CELL_X + hx) / 2, PLAT_Y + 6.5, (hz0 + hz1 - 1.6) / 2))
	blocker(hall, "FrontRail", Vector3.new(hx - 3.1, 3.8, 1.6), C(s * (3.1 + hx) / 2, PLAT_Y + 1.9, hz1 - 0.8))
end
blocker(hall, "BackBlock", Vector3.new(2 * CELL_X, 13, CELL_BACK - hz0), C(0, PLAT_Y + 6.5, (hz0 + CELL_BACK) / 2))
-- the violet curtain (maku) across the front under the eave, three white tomoe crests on it
do
	local yTop, yBot, zf = PLAT_Y + 11.65 * HALL_SCALE, PLAT_Y + 10.65 * HALL_SCALE, MAKU_Z
	local curtain = box(hall, "Maku", -11.4, 11.4, yBot, yTop, zf - 0.08, zf + 0.08, C3("6B2FA0"), MAT.Fabric)
	curtain.CastShadow = false
	for _, x in { -7, 0, 7 } do
		local mon = part(hall, "Mon", Vector3.new(0.05, 1.05, 1.05), C(x, (yTop + yBot) / 2, zf + 0.1) * CFrame.Angles(0, math.rad(90), 0), PAL.PAPER, MAT.Fabric, Enum.PartType.Cylinder)
		mon.CastShadow = false
	end
	local ry = PLAT_Y + 10.2 * HALL_SCALE
	shimenawa(hall, Vector3.new(-6.8, ry, zf + 0.35), Vector3.new(6.8, ry, zf + 0.35), 1.0, 0.75, 2.4)
end
-- the bell (suzu) on its red and white rope, the offering box (saisen-bako) at the foot of the steps
do
	local bz = MAKU_Z + 0.9
	-- two bells on red and white ropes either side of the mirror (one in the middle hid it from the approach)
	local by = PLAT_Y + 9.9 * HALL_SCALE
	for _, bx in { -3.2, 3.2 } do
		local bell = ball(hall, "Suzu", 1.1, bx, by, bz, PAL.GOLD, MAT.Metal)
		bell:SetAttribute("SightOk", true)
		local top, bottom = by - 0.6, PLAT_Y + 3.6
		local n = 8
		for i = 0, n - 1 do
			local y0, y1 = top - i * (top - bottom) / n, top - (i + 1) * (top - bottom) / n
			local r = post(hall, "BellRope", 0.32, y1, y0, bx, bz, if i % 2 == 0 then PAL.VERMILION else PAL.PAPER, MAT.Fabric)
			r:SetAttribute("SightOk", true)
		end
	end
	local box0 = group(hall, "OfferingBox")
	local oz = -30.75
	solid(box(box0, "Body", -1.7, 1.7, PLAT_Y, PLAT_Y + 1.5, oz - 0.75, oz + 0.75, PAL.CEDAR_DARK, MAT.Wood))
	for i = 0, 6 do
		local x = -1.5 + i * 0.5
		box(box0, "Slat", x - 0.12, x + 0.12, PLAT_Y + 1.5, PLAT_Y + 1.62, oz - 0.7, oz + 0.7, PAL.CEDAR, MAT.Wood)
	end
	box(box0, "Band", -1.75, 1.75, PLAT_Y + 1.1, PLAT_Y + 1.25, oz - 0.8, oz + 0.8, PAL.GOLD, MAT.Metal)
	local face = box(box0, "Front", -1.2, 1.2, PLAT_Y + 0.35, PLAT_Y + 0.95, oz + 0.75, oz + 0.8, PAL.CEDAR_DARK, MAT.Wood)
	words(face, Enum.NormalId.Back, "奉納", PAL.GOLD, Enum.Font.Antique, 0.6)
	claimFor(box0, -1.8, 1.8, oz - 0.8, oz + 0.8)
end

-- ---------------------------------------------------------------------------------- 6. the summon altar
local altar = group(root, "Altar")
-- the stand: a black lacquer table with gold bands on a granite step
box(altar, "Step", -2.0, 2.0, FLOOR_Y, FLOOR_Y + 0.3, ALTAR_Z - 1.4, ALTAR_Z + 1.4, PAL.GRANITE_DARK, MAT.Granite)
local standTop = FLOOR_Y + 2.7
box(altar, "Stand", -1.5, 1.5, FLOOR_Y + 0.3, standTop, ALTAR_Z - 1.0, ALTAR_Z + 1.0, PAL.LACQUER)
for _, y in { FLOOR_Y + 0.55, standTop - 0.25 } do
	box(altar, "StandBand", -1.56, 1.56, y - 0.07, y + 0.07, ALTAR_Z - 1.06, ALTAR_Z + 1.06, PAL.GOLD, MAT.Metal)
end
-- the sunburst: two gold rings and sixteen rays, long and short, behind the mirror
local ringZ = ALTAR_Z - 0.6
local function ring(name: string, r: number, w: number, z: number)
	local n = 28
	for i = 0, n - 1 do
		local a = math.rad((i + 0.5) * 360 / n)
		local seg = 2 * r * math.sin(math.pi / n) + 0.05
		part(altar, name, Vector3.new(seg, w, w * 0.6), C(r * math.cos(a), MIRROR_Y + r * math.sin(a), z) * CFrame.Angles(0, 0, a + math.pi / 2), PAL.GOLD, MAT.Metal)
	end
end
ring("RingOuter", 3.9, 0.34, ringZ)
ring("RingInner", 2.8, 0.24, ringZ)
for i = 0, 15 do
	local a = math.rad(i * 22.5 + 90)
	local long = i % 2 == 0
	local r0, r1 = 2.9, if long then 3.8 else 3.4
	local mid = (r0 + r1) / 2
	part(altar, "Ray", Vector3.new(r1 - r0, if long then 0.34 else 0.24, 0.1), C(mid * math.cos(a), MIRROR_Y + mid * math.sin(a), ringZ) * CFrame.Angles(0, 0, a), PAL.GOLD, MAT.Metal)
end
-- the mirror: a black rim and the polished bronze face, held by a bracket on the stand
local disc = CFrame.Angles(0, math.rad(90), 0) -- a cylinder's axis (X) turned to face +Z
part(altar, "MirrorRim", Vector3.new(0.3, 5.3, 5.3), C(0, MIRROR_Y, ALTAR_Z - 0.25) * disc, PAL.LACQUER, MAT.SmoothPlastic, Enum.PartType.Cylinder)
local mirror = part(altar, "Mirror", Vector3.new(0.12, 4.8, 4.8), C(0, MIRROR_Y, ALTAR_Z - 0.05) * disc, C3("B8924F"), MAT.Metal, Enum.PartType.Cylinder)
mirror.Reflectance = 0.32
-- the mirror's face is not blank: a fine gold ring and a boss in the middle catch the light
part(altar, "MirrorRing", Vector3.new(0.14, 3.3, 3.3), C(0, MIRROR_Y, ALTAR_Z - 0.02) * disc, PAL.GOLD, MAT.Metal, Enum.PartType.Cylinder)
part(altar, "MirrorFace", Vector3.new(0.16, 3.0, 3.0), C(0, MIRROR_Y, ALTAR_Z - 0.01) * disc, C3("C9A35E"), MAT.Metal, Enum.PartType.Cylinder).Reflectance = 0.4
part(altar, "MirrorBoss", Vector3.new(0.3, 0.7, 0.7), C(0, MIRROR_Y, ALTAR_Z + 0.05) * disc, PAL.GOLD, MAT.Metal, Enum.PartType.Cylinder)
box(altar, "Bracket", -0.35, 0.35, standTop, MIRROR_Y - 2.3, ALTAR_Z - 0.55, ALTAR_Z - 0.15, PAL.LACQUER)
box(altar, "BracketFoot", -0.8, 0.8, standTop, standTop + 0.3, ALTAR_Z - 0.75, ALTAR_Z + 0.05, PAL.GOLD, MAT.Metal)
-- the three magatama: their mesh without its texture, in a deep violet; Fx/HubAmbience turns them round the mirror
local MAGATAMA = template("HubDistricts.Magatama")
local orbit = { centre = Vector3.new(0, MIRROR_Y, ALTAR_Z + 1.3), radius = 4.6 }
for k = 1, 3 do
	local a = math.rad(90 + (k - 1) * 120)
	local m = make(altar, MAGATAMA, 1.6, C(orbit.radius * math.cos(a), MIRROR_Y + orbit.radius * math.sin(a), orbit.centre.Z))
	m.Name = "Magatama" .. k
	for _, d in m:GetDescendants() do
		if d:IsA("SurfaceAppearance") then
			d:Destroy()
		elseif d:IsA("MeshPart") then
			d.TextureID = ""
			d.Color = C3("6E2BD9")
			d.Material = MAT.SmoothPlastic
			d.Reflectance = 0.25
		end
	end
	m:SetAttribute("Orbit", W(orbit.centre.X, orbit.centre.Y, orbit.centre.Z))
	m:SetAttribute("OrbitRadius", orbit.radius)
	m:SetAttribute("OrbitPhase", (k - 1) / 3)
	m:SetAttribute("SightOk", true)
	m:SetAttribute("Floats", true)
end
altar:SetAttribute("HubAmbience", "magatama") -- Fx/HubAmbience finds the orbit here
-- the light on the mirror (a SpotLight from under the eave) and a soft light in the cell
do
	local lamp = part(altar, "MirrorLamp", Vector3.new(0.4, 0.4, 0.4), CFrame.lookAt(W(0, 15.5, CELL_FRONT - 1), W(0, MIRROR_Y, ALTAR_Z)), PAL.LACQUER)
	lamp.Transparency = 1
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 45
	spot.Range = 16
	spot.Brightness = 2.2
	spot.Color = PAL.LIGHT
	spot.Shadows = false
	spot.Parent = lamp
	lights += 1
	local soft = part(altar, "CellLight", Vector3.new(0.4, 0.4, 0.4), C(0, FLOOR_Y + 7, ALTAR_Z + 3), PAL.LACQUER)
	soft.Transparency = 1
	light(soft, 14, 0.8, C3("D8C2FF"))
	lights += 1
end
-- motes rising over the altar: the game's own cel star sprite, slow and few
do
	local src = part(altar, "MoteSource", Vector3.new(6, 0.2, 2), C(0, standTop + 0.5, ALTAR_Z + 0.4), PAL.LACQUER)
	src.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Name = "Motes"
	e.Texture = "rbxassetid://94808119226235" -- lib__sprites__stars__star_cel_01
	e.Color = ColorSequence.new(C3("FFE3A0"), C3("C9A8FF"))
	e.LightEmission = 0.6
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.3, 0.32), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0.15), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(3, 4.5)
	e.Rate = 5
	e.Speed = NumberRange.new(0.4, 0.9)
	e.SpreadAngle = Vector2.new(25, 25)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-40, 40)
	e.Parent = src
end
-- the floor seal under the altar: gold line art (a Decal, not Neon) that Fx/HubAmbience flares on a summon
do
	local seal = part(altar, "Seal", Vector3.new(9.2, 0.05, 9.2), C(0, FLOOR_Y + 0.03, CELL_FRONT - 5.2), PAL.GOLD)
	seal.Transparency = 1
	seal.CastShadow = false
	local decal = Instance.new("Decal")
	decal.Name = "SealArt"
	decal.Face = Enum.NormalId.Top
	decal.Texture = HUB_TEX.HubSeal or ""
	decal.Color3 = C3("D8A740")
	decal.Transparency = 0.08
	decal.Parent = seal
	seal:SetAttribute("HubAmbience", "seal")
end
altar:SetAttribute("Floats", true) -- it stands on the cell's floor, inside the hall's claim (not claimed itself)
-- always streamed in (the client turns the magatama), never drawn as a low-detail stand-in
altar.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
altar.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled

-- the summon prompt's anchor: MOVED over the seal (not rebuilt: its prompt and Action "summon" stay as they are).
-- Its tag (WorldUiController's StationTag v2, which stands ON this point: its pointer's tip) HANGS ON THE TORII, just
-- in front of its beams, the tip under the tie beam: the gate's sign. Play checks, 2026-11-28: over the hall's ridge
-- it was above the play camera's view, on the eave and under the curtain the torii's beams covered it (v1's small
-- pill fitted under them, v2 does not), on top of the torii it left the screen when near
local anchor = hub:FindFirstChild("Shrine") :: BasePart
assert(anchor, "no Hub.Shrine")
anchor.CFrame = C(0, FLOOR_Y + 2, CELL_FRONT - 5.2)
local tagAt = Vector3.new(0, 11.5, -8.0) -- the torii stands at z -10 (3.2 deep), its tie beam from y 13.3
local tagOffset = tagAt - Vector3.new(0, FLOOR_Y + 2, CELL_FRONT - 5.2)
local tagY = tagOffset.Y
anchor:SetAttribute("TagY", tagY)
anchor:SetAttribute("TagOffset", tagOffset)
local oldTitle = anchor:FindFirstChild("Title")
if oldTitle and oldTitle:IsA("BillboardGui") then
	oldTitle.StudsOffsetWorldSpace = tagOffset -- the edit-mode fallback hangs where the tag does
end
stampOne(anchor)

-- ---------------------------------------------------------------------------------- 7. the six summon heroes
local heroes = group(root, "FeaturedHeroes")
local chars = game:GetService("ReplicatedStorage").Assets.Characters
local summon = {}
for _, h in Config.PremiumCharacters do
	if h.Source == "Summon" then
		table.insert(summon, h)
	end
end
local SLOTS = { { -30, -34 }, { -30, -44 }, { -30, -54 }, { 30, -34 }, { 30, -44 }, { 30, -54 } }
for i, slot in SLOTS do
	local h = summon[i]
	local tpl = h and chars:FindFirstChild("Char_" .. h.Id)
	if h and tpl then
		local x, z = slot[1], slot[2]
		local yaw = if x < 0 then 216.9 else 143.1 -- turned to the approach's middle, toward the plaza
		local m = group(heroes, "Hero_" .. h.Id)
		local frame = C(x, 0, z, yaw)
		local function piece(name: string, size: Vector3, y: number, color: Color3, material: Enum.Material): Part
			return part(m, name, size, frame * CFrame.new(0, y, 0), color, material)
		end
		floor(piece("Plinth", Vector3.new(5.6, 1.3, 5.6), 0.35, PAL.GRANITE, MAT.Granite))
		piece("PlinthFoot", Vector3.new(6.2, 0.6, 6.2), -0.1, PAL.GRANITE_DARK, MAT.Granite)
		floor(piece("PlinthCap", Vector3.new(6.0, 0.35, 6.0), 1.17, PAL.GRANITE_LIGHT, MAT.Granite))
		-- the bronze name plate on the plinth's front face (front = the hero's -Z)
		local plate = part(m, "Plate", Vector3.new(3.6, 0.7, 0.08), frame * CFrame.new(0, 0.45, -2.84), PAL.BRONZE, MAT.Metal)
		words(plate, Enum.NormalId.Front, string.upper(h.Name), C3("F4E2B0"), Enum.Font.GothamBold, 0.7)
		local hero = make(m, tpl, 1.3, frame * CFrame.new(0, 1.35, 0))
		-- named like a pedestal hero so HeroController:Animate finds its idle (HubAmbienceController plays it near
		-- the player); only the root is anchored, the limbs hang on their joints so the idle can move them
		hero.Name = "Char_" .. h.Id
		for _, d in hero:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = d.Name == "HumanoidRootPart"
			end
		end
		if not hero:FindFirstChild("HumanoidRootPart") then
			still(hero) -- no root to hang the limbs on: keep the whole figure anchored
		end
		local hum = hero:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
			hum.RequiresNeck = false
			hum.BreakJointsOnDeath = false
		end
		blocker(m, "Solid", Vector3.new(6.2, 9, 6.2), frame * CFrame.new(0, 4.5, 0))
		claimFor(m, x - 4.3, x + 4.3, z - 4.3, z + 4.3)
		m:SetAttribute("HeroId", h.Id)
		-- always streamed in, never a low-detail stand-in (from the walk they were drawn as grey arms-out figures:
		-- streamed out past the 64-stud minimum and shown as their imposters)
		m.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		m.LevelOfDetail = Enum.ModelLevelOfDetail.Disabled
	end
end

-- ---------------------------------------------------------------------------------- 8. the sacred tree
local TREE = template("HubDistricts.SacredTreeB")
do
	local m = group(root, "SacredTree")
	local scale = 1.35
	local tree = make(m, TREE, scale, C(0, 0.1, TREE_Z, 0))
	tree.Name = "Tree"
	tree:SetAttribute("Soft", true)
	-- its rope round the trunk (measured: radius about 6 at 9 studs up on the native mesh), paper zigzags in front
	local r, y = 6.4 * scale, 6.8 * scale
	local n = 18
	local rope = group(m, "Shimenawa")
	for i = 0, n - 1 do
		local a0, a1 = math.rad(i * 360 / n), math.rad((i + 1) * 360 / n)
		local sag0, sag1 = math.sin(a0 * 3) * 0.25, math.sin(a1 * 3) * 0.25
		rod(rope, "Rope", 0.9, Vector3.new(r * math.cos(a0), y + sag0, TREE_Z + r * math.sin(a0)), Vector3.new(r * math.cos(a1), y + sag1, TREE_Z + r * math.sin(a1)), PAL.STRAW, MAT.Fabric)
		local a = (a0 + a1) / 2
		if math.sin(a) > 0.2 then
			local p = Vector3.new((r + 0.5) * math.cos(a), y - 0.6, TREE_Z + (r + 0.5) * math.sin(a))
			for k = 0, 2 do
				local yy = p.Y - k * 0.6
				local dx = if k % 2 == 0 then 0.1 else -0.1
				part(rope, "Shide", Vector3.new(0.4, 0.6, 0.04), C(p.X + dx, yy, p.Z) * CFrame.Angles(0, math.pi / 2 - a, 0), PAL.PAPER, MAT.Fabric)
			end
		end
	end
	-- a low red fence in an arc before it (the back wall closes the ring)
	local fr = 12.5
	local prev: Vector3? = nil
	for deg = 15, 165, 15 do
		local a = math.rad(deg)
		local p = Vector3.new(fr * math.cos(a), 0.15, TREE_Z + fr * math.sin(a))
		solid(box(m, "FencePost", p.X - 0.22, p.X + 0.22, 0.15, 2.4, p.Z - 0.22, p.Z + 0.22, PAL.VERMILION, MAT.Wood))
		box(m, "FenceCap", p.X - 0.3, p.X + 0.3, 2.4, 2.62, p.Z - 0.3, p.Z + 0.3, PAL.LACQUER)
		if prev then
			for _, yy in { 0.9, 2.0 } do
				beam(m, "FenceRail", 0.18, 0.26, (prev :: Vector3) + Vector3.new(0, yy, 0), p + Vector3.new(0, yy, 0), PAL.VERMILION, MAT.Wood)
			end
		end
		prev = p
	end
	blocker(m, "TrunkSolid", Vector3.new(18, 24, 10), C(0, 12, TREE_Z + 2))
	claimFor(m, -fr - 0.5, fr + 0.5, TREE_Z - 1, TREE_Z + fr + 0.5)
end

-- cedars (zone 2's) in the back corners, so the bare back wall is not the backdrop beside the hall; clear of
-- the wall's face (lobby_wall.luau's clash check)
do
	local CEDAR = template("Zone02_DemonSlayer.Cedar")
	local m = group(root, "Cedars")
	for _, s in { -1, 1 } do
		local c = place(m, CEDAR, 1.5, if s < 0 then 0 else 90, s * 34, -68.5, { name = "Cedar", y = 0.1, soft = 8 })
		if c then
			c:SetAttribute("Soft", true)
		end
	end
end

-- ---------------------------------------------------------------------------------- 9. the precinct's side fences
for _, s in { -1, 1 } do
	local m = group(root, if s < 0 then "FenceWest" else "FenceEast")
	local x = s * 45.6
	local z = -6
	while z > -81.5 do
		local z1 = math.max(z - 3.5, -81.5)
		solid(box(m, "Post", x - 0.25, x + 0.25, 0.15, 3.0, z - 0.25, z + 0.25, PAL.CEDAR_DARK, MAT.Wood))
		box(m, "PostCap", x - 0.32, x + 0.32, 3.0, 3.2, z - 0.32, z + 0.32, PAL.LACQUER)
		for _, yy in { 1.1, 2.5 } do
			box(m, "Rail", x - 0.12, x + 0.12, yy - 0.12, yy + 0.12, z1, z, PAL.CEDAR, MAT.Wood)
		end
		z = z1
	end
	solid(box(m, "Post", x - 0.25, x + 0.25, 0.15, 3.0, -81.75, -81.25, PAL.CEDAR_DARK, MAT.Wood))
end

-- ---------------------------------------------------------------------------------- 10. in place, stamped, reported
root.Parent = hub
stamp(root)
return archiveNote .. "\n" .. report(root) .. string.format("\nlights placed by the builder: %d; tag offset (%.1f, %.1f, %.1f) from the anchor", lights, tagOffset.X, tagOffset.Y, tagOffset.Z)
