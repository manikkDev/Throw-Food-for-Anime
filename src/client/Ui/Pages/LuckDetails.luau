--!strict
-- LuckDetails - LUCKY THROW: what one Lucky Throw changes, next to a normal throw (UI v6.5, owner 2026-11-29:
-- the throw spot's luck card's DETAILS opened the Store; the owner showed another game's "Super Lucky Throw"
-- sheet, normal throw next to lucky throw for every chance, and asked for it in our look with the rarity words
-- "flashy and shiny").
--
-- Every number is the roll's own rule (Core/Roll) for the zone the next throw is aimed at, at the luck the player
-- holds now: NORMAL at that luck, LUCKY at that luck x LuckyThrowLuck (capped at Luck.Max) with the rarity floor
-- LuckyFloor, exactly as ThrowService rolls a Lucky Throw. Mutations follow luck (LuckScale) and a running
-- Festival; sizes never do (Roll.variant gets no luck scale for them), and the sheet says SAME.
--
-- The motion is the page's own, and only while it is open: every rarity / mutation word wears its colours as a
-- gradient that turns (UiFx's loop), and a band of light sweeps across the words, row after row, top to bottom.
-- Legendary and up get twinkling stars beside the word.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Roll = require(ReplicatedStorage.Shared.Core.Roll)
local Prices = require(script.Parent.Parent.Prices)
local Screens = require(script.Parent.Parent.Screens)
local Theme = require(script.Parent.Parent.Theme)
local UiFx = require(script.Parent.Parent.UiFx)
local Types = require(script.Parent.Types)

local MAPS = Lookup.of(Config)
local T = Config.Throw
local LUCK_BOOST = "LuckyThrow1" -- the product the throw spot's card sells (ThrowController LUCK_BOOST)

local LuckDetails = { name = "LuckDetails" } :: Types.Page

local WHITE = Color3.new(1, 1, 1)
local UP = Color3.fromHex("22C55E") -- a chance a Lucky Throw raises
local SAME = Color3.fromHex("5C628F") -- a chance it leaves alone
local DOWN = Color3.fromHex("E0526B") -- a chance it lowers or skips
local SOFT = Color3.fromHex("C9CDF5")
local LUCK_GREEN = Color3.fromHex("22C55E")
local OWNED_TEAL = Color3.fromHex("1597A8")
local CELL_GOLD = { Color3.fromHex("FFE680"), Color3.fromHex("F59E0B") }
local CELL_DIM = { Color3.fromHex("6B7099"), Color3.fromHex("3A3F70") }

-- the sweep of light over the words: one band crosses a word in SWEEP_CROSS s, rows start SWEEP_STEP s apart
-- top to bottom, and the whole list goes round every SWEEP_CYCLE s
local SWEEP_CROSS = 0.9
local SWEEP_STEP = 0.11
local SWEEP_CYCLE = 3.6

-- the mutation words' own colour runs (the rest of a mutation's look is Theme.MUTATION)
local MUTATION_RUNS: { [string]: { Color3 } } = {
	Galaxy = {
		Color3.fromHex("8B5CF6"),
		Color3.fromHex("FF5AD9"),
		Color3.fromHex("38BDF8"),
		Color3.fromHex("C4B5FD"),
	},
	Lightning = {
		Color3.fromHex("FFF06A"),
		Color3.fromHex("7DD3FC"),
		WHITE,
		Color3.fromHex("38BDF8"),
	},
	Flame = {
		Color3.fromHex("FFE066"),
		Color3.fromHex("FF8A1F"),
		Color3.fromHex("FF3D2E"),
		Color3.fromHex("FFB020"),
	},
	Golden = {
		Color3.fromHex("FFF6C2"),
		Color3.fromHex("FFC93C"),
		Color3.fromHex("FF9F1C"),
		Color3.fromHex("FFE680"),
	},
}
-- how fast a word's colours turn (degrees a second): rarer turns faster
local SPIN: { [string]: number } = {
	Common = 25,
	Uncommon = 35,
	Rare = 55,
	Epic = 80,
	Legendary = 110,
	Mythic = 160,
	Secret = 220,
}
local STARRED: { [string]: boolean } =
	{ Legendary = true, Mythic = true, Secret = true, Galaxy = true }

type Line = {
	key: string,
	name: string,
	header: boolean,
	normal: number,
	lucky: number,
	color: Color3?,
	run: { Color3 }?,
	spin: number,
	stars: boolean,
	same: boolean?,
}

local ctx: Types.Ctx
local gui: ScreenGui
local rows: Screens.RowSet
local boost: any = nil
local gleams: { { label: TextLabel, gradient: UIGradient, order: number } } = {}
local sweeping: RBXScriptConnection? = nil
local opensAt = 0

-- rarities the zone holds, least rare first (the way a player reads up to the prize)
local RARITIES: { string } = {}
for name in Config.Rarities do
	table.insert(RARITIES, name)
end
table.sort(RARITIES, function(a, b)
	return Config.Rarities[a].Order < Config.Rarities[b].Order
end)

local function lighten(c: Color3, k: number): Color3
	return c:Lerp(WHITE, k)
end

-- a colour run for a rarity word: its tier's moving colours from Rare up, else its own colour, light and back
local function rarityRun(rarity: string): { Color3 }
	local tier = UiFx.tierColours(rarity)
	if tier and #tier >= 2 then
		local out = {}
		for _, c in tier do
			table.insert(out, lighten(c, 0.42))
		end
		return out
	end
	local base = Theme.rarity(rarity)
	return { lighten(base, 0.8), lighten(base, 0.3), lighten(base, 0.55), lighten(base, 0.85) }
end

local function sequence(colours: { Color3 }): ColorSequence
	local points = {}
	local n = #colours
	for i, c in colours do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / math.max(n - 1, 1), c))
	end
	if n == 1 then
		table.insert(points, ColorSequenceKeypoint.new(1, colours[1]))
	end
	return ColorSequence.new(points)
end

-- the chances of one variant table (Mutations or Sizes), as Roll.variant cuts the roll: rarest first,
-- each band capped by what the rarer ones left. `scaled` = luck moves them (mutations).
local function variantChances(
	variants: { any },
	luck: number,
	mult: number,
	scaled: boolean
): ({ number }, number)
	local acc = 0
	local out = {}
	for i, variant in variants do
		local scale = if scaled then 1 + (math.max(1, luck) - 1) * (variant.LuckScale or 0) else 1
		local p = math.clamp(variant.Chance * scale * mult, 0, 1 - acc)
		acc += p
		out[i] = p
	end
	return out, math.max(0, 1 - acc)
end

local function boostText(line: Line): (string, Color3)
	if line.same then
		return "SAME", SAME
	end
	if line.lucky <= 0 and line.normal > 0 then
		return "SKIP", DOWN
	end
	if line.normal <= 0 then
		return if line.lucky > 0 then "NEW!" else "-", if line.lucky > 0 then UP else SAME
	end
	local ratio = line.lucky / line.normal
	if math.abs(ratio - 1) < 0.005 then
		return "SAME", SAME
	end
	local text = if ratio >= 100
		then "x" .. Format.short(ratio)
		elseif ratio >= 10 then "x" .. tostring(math.floor(ratio + 0.5))
		else Format.mult(ratio)
	return text, if ratio > 1 then UP else DOWN
end

-- the word's colours as a turning gradient (the label ships a TextShade gradient: it becomes the run)
local function dressWord(label: TextLabel, line: Line)
	local shade = label:FindFirstChild("TextShade")
	local gradient: UIGradient
	if shade and shade:IsA("UIGradient") then
		gradient = shade
	else
		gradient = Instance.new("UIGradient")
		gradient.Name = "TextShade"
		gradient.Parent = label
	end
	label.TextColor3 = WHITE
	gradient.Transparency = NumberSequence.new(0)
	gradient.Color = sequence(line.run or { WHITE })
	gradient.Rotation = 0
	UiFx.spinGradient(gradient, line.spin)
end

-- a white copy of the word over it, shown only where a band of light passes
local function addGleam(label: TextLabel, order: number)
	local gleam = Instance.new("TextLabel")
	gleam.Name = "Gleam"
	gleam.BackgroundTransparency = 1
	gleam.Size = UDim2.fromScale(1, 1)
	gleam.FontFace = label.FontFace
	gleam.TextSize = label.TextSize
	gleam.TextScaled = label.TextScaled
	gleam.TextXAlignment = label.TextXAlignment
	gleam.TextYAlignment = label.TextYAlignment
	gleam.TextColor3 = WHITE
	gleam.Text = label.Text
	gleam.ZIndex = label.ZIndex + 1
	for _, child in label:GetChildren() do
		if child:IsA("UITextSizeConstraint") or child:IsA("UIPadding") then
			child:Clone().Parent = gleam
		end
	end
	local band = Instance.new("UIGradient")
	band.Rotation = 20
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.05),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Offset = Vector2.new(-1.2, 0)
	band.Parent = gleam
	gleam.Parent = label
	-- the word's size follows Roblox's shrink-to-fit: keep the copy on the same size
	label:GetPropertyChangedSignal("TextSize"):Connect(function()
		gleam.TextSize = label.TextSize
	end)
	label:GetPropertyChangedSignal("Text"):Connect(function()
		gleam.Text = label.Text
	end)
	table.insert(gleams, { label = gleam, gradient = band, order = order })
end

-- twinkling stars beside the word (UiFx twinkles anything named Sparkle*)
local function addStars(label: TextLabel)
	local function star(name: string, side: number, x: number, y: number, rot: number)
		local s = Instance.new("ImageLabel")
		s.Name = name
		s.BackgroundTransparency = 1
		s.Size = UDim2.fromOffset(side, side)
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Position = UDim2.new(0, x, 0.5, y)
		s.Rotation = rot
		s.ImageColor3 = Color3.fromHex("FFF3B8")
		s.ZIndex = label.ZIndex + 2
		Screens.setIcon(s, "IconStar")
		s.Parent = label
		return s
	end
	local a = star("Sparkle1", 14, 0, -10, 12)
	local b = star("Sparkle2", 10, 0, 9, -10)
	local function place()
		-- TextBounds is in SCREEN px, a child's offset in the label's own (UIScale'd) px
		local own = label.Size.X.Offset
		local k = if own > 0 and label.AbsoluteSize.X > 0 then own / label.AbsoluteSize.X else 1
		local bounds = label.TextBounds.X * k
		local right = (
			if label.TextXAlignment == Enum.TextXAlignment.Left then bounds else (own + bounds) / 2
		) + 6
		a.Position = UDim2.new(0, right + 2, 0.5, -9)
		b.Position = UDim2.new(0, right + 14, 0.5, 8)
	end
	label:GetPropertyChangedSignal("TextBounds"):Connect(place)
	label:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
	UiFx.scan(label)
end

local function setCell(row: GuiObject, colours: { Color3 }, transparency: number)
	local cell = Screens.frame(row, "LuckyCell")
	cell.BackgroundColor3 = WHITE
	cell.BackgroundTransparency = transparency
	local gradient = cell:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = sequence(colours)
	end
end

local function lines(): (string, number, number, { Line })
	local throw = Knit.GetController("ThrowController") :: any
	local hud = Knit.GetController("HudController") :: any
	local zoneIndex: number = throw:AimZone()
	local zone = Config.Zones[zoneIndex]
	local zoneCharacters = MAPS.zoneCharacters[zone.Id]
	local luck: number = hud:CurrentLuck()
	local lucky = math.min(Config.Luck.Max, luck * T.LuckyThrowLuck)

	local out: { Line } = {}
	local function header(key: string, text: string)
		table.insert(out, {
			key = key,
			name = text,
			header = true,
			normal = 0,
			lucky = 0,
			spin = 0,
			stars = false,
		})
	end

	header("h_heroes", "HEROES IN THIS ZONE")
	local normalR = Roll.rarityChances(Config, zoneCharacters, luck, nil)
	local luckyR = Roll.rarityChances(Config, zoneCharacters, lucky, T.LuckyFloor)
	for _, name in RARITIES do
		if normalR[name] ~= nil then
			table.insert(out, {
				key = "r_" .. name,
				name = name:upper(),
				header = false,
				normal = normalR[name],
				lucky = luckyR[name] or 0,
				color = Theme.rarity(name),
				run = rarityRun(name),
				spin = SPIN[name] or 40,
				stars = STARRED[name] == true,
			})
		end
	end

	-- a Festival multiplies mutations on both throws, exactly as EventService:MutationMult does
	local env = (Knit.GetController("StateController") :: any).Env
	local festival = if env and env.festival == true then Config.Events.FestivalMutationMult else 1
	header("h_mutations", if festival > 1 then `MUTATIONS  (FESTIVAL x{festival})` else "MUTATIONS")
	local mutN, noneN = variantChances(Config.Mutations, luck, festival, true)
	local mutL, noneL = variantChances(Config.Mutations, lucky, festival, true)
	table.insert(out, {
		key = "m_none",
		name = "NO MUTATION",
		header = false,
		normal = noneN,
		lucky = noneL,
		color = Color3.fromHex("C9CDF5"),
		run = { Color3.fromHex("E6E8FF"), Color3.fromHex("A9AEDB"), Color3.fromHex("E6E8FF") },
		spin = 20,
		stars = false,
	})
	-- least rare first, like the heroes
	for i = #Config.Mutations, 1, -1 do
		local variant = Config.Mutations[i]
		local colour = Theme.mutation(variant.Name)
		table.insert(out, {
			key = "m_" .. variant.Name,
			name = `{variant.Name:upper()} x{variant.IncomeMult}`,
			header = false,
			normal = mutN[i],
			lucky = mutL[i],
			color = colour,
			run = MUTATION_RUNS[variant.Name]
				or { lighten(colour, 0.5), colour, lighten(colour, 0.5) },
			spin = 60 + 30 * (#Config.Mutations - i),
			stars = STARRED[variant.Name] == true,
		})
	end

	header("h_sizes", "SIZES  (LUCK NEVER CHANGES THESE)")
	local sizes, noneS = variantChances(Config.Sizes, luck, 1, false)
	local plain = { Color3.fromHex("FFFFFF"), Color3.fromHex("C9CDF5"), Color3.fromHex("FFFFFF") }
	table.insert(out, {
		key = "s_none",
		name = "NORMAL SIZE",
		header = false,
		normal = noneS,
		lucky = noneS,
		color = Color3.fromHex("C9CDF5"),
		run = plain,
		spin = 20,
		stars = false,
		same = true,
	})
	for i = #Config.Sizes, 1, -1 do
		local variant = Config.Sizes[i]
		table.insert(out, {
			key = "s_" .. variant.Name,
			name = `{variant.Name:upper()} x{variant.IncomeMult}`,
			header = false,
			normal = sizes[i],
			lucky = sizes[i],
			color = Color3.fromHex("7DD3FC"),
			run = {
				Color3.fromHex("E0F2FE"),
				Color3.fromHex("7DD3FC"),
				Color3.fromHex("38BDF8"),
				Color3.fromHex("E0F2FE"),
			},
			spin = 30 + 15 * (#Config.Sizes - i),
			stars = false,
			same = true,
		})
	end
	return zone.Name, luck, lucky, out
end

function LuckDetails.render(state: any)
	if not state then
		return
	end
	local zoneName, luck, lucky, list = lines()
	Screens.label(gui, "LuckZone").Text = zoneName
	Screens.label(gui, "LuckFrom").Text = Format.mult(luck)
	Screens.label(gui, "LuckTo").Text = Format.mult(lucky)

	local throws = state.luckyThrows or 0
	local armed = (Knit.GetController("ThrowController") :: any):LuckyArmed()
	-- what the player holds, as a chip: green while one is switched on for the next throw
	Screens.label(gui, "OwnedText").Text = if armed
		then "ON: NEXT THROW"
		elseif throws > 0 then `YOU OWN {Format.short(throws)}`
		else "NONE OWNED YET"
	Screens.tint(
		Screens.frame(gui, "OwnedChip"),
		if armed then LUCK_GREEN elseif throws > 0 then OWNED_TEAL else SAME
	)

	local keys: { string } = {}
	local byKey: { [string]: Line } = {}
	for _, line in list do
		table.insert(keys, line.key)
		byKey[line.key] = line
	end
	local order = 0
	Screens.syncRows(rows, keys, function(row: GuiObject, key: string, _, isNew: boolean)
		local line = byKey[key]
		local name = Screens.label(row, "Name")
		name.Text = line.name
		if line.header then
			if isNew then
				-- a gold section title across the whole row: none of the chance columns
				Screens.tint(row, Color3.fromHex("161A4E"))
				for _, part in { "Gem", "Normal", "Arrow", "LuckyCell", "BoostChipCell" } do
					local child = row:FindFirstChild(part, true)
					if child and child:IsA("GuiObject") then
						child.Visible = false
					end
				end
				name.Position = UDim2.new(0, 16, 0.5, 0)
				name.Size = UDim2.new(1, -32, name.Size.Y.Scale, name.Size.Y.Offset)
				name.TextColor3 = Theme.BUY
			end
			return
		end
		order += 1
		if isNew then
			Screens.tint(Screens.frame(row, "Gem"), line.color)
			local arrow = row:FindFirstChild("Arrow", true)
			if arrow and arrow:IsA("GuiObject") then
				arrow.Rotation = 90
			end
			-- a wash of the word's colour from the left edge
			local face = row:FindFirstChild("Face")
			if face and line.color then
				local wash = Instance.new("Frame")
				wash.Name = "Wash"
				wash.BorderSizePixel = 0
				wash.BackgroundColor3 = line.color
				wash.Size = UDim2.fromScale(0.62, 1)
				wash.ZIndex = 0
				local corner = Instance.new("UICorner")
				corner.CornerRadius = UDim.new(0, 10)
				corner.Parent = wash
				local fade = Instance.new("UIGradient")
				fade.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.62),
					NumberSequenceKeypoint.new(1, 1),
				})
				fade.Parent = wash
				wash.Parent = face
			end
			dressWord(name, line)
			addGleam(name, order)
			if line.stars then
				addStars(name)
			end
		end
		Screens.label(row, "Normal").Text = Format.percent(line.normal)
		local luckyLabel = Screens.label(row, "Lucky")
		luckyLabel.Text = Format.percent(line.lucky)
		local text, colour = boostText(line)
		Screens.label(row, "BoostText").Text = text
		Screens.tint(Screens.frame(row, "BoostChip"), colour)
		if colour == UP then
			setCell(row, CELL_GOLD, 0.12)
			luckyLabel.TextColor3 = WHITE
		else
			setCell(row, CELL_DIM, 0.45)
			luckyLabel.TextColor3 = if colour == DOWN then Color3.fromHex("FFB3BF") else SOFT
		end
	end)
end

-- luck moves with server luck, the streak and the dry streak: keep it live
LuckDetails.tick = LuckDetails.render

local function sweep()
	local t = os.clock() - opensAt
	for _, g in gleams do
		if g.label.Parent == nil then
			continue
		end
		local local_ = (t - g.order * SWEEP_STEP) % SWEEP_CYCLE
		local x = if local_ < SWEEP_CROSS then -1.2 + 2.4 * (local_ / SWEEP_CROSS) else 1.2
		g.gradient.Offset = Vector2.new(x, 0)
	end
end

function LuckDetails.opened()
	opensAt = os.clock()
	if not sweeping then
		sweeping = RunService.RenderStepped:Connect(sweep)
	end
end

function LuckDetails.closed()
	if sweeping then
		sweeping:Disconnect()
		sweeping = nil
	end
end

function LuckDetails.init(context: Types.Ctx)
	ctx = context
	gui = Screens.get("LuckDetails")
	rows = Screens.rows(Screens.scroller(gui, "LuckRows"), "LuckRowTemplate")
	for _, row in Config.Monetization.Products do
		if row.Key == LUCK_BOOST then
			boost = row
		end
	end

	Screens.label(gui, "LuckMult").Text = `x{T.LuckyThrowLuck} LUCK`
	Screens.label(gui, "NormalHeadText").Text = "NORMAL"
	Screens.label(gui, "LuckyHeadText").Text = "LUCKY"
	local floor = T.LuckyFloor or "Epic"
	Screens.label(gui, "FloorText").Text = `NEVER BELOW {string.upper(floor)}`
	Screens.tint(Screens.frame(gui, "FloorChip"), Theme.rarity(floor))
	Screens.label(gui, "LuckNote").Text =
		"Chances are rounded, so they may not add up to exactly 100%."
	local arrow = gui:FindFirstChild("LuckYoursArrow", true)
	if arrow and arrow:IsA("GuiObject") then
		arrow.Rotation = 90
	end
	-- the big "x12 LUCK" in turning gold, with the same light sweeping over it
	local mult = Screens.label(gui, "LuckMult")
	dressWord(mult, {
		key = "mult",
		name = "",
		header = false,
		normal = 0,
		lucky = 0,
		run = {
			Color3.fromHex("FFF6C2"),
			Color3.fromHex("FFC93C"),
			Color3.fromHex("FF9F1C"),
			Color3.fromHex("FFE680"),
		},
		spin = 90,
		stars = false,
	})
	addGleam(mult, 0)
	-- the clover's light turns and breathes like a Legendary card
	local hero = gui:FindFirstChild("LuckHero", true)
	if hero then
		UiFx.setRarity(hero, "Legendary")
	end

	local buy = Screens.button(gui, "LuckBuy")
	if boost then
		-- what THIS player pays (Ui/Prices), never config's default price
		Prices.bind(Screens.label(gui, "LuckPrice"), boost)
	end
	buy.Activated:Connect(function()
		if boost then
			ctx.prompt(boost, false)
		end
	end)
end

return LuckDetails
