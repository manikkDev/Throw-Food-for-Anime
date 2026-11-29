--!strict
-- ReplicatedFirst.Loading - the first script a joining player runs (design/plan/19-loading-screen.md).
-- It puts the loading screen up at once and sees the join through its first stage (the game itself
-- arriving). From there Controllers/LoadController, which arrives with the game, reports the
-- preloads and ends the screen. If that never happens (a script error, a missing controller), the
-- watchdog here lets the player in anyway: nobody is ever stuck on this screen.

local Screen = require(script:WaitForChild("Screen"))

local OVERALL_CAP = 35 -- seconds after the game has arrived: the screen goes whatever is left
local WORLD_WAIT = 20

Screen.start()

if not game:IsLoaded() then
	game.Loaded:Wait()
end
-- Studio only: workspace attribute TFALoadConnect = seconds to pretend the game is still arriving
-- (Studio loads at once, so the first phase, the stills, is otherwise never seen there)
if game:GetService("RunService"):IsStudio() then
	local pretend = workspace:GetAttribute("TFALoadConnect")
	if typeof(pretend) == "number" and pretend > 0 then
		task.wait(pretend)
	end
end
Screen.stage("data", 0)

-- the 3D world round the spawn: once the hub is there the stills give way to the camera tour
task.spawn(function()
	local t0 = os.clock()
	while Screen.active() and os.clock() - t0 < WORLD_WAIT do
		local map = workspace:FindFirstChild("Map")
		local hub = map and map:FindFirstChild("Hub")
		if hub and hub:FindFirstChild("Sanctuary") and hub:FindFirstChild("HubSpawn") then
			task.wait(0.5) -- a moment for its parts to follow the folders
			Screen.worldReady()
			return
		end
		task.wait(0.2)
	end
end)

task.delay(OVERALL_CAP, function()
	if Screen.active() then
		warn("[Loading] time cap reached: letting the player in")
		Screen.skip()
		Screen.finish()
	end
end)
