--!strict
-- TutorialController - the beginner guide's brain (design/plan/18-beginner-tutorial.md).
--
-- A GUIDE CHARACTER (the owner's avatar, config Guide.Name) talks the new player through the game's first
-- verbs, nine steps (Core/Guide): reach the throw stage, a first throw, place the hero, three catches, train
-- to a level and stop, buy better food and switch AUTO PICK on, the squad and its backpack, claim the daily
-- reward, the hero index, good luck. Every 0.2 s the step and what it shows are worked out again from the
-- LIVE state (where the player is, what they carry, which page is open), so leaving the spot, a respawn, a
-- page or a rejoin never strands the guide: there is no script to fall out of. What it shows:
--   * the guide's dialogue box (Ui/GuideUi): portrait, title, a typed line worded for the device in use
--     (touch / keyboard / gamepad), a progress chip, nine progress pips;
--   * a hand that taps the ONE button the step needs, and for menu steps a spotlight on it;
--   * a trail on the ground along the hub's walks to the place the step needs, a ring and an arrow over it
--     (Fx/GuidePath), and an arrow on the screen's edge while that place is off the screen;
--   * a short "beat" after some steps that says WHY ("It earns yen!"): words only, the pointer and the
--     trail already show what comes next.
-- It never blocks: no modal, no camera, nothing it draws takes a tap but its own SKIP. Hidden during a
-- throw's sequence, a screen fade and a purchase celebration. While it runs the HUD's own notices, the
-- "walk to a pedestal" toast and the two Robux boost cards stay away (one voice at a time).
--
-- Progress is the server's (`profile.guide`): this only asks to move it forward, and the server refuses a
-- step whose fact is not on the save (StateService:_guide). Steps already done count as done, so a
-- returning player starts at the first step not done yet.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Grounds = require(ReplicatedStorage.Shared.Core.Grounds)
local Guide = require(ReplicatedStorage.Shared.Core.Guide)
local Boot = require(ReplicatedStorage.Shared.Boot)
local Levels = require(ReplicatedStorage.Shared.Core.Levels)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local World = require(ReplicatedStorage.Shared.Core.World)
local GuidePath = require(script.Parent.Parent.Fx.GuidePath)
local ScreenFade = require(script.Parent.Parent.Fx.ScreenFade)
local Celebrate = require(script.Parent.Parent.Ui.Celebrate)
local GuideUi = require(script.Parent.Parent.Ui.GuideUi)
local Screens = require(script.Parent.Parent.Ui.Screens)
local Sound = require(script.Parent.SoundController)

local MAPS = Lookup.of(Config)
local W = Config.World
local PLOTS = Config.Server.PlotCount
local NAME = Config.Guide.Name
local player = Players.LocalPlayer

local TICK = 0.2
-- PACING (owner, 2026-11-28: "when we visit shops and other ui stuffs it should wait a lil longer")
local READ_SECONDS = 9 -- a page's short lesson (the backpack, the index) stays this long
local READ_MIN = 4 -- ... and at least this long when the player taps ahead
local POINT_WAIT = 0.7 -- the hand comes this long after a new line starts (the words first)
local POINT_WAIT_MENU = 1.4 -- ... and this long for a button in a menu (with its spotlight)
local TYPE_VOLUME = 0.4 -- the typing blip against the bank's own loudness (owner: "reduce it a lil")

-- what one step shows right now
type View = {
	title: string,
	detail: string,
	chip: string?,
	ui: string?, -- what the hand taps (UI_TARGETS)
	spot: boolean?, -- dim the rest of the screen
	side: string?, -- where the hand stands
	route: { Vector3 }?, -- along the hub's walks; the last point is the target
	label: string?,
	radius: number?,
}

-- a short line after a step: WORDS ONLY (the view under it keeps its pointer and its trail), shown for
-- `seconds` of visible time once `ready` (if any) is true
type Beat = {
	title: string,
	detail: string,
	seconds: number,
	ready: (() -> boolean)?,
	ended: (() -> ())?,
	hold: boolean?, -- the hand and the spotlight wait until it is said (a pause in a menu)
	left: number?,
}

local TutorialController = Knit.CreateController({
	Name = "TutorialController",
	_sent = 0,
	_lastStep = nil :: number?,
	_beats = {} :: { Beat },
	_squadSeen = false,
	_squadTime = 0,
	_indexSeen = false,
	_indexTime = 0,
	_farewell = false,
	_farewellQueued = false,
	_sawActive = false,
	_finished = false,
	_welcomed = false,
	_asking = false,
	_edgeWorld = nil :: Vector3?,
	_running = false,
	_seenGuide = nil :: number?,
	_squadTapped = false,
	_ownedSeen = nil :: boolean?,
	_pointKey = nil :: string?,
	_pointAt = 0,
	_reserve = 0,
	_rewardCard = nil :: GuiObject?,
	_celebrating = false,
})

-- ------------------------------------------------------------------ words --

local function inputKind(): string
	local ok, preferred = pcall(function(): any
		return (UserInputService :: any).PreferredInput
	end)
	if ok and typeof(preferred) == "EnumItem" then
		local name = (preferred :: EnumItem).Name
		if name == "Touch" then
			return "touch"
		elseif name == "Gamepad" then
			return "gamepad"
		end
		return "keyboard"
	end
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return "touch"
	elseif string.find(last.Name, "Gamepad") then
		return "gamepad"
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return "touch"
	end
	return "keyboard"
end

-- the line for the device in use (a gamepad falls back to the keyboard's when it has none)
local function say(touch: string, keyboard: string, gamepad: string?): string
	local kind = inputKind()
	if kind == "touch" then
		return touch
	elseif kind == "gamepad" then
		return gamepad or keyboard
	end
	return keyboard
end

-- "Tap" on a phone, "Click" with a mouse
local function tap(): string
	return if inputKind() == "touch" then "Tap" else "Click"
end

-- ---------------------------------------------------------------- targets --

-- what the hand can tap: the screen and the element's name (searched by name under it)
local UI_TARGETS: { [string]: { screen: string, name: string } } = {
	throw = { screen = "HUD", name = "ThrowButton" },
	shop = { screen = "HUD", name = "BtnShop" },
	squad = { screen = "HUD", name = "BtnSquad" },
	index = { screen = "HUD", name = "BtnIndex" },
	daily = { screen = "HUD", name = "BtnDaily" },
	bar1 = { screen = "HUD", name = "HeroTile1" },
	-- the gold band at the top of the meter itself (owner: "the yellow spot", not the PERFECT tag)
	gold = { screen = "ThrowMeter", name = "PerfectBand" },
	exit = { screen = "ThrowMeter", name = "ExitButton" },
	tap = { screen = "TrainingBar", name = "TapFace" },
	stop = { screen = "TrainingBar", name = "StopButton" },
	autoPick = { screen = "FoodShop", name = "AutoPick" },
	backpack = { screen = "Squad", name = "TabBench" },
	claim = { screen = "DailyRewards", name = "ClaimButton" },
}

-- the food the guide has the player buy: the first one that costs anything
local FOOD = Config.Foods[2]

local function foodCard(): GuiObject?
	local row = Screens.get("FoodShop"):FindFirstChild("Row_" .. FOOD.Id, true)
	return if row and row:IsA("GuiObject") then row else nil
end

-- the hand's target and what the spotlight frames (the target itself when nil)
function TutorialController:_uiTarget(key: string?): (GuiObject?, GuiObject?)
	if not key then
		return nil, nil
	end
	if key == "buyFood" then
		-- the hand on the BUY button, the light on the whole dish card
		local card = foodCard()
		local buy = card and card:FindFirstChild("BuyButton", true)
		return if buy and buy:IsA("GuiObject") then buy else nil, card
	elseif key == "close" then
		local page = Screens.current()
		local found = page and Screens.get(page):FindFirstChild("CloseButton", true)
		return if found and found:IsA("GuiObject") then found else nil, nil
	end
	local spec = UI_TARGETS[key]
	if not spec then
		return nil, nil
	end
	local found = Screens.get(spec.screen):FindFirstChild(spec.name, true)
	if not found or not found:IsA("GuiObject") then
		return nil, nil
	end
	-- a button in a `<Name>Cell` is taken with its cell (the cell carries the press lip)
	local cell = found.Parent
	if cell and cell:IsA("GuiObject") and cell.Name == spec.name .. "Cell" then
		return cell, nil
	end
	return found, nil
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function plotModel(state: any): Instance?
	local map = workspace:FindFirstChild("Map")
	local plots = map and map:FindFirstChild("Plots")
	return plots and state.plot and plots:FindFirstChild("Plot" .. state.plot)
end

-- the nearest open, empty pedestal of the player's plot
function TutorialController:_pedestal(state: any): Vector3?
	local plot = plotModel(state)
	local pedestals = plot and plot:FindFirstChild("Pedestals")
	local root = rootPart()
	if not pedestals or not root then
		return nil
	end
	local taken: { [number]: boolean } = {}
	local plotState = self._state.Plots[state.plot]
	if plotState then
		for _, entry in plotState.heroes do
			taken[entry.s] = true
		end
	end
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, pedestal in pedestals:GetChildren() do
		local slot = pedestal:GetAttribute("Slot")
		if
			pedestal:IsA("BasePart")
			and typeof(slot) == "number"
			and slot <= (state.slots or 0)
			and not taken[slot]
		then
			local d = (pedestal.Position - root.Position).Magnitude
			if d < bestDistance then
				best, bestDistance = pedestal, d
			end
		end
	end
	if not best then
		return nil
	end
	return best.Position + Vector3.new(0, best.Size.Y / 2, 0)
end

-- the nearest open training court's stand, and its ground's name
function TutorialController:_court(state: any): (Vector3?, string)
	local plot = plotModel(state)
	local root = rootPart()
	if not plot or not root then
		return nil, "the training post"
	end
	local best: Vector3? = nil
	local bestDistance = math.huge
	local name = "the training post"
	for court, shown in Grounds.shown(Config, state.rebirth or 0, state.gear or 0) do
		local spot = plot:FindFirstChild("TrainSpot" .. court)
		if shown and not shown.locked and spot and spot:IsA("BasePart") then
			local at = GuidePath.ground(spot.Position)
			local d = (at - root.Position).Magnitude
			if d < bestDistance then
				best, bestDistance = at, d
				local ground = Config.Training.Grounds[shown.ground]
				name = if ground then `the {ground.Name}` else name
			end
		end
	end
	return best, name
end

-- THE ROUTES (owner, 2026-11-28: a trail must go the way a player would walk, not wherever a search goes):
-- along the hub's own layout (config World): every base has a walk straight out from its deck (x = plotX),
-- between its two courts, to the forecourt in front of the stage. A route uses that walk, one turn across the
-- forecourt (TURN_BACK in front of the stage's back edge) and the stage's near end; or a deck aisle to a
-- pedestal; or out of the walk's end and back into a court from its open side (the walk is railed).
-- GuidePath rounds the corners and cuts away what is behind.
local TURN_BACK = 8
local STAGE_IN = 3 -- the target this far onto the stage (stepping on anywhere takes the player to the spot)

function TutorialController:_walk(state: any): (number, number, number)
	return World.plotX(W, state.plot, PLOTS), W.HomeZ, W.StageZ - W.StageBack - TURN_BACK
end

function TutorialController:_stageRoute(state: any): { Vector3 }?
	if not state.plot then
		return nil
	end
	local px, home, turnZ = self:_walk(state)
	local limit = W.StageHalfWidth - 8
	local sx = math.clamp(px, -limit, limit)
	local onZ = W.StageZ - W.StageBack + STAGE_IN
	if math.abs(px - sx) < 1 then
		return { Vector3.new(px, 0, home), Vector3.new(sx, 0, onZ) }
	end
	return {
		Vector3.new(px, 0, home),
		Vector3.new(px, 0, turnZ),
		Vector3.new(sx, 0, turnZ),
		Vector3.new(sx, 0, onZ),
	}
end

function TutorialController:_pedestalRoute(state: any): { Vector3 }?
	local pedestal = if state.plot then self:_pedestal(state) else nil
	if not pedestal then
		return nil
	end
	local px, home, turnZ = self:_walk(state)
	-- the aisle in front of the pedestal's row
	local aisle = pedestal.Z + (W.PedestalSpacingZ or 9.6) / 2
	local route = { Vector3.new(px, 0, turnZ), Vector3.new(px, 0, home) }
	if math.abs(pedestal.X - px) >= 1 then
		table.insert(route, Vector3.new(px, 0, aisle))
		table.insert(route, Vector3.new(pedestal.X, 0, aisle))
	end
	table.insert(route, pedestal)
	return route
end

function TutorialController:_courtRoute(state: any): ({ Vector3 }?, string)
	local stand: Vector3?, name = nil, "the training post"
	if state.plot then
		stand, name = self:_court(state)
	end
	if not stand then
		return nil, name
	end
	local px, home = self:_walk(state)
	-- the walk is railed along both courts (1.5-stud collidable rails, measured): out to the walk's end, across
	-- the court's open forecourt side, then down to the stand
	local exitZ = W.CourtZ + (W.CourtDepth or 22) / 2 + 4
	return {
		Vector3.new(px, 0, home),
		Vector3.new(px, 0, exitZ),
		Vector3.new(stand.X, 0, exitZ),
		stand,
	},
		name
end

-- the hero in the player's hands (Player attribute Carrying = "uid|id|mut|size|stars")
local function carried(): string?
	local value = player:GetAttribute("Carrying")
	if typeof(value) ~= "string" or value == "" then
		return nil
	end
	local parts = string.split(value, "|")
	return parts[2]
end

local function heroName(id: string?): string
	local row = id and (MAPS.character[id] or MAPS.premium[id])
	return if row then row.Name else "a hero"
end

-- a hero on the hotbar, not on the plot and not in the hands
local function onBar(state: any): boolean
	for _, hero in state.heroes or {} do
		if hero.slot == 0 and hero.bar then
			return true
		end
	end
	return false
end

-- ------------------------------------------------------------------ views --

function TutorialController:_onSpot(): boolean
	return self._throw:Locked() and self._hud:Mode() == "throw"
end

function TutorialController:_training(state: any): boolean
	return state.training == true or self._train:IsTraining()
end

-- off the throw spot first (the step needs the HUD or the hub)
function TutorialController:_stepOff(title: string): View
	return {
		title = title,
		detail = say(
			"Tap the red X to step off the stage first.",
			"Click the red X (or press X) to step off the stage first.",
			"Press B to step off the stage first."
		),
		ui = "exit",
		side = "left",
	}
end

-- a page that is in the way: the hand goes to its X
function TutorialController:_closePage(title: string, what: string): View
	return {
		title = title,
		detail = `{tap()} the X to close {what}.`,
		ui = "close",
		spot = true,
		side = "left",
	}
end

local PAGE_NAMES: { [string]: string } = {
	FoodShop = "the shop",
	Squad = "your squad",
	DailyRewards = "the daily rewards",
	HeroIndex = "the index",
}

-- the open page, when it is not the one this step wants
function TutorialController:_inTheWay(want: string?): string?
	local page = Screens.current()
	if page and page ~= want then
		return PAGE_NAMES[page] or "this window"
	end
	return nil
end

function TutorialController:_goThrow(state: any, title: string, detail: string): View
	local blocked = self:_inTheWay(nil)
	if blocked then
		return self:_closePage(title, blocked)
	end
	return {
		title = title,
		detail = detail,
		ui = "throw",
		route = self:_stageRoute(state),
		label = "THROW HERE",
		radius = 5,
	}
end

function TutorialController:_throwNow(title: string, chip: string?): View
	return {
		title = title,
		detail = say(
			"Tap when the marker reaches the GOLD at the top of the meter!",
			"Press SPACE (or click) when the marker reaches the GOLD at the top!",
			"Press X when the marker reaches the GOLD at the top!"
		),
		chip = chip,
		ui = "gold",
		side = "right",
	}
end

function TutorialController:_place(state: any, chip: string?): View
	if carried() then
		return {
			title = "PLACE YOUR HERO",
			detail = say(
				"Carry it to a glowing pedestal and tap PLACE HERO.",
				"Carry it to a glowing pedestal and press E.",
				"Carry it to a glowing pedestal and press X."
			),
			chip = chip,
			route = self:_pedestalRoute(state),
			label = "PLACE HERE",
			radius = 3.2,
		}
	end
	if self:_onSpot() then
		return self:_stepOff("PLACE YOUR HERO")
	end
	-- put away by hand: it waits on the hotbar
	return {
		title = "PICK YOUR HERO UP",
		detail = say(
			"It waits on your hotbar. Tap it to hold it again.",
			"It waits on your hotbar. Press 1 to hold it again.",
			"It waits on your hotbar. Pick it to hold it again."
		),
		chip = chip,
		ui = "bar1",
		side = "left",
	}
end

function TutorialController:_goTrain(state: any, title: string, detail: string, chip: string?): View
	if self:_onSpot() then
		local off = self:_stepOff(title)
		off.chip = chip
		return off
	end
	local blocked = self:_inTheWay(nil)
	if blocked then
		return self:_closePage(title, blocked)
	end
	local route, name = self:_courtRoute(state)
	return {
		title = title,
		detail = `{detail} Walk to {name} and {say("tap TRAIN", "press E", "press X")}.`,
		chip = chip,
		route = route,
		label = "TRAIN HERE",
		radius = 4,
	}
end

-- a button on the HUD: off the spot first
function TutorialController:_hudButton(key: string, title: string, detail: string): View
	if self:_onSpot() then
		return self:_stepOff(title)
	end
	return { title = title, detail = detail, ui = key, spot = true }
end

function TutorialController:_view(step: number, state: any): View
	local id = Guide.STEPS[step].id
	local caught = Guide.caught(state)
	if id == "stage" then
		return self:_goThrow(
			state,
			"TO THE THROW STAGE!",
			say(
				"Follow the gold arrows, or just tap THROW. I'll meet you there!",
				"Follow the gold arrows, or just click THROW. I'll meet you there!",
				"Follow the gold arrows to the stage. I'll meet you there!"
			)
		)
	elseif id == "throw" then
		if self:_onSpot() then
			return self:_throwNow("THROW YOUR FOOD!")
		end
		return self:_goThrow(
			state,
			"THROW YOUR FOOD!",
			`Back to the stage: follow the arrows or {string.lower(tap())} THROW.`
		)
	elseif id == "place" then
		if not carried() and not onBar(state) and Guide.placed(state) == 0 then
			return self:_goThrow(state, "CATCH A HERO", "You need a hero first. Throw some food!")
		end
		return self:_place(state)
	elseif id == "catch3" then
		local chip = `{math.min(caught, Guide.CATCHES)}/{Guide.CATCHES}`
		if carried() or (caught >= Guide.CATCHES and onBar(state)) then
			return self:_place(state, chip)
		elseif self:_onSpot() then
			return self:_throwNow("CATCH 3 HEROES", chip)
		end
		local view = self:_goThrow(
			state,
			"CATCH 3 HEROES",
			`Throw again! {tap()} THROW. Rarer heroes earn more yen.`
		)
		view.chip = chip
		return view
	elseif id == "train" then
		local level = Levels.of(Config, Guide.powerRecord(state)).level
		local chip = `LV {math.min(level, Config.Guide.TrainLevel)}/{Config.Guide.TrainLevel}`
		if carried() then
			return self:_place(state, chip)
		elseif self:_training(state) then
			return {
				title = `TRAIN TO LEVEL {Config.Guide.TrainLevel}`,
				detail = say(
					"Tap the button just as the ring closes on it. PERFECT gives double power!",
					"Press SPACE just as the ring closes on the button. PERFECT gives double!",
					"Press A just as the ring closes on the button. PERFECT gives double!"
				),
				chip = chip,
				-- the hand shows the button until the first rep lands, then leaves the ring in plain view
				ui = if Guide.powerRecord(state) <= Config.Training.StartPower then "tap" else nil,
				side = "below",
			}
		end
		return self:_goTrain(state, "TIME TO TRAIN", "Power throws your food further.", chip)
	elseif id == "food" then
		if carried() then
			return self:_place(state)
		end
		local owned = state.foods[FOOD.Id] == true
		local chip = `{Format.short(math.min(state.yen, FOOD.Cost))}/{Format.short(FOOD.Cost)}`
		if not owned and self:_training(state) then
			if state.yen < FOOD.Cost then
				return {
					title = "KEEP IT UP!",
					detail = `Your heroes are saving up for {FOOD.Name} while you train.`,
					chip = chip,
				}
			end
			return {
				title = "NICE WORKOUT!",
				detail = say(
					"Tap STOP. You can afford better food now!",
					"Click STOP (or press X). You can afford better food now!",
					"Press B to stop. You can afford better food now!"
				),
				ui = "stop",
				side = "right", -- (from above, the hand covered the UPGRADE READY chip)
			}
		elseif not owned and state.yen < FOOD.Cost and not Screens.isOpen("FoodShop") then
			return self:_goTrain(
				state,
				"SAVE UP FOR BETTER FOOD",
				`{FOOD.Name} costs {Format.short(FOOD.Cost)} yen: train while your heroes earn.`,
				chip
			)
		end
		-- the shop: buy the dish, then switch AUTO PICK on
		if Screens.isOpen("FoodShop") then
			if not owned then
				return {
					title = `BUY {string.upper(FOOD.Name)}`,
					detail = `Better food means {Format.mult(FOOD.Luck)} LUCK: rarer heroes come for it!`,
					ui = "buyFood",
					spot = true,
					side = "right",
				}
			end
			return {
				title = "TURN ON AUTO PICK",
				detail = `{tap()} AUTO. It always throws your best food for the zone you aim at.`,
				ui = "autoPick",
				spot = true,
				side = "right",
			}
		end
		local blocked = self:_inTheWay("FoodShop")
		if blocked then
			return self:_closePage("BETTER FOOD", blocked)
		end
		return self:_hudButton(
			"shop",
			if owned then "ONE MORE THING" else "BETTER FOOD, RARER HEROES",
			if owned
				then `{tap()} SHOP again. Let's switch on AUTO PICK.`
				else `{tap()} SHOP. You can afford a new dish!`
		)
	elseif id == "squad" then
		if Screens.isOpen("Squad") then
			return {
				title = "YOUR BACKPACK",
				detail = "Heroes that are not on a pedestal wait in the BACKPACK. Place them to earn!",
				ui = "backpack",
				spot = true,
			}
		end
		local blocked = self:_inTheWay("Squad")
		if blocked then
			return self:_closePage("ALL SET!", blocked)
		end
		return self:_hudButton(
			"squad",
			"MEET YOUR SQUAD",
			`Every hero you own lives here. {tap()} SQUAD.`
		)
	elseif id == "daily" then
		if Screens.isOpen("DailyRewards") then
			return {
				title = "CLAIM IT!",
				detail = "Free yen, every day. Come back tomorrow: the rewards keep growing!",
				ui = "claim",
				spot = true,
				side = "right",
			}
		end
		local blocked = self:_inTheWay("DailyRewards")
		if blocked then
			return self:_closePage("GOT IT?", blocked)
		end
		return self:_hudButton(
			"daily",
			"A GIFT FOR YOU",
			`A free reward waits every day. {tap()} DAILY.`
		)
	end
	-- the index, then good luck
	if Screens.isOpen("HeroIndex") then
		if not self._indexSeen then
			return {
				title = "COLLECT THEM ALL",
				detail = "Every hero you catch is listed here. Finish a whole world for a big bonus!",
			}
		end
		return self:_closePage("THAT'S EVERYTHING!", "the index")
	end
	local blocked = self:_inTheWay("HeroIndex")
	if blocked then
		return self:_closePage(
			if self._indexSeen then "THAT'S EVERYTHING!" else "ONE LAST THING",
			blocked
		)
	end
	if self._indexSeen then
		-- the farewell beat is saying goodbye
		return { title = "YOU'RE READY!", detail = "Have fun out there!" }
	end
	return self:_hudButton("index", "ONE LAST THING", `{tap()} INDEX: your hero collection.`)
end

-- ------------------------------------------------------------------ steps --

function TutorialController:_stepDone(step: number, state: any): boolean
	local id = Guide.STEPS[step].id
	local met = Guide.met(Config, state, step)
	if id == "stage" then
		return self._throw:Locked() or self._throw:OnPad() or Guide.caught(state) > 0
	elseif id == "catch3" then
		-- the third hero is set down before the guide moves on
		return met == true and carried() == nil and not onBar(state)
	elseif id == "food" then
		return met == true and state.autoFood ~= false
	elseif id == "squad" then
		return self._squadSeen
	elseif id == "index" then
		return self._indexSeen and self._farewell
	end
	return met == true
end

-- the short line after a finished step: the reason it mattered
function TutorialController:_after(step: number, state: any)
	local id = Guide.STEPS[step].id
	if id == "throw" then
		table.insert(self._beats, {
			title = `YOU CAUGHT {string.upper(heroName(carried()))}!`,
			detail = "Great throw! It's in your hands now. Let's take it home.",
			seconds = 4.5,
		})
	elseif id == "place" then
		table.insert(self._beats, {
			title = "IT EARNS YEN!",
			detail = `+{Format.short(state.income or 0)} yen every second while it stands there. Let's catch more!`,
			seconds = 5,
		})
	elseif id == "catch3" then
		table.insert(self._beats, {
			title = "GREAT PROGRESS!",
			detail = "Three heroes are earning for you. Now let's make YOU stronger.",
			seconds = 5,
		})
	elseif id == "train" then
		table.insert(self._beats, {
			title = `LEVEL {Config.Guide.TrainLevel}!`,
			detail = "More power throws food into further zones, where rarer heroes live.",
			seconds = 5,
		})
	elseif id == "food" then
		table.insert(self._beats, {
			title = "AUTO PICK IS ON!",
			detail = "From now on your best food is thrown for you, in every zone.",
			seconds = 4.5,
			hold = true,
		})
	elseif id == "daily" then
		table.insert(self._beats, {
			title = "NICE!",
			detail = "That is free yen just for showing up. Don't miss a day!",
			seconds = 4.5,
			hold = true,
		})
	end
end

-- the beat on screen now (nil when none): beats count only their VISIBLE time
function TutorialController:_beat(dt: number): Beat?
	while #self._beats > 0 do
		local beat = self._beats[1]
		if beat.left == nil then
			if beat.ready and not beat.ready() then
				return nil
			end
			beat.left = beat.seconds
		end
		beat.left = (beat.left :: number) - dt
		if (beat.left :: number) > 0 then
			return beat
		end
		table.remove(self._beats, 1)
		if beat.ended then
			beat.ended()
		end
	end
	return nil
end

-- the page lessons that pass by reading (the backpack, the index) and the goodbye
function TutorialController:_lessons(step: number, dt: number)
	local id = Guide.STEPS[step].id
	if id == "squad" and Screens.isOpen("Squad") then
		self._squadTime += dt
		if
			self._squadTime >= READ_SECONDS
			or (self._squadTapped and self._squadTime >= READ_MIN)
		then
			self._squadSeen = true
		end
	elseif id == "index" then
		if Screens.isOpen("HeroIndex") and not self._indexSeen then
			self._indexTime += dt
			if self._indexTime >= READ_SECONDS then
				self._indexSeen = true
			end
		elseif
			self._indexSeen
			and not self._farewellQueued
			and not Screens.isOpen()
			and self._hud:Mode() == "normal"
		then
			self._farewellQueued = true
			local zone = Config.Zones[2]
			table.insert(self._beats, {
				title = "YOU'RE READY!",
				detail = `Next goal: train to {Format.short(zone.PowerReq)} power to reach {zone.Name}. Good luck!`,
				seconds = 6,
				ended = function()
					self._farewell = true
				end,
			})
		end
	end
end

-- ----------------------------------------------------------------- render --

-- hidden while something else has the screen: a throw's sequence, a fade, a purchase, a rebirth
function TutorialController:_hidden(): boolean
	if self._hud:Mode() == "cinematic" or self._throw:Playing() then
		return true
	end
	if ScreenFade.covered() or Celebrate.busy() then
		return true
	end
	-- a soft cinematic other than the throw spot's own (a rebirth)
	if self._hud:IsCinematic() and not self._throw:Locked() then
		return true
	end
	-- a reward card has the screen (NEW FOOD!, a daily reward): the guide waits for it
	local reward = self._rewardCard
	if reward and reward.Visible then
		return true
	end
	return false
end

function TutorialController:_off()
	GuidePath.set(nil)
	GuideUi.hide()
	self._edgeWorld = nil
	self._throw:SetSweepScale(1)
	self._hud:SetGuide(false, 0)
	self._running = false
end

function TutorialController:_finish()
	self._finished = true
	self:_off()
	self:_celebrate(true)
end

-- THE FINALE (Ui/GuideUi.finale): a riser, the burst, confetti, then the reward card. `real` = the guide was
-- really finished; false is the TEST menu's replay (the same show, the same card, nothing is granted either
-- way here: the server gave the Lucky Throw when it took the last step).
function TutorialController:_celebrate(real: boolean)
	if self._celebrating then
		return
	end
	self._celebrating = true
	-- the HUD's notices wait until the celebration is over
	if real then
		self._hud:SetGuide(true, 0)
	end
	local reward = Config.Guide.RewardLuckyThrows
	local function giveReward()
		if real then
			self._hud:SetGuide(false, 0)
		end
		self._hud:Reward({
			title = "GUIDE COMPLETE!",
			name = if reward > 0 then `+{reward} LUCKY THROW` else "YOU'RE ALL SET",
			sub = if reward > 0
				then `Your next throw: x{Config.Throw.LuckyThrowLuck} LUCK`
				else "Have fun!",
			image = "IconLuckyThrowBig",
			color = Color3.fromHex("FFC93C"),
		})
	end
	task.spawn(function()
		local given = false
		local ok, err = pcall(
			GuideUi.finale,
			player.DisplayName,
			function(role: string, volume: number?)
				Sound:Play(role, nil, { volume = volume })
			end,
			function()
				given = true
				giveReward()
			end
		)
		if not ok then
			warn(`[TutorialController] finale failed inert: {err}`)
		end
		if not given then
			giveReward()
		end
		self._celebrating = false
	end)
end

function TutorialController:_tick(dt: number)
	local state = self._state.State
	if not state then
		return
	end
	-- the save's count went DOWN (TEST menu: GUIDE RESTART, a wipe): start over with it
	local saved = tonumber(state.guide) or 0
	if self._seenGuide and saved < self._seenGuide then
		self._sent = saved
		self._lastStep = nil
		self._beats = {}
		self._squadSeen, self._squadTime, self._squadTapped = false, 0, false
		self._ownedSeen = nil
		self._indexSeen, self._indexTime = false, 0
		self._farewell, self._farewellQueued = false, false
		self._finished, self._welcomed, self._sawActive = false, false, false
	end
	self._seenGuide = saved
	if not Guide.active(state) then
		-- finished here (not skipped, not a veteran): the reward card, once
		if
			self._sawActive
			and not self._finished
			and state.guide >= Guide.COUNT
			and not state.guideOff
		then
			self:_finish()
		elseif self._running then
			self:_off()
		end
		self._sawActive = false
		return
	end
	self._sawActive = true
	self._running = true

	-- progress: past every step whose fact is true, in order; the server keeps the count
	local done = math.max(state.guide, self._sent)
	while done < Guide.COUNT and self:_stepDone(done + 1, state) do
		done += 1
	end
	if done > self._sent and done > state.guide then
		self._sent = done
		self._setting:FireServer("guide", done)
	end
	if done >= Guide.COUNT then
		GuidePath.set(nil)
		GuideUi.hide()
		self._edgeWorld = nil
		self._hud:SetGuide(true, 0)
		return -- the server's answer (and the reward) is on its way
	end
	local step = done + 1
	if self._lastStep and step > self._lastStep then
		for finished = self._lastStep, step - 1 do
			self:_after(finished, state)
		end
		GuideUi.done()
		Sound:Play("perfect_ding")
	end
	self._lastStep = step
	-- the first throws get a slower meter (the gold is easy to hit while learning)
	self._throw:SetSweepScale(if Guide.caught(state) == 0 then Config.Guide.FirstSweepScale else 1)

	if not self._welcomed then
		self._welcomed = true
		if state.guide == 0 and Guide.caught(state) == 0 then
			table.insert(self._beats, 1, {
				title = `WELCOME, {string.upper(player.DisplayName)}!`,
				detail = `I'm {NAME}. Throw food, catch anime heroes, build your squad. Follow me!`,
				seconds = 5.5,
			})
		end
	end
	self:_lessons(step, dt)
	-- the dish bought (in the middle of the food step): a pause that says what it gives
	local owned = state.foods[FOOD.Id] == true
	if self._ownedSeen == false and owned and Guide.STEPS[step].id == "food" then
		table.insert(self._beats, {
			title = "GOOD CHOICE!",
			detail = `{FOOD.Name} gives {Format.mult(FOOD.Luck)} luck on every throw. Rarer heroes love it!`,
			seconds = 4.5,
			hold = true,
		})
	end
	self._ownedSeen = owned

	if self:_hidden() then
		GuidePath.set(nil)
		GuideUi.hide()
		self._edgeWorld = nil
		self._pointKey = nil
		-- (an open page keeps the room it made for the box: it would jump up and back down)
		self._hud:SetGuide(true, if Screens.isOpen() then self._reserve else 0)
		return
	end

	local view = self:_view(step, state)
	local beat = self:_beat(dt)
	GuideUi.say({
		step = step,
		title = if beat then beat.title else view.title,
		detail = if beat then beat.detail else view.detail,
		chip = if beat then nil else view.chip,
	})
	-- the hand (and its spotlight) comes a moment after a new line starts, and not during a pause
	local key = `{view.ui or ""}|{view.title}`
	local now = os.clock()
	if key ~= self._pointKey or (beat ~= nil and beat.hold == true) then
		self._pointKey = key
		self._pointAt = now
	end
	local wait = if view.spot then POINT_WAIT_MENU else POINT_WAIT
	if now - self._pointAt >= wait then
		local target, focus = self:_uiTarget(view.ui)
		GuideUi.point(target, { spot = view.spot, side = view.side, focus = focus })
	else
		GuideUi.point(nil)
	end
	GuidePath.set(view.route, view.label, view.radius)
	self._edgeWorld = if view.route then GuidePath.target() else nil
	GuideUi.setToasts(self._hud:ToastHeight())
	self._reserve = GuideUi.reserve()
	self._hud:SetGuide(true, self._reserve)
end

-- ------------------------------------------------------------------- skip --

function TutorialController:_askSkip()
	if self._asking then
		return
	end
	self._asking = true
	self._hud:Confirm({
		title = "SKIP THE GUIDE?",
		name = `{NAME}'s guide`,
		tag = "TURN OFF",
		tagColor = Color3.fromHex("5B6390"),
		image = "IconInfo",
		rows = {
			{
				label = "Steps done",
				to = `{math.max(self._sent, (self._lastStep or 1) - 1)}/{Guide.COUNT}`,
			},
		},
		confirmText = "SKIP",
		onConfirm = function()
			self._asking = false
			self._setting:FireServer("guide", "skip")
			self:_off()
		end,
		onCancel = function()
			self._asking = false
		end,
	})
end

function TutorialController:KnitStart()
	self._state = Knit.GetController("StateController")
	self._hud = Knit.GetController("HudController")
	self._throw = Knit.GetController("ThrowController")
	self._train = Knit.GetController("TrainingController")
	self._setting = Net.client("SettingSet")
	if not self._setting then
		warn("[TutorialController] SettingSet is missing: the guide is off")
		return
	end
	GuideUi.init(NAME, function()
		self:_askSkip()
	end, function()
		Sound:Play("dialogue_blip", nil, { volume = TYPE_VOLUME })
	end)
	-- Studio only: the TEST menu replays the finale (Players.LocalPlayer.GuideTestFinale:Fire())
	if RunService:IsStudio() then
		local replay = Instance.new("BindableEvent")
		replay.Name = "GuideTestFinale"
		replay.Event:Connect(function()
			self:_celebrate(false)
		end)
		replay.Parent = player
	end
	local rewardCard = Screens.get("HudFx"):FindFirstChild("Reward", true)
	self._rewardCard = if rewardCard and rewardCard:IsA("GuiObject") then rewardCard else nil
	-- the old one-line objective (HUD TutorialHint) stays empty: the guide's box replaces it
	self._hud:SetObjective("")

	-- looking into the backpack ends its lesson early (after READ_MIN: time to read the line)
	local tab = Screens.get("Squad"):FindFirstChild("TabBench", true)
	if tab and tab:IsA("GuiButton") then
		tab.Activated:Connect(function()
			local state = self._state.State
			local step = if state then math.max(state.guide, self._sent) + 1 else 0
			if Guide.STEPS[step] and Guide.STEPS[step].id == "squad" then
				self._squadTapped = true
			end
		end)
	end

	task.spawn(function()
		-- not under the loading screen (plan 19): the guide's first line is typed out for a player who
		-- is in the game, with their base and the guide's pictures loaded
		Boot.wait()
		-- a breath after the curtains: the player sees their base first, then the guide's box pops in
		if Boot.waited() then
			task.wait(0.9)
		end
		local last = os.clock()
		while true do
			task.wait(TICK)
			local now = os.clock()
			local ok, err = pcall(self._tick, self, now - last)
			last = now
			if not ok then
				warn(`[TutorialController] guide failed inert: {err}`)
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt: number)
		if not self._running then
			return
		end
		GuideUi.step(dt)
		local root = rootPart()
		GuideUi.edge(self._edgeWorld, if root then root.Position else nil)
	end)
end

return TutorialController
