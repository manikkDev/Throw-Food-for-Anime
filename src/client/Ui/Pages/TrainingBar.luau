--!strict
-- TrainingBar - shown while the player trains on a ground (UI v5.6): the LEVEL bar across the
-- bottom, STOP over it, the title (the rank) and the power per rep on its ends. A HUD overlay, not
-- a page. The ground's own name is NOT repeated here (its board in the world shows it;
-- TrainingController hides the StationTitle).
--
-- A LEVEL (Core/Levels) is Power shown in short steps: ten levels to a title, the first ones a
-- few reps each. Every rep slides the bar to its new fill and flashes its frame (the rep's own
-- "+N" is TrainingController's RepPop); a new level empties the bar, pops the number and rings; a
-- new title raises the top banner (ctx.levelUp). When the next gear tier is affordable the
-- UPGRADE READY card (UI v6.3) slides in right of the game (tap = STOP + the upgrade's dialog),
-- with a chime the first time; a new piece of gear (bought anywhere) is an
-- unboxing reward (ctx.reward) with its model, never a banner or a toast.
--
-- The 2x TRAINING card (plan 16, owner 2026-11-28): the timed boost (TrainBoost5m, a few Robux, can
-- be bought again to add time) offered while the player trains. It slides in from the left a moment
-- after a session starts, in the open space left of the trainee (never over the game or the bar);
-- its X puts it away until the next session. While the boost runs it counts down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)

local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Guide = require(ReplicatedStorage.Shared.Core.Guide)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Levels = require(ReplicatedStorage.Shared.Core.Levels)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local Prices = require(script.Parent.Parent.Prices)
local Screens = require(script.Parent.Parent.Screens)
local StoreText = require(script.Parent.Parent.StoreText)
local GroundLook = require(script.Parent.Parent.GroundLook)
local UiFx = require(script.Parent.Parent.UiFx)
local Types = require(script.Parent.Types)

local TrainingBar = { name = "TrainingBar", overlay = true } :: Types.Page

local POWER_BLUE = Color3.fromHex("5CC8FF")
local GEAR_GOLD = Color3.fromHex("FFC83D")
local FILL = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local GLOW = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local ctx: Types.Ctx
local gui: ScreenGui
local lastPower: number? = nil
local lastRank: number? = nil
local lastLevel: number? = nil
local lastGear: number? = nil
local fillTween: Tween? = nil
local barStroke: UIStroke? = nil
local barStrokeColor = Color3.new(1, 1, 1)
local barStrokeThick = 2
local readyFor: number? = nil -- the gear tier the UPGRADE READY chime last rang for

-- the 2x TRAINING card
local BOOST_KEY = "TrainBoost5m"
local SLIDE_IN = TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local SLIDE_OUT = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local boostProduct: any = nil
local boostCard: GuiObject? = nil
local boostHome = UDim2.new()
local boostShown = false
local boostDismissed = false

-- (plan 21, owner 2026-11-29: Roblox's chat / mic buttons covered the card on a phone, "bring it towards the left
-- more so it won't block the view") The card's home is worked out from the HUD's REAL left column, not this
-- screen's centred 16:9 canvas (on a wide phone that left it far from the column, under the top bar): its top on
-- the column's top (which keeps clear of Roblox's buttons), BOOST_GAP canvas px right of it.
local BOOST_GAP = 14
local function placeBoost()
	local card = boostCard
	local holder = card and card.Parent
	local hud = Screens.get("HUD")
	local column = hud and hud:FindFirstChild("LeftColumn", true)
	if
		not card
		or not holder
		or not holder:IsA("GuiObject")
		or not column
		or not column:IsA("GuiObject")
		or holder.Size.X.Offset <= 0
	then
		return
	end
	-- screen px per canvas px of the card's holder (its UIScale included)
	local per = holder.AbsoluteSize.X / holder.Size.X.Offset
	if per <= 0 or column.AbsoluteSize.X <= 0 then
		return
	end
	local x = (column.AbsolutePosition.X + column.AbsoluteSize.X - holder.AbsolutePosition.X) / per
		+ BOOST_GAP
	local y = (column.AbsolutePosition.Y - holder.AbsolutePosition.Y) / per
	local home = UDim2.fromOffset(math.floor(x + 0.5), math.floor(y + 0.5))
	if home ~= boostHome then
		boostHome = home
		if boostShown then
			card.Position = home
		end
	end
end

-- slide the card in from the screen's left edge, or back out
local function showBoost(on: boolean)
	local card = boostCard
	if not card or boostShown == on then
		return
	end
	if on then
		placeBoost()
	end
	boostShown = on
	local away = boostHome - UDim2.fromOffset(card.AbsolutePosition.X + card.AbsoluteSize.X + 40, 0)
	if on then
		card.Position = away
		card.Visible = true
		TweenService:Create(card, SLIDE_IN, { Position = boostHome }):Play()
	else
		local tween = TweenService:Create(card, SLIDE_OUT, { Position = away })
		tween.Completed:Connect(function()
			if not boostShown then
				card.Visible = false
			end
		end)
		tween:Play()
	end
end

-- the card's words: what the boost gives, and the time left while it runs
local function dressBoost(state: any, now: number)
	if not boostCard or not boostProduct then
		return
	end
	local left = (tonumber(state.doubleTrainUntil) or 0) - now
	Screens.label(gui, "TrainBoostTitle").Text = "x2 POWER"
	Screens.label(gui, "TrainBoostSub").Text = if left > 0
		then `ON  {Screens.clock(left)} LEFT`
		else `FOR {boostProduct.Minutes} MIN`
end

-- THE UPGRADE READY CARD (UI v6.3, owner 2026-11-29: the old pill over STOP "looks very lame", sat in the way and
-- "jittery float"ed: it scaled its own text 1 -> 1.05 on a loop, a pixel step at a time). A gold card right of the
-- game (tools/ui/screens_v63.py): the next gear, what it gives per rep, a tap = STOP and the upgrade's dialog.
-- It slides in with a flash; resting, ONLY THE LIGHT MOVES, every frame and eased (rays turn, the glow and the halo
-- breathe, a shine sweeps across now and then, a ring pulses out of the arrow badge): nothing with text on it is
-- scaled or moved while it rests.
local CARD_SLIDE = 56 -- canvas px it slides in from (from the right)
local CARD_IN = TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CARD_OUT = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local FLASH = TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RAYS_TURN = 26 -- degrees per second
local BREATHE = 2.1 -- radians per second
local SHINE_EVERY, SHINE_CROSS = 3.4, 1.1 -- seconds
local RING_EVERY, RING_GROW = 1.7, 1.25 -- seconds: a ring every RING_EVERY, growing for RING_GROW
-- on a phone the card grows (its words are at the smallest legible size at 1), about its top-left corner, never
-- past the HUD's right column (x 1184 on a 16:9 canvas; a wider screen gives half its extra width on this side)
local CARD_PHONE = 1.22
local COLUMN_LEFT, COLUMN_GAP = 1184, 10
type Card = {
	button: GuiButton,
	home: UDim2,
	scale: UIScale,
	flash: Frame,
	rays: ImageLabel,
	glow: ImageLabel,
	halo: ImageLabel,
	shine: UIGradient?,
	arrow: GuiObject,
	ring: ImageLabel,
	shown: boolean,
	started: number,
	moving: Tween?,
	size: number,
}
local upCard: Card? = nil

local function smooth(x: number): number
	return x * x * (3 - 2 * x)
end

-- one frame of the resting card: only light moves
local function stepCard()
	local c = upCard
	if not c or not c.shown or not gui.Enabled then
		return
	end
	local t = os.clock() - c.started
	local breathe = 0.5 + 0.5 * math.sin(t * BREATHE)
	c.rays.Rotation = (t * RAYS_TURN) % 360
	c.glow.ImageTransparency = 0.05 + 0.3 * (1 - breathe)
	c.halo.ImageTransparency = 0.12 + 0.36 * (1 - breathe)
	local shine = c.shine
	if shine then
		local phase = t % SHINE_EVERY
		local x = if phase < SHINE_CROSS then -1.3 + 2.6 * smooth(phase / SHINE_CROSS) else 1.3
		shine.Offset = Vector2.new(x, 0)
	end
	-- the ring out of the arrow badge: grows from the badge's size and fades
	local r = (t % RING_EVERY) / RING_GROW
	if r < 1 then
		local side = c.arrow.Size.X.Offset * (1 + 1.1 * smooth(r))
		c.ring.Size = UDim2.fromOffset(side, side)
		c.ring.ImageTransparency = 0.15 + 0.85 * r
		c.ring.Visible = true
	else
		c.ring.Visible = false
	end
end

-- the card's words: the next gear and what a rep gives with it
local function dressCard(state: any)
	local nextRow = Config.Training.Equipment[(state.gear or 0) + 1]
	if not nextRow then
		return
	end
	Screens.label(gui, "UpgradeName").Text = nextRow.Name
	Screens.label(gui, "UpgradeGainText").Text = `+{Format.short(nextRow.PowerPerRep)} / REP`
end

-- the card's resting scale: 1, or bigger on a phone as far as the room on its right allows
local function cardSize(c: Card): number
	if not Screens.isPhone() then
		return 1
	end
	local right = COLUMN_LEFT - COLUMN_GAP + Screens.extraWidth() / 2
	local width = c.button.Size.X.Offset
	local room = (right - c.home.X.Offset) / width
	return math.clamp(room, 1, CARD_PHONE)
end

-- slide the card in (a flash, the light starts) or out
local function showReady(on: boolean)
	local c = upCard
	if not c or c.shown == on then
		return
	end
	c.shown = on
	if c.moving then
		c.moving:Cancel()
		c.moving = nil
	end
	local away = c.home + UDim2.fromOffset(CARD_SLIDE, 0)
	if on then
		c.button.Position = away
		c.size = cardSize(c)
		c.scale.Scale = 0.82 * c.size
		c.button.Visible = true
		c.started = os.clock()
		local slide = TweenService:Create(c.button, CARD_IN, { Position = c.home })
		c.moving = slide
		slide.Completed:Connect(function()
			if c.moving == slide then
				c.moving = nil
			end
		end)
		slide:Play()
		TweenService:Create(c.scale, CARD_IN, { Scale = c.size }):Play()
		c.flash.BackgroundTransparency = 0.1
		c.flash.Visible = true
		TweenService:Create(c.flash, FLASH, { BackgroundTransparency = 1 }):Play()
		stepCard()
	else
		local slide = TweenService:Create(c.button, CARD_OUT, { Position = away })
		TweenService:Create(c.scale, CARD_OUT, { Scale = 0.9 * c.size }):Play()
		c.moving = slide
		slide.Completed:Connect(function(status)
			if status == Enum.PlaybackState.Completed and not c.shown then
				c.button.Visible = false
			end
		end)
		slide:Play()
	end
end

-- find the card's parts and give it its runtime pieces (the flash, the ring)
local function initCard()
	local button = gui:FindFirstChild("UpgradeCard", true)
	if not (button and button:IsA("GuiButton")) then
		return
	end
	local face = Screens.frame(button, "UpgradeFace")
	local arrow = Screens.frame(button, "UpgradeArrow")
	local scale = Instance.new("UIScale")
	scale.Name = "EnterScale"
	scale.Parent = button
	-- the flash: a white sheet over the face's shape, faded out on entry
	local flash = Instance.new("Frame")
	flash.Name = "UpgradeFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.new(1, 1, 1)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = arrow.ZIndex + 2
	flash.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 20)
	corner.Parent = flash
	flash.Parent = face
	-- the ring that pulses out of the arrow badge (under it, round its centre)
	local ring = Instance.new("ImageLabel")
	ring.Name = "UpgradeRing"
	ring.BackgroundTransparency = 1
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = UDim2.fromScale(0.5, 0.5)
	ring.Size = arrow.Size
	ring.ImageColor3 = Color3.fromHex("86EFAC")
	ring.ZIndex = arrow.ZIndex - 1
	ring.Visible = false
	ring.Parent = arrow
	Screens.setIcon(ring, "FxRing")
	local shine = Screens.frame(button, "UpgradeShine"):FindFirstChildOfClass("UIGradient")
	upCard = {
		button = button,
		home = button.Position,
		scale = scale,
		flash = flash,
		rays = Screens.image(button, "UpgradeRays"),
		glow = Screens.image(button, "UpgradeIconGlow"),
		halo = Screens.image(button, "UpgradeHalo"),
		shine = shine,
		arrow = arrow,
		ring = ring,
		shown = false,
		started = 0,
		moving = nil,
		size = 1,
	}
	-- a phone layout pass (rotation, a resize): the resting card takes its new size at once
	Screens.PhoneLaid:Connect(function()
		local c = upCard
		if c and c.shown and not c.moving then
			c.size = cardSize(c)
			c.scale.Scale = c.size
		end
	end)
	button.Visible = false
	-- a tap: leave the ground, then the upgrade's own dialog (UpgradeController: what changes, the price, CONFIRM).
	-- The upgrade never happens mid-session: the court it shows can change with the gear.
	button.Activated:Connect(function()
		ctx.fire("TrainSet", false)
		task.delay(0.45, function()
			local ok, upgrades = pcall(function()
				return Knit.GetController("UpgradeController")
			end)
			if ok and upgrades and (upgrades :: any).OfferGear then
				(upgrades :: any):OfferGear()
			end
		end)
	end)
	RunService.RenderStepped:Connect(stepCard)
end

-- the bar slides to its new fill (Screens.fill's geometry, tweened)
local function slideFill(fraction: number)
	local fill = Screens.frame(Screens.frame(gui, "LevelBar"), "Fill")
	local f = math.clamp(fraction, 0, 1)
	fill.Visible = f > 0.005
	if fillTween then
		fillTween:Cancel()
	end
	local goal = UDim2.new(f, -6 * f, 1, -6)
	if not gui.Enabled then
		fill.Size = goal
		return
	end
	local tween = TweenService:Create(fill, FILL, { Size = goal })
	fillTween = tween
	tween:Play()
end

-- the bar's white frame flashes power blue and settles back
local function glow(colour: Color3?)
	local stroke = barStroke
	if not stroke then
		return
	end
	stroke.Color = colour or POWER_BLUE
	stroke.Thickness = barStrokeThick + 2
	TweenService:Create(stroke, GLOW, { Color = barStrokeColor, Thickness = barStrokeThick }):Play()
end

-- the bar, from the newest Power known (the tick's runs ahead of the state snapshot: reading one
-- for the number and the other for the fill showed a level the bar had not reached)
local function showLevel(power: number)
	local level = Levels.of(Config, power)
	Screens.label(gui, "TitleName").Text = level.title:upper()
	slideFill(level.progress)
	Screens.label(gui, "LevelText").Text = `LEVEL {level.level}`
	Screens.label(gui, "LevelCount").Text = `{Format.short(power)} / {Format.short(level.to)}`
end

-- every server tick: a rep landed if power went up while training
local function onTick(_yen: number, power: number)
	local state = ctx.state()
	local rank = Progress.rank(Config, power).index
	if state and state.training == true and lastPower and power > lastPower then
		-- (the "+N" of the rep is TrainingController's RepPop; the strip only glows)
		glow()
		local level = Levels.of(Config, power)
		if lastLevel and level.level > lastLevel then
			-- a new level: the bar starts again from empty, the number pops, a bright ring
			local fill = Screens.frame(Screens.frame(gui, "LevelBar"), "Fill")
			if fillTween then
				fillTween:Cancel()
			end
			fill.Size = UDim2.new(0, 0, 1, -6)
			Screens.pop(Screens.label(gui, "LevelText"), 1.45)
			glow(GEAR_GOLD)
			-- (the sound, the flash and the zoom are TrainingController:_levelUp)
		end
		if lastRank and rank > lastRank then
			local name = Config.Training.Ranks[rank].Name:upper()
			Screens.label(gui, "TitleName").Text = name
			Screens.pop(Screens.frame(gui, "TitleChip"), 1.35)
			ctx.levelUp("NEW TITLE!", name, POWER_BLUE)
		end
		showLevel(power)
	end
	lastPower = power
	lastRank = rank
	lastLevel = Levels.of(Config, power).level
end

function TrainingBar.render(state: any)
	-- a new piece of gear (bought anywhere): the unboxing reward with its model
	if lastGear and state.gear > lastGear then
		local bought = Config.Training.Equipment[state.gear]
		if bought then
			ctx.reward({
				title = "NEW GEAR!",
				name = bought.Name,
				sub = `+{Format.short(bought.PowerPerRep)} Power per rep`,
				chips = {
					{
						text = `+{Format.short(bought.PowerPerRep)} Power per rep`,
						icon = "IconPower",
					},
					{
						text = GroundLook.tag(state.gear),
						icon = "IconTrain",
					},
				},
				model = GroundLook.display(state.gear),
				image = "IconTrainBig",
				color = GEAR_GOLD,
			})
		end
	end
	lastGear = state.gear
	local training = state.training == true
	if gui.Enabled ~= training then
		gui.Enabled = training
		-- a session starts: the 2x TRAINING card comes in after a moment (not on top of the start)
		boostDismissed = false
		if training then
			task.delay(1.5, function()
				local now = ctx.state()
				-- (not while the beginner guide runs: owner, 2026-11-28, "we can show that later")
				if
					now
					and now.training == true
					and not boostDismissed
					and not Guide.active(now)
				then
					showBoost(true)
				end
			end)
		else
			boostShown = false
			if boostCard then
				boostCard.Visible = false
			end
			-- the UPGRADE READY card goes with the session (the next one slides it in again)
			local c = upCard
			if c then
				if c.moving then
					c.moving:Cancel()
					c.moving = nil
				end
				c.shown = false
				c.button.Visible = false
			end
		end
	end
	if not training then
		return
	end
	local serverNow = workspace:GetServerTimeNow()
	dressBoost(state, serverNow)
	local double = state.passes ~= nil and state.passes.DoubleTraining == true
	showLevel(math.max(state.power, lastPower or 0))
	-- muscle memory: x4 while below the player's own record (after a rebirth)
	local catchingUp = Progress.catchingUp(state.power, state.powerRecord or state.power)
	local boosted = (tonumber(state.doubleTrainUntil) or 0) > serverNow
	local perRep =
		Progress.powerPerRep(Config, state.gear, double, state.rebirth or 0, catchingUp, boosted)
	Screens.label(gui, "PowerPerRep").Text = if catchingUp
		then `+{Format.short(perRep)} / REP  X{Config.Training.MuscleMemory}`
		else `+{Format.short(perRep)} / REP`

	local cost = Progress.nextGearCost(Config, state.gear)
	-- (owner, 2026-11-29: not while the beginner guide runs: the player should train a little and press STOP as
	-- the guide says, not wander off to the upgrade)
	local ready = cost ~= nil and state.yen >= cost and not Guide.active(state)
	if ready then
		dressCard(state)
	end
	showReady(ready)
	if ready and readyFor ~= state.gear then
		readyFor = state.gear
		Screens.sound("upgrade_ready")
	end
end

-- power climbs every rep: follow it while training
TrainingBar.tick = TrainingBar.render

function TrainingBar.init(context: Types.Ctx)
	ctx = context
	gui = Screens.get("TrainingBar")
	gui.Enabled = false
	for _, name in { "TitleName", "LevelText", "LevelCount", "PowerPerRep" } do
		Screens.label(gui, name).Text = ""
	end
	-- the training mini-game HUD (UI v4): the station's controller fills these in;
	-- they start empty, and PERFECT! and the combo start hidden
	Screens.label(gui, "StationTitle").Text = ""
	Screens.label(gui, "RepPower").Text = ""
	Screens.label(gui, "Combo").Text = ""
	Screens.label(gui, "Combo").Visible = false
	Screens.label(gui, "PerfectLabel").Visible = false
	local bar = Screens.frame(gui, "LevelBar")
	barStroke = bar:FindFirstChildOfClass("UIStroke")
	if barStroke then
		barStrokeColor = barStroke.Color
		barStrokeThick = barStroke.Thickness
	end
	initCard()
	-- the 2x TRAINING card: price, buy (Roblox's dialog; the grant is the server's receipt), X to put away
	for _, row in Config.Monetization.Products do
		if row.Key == BOOST_KEY then
			boostProduct = row
		end
	end
	local card = gui:FindFirstChild("TrainBoostCard", true)
	if card and card:IsA("GuiObject") and boostProduct then
		boostCard = card
		boostHome = card.Position
		-- after every rescale (the HUD's column moves with the phone layout): once the layout has settled
		Screens.PhoneLaid:Connect(function()
			task.defer(placeBoost)
		end)
		card.Visible = false
		card.Active = true
		-- lift what is inside over the card's own face, order kept (as the throw spot's luck card)
		for _, d in card:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex += card.ZIndex
			end
		end
		UiFx.scan(card)
		UiFx.setRarity(card, "Rare")
		-- what THIS player pays (Ui/Prices), never config's default price
		Prices.bind(Screens.label(gui, "TrainBoostPrice"), boostProduct)
		-- the product's own icon (the same art as on Roblox), else the training glyph
		local icon = card:FindFirstChild("TrainBoostIcon", true)
		if icon and icon:IsA("ImageLabel") then
			local key = StoreText.icon(boostProduct, "IconTrainBig")
			icon:SetAttribute("IconKey", key)
			Screens.setIcon(icon, key)
		end
		Screens.label(gui, "TrainBoostTitle").Text = "x2 POWER"
		Screens.label(gui, "TrainBoostSub").Text = `FOR {boostProduct.Minutes} MIN`
		Screens.button(gui, "TrainBoostBuy").Activated:Connect(function()
			ctx.prompt(boostProduct, false)
		end)
		Screens.button(gui, "TrainBoostClose").Activated:Connect(function()
			boostDismissed = true
			showBoost(false)
		end)
	end
	-- STOP leaves the ground (UI v5.6: the round X is gone)
	Screens.button(gui, "StopButton").Activated:Connect(function()
		ctx.fire("TrainSet", false)
	end)
	ctx.ticked(onTick)
end

return TrainingBar
