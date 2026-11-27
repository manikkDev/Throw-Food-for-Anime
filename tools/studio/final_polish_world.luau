-- final_polish_world.luau - Studio EDIT mode, rerunnable. The world side of the owner's final polish
-- (2026-11-27):
--   1. the throw stage is left open: the five coloured spots, their rings and "YOUR SPOT" signs go to
--      ServerStorage.MapArchive.ThrowSpots_v1 (everyone throws from the middle now: config
--      World.PlotTrack all 1.5, stepping onto the stage glides the player there)
--   2. the cherry trees between the plaza and the bases and between the bases (HubV2.SakuraSoft x9,
--      SakuraLush) and the round beds under them go to MapArchive.HubSakura_v1
--   3. every base's pedestal bodies are put right: pedestals 15 to 28 had TWO bodies each (several
--      left on an older grid) and 29 to 42 had none. One body per pedestal, standing on it.
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --dm Edit --file tools/studio/final_polish_world.luau
local SS = game:GetService("ServerStorage")
local map = workspace.Map
local log = {}

local archive = SS:FindFirstChild("MapArchive") or Instance.new("Folder")
archive.Name = "MapArchive"
archive.Parent = SS
local function kept(name: string, note: string): Folder
	local folder = archive:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder:SetAttribute("Note", note)
		folder.Parent = archive
	end
	return folder :: Folder
end

-- 1. the stage, open
local stage = map.HubV2:FindFirstChild("ThrowStage")
local spots = kept("ThrowSpots_v1", "the five throw spots of the stage (one per base), their rings and signs; everyone throws from the middle since 2026-11-27")
local taken = 0
if stage then
	for _, child in stage:GetChildren() do
		if string.match(child.Name, "^ThrowSpot%d") or string.match(child.Name, "^SpotRing%d") or string.match(child.Name, "^SpotHint%d") then
			child.Parent = spots
			taken += 1
		end
	end
end
table.insert(log, "stage: " .. taken .. " spot pieces archived")

-- 2. the cherry trees of the hub and their beds
local trees = kept("HubSakura_v1", "the hub's cherry trees between the plaza and the bases and between the bases, with their beds (owner 2026-11-27: remove them)")
local gone = 0
for _, child in map.HubV2:GetChildren() do
	if child:IsA("Model") and (child.Name == "SakuraSoft" or child.Name == "SakuraLush") then
		child.Parent = trees
		gone += 1
	end
end
-- their beds: the round soil discs and planter rims of the plaza (Hub.Plaza.Soil / Planter)
local beds = 0
local plaza = map.Hub:FindFirstChild("Plaza")
if plaza then
	for _, child in plaza:GetChildren() do
		if child.Name == "Soil" or child.Name == "Planter" then
			child.Parent = trees
			beds += 1
		end
	end
end
table.insert(log, "trees: " .. gone .. " archived, " .. beds .. " beds")

-- 3. one body per pedestal
for _, plot in map.Plots:GetChildren() do
	local dressing = plot:FindFirstChild("Dressing")
	local pedestals = plot:FindFirstChild("Pedestals")
	if dressing and pedestals then
		local byName: { [string]: { Instance } } = {}
		for _, child in dressing:GetChildren() do
			if string.match(child.Name, "^PedestalBody%d+$") then
				byName[child.Name] = byName[child.Name] or {}
				table.insert(byName[child.Name], child)
			end
		end
		local renamed, movedN = 0, 0
		-- a pair under one name: the second is the body of the pedestal 14 further on
		for slot = 15, 28 do
			local pair = byName["PedestalBody" .. slot]
			if pair and #pair == 2 and not dressing:FindFirstChild("PedestalBody" .. (slot + 14)) then
				pair[2].Name = "PedestalBody" .. (slot + 14)
				renamed += 1
			end
		end
		for _, pedestal in pedestals:GetChildren() do
			local slot = string.match(pedestal.Name, "^Pedestal(%d+)$")
			local body = slot and dressing:FindFirstChild("PedestalBody" .. slot)
			if body and pedestal:IsA("BasePart") then
				local pivot = if body:IsA("Model") then body:GetPivot() else (body :: BasePart).CFrame
				local want = Vector3.new(pedestal.Position.X, pivot.Position.Y, pedestal.Position.Z)
				if (pivot.Position - want).Magnitude > 0.05 then
					local moved = pivot.Rotation + want
					if body:IsA("Model") then
						body:PivotTo(moved)
					else
						(body :: BasePart).CFrame = moved
					end
					movedN += 1
				end
			end
		end
		table.insert(log, plot.Name .. ": " .. renamed .. " bodies renamed, " .. movedN .. " moved")
	end
end
return table.concat(log, "\n")
