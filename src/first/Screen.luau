--!strict
-- Screen - the loading screen (design/plan/19-loading-screen.md). It lives in ReplicatedFirst, so it
-- is the first thing a joining player gets: built in code, with NO dependency on ReplicatedStorage
-- (which is still on its way while this shows). The boot script beside it (ReplicatedFirst.Loading)
-- starts it; Controllers/LoadController reports the stages it preloads and ends it.
--
--   * the game's name, a "now showing" chip, and one glass panel at the bottom: a tip, the stage
--     line with a spinner, five step chips, the percentage, and the bar (a rice ball rides its
--     head, a shine runs along it). The bar eases toward its target and never runs back. CONNECT
--     has no honest number (the engine does not say how much has arrived), so it creeps.
--   * behind it: stills of the worlds with a slow pan while the 3D world is not there, then a slow
--     camera tour of the hub.
--   * calm music from the first second (a Creator Store track, by id), faded out at the end.
--   * SKIP after a moment. The player is held meanwhile: no walking, no prompts, no clicks through.
--   * the end: curtains drop over the screen, the game's name lands on them, and they lift on
--     the game itself with the camera behind the player.
--
-- Roblox's rules followed here: keep ReplicatedFirst lean (ids, not images), preload only what is
-- needed, always offer a skip and a time cap.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Screen = {}

export type Stage = { key: string, label: string, chip: string, weight: number }

-- in order; the weights add up to 1
local STAGES: { Stage } = {
	{ key = "connect", label = "Joining the server", chip = "JOIN", weight = 0.30 },
	{ key = "data", label = "Loading your save", chip = "SAVE", weight = 0.10 },
	{ key = "ui", label = "Loading the interface", chip = "INTERFACE", weight = 0.25 },
	{ key = "world", label = "Loading your base", chip = "BASE", weight = 0.20 },
	{ key = "sound", label = "Loading sounds and moves", chip = "SOUNDS", weight = 0.15 },
}

local TIPS = {
	"Train at your base to gain Power: more Power throws further.",
	"Deeper throws find rarer heroes.",
	"Let go of the meter in the gold band for a PERFECT throw.",
	"Every hero has a favourite dish. Feed it for a burst of luck.",
	"Place heroes on your pedestals: they earn Yen while you play.",
	"Catch the same hero three times and fuse them into a stronger one.",
	"Each world has three dishes. Its Signature dish brings the most luck.",
	"Rebirth opens new worlds and new training grounds.",
	"Tap right on the beat while training to fill your Focus.",
	"Claim your daily reward at the chest in the hub.",
}

-- stills of the worlds (the Hero Index's own zone pictures: assets/ui/ids_zone_bg.json), shown
-- while the 3D world has not arrived
local STILLS: { { name: string, id: number } } = {
	{ name = "HIDDEN LEAF VILLAGE", id = 109225321286866 },
	{ name = "GRAND LINE", id = 114347743105318 },
	{ name = "HERO ACADEMY", id = 77949864802609 },
	{ name = "CLOVER KINGDOM", id = 136042969565536 },
	{ name = "SHIBUYA", id = 76927052941981 },
	{ name = "PLANET OF THE GODS", id = 93533960241866 },
}

-- "Bells and Harp (b)", APM Music, on the Roblox Creator Store (free, licensed for Roblox
-- experiences): delicate celeste and harp, 77 s. Checked in the place: loads, 77.5 s.
local MUSIC_ID = 1840046986
local MUSIC_VOLUME = 0.4
-- the rice ball that rides the bar (assets/ui/ids_food_icons_v2.json, Food_onigiri)
local RIDER_ID = 105251996959540
-- the game's logo: the owner's art (assets/ui/logo/logo.png, 1024 x 923, ids.json)
local LOGO_ID = 139958041316590
local LOGO_ASPECT = 1024 / 923

type Shot = { name: string, from: Vector3, to: Vector3, lookFrom: Vector3, lookTo: Vector3 }

-- the hub tour: slow straight drifts, each looking at one place (world positions of the hub)
local SHOTS: { Shot } = {
	{
		name = "THE HUB",
		from = Vector3.new(0, 58, -40),
		to = Vector3.new(0, 44, 0),
		lookFrom = Vector3.new(0, -5, 150),
		lookTo = Vector3.new(0, -8, 190),
	},
	{
		name = "THE SANCTUARY",
		from = Vector3.new(-26, 9, -4),
		to = Vector3.new(24, 11, -8),
		lookFrom = Vector3.new(0, 11, -48),
		lookTo = Vector3.new(0, 11, -48),
	},
	{
		name = "THE THROW STAGE",
		from = Vector3.new(-46, 17, 126),
		to = Vector3.new(46, 17, 126),
		lookFrom = Vector3.new(-10, -30, 420),
		lookTo = Vector3.new(10, -30, 420),
	},
	{
		name = "THE RANKINGS",
		from = Vector3.new(-62, 11, -6),
		to = Vector3.new(-112, 11, -10),
		lookFrom = Vector3.new(-96, 10, -52),
		lookTo = Vector3.new(-96, 10, -52),
	},
}

local SHOT_SECONDS = 7
local STILL_SECONDS = 6
local TIP_SECONDS = 5
local SKIP_AFTER = 3
local MIN_SECONDS = 2.5 -- never a flash: the screen stays at least this long
local ORDER = 1000
local CURTAINS = 8

local INK = Color3.fromHex("0B0D2B")
local NAVY = Color3.fromHex("1B1F4B")
local PANEL = Color3.fromHex("14183F")
local GOLD = Color3.fromHex("FFC93C")
local GOLD_TOP = Color3.fromHex("FFF1A8")
local GOLD_DEEP = Color3.fromHex("FF9A1A")
local WHITE = Color3.new(1, 1, 1)
local SOFT = Color3.fromHex("C9CDF5")
local DIM = Color3.fromHex("5A6096")

-- state
local started = false
local finished = false
local released = false
local startedAt = 0
local stageIndex = 1
local stageFraction = 0
local stageDetail = ""
local shown = 0 -- the bar as drawn (0..1)
local skipped = false
local worldIn = false
local musicScale = 1
local skipSignal = Instance.new("BindableEvent")
local releasedSignal = Instance.new("BindableEvent")
local revealSignal = Instance.new("BindableEvent")

-- ui
local gui: ScreenGui? = nil
local backdrop: Frame
local stills: { ImageLabel } = {}
local dip: Frame
local canvas: Frame
local panel: Frame
local fill: Frame
local sheen: Frame
local rider: ImageLabel
local spinner: UIGradient
local percent: TextLabel
local stageLine: TextLabel
local stageCount: TextLabel
local tipLine: TextLabel
local caption: TextLabel
local skipButton: TextButton
local rootScale: UIScale
local chips: { { dot: Frame, number: TextLabel, check: Frame, name: TextLabel } } = {}
local music: Sound? = nil

local function tween(
	target: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?,
	delay: number?
)
	TweenService:Create(
		target,
		TweenInfo.new(
			seconds,
			style or Enum.EasingStyle.Quad,
			direction or Enum.EasingDirection.Out,
			0,
			false,
			delay or 0
		),
		goal
	):Play()
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number, colour: Color3, text: boolean?): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.Color = colour
	s.ApplyStrokeMode = if text
		then Enum.ApplyStrokeMode.Contextual
		else Enum.ApplyStrokeMode.Border
	s.LineJoinMode = Enum.LineJoinMode.Round
	s.Parent = parent
	return s
end

local function label(parent: Instance, text: string, size: number, colour: Color3): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.FredokaOne
	l.Text = text
	l.TextSize = size
	l.TextColor3 = colour
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Parent = parent
	stroke(l, math.max(1.5, size / 12), INK, true)
	return l
end

local function vertical(parent: Instance, from: Color3, to: Color3, middle: Color3?)
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Color = if middle
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, from),
			ColorSequenceKeypoint.new(0.5, middle),
			ColorSequenceKeypoint.new(1, to),
		})
		else ColorSequence.new(from, to)
	g.Parent = parent
end

-- a band that is solid at one edge of the screen and gone toward the middle: text stays readable
-- over the tour without hiding it
local function band(parent: Instance, top: boolean, height: number)
	local f = Instance.new("Frame")
	f.Name = if top then "TopBand" else "BottomBand"
	f.AnchorPoint = Vector2.new(0, if top then 0 else 1)
	f.Position = UDim2.fromScale(0, if top then 0 else 1)
	f.Size = UDim2.fromScale(1, height)
	f.BackgroundColor3 = INK
	f.BorderSizePixel = 0
	f.ZIndex = 3
	local g = Instance.new("UIGradient")
	g.Rotation = 90
	g.Transparency = if top
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		else NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.6, 0.35),
			NumberSequenceKeypoint.new(1, 0.05),
		})
	g.Parent = f
	f.Parent = parent
end

-- the game's name: the owner's logo, `height` canvas px tall
local function lockup(parent: Instance, height: number): ImageLabel
	local logo = Instance.new("ImageLabel")
	logo.Name = "Logo"
	logo.BackgroundTransparency = 1
	logo.Image = `rbxassetid://{LOGO_ID}`
	logo.ScaleType = Enum.ScaleType.Fit
	logo.Size = UDim2.fromOffset(math.floor(height * LOGO_ASPECT), height)
	logo.Parent = parent
	return logo
end

local function build(): ScreenGui
	local made = Instance.new("ScreenGui")
	made.Name = "LoadingScreen"
	made.DisplayOrder = ORDER
	made.IgnoreGuiInset = true
	made.ResetOnSpawn = false
	made.ScreenInsets = Enum.ScreenInsets.None
	made.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- takes every click and tap: nothing under the screen can be pressed
	local blocker = Instance.new("TextButton")
	blocker.Name = "Blocker"
	blocker.Size = UDim2.fromScale(1, 1)
	blocker.BackgroundTransparency = 1
	blocker.Text = ""
	blocker.AutoButtonColor = false
	blocker.Modal = true
	blocker.ZIndex = 0
	blocker.Parent = made

	backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = WHITE
	backdrop.BorderSizePixel = 0
	backdrop.ClipsDescendants = true
	backdrop.ZIndex = 1
	vertical(backdrop, Color3.fromHex("2A2F7A"), INK, NAVY)
	backdrop.Parent = made
	for i = 1, 2 do
		local still = Instance.new("ImageLabel")
		still.Name = "Still" .. i
		still.AnchorPoint = Vector2.new(0.5, 0.5)
		still.Position = UDim2.fromScale(0.5, 0.5)
		still.Size = UDim2.fromScale(1.14, 1.14)
		still.BackgroundTransparency = 1
		still.ScaleType = Enum.ScaleType.Crop
		still.ImageTransparency = 1
		still.ZIndex = 1
		still.Parent = backdrop
		stills[i] = still
	end

	-- the dip between two tour shots
	dip = Instance.new("Frame")
	dip.Name = "Dip"
	dip.Size = UDim2.fromScale(1, 1)
	dip.BackgroundColor3 = INK
	dip.BackgroundTransparency = 1
	dip.BorderSizePixel = 0
	dip.ZIndex = 2
	dip.Parent = made

	band(made, true, 0.36)
	band(made, false, 0.5)

	-- everything readable sits on a 1280 x 720 canvas scaled to the screen
	canvas = Instance.new("Frame")
	canvas.Name = "Canvas"
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)
	canvas.Size = UDim2.fromOffset(1280, 720)
	canvas.BackgroundTransparency = 1
	canvas.ZIndex = 4
	canvas.Parent = made
	rootScale = Instance.new("UIScale")
	rootScale.Parent = canvas

	local name = lockup(canvas, 196)
	name.Position = UDim2.fromOffset(36, 22)
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ name })
		end)
	end)
	name.ZIndex = 5

	-- "now showing": what the picture behind is
	local showing = Instance.new("Frame")
	showing.Name = "Showing"
	showing.AnchorPoint = Vector2.new(1, 0)
	showing.Position = UDim2.fromOffset(1228, 48)
	showing.Size = UDim2.fromOffset(0, 44)
	showing.AutomaticSize = Enum.AutomaticSize.X
	showing.BackgroundColor3 = PANEL
	showing.BackgroundTransparency = 0.2
	showing.ZIndex = 5
	corner(showing, 22)
	stroke(showing, 3, INK)
	local showingPad = Instance.new("UIPadding")
	showingPad.PaddingLeft = UDim.new(0, 16)
	showingPad.PaddingRight = UDim.new(0, 20)
	showingPad.Parent = showing
	local showingRow = Instance.new("UIListLayout")
	showingRow.FillDirection = Enum.FillDirection.Horizontal
	showingRow.VerticalAlignment = Enum.VerticalAlignment.Center
	showingRow.Padding = UDim.new(0, 10)
	showingRow.SortOrder = Enum.SortOrder.LayoutOrder
	showingRow.Parent = showing
	local gem = Instance.new("Frame")
	gem.Name = "Gem"
	gem.Size = UDim2.fromOffset(14, 14)
	gem.Rotation = 45
	gem.BackgroundColor3 = GOLD
	gem.LayoutOrder = 1
	gem.ZIndex = 6
	corner(gem, 3)
	stroke(gem, 2, INK)
	gem.Parent = showing
	caption = label(showing, "", 22, WHITE)
	caption.Name = "Caption"
	caption.Size = UDim2.fromOffset(0, 44)
	caption.AutomaticSize = Enum.AutomaticSize.X
	caption.LayoutOrder = 2
	caption.ZIndex = 6
	showing.Visible = false
	caption:GetPropertyChangedSignal("Text"):Connect(function()
		showing.Visible = caption.Text ~= ""
	end)
	showing.Parent = canvas

	-- the tip strip: a pill of its own over the card, SKIP level with it on the right
	local tipStrip = Instance.new("Frame")
	tipStrip.Name = "TipStrip"
	tipStrip.Position = UDim2.fromOffset(52, 562)
	tipStrip.Size = UDim2.fromOffset(0, 36)
	tipStrip.AutomaticSize = Enum.AutomaticSize.X
	tipStrip.BackgroundColor3 = PANEL
	tipStrip.BackgroundTransparency = 0.18
	tipStrip.ZIndex = 5
	corner(tipStrip, 18)
	stroke(tipStrip, 3, INK)
	local tipPad = Instance.new("UIPadding")
	tipPad.PaddingLeft = UDim.new(0, 6)
	tipPad.PaddingRight = UDim.new(0, 22)
	tipPad.Parent = tipStrip
	local tipRow = Instance.new("UIListLayout")
	tipRow.FillDirection = Enum.FillDirection.Horizontal
	tipRow.VerticalAlignment = Enum.VerticalAlignment.Center
	tipRow.Padding = UDim.new(0, 12)
	tipRow.SortOrder = Enum.SortOrder.LayoutOrder
	tipRow.Parent = tipStrip
	local tipChip = Instance.new("Frame")
	tipChip.Name = "TipChip"
	tipChip.Size = UDim2.fromOffset(50, 24)
	tipChip.BackgroundColor3 = WHITE
	tipChip.LayoutOrder = 1
	tipChip.ZIndex = 6
	corner(tipChip, 12)
	stroke(tipChip, 2, INK)
	vertical(tipChip, GOLD_TOP, GOLD_DEEP, GOLD)
	tipChip.Parent = tipStrip
	local tipWord = Instance.new("TextLabel")
	tipWord.BackgroundTransparency = 1
	tipWord.Size = UDim2.fromScale(1, 1)
	tipWord.Font = Enum.Font.FredokaOne
	tipWord.Text = "TIP"
	tipWord.TextSize = 15
	tipWord.TextColor3 = INK
	tipWord.ZIndex = 7
	tipWord.Parent = tipChip
	tipLine = label(tipStrip, "", 18, WHITE)
	tipLine.Name = "Tip"
	tipLine.Size = UDim2.fromOffset(0, 36)
	tipLine.AutomaticSize = Enum.AutomaticSize.X
	tipLine.LayoutOrder = 2
	tipLine.ZIndex = 6
	tipStrip.Parent = canvas

	local skipLip = Instance.new("Frame")
	skipLip.Name = "SkipLip"
	skipLip.AnchorPoint = Vector2.new(1, 0)
	skipLip.Position = UDim2.fromOffset(1228, 566)
	skipLip.Size = UDim2.fromOffset(124, 36)
	skipLip.BackgroundColor3 = INK
	skipLip.ZIndex = 5
	corner(skipLip, 14)
	skipLip.Visible = false
	skipLip.Parent = canvas
	skipButton = Instance.new("TextButton")
	skipButton.Name = "Skip"
	skipButton.AnchorPoint = Vector2.new(1, 0)
	skipButton.Position = UDim2.fromOffset(1228, 561)
	skipButton.Size = UDim2.fromOffset(124, 36)
	skipButton.BackgroundColor3 = WHITE
	skipButton.Font = Enum.Font.FredokaOne
	skipButton.Text = ""
	skipButton.AutoButtonColor = true
	skipButton.Visible = false
	skipButton.ZIndex = 6
	corner(skipButton, 14)
	stroke(skipButton, 3, INK)
	vertical(skipButton, Color3.fromHex("5C7CFF"), Color3.fromHex("3447C8"))
	-- (its words are a label of their own: the face's gradient would tint the button's own text)
	local skipWord = label(skipButton, "SKIP  >", 18, WHITE)
	skipWord.Name = "Word"
	skipWord.Size = UDim2.fromScale(1, 1)
	skipWord.TextXAlignment = Enum.TextXAlignment.Center
	skipWord.ZIndex = 7
	skipButton.Parent = canvas
	skipButton:GetPropertyChangedSignal("Visible"):Connect(function()
		skipLip.Visible = skipButton.Visible
	end)

	-- the progress card: the percentage in its own block on the left; on the right the stage line,
	-- the bar cut into the five steps, and each step's name under its own stretch of the bar
	panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.fromOffset(640, 702)
	panel.Size = UDim2.fromOffset(1176, 94)
	panel.BackgroundColor3 = PANEL
	panel.BackgroundTransparency = 0.12
	panel.ZIndex = 5
	corner(panel, 20)
	stroke(panel, 3, INK)
	panel.Parent = canvas
	local rim = Instance.new("Frame")
	rim.Name = "Rim"
	rim.Position = UDim2.fromOffset(4, 4)
	rim.Size = UDim2.new(1, -8, 1, -8)
	rim.BackgroundTransparency = 1
	rim.ZIndex = 5
	corner(rim, 16)
	stroke(rim, 1.5, WHITE).Transparency = 0.82
	rim.Parent = panel

	local BLOCK = 150 -- the percentage block's width
	local BAR_X = BLOCK + 24
	local BAR_W = 1176 - BAR_X - 24
	percent = label(panel, "0%", 40, WHITE)
	percent.Name = "Percent"
	percent.Position = UDim2.fromOffset(0, 12)
	percent.Size = UDim2.fromOffset(BLOCK, 46)
	percent.TextXAlignment = Enum.TextXAlignment.Center
	percent.ZIndex = 6
	vertical(percent, GOLD_TOP, GOLD_DEEP, GOLD)
	local percentWord = label(panel, "LOADING", 13, SOFT)
	percentWord.Name = "PercentWord"
	percentWord.Position = UDim2.fromOffset(0, 60)
	percentWord.Size = UDim2.fromOffset(BLOCK, 18)
	percentWord.TextXAlignment = Enum.TextXAlignment.Center
	percentWord.ZIndex = 6
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.Position = UDim2.fromOffset(BLOCK, 14)
	divider.Size = UDim2.fromOffset(2, 66)
	divider.BackgroundColor3 = WHITE
	divider.BackgroundTransparency = 0.84
	divider.BorderSizePixel = 0
	divider.ZIndex = 6
	divider.Parent = panel

	-- row 1: spinner + what is loading, its count in a pill on the right
	local ring = Instance.new("Frame")
	ring.Name = "Spinner"
	ring.Position = UDim2.fromOffset(BAR_X + 2, 16)
	ring.Size = UDim2.fromOffset(16, 16)
	ring.BackgroundTransparency = 1
	ring.ZIndex = 6
	corner(ring, 8)
	local ringStroke = stroke(ring, 3, GOLD)
	spinner = Instance.new("UIGradient")
	spinner.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.6, 0.6),
		NumberSequenceKeypoint.new(1, 1),
	})
	spinner.Parent = ringStroke
	ring.Parent = panel
	stageLine = label(panel, STAGES[1].label, 19, WHITE)
	stageLine.Name = "Stage"
	stageLine.Position = UDim2.fromOffset(BAR_X + 30, 10)
	stageLine.Size = UDim2.fromOffset(600, 28)
	stageLine.ZIndex = 6
	local countPill = Instance.new("Frame")
	countPill.Name = "CountPill"
	countPill.AnchorPoint = Vector2.new(1, 0)
	countPill.Position = UDim2.fromOffset(BAR_X + BAR_W, 12)
	countPill.Size = UDim2.fromOffset(0, 24)
	countPill.AutomaticSize = Enum.AutomaticSize.X
	countPill.BackgroundColor3 = INK
	countPill.BackgroundTransparency = 0.25
	countPill.Visible = false
	countPill.ZIndex = 6
	corner(countPill, 12)
	local countPad = Instance.new("UIPadding")
	countPad.PaddingLeft = UDim.new(0, 14)
	countPad.PaddingRight = UDim.new(0, 14)
	countPad.Parent = countPill
	countPill.Parent = panel
	stageCount = label(countPill, "", 14, SOFT)
	stageCount.Name = "Count"
	stageCount.Size = UDim2.fromOffset(0, 24)
	stageCount.AutomaticSize = Enum.AutomaticSize.X
	stageCount.ZIndex = 7
	stageCount:GetPropertyChangedSignal("Text"):Connect(function()
		countPill.Visible = stageCount.Text ~= ""
	end)

	-- row 2: the bar
	local track = Instance.new("Frame")
	track.Name = "Bar"
	track.Position = UDim2.fromOffset(BAR_X, 42)
	track.Size = UDim2.fromOffset(BAR_W, 22)
	track.BackgroundColor3 = INK
	track.BorderSizePixel = 0
	track.ZIndex = 6
	corner(track, 11)
	stroke(track, 3, INK)
	track.Parent = panel
	local well = Instance.new("Frame")
	well.Name = "Well"
	well.Position = UDim2.fromOffset(3, 3)
	well.Size = UDim2.new(1, -6, 1, -6)
	well.BackgroundColor3 = NAVY
	well.ClipsDescendants = true
	well.ZIndex = 6
	corner(well, 8)
	well.Parent = track
	fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = WHITE
	fill.BorderSizePixel = 0
	fill.ClipsDescendants = true
	fill.ZIndex = 7
	corner(fill, 8)
	vertical(fill, GOLD_TOP, GOLD_DEEP, GOLD)
	fill.Parent = well
	sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.AnchorPoint = Vector2.new(0.5, 0)
	sheen.Size = UDim2.new(0, 110, 1, 0)
	sheen.BackgroundColor3 = WHITE
	sheen.BorderSizePixel = 0
	sheen.ZIndex = 8
	local sheenFade = Instance.new("UIGradient")
	sheenFade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	sheenFade.Rotation = 20
	sheenFade.Parent = sheen
	sheen.Parent = fill
	rider = Instance.new("ImageLabel")
	rider.Name = "Rider"
	rider.AnchorPoint = Vector2.new(0.5, 0.5)
	rider.Position = UDim2.fromScale(0, 0.5)
	rider.Size = UDim2.fromOffset(40, 40)
	rider.BackgroundTransparency = 1
	rider.Image = `rbxassetid://{RIDER_ID}`
	rider.ZIndex = 10
	rider.Parent = track

	-- row 3: each step under its own stretch of the bar (a stretch is as long as the step weighs),
	-- a notch in the bar where one ends
	local before = 0
	for i, stage in STAGES do
		if i > 1 then
			local notch = Instance.new("Frame")
			notch.Name = "Notch" .. i
			notch.AnchorPoint = Vector2.new(0.5, 0)
			notch.Position = UDim2.fromScale(before, 0)
			notch.Size = UDim2.new(0, 3, 1, 0)
			notch.BackgroundColor3 = INK
			notch.BackgroundTransparency = 0.25
			notch.BorderSizePixel = 0
			notch.ZIndex = 9
			notch.Parent = well
		end
		local chip = Instance.new("Frame")
		chip.Name = "Step" .. i
		chip.Position = UDim2.fromOffset(BAR_X + math.floor(before * BAR_W), 68)
		chip.Size = UDim2.fromOffset(math.floor(stage.weight * BAR_W), 20)
		chip.BackgroundTransparency = 1
		chip.ZIndex = 6
		chip.Parent = panel
		local row = Instance.new("UIListLayout")
		row.FillDirection = Enum.FillDirection.Horizontal
		row.HorizontalAlignment = Enum.HorizontalAlignment.Center
		row.VerticalAlignment = Enum.VerticalAlignment.Center
		row.Padding = UDim.new(0, 6)
		row.SortOrder = Enum.SortOrder.LayoutOrder
		row.Parent = chip
		local dot = Instance.new("Frame")
		dot.Name = "Dot"
		dot.Size = UDim2.fromOffset(18, 18)
		dot.BackgroundColor3 = DIM
		dot.LayoutOrder = 1
		dot.ZIndex = 7
		corner(dot, 9)
		stroke(dot, 2, INK)
		dot.Parent = chip
		local number = Instance.new("TextLabel")
		number.BackgroundTransparency = 1
		number.Size = UDim2.fromScale(1, 1)
		number.Font = Enum.Font.FredokaOne
		number.Text = tostring(i)
		number.TextSize = 12
		number.TextColor3 = INK
		number.ZIndex = 8
		number.Parent = dot
		-- the tick a finished step wears in place of its number
		local check = Instance.new("Frame")
		check.Name = "Check"
		check.Size = UDim2.fromScale(1, 1)
		check.BackgroundTransparency = 1
		check.Visible = false
		check.ZIndex = 8
		check.Parent = dot
		for _, bar in
			{
				{ x = 5.9, y = 10.4, long = 5.4, turn = -45 },
				{ x = 10.2, y = 8.8, long = 9.4, turn = 45 },
			}
		do
			local piece = Instance.new("Frame")
			piece.AnchorPoint = Vector2.new(0.5, 0.5)
			piece.Position = UDim2.fromOffset(bar.x, bar.y)
			piece.Size = UDim2.fromOffset(2.4, bar.long)
			piece.Rotation = bar.turn
			piece.BackgroundColor3 = INK
			piece.BorderSizePixel = 0
			piece.ZIndex = 8
			corner(piece, 1)
			piece.Parent = check
		end
		local name2 = label(chip, stage.chip, 13, DIM)
		name2.Name = "Name"
		name2.Size = UDim2.fromOffset(0, 20)
		name2.AutomaticSize = Enum.AutomaticSize.X
		name2.LayoutOrder = 2
		name2.ZIndex = 7
		chips[i] = { dot = dot, number = number, check = check, name = name2 }
		before += stage.weight
	end
	return made
end

local function fit()
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	rootScale.Scale = math.clamp(math.min(view.X / 1280, view.Y / 720), 0.4, 1.6)
end

-- ----------------------------------------------------------------- hold --

type Held = { humanoid: Humanoid, speed: number, jump: number, jumpPower: number }
local held: Held? = nil
local promptsWere = true

local function hold(character: Model?)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or finished or (held and held.humanoid == humanoid) then
		return
	end
	held = {
		humanoid = humanoid,
		speed = humanoid.WalkSpeed,
		jump = humanoid.JumpHeight,
		jumpPower = humanoid.JumpPower,
	}
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
end

local function letGo()
	local was = held
	held = nil
	if was and was.humanoid.Parent then
		-- (only what this screen took: a hold the game has put on since is left alone)
		if was.humanoid.WalkSpeed == 0 then
			was.humanoid.WalkSpeed = was.speed
		end
		if was.humanoid.JumpHeight == 0 then
			was.humanoid.JumpHeight = was.jump
		end
		if was.humanoid.JumpPower == 0 then
			was.humanoid.JumpPower = was.jumpPower
		end
	end
	ProximityPromptService.Enabled = promptsWere
end

-- ------------------------------------------------------------- progress --

local function target(): number
	local done = 0
	for i, stage in STAGES do
		if i < stageIndex then
			done += stage.weight
		elseif i == stageIndex then
			done += stage.weight * math.clamp(stageFraction, 0, 1)
		end
	end
	return math.clamp(done, 0, 1)
end

local function paintStage()
	local stage = STAGES[math.min(stageIndex, #STAGES)]
	stageLine.Text = stage.label
	stageCount.Text = stageDetail
	for i, chip in chips do
		local done = i < stageIndex
		local now = i == stageIndex
		chip.dot.BackgroundColor3 = if done then GOLD elseif now then WHITE else DIM
		chip.name.TextColor3 = if done then GOLD elseif now then WHITE else DIM
		chip.number.Visible = not done
		chip.check.Visible = done
	end
end

--- The stage `key` is `fraction` (0..1) done; `detail` is a short count ("24 / 61"). A stage
--- behind the current one is ignored: the bar never runs back.
function Screen.stage(key: string, fraction: number, detail: string?)
	if not started or finished then
		return
	end
	for i, stage in STAGES do
		if stage.key == key then
			if i < stageIndex then
				return
			end
			if i > stageIndex then
				stageIndex = i
				stageFraction = 0
			end
			stageFraction = math.max(stageFraction, fraction)
			stageDetail = detail or ""
			paintStage()
			return
		end
	end
end

-- ----------------------------------------------------------------- tour --

local shotIndex = 0
local shotStart = 0
local plotShot: Shot? = nil

local function shots(): { Shot }
	local list = table.clone(SHOTS)
	if plotShot then
		table.insert(list, 3, plotShot)
	end
	return list
end

local function showCaption(text: string)
	caption.Text = text
	caption.TextTransparency = 1
	tween(caption, 0.6, { TextTransparency = 0 })
	local outline = caption:FindFirstChildOfClass("UIStroke")
	if outline then
		outline.Transparency = 1
		tween(outline, 0.6, { Transparency = 0 })
	end
end

local function nextShot(now: number)
	local list = shots()
	shotIndex = shotIndex % #list + 1
	shotStart = now
	showCaption(list[shotIndex].name)
end

local function stepTour(now: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local list = shots()
	if shotIndex == 0 then
		nextShot(now)
	end
	local u = (now - shotStart) / SHOT_SECONDS
	-- dip to dark over the cut: out in the last 0.5 s of a shot, back in over the first 0.5 s
	local edge = math.min(now - shotStart, SHOT_SECONDS - (now - shotStart))
	dip.BackgroundTransparency = math.clamp(edge / 0.5, 0, 1)
	if u >= 1 then
		nextShot(now)
		u = 0
	end
	local shot = list[math.min(shotIndex, #list)]
	local eased = u * u * (3 - 2 * u)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.FieldOfView = 60
	camera.CFrame =
		CFrame.lookAt(shot.from:Lerp(shot.to, eased), shot.lookFrom:Lerp(shot.lookTo, eased))
end

-- the stills: one fades in over the other, each drifting slowly (they are fetched one at a time,
-- and shown only once they have arrived)
local function runStills()
	local front = 1
	local index = 0
	while not worldIn and not finished do
		index = index % #STILLS + 1
		local still = stills[front]
		still.Image = `rbxassetid://{STILLS[index].id}`
		pcall(function()
			ContentProvider:PreloadAsync({ still })
		end)
		if worldIn or finished then
			break
		end
		local side = if index % 2 == 0 then 1 else -1
		still.Position = UDim2.fromScale(0.5 + 0.03 * side, 0.5)
		still.ZIndex = 2
		stills[3 - front].ZIndex = 1
		tween(still, 1.2, { ImageTransparency = 0.35 })
		TweenService:Create(
			still,
			TweenInfo.new(STILL_SECONDS + 1.5, Enum.EasingStyle.Linear),
			{ Position = UDim2.fromScale(0.5 - 0.03 * side, 0.5) }
		):Play()
		showCaption(STILLS[index].name)
		local other = stills[3 - front]
		task.wait(1.2)
		other.ImageTransparency = 1
		front = 3 - front
		local waited = 0
		while waited < STILL_SECONDS - 1.2 and not worldIn and not finished do
			waited += task.wait(0.1)
		end
	end
end

--- The 3D world round the spawn is there: the stills give way to the camera tour.
function Screen.worldReady()
	if worldIn or not started or finished then
		return
	end
	worldIn = true
	tween(backdrop, 0.9, { BackgroundTransparency = 1 })
	for _, still in stills do
		tween(still, 0.9, { ImageTransparency = 1 })
	end
	shotIndex = 0
end

--- The player's own base is at `position`: the tour visits it ("YOUR BASE").
function Screen.focus(position: Vector3)
	local at = Vector3.new(position.X, 0, position.Z)
	plotShot = {
		name = "YOUR BASE",
		from = at + Vector3.new(-30, 24, 62),
		to = at + Vector3.new(30, 24, 62),
		lookFrom = at + Vector3.new(0, 4, 0),
		lookTo = at + Vector3.new(0, 4, 0),
	}
end

-- ---------------------------------------------------------------- music --

--- The player's own music setting (0..1), once their save has arrived.
function Screen.volume(scale: number)
	musicScale = math.clamp(scale, 0, 1)
	local playing = music
	if playing and not finished then
		tween(playing, 0.4, { Volume = MUSIC_VOLUME * musicScale })
	end
end

local function startMusic()
	local sound = Instance.new("Sound")
	sound.Name = "LoadingMusic"
	sound.SoundId = `rbxassetid://{MUSIC_ID}`
	sound.Looped = true
	sound.Volume = 0
	sound.Parent = SoundService
	music = sound
	sound:Play()
	tween(sound, 2.5, { Volume = MUSIC_VOLUME * musicScale }, Enum.EasingStyle.Sine)
end

local function endMusic(seconds: number)
	local sound = music
	music = nil
	if sound then
		tween(sound, seconds, { Volume = 0 }, Enum.EasingStyle.Sine)
		task.delay(seconds + 0.1, function()
			sound:Destroy()
		end)
	end
end

-- ---------------------------------------------------------------- skip --

--- Has the player pressed SKIP (or has the time cap passed)?
function Screen.skipped(): boolean
	return skipped
end

--- Fires once when the player skips.
Screen.Skipped = skipSignal.Event
--- Fires once, under the curtains, when the camera and the HUD may come back.
Screen.Released = releasedSignal.Event
--- Fires once when the curtains start to lift on the game.
Screen.Reveal = revealSignal.Event

--- True from the first frame of the screen until the game's camera is back.
function Screen.active(): boolean
	return started and not released
end

local function skip()
	if skipped or finished then
		return
	end
	skipped = true
	skipButton.Visible = false
	stageDetail = ""
	stageLine.Text = "Finishing up"
	stageCount.Text = ""
	skipSignal:Fire()
end

function Screen.skip()
	skip()
end

-- --------------------------------------------------------------- finish --

-- the curtains: columns that drop over the whole screen one after the other, and lift again
local function curtains(parent: Instance): { Frame }
	local list: { Frame } = {}
	for i = 1, CURTAINS do
		local column = Instance.new("Frame")
		column.Name = "Curtain" .. i
		column.Position = UDim2.fromScale((i - 1) / CURTAINS, 0)
		-- (a hair wider than its share: no seam between two columns)
		column.Size = UDim2.new(1 / CURTAINS, 2, 0, 0)
		column.BackgroundColor3 = WHITE
		column.BorderSizePixel = 0
		column.ZIndex = 20
		vertical(column, if i % 2 == 0 then NAVY else Color3.fromHex("23286A"), INK)
		local hem = Instance.new("Frame")
		hem.Name = "Hem"
		hem.AnchorPoint = Vector2.new(0, 1)
		hem.Position = UDim2.fromScale(0, 1)
		hem.Size = UDim2.new(1, 0, 0, 5)
		hem.BackgroundColor3 = GOLD
		hem.BorderSizePixel = 0
		hem.ZIndex = 21
		hem.Parent = column
		column.Parent = parent
		list[i] = column
	end
	return list
end

--- Everything needed is in: fill the bar, drop the curtains, give the camera and the character
--- back under them, lift them on the game. Yields until the screen has gone. Safe to call twice.
function Screen.finish()
	if not started or finished then
		return
	end
	-- never a flash
	local shownFor = os.clock() - startedAt
	if shownFor < MIN_SECONDS then
		task.wait(MIN_SECONDS - shownFor)
	end
	if finished then
		return
	end
	finished = true
	stageIndex = #STAGES + 1
	paintStage()
	stageLine.Text = "Ready!"
	stageCount.Text = ""
	skipButton.Visible = false
	local made = gui
	if not made then
		return
	end
	-- the bar runs to the end and the panel takes a breath
	local breath = Instance.new("UIScale")
	breath.Parent = panel
	tween(breath, 0.18, { Scale = 1.025 })
	tween(breath, 0.25, { Scale = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0.18)
	task.wait(0.5)

	-- curtains down, left to right
	endMusic(1.6)
	local columns = curtains(made)
	for i, column in columns do
		tween(
			column,
			0.34,
			{ Size = UDim2.new(1 / CURTAINS, 2, 1, 0) },
			Enum.EasingStyle.Quart,
			Enum.EasingDirection.Out,
			(i - 1) * 0.045
		)
	end
	task.wait(0.34 + (CURTAINS - 1) * 0.045 + 0.05)

	-- under them: the loading picture goes, the game's camera comes back behind the player
	for _, child in made:GetChildren() do
		if child.Name:sub(1, 7) ~= "Curtain" and child.Name ~= "Blocker" then
			child:Destroy()
		end
	end
	local camera = workspace.CurrentCamera
	local player = Players.LocalPlayer
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
		if humanoid then
			camera.CameraSubject = humanoid
		end
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			local look = root.CFrame.LookVector
			local eye = root.Position - look * 14 + Vector3.new(0, 6, 0)
			camera.CFrame = CFrame.lookAt(eye, root.Position + Vector3.new(0, 2, 0))
		end
	end
	released = true
	releasedSignal:Fire()

	-- the game's name lands on the curtains
	local stage = Instance.new("Frame")
	stage.Name = "CurtainTitle"
	stage.AnchorPoint = Vector2.new(0.5, 0.5)
	stage.Position = UDim2.fromScale(0.5, 0.5)
	stage.Size = UDim2.fromOffset(1280, 720)
	stage.BackgroundTransparency = 1
	stage.ZIndex = 22
	local stageScale = Instance.new("UIScale")
	stageScale.Scale = rootScale.Scale
	stageScale.Parent = stage
	stage.Parent = made
	local name = lockup(stage, 460)
	name.AnchorPoint = Vector2.new(0.5, 0.5)
	name.Position = UDim2.fromOffset(640, 360)
	name.ZIndex = 23
	local pop = Instance.new("UIScale")
	pop.Scale = 0.55
	pop.Parent = name
	tween(pop, 0.32, { Scale = 1 }, Enum.EasingStyle.Back)
	task.wait(0.75)

	-- curtains up from the middle outward: the game is there
	revealSignal:Fire()
	tween(pop, 0.3, { Scale = 1.25 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	tween(name, 0.26, { ImageTransparency = 1 })
	local middle = (CURTAINS + 1) / 2
	for i, column in columns do
		tween(
			column,
			0.42,
			{ Size = UDim2.new(1 / CURTAINS, 2, 0, 0) },
			Enum.EasingStyle.Quart,
			Enum.EasingDirection.In,
			math.abs(i - middle) * 0.05
		)
	end
	task.wait(0.42 + middle * 0.05 + 0.05)
	letGo()
	player:SetAttribute("TFALoaded", true)
	made:Destroy()
	gui = nil
end

-- ---------------------------------------------------------------- start --

--- Put the screen up (first frame of the join). Call once, from ReplicatedFirst.
function Screen.start()
	if started then
		return
	end
	started = true
	startedAt = os.clock()
	local player = Players.LocalPlayer
	player:SetAttribute("TFALoading", true)
	local made = build()
	gui = made
	fit()
	paintStage()
	made.Parent = player:WaitForChild("PlayerGui")
	ReplicatedFirst:RemoveDefaultLoadingScreen()
	startMusic()

	promptsWere = ProximityPromptService.Enabled
	ProximityPromptService.Enabled = false
	hold(player.Character)
	local added = player.CharacterAdded:Connect(function(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and not finished then
			hold(character)
		end
	end)

	skipButton.Activated:Connect(skip)
	-- a phone shows SKIP only ~16 px tall: an invisible tap area round it, at least ~44 screen px (the canvas is
	-- 720 tall, so 100 units are 44 px on the smallest phones), the same look
	if game:GetService("UserInputService").TouchEnabled then
		local hit = Instance.new("TextButton")
		hit.Name = "SkipHit"
		hit.Text = ""
		hit.AutoButtonColor = false
		hit.BackgroundTransparency = 1
		hit.AnchorPoint = Vector2.new(1, 0)
		hit.Position = UDim2.fromOffset(1244, 529)
		hit.Size = UDim2.fromOffset(164, 100)
		hit.ZIndex = 8
		hit.Visible = false
		hit.Parent = skipButton.Parent
		hit.Activated:Connect(skip)
		skipButton:GetPropertyChangedSignal("Visible"):Connect(function()
			hit.Visible = skipButton.Visible
		end)
	end
	task.delay(SKIP_AFTER, function()
		if not finished and not skipped then
			skipButton.Visible = true
			local scale = Instance.new("UIScale")
			scale.Scale = 0.6
			scale.Parent = skipButton
			tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end)

	-- tips
	task.spawn(function()
		local order = table.clone(TIPS)
		local random = Random.new()
		for i = #order, 2, -1 do
			local j = random:NextInteger(1, i)
			order[i], order[j] = order[j], order[i]
		end
		local index = 0
		while not finished do
			index = index % #order + 1
			tipLine.Text = order[index]
			tipLine.TextTransparency = 1
			tween(tipLine, 0.5, { TextTransparency = 0 })
			local waited = 0
			while waited < TIP_SECONDS and not finished do
				waited += task.wait(0.1)
			end
		end
	end)
	task.spawn(runStills)

	-- every frame: the bar and what rides it, the creep of CONNECT, the tour
	local connectStart = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function(dt: number)
		if not gui or released then
			connection:Disconnect()
			added:Disconnect()
			return
		end
		fit()
		local now = os.clock()
		if stageIndex == 1 and not finished then
			-- no honest number: creep toward 90% of the stage, slower and slower
			stageFraction = math.max(stageFraction, 0.9 * (1 - math.exp(-(now - connectStart) / 7)))
		end
		local goal = if finished then 1 else target()
		shown =
			math.max(shown, shown + (goal - shown) * math.min(1, dt * (if finished then 12 else 5)))
		if fill.Parent then
			fill.Size = UDim2.fromScale(shown, 1)
			percent.Text = `{math.floor(shown * 100 + 0.5)}%`
			rider.Position = UDim2.new(shown, 0, 0.5, math.sin(now * 5) * 3 - 2)
			rider.Rotation = math.sin(now * 3.3) * 8
			sheen.Position = UDim2.fromScale((now * 0.55) % 1.6 - 0.3, 0)
			spinner.Rotation = (now * 300) % 360
			-- the step being worked on breathes
			local chip = chips[stageIndex]
			if chip then
				local pulse = 0.5 + 0.5 * math.sin(now * 5)
				chip.dot.BackgroundColor3 = WHITE:Lerp(GOLD, pulse)
			end
		end
		if worldIn and not finished then
			stepTour(now)
		end
	end)
end

return Screen
