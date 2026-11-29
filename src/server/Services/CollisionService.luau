--!strict
-- CollisionService - who bumps into whom (owner, 2026-11-29: "remove collision with npc in our stand and also from
-- the players").
--
--   Players  every player's character: walks through other players (a crowded stage, a friend on your base),
--            still stands on the world and is stopped by its walls.
--   Heroes   every hero the clients build (HeroController:Build sets it: the heroes on pedestals, the reveal at
--            a landing): solid to nothing. Their Humanoids switch CanCollide back on for the torso every step, so
--            a group, not CanCollide, is what keeps a player from being shoved off a pedestal row.
-- The groups are registered here once; group membership is a part property and replicates (the clients only set
-- it on what they build themselves).

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local PLAYERS = "Players"
local HEROES = "Heroes"

local CollisionService = Knit.CreateService({
	Name = "CollisionService",
	Client = {},
})

local function register(name: string)
	if not PhysicsService:IsCollisionGroupRegistered(name) then
		PhysicsService:RegisterCollisionGroup(name)
	end
end

local function join(part: Instance)
	if part:IsA("BasePart") then
		part.CollisionGroup = PLAYERS
	end
end

local function character(model: Model)
	for _, part in model:GetDescendants() do
		join(part)
	end
	-- accessories and tools arrive after the character
	model.DescendantAdded:Connect(join)
end

function CollisionService:KnitInit()
	local ok, err = pcall(function()
		register(PLAYERS)
		register(HEROES)
		PhysicsService:CollisionGroupSetCollidable(PLAYERS, PLAYERS, false)
		PhysicsService:CollisionGroupSetCollidable(HEROES, "Default", false)
		PhysicsService:CollisionGroupSetCollidable(HEROES, PLAYERS, false)
		PhysicsService:CollisionGroupSetCollidable(HEROES, HEROES, false)
	end)
	if not ok then
		warn(`[CollisionService] collision groups failed: {err}`)
	end
end

function CollisionService:KnitStart()
	local function watch(player: Player)
		if player.Character then
			character(player.Character)
		end
		player.CharacterAdded:Connect(character)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return CollisionService
