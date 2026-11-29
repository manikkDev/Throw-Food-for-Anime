--!strict
-- Screens - the authored UI (ReplicatedStorage.Ui, built from design/ui) at
-- runtime. Every controller reaches a screen through here and nowhere else.
--
-- What this owns, once, for every screen:
--   * one clone of each ScreenGui in PlayerGui, scaled to the real viewport
--     (each CanvasFrame is 1280 x 720 with a `Scale` UIScale)
--   * the mockup rows (attribute Sample=true) are destroyed
--   * every IconKey / PatternName slot gets its image from Config.Icons
--   * every dynamic label (shipped as "<unbound>") starts empty
--   * every button gets hover and press feedback from its attributes
--   * pages (UIKind="page"): one open at a time, OpensPage / ClosesPage
--     buttons, Tab or gamepad B closes
--
-- The finders (label, button, frame ...) never return nil: a name the tree
-- does not carry warns once and yields a detached instance, so a renamed
-- label costs one feature and never the whole client.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage.Packages.Signal)
local Icons: { [string]: string } = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(script.Parent.Theme)
local UiFx = require(script.Parent.UiFx)

local REF_WIDTH, REF_HEIGHT = 1280, 720
local OPEN_TIME, CLOSE_TIME, OPEN_FROM = 0.18, 0.1, 0.85
local BIG_ICON = 40 -- a slot this many px or more (at 720p) takes the `...Big` icon
local PRESS = TweenInfo.new(0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local UNBOUND = "<unbound>" -- what every dynamic label ships showing
local HOVER_SOUND_GAP = 0.07 -- the least time between two ui_hover sounds
-- pages are capped on big screens: at most this share of the viewport (never
-- smaller than they are authored at 1280 x 720, so phones and laptops are untouched)
local PAGE_MAX_W, PAGE_MAX_H = 0.68, 0.82
-- v4.4 (owner's review 5: windows "kinda big"): every page window on a
-- keyboard / mouse screen is drawn at this share of the size worked out above
-- (8% smaller at 720p and on big monitors alike). Touch keeps its thumb-sized fill.
local PAGE_SCALE = 0.92
local SHINE_SECONDS = 0.8 -- a hover / press shine crossing a button

local player = Players.LocalPlayer

export type RowSet = {
	container: Instance,
	template: string,
	rows: { [string]: GuiObject },
}

local Screens = {}

Screens.Opened = Signal.new() -- (pageName)
Screens.Closed = Signal.new() -- (pageName)
Screens.Fitted = Signal.new() -- (extraWidth) after every rescale
Screens.Pressed = Signal.new() -- (button) any button on any screen was activated (click sound)

local phase = "idle" -- "idle" | "starting" | "ready"
local source: Instance? = nil
local screens: { [string]: ScreenGui } = {}
local openName: string? = nil
local backTo: string? = nil
local closing: { [ScreenGui]: Tween } = {}
local router: ((string, string?) -> string)? = nil
local warned: { [string]: boolean } = {}
local cameraConnection: RBXScriptConnection? = nil
-- On touch every page window is enlarged (a UIScale named TouchScale on the
-- page's Window) so its controls are big enough for a thumb. The same UIScale
-- carries the open and close pop: an instance can only have one.
local touchMode = false
local touchFactor: { [ScreenGui]: number } = {}
-- Screens whose edge groups hug the real screen edges, not the 16:9 canvas.
local EDGE_HUGGING: { [string]: boolean } = { HUD = true }
local authoredX: { [GuiObject]: UDim } = {}
local extraWidth = 0
local blocked = false -- pages cannot open (the HUD is in a cinematic)
local soundHook: ((string) -> ())? = nil
local lastHover = 0

-- ---------------------------------------------------------------- finders --

local function missing(root: Instance, name: string, class: string): Instance
	local key = `{root.Name}/{name}`
	if not warned[key] then
		warned[key] = true
		warn(`[Screens] {root.Name} has no {class} named {name}`)
	end
	local stand = Instance.new(class)
	stand.Name = name
	return stand
end

function Screens.label(root: Instance, name: string): TextLabel
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("TextLabel") then
		return found
	end
	return missing(root, name, "TextLabel") :: TextLabel
end

function Screens.button(root: Instance, name: string): GuiButton
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("GuiButton") then
		return found
	end
	return missing(root, name, "TextButton") :: TextButton
end

function Screens.frame(root: Instance, name: string): GuiObject
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("GuiObject") then
		return found
	end
	return missing(root, name, "Frame") :: Frame
end

function Screens.image(root: Instance, name: string): ImageLabel
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("ImageLabel") then
		return found
	end
	return missing(root, name, "ImageLabel") :: ImageLabel
end

function Screens.viewport(root: Instance, name: string): ViewportFrame
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("ViewportFrame") then
		return found
	end
	return missing(root, name, "ViewportFrame") :: ViewportFrame
end

function Screens.scroller(root: Instance, name: string): ScrollingFrame
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("ScrollingFrame") then
		return found
	end
	return missing(root, name, "ScrollingFrame") :: ScrollingFrame
end

function Screens.box(root: Instance, name: string): TextBox
	local found = root:FindFirstChild(name, true)
	if found and found:IsA("TextBox") then
		return found
	end
	return missing(root, name, "TextBox") :: TextBox
end

-- ------------------------------------------------------------------ sound --

--- Who plays UI sounds (HudController hands the SoundController in; Screens
--- cannot require it, the SoundController requires Screens).
function Screens.setSound(play: (string) -> ())
	soundHook = play
end

--- Play a sound role through the hook (silent before it is set).
function Screens.sound(role: string)
	local play = soundHook
	if play then
		pcall(play, role)
	end
end

-- --------------------------------------------------------------- painting --

--- The image for an IconKey / PatternName, or "" (the slot stays blank).
function Screens.icon(key: string): string
	return Icons[key] or ""
end

--- Put the icon for `key` in a slot. The icon bank has two families: flat
--- glyphs under the base key and large glossy ones under `<key>Big`. A slot
--- of 40 px or more takes the Big one when there is one; a smaller slot
--- always takes the flat glyph. Callers pass either spelling.
function Screens.setIcon(image: ImageLabel, key: string)
	local base = (key:gsub("Big$", ""))
	local size = math.min(image.Size.X.Offset, image.Size.Y.Offset)
	if size <= 0 then
		size = math.min(image.AbsoluteSize.X, image.AbsoluteSize.Y)
	end
	local big = if size >= BIG_ICON then Icons[base .. "Big"] else nil
	image.Image = big or Icons[base] or ""
end

-- A control's FACE carries its colour: the `Face` child (cards, rows, the
-- buttons built around one) or the control itself (self-faced buttons,
-- chips, ribbons). Its LIP is the darker slab under the face: the `Shadow`
-- beside the face, which for a self-faced control sits in its `<Name>Cell`.
local function faceOf(control: GuiObject): GuiObject
	local face = control:FindFirstChild("Face")
	return if face and face:IsA("GuiObject") then face else control
end

local function lipOf(control: GuiObject): GuiObject?
	local own = control:FindFirstChild("Shadow")
	if own and own:IsA("GuiObject") then
		return own
	end
	local cell = control.Parent
	if cell and cell.Name == control.Name .. "Cell" then
		local under = cell:FindFirstChild("Shadow")
		if under and under:IsA("GuiObject") then
			return under
		end
	end
	return nil
end

--- Recolour a control: its face, and its lip in the matching darker shade.
--- nil puts back exactly what the tree shipped (face and lip). For cards,
--- tiles, chips, ribbons and toasts; buttons go through setButtonState.
function Screens.tint(control: GuiObject, color: Color3?)
	local face = faceOf(control)
	local lip = lipOf(control)
	if typeof(control:GetAttribute("ShippedFace")) ~= "Color3" then
		control:SetAttribute("ShippedFace", face.BackgroundColor3)
		if lip then
			control:SetAttribute("ShippedLip", lip.BackgroundColor3)
		end
	end
	-- v4.2: a button's rim is a pale tint of its own face colour (attribute Rim =
	-- how pale), so it follows every repaint
	local rim = control:GetAttribute("Rim")
	local cell = control.Parent
	if typeof(rim) ~= "number" and cell and cell.Name == control.Name .. "Cell" then
		rim = cell:GetAttribute("Rim")
	end
	if typeof(rim) == "number" then
		local stroke: UIStroke? = nil
		for _, child in face:GetChildren() do
			if child:IsA("UIStroke") and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border then
				stroke = child
			end
		end
		if stroke then
			local base = color or control:GetAttribute("ShippedFace") :: Color3
			stroke.Color = base:Lerp(Color3.new(1, 1, 1), rim)
		end
	end
	if color then
		face.BackgroundColor3 = color
		if lip then
			lip.BackgroundColor3 = Theme.lip(color)
		end
	else
		face.BackgroundColor3 = control:GetAttribute("ShippedFace") :: Color3
		local shippedLip = control:GetAttribute("ShippedLip")
		if lip and typeof(shippedLip) == "Color3" then
			lip.BackgroundColor3 = shippedLip
		end
	end
end

-- the caption and the icon of a button face (a two-line button keeps them
-- in its PriceRow)
local function captionOf(face: GuiObject): TextLabel?
	local row = face:FindFirstChild("PriceRow")
	return (row or face):FindFirstChildWhichIsA("TextLabel")
end

local function iconOf(face: GuiObject): ImageLabel?
	local row = face:FindFirstChild("PriceRow")
	local icon = (row or face):FindFirstChild("Icon")
	return if icon and icon:IsA("ImageLabel") then icon else nil
end

-- buttons whose face is pressed down by their PressLip: how to let go
-- (a strong table: a weak Instance key is dropped when its Luau wrapper is collected)
local pressRest: { [GuiObject]: () -> () } = {}

--- THE way a button shows what it is (Theme.BUTTON): "afford", "cannot",
--- "neutral", "robux", "danger", "off", "idle", "panel", "gold"; "state" for
--- something that is no longer a button (EQUIPPED, CLAIMED, OWNED: a flat
--- grey pill with a tick, not pressable); "shipped" for the colour the tree
--- gave it. Paints the face and the lip, writes `caption` when given, turns
--- the caption soft red on "cannot", and sets the icon (`iconKey`, else the
--- tick for a state, else the icon the tree shipped).
function Screens.setButtonState(
	button: GuiObject,
	state: string,
	caption: string?,
	iconKey: string?
)
	local face = faceOf(button)
	Screens.tint(button, Theme.BUTTON[state])

	local isState = state == "state"
	local lip = lipOf(button)
	if lip then
		lip.Visible = not isState
	end
	if button.Active == isState then
		button.Active = not isState
		local rest = pressRest[button]
		if rest then
			rest()
		end
	end

	local label = captionOf(face)
	if label then
		if caption then
			label.Text = caption
		end
		local shippedText = label:GetAttribute("ShippedText")
		if typeof(shippedText) ~= "Color3" then
			shippedText = label.TextColor3
			label:SetAttribute("ShippedText", shippedText)
		end
		label.TextColor3 = if state == "cannot" then Theme.SOFT_RED else shippedText :: Color3
	end
	local icon = iconOf(face)
	if icon then
		local key = iconKey or (if isState then "IconTick" else icon:GetAttribute("IconKey"))
		if typeof(key) == "string" then
			Screens.setIcon(icon, key)
		end
	end
end

--- Set a bar's `Fill` to a fraction. Fills ship inset 3 px inside their bar.
function Screens.fill(fill: GuiObject, fraction: number)
	local f = math.clamp(fraction, 0, 1)
	fill.Visible = f > 0.005
	fill.Size = UDim2.new(f, -6 * f, 1, -6)
end

--- Fade a label and its outline together (a UIStroke does not follow
--- TextTransparency).
function Screens.fadeText(label: TextLabel, from: number, to: number, seconds: number)
	local info = TweenInfo.new(seconds)
	label.TextTransparency = from
	TweenService:Create(label, info, { TextTransparency = to }):Play()
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = from
		TweenService:Create(stroke, info, { Transparency = to }):Play()
	end
end

--- A quick pop: the element jumps to `from` times its size and settles back.
function Screens.pop(target: GuiObject, from: number)
	local scale = target:FindFirstChild("PopScale")
	if not scale or not scale:IsA("UIScale") then
		local made = Instance.new("UIScale")
		made.Name = "PopScale"
		made.Parent = target
		scale = made
	end
	local uiScale = scale :: UIScale
	uiScale.Scale = from
	TweenService:Create(
		uiScale,
		TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

--- 754 -> "12:34", 3723 -> "1:02:03".
function Screens.clock(seconds: number): string
	local s = math.max(0, math.floor(seconds))
	if s >= 3600 then
		return string.format("%d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
	end
	return string.format("%d:%02d", s // 60, s % 60)
end

-- ---------------------------------------------------------------- buttons --

local function easing(name: any): Enum.EasingStyle
	local ok, style = pcall(function()
		return (Enum.EasingStyle :: any)[name]
	end)
	return if ok and style then style else Enum.EasingStyle.Quad
end

-- Where a button's visual parts live. A self-faced button sits in a
-- `<Name>Cell` with its lip (Shadow) beside it: the cell holds the parts. A
-- button built around a `Face` holds its own Face and Shadow. Scaling and
-- shining the PARTS (never the laid-out button or cell) keeps a list layout
-- from reflowing and lets a hover grow from the centre.
local function partsOf(button: GuiButton): ({ GuiObject }, Instance?, GuiObject)
	local face = faceOf(button)
	local holder: Instance? = nil
	if face ~= button then
		holder = button
	else
		local cell = button.Parent
		if cell and cell:IsA("GuiObject") and cell.Name == button.Name .. "Cell" then
			holder = cell
		end
	end
	local parts: { GuiObject } = {}
	if holder then
		for _, child in holder:GetChildren() do
			if child:IsA("GuiObject") then
				table.insert(parts, child)
			end
		end
	else
		parts = { button }
	end
	return parts, holder, face
end

-- Re-anchor a part on its centre without moving it, so a UIScale on it grows
-- from the middle (a UIScale scales about the AnchorPoint). Not for a part a
-- layout places.
local function centreAnchor(part: GuiObject)
	local parent = part.Parent
	if parent and parent:FindFirstChildWhichIsA("UIGridStyleLayout") then
		return
	end
	local a = part.AnchorPoint
	if a.X == 0.5 and a.Y == 0.5 then
		return
	end
	local size = part.Size
	part.Position = part.Position
		+ UDim2.new(
			(0.5 - a.X) * size.X.Scale,
			(0.5 - a.X) * size.X.Offset,
			(0.5 - a.Y) * size.Y.Scale,
			(0.5 - a.Y) * size.Y.Offset
		)
	part.AnchorPoint = Vector2.new(0.5, 0.5)
end

local function scaleOf(part: GuiObject): UIScale
	local found = part:FindFirstChildOfClass("UIScale")
	if found then
		return found
	end
	local made = Instance.new("UIScale")
	made.Name = "MotionScale"
	made.Parent = part
	return made
end

-- Press feedback of the v3 button system: the face (and its shine) goes down
-- by the button's PressLip (onto its lip) while the button is held, and comes
-- back when it is let go or the pointer leaves. Mouse and touch both arrive as
-- MouseButton1 on a GuiButton. Returns false for a button with no lip.
local function wirePress(button: GuiButton, face: GuiObject, overlays: { GuiObject }): boolean
	local lip = button:GetAttribute("PressLip")
	local cell = button.Parent
	if typeof(lip) ~= "number" and cell and cell.Name == button.Name .. "Cell" then
		lip = cell:GetAttribute("PressLip")
	end
	if typeof(lip) ~= "number" then
		return false
	end
	local moving: { GuiObject } = { face }
	for _, layer in overlays do
		table.insert(moving, layer)
	end
	local ups: { UDim2 } = {}
	for i, part in moving do
		ups[i] = part.Position
	end
	local function move(down: boolean)
		for i, part in moving do
			local to = if down then ups[i] + UDim2.fromOffset(0, lip) else ups[i]
			TweenService:Create(part, PRESS, { Position = to }):Play()
		end
	end
	button.MouseButton1Down:Connect(function()
		move(true)
	end)
	button.MouseButton1Up:Connect(function()
		move(false)
	end)
	button.MouseLeave:Connect(function()
		move(false)
	end)
	pressRest[button] = function()
		for i, part in moving do
			part.Position = ups[i]
		end
	end
	return true
end

local function wireMotion(button: GuiButton)
	local hoverScale = button:GetAttribute("HoverScale")
	local parts, holder, face = partsOf(button)
	-- every part re-anchored on its centre BEFORE the press positions are taken
	if holder then
		for _, part in parts do
			centreAnchor(part)
		end
	end
	-- the permanent gloss and the soft shine streak, laid over the face (siblings,
	-- so the face's own layout never moves them). The shine crosses on hover and
	-- once on a press; it never runs on a timer (owner's review 3).
	local shine: Frame? = nil
	local overlays: { GuiObject } = {}
	-- v4.3: the gloss and the shine go ONLY on a painted face. A transparent
	-- button (the HUD's food chip, a tile that is all icon and text) has no
	-- surface to light, and an opaque white layer the size of its box showed as
	-- a translucent white panel across it (owner's review 4). Opt out of either
	-- per button with the attribute Gloss = false.
	local painted = face.BackgroundTransparency < 0.95
		or (face:IsA("ImageButton") and (face :: ImageButton).Image ~= "")
		or (face:IsA("ImageLabel") and (face :: ImageLabel).Image ~= "")
	if button:GetAttribute("Gloss") == false or not painted then
		holder = nil
	end
	if holder then
		local gloss = UiFx.makeGloss(face, holder)
		local made = UiFx.makeShine(face, holder)
		shine = made
		for _, layer in { gloss :: GuiObject, made :: GuiObject } do
			table.insert(overlays, layer)
			if not table.find(parts, layer) then
				table.insert(parts, layer)
			end
		end
	elseif
		painted
		and button:GetAttribute("Gloss") ~= false
		and not face:FindFirstChildWhichIsA("UIGridStyleLayout")
		and face:IsA("GuiButton")
	then
		-- a lone self-faced button (no cell, no layout inside): the layers go inside it
		UiFx.makeGloss(face, face, true)
		shine = UiFx.makeShine(face, face, true)
	end
	if shine then
		button.Activated:Connect(function()
			UiFx.sweep(shine :: Frame, SHINE_SECONDS)
		end)
	end
	-- a button with a lip is pressed DOWN, not shrunk
	local pressScale = if wirePress(button, face, overlays)
		then nil
		else button:GetAttribute("PressScale")
	if typeof(hoverScale) ~= "number" and typeof(pressScale) ~= "number" then
		return
	end
	local scales: { UIScale } = {}
	for _, part in parts do
		table.insert(scales, scaleOf(part))
	end
	local hoverTime = button:GetAttribute("HoverTime")
	local pressTime = button:GetAttribute("PressTime")
	local hoverInfo = TweenInfo.new(
		if typeof(hoverTime) == "number" then math.max(hoverTime, 0.14) else 0.14,
		easing(button:GetAttribute("HoverStyle")),
		Enum.EasingDirection.Out
	)
	local pressInfo = TweenInfo.new(
		if typeof(pressTime) == "number" then pressTime else 0.08,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.Out
	)
	local function scaleTo(value: number, info: TweenInfo)
		for _, scale in scales do
			TweenService:Create(scale, info, { Scale = value }):Play()
		end
	end
	local hovered = false
	local function rest()
		scaleTo(if hovered and typeof(hoverScale) == "number" then hoverScale else 1, hoverInfo)
	end
	button.MouseEnter:Connect(function()
		hovered = true
		rest()
		if button.Active then
			if shine then
				UiFx.sweep(shine, SHINE_SECONDS)
			end
			local now = os.clock()
			if now - lastHover >= HOVER_SOUND_GAP then
				lastHover = now
				Screens.sound("ui_hover")
			end
		end
	end)
	button.MouseLeave:Connect(function()
		hovered = false
		rest()
	end)
	if typeof(pressScale) == "number" then
		button.MouseButton1Down:Connect(function()
			scaleTo(pressScale, pressInfo)
		end)
		button.MouseButton1Up:Connect(rest)
	end
end

-- A button caption (attribute FitText = its size) grows with its text up to
-- its UISizeConstraint; a string too long for that shrinks its TextSize until
-- it fits, so a caption never spills out of its button.
local function fitText(label: TextLabel)
	local cap = label:GetAttribute("FitText")
	if typeof(cap) ~= "number" then
		return
	end
	-- measured with TextService, never TextFits: TextFits is false while the label is hidden or its
	-- font is still loading, which shrank every caption to the floor (found in play 2026-11-16)
	local limit = label:FindFirstChildOfClass("UISizeConstraint")
	local token = 0
	local function fit()
		token += 1
		local mine = token
		label.TextSize = cap
		local room = if limit then limit.MaxSize.X else math.huge
		if room == math.huge or label.Text == "" then
			return
		end
		task.spawn(function()
			local size = cap
			while size > 12 do
				local params = Instance.new("GetTextBoundsParams")
				params.Text = label.Text
				params.Font = label.FontFace
				params.Size = size
				params.Width = 100000
				local ok, bounds = pcall(TextService.GetTextBoundsAsync, TextService, params)
				if mine ~= token or not ok or bounds.X <= room then
					break
				end
				size -= 2
			end
			if mine == token then
				label.TextSize = size
			end
		end)
	end
	label:GetPropertyChangedSignal("Text"):Connect(fit)
	fit()
end

local function pageOf(instance: Instance): string?
	local gui = instance:FindFirstAncestorWhichIsA("ScreenGui")
	if gui and gui:GetAttribute("UIKind") == "page" then
		return gui.Name
	end
	return nil
end

local function wireButton(button: GuiButton)
	wireMotion(button)
	button.Activated:Connect(function()
		Screens.Pressed:Fire(button)
	end)
	local opens = button:GetAttribute("OpensPage")
	if typeof(opens) == "string" then
		button.Activated:Connect(function()
			Screens.switch(opens, pageOf(button))
		end)
	end
	if button:GetAttribute("ClosesPage") == true then
		button.Activated:Connect(function()
			Screens.close()
		end)
	end
end

-- Rows that scroll SIDEWAYS (attribute WheelScrollsX). Roblox only scrolls a
-- ScrollingFrame up and down with the mouse wheel, so for these the wheel is
-- read here: while the pointer is over the row, each notch moves it about
-- one card along, eased. Touch drag needs nothing: it is native.
local wheelRows: { ScrollingFrame } = {}
local wheelGoal: { [ScrollingFrame]: number } = {}
local wheelTween: { [ScrollingFrame]: Tween } = {}
local WHEEL = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- one notch: the width of a card plus the gap to the next (canvas units)
local function wheelStep(row: ScrollingFrame): number
	local layout = row:FindFirstChildOfClass("UIListLayout")
	local gap = if layout then layout.Padding.Offset else 0
	for _, child in row:GetChildren() do
		if child:IsA("GuiObject") and child.Visible and child.Size.X.Offset > 0 then
			return child.Size.X.Offset + gap
		end
	end
	return 200
end

local function onWheel(notches: number)
	local pointer = UserInputService:GetMouseLocation()
	for _, row in wheelRows do
		local gui = row:FindFirstAncestorWhichIsA("ScreenGui")
		local from, size = row.AbsolutePosition, row.AbsoluteSize
		if
			gui
			and gui.Enabled
			and pointer.X >= from.X
			and pointer.X <= from.X + size.X
			and pointer.Y >= from.Y
			and pointer.Y <= from.Y + size.Y
		then
			-- from where the row is heading if it is still moving, else from
			-- where it is; wheel down goes along the row, wheel up comes back
			local moving = wheelTween[row]
			local base = if moving and moving.PlaybackState == Enum.PlaybackState.Playing
				then wheelGoal[row]
				else row.CanvasPosition.X
			local goal = math.max(0, base - notches * wheelStep(row))
			wheelGoal[row] = goal
			if moving then
				moving:Cancel()
			end
			local tween = TweenService:Create(
				row,
				WHEEL,
				{ CanvasPosition = Vector2.new(goal, row.CanvasPosition.Y) }
			)
			wheelTween[row] = tween
			tween:Play()
			return
		end
	end
end

--- Make a cloned tree live: drop the mockup rows, fill icons and patterns,
--- wire its buttons. Called once per screen and once per template clone.
function Screens.prepare(root: Instance)
	for _, descendant in root:GetDescendants() do
		if descendant:GetAttribute("Sample") == true then
			descendant:Destroy()
		end
	end
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("ImageLabel") then
			local iconKey = descendant:GetAttribute("IconKey")
			local pattern = descendant:GetAttribute("PatternName")
			if typeof(iconKey) == "string" then
				-- a food slot ships as FoodIcon_<id>; the bank names it Food_<id>
				descendant.Image = Icons[iconKey]
					or Icons[(iconKey:gsub("^FoodIcon_", "Food_"))]
					or ""
			elseif typeof(pattern) == "string" then
				descendant.Image = Icons[pattern] or ""
			end
		elseif descendant:IsA("GuiButton") then
			wireButton(descendant)
		elseif descendant:IsA("ScrollingFrame") then
			if descendant:GetAttribute("WheelScrollsX") == true then
				table.insert(wheelRows, descendant)
			end
		elseif descendant:IsA("TextLabel") then
			if descendant.Text == UNBOUND then
				-- a dynamic label ships with a placeholder: it is empty until
				-- the code that owns it has real data to show
				descendant.Text = ""
			end
			fitText(descendant)
		end
	end
	UiFx.scan(root)
end

-- ------------------------------------------------------------------ scale --

-- The canvas is 16:9 and centred, so on a wider window everything laid out
-- from its left or right edge sits inset from the screen edge. Widen the
-- canvas to the whole viewport and keep each top-level group its authored
-- distance from the edge it belongs to: groups in the left third stay put
-- (they are placed from the left), groups in the right third move out with
-- the right edge, and the middle stays in the middle. Groups placed by scale
-- (0.5, 1) follow the wider canvas by themselves.
local function hugEdges(canvas: GuiObject, extra: number)
	local refWidth = canvas:GetAttribute("RefWidth")
	local width = if typeof(refWidth) == "number" then refWidth else REF_WIDTH
	canvas.Size = UDim2.new(0, width + extra, canvas.Size.Y.Scale, canvas.Size.Y.Offset)
	for _, child in canvas:GetChildren() do
		if child:IsA("GuiObject") then
			local x = authoredX[child]
			if not x then
				x = child.Position.X
				authoredX[child] = x
			end
			if x.Scale == 0 then
				local span = child.Size.X.Offset
				local centre = x.Offset + (0.5 - child.AnchorPoint.X) * span
				local shift = if centre > width * 2 / 3
					then extra
					elseif centre > width / 3 then extra / 2
					else 0
				child.Position =
					UDim2.new(0, x.Offset + shift, child.Position.Y.Scale, child.Position.Y.Offset)
			end
		end
	end
end

local topReserve = 0
local bottomReserve = 0
local testNoReserve = false -- Studio test only (UiTestOpen's 2nd argument): judge a page at its full size
local fitNow: (() -> ())? = nil
-- text caps that follow the screen's scale (Screens.followScale): constraint -> its authored MaxTextSize
local scaledCaps: { [UITextSizeConstraint]: number } = {}
local lastScale = 1

--- Make every text cap under `root` follow the UI scale. A UITextSizeConstraint's MaxTextSize is in SCREEN
--- pixels and a UIScale does not touch it (measured 2026-11-28: on a 1928 px wide window, scale 1.44, a 24 px
--- title was drawn at 24 screen px, a third smaller than designed). The labels under `root` are then the
--- size the mockup shows on every screen. (Only the screens that ask: the rest keep the look they were
--- approved with.)
function Screens.followScale(root: Instance)
	for _, item in root:GetDescendants() do
		if item:IsA("UITextSizeConstraint") and not scaledCaps[item] then
			scaledCaps[item] = item.MaxTextSize
			item.MaxTextSize =
				math.max(item.MinTextSize, math.floor(item.MaxTextSize * lastScale + 0.5))
		end
	end
end

--- Canvas px at the top of the screen that pages must leave free (the beginner guide's box; 0 = none).
function Screens.setTopReserve(px: number)
	local want = math.max(0, math.floor(px + 0.5))
	if want ~= topReserve then
		topReserve = want
		if fitNow then
			fitNow()
		end
	end
end

--- Canvas px at the BOTTOM of the screen that pages must leave free (the beginner guide's box since 2026-11-29;
--- 0 = none): a page lays itself out above it, a little smaller if it must be.
function Screens.setBottomReserve(px: number)
	local want = math.max(0, math.floor(px + 0.5))
	if want ~= bottomReserve then
		bottomReserve = want
		if fitNow then
			fitNow()
		end
	end
end

--- The bottom reserve now in force (canvas px; 0 = none).
function Screens.getBottomReserve(): number
	return bottomReserve
end

--- How much wider than the 16:9 canvas the screen is, in canvas pixels.
function Screens.extraWidth(): number
	return extraWidth
end

-- (plan 21) ROBLOX'S OWN TOP-LEFT BUTTONS (logo, chat, voice) are drawn over every ScreenGui: the top bar is about
-- 58 SCREEN px on every device, so on a phone in landscape (canvas scale ~0.55) it covers ~105 canvas px and cut
-- into the HUD's SHOP button, the 2x TRAINING card and every page window. `coreArea(gui, scale, w, h)` = the
-- canvas px of its right edge and its bottom, for a w x h canvas centred in `gui` at `scale` (0, 0 when the bar is
-- hidden). Everything at the top LEFT keeps clear of it.
local CORE_PAD = 10 -- canvas px kept free under the bar
local function coreArea(
	gui: ScreenGui,
	scale: number,
	width: number,
	height: number
): (number, number)
	local inset = GuiService.TopbarInset
	if inset.Max.Y <= 0 or scale <= 0 then
		return 0, 0
	end
	-- TopbarInset is in SCREEN px; AbsolutePosition counts from under the top bar (an IgnoreGuiInset gui reports
	-- y -58 on a phone): add the inset back to put the canvas's corner in screen px (measured 2026-11-29)
	local topLeft = GuiService:GetGuiInset()
	-- a disabled ScreenGui (every closed page) reports a zero or STALE box (a page closed once kept y 0 where an
	-- open one says -58: measured 2026-11-29): measure on the HUD's, which has the same insets and is always on
	local hud = screens.HUD
	local box: ScreenGui = if hud and hud.AbsoluteSize.X > 0 then hud else gui
	if box.AbsoluteSize.X <= 0 then
		return 0, 0
	end
	local origin = box.AbsolutePosition
		+ topLeft
		+ (box.AbsoluteSize - Vector2.new(width, height) * scale) / 2
	return (inset.Min.X - origin.X) / scale, (inset.Max.Y - origin.Y) / scale
end
Screens.coreArea = coreArea

-- (plan 21) THE PHONE HUD (owner, 2026-11-29: "on mobile the ui buttons are too small", a reference game's
-- buttons beside ours): on a touch screen shorter than PHONE_HEIGHT screen px the menu buttons grow PHONE_BUTTONS,
-- the stat rows PHONE_STATS, the hotbar and THROW PHONE_BAR. The left stack starts under Roblox's buttons and
-- closes the dead gap under INDEX so it still ends above the bottom edge (the scales give way on a very short
-- screen). Desktop and tablets keep the approved layout. Each piece grows by a UIScale named PhoneScale about its
-- own anchor; its authored place is remembered once.
local PHONE_HEIGHT = 600
local PHONE_BUTTONS, PHONE_STATS = 1.18, 1.06
-- (owner, 2026-11-29: "make these hotbar icons lil bigger") the hotbar grows up to PHONE_BAR on a phone and DESK_BAR
-- with a mouse; on a touch screen never so wide that it reaches far into the thumbstick's zone (its left edge stays right of
-- 27% of the screen: BAR_SHARE of the width for the whole bar; a tap on a button never moves the stick). THROW / STORE
-- HERO grow at most THROW_MAX.
local PHONE_BAR, DESK_BAR, BAR_SHARE, THROW_MAX = 1.3, 1.15, 0.46, 1.15
local LEFT_STACK: { { name: string, kind: string, gap: number } } = {
	{ name = "LeftColumn", kind = "buttons", gap = 0 },
	{ name = "FoodChip", kind = "stats", gap = 16 },
	{ name = "PowerCounter", kind = "stats", gap = 8 },
	{ name = "YenCounter", kind = "stats", gap = 8 },
	{ name = "LuckChip", kind = "stats", gap = 8 },
}
local BOTTOM_PAD = 12 -- canvas px left under the stack
local authoredY: { [GuiObject]: UDim } = {}
local phoneOn = false
Screens.PhoneLaid = Signal.new() -- (phone: boolean) after the HUD's phone layout ran

local function phoneScale(part: GuiObject, value: number)
	local scale = part:FindFirstChild("PhoneScale")
	if not scale then
		if value == 1 then
			return
		end
		local made = Instance.new("UIScale")
		made.Name = "PhoneScale"
		made.Parent = part
		scale = made
	end
	if scale:IsA("UIScale") then
		scale.Scale = value
	end
end

local function placeY(part: GuiObject, y: number)
	part.Position =
		UDim2.new(part.Position.X.Scale, part.Position.X.Offset, part.Position.Y.Scale, y)
end

local function hudPart(canvas: Instance, name: string): GuiObject?
	local part = canvas:FindFirstChild(name)
	return if part and part:IsA("GuiObject") then part else nil
end

-- (UI v6.4) the right column's growth over its authored size (tools/ui/screens_v64.py RIGHT_K = 64 / 72)
local RIGHT_GROW = 72 / 64
local JUMP_PAD = 8 -- canvas px kept free above the jump button
-- the gate's jump zone (verify_ui JUMPZONE: from 68% of the screen's height) until Roblox's button exists
local JUMP_ZONE = 0.68

-- The canvas y of the top of Roblox's touch JUMP button, for a w x h canvas centred in `gui` at `scale` (the
-- gate's zone while the button is not there yet: no character, or touch controls not built).
local function jumpTop(gui: ScreenGui, scale: number, _width: number, height: number): number
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local touchGui = playerGui and playerGui:FindFirstChild("TouchGui")
	local jump = touchGui and touchGui:FindFirstChild("JumpButton", true)
	local hud = screens.HUD
	local box: ScreenGui = if hud and hud.AbsoluteSize.X > 0 then hud else gui
	if
		not jump
		or not jump:IsA("GuiObject")
		or not jump.Visible
		or jump.AbsoluteSize.Y <= 0
		or box.AbsoluteSize.X <= 0
		or scale <= 0
	then
		return height * JUMP_ZONE
	end
	-- both AbsolutePositions count from under the top bar (see coreArea): the same space, no inset needed
	local originY = box.AbsolutePosition.Y + (box.AbsoluteSize.Y - height * scale) / 2
	return (jump.AbsolutePosition.Y - originY) / scale
end

local function layoutHud(gui: ScreenGui, canvas: GuiObject, scale: number, view: Vector2)
	local phone = touchMode and view.Y < PHONE_HEIGHT
	phoneOn = phone
	local _, coreBottom = coreArea(gui, scale, canvas.Size.X.Offset, canvas.Size.Y.Offset)
	local parts: { GuiObject } = {}
	local kinds: { string } = {}
	local gaps: { number } = {}
	for _, item in LEFT_STACK do
		local part = hudPart(canvas, item.name)
		if part then
			if not authoredY[part] then
				authoredY[part] = part.Position.Y
			end
			table.insert(parts, part)
			table.insert(kinds, item.kind)
			table.insert(gaps, item.gap)
		end
	end
	if #parts == 0 then
		return
	end
	local first = authoredY[parts[1]]
	local top = math.max(first.Offset, coreBottom + CORE_PAD)
	if not phone and top == first.Offset then
		-- the approved layout, untouched
		for _, part in parts do
			phoneScale(part, 1)
			placeY(part, authoredY[part].Offset)
		end
	else
		local kb = if phone then PHONE_BUTTONS else 1
		local ks = if phone then PHONE_STATS else 1
		-- the stack's height at (kb, ks); keep the authored gaps off a phone
		local function height(b: number, s: number): number
			local total = 0
			for i, part in parts do
				local gap = if phone
					then gaps[i]
					elseif i > 1 then authoredY[part].Offset
						- (authoredY[parts[i - 1]].Offset + parts[i - 1].Size.Y.Offset)
					else 0
				total += gap + part.Size.Y.Offset * (if kinds[i] == "buttons" then b else s)
			end
			return total
		end
		local room = REF_HEIGHT - BOTTOM_PAD - top
		local need = height(kb, ks)
		if need > room then
			-- a short screen: shrink both scales together (never below the authored size) and the gaps with them
			local fit = room / need
			kb, ks = math.max(1, kb * fit), math.max(1, ks * fit)
		end
		local y = top
		for i, part in parts do
			local k = if kinds[i] == "buttons" then kb else ks
			if i > 1 then
				y += if phone
					then gaps[i]
					else authoredY[part].Offset
						- (authoredY[parts[i - 1]].Offset + parts[i - 1].Size.Y.Offset)
			end
			phoneScale(part, k)
			placeY(part, y)
			y += part.Size.Y.Offset * k
		end
	end
	-- the gear and the bottom bar grow with the buttons on a phone
	local kb = if phone then PHONE_BUTTONS else 1
	local gear = hudPart(canvas, "BtnSettings")
	if gear then
		phoneScale(gear, kb)
	end
	-- (UI v6.4) the right column is authored small (five buttons between the Store's close button and the jump
	-- zone at 1280 x 720) and drawn at the left column's size, x RIGHT_GROW (and the phone's growth on top), as far
	-- as Roblox's jump button leaves room on a touch screen; with a mouse there is no jump button
	local right = hudPart(canvas, "RightColumn")
	if right then
		local want = RIGHT_GROW * kb
		local limit = if touchMode
			then jumpTop(gui, scale, canvas.Size.X.Offset, canvas.Size.Y.Offset)
			else nil
		local height = right.Size.Y.Offset
		if limit and height > 0 then
			want = math.clamp((limit - JUMP_PAD - right.Position.Y.Offset) / height, 1, want)
		end
		phoneScale(right, want)
	end
	local bar = hudPart(canvas, "HeroBar")
	local kbar = 1
	if bar and bar.Size.X.Offset > 0 then
		local want = if phone then PHONE_BAR elseif not touchMode then DESK_BAR else 1
		if touchMode then
			want = math.min(want, BAR_SHARE * canvas.Size.X.Offset / bar.Size.X.Offset)
		end
		kbar = math.max(1, want)
	end
	if bar then
		phoneScale(bar, kbar)
	end
	-- THROW / STORE HERO stand on the hotbar: the gap between them is kept as the bar grows. While the beginner
	-- guide's box sits at the bottom (owner, 2026-11-29) they stand on the box instead: `bottomReserve` is the room
	-- it takes from the canvas's bottom, its gaps included (both anchored at their bottom: a more negative offset
	-- is higher)
	for _, name in { "ThrowButtonCell", "StoreButtonCell" } do
		local part = hudPart(canvas, name)
		if part then
			if not authoredY[part] then
				authoredY[part] = part.Position.Y
			end
			phoneScale(part, math.min(kbar, THROW_MAX))
			local home = authoredY[part]
			local lift = if bar then bar.Size.Y.Offset * (kbar - 1) else 0
			local y = home.Offset - lift
			if bottomReserve > 0 then
				y = math.min(y, -bottomReserve)
			end
			placeY(part, y)
		end
	end
	Screens.PhoneLaid:Fire(phone)
end

--- True while the HUD wears its phone layout (bigger buttons).
function Screens.isPhone(): boolean
	return phoneOn
end

-- TOUCH PADS (owner, 2026-11-29: the small buttons on a phone, "do what professional games do"): on a touch screen
-- a registered button gets a tap area of at least TOUCH_MIN screen px (Apple: 44 pt, Material: 48 dp) WITHOUT
-- changing how it looks, as mobile games do ("hit slop"):
--   * a CONTAINER button (transparent, its look in child frames: the HUD's round buttons, the food chip) grows
--     its own box and gets a UIPadding of the same amount, so every child keeps its size and place;
--   * a PAINTED button (its own face, stroke and list layout: THROW, STORE HERO, the guide's SKIP) gets an
--     invisible sibling "TouchHit" in its cell, centred on it, which runs the same action (`onTap`).
-- Recomputed on every fit (a phone's layout, a rotation, a switch between touch and a mouse); off a touch screen
-- everything is back to the authored layout.
local TOUCH_MIN = 44
type TouchPad = {
	size: UDim2,
	pos: UDim2,
	added: Vector2, -- canvas units currently added to a container's box
	padding: UIPadding?,
	hit: TextButton?,
}
local touchPads: { [GuiButton]: TouchPad } = {}

-- screen px per local unit of `object`: every UIScale on it and above it, to its ScreenGui
local function screenPerUnit(object: GuiObject): number
	local k = 1
	local node: Instance? = object
	while node and not node:IsA("LayerCollector") do
		for _, c in node:GetChildren() do
			if c:IsA("UIScale") then
				k *= c.Scale
			end
		end
		node = node.Parent
	end
	return if k > 0 then k else 1
end

local function isContainer(button: GuiButton): boolean
	if button.BackgroundTransparency < 0.99 then
		return false
	end
	if button:IsA("TextButton") and button.Text ~= "" then
		return false
	end
	if button:IsA("ImageButton") and button.Image ~= "" then
		return false
	end
	for _, c in button:GetChildren() do
		if
			c:IsA("UIStroke")
			or c:IsA("UIGridStyleLayout")
			or (c:IsA("UIPadding") and c.Name ~= "TouchPadding")
		then
			return false
		end
	end
	return true
end

local function padOne(button: GuiButton, pad: TouchPad)
	local on = touchMode and button.Parent ~= nil
	local k = screenPerUnit(button)
	if pad.padding then
		-- a container: the box the button would have without its pad, in screen px
		local base = button.AbsoluteSize - pad.added * k
		local want = if on
			then Vector2.new(math.max(0, TOUCH_MIN - base.X), math.max(0, TOUCH_MIN - base.Y)) / k
			else Vector2.zero
		want = Vector2.new(math.ceil(want.X), math.ceil(want.Y))
		if want ~= pad.added then
			pad.added = want
			local a = button.AnchorPoint
			button.Size = pad.size + UDim2.fromOffset(want.X, want.Y)
			button.Position = pad.pos
				+ UDim2.fromOffset(want.X / 2 * (2 * a.X - 1), want.Y / 2 * (2 * a.Y - 1))
			local padding = pad.padding :: UIPadding
			padding.PaddingLeft = UDim.new(0, want.X / 2)
			padding.PaddingRight = UDim.new(0, want.X / 2)
			padding.PaddingTop = UDim.new(0, want.Y / 2)
			padding.PaddingBottom = UDim.new(0, want.Y / 2)
		end
	elseif pad.hit then
		local hit = pad.hit :: TextButton
		local cell = button.Parent
		local abs = button.AbsoluteSize
		if not on or not cell or not cell:IsA("GuiObject") then
			hit.Visible = false
			return
		end
		local kc = screenPerUnit(cell)
		local w = math.max(abs.X, TOUCH_MIN) / kc
		local h = math.max(abs.Y, TOUCH_MIN) / kc
		local centre = (button.AbsolutePosition + abs / 2 - cell.AbsolutePosition) / kc
		hit.Size = UDim2.fromOffset(w, h)
		hit.Position = UDim2.fromOffset(centre.X, centre.Y)
		hit.Visible = button.Visible and (abs.X < TOUCH_MIN or abs.Y < TOUCH_MIN)
	end
end

local function applyTouchPads()
	for button, pad in touchPads do
		if button.Parent then
			padOne(button, pad)
		else
			touchPads[button] = nil
		end
	end
end

--- Give `button` a tap area of at least TOUCH_MIN screen px on a touch screen, same look. A PAINTED button (its
--- own face) needs `onTap`: the invisible pad beside it runs that. Safe to call more than once.
function Screens.touchPad(button: GuiButton, onTap: (() -> ())?)
	if touchPads[button] then
		return
	end
	local pad: TouchPad = {
		size = button.Size,
		pos = button.Position,
		added = Vector2.zero,
	}
	if isContainer(button) then
		local padding = button:FindFirstChild("TouchPadding")
		if not padding then
			local made = Instance.new("UIPadding")
			made.Name = "TouchPadding"
			made.Parent = button
			padding = made
		end
		pad.padding = padding :: UIPadding
	elseif onTap and button.Parent and button.Parent:IsA("GuiObject") then
		local hit = Instance.new("TextButton")
		hit.Name = "TouchHit"
		hit.Text = ""
		hit.AutoButtonColor = false
		hit.BackgroundTransparency = 1
		hit.AnchorPoint = Vector2.new(0.5, 0.5)
		hit.ZIndex = button.ZIndex + 1
		hit.Visible = false
		hit.Parent = button.Parent
		hit.Activated:Connect(function()
			if button.Visible and button.Active then
				Screens.sound("ui_click")
				onTap()
			end
		end)
		-- follow the button: hidden with it, never a tap area over nothing
		button:GetPropertyChangedSignal("Visible"):Connect(function()
			padOne(button, pad)
		end)
		pad.hit = hit
	else
		return
	end
	touchPads[button] = pad
	padOne(button, pad)
end

local function fit()
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(REF_WIDTH, REF_HEIGHT)
	if view.X < 1 or view.Y < 1 then
		return
	end
	local scale = math.min(view.X / REF_WIDTH, view.Y / REF_HEIGHT)
	extraWidth = math.max(0, view.X / scale - REF_WIDTH)
	lastScale = scale
	for cap, authored in scaledCaps do
		if cap.Parent then
			cap.MaxTextSize = math.max(cap.MinTextSize, math.floor(authored * scale + 0.5))
		else
			scaledCaps[cap] = nil
		end
	end
	for name, gui in screens do
		local canvas = gui:FindFirstChild("CanvasFrame")
		local uiScale = canvas and canvas:FindFirstChild("Scale")
		if uiScale and uiScale:IsA("UIScale") then
			uiScale.Scale = scale
		end
		if EDGE_HUGGING[name] and canvas and canvas:IsA("GuiObject") then
			hugEdges(canvas, extraWidth)
		end
		if name == "HUD" and canvas and canvas:IsA("GuiObject") then
			layoutHud(gui, canvas, scale, view)
		end
		-- the canvas is letterboxed on anything that is not 16:9; the scrim
		-- behind a page still has to cover the whole screen
		local scrim = canvas and canvas:FindFirstChild("Scrim")
		if scrim and scrim:IsA("GuiObject") then
			scrim.AnchorPoint = Vector2.new(0.5, 0.5)
			scrim.Position = UDim2.fromScale(0.5, 0.5)
			scrim.Size = UDim2.fromOffset(view.X / scale + 4, view.Y / scale + 4)
		end
		-- touch: the window grows to fill up to 94% x 90% of the screen
		local window = canvas and canvas:FindFirstChild("Window")
		if window and window:IsA("GuiObject") then
			local width, height = window.Size.X.Offset, window.Size.Y.Offset
			local factor = 1
			if touchMode and width > 0 and height > 0 then
				factor = math.max(
					1,
					math.min(0.94 * view.X / (width * scale), 0.90 * view.Y / (height * scale))
				)
			elseif width > 0 and height > 0 and gui:GetAttribute("UIKind") == "page" then
				-- a stable size on a big monitor: at most PAGE_MAX_W x PAGE_MAX_H of
				-- the screen, never below the authored 720p pixel size
				local cap = math.min(
					PAGE_MAX_W * view.X / (width * scale),
					PAGE_MAX_H * view.Y / (height * scale)
				)
				factor = PAGE_SCALE * math.min(1, math.max(1 / scale, cap))
			end
			-- (plan 18) while the beginner guide's box holds the top of the screen, a page lays itself out in
			-- the room under it: a little smaller if it must be, centred in what is left
			local home = window:GetAttribute("HomeY")
			if typeof(home) ~= "number" then
				home = window.Position.Y.Offset
				window:SetAttribute("HomeY", home)
			end
			local shift = 0
			local reserve = if gui:GetAttribute("UIKind") == "page" and not testNoReserve
				then topReserve
				else 0
			-- (plan 21) a window whose top-left corner would run under Roblox's own buttons (a phone: the touch
			-- fill reaches 5% from the top, the bar covers ~15%) keeps that room free the same way
			if width > 0 and height > 0 and canvas and canvas:IsA("GuiObject") then
				local coreRight, coreBottom =
					coreArea(gui, scale, canvas.Size.X.Offset, canvas.Size.Y.Offset)
				local left = canvas.Size.X.Offset / 2 - width * factor / 2
				local top = canvas.Size.Y.Offset / 2 + (home :: number) - height * factor / 2
				if coreBottom > 0 and left < coreRight and top < coreBottom + CORE_PAD then
					reserve = math.max(reserve, coreBottom + CORE_PAD)
				end
			end
			local floorReserve = if gui:GetAttribute("UIKind") == "page" and not testNoReserve
				then bottomReserve
				else 0
			if (reserve > 0 or floorReserve > 0) and height > 0 then
				local room = REF_HEIGHT - reserve - floorReserve - 8
				factor = math.min(factor, room / height)
				shift = (reserve - floorReserve) / 2
			end
			local wantY = (home :: number) + shift
			if window.Position.Y.Offset ~= wantY then
				window.Position = UDim2.new(
					window.Position.X.Scale,
					window.Position.X.Offset,
					window.Position.Y.Scale,
					wantY
				)
			end
			touchFactor[gui] = factor
			local touch = window:FindFirstChild("TouchScale")
			if touch and touch:IsA("UIScale") and gui.Enabled and not closing[gui] then
				touch.Scale = factor
			end
		end
	end
	applyTouchPads()
	Screens.Fitted:Fire(extraWidth)
end

fitNow = fit

-- touch or not, from the last thing the player used; other input kinds
-- (focus, text, sensors) leave it as it was
local function readInput(kind: Enum.UserInputType)
	local now = touchMode
	if kind == Enum.UserInputType.Touch then
		now = true
	elseif
		kind == Enum.UserInputType.Keyboard
		or kind == Enum.UserInputType.MouseMovement
		or kind == Enum.UserInputType.MouseButton1
		or kind == Enum.UserInputType.MouseButton2
		or kind == Enum.UserInputType.MouseWheel
		or kind == Enum.UserInputType.Gamepad1
	then
		now = false
	end
	if now ~= touchMode then
		touchMode = now
		fit()
	end
end

local function watchCamera()
	if cameraConnection then
		cameraConnection:Disconnect()
		cameraConnection = nil
	end
	local camera = workspace.CurrentCamera
	if camera then
		cameraConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
	end
	fit()
end

-- ------------------------------------------------------------------ pages --

local function windowScale(gui: ScreenGui): UIScale?
	local canvas = gui:FindFirstChild("CanvasFrame")
	local window = canvas and canvas:FindFirstChild("Window")
	if not window then
		return nil
	end
	local scale = window:FindFirstChild("TouchScale")
	if not scale then
		local made = Instance.new("UIScale")
		made.Name = "TouchScale"
		made.Scale = touchFactor[gui] or 1
		made.Parent = window
		scale = made
	end
	return if scale:IsA("UIScale") then scale else nil
end

local function show(gui: ScreenGui)
	local pending = closing[gui]
	if pending then
		closing[gui] = nil
		pending:Cancel()
	end
	-- (plan 21) laid out against Roblox's top bar as it is now (a fit at start can run before the HUD has a size)
	fit()
	local scale = windowScale(gui)
	local from = gui:GetAttribute("OpenFrom")
	local seconds = gui:GetAttribute("OpenTime")
	local full = touchFactor[gui] or 1
	if scale and gui:GetAttribute("OpenStyle") ~= "instant" then
		scale.Scale = full * (if typeof(from) == "number" then from else OPEN_FROM)
		gui.Enabled = true
		TweenService:Create(
			scale,
			TweenInfo.new(
				if typeof(seconds) == "number" then seconds else OPEN_TIME,
				Enum.EasingStyle.Back,
				Enum.EasingDirection.Out
			),
			{ Scale = full }
		):Play()
	else
		if scale then
			scale.Scale = full
		end
		gui.Enabled = true
	end
end

local function hide(gui: ScreenGui)
	local scale = windowScale(gui)
	if not scale or gui:GetAttribute("OpenStyle") == "instant" then
		gui.Enabled = false
		return
	end
	local tween = TweenService:Create(
		scale,
		TweenInfo.new(CLOSE_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Scale = (touchFactor[gui] or 1) * OPEN_FROM }
	)
	closing[gui] = tween
	tween.Completed:Once(function(playback: Enum.PlaybackState)
		if closing[gui] == tween then
			closing[gui] = nil
			if playback == Enum.PlaybackState.Completed then
				gui.Enabled = false
			end
		end
	end)
	tween:Play()
end

--- Open a page (closing whichever page is open). `from` is the page whose
--- button opened it: closing the new page returns there.
function Screens.open(name: string, from: string?)
	Screens.init()
	if blocked then
		return -- the HUD is in a cinematic: no page opens over it
	end
	local gui = screens[name]
	if not gui or gui:GetAttribute("UIKind") ~= "page" then
		warn(`[Screens] no page named {name}`)
		return
	end
	if openName == name then
		return
	end
	local previous = openName
	if previous then
		openName = nil
		hide(screens[previous])
		Screens.Closed:Fire(previous)
	end
	backTo = if from ~= name then from else nil
	openName = name
	show(gui)
	Screens.Opened:Fire(name)
end

--- Close the open page. A page opened from another page returns to it.
function Screens.close()
	local name = openName
	if not name then
		return
	end
	local back = backTo
	openName = nil
	backTo = nil
	hide(screens[name])
	Screens.Closed:Fire(name)
	if back then
		Screens.open(back)
	end
end

--- What an OpensPage button does: open the page, or close it if it is open.
function Screens.switch(name: string, from: string?)
	local target = if router then router(name, from) else name
	if openName == target or openName == name then
		backTo = nil
		Screens.close()
	else
		Screens.open(target, from)
	end
end

--- While blocked (the HUD is in a cinematic) no page opens, and an open
--- page closes.
function Screens.setBlocked(on: boolean)
	blocked = on
	if on and openName then
		backTo = nil
		Screens.close()
	end
end

--- True while pages are blocked.
function Screens.isBlocked(): boolean
	return blocked
end

--- Let the game decide which page a button really opens (name, fromPage).
function Screens.setRouter(handler: (string, string?) -> string)
	router = handler
end

--- True while a page is open (or while `name` is the open page).
function Screens.isOpen(name: string?): boolean
	if name then
		return openName == name
	end
	return openName ~= nil
end

--- The open page's name, if any.
function Screens.current(): string?
	return openName
end

-- ------------------------------------------------------------- lifecycles --

--- The live ScreenGui for a screen. Never nil: an unknown name warns and
--- returns a detached, disabled ScreenGui.
function Screens.get(name: string): ScreenGui
	Screens.init()
	local gui = screens[name]
	if gui then
		return gui
	end
	local stand = missing(player, name, "ScreenGui") :: ScreenGui
	stand.Enabled = false
	screens[name] = stand
	return stand
end

--- A fresh, prepared clone of a row / card template (not parented).
function Screens.template(name: string): GuiObject
	Screens.init()
	local folder = source and source:FindFirstChild("Templates")
	local found = folder and folder:FindFirstChild(name)
	if found and found:IsA("GuiObject") then
		local clone = found:Clone()
		Screens.prepare(clone)
		return clone
	end
	return missing(player, name, "Frame") :: Frame
end

--- A fresh, prepared clone of a world gui (Nameplate, Leaderboard, SlotSign),
--- not parented. Nil when the tree is not there.
function Screens.world(name: string): LayerCollector?
	Screens.init()
	local found = source and source:FindFirstChild(name)
	if found and (found:IsA("BillboardGui") or found:IsA("SurfaceGui")) then
		local clone = found:Clone()
		Screens.prepare(clone)
		return clone
	end
	return nil
end

--- A keyed list inside `container`, built from `template`.
function Screens.rows(container: Instance, template: string): RowSet
	return { container = container, template = template, rows = {} }
end

--- Bring a keyed list in line with `keys`, IN PLACE: a row is created the
--- first time its key appears and then only updated, so a scroll position
--- or a half-typed code survives every snapshot. Rows whose key is gone are
--- destroyed, or only hidden when `keep` is set (their viewports stay built).
function Screens.syncRows(
	set: RowSet,
	keys: { string },
	update: (row: GuiObject, key: string, index: number, isNew: boolean) -> (),
	keep: boolean?
)
	local seen: { [string]: boolean } = {}
	for index, key in keys do
		seen[key] = true
		local row = set.rows[key]
		local isNew = row == nil
		if not row then
			row = Screens.template(set.template)
			row.Name = "Row_" .. key
			set.rows[key] = row
		end
		row.LayoutOrder = index
		row.Visible = true
		update(row, key, index, isNew)
		if isNew then
			row.Parent = set.container
		end
	end
	for key, row in set.rows do
		if not seen[key] then
			if keep then
				row.Visible = false
			else
				set.rows[key] = nil
				row:Destroy()
			end
		end
	end
end

--- Clone every screen into PlayerGui. Safe to call from every controller.
function Screens.init()
	if phase == "ready" then
		return
	end
	if phase == "starting" then
		while phase ~= "ready" do
			task.wait()
		end
		return
	end
	phase = "starting"
	local ui = ReplicatedStorage:WaitForChild("Ui", 10)
	local playerGui = player:WaitForChild("PlayerGui")
	if not ui then
		warn("[Screens] ReplicatedStorage.Ui is missing: there is no UI")
		phase = "ready"
		return
	end
	source = ui
	for _, child in ui:GetChildren() do
		if child:IsA("ScreenGui") then
			local gui = child:Clone()
			gui.ResetOnSpawn = false
			if gui:GetAttribute("UIKind") == "page" then
				gui.Enabled = false
				local canvas = gui:FindFirstChild("CanvasFrame")
				local scrim = canvas and canvas:FindFirstChild("Scrim")
				if scrim and scrim:IsA("GuiObject") then
					scrim.Active = true -- a page swallows taps meant for the world
				end
			end
			Screens.prepare(gui)
			screens[gui.Name] = gui
			gui.Parent = playerGui
		end
	end
	phase = "ready"

	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	touchMode = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	watchCamera()
	-- (plan 21) Roblox's top bar changes (chat or voice switched on, the bar shown or hidden): keep clear of it
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
	-- (UI v6.4) Roblox's touch JUMP button is built late (with the character) and moves with the screen: the right
	-- column grows only above it, so lay the HUD out again when it appears or moves (once per frame at most)
	local refitQueued = false
	local function refitSoon()
		if not refitQueued then
			refitQueued = true
			task.defer(function()
				refitQueued = false
				fit()
			end)
		end
	end
	local function watchJump(jump: Instance)
		if jump.Name == "JumpButton" and jump:IsA("GuiObject") then
			jump:GetPropertyChangedSignal("AbsolutePosition"):Connect(refitSoon)
			jump:GetPropertyChangedSignal("Visible"):Connect(refitSoon)
			refitSoon()
		end
	end
	playerGui.DescendantAdded:Connect(function(item: Instance)
		if item.Name == "JumpButton" and item:FindFirstAncestor("TouchGui") then
			watchJump(item)
		end
	end)
	local touchGui = playerGui:FindFirstChild("TouchGui")
	local existing = touchGui and touchGui:FindFirstChild("JumpButton", true)
	if existing then
		watchJump(existing)
	end
	-- Studio test only: open a page by name from the Client datamodel (the Device Simulator's taps land off
	-- target): `Players.LocalPlayer.UiTestOpen:Fire("FoodShop")`, `Fire()` closes; `Fire("FoodShop", true)`
	-- lays pages out as if the beginner guide's box were not there (to judge a page at its real size)
	if game:GetService("RunService"):IsStudio() then
		local hook = Instance.new("BindableEvent")
		hook.Name = "UiTestOpen"
		hook.Event:Connect(function(name: string?, full: boolean?)
			if testNoReserve ~= (full == true) then
				testNoReserve = full == true
				if fitNow then
					fitNow()
				end
			end
			if name then
				Screens.open(name)
			else
				Screens.close()
			end
		end)
		hook.Parent = player
	end
	UserInputService.LastInputTypeChanged:Connect(readInput)
	readInput(UserInputService:GetLastInputType())
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel and #wheelRows > 0 then
			onWheel(input.Position.Z)
		end
	end)

	-- the shared UI motion loop (UiFx) runs while a page is open
	Screens.Opened:Connect(function()
		UiFx.activate("page", true)
	end)
	Screens.Closed:Connect(function()
		if not openName then
			UiFx.activate("page", false)
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if not openName then
			return
		end
		-- Tab closes too, unless the player is typing a code
		local tab = input.KeyCode == Enum.KeyCode.Tab
			and UserInputService:GetFocusedTextBox() == nil
		if tab or input.KeyCode == Enum.KeyCode.ButtonB then
			Screens.close()
		end
	end)
end

return Screens
