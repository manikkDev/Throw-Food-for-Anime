--!strict
-- Boot - "is the player in the game yet?" (design/plan/19-loading-screen.md). The loading screen
-- (ReplicatedFirst.Loading) marks the local player with `TFALoading` when it goes up and `TFALoaded`
-- when it has gone. Anything that must not start under it (the beginner guide, a first popup) waits
-- here. With no loading screen in the place nothing waits. Client only.

local Players = game:GetService("Players")

local Boot = {}

--- Has the loading screen gone (or was there never one)?
function Boot.ready(): boolean
	local player = Players.LocalPlayer
	return player:GetAttribute("TFALoading") ~= true or player:GetAttribute("TFALoaded") == true
end

local waited = false

--- Yield until the player is in the game. `cap` seconds at most (default 60).
function Boot.wait(cap: number?)
	local t0 = os.clock()
	while not Boot.ready() and os.clock() - t0 < (cap or 60) do
		waited = true
		task.wait(0.1)
	end
end

--- Was there a loading screen to wait for in this session?
function Boot.waited(): boolean
	return waited or Players.LocalPlayer:GetAttribute("TFALoading") == true
end

return Boot
