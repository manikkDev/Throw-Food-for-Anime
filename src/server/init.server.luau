--!strict
-- Throw Food for Anime - server entry point.
-- Boots Knit (Services). Keep this file to the boot only; logic lives in Services.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)

-- Studio-only content never reaches a player: the aura showcase (tools/studio/aura_showcase.py)
-- floats outside the map for the owner to look at in edit mode
local showcase = workspace:FindFirstChild("AuraShowcase")
if showcase then
	showcase:Destroy()
end
for _, name in
	{ "AuraPackBrowser", "AuraAssignPreview", "RareAuraDemo", "ZoneLab", "MapV2", "GroundLab" }
do
	local dev = workspace:FindFirstChild(name)
	if dev then
		dev:Destroy()
	end
end

-- (plan 17) The animation SOURCES in ReplicatedStorage.Assets.Anims (49 KeyframeSequences, ~34,000 Pose
-- instances: about a third of everything a client holds) are only Studio's fallback for a clip that has no
-- uploaded id yet (Fx/Motion registers them with KeyframeSequenceProvider, which works in Studio only). A live
-- server drops every sequence whose clip HAS an uploaded id before anyone joins, so no player downloads them.
-- Workspace attribute TFAStripAnims runs it in a Studio play test (to check it).
if not RunService:IsStudio() or workspace:GetAttribute("TFAStripAnims") == true then
	local Animations = require(ReplicatedStorage.Shared.Config.Animations)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local anims = assets and assets:FindFirstChild("Anims")
	if anims then
		for _, sequence in anims:GetChildren() do
			local clip = Animations.Clips[sequence.Name]
			if sequence:IsA("KeyframeSequence") and clip and clip.id ~= "" then
				sequence:Destroy()
			end
		end
	end
end

Knit.AddServices(script.Services)

Knit.Start()
	:andThen(function()
		-- BUILD STAMP. If this exact line is not in Output on Play, Studio is NOT
		-- running the code on disk. Check the Rojo plugin is actually CONNECTED
		-- and syncing before debugging anything else - an established connection
		-- is not the same as an accepted one.
		print("[Throw Food for Anime] Server started - BUILD s6-04")
	end)
	:catch(warn)
