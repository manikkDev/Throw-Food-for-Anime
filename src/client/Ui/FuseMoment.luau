--!strict
-- FuseMoment - the fuse cinematic (owner 2026-11-28: "a better way to show the fuse animation, the
-- star thingy, in a professional way, and when it gets fused the card should be unique and flashy").
-- One moment per fuse that lands, queued, over every page (its own ScreenGui, DisplayOrder 55: over
-- the pages, the toasts and the screen fade; under the purchase celebration):
--
--   1 GATHER   the identical heroes deal in as cards side by side, the stars they carry over them,
--              the title FUSION slams in
--   2 CHARGE   the cards tremble and glow, sparks are drawn into the middle, a ring tightens, then
--              the outer cards are pulled into the middle one in a spin (fuse_charge)
--   3 BURST    white flash, a shockwave ring, a starburst, the screen shakes (fuse_burst)
--   4 REVEAL   the FUSED card: bigger, its rarity frame with a holo foil sweeping through it, a
--              turning rim in its star rank's colours (gold / platinum / prism), the hero full length
--              striking a pose with his own aura; the stars it already had light up, the NEW star
--              slams on from above, the rank's name, the income counting from the old to the new
--   5 SETTLE   a tap (or SETTLE_SECONDS) sends the card flying onto the hero's row, where its badge
--              star lands (`landed`, Pages/Squad)
--
-- Canvas units are 1280 x 720, scaled to the screen (letterboxed). Nothing turning crosses the
-- screen's edge (a rotated image that crosses a clipping edge is not drawn at all). It never errors:
-- a missing hero model, aura or icon only shows less.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Format = require(ReplicatedStorage.Shared.Core.Format)
local CardAura = require(script.Parent.CardAura)
local CardReveal = require(script.Parent.CardReveal)
local Screens = require(script.Parent.Screens)
local Viewports = require(script.Parent.Viewports)

local FuseMoment = {}

export type Info = {
	heroId: string,
	name: string,
	rarity: string, -- a Rarity, or "Premium"
	stars: number, -- the stars AFTER the fuse
	maxStars: number,
	count: number?, -- how many heroes went in (default 3)
	incomeFrom: number?, -- income per second before / after (the count-up)
	incomeTo: number?,
	mult: number?, -- the income multiplier one star gives (the chip)
	target: GuiObject?, -- where the card lands (the row's star badge); nil: it fades out
	landed: (() -> ())?, -- called when the card reaches the target (or fades)
}

local REF_W, REF_H = 1280, 720
local ORDER = 55
local DEAL_GAP = 250 -- canvas px between the dealt cards' centres
local SMALL = 0.74 -- the dealt cards' scale
local BIG = 1.15 -- the fused card's scale
local CARD_Y = 412
local CHARGE = 1.15
local SETTLE_SECONDS = 7
local TAP_AFTER = 1.3 -- seconds into the reveal before a tap closes it
local AURA_MAX = if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	then 90
	else 150

local FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
local INK = Color3.fromHex("0D0F2B")
local WHITE = Color3.new(1, 1, 1)
local GREEN = Color3.fromHex("DDF25A")

-- the star ranks: what a hero is called at 1 / 2 / 3 stars and the colours its card wears
type Rank = { name: string, colours: { Color3 }, glow: Color3, prism: boolean, sting: string }
local RANKS: { Rank } = {
	{
		name = "AWAKENED",
		colours = {
			Color3.fromHex("FFB01F"),
			Color3.fromHex("FFF4B8"),
			Color3.fromHex("FF7A1A"),
			Color3.fromHex("FFF4B8"),
		},
		glow = Color3.fromHex("FFC94A"),
		prism = false,
		sting = "reveal_rare",
	},
	{
		name = "ASCENDED",
		colours = {
			Color3.fromHex("4FD8FF"),
			Color3.fromHex("FFFFFF"),
			Color3.fromHex("A98BFF"),
			Color3.fromHex("FFFFFF"),
		},
		glow = Color3.fromHex("8FE8FF"),
		prism = false,
		sting = "reveal_epic",
	},
	{
		name = "TRANSCENDENT",
		colours = {
			Color3.fromHex("FF5E7E"),
			Color3.fromHex("FFD25C"),
			Color3.fromHex("6CFF8E"),
			Color3.fromHex("5CC8FF"),
			Color3.fromHex("C77DFF"),
			Color3.fromHex("FF5E7E"),
		},
		glow = Color3.fromHex("FF9CF0"),
		prism = true,
		sting = "reveal_legendary",
	},
}

--- The look of star rank `stars` (clamped to the ranks there are; nil at 0).
function FuseMoment.rank(stars: number): Rank?
	if stars <= 0 then
		return nil
	end
	return RANKS[math.clamp(stars, 1, #RANKS)]
end

--- A ColorSequence through the rank's colours (the turning rim, the title).
function FuseMoment.sequence(stars: number): ColorSequence
	local rank = FuseMoment.rank(stars) or RANKS[1]
	local points = {}
	local n = #rank.colours
	for i, colour in rank.colours do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / (n - 1), colour))
	end
	return ColorSequence.new(points)
end

-- ----------------------------------------------------------------- building --

local function apply(object: Instance, props: { [string]: any }?)
	if props then
		for key, value in props do
			(object :: any)[key] = value
		end
	end
end

local function frame(parent: Instance, props: { [string]: any }?): Frame
	local made = Instance.new("Frame")
	made.BorderSizePixel = 0
	made.BackgroundTransparency = 1
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	apply(made, props)
	made.Parent = parent
	return made
end

local function image(parent: Instance, key: string, props: { [string]: any }?): ImageLabel
	local made = Instance.new("ImageLabel")
	made.BorderSizePixel = 0
	made.BackgroundTransparency = 1
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Image = Screens.icon(key)
	apply(made, props)
	made.Parent = parent
	return made
end

local function label(
	parent: Instance,
	text: string,
	size: number,
	props: { [string]: any }?
): TextLabel
	local made = Instance.new("TextLabel")
	made.BorderSizePixel = 0
	made.BackgroundTransparency = 1
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.FontFace = FONT
	made.Text = text
	made.TextSize = size
	made.TextColor3 = WHITE
	made.TextScaled = false
	apply(made, props)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Stroke"
	stroke.Color = INK
	stroke.Thickness = math.max(2, size / 14)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = made
	made.Parent = parent
	return made
end

local function corner(parent: Instance, radius: number)
	local made = Instance.new("UICorner")
	made.CornerRadius = UDim.new(0, radius)
	made.Parent = parent
end

local function scaleOn(object: GuiObject, value: number): UIScale
	local made = Instance.new("UIScale")
	made.Scale = value
	made.Parent = object
	return made
end

local function tween(
	object: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local t = TweenService:Create(
		object,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		goal
	)
	t:Play()
	return t
end

local function at(x: number, y: number): UDim2
	return UDim2.fromOffset(x, y)
end

-- one hero card, authored at 240 x 336 like the reveal card (tools/ui: Celebrate RevealCard)
type Card = {
	root: Frame,
	scale: UIScale,
	viewport: ViewportFrame,
	flash: Frame,
	foil: ImageLabel,
	sweep: UIGradient,
	banner: TextLabel,
}

local function buildCard(parent: Instance, info: Info, bannerText: string): Card
	local tier = info.rarity
	local root = frame(parent, { Name = "Card", Size = at(240, 336), ZIndex = 10 })
	local scale = scaleOn(root, 1)
	-- the drop shadow and the dark body under the art's open window
	local shadow = frame(root, {
		Name = "Shadow",
		Size = UDim2.new(1, -6, 1, -6),
		Position = UDim2.new(0.5, 8, 0.5, 12),
		BackgroundTransparency = 0.45,
		BackgroundColor3 = Color3.new(0, 0, 0),
		ZIndex = 9,
	})
	corner(shadow, 18)
	local body = frame(root, {
		Name = "Body",
		Size = UDim2.new(1, -10, 1, -10),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 0,
		BackgroundColor3 = Color3.fromHex("0B0D24"),
		ZIndex = 10,
	})
	corner(body, 14)
	image(root, "CardPortraitBg", {
		Name = "PortraitBg",
		AnchorPoint = Vector2.zero,
		Position = at(14, 14),
		Size = at(212, 192),
		ImageColor3 = CardReveal.PORTRAIT_TINT[tier] or WHITE,
		ZIndex = 11,
	})
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Hero"
	viewport.AnchorPoint = Vector2.zero
	viewport.Position = at(14, 14)
	viewport.Size = at(212, 192)
	viewport.BackgroundTransparency = 1
	viewport.ZIndex = 12
	-- the card art is its own frame: Viewports must not inset it into a tile
	viewport:SetAttribute("Framed", true)
	viewport.Parent = root
	image(root, "CardWindowShade", {
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 13,
	})
	image(root, "CardFrame_" .. tier, {
		Name = "FrameArt",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 14,
	})
	local name = label(root, info.name:upper(), 26, {
		Name = "HeroName",
		Position = at(120, 251),
		Size = at(200, 40),
		TextScaled = true,
		ZIndex = 15,
	})
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = 28
	cap.Parent = name
	local bannerArt = image(root, "CardBanner_" .. tier, {
		Name = "BannerArt",
		Position = at(120, 305),
		Size = at(197, 45),
		ZIndex = 15,
	})
	local banner = label(bannerArt, bannerText, 20, {
		Name = "BannerText",
		Position = UDim2.new(0.5, 0, 0, 20),
		Size = at(150, 24),
		ZIndex = 16,
	})
	local foil = image(root, "CardFoil", {
		Name = "Foil",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		ImageTransparency = 1,
		ZIndex = 17,
	})
	-- the holo foil stays on the card: a bright band sweeps THROUGH it (as on the reveal card)
	local sweep = Instance.new("UIGradient")
	sweep.Name = "FoilSweep"
	sweep.Rotation = 35
	sweep.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.36, 1),
		NumberSequenceKeypoint.new(0.5, 0),
		NumberSequenceKeypoint.new(0.64, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sweep.Parent = foil
	local flash = frame(root, {
		Name = "Flash",
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = WHITE,
		ZIndex = 18,
	})
	corner(flash, 14)
	return {
		root = root,
		scale = scale,
		viewport = viewport,
		flash = flash,
		foil = foil,
		sweep = sweep,
		banner = banner,
	}
end

-- a row of star pips: `lit` of `total` filled. Returns the stars in order.
local function starRow(
	parent: Instance,
	total: number,
	lit: number,
	side: number,
	gap: number,
	pos: UDim2,
	z: number
): { ImageLabel }
	local width = total * side + (total - 1) * gap
	local row =
		frame(parent, { Name = "Stars", Size = at(width, side), Position = pos, ZIndex = z })
	local out = {}
	for i = 1, total do
		local x = (i - 1) * (side + gap) + side / 2
		-- a dark socket under every star, so an empty slot still reads as a slot
		image(row, "IconStar", {
			Name = `Socket{i}`,
			Position = at(x, side / 2),
			Size = at(side, side),
			ImageColor3 = Color3.fromHex("3A3F72"),
			ImageTransparency = 0.35,
			ZIndex = z,
		})
		local star = image(row, "IconStar", {
			Name = `Star{i}`,
			Position = at(x, side / 2),
			Size = at(side, side),
			ImageTransparency = if i <= lit then 0 else 1,
			ZIndex = z + 1,
		})
		table.insert(out, star)
	end
	return out
end

-- ------------------------------------------------------------------- playing --

local queue: { Info } = {}
local running = false

local function play(info: Info)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local rank = FuseMoment.rank(info.stars) or RANKS[1]
	local count = math.max(2, info.count or 3)
	local alive = true
	local cleanups: { () -> () } = {}

	local gui = Instance.new("ScreenGui")
	gui.Name = "FuseMoment"
	gui.DisplayOrder = ORDER
	gui.IgnoreGuiInset = true
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- the backdrop eats every click: nothing on the page behind can be pressed through it
	local scrim = Instance.new("TextButton")
	scrim.Name = "Scrim"
	scrim.Text = ""
	scrim.AutoButtonColor = false
	scrim.BorderSizePixel = 0
	scrim.Size = UDim2.fromScale(1, 1)
	scrim.BackgroundColor3 = Color3.fromHex("05061A")
	scrim.BackgroundTransparency = 1
	scrim.ZIndex = 1
	scrim.Parent = gui
	local whiteout = frame(gui, {
		Name = "Whiteout",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		BackgroundColor3 = WHITE,
		ZIndex = 90,
	})
	local canvas = frame(gui, {
		Name = "Canvas",
		Size = at(REF_W, REF_H),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 2,
	})
	local canvasScale = scaleOn(canvas, 1)
	local function fit()
		local view = gui.AbsoluteSize
		if view.X > 0 and view.Y > 0 then
			canvasScale.Scale = math.min(view.X / REF_W, view.Y / REF_H)
		end
	end
	gui.Parent = playerGui
	fit()
	local resized = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	table.insert(cleanups, function()
		resized:Disconnect()
	end)
	local blur = Instance.new("BlurEffect")
	blur.Name = "FuseBlur"
	blur.Size = 0
	blur.Parent = Lighting
	tween(blur, 0.4, { Size = 14 })
	tween(scrim, 0.35, { BackgroundTransparency = 0.08 })

	-- the stage behind the cards: rays and a sunburst turning the other way, a breathing glow
	local glow = image(canvas, "FxGlow", {
		Name = "Glow",
		Position = at(640, CARD_Y),
		Size = at(520, 520),
		ImageColor3 = rank.glow,
		ImageTransparency = 1,
		ZIndex = 3,
	})
	local rays = image(canvas, "FxRays", {
		Name = "Rays",
		Position = at(640, CARD_Y),
		Size = at(660, 660),
		ImageColor3 = rank.glow,
		ImageTransparency = 1,
		ZIndex = 4,
	})
	local burst = image(canvas, "FxSunburst", {
		Name = "Sunburst",
		Position = at(640, CARD_Y),
		Size = at(560, 560),
		ImageColor3 = WHITE,
		ImageTransparency = 1,
		ZIndex = 5,
	})
	local ring = image(canvas, "FxRing", {
		Name = "Ring",
		Position = at(640, CARD_Y),
		Size = at(520, 520),
		ImageColor3 = rank.glow,
		ImageTransparency = 1,
		ZIndex = 6,
	})

	-- the title
	local title = label(canvas, "FUSION", 76, {
		Name = "Title",
		Position = at(640, 66),
		Size = at(900, 84),
		ZIndex = 40,
	})
	local titleShade = Instance.new("UIGradient")
	titleShade.Color = FuseMoment.sequence(info.stars)
	titleShade.Rotation = 90
	titleShade.Parent = title
	local titleScale = scaleOn(title, 2.4)
	title.TextTransparency = 1
	local sub = label(canvas, `{count} x {info.name:upper()}`, 30, {
		Name = "Sub",
		Position = at(640, 116),
		Size = at(900, 36),
		TextTransparency = 1,
		ZIndex = 40,
	})
	local subStroke = sub:FindFirstChild("Stroke") :: UIStroke
	subStroke.Transparency = 1

	-- the loop: everything that moves on its own every frame
	local t0 = os.clock()
	local state = {
		tremble = 0,
		spin = 14, -- degrees a second of the rays
		pulse = false, -- the glow breathing (the reveal)
		rim = nil :: UIGradient?,
		foil = nil :: UIGradient?,
		bob = nil :: Frame?,
		showStep = nil :: ((number) -> ())?,
		revealAt = 0,
		sparks = 0, -- sparks a second rising round the fused card
		sparkAcc = 0,
		pulling = 0, -- sparks a second drawn INTO the middle (the charge)
		pullAcc = 0,
		cards = {} :: { Frame },
		homes = {} :: { [Frame]: UDim2 },
	}
	local function spark(from: Vector2, to: Vector2, seconds: number, size: number, colour: Color3)
		local bit = image(canvas, if math.random() < 0.5 then "FxTwinkle" else "IconStar", {
			Name = "Spark",
			Position = at(from.X, from.Y),
			Size = at(size, size),
			ImageColor3 = colour,
			Rotation = math.random(0, 360),
			ZIndex = 30,
		})
		tween(bit, seconds, {
			Position = at(to.X, to.Y),
			Size = at(size * 0.3, size * 0.3),
			ImageTransparency = 1,
			Rotation = bit.Rotation + math.random(-160, 160),
		})
		task.delay(seconds + 0.05, function()
			bit:Destroy()
		end)
	end
	local last = os.clock()
	local loop = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		local t = now - t0
		rays.Rotation = (rays.Rotation + state.spin * dt) % 360
		burst.Rotation = (burst.Rotation - state.spin * 0.6 * dt) % 360
		ring.Rotation = (ring.Rotation + 40 * dt) % 360
		for _, card in state.cards do
			local home = state.homes[card]
			if home and card.Parent then
				local j = state.tremble
				card.Position = home
					+ UDim2.fromOffset((math.random() - 0.5) * 2 * j, (math.random() - 0.5) * 2 * j)
			end
		end
		if state.pulse then
			local r = now - state.revealAt
			glow.ImageTransparency = 0.25 + 0.12 * math.sin(r * 2.6)
			glow.Size = at(560 + 30 * math.sin(r * 1.7), 560 + 30 * math.sin(r * 1.7))
		end
		if state.rim then
			state.rim.Rotation = (t * 90) % 360
		end
		if rank.prism then
			titleShade.Offset = Vector2.new(0, math.sin(t * 1.4) * 0.35)
		end
		if state.foil then
			state.foil.Offset = Vector2.new(((t * 0.45) % 2.4) - 1.2, 0)
		end
		if state.bob then
			state.bob.Position = at(640, CARD_Y + math.sin((now - state.revealAt) * 1.6) * 5)
			state.bob.Rotation = math.sin((now - state.revealAt) * 1.1) * 1.4
		end
		if state.showStep then
			state.showStep(now - state.revealAt)
		end
		-- the charge: sparks drawn in from a wide circle to the middle
		state.pullAcc += dt * state.pulling
		while state.pullAcc >= 1 do
			state.pullAcc -= 1
			local a = math.random() * math.pi * 2
			local r = 280 + math.random() * 160
			spark(
				Vector2.new(640 + math.cos(a) * r, CARD_Y + math.sin(a) * r * 0.7),
				Vector2.new(640, CARD_Y),
				0.42,
				math.random(14, 26),
				rank.glow:Lerp(WHITE, math.random() * 0.6)
			)
		end
		-- the reveal: sparks rising round the fused card
		state.sparkAcc += dt * state.sparks
		while state.sparkAcc >= 1 do
			state.sparkAcc -= 1
			local x = 640 + (math.random() - 0.5) * 420
			local y = CARD_Y + 120 + math.random() * 120
			local colour = if rank.prism
				then Color3.fromHSV(math.random(), 0.45, 1)
				else rank.colours[math.random(1, #rank.colours)]
			spark(
				Vector2.new(x, y),
				Vector2.new(x + (math.random() - 0.5) * 60, y - 180 - math.random() * 140),
				1.3 + math.random() * 0.6,
				math.random(10, 22),
				colour
			)
		end
	end)
	table.insert(cleanups, function()
		loop:Disconnect()
	end)

	local function wait(seconds: number)
		task.wait(seconds)
	end
	local function shake(seconds: number, amount: number)
		task.spawn(function()
			local s0 = os.clock()
			while os.clock() - s0 < seconds and canvas.Parent do
				local k = 1 - (os.clock() - s0) / seconds
				canvas.Position = UDim2.new(
					0.5,
					(math.random() - 0.5) * 2 * amount * k,
					0.5,
					(math.random() - 0.5) * 2 * amount * k
				)
				task.wait(0.025)
			end
			canvas.Position = UDim2.fromScale(0.5, 0.5)
		end)
	end

	-- 1 GATHER -------------------------------------------------------------------------------------
	local before = info.stars - 1
	local dealt: { Card } = {}
	local shown = math.min(count, 3)
	for i = 1, shown do
		local x = 640 + (i - (shown + 1) / 2) * DEAL_GAP
		local card = buildCard(canvas, info, "x1")
		card.root.Position = at(x, REF_H + 260)
		card.root.Rotation = (i - (shown + 1) / 2) * 14
		card.scale.Scale = SMALL
		card.flash.BackgroundTransparency = 1
		starRow(card.root, info.maxStars, before, 34, 4, at(120, -4), 20)
		card.banner.Text = (info.rarity):upper()
		Viewports.bright(card.viewport)
		Viewports.hero(card.viewport, info.heroId)
		table.insert(dealt, card)
		task.delay((i - 1) * 0.09, function()
			if not alive then
				return
			end
			Screens.sound("reward_whoosh")
			tween(card.root, 0.5, {
				Position = at(x, CARD_Y),
				Rotation = (i - (shown + 1) / 2) * 4,
			}, Enum.EasingStyle.Back)
		end)
	end
	-- the title slams in
	task.delay(0.25, function()
		tween(title, 0.2, { TextTransparency = 0 })
		tween(titleScale, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
		tween(sub, 0.3, { TextTransparency = 0 })
		tween(subStroke, 0.3, { Transparency = 0 })
		task.delay(0.22, function()
			Screens.sound("banner_slam")
			shake(0.18, 4)
		end)
	end)
	wait(0.85)

	-- 2 CHARGE -------------------------------------------------------------------------------------
	Screens.sound("fuse_charge")
	for _, card in dealt do
		state.homes[card.root] = card.root.Position
		table.insert(state.cards, card.root)
		card.flash.BackgroundColor3 = rank.glow
		tween(
			card.flash,
			CHARGE,
			{ BackgroundTransparency = 0.35 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
	end
	tween(
		glow,
		CHARGE,
		{ ImageTransparency = 0.2, Size = at(380, 380) },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	tween(rays, CHARGE, { ImageTransparency = 0.55 })
	ring.Size = at(620, 620)
	tween(
		ring,
		CHARGE,
		{ ImageTransparency = 0.1, Size = at(150, 150) },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	state.pulling = 26
	local c0 = os.clock()
	task.spawn(function()
		while alive and os.clock() - c0 < CHARGE do
			local k = (os.clock() - c0) / CHARGE
			state.tremble = 1 + 6 * k * k
			state.spin = 14 + 220 * k
			task.wait()
		end
	end)
	wait(CHARGE * 0.62)
	-- the outer cards are pulled into the middle one, spinning in
	local middle = dealt[math.ceil(#dealt / 2)]
	local pull = CHARGE * 0.38
	for _, card in dealt do
		if card ~= middle then
			state.homes[card.root] = nil
			local side = if card.root.Position.X.Offset < 640 then -1 else 1
			tween(card.root, pull, {
				Position = at(640, CARD_Y),
				Rotation = side * 160,
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(card.scale, pull, { Scale = 0.2 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		end
	end
	tween(
		middle.scale,
		pull,
		{ Scale = SMALL * 1.15 },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	middle.flash.BackgroundColor3 = WHITE
	tween(
		middle.flash,
		pull,
		{ BackgroundTransparency = 0 },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	wait(pull)

	-- 3 BURST --------------------------------------------------------------------------------------
	state.pulling = 0
	state.tremble = 0
	table.clear(state.cards)
	for _, card in dealt do
		Viewports.clear(card.viewport)
		card.root:Destroy()
	end
	Screens.sound("fuse_burst")
	Screens.sound("impact_frame")
	whiteout.BackgroundTransparency = 0
	tween(whiteout, 0.6, { BackgroundTransparency = 1 })
	shake(0.4, 12)
	ring.ImageTransparency = 0
	ring.Size = at(120, 120)
	ring.ImageColor3 = WHITE
	tween(ring, 0.6, { Size = at(1500, 1500), ImageTransparency = 1 })
	local wave = image(canvas, "FxRing", {
		Name = "Wave",
		Position = at(640, CARD_Y),
		Size = at(80, 80),
		ImageColor3 = rank.glow,
		ZIndex = 6,
	})
	tween(wave, 0.85, { Size = at(1100, 1100), ImageTransparency = 1 })
	task.delay(0.9, function()
		wave:Destroy()
	end)
	burst.ImageTransparency = 0
	burst.Size = at(200, 200)
	burst.ImageColor3 = rank.glow:Lerp(WHITE, 0.5)
	tween(burst, 0.5, { Size = at(640, 640), ImageTransparency = 0.45 })
	state.spin = 22
	for i = 1, 18 do
		local a = (i / 18) * math.pi * 2
		local r = 260 + math.random() * 200
		spark(
			Vector2.new(640, CARD_Y),
			Vector2.new(640 + math.cos(a) * r, CARD_Y + math.sin(a) * r),
			0.7,
			math.random(18, 34),
			if rank.prism then Color3.fromHSV(i / 18, 0.5, 1) else rank.glow:Lerp(WHITE, 0.4)
		)
	end

	-- 4 REVEAL -------------------------------------------------------------------------------------
	local fused = buildCard(canvas, info, rank.name)
	fused.root.Position = at(640, CARD_Y)
	fused.root.ZIndex = 10
	fused.scale.Scale = BIG * 1.5
	fused.flash.BackgroundTransparency = 0
	fused.foil.ImageTransparency = 0.3
	tween(fused.scale, 0.45, { Scale = BIG }, Enum.EasingStyle.Back)
	tween(fused.flash, 0.5, { BackgroundTransparency = 1 })
	-- the banner wears the rank's colours
	local bannerShade = Instance.new("UIGradient")
	bannerShade.Color = FuseMoment.sequence(info.stars)
	bannerShade.Rotation = 90
	bannerShade.Parent = fused.banner
	-- the turning rim in the rank's colours, and a soft glow behind the card
	local rimFrame = frame(fused.root, {
		Name = "Rim",
		Size = UDim2.new(1, 4, 1, 4),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 19,
	})
	corner(rimFrame, 20)
	local rimStroke = Instance.new("UIStroke")
	rimStroke.Thickness = 5
	rimStroke.Color = WHITE
	rimStroke.Parent = rimFrame
	local rim = Instance.new("UIGradient")
	rim.Color = FuseMoment.sequence(info.stars)
	rim.Parent = rimStroke
	state.rim = rim
	image(fused.root, "FxGlow", {
		Name = "Halo",
		Size = UDim2.fromScale(1.7, 1.45),
		Position = UDim2.fromScale(0.5, 0.5),
		ImageColor3 = rank.glow,
		ImageTransparency = 0.35,
		ZIndex = 7,
	})
	state.foil = fused.sweep
	state.bob = fused.root
	state.revealAt = os.clock()
	state.pulse = true
	state.sparks = if rank.prism then 16 else 11
	tween(rays, 0.4, { ImageTransparency = 0.15, ImageColor3 = rank.glow })
	glow.ImageColor3 = rank.glow
	title.Text = "FUSION COMPLETE!"
	titleScale.Scale = 1.5
	tween(titleScale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	sub.Text = `{info.name:upper()} IS NOW {rank.name}`
	Screens.sound(rank.sting)

	-- the hero, full length, striking a pose in his own aura
	Viewports.bright(fused.viewport)
	local show = Viewports.heroSequence(fused.viewport, info.heroId, {
		{ clip = "HeroMenace", once = true, push = 1.08 },
		{ clip = "IdlePower", hold = 5 },
		{ clip = "IdleCool", hold = 5 },
	}, 0.84, { feet = 0.93, lift = 0.1, sway = 12 })
	if show then
		local aura = CardAura.attach(fused.viewport, show.model, show.camera, info.heroId, {
			maxLive = AURA_MAX,
		})
		local step = show.step
		state.showStep = if aura
			then function(t: number)
				step(t)
				aura.step(t)
			end
			else step
		table.insert(cleanups, function()
			state.showStep = nil
			if aura then
				aura.stop()
			end
			show.stop()
		end)
	end

	-- the stars: the old ones light in turn, then the new one slams on from above
	local stars =
		starRow(canvas, info.maxStars, 0, 56, 10, at(640, CARD_Y - 336 * BIG / 2 - 34), 35)
	for i, star in stars do
		if i <= before then
			task.delay(0.25 + (i - 1) * 0.12, function()
				if not alive then
					return
				end
				star.ImageTransparency = 0
				Screens.pop(star, 1.6)
				Screens.sound("rarity_step")
			end)
		end
	end
	local newStar = stars[math.clamp(info.stars, 1, #stars)]
	task.delay(0.35 + math.max(0, before) * 0.12 + 0.15, function()
		if not alive or not newStar then
			return
		end
		local home = newStar.Size
		newStar.ImageTransparency = 1
		newStar.Size = UDim2.fromOffset(home.X.Offset * 4, home.Y.Offset * 4)
		newStar.Rotation = -200
		tween(newStar, 0.38, {
			Size = home,
			Rotation = 0,
			ImageTransparency = 0,
		}, Enum.EasingStyle.Quad, Enum.EasingDirection.In).Completed:Once(function()
			if not alive then
				return
			end
			Screens.sound("perfect_ding")
			Screens.sound("fuse_burst")
			shake(0.22, 7)
			Screens.pop(fused.root, 1.06)
			local where = newStar.AbsolutePosition + newStar.AbsoluteSize / 2
			local origin = canvas.AbsolutePosition
			local s = canvasScale.Scale
			local p = Vector2.new((where.X - origin.X) / s, (where.Y - origin.Y) / s)
			local pop = image(canvas, "FxStarburst", {
				Name = "StarPop",
				Position = at(p.X, p.Y),
				Size = at(40, 40),
				ImageColor3 = rank.glow:Lerp(WHITE, 0.3),
				ZIndex = 34,
			})
			tween(pop, 0.5, { Size = at(220, 220), ImageTransparency = 1, Rotation = 90 })
			task.delay(0.55, function()
				pop:Destroy()
			end)
			for k = 1, 10 do
				local a = (k / 10) * math.pi * 2 + math.random() * 0.3
				spark(
					p,
					p + Vector2.new(math.cos(a), math.sin(a)) * math.random(60, 120),
					0.55,
					math.random(12, 20),
					rank.glow:Lerp(WHITE, 0.5)
				)
			end
		end)
	end)

	-- the income counts up from the old to the new
	local from, to = info.incomeFrom or 0, info.incomeTo or 0
	local incomeRow = frame(canvas, {
		Name = "Income",
		Position = at(640, CARD_Y + 336 * BIG / 2 + 62),
		Size = at(560, 46),
		ZIndex = 35,
	})
	local income = label(incomeRow, `+{Format.short(from)}/s`, 40, {
		Name = "IncomeText",
		Position = UDim2.fromScale(0.5, 0.5),
		Size = at(400, 46),
		TextColor3 = GREEN,
		TextTransparency = 1,
		ZIndex = 35,
	})
	local incomeStroke = income:FindFirstChild("Stroke") :: UIStroke
	incomeStroke.Transparency = 1
	local chip = label(incomeRow, `x{info.mult or 1.5} INCOME`, 22, {
		Name = "MultChip",
		Position = UDim2.new(0.5, 0, 0, -10),
		Size = at(200, 26),
		TextColor3 = rank.glow:Lerp(WHITE, 0.4),
		TextTransparency = 1,
		ZIndex = 35,
	})
	local chipStroke = chip:FindFirstChild("Stroke") :: UIStroke
	chipStroke.Transparency = 1
	task.delay(0.9, function()
		if not alive or to <= 0 then
			return
		end
		tween(income, 0.2, { TextTransparency = 0 })
		tween(incomeStroke, 0.2, { Transparency = 0 })
		local n0 = os.clock()
		local ticks = 0
		while alive and os.clock() - n0 < 0.8 do
			local k = (os.clock() - n0) / 0.8
			k = 1 - (1 - k) ^ 3
			income.Text = `+{Format.short(from + (to - from) * k)}/s`
			ticks += 1
			if ticks % 4 == 0 then
				Screens.sound("coin_tick")
			end
			task.wait()
		end
		if not alive then
			return
		end
		income.Text = `+{Format.short(to)}/s`
		Screens.pop(income, 1.3)
		tween(
			chip,
			0.25,
			{ TextTransparency = 0, Position = UDim2.new(0.5, 0, 0, -14) },
			Enum.EasingStyle.Back
		)
		tween(chipStroke, 0.25, { Transparency = 0 })
	end)

	local hint = label(canvas, "TAP TO CONTINUE", 22, {
		Name = "TapHint",
		Position = at(640, 704),
		Size = at(400, 28),
		TextTransparency = 1,
		ZIndex = 40,
	})
	local hintStroke = hint:FindFirstChild("Stroke") :: UIStroke
	hintStroke.Transparency = 1
	task.delay(TAP_AFTER, function()
		if alive then
			tween(hint, 0.3, { TextTransparency = 0.1 })
			tween(hintStroke, 0.3, { Transparency = 0.2 })
		end
	end)

	-- 5 SETTLE -------------------------------------------------------------------------------------
	local done = false
	local tap = UserInputService.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if
			os.clock() - state.revealAt > TAP_AFTER
			and (
				kind == Enum.UserInputType.MouseButton1
				or kind == Enum.UserInputType.Touch
				or input.KeyCode == Enum.KeyCode.ButtonA
				or input.KeyCode == Enum.KeyCode.Space
				or input.KeyCode == Enum.KeyCode.Return
			)
		then
			done = true
		end
	end)
	table.insert(cleanups, function()
		tap:Disconnect()
	end)
	while not done and os.clock() - state.revealAt < SETTLE_SECONDS do
		task.wait(0.05)
	end

	-- out: everything fades, the card flies onto the hero's row (or shrinks away)
	state.sparks = 0
	state.bob = nil
	for _, object in { title, sub, income, chip, hint } do
		tween(object, 0.25, { TextTransparency = 1 })
		local stroke = object:FindFirstChild("Stroke")
		if stroke and stroke:IsA("UIStroke") then
			tween(stroke, 0.25, { Transparency = 1 })
		end
	end
	for _, star in stars do
		tween(star, 0.25, { ImageTransparency = 1 })
		local socket = star.Parent
			and star.Parent:FindFirstChild((star.Name:gsub("Star", "Socket")))
		if socket and socket:IsA("ImageLabel") then
			tween(socket, 0.25, { ImageTransparency = 1 })
		end
	end
	for _, object in { glow, rays, burst } do
		tween(object, 0.35, { ImageTransparency = 1 })
	end
	tween(scrim, 0.45, { BackgroundTransparency = 1 })
	tween(blur, 0.45, { Size = 0 })
	local target = info.target
	local flew = false
	if target and target.Parent and target.AbsoluteSize.X > 0 then
		local layer = target:FindFirstAncestorWhichIsA("LayerCollector")
		local offset = if layer and layer:IsA("ScreenGui")
			then layer.AbsolutePosition - gui.AbsolutePosition
			else Vector2.zero
		local where = target.AbsolutePosition + target.AbsoluteSize / 2 + offset
		local origin = canvas.AbsolutePosition
		local s = canvasScale.Scale
		if s > 0 then
			flew = true
			Screens.sound("reward_whoosh")
			tween(fused.root, 0.42, {
				Position = at((where.X - origin.X) / s, (where.Y - origin.Y) / s),
				Rotation = 20,
			}, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween(
				fused.scale,
				0.42,
				{ Scale = 0.08 },
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.In
			)
			wait(0.42)
		end
	end
	if not flew then
		tween(
			fused.scale,
			0.3,
			{ Scale = BIG * 0.8 },
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.In
		)
		wait(0.3)
	end
	alive = false
	if info.landed then
		task.spawn(info.landed)
	end
	for _, cleanup in cleanups do
		pcall(cleanup)
	end
	blur:Destroy()
	gui:Destroy()
end

--- Play the fuse moment (see the top of this file); several queue. Never errors.
function FuseMoment.play(info: Info?)
	if typeof(info) ~= "table" or typeof(info.heroId) ~= "string" then
		return
	end
	table.insert(queue, info)
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			local item = table.remove(queue, 1) :: Info
			local ok, err = pcall(play, item)
			if not ok then
				warn("[FuseMoment] " .. tostring(err))
				local stray = Lighting:FindFirstChild("FuseBlur")
				if stray then
					stray:Destroy()
				end
				local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
				local left = playerGui and playerGui:FindFirstChild("FuseMoment")
				if left then
					left:Destroy()
				end
				if item.landed then
					task.spawn(item.landed)
				end
			end
		end
		running = false
	end)
end

--- True while a fuse moment is on screen (or queued).
function FuseMoment.busy(): boolean
	return running
end

return FuseMoment
