--!strict
-- PlayerListController - the Tab player list (design/plan/23-player-list.md, v3).
--
-- Owner, 2026-11-30: slide in from the RIGHT "like every other game", match the game's theme, every box placed,
-- aligned and fitting, nothing overlapping. v3 is built from the game's own design system (tools/ui/mp4.py, the
-- built pages such as LuckDetails): Luckiest Guy with an ink outline, navy window with a 4 px ink outline and a dot
-- pattern, a coloured header band, glossy buttons with a lip and a white bevel, #232870 row cards with a bevel.
--
-- Layout rules (checked in the game by tools/studio/playerlist_fit_check.luau):
--   * every card / button is a CELL with its FACE inset by its outline, so no outline leaves its box
--   * one 10 px margin line inside the window; 8 between blocks, 4 inside small parts
--   * fixed columns in every row: rank | avatar | name + chips | value (icon + right-aligned number)
--   * every changing value is TextScaled under a cap: a long number shrinks, it never spills
--
-- Tab (or the chip in Roblox's top bar) slides it in from the right edge, just left of the HUD's right button
-- column, its foot no lower than that column's; Tab, Esc or its X slides it away. Not modal; DisplayOrder 17 (over
-- the HUD, its prompts and the guide's pointer). A tap on a row opens it in place: six stat tiles and VISIT BASE /
-- ADD FRIEND / PROFILE. Open places are cards with their own INVITE. The numbers are Player attributes the server's
-- RosterService writes once a second (nothing private). On a phone the list scrolls inside the drawer.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Boot = require(ReplicatedStorage.Shared.Boot)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)

local Ui = script.Parent.Parent.Ui
local Screens = require(Ui.Screens)
local Theme = require(Ui.Theme)
local ZoneStyle = require(Ui.ZoneStyle)
local Sound = require(script.Parent.SoundController)

local PlayerListController = Knit.CreateController({ Name = "PlayerListController" })

-- ---------------------------------------------------------------- the grid (canvas px at 1280 x 720)

local W = 420 -- the drawer
local OUTLINE = 4 -- the window's ink outline; the face is inset by it
local FW = W - 2 * OUTLINE -- the face, 412
local M = 10 -- the margin line inside the face
local CW = FW - 2 * M -- content width, 392
local HEAD_Y, HEAD_H = M, 56
local TABS_Y, TABS_H = HEAD_Y + HEAD_H + M, 40
local LIST_Y = TABS_Y + TABS_H + M
local CHROME = LIST_Y + M + 2 * OUTLINE -- the drawer's height without the list

local ROW_H = 60 -- a row's cell; its face is inset 3 (the row outline)
local OPEN_H = 222 -- a row opened to its details
local SLOT_H = 50
local GAP = 6
local VALUE_W = 118 -- the value column: icon 22 + 4 + number 92

local FONT = Font.new("rbxasset://fonts/families/LuckiestGuy.json")

local C = {
	ink = Color3.fromHex("0B0D2B"),
	text = Color3.fromHex("0D0F2B"),
	white = Color3.new(1, 1, 1),
	soft = Color3.fromHex("C9CDF5"),
	dim = Color3.fromHex("8A90C8"),
	row = Color3.fromHex("232870"),
	rowHi = Color3.fromHex("2B3175"),
	bevel = Color3.fromHex("3A4196"),
	deep = Color3.fromHex("12153A"),
	panel = Color3.fromHex("1B1F4B"),
	idle = Color3.fromHex("404683"),
	slate = Color3.fromHex("4A5078"),
	gold = Color3.fromHex("FFC93C"),
	yen = Color3.fromHex("DDF25A"),
	luck = Color3.fromHex("5BE37D"),
	info = Color3.fromHex("38BDF8"),
	violet = Color3.fromHex("A855F7"),
	power = Color3.fromHex("5CC8FF"),
	danger = Color3.fromHex("F2574C"),
	afford = Color3.fromHex("48D687"),
	off = Color3.fromHex("5C628F"),
}

-- the game's own medal colours (mp4 KEEP_KEYLINE): gold, silver, bronze
local MEDAL = { Color3.fromHex("FFC93C"), Color3.fromHex("C9D3E3"), Color3.fromHex("E8893A") }

local QUICK = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local SMOOTH = TweenInfo.new(0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local SLIDE_IN = TweenInfo.new(0.38, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local SLIDE_OUT = TweenInfo.new(0.24, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

type Sort = {
	key: string,
	title: string,
	attr: string,
	colour: Color3,
	icon: string,
	show: (number) -> string,
}

local SORTS: { Sort } = {
	{
		key = "income",
		title = "INCOME",
		attr = "TFA_Income",
		colour = C.luck,
		icon = "IconYen",
		show = function(v: number): string
			return `+{Format.short(v)}/S`
		end,
	},
	{
		key = "yen",
		title = "YEN",
		attr = "TFA_Yen",
		colour = C.yen,
		icon = "IconYen",
		show = Format.short,
	},
	{
		key = "rebirth",
		title = "REBIRTH",
		attr = "TFA_Rebirth",
		colour = C.violet,
		icon = "IconRebirth",
		show = Format.comma,
	},
	{
		key = "caught",
		title = "CAUGHT",
		attr = "TFA_Caught",
		colour = C.info,
		icon = "IconSquad",
		show = Format.comma,
	},
}

local TILES = {
	{ key = "yen", caption = "YEN", icon = "IconYen", colour = C.yen },
	{ key = "income", caption = "PER SECOND", icon = "IconYen", colour = C.luck },
	{ key = "power", caption = "POWER", icon = "IconPower", colour = C.power },
	{ key = "rebirth", caption = "REBIRTHS", icon = "IconRebirth", colour = C.violet },
	{ key = "world", caption = "BEST WORLD", icon = "IconPlace", colour = C.info },
	{ key = "caught", caption = "CAUGHT", icon = "IconSquad", colour = C.info },
}

-- ---------------------------------------------------------------- state

local me = Players.LocalPlayer
local state: any = nil -- StateController
local gui: ScreenGui
local drawer: Frame
local drawerScale: UIScale
local face: Frame
local list: ScrollingFrame
local countText: TextLabel
local tabs: { { cell: TextButton, face: Frame, label: TextLabel, bevel: UIStroke } } = {}
local chip: TextButton
local chipText: TextLabel

local isOpen = false
local sortIndex = 1
local expanded: Player? = nil
local lastPageClose = 0
local maxListH = 400
local shownX = 0 -- where the drawer stands when open (screen px, its left edge)
local settled = false -- open and done sliding: fit() may move it
-- a UITextSizeConstraint's MaxTextSize is in SCREEN px and does not follow UIScale (the game's Screens rescales its
-- caps for the same reason): every cap is authored in canvas px and set to authored x this scale
local capScale = 1
local friends: { [number]: boolean } = {}
local requested: { [number]: boolean } = {}
local slots: { Frame } = {}

type Tile = { value: TextLabel, caption: TextLabel }
type Action = { cell: TextButton, face: Frame, label: TextLabel, colour: Color3 }
type Row = {
	player: Player,
	cell: Frame,
	face: Frame,
	bevel: UIStroke,
	medal: Frame,
	rankText: TextLabel,
	ring: UIStroke,
	name: TextLabel,
	rebirthText: TextLabel,
	worldText: TextLabel,
	friendTag: Frame,
	valueIcon: ImageLabel,
	value: TextLabel,
	details: Frame,
	tiles: { [string]: Tile },
	visit: Action,
	friend: Action,
	rank: number,
	y: number,
	h: number,
}
local rows: { [Player]: Row } = {}

-- ---------------------------------------------------------------- building blocks (the game's look)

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

local function corner(target: Instance, radius: number)
	new("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
end

local function ink(target: Instance, thickness: number, transparency: number?): UIStroke
	return new("UIStroke", {
		Name = "Stroke",
		Thickness = thickness,
		Color = C.ink,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, target)
end

-- the white (or coloured) ring just inside a face's outline
local function bevel(
	target: Instance,
	thickness: number,
	colour: Color3,
	offset: number,
	top: number,
	bottom: number
): UIStroke
	local made = new("UIStroke", {
		Name = "Bevel",
		Thickness = thickness,
		Color = colour,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		BorderOffset = UDim.new(0, offset),
	}, target)
	new("UIGradient", {
		Name = "Shade",
		Rotation = 90,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, top),
			NumberSequenceKeypoint.new(1, bottom),
		}),
	}, made)
	return made
end

local function gloss(target: Instance)
	new("UIGradient", {
		Name = "Gradient",
		Rotation = -90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromHex("BDBDBD")),
			ColorSequenceKeypoint.new(0.5, Color3.fromHex("DBDBDB")),
			ColorSequenceKeypoint.new(0.51, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
		}),
	}, target)
end

local function fade(target: Instance)
	new("UIGradient", {
		Name = "Gradient",
		Rotation = -90,
		Color = ColorSequence.new(Color3.fromHex("DBDBDB"), Color3.new(1, 1, 1)),
	}, target)
end

local function pattern(
	target: Instance,
	name: string,
	transparency: number,
	tile: number,
	radius: number
)
	local image = new("ImageLabel", {
		Name = "Pattern",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = (Icons :: any)[name] or "",
		ImageTransparency = transparency,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(tile, tile),
	}, target)
	image:SetAttribute("Layer", true)
	corner(image, radius)
end

-- a label in the game's type: Luckiest Guy, ink outline, the top nudge and the shade. With `cap`, the text is
-- scaled to its box and never past `px`; without, it is `px` and truncated at the box's end.
local function label(
	parent: Instance,
	text: string,
	px: number,
	props: { [string]: any }?,
	cap: boolean?
): TextLabel
	local made = new("TextLabel", {
		BackgroundTransparency = 1,
		Text = text,
		FontFace = FONT,
		TextSize = px,
		TextColor3 = C.white,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	for key, value in props or {} do
		(made :: any)[key] = value
	end
	new("UIStroke", {
		Name = "Stroke",
		Thickness = if px >= 24 then 2.5 elseif px >= 18 then 2 else 1.5,
		Color = C.text,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		LineJoinMode = Enum.LineJoinMode.Bevel,
	}, made)
	new("UIPadding", { Name = "Nudge", PaddingTop = UDim.new(0, math.floor(px * 0.25)) }, made)
	new("UIGradient", {
		Name = "TextShade",
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, Color3.fromHex("C7D1E6")),
		}),
	}, made)
	if cap then
		made.TextScaled = true
		made.TextTruncate = Enum.TextTruncate.None
		local sizeCap = new("UITextSizeConstraint", {
			Name = "SizeCap",
			MaxTextSize = math.max(6, math.floor(px * capScale + 0.5)),
			MinTextSize = 6,
		}, made)
		sizeCap:SetAttribute("Authored", px)
	end
	return made
end

local function icon(
	parent: Instance,
	key: string,
	size: number,
	props: { [string]: any }?
): ImageLabel
	local made = new("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Image = (Icons :: any)[key] or "",
		Size = UDim2.fromOffset(size, size),
		ScaleType = Enum.ScaleType.Fit,
	}, parent)
	for k, v in props or {} do
		(made :: any)[k] = v
	end
	return made
end

local function press(cell: GuiButton, handler: () -> ())
	local scale = new("UIScale", { Name = "Press" }, cell)
	cell.MouseEnter:Connect(function()
		if cell.Active then
			TweenService:Create(scale, QUICK, { Scale = 1.04 }):Play()
		end
	end)
	cell.MouseLeave:Connect(function()
		TweenService:Create(scale, QUICK, { Scale = 1 }):Play()
	end)
	cell.MouseButton1Down:Connect(function()
		if cell.Active then
			TweenService:Create(scale, QUICK, { Scale = 0.96 }):Play()
		end
	end)
	cell.Activated:Connect(function()
		TweenService:Create(scale, QUICK, { Scale = 1 }):Play()
		if not cell.Active then
			return
		end
		pcall(function()
			Sound:Play("ui_click")
		end)
		handler()
	end)
end

-- a game button: a transparent CELL, the dark lip under a glossy face, a 3 px ink outline and a white bevel, all
-- inside the cell (the face is inset 3 for its outline and the lip takes the bottom 6)
local function button(
	parent: Instance,
	name: string,
	colour: Color3,
	radius: number
): (TextButton, Frame)
	local cell = new("TextButton", {
		Name = name,
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
	}, parent)
	local lip = new("Frame", {
		Name = "Shadow",
		BackgroundColor3 = Theme.lip(colour),
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(3, 6),
		Size = UDim2.new(1, -6, 1, -9),
	}, cell)
	lip:SetAttribute("Layer", true)
	corner(lip, radius)
	local buttonFace = new("Frame", {
		Name = "Face",
		BackgroundColor3 = colour,
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -9),
	}, cell)
	corner(buttonFace, radius)
	gloss(buttonFace)
	ink(buttonFace, 3)
	bevel(buttonFace, 3, C.white, -3, 0.05, 0.8)
	return cell, buttonFace
end

local function paintButton(face0: Frame, colour: Color3)
	face0.BackgroundColor3 = colour
	local cell = face0.Parent
	local lip = cell and cell:FindFirstChild("Shadow")
	if lip and lip:IsA("Frame") then
		lip.BackgroundColor3 = Theme.lip(colour)
	end
end

-- a centred icon + caption group on a button face
local function caption(
	buttonFace: Frame,
	iconKey: string?,
	text: string,
	px: number,
	iconSize: number
): TextLabel
	local group = new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 1, 0),
	}, buttonFace)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, group)
	if iconKey then
		icon(group, iconKey, iconSize, { LayoutOrder = 1 })
	end
	local made = label(group, text, px, {
		Name = "Caption",
		LayoutOrder = 2,
		Size = UDim2.fromOffset(0, math.ceil(px * 1.3)),
		AutomaticSize = Enum.AutomaticSize.X,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	new("UISizeConstraint", {
		MaxSize = Vector2.new(if iconKey then 300 else 340, math.huge),
	}, made)
	return made
end

-- ---------------------------------------------------------------- data

local function num(player: Player, key: string): number
	local v = player:GetAttribute(key)
	return if typeof(v) == "number" then v else 0
end

local function plotOf(userId: number): number?
	if not state then
		return nil
	end
	for index, plot in state.Plots do
		if plot and plot.owner == userId then
			return index
		end
	end
	return nil
end

local function isFriend(player: Player): boolean
	if player == me then
		return false
	end
	local known = friends[player.UserId]
	if known == nil then
		friends[player.UserId] = false
		task.spawn(function()
			local ok, yes = pcall(function()
				return me:IsFriendsWith(player.UserId)
			end)
			friends[player.UserId] = ok and yes == true
		end)
		return false
	end
	return known
end

local function ranked(): { Player }
	local all = Players:GetPlayers()
	local attr = SORTS[sortIndex].attr
	table.sort(all, function(a: Player, b: Player): boolean
		local va, vb = num(a, attr), num(b, attr)
		if va ~= vb then
			return va > vb
		end
		local ia, ib = num(a, "TFA_Income"), num(b, "TFA_Income")
		if ia ~= ib then
			return ia > ib
		end
		local ja, jb = num(a, "TFA_Joined"), num(b, "TFA_Joined")
		if ja ~= jb then
			return ja < jb
		end
		return a.UserId < b.UserId
	end)
	return all
end

local function capacity(): number
	local server = (Config :: any).Server
	return math.max(
		if server and server.MaxPlayers then server.MaxPlayers else 5,
		#Players:GetPlayers()
	)
end

local function setAction(action: Action, text: string, enabled: boolean)
	action.label.Text = text
	action.cell.Active = enabled
	paintButton(action.face, if enabled then action.colour else C.off)
	action.label.TextTransparency = if enabled then 0 else 0.3
end

-- ---------------------------------------------------------------- rows

local refresh: () -> ()

local function pick(player: Player)
	expanded = if expanded == player then nil else player
	refresh()
end

local function statChip(parent: Instance, order: number, iconKey: string, colour: Color3): TextLabel
	local holder = new("Frame", {
		Name = "Chip" .. order,
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
	}, parent)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, holder)
	icon(holder, iconKey, 16, { LayoutOrder = 1 })
	return label(holder, "0", 14, {
		Name = "Text",
		LayoutOrder = 2,
		TextColor3 = colour,
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
	})
end

local function actionButton(parent: Instance, order: number, text: string, colour: Color3): Action
	local cell, buttonFace = button(parent, text:gsub(" ", ""), colour, 10)
	cell.LayoutOrder = order
	cell.Size = UDim2.new(1 / 3, -6, 1, 0)
	local made = caption(buttonFace, nil, text, 13, 0)
	return { cell = cell, face = buttonFace, label = made, colour = colour }
end

local function makeRow(player: Player): Row
	local cell = new("Frame", {
		Name = "Row_" .. player.UserId,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, ROW_H),
		ClipsDescendants = true,
	}, list)
	local rowFace = new("Frame", {
		Name = "Face",
		BackgroundColor3 = C.row,
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
	}, cell)
	corner(rowFace, 12)
	fade(rowFace)
	ink(rowFace, 3)
	local rowBevel = bevel(rowFace, 2, C.bevel, -4, 0.3, 0.55)
	local hit = new("TextButton", {
		Name = "Hit",
		AutoButtonColor = false,
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, ROW_H - 6),
		ZIndex = 5,
	}, rowFace)
	hit:SetAttribute("Layer", true)

	-- column 1: the rank medal (a 36 cell, its 32 face inset for the 2 px outline)
	local medalCell = new("Frame", {
		Name = "Rank",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 9),
		Size = UDim2.fromOffset(36, 36),
	}, rowFace)
	local medal = new("Frame", {
		Name = "Face",
		BackgroundColor3 = C.idle,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
	}, medalCell)
	corner(medal, 16)
	gloss(medal)
	ink(medal, 2)
	bevel(medal, 2, C.white, -2, 0.3, 0.55)
	local rankText = label(medal, "1", 18, {
		Name = "Number",
		Size = UDim2.fromScale(1, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
	}, true)

	-- column 2: the avatar (a 40 cell, the 36 picture inset for its ring)
	local avatarCell = new("Frame", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(52, 7),
		Size = UDim2.fromOffset(40, 40),
	}, rowFace)
	local picture = new("ImageLabel", {
		Name = "Picture",
		BackgroundColor3 = C.deep,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150`,
	}, avatarCell)
	corner(picture, 18)
	local ring = new("UIStroke", {
		Name = "Ring",
		Thickness = 2,
		Color = C.ink,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, picture)

	-- column 3: the name and, under it, rebirths and best world as icon chips
	local name = label(rowFace, player.DisplayName, 18, {
		Name = "PlayerName",
		Position = UDim2.fromOffset(100, 5),
		Size = UDim2.new(1, -(100 + VALUE_W + 18), 0, 24),
	}, true)
	local chips = new("Frame", {
		Name = "Chips",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(100, 31),
		Size = UDim2.new(1, -(100 + VALUE_W + 18), 0, 18),
		ClipsDescendants = true,
	}, rowFace)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, chips)
	local rebirthText = statChip(chips, 1, "IconRebirth", C.soft)
	local worldText = statChip(chips, 2, "IconPlace", C.soft)
	local friendTag = new("Frame", {
		Name = "Friend",
		LayoutOrder = 3,
		BackgroundColor3 = C.afford,
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
	}, chips)
	corner(friendTag, 9)
	new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6) }, friendTag)
	label(friendTag, "FRIEND", 12, {
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.None,
	})

	-- column 4: the ranked value, the stat's icon at the column's left, the number right-aligned
	local valueIcon = icon(rowFace, "IconYen", 22, {
		Position = UDim2.new(1, -(VALUE_W + 10), 0, 16),
	})
	local value = label(rowFace, "0", 20, {
		Name = "Value",
		Position = UDim2.new(1, -(VALUE_W + 10) + 26, 0, 11),
		Size = UDim2.fromOffset(VALUE_W - 26, 32),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, true)

	-- details (shown only while the row is open)
	local details = new("Frame", {
		Name = "Details",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, ROW_H - 6),
		Size = UDim2.new(1, 0, 0, OPEN_H - ROW_H),
		Visible = false,
	}, rowFace)
	new("Frame", {
		Name = "Rule",
		BackgroundColor3 = C.bevel,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 0),
		Size = UDim2.new(1, -20, 0, 2),
	}, details)
	local grid = new("Frame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 98),
	}, details)
	new("UIGridLayout", {
		CellPadding = UDim2.fromOffset(6, 6),
		CellSize = UDim2.new(1 / 3, -5, 0, 46),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, grid)
	local tiles: { [string]: Tile } = {}
	for i, spec in TILES do
		local tile = new("Frame", {
			Name = "Tile_" .. spec.key,
			LayoutOrder = i,
			BackgroundColor3 = C.deep,
			BackgroundTransparency = 0.15,
		}, grid)
		corner(tile, 10)
		icon(tile, spec.icon, 22, { Position = UDim2.new(0, 7, 0.5, -11) })
		local tileValue = label(tile, "-", 16, {
			Name = "Value",
			Position = UDim2.fromOffset(35, 4),
			Size = UDim2.new(1, -41, 0, 22),
			TextColor3 = spec.colour,
		}, true)
		local tileCaption = label(tile, spec.caption, 12, {
			Name = "Caption",
			Position = UDim2.fromOffset(35, 26),
			Size = UDim2.new(1, -41, 0, 16),
			TextColor3 = C.soft,
		}, true)
		tiles[spec.key] = { value = tileValue, caption = tileCaption }
	end
	local actions = new("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 116),
		Size = UDim2.new(1, -20, 0, 42),
	}, details)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 9),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, actions)
	local visit = actionButton(actions, 1, "VISIT BASE", C.info)
	local friend = actionButton(actions, 2, "ADD FRIEND", C.afford)
	local profile = actionButton(actions, 3, "PROFILE", C.violet)

	local row: Row = {
		player = player,
		cell = cell,
		face = rowFace,
		bevel = rowBevel,
		medal = medal,
		rankText = rankText,
		ring = ring,
		name = name,
		rebirthText = rebirthText,
		worldText = worldText,
		friendTag = friendTag,
		valueIcon = valueIcon,
		value = value,
		details = details,
		tiles = tiles,
		visit = visit,
		friend = friend,
		rank = 0,
		y = -1,
		h = ROW_H,
	}

	hit.MouseEnter:Connect(function()
		TweenService:Create(rowFace, QUICK, { BackgroundColor3 = C.rowHi }):Play()
	end)
	hit.MouseLeave:Connect(function()
		TweenService:Create(rowFace, QUICK, { BackgroundColor3 = C.row }):Play()
	end)
	hit.Activated:Connect(function()
		pcall(function()
			Sound:Play("ui_click")
		end)
		pick(player)
	end)
	press(visit.cell, function()
		local index = plotOf(player.UserId)
		if not index then
			return
		end
		PlayerListController:Close()
		task.delay(0.15, function()
			pcall(function()
				(Knit.GetController("ThrowController") :: any):GoBase(index)
			end)
		end)
	end)
	press(friend.cell, function()
		if
			player == me
			or friends[player.UserId]
			or requested[player.UserId]
			or not player.Parent
		then
			return
		end
		local ok = pcall(function()
			StarterGui:SetCore("PromptSendFriendRequest", player)
		end)
		if ok then
			requested[player.UserId] = true
			refresh()
		end
	end)
	press(profile.cell, function()
		PlayerListController:Close()
		pcall(function()
			GuiService:InspectPlayerFromUserId(player.UserId)
		end)
	end)
	return row
end

local function paintRow(row: Row, rank: number)
	local player = row.player
	local sort = SORTS[sortIndex]
	local mine = player == me
	local open = expanded == player
	row.rank = rank

	local medal = MEDAL[rank]
	row.rankText.Text = tostring(rank)
	row.medal.BackgroundColor3 = medal or C.idle
	row.ring.Color = medal or C.ink
	row.ring.Thickness = if medal then 2.5 else 2

	-- your row: a gold bevel and a gold name; the opened row: a blue bevel
	row.bevel.Color = if open then C.info elseif mine then C.gold else C.bevel
	row.bevel.Thickness = if open or mine then 3 else 2
	row.name.TextColor3 = if mine then Color3.fromHex("FFE58A") else C.white
	row.name.Text = player.DisplayName
		.. (if player.HasVerifiedBadge then " " .. utf8.char(0xE000) else "")
	row.rebirthText.Text = Format.comma(num(player, "TFA_Rebirth"))
	row.worldText.Text = `W{math.max(num(player, "TFA_Zone"), 1)}`
	row.friendTag.Visible = not mine and isFriend(player)

	row.valueIcon.Image = (Icons :: any)[sort.icon] or ""
	row.value.Text = sort.show(num(player, sort.attr))
	row.value.TextColor3 = sort.colour
	-- the icon hugs the number (4 px to its left), inside the value column: the text's drawn width is known
	-- after layout, so this lands on the next refresh at the latest
	local drawn =
		math.clamp(row.value.TextBounds.X / math.max(drawerScale.Scale, 0.01), 8, VALUE_W - 26)
	row.valueIcon.Position = UDim2.new(1, -(10 + drawn + 4 + 22), 0, 16)

	row.details.Visible = open
	if open then
		local zone = math.max(num(player, "TFA_Zone"), 1)
		local tiles = row.tiles
		tiles.yen.value.Text = Format.short(num(player, "TFA_Yen"))
		tiles.income.value.Text = `+{Format.short(num(player, "TFA_Income"))}/S`
		tiles.power.value.Text = Format.short(num(player, "TFA_Power"))
		tiles.rebirth.value.Text = Format.comma(num(player, "TFA_Rebirth"))
		tiles.world.value.Text = `WORLD {zone}`
		tiles.world.value.TextColor3 = ZoneStyle.tag(zone)
		tiles.caught.value.Text = Format.comma(num(player, "TFA_Caught"))
		setAction(row.visit, if mine then "MY BASE" else "VISIT BASE", plotOf(player.UserId) ~= nil)
		if mine then
			setAction(row.friend, "THAT'S YOU", false)
		elseif friends[player.UserId] then
			setAction(row.friend, "FRIENDS", false)
		elseif requested[player.UserId] then
			setAction(row.friend, "REQUESTED", false)
		else
			setAction(row.friend, "ADD FRIEND", true)
		end
	end
end

local function place(row: Row, y: number, h: number)
	if row.y == y and row.h == h then
		return
	end
	local goal = { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, h) }
	if isOpen and row.y >= 0 then
		TweenService:Create(row.cell, SMOOTH, goal):Play()
	else
		row.cell.Position = goal.Position
		row.cell.Size = goal.Size
	end
	row.y = y
	row.h = h
end

local function invite()
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(me)
		end)
		if ok and can then
			pcall(function()
				SocialService:PromptGameInvite(me)
			end)
		end
	end)
end

-- an open place in the server: a dim card with its own INVITE button (the action sits where the room is)
local function slot(i: number): Frame
	local made = slots[i]
	if made then
		return made
	end
	made = new("Frame", {
		Name = "OpenSlot" .. i,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, SLOT_H),
	}, list)
	local slotFace = new("Frame", {
		Name = "Face",
		BackgroundColor3 = C.panel,
		BackgroundTransparency = 0.35,
		Position = UDim2.fromOffset(3, 3),
		Size = UDim2.new(1, -6, 1, -6),
	}, made)
	corner(slotFace, 12)
	ink(slotFace, 3, 0.45)
	local plusCell = new("Frame", {
		Name = "Plus",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 7),
		Size = UDim2.fromOffset(32, 32),
	}, slotFace)
	local plus = new("Frame", {
		Name = "Face",
		BackgroundColor3 = C.deep,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
	}, plusCell)
	corner(plus, 14)
	new("UIStroke", { Thickness = 2, Color = C.dim, Transparency = 0.4 }, plus)
	icon(plus, "IconPlus", 16, { Position = UDim2.fromOffset(6, 6), ImageTransparency = 0.35 })
	label(slotFace, "OPEN SLOT", 16, {
		Name = "Text",
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -(52 + 10 + 100 + 8), 1, 0),
		TextColor3 = C.dim,
	})
	local inviteCell, inviteFace = button(slotFace, "Invite", C.afford, 10)
	inviteCell.Position = UDim2.new(1, -(10 + 100), 0, 2)
	inviteCell.Size = UDim2.fromOffset(100, 40)
	caption(inviteFace, nil, "INVITE", 14, 0)
	press(inviteCell, invite)
	slots[i] = made
	return made
end

function refresh()
	if not gui then
		return
	end
	local order = ranked()
	if expanded and not expanded.Parent then
		expanded = nil
	end
	local y = 0
	for rank, player in order do
		local row = rows[player]
		if not row then
			row = makeRow(player)
			rows[player] = row
		end
		paintRow(row, rank)
		local h = if expanded == player then OPEN_H else ROW_H
		place(row, y, h)
		y += h + GAP
	end
	local cap = capacity()
	local open = math.max(cap - #order, 0)
	for i = 1, math.max(open, #slots) do
		if i <= open then
			local s = slot(i)
			s.Visible = true
			s.Position = UDim2.fromOffset(0, y)
			y += SLOT_H + GAP
		elseif slots[i] then
			slots[i].Visible = false
		end
	end
	local content = math.max(y - GAP, 0)
	list.CanvasSize = UDim2.fromOffset(0, content)
	local listH = math.min(content, maxListH)
	list.Size = UDim2.fromOffset(CW, listH)
	drawer.Size = UDim2.fromOffset(W, CHROME + listH)

	countText.Text = `{#order}/{cap}`
	chipText.Text = `{#order}/{cap}`
end

local function paintTabs(instant: boolean)
	for i, tab in tabs do
		local on = i == sortIndex
		local goal = { BackgroundColor3 = if on then SORTS[i].colour else C.idle }
		if instant then
			tab.face.BackgroundColor3 = goal.BackgroundColor3
		else
			TweenService:Create(tab.face, QUICK, goal):Play()
		end
		tab.label.TextColor3 = if on then C.white else C.soft
		tab.bevel.Transparency = if on then 0 else 0.6
	end
end

-- ---------------------------------------------------------------- the drawer

local function topBar(): number
	return math.max(GuiService.TopbarInset.Max.Y, 0)
end

-- where the drawer may stand: its right edge just left of the HUD's right button column (else the screen's
-- edge), and its foot no lower than that column's foot, so it never reaches the guide box or the bottom HUD
local function room(view: Vector2): (number, number)
	local edge, foot = view.X - 12, view.Y - 12
	local hud = me.PlayerGui:FindFirstChild("HUD")
	local column = hud and hud:FindFirstChild("RightColumn", true)
	if column and column:IsA("GuiObject") and column.Visible and column.AbsoluteSize.X > 0 then
		edge = math.min(edge, column.AbsolutePosition.X - 10)
		foot = math.min(foot, column.AbsolutePosition.Y + column.AbsoluteSize.Y)
	end
	return edge, foot
end

local function fit()
	local camera = workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	if view.X < 1 or view.Y < 1 then
		return
	end
	-- the game's canvas scale (Screens: min of 1280 / 720), grown on a phone like the HUD's buttons
	-- the game's page scale (Screens: the smaller of 1280 / 720), on a phone too: there the HUD's own captions are
	-- 9-11 px and a boosted drawer read too big beside them (owner, 2026-11-30)
	local scale = math.min(view.X / 1280, view.Y / 720)
	scale = math.min(scale, view.X * 0.42 / W)
	drawerScale.Scale = scale
	if math.abs(capScale - scale) > 0.001 then
		capScale = scale
		for _, cap in drawer:GetDescendants() do
			local authored = cap:GetAttribute("Authored")
			if cap:IsA("UITextSizeConstraint") and typeof(authored) == "number" then
				cap.MaxTextSize = math.max(6, math.floor(authored * scale + 0.5))
			end
		end
	end
	local top = topBar() + 8
	local edge, foot = room(view)
	maxListH = math.max((foot - top) / scale - CHROME, ROW_H + GAP + SLOT_H)
	shownX = edge - W * scale
	if settled or not isOpen then
		drawer.Position = UDim2.fromOffset(if isOpen then shownX else view.X + 20, top)
	end

	local inset = GuiService.TopbarInset
	local height = math.clamp(inset.Height - 16, 30, 44)
	chip.Size = UDim2.fromOffset(math.floor(height * 2.1), height)
	chip.Position = UDim2.fromOffset(inset.Min.X + 6, inset.Min.Y + inset.Height / 2)
	chip.Visible = inset.Height > 0 and Boot.ready()
end

local function build()
	gui = new("ScreenGui", {
		Name = "PlayerList",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		-- over the HUD (1), its prompt cards (2), HudFx (15) and the guide's pointer (16); under toasts (40) and the
		-- owner's panel (42). A page opening closes it; its foot stays above the guide box (room()).
		DisplayOrder = 17,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, me:WaitForChild("PlayerGui"))

	drawer = new("Frame", {
		Name = "Drawer",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(W, 400),
		Visible = false,
		Active = true,
	}, gui)
	drawerScale = new("UIScale", { Name = "Scale" }, drawer)

	-- the window: face inset by its 4 px ink outline, the game's navy gradient and dot pattern
	face = new("Frame", {
		Name = "Face",
		BackgroundColor3 = C.white,
		Position = UDim2.fromOffset(OUTLINE, OUTLINE),
		Size = UDim2.new(1, -2 * OUTLINE, 1, -2 * OUTLINE),
	}, drawer)
	corner(face, 22)
	new("UIGradient", {
		Name = "Gradient",
		Rotation = -90,
		Color = ColorSequence.new(Color3.fromHex("181B4C"), Color3.fromHex("2C3280")),
	}, face)
	ink(face, OUTLINE)
	pattern(face, "pattern_dots", 0.95, 28, 22)

	-- header band
	local header = new("Frame", {
		Name = "Header",
		BackgroundColor3 = C.white,
		Position = UDim2.fromOffset(M, HEAD_Y),
		Size = UDim2.fromOffset(CW, HEAD_H),
		ClipsDescendants = true,
	}, face)
	corner(header, 16)
	new("UIGradient", {
		Name = "Gradient",
		Rotation = -90,
		Color = ColorSequence.new(Color3.fromHex("1C7FD6"), Color3.fromHex("5CC8FF")),
	}, header)
	pattern(header, "pattern_stripes", 0.9, 64, 16)
	local sheen = new("Frame", {
		Name = "Sheen",
		BackgroundColor3 = C.white,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, header)
	sheen:SetAttribute("Layer", true)
	corner(sheen, 16)
	new("UIGradient", {
		Rotation = -24,
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.25, 1),
			NumberSequenceKeypoint.new(0.3, 0.76),
			NumberSequenceKeypoint.new(0.35, 1),
			NumberSequenceKeypoint.new(0.4, 0.76),
			NumberSequenceKeypoint.new(0.5, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, sheen)
	icon(header, "IconSquadBig", 40, { Position = UDim2.fromOffset(10, 8) })
	local title = label(header, "PLAYERS", 28, {
		Name = "Title",
		Position = UDim2.fromOffset(58, 6),
		Size = UDim2.fromOffset(150, 44),
	}, true)
	new("UIGradient", {
		Name = "TextGradient",
		Rotation = 90,
		Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromHex("FFE9A8")),
	}, title)
	-- the count chip (players / room), left of the close button
	local countCell = new("Frame", {
		Name = "CountCell",
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -(10 + 44 + 8 + 96), 0, 10),
		Size = UDim2.fromOffset(96, 36),
	}, header)
	local countFace = new("Frame", {
		Name = "Count",
		BackgroundColor3 = C.slate,
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
	}, countCell)
	corner(countFace, 16)
	fade(countFace)
	ink(countFace, 2)
	bevel(countFace, 2, C.white, -2, 0.3, 0.55)
	icon(countFace, "IconSquad", 20, { Position = UDim2.new(0, 8, 0.5, -10) })
	countText = label(countFace, "1/5", 16, {
		Name = "Text",
		Position = UDim2.fromOffset(32, 0),
		Size = UDim2.new(1, -40, 1, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
	}, true)
	-- close
	local closeCell, closeFace = button(header, "Close", C.danger, 19)
	closeCell.Position = UDim2.new(1, -(10 + 44), 0, 6)
	closeCell.Size = UDim2.fromOffset(44, 47)
	icon(closeFace, "IconClose", 20, { Position = UDim2.new(0.5, -10, 0.5, -10) })
	press(closeCell, function()
		PlayerListController:Close()
	end)

	-- RANK BY tabs: four chip buttons on one row
	local tabRow = new("Frame", {
		Name = "Tabs",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(M, TABS_Y),
		Size = UDim2.fromOffset(CW, TABS_H),
	}, face)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, tabRow)
	for i, sort in SORTS do
		local tabCell = new("TextButton", {
			Name = "Tab_" .. sort.key,
			LayoutOrder = i,
			AutoButtonColor = false,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1 / #SORTS, -6, 1, 0),
		}, tabRow)
		local tabFace = new("Frame", {
			Name = "Face",
			BackgroundColor3 = C.idle,
			Position = UDim2.fromOffset(2, 2),
			Size = UDim2.new(1, -4, 1, -4),
		}, tabCell)
		corner(tabFace, 12)
		gloss(tabFace)
		ink(tabFace, 2)
		local tabBevel = bevel(tabFace, 2, C.white, -2, 0.3, 0.55)
		local tabLabel = label(tabFace, sort.title, 14, {
			Name = "Caption",
			Position = UDim2.fromOffset(8, 0),
			Size = UDim2.new(1, -16, 1, 0),
			TextXAlignment = Enum.TextXAlignment.Center,
		}, true)
		tabs[i] = { cell = tabCell, face = tabFace, label = tabLabel, bevel = tabBevel }
		press(tabCell, function()
			if sortIndex ~= i then
				sortIndex = i
				paintTabs(false)
				refresh()
			end
		end)
	end

	-- the list
	list = new("ScrollingFrame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(M, LIST_Y),
		Size = UDim2.fromOffset(CW, 300),
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = C.soft,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		CanvasSize = UDim2.new(),
		ClipsDescendants = true,
	}, face)

	-- the top-bar chip (touch, gamepad, or anyone who does not know Tab)
	local chipGui = new("ScreenGui", {
		Name = "PlayerListChip",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 6,
	}, me:WaitForChild("PlayerGui"))
	chip = new("TextButton", {
		Name = "PlayersChip",
		AutoButtonColor = false,
		Text = "",
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Visible = false,
	}, chipGui)
	corner(chip, 22)
	icon(chip, "IconSquad", 22, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromScale(0.62, 0.62),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
	})
	chipText = label(chip, "1/5", 18, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -10, 0.5, 0),
		Size = UDim2.fromScale(0.5, 0.8),
		TextXAlignment = Enum.TextXAlignment.Right,
	}, true)
	chip.Activated:Connect(function()
		PlayerListController:Toggle()
	end)

	paintTabs(true)
end

-- ---------------------------------------------------------------- open / close

function PlayerListController:Open()
	if isOpen or not gui or not Boot.ready() then
		return
	end
	isOpen = true
	refresh()
	fit()
	local camera = workspace.CurrentCamera
	local viewX = if camera then camera.ViewportSize.X else 1280
	local y = drawer.Position.Y.Offset
	drawer.Position = UDim2.fromOffset(viewX + 20, y)
	drawer.Visible = true
	settled = false
	local slide = TweenService:Create(drawer, SLIDE_IN, { Position = UDim2.fromOffset(shownX, y) })
	slide.Completed:Connect(function()
		settled = isOpen
	end)
	slide:Play()
	pcall(function()
		Sound:Play("ui_open")
	end)
end

function PlayerListController:Close()
	if not isOpen then
		return
	end
	isOpen = false
	settled = false
	pcall(function()
		Sound:Play("ui_close")
	end)
	local camera = workspace.CurrentCamera
	local viewX = if camera then camera.ViewportSize.X else 1280
	local slide = TweenService:Create(drawer, SLIDE_OUT, {
		Position = UDim2.fromOffset(viewX + 20, drawer.Position.Y.Offset),
	})
	slide:Play()
	slide.Completed:Connect(function()
		if not isOpen then
			drawer.Visible = false
		end
	end)
end

function PlayerListController:Toggle()
	if isOpen then
		self:Close()
	else
		self:Open()
	end
end

function PlayerListController:IsOpen(): boolean
	return isOpen
end

function PlayerListController:KnitStart()
	state = Knit.GetController("StateController")
	local ok, err = pcall(build)
	if not ok then
		warn(`[PlayerListController] build failed inert: {err}`)
		return
	end
	local function relayout()
		local okFit, errFit = pcall(fit)
		if not okFit then
			warn(`[PlayerListController] fit failed inert: {errFit}`)
		end
	end
	relayout()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(relayout)
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(relayout)

	Players.PlayerRemoving:Connect(function(player: Player)
		local row = rows[player]
		if row then
			rows[player] = nil
			row.cell:Destroy()
		end
		if expanded == player then
			expanded = nil
		end
		refresh()
	end)
	Players.PlayerAdded:Connect(function()
		refresh()
	end)

	-- a page open when Tab is pressed takes the press (Screens closes it): never open the list on that press
	Screens.Closed:Connect(function()
		lastPageClose = os.clock()
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.KeyCode == Enum.KeyCode.Tab then
			if processed or UserInputService:GetFocusedTextBox() then
				return
			end
			if isOpen then
				PlayerListController:Close()
			elseif Screens.current() == nil and os.clock() - lastPageClose > 0.15 then
				PlayerListController:Open()
			end
		elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
			PlayerListController:Close()
		end
	end)
	Screens.Opened:Connect(function()
		PlayerListController:Close()
	end)

	-- Studio only: a test hook (simulator taps land off target): Fire("open" | "close" | "sort", i | "pick", userId)
	if RunService:IsStudio() then
		local hook = Instance.new("BindableEvent")
		hook.Name = "PlayerListTest"
		hook.Parent = me
		hook.Event:Connect(function(what: string, arg: any)
			if what == "open" then
				PlayerListController:Open()
			elseif what == "close" then
				PlayerListController:Close()
			elseif what == "sort" and SORTS[arg] then
				sortIndex = arg
				paintTabs(false)
				refresh()
			elseif what == "pick" then
				local target = Players:GetPlayerByUserId(arg)
				if target then
					pick(target)
				end
			end
		end)
	end

	-- live: twice a second while open (and the right edge again, in case the HUD moved); once a second closed
	local clock = 0
	RunService.RenderStepped:Connect(function(dt: number)
		clock += dt
		if clock < (if isOpen then 0.5 else 1) then
			return
		end
		clock = 0
		if isOpen then
			relayout()
		end
		chip.Visible = GuiService.TopbarInset.Height > 0 and Boot.ready()
		local okRefresh, errRefresh = pcall(refresh)
		if not okRefresh then
			warn(`[PlayerListController] refresh failed inert: {errRefresh}`)
		end
	end)
	refresh()
end

return PlayerListController
