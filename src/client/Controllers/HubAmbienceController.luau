--!strict
-- HubAmbienceController - the small movements of the hub's districts (design/plan/15-hub-districts-v2.md, 3.4):
-- client-side only, and only near the player.
--
--   * the summon altar's three magatama circle its mirror (Map.Hub.Sanctuary.Altar.Magatama1..3: attributes Orbit
--     = the world centre, OrbitRadius, OrbitPhase, written by tools/studio/hub/district_sanctuary.luau)
--   * the six featured heroes beside the shrine play their own idle (HeroController:Animate, the same clip as on
--     a pedestal) while the player is near, and stop when they leave; each wears its own character aura (owner,
--     2026-11-29: "so they look majestic"), the very template a caught hero wears, through Fx/Vfx's aura budget
--     (nearest first, its range and count, the low-detail budget on phones), so the statues never cost more than
--     heroes on a pedestal would
--   * the floor seal under the altar flares when the local player buys a summon (the "Purchased" event)
--   * the Rewards (tools/studio/hub/district_rewards.luau): the sparkle over the coin chest while the daily reward is
--     READY (MenuController:StationStatus()), the garapon drum turns when the player claims a gift, and the ema wall's
--     17 plaques show each zone's picture: dim until the zone's heroes are all found, glowing while its reward waits,
--     a gold tassel once claimed
--
-- Everything is looked for again every couple of seconds (the map streams in and out); nothing here can error
-- into gameplay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Collection = require(ReplicatedStorage.Shared.Core.Collection)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Vfx = require(script.Parent.Parent.Fx.Vfx)

local NEAR = 140 -- studs from the player at which the shrine moves
local ORBIT_SPEED = 0.35 -- radians a second
local SPIN_SPEED = 0.9
local RESCAN_SECONDS = 2
local SUMMON_KINDS = { summon = true, character = true }
local DRUM_TURNS = 2 -- the garapon's turns per claimed gift
local DRUM_SECONDS = 1.6
local MAPS = Lookup.of(Config)
local EMA_DIM = Color3.fromRGB(110, 104, 98) -- a zone not yet complete: its picture in shadow

type Orbiter = { model: Model, centre: Vector3, radius: number, phase: number }

local HubAmbienceController = Knit.CreateController({
	Name = "HubAmbienceController",
	_orbit = {} :: { Orbiter },
	_seal = nil :: BasePart?,
	_heroes = {} :: { [Model]: AnimationTrack? },
	_auras = setmetatable({}, { __mode = "k" }) :: { [Model]: boolean },
	_glows = {} :: { BasePart }, -- the ema plaques whose zone reward waits (they pulse)
	_giftsClaimed = nil :: number?,
	_spinning = false,
})

local function sanctuary(): Instance?
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	return hub and hub:FindFirstChild("Sanctuary")
end

local function rewards(): Instance?
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	local districts = hub and hub:FindFirstChild("Districts")
	return districts and districts:FindFirstChild("Rewards")
end

local function playerPosition(): Vector3?
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

function HubAmbienceController:_scan()
	local root = sanctuary()
	local altar = root and root:FindFirstChild("Altar")
	-- the magatama
	local orbit: { Orbiter } = {}
	if altar then
		for _, child in altar:GetChildren() do
			local centre = child:GetAttribute("Orbit")
			if child:IsA("Model") and typeof(centre) == "Vector3" then
				table.insert(orbit, {
					model = child,
					centre = centre,
					radius = tonumber(child:GetAttribute("OrbitRadius")) or 4,
					phase = tonumber(child:GetAttribute("OrbitPhase")) or 0,
				})
			end
		end
	end
	self._orbit = orbit
	-- the seal
	local seal = altar and altar:FindFirstChild("Seal")
	self._seal = if seal and seal:IsA("BasePart") then seal else nil
	-- the featured heroes: their idle while the player is near
	local here = playerPosition()
	local heroes = root and root:FindFirstChild("FeaturedHeroes")
	local seen: { [Model]: boolean } = {}
	if heroes and here then
		local heroController = Knit.GetController("HeroController")
		for _, stand in heroes:GetChildren() do
			for _, model in stand:GetChildren() do
				if model:IsA("Model") and model.Name:sub(1, 5) == "Char_" then
					seen[model] = true
					if not self._auras[model] then
						-- once per model (a streamed-out copy that comes back is a new model)
						self._auras[model] = true
						local id = model:GetAttribute("HeroId")
						local key = Vfx.heroAuraKey(
							if typeof(id) == "string" then id else model.Name:sub(6)
						)
						if key then
							Vfx.aura(model, {}, model:GetScale(), nil, key)
						end
					end
					local near = (model:GetPivot().Position - here).Magnitude < NEAR
					local track = self._heroes[model]
					if near and not track then
						self._heroes[model] = heroController:Animate(model)
					elseif not near and track then
						track:Stop(0.3)
						self._heroes[model] = nil
					end
				end
			end
		end
	end
	for model, track in self._heroes do
		if not seen[model] then
			if track then
				track:Stop(0)
			end
			self._heroes[model] = nil
		end
	end
end

-- the Rewards: the daily sparkle and the ema plaques, painted from the player's own state
function HubAmbienceController:_paintRewards()
	local root = rewards()
	local state = Knit.GetController("StateController").State
	if not root or not state then
		self._glows = {}
		return
	end
	local status = Knit.GetController("MenuController"):StationStatus()
	local dais = root:FindFirstChild("DailyDais")
	local spark = dais and dais:FindFirstChild("ReadySparkle")
	local emitter = spark and spark:FindFirstChildOfClass("ParticleEmitter")
	if emitter and spark and spark:IsA("BasePart") then
		local here = playerPosition()
		local near = here ~= nil and (spark.Position - here).Magnitude < NEAR
		emitter.Enabled = near and status.daily ~= nil and status.daily.tone == "ready"
	end
	local wall = root:FindFirstChild("EmaWall")
	local plaques = wall and wall:FindFirstChild("Plaques")
	local glows: { BasePart } = {}
	if plaques then
		for _, plaque in plaques:GetChildren() do
			local zoneId = plaque:GetAttribute("ZoneId")
			local characters = if type(zoneId) == "string" then MAPS.zoneCharacters[zoneId] else nil
			local board = plaque:FindFirstChild("Board")
			local face = board and board:FindFirstChild("Face")
			local picture = face and face:FindFirstChild("Picture")
			local glow = plaque:FindFirstChild("Glow")
			local tassel = plaque:FindFirstChild("Tassel")
			if characters and picture and picture:IsA("ImageLabel") then
				local have, total = Collection.zoneProgress(state.index, characters)
				local claimed = state.zonesClaimed[zoneId] == true
				local complete = total > 0 and have >= total
				picture.Image = Icons["ZoneBg_" .. zoneId] or ""
				picture.ImageColor3 = if complete or claimed then Color3.new(1, 1, 1) else EMA_DIM
				if tassel and tassel:IsA("BasePart") then
					tassel.Transparency = if claimed then 0 else 1
				end
				if glow and glow:IsA("BasePart") then
					if complete and not claimed then
						table.insert(glows, glow)
					else
						glow.Transparency = 1
					end
				end
			end
		end
	end
	self._glows = glows
end

-- the garapon turns (the player claimed a gift): DRUM_TURNS about its axle, easing in and out
function HubAmbienceController:_spinDrum()
	local root = rewards()
	local stall = root and root:FindFirstChild("LotteryStall")
	local drum = stall and stall:FindFirstChild("Garapon")
	local axle = drum and drum:GetAttribute("Axle")
	if self._spinning or not drum or not drum:IsA("Model") or typeof(axle) ~= "CFrame" then
		return
	end
	local here = playerPosition()
	if not here or (axle.Position - here).Magnitude > NEAR then
		return
	end
	self._spinning = true
	local rest = axle:ToObjectSpace(drum:GetPivot())
	local started = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local t = math.clamp((os.clock() - started) / DRUM_SECONDS, 0, 1)
		local eased = TweenService:GetValue(t, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
		if drum.Parent then
			drum:PivotTo(axle * CFrame.Angles(eased * DRUM_TURNS * 2 * math.pi, 0, 0) * rest)
		end
		if t >= 1 then
			connection:Disconnect()
			if drum.Parent then
				drum:PivotTo(axle * rest)
			end
			self._spinning = false
		end
	end)
end

-- every state snapshot: a gift claimed since the last one turns the drum
function HubAmbienceController:_onState(state: any)
	local gifts = state and state.gifts
	if not gifts then
		return
	end
	local claimed = 0
	if gifts.day == Collection.dayOf(state.unixNow or os.time()) then
		for _ in gifts.claimed do
			claimed += 1
		end
	end
	local before = self._giftsClaimed
	self._giftsClaimed = claimed
	if before ~= nil and claimed > before then
		self:_spinDrum()
	end
end

function HubAmbienceController:_step()
	-- the waiting zone rewards' plaques pulse
	if #self._glows > 0 then
		local pulse = 0.35 + 0.3 * (0.5 + 0.5 * math.sin(os.clock() * 3))
		for _, glow in self._glows do
			glow.Transparency = pulse
		end
	end
	if #self._orbit == 0 then
		return
	end
	local here = playerPosition()
	if not here or (self._orbit[1].centre - here).Magnitude > NEAR then
		return
	end
	local t = os.clock()
	for _, o in self._orbit do
		if o.model.Parent then
			local a = o.phase * 2 * math.pi + t * ORBIT_SPEED
			local at = o.centre + Vector3.new(math.cos(a) * o.radius, math.sin(a) * o.radius, 0)
			o.model:PivotTo(CFrame.new(at) * CFrame.Angles(0, t * SPIN_SPEED + o.phase * 6, 0))
		end
	end
end

-- the seal brightens, glows and settles back (the local player's own summon)
function HubAmbienceController:_flare()
	local seal = self._seal
	local art = seal and seal:FindFirstChildOfClass("Decal")
	if not seal or not art then
		return
	end
	local gold = art.Color3
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromHex("D8B8FF")
	glow.Range = 16
	glow.Brightness = 0
	glow.Shadows = false
	glow.Parent = seal
	local up = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local down = TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	TweenService:Create(art, up, { Color3 = Color3.fromHex("FFF4C8"), Transparency = 0 }):Play()
	TweenService:Create(glow, up, { Brightness = 4 }):Play()
	task.delay(0.45, function()
		TweenService:Create(art, down, { Color3 = gold, Transparency = 0.08 }):Play()
		local fade = TweenService:Create(glow, down, { Brightness = 0 })
		fade.Completed:Once(function()
			glow:Destroy()
		end)
		fade:Play()
	end)
end

local function isSummon(payload: any): boolean
	if typeof(payload) ~= "table" or payload.kind ~= "product" then
		return false
	end
	for _, product in Config.Monetization.Products do
		if product.Key == payload.key then
			return SUMMON_KINDS[product.Kind] == true
		end
	end
	return false
end

function HubAmbienceController:KnitStart()
	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				self:_scan()
			end)
			if not ok then
				warn(`[HubAmbienceController] scan failed inert: {err}`)
			end
			local painted, why = pcall(function()
				self:_paintRewards()
			end)
			if not painted then
				warn(`[HubAmbienceController] rewards failed inert: {why}`)
				self._glows = {}
			end
			task.wait(RESCAN_SECONDS)
		end
	end)
	RunService.RenderStepped:Connect(function()
		local ok, err = pcall(function()
			self:_step()
		end)
		if not ok then
			warn(`[HubAmbienceController] orbit failed inert: {err}`)
			self._orbit = {}
		end
	end)
	Knit.GetController("StateController"):Observe(function(state: any)
		local ok, err = pcall(function()
			self:_onState(state)
			self:_paintRewards()
		end)
		if not ok then
			warn(`[HubAmbienceController] state failed inert: {err}`)
		end
	end)
	task.spawn(function()
		local purchased = Net.client("Purchased")
		if purchased then
			purchased.OnClientEvent:Connect(function(payload: any)
				if isSummon(payload) then
					pcall(function()
						self:_flare()
					end)
				end
			end)
		end
	end)
end

return HubAmbienceController
