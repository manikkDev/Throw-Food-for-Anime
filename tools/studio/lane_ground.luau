-- lane_ground.luau - Studio EDIT mode, RERUNNABLE (a zone already done is skipped).
-- The lane without its two tracks (owner, 2026-11-28: "i dont want the two tracks to be visibly shown like that
-- it feels weird. remove them only keep the ground").
--
-- In every floor kit (Map.Lanes.Zone_*, the 17 zones; their parts sit in LodChunk models):
--   * the tracks go to ServerStorage.MapArchive.LaneTracks_v1.<Zone_*> (NEVER delete): the 16 Strip_* tiles,
--     the white DistanceBands across them, the DistanceSigns beside them, the red Kerbs, and the narrow Paving /
--     MarginPaving strips between them. Each keeps attribute ArchivedFrom = its zone model.
--   * in their place ONE ground slab named "Paving" (attribute LaneGround): a clone of that zone's own paving
--     (its material, colour and texture, so the zone keeps its ground), the lane's full width (World.LaneWidth),
--     the kit's length, its top at the pavings' top (where the hero and the food already stand) and as deep as
--     the strips were (nothing under them opens up). It goes in its own LodChunk (SLIM), as lod_chunks.luau would.
--   * LodChunks left empty are removed. A lod_chunks.luau rerun finds nothing more to do in the lane.
-- Untouched: the torii (Gate_*), the stone Thresholds between kits, everything outside the lane.
-- Gameplay does not read any of these parts (World.trackX / laneX still place the landings).
-- The zone builders' floorKit() recolours by name and skips missing strips, so a zone rebuild still works.
-- Undo a zone: delete its LaneGround slab and move its archive folder's children back into Map.Lanes.Zone_*.
--
-- Run (edit mode), dry first:
--   _G.LaneGround = { dry = true }                     -- report only (also the default)
--   _G.LaneGround = { dry = false, only = "pirate_harbor" }  -- one zone
--   _G.LaneGround = { dry = false }                    -- every zone not done yet
local RS = game:GetService("ReplicatedStorage")
local SS = game:GetService("ServerStorage")
-- a fresh copy: Studio caches a required module for the whole session
local W = require(RS.Shared.Config.GameConfig:Clone()).World
local args = (_G :: any).LaneGround or {}
local DRY = args.dry ~= false
local ONLY = args.only
local HALF = W.LaneWidth / 2

local map = workspace.Map
local lanes = map.Lanes

local TRACK_PARTS = { "Strip", "DistanceBand", "DistanceSign", "Kerb", "Paving", "MarginPaving" }
local function isTrack(inst: Instance): boolean
	local n = inst.Name
	if n:sub(1, 6) == "Strip_" then
		return true
	end
	for _, name in TRACK_PARTS do
		if n == name then
			return true
		end
	end
	return false
end

-- the kit's pieces, looking inside its LodChunks (side_lib's kitItems)
local function kitItems(kit: Instance): { Instance }
	local list = {}
	for _, c in kit:GetChildren() do
		if c:IsA("Model") and c.Name == "LodChunk" then
			for _, d in c:GetChildren() do
				table.insert(list, d)
			end
		else
			table.insert(list, c)
		end
	end
	return list
end

local function bounds(inst: Instance): (CFrame, Vector3)
	if inst:IsA("BasePart") then
		return inst.CFrame, inst.Size
	end
	return (inst :: Model):GetBoundingBox()
end

local archive: Folder? = nil
local function archiveFor(zone: Instance): Folder
	if not archive then
		local root = SS:FindFirstChild("MapArchive")
		assert(root, "ServerStorage.MapArchive is missing")
		local found = root:FindFirstChild("LaneTracks_v1")
		if not found then
			local made = Instance.new("Folder")
			made.Name = "LaneTracks_v1"
			made:SetAttribute(
				"Note",
				"The lane's two tracks (strips, bands, signs, kerbs, narrow pavings), taken out 2026-11-28 by "
					.. "tools/studio/lane_ground.luau (owner: only the ground). Never delete."
			)
			made.Parent = root
			found = made
		end
		archive = found :: Folder
	end
	local into = (archive :: Folder):FindFirstChild(zone.Name)
	if not into then
		local made = Instance.new("Folder")
		made.Name = zone.Name
		made.Parent = archive
		into = made
	end
	return into :: Folder
end

local report = { (if DRY then "DRY RUN (nothing changed)" else "RUN") .. string.format(" lane half-width %d", HALF) }
local done, skipped = 0, 0
local zones = {}
for _, zone in lanes:GetChildren() do
	if zone:IsA("Model") and zone.Name:sub(1, 5) == "Zone_" then
		table.insert(zones, zone)
	end
end
table.sort(zones, function(a, b)
	return a:GetPivot().Position.Z < b:GetPivot().Position.Z
end)

for _, zone in zones do
	local id = zone.Name:sub(6)
	if ONLY and id ~= ONLY then
		continue
	end
	if zone:GetAttribute("LaneGround") then
		table.insert(report, zone.Name .. ": done before, skipped")
		continue
	end
	-- what goes, and the slab's box
	local take: { Instance } = {}
	local kinds: { [string]: number } = {}
	local z0, z1, top, bottom = math.huge, -math.huge, -math.huge, math.huge
	local paving: BasePart? = nil
	local outside = 0
	for _, c in kitItems(zone) do
		if (c:IsA("BasePart") or c:IsA("Model")) and isTrack(c) then
			local cf, size = bounds(c)
			if math.abs(cf.Position.X) + size.X / 2 > HALF + 0.5 then
				outside += 1 -- not the lane's floor: leave it
				continue
			end
			table.insert(take, c)
			local kind = if c.Name:sub(1, 6) == "Strip_" then "Strip" else c.Name
			kinds[kind] = (kinds[kind] or 0) + 1
			if c:IsA("BasePart") and (kind == "Strip" or kind == "Paving" or kind == "MarginPaving") then
				z0 = math.min(z0, c.Position.Z - c.Size.Z / 2)
				z1 = math.max(z1, c.Position.Z + c.Size.Z / 2)
				bottom = math.min(bottom, c.Position.Y - c.Size.Y / 2)
				if kind == "Paving" then
					top = math.max(top, c.Position.Y + c.Size.Y / 2)
					-- the centre paving is the cleanest template (no kerb on it)
					if not paving or math.abs(c.Position.X) < math.abs(paving.Position.X) then
						paving = c
					end
				end
			end
		end
	end
	local length = z1 - z0
	local parts = {}
	for k, v in kinds do
		table.insert(parts, k .. "=" .. v)
	end
	table.sort(parts)
	-- the expected kit: 16 strips and a paving to copy, about 354 long
	if not paving or (kinds.Strip or 0) == 0 or length < 300 or length > 400 or top == -math.huge then
		skipped += 1
		table.insert(
			report,
			string.format(
				"%s: SKIPPED, not the expected kit (%s, length %.1f)",
				zone.Name,
				table.concat(parts, " "),
				length
			)
		)
		continue
	end
	local height = top - bottom
	table.insert(
		report,
		string.format(
			"%s: %s | slab %d x %.2f x %.1f at z %.1f..%.1f, top %.2f, %s %s%s",
			zone.Name,
			table.concat(parts, " "),
			HALF * 2,
			height,
			length,
			z0,
			z1,
			top,
			tostring((paving :: BasePart).Material):sub(15),
			(paving :: BasePart).Color:ToHex(),
			if outside > 0 then string.format(" (%d outside the lane left)", outside) else ""
		)
	)
	if DRY then
		continue
	end

	-- the ground slab first, so the lane is never open
	local slab = (paving :: BasePart):Clone()
	slab.Name = "Paving"
	slab:SetAttribute("LaneGround", true)
	slab.Size = Vector3.new(HALF * 2, height, length)
	slab.CFrame = CFrame.new(0, top - height / 2, (z0 + z1) / 2)
	slab.Anchored = true
	slab.CanTouch = false
	local chunk = Instance.new("Model")
	chunk.Name = "LodChunk"
	slab.Parent = chunk
	chunk.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM
	chunk.Parent = zone

	-- then the tracks to the archive
	local into = archiveFor(zone)
	for _, c in take do
		c:SetAttribute("ArchivedFrom", zone:GetFullName())
		c.Parent = into
	end
	-- chunks the move emptied
	for _, c in zone:GetChildren() do
		if c:IsA("Model") and c.Name == "LodChunk" and not c:FindFirstChildWhichIsA("BasePart", true) then
			c:Destroy()
		end
	end
	zone:SetAttribute("LaneGround", true)
	done += 1
end

table.insert(report, string.format("zones changed %d, skipped %d", done, skipped))
return table.concat(report, "\n")
