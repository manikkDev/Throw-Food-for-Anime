-- entrance_gap_fill.luau - Studio EDIT mode, safe to run again. Closes the two pits beside zone 1's entrance
-- (owner, 2026-11-29: "gaps at both the sides of the entrance gate walls"): between the ledge post (x +-139) and
-- the gate tower's end (x +-189) the hub's ground sloped away from z ~162 and left an open slit down to the lane
-- in front of the tower's plinth (its face at z 167). Fills it solid with terrain, the plinth overlapped by a
-- stud: a rock core up to just under the lobby's ground, then cobble (to x +-158, the walk) or grass on top,
-- written so its surface sits level with the ground beside it (smooth terrain shows ~2 above what is written).
-- Also patches the two z-fights next to it in the PLACE (their builders, stage_low.luau and
-- zone_01_naruto.luau, carry the same fix; neither is rerun here):
--   HubV2.ThrowStage.Rim  0.2 short of the lane's lip (its lane face sat on HubV2.LedgeWall's, z 163)
--   Entrance LedgeWingCap x 76..129 (between the posts), top 3.3 (was level with the parapet foot, 3.5)
-- Run: python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --file tools/studio/entrance_gap_fill.luau
local T = workspace.Terrain
local out = {}
local Z0, Z1 = 157, 168
for _, s in { -1, 1 } do
	local function slab(x0: number, x1: number, y0: number, y1: number, mat: Enum.Material)
		local a, b = math.min(s * x0, s * x1), math.max(s * x0, s * x1)
		T:FillBlock(CFrame.new((a + b) / 2, (y0 + y1) / 2, (Z0 + Z1) / 2), Vector3.new(b - a, y1 - y0, Z1 - Z0), mat)
	end
	slab(138, 190, -40, -4, Enum.Material.Rock)
	slab(138, 158, -4, -1.5, Enum.Material.Cobblestone)
	slab(158, 190, -4, -1.5, Enum.Material.Grass)
end
table.insert(out, "pits filled x +-138..190, z 157..168")

local rim = workspace.Map.HubV2.ThrowStage:FindFirstChild("Rim")
if rim then
	local back, front = 149, 162.8
	rim.Size = Vector3.new(rim.Size.X, rim.Size.Y, front - back)
	rim.CFrame = CFrame.new(rim.Position.X, rim.Position.Y, (back + front) / 2)
	table.insert(out, ("Rim z %.1f..%.1f"):format(back, front))
end
local n = 0
for _, d in workspace.Map.Scenery.Zone_sakura_schoolyard:GetDescendants() do
	if d:IsA("BasePart") and d.Name == "LedgeWingCap" then
		local s = if d.Position.X > 0 then 1 else -1
		d.Size = Vector3.new(129 - 76, 2.0, d.Size.Z)
		d.CFrame = CFrame.new(s * (76 + 129) / 2, 2.3, d.Position.Z)
		n += 1
	end
end
table.insert(out, n .. " LedgeWingCap(s) x 76..129, y 1.3..3.3")
return table.concat(out, "\n")
