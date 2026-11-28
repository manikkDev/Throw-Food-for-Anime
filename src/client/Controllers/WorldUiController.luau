--!strict
-- WorldUiController - the authored signs that live in the world: the three
-- leaderboards in the hub and the slot sign on the player's own plot.
--
-- The map's anchors are found by name (Workspace.Map.Hub.Board<X>,
-- Workspace.Map.Plots.Plot<i>.SlotSign); the guis are this client's own
-- clones, adorned to those parts. The plain text the server's blockout writes
-- on the same parts is switched off locally, on this client only. An anchor
-- that is missing (or replaced when the map is rebuilt) is looked for again
-- every couple of seconds: nothing here can error into gameplay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local Screens = require(script.Parent.Parent.Ui.Screens)

local ROWS = 10 -- Row1..10 ship in the Leaderboard tree
local RESCAN_SECONDS = 2

-- board key (as the server sends it) -> its anchor part in the hub, its title
-- each board's own look: header colour, icon and subtitle (the v4 board ships gold + crown)
local BOARDS: { [string]: { anchor: string, title: string, colour: string, icon: string, sub: string } } =
	{
		yen = {
			anchor = "BoardYen",
			title = "MOST YEN",
			colour = "FFB13D",
			icon = "IconYenBig",
			sub = "Yen earned",
		},
		caught = {
			anchor = "BoardCaught",
			title = "MOST CAUGHT",
			colour = "38BDF8",
			icon = "IconSquadBig",
			sub = "Heroes caught",
		},
		rarest = {
			anchor = "BoardRarest",
			title = "RAREST CATCH",
			colour = "A855F7",
			icon = "IconCrownBig",
			sub = "Rarest hero caught",
		},
	}
-- the slot sign's pill: what it says decides its colour
local PILL_GREEN = Color3.fromHex("1FB46A")
local PILL_RED = Color3.fromHex("D93A48")
local PILL_GREY = Color3.fromHex("5B6390")
local PILL_GOLD = Color3.fromHex("F5A524")

local SIGN_FACES = { Enum.NormalId.Front, Enum.NormalId.Back }

type Mount = { part: BasePart, guis: { SurfaceGui } }

local WorldUiController = Knit.CreateController({
	Name = "WorldUiController",
	_state = nil :: any,
	_boards = {} :: { [string]: Mount },
	_sign = nil :: Mount?,
	_badges = {} :: { [number]: { gui: BillboardGui, at: Attachment, owner: number } },
})

-- Put a clone of a SurfaceGui tree on one face of a part, keeping the tree's
-- proportions when the face has another shape (the content stays centred).
local function mount(part: BasePart, tree: string, face: Enum.NormalId): SurfaceGui?
	local gui = Screens.world(tree)
	if not gui or not gui:IsA("SurfaceGui") then
		return nil
	end
	local size = part.Size
	local width = if face == Enum.NormalId.Left or face == Enum.NormalId.Right
		then size.Z
		else size.X
	local height = if face == Enum.NormalId.Top or face == Enum.NormalId.Bottom
		then size.Z
		else size.Y
	local canvas = gui.CanvasSize
	if width > 0 and height > 0 then
		local wide = canvas.Y * width / height
		gui.CanvasSize = if wide >= canvas.X
			then Vector2.new(wide, canvas.Y)
			else Vector2.new(canvas.X, canvas.X * height / width)
	end
	gui.Face = face
	gui.Adornee = part
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

local function unmount(made: Mount?)
	if made then
		for _, gui in made.guis do
			gui:Destroy()
		end
	end
end

local function anchor(...: string): BasePart?
	local node: Instance? = workspace
	for _, name in { ... } do
		node = node and node:FindFirstChild(name)
	end
	return if node and node:IsA("BasePart") then node else nil
end

function WorldUiController:_paintBoard(key: string)
	local made = self._boards[key]
	if not made then
		return
	end
	local boards = self._state.Boards
	local data = if boards then boards[key] else nil
	local rows = if data and data.rows then data.rows else {}
	local look = BOARDS[key]
	for _, gui in made.guis do
		if not gui:GetAttribute("Painted") then
			gui:SetAttribute("Painted", true)
			pcall(function()
				Screens.tint(Screens.frame(gui, "BoardHeader"), Color3.fromHex(look.colour))
				Screens.setIcon(Screens.image(gui, "BoardIcon"), look.icon)
				Screens.label(gui, "BoardSub").Text = look.sub
			end)
		end
		Screens.label(gui, "BoardTitle").Text = if data and data.title
			then tostring(data.title)
			else BOARDS[key].title
		for index = 1, ROWS do
			local row = Screens.frame(gui, "Row" .. index)
			local entry = rows[index]
			row.Visible = entry ~= nil
			Screens.label(row, "RankText").Text = if entry then tostring(entry.rank) else ""
			Screens.label(row, "PlayerName").Text = if entry then tostring(entry.name) else ""
			Screens.label(row, "Score").Text = if entry then tostring(entry.text) else ""
			-- IconKey=PlayerHeadshot: the player's own thumbnail, not an icon
			Screens.image(row, "Avatar").Image = if entry and entry.userId
				then `rbxthumb://type=AvatarHeadShot&id={entry.userId}&w=48&h=48`
				else ""
		end
	end
end

function WorldUiController:_paintSign()
	local made = self._sign
	local state = self._state.State
	if not made or not state then
		return
	end
	local bonus = state.bonusSlots or 0
	local cost = Progress.nextSlotCost(Config, state.slots, bonus)
	-- the next slot opens with a zone: until then the sign names the zone, not a price
	local lock = Progress.lock(
		{ Zone = Progress.nextSlotZone(Config, state.slots, bonus) },
		state.bestZone or 1,
		state.rebirth or 0
	)
	-- UI v5.8 (owner: "simple, readable"): the slot to buy, its price, one pill that says what to do
	for _, gui in made.guis do
		Screens.label(gui, "FromTo").Text = if not cost
			then "ALL SLOTS OPEN"
			else `NEW SLOT {state.slots + 1}`
		Screens.label(gui, "Price").Text = if cost then Format.short(cost) else "MAX"
		local pill = Screens.frame(gui, "BuyPill")
		local prompt = Screens.label(gui, "BuyPrompt")
		if not cost then
			prompt.Text = "MAX SLOTS"
			Screens.tint(pill, PILL_GOLD)
		elseif lock and lock.zone then
			prompt.Text = `OPENS AT ZONE {lock.zone}`
			Screens.tint(pill, PILL_GREY)
		elseif state.yen >= cost then
			prompt.Text = "PRESS E TO BUY"
			Screens.tint(pill, PILL_GREEN)
		else
			prompt.Text = `NEED {Format.short(cost - state.yen)}`
			Screens.tint(pill, PILL_RED)
		end
	end
end

-- THE PLOT BADGE (owner, 2026-11-28, after the reference): over every owned plot, the owner's avatar in
-- a gold ring, their name and what the plot earns a second. A BillboardGui on an Attachment in the
-- Terrain over the middle of the plot's pedestals (made here, this client's only).
local BADGE_HEIGHT = 30 -- studs over the pedestals' tops: above the heroes' nameplates

local function plotCentre(index: number): Vector3?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild("Plot" .. index)
	local pedestals = plot and plot:FindFirstChild("Pedestals")
	if not pedestals then
		return nil
	end
	local sum, count, top = Vector3.zero, 0, -math.huge
	for _, pedestal in pedestals:GetChildren() do
		if pedestal:IsA("BasePart") then
			sum += pedestal.Position
			count += 1
			top = math.max(top, pedestal.Position.Y + pedestal.Size.Y / 2)
		end
	end
	if count == 0 then
		return nil
	end
	local middle = sum / count
	return Vector3.new(middle.X, top + BADGE_HEIGHT, middle.Z)
end

function WorldUiController:_badge(index: number, plot: any?)
	local made = self._badges[index]
	if not plot or not plot.owner then
		if made then
			made.gui:Destroy()
			made.at:Destroy()
			self._badges[index] = nil
		end
		return
	end
	if not made then
		local centre = plotCentre(index)
		local gui = Screens.world("PlotBadge")
		if not centre or not gui or not gui:IsA("BillboardGui") then
			if gui then
				gui:Destroy()
			end
			return
		end
		local at = Instance.new("Attachment")
		at.Name = "PlotBadge" .. index
		at.Parent = workspace.Terrain
		at.WorldPosition = centre
		gui.Adornee = at
		gui.ResetOnSpawn = false
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		local avatar = Screens.image(gui, "Avatar")
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = avatar
		made = { gui = gui, at = at, owner = 0 }
		self._badges[index] = made
	end
	local badge = made :: { gui: BillboardGui, at: Attachment, owner: number }
	if badge.owner ~= plot.owner then
		badge.owner = plot.owner
		-- the headshot comes through the rbxthumb scheme: no web call, a transparent background
		Screens.image(badge.gui, "Avatar").Image =
			`rbxthumb://type=AvatarHeadShot&id={plot.owner}&w=150&h=150`
	end
	Screens.label(badge.gui, "PlayerName").Text = tostring(plot.name or "")
	Screens.label(badge.gui, "YenPerSecond").Text = `+{Format.short(plot.income or 0)}/s`
end

-- find the anchors (again): mount what appeared, drop what went away
function WorldUiController:_scan()
	-- a plot badge whose pedestals had not streamed in yet
	for index, plot in self._state.Plots do
		if plot and plot.owner and not self._badges[index] then
			self:_badge(index, plot)
		end
	end
	for key, board in BOARDS do
		local part = anchor("Map", "Hub", board.anchor)
		local made = self._boards[key]
		if made and made.part ~= part then
			unmount(made)
			self._boards[key] = nil
			made = nil
		end
		if part and not made then
			local old = part:FindFirstChild("Board")
			-- the blockout's own board faces Back; ours goes where it was
			local face = if old and old:IsA("SurfaceGui") then old.Face else Enum.NormalId.Back
			local gui = mount(part, "Leaderboard", face)
			if gui then
				if old and old:IsA("SurfaceGui") then
					old.Enabled = false
				end
				self._boards[key] = { part = part, guis = { gui } }
				self:_paintBoard(key)
			end
		end
	end

	local state = self._state.State
	local part = if state and state.plot
		then anchor("Map", "Plots", "Plot" .. state.plot, "SlotSign")
		else nil
	local sign = self._sign
	if sign and sign.part ~= part then
		unmount(sign)
		self._sign = nil
		sign = nil
	end
	if part and not sign then
		local guis = {}
		for _, face in SIGN_FACES do
			local gui = mount(part, "SlotSign", face)
			if gui then
				table.insert(guis, gui)
			end
		end
		if #guis > 0 then
			local old = part:FindFirstChild("Title")
			-- the map's own title (a billboard on the blockout, a face GUI on the kit sign)
			-- would draw through ours
			if old and (old:IsA("BillboardGui") or old:IsA("SurfaceGui")) then
				old.Enabled = false
			end
			self._sign = { part = part, guis = guis }
			self:_paintSign()
		end
	end
end

function WorldUiController:KnitStart()
	self._state = Knit.GetController("StateController")
	Screens.init()

	self._state.BoardsChanged:Connect(function()
		for key in BOARDS do
			self:_paintBoard(key)
		end
	end)
	self._state:Observe(function()
		self:_paintSign()
	end)
	self._state.Ticked:Connect(function()
		self:_paintSign()
	end)
	self._state:ObservePlots(function(index: number, plot: any?)
		local ok, err = pcall(function()
			self:_badge(index, plot)
		end)
		if not ok then
			warn(`[WorldUiController] plot badge failed inert: {err}`)
		end
	end)

	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				self:_scan()
			end)
			if not ok then
				warn(`[WorldUiController] scan failed inert: {err}`)
			end
			task.wait(RESCAN_SECONDS)
		end
	end)
end

return WorldUiController
