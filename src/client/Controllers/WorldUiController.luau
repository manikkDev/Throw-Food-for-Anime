--!strict
-- WorldUiController - the authored signs that live in the world: the three
-- leaderboards in the hub and the slot sign on the player's own plot.
--
-- The map's anchors are found by name (Workspace.Map.Hub.Board<X>,
-- Workspace.Map.Plots.Plot<i>.SlotSign); the guis are this client's own
-- clones, adorned to those parts. The plain text the server's blockout writes
-- on the same parts is switched off locally, on this client only. An anchor
-- that is missing (or replaced when the map is rebuilt) is looked for again
-- every couple of seconds: nothing here can error into gameplay.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local Screens = require(script.Parent.Parent.Ui.Screens)
local Sound = require(script.Parent.SoundController)

local ROWS = 10 -- Row1..10 ship in the Leaderboard tree
local RESCAN_SECONDS = 2
-- (plan 17) A board drawn as a live GUI costs ~170 draw calls (its strokes, gradients, corners and text), and
-- from the bases all three are in view: 514 of the 610 UI draw calls measured there. Further than FLAT_AT studs
-- a board is flattened into ONE CanvasGroup (one texture, ~3 draw calls, the same picture: its rows cannot be
-- read from there anyway); nearer than SHARP_AT it is the live GUI again, crisp, exactly as approved. Repaints
-- reach the rows through the group (Screens' lookups search by name).
local FLAT_AT = 70
local SHARP_AT = 55
local LOD_SECONDS = 0.25

-- board key (as the server sends it) -> its anchor part in the hub, its title
-- each board's own look: header colour, icon and subtitle (the v4 board ships gold + crown)
local BOARDS: { [string]: { anchor: string, title: string, colour: string, icon: string, sub: string } } =
	{
		yen = {
			anchor = "BoardYen",
			title = "MOST YEN",
			colour = "FFB13D",
			icon = "IconYenBig",
			sub = "Yen earned",
		},
		caught = {
			anchor = "BoardCaught",
			title = "MOST CAUGHT",
			colour = "38BDF8",
			icon = "IconSquadBig",
			sub = "Heroes caught",
		},
		rarest = {
			anchor = "BoardRarest",
			title = "RAREST CATCH",
			colour = "A855F7",
			icon = "IconCrownBig",
			sub = "Rarest hero caught",
		},
	}
-- the slot sign's pill: what it says decides its colour
local PILL_GREEN = Color3.fromHex("1FB46A")
local PILL_RED = Color3.fromHex("D93A48")
local PILL_GREY = Color3.fromHex("5B6390")
local PILL_GOLD = Color3.fromHex("F5A524")

local SIGN_FACES = { Enum.NormalId.Front, Enum.NormalId.Back }

-- THE STATION TAGS (design/plan/15-hub-districts-v2.md, 4.1): one authored tag over every hub station, in place of
-- the builders' emoji pills (the map's `Title` stays as the edit-mode fallback and is switched off here). Anchor
-- (Map.Hub.<name>) -> its icon, name, colour (the district's accent) and the prompt Action its status comes from
-- (MenuController:StationStatus()). The tag hangs at the anchor's attribute TagY (studs over the anchor's centre,
-- written by the district builders), else where the old title hung.
local STATIONS: {
	[string]: { icon: string, title: string, top: string, bottom: string, action: string },
} =
	{
		-- StationTag v2: each station wears its own colour (the game's window-header gradients, mp4.HEADERS), so the
		-- six read apart across the plaza; `bottom` is also the status pill's colour when it only informs ("6 HEROES")
		Shrine = {
			icon = "IconSummonBig",
			title = "SUMMON",
			top = "C27BFF",
			bottom = "7B3FF2",
			action = "summon",
		},
		FoodCart = {
			icon = "IconShopBig",
			title = "FOOD SHOP",
			top = "FFB13D",
			bottom = "FF6B3D",
			action = "food",
		},
		SellBooth = {
			icon = "IconSquadBig",
			title = "MY SQUAD",
			top = "4FC3FF",
			bottom = "2F6BFF",
			action = "squad",
		},
		DailyChest = {
			icon = "IconDailyBig",
			title = "DAILY REWARD",
			top = "FFE066",
			bottom = "FFA41B",
			action = "daily",
		},
		GiftBox = {
			icon = "IconGiftBig",
			title = "GIFTS",
			top = "FF7AC3",
			bottom = "E8358F",
			action = "gift",
		},
		IndexBoard = {
			icon = "IconIndexBig",
			title = "HERO INDEX",
			top = "4FE3D2",
			bottom = "1597A8",
			action = "index",
		},
	}
local TAG_CANVAS = Vector2.new(340, 164) -- the StationTag tree's authored size (tools/ui/screens_v59.py, v3)
local TAG_DEFAULT_Y = 3 -- studs over the anchor's top when nothing says where
local TAG_BOB = 0.1 -- studs the tag floats up and down
local TAG_SWEEP = 2.6 -- seconds between the lights sweeping across a READY pill
-- the tag's screen-pixel part (its Size.X.Offset) holds up to TAG_NEAR studs and is gone by TAG_FAR: further off it
-- shrinks like a real sign (two stations' tags ran into each other seen from the bases, about 100 studs away)
local TAG_NEAR, TAG_FAR = 60, 120
-- (plan 21, owner 2026-11-29: the badge was "too big and it grows even bigger when I move far away ... way more
-- bigger than the map") It was a FIXED 260 x 172 px billboard: a far plot got the pixels of a near one. Now it is
-- sized like a sign BADGE_STUDS across (smaller with distance), clamped between a readable minimum and a near
-- maximum, both a share of the screen's height (a phone and a monitor read alike).
local BADGE_CANVAS = Vector2.new(260, 172) -- the PlotBadge tree's authored size (tools/ui/screens_v58.py)
local BADGE_STUDS = 18
local BADGE_MIN, BADGE_MAX = 0.3, 0.42 -- of the screen's height, in px across
local BADGE_MIN_PX, BADGE_MIN_CAP = 110, 180 -- the minimum's floor and ceiling
local BADGE_POP = 0.25 -- seconds a tapped badge takes to spring back

type Badge = { gui: BillboardGui, at: Attachment, owner: number, fit: UIScale, tapped: number }
local STATUS_TONE = { ready = PILL_GREEN, wait = PILL_GREY }

type Mount = { part: BasePart, guis: { SurfaceGui } }
type Tag = {
	part: BasePart,
	gui: BillboardGui,
	scale: UIScale,
	chip: GuiObject, -- StatusChip (the pill), painted by tone
	cell: GuiObject, -- StatusChipCell (its holder: shown / hidden)
	shine: Frame?, -- the light that sweeps across a READY pill (made here)
	sweep: UIGradient?,
	breathe: { UIScale }, -- on the icon and its shadow: they breathe while READY
	badge: GuiObject?, -- the HUD's red "!" on the icon's corner while READY
	badgeY: number,
	glow: ImageLabel?,
	offset: Vector3, -- the tag's rest position over the anchor
	phase: number, -- each tag floats out of step with the others
	ready: boolean,
}

local WorldUiController = Knit.CreateController({
	Name = "WorldUiController",
	_state = nil :: any,
	_menu = nil :: any,
	_boards = {} :: { [string]: Mount },
	_tags = {} :: { [string]: Tag },
	_sign = nil :: Mount?,
	_badges = {} :: { [number]: any },
})

-- Put a clone of a SurfaceGui tree on one face of a part, keeping the tree's
-- proportions when the face has another shape (the content stays centred).
local function mount(part: BasePart, tree: string, face: Enum.NormalId): SurfaceGui?
	local gui = Screens.world(tree)
	if not gui or not gui:IsA("SurfaceGui") then
		return nil
	end
	local size = part.Size
	local width = if face == Enum.NormalId.Left or face == Enum.NormalId.Right
		then size.Z
		else size.X
	local height = if face == Enum.NormalId.Top or face == Enum.NormalId.Bottom
		then size.Z
		else size.Y
	local canvas = gui.CanvasSize
	if width > 0 and height > 0 then
		local wide = canvas.Y * width / height
		gui.CanvasSize = if wide >= canvas.X
			then Vector2.new(wide, canvas.Y)
			else Vector2.new(canvas.X, canvas.X * height / width)
	end
	gui.Face = face
	gui.Adornee = part
	gui.ResetOnSpawn = false
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return gui
end

local function unmount(made: Mount?)
	if made then
		for _, gui in made.guis do
			gui:Destroy()
		end
	end
end

-- a board's whole face into one CanvasGroup (on) or back to the live GUI (off); the SurfaceGui is ZIndexBehavior
-- Sibling, which a CanvasGroup needs to flatten
local function flatten(gui: LayerCollector, on: boolean)
	local frame = gui:FindFirstChild("CanvasFrame")
	if not frame then
		return
	end
	local group = frame:FindFirstChild("FlatBoard")
	if on and not group then
		local made = Instance.new("CanvasGroup")
		made.Name = "FlatBoard"
		made.Size = UDim2.fromScale(1, 1)
		made.BackgroundTransparency = 1
		made.BorderSizePixel = 0
		for _, child in frame:GetChildren() do
			if child:IsA("GuiObject") then
				child.Parent = made
			end
		end
		made.Parent = frame
	elseif not on and group then
		for _, child in group:GetChildren() do
			child.Parent = frame
		end
		group:Destroy()
	end
end

local function anchor(...: string): BasePart?
	local node: Instance? = workspace
	for _, name in { ... } do
		node = node and node:FindFirstChild(name)
	end
	return if node and node:IsA("BasePart") then node else nil
end

function WorldUiController:_paintBoard(key: string)
	local made = self._boards[key]
	if not made then
		return
	end
	local boards = self._state.Boards
	local data = if boards then boards[key] else nil
	local rows = if data and data.rows then data.rows else {}
	local look = BOARDS[key]
	local colour = Color3.fromHex(look.colour)
	for _, gui in made.guis do
		if not gui:GetAttribute("Painted") then
			gui:SetAttribute("Painted", true)
			pcall(function()
				Screens.tint(Screens.frame(gui, "BoardHeader"), colour)
				Screens.setIcon(Screens.image(gui, "BoardIcon"), look.icon)
				Screens.label(gui, "BoardSub").Text = look.sub
				-- every value pill wears the board's own icon and colour; every avatar is round in its ring
				for _, d in gui:GetDescendants() do
					if
						d:IsA("ImageLabel") and (d.Name == "ScoreIcon" or d.Name == "YouScoreIcon")
					then
						Screens.setIcon(d, look.icon)
					elseif d:IsA("TextLabel") and (d.Name == "Score" or d.Name == "YouScore") then
						d.TextColor3 = colour:Lerp(Color3.new(1, 1, 1), 0.25)
					elseif
						d:IsA("ImageLabel") and (d.Name == "Avatar" or d.Name == "YouAvatar")
					then
						local round = Instance.new("UICorner")
						round.CornerRadius = UDim.new(1, 0)
						round.Parent = d
					end
				end
			end)
		end
		Screens.label(gui, "BoardTitle").Text = if data and data.title
			then tostring(data.title)
			else BOARDS[key].title
		-- Leaderboard v3 (plan 15, 4.2; owner's review of v2): ten cards, every one up. A player's card shows
		-- the headshot in its ring and the value in a pill under the name; an empty one an empty ring with a "?"
		-- and OPEN SPOT (the first: BE THE FIRST!), so a quiet server never shows a dead board
		for index = 1, ROWS do
			local row = Screens.frame(gui, "Row" .. index)
			local entry = rows[index]
			row.Visible = true
			Screens.label(row, "RankText").Text = tostring(index)
			local name = Screens.label(row, "PlayerName")
			name.Text = if entry
				then tostring(entry.name)
				elseif index == 1 then "BE THE FIRST!"
				else "OPEN SPOT"
			name.TextTransparency = if entry then 0 else 0.45
			Screens.label(row, "Score").Text = if entry then tostring(entry.text) else ""
			Screens.frame(row, "ScoreCell").Visible = entry ~= nil
			Screens.label(row, "EmptyMark").Visible = entry == nil
			-- IconKey=PlayerHeadshot: the player's own thumbnail, not an icon
			Screens.image(row, "Avatar").Image = if entry and entry.userId
				then `rbxthumb://type=AvatarHeadShot&id={entry.userId}&w=150&h=150`
				else ""
		end
	end
	self:_paintYou(key)
end

-- the YOU bar: the viewer's name, headshot, rank among the ten and own value. Painted with the board and again on
-- every change of the viewer's state (their value can arrive after the board did)
function WorldUiController:_paintYou(key: string)
	local made = self._boards[key]
	if not made then
		return
	end
	local boards = self._state.Boards
	local data = if boards then boards[key] else nil
	local me = Players.LocalPlayer
	local myRank: number? = nil
	local myText: string? = nil
	for _, entry in (if data and data.rows then data.rows else {}) do
		if entry.userId == me.UserId then
			myRank = entry.rank
			myText = tostring(entry.text)
		end
	end
	for _, gui in made.guis do
		Screens.label(gui, "YouName").Text = me.Name
		Screens.image(gui, "YouAvatar").Image =
			`rbxthumb://type=AvatarHeadShot&id={me.UserId}&w=150&h=150`
		Screens.label(gui, "YouEmpty").Visible = false
		Screens.label(gui, "YouRank").Text = if myRank then `RANK #{myRank}` else "NOT IN TOP 10"
		Screens.tint(
			Screens.frame(gui, "YouRankChip"),
			if myRank then Color3.fromHex("1FB46A") else Color3.fromHex("5B64C9")
		)
		-- on the board: exactly what the viewer's card says (the board's stored value can differ from the save's in
		-- its last digit: "1 in 9,999,999" against "1 in 10,000,000", found in play); off it: the save's own value
		Screens.label(gui, "YouScore").Text = myText or self:_yours(key)
	end
end

-- the viewer's own value on a board, as the server's board writes it (LeaderboardService's `show`)
function WorldUiController:_yours(key: string): string
	local state = self._state.State
	if not state then
		return "-"
	end
	local ok, text = pcall(function(): string
		if key == "yen" then
			return Format.short(state.yenLifetime or 0) .. " yen"
		elseif key == "caught" then
			return Format.comma(state.stats.caught or 0)
		end
		local oneIn = state.stats.rarestOneIn or 0
		return if oneIn > 0 then Format.oneIn(oneIn) else "-"
	end)
	return if ok then text else "-"
end

-- ------------------------------------------------------------------ station tags --

-- where a station's tag hangs from its anchor's centre (world studs): the builder's TagOffset (a tag that must hang
-- in front of its station, like the summon hall's eave), else straight up by TagY, else the old title's height
local function tagOffset(part: BasePart): Vector3
	local offset = part:GetAttribute("TagOffset")
	if typeof(offset) == "Vector3" then
		return offset
	end
	local y = part:GetAttribute("TagY")
	if typeof(y) == "number" then
		return Vector3.new(0, y, 0)
	end
	local old = part:FindFirstChild("Title")
	if old and old:IsA("BillboardGui") and old.StudsOffsetWorldSpace.Y > 0 then
		return Vector3.new(0, old.StudsOffsetWorldSpace.Y, 0)
	end
	return Vector3.new(0, part.Size.Y / 2 + TAG_DEFAULT_Y, 0)
end

function WorldUiController:_mountTag(name: string, part: BasePart): Tag?
	local gui = Screens.world("StationTag")
	if not gui or not gui:IsA("BillboardGui") then
		if gui then
			gui:Destroy()
		end
		return nil
	end
	local look = STATIONS[name]
	local top = Color3.fromHex(look.top)
	-- the tag is sized from the camera (_fitTags); its canvas is authored in pixels and a UIScale fits it
	local canvas = gui:FindFirstChild("CanvasFrame") :: Frame?
	local scale = Instance.new("UIScale")
	if canvas then
		-- standing on the billboard's foot, so it stays on its TagY whatever size the far fade gives it
		canvas.AnchorPoint = Vector2.new(0.5, 1)
		canvas.Position = UDim2.fromScale(0.5, 1)
		canvas.Size = UDim2.fromOffset(TAG_CANVAS.X, TAG_CANVAS.Y)
		scale.Parent = canvas
	end
	local offset = tagOffset(part)
	gui.Adornee = part
	-- the pill's foot is the tag's anchor point: the tag stands ON the station's TagY
	gui.SizeOffset = Vector2.new(0, 0.5)
	gui.StudsOffsetWorldSpace = offset
	gui.ResetOnSpawn = false
	-- the name, shaded from white to the station's own light colour
	local label = Screens.label(gui, "StationName")
	label.Text = look.title
	local shade = label:FindFirstChild("TextShade")
	if shade and shade:IsA("UIGradient") then
		local tint = top:Lerp(Color3.new(1, 1, 1), 0.2)
		shade.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.45, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(1, tint),
		})
	end
	-- the icon and its shadow (the same picture, inked dark and set a little lower), both breathe while READY
	local breathe: { UIScale } = {}
	for _, key in { "StationIcon", "IconShadow" } do
		local image = gui:FindFirstChild(key, true)
		if image and image:IsA("ImageLabel") then
			Screens.setIcon(image, look.icon)
			local breath = Instance.new("UIScale")
			breath.Parent = image
			table.insert(breathe, breath)
		end
	end
	local glow = gui:FindFirstChild("IconGlow", true)
	if glow and glow:IsA("ImageLabel") then
		glow.ImageColor3 = top
		glow.Visible = false
	end
	local badge = gui:FindFirstChild("ReadyBadge", true) :: GuiObject?
	if badge then
		badge.Visible = false
	end
	-- the light that sweeps across a READY pill: a white layer over it, seen only through a narrow moving band
	local cell = Screens.frame(gui, "StatusChipCell")
	local shine = Instance.new("Frame")
	shine.Name = "PillShine"
	shine.Size = UDim2.fromScale(1, 1)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BorderSizePixel = 0
	shine.ZIndex = 20
	shine.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = shine
	local sweep = Instance.new("UIGradient")
	sweep.Rotation = 20
	sweep.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sweep.Offset = Vector2.new(-1, 0)
	sweep.Parent = shine
	shine.Parent = cell
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local old = part:FindFirstChild("Title")
	if old and (old:IsA("BillboardGui") or old:IsA("SurfaceGui")) then
		old.Enabled = false
	end
	return {
		part = part,
		gui = gui,
		scale = scale,
		chip = Screens.frame(gui, "StatusChip"),
		cell = cell,
		shine = shine,
		sweep = sweep,
		breathe = breathe,
		badge = badge,
		badgeY = if badge then badge.Position.Y.Offset else 0,
		glow = if glow and glow:IsA("ImageLabel") then glow else nil,
		offset = offset,
		phase = (#name * 1.7) % (2 * math.pi),
		ready = false,
	}
end

-- the status pill under each tag's name: what MenuController's badges know, shown where the station is. READY is
-- green (the icon wears the HUD's red "!", breathes and glows; a light sweeps across the pill), a time left is
-- slate, a count or a fact wears the station's own colour
function WorldUiController:_paintTags()
	local status = if self._menu then self._menu:StationStatus() else {}
	for name, tag in self._tags do
		local look = STATIONS[name]
		local say = status[look.action]
		tag.cell.Visible = say ~= nil
		tag.ready = say ~= nil and say.tone == "ready"
		if tag.glow then
			tag.glow.Visible = tag.ready
		end
		if tag.badge then
			tag.badge.Visible = tag.ready
		end
		if tag.shine then
			tag.shine.Visible = tag.ready
		end
		if say then
			Screens.label(tag.chip, "StatusText").Text = say.text
			Screens.tint(tag.chip, STATUS_TONE[say.tone] or Color3.fromHex(look.bottom))
		end
	end
end

-- a billboard sized in studs changes its pixel size with distance: keep each tag's canvas filling it, and give the
-- tags their small life (a gentle float; while READY the icon breathes, the badge bobs, the glow pulses and a light
-- sweeps across the pill). The size is worked out from the camera, NOT read from the billboard's AbsoluteSize: a tag
-- out of range or off the screen reports 0 or a bogus size (1505 px for one 1,000 studs away), so a tag coming back
-- into view drew a frame at a stale scale (the owner saw them "zooming in for a fraction of a second"). Bound after
-- the camera's own step, so the scale always matches the frame being drawn.
function WorldUiController:_fitTags()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local t = os.clock()
	local eye = camera.CFrame
	-- pixels per stud at a depth of one stud (FieldOfView is the vertical angle)
	local focal = camera.ViewportSize.Y / (2 * math.tan(math.rad(camera.FieldOfView) / 2))
	for _, tag in self._tags do
		local size = tag.gui.Size.X
		local depth = (tag.part.Position + tag.offset - eye.Position):Dot(eye.LookVector)
		if depth > 0.5 then
			local hold = math.clamp((TAG_FAR - depth) / (TAG_FAR - TAG_NEAR), 0, 1)
			tag.scale.Scale = (size.Scale * focal / depth + size.Offset * hold) / TAG_CANVAS.X
		end
		tag.gui.StudsOffsetWorldSpace = tag.offset
			+ Vector3.new(0, TAG_BOB * math.sin(t * 1.7 + tag.phase), 0)
		if tag.ready then
			local beat = 0.5 + 0.5 * math.sin(t * 3.2 + tag.phase) -- 0..1, about two seconds a breath
			for _, breath in tag.breathe do
				breath.Scale = 1 + 0.06 * beat
			end
			local badge = tag.badge
			if badge then
				local at = badge.Position
				badge.Position = UDim2.new(
					at.X.Scale,
					at.X.Offset,
					at.Y.Scale,
					tag.badgeY - 4 * math.abs(math.sin(t * 3.2 + tag.phase))
				)
			end
			if tag.glow then
				tag.glow.ImageTransparency = 0.55 - 0.25 * beat
			end
			if tag.sweep then
				-- one pass across the pill (0.8 s), then a rest
				local k = ((t + tag.phase) % TAG_SWEEP) / 0.8
				tag.sweep.Offset = Vector2.new(if k < 1 then -1 + 2 * k else 1, 0)
			end
		else
			for _, breath in tag.breathe do
				if breath.Scale ~= 1 then
					breath.Scale = 1
				end
			end
		end
	end
end

-- (plan 21) every plot badge's pixel size from this frame's camera (see BADGE_STUDS): run with the tags' fit
function WorldUiController:_fitBadges()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame
	local tall = camera.ViewportSize.Y
	local focal = tall / (2 * math.tan(math.rad(camera.FieldOfView) / 2))
	local least = math.clamp(BADGE_MIN * tall, BADGE_MIN_PX, BADGE_MIN_CAP)
	local most = math.max(least, BADGE_MAX * tall)
	for _, badge in self._badges do
		local depth = (badge.at.WorldPosition - eye.Position):Dot(eye.LookVector)
		if depth > 0.5 then
			local k = math.clamp(BADGE_STUDS * focal / depth, least, most) / BADGE_CANVAS.X
			-- a tapped badge dips and springs back
			local since = os.clock() - badge.tapped
			if since < BADGE_POP then
				k *= 0.9 + 0.1 * math.sin(since / BADGE_POP * math.pi / 2)
			end
			badge.fit.Scale = k
			badge.gui.Size = UDim2.fromOffset(BADGE_CANVAS.X * k, BADGE_CANVAS.Y * k)
		end
	end
end

-- far boards flat, near boards live (FLAT_AT / SHARP_AT), a few times a second
function WorldUiController:_lodBoards()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for _, made in self._boards do
		local distance = (made.part.Position - eye).Magnitude
		for _, gui in made.guis do
			local flat = gui:GetAttribute("Flat") == true
			if not flat and distance > FLAT_AT then
				flatten(gui, true)
				gui:SetAttribute("Flat", true)
			elseif flat and distance < SHARP_AT then
				flatten(gui, false)
				gui:SetAttribute("Flat", false)
			end
		end
	end
end

function WorldUiController:_paintSign()
	local made = self._sign
	local state = self._state.State
	if not made or not state then
		return
	end
	local bonus = state.bonusSlots or 0
	local cost = Progress.nextSlotCost(Config, state.slots, bonus)
	-- the next slot opens with a zone: until then the sign names the zone, not a price
	local lock = Progress.lock(
		{ Zone = Progress.nextSlotZone(Config, state.slots, bonus) },
		state.bestZone or 1,
		state.rebirth or 0
	)
	-- UI v5.8 (owner: "simple, readable"): the slot to buy, its price, one pill that says what to do
	for _, gui in made.guis do
		Screens.label(gui, "FromTo").Text = if not cost
			then "ALL SLOTS OPEN"
			else `NEW SLOT {state.slots + 1}`
		Screens.label(gui, "Price").Text = if cost then Format.short(cost) else "MAX"
		local pill = Screens.frame(gui, "BuyPill")
		local prompt = Screens.label(gui, "BuyPrompt")
		if not cost then
			prompt.Text = "MAX SLOTS"
			Screens.tint(pill, PILL_GOLD)
		elseif lock and lock.zone then
			prompt.Text = `OPENS AT ZONE {lock.zone}`
			Screens.tint(pill, PILL_GREY)
		elseif state.yen >= cost then
			prompt.Text = "PRESS E TO BUY"
			Screens.tint(pill, PILL_GREEN)
		else
			prompt.Text = `NEED {Format.short(cost - state.yen)}`
			Screens.tint(pill, PILL_RED)
		end
	end
end

-- THE PLOT BADGE (owner, 2026-11-28, after the reference): over every owned plot, the owner's avatar in
-- a gold ring, their name and what the plot earns a second. A BillboardGui on an Attachment in the
-- Terrain over the middle of the plot's pedestals (made here, this client's only).
local BADGE_HEIGHT = 30 -- studs over the pedestals' tops: above the heroes' nameplates

local function plotCentre(index: number): Vector3?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	local plot = plots and plots:FindFirstChild("Plot" .. index)
	local pedestals = plot and plot:FindFirstChild("Pedestals")
	if not pedestals then
		return nil
	end
	local sum, count, top = Vector3.zero, 0, -math.huge
	for _, pedestal in pedestals:GetChildren() do
		if pedestal:IsA("BasePart") then
			sum += pedestal.Position
			count += 1
			top = math.max(top, pedestal.Position.Y + pedestal.Size.Y / 2)
		end
	end
	if count == 0 then
		return nil
	end
	local middle = sum / count
	return Vector3.new(middle.X, top + BADGE_HEIGHT, middle.Z)
end

function WorldUiController:_badge(index: number, plot: any?)
	local made = self._badges[index]
	if not plot or not plot.owner then
		if made then
			made.gui:Destroy()
			made.at:Destroy()
			self._badges[index] = nil
		end
		return
	end
	if not made then
		local centre = plotCentre(index)
		local gui = Screens.world("PlotBadge")
		if not centre or not gui or not gui:IsA("BillboardGui") then
			if gui then
				gui:Destroy()
			end
			return
		end
		local at = Instance.new("Attachment")
		at.Name = "PlotBadge" .. index
		at.Parent = workspace.Terrain
		at.WorldPosition = centre
		gui.Adornee = at
		gui.ResetOnSpawn = false
		-- (plan 21) sized from the camera every frame (_fitBadges): the authored canvas, scaled by a UIScale from
		-- its top-left corner, fills a billboard whose pixel size follows the distance
		local fit = Instance.new("UIScale")
		fit.Name = "Fit"
		local canvas = gui:FindFirstChild("CanvasFrame")
		if canvas and canvas:IsA("GuiObject") then
			canvas.AnchorPoint = Vector2.zero
			canvas.Position = UDim2.new()
			canvas.Size = UDim2.fromOffset(BADGE_CANVAS.X, BADGE_CANVAS.Y)
			fit.Parent = canvas
			-- (owner, 2026-11-29: "when I click it I should get teleported to my map properly smoothly") the whole
			-- badge is a button: to that base's entrance under a fade
			local tap = Instance.new("TextButton")
			tap.Name = "Tap"
			tap.BackgroundTransparency = 1
			tap.Text = ""
			tap.AutoButtonColor = false
			tap.Size = UDim2.fromScale(1, 1)
			tap.ZIndex = 50
			tap.Parent = canvas
			tap.Activated:Connect(function()
				local throw = Knit.GetController("ThrowController") :: any
				local badge = self._badges[index]
				if throw:GoBase(index) and badge then
					Sound:Play("ui_click")
					badge.tapped = os.clock()
				end
			end)
		end
		gui.Active = true
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		local avatar = Screens.image(gui, "Avatar")
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = avatar
		made = { gui = gui, at = at, owner = 0, fit = fit, tapped = 0 }
		self._badges[index] = made
	end
	local badge = made :: Badge
	if badge.owner ~= plot.owner then
		badge.owner = plot.owner
		-- the headshot comes through the rbxthumb scheme: no web call, a transparent background
		Screens.image(badge.gui, "Avatar").Image =
			`rbxthumb://type=AvatarHeadShot&id={plot.owner}&w=150&h=150`
	end
	Screens.label(badge.gui, "PlayerName").Text = tostring(plot.name or "")
	Screens.label(badge.gui, "YenPerSecond").Text = `+{Format.short(plot.income or 0)}/s`
end

-- find the anchors (again): mount what appeared, drop what went away
function WorldUiController:_scan()
	-- a plot badge whose pedestals had not streamed in yet
	for index, plot in self._state.Plots do
		if plot and plot.owner and not self._badges[index] then
			self:_badge(index, plot)
		end
	end
	for name in STATIONS do
		local part = anchor("Map", "Hub", name)
		local tag = self._tags[name]
		-- an anchor that went away, was replaced, or was given a new tag place by a rebuild: mount again
		if tag and (tag.part ~= part or tag.gui.StudsOffsetWorldSpace ~= tagOffset(tag.part)) then
			tag.gui:Destroy()
			self._tags[name] = nil
			tag = nil
		end
		if part and not tag then
			self._tags[name] = self:_mountTag(name, part)
		end
	end
	self:_paintTags()

	for key, board in BOARDS do
		local part = anchor("Map", "Hub", board.anchor)
		local made = self._boards[key]
		if made and made.part ~= part then
			unmount(made)
			self._boards[key] = nil
			made = nil
		end
		if part and not made then
			local old = part:FindFirstChild("Board")
			-- the blockout's own board faces Back; ours goes where it was
			local face = if old and old:IsA("SurfaceGui") then old.Face else Enum.NormalId.Back
			local gui = mount(part, "Leaderboard", face)
			if gui then
				if old and old:IsA("SurfaceGui") then
					old.Enabled = false
				end
				self._boards[key] = { part = part, guis = { gui } }
				self:_paintBoard(key)
			end
		end
	end

	local state = self._state.State
	local part = if state and state.plot
		then anchor("Map", "Plots", "Plot" .. state.plot, "SlotSign")
		else nil
	local sign = self._sign
	if sign and sign.part ~= part then
		unmount(sign)
		self._sign = nil
		sign = nil
	end
	if part and not sign then
		local guis = {}
		for _, face in SIGN_FACES do
			local gui = mount(part, "SlotSign", face)
			if gui then
				table.insert(guis, gui)
			end
		end
		if #guis > 0 then
			local old = part:FindFirstChild("Title")
			-- the map's own title (a billboard on the blockout, a face GUI on the kit sign)
			-- would draw through ours
			if old and (old:IsA("BillboardGui") or old:IsA("SurfaceGui")) then
				old.Enabled = false
			end
			self._sign = { part = part, guis = guis }
			self:_paintSign()
		end
	end
end

function WorldUiController:KnitStart()
	self._state = Knit.GetController("StateController")
	self._menu = Knit.GetController("MenuController")
	Screens.init()

	self._state.BoardsChanged:Connect(function()
		for key in BOARDS do
			self:_paintBoard(key)
		end
	end)
	self._state:Observe(function()
		self:_paintSign()
		-- the boards' YOU bar shows the viewer's own value: it can arrive after the boards were painted (found in
		-- play: the bar read "-" until the next board refresh)
		for key in BOARDS do
			self:_paintYou(key)
		end
	end)
	self._state.Ticked:Connect(function()
		self:_paintSign()
		self:_paintTags()
	end)
	local nextLod = 0
	-- the tags' scale from this frame's camera: after the camera has moved (Camera priority + 1)
	-- (pre-release audit, I10) the fit runs every frame: an error is reported once, not 60 times a second
	local lastTagError: string? = nil
	RunService:BindToRenderStep("StationTagFit", Enum.RenderPriority.Camera.Value + 1, function()
		local ok, err = pcall(self._fitTags, self)
		if ok then
			ok, err = pcall(self._fitBadges, self)
		end
		if not ok then
			local text = tostring(err)
			if text ~= lastTagError then
				lastTagError = text
				warn(`[WorldUiController] tag fit failed inert: {text}`)
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now >= nextLod then
			nextLod = now + LOD_SECONDS
			local ok, err = pcall(self._lodBoards, self)
			if not ok then
				warn(`[WorldUiController] board detail failed inert: {err}`)
			end
		end
	end)
	self._state:ObservePlots(function(index: number, plot: any?)
		local ok, err = pcall(function()
			self:_badge(index, plot)
		end)
		if not ok then
			warn(`[WorldUiController] plot badge failed inert: {err}`)
		end
	end)

	task.spawn(function()
		while true do
			local ok, err = pcall(function()
				self:_scan()
			end)
			if not ok then
				warn(`[WorldUiController] scan failed inert: {err}`)
			end
			task.wait(RESCAN_SECONDS)
		end
	end)
end

return WorldUiController
