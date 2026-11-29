--!strict
-- LeaderboardService - three global boards: most Yen earned, most heroes
-- caught, rarest catch.
--
-- OrderedDataStores only hold whole numbers up to 2^63, and Yen goes far past
-- that, so Yen and "1 in N" are stored as log10 x 1e6. Order is preserved and
-- the real number is recovered for display.
--
-- A board that cannot be read (Studio without API access, a DataStore
-- hiccup) keeps its last text. It never errors into gameplay.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Guard = require(script.Parent.Parent.Logic.Guard)

local TOP = 10
-- Studio sessions write to their own boards. Measured 2026-11-14: a test grant
-- of a trillion Yen in Studio went straight onto the live-named board.
local SUFFIX = if RunService:IsStudio() then "_Dev" else ""

local function encode(n: number): number
	return math.floor(math.log10(math.max(n, 0) + 1) * 1e6)
end

local function decode(v: number): number
	return 10 ^ (v / 1e6) - 1
end

type Board = {
	key: string,
	anchor: string,
	title: string,
	store: string,
	value: (any) -> number,
	show: (number) -> string,
}

local BOARDS: { Board } = {
	{
		key = "yen",
		anchor = "BoardYen",
		title = "TOP YEN EARNED",
		store = "LB_Yen_v1",
		value = function(profile: any): number
			return encode(profile.yenLifetime)
		end,
		show = function(v: number): string
			return Format.short(decode(v)) .. " yen"
		end,
	},
	{
		key = "caught",
		anchor = "BoardCaught",
		title = "MOST HEROES CAUGHT",
		store = "LB_Caught_v1",
		value = function(profile: any): number
			return profile.stats.caught
		end,
		show = function(v: number): string
			return Format.comma(v)
		end,
	},
	{
		key = "rarest",
		anchor = "BoardRarest",
		title = "RAREST CATCH",
		store = "LB_Rarest_v2",
		value = function(profile: any): number
			return encode(profile.stats.rarestOneIn)
		end,
		show = function(v: number): string
			return Format.oneIn(decode(v))
		end,
	},
}

-- THE #1 STATUES (design/plan/15-hub-districts-v2.md, 4.3; owner's decision D3): each board's current first place
-- stands on that board's roof as their own avatar (anchored, no scripts), on the plinth the district builder put
-- there. The anchor's attribute StatueOffset (in the anchor's own axes) says where the feet go; the statue faces
-- the way the board does. Rebuilt only when the first place changes; every step is in pcall, and a board with no
-- first place (or an avatar that cannot be built) stands the gold trophy instead (StoreAssets.HubDistricts.Trophy).
local STATUE_SCALE = 1.3
local STATUE_PLATE_DISTANCE = 120

type Statue = { userId: number, model: Model? }

local LeaderboardService = Knit.CreateService({
	Name = "LeaderboardService",
	_names = {} :: { [number]: string },
	_cache = {} :: { [string]: any },
	_statues = {} :: { [string]: Statue },
})

function LeaderboardService:KnitInit()
	self._remote = Net.server("Leaderboards")
	self._clientReady = Net.server("ClientReady")
end

function LeaderboardService:_name(userId: number): string
	local known = self._names[userId]
	if known then
		return known
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok then name else "Player"
	self._names[userId] = result
	return result
end

function LeaderboardService:_write()
	for player, profile in self._data:All() do
		for _, board in BOARDS do
			local value = board.value(profile)
			if value > 0 then
				pcall(function()
					local store = DataStoreService:GetOrderedDataStore(board.store .. SUFFIX)
					store:SetAsync(tostring(player.UserId), value)
				end)
			end
		end
	end
end

function LeaderboardService:_read()
	for _, board in BOARDS do
		local ok, rows = pcall(function()
			local store = DataStoreService:GetOrderedDataStore(board.store .. SUFFIX)
			local page = store:GetSortedAsync(false, TOP):GetCurrentPage()
			local list = {}
			for rank, entry in page do
				local userId = tonumber(entry.key) or 0
				table.insert(list, {
					rank = rank,
					userId = userId,
					name = self:_name(userId),
					text = board.show(entry.value),
				})
			end
			return list
		end)
		if ok then
			self._cache[board.key] = { title = board.title, rows = rows }
			self:_paint(board, rows)
			self:_statue(board, rows[1])
		end
	end
	self._remote:FireAllClients(self._cache)
end

-- the first place's avatar, or the trophy; nil when neither can be made
local function statueModel(userId: number, name: string): (Model?, boolean)
	if userId > 0 then
		local ok, built = pcall(function(): Model
			local description = Players:GetHumanoidDescriptionFromUserId(userId)
			return Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
		end)
		if ok and built then
			built.Name = name
			return built, true
		end
	end
	local folder = ServerStorage:FindFirstChild("StoreAssets")
	folder = folder and folder:FindFirstChild("HubDistricts")
	local trophy = folder and folder:FindFirstChild("Trophy")
	if trophy and trophy:IsA("Model") then
		local copy = trophy:Clone()
		copy.Name = name
		return copy, false
	end
	return nil, false
end

--- Stand the first place (or the trophy) on `board`'s roof. Called whenever the board is read; it rebuilds only
--- when the first place changed. Never errors into the board loop.
function LeaderboardService:_statue(board: Board, first: any?)
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	local anchor = hub and hub:FindFirstChild(board.anchor)
	local offset = anchor and anchor:GetAttribute("StatueOffset")
	if not anchor or not anchor:IsA("BasePart") or typeof(offset) ~= "Vector3" then
		return -- this map has no plinth for it
	end
	local userId = if first and typeof(first.userId) == "number" then first.userId else 0
	local known = self._statues[board.key]
	if known and known.userId == userId and known.model and known.model.Parent then
		return
	end
	self._statues[board.key] = { userId = userId, model = if known then known.model else nil }
	task.spawn(function()
		local ok, err = pcall(function()
			local model, isAvatar = statueModel(userId, "Statue_" .. board.key)
			if not model then
				return
			end
			-- an avatar keeps only its root anchored: a fresh avatar's head and accessories are placed by their
			-- joints, and anchoring them before that froze the head 60 studs from the body (play check, 2026-11-28)
			for _, d in model:GetDescendants() do
				if d:IsA("LuaSourceContainer") then
					d:Destroy()
				elseif d:IsA("BasePart") then
					d.Anchored = not isAvatar or d.Name == "HumanoidRootPart"
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
				elseif d:IsA("Humanoid") then
					d.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
					d.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
					d.BreakJointsOnDeath = false
				end
			end
			if isAvatar then
				model:ScaleTo(STATUE_SCALE)
			end
			-- facing the way the board faces, then (in the world, its joints solved) feet on the plinth
			local spot = anchor.CFrame:PointToWorldSpace(offset)
			model:PivotTo(CFrame.lookAt(spot, spot + anchor.CFrame.LookVector))
			if isAvatar then
				-- the name over the statue: "#1 <name>"
				local plate = Instance.new("BillboardGui")
				plate.Name = "NamePlate"
				plate.Size = UDim2.fromOffset(220, 36)
				plate.StudsOffsetWorldSpace = Vector3.new(0, 3.2 * STATUE_SCALE + 1.2, 0) -- over the head (root mid-body)
				plate.MaxDistance = STATUE_PLATE_DISTANCE
				plate.AlwaysOnTop = false
				plate.LightInfluence = 0
				local label = Instance.new("TextLabel")
				label.Size = UDim2.fromScale(1, 1)
				label.BackgroundTransparency = 1
				label.Font = Enum.Font.FredokaOne
				label.TextScaled = true
				label.TextColor3 = Color3.fromHex("FFD45C")
				label.TextStrokeColor3 = Color3.fromHex("0D0F2B")
				label.TextStrokeTransparency = 0
				label.Text = `#1 {if first then tostring(first.name) else ""}`
				label.Parent = plate
				plate.Adornee = model.PrimaryPart
				plate.Parent = model
			end
			-- always streamed in, so never drawn as a low-detail stand-in (a game script may not set LevelOfDetail:
			-- it needs plugin rights, measured in play 2026-11-28)
			model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			-- the board may have moved on while the avatar loaded: keep only the newest
			local current = self._statues[board.key]
			if not current or current.userId ~= userId then
				model:Destroy()
				return
			end
			if current.model and current.model ~= model then
				current.model:Destroy()
			end
			current.model = model
			model.Parent = hub
			-- the lowest point (the feet, once the joints have placed them; the trophy's base) onto the plinth
			task.wait()
			local lowest = math.huge
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 1 then
					local cf, half = d.CFrame, d.Size / 2
					local reach = math.abs(cf.XVector.Y) * half.X
						+ math.abs(cf.YVector.Y) * half.Y
						+ math.abs(cf.ZVector.Y) * half.Z
					lowest = math.min(lowest, cf.Position.Y - reach)
				end
			end
			if lowest < math.huge then
				model:PivotTo(model:GetPivot() + Vector3.new(0, spot.Y - lowest, 0))
			end
		end)
		if not ok then
			warn(`[LeaderboardService] statue for {board.key} failed inert: {err}`)
		end
	end)
end

function LeaderboardService:_paint(board: Board, rows: { any })
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	local anchor = hub and hub:FindFirstChild(board.anchor)
	local gui = anchor and anchor:FindFirstChild("Board")
	local label = gui and gui:FindFirstChild("Text")
	if not label or not label:IsA("TextLabel") then
		return
	end
	local lines = { board.title, "" }
	for _, row in rows do
		table.insert(lines, `{row.rank}. {row.name}   {row.text}`)
	end
	if #rows == 0 then
		table.insert(lines, "Be the first!")
	end
	label.Text = table.concat(lines, "\n")
end

function LeaderboardService:KnitStart()
	self._data = Knit.GetService("DataService")
	for _, board in BOARDS do
		self:_paint(board, {})
		self:_statue(board, nil) -- the trophy, until the board has a first place
	end
	self._clientReady.OnServerEvent:Connect(function(player: Player)
		if not Guard.allow(player, "Boards", 0.2, 2) then
			return
		end
		if next(self._cache) ~= nil then
			self._remote:FireClient(player, self._cache)
		end
	end)

	task.spawn(function()
		task.wait(5)
		-- asked here, not in KnitStart: DataService decides whether this is a
		-- memory-only session during its own start
		if self._data:IsMock() then
			return -- no DataStore in this session
		end
		while true do
			self:_write()
			self:_read()
			task.wait(Config.Server.LeaderboardSeconds)
		end
	end)
end

return LeaderboardService
