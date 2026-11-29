--!strict
-- TrainingBar - shown while the player trains on a ground (UI v5.6): the LEVEL bar across the
-- bottom, STOP over it, the title (the rank) and the power per rep on its ends. A HUD overlay, not
-- a page. The ground's own name is NOT repeated here (its board in the world shows it;
-- TrainingController hides the StationTitle).
--
-- A LEVEL (Core/Levels) is Power shown in short steps: ten levels to a title, the first ones a
-- few reps each. Every rep slides the bar to its new fill and flashes its frame (the rep's own
-- "+N" is TrainingController's RepPop); a new level empties the bar, pops the number and rings; a
-- new title raises the top banner (ctx.levelUp). When the next gear tier is affordable a
-- pulsing gold UPGRADE READY chip says where to buy it (the ground's board, F),
-- with a chime the first time; a new piece of gear (bought anywhere) is an
-- unboxing reward (ctx.reward) with its model, never a banner or a toast.
--
-- The 2x TRAINING card (plan 16, owner 2026-11-28): the timed boost (TrainBoost5m, a few Robux, can
-- be bought again to add time) offered while the player trains. It slides in from the left a moment
-- after a session starts, in the open space left of the trainee (never over the game or the bar);
-- its X puts it away until the next session. While the boost runs it counts down.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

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
local pulse: Tween? = nil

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

-- the UPGRADE READY chip: shown pulsing, or hidden
local function showReady(on: boolean)
	local chip = Screens.frame(gui, "UpgradeReady")
	if chip.Visible == on then
		return
	end
	chip.Visible = on
	local scale = chip:FindFirstChild("Pulse")
	if not scale then
		local made = Instance.new("UIScale")
		made.Name = "Pulse"
		made.Parent = chip
		scale = made
	end
	if pulse then
		pulse:Cancel()
		pulse = nil
	end
	local uiScale = scale :: UIScale
	uiScale.Scale = 1
	if on then
		Screens.pop(Screens.image(chip, "ReadyIcon"), 1.4)
		local t = TweenService:Create(
			uiScale,
			TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Scale = 1.05 }
		)
		pulse = t
		t:Play()
	end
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
	local ready = cost ~= nil and state.yen >= cost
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
	Screens.frame(gui, "UpgradeReady").Visible = false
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
