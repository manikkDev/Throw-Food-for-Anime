--!strict
-- CardAura - a hero's OWN aura on a store card (owner 2026-11-28: "include the character's real aura
-- that's assigned to them"). The aura is the very template the game puts on that hero in the world
-- (Config/Auras.ByHero -> ReplicatedStorage.Assets.Auras.<Key>), fitted onto the card's 3D hero by
-- Fx/HeroAura exactly as it is fitted in the world. A ViewportFrame draws parts and decals but no
-- particles and no SurfaceGuis, so the pieces it cannot draw are redrawn here:
--
--   plates      every SurfaceGui image becomes a Decal on its own carrier part, which this module
--               holds on its body part and turns at its Spin attribute (as HeroAura does in the world);
--               the viewport draws it in true 3D, under the feet or behind the hero.
--   particles   every ParticleEmitter is REPLAYED as GUI sprites in two layers round the viewport, one
--               behind the hero and one in front: its texture, rate, lifetime, speed, spread, shape,
--               acceleration, drag, locking, size / transparency / colour / squash curves with their
--               envelopes, rotation, spin, orientation, flipbook and ZOffset, projected through the
--               viewport's own camera every frame, so the aura follows the hero's animation.
--   billboards  a BillboardGui image is one more sprite, always in front.
--   lights      a PointLight tints the viewport's light, so the hero is lit by his aura.
--
-- Measured in Studio (2026-11-28) and relied on here: a particle of Size s is drawn 2 s studs across;
-- Squash q scales its width by 2^-q and its height by 2^q; a Decal draws in a viewport only on a part
-- whose Transparency is below 1 (0.999 is invisible and works); the pack flipbooks are 1024 px square.
--
-- GUI images blend, they never ADD light like an additive (LightEmission) particle: an additive sprite in
-- front of the hero is drawn thinner so he stays readable, a huge one goes behind him, and colours are
-- lifted a little by Brightness. Nothing here runs on its own: the Store's one loop (StoreFx) calls
-- step(t) while the card is on screen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AuraConfig = require(ReplicatedStorage.Shared.Config.Auras)
local HeroAura = require(script.Parent.Parent.Fx.HeroAura)

local CardAura = {}

export type Opts = {
	density: number?, -- share of every emitter's rate (default 1: the full aura)
	maxLive: number?, -- live particle cap for the card (rates are scaled down to it)
	alpha: number?, -- opacity of every sprite (default 1)
	prewarm: number?, -- seconds simulated at once, so the aura is full when the card opens (default 2)
	tint: number?, -- how far the aura's light tints the viewport (default 0.22)
}

export type Handle = {
	key: string,
	step: (t: number) -> (),
	stop: () -> (),
}

local SAMPLES = 24 -- points a curve is sampled at
local FLIP_PX = 1024 -- a flipbook texture's side (every flipbook in the auras is 1024 px square)
local FRONT_ADDITIVE = 0.35 -- how much thinner an additive sprite in front of the hero is drawn
local HUGE = 0.55 -- an additive sprite wider than this share of the hero's height is drawn behind him
local DEFAULT_MAX = 180
local PLATE_GAIN = 1.4 -- a plate's decal colour over its SurfaceGui's Brightness (Color3 above 1 is kept)
local HOT = 0.35 -- how far an additive colour runs toward its stacked, hot version (see sampleColours)
local HUGE_ALPHA = 0.45 -- a huge additive sprite behind the hero is a glow, not a wall of colour

-- ------------------------------------------------------------------ curves --

type Curve = { v: { number }, e: { number } }

local function sampleNumbers(seq: NumberSequence): Curve
	local kps = seq.Keypoints
	local v, e = table.create(SAMPLES), table.create(SAMPLES)
	for i = 1, SAMPLES do
		local x = (i - 1) / (SAMPLES - 1)
		local value, env = kps[#kps].Value, kps[#kps].Envelope
		for k = 1, #kps - 1 do
			local a, b = kps[k], kps[k + 1]
			if x >= a.Time and x <= b.Time then
				local u = if b.Time > a.Time then (x - a.Time) / (b.Time - a.Time) else 0
				value = a.Value + (b.Value - a.Value) * u
				env = a.Envelope + (b.Envelope - a.Envelope) * u
				break
			end
		end
		v[i], e[i] = value, env
	end
	return { v = v, e = e }
end

-- The colour curve as a GUI image can show it, and how opaque each sample may be drawn. An ADDITIVE
-- particle (LightEmission) adds its colour times its Brightness to what is behind it; a blended image
-- cannot, so it is drawn in the same hue at full strength and only as opaque as that light is strong:
-- a dark olive additive spark (Goku's) is a faint yellow glint, not a dark blot. Brightness above 1 lifts
-- the hue a little toward white, as stacked additive light does.
local function sampleColours(
	seq: ColorSequence,
	light: number,
	bright: number
): ({ Color3 }, { number })
	local kps = seq.Keypoints
	local out, weight = table.create(SAMPLES), table.create(SAMPLES)
	local white = Color3.new(1, 1, 1)
	local lift = math.clamp((bright - 1) * 0.18, 0, 0.3) * light
	for i = 1, SAMPLES do
		local x = (i - 1) / (SAMPLES - 1)
		local c = kps[#kps].Value
		for k = 1, #kps - 1 do
			local a, b = kps[k], kps[k + 1]
			if x >= a.Time and x <= b.Time then
				local u = if b.Time > a.Time then (x - a.Time) / (b.Time - a.Time) else 0
				c = a.Value:Lerp(b.Value, u)
				break
			end
		end
		local w = 1
		if light > 0 then
			local m = math.max(c.R, c.G, c.B)
			if m > 0.001 then
				c = c:Lerp(Color3.new(c.R / m, c.G / m, c.B / m), light)
				w = (1 - light) + light * math.min(1, m * math.max(bright, 1))
				-- stacked additive light runs hot: where orange layers overlap in the world the green adds
				-- up and the fire reads yellow (Yoriichi), violet goes lilac (Aizen)
				local hot =
					Color3.new(math.min(c.R * 3, 1), math.min(c.G * 3, 1), math.min(c.B * 3, 1))
				c = c:Lerp(hot, HOT * light)
			end
			if lift > 0 then
				c = c:Lerp(white, lift)
			end
		end
		out[i], weight[i] = c, w
	end
	return out, weight
end

-- Textures authored for additive light only (no alpha: white on black). A blended image would draw
-- their black, so the card draws the closest texture of ours that has alpha in their place.
local STAND_IN: { [string]: string } = {
	-- Solar Flare pack sparkles (four-point stars): ButterflyDance's glint
	["rbxassetid://1053546634"] = "rbxassetid://94471435227120",
	["rbxassetid://1084970835"] = "rbxassetid://94471435227120",
	-- the Instinct pack's fuzzy speck: SunBreathing's ember dot
	["rbxassetid://11037513578"] = "rbxassetid://94599216225372",
}

local function at(curve: Curve, i: number, r: number): number
	return curve.v[i] + curve.e[i] * r
end

-- ---------------------------------------------------------------- emitters --

local ORIENT = {
	[Enum.ParticleOrientation.FacingCamera] = 1,
	[Enum.ParticleOrientation.FacingCameraWorldUp] = 2,
	[Enum.ParticleOrientation.VelocityParallel] = 3,
	[Enum.ParticleOrientation.VelocityPerpendicular] = 4,
}

local AXIS = {
	[Enum.NormalId.Top] = Vector3.new(0, 1, 0),
	[Enum.NormalId.Bottom] = Vector3.new(0, -1, 0),
	[Enum.NormalId.Right] = Vector3.new(1, 0, 0),
	[Enum.NormalId.Left] = Vector3.new(-1, 0, 0),
	[Enum.NormalId.Front] = Vector3.new(0, 0, -1),
	[Enum.NormalId.Back] = Vector3.new(0, 0, 1),
}

local GRID = {
	[Enum.ParticleFlipbookLayout.None] = 1,
	[Enum.ParticleFlipbookLayout.Grid2x2] = 2,
	[Enum.ParticleFlipbookLayout.Grid4x4] = 4,
	[Enum.ParticleFlipbookLayout.Grid8x8] = 8,
}

type Particle = {
	pos: Vector3, -- world, or local to the source when locked
	vel: Vector3,
	age: number,
	life: number,
	rot: number,
	spin: number,
	rs: number, -- envelope draws, -1..1
	rt: number,
	rq: number,
	frame0: number,
	fps: number,
	label: ImageLabel?,
	layer: number, -- 0 none, 1 behind, 2 in front
	cell: number,
}

type Emitter = {
	attachment: Attachment?,
	part: BasePart?,
	rate: number,
	acc: number,
	lifeMin: number,
	lifeMax: number,
	speedMin: number,
	speedMax: number,
	spreadX: number,
	spreadY: number,
	axis: Vector3,
	inOut: number, -- 0 outward, 1 inward, 2 both
	sphere: boolean,
	surface: boolean,
	accel: Vector3,
	drag: number,
	locked: boolean,
	timeScale: number,
	size: Curve,
	transp: Curve,
	squash: Curve?,
	colour: { Color3 },
	weight: { number }, -- how opaque each colour sample may be drawn (additive light, see sampleColours)
	rotMin: number,
	rotMax: number,
	rsMin: number,
	rsMax: number,
	orient: number,
	light: number,
	zoff: number,
	texture: string,
	grid: number,
	once: boolean,
	pingPong: boolean,
	randomFrame: boolean,
	fpsMin: number,
	fpsMax: number,
	startRandom: boolean,
	rank: number,
	particles: { Particle },
}

local function readEmitter(e: ParticleEmitter, rate: number): Emitter?
	local parent = e.Parent
	local attachment = if parent and parent:IsA("Attachment") then parent else nil
	local part = if parent and parent:IsA("BasePart") then parent else nil
	if not attachment and not part then
		return nil
	end
	local shapeStyleSurface = false
	local sphere = false
	local inOut = 0
	pcall(function()
		sphere = e.Shape == Enum.ParticleEmitterShape.Sphere
		shapeStyleSurface = e.ShapeStyle == Enum.ParticleEmitterShapeStyle.Surface
		inOut = if e.ShapeInOut == Enum.ParticleEmitterShapeInOut.Inward
			then 1
			elseif e.ShapeInOut == Enum.ParticleEmitterShapeInOut.InAndOut then 2
			else 0
	end)
	local squash: Curve? = nil
	for _, k in e.Squash.Keypoints do
		if math.abs(k.Value) > 0.01 or k.Envelope > 0.01 then
			squash = sampleNumbers(e.Squash)
			break
		end
	end
	local fps = NumberRange.new(1)
	local startRandom = false
	pcall(function()
		fps = e.FlipbookFramerate
		startRandom = e.FlipbookStartRandom
	end)
	local colour, weight = sampleColours(e.Color, e.LightEmission, e.Brightness)
	return {
		attachment = attachment,
		part = part,
		rate = e.Rate * rate,
		acc = math.random(),
		lifeMin = e.Lifetime.Min,
		lifeMax = math.max(e.Lifetime.Max, e.Lifetime.Min),
		speedMin = e.Speed.Min,
		speedMax = math.max(e.Speed.Max, e.Speed.Min),
		spreadX = math.rad(e.SpreadAngle.X),
		spreadY = math.rad(e.SpreadAngle.Y),
		axis = AXIS[e.EmissionDirection] or Vector3.yAxis,
		inOut = inOut,
		sphere = sphere,
		surface = shapeStyleSurface,
		accel = e.Acceleration,
		drag = e.Drag,
		locked = e.LockedToPart,
		timeScale = e.TimeScale,
		size = sampleNumbers(e.Size),
		transp = sampleNumbers(e.Transparency),
		squash = squash,
		colour = colour,
		weight = weight,
		rotMin = e.Rotation.Min,
		rotMax = math.max(e.Rotation.Max, e.Rotation.Min),
		rsMin = e.RotSpeed.Min,
		rsMax = math.max(e.RotSpeed.Max, e.RotSpeed.Min),
		orient = ORIENT[e.Orientation] or 1,
		light = e.LightEmission,
		zoff = e.ZOffset,
		texture = STAND_IN[e.Texture] or e.Texture,
		grid = GRID[e.FlipbookLayout] or 1,
		once = e.FlipbookMode == Enum.ParticleFlipbookMode.OneShot,
		pingPong = e.FlipbookMode == Enum.ParticleFlipbookMode.PingPong,
		randomFrame = e.FlipbookMode == Enum.ParticleFlipbookMode.Random,
		fpsMin = fps.Min,
		fpsMax = math.max(fps.Max, fps.Min),
		startRandom = startRandom,
		rank = 1,
		particles = {},
	}
end

local function sourceCFrame(em: Emitter): CFrame
	local att = em.attachment
	if att then
		return att.WorldCFrame
	end
	return (em.part :: BasePart).CFrame
end

-- a unit vector spread round `dir` by up to sx / sy radians about two axes across it
local function spread(dir: Vector3, sx: number, sy: number): Vector3
	if sx <= 0 and sy <= 0 then
		return dir
	end
	local across = if math.abs(dir.Y) < 0.95
		then dir:Cross(Vector3.yAxis).Unit
		else dir:Cross(Vector3.xAxis).Unit
	local other = dir:Cross(across).Unit
	local a = (math.random() * 2 - 1) * sx
	local b = (math.random() * 2 - 1) * sy
	local turned = CFrame.fromAxisAngle(across, a) * CFrame.fromAxisAngle(other, b)
	return turned:VectorToWorldSpace(dir)
end

local function randomUnit(): Vector3
	local z = math.random() * 2 - 1
	local a = math.random() * math.pi * 2
	local r = math.sqrt(1 - z * z)
	return Vector3.new(r * math.cos(a), r * math.sin(a), z)
end

local function spawn(em: Emitter)
	local cf = sourceCFrame(em)
	local localPos = Vector3.zero
	local localDir = em.axis
	local part = em.part
	if part and not em.attachment then
		local half = part.Size / 2
		if em.sphere then
			local u = randomUnit()
			local r = if em.surface then 1 else math.random() ^ (1 / 3)
			localPos = u * half * r
			localDir = u
		elseif em.surface then
			-- a point on one face of the box, the face chosen by area
			local s = part.Size
			local ax, ay, az = s.Y * s.Z, s.X * s.Z, s.X * s.Y
			local pick = math.random() * (ax + ay + az)
			local sign = if math.random() < 0.5 then -1 else 1
			local rx, ry, rz = math.random() - 0.5, math.random() - 0.5, math.random() - 0.5
			if pick < ax then
				localPos = Vector3.new(sign * half.X, ry * s.Y, rz * s.Z)
			elseif pick < ax + ay then
				localPos = Vector3.new(rx * s.X, sign * half.Y, rz * s.Z)
			else
				localPos = Vector3.new(rx * s.X, ry * s.Y, sign * half.Z)
			end
		else
			localPos = Vector3.new(
				(math.random() - 0.5) * part.Size.X,
				(math.random() - 0.5) * part.Size.Y,
				(math.random() - 0.5) * part.Size.Z
			)
		end
	end
	if em.inOut == 1 or (em.inOut == 2 and math.random() < 0.5) then
		localDir = -localDir
	end
	localDir = spread(localDir, em.spreadX, em.spreadY)
	local speed = em.speedMin + (em.speedMax - em.speedMin) * math.random()
	local life = em.lifeMin + (em.lifeMax - em.lifeMin) * math.random()
	if life <= 0 then
		return
	end
	local grid = em.grid
	local frames = grid * grid
	local p: Particle = {
		pos = if em.locked then localPos else cf:PointToWorldSpace(localPos),
		vel = if em.locked then localDir * speed else cf:VectorToWorldSpace(localDir) * speed,
		age = 0,
		life = life,
		rot = em.rotMin + (em.rotMax - em.rotMin) * math.random(),
		spin = em.rsMin + (em.rsMax - em.rsMin) * math.random(),
		rs = math.random() * 2 - 1,
		rt = math.random() * 2 - 1,
		rq = math.random() * 2 - 1,
		frame0 = if em.startRandom and frames > 1 then math.random(0, frames - 1) else 0,
		fps = em.fpsMin + (em.fpsMax - em.fpsMin) * math.random(),
		label = nil,
		layer = 0,
		cell = -1,
	}
	table.insert(em.particles, p)
end

-- ------------------------------------------------------------------ sprites --

type Layer = { frame: Frame, free: { ImageLabel } }

local function newLayer(viewport: ViewportFrame, name: string, z: number): Layer
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.AnchorPoint = viewport.AnchorPoint
	f.Position = viewport.Position
	f.Size = viewport.Size
	f.ZIndex = z
	f.Active = false
	f.Parent = viewport.Parent
	return { frame = f, free = {} }
end

local function take(layer: Layer, texture: string, z: number): ImageLabel
	local label = table.remove(layer.free)
	if not label then
		label = Instance.new("ImageLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.ScaleType = Enum.ScaleType.Stretch
		label.Active = false
		label.Parent = layer.frame
	end
	local l = label :: ImageLabel
	l.Image = texture
	l.ImageRectSize = Vector2.zero
	l.ImageRectOffset = Vector2.zero
	l.ZIndex = z
	l.Visible = true
	return l
end

local function give(layer: Layer, label: ImageLabel)
	label.Visible = false
	table.insert(layer.free, label)
end

-- ------------------------------------------------------------------- attach --

local function brighten(c: Color3, k: number): Color3
	return Color3.new(math.min(c.R * k, 1), math.min(c.G * k, 1), math.min(c.B * k, 1))
end

local function overdrive(c: Color3, k: number): Color3
	return Color3.new(c.R * k, c.G * k, c.B * k)
end

--- The aura key a hero wears in the world (nil when it wears none).
function CardAura.keyFor(heroId: string?): string?
	if not heroId then
		return nil
	end
	return AuraConfig.ByHero[heroId]
end

--- Put hero `heroId`'s own aura on `model` (a hero already standing in `viewport`'s WorldModel, seen by
--- `camera`). Returns nil when the hero wears no aura or its template is not in the place.
function CardAura.attach(
	viewport: ViewportFrame,
	model: Model,
	camera: Camera,
	heroId: string,
	opts: Opts?
): Handle?
	local key = CardAura.keyFor(heroId)
	if not key then
		return nil
	end
	local o: Opts = opts or {}
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local heroHeight = math.max(model:GetExtentsSize().Y, 4)
	local before: { [Instance]: boolean } = {}
	for _, d in model:GetDescendants() do
		before[d] = true
	end
	local live = HeroAura.cost(key)
	local cap = o.maxLive or DEFAULT_MAX
	local rate = (o.density or 1) * (if live > cap then cap / live else 1)
	local ok, aura = pcall(HeroAura.attach, model, key, 1, 1)
	if not ok or not aura then
		return nil
	end
	local handle = aura :: HeroAura.Handle

	-- carriers: held on their body part here (anchored, no weld), turned at their Spin
	type Carrier = { part: BasePart, body: BasePart, rel: CFrame, spin: Vector3? }
	local carriers: { Carrier } = {}
	local emitters: { Emitter } = {}
	type Board = {
		node: Instance,
		image: string,
		colour: Color3,
		alpha: number,
		w: number,
		h: number,
		label: ImageLabel?,
	}
	local boards: { Board } = {}
	local lights: { Color3 } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Weld") and not before[d] and d.Part0 and d.Part1 then
			local part = d.Part1 :: BasePart
			local spin = part:GetAttribute("Spin")
			table.insert(carriers, {
				part = part,
				body = d.Part0 :: BasePart,
				rel = d.C0,
				spin = if typeof(spin) == "Vector3" and spin.Magnitude > 0 then spin else nil,
			})
		end
	end
	for _, c in carriers do
		local weld = c.part:FindFirstChildOfClass("Weld")
		if weld then
			weld:Destroy()
		end
		c.part.Anchored = true
		c.part.CanCollide = false
		c.part.CFrame = c.body.CFrame * c.rel
	end
	-- design/auras.json "card": an emitter that reads wrong as flat sprites on a card is thinned or left
	-- off HERE only (Aizen's pressure streaks shot up like smoke from the floor); the world keeps it
	local tame = (AuraConfig :: any).Card and (AuraConfig :: any).Card[key]
	for _, d in model:GetDescendants() do
		local share: number? = nil
		if tame and d:IsA("ParticleEmitter") then
			local parent = d.Parent
			share = tame[(if parent then parent.Name else "") .. "." .. d.Name] or tame[d.Name]
		end
		if d:IsA("ParticleEmitter") and d.Enabled and share ~= 0 then
			local em = readEmitter(d, rate * (share or 1))
			if em then
				table.insert(emitters, em)
			end
		elseif d:IsA("SurfaceGui") and d.Enabled then
			local part = (d.Adornee or d.Parent) :: Instance?
			if part and part:IsA("BasePart") then
				for _, g in d:GetChildren() do
					if g:IsA("ImageLabel") and g.Visible and g.Image ~= "" then
						local decal = Instance.new("Decal")
						decal.Name = "CardPlate"
						decal.Face = d.Face
						decal.Texture = g.Image
						-- overdriven past 1 (a viewport takes it): the plate is unlit and blooms in the world,
						-- a viewport lights it flatly and has no bloom
						decal.Color3 = overdrive(g.ImageColor3, d.Brightness * PLATE_GAIN)
						decal.Transparency = g.ImageTransparency
						decal.Parent = part
						-- a decal draws in a viewport only on a part that is not fully transparent
						part.Transparency = math.min(part.Transparency, 0.999)
					end
				end
			end
		elseif d:IsA("BillboardGui") and d.Enabled then
			local node = d.Adornee or d.Parent
			local img = d:FindFirstChildWhichIsA("ImageLabel")
			if node and img and img.Image ~= "" then
				table.insert(boards, {
					node = node,
					image = img.Image,
					colour = brighten(img.ImageColor3, d.Brightness),
					alpha = img.ImageTransparency,
					w = d.Size.X.Scale,
					h = d.Size.Y.Scale,
					label = nil,
				})
			end
		elseif d:IsA("PointLight") or d:IsA("SpotLight") or d:IsA("SurfaceLight") then
			if (d :: Light).Enabled then
				table.insert(lights, (d :: Light).Color)
			end
		end
	end

	-- emitters draw in their ZOffset order (higher on top), then in template order
	local order = table.clone(emitters)
	table.sort(order, function(a, b)
		return a.zoff < b.zoff
	end)
	for i, em in order do
		em.rank = i + 1
	end

	-- the aura's light on the hero
	local ambient0, light0 = viewport.Ambient, viewport.LightColor
	if #lights > 0 then
		local r, g, b = 0, 0, 0
		for _, c in lights do
			r += c.R
			g += c.G
			b += c.B
		end
		local mix = Color3.new(r / #lights, g / #lights, b / #lights)
		local k = o.tint or 0.22
		viewport.Ambient = ambient0:Lerp(mix, k)
		viewport.LightColor = light0:Lerp(mix, k * 0.8)
	end

	local back = newLayer(viewport, "AuraBack", viewport.ZIndex - 1)
	local front = newLayer(viewport, "AuraFront", viewport.ZIndex + 1)
	local alphaAll = o.alpha or 1
	local spinT = 0

	local function holdCarriers(t: number)
		for _, c in carriers do
			local cf = c.body.CFrame * c.rel
			local spin = c.spin
			if spin then
				cf *= CFrame.Angles(spin.X * t, spin.Y * t, spin.Z * t)
			end
			c.part.CFrame = cf
		end
	end

	local function simulate(dt: number)
		for _, em in emitters do
			local edt = dt * em.timeScale
			if em.rate > 0 then
				em.acc += em.rate * edt
				while em.acc >= 1 do
					em.acc -= 1
					spawn(em)
				end
			end
			local list = em.particles
			local accel = em.accel
			local localAccel = accel
			if em.locked and accel.Magnitude > 0 then
				localAccel = sourceCFrame(em):VectorToObjectSpace(accel)
			end
			local drag = if em.drag > 0 then 2 ^ (-em.drag * edt) else 1
			local i = 1
			while i <= #list do
				local p = list[i]
				p.age += edt
				if p.age >= p.life then
					local label = p.label
					if label then
						give(if p.layer == 2 then front else back, label)
					end
					list[i] = list[#list]
					list[#list] = nil
				else
					p.vel = (p.vel + (if em.locked then localAccel else accel) * edt) * drag
					p.pos += p.vel * edt
					p.rot += p.spin * edt
					i += 1
				end
			end
		end
	end

	-- geometry is worked out in the viewport's drawn pixels, then written as shares of the layer
	local function render()
		local size = viewport.AbsoluteSize
		local W, H = size.X, size.Y
		if W <= 0 or H <= 0 then
			return
		end
		local cam = camera.CFrame
		local camPos = cam.Position
		local focal = (H / 2) / math.tan(math.rad(camera.FieldOfView / 2))
		local hw, hh = W / 2, H / 2
		local rootDepth = -cam:PointToObjectSpace(root.Position).Z
		local upWorld = Vector3.yAxis

		local function project(p: Vector3): (number, number, number)
			local q = cam:PointToObjectSpace(p)
			local depth = -q.Z
			if depth < 0.05 then
				return 0, 0, -1
			end
			return hw + q.X / depth * focal, hh - q.Y / depth * focal, depth
		end

		for _, em in emitters do
			local src = if em.locked then sourceCFrame(em) else nil
			local grid = em.grid
			local cellPx = FLIP_PX / grid
			local frames = grid * grid
			for _, p in em.particles do
				local world = if src then src:PointToWorldSpace(p.pos) else p.pos
				local x, y, depth = project(world)
				local label = p.label
				if depth <= 0 then
					if label then
						label.Visible = false
					end
					continue
				end
				local f = math.clamp(p.age / p.life, 0, 1)
				local i = math.floor(f * (SAMPLES - 1) + 0.5) + 1
				local s = math.max(at(em.size, i, p.rs), 0)
				local alpha = (1 - math.clamp(at(em.transp, i, p.rt), 0, 1))
					* em.weight[i]
					* alphaAll
				if s <= 0.001 or alpha <= 0.01 then
					if label then
						label.Visible = false
					end
					continue
				end
				local px = 2 * s / depth * focal -- a particle of Size s is 2 s studs across
				local w, h = px, px
				local sq = em.squash
				if sq then
					local q = at(sq, i, p.rq)
					w, h = px * 2 ^ -q, px * 2 ^ q
				end
				local rotation = p.rot
				local orient = em.orient
				if orient == 2 then
					-- upright in the world: the screen angle of world up at this point
					local ux, uy = project(world + upWorld * 0.25)
					rotation += math.deg(math.atan2(ux - x, -(uy - y)))
				elseif orient == 3 or orient == 4 then
					local vel = if src then src:VectorToWorldSpace(p.vel) else p.vel
					if vel.Magnitude < 1e-3 then
						vel = (if src then src else sourceCFrame(em)):VectorToWorldSpace(em.axis)
					end
					local dir = vel.Unit
					local ex, ey = project(world + dir * 0.25)
					local dx, dy = ex - x, ey - y
					local len = math.sqrt(dx * dx + dy * dy)
					local full = 0.25 / depth * focal
					if orient == 3 then
						-- the texture's up runs along the velocity, foreshortened with it
						if len > 1e-3 then
							rotation = math.deg(math.atan2(dx, -dy))
							h *= math.clamp(len / full, 0.05, 1)
						end
					else
						-- flat, facing along the velocity: an ellipse whose short axis is the velocity's
						local view = (world - camPos).Unit
						local k = math.abs(dir:Dot(view))
						if len > 1e-3 and k < 0.98 then
							rotation = math.deg(math.atan2(dx, -dy))
							h = px * math.max(k, 0.04)
							w = px
						end
					end
				end
				-- in front of the hero or behind him (ZOffset pulls a particle toward the camera)
				local layer = if depth - em.zoff < rootDepth - 0.2 then 2 else 1
				if em.light > 0 and w > HUGE * heroHeight / depth * focal then
					-- a huge additive sprite (a solar flare twice his height) glows behind him
					layer = 1
					alpha *= 1 - (1 - HUGE_ALPHA) * em.light
				elseif layer == 2 and em.light > 0 then
					alpha *= 1 - FRONT_ADDITIVE * em.light
				end
				if not label or p.layer ~= layer then
					if label then
						give(if p.layer == 2 then front else back, label)
					end
					label = take(if layer == 2 then front else back, em.texture, em.rank)
					p.label = label
					p.layer = layer
					p.cell = -1
				end
				local l = label :: ImageLabel
				if frames > 1 then
					local cell: number
					if em.once then
						cell = math.min(math.floor(f * frames), frames - 1)
					elseif em.randomFrame then
						cell = (p.frame0 + math.floor(p.age * p.fps) * 7) % frames
					elseif em.pingPong then
						local n = math.floor(p.age * p.fps + p.frame0) % (2 * frames - 2)
						cell = if n < frames then n else 2 * frames - 2 - n
					else
						cell = (p.frame0 + math.floor(p.age * p.fps)) % frames
					end
					if cell ~= p.cell then
						p.cell = cell
						l.ImageRectSize = Vector2.new(cellPx, cellPx)
						l.ImageRectOffset =
							Vector2.new((cell % grid) * cellPx, (cell // grid) * cellPx)
					end
				end
				-- in shares of the layer (the viewport's size): right under any UIScale the store sits in
				l.Position = UDim2.fromScale(x / W, y / H)
				l.Size = UDim2.fromScale(w / W, h / H)
				l.Rotation = rotation
				l.ImageColor3 = em.colour[i]
				l.ImageTransparency = 1 - alpha
				l.Visible = true
			end
		end

		for _, b in boards do
			local node = b.node
			local pos = if node:IsA("Attachment")
				then node.WorldPosition
				elseif node:IsA("BasePart") then node.Position
				else nil
			if not pos then
				continue
			end
			local x, y, depth = project(pos)
			if depth <= 0 then
				continue
			end
			local label = b.label
			if not label then
				label = take(front, b.image, 999)
				b.label = label
			end
			local l = label :: ImageLabel
			l.Position = UDim2.fromScale(x / W, y / H)
			l.Size = UDim2.fromScale(b.w / depth * focal / W, b.h / depth * focal / H)
			l.ImageColor3 = b.colour
			l.ImageTransparency = 1 - (1 - b.alpha) * alphaAll
		end
	end

	-- the aura is already full when the card opens
	holdCarriers(0)
	local warm = o.prewarm or 2
	local steps = math.floor(warm * 30)
	for _ = 1, steps do
		simulate(1 / 30)
	end
	spinT = 0

	local lastT: number? = nil
	local stopped = false
	return {
		key = key,
		step = function(t: number)
			if stopped then
				return
			end
			local dt = if lastT then math.clamp(t - lastT, 0, 0.1) else 0
			lastT = t
			spinT += dt
			holdCarriers(spinT)
			simulate(dt)
			render()
		end,
		stop = function()
			if stopped then
				return
			end
			stopped = true
			handle.stop()
			back.frame:Destroy()
			front.frame:Destroy()
			viewport.Ambient = ambient0
			viewport.LightColor = light0
		end,
	}
end

return CardAura
