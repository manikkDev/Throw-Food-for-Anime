--!strict
-- HubAmbienceController - the small movements of the hub's districts (design/plan/15-hub-districts-v2.md, 3.4):
-- client-side only, and only near the player.
--
--   * the summon altar's three magatama circle its mirror (Map.Hub.Sanctuary.Altar.Magatama1..3: attributes Orbit
--     = the world centre, OrbitRadius, OrbitPhase, written by tools/studio/hub/district_sanctuary.luau)
--   * the six featured heroes beside the shrine play their own idle (HeroController:Animate, the same clip as on
--     a pedestal) while the player is near, and stop when they leave
--   * the floor seal under the altar flares when the local player buys a summon (the "Purchased" event)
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

local NEAR = 140 -- studs from the player at which the shrine moves
local ORBIT_SPEED = 0.35 -- radians a second
local SPIN_SPEED = 0.9
local RESCAN_SECONDS = 2
local SUMMON_KINDS = { summon = true, character = true }

type Orbiter = { model: Model, centre: Vector3, radius: number, phase: number }

local HubAmbienceController = Knit.CreateController({
	Name = "HubAmbienceController",
	_orbit = {} :: { Orbiter },
	_seal = nil :: BasePart?,
	_heroes = {} :: { [Model]: AnimationTrack? },
})

local function sanctuary(): Instance?
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	return hub and hub:FindFirstChild("Sanctuary")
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

function HubAmbienceController:_step()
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
