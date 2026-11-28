"""Hub district tools for Studio (edit mode): design/plan/15-hub-districts-v2.md, section 6.

  python tools/studio/hub/run_hub.py build sanctuary
      joins hub_lib.luau to district_sanctuary.luau (its head says "-- LIB: hub_lib") and runs the pair in
      edit mode: rebuilds that district in place, moves its anchors, archives the old pieces once
  python tools/studio/hub/run_hub.py audit sanctuary
      claimed footprints against each other; the ground under each (floating / buried); anything on the walk or
      the spawn; anything between the walk and a station anchor below y 12 (sightline rays); the budget (parts,
      lights, emitters, scripts); scripts anywhere in Workspace.Map. Attributes on a piece excuse it: Floats,
      SunkOk / HangOk (studs), SightOk, Shell (a generated hollow shell, judged by eye)
  python tools/studio/hub/run_hub.py look sanctuary front [seconds]      (views: python run_hub.py views)
  python tools/studio/hub/run_hub.py look 0 4.5 20 0 8 -50 [seconds]
      parks the edit camera (eye level = 5.5 over the deck), wakes the display, waits: then call screen_capture
      with NO camera position. Afterwards: run_hub.py camera
  python tools/studio/hub/run_hub.py camera
      gives the owner the normal edit camera back (CameraType Fixed, set after execute_luau's own restore)
  python tools/studio/hub/run_hub.py quality max|auto
      settings().Rendering.EditQualityLevel Level21 for judging, Automatic after
  python tools/studio/hub/run_hub.py store "Key=prompt prefix" ...     (generated meshes -> StoreAssets.HubDistricts)
  python tools/studio/hub/run_hub.py inspect                            (mesh numbers of StoreAssets.HubDistricts)
"""
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
STUDIO = os.path.dirname(HERE)
ZONES = os.path.join(STUDIO, "zones")
MCP = os.path.join(os.path.expanduser("~"), ".claude", "skills", "create-roblox-game", "scripts", "studio_mcp.py")

# district -> its folder under Workspace.Map, its station anchors (Map.Hub.<name>), where its walk starts
# (studs in front of the hub spawn's z: anything nearer the plaza than this is "on the walk")
DISTRICTS = {
    "sanctuary": {"root": "Hub.Sanctuary", "anchors": ["Shrine"], "walk": -4},
    "rankings": {"root": "Hub.Districts.Rankings", "anchors": ["BoardYen", "BoardCaught", "BoardRarest"], "walk": -16},
    "rewards": {"root": "Hub.Districts.Rewards", "anchors": ["DailyChest", "GiftBox", "IndexBoard"], "walk": -16},
    "legends": {"root": "Hub.Districts.HallOfLegends", "anchors": ["SellBooth"], "walk": -16},
    "ramen": {"root": "Hub.Districts.RamenAlley", "anchors": ["FoodCart"], "walk": -16},
}

# named camera views, relative to the hub spawn (x, z) and the ground under it (y): (camera, target). Eye level is
# 5.5 over what the player stands on (the platform's top is 1.6, its first step 0.8).
# Plan section 8: from the plaza on the district's axis, at prompt range, 45 degrees each side, from above.
VIEWS = {
    "sanctuary": {
        "front": ((0, 5.5, 24), (0, 9, -48)),  # from the walk in front of the bases, on the axis
        "spawn": ((0, 5.5, 0), (0, 9, -48)),  # where a player arrives
        "torii": ((0, 5.5, -14), (0, 7, -46)),  # just inside the torii
        "prompt": ((0, 6.3, -28.4), (0, 8, -48)),  # on the stair, at the summon prompt's range (16)
        "left": ((-30, 5.5, -16), (0, 7, -45)),  # 45 degrees from the left
        "right": ((30, 5.5, -16), (0, 7, -45)),  # 45 degrees from the right
        "heroes": ((-14, 5.5, -30), (-30, 6, -46)),  # the featured heroes on the left
        "tree": ((19, 7.1, -60), (0, 24, -84)),  # up at the sacred tree, from the platform's back corner
        "top": ((0, 62, 12), (0, 0, -42)),  # the layout from above
    },
    # the Rankings deck's middle is 96 west and 48 behind the spawn; the viewing spot 32 behind it
    "rankings": {
        "front": ((-96, 5.5, 4), (-96, 9, -60)),  # from the plaza, 30 out from the deck on its axis
        "spot": ((-96, 6.3, -32), (-96, 9, -60)),  # from the viewing spot (on the flagstones)
        "board": ((-96, 6.3, -46), (-96, 9, -60)),  # 14 from the middle board's face
        "left": ((-126, 5.5, -18), (-96, 9, -52)),  # 45 degrees from the left
        "right": ((-66, 5.5, -18), (-96, 9, -52)),  # 45 degrees from the right
        "top": ((-96, 62, 4), (-96, 0, -48)),  # the layout from above
    },
    # the Rewards deck's middle is 96 east and 48 behind the spawn: the dais 2 behind it, the kura's door 12, the
    # lottery stall 26 west and the ema wall 26 east of it, 4 in front
    "rewards": {
        "front": ((96, 5.5, 4), (96, 9, -60)),  # from the plaza, 30 out from the deck on its axis
        "path": ((96, 5.8, -30), (96, 7, -58)),  # on the path at the deck's front edge
        "chest": ((96, 6.3, -40), (96, 4, -52)),  # at the daily prompt's range (12)
        "stall": ((86, 5.5, -32), (70, 6, -44)),  # at the lottery stall from the path
        "ema": ((106, 5.5, -32), (122, 7, -44)),  # at the ema wall from the path
        "left": ((66, 5.5, -18), (96, 9, -52)),  # 45 degrees from the left
        "right": ((126, 5.5, -18), (96, 9, -52)),  # 45 degrees from the right
        "top": ((96, 62, 4), (96, 0, -48)),  # the layout from above
    },
}


def run(code: str, dm: str = "Edit", tail: int = 60) -> int:
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8", newline="\n") as f:
        f.write(code)
        path = f.name
    try:
        out = subprocess.run([sys.executable, MCP, "luau", "--dm", dm, "--file", path], capture_output=True, text=True,
                             encoding="utf8", errors="replace")
        text = (out.stdout or "") + (out.stderr or "")
        print("\n".join(text.strip().splitlines()[-tail:]))
        return out.returncode
    finally:
        os.unlink(path)


def build(args):
    name = args[0]
    path = os.path.join(HERE, f"district_{name}.luau")
    district = open(path, encoding="utf8").read()
    assert "-- LIB: hub_lib" in district[:400], f"{path} must start with '-- LIB: hub_lib'"
    lib = open(os.path.join(HERE, "hub_lib.luau"), encoding="utf8").read()
    # the drawn textures' uploaded ids (tools/studio/hub/make_textures.py) as HUB_TEX.<Name>
    import json
    ids_path = os.path.join(os.path.dirname(STUDIO), "..", "assets", "hub", "ids_hub_textures.json")
    ids = json.load(open(ids_path, encoding="utf8")) if os.path.exists(ids_path) else {}
    tex = ", ".join(f'{k} = "rbxassetid://{v}"' for k, v in ids.items() if isinstance(v, int))
    return run("local HUB_TEX = { " + tex + " }\n" + lib + "\n" + district, tail=80)


AUDIT = r'''
local D = { root = "%(root)s", anchors = { %(anchors)s }, walk = %(walk)s }
local map = workspace.Map
local root: Instance? = map
for name in D.root:gmatch("[^%%.]+") do
	root = root and root:FindFirstChild(name)
end
if not root then
	return "no Map." .. D.root
end
local spawn = map.Hub:FindFirstChild("HubSpawn") :: BasePart
local out = {}
local function add(s: string)
	table.insert(out, s)
end
-- the claimed pieces, their footprints in the world
local units = {}
for _, d in root:GetDescendants() do
	local rel = d:GetAttribute("ClaimRel")
	if typeof(rel) == "Rect" and (d:IsA("Model") or d:IsA("BasePart")) then
		local p = if d:IsA("Model") then d:GetPivot().Position else (d :: BasePart).Position
		local bottom
		if d:GetAttribute("TrueSize") then
			bottom = p.Y
		elseif d:IsA("Model") then
			local cf, size = d:GetBoundingBox()
			bottom = cf.Position.Y - size.Y / 2
		else
			-- a part's lowest point, whatever way it is turned (a lying cylinder's Size.Y is its diameter)
			local c, h = (d :: BasePart).CFrame, (d :: BasePart).Size / 2
			bottom = c.Position.Y - (math.abs(c.RightVector.Y) * h.X + math.abs(c.UpVector.Y) * h.Y + math.abs(c.LookVector.Y) * h.Z)
		end
		table.insert(units, { inst = d, name = d.Name, x0 = p.X + rel.Min.X, z0 = p.Z + rel.Min.Y, x1 = p.X + rel.Max.X,
			z1 = p.Z + rel.Max.Y, bottom = bottom })
	end
end
-- 1. overlaps
local nOver = 0
for i = 1, #units do
	for j = i + 1, #units do
		local a, b = units[i], units[j]
		local ox = math.min(a.x1, b.x1) - math.max(a.x0, b.x0)
		local oz = math.min(a.z1, b.z1) - math.max(a.z0, b.z0)
		if ox > 0.1 and oz > 0.1 then
			nOver += 1
			add(string.format("  OVERLAP %%.1f x %%.1f: %%s (%%.0f, %%.0f) x %%s (%%.0f, %%.0f)", ox, oz, a.name, (a.x0 + a.x1) / 2, (a.z0 + a.z1) / 2, b.name, (b.x0 + b.x1) / 2, (b.z0 + b.z1) / 2))
		end
	end
end
-- 2. the ground under each: terrain, and the district's own floors (parts with attribute Floor), by their boxes
local floors = {}
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") and d:GetAttribute("Floor") then
		local c, h = d.CFrame, d.Size / 2
		local r, up, l = c.RightVector, c.UpVector, c.LookVector
		local hx = math.abs(r.X) * h.X + math.abs(up.X) * h.Y + math.abs(l.X) * h.Z
		local hy = math.abs(r.Y) * h.X + math.abs(up.Y) * h.Y + math.abs(l.Y) * h.Z
		local hz = math.abs(r.Z) * h.X + math.abs(up.Z) * h.Y + math.abs(l.Z) * h.Z
		table.insert(floors, { part = d, x0 = d.Position.X - hx, x1 = d.Position.X + hx, z0 = d.Position.Z - hz, z1 = d.Position.Z + hz, top = d.Position.Y + hy })
	end
end
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Include
params.FilterDescendantsInstances = { workspace.Terrain }
params.IgnoreWater = true
local function groundAt(x: number, z: number, under: number, own: Instance): number
	local hit = workspace:Raycast(Vector3.new(x, under + 40, z), Vector3.new(0, -200, 0), params)
	local best = if hit then hit.Position.Y else -999
	for _, f in floors do
		-- a piece's own plinth is not the ground under it
		if not (f.part == own or f.part:IsDescendantOf(own)) and x >= f.x0 and x <= f.x1 and z >= f.z0 and z <= f.z1 and f.top <= under + 1.5 and f.top > best then
			best = f.top
		end
	end
	return best
end
local nGround = 0
for _, u in units do
	if not u.inst:GetAttribute("Floats") and not u.inst:GetAttribute("Floor") then
		local lo, hi = math.huge, -math.huge
		local cx, cz, hx, hz = (u.x0 + u.x1) / 2, (u.z0 + u.z1) / 2, (u.x1 - u.x0) / 2 * 0.8, (u.z1 - u.z0) / 2 * 0.8
		for _, s in { { 0, 0 }, { 1, 1 }, { 1, -1 }, { -1, 1 }, { -1, -1 } } do
			local g = groundAt(cx + s[1] * hx, cz + s[2] * hz, u.bottom, u.inst)
			lo, hi = math.min(lo, g), math.max(hi, g)
		end
		local sunk, hang = hi - u.bottom, u.bottom - lo
		if sunk > 1 + (u.inst:GetAttribute("SunkOk") or 0) or hang > 1 + (u.inst:GetAttribute("HangOk") or 0) then
			nGround += 1
			add(string.format("  GROUND %%s (%%.0f, %%.1f, %%.0f): the ground reaches %%.1f above its base, falls %%.1f below it", u.name, cx, u.bottom, cz, sunk, hang))
		end
	end
end
-- 3. the walk and the spawn
local walkZ = spawn.Position.Z + D.walk
local nWalk = 0
for _, u in units do
	local onWalk = u.z1 > walkZ + 0.05 and not u.inst:GetAttribute("Floor")
	local sp = spawn.Position
	local onSpawn = u.x0 < sp.X + 4 and u.x1 > sp.X - 4 and u.z0 < sp.Z + 4 and u.z1 > sp.Z - 4
	if onWalk or onSpawn then
		nWalk += 1
		add(string.format("  WALK %%s (%%.0f..%%.0f, %%.0f..%%.0f): %%s", u.name, u.x0, u.x1, u.z0, u.z1, if onSpawn then "on the spawn" else "past the walk's edge z " .. walkZ))
	end
end
-- 4. sightlines: from eye height on the walk (and the spawn) to each anchor, against every visible part below y 12
local function hitsBox(p: BasePart, a: Vector3, b: Vector3): boolean
	local la, lb = p.CFrame:PointToObjectSpace(a), p.CFrame:PointToObjectSpace(b)
	local h = p.Size / 2 - Vector3.new(0.05, 0.05, 0.05)
	local t0, t1 = 0, 1
	local d = lb - la
	for _, axis in { "X", "Y", "Z" } do
		local s, e, half = la[axis], d[axis], h[axis]
		if math.abs(e) < 1e-6 then
			if math.abs(s) > half then
				return false
			end
		else
			local u0, u1 = (-half - s) / e, (half - s) / e
			if u0 > u1 then
				u0, u1 = u1, u0
			end
			t0, t1 = math.max(t0, u0), math.min(t1, u1)
			if t0 > t1 then
				return false
			end
		end
	end
	return true
end
local nSight, shells = 0, {}
for _, name in D.anchors do
	local anchor = map.Hub:FindFirstChild(name)
	if not anchor then
		add("  ANCHOR missing: Hub." .. name)
		nSight += 1
		continue
	end
	local target = anchor.Position
	local eyes = {}
	for _, dx in { -4, 0, 4 } do
		table.insert(eyes, Vector3.new(target.X + dx, spawn.Position.Y + 5.3, walkZ + 2))
	end
	if D.root == "Hub.Sanctuary" then
		table.insert(eyes, spawn.Position + Vector3.new(0, 5.3, 0))
	end
	local blockers = {}
	for _, p in root:GetDescendants() do
		if p:IsA("BasePart") and p.Transparency < 0.95 and p ~= anchor and not p:GetAttribute("SightOk") and not p:GetAttribute("Floor") then
			for _, eye in eyes do
				if hitsBox(p, eye, target) then
					local cf = p.CFrame
					local lowest = cf.Position.Y - (math.abs(cf.RightVector.Y) * p.Size.X + math.abs(cf.UpVector.Y) * p.Size.Y + math.abs(cf.LookVector.Y) * p.Size.Z) / 2
					if lowest < 12 then
						if p:IsA("MeshPart") and (p:GetAttribute("Shell") or (p.Parent and p.Parent:GetAttribute("Shell"))) then
							shells[p.Parent.Name] = true
						else
							blockers[p:GetFullName():gsub("^Workspace%%.Map%%.", "")] = true
						end
					end
					break
				end
			end
		end
	end
	for b in blockers do
		nSight += 1
		add("  SIGHT " .. name .. ": " .. b)
	end
end
local shellList = {}
for s in shells do
	table.insert(shellList, s)
end
-- 5. the budget, and scripts anywhere in the map
local parts, lights, emitters, scripts, mapScripts = 0, 0, 0, 0, 0
for _, d in root:GetDescendants() do
	if d:IsA("BasePart") then
		parts += 1
	elseif d:IsA("Light") then
		lights += 1
	elseif d:IsA("ParticleEmitter") then
		emitters += 1
	elseif d:IsA("LuaSourceContainer") then
		scripts += 1
	end
end
for _, d in map:GetDescendants() do
	if d:IsA("LuaSourceContainer") then
		mapScripts += 1
	end
end
local over = {}
if parts > 1200 then table.insert(over, "parts") end
if lights > 6 then table.insert(over, "lights") end
if emitters > 4 then table.insert(over, "emitters") end
table.sort(out)
table.insert(out, 1, string.format(
	"audit %%s: %%d claimed pieces, %%d overlaps, %%d ground faults, %%d on the walk/spawn, %%d sightline blockers; %%d parts, %%d lights, %%d emitters, %%d scripts (map: %%d)%%s%%s",
	D.root, #units, nOver, nGround, nWalk, nSight, parts, lights, emitters, scripts, mapScripts,
	if #over > 0 then "; OVER BUDGET: " .. table.concat(over, ", ") else "",
	if #shellList > 0 then "; shells in a sightline (judge by eye): " .. table.concat(shellList, ", ") else ""))
return table.concat(out, string.char(10))
'''


def audit(args):
    d = DISTRICTS[args[0]]
    anchors = ", ".join(f'"{a}"' for a in d["anchors"])
    return run(AUDIT % {"root": d["root"], "anchors": anchors, "walk": d["walk"]})


def look(args):
    """Park the edit camera, wake the display, wait (the terrain refines), so screen_capture is called WITHOUT a
    camera position (a capture that carries its own position is taken at once, on coarse terrain)."""
    front = os.path.join(STUDIO, "front.ps1")
    if args[0] in VIEWS:
        cam, tgt = VIEWS[args[0]][args[1]]
        wait = float(args[2]) if len(args) > 2 else 6
        place = (
            "local s = workspace.Map.Hub.HubSpawn.Position local rp = RaycastParams.new() "
            "rp.FilterType = Enum.RaycastFilterType.Include rp.FilterDescendantsInstances = { workspace.Terrain } "
            "local hit = workspace:Raycast(s + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), rp) "
            "local g = if hit then hit.Position.Y else s.Y - 1 "
            f"local p = Vector3.new(s.X + {cam[0]}, g + {cam[1]}, s.Z + {cam[2]}) "
            f"local t = Vector3.new(s.X + {tgt[0]}, g + {tgt[1]}, s.Z + {tgt[2]}) "
        )
    else:
        x, y, z, tx, ty, tz = [float(a) for a in args[:6]]
        wait = float(args[6]) if len(args) > 6 else 6
        place = f"local p = Vector3.new({x}, {y}, {z}) local t = Vector3.new({tx}, {ty}, {tz}) "
    # execute_luau restores the camera type it found when the call ends: once the camera is back on Fixed, Studio's
    # own edit camera would take the view back, so the camera is parked again in a task that runs after the restore
    code = (
        place + "local function park() local cam = workspace.CurrentCamera cam.CameraType = Enum.CameraType.Scriptable "
        "cam.CFrame = CFrame.lookAt(p, t) cam.Focus = CFrame.new(t) end park() task.delay(0.5, park) "
        "return string.format('camera parked at (%.1f, %.1f, %.1f) looking at (%.1f, %.1f, %.1f)', p.X, p.Y, p.Z, t.X, t.Y, t.Z)"
    )
    subprocess.run(["powershell", "-File", front], capture_output=True)
    rc = run(code)
    time.sleep(wait)
    subprocess.run(["powershell", "-File", front], capture_output=True)
    return rc


def camera(_args):
    # execute_luau records the camera type at the start of a call and restores it after: set it later
    return run("task.delay(1, function() workspace.CurrentCamera.CameraType = Enum.CameraType.Fixed end) "
               "return 'the edit camera goes back to Fixed in 1 s'")


def quality(args):
    level = "Level21" if args[0] == "max" else "Automatic"
    return run(f"settings().Rendering.EditQualityLevel = Enum.QualityLevel.{level} "
               "return 'EditQualityLevel ' .. tostring(settings().Rendering.EditQualityLevel)")


def views(_args):
    for d, v in VIEWS.items():
        print(d + ": " + ", ".join(v))
    return 0


def store(args):
    rc = subprocess.run([sys.executable, os.path.join(ZONES, "run_zone.py"), "store", "HubDistricts", *args]).returncode
    if rc == 0:
        rc = run(open(os.path.join(ZONES, "square_templates.luau"), encoding="utf8").read())
    return rc


def inspect(_args):
    return subprocess.run([sys.executable, os.path.join(ZONES, "run_zone.py"), "inspect", "HubDistricts"]).returncode


if __name__ == "__main__":
    command, rest = sys.argv[1], sys.argv[2:]
    sys.exit({"build": build, "audit": audit, "look": look, "camera": camera, "quality": quality, "views": views,
              "store": store, "inspect": inspect}[command](rest))
