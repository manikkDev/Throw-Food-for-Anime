--!strict
-- GuideUi - the beginner guide's screen (the `Guide` tree, tools/ui/screens_v61.py; plan 18, section 4):
--
--   box        THE GUIDE'S DIALOGUE BOX (owner, 2026-11-28: "my avatar next to it ... it should feel like I am
--              guiding them", "typewriter effect on it with sfx"): the guide's portrait hanging off its left end
--              (it bobs while it "talks"), a name tag, nine progress pips, the title, a two-line body typed out
--              letter by letter with a soft blip, a progress chip, the SKIP X. BOTTOM CENTRE, as dialogue sits in
--              games (owner, 2026-11-29: at the top it "doesn't feel right", and on a phone Roblox's own buttons
--              are up there), everywhere, the throw spot too. It measures what is under it every frame (the hotbar,
--              the throw screen's buttons, the training bar, a hero card: BELOW) and stands just above the highest;
--              what must stay clear over it (the training game: ABOVE) makes it scale down to fit the gap, never
--              under MIN_FIT. The HUD lifts THROW over it (HudController:SetGuide, from GuideUi.reserve()).
--   pointer    a cartoon glove (GuideHand) that TAPS the one button a step needs, on whichever screen it is: it
--              eases in, presses, sends one gold ripple out from its fingertip, eases back.
--   spotlight  ONE hole in a dim, with a thin gold rim. It opens wide and closes onto its target, and glides from
--              one target to the next as ONE hole (owner: v1's four separately animated dim panels "kinda bugged ...
--              I was confused"). Since 2026-11-29 the dim is four plain sheets laid round that one hole every frame
--              (v2's single 4000-px UIStroke drew misplaced on phones). Never Active: every tap still goes through.
--   edge       when the world target is off the screen: an arrow on the screen's edge turned toward it, with the
--              distance. Kept out of a phone's thumbstick and jump corners.
--
-- The box, the hand and the edge arrow are laid out in the Guide canvas's own units from the targets'
-- AbsolutePosition (every screen here is IgnoreGuiInset with the same ScreenInsets: one absolute space); so is the
-- spotlight (in the canvas, under everything else there: ZIndex 1 and 2).

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Screens = require(script.Parent.Screens)

local GuideUi = {}

export type Box = {
	step: number,
	title: string,
	detail: string,
	chip: string?,
}
export type Point = {
	--- dim the rest of the screen
	spot: boolean?,
	--- where the hand stands: "left" | "right" | "above" | "below"
	side: string?,
	--- what the spotlight frames (the target itself when nil): a whole card round its button
	focus: GuiObject?,
}

local BOX_WIDTH, BOX_HEIGHT = 560, 130 -- screens_v61 BOX_W, BOX_H
local PORTRAIT_OUT = 70 -- how far the portrait hangs out past the box's left end (canvas px)
local FLOOR_MIN = 12 -- the box's lowest bottom edge over the canvas's bottom (canvas px)
local CLEAR = 10 -- the gap kept to what is under and over it (canvas px)
local MIN_FIT = 0.72 -- the smallest the box is scaled to fit a narrow gap
-- what the box stands on (screen, element) and what it must stay under (only when it shares the box's width)
local BELOW = {
	{ "HUD", "HeroBar" },
	{ "Reveal", "HeroCard" },
	{ "ThrowMeter", "ThrowButtonFace" },
	{ "ThrowMeter", "LuckyThrowToggleCell" },
	{ "ThrowMeter", "AutoToggleCell" },
	{ "TrainingBar", "LevelBar" },
	{ "TrainingBar", "TitleChipCell" },
	{ "TrainingBar", "RepChipCell" },
	{ "TrainingBar", "StopButtonCell" },
}
local ABOVE = {
	{ "TrainingBar", "FocusText" },
	{ "TrainingBar", "FocusRing" },
	{ "TrainingBar", "TimingRing" },
	{ "TrainingBar", "Rods" },
	{ "TrainingBar", "BeatTrack" },
	{ "TrainingBar", "SweepMeter" },
	{ "TrainingBar", "ChargeMeter" },
	-- the throw spot: the meter's foot and ODDS (the box fits the gap between them and THROW)
	{ "ThrowMeter", "MeterBar" },
	{ "ThrowMeter", "OddsButtonCell" },
}
local HAND = 76 -- the glove's size (canvas px; screens_v61)
local FINGERTIP = Vector2.new(120 / 256, 16 / 256) -- where the fingertip is in its image (tools/ui/guide_art.py)
local TAP_PERIOD = 1.15 -- seconds per tap
local TAP_REACH = 26 -- how far the hand draws back between taps (canvas px)
local TILT = 12 -- degrees the hand leans off its line (a hand, not a needle)
local EDGE_MARGIN = 170 -- canvas px in from each side: past the HUD's button columns (x 20..100, 1184..1260)
local CHIP_ROOM = 58 -- what the TITLE gives up while the chip sits beside it (the body keeps its full width)
local TYPE_SPEED = 40 -- letters a second
local TYPE_BLIP = 4 -- a blip every this many letters (10 a second: owner, 2026-11-28, "reduce the typewriter sfx")
local SPOT_DIM = 0.42 -- the dim sheet's transparency when fully on
local SPOT_PAD = 8 -- screen px round the focused element
local SPOT_OPEN = 180 -- px the hole starts wider than its target (it closes onto it)
local RIM_PX = 3 -- the hole's gold rim, screen px
local INK = Color3.fromHex("0B0D2B")
local GOLD = Color3.fromHex("FFC93C")
local PIP_DONE, PIP_NOW, PIP_NEXT = GOLD, Color3.new(1, 1, 1), Color3.fromHex("3A4196")
local GREEN_TOP, GREEN_BOTTOM = Color3.fromHex("5BE37D"), Color3.fromHex("1FB46A")
local LIFT_TOP, LIFT_BOTTOM = Color3.fromHex("C9D2FF"), Color3.fromHex("7F8BF0")

local gui: ScreenGui? = nil
local canvas: GuiObject? = nil
local scale: UIScale? = nil
local box: GuiObject? = nil
local title: TextLabel? = nil
local detail: TextLabel? = nil
local chipText: TextLabel? = nil
local chip: GuiObject? = nil
local glow: GuiObject? = nil
local glowGradient: UIGradient? = nil
local portrait: GuiObject? = nil
local portraitHome = UDim2.new()
local portraitPop: UIScale? = nil
local talk = 0 -- 0 idle .. 1 talking, eased (the portrait's motion blends, never snaps)
local blip: (() -> ())? = nil
local pips: { GuiObject } = {}
local titleWidth = 0
local hand: ImageLabel? = nil
local ripple: ImageLabel? = nil
local edge: GuiObject? = nil
local edgeArrow: ImageLabel? = nil
local edgeText: TextLabel? = nil
local hole: Frame? = nil -- the hole's box (the dim sheets stand round it)
local dims: { Frame } = {}
local rim: Frame? = nil
local rimStroke: UIStroke? = nil
local rimCorner: UICorner? = nil

local shown: Box? = nil
local typed = 0 -- letters of the body shown so far
local typeTotal = 0
local blipAt = 0
local holder: Frame? = nil -- the box's holder: its place at the bottom and its fit scale (the box keeps PopScale)
local fitScale: UIScale? = nil
local floor = 96 -- the box's bottom edge over the canvas's bottom now (canvas px), eased toward `floorWant`
local floorWant = 96
local fit, fitWant = 1, 1
local below: { GuiObject } = {}
local above: { GuiObject } = {}
local target: GuiObject? = nil
local point: Point = {}
local lastPhase = 0
local rippleAt = -1
local rippleWhere = Vector2.zero
local spotLow: Vector2? = nil -- the hole now (screen px), nil while off
local spotHigh = Vector2.zero
local spotAlpha = 1 -- the sheet's transparency now (1 = gone)

local function find(root: Instance, name: string): Instance?
	return root:FindFirstChild(name, true)
end

local function guiObject(root: Instance, name: string): GuiObject?
	local found = find(root, name)
	return if found and found:IsA("GuiObject") then found else nil
end

-- the spotlight, IN THE CANVAS (canvas units, under everything else there: ZIndex 1 and 2), placed exactly as the
-- hand is. (Owner, 2026-11-29, on a phone: the visible area stood off the X, too big and the wrong shape. It was ONE
-- rounded hole cut by a 4000-px UIStroke round a frame; on a small screen Roblox draws such a stroke misplaced, and
-- the gold rim not at all. Now the dim is FOUR plain sheets round the hole, which draw the same on every device,
-- and the gold rim is an ordinary thin stroke.) `hole` only marks the hole's box; the canvas does not clip.
local DIM_REACH = 6000 -- canvas units each sheet reaches past the hole: past every screen edge at any scale

local function makeSpot(parent: GuiObject)
	local marker = Instance.new("Frame")
	marker.Name = "SpotHole"
	marker.BackgroundTransparency = 1
	marker.BorderSizePixel = 0
	marker.Active = false
	marker.Visible = false
	marker.ZIndex = 1
	marker.Parent = parent
	hole = marker
	dims = {}
	for _, name in { "SpotDimTop", "SpotDimBottom", "SpotDimLeft", "SpotDimRight" } do
		local sheet = Instance.new("Frame")
		sheet.Name = name
		sheet.BackgroundColor3 = INK
		sheet.BackgroundTransparency = 1
		sheet.BorderSizePixel = 0
		sheet.Active = false
		sheet.Visible = false
		-- (never negative: at ZIndex -2 the sheet drew far too faint, measured in play)
		sheet.ZIndex = 1
		sheet.Parent = parent
		table.insert(dims, sheet)
	end

	local edgeFrame = Instance.new("Frame")
	edgeFrame.Name = "SpotRim"
	edgeFrame.BackgroundTransparency = 1
	edgeFrame.BorderSizePixel = 0
	edgeFrame.Active = false
	edgeFrame.Visible = false
	edgeFrame.ZIndex = 2
	local rimRound = Instance.new("UICorner")
	rimRound.CornerRadius = UDim.new(0, 8)
	rimRound.Parent = edgeFrame
	local line = Instance.new("UIStroke")
	line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	line.Color = Color3.fromHex("FFE680")
	line.Thickness = RIM_PX
	line.Transparency = 1
	line.Parent = edgeFrame
	edgeFrame.Parent = parent
	rim, rimStroke, rimCorner = edgeFrame, line, rimRound
end

--- Bind the Guide tree once. `name` is the guide's name on the box; `onSkip` runs when its X is pressed;
--- `onBlip` plays the typing sound (the caller owns its loudness).
function GuideUi.init(name: string, onSkip: () -> (), onBlip: (() -> ())?)
	if gui then
		return
	end
	local made = Screens.get("Guide")
	gui = made
	local frame = made:FindFirstChild("CanvasFrame")
	if not frame or not frame:IsA("GuiObject") then
		warn("[GuideUi] the Guide screen has no canvas: the guide draws nothing")
		return
	end
	canvas = frame
	scale = frame:FindFirstChildOfClass("UIScale")
	-- the guide's words are the size the design shows on every screen (text caps do not scale by themselves)
	Screens.followScale(made)
	box = Screens.frame(made, "GuideCard")
	-- the box's holder at the bottom centre: it carries the place and the fit scale, the box inside keeps its
	-- PopScale (two UIScales on one object would fight)
	local card = box :: GuiObject
	local made2 = Instance.new("Frame")
	made2.Name = "GuideCardHolder"
	made2.BackgroundTransparency = 1
	made2.BorderSizePixel = 0
	made2.Active = false
	made2.Size = UDim2.fromOffset(BOX_WIDTH, BOX_HEIGHT)
	made2.AnchorPoint = Vector2.new(0.5, 1)
	made2.Position = UDim2.new(0.5, 0, 1, -floor)
	made2.ZIndex = card.ZIndex
	made2.Parent = card.Parent
	local fitter = Instance.new("UIScale")
	fitter.Name = "FitScale"
	fitter.Parent = made2
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Parent = made2
	holder, fitScale = made2, fitter
	title = Screens.label(made, "StepTitle")
	detail = Screens.label(made, "StepDetail")
	chipText = Screens.label(made, "StepChipText")
	Screens.label(made, "GuideName").Text = string.upper(name)
	local t, d = title :: TextLabel, detail :: TextLabel
	t.Text = ""
	d.Text = ""
	-- the body is typed: a fixed size (never shrunk to fit mid-word), wrapped, from the top
	d.TextWrapped = true
	d.TextYAlignment = Enum.TextYAlignment.Top
	titleWidth = t.Size.X.Offset
	blip = onBlip
	-- (the pipeline wraps a chip in a `<Name>Cell` that carries its visibility)
	chip = guiObject(made, "StepChipCell") or Screens.frame(made, "StepChip")
	portrait = guiObject(made, "GuidePortrait")
	if portrait then
		portraitHome = portrait.Position
		local pop = Instance.new("UIScale")
		pop.Name = "TalkPop"
		pop.Parent = portrait
		portraitPop = pop
	end
	for i = 1, 9 do
		local pip = guiObject(made, "Pip" .. i)
		if pip then
			pips[i] = pip
		end
	end
	-- the glow is the box's face turning green or gold for a moment: under the text, faded out
	glow = Screens.frame(made, "DoneGlow")
	local g = glow :: GuiObject
	g.Visible = true
	g.BackgroundTransparency = 1
	glowGradient = g:FindFirstChildOfClass("UIGradient")
	for _, item in g:GetDescendants() do
		if item:IsA("UIStroke") then
			item.Enabled = false
		end
	end

	hand = Screens.image(made, "PointerHand")
	ripple = Screens.image(made, "PointerRipple")
	edge = Screens.frame(made, "EdgeArrow")
	edgeArrow = Screens.image(edge :: GuiObject, "Arrow")
	edgeText = Screens.label(made, "EdgeText")
	frame.ClipsDescendants = false
	-- the dim reaches the real screen edges: under a phone's notch and status bar too (the ScreenGui clipped it to
	-- the safe area, leaving bright bands at the sides and the top). The canvas itself still sits in the safe area.
	made.ClipToDeviceSafeArea = false
	makeSpot(frame)
	frame.ZIndex = 3 -- the box and the hand over the spotlight's sheet
	-- the guide's pictures are fetched now, not when the box first opens (the portrait came in late)
	task.spawn(function()
		pcall(function()
			ContentProvider:PreloadAsync({ portrait :: Instance, hand :: Instance })
		end)
	end)
	-- nothing the guide draws takes a tap, except the SKIP X
	for _, item in made:GetDescendants() do
		if item:IsA("GuiObject") and not item:IsA("GuiButton") then
			item.Active = false
		end
	end
	local skip = Screens.button(made, "GuideSkip")
	skip.Activated:Connect(onSkip)
	-- the SKIP X is small: a phone gets a full-size tap area round it (Screens.touchPad)
	Screens.touchPad(skip, onSkip)
	made.Enabled = true
end

-- canvas units per screen pixel (the canvas's UIScale), and the canvas's top-left in screen pixels
local function frameOf(): (number, Vector2)
	local c, s = canvas, scale
	local k = if s and s.Scale > 0 then s.Scale else 1
	return k, if c then c.AbsolutePosition else Vector2.zero
end

-- a screen point (absolute px) in canvas units
local function toCanvas(at: Vector2): Vector2
	local k, origin = frameOf()
	return (at - origin) / k
end

-- the visible screen in canvas units: top-left and bottom-right
local function screenRect(): (Vector2, Vector2)
	local g = gui
	local size = if g then g.AbsoluteSize else Vector2.new(1280, 720)
	local origin = if g then g.AbsolutePosition else Vector2.zero
	return toCanvas(origin), toCanvas(origin + size)
end

--- True when `obj` is really on screen: it and every ancestor shown, its ScreenGui on, a size.
function GuideUi.visible(obj: Instance?): boolean
	if not obj or not obj:IsA("GuiObject") then
		return false
	end
	if obj.AbsoluteSize.X < 2 or obj.AbsoluteSize.Y < 2 then
		return false
	end
	local node: Instance? = obj
	while node do
		if node:IsA("GuiObject") then
			if not node.Visible then
				return false
			end
		elseif node:IsA("LayerCollector") then
			return node.Enabled
		end
		node = node.Parent
	end
	return false
end

-- the face lights up for a moment (green: a step done; gold: the guide says something new)
local function flash(top: Color3, bottom: Color3, strength: number, seconds: number)
	local g = glow
	if not g then
		return
	end
	if glowGradient then
		glowGradient.Color = ColorSequence.new(top, bottom)
	else
		g.BackgroundColor3 = top
	end
	g.BackgroundTransparency = 1 - strength
	TweenService
		:Create(g, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		})
		:Play()
end

local function boxPosition(): UDim2
	return UDim2.new(0.5, 0, 1, -floor)
end

--- What the guide says now (nil hides the box). A new line is typed out from its first letter; the chip
--- and the pips change without retyping.
function GuideUi.say(view: Box?)
	local b, t, d = box, title, detail
	if not b or not t or not d then
		return
	end
	if not view then
		shown = nil
		b.Visible = false
		return
	end
	local was = shown
	local fresh = was == nil or was.title ~= view.title or was.detail ~= view.detail
	shown = view
	local hasChip = view.chip ~= nil and view.chip ~= ""
	if chipText then
		chipText.Text = view.chip or ""
	end
	if chip then
		chip.Visible = hasChip
	end
	-- the title gives way to the chip beside it
	local room = if hasChip then CHIP_ROOM else 0
	t.Size = UDim2.new(0, titleWidth - room, t.Size.Y.Scale, t.Size.Y.Offset)
	for i, pip in pips do
		Screens.tint(
			pip,
			if i < view.step then PIP_DONE elseif i == view.step then PIP_NOW else PIP_NEXT
		)
	end
	if fresh then
		t.Text = view.title
		d.Text = view.detail
		d.MaxVisibleGraphemes = 0
		typed = 0
		blipAt = 0
		typeTotal = utf8.len(view.detail) or #view.detail
		-- a new line: the face lifts for a moment (a pale light: gold over the navy went muddy, seen in play)
		flash(LIFT_TOP, LIFT_BOTTOM, 0.22, 0.5)
		-- the guide perks up as it starts to speak
		local pop = portraitPop
		if pop then
			pop.Scale = 1.1
			TweenService:Create(
				pop,
				TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
	end
	if not b.Visible then
		-- it comes up straight where it belongs (no glide in from its last place)
		floor, fit = floorWant, fitWant
		if holder then
			holder.Position = boxPosition()
		end
		if fitScale then
			fitScale.Scale = fit
		end
		b.Visible = true
		Screens.pop(b, 0.8)
	elseif fresh and (was == nil or was.title ~= view.title) then
		Screens.pop(b, 0.94)
	end
end

--- A finished step: the box flashes green and gives a little jump.
function GuideUi.done()
	flash(GREEN_TOP, GREEN_BOTTOM, 0.75, 0.9)
	if box then
		Screens.pop(box, 1.07)
	end
end

--- Canvas px from the BOTTOM of the screen the box takes up, its gap over it included (0 when hidden): the HUD
--- lifts THROW over it and pages lay themselves out above it.
function GuideUi.reserve(): number
	local b = box
	if not b or not b.Visible then
		return 0
	end
	return floorWant + BOX_HEIGHT * fitWant + CLEAR
end

--- Point at `obj` (nil: no pointer): the glove taps it. See Point.
function GuideUi.point(obj: GuiObject?, p: Point?)
	target = obj
	point = p or {}
end

-- where the hand stands, from where the target is on the screen
local function sideFor(centre: Vector2, low: Vector2, high: Vector2): string
	if point.side then
		return point.side
	end
	local width = high.X - low.X
	if centre.X < low.X + width * 0.28 then
		return "right"
	elseif centre.X > high.X - width * 0.28 then
		return "left"
	elseif centre.Y > low.Y + (high.Y - low.Y) * 0.62 then
		return "above"
	end
	return "below"
end

-- the hand's facing per side (its image points up) and the way it moves toward the target
local ROTATION = { right = -90, left = 90, above = 180, below = 0 }
local TOWARD = {
	right = Vector2.new(-1, 0),
	left = Vector2.new(1, 0),
	above = Vector2.new(0, 1),
	below = Vector2.new(0, -1),
}

-- a canvas vector turned clockwise by `degrees` (GUI rotation is clockwise, y down)
local function turn(v: Vector2, degrees: number): Vector2
	local r = math.rad(degrees)
	local c, s = math.cos(r), math.sin(r)
	return Vector2.new(v.X * c - v.Y * s, v.X * s + v.Y * c)
end

local function ease(t: number): number
	return t * t * (3 - 2 * t)
end

local function placePointer(now: number)
	local obj, img, ring = target, hand, ripple
	if not img or not ring then
		return
	end
	local on = obj ~= nil and GuideUi.visible(obj)
	img.Visible = on
	if not on or not obj then
		ring.Visible = false
		return
	end
	local o = obj :: GuiObject
	local topLeft = toCanvas(o.AbsolutePosition)
	local k = frameOf()
	local size = o.AbsoluteSize / k
	local centre = topLeft + size / 2
	local low, high = screenRect()
	local side = sideFor(centre, low, high)
	local toward = TOWARD[side] or Vector2.new(0, -1)
	-- where the fingertip presses: just inside the button's edge on the hand's side, so its face stays readable
	local span = if toward.X ~= 0 then size.X else size.Y
	local inset = math.min(12, span * 0.2)
	local press = centre - toward * (span / 2 - inset)
	-- one tap: ease in (0 .. 0.38), press (.. 0.5), ease back (.. 1)
	local phase = (now % TAP_PERIOD) / TAP_PERIOD
	local away, squash
	if phase < 0.38 then
		away = TAP_REACH * (1 - ease(phase / 0.38))
		squash = 1
	elseif phase < 0.5 then
		away = -2
		squash = 0.9
	else
		away = TAP_REACH * ease((phase - 0.5) / 0.5)
		squash = 1
	end
	if lastPhase < 0.38 and phase >= 0.38 then
		rippleAt, rippleWhere = now, press
	end
	lastPhase = phase
	local tip = press - toward * away
	local rotation = (ROTATION[side] or 0)
		+ (if side == "right" or side == "above" then TILT else -TILT)
	local sizePx = HAND * squash
	local fromCentre = turn((FINGERTIP - Vector2.new(0.5, 0.5)) * sizePx, rotation)
	local at = tip - fromCentre
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromOffset(at.X, at.Y)
	img.Size = UDim2.fromOffset(sizePx, sizePx)
	img.Rotation = rotation
	-- the ripple: one gold ring out from the fingertip per press
	local age = now - rippleAt
	if rippleAt >= 0 and age < 0.5 then
		local t = age / 0.5
		local across = 22 + 70 * ease(t)
		ring.Visible = true
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = UDim2.fromOffset(rippleWhere.X, rippleWhere.Y)
		ring.Size = UDim2.fromOffset(across, across)
		ring.ImageTransparency = 0.15 + 0.85 * t
	else
		ring.Visible = false
	end
end

-- THE SPOTLIGHT: the hole eases onto what is focused (opening wide first), the sheets fade in; off, they fade out
local function placeSpot(dt: number)
	local marker, edgeFrame, line, sheets = hole, rim, rimStroke, dims
	if not marker or not edgeFrame or not line or not canvas or #sheets < 4 then
		return
	end
	local k = frameOf()
	local focus = point.focus or target
	local on = point.spot == true and focus ~= nil and GuideUi.visible(focus)
	if on and focus then
		-- canvas units, as the hand is placed (SPOT_PAD and SPOT_OPEN stay screen px)
		local pad = Vector2.new(SPOT_PAD, SPOT_PAD) / k
		local low = toCanvas(focus.AbsolutePosition) - pad
		local high = toCanvas(focus.AbsolutePosition + focus.AbsoluteSize) + pad
		local current = spotLow
		if not current then
			-- it opens wide round the target and closes onto it
			local open = Vector2.new(SPOT_OPEN, SPOT_OPEN) / k
			current = low - open
			spotHigh = high + open
		end
		local a = math.min(1, dt * 11)
		spotLow = current:Lerp(low, a)
		spotHigh = spotHigh:Lerp(high, a)
		spotAlpha += (SPOT_DIM - spotAlpha) * math.min(1, dt * 7)
	else
		spotAlpha += (1 - spotAlpha) * math.min(1, dt * 9)
		if spotAlpha > 0.985 then
			spotAlpha = 1
			spotLow = nil
		end
	end
	local lowNow = spotLow
	local visible = lowNow ~= nil and spotAlpha < 0.985
	marker.Visible = visible
	edgeFrame.Visible = visible
	for _, sheet in sheets do
		sheet.Visible = visible
	end
	if not visible or not lowNow then
		return
	end
	-- the hole's edges on WHOLE canvas units, every size derived from them: a UDim2 offset is a whole number, so a
	-- position and a size rounded apart missed each other by a unit and left a hairline across the screen where two
	-- sheets met (seen on a phone)
	local x, y = math.floor(lowNow.X + 0.5), math.floor(lowNow.Y + 0.5)
	local x1 = math.max(math.floor(spotHigh.X + 0.5), x + 4)
	local y1 = math.max(math.floor(spotHigh.Y + 0.5), y + 4)
	local w, h = x1 - x, y1 - y
	marker.Position = UDim2.fromOffset(x, y)
	marker.Size = UDim2.fromOffset(w, h)
	-- the four sheets: above and below run the whole width, left and right fill the band between them
	local R = DIM_REACH
	local top, bottom, left, right = sheets[1], sheets[2], sheets[3], sheets[4]
	top.AnchorPoint = Vector2.new(0, 1)
	top.Position = UDim2.fromOffset(x - R, y)
	top.Size = UDim2.fromOffset(w + 2 * R, R)
	bottom.AnchorPoint = Vector2.zero
	bottom.Position = UDim2.fromOffset(x - R, y1)
	bottom.Size = UDim2.fromOffset(w + 2 * R, R)
	left.AnchorPoint = Vector2.new(1, 0)
	left.Position = UDim2.fromOffset(x, y)
	left.Size = UDim2.fromOffset(R, h)
	right.AnchorPoint = Vector2.zero
	right.Position = UDim2.fromOffset(x1, y)
	right.Size = UDim2.fromOffset(R, h)
	for _, sheet in sheets do
		sheet.BackgroundTransparency = spotAlpha
	end
	-- the gold rim just round the hole (a small round: the sheets' corners are square)
	edgeFrame.Position = marker.Position
	edgeFrame.Size = marker.Size
	if rimCorner then
		rimCorner.CornerRadius = UDim.new(0, math.min(6 / k, w / 2, h / 2))
	end
	-- (a stroke in the canvas is scaled with it: the rim stays RIM_PX screen px)
	line.Thickness = RIM_PX / k
	-- the edge comes up with the sheets (steady: no pulsing border)
	line.Transparency = 1 - (1 - spotAlpha) / (1 - SPOT_DIM) * 0.9
end

--- The off-screen arrow for a world point (nil: none). Shown only while the point is off the screen.
function GuideUi.edge(world: Vector3?, from: Vector3?)
	local e, img, words = edge, edgeArrow, edgeText
	if not e or not img or not words then
		return
	end
	local camera = workspace.CurrentCamera
	if not world or not camera then
		e.Visible = false
		return
	end
	local projected, onScreen = camera:WorldToViewportPoint(world)
	local view = camera.ViewportSize
	local inside = onScreen
		and projected.Z > 0
		and projected.X > 40
		and projected.X < view.X - 40
		and projected.Y > 40
		and projected.Y < view.Y - 40
	if inside then
		e.Visible = false
		return
	end
	-- from the screen's middle toward the point. Behind the camera it says "turn": the arrow stands on the
	-- left or right edge, level, pointing the way to turn
	local mid = view / 2
	local dir: Vector2
	if projected.Z < 0 then
		local toward = world - camera.CFrame.Position
		local right = camera.CFrame.RightVector:Dot(toward)
		dir = Vector2.new(if right >= 0 then 1 else -1, 0)
	else
		dir = Vector2.new(projected.X, projected.Y) - mid
		if dir.Magnitude < 1 then
			dir = Vector2.new(0, -1)
		end
		dir = dir.Unit
	end
	-- on a box inside the screen: clear of the HUD's button columns at both sides (EDGE_MARGIN canvas px in),
	-- under the guide's box, and above a phone's thumbstick and jump button (the box ends at 66% of the height)
	local k = frameOf()
	local margin = EDGE_MARGIN * k
	local left, right = margin, view.X - margin
	local top, bottom = 170 * k, view.Y * 0.66
	local tx = if dir.X > 0
		then (right - mid.X) / dir.X
		elseif dir.X < 0 then (left - mid.X) / dir.X
		else math.huge
	local ty = if dir.Y > 0
		then (bottom - mid.Y) / dir.Y
		elseif dir.Y < 0 then (top - mid.Y) / dir.Y
		else math.huge
	local at = mid + dir * math.min(tx, ty)
	-- (IgnoreGuiInset: viewport px and GUI absolute px are one space)
	local spot = toCanvas(at)
	e.AnchorPoint = Vector2.new(0.5, 0.5)
	e.Position = UDim2.fromOffset(spot.X, spot.Y)
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.new(0.5, 0, 0, 24)
	img.Rotation = math.deg(math.atan2(dir.X, -dir.Y))
	words.AnchorPoint = Vector2.new(0.5, 0.5)
	words.Position = UDim2.new(0.5, 0, 1, -10)
	local distance = if from then math.floor((world - from).Magnitude + 0.5) else nil
	words.Text = if distance then `{distance}m` else ""
	e.Visible = true
end

--- (kept for the caller) The toasts hold the very top of the screen and the box the bottom: nothing to do.
function GuideUi.setToasts(_toastHeight: number) end

-- an element's box in canvas units: left, top, right, bottom (nil when it is not drawn)
local function rectOf(o: GuiObject): (number?, number, number, number)
	if not GuideUi.visible(o) then
		return nil, 0, 0, 0
	end
	local k = frameOf()
	local low = toCanvas(o.AbsolutePosition)
	local size = o.AbsoluteSize / k
	return low.X, low.Y, low.X + size.X, low.Y + size.Y
end

-- where the box stands this frame: just above the highest thing under it that shares its width, and as large as
-- the gap up to what must stay clear over it allows
local function measure()
	local c = canvas
	if not c then
		return
	end
	local width, height = c.AbsoluteSize.X, c.AbsoluteSize.Y
	local k = frameOf()
	width, height = width / k, height / k
	local spanLow = width / 2 - BOX_WIDTH / 2 - PORTRAIT_OUT
	local spanHigh = width / 2 + BOX_WIDTH / 2
	local want = FLOOR_MIN
	for _, o in below do
		local l, t, r, bottom = rectOf(o)
		-- only what sits in the lower half and shares the box's width
		if l and r > spanLow and l < spanHigh and bottom > height / 2 then
			want = math.max(want, height - t + CLEAR)
		end
	end
	local ceiling = 0
	for _, o in above do
		local l, _, r, bottom = rectOf(o)
		if l and r > spanLow and l < spanHigh then
			ceiling = math.max(ceiling, bottom + CLEAR)
		end
	end
	local room = height - want - ceiling
	floorWant = math.floor(want + 0.5)
	fitWant = if ceiling > 0 then math.clamp(room / BOX_HEIGHT, MIN_FIT, 1) else 1
end

-- the body types itself out; the portrait sways while it "talks"
local function typeOut(dt: number, now: number)
	local d, b = detail, box
	if not d or not b or not b.Visible then
		return
	end
	local talking = typed < typeTotal
	if talking then
		typed = math.min(typeTotal, typed + dt * TYPE_SPEED)
		local letters = math.floor(typed)
		d.MaxVisibleGraphemes = letters
		if letters >= blipAt + TYPE_BLIP then
			blipAt = letters
			if blip then
				blip()
			end
		end
		if typed >= typeTotal then
			d.MaxVisibleGraphemes = -1
		end
	end
	local face = portrait
	if face then
		-- (owner, 2026-11-28: the first version "kinda jitters or feels like low fps shake": it moved the
		-- picture 1.5 to 3 px in WHOLE pixels, since a UDim2 offset is an integer.) The motion is a turn about
		-- the picture's middle and a float in SCALE units: a turned image is drawn at sub-pixel positions, so
		-- both are smooth at any size. Idle: a slow sway and breath; talking: a livelier nod; the two blend.
		talk += ((if talking then 1 else 0) - talk) * math.min(1, dt * 5)
		local sway = math.sin(now * 2.1) * 1.4 * (1 - talk) + math.sin(now * 7.4) * 3.2 * talk
		local float = math.sin(now * 2.9) * 2.2 * (1 - talk) + math.sin(now * 14.8) * 2.6 * talk
		-- never exactly level: an unturned image snaps back to whole pixels
		face.Rotation = if math.abs(sway) < 0.02 then 0.02 else sway
		face.Position = portraitHome + UDim2.fromScale(0, float / BOX_HEIGHT)
	end
end

--- Every frame while the guide shows: the typing, the pointer, the spotlight.
-- the screens' pieces the box measures, looked up again now and then (a screen is built on first use)
local resolvedAt = -math.huge
local function resolve(now: number)
	if now - resolvedAt < 2 then
		return
	end
	resolvedAt = now
	local function lookup(list: { { string } }): { GuiObject }
		local out = {}
		for _, item in list do
			local ok, screen = pcall(Screens.get, item[1])
			local found = ok and screen and screen:FindFirstChild(item[2], true)
			if found and found:IsA("GuiObject") then
				table.insert(out, found)
			end
		end
		return out
	end
	below = lookup(BELOW)
	above = lookup(ABOVE)
end

-- the box eases to where it should stand (and to the size the gap allows)
local function placeBox(dt: number)
	local h, f, b = holder, fitScale, box
	if not h or not f or not b or not b.Visible then
		return
	end
	measure()
	local a = 1 - math.exp(-dt * 12)
	floor += (floorWant - floor) * a
	fit += (fitWant - fit) * a
	if math.abs(floorWant - floor) < 0.5 then
		floor = floorWant
	end
	h.Position = boxPosition()
	f.Scale = fit
end

function GuideUi.step(dt: number)
	local now = os.clock()
	resolve(now)
	placeBox(dt)
	typeOut(dt, now)
	placePointer(now)
	placeSpot(dt)
end

-- ---------------------------------------------------------------- finale --

local CONFETTI = {
	Color3.fromHex("FFC93C"),
	Color3.fromHex("FF5A5F"),
	Color3.fromHex("38BDF8"),
	Color3.fromHex("34D17A"),
	Color3.fromHex("FF4FA3"),
	Color3.fromHex("FFFFFF"),
}

-- confetti on the finale stage (canvas units): a burst out of the portrait, then a rain from the top
local function confetti(layer: GuiObject, count: number, origin: Vector2)
	local pieces: {
		{
			gui: GuiObject,
			x: number,
			y: number,
			vx: number,
			vy: number,
			spin: number,
			sway: number,
			phase: number,
		}
	} =
		{}
	for i = 1, count do
		local piece =
			Screens.template(if i % 5 == 0 then "ConfettiStarTemplate" else "ConfettiTemplate")
		local colour = CONFETTI[math.random(1, #CONFETTI)]
		if piece:IsA("ImageLabel") then
			piece.ImageColor3 = colour
		else
			piece.BackgroundColor3 = colour
		end
		piece.AnchorPoint = Vector2.new(0.5, 0.5)
		piece.ZIndex = 30
		local x, y, vx, vy
		if i <= count * 0.6 then
			local angle = math.random() * math.pi * 2
			local speed = 360 + math.random() * 560
			x, y = origin.X, origin.Y
			vx, vy = math.cos(angle) * speed, math.sin(angle) * speed - 360
		else
			x, y = 60 + math.random() * 1160, -20 - math.random() * 240
			vx, vy = (math.random() - 0.5) * 60, 60 + math.random() * 120
		end
		piece.Position = UDim2.fromOffset(x, y)
		piece.Rotation = math.random(0, 359)
		piece.Visible = true
		piece.Parent = layer
		table.insert(pieces, {
			gui = piece,
			x = x,
			y = y,
			vx = vx,
			vy = vy,
			spin = (math.random() - 0.5) * 720,
			sway = 20 + math.random() * 40,
			phase = math.random() * 6,
		})
	end
	local started = os.clock()
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function(dt: number)
		local t = os.clock() - started
		if t > 5.2 then
			for _, p in pieces do
				p.gui:Destroy()
			end
			if connection then
				connection:Disconnect()
			end
			return
		end
		for _, p in pieces do
			p.vy = math.min(p.vy + 620 * dt, 260 + p.sway * 2) -- gravity, then falling paper's own pace
			p.vx *= 1 - 1.6 * dt
			p.x += (p.vx + math.sin(t * 3 + p.phase) * p.sway) * dt
			p.y += p.vy * dt
			-- (a turned piece past the canvas's edge is simply not drawn: nothing to clean up)
			p.gui.Position = UDim2.fromOffset(p.x, p.y)
			p.gui.Rotation += p.spin * dt
			if t > 3.8 then
				local fade = math.clamp((t - 3.8) / 1.4, 0, 1)
				if p.gui:IsA("ImageLabel") then
					p.gui.ImageTransparency = fade
				else
					p.gui.BackgroundTransparency = fade
				end
			end
		end
	end)
end

local function tween(
	what: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	TweenService:Create(
		what,
		TweenInfo.new(
			seconds,
			style or Enum.EasingStyle.Quad,
			direction or Enum.EasingDirection.Out
		),
		goal
	):Play()
end

--- THE FINALE (owner, 2026-11-28: "do smth of celebration and sfx too to give the proper suspense, along with the
--- reward"). About 4.5 s, then `after` (the reward card). `sound(role, volume)` plays the sounds; `who` is the
--- player's name. Yields: call it in its own thread.
---   0.0  the screen dims, a riser builds, the guide's portrait rises in the middle on turning gold rays that grow
---   1.9  the burst: a white flash, the sting, confetti, GUIDE COMPLETE! slammed in, the stars pop
---   4.3  it clears (the confetti still falls) and the reward follows
function GuideUi.finale(who: string, sound: (role: string, volume: number?) -> (), after: () -> ())
	local g = gui
	local stage = g and guiObject(g, "FinaleStage")
	if not g or not stage then
		after()
		return
	end
	GuideUi.hide()
	local rays = Screens.image(stage, "FinaleRays")
	local rays2 = Screens.image(stage, "FinaleRays2")
	local shine = Screens.image(stage, "FinaleGlow")
	local face = Screens.image(stage, "FinalePortrait")
	local head = Screens.label(stage, "FinaleTitle")
	local sub = Screens.label(stage, "FinaleSub")
	sub.Text = `You're ready, {who}! Go catch them all!`
	local stars: { ImageLabel } = {}
	for i = 1, 6 do
		local star = stage:FindFirstChild("FinaleStar" .. i, true)
		if star and star:IsA("ImageLabel") then
			table.insert(stars, star)
		end
	end
	-- the dim sheet and the flash: whole-screen frames on the ScreenGui, under the stage
	local dim = Instance.new("Frame")
	dim.Name = "FinaleDim"
	dim.Size = UDim2.fromScale(1, 1)
	dim.BackgroundColor3 = INK
	dim.BackgroundTransparency = 1
	dim.BorderSizePixel = 0
	dim.Active = false
	dim.ZIndex = 1
	dim.Parent = g
	local white = dim:Clone()
	white.Name = "FinaleFlash"
	white.BackgroundColor3 = Color3.new(1, 1, 1)
	white.ZIndex = 4
	white.Parent = g

	-- every piece's rest state, read once (a second finale in one session starts from the same picture)
	local function rest(obj: GuiObject, attr: string, value: any): any
		local kept = obj:GetAttribute(attr)
		if kept == nil then
			obj:SetAttribute(attr, value)
			return value
		end
		return kept
	end
	local faceSize = rest(face, "RestSize", face.Size) :: UDim2
	local facePos = rest(face, "RestPosition", face.Position) :: UDim2
	local raysSize = rest(rays, "RestSize", rays.Size) :: UDim2
	local rays2Size = rest(rays2, "RestSize", rays2.Size) :: UDim2
	local shineSize = rest(shine, "RestSize", shine.Size) :: UDim2
	local raysAlpha = rest(rays, "RestAlpha", rays.ImageTransparency) :: number
	local rays2Alpha = rest(rays2, "RestAlpha", rays2.ImageTransparency) :: number
	local shineAlpha = rest(shine, "RestAlpha", shine.ImageTransparency) :: number

	local function scaled(size: UDim2, k: number): UDim2
		return UDim2.fromOffset(size.X.Offset * k, size.Y.Offset * k)
	end
	local function headScale(): UIScale
		local found = head:FindFirstChild("Slam")
		if found and found:IsA("UIScale") then
			return found
		end
		local made = Instance.new("UIScale")
		made.Name = "Slam"
		made.Parent = head
		return made
	end

	-- 0.0: set up, dim, riser, the portrait rises
	head.Visible = false
	sub.Visible = false
	for _, star in stars do
		star.Visible = false
	end
	rays.Size, rays2.Size, shine.Size =
		scaled(raysSize, 0.3), scaled(rays2Size, 0.3), scaled(shineSize, 0.4)
	rays.ImageTransparency, rays2.ImageTransparency, shine.ImageTransparency = 1, 1, 1
	face.Size = scaled(faceSize, 0.45)
	face.Position = facePos + UDim2.fromOffset(0, 150)
	face.ImageTransparency = 1
	stage.Visible = true
	local turning = true
	local spin = RunService.RenderStepped:Connect(function(dt: number)
		if turning then
			rays.Rotation += 26 * dt
			rays2.Rotation -= 40 * dt
		end
	end)
	sound("suspense_riser", 0.8)
	tween(dim, 0.6, { BackgroundTransparency = 0.38 })
	tween(
		face,
		0.9,
		{ Size = scaled(faceSize, 0.82), Position = facePos, ImageTransparency = 0 },
		Enum.EasingStyle.Back
	)
	tween(
		rays,
		1.9,
		{ Size = scaled(raysSize, 0.8), ImageTransparency = math.min(1, raysAlpha + 0.25) },
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.In
	)
	tween(
		shine,
		1.9,
		{ Size = scaled(shineSize, 0.85), ImageTransparency = shineAlpha },
		Enum.EasingStyle.Sine,
		Enum.EasingDirection.In
	)
	task.wait(1.3)
	-- the last beat before the burst: the portrait draws in
	tween(
		face,
		0.55,
		{ Size = scaled(faceSize, 0.72) },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	task.wait(0.6)

	-- 1.9: the burst
	sound("level_up", 1)
	sound("upgrade_burst", 0.7)
	white.BackgroundTransparency = 0.15
	tween(white, 0.5, { BackgroundTransparency = 1 })
	tween(face, 0.4, { Size = faceSize }, Enum.EasingStyle.Back)
	tween(rays, 0.4, { Size = raysSize, ImageTransparency = raysAlpha }, Enum.EasingStyle.Back)
	rays2.ImageTransparency = rays2Alpha
	tween(rays2, 0.45, { Size = rays2Size }, Enum.EasingStyle.Back)
	tween(shine, 0.4, { Size = shineSize }, Enum.EasingStyle.Back)
	local k = frameOf()
	local centre = toCanvas(face.AbsolutePosition + face.AbsoluteSize / 2)
	confetti(stage, 80, if k > 0 then centre else Vector2.new(640, 286))
	local slam = headScale()
	slam.Scale = 2.4
	head.Visible = true
	tween(slam, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
	task.wait(0.3)
	sound("banner_slam", 0.8)
	sub.Visible = true
	Screens.fadeText(sub, 1, 0, 0.35)
	for i, star in stars do
		task.delay(0.08 * i, function()
			star.Visible = true
			Screens.pop(star, 0.2)
		end)
	end
	task.wait(2.1)

	-- 4.3: it clears; the reward follows under the falling confetti
	tween(dim, 0.45, { BackgroundTransparency = 1 })
	tween(
		face,
		0.35,
		{ Size = scaled(faceSize, 0.6), ImageTransparency = 1 },
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In
	)
	tween(rays, 0.35, { ImageTransparency = 1 })
	tween(rays2, 0.35, { ImageTransparency = 1 })
	tween(shine, 0.35, { ImageTransparency = 1 })
	head.Visible = false
	sub.Visible = false
	for _, star in stars do
		star.Visible = false
	end
	task.wait(0.4)
	turning = false
	spin:Disconnect()
	after()
	-- the stage stays up (empty) while the confetti falls, then goes
	task.wait(5)
	stage.Visible = false
	dim:Destroy()
	white:Destroy()
end

--- Everything off (the guide is hidden, finished or skipped).
function GuideUi.hide()
	GuideUi.say(nil)
	GuideUi.point(nil)
	GuideUi.edge(nil)
	placePointer(os.clock())
	spotAlpha = 1
	spotLow = nil
	if hole and rim then
		hole.Visible = false
		rim.Visible = false
		for _, sheet in dims do
			sheet.Visible = false
		end
	end
end

return GuideUi
