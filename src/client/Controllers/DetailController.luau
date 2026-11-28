--!strict
-- DetailController - what the Settings "Low detail" switch does to the WORLD on this client, and the automatic
-- switch for a device that lags (design/plan/17-performance-pass.md).
--
-- Low detail already thins the auras and effects (Fx/Vfx, Fx/VfxKit) and pulls the heroes' view distance in with
-- their idles off (HeroController). This adds the world-level savings, on this client only, all undone when the
-- switch goes off (measured at the bases in Studio at quality 21, plan 17):
--   * shadows off (Lighting.GlobalShadows): -259 draw calls, -600k triangles
--   * the sun rays and the bloom off (two full-screen passes; the colour grade and the atmosphere stay)
--   * every map particle emitter at half its rate (embers, mist, sparkles), so none disappears
--
-- AUTO: a device that stays under AUTO_FPS for two windows in a row (AUTO_WINDOW seconds each, its window in
-- focus, after AUTO_GRACE seconds in the game) gets Low detail switched on ONCE, with a toast. settings.autoLow
-- remembers that, so a player who switches it off again in Settings keeps it off. Studio never switches by itself
-- (an unfocused Studio window runs at 15 fps): workspace attribute TFAAutoLowTest = grace seconds tests it there.
--
-- Nothing here can error into gameplay: every step is pcalled and fails inert.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)

local EMITTER_SHARE = 0.5 -- a map emitter's rate in low detail
local AUTO_FPS = 25 -- under a 30 fps cap, so a phone held at 30 by its own settings is not caught
local AUTO_WINDOW = 20 -- seconds per measured window
local AUTO_GRACE = 45 -- seconds after joining before measuring (assets still loading)
local AUTO_TEXT = "Low detail on for smoother play (Settings)"

local DetailController = Knit.CreateController({
	Name = "DetailController",
	_low = false,
	_shadows = nil :: boolean?,
	_effects = {} :: { PostEffect },
	_hook = nil :: RBXScriptConnection?,
})

local function thin(emitter: ParticleEmitter)
	if emitter:GetAttribute("FullRate") == nil then
		emitter:SetAttribute("FullRate", emitter.Rate)
		emitter.Rate = emitter.Rate * EMITTER_SHARE
	end
end

local function unthin(emitter: ParticleEmitter)
	local full = emitter:GetAttribute("FullRate")
	if typeof(full) == "number" then
		emitter.Rate = full
		emitter:SetAttribute("FullRate", nil)
	end
end

--- Switch the world's low detail on or off (idempotent).
function DetailController:Apply(on: boolean)
	if on == self._low then
		return
	end
	self._low = on
	if on then
		self._shadows = Lighting.GlobalShadows
		Lighting.GlobalShadows = false
		self._effects = {}
		for _, effect in Lighting:GetChildren() do
			if (effect:IsA("BloomEffect") or effect:IsA("SunRaysEffect")) and effect.Enabled then
				effect.Enabled = false
				table.insert(self._effects, effect)
			end
		end
	else
		Lighting.GlobalShadows = if self._shadows ~= nil then self._shadows else true
		-- only what this switch turned off comes back
		for _, effect in self._effects do
			if effect.Parent then
				effect.Enabled = true
			end
		end
		self._effects = {}
	end
	if self._hook then
		self._hook:Disconnect()
		self._hook = nil
	end
	local map = workspace:FindFirstChild("Map")
	if map then
		for _, d in map:GetDescendants() do
			if d:IsA("ParticleEmitter") then
				if on then
					thin(d)
				else
					unthin(d)
				end
			end
		end
		if on then
			-- the map streams in and out: an emitter that arrives later is thinned too
			self._hook = map.DescendantAdded:Connect(function(d: Instance)
				if d:IsA("ParticleEmitter") then
					thin(d)
				end
			end)
		end
	end
end

--- True while low detail is on.
function DetailController:IsLow(): boolean
	return self._low
end

function DetailController:_autoOn()
	local state = self._state.State
	local settings = if state then state.settings else nil
	if not settings or settings.lowDetail == true or settings.autoLow == true then
		return
	end
	local remote = Net.client("SettingSet")
	if not remote then
		return
	end
	remote:FireServer("autoLow", true)
	remote:FireServer("lowDetail", true)
	self:Apply(true) -- at once; the next snapshot confirms it
	local hud = self._hud :: any
	if hud and hud.Toast then
		hud:Toast(AUTO_TEXT, "info")
	end
end

-- the frame-rate watch behind AUTO (a few additions per frame; it stops for good once it has decided)
function DetailController:_watch()
	local test = workspace:GetAttribute("TFAAutoLowTest")
	if RunService:IsStudio() and typeof(test) ~= "number" then
		return
	end
	local grace = if typeof(test) == "number" then test else AUTO_GRACE
	local focused = true
	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		UserInputService.WindowFocusReleased:Connect(function()
			focused = false
		end)
	)
	table.insert(
		connections,
		UserInputService.WindowFocused:Connect(function()
			focused = true
		end)
	)
	local started = os.clock()
	local frames, elapsed, slow = 0, 0, 0
	local function stop()
		for _, connection in connections do
			connection:Disconnect()
		end
	end
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			local state = self._state.State
			local settings = if state then state.settings else nil
			if settings and (settings.lowDetail == true or settings.autoLow == true) then
				-- already low, or decided before: nothing left to watch
				stop()
				return
			end
			if os.clock() - started < grace or not focused then
				frames, elapsed = 0, 0
				return
			end
			frames += 1
			elapsed += dt
			if elapsed >= AUTO_WINDOW then
				local fps = frames / elapsed
				frames, elapsed = 0, 0
				slow = if fps < AUTO_FPS then slow + 1 else 0
				if slow >= 2 then
					stop()
					task.spawn(function()
						local ok, err = pcall(self._autoOn, self)
						if not ok then
							warn(`[DetailController] auto low detail failed inert: {err}`)
						end
					end)
				end
			end
		end)
	)
end

function DetailController:KnitStart()
	self._state = Knit.GetController("StateController")
	self._hud = Knit.GetController("HudController")
	self._state:Observe(function(snapshot: any)
		local ok, err = pcall(function()
			self:Apply(snapshot.settings ~= nil and snapshot.settings.lowDetail == true)
		end)
		if not ok then
			warn(`[DetailController] low detail failed inert: {err}`)
		end
	end)
	task.spawn(function()
		local ok, err = pcall(self._watch, self)
		if not ok then
			warn(`[DetailController] frame watch failed inert: {err}`)
		end
	end)
end

return DetailController
