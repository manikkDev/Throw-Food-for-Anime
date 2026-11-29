--!strict
-- AdminPanel - the owner's admin panel, v2 (plan 22, design/plan/22-owner-admin-panel.md).
--
-- Owner, 2026-11-29 (v1: "bring it to the center ... the ui ux of it is so ass ... make it even more advanced with
-- advanced layouts, styling, animations, vfx, designs, icons ... perfectly placed ... only accessible by me"):
--   * ONLY RealSwertz (Core/Owner, by user id): the crown is built for that account alone, and OwnerService
--     refuses every other caller, Studio testers and other developers included.
--   * A centred window over a dimmed backdrop, below Roblox's top bar on every screen, scaled to fit.
--   * One look: a dark glass window inside a turning gold / violet / cyan rim, a drifting star field, a gold
--     header with a sweeping shine. A sidebar whose highlight slides to the section picked. Cards with an icon
--     badge; buttons with an icon, a hover lift, a press dip and a ripple. Toasts slide in for every answer.
--   * Every section's cards slide in one after another. Nothing is placed by hand where a layout can place it, so
--     nothing overlaps at any size.
-- Sections: DASHBOARD (server, events, announcement), PLAYERS (search, cards, target + profile), GIVE (amounts,
-- a hero by rarity or by name, progress, passes), NERF (take, timed locks), MODERATE (move, kick, ban, unban),
-- ME (fly, noclip, speed, jump, travel), LOGS (audit). Crown in the bottom-right corner or F3; Esc closes.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Net = require(ReplicatedStorage.Shared.Net)
local Owner = require(ReplicatedStorage.Shared.Core.Owner)

local AdminPanel = {}

-- ---------------------------------------------------------------- look

local WIN_W, WIN_H = 920, 600
local SHORT_W, SHORT_H = 780, 440 -- a phone: shorter, so the type stays readable
local SIDE_W = 196
local HEAD_H = 70
local FOOT_H = 34

local C = {
	ink = Color3.fromHex("070920"),
	deep = Color3.fromHex("0C0F2E"),
	glass = Color3.fromHex("141840"),
	glassHi = Color3.fromHex("1C2154"),
	card = Color3.fromHex("1A1F4E"),
	cardHi = Color3.fromHex("232966"),
	well = Color3.fromHex("10132F"),
	rim = Color3.fromHex("3A42A6"),
	soft = Color3.fromHex("A9B0EE"),
	faint = Color3.fromHex("6D74B8"),
	white = Color3.new(1, 1, 1),
	gold = Color3.fromHex("FFC93C"),
	amber = Color3.fromHex("F59E0B"),
	good = Color3.fromHex("2FD07A"),
	bad = Color3.fromHex("F0473C"),
	info = Color3.fromHex("38BDF8"),
	violet = Color3.fromHex("A855F7"),
	pink = Color3.fromHex("EC4899"),
	orange = Color3.fromHex("FF8A3D"),
	slate = Color3.fromHex("4B5398"),
	lilac = Color3.fromHex("8E97F0"),
}

local HEAD = Font.fromEnum(Enum.Font.FredokaOne)
local BOLD = Font.fromEnum(Enum.Font.GothamBold)
local BODY = Font.fromEnum(Enum.Font.GothamMedium)

type Section = { key: string, title: string, icon: string, colour: Color3, note: string }
local SECTIONS: { Section } = {
	{
		key = "dash",
		title = "Dashboard",
		icon = "IconCrown",
		colour = C.gold,
		note = "The server at a glance and its events",
	},
	{
		key = "players",
		title = "Players",
		icon = "IconSquad",
		colour = C.info,
		note = "Find a player and make them the target",
	},
	{
		key = "give",
		title = "Give",
		icon = "IconGift",
		colour = C.good,
		note = "Currencies, heroes, progress and passes",
	},
	{
		key = "nerf",
		title = "Nerf",
		icon = "IconLock",
		colour = C.orange,
		note = "Take things away, restrict for a while",
	},
	{
		key = "mod",
		title = "Moderate",
		icon = "IconClose",
		colour = C.bad,
		note = "Move, kick, ban and unban",
	},
	{
		key = "me",
		title = "Me",
		icon = "IconStar",
		colour = C.violet,
		note = "Your own powers in this server",
	},
	{
		key = "logs",
		title = "Logs",
		icon = "IconIndex",
		colour = C.lilac,
		note = "Everything done from this panel here",
	},
}

local QUICK = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SMOOTH = TweenInfo.new(0.32, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

-- ---------------------------------------------------------------- state

local player = Players.LocalPlayer
local started = false
local isOpen = false
local gui: ScreenGui
local backdrop: TextButton
local window: Frame
local windowScale: UIScale
local opener: TextButton
local content: ScrollingFrame
local sectionIcon: ImageLabel
local sectionTitle: TextLabel
local sectionNote: TextLabel
local statusText: TextLabel
local statusDot: Frame
local targetChip: Frame
local confirmLayer: Frame
local indicator: Frame
local current = "dash"
local railButtons: { [string]: TextButton } = {}
local spinners: { [UIGradient]: number } = {} -- gradients that turn, degrees a second
local tickers: { () -> () } = {} -- live text of the section on screen
local renderers: { [string]: () -> () } = {}

local action: RemoteEvent? = nil
local players: { any } = {}
local server: any = nil
local log: { any } = {}
local targetId: number? = nil
local playerFilter = ""

-- ---------------------------------------------------------------- small builders

local function new(class: string, props: { [string]: any }, parent: Instance?): any
	local made = Instance.new(class)
	for key, value in props do
		(made :: any)[key] = value
	end
	if parent then
		made.Parent = parent
	end
	return made
end

local function round(parent: Instance, r: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, r) }, parent)
end

local function stroke(parent: Instance, thick: number, colour: Color3, alpha: number?): UIStroke
	return new("UIStroke", {
		Thickness = thick,
		Color = colour,
		Transparency = alpha or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		LineJoinMode = Enum.LineJoinMode.Round,
	}, parent)
end

local function gradient(parent: Instance, colours: { Color3 }, rotation: number?): UIGradient
	local points = {}
	for i, c in colours do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / math.max(1, #colours - 1), c))
	end
	return new(
		"UIGradient",
		{ Color = ColorSequence.new(points), Rotation = rotation or 90 },
		parent
	)
end

local function pad(parent: Instance, x: number, y: number?)
	new("UIPadding", {
		PaddingTop = UDim.new(0, y or x),
		PaddingBottom = UDim.new(0, y or x),
		PaddingLeft = UDim.new(0, x),
		PaddingRight = UDim.new(0, x),
	}, parent)
end

local function vlist(parent: Instance, gap: number): UIListLayout
	return new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Left,
	}, parent)
end

local function hlist(parent: Instance, gap: number, wraps: boolean?): UIListLayout
	return new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Wraps = wraps == true,
	}, parent)
end

local function text(
	parent: Instance,
	value: string,
	size: number,
	props: { [string]: any }?
): TextLabel
	local made = new("TextLabel", {
		BackgroundTransparency = 1,
		Text = value,
		TextSize = size,
		FontFace = BOLD,
		TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, 0, 0, size + 8),
	}, parent)
	if props then
		for key, v in props do
			(made :: any)[key] = v
		end
	end
	return made
end

local function iconOf(key: string): string
	return Icons[key .. "Big"] or Icons[key] or ""
end

local function image(
	parent: Instance,
	key: string,
	side: number,
	props: { [string]: any }?
): ImageLabel
	local made = new("ImageLabel", {
		BackgroundTransparency = 1,
		Image = iconOf(key),
		Size = UDim2.fromOffset(side, side),
		ScaleType = Enum.ScaleType.Fit,
	}, parent)
	if props then
		for k, v in props do
			(made :: any)[k] = v
		end
	end
	return made
end

local function lighter(c: Color3, k: number): Color3
	return c:Lerp(C.white, k)
end

local function darker(c: Color3, k: number): Color3
	return c:Lerp(C.ink, k)
end

-- ---------------------------------------------------------------- the button

-- one button for the whole panel: a glossy face in its colour, an ink outline, an optional icon before the words;
-- it lifts on hover, dips when pressed and sends a ripple out from the finger
local function button(
	parent: Instance,
	caption: string,
	colour: Color3,
	onClick: () -> (),
	opts: { [string]: any }?
): TextButton
	local o = opts or {}
	local w: number = o.w or 150
	local h: number = o.h or 40
	local made = new("TextButton", {
		Name = o.name or caption,
		AutoButtonColor = false,
		BackgroundColor3 = colour,
		Text = "",
		Size = UDim2.fromOffset(w, h),
		LayoutOrder = o.order or 0,
		ClipsDescendants = true,
	}, parent)
	if o.anchor then
		made.AnchorPoint = o.anchor
	end
	if o.pos then
		made.Position = o.pos
	end
	round(made, o.radius or 11)
	stroke(made, 2, C.ink)
	gradient(made, { C.white, Color3.fromRGB(196, 198, 214) })
	-- the gloss: a lighter top half (big buttons only: on a small chip it reads as a stray bar)
	if h >= 38 then
		local gloss = new("Frame", {
			BackgroundColor3 = C.white,
			BackgroundTransparency = 0.82,
			Size = UDim2.new(1, -6, 0.46, 0),
			Position = UDim2.fromOffset(3, 2),
			ZIndex = 2,
		}, made)
		round(gloss, math.max(2, (o.radius or 11) - 3))
	end
	local inner =
		new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 3 }, made)
	local layout = hlist(inner, 6)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	local iconSide = math.floor(h * 0.55)
	if o.icon then
		image(inner, o.icon, iconSide, { ZIndex = 3, LayoutOrder = 1 })
	end
	if caption ~= "" then
		local label = text(inner, caption, o.size or 14, {
			Name = "Caption",
			FontFace = HEAD,
			TextXAlignment = Enum.TextXAlignment.Center,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, h),
			TextStrokeTransparency = 0.6,
			TextStrokeColor3 = C.ink,
			TextTruncate = Enum.TextTruncate.AtEnd,
			ZIndex = 3,
			LayoutOrder = 2,
		})
		new(
			"UISizeConstraint",
			{ MaxSize = Vector2.new(math.max(16, w - (if o.icon then iconSide + 22 else 14)), h) },
			label
		)
	end
	local scale = new("UIScale", {}, made)
	made:SetAttribute("Base", colour)
	made.MouseEnter:Connect(function()
		local now = made:GetAttribute("Base") :: Color3
		TweenService:Create(scale, QUICK, { Scale = 1.03 }):Play()
		TweenService:Create(made, QUICK, { BackgroundColor3 = lighter(now, 0.12) }):Play()
	end)
	made.MouseLeave:Connect(function()
		local now = made:GetAttribute("Base") :: Color3
		TweenService:Create(scale, QUICK, { Scale = 1 }):Play()
		TweenService:Create(made, QUICK, { BackgroundColor3 = now }):Play()
	end)
	made.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		TweenService:Create(scale, QUICK, { Scale = 0.95 }):Play()
		-- the ripple, from where it was pressed (canvas px inside the button)
		local per = made.AbsoluteSize.X / math.max(1, made.Size.X.Offset)
		local at = (Vector2.new(input.Position.X, input.Position.Y) - made.AbsolutePosition)
			/ math.max(per, 0.01)
		local ring = new("Frame", {
			BackgroundColor3 = C.white,
			BackgroundTransparency = 0.6,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(at.X, at.Y),
			Size = UDim2.fromOffset(0, 0),
			ZIndex = 4,
		}, made)
		round(ring, 999)
		local reach = math.max(w, h) * 2.2
		local grow = TweenService:Create(
			ring,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromOffset(reach, reach), BackgroundTransparency = 1 }
		)
		grow.Completed:Once(function()
			ring:Destroy()
		end)
		grow:Play()
	end)
	made.InputEnded:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			TweenService:Create(scale, POP, { Scale = 1 }):Play()
		end
	end)
	made.Activated:Connect(onClick)
	return made
end

local function paintButton(b: TextButton, colour: Color3, caption: string?, dark: boolean?)
	b:SetAttribute("Base", colour)
	b.BackgroundColor3 = colour
	local label = b:FindFirstChild("Caption", true)
	if label and label:IsA("TextLabel") then
		if caption then
			label.Text = caption
		end
		label.TextColor3 = if dark then C.ink else C.white
		label.TextStrokeTransparency = if dark then 1 else 0.6
	end
end

-- ---------------------------------------------------------------- cards and controls

-- a card that slides in: an accent edge, an icon badge, a title, a note on the right, a divider, then its body
local cardCount = 0
local function card(
	title: string,
	iconKey: string,
	colour: Color3,
	note: string?,
	order: number
): Frame
	cardCount += 1
	local holder = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}, content)
	local made = new("Frame", {
		Name = "Card",
		BackgroundColor3 = C.card,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromOffset(26, 0),
	}, holder)
	round(made, 16)
	stroke(made, 1.5, C.rim, 0.15)
	gradient(made, { C.white, Color3.fromHex("C9CCEB") })
	pad(made, 16, 12)
	vlist(made, 10)
	local accent = new("Frame", {
		Name = "Accent",
		BackgroundColor3 = colour,
		Size = UDim2.fromOffset(4, 30),
		Position = UDim2.fromOffset(-16, 0),
		LayoutOrder = 0,
	}, made)
	round(accent, 2)
	-- (out of the layout: an accent bar at the card's left edge, beside the title)
	local head = new(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 0 },
		made
	)
	accent.Parent = head
	accent.Position = UDim2.fromOffset(-16, 0)
	local badge = new("Frame", { BackgroundColor3 = colour, Size = UDim2.fromOffset(30, 30) }, head)
	round(badge, 9)
	stroke(badge, 1.5, C.ink)
	gradient(badge, { lighter(colour, 0.25), darker(colour, 0.15) })
	image(
		badge,
		iconKey,
		22,
		{ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }
	)
	text(head, title, 18, {
		FontFace = HEAD,
		Position = UDim2.fromOffset(40, 0),
		Size = UDim2.new(0.55, -40, 1, 0),
	})
	if note then
		text(head, note, 12, {
			FontFace = BODY,
			TextColor3 = C.soft,
			TextXAlignment = Enum.TextXAlignment.Right,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.45, 1),
		})
	end
	new("Frame", {
		BackgroundColor3 = C.rim,
		BackgroundTransparency = 0.45,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 1),
		LayoutOrder = 0,
	}, made)
	-- slide in, one card after another
	local delay = (cardCount - 1) * 0.05
	local function settle()
		TweenService:Create(made, SMOOTH, { Position = UDim2.fromOffset(0, 0) }):Play()
	end
	if delay > 0 then
		task.delay(delay, settle)
	else
		settle()
	end
	return made
end

-- a row of controls that wraps when the window is narrow
local function row(parent: Instance, order: number, height: number?): Frame
	local made = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, height or 40),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
	}, parent)
	hlist(made, 8, true)
	return made
end

local function caption(parent: Instance, value: string, order: number)
	text(parent, value, 11, {
		FontFace = HEAD,
		TextColor3 = C.faint,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, 14),
	})
end

-- a choice of chips, one picked: returns a getter
local function chips(
	parent: Instance,
	order: number,
	options: { string },
	picked: string,
	colour: Color3,
	width: number?
): () -> string
	local holder = row(parent, order, 34)
	local outer = parent:FindFirstChildOfClass("UIListLayout")
	if outer and outer.FillDirection == Enum.FillDirection.Horizontal then
		-- beside the buttons of a row, as wide as the chips are
		holder.Size = UDim2.fromOffset(0, 34)
		holder.AutomaticSize = Enum.AutomaticSize.XY
		local inner = holder:FindFirstChildOfClass("UIListLayout") :: UIListLayout
		inner.Wraps = false
	end
	local value = picked
	local made: { [string]: TextButton } = {}
	local function paint()
		for name, chip in made do
			local on = name == value
			paintButton(chip, if on then colour else C.glassHi, nil, on and colour == C.gold)
		end
	end
	for i, name in options do
		made[name] = button(
			holder,
			name,
			C.glassHi,
			function()
				value = name
				paint()
			end,
			{ w = width or math.max(58, 16 + 8 * #name), h = 32, order = i, radius = 10, size = 13 }
		)
	end
	paint()
	return function()
		return value
	end
end

-- a text field that glows gold while typed in
local function field(parent: Instance, placeholder: string, width: number, order: number?): TextBox
	local made = new("TextBox", {
		BackgroundColor3 = C.well,
		PlaceholderText = placeholder,
		PlaceholderColor3 = C.faint,
		Text = "",
		TextColor3 = C.white,
		FontFace = BOLD,
		TextSize = 15,
		ClearTextOnFocus = false,
		Size = UDim2.fromOffset(width, 38),
		LayoutOrder = order or 0,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	round(made, 10)
	local line = stroke(made, 1.5, C.rim)
	new("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12) }, made)
	made.Focused:Connect(function()
		TweenService:Create(line, QUICK, { Color = C.gold, Thickness = 2 }):Play()
	end)
	made.FocusLost:Connect(function()
		TweenService:Create(line, QUICK, { Color = C.rim, Thickness = 1.5 }):Play()
	end)
	return made
end

-- a stepper: [-] WORD n [+]
local function stepper(
	parent: Instance,
	order: number,
	lo: number,
	hi: number,
	start: number,
	word: string
): () -> number
	local holder = row(parent, order, 40)
	local value = start
	local shown: TextLabel
	local function paint()
		shown.Text = `{word} {value}`
	end
	button(holder, "-", C.slate, function()
		value = math.max(lo, value - 1)
		paint()
	end, { w = 40, h = 38, order = 1 })
	local box = new(
		"Frame",
		{ BackgroundColor3 = C.well, Size = UDim2.fromOffset(130, 38), LayoutOrder = 2 },
		holder
	)
	round(box, 10)
	stroke(box, 1.5, C.rim)
	shown = text(box, "", 16, {
		FontFace = HEAD,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
	})
	button(holder, "+", C.slate, function()
		value = math.min(hi, value + 1)
		paint()
	end, { w = 40, h = 38, order = 3 })
	paint()
	return function()
		return value
	end
end

-- "1.5m", "2B", "3qa", "1e9", "250,000" -> a number, in the game's own suffixes
local SUFFIX: { [string]: number } = {}
for i, s in { "k", "m", "b", "t", "qa", "qi", "sx", "sp", "oc", "no", "dc" } do
	SUFFIX[s] = 10 ^ (3 * i)
end
local function parseAmount(raw: string): number?
	local clean = string.lower((raw:gsub("[,%s]", "")))
	local number, suffix = clean:match("^([%d%.]+e?%d*)(%a*)$")
	local n = tonumber(number or "")
	if not n then
		return nil
	end
	if suffix and suffix ~= "" then
		local mult = SUFFIX[suffix]
		if not mult then
			return nil
		end
		n *= mult
	end
	return if n > 0 and n == n and n < math.huge then n else nil
end

local function clock(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h, m, s = seconds // 3600, (seconds // 60) % 60, seconds % 60
	return if h > 0 then string.format("%dh %02dm", h, m) else string.format("%dm %02ds", m, s)
end

-- "takeYen" -> "Take Yen"
local function nice(name: string): string
	local spaced = name:gsub("(%l)(%u)", "%1 %2")
	return (spaced:gsub("^%l", string.upper))
end

-- ---------------------------------------------------------------- toasts and status

local function setStatus(value: string, tone: string)
	statusText.Text = value
	local colour = if tone == "good" then C.good elseif tone == "bad" then C.bad else C.info
	TweenService:Create(statusDot, QUICK, { BackgroundColor3 = colour }):Play()
end

-- (owner: nothing may overlap) the answer to every action lands in the STATUS BAR, never over the cards: the bar
-- flashes the answer's colour, its icon pops and the words slide in from the left
local statusFlash: Frame
local statusIcon: ImageLabel
local function toast(value: string, tone: string)
	local colour = if tone == "good" then C.good elseif tone == "bad" then C.bad else C.info
	setStatus(value, tone)
	statusIcon.Image = iconOf(
		if tone == "good" then "IconTick" elseif tone == "bad" then "IconClose" else "IconInfo"
	)
	statusFlash.BackgroundColor3 = colour
	statusFlash.BackgroundTransparency = 0.55
	TweenService
		:Create(
			statusFlash,
			TweenInfo.new(0.9, Enum.EasingStyle.Quad),
			{ BackgroundTransparency = 1 }
		)
		:Play()
	statusText.Position = UDim2.fromOffset(70, 0)
	TweenService:Create(statusText, SMOOTH, { Position = UDim2.fromOffset(54, 0) }):Play()
	local pop = statusIcon:FindFirstChildOfClass("UIScale") or new("UIScale", {}, statusIcon)
	pop.Scale = 1.5
	TweenService:Create(pop, POP, { Scale = 1 }):Play()
end

-- ---------------------------------------------------------------- server talk

local function sendTo(name: string, who: number?, arg: any?)
	if not action then
		setStatus("The admin service is not reachable", "bad")
		return
	end
	setStatus(`{nice(name)}...`, "info")
	action:FireServer(name, who, arg)
end

local function targetView(): any?
	for _, view in players do
		if view.userId == targetId then
			return view
		end
	end
	return nil
end

local function send(name: string, needsTarget: boolean, arg: any?)
	if needsTarget and not targetView() then
		setStatus("Pick a player first (Players)", "bad")
		toast("Pick a player in Players first", "bad")
		return
	end
	sendTo(name, if needsTarget then targetId else nil, arg)
end

-- the "are you sure" dialog over the window
local function confirm(title: string, body: string, yes: string, colour: Color3, onYes: () -> ())
	confirmLayer:ClearAllChildren()
	round(confirmLayer, 22)
	confirmLayer.Visible = true
	confirmLayer.BackgroundTransparency = 1
	TweenService:Create(confirmLayer, QUICK, { BackgroundTransparency = 0.35 }):Play()
	local box = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(440, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.glass,
	}, confirmLayer)
	round(box, 18)
	stroke(box, 2.5, colour)
	gradient(box, { C.white, Color3.fromHex("BFC3E6") })
	pad(box, 22, 20)
	local layout = vlist(box, 12)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	local well = new(
		"Frame",
		{ BackgroundColor3 = colour, Size = UDim2.fromOffset(56, 56), LayoutOrder = 1 },
		box
	)
	round(well, 28)
	stroke(well, 2, C.ink)
	gradient(well, { lighter(colour, 0.3), darker(colour, 0.2) })
	image(
		well,
		"IconInfo",
		34,
		{ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5) }
	)
	text(
		box,
		title,
		22,
		{ FontFace = HEAD, TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = 2 }
	)
	text(box, body, 14, {
		FontFace = BODY,
		TextColor3 = C.soft,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 3,
	})
	local buttons = new(
		"Frame",
		{ BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 4 },
		box
	)
	local bl = hlist(buttons, 12)
	bl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	button(buttons, "Cancel", C.slate, function()
		confirmLayer.Visible = false
	end, { w = 170, h = 42, order = 1, name = "ConfirmNo" })
	button(buttons, yes, colour, function()
		confirmLayer.Visible = false
		onYes()
	end, { w = 170, h = 42, order = 2, name = "ConfirmYes" })
	local pop = new("UIScale", { Scale = 0.85 }, box)
	TweenService:Create(pop, POP, { Scale = 1 }):Play()
end

-- ---------------------------------------------------------------- the target chip

local function paintTarget()
	targetChip:ClearAllChildren()
	round(targetChip, 20)
	stroke(targetChip, 1.5, C.ink, 0.2)
	local view = targetView()
	if not view then
		targetId = nil
		image(
			targetChip,
			"IconSquad",
			22,
			{ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0) }
		)
		text(targetChip, "No target  ·  pick one in Players", 13, {
			FontFace = BOLD,
			TextColor3 = C.soft,
			Position = UDim2.fromOffset(42, 0),
			Size = UDim2.new(1, -52, 1, 0),
		})
		return
	end
	local face = new("ImageLabel", {
		BackgroundColor3 = C.well,
		Image = `rbxthumb://type=AvatarHeadShot&id={view.userId}&w=48&h=48`,
		Size = UDim2.fromOffset(30, 30),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
	}, targetChip)
	round(face, 15)
	stroke(face, 1.5, C.gold)
	text(targetChip, "TARGET", 10, {
		FontFace = HEAD,
		TextColor3 = C.gold,
		Position = UDim2.fromOffset(44, 3),
		Size = UDim2.new(1, -86, 0, 14),
	})
	text(targetChip, view.display, 15, {
		FontFace = HEAD,
		Position = UDim2.fromOffset(44, 15),
		Size = UDim2.new(1, -86, 0, 20),
	})
	button(targetChip, "", C.slate, function()
		targetId = nil
		paintTarget()
		if isOpen then
			AdminPanel.show(current)
		end
	end, {
		w = 28,
		h = 28,
		icon = "IconClose",
		anchor = Vector2.new(1, 0.5),
		pos = UDim2.new(1, -6, 0.5, 0),
		radius = 14,
		name = "ClearTarget",
	})
end

-- ---------------------------------------------------------------- sections

local function clearContent()
	table.clear(tickers)
	cardCount = 0
	for _, child in content:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function needTarget(): boolean
	if targetView() then
		return true
	end
	local c = card("No player picked", "IconSquad", C.info, nil, 1)
	text(
		c,
		"Everything here is done to the TARGET. Choose who in Players; they stay picked in every section.",
		14,
		{
			FontFace = BODY,
			TextColor3 = C.soft,
			TextWrapped = true,
			TextTruncate = Enum.TextTruncate.None,
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
		}
	)
	local r = row(c, 3)
	button(r, "Open Players", C.info, function()
		AdminPanel.show("players")
	end, { w = 190, icon = "IconSquad" })
	return false
end

-- a stat tile: an icon, a small title, a big value
local function tile(
	parent: Instance,
	title: string,
	iconKey: string,
	colour: Color3,
	order: number
): TextLabel
	local made = new(
		"Frame",
		{ BackgroundColor3 = C.well, Size = UDim2.fromOffset(150, 78), LayoutOrder = order },
		parent
	)
	round(made, 14)
	stroke(made, 1.5, colour, 0.3)
	gradient(made, { C.white, Color3.fromHex("B9BDE0") })
	pad(made, 12, 10)
	image(made, iconKey, 26, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0) })
	text(made, title, 11, { FontFace = HEAD, TextColor3 = C.soft, Size = UDim2.new(1, -30, 0, 16) })
	return text(made, "...", 24, {
		FontFace = HEAD,
		TextColor3 = colour,
		Position = UDim2.fromOffset(0, 24),
		Size = UDim2.new(1, 0, 0, 32),
	})
end

renderers.dash = function()
	local c1 = card(
		"Server",
		"IconCrown",
		C.gold,
		if server then `v{server.version}  ·  {server.job}` else nil,
		1
	)
	-- four tiles, always one row: a grid of quarters (a phone's window is narrower)
	local tiles = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 78),
		LayoutOrder = 1,
	}, c1)
	new("UIGridLayout", {
		CellSize = UDim2.new(0.25, -8, 0, 78),
		CellPadding = UDim2.fromOffset(10, 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, tiles)
	local count = tile(tiles, "PLAYERS", "IconSquad", C.info, 1)
	local up = tile(tiles, "UPTIME", "IconTimer", C.good, 2)
	local luck = tile(tiles, "SERVER LUCK", "IconLuck", C.gold, 3)
	local fest = tile(tiles, "FESTIVAL", "IconGift", C.violet, 4)
	if server then
		count.Text = `{server.count} / {server.max}`
		luck.Text = `x{server.luck}`
		fest.Text = if server.festival then "ON" else "OFF"
		local at = os.clock()
		local base = server.uptime
		table.insert(tickers, function()
			up.Text = clock(base + (os.clock() - at))
		end)
	end

	local c2 = card("Server events", "IconLuck", C.violet, "For everyone in this server", 2)
	caption(c2, "FESTIVAL HOUR  (2x mutations)", 1)
	local r1 = row(c2, 2)
	for i, minutes in { 5, 15, 30, 60 } do
		button(r1, `{minutes} min`, C.violet, function()
			send("festival", false, minutes)
		end, { w = 104, order = i, icon = "IconTimer" })
	end
	caption(c2, "SERVER LUCK", 3)
	local r2 = row(c2, 4)
	button(r2, "Server luck +1 step", C.gold, function()
		send("serverLuck", false)
	end, { w = 230, icon = "IconLuck", order = 1 })
	caption(c2, "LUCKY THROWS FOR EVERYONE", 5)
	local r3 = row(c2, 6)
	local throws = chips(r3, 1, { "1", "3", "5", "10" }, "3", C.good, 48)
	button(r3, "Give everyone", C.good, function()
		send("throwsAll", false, tonumber(throws()))
	end, { w = 180, icon = "IconLuckyThrow", order = 2 })
	caption(c2, "YEN FOR EVERYONE", 7)
	local r4 = row(c2, 8)
	local yen = field(r4, "Amount, e.g. 1M", 220, 1)
	button(r4, "Give everyone", C.good, function()
		local n = parseAmount(yen.Text)
		if not n then
			toast("Type an amount like 500K, 2M or 1.5B", "bad")
			return
		end
		confirm(
			"Yen for everyone?",
			`{Format.short(n)} Yen to each of the {#players} players here.`,
			"Give",
			C.good,
			function()
				send("yenAll", false, n)
			end
		)
	end, { w = 180, icon = "IconYen", order = 2 })

	local c3 = card("Announcement", "IconInfo", C.info, "Filtered, shown to everyone", 3)
	local r5 = row(c3, 1)
	local box = field(r5, "Type a message (120 characters)", 440, 1)
	local left = text(
		c3,
		"120 characters left",
		11,
		{ FontFace = BODY, TextColor3 = C.faint, LayoutOrder = 2 }
	)
	box:GetPropertyChangedSignal("Text"):Connect(function()
		if #box.Text > 120 then
			box.Text = string.sub(box.Text, 1, 120)
		end
		left.Text = `{120 - #box.Text} characters left`
	end)
	button(r5, "Send", C.info, function()
		if #box.Text == 0 then
			toast("Type a message first", "bad")
			return
		end
		send("say", false, box.Text)
		box.Text = ""
	end, { w = 120, icon = "IconArrow", order = 2 })
end

local function playerCard(parent: Instance, view: any, order: number)
	local picked = view.userId == targetId
	local made = new("TextButton", {
		Name = "Player_" .. view.userId,
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = if picked then C.cardHi else C.well,
		Size = UDim2.new(0.5, -5, 0, 92),
		LayoutOrder = order,
	}, parent)
	round(made, 14)
	stroke(
		made,
		if picked then 2.5 else 1.5,
		if picked then C.gold else C.rim,
		if picked then 0 else 0.35
	)
	gradient(made, { C.white, Color3.fromHex("BDC1E4") })
	local ring = new("Frame", {
		BackgroundColor3 = C.white,
		Size = UDim2.fromOffset(60, 60),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
	}, made)
	round(ring, 30)
	local spin = gradient(
		ring,
		if view.owner then { C.gold, C.white, C.amber, C.gold } else { C.info, C.violet, C.info },
		0
	)
	spinners[spin] = 90
	local face = new("ImageLabel", {
		BackgroundColor3 = C.deep,
		Image = `rbxthumb://type=AvatarHeadShot&id={view.userId}&w=150&h=150`,
		Size = UDim2.new(1, -6, 1, -6),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	}, ring)
	round(face, 27)
	local dot = new("Frame", {
		BackgroundColor3 = C.good,
		Size = UDim2.fromOffset(14, 14),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
	}, ring)
	round(dot, 7)
	stroke(dot, 2, C.ink)
	text(made, view.display, 17, {
		FontFace = HEAD,
		TextColor3 = if view.owner then C.gold else C.white,
		Position = UDim2.fromOffset(84, 12),
		Size = UDim2.new(1, -96, 0, 22),
	})
	text(made, `@{view.name}`, 12, {
		FontFace = BODY,
		TextColor3 = C.soft,
		Position = UDim2.fromOffset(84, 34),
		Size = UDim2.new(1, -96, 0, 16),
	})
	local chipRow = new("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(84, 56),
		Size = UDim2.new(1, -96, 0, 24),
		ClipsDescendants = true,
	}, made)
	hlist(chipRow, 6)
	local function pill(value: string, colour: Color3, i: number)
		local p = new("Frame", {
			BackgroundColor3 = colour,
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = i,
		}, chipRow)
		round(p, 11)
		new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, p)
		text(p, value, 11, {
			FontFace = HEAD,
			TextColor3 = C.ink,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 22),
			TextTruncate = Enum.TextTruncate.None,
		})
	end
	if view.owner then
		pill("OWNER", C.gold, 1)
	end
	if view.loaded then
		pill(`PWR {Format.short(view.power)}`, C.info, 2)
		pill(`R{view.rebirth}`, C.violet, 3)
	end
	local locks = 0
	for _ in view.locks or {} do
		locks += 1
	end
	if locks > 0 then
		pill(`{locks} LOCK{if locks > 1 then "S" else ""}`, C.orange, 4)
	end
	local lift = new("UIScale", {}, made)
	made.MouseEnter:Connect(function()
		TweenService:Create(lift, QUICK, { Scale = 1.015 }):Play()
	end)
	made.MouseLeave:Connect(function()
		TweenService:Create(lift, QUICK, { Scale = 1 }):Play()
	end)
	made.Activated:Connect(function()
		targetId = view.userId
		paintTarget()
		toast(`Target: {view.display}`, "info")
		renderers.players()
	end)
end

local function profileCard(view: any, order: number)
	local c = card(view.display, "IconIndex", C.gold, `@{view.name}  ·  id {view.userId}`, order)
	local grid = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
	}, c)
	new("UIGridLayout", {
		CellSize = UDim2.new(1 / 3, -8, 0, 52),
		CellPadding = UDim2.fromOffset(10, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	local doing = if view.training
		then "Training"
		elseif view.onSpot then "On the throw spot"
		else "Exploring"
	local lines = {
		{ "YEN", if view.loaded then Format.short(view.yen) else "-", "IconYen", C.good },
		{ "POWER", if view.loaded then Format.short(view.power) else "-", "IconPower", C.info },
		{ "REBIRTH", tostring(view.rebirth or "-"), "IconRebirth", C.violet },
		{ "BEST ZONE", tostring(view.bestZone or "-"), "IconThrow", C.gold },
		{ "HEROES", tostring(view.heroes or "-"), "IconSquad", C.pink },
		{ "LUCKY THROWS", tostring(view.luckyThrows or "-"), "IconLuckyThrow", C.good },
		{
			"SLOTS / GEAR",
			if view.loaded then `{view.slots} / T{view.gear}` else "-",
			"IconPlace",
			C.orange,
		},
		{ "IN THIS SERVER", clock(view.seconds or 0), "IconTimer", C.info },
		{ "ACCOUNT AGE", `{view.accountAge} days`, "IconStar", C.lilac },
	}
	for i, l in lines do
		local cell = new("Frame", { BackgroundColor3 = C.well, LayoutOrder = i }, grid)
		round(cell, 10)
		image(
			cell,
			l[3],
			22,
			{ AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, 0) }
		)
		text(cell, l[1], 10, {
			FontFace = HEAD,
			TextColor3 = C.faint,
			Position = UDim2.fromOffset(40, 6),
			Size = UDim2.new(1, -46, 0, 14),
		})
		text(cell, l[2], 15, {
			FontFace = HEAD,
			TextColor3 = l[4],
			Position = UDim2.fromOffset(40, 22),
			Size = UDim2.new(1, -46, 0, 22),
		})
	end
	local passes = if view.passes and #view.passes > 0
		then table.concat(view.passes, "  ·  ")
		else "none"
	text(c, `Doing: {doing}      Passes: {passes}`, 12, {
		FontFace = BODY,
		TextColor3 = C.soft,
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.None,
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	})
	local r = row(c, 3)
	button(r, "Go to", C.info, function()
		send("goto", true)
	end, { w = 120, icon = "IconPlace", order = 1 })
	button(r, "Bring", C.info, function()
		send("bring", true)
	end, { w = 120, icon = "IconArrow", order = 2 })
	button(r, "Send to base", C.info, function()
		send("sendBase", true)
	end, { w = 170, icon = "IconPlace", order = 3 })
	button(r, "Spectate", C.violet, function()
		AdminPanel.spectate(view.userId)
	end, { w = 140, icon = "IconStar", order = 4 })
end

renderers.players = function()
	clearContent()
	local c = card("Everyone here", "IconSquad", C.info, `{#players} in this server`, 1)
	local search = row(c, 1)
	local box = field(search, "Search by name...", 300, 1)
	box.Text = playerFilter
	local grid = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
	}, c)
	hlist(grid, 10, true)
	local function fill()
		for _, child in grid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local needle = string.lower(playerFilter)
		local sorted = table.clone(players)
		table.sort(sorted, function(a, b)
			if a.owner ~= b.owner then
				return a.owner
			end
			return string.lower(a.display) < string.lower(b.display)
		end)
		local shown = 0
		for i, view in sorted do
			if
				needle == ""
				or string.find(string.lower(view.display), needle, 1, true)
				or string.find(string.lower(view.name), needle, 1, true)
			then
				shown += 1
				playerCard(grid, view, i)
			end
		end
		if shown == 0 then
			text(grid, "Nobody matches that name.", 14, { FontFace = BODY, TextColor3 = C.soft })
		end
	end
	box:GetPropertyChangedSignal("Text"):Connect(function()
		playerFilter = box.Text
		fill()
	end)
	fill()
	local view = targetView()
	if view then
		profileCard(view, 2)
	end
end

-- every catchable and premium hero, for the name search
type HeroRow = { id: string, name: string, rarity: string }
local heroRows: { HeroRow } = {}
for _, row_ in Config.Characters do
	table.insert(heroRows, { id = row_.Id, name = row_.Name, rarity = row_.Rarity })
end
for _, row_ in (Config :: any).PremiumCharacters or {} do
	table.insert(heroRows, { id = row_.Id, name = row_.Name, rarity = "Premium" })
end
table.sort(heroRows, function(a, b)
	return a.name < b.name
end)

local RARITY_COLOUR: { [string]: Color3 } = {
	Common = Color3.fromHex("B8C0D8"),
	Uncommon = Color3.fromHex("6EE68E"),
	Rare = Color3.fromHex("4FC3FF"),
	Epic = Color3.fromHex("C27BFF"),
	Legendary = Color3.fromHex("FFC93C"),
	Mythic = Color3.fromHex("FF5D8F"),
	Secret = Color3.fromHex("FF4D6D"),
	Premium = Color3.fromHex("FFD86B"),
}
local PASS_ICONS: { [string]: string } = {
	DoubleYen = "IconYen",
	DoubleTraining = "IconTrain",
	Vip = "IconCrown",
	AutoThrow = "IconAuto",
	LuckyAura = "IconLuck",
	BigBench = "IconBench",
}

renderers.give = function()
	clearContent()
	if not needTarget() then
		return
	end
	local c1 = card("Currencies", "IconYen", C.good, "Type 500K, 2M, 1.5B, 3Qa...", 1)
	local r1 = row(c1, 1)
	local amount = field(r1, "Amount", 200, 1)
	for i, preset in { "1K", "1M", "1B", "1T", "1Qa" } do
		button(r1, preset, C.glassHi, function()
			amount.Text = preset
		end, { w = 56, h = 36, order = 1 + i, size = 13 })
	end
	local r2 = row(c1, 2)
	local function give(what: string)
		local n = parseAmount(amount.Text)
		if not n then
			toast("Type an amount like 500K, 2M or 1.5B", "bad")
			return
		end
		send(what, true, n)
	end
	button(r2, "Give Yen", C.good, function()
		give("giveYen")
	end, { w = 160, icon = "IconYen", order = 1 })
	button(r2, "Give Power", C.info, function()
		give("givePower")
	end, { w = 170, icon = "IconPower", order = 2 })
	caption(c1, "LUCKY THROWS", 3)
	local r3 = row(c1, 4)
	local throws = chips(r3, 1, { "1", "5", "10", "25", "100" }, "5", C.gold, 50)
	button(r3, "Give Lucky Throws", C.gold, function()
		send("giveThrows", true, tonumber(throws()))
	end, { w = 210, icon = "IconLuckyThrow", order = 2 })

	-- a hero: a random one of a rarity, or one hero by name
	local c2 = card("A hero", "IconStar", C.violet, nil, 2)
	local rarities = {}
	for name, row_ in Config.Rarities do
		table.insert(rarities, { name = name, order = row_.Order })
	end
	table.sort(rarities, function(a, b)
		return a.order < b.order
	end)
	local rarityNames = {}
	for _, r in rarities do
		table.insert(rarityNames, r.name)
	end
	local mutationNames = { "None" }
	for _, m in Config.Mutations do
		table.insert(mutationNames, m.Name)
	end
	local sizeNames = { "None" }
	for _, s in Config.Sizes do
		table.insert(sizeNames, s.Name)
	end
	caption(c2, "HOW", 1)
	local modeRow = row(c2, 2, 34)
	local byRarity = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
	}, c2)
	vlist(byRarity, 8)
	caption(byRarity, "RARITY", 1)
	local pickRarity = chips(byRarity, 2, rarityNames, "Legendary", C.gold)
	local byName = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Visible = false,
	}, c2)
	vlist(byName, 8)
	caption(byName, "SEARCH", 1)
	local nameRow = row(byName, 2)
	local search = field(nameRow, "Hero name...", 300, 1)
	local pickedHero: HeroRow? = nil
	local pickedLabel = text(nameRow, "None picked", 13, {
		FontFace = HEAD,
		TextColor3 = C.soft,
		Size = UDim2.fromOffset(240, 38),
		LayoutOrder = 2,
	})
	local results = new("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
	}, byName)
	hlist(results, 6, true)
	local function listHeroes()
		for _, child in results:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local needle = string.lower(search.Text)
		local n = 0
		for _, hero in heroRows do
			if needle == "" or string.find(string.lower(hero.name), needle, 1, true) then
				n += 1
				if n > 12 then
					break
				end
				local colour = RARITY_COLOUR[hero.rarity] or C.slate
				local b = button(results, hero.name, C.glassHi, function()
					pickedHero = hero
					pickedLabel.Text = `{hero.name}  ({hero.rarity})`
					pickedLabel.TextColor3 = colour
					listHeroes()
				end, { w = 168, h = 32, size = 12, radius = 9 })
				if pickedHero == hero then
					paintButton(b, colour, nil, true)
				else
					local edge = b:FindFirstChildOfClass("UIStroke")
					if edge then
						edge.Color = colour
					end
				end
			end
		end
	end
	search:GetPropertyChangedSignal("Text"):Connect(listHeroes)
	listHeroes()
	local mode = "Random of a rarity"
	local modeButtons: { [string]: TextButton } = {}
	local function paintMode()
		byRarity.Visible = mode == "Random of a rarity"
		byName.Visible = not byRarity.Visible
		for name, b in modeButtons do
			paintButton(b, if name == mode then C.violet else C.glassHi)
		end
	end
	for i, name in { "Random of a rarity", "One hero by name" } do
		modeButtons[name] = button(modeRow, name, C.glassHi, function()
			mode = name
			paintMode()
		end, { w = 200, h = 32, order = i, size = 13, radius = 10 })
	end
	paintMode()
	caption(c2, "MUTATION", 4)
	local pickMut = chips(c2, 5, mutationNames, "None", C.pink)
	caption(c2, "SIZE", 6)
	local pickSize = chips(c2, 7, sizeNames, "None", C.info)
	local hr = row(c2, 8)
	button(hr, "Give hero", C.good, function()
		local arg: { [string]: any } = {
			mut = if pickMut() ~= "None" then pickMut() else nil,
			size = if pickSize() ~= "None" then pickSize() else nil,
		}
		if mode == "One hero by name" then
			if not pickedHero then
				toast("Search and pick a hero first", "bad")
				return
			end
			arg.id = (pickedHero :: HeroRow).id
		else
			arg.rarity = pickRarity()
		end
		send("giveHero", true, arg)
	end, { w = 180, icon = "IconGift", order = 1 })

	local c3 = card("Progress", "IconRebirth", C.gold, nil, 3)
	local zone = stepper(c3, 1, 1, #Config.Zones, 2, "ZONE")
	local p1 = row(c3, 2)
	button(p1, "Reach zone", C.info, function()
		send("reachZone", true, zone())
	end, { w = 160, icon = "IconThrow", order = 1 })
	button(p1, "Rebirth ready", C.gold, function()
		send("rebirthReady", true)
	end, { w = 180, icon = "IconRebirth", order = 2 })
	button(p1, "Rebirth now", C.gold, function()
		confirm(
			"Rebirth them now?",
			"Their Power and Yen reset; heroes, slots and gear stay.",
			"Rebirth",
			C.gold,
			function()
				send("rebirthNow", true)
			end
		)
	end, { w = 170, icon = "IconRebirth", order = 3 })
	local p2 = row(c3, 3)
	button(p2, "All foods", C.good, function()
		send("allFoods", true)
	end, { w = 140, icon = "IconShop", order = 1 })
	button(p2, "+1 slot", C.good, function()
		send("addSlot", true)
	end, { w = 120, icon = "IconPlus", order = 2 })
	button(p2, "Reset daily", C.info, function()
		send("resetDaily", true)
	end, { w = 160, icon = "IconDaily", order = 3 })

	local c4 = card(
		"Game passes",
		"IconRobux",
		C.pink,
		"Gold = they have it  ·  tap to grant or take back",
		4
	)
	local pr = row(c4, 1)
	local view = targetView()
	local have: { [string]: boolean } = {}
	for _, key in (view and view.passes) or {} do
		have[key] = true
	end
	for i, pass in Config.Monetization.Passes do
		local key = pass.Key
		local on = have[key] == true
		local b = button(pr, (key:gsub("(%l)(%u)", "%1 %2")), C.glassHi, function()
			send("togglePass", true, key)
		end, { w = 178, h = 38, icon = PASS_ICONS[key], order = i })
		paintButton(b, if on then C.gold else C.glassHi, nil, on)
	end
end

renderers.nerf = function()
	clearContent()
	if not needTarget() then
		return
	end
	local view = targetView()
	local c1 = card("Take away", "IconSell", C.orange, "An amount, or a share of what they have", 1)
	local t1 = row(c1, 1)
	local amount = field(t1, "Amount (2M) or share (25%)", 240, 1)
	for i, pct in { "10%", "25%", "50%", "100%" } do
		button(t1, pct, C.glassHi, function()
			amount.Text = pct
		end, { w = 62, h = 36, order = 1 + i, size = 13 })
	end
	local function taking(what: string, word: string)
		local raw = amount.Text
		local pct = tonumber(raw:match("^%s*([%d%.]+)%s*%%%s*$") or "")
		local arg: any = if pct then { pct = pct } else parseAmount(raw)
		if not arg then
			toast("Type an amount (2M) or a share (25%)", "bad")
			return
		end
		local shown = if pct then `{pct}% of their {word}` else `{Format.short(arg)} {word}`
		confirm(
			`Take {word}?`,
			`Take {shown} from {view.display}. This is saved.`,
			"Take",
			C.orange,
			function()
				send(what, true, arg)
			end
		)
	end
	local t2 = row(c1, 2)
	button(t2, "Take Yen", C.orange, function()
		taking("takeYen", "Yen")
	end, { w = 160, icon = "IconYen", order = 1 })
	button(t2, "Take Power", C.orange, function()
		taking("takePower", "Power")
	end, { w = 170, icon = "IconPower", order = 2 })

	local c2 =
		card("Timed restrictions", "IconLock", C.orange, "End by themselves  ·  never saved", 2)
	caption(c2, "FOR", 1)
	local minutes = chips(c2, 2, { "1 min", "5 min", "15 min", "60 min" }, "5 min", C.orange, 86)
	local function mins(): number
		return tonumber((minutes():match("%d+"))) or 5
	end
	local l2 = row(c2, 3)
	button(l2, "Lock training", C.orange, function()
		send("lockTrain", true, mins())
	end, { w = 170, icon = "IconTrain", order = 1 })
	button(l2, "Lock throwing", C.orange, function()
		send("lockThrow", true, mins())
	end, { w = 175, icon = "IconThrow", order = 2 })
	button(l2, "Freeze", C.info, function()
		send("freeze", true, mins())
	end, { w = 130, icon = "IconLock", order = 3 })
	button(l2, "Lift all", C.good, function()
		send("unlockAll", true)
	end, { w = 130, icon = "IconTick", order = 4 })
	local live = new("Frame", {
		BackgroundColor3 = C.well,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 4,
	}, c2)
	round(live, 10)
	local liveText = text(live, "", 13, {
		FontFace = HEAD,
		TextColor3 = C.gold,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -28, 1, 0),
	})
	local at = os.clock()
	local names =
		{ TFALockTrain = "Training locked", TFALockThrow = "Throwing locked", TFAFrozen = "Frozen" }
	table.insert(tickers, function()
		local v = targetView()
		local parts = {}
		for key, left in (v and v.locks) or {} do
			local now = left - (os.clock() - at)
			if now > 0 then
				table.insert(parts, `{names[key] or key}  {clock(now)}`)
			end
		end
		table.sort(parts)
		liveText.Text = if #parts > 0
			then table.concat(parts, "      ")
			else "No restriction runs on them right now."
		liveText.TextColor3 = if #parts > 0 then C.gold else C.soft
	end)

	local c3 = card("Other", "IconBench", C.slate, nil, 3)
	local o1 = row(c3, 1)
	button(o1, "Drop carried hero", C.slate, function()
		send("clearCarry", true)
	end, { w = 210, icon = "IconBench", order = 1 })
end

renderers.mod = function()
	clearContent()
	if needTarget() then
		local view = targetView()
		local c1 = card("Move", "IconPlace", C.info, nil, 2)
		local m1 = row(c1, 1)
		button(m1, "Send to base", C.info, function()
			send("sendBase", true)
		end, { w = 170, icon = "IconPlace", order = 1 })
		button(m1, "Bring to me", C.info, function()
			send("bring", true)
		end, { w = 160, icon = "IconArrow", order = 2 })
		button(m1, "Go to them", C.info, function()
			send("goto", true)
		end, { w = 150, icon = "IconPlace", order = 3 })
		button(m1, "Spectate", C.violet, function()
			AdminPanel.spectate(view.userId)
		end, { w = 140, icon = "IconStar", order = 4 })

		local c2 = card("Kick", "IconClose", C.bad, "They can join again", 3)
		local k1 = row(c2, 1)
		local reason = field(k1, "Reason they will see", 400, 1)
		button(k1, "Kick", C.bad, function()
			confirm(`Kick {view.display}?`, "They leave this server now.", "Kick", C.bad, function()
				send("kick", true, reason.Text)
			end)
		end, { w = 130, icon = "IconClose", order = 2 })

		local c3 =
			card("Ban", "IconLock", C.bad, "Roblox's Ban API  ·  every server of the game", 4)
		caption(c3, "HOW LONG", 1)
		local length =
			chips(c3, 2, { "1 hour", "1 day", "7 days", "30 days", "Forever" }, "1 day", C.bad, 92)
		local b2 = row(c3, 3)
		local banReason = field(b2, "Reason they will see", 400, 1)
		local SECONDS = {
			["1 hour"] = 3600,
			["1 day"] = 86400,
			["7 days"] = 604800,
			["30 days"] = 2592000,
			Forever = -1,
		}
		button(b2, "Ban", C.bad, function()
			local seconds = SECONDS[length()] or 86400
			confirm(
				`Ban {view.display}?`,
				`{length()}. They are removed from every server of this game.`,
				"Ban",
				C.bad,
				function()
					send("ban", true, { seconds = seconds, reason = banReason.Text })
				end
			)
		end, { w = 130, icon = "IconLock", order = 2 })
	end
	local c4 = card("Unban", "IconTick", C.good, "By Roblox user id", 5)
	local u1 = row(c4, 1)
	local id = field(u1, "User id (numbers only)", 280, 1)
	button(u1, "Unban", C.good, function()
		local n = tonumber(id.Text)
		if not n or n < 1 or n % 1 ~= 0 then
			toast("Type a user id: numbers only", "bad")
			return
		end
		send("unban", false, n)
	end, { w = 140, icon = "IconTick", order = 2 })
end

-- ---------------------------------------------------------------- ME (the owner's own character, client side)

local me = { fly = false, noclip = false, speed = 0, jump = 0 }
local flyParts: { Instance } = {}
local noclipConnection: RBXScriptConnection? = nil
local flyConnection: RBXScriptConnection? = nil
local FLY_SPEED = 60

local function humanoidOf(): (Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return humanoid, if root and root:IsA("BasePart") then root else nil
end

local function setFly(on: boolean)
	me.fly = on
	for _, part in flyParts do
		part:Destroy()
	end
	table.clear(flyParts)
	if flyConnection then
		flyConnection:Disconnect()
		flyConnection = nil
	end
	local humanoid, root = humanoidOf()
	if not on or not humanoid or not root then
		if humanoid then
			humanoid.PlatformStand = false
		end
		return
	end
	local attach = new("Attachment", { Name = "AdminFly" }, root)
	local velocity = new("LinearVelocity", {
		Attachment0 = attach,
		MaxForce = math.huge,
		VelocityConstraintMode = Enum.VelocityConstraintMode.Vector,
		RelativeTo = Enum.ActuatorRelativeTo.World,
		VectorVelocity = Vector3.zero,
	}, root)
	local turn = new("AlignOrientation", {
		Attachment0 = attach,
		Mode = Enum.OrientationAlignmentMode.OneAttachment,
		MaxTorque = math.huge,
		Responsiveness = 40,
	}, root)
	table.insert(flyParts, attach)
	table.insert(flyParts, velocity)
	table.insert(flyParts, turn)
	humanoid.PlatformStand = true
	flyConnection = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera or not root.Parent then
			return
		end
		local look = camera.CFrame.LookVector
		local move = humanoid.MoveDirection
		local flat = Vector3.new(look.X, 0, look.Z)
		local forward = if flat.Magnitude > 0.01 then flat.Unit else Vector3.zAxis
		local ahead = move:Dot(forward)
		local side = move - forward * ahead
		local up = 0
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) then
			up += 1
		end
		if
			UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
			or UserInputService:IsKeyDown(Enum.KeyCode.Q)
		then
			up -= 1
		end
		local dir = look * ahead + side + Vector3.yAxis * up
		velocity.VectorVelocity = if dir.Magnitude > 0.01
			then dir.Unit * FLY_SPEED * math.min(1, dir.Magnitude)
			else Vector3.zero
		turn.CFrame = CFrame.lookAt(Vector3.zero, forward)
	end)
end

local function setNoclip(on: boolean)
	me.noclip = on
	if noclipConnection then
		noclipConnection:Disconnect()
		noclipConnection = nil
	end
	local character = player.Character
	if not on then
		if character then
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") and part:GetAttribute("AdminCollide") ~= nil then
					part.CanCollide = part:GetAttribute("AdminCollide") == true
					part:SetAttribute("AdminCollide", nil)
				end
			end
		end
		return
	end
	noclipConnection = RunService.Stepped:Connect(function()
		local now = player.Character
		if not now then
			return
		end
		for _, part in now:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide then
				if part:GetAttribute("AdminCollide") == nil then
					part:SetAttribute("AdminCollide", true)
				end
				part.CanCollide = false
			end
		end
	end)
end

local SPEEDS = { Normal = 0, Fast = 32, Faster = 64, Zoom = 120 }
local JUMPS = { Normal = 0, High = 25, Moon = 60 }
local defaults: { walk: number?, jump: number? } = {}

local function applyMovement()
	local humanoid = humanoidOf()
	if not humanoid then
		return
	end
	defaults.walk = defaults.walk or humanoid.WalkSpeed
	defaults.jump = defaults.jump or humanoid.JumpHeight
	if humanoid.WalkSpeed > 0 then -- (held at 0 by the throw spot, training or a freeze: left alone)
		humanoid.WalkSpeed = if me.speed > 0 then me.speed else defaults.walk :: number
	end
	if humanoid.JumpHeight > 0 or me.jump > 0 then
		humanoid.UseJumpPower = false
		humanoid.JumpHeight = if me.jump > 0 then me.jump else defaults.jump :: number
	end
end

local function nameOf(map: { [string]: number }, value: number): string
	for name, v in map do
		if v == value then
			return name
		end
	end
	return "Normal"
end

renderers.me = function()
	clearContent()
	local c1 = card("Movement", "IconFast", C.violet, "Your character only", 1)
	local m1 = row(c1, 1, 48)
	local fly: TextButton, noclip: TextButton
	local function paint()
		paintButton(
			fly,
			if me.fly then C.good else C.glassHi,
			if me.fly then "Fly: ON" else "Fly: OFF"
		)
		paintButton(
			noclip,
			if me.noclip then C.good else C.glassHi,
			if me.noclip then "Noclip: ON" else "Noclip: OFF"
		)
	end
	fly = button(m1, "Fly", C.glassHi, function()
		setFly(not me.fly)
		paint()
		toast(
			if me.fly
				then "Flying: move where the camera looks, Space up, Ctrl / Q down"
				else "Flying off",
			"info"
		)
	end, { w = 190, h = 44, icon = "IconFast", order = 1, name = "FlyToggle" })
	noclip = button(m1, "Noclip", C.glassHi, function()
		setNoclip(not me.noclip)
		paint()
	end, { w = 200, h = 44, icon = "IconHide", order = 2, name = "NoclipToggle" })
	paint()
	caption(c1, "SPEED", 2)
	local pickSpeed = chips(
		c1,
		3,
		{ "Normal", "Fast", "Faster", "Zoom" },
		nameOf(SPEEDS, me.speed),
		C.violet,
		100
	)
	caption(c1, "JUMP", 4)
	local pickJump =
		chips(c1, 5, { "Normal", "High", "Moon" }, nameOf(JUMPS, me.jump), C.violet, 100)
	local a1 = row(c1, 6)
	button(a1, "Apply", C.violet, function()
		me.speed = SPEEDS[pickSpeed()] or 0
		me.jump = JUMPS[pickJump()] or 0
		applyMovement()
		toast(`Speed {pickSpeed()}, jump {pickJump()}`, "good")
	end, { w = 140, icon = "IconTick", order = 1 })
	button(a1, "Reset all", C.slate, function()
		me.speed, me.jump = 0, 0
		setFly(false)
		setNoclip(false)
		applyMovement()
		paint()
		toast("Movement back to normal", "good")
	end, { w = 150, icon = "IconRebirth", order = 2 })

	local c2 = card("Travel", "IconThrow", C.info, nil, 2)
	local t1 = row(c2, 1)
	button(t1, "Throw spot", C.info, function()
		AdminPanel.toggle(false)
		local throw = Knit.GetController("ThrowController") :: any
		throw:GoThrow()
	end, { w = 160, icon = "IconThrow", order = 1 })
	button(t1, "My base", C.info, function()
		sendTo("sendBase", player.UserId)
	end, { w = 140, icon = "IconPlace", order = 2 })
	local zone = stepper(c2, 2, 1, #Config.Zones, 1, "ZONE")
	local t3 = row(c2, 3)
	button(t3, "Go to zone", C.violet, function()
		send("tpZone", false, zone())
	end, { w = 160, icon = "IconArrow", order = 1 })
end

renderers.logs = function()
	clearContent()
	local c = card(
		"Audit log",
		"IconIndex",
		C.lilac,
		`{#log} action{if #log == 1 then "" else "s"} in this server`,
		1
	)
	if #log == 0 then
		text(c, "Nothing done yet.", 14, { FontFace = BODY, TextColor3 = C.soft, LayoutOrder = 1 })
		return
	end
	for i, entry in log do
		if i > 80 then
			break
		end
		local line = new("Frame", {
			BackgroundColor3 = if i % 2 == 0 then C.well else C.glass,
			Size = UDim2.new(1, 0, 0, 36),
			LayoutOrder = i,
		}, c)
		round(line, 9)
		local dot = new("Frame", {
			BackgroundColor3 = if entry.ok then C.good else C.bad,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			Size = UDim2.fromOffset(10, 10),
		}, line)
		round(dot, 5)
		text(line, os.date("%H:%M:%S", entry.t), 12, {
			FontFace = BODY,
			TextColor3 = C.faint,
			Position = UDim2.fromOffset(30, 0),
			Size = UDim2.new(0, 70, 1, 0),
		})
		text(line, `{nice(entry.action)}  →  {entry.target}`, 13, {
			FontFace = HEAD,
			Position = UDim2.fromOffset(106, 0),
			Size = UDim2.new(0.4, -106, 1, 0),
		})
		text(
			line,
			if entry.note ~= "" then entry.note elseif entry.ok then "done" else "refused",
			12,
			{
				FontFace = BODY,
				TextColor3 = if entry.ok then C.soft else Color3.fromHex("FFB4AE"),
				Position = UDim2.fromScale(0.4, 0),
				Size = UDim2.new(0.6, -12, 1, 0),
			}
		)
	end
end

-- ---------------------------------------------------------------- spectate

local spectating: number? = nil
function AdminPanel.spectate(userId: number?)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local who = if userId then Players:GetPlayerByUserId(userId) else nil
	if not who or spectating == userId or who == player then
		spectating = nil
		camera.CameraSubject = humanoidOf()
		toast("Back to your own view", "good")
		return
	end
	local humanoid = who.Character and who.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		toast("They have no character right now", "bad")
		return
	end
	spectating = userId
	camera.CameraSubject = humanoid
	toast(`Spectating {who.DisplayName}  ·  press Spectate again to come back`, "info")
end

-- ---------------------------------------------------------------- the window

function AdminPanel.show(key: string)
	local changed = key ~= current
	current = key
	local section: Section = SECTIONS[1]
	for _, s in SECTIONS do
		if s.key == key then
			section = s
		end
	end
	for name, b in railButtons do
		local on = name == key
		local label = b:FindFirstChild("Caption")
		if label and label:IsA("TextLabel") then
			TweenService:Create(label, QUICK, { TextColor3 = if on then C.white else C.soft })
				:Play()
		end
		local well = b:FindFirstChild("Well")
		if well and well:IsA("Frame") then
			TweenService:Create(well, QUICK, { BackgroundTransparency = if on then 0 else 0.55 })
				:Play()
		end
	end
	-- the highlight slides to the section picked
	local b = railButtons[key]
	if b then
		TweenService
			:Create(indicator, SMOOTH, { Position = UDim2.fromOffset(0, b.Position.Y.Offset) })
			:Play()
		local edge = indicator:FindFirstChild("Edge")
		if edge and edge:IsA("Frame") then
			TweenService:Create(edge, SMOOTH, { BackgroundColor3 = section.colour }):Play()
		end
	end
	sectionIcon.Image = iconOf(section.icon)
	sectionTitle.Text = string.upper(section.title)
	sectionTitle.TextColor3 = section.colour
	sectionNote.Text = section.note
	if changed then
		content.CanvasPosition = Vector2.zero
	end
	if key == "dash" then
		clearContent()
	end
	local render = renderers[key]
	if render then
		render()
	end
end

-- the same section with fresh numbers: no slide-in again, the scroll kept
local function rerender()
	if not isOpen then
		return
	end
	local at = content.CanvasPosition
	AdminPanel.show(current)
	for _, holder in content:GetChildren() do
		local inner = holder:FindFirstChild("Card")
		if inner and inner:IsA("Frame") then
			inner.Position = UDim2.fromOffset(0, 0)
		end
	end
	task.defer(function()
		content.CanvasPosition = at
	end)
end

-- size and scale for this screen: centred, below Roblox's top bar, as big as reads well
local function fit()
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	local short = view.Y < 520
	local w, h = if short then SHORT_W else WIN_W, if short then SHORT_H else WIN_H
	window.Size = UDim2.fromOffset(w, h)
	local bar = math.max(GuiService.TopbarInset.Max.Y, 0)
	local room = view.Y - bar - 24
	local cap = if short then math.huge else view.Y / 720 * 1.05
	local scale = math.clamp(math.min(0.95 * view.X / w, room / h, cap), 0.45, 1.25)
	windowScale:SetAttribute("Full", scale)
	if isOpen then
		windowScale.Scale = scale
	end
	-- the middle of the room under the top bar
	window.Position = UDim2.new(0.5, 0, 0.5, bar / 2)
end

local function placeOpener(openerScale: UIScale)
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	openerScale.Scale = math.clamp(view.Y / 720, 0.75, 1.2)
	local small = math.min(view.X, view.Y) <= 500
	-- (a phone may report a keyboard too: a small touch screen counts as a phone)
	local touch = UserInputService.TouchEnabled and (small or not UserInputService.KeyboardEnabled)
	-- Roblox's jump button: 70 px at (1, -95, 1, -90) on a small screen, 120 at (1, -170, 1, -210): on a touch
	-- screen the crown sits just LEFT of it, never on it
	if touch then
		opener.Position = if small then UDim2.new(1, -104, 1, -14) else UDim2.new(1, -182, 1, -40)
	else
		-- (above the TEST button, which the owner has in a live server too)
		opener.Position = UDim2.new(1, -16, 1, -48)
	end
end

local function build()
	gui = new("ScreenGui", {
		Name = "OwnerAdmin",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		DisplayOrder = 42,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))

	-- THE CROWN: a gold medallion with turning rays behind it
	opener = new("TextButton", {
		Name = "AdminButton",
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = Vector2.new(1, 1),
		Size = UDim2.fromOffset(58, 58),
		BackgroundColor3 = C.gold,
		ZIndex = 2,
	}, gui)
	round(opener, 29)
	stroke(opener, 2.5, C.ink)
	gradient(
		opener,
		{ Color3.fromHex("FFF4C2"), Color3.fromHex("FFB21A"), Color3.fromHex("E08A00") }
	)
	local rays = new("ImageLabel", {
		Name = "Rays",
		BackgroundTransparency = 1,
		Image = Icons.FxSunburst or "",
		ImageColor3 = C.gold,
		ImageTransparency = 0.35,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.9, 1.9),
		ZIndex = 1,
	}, gui)
	image(opener, "IconCrown", 36, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		ZIndex = 3,
	})
	local tag = new("Frame", {
		BackgroundColor3 = C.ink,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(52, 16),
		ZIndex = 4,
	}, opener)
	round(tag, 8)
	text(tag, "ADMIN", 10, {
		FontFace = HEAD,
		TextColor3 = C.gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 4,
	})
	local openerScale = new("UIScale", {}, opener)
	placeOpener(openerScale)
	-- the rays sit behind the crown (a sibling, so the round crown never clips them)
	local function placeRays()
		rays.AnchorPoint = Vector2.new(0.5, 0.5)
		local size = opener.AbsoluteSize
		rays.Size = UDim2.fromOffset(size.X * 1.9, size.Y * 1.9)
		local centre = opener.AbsolutePosition + size / 2 - gui.AbsolutePosition
		rays.Position = UDim2.fromOffset(centre.X, centre.Y)
	end
	opener:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeRays)
	opener:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeRays)
	task.defer(placeRays)

	-- the backdrop: dims the world and swallows its taps; a tap on it closes the panel
	backdrop = new("TextButton", {
		Name = "Backdrop",
		AutoButtonColor = false,
		Text = "",
		BackgroundColor3 = C.ink,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, 120),
		Position = UDim2.fromOffset(0, -60),
		Visible = false,
		ZIndex = 5,
	}, gui)

	window = new("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(WIN_W, WIN_H),
		BackgroundColor3 = C.glass,
		Visible = false,
		Active = true,
		ZIndex = 6,
	}, gui)
	round(window, 22)
	gradient(window, { C.white, Color3.fromHex("9EA3CF") })
	windowScale = new("UIScale", {}, window)
	-- the turning rim: gold, violet, cyan
	local rim = stroke(window, 3, C.white)
	local rimSpin = gradient(rim, { C.gold, C.violet, C.info, C.gold }, 0)
	spinners[rimSpin] = 40
	-- the star field drifting behind everything, clipped to the window
	local starClip = new("Frame", {
		Name = "StarClip",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Size = UDim2.new(1, -8, 1, -8),
		Position = UDim2.fromOffset(4, 4),
	}, window)
	local stars = new("ImageLabel", {
		Name = "Stars",
		BackgroundTransparency = 1,
		Image = Icons.BgStars or "",
		ImageTransparency = 0.86,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(260, 260),
		Size = UDim2.new(1, 260, 1, 260),
		Position = UDim2.fromOffset(-260, -260),
	}, starClip)

	-- HEADER: the crown, the title, the target chip, close
	local head = new("Frame", {
		Name = "Head",
		BackgroundColor3 = C.gold,
		Size = UDim2.new(1, -16, 0, HEAD_H - 10),
		Position = UDim2.fromOffset(8, 8),
		ClipsDescendants = true,
	}, window)
	round(head, 16)
	stroke(head, 2, C.ink)
	gradient(head, { Color3.fromHex("FFE58A"), Color3.fromHex("FFB524"), Color3.fromHex("F08C00") })
	local shine = new("Frame", {
		Name = "Shine",
		BackgroundColor3 = C.white,
		BackgroundTransparency = 0.5,
		Size = UDim2.new(0, 60, 2, 0),
		Position = UDim2.new(0, -120, -0.5, 0),
		Rotation = 18,
		ZIndex = 2,
	}, head)
	new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, shine)
	local crownWell = new("Frame", {
		BackgroundColor3 = C.ink,
		BackgroundTransparency = 0.4,
		Size = UDim2.fromOffset(46, 46),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		ZIndex = 3,
	}, head)
	round(crownWell, 14)
	local crown = image(crownWell, "IconCrown", 34, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 3,
	})
	text(head, "OWNER PANEL", 24, {
		FontFace = HEAD,
		TextColor3 = C.white,
		TextStrokeTransparency = 0,
		TextStrokeColor3 = Color3.fromHex("7A3E00"),
		Position = UDim2.fromOffset(64, 6),
		Size = UDim2.fromOffset(260, 28),
		ZIndex = 3,
	})
	text(head, `Throw Food for Anime  ·  {player.DisplayName}`, 12, {
		FontFace = BOLD,
		TextColor3 = Color3.fromHex("5A2E00"),
		Position = UDim2.fromOffset(65, 34),
		Size = UDim2.fromOffset(300, 16),
		ZIndex = 3,
	})
	targetChip = new("Frame", {
		Name = "Target",
		BackgroundColor3 = C.deep,
		BackgroundTransparency = 0.1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -62, 0.5, 0),
		Size = UDim2.fromOffset(280, 42),
		ZIndex = 3,
	}, head)
	local close = button(head, "", C.bad, function()
		AdminPanel.toggle(false)
	end, {
		w = 42,
		h = 42,
		icon = "IconClose",
		anchor = Vector2.new(1, 0.5),
		pos = UDim2.new(1, -9, 0.5, 0),
		radius = 13,
		name = "Close",
	})
	close.ZIndex = 3

	-- SIDEBAR: the sections, a sliding highlight, the owner's card at the foot
	local side = new("Frame", {
		Name = "Side",
		BackgroundColor3 = C.deep,
		BackgroundTransparency = 0.25,
		Position = UDim2.fromOffset(8, HEAD_H + 6),
		Size = UDim2.new(0, SIDE_W, 1, -(HEAD_H + FOOT_H + 20)),
	}, window)
	round(side, 16)
	stroke(side, 1.5, C.rim, 0.5)
	local rail = new("ScrollingFrame", {
		Name = "Rail",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 1, -76),
		CanvasSize = UDim2.fromOffset(0, #SECTIONS * 52),
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.lilac,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, side)
	indicator = new("Frame", {
		Name = "Indicator",
		BackgroundColor3 = C.glassHi,
		Size = UDim2.new(1, -4, 0, 46),
	}, rail)
	round(indicator, 12)
	stroke(indicator, 1.5, C.rim, 0.2)
	gradient(indicator, { C.white, Color3.fromHex("B5BAE4") }, 0)
	local edge = new("Frame", {
		Name = "Edge",
		BackgroundColor3 = C.gold,
		Size = UDim2.fromOffset(4, 26),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 3, 0.5, 0),
	}, indicator)
	round(edge, 2)
	for i, s in ipairs(SECTIONS) do
		local b = new("TextButton", {
			Name = "Rail_" .. s.key,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, -4, 0, 46),
			Position = UDim2.fromOffset(0, (i - 1) * 52),
			ZIndex = 2,
		}, rail)
		local well = new("Frame", {
			Name = "Well",
			BackgroundColor3 = s.colour,
			BackgroundTransparency = 0.55,
			Size = UDim2.fromOffset(34, 34),
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 12, 0.5, 0),
			ZIndex = 2,
		}, b)
		round(well, 10)
		stroke(well, 1.5, C.ink, 0.3)
		image(well, s.icon, 24, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			ZIndex = 2,
		})
		text(b, s.title, 16, {
			Name = "Caption",
			FontFace = HEAD,
			TextColor3 = C.soft,
			Position = UDim2.fromOffset(56, 0),
			Size = UDim2.new(1, -60, 1, 0),
			ZIndex = 2,
		})
		local hover = new("UIScale", {}, b)
		b.MouseEnter:Connect(function()
			TweenService:Create(hover, QUICK, { Scale = 1.03 }):Play()
		end)
		b.MouseLeave:Connect(function()
			TweenService:Create(hover, QUICK, { Scale = 1 }):Play()
		end)
		b.Activated:Connect(function()
			if current ~= s.key then
				AdminPanel.show(s.key)
			end
		end)
		railButtons[s.key] = b
	end
	-- the owner's card
	local mine = new("Frame", {
		Name = "Me",
		BackgroundColor3 = C.glassHi,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -16, 0, 54),
	}, side)
	round(mine, 12)
	stroke(mine, 1.5, C.gold, 0.35)
	local myFace = new("ImageLabel", {
		BackgroundColor3 = C.well,
		Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=48&h=48`,
		Size = UDim2.fromOffset(36, 36),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 9, 0.5, 0),
	}, mine)
	round(myFace, 18)
	stroke(myFace, 1.5, C.gold)
	text(mine, player.DisplayName, 14, {
		FontFace = HEAD,
		Position = UDim2.fromOffset(54, 7),
		Size = UDim2.new(1, -60, 0, 20),
	})
	text(mine, "OWNER  ·  full access", 10, {
		FontFace = HEAD,
		TextColor3 = C.gold,
		Position = UDim2.fromOffset(54, 28),
		Size = UDim2.new(1, -60, 0, 16),
	})

	-- MAIN: the section's head and its cards
	local main = new("Frame", {
		Name = "Main",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(SIDE_W + 20, HEAD_H + 6),
		Size = UDim2.new(1, -(SIDE_W + 28), 1, -(HEAD_H + FOOT_H + 20)),
	}, window)
	sectionIcon = image(main, "IconCrown", 30, { Position = UDim2.fromOffset(0, 2) })
	sectionTitle = text(main, "", 22, {
		FontFace = HEAD,
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(0.5, -38, 0, 34),
	})
	sectionNote = text(main, "", 12, {
		FontFace = BODY,
		TextColor3 = C.soft,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 0),
		Size = UDim2.new(0.5, 0, 0, 34),
	})
	content = new("ScrollingFrame", {
		Name = "Content",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.lilac,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		ClipsDescendants = true,
	}, main)
	vlist(content, 12)
	new("UIPadding", {
		PaddingRight = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 10),
		PaddingTop = UDim.new(0, 2),
	}, content)

	-- STATUS LINE
	local foot = new("Frame", {
		Name = "Status",
		BackgroundColor3 = C.deep,
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -8),
		Size = UDim2.new(1, -16, 0, FOOT_H - 6),
	}, window)
	round(foot, 10)
	foot.ClipsDescendants = true
	statusFlash = new("Frame", {
		BackgroundColor3 = C.info,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, foot)
	round(statusFlash, 10)
	statusIcon = image(foot, "IconInfo", 18, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 28, 0.5, 0),
	})
	-- (the dot under the status icon: kept for setStatus's colour, not drawn)
	statusDot = new("Frame", {
		Visible = false,
		BackgroundColor3 = C.info,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 12, 0.5, 0),
		Size = UDim2.fromOffset(10, 10),
	}, foot)
	round(statusDot, 5)
	statusText = text(foot, "Ready", 13, {
		FontFace = BOLD,
		Position = UDim2.fromOffset(54, 0),
		Size = UDim2.new(1, -264, 1, 0),
	})
	text(foot, "F3 opens and closes  ·  Esc closes", 11, {
		FontFace = BODY,
		TextColor3 = C.faint,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 0),
		Size = UDim2.new(0, 200, 1, 0),
	})

	-- the confirm layer over the whole window
	confirmLayer = new("Frame", {
		Name = "Confirm",
		BackgroundColor3 = C.ink,
		BackgroundTransparency = 0.35,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 20,
		Active = true,
	}, window)
	round(confirmLayer, 22)

	fit()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			fit()
			placeOpener(openerScale)
		end)
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)

	opener.Activated:Connect(function()
		AdminPanel.toggle(not isOpen)
	end)
	backdrop.Activated:Connect(function()
		AdminPanel.toggle(false)
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.KeyCode == Enum.KeyCode.F3 and not processed then
			AdminPanel.toggle(not isOpen)
		elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
			if confirmLayer.Visible then
				confirmLayer.Visible = false
			else
				AdminPanel.toggle(false)
			end
		end
	end)
	player.CharacterAdded:Connect(function()
		-- a new body: flying and noclip end, speed and jump come back
		me.fly, me.noclip = false, false
		setFly(false)
		setNoclip(false)
		defaults.walk, defaults.jump = nil, nil
		task.defer(applyMovement)
	end)

	-- the life of the panel: the rim and the rings turn, the stars drift, the crown bobs, the header shines
	local shineAt = 0
	RunService.RenderStepped:Connect(function(dt: number)
		local t = os.clock()
		rays.Rotation = (rays.Rotation + 30 * dt) % 360
		rays.ImageTransparency = 0.4 + 0.2 * math.sin(t * 2)
		rays.Visible = opener.Visible
		if not isOpen then
			return
		end
		for g, speed in spinners do
			if not g.Parent then
				spinners[g] = nil
			else
				g.Rotation = (g.Rotation + speed * dt) % 360
			end
		end
		local drift = (t * 14) % 260
		stars.Position = UDim2.fromOffset(-260 + drift, -260 + drift * 0.6)
		crown.Position = UDim2.new(0.5, 0, 0.5, math.sin(t * 2.2) * 2)
		crown.Rotation = math.sin(t * 1.3) * 6
		if t - shineAt > 5 then
			shineAt = t
			shine.Position = UDim2.new(0, -120, -0.5, 0)
			TweenService:Create(
				shine,
				TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
				{ Position = UDim2.new(1, 60, -0.5, 0) }
			):Play()
		end
		for _, tick in tickers do
			tick()
		end
	end)

	paintTarget()
end

function AdminPanel.toggle(on: boolean)
	if not started or on == isOpen then
		return
	end
	isOpen = on
	if on then
		fit()
		local full = windowScale:GetAttribute("Full") :: number
		window.Visible = true
		backdrop.Visible = true
		backdrop.BackgroundTransparency = 1
		TweenService:Create(backdrop, SMOOTH, { BackgroundTransparency = 0.45 }):Play()
		windowScale.Scale = full * 0.82
		TweenService:Create(windowScale, POP, { Scale = full }):Play()
		if action then
			action:FireServer("refresh")
		end
		AdminPanel.show(current)
	else
		confirmLayer.Visible = false
		local full = windowScale.Scale
		local out = TweenService:Create(
			windowScale,
			TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = full * 0.85 }
		)
		out.Completed:Once(function()
			if not isOpen then
				window.Visible = false
			end
		end)
		out:Play()
		local fade = TweenService:Create(backdrop, QUICK, { BackgroundTransparency = 1 })
		fade.Completed:Once(function()
			if not isOpen then
				backdrop.Visible = false
			end
		end)
		fade:Play()
	end
end

--- Called with every state snapshot: builds the panel once, for the owner's account only (Core/Owner).
function AdminPanel.update(_state: any)
	if started or not Owner.is(player.UserId) then
		return
	end
	started = true
	build()
	task.spawn(function()
		action = Net.client("OwnerAction")
		local reply = Net.client("OwnerReply")
		if not reply then
			return
		end
		reply.OnClientEvent:Connect(function(message: any)
			if typeof(message) ~= "table" then
				return
			end
			if message.kind == "players" then
				players = message.players or {}
				paintTarget()
				-- the section on screen follows the server, except where something is being typed or picked
				if current == "players" or current == "logs" or current == "nerf" then
					rerender()
				end
			elseif message.kind == "server" then
				server = message
				if current == "dash" then
					rerender()
				end
			elseif message.kind == "log" then
				log = message.log or {}
				if current == "logs" then
					rerender()
				end
			elseif message.kind == "result" then
				local verb = nice(tostring(message.action))
				local note = if message.note ~= "" then `  ({message.note})` else ""
				local line = if message.ok
					then `{verb}: done for {message.target}{note}`
					else `{verb} refused: {message.note}`
				setStatus(line, if message.ok then "good" else "bad")
				if isOpen then
					toast(line, if message.ok then "good" else "bad")
				end
				if message.ok and current == "give" and message.action == "togglePass" then
					rerender()
				end
			end
		end)
	end)
	-- while open: the server's view every few seconds (not while a field of the panel is being typed in)
	task.spawn(function()
		while true do
			task.wait(4)
			if
				isOpen
				and action
				and (
					current == "dash"
					or current == "players"
					or current == "nerf"
					or current == "logs"
				)
			then
				local focused = UserInputService:GetFocusedTextBox()
				if not focused or not focused:IsDescendantOf(window) then
					action:FireServer("refresh")
				end
			end
		end
	end)
end

return AdminPanel
