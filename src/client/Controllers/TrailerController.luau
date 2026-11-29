--!strict
-- TrailerController - THE DIRECTOR for the 30-second gameplay video (design/plan/20-gameplay-video.md).
-- TEMPORARY: deleted with plan 20's step 7 (with the two DIRECTOR hooks in ThrowController and
-- TrainingController).
--
-- It never runs for a player: only in Studio, and only while the server has set the workspace attribute
-- TFATrailer (the recording session sets it in play; it is never saved in the place). Roblox wants a GAMEPLAY
-- preview, so the director films the real game: it moves the camera along smooth, repeatable paths, and it
-- starts real throws and real training taps the way a good player would. Every effect, UI and result on screen
-- is the game's own.
--
-- Driven over the MCP from the Client datamodel through the BindableEvent Players.LocalPlayer.TrailerDirector:
--   Fire("clean", true|false)       the clean frame: no TEST panel, test toasts, cursor, Roblox top bar or chat
--   Fire("hud", true|false)         the HUD shown (true) or faded out like the game's own cutscenes (false)
--   Fire("path", keys, seconds, opts?)  a camera move through `keys` = { { pos = Vector3, look = Vector3,
--                                   fov = number? }, ... } over `seconds`, eased in and out (opts.ease =
--                                   "inOut" | "in" | "out" | "linear", opts.hold = seconds held on the last key)
--   Fire("still", pos, look, fov?)  hold the camera at one frame (until "release")
--   Fire("release")                 the camera back to the game
--   Fire("throw", aim?, at?)        a real throw: aim = zone (0 or nil = furthest), released in the PERFECT band
--                                   (or at marker height `at`, 0..1)
--   Fire("train", true|false)       perfect taps on every beat of the training game in play
--   Fire("stage", command, arg)     a TEST-panel command (AdminCommand: nextrarity, zone, hero, fuseset ...)
--   Fire("food", id | "auto")       pin a food (FoodEquip)
-- Its state is the player's attribute TrailerState: "ready", "path", "still", "done".
-- TrailerT0 = the os.clock() a camera move started (for lining recordings up).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)

local player = Players.LocalPlayer
local FLAG = "TFATrailer"
local BIND = "TrailerDirectorCamera"
-- the screens a clean frame hides (the TEST panel, its toasts, Studio's free camera, and the reward cards the
-- staging itself raises: NEW FOOD for every food a test command unlocks)
local CLEAN_HIDE = { "TestPanel", "ToastLayer", "Freecam", "HudFx", "PromptLayer", "Guide" }
local CLEAN_OFFERS = { "LuckBoostCard", "TrainBoostCard" }

type Key = { pos: Vector3, look: Vector3, fov: number? }

local TrailerController = Knit.CreateController({
	Name = "TrailerController",
	_on = false,
	_hidden = {} :: { [string]: boolean },
	_cleanLoop = nil :: RBXScriptConnection?,
	_camType = nil :: Enum.CameraType?,
	_fov = 70,
	_moving = false,
})

local function active(): boolean
	return RunService:IsStudio() and workspace:GetAttribute(FLAG) == true
end

-- centripetal-free (uniform) Catmull-Rom through p1..p2 with p0 / p3 as neighbours
local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5
		* (
			(2 * p1)
			+ (-p0 + p2) * t
			+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
			+ (-p0 + 3 * p1 - 3 * p2 + p3) * t3
		)
end

local EASE: { [string]: (number) -> number } = {
	linear = function(t)
		return t
	end,
	-- a cosine ease: the camera drifts off, glides, and settles
	inOut = function(t)
		return (1 - math.cos(math.pi * t)) / 2
	end,
	["in"] = function(t)
		return 1 - math.cos(math.pi * t / 2)
	end,
	out = function(t)
		return math.sin(math.pi * t / 2)
	end,
}

-- the point along a path of keys at u (0..1), the keys spaced evenly in time
local function along(keys: { Key }, field: string, u: number): Vector3
	local n = #keys
	if n == 1 then
		return (keys[1] :: any)[field]
	end
	local s = math.clamp(u, 0, 1) * (n - 1)
	local i = math.min(math.floor(s), n - 2) + 1 -- segment from key i to i + 1
	local t = s - (i - 1)
	local function at(k: number): Vector3
		return (keys[math.clamp(k, 1, n)] :: any)[field]
	end
	return catmull(at(i - 1), at(i), at(i + 1), at(i + 2), t)
end

local function fovAlong(keys: { Key }, u: number, default: number): number
	local n = #keys
	local s = math.clamp(u, 0, 1) * (n - 1)
	local i = math.min(math.floor(s), n - 2) + 1
	local a = keys[i].fov or default
	local b = keys[math.min(i + 1, n)].fov or a
	local t = s - (i - 1)
	return a + (b - a) * ((1 - math.cos(math.pi * t)) / 2)
end

function TrailerController:_state(text: string)
	player:SetAttribute("TrailerState", text)
end

function TrailerController:_takeCamera()
	local camera = workspace.CurrentCamera
	if not self._camType then
		self._camType = camera.CameraType
		self._fov = camera.FieldOfView
	end
	camera.CameraType = Enum.CameraType.Scriptable
end

function TrailerController:_release()
	pcall(function()
		RunService:UnbindFromRenderStep(BIND)
	end)
	self._moving = false
	local camera = workspace.CurrentCamera
	-- always back to the game's own camera (what was saved may be another cutscene's Scriptable)
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = self._fov
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	self._camType = nil
	local remote = Net.client("AdminCommand")
	if remote then
		remote:FireServer("trailerfocus", false)
	end
	self:_state("ready")
end

--- A camera move through `keys` over `seconds`, set every frame after the camera (no stutter at any frame rate).
function TrailerController:_path(keys: { Key }, seconds: number, opts: any?)
	local o = opts or {}
	local ease = EASE[o.ease or "inOut"] or EASE.inOut
	local hold = tonumber(o.hold) or 0
	-- the pre-roll: the camera waits on the first frame while the shot's area streams in (the server moves
	-- the player's replication focus there), so the move itself never shows a building popping in
	local preroll = tonumber(o.preroll) or (if #keys > 1 then 2 else 0)
	pcall(function()
		RunService:UnbindFromRenderStep(BIND)
	end)
	self:_takeCamera()
	local camera = workspace.CurrentCamera
	local default = self._fov
	if o.focus ~= false then
		local sum = Vector3.zero
		for _, key in keys do
			sum += key.look
		end
		local remote = Net.client("AdminCommand")
		if remote then
			remote:FireServer("trailerfocus", sum / #keys)
		end
	end
	local t0 = os.clock() + preroll
	player:SetAttribute("TrailerT0", t0)
	self._moving = true
	self:_state("path")
	RunService:BindToRenderStep(BIND, Enum.RenderPriority.Camera.Value + 2, function()
		local elapsed = math.max(os.clock() - t0, 0)
		local u = ease(math.clamp(elapsed / math.max(seconds, 0.01), 0, 1))
		local pos = along(keys, "pos", u)
		local look = along(keys, "look", u)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(pos, look)
		camera.FieldOfView = fovAlong(keys, u, default)
		if elapsed >= seconds + hold and self._moving then
			self._moving = false
			self:_state("done")
		end
	end)
end

function TrailerController:_still(pos: Vector3, look: Vector3, fov: number?)
	self:_path({ { pos = pos, look = look, fov = fov } }, 0, { hold = 0 })
	self:_state("still")
end

-- the clean frame: what a player would see, without the test tools. Held every frame while it is on (the TEST
-- panel turns its own screen back on with every state update)
function TrailerController:_clean(on: boolean)
	local gui = player:FindFirstChild("PlayerGui")
	if self._cleanLoop then
		self._cleanLoop:Disconnect()
		self._cleanLoop = nil
	end
	if gui then
		for _, name in CLEAN_HIDE do
			local screen = gui:FindFirstChild(name)
			if screen and screen:IsA("ScreenGui") then
				if on and screen.Enabled then
					self._hidden[name] = true
					screen.Enabled = false
				elseif not on and self._hidden[name] then
					screen.Enabled = true
				end
			end
		end
		if on then
			self._cleanLoop = RunService.Heartbeat:Connect(function()
				for _, name in CLEAN_HIDE do
					local screen = gui:FindFirstChild(name)
					if screen and screen:IsA("ScreenGui") and screen.Enabled then
						self._hidden[name] = true
						screen.Enabled = false
					end
				end
				-- Roblox refuses offers and prices in the video: the cards that sell a Robux boost stay hidden
				for _, offer in CLEAN_OFFERS do
					local card = gui:FindFirstChild(offer, true)
					if card and card:IsA("GuiObject") and card.Visible then
						card.Visible = false
					end
				end
			end)
		end
	end
	if not on then
		self._hidden = {}
	end
	UserInputService.MouseIconEnabled = not on
	pcall(function()
		StarterGui:SetCore("TopbarEnabled", not on)
	end)
	pcall(function()
		local window = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
		local bar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
		if window then
			window.Enabled = not on
		end
		if bar then
			bar.Enabled = not on
		end
	end)
	player:SetAttribute("TrailerClean", on)
end

function TrailerController:_run(command: string, ...: any)
	local args = { ... }
	if command == "clean" then
		self:_clean(args[1] ~= false)
	elseif command == "hud" then
		Knit.GetController("HudController"):SetCinematic("trailer", args[1] == false)
	elseif command == "path" then
		self:_path(args[1], tonumber(args[2]) or 4, args[3])
	elseif command == "still" then
		self:_still(args[1], args[2], args[3])
	elseif command == "release" then
		self:_release()
	elseif command == "throw" then
		local throw = Knit.GetController("ThrowController") :: any
		player:SetAttribute(
			"TrailerThrow",
			throw:DirectorThrow(tonumber(args[1]), tonumber(args[2]))
		)
	elseif command == "go" then
		Knit.GetController("ThrowController"):GoThrow()
	elseif command == "train" then
		(Knit.GetController("TrainingController") :: any):DirectorAuto(args[1] ~= false)
	elseif command == "stage" then
		local remote = Net.client("AdminCommand")
		if remote then
			remote:FireServer(args[1], args[2])
		end
	elseif command == "food" then
		local remote = Net.client("FoodEquip")
		if remote then
			remote:FireServer(args[1])
		end
	end
end

function TrailerController:KnitStart()
	if not RunService:IsStudio() then
		return
	end
	local bind = Instance.new("BindableEvent")
	bind.Name = "TrailerDirector"
	bind.Event:Connect(function(command: unknown, ...: any)
		if typeof(command) ~= "string" or not active() then
			return
		end
		local ok, err = pcall(function(...)
			self:_run(command :: string, ...)
		end, ...)
		if not ok then
			warn(`[TrailerController] {command} failed: {err}`)
			self:_state("error: " .. tostring(err))
		end
	end)
	bind.Parent = player
	self:_state("ready")
end

return TrailerController
