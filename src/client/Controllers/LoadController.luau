--!strict
-- LoadController - what the loading screen waits for once the game has arrived
-- (design/plan/19-loading-screen.md). The screen itself is ReplicatedFirst.Loading.Screen; this
-- reports the stages to it and ends it.
--
-- Two kinds of work:
--   CRITICAL   never skipped: the first state snapshot, the player's own plot standing in the
--              world, the guide's and the HUD's own pictures. A beginner guide that starts without
--              these points at nothing (owner, 2026-11-29: "even if they skip the process it
--              shouldn't happen that the tutorial session didn't load properly").
--   NICE       what makes the first minutes look finished: the images of the screens a new player
--              opens first, the meshes and textures of their base, its heroes and the hub by the
--              spawn, the sounds and clips of the first throws. SKIP (or a time cap) leaves this
--              running in the background and lets the player in.
--
-- Roblox's rules (ContentProvider, load-times guide): only essential assets, never the whole
-- Workspace; count what was asked for (never RequestQueueSize); always a skip and a time cap.
-- Assets go in small batches with a frame between them, so the camera tour behind stays smooth.
--
-- Studio: workspace attribute TFALoadSlow = seconds added per batch, to watch the bar.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Animations = require(ReplicatedStorage.Shared.Config.Animations)
local SoundBank = require(ReplicatedStorage.Shared.Config.SoundBank)

local player = Players.LocalPlayer

local BATCH = 6 -- assets asked for at once
local STATE_WAIT = 15 -- seconds for the first snapshot
local PLOT_WAIT = 10 -- seconds for the own plot to stream in
local STAGE_CAP = 12 -- seconds a nice stage may take before the next one starts
local CRITICAL_CAP = 12 -- seconds for the critical pictures
local WORLD_MAX = 180 -- unique world assets on the bar (the rest streams as usual)
local NEAR = 170 -- studs round the spawn that count as "the hub by the spawn"

-- the screens a new player sees first (critical) and opens first (nice)
local CRITICAL_GUIS = { "Guide", "HUD", "HudFx" }
local NICE_GUIS =
	{ "ThrowMeter", "Reveal", "PromptCard", "TrainingBar", "Confirm", "FoodShop", "Squad" }
-- the sounds of the first minutes (the rest of the bank loads in the background: Sfx.preload)
local SOUNDS = {
	"music_home",
	"ui_click",
	"ui_open",
	"ui_close",
	"dialogue_blip",
	"toast_pop",
	"toast_good",
	"pad_enter",
	"throw_charge",
	"throw_whoosh",
	"food_flight",
	"food_land",
	"food_impact",
	"reveal_drumroll",
	"reveal_common",
	"reveal_uncommon",
	"reveal_rare",
	"odds_slam",
	"hero_pickup",
	"hero_place",
	"coin_tick",
	"perfect_ding",
	"post_hit",
	"level_up",
}
local CLIPS =
	{ "Throw", "HoldPitch", "HeroStalk", "HeroPickUp", "CarryHold", "PlaceHero", "TrainPost" }

local LoadController = Knit.CreateController({
	Name = "LoadController",
})

type ScreenApi = {
	stage: (key: string, fraction: number, detail: string?) -> (),
	focus: (position: Vector3) -> (),
	skipped: () -> boolean,
	active: () -> boolean,
	finish: () -> (),
	volume: (scale: number) -> (),
	Released: RBXScriptSignal,
	Reveal: RBXScriptSignal,
}

local function screen(): ScreenApi?
	local boot = ReplicatedFirst:FindFirstChild("Loading")
	local module = boot and boot:FindFirstChild("Screen")
	if
		not module
		or not module:IsA("ModuleScript")
		or player:GetAttribute("TFALoading") ~= true
	then
		return nil
	end
	local ok, api = pcall(require, module)
	return if ok then api :: any else nil
end

local function slow(): number
	if not RunService:IsStudio() then
		return 0
	end
	local value = workspace:GetAttribute("TFALoadSlow")
	return if typeof(value) == "number" then value else 0
end

-- The instances under `roots` that carry content, one per different asset (the same icon on forty
-- buttons is one download).
local function contentOf(roots: { Instance }, limit: number?): { Instance }
	local seen: { [string]: boolean } = {}
	local list: { Instance } = {}
	local function take(instance: Instance, key: string)
		if key ~= "" and not seen[key] and (not limit or #list < limit) then
			seen[key] = true
			table.insert(list, instance)
		end
	end
	for _, root in roots do
		local all = root:GetDescendants()
		table.insert(all, root)
		for _, d in all do
			if d:IsA("ImageLabel") or d:IsA("ImageButton") then
				take(d, d.Image)
			elseif d:IsA("MeshPart") then
				take(d, d.MeshId .. "|" .. d.TextureID)
			elseif d:IsA("Decal") then
				take(d, d.Texture)
			elseif d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then
				take(d, (d :: any).Texture)
			elseif d:IsA("Sound") then
				take(d, d.SoundId)
			elseif d:IsA("Animation") then
				take(d, d.AnimationId)
			end
		end
	end
	return list
end

-- Fetch `list` in batches; `report(done, total)` after each. Stops early when `stop()` says so
-- (the rest is then fetched in one background call). Returns whether it ran to the end.
local function fetch(
	list: { Instance },
	report: ((done: number, total: number) -> ())?,
	stop: (() -> boolean)?
): boolean
	local total = #list
	local index = 1
	while index <= total do
		if stop and stop() then
			local rest = table.move(list, index, total, 1, {})
			task.spawn(function()
				pcall(function()
					ContentProvider:PreloadAsync(rest)
				end)
			end)
			return false
		end
		local batch = table.move(list, index, math.min(index + BATCH - 1, total), 1, {})
		pcall(function()
			ContentProvider:PreloadAsync(batch)
		end)
		index += BATCH
		local wait = slow()
		if wait > 0 then
			task.wait(wait)
		else
			RunService.Heartbeat:Wait() -- a frame for the tour between two batches
		end
		if report then
			report(math.min(index - 1, total), total)
		end
	end
	return true
end

local function guis(names: { string }): { Instance }
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	local list: { Instance } = {}
	for _, name in names do
		local found = playerGui and playerGui:FindFirstChild(name)
		if found then
			table.insert(list, found)
		end
	end
	return list
end

local function plotModel(index: number?): Instance?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	return if plots and index then plots:FindFirstChild("Plot" .. index) else nil
end

-- the middle of a plot (its pedestals), for the tour's "YOUR BASE" shot
local function middleOf(model: Instance): Vector3?
	local sum, count = Vector3.zero, 0
	local pedestals = model:FindFirstChild("Pedestals") or model
	for _, d in pedestals:GetDescendants() do
		if d:IsA("BasePart") then
			sum += d.Position
			count += 1
		end
	end
	return if count > 0 then sum / count else nil
end

-- what a new player looks at first: their base, its heroes, the hub pieces by the spawn
local function worldRoots(plot: Instance?): { Instance }
	local roots: { Instance } = {}
	if plot then
		table.insert(roots, plot)
	end
	local heroes = workspace:FindFirstChild("Heroes")
	if heroes then
		table.insert(roots, heroes)
	end
	local map = workspace:FindFirstChild("Map")
	local hub = map and map:FindFirstChild("Hub")
	local spawnPoint = hub and hub:FindFirstChild("HubSpawn")
	local origin = if spawnPoint and spawnPoint:IsA("BasePart")
		then spawnPoint.Position
		else Vector3.zero
	if hub then
		for _, name in { "Sanctuary", "Districts", "Plaza" } do
			local folder = hub:FindFirstChild(name)
			for _, piece in (if folder then folder:GetChildren() else {}) do
				local at: Vector3? = nil
				if piece:IsA("Model") then
					at = piece:GetPivot().Position
				elseif piece:IsA("BasePart") then
					at = piece.Position
				end
				if not at or (at - origin).Magnitude <= NEAR then
					table.insert(roots, piece)
				end
			end
		end
	end
	local hubV2 = map and map:FindFirstChild("HubV2")
	local stage = hubV2 and hubV2:FindFirstChild("ThrowStage")
	if stage then
		table.insert(roots, stage)
	end
	return roots
end

local function soundsAndClips(): { Instance }
	local list: { Instance } = {}
	for _, role in SOUNDS do
		local entry = (SoundBank :: any)[role]
		if entry then
			local sound = Instance.new("Sound")
			sound.SoundId = `rbxassetid://{entry.id}`
			table.insert(list, sound)
		end
	end
	for _, name in CLIPS do
		local clip = (Animations.Clips :: any)[name]
		if clip and clip.id ~= "" then
			local animation = Instance.new("Animation")
			animation.AnimationId = clip.id
			table.insert(list, animation)
		end
	end
	-- the first food in the hand and the first training ground's set piece
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local foods = assets and assets:FindFirstChild("Foods")
	local grounds = assets and assets:FindFirstChild("Grounds")
	for _, found in
		{
			foods and foods:FindFirstChild("onigiri", true),
			grounds and grounds:FindFirstChild("Ground_post_T1"),
		}
	do
		for _, item in contentOf({ found }) do
			table.insert(list, item)
		end
	end
	return list
end

function LoadController:_run(api: ScreenApi)
	local state = Knit.GetController("StateController")

	-- DATA (critical): the first snapshot, then the own plot standing in the world
	api.stage("data", 0.1)
	local t0 = os.clock()
	while not state.State and os.clock() - t0 < STATE_WAIT do
		task.wait(0.1)
	end
	api.stage("data", 0.6)
	-- the loading music follows the player's own music setting from here on
	local settings = state.State and state.State.settings
	if settings and typeof(settings.music) == "number" then
		api.volume(settings.music)
	end
	local plot: Instance? = nil
	t0 = os.clock()
	while os.clock() - t0 < PLOT_WAIT do
		local snapshot = state.State
		plot = plotModel(snapshot and snapshot.plot)
		if plot and plot:FindFirstChild("Pedestals") and player.Character then
			break
		end
		task.wait(0.1)
	end
	if plot then
		local middle = middleOf(plot)
		if middle then
			api.focus(middle)
		end
	end
	api.stage("data", 1)

	-- the critical pictures run beside everything else and are waited for at the end
	local criticalDone = false
	task.spawn(function()
		fetch(contentOf(guis(CRITICAL_GUIS)))
		criticalDone = true
	end)

	-- a nice stage: its own share of the bar, cut short by SKIP or its time cap
	local function nice(key: string, list: { Instance })
		if api.skipped() then
			task.spawn(fetch, list)
			return
		end
		local began = os.clock()
		api.stage(key, 0, `0 / {#list}`)
		fetch(list, function(done: number, total: number)
			if not api.skipped() then
				api.stage(key, done / math.max(total, 1), `{done} / {total}`)
			end
		end, function(): boolean
			return api.skipped() or os.clock() - began > STAGE_CAP
		end)
		if not api.skipped() then
			api.stage(key, 1)
		end
	end
	nice("ui", contentOf(guis(NICE_GUIS)))
	nice("world", contentOf(worldRoots(plot), WORLD_MAX))
	nice("sound", soundsAndClips())

	-- CRITICAL, always: never past its cap
	t0 = os.clock()
	while not criticalDone and os.clock() - t0 < CRITICAL_CAP do
		task.wait(0.05)
	end
	api.finish()
end

function LoadController:KnitStart()
	local api = screen()
	if not api then
		return
	end
	-- the HUD, the prompts and the hints stay away while the tour shows the world (the same switch a
	-- throw's cinematic uses); they come back the moment the screen lets the player in
	local hud = Knit.GetController("HudController") :: any
	if hud and hud.SetCinematic then
		pcall(hud.SetCinematic, hud, "loading", true)
		api.Released:Once(function()
			pcall(hud.SetCinematic, hud, "loading", false)
		end)
		if not api.active() then
			pcall(hud.SetCinematic, hud, "loading", false)
		end
	end
	-- the curtains lift on the game with a whoosh
	api.Reveal:Once(function()
		local sound = Knit.GetController("SoundController") :: any
		if sound and sound.Play then
			pcall(sound.Play, sound, "reward_whoosh", nil, { volume = 0.8 })
		end
	end)
	task.spawn(function()
		local ok, err = pcall(function()
			self:_run(api)
		end)
		if not ok then
			warn(`[LoadController] failed, letting the player in: {err}`)
			pcall(api.finish)
		end
	end)
end

return LoadController
