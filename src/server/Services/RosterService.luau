--!strict
-- RosterService - the public card of every player in the server, for the Tab player list
-- (design/plan/23-player-list.md).
--
-- Once a second each loaded player's public numbers are written as attributes on their Player, so every
-- client sees them without a remote (attributes replicate, and only CHANGED values are written: a player
-- whose numbers stand still costs nothing). Only what a player list may show goes here: nothing private
-- (no Robux spent, no purchases, no settings, no codes).
--
--   TFA_Yen        yen in hand              TFA_Income   yen a second (all multipliers)
--   TFA_Power      power                    TFA_Rebirth  rebirths
--   TFA_Zone       best world reached        TFA_Caught   heroes caught, all time
--   TFA_Joined     server time they joined THIS server (the list's last tie-break)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)

local RosterService = Knit.CreateService({
	Name = "RosterService",
	Client = {},
})

local PERIOD = 1

local function put(player: Player, key: string, value: any)
	if player:GetAttribute(key) ~= value then
		player:SetAttribute(key, value)
	end
end

function RosterService:_write(player: Player, profile: any)
	local stats = profile.stats or {}
	local okIncome, income = pcall(function()
		return self._state:Income(player)
	end)
	put(player, "TFA_Yen", math.floor(profile.yen or 0))
	put(
		player,
		"TFA_Income",
		if okIncome and typeof(income) == "number" then math.floor(income) else 0
	)
	put(player, "TFA_Power", math.floor(profile.power or 0))
	put(player, "TFA_Rebirth", profile.rebirth or 0)
	put(player, "TFA_Zone", profile.bestZone or 1)
	put(player, "TFA_Caught", stats.caught or 0)
end

function RosterService:KnitStart()
	self._data = Knit.GetService("DataService")
	self._state = Knit.GetService("StateService")

	self._data:OnReady(function(player: Player, profile: any)
		player:SetAttribute("TFA_Joined", workspace:GetServerTimeNow())
		self:_write(player, profile)
	end)

	task.spawn(function()
		while true do
			task.wait(PERIOD)
			for _, player in Players:GetPlayers() do
				local profile = self._data:Get(player)
				if profile then
					local ok, err = pcall(self._write, self, player, profile)
					if not ok then
						warn(`[RosterService] {player.Name}: {err}`)
					end
				end
			end
		end
	end)
end

return RosterService
