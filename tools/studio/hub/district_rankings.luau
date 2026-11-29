-- LIB: hub_lib
-- district_rankings.luau - Studio EDIT mode, safe to run again: the Rankings (design/plan/15-hub-districts-v2.md,
-- section 5.2). Run: python tools/studio/hub/run_hub.py build rankings
--
-- Owner (2026-11-28): the boards were too high and their text unreadable; the podium, carpet, searchlights and torii
-- were lame. Edo towns posted notices on a kosatsu: a wooden board under a small tiled gable on two posts, on a stone
-- step; the sumo world's ranking list is the banzuke (番付). Now three kosatsu, each carrying one leaderboard (the
-- anchors Hub.BoardYen / BoardCaught / BoardRarest, MOVED and resized to 20 x 14, the landscape Leaderboard v2), stand
-- in a shallow arc round a viewing spot (a granite medallion with the 番付 crest), low enough to read without looking
-- up: the face 2 to 16 over the deck, its middle at 9. Each roof carries a gold-rimmed plinth: LeaderboardService
-- stands the board's #1 player there (anchor attribute StatueOffset), or the old trophy when there is none.
-- Granite flagstones in two tones on the deck, a gravel border and kerb, a bamboo fence and two nobori per board in
-- its colour behind, stone steles carved 番付 RANKINGS at the deck's front corners, stone lanterns at the arc's ends.
-- The old frames, roofs, crests, podium, carpet, searchlights, gateway and trophy and HubV2.RankingsStage(+Rim) are
-- archived ONCE in ServerStorage.MapArchive.HubDistricts_v2.Rankings (never delete); the deck and its rim stay.
--
-- FRAME: the RankingsDeck's top centre; +z is the plaza. The plan's arc (r 28 round the spot) has the side boards at
-- +-55 degrees, not +-50: at 50 their 24-wide roofs crossed the middle board's by about 0.2 studs.

local hub, hubV2 = workspace.Map.Hub, workspace.Map.HubV2
local district = hub.Districts:FindFirstChild("Rankings") :: Folder
assert(district, "no Hub.Districts.Rankings (lobby_wall.luau needs it)")
local deck = hubV2:FindFirstChild("RankingsDeck") :: BasePart
assert(deck, "no HubV2.RankingsDeck")
origin(CFrame.new(deck.Position.X, deck.Position.Y + deck.Size.Y / 2, deck.Position.Z))
local DECK_X, DECK_Z = deck.Size.X / 2, deck.Size.Z / 2 -- 42, 22

local PAVE_Y = 0.25 -- the flagstones' top over the deck
local SPOT = Vector3.new(0, 0, 16) -- the viewing spot
local ARC_R = 28
local SIDE_DEG = 55
local FACE_W, FACE_H, FACE_MID = 20, 14, 9 -- the board's face (the anchor), its middle over the deck
local ROOF_LEN, ROOF_DEPTH, EAVE, RISE = 24, 5, 18.2, 1.6
local POST_X = 11.0
local BOARDS = {
	-- anchor, the board's colour (WorldUiController's), its kanji for the nobori, its angle on the arc
	{ anchor = "BoardCaught", colour = C3("38BDF8"), word = "捕獲番付", deg = -SIDE_DEG },
	{ anchor = "BoardYen", colour = C3("FFB13D"), word = "長者番付", deg = 0 },
	{ anchor = "BoardRarest", colour = C3("A855F7"), word = "珍品番付", deg = SIDE_DEG },
}

-- ---------------------------------------------------------------------------------- 1. archive once
-- the trophy is kept as the statues' stand-in (LeaderboardService) before it goes to the archive
do
	local store = game:GetService("ServerStorage").StoreAssets
	local folderHD = store:FindFirstChild("HubDistricts")
	local old = district:FindFirstChild("Trophy")
	if folderHD and old and old:IsA("Model") and not folderHD:FindFirstChild("Trophy") then
		local copy = old:Clone()
		local mesh = copy:FindFirstChildWhichIsA("BasePart", true) :: BasePart
		mesh.CFrame = CFrame.new(mesh.Position)
		copy.WorldPivot = CFrame.new(mesh.Position.X, mesh.Position.Y - mesh.Size.Y / 2, mesh.Position.Z)
		copy:PivotTo(CFrame.new())
		copy:SetAttribute("TrueSize", mesh.Size)
		copy:SetAttribute("Note", "The Rankings' old trophy: the #1 statue's stand-in (LeaderboardService). Never delete.")
		copy.Name = "Trophy"
		copy.Parent = folderHD
	end
end
local oldPieces = district:GetChildren()
table.insert(oldPieces, hubV2:FindFirstChild("RankingsStage"))
table.insert(oldPieces, hubV2:FindFirstChild("RankingsStageRim"))
local archiveNote = archiveOnce(
	"Rankings",
	oldPieces,
	"The Rankings district (plaza_districts.luau: framed boards, crests, trophy, podium, carpet, searchlights, gateway) and HubV2.RankingsStage(+Rim), before district_rankings.luau (2026-11-28)."
)
-- what is left in the folder is this builder's last build: rebuilt from scratch
for _, c in district:GetChildren() do
	c:Destroy()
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

-- ---------------------------------------------------------------------------------- 2. the ground
local ground = group(root, "Ground")
local PX0, PX1, PZ0, PZ1 = -38, 38, -17, 20 -- the flagstones
do
	local rng = Random.new(28)
	local z = PZ1
	local row = 0
	while z > PZ0 + 0.01 do
		local z1 = math.max(z - 4, PZ0)
		local x = PX0
		local k = 0
		while x < PX1 - 0.01 do
			local x1 = math.min(x + 4, PX1)
			local tone = if (row + k) % 2 == 0 then PAL.GRANITE_LIGHT else PAL.GRANITE
			tone = tone:Lerp(PAL.GRANITE_DARK, rng:NextNumber(0, 0.12))
			floor(box(ground, "Flagstone", x + 0.06, x1 - 0.06, PAVE_Y - 0.3, PAVE_Y, z1 + 0.06, z - 0.06, tone, MAT.Slate))
			x = x1
			k += 1
		end
		z = z1
		row += 1
	end
	-- the joints under the stones, the kerb round them, the gravel border out to the deck's edge
	floor(box(ground, "Bed", PX0, PX1, PAVE_Y - 0.4, PAVE_Y - 0.1, PZ0, PZ1, PAL.GRANITE_DARK, MAT.Slate))
	for _, e in { { PX0 - 0.5, PX1 + 0.5, PZ1, PZ1 + 0.5 }, { PX0 - 0.5, PX1 + 0.5, PZ0 - 0.5, PZ0 }, { PX0 - 0.5, PX0, PZ0, PZ1 }, { PX1, PX1 + 0.5, PZ0, PZ1 } } do
		floor(box(ground, "Kerb", e[1], e[2], 0, PAVE_Y + 0.15, e[3], e[4], PAL.GRANITE_DARK, MAT.Granite))
	end
	for _, e in {
		{ -DECK_X, PX0 - 0.5, -DECK_Z, DECK_Z },
		{ PX1 + 0.5, DECK_X, -DECK_Z, DECK_Z },
		{ PX0 - 0.5, PX1 + 0.5, -DECK_Z, PZ0 - 0.5 },
		{ PX0 - 0.5, PX1 + 0.5, PZ1 + 0.5, DECK_Z },
	} do
		floor(box(ground, "Gravel", e[1], e[2], 0, 0.12, e[3], e[4], PAL.GRAVEL, MAT.Pebble))
	end
end
-- the viewing spot: a granite medallion with the 番付 crest and a bronze ring
do
	local m = group(root, "ViewingSpot")
	-- (owner, 2026-11-29: "jittery") the disc's top stands 0.04 over the ring's: both tops at PAVE_Y + 0.12 z-fought
	local disc = part(m, "Medallion", Vector3.new(0.16, 6, 6), C(SPOT.X, PAVE_Y + 0.08, SPOT.Z) * CFrame.Angles(0, 0, math.rad(90)), PAL.GRANITE_DARK, MAT.Granite, Enum.PartType.Cylinder)
	floor(disc)
	local ring = part(m, "Ring", Vector3.new(0.14, 6.4, 6.4), C(SPOT.X, PAVE_Y + 0.05, SPOT.Z) * CFrame.Angles(0, 0, math.rad(90)), PAL.BRONZE, MAT.Metal, Enum.PartType.Cylinder)
	ring.CastShadow = false
	local crest = part(m, "Crest", Vector3.new(4.2, 0.02, 4.2), C(SPOT.X, PAVE_Y + 0.18, SPOT.Z), PAL.GRANITE_DARK, MAT.Granite)
	crest.Transparency = 1
	words(crest, Enum.NormalId.Top, "番付", PAL.GOLD, Enum.Font.Antique, 0.7)
	reserve(SPOT.X - 3.2, SPOT.X + 3.2, SPOT.Z - 3.2, SPOT.Z + 3.2, "the viewing spot")
end

-- ---------------------------------------------------------------------------------- 3. the three kosatsu
local statueSpots = {}
local lights = 0
for _, b in BOARDS do
	local th = math.rad(b.deg)
	local base = Vector3.new(SPOT.X + ARC_R * math.sin(th), 0, SPOT.Z - ARC_R * math.cos(th))
	local facing = Vector3.new(SPOT.X - base.X, 0, SPOT.Z - base.Z).Unit
	-- the board's own frame: x along the face (the reader's right), y up, +z toward the reader
	local frameW = CFrame.lookAt(W(base.X, 0, base.Z), W(base.X - facing.X, 0, base.Z - facing.Z))
	local function at(x: number, y: number, z: number): CFrame
		return frameW * CFrame.new(x, y, z)
	end
	local m = group(root, "Kosatsu_" .. b.anchor:gsub("^Board", ""))
	local function piece(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
		return part(m, name, size, cf, color, material)
	end
	-- the granite step and the cedar posts on it
	floor(piece("Step", Vector3.new(ROOF_LEN + 1, 0.5, 4), at(0, PAVE_Y + 0.25, -0.6), PAL.GRANITE, MAT.Granite))
	piece("StepEdge", Vector3.new(ROOF_LEN + 1.4, 0.2, 4.4), at(0, PAVE_Y + 0.05, -0.6), PAL.GRANITE_DARK, MAT.Granite)
	for _, s in { -1, 1 } do
		solid(piece("Post", Vector3.new(1.2, EAVE - PAVE_Y - 0.5, 1.2), at(s * POST_X, (EAVE + PAVE_Y + 0.5) / 2, -0.6), PAL.CEDAR_DARK, MAT.Wood))
		piece("PostFoot", Vector3.new(1.5, 0.9, 1.5), at(s * POST_X, PAVE_Y + 0.95, -0.6), PAL.LACQUER, MAT.Metal)
		piece("PostBand", Vector3.new(1.32, 0.25, 1.32), at(s * POST_X, FACE_MID + FACE_H / 2 + 0.2, -0.6), PAL.BRONZE, MAT.Metal)
	end
	-- the top beam and the lower rail between the posts, the black lacquer backing and frame round the face
	piece("TopBeam", Vector3.new(2 * POST_X + 1.8, 0.7, 0.9), at(0, EAVE - 0.35, -0.6), PAL.CEDAR, MAT.Wood)
	piece("LowerRail", Vector3.new(2 * POST_X, 0.6, 0.7), at(0, FACE_MID - FACE_H / 2 - 0.9, -0.6), PAL.CEDAR, MAT.Wood)
	piece("Backing", Vector3.new(FACE_W + 1.6, FACE_H + 1.6, 0.3), at(0, FACE_MID, -0.35), PAL.LACQUER, MAT.Wood)
	local fz = 0.1
	piece("FrameTop", Vector3.new(FACE_W + 1.6, 0.8, 0.6), at(0, FACE_MID + FACE_H / 2 + 0.4, fz), PAL.LACQUER)
	piece("FrameBottom", Vector3.new(FACE_W + 1.6, 0.8, 0.6), at(0, FACE_MID - FACE_H / 2 - 0.4, fz), PAL.LACQUER)
	for _, s in { -1, 1 } do
		piece("FrameSide", Vector3.new(0.8, FACE_H, 0.6), at(s * (FACE_W / 2 + 0.4), FACE_MID, fz), PAL.LACQUER)
		-- gold corner fittings (fittings only)
		for _, t in { -1, 1 } do
			piece("CornerFitting", Vector3.new(1.0, 1.0, 0.1), at(s * (FACE_W / 2 + 0.4), FACE_MID + t * (FACE_H / 2 + 0.4), fz + 0.32), PAL.GOLD, MAT.Metal)
		end
	end
	-- the roof: a kirizuma gable in clay tile, its ridge along the board
	local roofModel = gable(m, "Roof", { cx = 0, cz = 0, eave = EAVE, len = ROOF_LEN, depth = ROOF_DEPTH, rise = RISE, thick = 0.5, color = PAL.ROOF, material = MAT.ClayRoofTiles, barge = PAL.CEDAR_DARK, caps = true })
	-- the gable helper builds in the district frame: move the roof onto this board
	do
		local pivot = roofModel:GetPivot()
		local rel = ORIGIN:ToObjectSpace(pivot)
		roofModel:PivotTo(at(0, 0, -0.6) * rel)
	end
	-- the plinth on the ridge for the #1 statue: granite with a gold rim
	local ridgeTop = EAVE + RISE + 0.5 * 0.6 + 0.45
	piece("StatuePlinth", Vector3.new(3.4, 0.9, 3.4), at(0, ridgeTop + 0.45, -0.6), PAL.GRANITE, MAT.Granite)
	piece("StatueRim", Vector3.new(3.7, 0.22, 3.7), at(0, ridgeTop + 0.82, -0.6), PAL.GOLD, MAT.Metal)
	local spot = at(0, ridgeTop + 0.93, -0.6).Position
	-- under the eave, a warm SurfaceLight down onto the face
	local lamp = piece("EaveLight", Vector3.new(FACE_W, 0.2, 0.4), at(0, EAVE - 0.9, 1.3), PAL.LACQUER)
	lamp.Transparency = 1
	lamp.CastShadow = false
	local sl = Instance.new("SurfaceLight")
	sl.Face = Enum.NormalId.Bottom
	sl.Angle = 75
	sl.Range = 14
	sl.Brightness = 0.6
	sl.Color = PAL.LIGHT
	sl.Shadows = false
	sl.Parent = lamp
	lights += 1
	-- two nobori in the board's colour beside it, a little behind
	for _, s in { -1, 1 } do
		local x, z = s * (POST_X + 2.6), -2.4
		solid(piece("NoboriPole", Vector3.new(0.3, 12.2, 0.3), at(x, PAVE_Y + 6.1, z), PAL.CEDAR_DARK, MAT.Wood))
		piece("NoboriRod", Vector3.new(1.9, 0.18, 0.18), at(x - s * 0.8, PAVE_Y + 11.6, z), PAL.CEDAR_DARK, MAT.Wood)
		local banner = piece("Nobori", Vector3.new(1.7, 8.2, 0.06), at(x - s * 0.8, PAVE_Y + 7.4, z), b.colour, MAT.Fabric)
		banner.CastShadow = false
		local glyphs = {}
		for _, code in utf8.codes(b.word) do
			table.insert(glyphs, utf8.char(code)) -- kanji are several bytes each: split by code point
		end
		for _, f in { Enum.NormalId.Front, Enum.NormalId.Back } do
			words(banner, f, table.concat(glyphs, "\n"), PAL.PAPER, Enum.Font.Antique, 0.6)
		end
	end
	-- the anchor: MOVED onto the face and resized (its Board gui faces Front: the anchor looks at the reader)
	local anchor = hub:FindFirstChild(b.anchor) :: BasePart
	assert(anchor, "no Hub." .. b.anchor)
	anchor.Size = Vector3.new(FACE_W, FACE_H, 0.2)
	anchor.CFrame = at(0, FACE_MID, 0) * CFrame.Angles(0, math.pi, 0)
	anchor:SetAttribute("StatueOffset", anchor.CFrame:PointToObjectSpace(spot))
	stampOne(anchor)
	table.insert(statueSpots, string.format("%s statue at (%.1f, %.1f, %.1f)", b.anchor, spot.X, spot.Y, spot.Z))
	-- what stops players: the step's back half, the board between the posts
	blocker(m, "BoardSolid", Vector3.new(2 * POST_X + 1.2, EAVE, 1.6), at(0, EAVE / 2 + PAVE_Y, -0.6))
	-- its footprint: the step (the roof's ends are claimed by the arc's spacing, measured above)
	local corners = {}
	for _, cx in { -(ROOF_LEN / 2 + 0.7), ROOF_LEN / 2 + 0.7 } do
		for _, cz in { -3.1, 1.9 } do
			local p = L(at(cx, 0, cz).Position)
			table.insert(corners, p)
		end
	end
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in corners do
		x0, x1, z0, z1 = math.min(x0, p.X), math.max(x1, p.X), math.min(z0, p.Z), math.max(z1, p.Z)
	end
	if b.deg == 0 then
		claimFor(m, x0, x1, z0, z1)
	else
		-- a turned board's box is far bigger than the board: claim its middle third, the rest is spaced by the arc
		local cxm, czm = (x0 + x1) / 2, (z0 + z1) / 2
		claimFor(m, cxm - 4, cxm + 4, czm - 4, czm + 4)
	end
end

-- ---------------------------------------------------------------------------------- 4. the back, the marks, the lanterns
-- a bamboo fence along the back of the deck (the bare wall is never the backdrop)
do
	local FENCE = template("Kit.Prop_store_BambooFence")
	local m = group(root, "BambooFence")
	local x = PX0 + 3.5
	while x <= PX1 - 3.4 do
		local f = make(m, FENCE, 1, C(x, 0.12, -19.6, 0))
		f.Name = "Fence"
		x += 7
	end
end
-- stone steles at the deck's front corners: 番付 carved down the front, RANKINGS under it
for _, s in { -1, 1 } do
	local m = group(root, if s < 0 then "SteleWest" else "SteleEast")
	local x, z = s * 40, 19.4
	floor(box(m, "SteleBase", x - 1.6, x + 1.6, 0, 0.7, z - 1.2, z + 1.2, PAL.GRANITE_DARK, MAT.Granite))
	local body = box(m, "Stele", x - 1.15, x + 1.15, 0.7, 7.0, z - 0.55, z + 0.55, PAL.GRANITE, MAT.Granite)
	solid(body)
	box(m, "SteleCap", x - 1.35, x + 1.35, 7.0, 7.45, z - 0.75, z + 0.75, PAL.GRANITE_DARK, MAT.Granite)
	local kanji = part(m, "Carving", Vector3.new(1.7, 4.0, 0.05), C(x, 4.6, z + 0.58, 180), PAL.GRANITE, MAT.Granite)
	kanji.Transparency = 1
	words(kanji, Enum.NormalId.Front, "番\n付", C3("2A2622"), Enum.Font.Antique, 0.8) -- turned 180: Front faces the plaza
	local latin = part(m, "CarvingLatin", Vector3.new(2.0, 0.55, 0.05), C(x, 1.9, z + 0.58, 180), PAL.GRANITE, MAT.Granite)
	latin.Transparency = 1
	words(latin, Enum.NormalId.Front, "RANKINGS", C3("2A2622"), Enum.Font.GothamBold, 0.8)
	claimFor(m, x - 1.6, x + 1.6, z - 1.2, z + 1.2)
end
-- stone lanterns at the arc's ends
do
	local LANTERN = template("Kit.Prop_store_StoneLantern")
	local m = group(root, "Lanterns")
	for _, s in { -1, 1 } do
		place(m, LANTERN, 0.9, 180, s * 33, 13, { name = "StoneLantern", y = PAVE_Y })
	end
end

-- ---------------------------------------------------------------------------------- 5. in place, stamped, reported
for _, c in root:GetChildren() do
	c.Parent = district
end
root:Destroy()
stamp(district, 14)
local rep = report(district)
return archiveNote .. "\n" .. rep .. "\n" .. table.concat(statueSpots, "\n") .. string.format("\nlights placed by the builder: %d", lights)
