-- LIB: hub_lib
-- district_rewards.luau - Studio EDIT mode, safe to run again: the Rewards (design/plan/15-hub-districts-v2.md, 5.3).
-- Run: python tools/studio/hub/run_hub.py build rewards
--
-- Owner (2026-11-28): the daily chest, the gifts and the hero index were cartoony props, badly placed, with lame tags.
-- Now a KURA, the thick-walled white storehouse where merchants kept their treasure, against the back of the deck:
-- a granite plinth, a base of dark tiles in white namako joints, white plaster walls, a timber band, a clay-tile gable
-- roof with dark ridge-end tiles, barred high windows; its heavy doors stand open at 45 degrees onto a warm, lit
-- treasure room behind a gold noren (宝蔵), a 宝蔵 / REWARDS board over the door. The rewards are laid out before it:
--   * DAILY: a granite path through white gravel to a two-step dais with the coin chest (senryobako) and gold koban
--     spilled round it; a sparkle over it only while the daily reward is READY (client: HubAmbienceController)
--   * GIFTS: a festival lottery stall (fukubiki), turned toward the path: a red-and-white (kohaku) curtain, the garapon
--     drum on its stand on the counter (it turns when the player claims a gift: client), furoshiki-wrapped prizes on
--     the shelves, a lucky cat
--   * INDEX: an ema wall, turned toward the path: 17 wooden plaques under a small gable, one per zone, each with the
--     zone's picture (client: WorldUiController paints them: a gold tassel when claimed, a glow when claimable, dim
--     when not yet complete)
-- The anchors Hub.DailyChest / GiftBox / IndexBoard are MOVED onto the chest, the drum and the wall (their prompts
-- untouched); their tags share one height (TagY). The old gateway, chest altar, index shrine, star balls, gift stack,
-- lantern string and HubV2.RewardsStage(+Rim) are archived ONCE in MapArchive.HubDistricts_v2.Rewards (never delete).
--
-- FRAME: the RewardsDeck's top centre; +z is the plaza; the deck is 84 x 44; the back wall's inner face is 34 behind.

local hub, hubV2 = workspace.Map.Hub, workspace.Map.HubV2
local Config = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig:Clone())
local Icons = require(game:GetService("ReplicatedStorage").Shared.Config.Icons:Clone())
local district = hub.Districts:FindFirstChild("Rewards") :: Folder
assert(district, "no Hub.Districts.Rewards (lobby_wall.luau needs it)")
local deck = hubV2:FindFirstChild("RewardsDeck") :: BasePart
assert(deck, "no HubV2.RewardsDeck")
origin(CFrame.new(deck.Position.X, deck.Position.Y + deck.Size.Y / 2, deck.Position.Z))
local DECK_X, DECK_Z = deck.Size.X / 2, deck.Size.Z / 2 -- 42, 22

-- StationTag v2 stands ON its TagY (its pointer's tip): the tip just clears what the station is, so the tag marks
-- it and stays in a near player's view (one shared height put the near tags off the top of the screen)
local TAG_CLEAR = 1.6
local GRAVEL_Y = 0.12
local PATH_Y = 0.26
local KURA_Z = -17.5 -- the kura's middle: its back 2 past the deck's back edge, its roof clear of the lobby wall's back keep (x 106..134 from z -77)
local KURA_W, KURA_D = 26, 13 -- a real kura is about 4.5 players tall: it must hold its own against the 44-stud lobby wall
local DOOR_W, DOOR_H = 8, 10
local PLINTH_Y = 0.8
local WALL_TOP = 19
local DAIS = Vector3.new(0, 0, -2)
local STALL = { x = -26, z = 4, yaw = 20 }
local EMA = { x = 26, z = 4, yaw = -20 }
local GOLD_CLOTH = C3("E9B23A") -- the district's accent (cloth and tags only)

-- ---------------------------------------------------------------------------------- 1. archive once
local oldPieces = district:GetChildren()
table.insert(oldPieces, hubV2:FindFirstChild("RewardsStage"))
table.insert(oldPieces, hubV2:FindFirstChild("RewardsStageRim"))
local archiveNote = archiveOnce(
	"Rewards",
	oldPieces,
	"The Rewards district (plaza_districts.luau: gateway, chest altar with its beam and coins, gift stack, index shrine, star balls, lantern string) and HubV2.RewardsStage(+Rim), before district_rewards.luau (2026-11-28)."
)
for _, c in district:GetChildren() do
	c:Destroy() -- this builder's last build: rebuilt from scratch
end
local root = Instance.new("Folder")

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
local function blocker(parent: Instance, name: string, size: Vector3, cf: CFrame)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Transparency = 1
	p.Anchored = true
	p.CanCollide = true
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p:SetAttribute("SightOk", true)
	p.Parent = parent
	return p
end
local function texture(p: BasePart, faces: { Enum.NormalId }, id: string, tile: number)
	for _, f in faces do
		local t = Instance.new("Texture")
		t.Face = f
		t.Texture = id
		t.StudsPerTileU = tile
		t.StudsPerTileV = tile
		t.Parent = p
	end
end
local lights = 0
-- a station's own object (the chest, the drum and its axle) stands round its anchor: the audit's sight rays to the
-- anchor pass through it, and the prompts do not need line of sight
local function sightOk(inst: Instance)
	if inst:IsA("BasePart") then
		inst:SetAttribute("SightOk", true)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			d:SetAttribute("SightOk", true)
		end
	end
end

-- nothing stands on the path
reserve(-3.4, 3.4, DAIS.Z + 5.2, DECK_Z, "the path")

-- ---------------------------------------------------------------------------------- 2. the ground
local ground = group(root, "Ground")
floor(box(ground, "Gravel", -DECK_X + 0.5, DECK_X - 0.5, -0.4, GRAVEL_Y, -DECK_Z, DECK_Z - 0.5, PAL.GRAVEL, MAT.Pebble))
for _, e in {
	{ -DECK_X, -3.4, DECK_Z - 0.5, DECK_Z },
	{ 3.4, DECK_X, DECK_Z - 0.5, DECK_Z },
	{ -DECK_X, -DECK_X + 0.5, -DECK_Z, DECK_Z },
	{ DECK_X - 0.5, DECK_X, -DECK_Z, DECK_Z },
} do
	floor(box(ground, "Kerb", e[1], e[2], -0.4, 0.3, e[3], e[4], PAL.GRANITE_DARK, MAT.Granite))
end
-- the path: granite slabs in two tones, kerbed, from the deck's front to the dais and on to the kura's step
local function pathRun(z1: number, z0: number)
	floor(box(ground, "PathBed", -3.4, 3.4, -0.4, PATH_Y - 0.12, z0, z1, PAL.GRANITE_DARK, MAT.Slate))
	local z, row = z1, 0
	while z > z0 + 0.01 do
		local zz = math.max(z - 2.4, z0)
		local tone = if row % 2 == 0 then PAL.GRANITE_LIGHT else PAL.GRANITE
		floor(box(ground, "PathSlab", -2.95, 2.95, PATH_Y - 0.12, PATH_Y, zz + 0.05, z - 0.05, tone, MAT.Granite))
		z = zz
		row += 1
	end
	for _, s in { -1, 1 } do
		floor(box(ground, "PathKerb", s * 2.95, s * 3.4, -0.4, PATH_Y + 0.08, z0, z1, PAL.GRANITE_DARK, MAT.Granite))
	end
end
pathRun(DECK_Z, DAIS.Z + 5.2)
pathRun(DAIS.Z - 5.2, KURA_Z + KURA_D / 2 + 3.2)

-- ---------------------------------------------------------------------------------- 3. the kura
local kura = group(root, "Kura")
do
	local x0, x1 = -KURA_W / 2, KURA_W / 2
	local zb, zf = KURA_Z - KURA_D / 2, KURA_Z + KURA_D / 2 -- back, front
	local dx = DOOR_W / 2
	local NAMAKO = HUB_TEX.HubNamako or ""
	-- the plinth and the step to the door
	solid(box(kura, "Plinth", x0 - 1, x1 + 1, -2, PLINTH_Y, zb - 1, zf + 1, PAL.GRANITE, MAT.Granite)):SetAttribute("Floor", true)
	floor(box(kura, "DoorStep", -dx - 1, dx + 1, -0.6, PLINTH_Y - 0.4, zf + 1, zf + 3, PAL.GRANITE_LIGHT, MAT.Granite))
	-- the tiled base (namako), proud of the plaster, split round the door
	local BASE_TOP = 5
	local function baseBox(name: string, a0: number, a1: number, b0: number, b1: number, faces: { Enum.NormalId })
		local p = box(kura, name, a0, a1, PLINTH_Y, BASE_TOP, b0, b1, C3("3A3D46"), MAT.Slate)
		texture(p, faces, NAMAKO, 3)
		return p
	end
	baseBox("NamakoBack", x0 - 0.3, x1 + 0.3, zb - 0.3, zb + 0.6, { Enum.NormalId.Front })
	baseBox("NamakoLeft", x0 - 0.3, x0 + 0.6, zb - 0.3, zf + 0.3, { Enum.NormalId.Left })
	baseBox("NamakoRight", x1 - 0.6, x1 + 0.3, zb - 0.3, zf + 0.3, { Enum.NormalId.Right })
	baseBox("NamakoFrontL", x0 - 0.3, -dx - 0.8, zf - 0.6, zf + 0.3, { Enum.NormalId.Back })
	baseBox("NamakoFrontR", dx + 0.8, x1 + 0.3, zf - 0.6, zf + 0.3, { Enum.NormalId.Back })
	-- the plaster lip over the tiled base: strips along the walls, open at the door (one slab across the footprint
	-- showed through the doorway as a bar)
	local function cap(a0: number, a1: number, b0: number, b1: number)
		box(kura, "BaseCap", a0, a1, BASE_TOP - 0.05, BASE_TOP + 0.3, b0, b1, PAL.PLASTER, MAT.Plaster)
	end
	cap(x0 - 0.45, x1 + 0.45, zb - 0.45, zb + 0.75)
	cap(x0 - 0.45, x0 + 0.75, zb - 0.45, zf + 0.45)
	cap(x1 - 0.75, x1 + 0.45, zb - 0.45, zf + 0.45)
	cap(x0 - 0.45, -dx - 0.8, zf - 0.75, zf + 0.45)
	cap(dx + 0.8, x1 + 0.45, zf - 0.75, zf + 0.45)
	-- the plaster walls (the front split round the door), a dark timber band under the eaves
	box(kura, "WallBack", x0, x1, BASE_TOP, WALL_TOP, zb, zb + 0.6, PAL.PLASTER, MAT.Plaster)
	box(kura, "WallLeft", x0, x0 + 0.6, BASE_TOP, WALL_TOP, zb, zf, PAL.PLASTER, MAT.Plaster)
	box(kura, "WallRight", x1 - 0.6, x1, BASE_TOP, WALL_TOP, zb, zf, PAL.PLASTER, MAT.Plaster)
	box(kura, "WallFrontL", x0, -dx - 0.8, BASE_TOP, WALL_TOP, zf - 0.6, zf, PAL.PLASTER, MAT.Plaster)
	box(kura, "WallFrontR", dx + 0.8, x1, BASE_TOP, WALL_TOP, zf - 0.6, zf, PAL.PLASTER, MAT.Plaster)
	box(kura, "WallFrontTop", -dx - 0.8, dx + 0.8, PLINTH_Y + DOOR_H + 0.8, WALL_TOP, zf - 0.6, zf, PAL.PLASTER, MAT.Plaster)
	box(kura, "TimberBand", x0 - 0.2, x1 + 0.2, WALL_TOP, WALL_TOP + 0.9, zb - 0.2, zf + 0.2, PAL.CEDAR_DARK, MAT.Wood)
	-- the door's heavy frame (black lacquer and iron) and its two thick leaves standing open at 45 degrees
	for _, s in { -1, 1 } do
		box(kura, "DoorJamb", s * dx, s * (dx + 0.8), PLINTH_Y, PLINTH_Y + DOOR_H + 0.8, zf - 0.7, zf + 0.15, PAL.LACQUER, MAT.Wood)
	end
	box(kura, "DoorLintel", -dx - 0.8, dx + 0.8, PLINTH_Y + DOOR_H, PLINTH_Y + DOOR_H + 0.8, zf - 0.7, zf + 0.15, PAL.LACQUER, MAT.Wood)
	for _, s in { -1, 1 } do
		local leaf = group(kura, "DoorLeaf")
		local hinge = Vector3.new(s * (dx + 0.8), 0, zf + 0.15)
		local th = math.rad(110)
		-- closed, the leaf runs from its hinge toward the door's middle; it stands swung out by 110 degrees
		local dir = Vector3.new(-s * math.cos(th), 0, math.sin(th))
		local mid = hinge + dir * (dx / 2 + 0.4)
		local cf = CFrame.lookAt(W(mid.X, PLINTH_Y + DOOR_H / 2, mid.Z), W(mid.X + dir.X, PLINTH_Y + DOOR_H / 2, mid.Z + dir.Z))
			* CFrame.Angles(0, math.rad(90), 0)
		part(leaf, "Leaf", Vector3.new(dx + 0.8, DOOR_H, 0.9), cf, PAL.PLASTER, MAT.Plaster)
		-- the stepped edge and the iron straps on its outer face, a ring handle
		-- the leaf's local x runs from the hinge (-) to its free end (+); iron straps and a ring handle on both faces
		for _, face in { -1, 1 } do
			for _, y in { -3.2, 0, 3.2 } do
				part(leaf, "Strap", Vector3.new(dx + 0.85, 0.35, 0.1), cf * CFrame.new(0, y, face * 0.5), C3("2A2A2E"), MAT.Metal)
			end
			part(leaf, "Ring", Vector3.new(0.18, 0.9, 0.9), cf * CFrame.new(dx / 2 - 0.9, -0.5, face * 0.6) * CFrame.Angles(0, math.rad(90), 0), C3("2A2A2E"), MAT.Metal, Enum.PartType.Cylinder)
		end
		part(leaf, "Edge", Vector3.new(0.5, DOOR_H, 1.1), cf * CFrame.new(dx / 2 + 0.1, 0, 0), PAL.CEDAR_DARK, MAT.Wood)
		leaf:SetAttribute("SightOk", true)
	end
	-- the gold noren in the doorway (宝 蔵), the board over the door
	for i, glyph in { "宝", "蔵" } do
		local xa = if i == 1 then -dx + 0.1 else 0.05
		local panel = box(kura, "Noren", xa, xa + dx - 0.15, PLINTH_Y + DOOR_H - 2.7, PLINTH_Y + DOOR_H - 0.05, zf - 0.35, zf - 0.25, GOLD_CLOTH, MAT.Fabric)
		panel.CastShadow = false
		words(panel, Enum.NormalId.Back, glyph, PAL.PAPER, Enum.Font.Antique, 0.6)
	end
	local KB = PLINTH_Y + DOOR_H + 1.2 -- the board's foot
	box(kura, "Kanban", -4.4, 4.4, KB, KB + 2.8, zf + 0.15, zf + 0.45, PAL.LACQUER, MAT.Wood)
	box(kura, "KanbanFrame", -4.65, 4.65, KB - 0.25, KB + 3.05, zf + 0.05, zf + 0.15, PAL.GOLD, MAT.Metal)
	local kanji = part(kura, "KanbanText", Vector3.new(8, 1.75, 0.05), C(0, KB + 1.85, zf + 0.48), PAL.LACQUER)
	kanji.Transparency = 1
	words(kanji, Enum.NormalId.Back, "宝 蔵", PAL.GOLD, Enum.Font.Antique, 0.6)
	local latin = part(kura, "KanbanLatin", Vector3.new(6, 0.7, 0.05), C(0, KB + 0.55, zf + 0.48), PAL.LACQUER)
	latin.Transparency = 1
	words(latin, Enum.NormalId.Back, "REWARDS", PAL.GOLD, Enum.Font.GothamBold, 0.6)
	-- small barred windows high in the front and the sides, with their heavy plaster shutters
	-- yaw 0 faces +z (the front), -90 faces -x, 90 faces +x; (cx, cz) is the point on the wall's outer face
	local function window(cx: number, cz: number, yaw: number)
		local w, h, y = 2.6, 2.2, WALL_TOP - 3
		local m = group(kura, "Window")
		local base = C(cx, y, cz, yaw)
		part(m, "Opening", Vector3.new(w, h, 0.1), base * CFrame.new(0, 0, 0.05), C3("1C1A1E"), MAT.Wood)
		for k = -1, 1 do
			part(m, "Bar", Vector3.new(0.16, h, 0.16), base * CFrame.new(k * 0.6, 0, 0.25), C3("2A2A2E"), MAT.Metal)
		end
		for _, e in { -1, 1 } do
			part(m, "Frame", Vector3.new(w + 0.8, 0.4, 0.5), base * CFrame.new(0, e * (h / 2 + 0.2), 0.25), PAL.PLASTER, MAT.Plaster)
			part(m, "Frame", Vector3.new(0.4, h, 0.5), base * CFrame.new(e * (w / 2 + 0.2), 0, 0.25), PAL.PLASTER, MAT.Plaster)
		end
		part(m, "Hood", Vector3.new(w + 1.4, 0.35, 0.9), base * CFrame.new(0, h / 2 + 0.6, 0.45), PAL.ROOF, MAT.Slate)
	end
	window(-8, zf, 0)
	window(8, zf, 0)
	window(x0, KURA_Z, -90)
	window(x1, KURA_Z, 90)
	-- the gable ends and the clay-tile roof (ridge along the kura), dark ridge-end tiles with a gold crest
	local RISE = 7
	local ROOF_DEPTH = KURA_D + 5
	local atWall = WALL_TOP + 0.7 + RISE * (1 - (KURA_D / 2) / (ROOF_DEPTH / 2)) -- the roof's underside over the walls
	for _, gx in { x0 + 0.3, x1 - 0.3 } do
		box(kura, "GableBand", gx - 0.3, gx + 0.3, WALL_TOP + 0.9, atWall, zb, zf, PAL.PLASTER, MAT.Plaster)
		gableEnd(kura, "Gable", gx, zb, zf, atWall, WALL_TOP + 0.7 + RISE - 0.05, 0.6, PAL.PLASTER, MAT.Plaster)
	end
	gable(kura, "Roof", { cx = 0, cz = KURA_Z, eave = WALL_TOP + 0.7, len = KURA_W + 4, depth = ROOF_DEPTH, rise = RISE, thick = 0.7, color = PAL.ROOF, material = MAT.ClayRoofTiles, barge = PAL.CEDAR_DARK })
	local ridgeY = WALL_TOP + 0.7 + RISE + 0.7 * 0.6
	for _, s in { -1, 1 } do
		box(kura, "Onigawara", s * (KURA_W / 2 + 1.2), s * (KURA_W / 2 + 2.6), ridgeY - 0.6, ridgeY + 1.6, KURA_Z - 0.9, KURA_Z + 0.9, C3("2E3036"), MAT.Slate)
		-- a gold disc on the ridge-end tile's outer face (a cylinder's axis is its x: it faces out along x)
		part(kura, "OniCrest", Vector3.new(0.1, 0.9, 0.9), C(s * (KURA_W / 2 + 2.65), ridgeY + 0.5, KURA_Z), PAL.GOLD, MAT.Metal, Enum.PartType.Cylinder)
	end
	-- inside: a warm treasure room seen through the door: a plank floor, a dark back, gold koban heaps, iron-bound chests
	box(kura, "InnerFloor", x0 + 0.6, x1 - 0.6, PLINTH_Y, PLINTH_Y + 0.1, zb + 0.6, zf - 0.6, PAL.CEDAR, MAT.WoodPlanks)
	box(kura, "InnerBack", x0 + 0.6, x1 - 0.6, PLINTH_Y, WALL_TOP, zb + 0.6, zb + 0.75, PAL.CEDAR_DARK, MAT.WoodPlanks)
	box(kura, "InnerCeiling", x0 + 0.6, x1 - 0.6, WALL_TOP - 0.2, WALL_TOP, zb + 0.6, zf - 0.6, PAL.CEDAR_DARK, MAT.Wood)
	local rng = Random.new(51)
	for _, heap in { { -2.2, zb + 2.7, 1.6 }, { 2.6, zb + 3.6, 1.2 }, { 0.2, zb + 2.3, 1.0 } } do
		local hx, hz, r = heap[1], heap[2], heap[3]
		part(kura, "GoldHeap", Vector3.new(2 * r, r, 2 * r), C(hx, PLINTH_Y + r * 0.35, hz), PAL.GOLD, MAT.Metal, Enum.PartType.Ball).Reflectance = 0.2
		for _ = 1, 5 do
			local a = rng:NextNumber(0, math.pi * 2)
			local cx, cz = hx + math.cos(a) * r * 1.1, hz + math.sin(a) * r * 0.9
			part(kura, "Koban", Vector3.new(0.08, 0.55, 0.85), C(cx, PLINTH_Y + 0.15, cz) * CFrame.Angles(0, a, math.rad(90 + rng:NextNumber(-12, 12))), PAL.GOLD, MAT.Metal, Enum.PartType.Cylinder)
		end
	end
	for _, c in { { -6.5, zb + 2.3 }, { 6.8, zb + 2.3 }, { 6.8, zb + 2.3, 1 } } do
		local y = PLINTH_Y + 1.0 + (c[3] or 0) * 2.0
		box(kura, "Chest", c[1] - 1.6, c[1] + 1.6, y - 1.0, y + 1.0, c[2] - 1.1, c[2] + 1.1, C3("4A2E22"), MAT.Wood)
		for _, ox in { -1.0, 1.0 } do
			box(kura, "ChestBand", c[1] + ox - 0.15, c[1] + ox + 0.15, y - 1.02, y + 1.02, c[2] - 1.12, c[2] + 1.12, C3("2A2A2E"), MAT.Metal)
		end
	end
	local glow = part(kura, "TreasureLight", Vector3.new(0.4, 0.4, 0.4), C(0, 7, KURA_Z - 1), PAL.GOLD)
	glow.Transparency = 1
	light(glow, 14, 1.6, C3("FFC870"))
	lights += 1
	-- what stops players: the walls (the door stays open to the step; the room is for looking into)
	blocker(kura, "KuraSolid", Vector3.new(KURA_W, WALL_TOP, KURA_D), C(0, WALL_TOP / 2 + PLINTH_Y, KURA_Z))
	claimFor(kura, x0 - 3, x1 + 3, zb - 3, zf + 3.2)
	kura:SetAttribute("SunkOk", 1.6) -- the plinth goes 1.4 into the ground behind the deck (the ground falls away there)
end
-- stone lanterns at the kura's front corners
do
	local LANTERN = template("HubDistricts.KasugaLantern") -- the Sanctuary's, generated (the Kit's read blocky here)
	local m = group(root, "Lanterns")
	for _, s in { -1, 1 } do
		local lz = KURA_Z + KURA_D / 2 + 4.5
		local lantern = place(m, LANTERN, 1.55, 180, s * 18.6, lz, { name = "KasugaLantern", y = GRAVEL_Y })
		if lantern then
			-- a lit firebox, as at the Sanctuary, and a body to bump into
			local h = (LANTERN:GetAttribute("TrueSize") :: Vector3).Y * 1.55
			local glow = part(lantern, "FireBox", Vector3.new(0.9, 0.9, 0.9), C(s * 18.6, GRAVEL_Y + h * 0.63, lz), C3("FF8A2A"), MAT.Neon)
			glow.CastShadow = false
			light(glow, 12, 1.4)
			lights += 1
			blocker(lantern, "Solid", Vector3.new(2.4, h, 2.4), C(s * 18.6, GRAVEL_Y + h / 2, lz))
		end
	end
end

-- ---------------------------------------------------------------------------------- 4. the daily: the coin chest on its dais
local daily = group(root, "DailyDais")
local CHEST = template("HubDistricts.CoinChest")
local chestTop = 0
do
	local d1 = part(daily, "Step", Vector3.new(0.6, 10, 10), C(DAIS.X, GRAVEL_Y + 0.3, DAIS.Z) * CFrame.Angles(0, 0, math.rad(90)), PAL.GRANITE, MAT.Granite, Enum.PartType.Cylinder)
	floor(d1)
	local d2 = part(daily, "StepTop", Vector3.new(0.6, 7.4, 7.4), C(DAIS.X, GRAVEL_Y + 0.9, DAIS.Z) * CFrame.Angles(0, 0, math.rad(90)), PAL.GRANITE_LIGHT, MAT.Granite, Enum.PartType.Cylinder)
	floor(d2)
	part(daily, "Rim", Vector3.new(0.1, 7.6, 7.6), C(DAIS.X, GRAVEL_Y + 1.2, DAIS.Z) * CFrame.Angles(0, 0, math.rad(90)), PAL.BRONZE, MAT.Metal, Enum.PartType.Cylinder).CastShadow = false
	local top = GRAVEL_Y + 1.2
	local ts = CHEST:GetAttribute("TrueSize") :: Vector3
	local scale = 4.6 / math.max(ts.X, ts.Z)
	local chest = make(daily, CHEST, scale, C(DAIS.X, top, DAIS.Z, 180))
	chest.Name = "Chest"
	sightOk(chest)
	chestTop = top + ts.Y * scale
	blocker(daily, "ChestSolid", Vector3.new(ts.X * scale, ts.Y * scale, ts.Z * scale), C(DAIS.X, top + ts.Y * scale / 2, DAIS.Z))
	-- gold koban spilled round it on the dais
	local rng = Random.new(77)
	for _ = 1, 14 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(2.9, 3.5)
		local cx, cz = DAIS.X + math.cos(a) * r, DAIS.Z + math.sin(a) * r
		part(daily, "Koban", Vector3.new(0.08, 0.55, 0.85), C(cx, top + 0.05, cz) * CFrame.Angles(0, a, math.rad(90 + rng:NextNumber(-8, 8))), PAL.GOLD, MAT.Metal, Enum.PartType.Cylinder).CastShadow = false
	end
	-- the READY sparkle (HubAmbienceController switches it on while the daily reward can be claimed)
	local src = part(daily, "ReadySparkle", Vector3.new(4, 0.2, 3), C(DAIS.X, chestTop + 0.6, DAIS.Z), PAL.GOLD)
	src.Transparency = 1
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparkle"
	e.Texture = "rbxassetid://94808119226235" -- lib__sprites__stars__star_cel_01
	e.Color = ColorSequence.new(C3("FFE7A0"), C3("FFC93C"))
	e.LightEmission = 0.5
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.2, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Lifetime = NumberRange.new(1.2, 2)
	e.Rate = 7
	e.Speed = NumberRange.new(0.6, 1.4)
	e.SpreadAngle = Vector2.new(40, 40)
	e.EmissionDirection = Enum.NormalId.Top
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-60, 60)
	e.Enabled = false
	e.Parent = src
	daily:SetAttribute("HubAmbience", "daily")
	claimFor(daily, DAIS.X - 5, DAIS.X + 5, DAIS.Z - 5, DAIS.Z + 5)
	local anchor = hub:FindFirstChild("DailyChest") :: BasePart
	assert(anchor, "no Hub.DailyChest")
	anchor.CFrame = CFrame.new(W(DAIS.X, top + (chestTop - top) / 2, DAIS.Z)) * anchor.CFrame.Rotation
	-- the daily's tag stands over the kura's door board, on the white plaster (over the chest it sat on the dark board
	-- and the player's head hid it): the board's top is PLINTH_Y + DOOR_H + 4.25 in the frame
	anchor:SetAttribute("TagY", PLINTH_Y + DOOR_H + 4.25 + 0.4 - (top + (chestTop - top) / 2))
	anchor:SetAttribute("TagOffset", nil)
	stampOne(anchor)
end

-- ---------------------------------------------------------------------------------- 5. the gifts: the lottery stall
local DRUM = template("HubDistricts.Garapon")
local CAT = template("HubDistricts.LuckyCat")
do
	local m = group(root, "LotteryStall")
	-- the stall's own frame: +z its front (toward the path), turned STALL.yaw
	local frame = C(STALL.x, 0, STALL.z, STALL.yaw)
	local function at(x: number, y: number, z: number): CFrame
		return frame * CFrame.new(x, y, z)
	end
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
		return part(m, name, size, cf, color, material)
	end
	local W2, D2, EAVE = 7, 3.5, 8.6
	floor(piece("Floor", Vector3.new(2 * W2 + 0.6, 0.4, 2 * D2 + 0.6), at(0, GRAVEL_Y + 0.2, 0), PAL.CEDAR_DARK, MAT.WoodPlanks))
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			solid(piece("Post", Vector3.new(0.5, EAVE - 0.3, 0.5), at(sx * (W2 - 0.25), GRAVEL_Y + 0.4 + (EAVE - 0.7) / 2, sz * (D2 - 0.25)), PAL.CEDAR, MAT.Wood))
		end
	end
	piece("FrontBeam", Vector3.new(2 * W2 + 0.4, 0.5, 0.5), at(0, EAVE - 0.25, D2 - 0.25), PAL.CEDAR_DARK, MAT.Wood)
	piece("BackBeam", Vector3.new(2 * W2 + 0.4, 0.5, 0.5), at(0, EAVE - 0.25, -D2 + 0.25), PAL.CEDAR_DARK, MAT.Wood)
	-- the counter along the front, a back wall with two shelves of prizes
	solid(piece("Counter", Vector3.new(2 * W2 - 0.6, 3.0, 1.4), at(0, GRAVEL_Y + 0.4 + 1.5, D2 - 1.0), PAL.CEDAR, MAT.WoodPlanks))
	piece("CounterTop", Vector3.new(2 * W2 - 0.2, 0.2, 1.8), at(0, GRAVEL_Y + 3.5, D2 - 1.0), PAL.CEDAR_DARK, MAT.Wood)
	piece("CounterCloth", Vector3.new(2 * W2 - 0.7, 1.6, 0.05), at(0, GRAVEL_Y + 2.3, D2 - 0.27), C3("C7352B"), MAT.Fabric)
	local fuku = piece("CounterSign", Vector3.new(3.2, 1.2, 0.05), at(0, GRAVEL_Y + 2.3, D2 - 0.23), C3("C7352B"), MAT.Fabric)
	fuku.Transparency = 1
	words(fuku, Enum.NormalId.Back, "福 引", PAL.PAPER, Enum.Font.Antique, 0.6)
	piece("BackWall", Vector3.new(2 * W2 - 0.4, EAVE - 0.8, 0.3), at(0, GRAVEL_Y + 0.4 + (EAVE - 0.8) / 2, -D2 + 0.4), PAL.CEDAR_LIGHT, MAT.WoodPlanks)
	local FUROSHIKI = { C3("2E6FB8"), C3("C7352B"), C3("3E9A5A"), C3("8E5BFF"), C3("E9B23A"), C3("D94F8A") }
	local rng = Random.new(91)
	for row, y in { 4.2, 5.9 } do
		piece("Shelf", Vector3.new(2 * W2 - 1, 0.25, 1.1), at(0, GRAVEL_Y + y, -D2 + 1.0), PAL.CEDAR_DARK, MAT.Wood)
		for i = 1, 6 do
			local x = -W2 + 1.6 + (i - 1) * 2.15 + (row - 1) * 0.5
			if x < W2 - 1.2 then
				local c = FUROSHIKI[rng:NextInteger(1, #FUROSHIKI)]
				local s = rng:NextNumber(0.8, 1.05)
				piece("Prize", Vector3.new(1.2 * s, 0.95 * s, 0.9 * s), at(x, GRAVEL_Y + y + 0.125 + 0.475 * s, -D2 + 1.0), c, MAT.Fabric)
				piece("Knot", Vector3.new(0.45 * s, 0.4 * s, 0.4 * s), at(x, GRAVEL_Y + y + 0.125 + 0.95 * s + 0.12, -D2 + 1.0), c:Lerp(Color3.new(1, 1, 1), 0.15), MAT.Fabric).Shape = Enum.PartType.Ball
			end
		end
	end
	-- the roof (a small gable, ridge along the stall), the kohaku curtain hung from the front beam
	local roof = gable(m, "Roof", { cx = 0, cz = 0, eave = EAVE, len = 2 * W2 + 2, depth = 2 * D2 + 2.4, rise = 1.8, thick = 0.45, color = PAL.ROOF, material = MAT.ClayRoofTiles, barge = PAL.CEDAR_DARK })
	roof:PivotTo(frame * ORIGIN:ToObjectSpace(roof:GetPivot()))
	for i = 0, 13 do
		local x = -W2 + 0.5 + i
		local stripe = piece("Kohaku", Vector3.new(1.0, 1.3, 0.05), at(x, EAVE - 1.05, D2 + 0.05), if i % 2 == 0 then C3("D33A2C") else PAL.PAPER, MAT.Fabric)
		stripe.CastShadow = false
	end
	-- the garapon on its stand on the counter: two uprights fitted to the drum's measured width, the axle, a crank;
	-- the drum turns about the axle (client)
	local DZ = D2 - 1.2 -- the drum's z: over the counter, clear of the curtain
	local dts = DRUM:GetAttribute("TrueSize") :: Vector3
	local dscale = 2.4 / math.max(dts.Y, dts.Z)
	local drumW = dts.X * dscale
	local drumY = GRAVEL_Y + 3.72 + 0.25 + 0.4 + 1.2 -- the base's top, a clearance, half the drum
	local standX = drumW / 2 + 0.35
	for _, sx in { -1, 1 } do
		piece("DrumStand", Vector3.new(0.3, drumY - (GRAVEL_Y + 3.72) + 0.4, 0.6), at(sx * standX, (GRAVEL_Y + 3.72 + drumY + 0.4) / 2, DZ), PAL.CEDAR_DARK, MAT.Wood)
	end
	piece("DrumBase", Vector3.new(2 * standX + 0.8, 0.25, 1.4), at(0, GRAVEL_Y + 3.845, DZ), PAL.CEDAR_DARK, MAT.Wood)
	sightOk(piece("Axle", Vector3.new(2 * standX + 0.9, 0.18, 0.18), at(0, drumY, DZ), PAL.BRONZE, MAT.Metal))
	piece("Crank", Vector3.new(0.18, 0.18, 1.0), at(standX + 0.45, drumY, DZ + 0.45), PAL.BRONZE, MAT.Metal)
	piece("CrankHandle", Vector3.new(0.22, 0.7, 0.22), at(standX + 0.45, drumY + 0.3, DZ + 0.95), C3("C7352B"), MAT.Wood)
	local drum = make(m, DRUM, dscale, at(0, drumY - dts.Y * dscale / 2, DZ))
	drum.Name = "Garapon"
	-- gold bosses where the axle enters the drum's two octagon faces (they turn with it)
	for _, sx in { -1, 1 } do
		local boss = part(drum, "Boss", Vector3.new(0.14, 0.55, 0.55), at(sx * (drumW / 2 + 0.05), drumY, DZ), PAL.GOLD, MAT.Metal, Enum.PartType.Cylinder)
		boss.CastShadow = false
	end
	drum:SetAttribute("Axle", at(0, drumY, DZ))
	sightOk(drum)
	-- the prize tray in front of the drum (where the ball rolls out), a few coloured balls in it
	piece("Tray", Vector3.new(1.6, 0.15, 0.9), at(0, GRAVEL_Y + 3.8, DZ + 1.15), PAL.CEDAR, MAT.Wood)
	for i, c in { C3("E9B23A"), C3("C7352B"), PAL.PAPER } do
		ball(m, "Ball", 0.32, 0, 0, 0, c, MAT.SmoothPlastic).CFrame = at(-0.4 + (i - 1) * 0.4, GRAVEL_Y + 4.03, DZ + 1.15)
	end
	m:SetAttribute("HubAmbience", "gifts")
	-- the lucky cat at the counter's end, facing the front
	local cts = CAT:GetAttribute("TrueSize") :: Vector3
	make(m, CAT, 2.2 / cts.Y, at(-W2 + 1.6, GRAVEL_Y + 3.72, D2 - 1.0) * CFrame.Angles(0, math.pi, 0)).Name = "LuckyCat"
	-- a lantern pair on the front posts (warm light at night and in the stall's shade)
	local lamp = piece("StallLight", Vector3.new(0.4, 0.4, 0.4), at(0, EAVE - 1.6, 0.5), PAL.GOLD)
	lamp.Transparency = 1
	light(lamp, 12, 0.9)
	lights += 1
	blocker(m, "StallSolid", Vector3.new(2 * W2, 4, 2 * D2), at(0, 2.2, 0))
	-- its claim: the box round the turned stall
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local p = L(at(sx * (W2 + 1), 0, sz * (D2 + 1.2)).Position)
			x0, x1, z0, z1 = math.min(x0, p.X), math.max(x1, p.X), math.min(z0, p.Z), math.max(z1, p.Z)
		end
	end
	claimFor(m, x0, x1, z0, z1)
	local anchor = hub:FindFirstChild("GiftBox") :: BasePart
	assert(anchor, "no Hub.GiftBox")
	anchor.CFrame = CFrame.new(at(0, drumY, DZ).Position) * anchor.CFrame.Rotation
	anchor:SetAttribute("TagY", EAVE + 1.8 + 0.7 + TAG_CLEAR - drumY) -- over the stall's ridge
	anchor:SetAttribute("TagOffset", nil)
	stampOne(anchor)
end

-- ---------------------------------------------------------------------------------- 6. the index: the ema wall
do
	local m = group(root, "EmaWall")
	local frame = C(EMA.x, 0, EMA.z, EMA.yaw)
	local function at(x: number, y: number, z: number): CFrame
		return frame * CFrame.new(x, y, z)
	end
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
		return part(m, name, size, cf, color, material)
	end
	local HALF, TOP = 9.6, 11.2
	floor(piece("Step", Vector3.new(2 * HALF + 1.6, 0.5, 3), at(0, GRAVEL_Y + 0.25, 0), PAL.GRANITE, MAT.Granite))
	for _, s in { -1, 1 } do
		solid(piece("Post", Vector3.new(0.8, TOP - 0.5, 0.8), at(s * HALF, GRAVEL_Y + 0.5 + (TOP - 0.5) / 2, -0.3), PAL.CEDAR_DARK, MAT.Wood))
		piece("PostFoot", Vector3.new(1.1, 0.7, 1.1), at(s * HALF, GRAVEL_Y + 0.85, -0.3), PAL.LACQUER, MAT.Metal)
	end
	piece("TopBeam", Vector3.new(2 * HALF + 1.4, 0.6, 0.8), at(0, TOP - 0.3, -0.3), PAL.CEDAR, MAT.Wood)
	local roof = gable(m, "Roof", { cx = 0, cz = 0, eave = TOP, len = 2 * HALF + 3, depth = 3.6, rise = 1.2, thick = 0.4, color = PAL.ROOF, material = MAT.ClayRoofTiles, barge = PAL.CEDAR_DARK })
	roof:PivotTo(frame * CFrame.new(0, 0, -0.3) * ORIGIN:ToObjectSpace(roof:GetPivot()))
	local title = piece("TitleBoard", Vector3.new(3.4, 0.9, 0.1), at(0, TOP - 0.3, 0.15), PAL.LACQUER, MAT.Wood)
	words(title, Enum.NormalId.Back, "絵 馬", PAL.GOLD, Enum.Font.Antique, 0.6)
	-- 17 plaques, one per zone, on two bars (9 above, 8 below)
	local plaques = Instance.new("Folder")
	plaques.Name = "Plaques"
	plaques.Parent = m
	local rows = { { y = 8.0, n = 9 }, { y = 4.6, n = 8 } }
	local index = 0
	for _, r in rows do
		piece("Bar", Vector3.new(2 * HALF - 0.6, 0.3, 0.3), at(0, r.y + 1.55, -0.3), PAL.CEDAR, MAT.Wood)
		local step = 2.05
		for k = 1, r.n do
			index += 1
			local zone = Config.Zones[index]
			if not zone then
				break
			end
			local x = (k - (r.n + 1) / 2) * step
			local p = group(plaques, "Plaque" .. index)
			p:SetAttribute("ZoneIndex", index)
			p:SetAttribute("ZoneId", zone.Id)
			local cf = at(x, r.y, 0)
			-- the glow behind it (claimable: the client shows it), the wooden plaque with a pointed top
			local glow = part(p, "Glow", Vector3.new(1.95, 1.75, 0.05), cf * CFrame.new(0, -0.05, -0.12), C3("FFB000"), MAT.Neon)
			glow.Transparency = 1
			glow.CastShadow = false
			local board = part(p, "Board", Vector3.new(1.75, 1.3, 0.12), cf * CFrame.new(0, -0.15, 0), PAL.CEDAR_LIGHT, MAT.Wood)
			for _, s in { -1, 1 } do
				wedge(p, "Peak", Vector3.new(0.12, 0.42, 0.875), cf * CFrame.new(s * 0.4375, 0.71, 0) * CFrame.Angles(0, math.rad(-s * 90), 0), PAL.CEDAR_LIGHT, MAT.Wood)
			end
			-- the zone's picture (the client sets it from Icons.ZoneBg_<id>) and its number
			local g = Instance.new("SurfaceGui")
			g.Name = "Face"
			g.Face = Enum.NormalId.Back
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 80
			g.LightInfluence = 0.3
			g.Parent = board
			local pic = Instance.new("ImageLabel")
			pic.Name = "Picture"
			pic.BackgroundColor3 = C3("1C1A1E")
			pic.BorderSizePixel = 0
			pic.Size = UDim2.new(1, -12, 1, -26)
			pic.Position = UDim2.fromOffset(6, 6)
			pic.ScaleType = Enum.ScaleType.Crop
			-- as a zone not yet complete looks (the client repaints it from the player's index)
			pic.Image = Icons["ZoneBg_" .. zone.Id] or ""
			pic.ImageColor3 = C3("6E6862")
			pic.Parent = g
			local num = Instance.new("TextLabel")
			num.Name = "Number"
			num.BackgroundTransparency = 1
			num.Size = UDim2.new(1, 0, 0, 18)
			num.Position = UDim2.new(0, 0, 1, -20)
			num.Font = Enum.Font.Antique
			num.TextScaled = true
			num.TextColor3 = PAL.INK
			num.Text = tostring(index)
			num.Parent = g
			-- the red cord to the bar and the gold tassel (claimed: the client shows it)
			part(p, "Cord", Vector3.new(0.06, 0.65, 0.06), cf * CFrame.new(0, 1.2, -0.15), C3("C7352B"), MAT.Fabric)
			local tassel = part(p, "Tassel", Vector3.new(0.22, 0.55, 0.22), cf * CFrame.new(0.7, -0.95, 0.08), PAL.GOLD, MAT.Fabric)
			tassel.Transparency = 1
			tassel.CastShadow = false
			p:SetAttribute("SightOk", true)
		end
	end
	m:SetAttribute("HubAmbience", "ema")
	blocker(m, "WallSolid", Vector3.new(2 * HALF + 1, TOP, 1.2), at(0, TOP / 2, -0.3))
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			local p = L(at(sx * (HALF + 1.6), 0, sz * 1.6).Position)
			x0, x1, z0, z1 = math.min(x0, p.X), math.max(x1, p.X), math.min(z0, p.Z), math.max(z1, p.Z)
		end
	end
	claimFor(m, x0, x1, z0, z1)
	local anchor = hub:FindFirstChild("IndexBoard") :: BasePart
	assert(anchor, "no Hub.IndexBoard")
	anchor.CFrame = CFrame.new(at(0, 6.4, 0.9).Position) * anchor.CFrame.Rotation
	anchor:SetAttribute("TagY", TOP + 1.2 + 0.6 + TAG_CLEAR - 6.4) -- over the rack's ridge
	anchor:SetAttribute("TagOffset", nil)
	stampOne(anchor)
end

-- ---------------------------------------------------------------------------------- 7. the entry: two nobori
-- red banners either side of the path's start, facing the plaza: 開運招福 ("good luck, fortune comes"), the words on
-- a shrine's lucky-charm banners (the Rankings' recipe: a pole, a rod, the cloth, the kanji down it)
do
	local m = group(root, "EntryNobori")
	local glyphs = {}
	for _, code in utf8.codes("開運招福") do
		table.insert(glyphs, utf8.char(code)) -- kanji are several bytes each: split by code point
	end
	for _, s in { -1, 1 } do
		local x, z = s * 6.5, DECK_Z - 3.5
		solid(part(m, "NoboriPole", Vector3.new(0.3, 12.2, 0.3), C(x, GRAVEL_Y + 6.1, z), PAL.CEDAR_DARK, MAT.Wood))
		part(m, "NoboriRod", Vector3.new(1.9, 0.18, 0.18), C(x + s * 0.8, GRAVEL_Y + 11.6, z), PAL.CEDAR_DARK, MAT.Wood)
		local banner = part(m, "Nobori", Vector3.new(1.7, 8.2, 0.06), C(x + s * 0.8, GRAVEL_Y + 7.4, z), C3("C7352B"), MAT.Fabric)
		banner.CastShadow = false
		for _, f in { Enum.NormalId.Front, Enum.NormalId.Back } do
			words(banner, f, table.concat(glyphs, "\n"), PAL.PAPER, Enum.Font.Antique, 0.6)
		end
		part(m, "NoboriFoot", Vector3.new(1.1, 0.5, 1.1), C(x, GRAVEL_Y + 0.25, z), PAL.GRANITE_DARK, MAT.Granite)
		claimFor(m, math.min(x - 0.6, x + s * 1.75), math.max(x + 0.6, x + s * 1.75), z - 0.6, z + 0.6)
	end
end

-- ---------------------------------------------------------------------------------- 8. in place, stamped, reported
for _, c in root:GetChildren() do
	c.Parent = district
end
root:Destroy()
stamp(district, tonumber(district:GetAttribute("ShiftX")))
return archiveNote .. "\n" .. report(district) .. string.format("\nlights placed by the builder: %d; chest top %.1f", lights, chestTop)
