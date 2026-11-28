--!strict
-- GuidePath - the beginner guide's walking guidance in the world (design/plan/18-beginner-tutorial.md, 4).
--
--   * TRAIL: a DESIGNED route, not a search (owner, 2026-11-28: the pathfinder's trail "rebuilt from random
--     locations" and wandered): the caller gives the route along the hub's own walks (out along the base's
--     walk, one turn across the forecourt, onto the stage; or along a deck aisle to a pedestal). Its corners
--     are rounded once, when it is set. Every frame only the part BEHIND the player is cut away, and a
--     player off the route gets a straight lead-in to the nearest point on it, so it never jumps. Each run
--     is one flat Beam lying just over the ground: an upright chevron strip (Icons.GuidePath) pointing and
--     sliding toward the target.
--   * TARGET: a flat gold ring that breathes and sends out a ripple (two Decals), a faint light column (one
--     camera-facing Beam) so it reads from across the hub, and a bobbing arrow with a one-word label in a
--     BillboardGui (AlwaysOnTop OFF: this build draws no always-on-top billboard).
--
-- Everything is this client's own (made locally, nothing replicates) and hidden, not destroyed, between
-- targets. Nothing runs while there is no target.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Icons = require(ReplicatedStorage.Shared.Config.Icons)

local GuidePath = {}

local GOLD = Color3.fromHex("FFD24A")
local INK = Color3.fromHex("0D0F2B")
local TRAIL_WIDTH = 3.6
-- the chevron tile is 128 x 192: this keeps its shape at TRAIL_WIDTH
local TRAIL_TILE = TRAIL_WIDTH * 192 / 128
local TRAIL_SPEED = 2.4 -- studs a second the chevrons slide toward the target
local LIFT = 0.7 -- floating clear of the ground (owner, 2026-11-28: at 0.28 it "feels half submerged"; grass is drawn swollen)
local START_GAP = 2.5 -- the trail starts this far ahead of the feet
local NEAR = 6 -- closer than this to the target: only the ring shows
local LEAD_IN = 4 -- further than this off the route: a straight lead-in from the feet to it
local CORNER = 5 -- the radius a route's corners are rounded to
local MAX_SEGMENTS = 48
local STEP = 5 -- studs between the trail's points: each sits on the ground, so it follows raised walks and decks
local REDRAW_SECONDS = 0.08 -- at most this often
local COLUMN_HEIGHT = 16
local REDRAW_MOVE = 0.4 -- studs the player moves before the trail is cut again

local player = Players.LocalPlayer

type Target = { route: { Vector3 }, position: Vector3, label: string, radius: number, key: string }

local folder: Folder? = nil
local carrier: Part? = nil -- holds every trail attachment (one anchored, invisible, non-solid part)
local segments: { { a: Attachment, b: Attachment, beam: Beam } } = {}
local ring: Part? = nil
local ringDecal: Decal? = nil
local rippleDecal: Decal? = nil
local column: Beam? = nil
local boardLabel: TextLabel? = nil
local boardArrow: ImageLabel? = nil

local current: Target? = nil
local drawnFrom: Vector3? = nil
local drawnAt = 0
local stepConnection: RBXScriptConnection? = nil

local function root(): BasePart?
	local character = player.Character
	local found = character and character:FindFirstChild("HumanoidRootPart")
	return if found and found:IsA("BasePart") then found else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function make()
	if folder and folder.Parent then
		return
	end
	local made = Instance.new("Folder")
	made.Name = "GuidePath"

	local hold = Instance.new("Part")
	hold.Name = "TrailCarrier"
	hold.Anchored = true
	hold.CanCollide = false
	hold.CanQuery = false
	hold.CanTouch = false
	hold.Transparency = 1
	hold.Size = Vector3.new(0.2, 0.2, 0.2)
	hold.CFrame = CFrame.new()
	hold.Parent = made
	carrier = hold

	local disc = Instance.new("Part")
	disc.Name = "TargetRing"
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Transparency = 1
	disc.Size = Vector3.new(8, 0.05, 8)
	disc.Parent = made
	ring = disc
	local face = Instance.new("Decal")
	face.Name = "Ring"
	face.Face = Enum.NormalId.Top
	face.Texture = Icons.FxRing or ""
	face.Color3 = GOLD
	face.Parent = disc
	ringDecal = face
	-- the ripple rides a second, growing part so the ring itself keeps its size
	local ripplePart = disc:Clone()
	ripplePart.Name = "TargetRipple"
	ripplePart:ClearAllChildren()
	ripplePart.Parent = made
	local ripple = face:Clone()
	ripple.Name = "Ripple"
	ripple.Parent = ripplePart
	rippleDecal = ripple

	-- the light column: one camera-facing beam from the ring up, soft at both ends
	local foot = Instance.new("Attachment")
	foot.Name = "ColumnFoot"
	foot.Parent = disc
	local top = Instance.new("Attachment")
	top.Name = "ColumnTop"
	top.Position = Vector3.new(0, COLUMN_HEIGHT, 0)
	top.Parent = disc
	local light = Instance.new("Beam")
	light.Name = "Column"
	light.Attachment0 = foot
	light.Attachment1 = top
	light.FaceCamera = true
	light.Texture = Icons.FxGlow or ""
	light.TextureMode = Enum.TextureMode.Stretch
	light.TextureLength = 1
	light.Color = ColorSequence.new(GOLD)
	light.LightEmission = 1
	light.LightInfluence = 0
	light.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	light.Width0 = 5
	light.Width1 = 5
	light.Segments = 1
	light.Parent = disc
	column = light

	-- the arrow and its word over the target
	local gui = Instance.new("BillboardGui")
	gui.Name = "TargetArrow"
	gui.Size = UDim2.fromOffset(170, 104)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	gui.AlwaysOnTop = false
	gui.LightInfluence = 0
	gui.MaxDistance = 900
	gui.ResetOnSpawn = false
	gui.Adornee = disc
	local label = Instance.new("TextLabel")
	label.Name = "Word"
	label.BackgroundTransparency = 1
	label.Size = UDim2.new(1, 0, 0, 34)
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 26
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Color = INK
	stroke.Thickness = 3
	stroke.Parent = label
	label.Parent = gui
	local arrow = Instance.new("ImageLabel")
	arrow.Name = "Arrow"
	arrow.BackgroundTransparency = 1
	arrow.AnchorPoint = Vector2.new(0.5, 0)
	arrow.Position = UDim2.new(0.5, 0, 0, 38)
	arrow.Size = UDim2.fromOffset(56, 56)
	arrow.Image = Icons.IconArrow or ""
	arrow.Rotation = 180
	arrow.Parent = gui
	boardLabel = label
	boardArrow = arrow
	gui.Parent = disc

	made.Parent = workspace
	folder = made
end

-- the VISIBLE ground under a point: the first surface a player sees, solid or not (the hub's walk paving is
-- non-collidable over the real floor: a collision ray put the trail under it, found in play). Invisible parts
-- (barriers, prompt anchors, triggers) are passed through.
local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	if folder then
		table.insert(ignore, folder)
	end
	params.RespectCanCollide = false
	local from = at + Vector3.new(0, 6, 0)
	for _ = 1, 6 do
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(from, Vector3.new(0, -40, 0), params)
		if not hit then
			return at
		end
		local part = hit.Instance
		if part:IsA("BasePart") and part.Transparency < 0.95 then
			return hit.Position
		end
		table.insert(ignore, part)
	end
	return at
end

-- one flat trail run from `from` (the player's end) to `to` (a pooled beam)
local function segment(index: number, from: Vector3, to: Vector3, first: boolean)
	local hold = carrier
	if not hold then
		return
	end
	local entry = segments[index]
	if not entry then
		local a = Instance.new("Attachment")
		a.Name = "T" .. index .. "a"
		a.Parent = hold
		local b = Instance.new("Attachment")
		b.Name = "T" .. index .. "b"
		b.Parent = hold
		local beam = Instance.new("Beam")
		beam.Name = "Trail" .. index
		beam.Attachment0 = a
		beam.Attachment1 = b
		beam.FaceCamera = false
		beam.Texture = Icons.GuidePath or ""
		beam.TextureMode = Enum.TextureMode.Wrap
		beam.TextureLength = TRAIL_TILE
		-- measured in play (2026-11-28): the image's TOP lies at Attachment0 and a positive speed runs from
		-- Attachment0 to Attachment1. The chevron points up in its image, so Attachment0 is the FAR end and
		-- the speed is negative: the chevrons point at the target and slide toward it. (The tiles count from
		-- the far end too, so cutting the near end as the player walks never makes them jump.)
		beam.TextureSpeed = -TRAIL_SPEED / TRAIL_TILE
		beam.Color = ColorSequence.new(GOLD)
		-- unlit and NOT additive: any LightEmission draws a beam additively, which erased the chevron's dark ink
		-- outline (a pale smear on the yellow walk, found in play); this way gold and ink draw as authored
		beam.LightEmission = 0
		beam.LightInfluence = 0
		beam.Width0 = TRAIL_WIDTH
		beam.Width1 = TRAIL_WIDTH
		beam.Segments = 1
		beam.Parent = hold
		entry = { a = a, b = b, beam = beam }
		segments[index] = entry
	end
	local run = flat(to - from)
	if run.Magnitude < 0.05 then
		entry.beam.Enabled = false
		return
	end
	local dir = (to - from).Unit
	local side = Vector3.new(0, 1, 0):Cross(run.Unit)
	-- a Beam's width lies along its attachments' Y axis (CLAUDE.md): Y = the horizontal side, so it lies flat
	entry.a.WorldCFrame = CFrame.fromMatrix(to, dir, side)
	entry.b.WorldCFrame = CFrame.fromMatrix(from, dir, side)
	-- the first run fades in from nothing at the player's end (Attachment1): never a hard edge at the feet
	entry.beam.Transparency = if first
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1 - math.clamp(3 / run.Magnitude, 0.01, 0.9), 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		else NumberSequence.new(0.1)
	entry.beam.Enabled = true
end

-- the trail from where the player is now: a lead-in when off the route, then what is left of the route
local function draw()
	local here = root()
	local target = current
	local count = 0
	if here and target then
		local route = target.route
		local feet = flat(here.Position)
		-- the nearest point on the route (in plan): everything before it is behind the player
		local best, at, index = math.huge, route[1], 1
		for i = 1, #route - 1 do
			local a, b = flat(route[i]), flat(route[i + 1])
			local ab = b - a
			local t = if ab.Magnitude > 0
				then math.clamp((feet - a):Dot(ab) / ab:Dot(ab), 0, 1)
				else 0
			local d = (feet - (a + ab * t)).Magnitude
			if d < best then
				best, index = d, i
				at = route[i]:Lerp(route[i + 1], t)
			end
		end
		local pts: { Vector3 } = {}
		if best > LEAD_IN then
			-- off the route: straight to the nearest point on it, starting START_GAP ahead of the feet
			local toward = flat(at) - feet
			local startXZ = feet + toward.Unit * math.min(START_GAP, toward.Magnitude * 0.5)
			local runXZ = flat(at) - startXZ
			local pieces = math.clamp(math.ceil(runXZ.Magnitude / STEP), 1, 12)
			for k = 0, pieces - 1 do
				local q = startXZ + runXZ * (k / pieces)
				table.insert(pts, ground(Vector3.new(q.X, at.Y + 4, q.Z)))
			end
			table.insert(pts, at)
		else
			-- on it: START_GAP further along from the nearest point
			local left = START_GAP
			local start = at
			local i = index
			while left > 0 and i < #route do
				local nextPoint = route[i + 1]
				local run = flat(nextPoint - start).Magnitude
				if run > left then
					start = start:Lerp(nextPoint, left / run)
					left = 0
				else
					left -= run
					start = nextPoint
					i += 1
				end
			end
			index = i
			table.insert(pts, start)
		end
		for j = index + 1, #route do
			table.insert(pts, route[j])
		end
		-- stop short of the target's ring
		if #pts >= 2 and flat(target.position - here.Position).Magnitude > NEAR then
			local last, before = pts[#pts], pts[#pts - 1]
			local back = flat(last - before)
			local cut = math.min(target.radius * 0.85, back.Magnitude * 0.9)
			if back.Magnitude > 0.1 then
				pts[#pts] = last - back.Unit * cut
			end
			for k = 1, #pts - 1 do
				if count >= MAX_SEGMENTS then
					break
				end
				count += 1
				segment(
					count,
					pts[k] + Vector3.new(0, LIFT, 0),
					pts[k + 1] + Vector3.new(0, LIFT, 0),
					k == 1
				)
			end
		end
	end
	for k = count + 1, #segments do
		segments[k].beam.Enabled = false
	end
end

-- round a route's corners (once): each corner becomes a short curve of radius up to CORNER
local function rounded(route: { Vector3 }): { Vector3 }
	if #route < 3 then
		return route
	end
	local out: { Vector3 } = { route[1] }
	for i = 2, #route - 1 do
		local a, b, c = route[i - 1], route[i], route[i + 1]
		local inRun, outRun = flat(b - a), flat(c - b)
		if
			inRun.Magnitude < 0.1
			or outRun.Magnitude < 0.1
			or inRun.Unit:Dot(outRun.Unit) > 0.999
		then
			table.insert(out, b)
			continue
		end
		local r = math.min(CORNER, inRun.Magnitude * 0.45, outRun.Magnitude * 0.45)
		local p1 = b - inRun.Unit * r
		local p2 = b + outRun.Unit * r
		-- a quadratic curve from p1 to p2 bent toward the corner, in four runs
		for k = 0, 4 do
			local t = k / 4
			local q = p1:Lerp(b, t):Lerp(b:Lerp(p2, t), t)
			table.insert(out, Vector3.new(q.X, b.Y, q.Z))
		end
	end
	table.insert(out, route[#route])
	return out
end

local function step()
	local target = current
	local disc, face, ripple = ring, ringDecal, rippleDecal
	if not target or not disc or not face or not ripple then
		return
	end
	local now = os.clock()
	-- the ring breathes and turns; a ripple leaves it every 1.4 s
	local breath = 1 + 0.06 * math.sin(now * 3.2)
	local size = target.radius * 2 * breath
	disc.Size = Vector3.new(size, 0.05, size)
	disc.CFrame = CFrame.new(target.position + Vector3.new(0, LIFT + 0.04, 0))
		* CFrame.Angles(0, now * 0.6, 0)
	face.Transparency = 0.05 + 0.15 * (0.5 + 0.5 * math.sin(now * 3.2))
	local phase = (now % 1.4) / 1.4
	local ripplePart = ripple.Parent
	if ripplePart and ripplePart:IsA("BasePart") then
		local grow = target.radius * 2 * (1 + phase * 0.9)
		ripplePart.Size = Vector3.new(grow, 0.05, grow)
		ripplePart.CFrame = CFrame.new(target.position + Vector3.new(0, LIFT + 0.02, 0))
	end
	ripple.Transparency = 0.3 + 0.7 * phase
	local arrow = boardArrow
	if arrow then
		arrow.Position = UDim2.new(0.5, 0, 0, 38 + math.floor(8 * math.abs(math.sin(now * 4))))
	end
	-- the trail is cut again only when the player has moved
	local here = root()
	if
		here
		and (not drawnFrom or (here.Position - drawnFrom).Magnitude > REDRAW_MOVE)
		and now - drawnAt > REDRAW_SECONDS
	then
		drawnFrom = here.Position
		drawnAt = now
		draw()
	end
end

--- Guide the player along `route` (points in the world, along the hub's walks; the LAST point is the
--- target) or nil: nothing. `label` is the word over the target ("THROW HERE"), `radius` the ring's size.
--- The same route again changes nothing.
function GuidePath.set(route: { Vector3 }?, label: string?, radius: number?)
	if not route or #route == 0 then
		if current then
			current = nil
			drawnFrom = nil
			if folder then
				folder.Parent = nil
			end
			for _, entry in segments do
				entry.beam.Enabled = false
			end
			if stepConnection then
				stepConnection:Disconnect()
				stepConnection = nil
			end
		end
		return
	end
	local word = label or ""
	local r = radius or 4
	local parts = {}
	for _, p in route do
		table.insert(parts, `{math.floor(p.X * 2)},{math.floor(p.Z * 2)}`)
	end
	local key = `{table.concat(parts, ";")}|{word}|{r}`
	if current and current.key == key then
		return
	end
	make()
	if folder and folder.Parent ~= workspace then
		folder.Parent = workspace
	end
	-- every point on the ground, once; then the corners rounded
	local grounded: { Vector3 } = {}
	for _, p in route do
		table.insert(grounded, ground(Vector3.new(p.X, p.Y + 2, p.Z)))
	end
	if #grounded == 1 then
		local here = root()
		table.insert(grounded, 1, if here then ground(here.Position) else grounded[1])
	end
	local target = grounded[#grounded]
	-- the rounded route, then a point every STEP studs, each dropped onto the ground (a single long beam cut
	-- through raised walks: found in play)
	local smooth = rounded(grounded)
	local dense: { Vector3 } = { smooth[1] }
	for i = 2, #smooth do
		local a, b = smooth[i - 1], smooth[i]
		local run = flat(b - a).Magnitude
		local pieces = math.max(1, math.ceil(run / STEP))
		for k = 1, pieces - 1 do
			local q = a:Lerp(b, k / pieces)
			table.insert(dense, ground(Vector3.new(q.X, math.max(a.Y, b.Y) + 2, q.Z)))
		end
		table.insert(dense, b)
	end
	current = {
		route = dense,
		position = target,
		label = word,
		radius = r,
		key = key,
	}
	if boardLabel then
		boardLabel.Text = word
		-- the word floats over the ring: low over a pedestal (a big stage target can carry it higher)
		local gui = boardLabel.Parent
		if gui and gui:IsA("BillboardGui") then
			gui.StudsOffsetWorldSpace = Vector3.new(0, math.max(4.2, r * 1.4), 0)
		end
	end
	if column then
		column.Width0 = r * 1.1
		column.Width1 = r * 1.1
	end
	drawnFrom = nil
	if not stepConnection then
		stepConnection = RunService.RenderStepped:Connect(step)
	end
end

--- Where the guide points in the world now (nil when nowhere).
function GuidePath.target(): Vector3?
	return if current then current.position else nil
end

--- The ground under a point, for a target given from the air (a prompt's anchor, a stage spot).
function GuidePath.ground(at: Vector3): Vector3
	return ground(at)
end

return GuidePath
