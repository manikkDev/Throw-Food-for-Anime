--!strict
-- ThrowRelease - the moment the player lets the throw meter go.
--
-- Owner, 2026-11-29 (second look): the first version (rays, rings and stars bursting off the meter's
-- marker) looked cheap and burst "at some random position": the marker is wherever it was let go, and
-- the meter vanishes the instant the throw's cinematic starts. "Do something simple and just for the
-- dramatic effect." So it is ONE beat, always in the same place, the middle of the screen:
--
--   PERFECT   an impact frame: the screen blinks white, a big gold "PERFECT!" slams down from large
--             and shakes once, holds, then swells and fades. One heavy hit sound (the cinematic plays
--             the perfect chime itself at the release: ThrowSequence).
--   a normal  a small white "NICE!" pops in and fades. Nothing else.
--
-- Its own ScreenGui (the meter's is switched off when the cinematic starts), over the cinematic's
-- letterbox. Client only; it never errors into the throw.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Sound = require(script.Parent.Parent.Controllers.SoundController)

local ThrowRelease = {}

local ORDER = 44 -- over the meter, the reveal's letterbox and the toasts (40); under ScreenFade (45)
local INK = Color3.fromHex("161A48")
local GOLD_TOP = Color3.fromHex("FFFBD6")
local GOLD = Color3.fromHex("FFE14A")
local GOLD_DEEP = Color3.fromHex("FFAE1F")
local WHITE = Color3.new(1, 1, 1)
local CYAN = Color3.fromHex("BDF3FF")
-- a little above the middle: under the zone name the flight camera shows at the top, over the food
local AT = UDim2.fromScale(0.5, 0.4)

local root: Frame? = nil
local stamp = 0

local function layer(): Frame
	local existing = root
	if existing and existing.Parent then
		return existing
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "ThrowRelease"
	gui.DisplayOrder = ORDER
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	local frame = Instance.new("Frame")
	frame.Name = "Root"
	frame.BackgroundTransparency = 1
	frame.Size = UDim2.fromScale(1, 1)
	frame.Active = false
	frame.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	root = frame
	return frame
end

local function tween(
	target: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	delay: number?
)
	TweenService:Create(
		target,
		TweenInfo.new(
			seconds,
			style or Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out,
			0,
			false,
			delay or 0
		),
		goal
	):Play()
end

-- the word, sized from the screen (a twelfth of its height for PERFECT), with a thick ink outline
local function word(
	parent: Instance,
	text: string,
	height: number,
	colours: { Color3 },
	stroke: number
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = "Word"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = AT
	label.Size = UDim2.new(0.8, 0, 0, height)
	label.Font = Enum.Font.FredokaOne
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = WHITE
	label.ZIndex = 3
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	local keys = {}
	for i, c in colours do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / math.max(#colours - 1, 1), c))
	end
	shade.Color = ColorSequence.new(keys)
	shade.Parent = label
	local outline = Instance.new("UIStroke")
	outline.Color = INK
	outline.Thickness = stroke
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	outline.LineJoinMode = Enum.LineJoinMode.Round
	outline.Parent = label
	label.Parent = parent
	return label
end

-- (started only when the hold ends: a tween made now with a delay would CANCEL the slam-in tween on the
-- same property at once; seen in play, the word stayed 40% see-through and read olive)
local function fadeOut(label: TextLabel, delay: number, seconds: number, grow: number)
	task.delay(delay, function()
		if not label.Parent then
			return
		end
		local scale = label:FindFirstChildOfClass("UIScale")
		local outline = label:FindFirstChildOfClass("UIStroke")
		tween(label, seconds, { TextTransparency = 1 })
		if outline then
			tween(outline, seconds, { Transparency = 1 })
		end
		if scale then
			tween(scale, seconds, { Scale = grow })
		end
	end)
end

local function perfect(parent: Frame, screenY: number)
	-- the impact frame: a white blink over everything
	local blink = Instance.new("Frame")
	blink.Name = "Blink"
	blink.Size = UDim2.fromScale(1, 1)
	blink.BackgroundColor3 = WHITE
	blink.BackgroundTransparency = 0.35
	blink.BorderSizePixel = 0
	blink.ZIndex = 1
	blink.Parent = parent
	tween(blink, 0.22, { BackgroundTransparency = 1 })

	local label =
		word(parent, "PERFECT!", math.floor(screenY / 8), { GOLD_TOP, GOLD, GOLD_DEEP }, 5)
	local scale = Instance.new("UIScale")
	scale.Scale = 2.4
	scale.Parent = label
	label.TextTransparency = 0.4
	-- slams down onto the screen
	tween(scale, 0.13, { Scale = 1 }, Enum.EasingStyle.Quad)
	tween(label, 0.13, { TextTransparency = 0 }, Enum.EasingStyle.Quad)
	-- and the screen takes the hit: one short shake
	task.delay(0.13, function()
		local jolt = math.max(4, screenY / 120)
		for i, dx in { 1, -0.8, 0.5, -0.25, 0 } do
			if not label.Parent then
				return
			end
			label.Position = AT
				+ UDim2.fromOffset(dx * jolt, (if i % 2 == 0 then 1 else -1) * dx * jolt * 0.5)
			task.wait(0.03)
		end
	end)
	fadeOut(label, 0.85, 0.3, 1.15)
	Sound:Play("odds_slam", nil, { volume = 0.7 })
end

local function nice(parent: Frame, screenY: number)
	local label = word(parent, "NICE!", math.floor(screenY / 16), { WHITE, CYAN }, 4)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.5
	scale.Parent = label
	tween(scale, 0.18, { Scale = 1 }, Enum.EasingStyle.Back)
	fadeOut(label, 0.45, 0.25, 1.08)
	Sound:Play("toast_pop", nil, { volume = 0.8 })
end

--- The release: `isPerfect` picks the moment. Never errors.
function ThrowRelease.play(isPerfect: boolean)
	local ok, err = pcall(function()
		local holder = layer()
		-- a new release clears the last one (Auto Throw is excluded by the caller, but taps can be quick)
		stamp += 1
		local mine = stamp
		for _, old in holder:GetChildren() do
			old:Destroy()
		end
		local burst = Instance.new("Frame")
		burst.Name = "Release"
		burst.BackgroundTransparency = 1
		burst.Size = UDim2.fromScale(1, 1)
		burst.Parent = holder
		local camera = workspace.CurrentCamera
		local screenY = if camera then camera.ViewportSize.Y else 720
		if isPerfect then
			perfect(burst, screenY)
		else
			nice(burst, screenY)
		end
		task.delay(1.4, function()
			if stamp == mine or burst.Parent then
				burst:Destroy()
			end
		end)
	end)
	if not ok then
		warn(`[ThrowRelease] failed inert: {err}`)
	end
end

return ThrowRelease
