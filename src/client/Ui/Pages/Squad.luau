--!strict
-- Squad - every hero the player owns, on the plot or on the bench: place,
-- bench, fuse, sell, Equip Best and the auto-sell toggles. One row per hero
-- uid, created once and updated in place.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Income = require(ReplicatedStorage.Shared.Core.Income)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local SquadRules = require(ReplicatedStorage.Shared.Core.Squad)
local FuseMoment = require(script.Parent.Parent.FuseMoment)
local Moments = require(script.Parent.Parent.Moments)
local Screens = require(script.Parent.Parent.Screens)
local Theme = require(script.Parent.Parent.Theme)
local UiFx = require(script.Parent.Parent.UiFx)
local Viewports = require(script.Parent.Parent.Viewports)
local Types = require(script.Parent.Types)

local MAPS = Lookup.of(Config)

local Squad = { name = "Squad" } :: Types.Page

local ctx: Types.Ctx
local gui: ScreenGui
local list: ScrollingFrame
local rows: Screens.RowSet
local showBench = false
-- what each row showed last: a rise in stars is a fuse that landed
local seenStars: { [string]: number } = {}
local seenEarn: { [string]: number } = {}

local function incomeOf(state: any): (any) -> number
	local best = Income.best(Config, MAPS, state.heroes)
	return function(hero: any): number
		return Income.hero(Config, MAPS, hero, best)
	end
end

-- SELL cannot be undone, so it asks first: what the hero sells for and the
-- income the plot loses (a misclick must never cost a Legendary)
local function confirmSell(uid: string)
	local state = ctx.state()
	local hero = state and state.heroes[uid]
	if not hero then
		return
	end
	local character = MAPS.character[hero.id] or MAPS.premium[hero.id]
	local rarity = if character and character.Rarity then character.Rarity else "Premium"
	local earn = incomeOf(state)(hero)
	local value = Income.sellValue(Config, earn)
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local characters = assets and assets:FindFirstChild("Characters")
	local template = characters and characters:FindFirstChild(`Char_{hero.id}`)
	Moments.confirm({
		title = "SELL HERO",
		name = if character then character.Name else hero.id,
		tag = rarity,
		tagColor = Theme.rarity(rarity),
		model = template,
		rows = {
			{ label = "You get", to = `{Format.short(value)} yen`, icon = "IconYen" },
			{
				label = "Income",
				from = if hero.slot > 0 then `+{Format.short(earn)}/s` else nil,
				to = if hero.slot > 0 then "+0/s" else "in your backpack",
				icon = "IconPower",
			},
		},
		confirmText = "SELL",
		color = Theme.DANGER,
		onConfirm = function()
			ctx.fire("SquadAction", "sell", uid)
		end,
	})
end

-- (owner, 2026-11-28) a backpack hero's button is EQUIP: it goes to the HOTBAR, from where the
-- player holds it and sets it on a pedestal; one on the hotbar shows UNEQUIP (back to the backpack);
-- one on the plot BACKPACK. The server decides.
local function place(uid: string)
	local state = ctx.state()
	local hero = state and state.heroes[uid]
	if not hero then
		return
	end
	if hero.slot > 0 or hero.bar == true then
		ctx.fire("SquadAction", "bench", uid)
		return
	end
	ctx.fire("SquadAction", "equip", uid)
end

-- --------------------------------------------------------- the fuse moment --
-- A fuse that lands (the hero's stars went up in a snapshot) plays the full-screen
-- cinematic (Ui/FuseMoment: the cards gather, charge, burst, the fused card is
-- revealed); its card then flies onto this row's star badge, where the star
-- slams on (landOnRow): a flash over the card, rays and sparkles out of the
-- badge and a "+income" over the income line. The flying pieces live on the
-- ScreenGui itself in screen pixels, so they can leave the row and its scroller.
-- A fused row keeps a look of its own (fusedLook): a rim turning in its star
-- rank's colours just inside its frame and a sheen crossing it now and then.

local GOLD = Color3.fromHex("FFD45C")

local function overlay(className: string, at: Vector2, size: Vector2): GuiObject
	local made = Instance.new(className) :: GuiObject
	made.BackgroundTransparency = 1
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Position = UDim2.fromOffset(at.X, at.Y)
	made.Size = UDim2.fromOffset(size.X, size.Y)
	made.ZIndex = 50
	made.Parent = gui
	return made
end

local function centreOf(object: GuiObject): Vector2
	return object.AbsolutePosition + object.AbsoluteSize / 2
end

local function tween(
	object: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
)
	local t = TweenService:Create(
		object,
		TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out),
		goal
	)
	t:Play()
	return t
end

-- the fused row's look: a rim in its rank's colours turning just inside the
-- card's own frame (the rarity frame stays the card's border), and a sheen
-- crossing the face every few seconds. Nothing on a row with no stars.
local function fusedLook(row: GuiObject, stars: number)
	local face = Screens.frame(row, "Face")
	local rim = face:FindFirstChild("FusedRim")
	if stars <= 0 then
		if rim then
			rim:Destroy()
		end
		return
	end
	if rim and rim:GetAttribute("Stars") == stars then
		return
	end
	if rim then
		rim:Destroy()
	end
	local made = Instance.new("Frame")
	made.Name = "FusedRim"
	made:SetAttribute("Stars", stars)
	made.BackgroundTransparency = 1
	made.BorderSizePixel = 0
	made.AnchorPoint = Vector2.new(0.5, 0.5)
	made.Position = UDim2.fromScale(0.5, 0.5)
	made.Size = UDim2.new(1, -8, 1, -8)
	made.ZIndex = 4
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 12)
	round.Parent = made
	local stroke = Instance.new("UIStroke")
	stroke.Name = "Edge"
	stroke.Thickness = 2 + math.min(stars, 3)
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Parent = made
	local turn = Instance.new("UIGradient")
	turn.Name = "TierGradient"
	turn.Color = FuseMoment.sequence(stars)
	turn.Parent = stroke
	UiFx.spinGradient(turn, 60 + 30 * stars)
	-- the sheen: a pale band in the rank's colours sliding across the face, then a rest
	local sheen = Instance.new("Frame")
	sheen.Name = "Sheen"
	sheen.BackgroundColor3 = Color3.new(1, 1, 1)
	sheen.BackgroundTransparency = 0
	sheen.BorderSizePixel = 0
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.ZIndex = 4
	round:Clone().Parent = sheen
	local band = Instance.new("UIGradient")
	band.Rotation = 20
	band.Color = FuseMoment.sequence(stars)
	band.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.42, 1),
		NumberSequenceKeypoint.new(0.5, 0.72),
		NumberSequenceKeypoint.new(0.58, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	band.Offset = Vector2.new(-1, 0)
	band.Parent = sheen
	sheen.Parent = made
	TweenService:Create(
		band,
		TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 3),
		{ Offset = Vector2.new(1, 0) }
	):Play()
	made.Parent = face
end

-- the fused card has flown onto the row: the star slams onto the badge
local function landOnRow(row: GuiObject, gained: number)
	if not row.Parent or not row.Visible then
		return
	end
	local face = Screens.frame(row, "Face")
	local badge = Screens.frame(row, "FuseBadge")
	local star = Screens.image(badge, "Star")
	local income = Screens.label(row, "IncomeText")
	local starImage = Screens.icon("IconStar")
	Screens.sound("hero_place")

	-- a flash in gold over the card, fading
	local glow = Instance.new("Frame")
	glow.Name = "FuseGlow"
	glow.BackgroundColor3 = GOLD
	glow.BackgroundTransparency = 0.25
	glow.BorderSizePixel = 0
	glow.Size = UDim2.fromScale(1, 1)
	glow.ZIndex = 30
	local corner = face:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = glow
	end
	glow.Parent = face
	tween(glow, 0.5, { BackgroundTransparency = 1 }).Completed:Once(function()
		glow:Destroy()
	end)
	Screens.pop(face, 1.04)
	badge.Visible = true
	star.ImageTransparency = 0
	Screens.pop(badge, 1.9)
	-- rays out of the badge
	local at = centreOf(badge)
	local rays = overlay("ImageLabel", at, Vector2.new(30, 30)) :: ImageLabel
	rays.Image = Screens.icon("FxSunburst")
	rays.ImageColor3 = GOLD
	tween(rays, 0.6, { Size = UDim2.fromOffset(180, 180), Rotation = 120, ImageTransparency = 1 })
	Debris:AddItem(rays, 0.7)
	-- sparkle: little stars burst out of the badge
	for i = 1, 8 do
		local a = (i / 8) * math.pi * 2 + math.random() * 0.4
		local bit = overlay("ImageLabel", at, Vector2.new(16, 16)) :: ImageLabel
		bit.Image = starImage
		local to = at + Vector2.new(math.cos(a), math.sin(a)) * math.random(40, 70)
		tween(bit, 0.55, {
			Position = UDim2.fromOffset(to.X, to.Y),
			Size = UDim2.fromOffset(6, 6),
			ImageTransparency = 1,
			Rotation = math.random(-180, 180),
		})
		Debris:AddItem(bit, 0.6)
	end
	-- "+income" rises from the income line
	if gained > 0 then
		local from = centreOf(income)
		local pop = overlay("TextLabel", from, Vector2.new(220, 34)) :: TextLabel
		pop.Text = `+{Format.short(gained)}/s`
		pop.FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
		pop.TextSize = 28
		pop.TextColor3 = Color3.fromHex("DDF25A")
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromHex("0D0F2B")
		stroke.Parent = pop
		local scale = Instance.new("UIScale")
		scale.Scale = 0.4
		scale.Parent = pop
		tween(scale, 0.3, { Scale = 1.15 }, Enum.EasingStyle.Back)
		tween(pop, 1, { Position = UDim2.fromOffset(from.X, from.Y - 46) })
		task.delay(0.55, function()
			tween(pop, 0.45, { TextTransparency = 1 })
			tween(stroke, 0.45, { Transparency = 1 })
		end)
		Debris:AddItem(pop, 1.1)
	end
end

-- the whole moment for a fuse that landed on `row`
local function playFuse(row: GuiObject, hero: any, earnBefore: number, earn: number)
	local character = MAPS.character[hero.id] or MAPS.premium[hero.id]
	local rarity = if character and character.Rarity then character.Rarity else "Premium"
	FuseMoment.play({
		heroId = hero.id,
		name = if character then character.Name else hero.id,
		rarity = rarity,
		stars = hero.stars,
		maxStars = Config.Plot.MaxStars,
		count = Config.Plot.FuseCount,
		incomeFrom = earnBefore,
		incomeTo = earn,
		mult = Config.Plot.StarIncomeMult,
		target = Screens.frame(row, "FuseBadge"),
		landed = function()
			landOnRow(row, earn - earnBefore)
		end,
	})
end

local function setting(key: string)
	local state = ctx.state()
	if state then
		ctx.fire("SettingSet", key, state.settings[key] ~= true)
	end
end

function Squad.render(state: any)
	local income = incomeOf(state)
	local onPlot, onBench = SquadRules.counts(state.heroes)
	Screens.label(gui, "SlotCount").Text = `PLOT {onPlot}/{state.slots}`
	Screens.label(gui, "BenchCount").Text = `BACKPACK {onBench}/{state.benchSlots}`
	Screens.setButtonState(Screens.button(gui, "TabPlot"), if showBench then "idle" else "neutral")
	Screens.setButtonState(Screens.button(gui, "TabBench"), if showBench then "neutral" else "idle")
	local settings = state.settings
	Screens.setButtonState(
		Screens.button(gui, "AutoSellCommon"),
		if settings.autoSellCommon == true then "afford" else "idle"
	)
	Screens.setButtonState(
		Screens.button(gui, "AutoSellUncommon"),
		if settings.autoSellUncommon == true then "afford" else "idle"
	)

	local order = {}
	local earns: { [string]: number } = {}
	for uid, hero in state.heroes do
		earns[uid] = income(hero)
		table.insert(order, uid)
	end
	table.sort(order, function(a: string, b: string): boolean
		if earns[a] ~= earns[b] then
			return earns[a] > earns[b]
		end
		return a < b
	end)

	local plot = Config.Plot
	Screens.syncRows(rows, order, function(row: GuiObject, uid: string, _, isNew: boolean)
		local hero = state.heroes[uid]
		local character = MAPS.character[hero.id] or MAPS.premium[hero.id]
		local rarity = if character and character.Rarity then character.Rarity else "Premium"
		local placeButton = Screens.button(row, "PlaceButton")
		if isNew then
			placeButton.Activated:Connect(function()
				place(uid)
			end)
			Screens.button(row, "FuseButton").Activated:Connect(function()
				ctx.fire("SquadAction", "fuse", uid)
			end)
			Screens.button(row, "SellButton").Activated:Connect(function()
				confirmSell(uid)
			end)
			Screens.label(row, "HeroName").Text = if character then character.Name else hero.id
			Screens.label(row, "RarityText").Text = rarity:upper()
			Screens.tint(Screens.frame(row, "RarityTag"), Theme.rarity(rarity))
			Screens.frame(row, "SizeTagCell").Visible = hero.size ~= nil
			Screens.label(row, "SizeText").Text = if hero.size then hero.size:upper() else ""
			Screens.frame(row, "MutationTagCell").Visible = hero.mut ~= nil
			Screens.label(row, "MutationText").Text = if hero.mut then hero.mut:upper() else ""
			Screens.tint(Screens.frame(row, "MutationTag"), Theme.mutation(hero.mut))
			-- the portrait sits on a tile of its rarity colour (v4: replaces the thin rarity stripe)
			Screens.tint(Screens.frame(row, "PortraitTile"), Theme.rarity(rarity))
			-- v4.1: the card's frame and flares by rarity (gradient from Rare, turning from Epic)
			UiFx.styleCard(row, rarity)
			-- the whole face in its rarity's colour: gloss, shine, sparkles (owner 2026-11-28)
			UiFx.premiumFace(row, rarity)
			-- v4.3: the portrait tile carries the rarity's texture, shimmering
			UiFx.stylePortrait(Screens.frame(row, "PortraitTile"), rarity)
		end
		-- a fuse that landed: stars went up since this row last showed
		local before = seenStars[uid]
		if not isNew and before and hero.stars > before then
			playFuse(row, hero, seenEarn[uid] or earns[uid], earns[uid])
		end
		seenStars[uid] = hero.stars
		seenEarn[uid] = earns[uid]
		local benched = hero.slot <= 0
		row.Visible = benched == showBench
		if row.Visible then
			-- the 3D thumb is only built for rows the player can see
			Viewports.hero(Screens.viewport(row, "Thumb"), hero.id)
		end
		-- fused: one big gold star on the portrait corner, the fuse count on it from 2 up
		Screens.frame(row, "FuseBadge").Visible = hero.stars > 0
		-- and a look of its own: a rim in its star rank's colours, a sheen
		fusedLook(row, hero.stars)
		local count = Screens.label(row, "FuseCount")
		count.Text = if hero.stars > 1 then tostring(hero.stars) else ""
		count.Visible = hero.stars > 1
		Screens.label(row, "IncomeText").Text = `+{Format.short(earns[uid])}/s`
		local onBar = benched and hero.bar == true
		Screens.label(row, "LocationText").Text = if onBar
			then "ON HOTBAR"
			elseif benched then "IN BACKPACK"
			else `ON PLOT {hero.slot}`
		Screens.label(placeButton, "PlaceText").Text = if onBar
			then "UNEQUIP"
			elseif benched then "EQUIP"
			else "BACKPACK"
		Screens.setButtonState(
			placeButton,
			if benched and not onBar then "afford" else "neutral",
			nil,
			if benched and not onBar then "IconPlace" else "IconBench"
		)
		Screens.button(row, "FuseButton").Visible = SquadRules.fusePartners(
			state.heroes,
			uid,
			plot.FuseCount,
			plot.MaxStars
		) ~= nil
	end)
end

function Squad.init(context: Types.Ctx)
	ctx = context
	gui = Screens.get("Squad")
	list = Screens.scroller(gui, "HeroList")
	rows = Screens.rows(list, "HeroRowTemplate")

	local function tab(bench: boolean)
		showBench = bench
		list.CanvasPosition = Vector2.zero
		local state = ctx.state()
		if state then
			Squad.render(state)
		end
	end
	Screens.button(gui, "TabPlot").Activated:Connect(function()
		tab(false)
	end)
	Screens.button(gui, "TabBench").Activated:Connect(function()
		tab(true)
	end)
	Screens.button(gui, "AutoSellCommon").Activated:Connect(function()
		setting("autoSellCommon")
	end)
	Screens.button(gui, "AutoSellUncommon").Activated:Connect(function()
		setting("autoSellUncommon")
	end)
	Screens.button(gui, "EquipBest").Activated:Connect(function()
		ctx.fire("SquadAction", "equipBest")
	end)
end

return Squad
