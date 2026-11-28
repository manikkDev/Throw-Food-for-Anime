-- hub_lib.luau - the hub districts' shared helpers (design/plan/15-hub-districts-v2.md, section 6). Joined in
-- front of a district builder whose head is `-- LIB: hub_lib` by
-- `python tools/studio/hub/run_hub.py build <district>`; everything here is a top-level local the builder uses.
--
-- FRAME. A builder never writes a world constant: it finds its origin in the place (a deck part, or for the
-- Sanctuary the hub's spawn) and calls `origin(cf)`. Every helper below that takes x, y, z takes them in that
-- frame (x right, y up from the district's ground, +z toward the plaza), so a later move of the hub (hub_forward,
-- lobby_wall's ShiftX) moves nothing a rerun would put back in the wrong place.
--
-- RERUNS. A builder rebuilds its own folder from scratch, MOVES (never rebuilds) the station anchors, archives the
-- old pieces ONCE (`archiveOnce`: ServerStorage.MapArchive.HubDistricts_v2.<District>, never delete), and ends
-- with `stamp`: ShiftX on a district folder and HubZAt / HubZAt2 / HubZAt3 = its z on every top-level piece and
-- on every anchor it moved, so lobby_wall.luau and hub_forward*.luau reruns are no-ops for it.
--
-- PLACING. Every footprint is claimed; a claim that crosses another is refused and reported (side_lib's rule).
-- A claimed piece carries its footprint (attribute `ClaimRel`, a Rect about its own pivot) so
-- `run_hub.py audit` can check overlaps, the ground under it and the walk after the build.
--
-- LOOK (plan 3.1): no SmoothPlastic on architecture (it is the default here only for lacquer and trim), one
-- palette, gold only on fittings, Neon only small and saturated with a real light beside it.

local SS_ = game:GetService("ServerStorage")
local RS_ = game:GetService("ReplicatedStorage")
local T_ = workspace.Terrain

-- ---------------------------------------------------------------------------------- palette (plan 3.1)
local C3 = Color3.fromHex
local PAL = {
	VERMILION = C3("C53D2E"), -- shu-iro: torii, columns
	VERMILION_DARK = C3("9E2E23"),
	LACQUER = C3("1E1A20"), -- black lacquer
	PLASTER = C3("EFE9DC"), -- white plaster
	CEDAR = C3("7A5236"),
	CEDAR_DARK = C3("4A3222"),
	CEDAR_LIGHT = C3("A3764E"),
	GRANITE = C3("9C968C"),
	GRANITE_DARK = C3("767068"),
	GRANITE_LIGHT = C3("B9B3A8"),
	ROOF = C3("3C4048"), -- roof tile
	COPPER = C3("5E9C8A"), -- verdigris: the summon hall only
	COPPER_DARK = C3("467A6B"),
	GOLD = C3("D8A740"), -- fittings only
	BRONZE = C3("8A6A3A"),
	STRAW = C3("D9C38A"),
	STRAW_DARK = C3("B39A5E"),
	PAPER = C3("F7F4EC"),
	GRAVEL = C3("D9D5CC"),
	WATER = C3("5E8FA0"),
	INK = C3("1A1820"),
	VIOLET = C3("8E5BFF"), -- the Sanctuary's accent (cloth and tag only)
	LIGHT = C3("FFC88A"), -- warm PointLights
}
local MAT = Enum.Material

-- ---------------------------------------------------------------------------------- the frame
local ORIGIN = CFrame.new()
local function origin(cf: CFrame)
	ORIGIN = cf
end
-- a point of the district's frame in the world
local function W(x: number, y: number, z: number): Vector3
	return ORIGIN:PointToWorldSpace(Vector3.new(x, y, z))
end
-- a CFrame of the district's frame in the world, turned yaw degrees about up (0 = fronts to -Z like a squared
-- template; 180 = fronts to +Z, toward the plaza)
local function C(x: number, y: number, z: number, yaw: number?): CFrame
	return ORIGIN * CFrame.new(x, y, z) * CFrame.Angles(0, math.rad(yaw or 0), 0)
end
-- the world back into the frame
local function L(p: Vector3): Vector3
	return ORIGIN:PointToObjectSpace(p)
end

-- ---------------------------------------------------------------------------------- parts
local function partsOf(inst: Instance): { BasePart }
	local list = {}
	if inst:IsA("BasePart") then
		table.insert(list, inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(list, d)
		end
	end
	return list
end
local function still(inst: Instance, shadow: boolean?)
	for _, p in partsOf(inst) do
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		if shadow ~= nil then
			p.CastShadow = shadow
		end
	end
end
local function folder(parent: Instance, name: string): Folder
	local f = parent:FindFirstChild(name)
	if f and f:IsA("Folder") then
		return f
	end
	local n = Instance.new("Folder")
	n.Name = name
	n.Parent = parent
	return n
end
local function group(parent: Instance, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end
-- a part at a WORLD CFrame (use C() to make one from the frame)
local function part(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or MAT.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = size.Magnitude > 6
	p.Parent = parent
	return p
end
local function wedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or MAT.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = size.Magnitude > 6
	p.Parent = parent
	return p
end
-- a box from x0..x1, y0..y1, z0..z1 of the frame (any order)
local function box(
	parent: Instance,
	name: string,
	x0: number,
	x1: number,
	y0: number,
	y1: number,
	z0: number,
	z1: number,
	color: Color3,
	material: Enum.Material?
): Part
	x0, x1 = math.min(x0, x1), math.max(x0, x1)
	y0, y1 = math.min(y0, y1), math.max(y0, y1)
	z0, z1 = math.min(z0, z1), math.max(z0, z1)
	return part(
		parent,
		name,
		Vector3.new(x1 - x0, y1 - y0, z1 - z0),
		C((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color,
		material
	)
end
-- a cylinder standing up at (x, z) of the frame from y0 to y1
local function post(
	parent: Instance,
	name: string,
	d: number,
	y0: number,
	y1: number,
	x: number,
	z: number,
	color: Color3,
	material: Enum.Material?
): Part
	return part(
		parent,
		name,
		Vector3.new(y1 - y0, d, d),
		C(x, (y0 + y1) / 2, z) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		Enum.PartType.Cylinder
	)
end
-- a cylinder lying from a to b (frame points)
local function rod(
	parent: Instance,
	name: string,
	d: number,
	a: Vector3,
	b: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local wa, wb = W(a.X, a.Y, a.Z), W(b.X, b.Y, b.Z)
	local len = (wb - wa).Magnitude
	local cf = CFrame.lookAt((wa + wb) / 2, wb) * CFrame.Angles(0, math.rad(90), 0)
	return part(parent, name, Vector3.new(len, d, d), cf, color, material, Enum.PartType.Cylinder)
end
-- a beam (square section w x h) lying from a to b (frame points), its up kept up
local function beam(
	parent: Instance,
	name: string,
	w: number,
	h: number,
	a: Vector3,
	b: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local wa, wb = W(a.X, a.Y, a.Z), W(b.X, b.Y, b.Z)
	local len = (wb - wa).Magnitude
	return part(parent, name, Vector3.new(w, h, len), CFrame.lookAt((wa + wb) / 2, wb), color, material)
end
local function ball(
	parent: Instance,
	name: string,
	d: number,
	x: number,
	y: number,
	z: number,
	color: Color3,
	material: Enum.Material?
): Part
	return part(parent, name, Vector3.one * d, C(x, y, z), color, material, Enum.PartType.Ball)
end
local function light(parent: BasePart, range: number, brightness: number, color: Color3?): PointLight
	local l = Instance.new("PointLight")
	l.Range = range
	l.Brightness = brightness
	l.Color = color or PAL.LIGHT
	l.Shadows = false
	l.Parent = parent
	return l
end

-- ---------------------------------------------------------------------------------- roofs
-- A gable (kirizuma) roof: the ridge runs along x, centred (cx, cz). o = { cx, cz, eave (y of the eave line),
-- len (x, overhang included), depth (z, overhang included), rise, thick?, color, material?, ridge? (ridge beam
-- colour), barge? (gable boards' colour), caps? (gold ridge ends) }
local function gable(parent: Instance, name: string, o: any): Model
	local m = group(parent, name)
	local half = o.depth / 2
	local th = o.thick or 0.6
	local slope = math.atan2(o.rise, half)
	local slant = math.sqrt(half * half + o.rise * o.rise)
	for _, s in { -1, 1 } do
		-- each slope: from the eave (cz + s * half, eave) up to the ridge (cz, eave + rise)
		local mid = Vector3.new(o.cx, o.eave + o.rise / 2, o.cz + s * half / 2)
		local cf = C(mid.X, mid.Y, mid.Z) * CFrame.Angles(s * slope, 0, 0) * CFrame.new(0, th / 2, 0)
		part(m, "Slope", Vector3.new(o.len, th, slant + 0.2), cf, o.color, o.material or MAT.Slate)
		-- the eave's edge: a darker fascia under the tiles
		local edge = C(o.cx, o.eave - 0.15, o.cz + s * (half - 0.1)) * CFrame.Angles(s * slope, 0, 0)
		part(m, "Fascia", Vector3.new(o.len + 0.1, 0.5, 0.5), edge, o.barge or PAL.CEDAR_DARK, MAT.Wood)
		if o.barge then
			for _, e in { -1, 1 } do
				local b = C(o.cx + e * (o.len / 2 + 0.15), o.eave + o.rise / 2, o.cz + s * half / 2)
					* CFrame.Angles(s * slope, 0, 0)
					* CFrame.new(0, th / 2, 0)
				part(m, "Barge", Vector3.new(0.35, th + 0.5, slant + 0.4), b, o.barge, MAT.Wood)
			end
		end
	end
	part(
		m,
		"Ridge",
		Vector3.new(o.len + 0.4, 0.9, 1.1),
		C(o.cx, o.eave + o.rise + th * 0.6, o.cz),
		o.ridge or PAL.ROOF,
		o.material or MAT.Slate
	)
	if o.caps then
		for _, e in { -1, 1 } do
			part(
				m,
				"RidgeEnd",
				Vector3.new(0.6, 1.4, 1.4),
				C(o.cx + e * (o.len / 2 + 0.4), o.eave + o.rise + th * 0.6 + 0.2, o.cz),
				PAL.GOLD,
				MAT.Metal
			)
		end
	end
	return m
end
-- the triangle that closes a gable's end (tsuma): two wedges, its base at y0 from z0 to z1, apex at y1, in the
-- plane x = x (frame), `thick` deep along x
local function gableEnd(
	parent: Instance,
	name: string,
	x: number,
	z0: number,
	z1: number,
	y0: number,
	y1: number,
	thick: number,
	color: Color3,
	material: Enum.Material?
)
	local half = (z1 - z0) / 2
	local cz = (z0 + z1) / 2
	local h = y1 - y0
	for _, s in { -1, 1 } do
		-- a WedgePart is full height at its back (+Z) and slopes down to its front (-Z): turn each half so its
		-- full-height side is at the middle (the apex)
		local cf = C(x, y0 + h / 2, cz + s * half / 2) * CFrame.Angles(0, if s > 0 then math.pi else 0, 0)
		wedge(parent, name, Vector3.new(thick, h, half), cf, color, material)
	end
end

-- ---------------------------------------------------------------------------------- shrine pieces
-- a myojin torii (zone_gates.luau's recipe, small): pillars at x +- px about (x, z), the top beam's top at `top`,
-- the tie beam at `nuki`; o.plaque = text, o.d = pillar diameter
local function torii(parent: Instance, o: any): Model
	local m = group(parent, o.name or "Torii")
	local x, z, px, top, nuki = o.x or 0, o.z, o.px, o.top, o.nuki
	local d = o.d or math.max(1.1, px * 0.2)
	local kasagiH, shimakiH = d * 0.85, d * 0.7
	local shimakiY = top - kasagiH - shimakiH / 2
	for _, s in { -1, 1 } do
		local cx = x + s * px
		-- a stone footing and a black base (kamebara), the pillar leaning in a touch (the myojin's lean)
		post(m, "Footing", d * 1.9, -0.6, 0.15, cx, z, PAL.GRANITE, MAT.Granite)
		post(m, "Kamebara", d * 1.45, 0.15, d * 1.1, cx, z, PAL.LACQUER)
		local foot, head = Vector3.new(cx, d * 1.1, z), Vector3.new(cx - s * d * 0.06, shimakiY - shimakiH / 2, z)
		rod(m, "Pillar", d, foot, head, PAL.VERMILION)
		post(m, "Nemaki", d * 1.12, nuki - d * 1.5, nuki - d * 1.25, cx - s * d * 0.03, z, PAL.GOLD, MAT.Metal)
		-- wedges (kusabi) where the tie beam passes through
		for _, dz in { -1, 1 } do
			box(
				m,
				"Kusabi",
				cx + s * (d / 2 + 0.05),
				cx + s * (d / 2 + 0.35),
				nuki - d * 0.45,
				nuki + d * 0.45,
				z + dz * 0.15 - 0.15,
				z + dz * 0.15 + 0.15,
				PAL.LACQUER
			)
		end
	end
	local reach = px + d * 1.6
	box(m, "Nuki", x - reach, x + reach, nuki - d * 0.38, nuki + d * 0.38, z - d * 0.3, z + d * 0.3, PAL.VERMILION)
	box(
		m,
		"Shimaki",
		x - px - d * 2.2,
		x + px + d * 2.2,
		shimakiY - shimakiH / 2,
		shimakiY + shimakiH / 2,
		z - d * 0.42,
		z + d * 0.42,
		PAL.VERMILION
	)
	box(m, "Gakuzuka", x - d * 0.3, x + d * 0.3, nuki + d * 0.38, shimakiY - shimakiH / 2, z - d * 0.2, z + d * 0.2, PAL.LACQUER)
	-- the black top beam: straight in the middle, curving up at its ends (sori) in three steps
	local straight = px * 0.9
	box(
		m,
		"Kasagi",
		x - straight,
		x + straight,
		top - kasagiH,
		top,
		z - d * 0.6,
		z + d * 0.6,
		PAL.LACQUER
	)
	for _, s in { -1, 1 } do
		local joint = Vector3.new(x + s * straight, top - kasagiH / 2, z)
		local seg = (px + d * 2.6 - straight) / 3
		for _, deg in { 3, 7, 12 } do
			local th = math.rad(deg)
			local dir = Vector3.new(s * math.cos(th), math.sin(th), 0)
			local mid = joint + dir * (seg / 2)
			part(
				m,
				"Kasagi",
				Vector3.new(seg + 0.15, kasagiH, d * 1.2),
				C(mid.X, mid.Y, mid.Z) * CFrame.Angles(0, 0, s * th),
				PAL.LACQUER
			)
			joint += dir * seg
		end
	end
	-- the plaque (gaku) on the strut, read from the front and the back
	if o.plaque then
		local pw, ph = o.plaqueW or d * 2.6, o.plaqueH or (shimakiY - shimakiH / 2 - nuki - d * 0.38) * 0.86
		local py = (nuki + d * 0.38 + shimakiY - shimakiH / 2) / 2
		box(m, "PlaqueFrame", x - pw / 2 - 0.2, x + pw / 2 + 0.2, py - ph / 2 - 0.2, py + ph / 2 + 0.2, z - 0.35, z + 0.35, PAL.GOLD, MAT.Metal)
		local face = box(m, "Plaque", x - pw / 2, x + pw / 2, py - ph / 2, py + ph / 2, z - 0.45, z + 0.45, PAL.LACQUER)
		for _, f in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local g = Instance.new("SurfaceGui")
			g.Face = f
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 100 / pw
			g.LightInfluence = 0.4
			g.Parent = face
			local t = Instance.new("TextLabel")
			t.Size = UDim2.fromScale(1, 1)
			t.BackgroundTransparency = 1
			t.Text = o.plaque
			t.TextScaled = true
			t.Font = Enum.Font.Antique
			t.TextColor3 = PAL.GOLD
			t.Parent = g
		end
	end
	return m
end
-- a straw rope (shimenawa) sagging from a to b (frame points), `d` thick, with paper zigzags (shide) every `step`
local function shimenawa(parent: Instance, a: Vector3, b: Vector3, sag: number, d: number, step: number?): Model
	local m = group(parent, "Shimenawa")
	local n = 10
	local function at(t: number): Vector3
		return a:Lerp(b, t) - Vector3.new(0, sag * 4 * t * (1 - t), 0)
	end
	for i = 0, n - 1 do
		rod(m, "Rope", d, at(i / n), at((i + 1) / n), PAL.STRAW, MAT.Fabric)
	end
	local len = (b - a).Magnitude
	local count = math.max(1, math.floor(len / (step or 4)))
	for i = 1, count do
		local p = at(i / (count + 1))
		-- shide: a zigzag of three white paper strips hanging from the rope
		for k = 0, 2 do
			local y = p.Y - d * 0.5 - 0.32 - k * 0.55
			local dx = if k % 2 == 0 then 0.12 else -0.12
			box(m, "Shide", p.X + dx - 0.16, p.X + dx + 0.16, y - 0.3, y + 0.3, p.Z - 0.03, p.Z + 0.03, PAL.PAPER, MAT.Fabric)
		end
	end
	return m
end
-- text on a part's face; a scaled label stops growing at 100 px, so 100 px is the face's short side
local function words(
	p: BasePart,
	face: Enum.NormalId,
	text: string,
	color: Color3,
	font: Enum.Font?,
	lightInfluence: number?
): SurfaceGui
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	local s = p.Size
	local short = if face == Enum.NormalId.Left or face == Enum.NormalId.Right
		then math.min(s.Z, s.Y)
		elseif face == Enum.NormalId.Top or face == Enum.NormalId.Bottom then math.min(s.X, s.Z)
		else math.min(s.X, s.Y)
	g.PixelsPerStud = math.min(40, 100 / short)
	g.LightInfluence = lightInfluence or 0.6
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = font or Enum.Font.Antique
	t.TextColor3 = color
	t.Parent = g
	return g
end

-- ---------------------------------------------------------------------------------- the ground
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { T_ }
groundParams.IgnoreWater = true
-- the terrain's surface under (x, z) of the frame, in the frame's y
local function ground(x: number, z: number): number
	local p = W(x, 0, z)
	local hit = workspace:Raycast(p + Vector3.new(0, 80, 0), Vector3.new(0, -200, 0), groundParams)
	return if hit then L(hit.Position).Y else 0
end

-- ---------------------------------------------------------------------------------- claims and placing
type Rect = { x0: number, x1: number, z0: number, z1: number, name: string }
local claims: { Rect } = {}
local refused: { string } = {}
local placed = 0
local function rect(x0: number, x1: number, z0: number, z1: number, name: string): Rect
	return { x0 = math.min(x0, x1), x1 = math.max(x0, x1), z0 = math.min(z0, z1), z1 = math.max(z0, z1), name = name }
end
local function claim(r: Rect): boolean
	for _, c in claims do
		if r.x0 < c.x1 - 0.05 and c.x0 < r.x1 - 0.05 and r.z0 < c.z1 - 0.05 and c.z0 < r.z1 - 0.05 then
			table.insert(
				refused,
				string.format("%s (%.1f..%.1f, %.1f..%.1f) crosses %s", r.name, r.x0, r.x1, r.z0, r.z1, c.name)
			)
			return false
		end
	end
	table.insert(claims, r)
	return true
end
-- ground nothing may be built on (the walk, the spawn, a path): claimed, never marked
local function reserve(x0: number, x1: number, z0: number, z1: number, name: string)
	claim(rect(x0, x1, z0, z1, name))
end
-- write a piece's footprint (frame rect) on it, about its own pivot: run_hub.py audit reads it
local function mark(inst: Instance, r: Rect)
	local p: Vector3
	if inst:IsA("Model") then
		p = L(inst:GetPivot().Position)
	else
		p = L((inst :: BasePart).Position)
	end
	inst:SetAttribute("ClaimRel", Rect.new(r.x0 - p.X, r.z0 - p.Z, r.x1 - p.X, r.z1 - p.Z))
end
-- claim the rect and mark the piece with it; a refused claim is reported and leaves the piece unmarked
local function claimFor(inst: Instance, x0: number, x1: number, z0: number, z1: number): boolean
	local r = rect(x0, x1, z0, z1, inst.Name)
	if claim(r) then
		mark(inst, r)
		return true
	end
	return false
end
local fpCache = {}
-- a template's footprint about its pivot: TrueSize (a squared generated mesh) or its visible parts' box
local function footprint(template: Instance): (number, number, number, number, number)
	if fpCache[template] then
		return table.unpack(fpCache[template])
	end
	local ts = template:GetAttribute("TrueSize")
	local res
	if typeof(ts) == "Vector3" then
		res = { -ts.X / 2, ts.X / 2, -ts.Z / 2, ts.Z / 2, ts.Y }
	else
		local piv = (template :: Model):GetPivot()
		local lo, hi = Vector3.new(1e9, 1e9, 1e9), Vector3.new(-1e9, -1e9, -1e9)
		for _, p in partsOf(template) do
			if p.Transparency < 1 then
				local half = p.Size / 2
				for _, sx in { -1, 1 } do
					for _, sy in { -1, 1 } do
						for _, sz in { -1, 1 } do
							local c = piv:PointToObjectSpace((p.CFrame * CFrame.new(half.X * sx, half.Y * sy, half.Z * sz)).Position)
							lo, hi = lo:Min(c), hi:Max(c)
						end
					end
				end
			end
		end
		res = { lo.X, hi.X, lo.Z, hi.Z, hi.Y - lo.Y }
	end
	fpCache[template] = res
	return table.unpack(res)
end
-- the footprint turned by any yaw and scaled, about the pivot: the box round the turned rectangle
local function turned(template: Instance, scale: number, yaw: number): (number, number, number, number)
	local a0, a1, b0, b1 = footprint(template)
	local th = math.rad(yaw)
	local c, s = math.cos(th), math.sin(th)
	local xs, zs = {}, {}
	for _, x in { a0 * scale, a1 * scale } do
		for _, z in { b0 * scale, b1 * scale } do
			-- CFrame.Angles(0, th, 0) sends (x, z) to (x c + z s, -x s + z c)
			table.insert(xs, x * c + z * s)
			table.insert(zs, -x * s + z * c)
		end
	end
	return math.min(table.unpack(xs)), math.max(table.unpack(xs)), math.min(table.unpack(zs)), math.max(table.unpack(zs))
end
-- a clone of a template, its scripts stripped, scaled, its pivot at a world CFrame, standing on its feet
local function make(parent: Instance, template: Instance, scale: number, cf: CFrame): Model
	local m = template:Clone() :: Model
	for _, d in m:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy()
		end
	end
	if scale ~= 1 then
		m:ScaleTo(m:GetScale() * scale)
	end
	m:PivotTo(cf)
	if not template:GetAttribute("TrueSize") then
		-- a template whose pivot is not at its feet: stand it on the pivot's height
		local bcf, size = m:GetBoundingBox()
		local lift = cf.Position.Y - (bcf.Position.Y - size.Y / 2)
		if math.abs(lift) > 0.2 then
			m:PivotTo(m:GetPivot() + Vector3.new(0, lift, 0))
		end
	end
	still(m)
	m.Parent = parent
	placed += 1
	return m
end
-- place a template at (x, z) of the frame on height y (default 0), turned yaw, if its footprint is free.
-- opts: { y, soft (shrink the claim, for canopies), name, free (do not claim) }
local function place(
	parent: Instance,
	template: Instance,
	scale: number,
	yaw: number,
	x: number,
	z: number,
	opts: any?
): Model?
	local o = opts or {}
	local x0, x1, z0, z1 = turned(template, scale, yaw)
	local k = o.soft or 0
	local r = rect(x + x0 + k, x + x1 - k, z + z0 + k, z + z1 - k, o.name or template.Name)
	if not o.free and not claim(r) then
		return nil
	end
	local m = make(parent, template, scale, C(x, o.y or 0, z, yaw))
	if o.name then
		m.Name = o.name
	end
	if not o.free then
		mark(m, r)
	end
	return m
end
-- a template by path: StoreAssets.<folder>.<name>, or the Kit's
local function template(path: string): Instance
	local node: Instance? = nil
	for _, root in { SS_:FindFirstChild("StoreAssets"), RS_:FindFirstChild("Assets") } do
		local n: Instance? = root
		for name in path:gmatch("[^%.]+") do
			n = n and n:FindFirstChild(name)
		end
		if n then
			node = n
			break
		end
	end
	assert(node, "no template " .. path)
	return node :: Instance
end

-- ---------------------------------------------------------------------------------- archive, stamp, report
local function archiveRoot(district: string): Folder
	local ma = SS_:FindFirstChild("MapArchive") or Instance.new("Folder")
	ma.Name = "MapArchive"
	ma.Parent = SS_
	local v2 = folder(ma, "HubDistricts_v2")
	v2:SetAttribute("Note", "Hub districts before design/plan/15 (2026-11-28). Never delete.")
	return folder(v2, district)
end
-- move the old pieces into MapArchive.HubDistricts_v2.<district> ONCE (a rerun finds the archive done and moves
-- nothing: whatever stands in their place by then is the new build). Each keeps where it came from.
local function archiveOnce(district: string, items: { Instance }, note: string): string
	local dest = archiveRoot(district)
	if dest:GetAttribute("Archived") then
		return string.format("archive %s: already done (%d pieces)", district, #dest:GetChildren())
	end
	local n = 0
	for _, item in items do
		if item and item.Parent then
			item:SetAttribute("ArchivedFrom", item:GetFullName())
			item.Parent = dest
			n += 1
		end
	end
	dest:SetAttribute("Archived", "2026-11-28")
	dest:SetAttribute("Note", note .. " Never delete.")
	return string.format("archive %s: moved %d pieces", district, n)
end
local function zOf(inst: Instance): number
	if inst:IsA("Model") then
		return inst:GetPivot().Position.Z
	end
	return (inst :: BasePart).Position.Z
end
-- hub_forward.luau / 2 / 3 move a Hub piece whose HubZAt / HubZAt2 / HubZAt3 is not its z: stamp all three
local function stampOne(inst: Instance)
	local z = zOf(inst)
	inst:SetAttribute("HubZAt", z)
	inst:SetAttribute("HubZAt2", z)
	inst:SetAttribute("HubZAt3", z)
end
local function stamp(root: Instance, shiftX: number?)
	if shiftX then
		root:SetAttribute("ShiftX", shiftX)
	end
	local function walk(inst: Instance)
		for _, c in inst:GetChildren() do
			if c:IsA("Folder") then
				walk(c)
			elseif c:IsA("Model") or c:IsA("BasePart") then
				stampOne(c)
			end
		end
	end
	walk(root)
end
-- what the build made: counts against the plan's budget (6) and what was refused
local function report(root: Instance): string
	local parts, meshes, lights, emitters, scripts = 0, 0, 0, 0, 0
	for _, d in root:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
			if d:IsA("MeshPart") then
				meshes += 1
			end
		elseif d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
			lights += 1
		elseif d:IsA("ParticleEmitter") then
			emitters += 1
		elseif d:IsA("LuaSourceContainer") then
			scripts += 1
		end
	end
	return string.format(
		"%s: %d parts (budget 1200), %d mesh parts, %d lights (6), %d emitters (4), %d scripts (0); placed %d; refused %d%s",
		root.Name,
		parts,
		meshes,
		lights,
		emitters,
		scripts,
		placed,
		#refused,
		if #refused > 0 then ":\n  " .. table.concat(refused, "\n  ") else ""
	)
end
local _ = {
	PAL,
	MAT,
	origin,
	W,
	C,
	L,
	still,
	folder,
	group,
	part,
	wedge,
	box,
	post,
	rod,
	beam,
	ball,
	light,
	gable,
	gableEnd,
	torii,
	shimenawa,
	words,
	ground,
	reserve,
	mark,
	claimFor,
	place,
	make,
	template,
	archiveOnce,
	stamp,
	stampOne,
	report,
}
