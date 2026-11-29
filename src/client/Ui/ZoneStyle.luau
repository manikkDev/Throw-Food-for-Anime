--!strict
-- ZoneStyle - every location card in the Hero Index dressed in its own world's colours (owner, 2026-11-28: "give
-- the location section unique gradient borders with vfx styling, designs for each location according to their
-- theme"). Per zone (1..17, in lane order) three colours: the card's outline is a gradient of them that slowly
-- turns (faster and thicker when the card is picked), the progress fill takes the first, the wash under the name
-- the last; a shine crosses each card now and then and a few motes in the zone's colours drift up inside it.
-- Only while the Hero Index is open (`ZoneStyle.run` is given a function that says so).

local RunService = game:GetService("RunService")

local Screens = require(script.Parent.Screens)

local ZoneStyle = {}

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

-- (primary, light, dark) per zone, after each world's look
local PALETTES: { { Color3 } } = {
	{ hex("FF8A1F"), hex("FFD45A"), hex("2E9E4A") }, -- 1 Hidden Leaf Village: leaf orange, gold, forest
	{ hex("A35BFF"), hex("F0B3FF"), hex("1F8F6A") }, -- 2 Demon Slayer Corps: wisteria, blossom, haori green
	{ hex("1FA3FF"), hex("8FEFFF"), hex("F5B521") }, -- 3 Grand Line: sea, foam, treasure
	{ hex("2E6BFF"), hex("FF4A4A"), hex("FFE14D") }, -- 4 Hero Academy: hero blue, red, gold
	{ hex("2A4BFF"), hex("4BEAFF"), hex("0D1240") }, -- 5 Blue Lock: electric blue, cyan, night
	{ hex("2FBF71"), hex("C8FF5C"), hex("1E5E3A") }, -- 6 Clover Kingdom: clover, lime, grimoire
	{ hex("35D17F"), hex("FFE14D"), hex("176B48") }, -- 7 Hunter Exam: green, licence gold, jungle
	{ hex("6FD8FF"), hex("FFFFFF"), hex("3F6FE8") }, -- 8 Isekai Crossroads: ice, snow, portal
	{ hex("C49556"), hex("F0E0B8"), hex("5F7B3B") }, -- 9 Wall Maria: stone, plaster, scout green
	{ hex("FF5A1F"), hex("FFC21A"), hex("3A3A4A") }, -- 10 Public Safety: chainsaw orange, spark, steel
	{ hex("B33BFF"), hex("FF4DB8"), hex("FFD24A") }, -- 11 Bizarre Streets: menacing purple, pink, gold
	{ hex("FF6A1F"), hex("FFB347"), hex("1E1A30") }, -- 12 Shadow Council: ember neon, flame, basalt
	{ hex("FFD24A"), hex("FF3B3B"), hex("F5F5F5") }, -- 13 City Z: hero gold, cape red, white
	{ hex("FF9F1A"), hex("FFFFFF"), hex("2E2E3E") }, -- 14 Soul Society: captain orange, haori white, black
	{ hex("7A3BFF"), hex("3BD5FF"), hex("1A1240") }, -- 15 Gate of Shadows: shadow violet, rune cyan, dungeon
	{ hex("3B5BFF"), hex("FF3BD5"), hex("1BFFE0") }, -- 16 Shibuya: neon blue, magenta, teal
	{ hex("FF9F1A"), hex("FFE85A"), hex("3BA0FF") }, -- 17 Planet of Gods: aura orange, gold, sky
}

-- One bright TEXT colour per world for its tags on dark chips (owner, 2026-11-29: the Food Shop's WORLD tags
-- should tell the worlds apart). Each follows its world's look; neighbours are far apart, and every one is
-- light enough to read on the navy chip.
local TAGS: { Color3 } = {
	hex("FFA43B"), -- 1 Hidden Leaf Village: leaf orange
	hex("D29BFF"), -- 2 Demon Slayer Corps: wisteria
	hex("5CCBFF"), -- 3 Grand Line: sea blue
	hex("FF6B6B"), -- 4 Hero Academy: hero red
	hex("8FA2FF"), -- 5 Blue Lock: electric periwinkle
	hex("5BE38F"), -- 6 Clover Kingdom: clover green
	hex("FFE066"), -- 7 Hunter Exam: licence gold
	hex("C9F2FF"), -- 8 Isekai Crossroads: ice
	hex("E3BE85"), -- 9 Wall Maria: stone
	hex("FF7F4D"), -- 10 Public Safety: chainsaw orange
	hex("FF6FD0"), -- 11 Bizarre Streets: menacing pink
	hex("FFB566"), -- 12 Shadow Council: ember
	hex("FFF27A"), -- 13 City Z: hero yellow
	hex("F2F2F7"), -- 14 Soul Society: haori white
	hex("A98BFF"), -- 15 Gate of Shadows: shadow violet
	hex("3BF5DA"), -- 16 Shibuya: neon teal
	hex("FFC94A"), -- 17 Planet of Gods: aura gold
}

--- World `index`'s tag text colour (white past the table).
function ZoneStyle.tag(index: number): Color3
	return TAGS[index] or Color3.new(1, 1, 1)
end

local MOTES = 3

type Dress = {
	stroke: UIStroke?,
	turn: UIGradient?,
	motes: { ImageLabel },
	shine: Frame?,
	seed: number,
}
local dressed: { [GuiObject]: Dress } = {}

local function palette(index: number): { Color3 }
	return PALETTES[(index - 1) % #PALETTES + 1]
end

-- the outline (the card's own stroke, not the inner bevel) gets the zone's gradient
local function outlineOf(card: GuiObject): UIStroke?
	for _, child in card:GetChildren() do
		if child:IsA("UIStroke") and child.Name ~= "Bevel" then
			return child
		end
	end
	return nil
end

local function dress(card: GuiObject, index: number): Dress
	local made = dressed[card]
	if made then
		return made
	end
	local colours = palette(index)
	local stroke = outlineOf(card)
	local turn: UIGradient? = nil
	if stroke then
		stroke.Color = Color3.new(1, 1, 1) -- the gradient carries the colour
		turn = Instance.new("UIGradient")
		turn.Name = "ZoneTurn"
		turn.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, colours[1]),
			ColorSequenceKeypoint.new(0.35, colours[2]),
			ColorSequenceKeypoint.new(0.65, colours[3]),
			ColorSequenceKeypoint.new(1, colours[1]),
		})
		turn.Parent = stroke
	end
	-- the wash under the name, from clear to the zone's dark colour
	local wash = card:FindFirstChild("NameWash")
	local washGradient = wash and wash:FindFirstChildOfClass("UIGradient")
	if wash and wash:IsA("GuiObject") then
		wash.BackgroundColor3 = colours[3]
	end
	if washGradient then
		washGradient.Color =
			ColorSequence.new(colours[3]:Lerp(Color3.new(1, 1, 1), 0.2), colours[3])
	end
	-- motes: small twinkles in the zone's light colours, drifting up inside the card
	local motes = {}
	for i = 1, MOTES do
		local mote = Instance.new("ImageLabel")
		mote.Name = "ZoneMote"
		mote.BackgroundTransparency = 1
		mote.Image = Screens.icon("FxTwinkle")
		mote.ImageColor3 = if i % 2 == 0 then colours[2] else colours[1]
		mote.Size = UDim2.fromOffset(14 + 4 * i, 14 + 4 * i)
		mote.AnchorPoint = Vector2.new(0.5, 0.5)
		mote.ZIndex = 3
		mote.Active = false
		mote.Parent = card
		table.insert(motes, mote)
	end
	-- the shine: a slanted light bar crossing the card
	local shine = Instance.new("Frame")
	shine.Name = "ZoneShine"
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BorderSizePixel = 0
	shine.Size = UDim2.new(0, 26, 1.6, 0)
	shine.AnchorPoint = Vector2.new(0.5, 0.5)
	shine.Rotation = 20
	shine.ZIndex = 3
	shine.Active = false
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Rotation = 0
	fade.Parent = shine
	shine.Parent = card
	if card:IsA("GuiObject") then
		card.ClipsDescendants = true
	end
	made = { stroke = stroke, turn = turn, motes = motes, shine = shine, seed = index * 1.37 }
	dressed[card] = made
	return made
end

--- Dress location card `card` for zone `index`; `picked` = the selected card.
function ZoneStyle.apply(card: GuiObject, index: number, picked: boolean)
	local made = dress(card, index)
	local colours = palette(index)
	if made.stroke then
		made.stroke.Color = Color3.new(1, 1, 1)
		made.stroke.Thickness = if picked then 5 else 4
	end
	card:SetAttribute("ZonePicked", picked)
	local fill = card:FindFirstChild("Fill", true)
	if fill and fill:IsA("GuiObject") then
		fill.BackgroundColor3 = colours[1]
		local gradient = fill:FindFirstChildOfClass("UIGradient")
		if gradient then
			gradient.Color = ColorSequence.new(colours[2], colours[1])
			fill.BackgroundColor3 = Color3.new(1, 1, 1)
		end
	end
end

--- Animate every dressed card while `isOpen()` says the page is up: the outlines turn, the motes rise, the
--- shines cross. One connection for all of them.
function ZoneStyle.run(isOpen: () -> boolean)
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		if not isOpen() then
			return
		end
		local now = os.clock()
		for card, made in dressed do
			if not card.Parent then
				dressed[card] = nil
				continue
			end
			local picked = card:GetAttribute("ZonePicked") == true
			if made.turn then
				made.turn.Rotation = (now * (if picked then 90 else 35) + made.seed * 60) % 360
			end
			for i, mote in made.motes do
				local u = ((now * 0.18) + made.seed + i / #made.motes) % 1
				local x = 0.12 + 0.76 * ((math.sin(made.seed * 7 + i * 2.3) + 1) / 2)
				mote.Position = UDim2.fromScale(x + 0.04 * math.sin(now * 2 + i), 1.05 - u * 1.1)
				mote.ImageTransparency = 0.15 + 0.85 * math.abs(u - 0.5) * 2
				mote.Rotation = (now * 40 + i * 30) % 360
			end
			local shine = made.shine
			if shine then
				-- one crossing every 4 s, each card at its own moment
				local u = ((now + made.seed * 2.1) % 4) / 0.8
				shine.Visible = u < 1
				shine.Position = UDim2.fromScale(-0.2 + 1.4 * math.clamp(u, 0, 1), 0.5)
			end
		end
	end)
	return connection
end

return ZoneStyle
