--!strict
-- ThrowController - the core verb on the client: stand on the pad, tap, watch.
--
-- The client only sends (charge, useLuckyThrow, auto, aim). Everything it then shows
-- (wind-up, flight, landing, reveal: Fx/ThrowSequence) is a replay of a result
-- the server has ALREADY decided and granted, so skipping, lagging or leaving
-- loses nothing.
--
-- THROW MODE. While the player stands on their own pad (and no page is open)
-- the camera settles behind the shoulder looking down the lane, the HUD steps
-- aside, and the meter's marker slides up and down by itself, one sweep every
-- Throw.ChargeSeconds. ONE tap (the THROW button, Space, T, gamepad X or R2)
-- throws with the charge the marker shows at that instant.
--
-- AIM (plan 12, section 9). The player picks the zone to land in: any zone
-- their Power reaches (Q / E, the bumpers, or a tap on either half of the
-- "Lands in" line). The meter then only decides how DEEP in that zone the
-- food lands (deeper = more luck); the top slice is the perfect band.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Guide = require(ReplicatedStorage.Shared.Core.Guide)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local Throw = require(ReplicatedStorage.Shared.Core.Throw)
local World = require(ReplicatedStorage.Shared.Core.World)
local Motion = require(script.Parent.Parent.Fx.Motion)
local ThrowSequence = require(script.Parent.Parent.Fx.ThrowSequence)
local FoodFx = require(script.Parent.Parent.Fx.FoodFx)
local FoodHold = require(script.Parent.Parent.Fx.FoodHold)
local Vfx = require(script.Parent.Parent.Fx.Vfx)
local ScreenFade = require(script.Parent.Parent.Fx.ScreenFade)
local ThrowRelease = require(script.Parent.Parent.Fx.ThrowRelease)

local LUCK_BOOST = "LuckyThrow1" -- the one-throw luck boost (a developer product) sold on the throw screen
local FoodLook = require(script.Parent.Parent.Ui.FoodLook)
local Screens = require(script.Parent.Parent.Ui.Screens)
local UiFx = require(script.Parent.Parent.Ui.UiFx)
local Prices = require(script.Parent.Parent.Ui.Prices)
local StoreText = require(script.Parent.Parent.Ui.StoreText)
local Celebrate = require(script.Parent.Parent.Ui.Celebrate)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Sound = require(script.Parent.SoundController)

local MAPS = Lookup.of(Config)
-- zone id -> its index down the lane
local ZONE_INDEX: { [string]: number } = {}
for index, zone in Config.Zones do
	ZONE_INDEX[zone.Id] = index
end
-- a catch of this rarity order or better makes the player celebrate
local CELEBRATE_ORDER = Config.Rarities.Rare.Order
-- each region's colour on its banner as the food crosses into it
local ZONE_COLORS: { [number]: Color3 } = {
	Color3.fromHex("FF9A3C"), -- Hidden Leaf Village
	Color3.fromHex("5BD6B0"), -- Demon Slayer Corps
	Color3.fromHex("3FB6FF"), -- Grand Line
	Color3.fromHex("5BE38A"), -- Hero Academy
	Color3.fromHex("3D7BFF"), -- Blue Lock Facility
	Color3.fromHex("8BD94A"), -- Clover Kingdom
	Color3.fromHex("FFB03C"), -- Hunter Exam
	Color3.fromHex("C084FF"), -- Isekai Crossroads
	Color3.fromHex("C9B28A"), -- Wall Maria
	Color3.fromHex("FF6A3C"), -- Public Safety HQ
	Color3.fromHex("FFD23F"), -- Bizarre Streets
	Color3.fromHex("9B6BFF"), -- Shadow Council
	Color3.fromHex("FFE14A"), -- City Z
	Color3.fromHex("FF8FC8"), -- Soul Society
	Color3.fromHex("7A5CFF"), -- Gate of Shadows
	Color3.fromHex("6FA8FF"), -- Shibuya
	Color3.fromHex("FFC83C"), -- Planet of the Gods
}
local T = Config.Throw
local W = Config.World
local COUNT = Config.Server.PlotCount
local player = Players.LocalPlayer

local TAP_ACTION = "ThrowTap"
local TAP_KEYS = {
	Enum.KeyCode.Space,
	Enum.KeyCode.T,
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonR2,
}
-- how long the meter stays up after the tap, into the wind-up, so the
-- player sees where the marker stopped and the "PERFECT!"
local METER_LINGER = 0.4

local ThrowController = Knit.CreateController({
	Name = "ThrowController",
	_busy = false,
	_useLucky = false,
	_luckyBadge = nil :: any,
	_luckSeen = nil :: number?,
	_tapArea = nil :: GuiButton?,
	-- the zone the player aims at; 0 = as far as their Power reaches
	_aim = 0,
	_aimSynced = false,
	_aimBack = nil :: GuiObject?,
	_aimFurther = nil :: GuiObject?,
	_auto = false,
	_autoThrown = false,
	_onPad = false,
	-- the throw spot holds the player (owner's review 2026-11-15): stepping on locks them to the
	-- pad centre facing the lane; only the Exit button (or Backspace) lets them off
	_locked = false,
	_lockedAt = 0,
	_carryToastAt = 0,
	_landedAt = nil :: number?,
	_gliding = false,
	_snapCamera = false,
	_revealNew = false,
	_ghosts = {} :: { [Model]: boolean },
	_leaving = false,
	_padRemote = nil :: RemoteEvent?,
	_sentAt = 0,
	_playing = false,
	-- the food shown in the hands on the throw spot (see _tickHeld) and the id the next throw uses
	_held = nil :: { foodId: string, ball: Part, size: Vector3, track: AnimationTrack? }?,
	_thrownId = nil :: string?,
	_playStart = 0,
	_abort = false,
	_taps = 0,
	_tapAt = 0,
	_lastZone = nil :: number?,
	_mode = "normal",
	_sweepStart = 0,
	_frozen = nil :: number?,
	_bonusText = "",
	_zoneText = "",
	_zoneBands = {} :: { [number]: GuiObject },
	_zoneColors = {} :: { [number]: Color3 },
	_bestZone = 0,
	_sweep = -1,
	-- the beginner guide slows the meter for a player's first throws (plan 18): 1 = the normal pace
	_sweepScale = 1,
	_charge = nil :: Sound?,
	_luckyFx = nil :: Vfx.Handle?,
})

local function rootPart(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Throw mode's camera: close behind and just above the right shoulder,
-- looking straight down the lane and a touch downward. That puts the
-- character, from the knees up, in the left-centre third of the screen with
-- its head just under the middle, and leaves the gate and the corridor the
-- rest (the meter sits to the right of the character). Taken from where the
-- character really stands (the pad is a raised stage), never from a pad
-- height. Facing down the lane (+Z) the right shoulder is on -X.
local SHOULDER_EYE = Vector3.new(-2.6, 4.4, -8.5) -- from the root: right, up, behind
local SHOULDER_AIM = Vector3.new(0, -3.4, 40) -- from the eye: down the lane
local function shoulderCamera(root: BasePart): CFrame
	local eye = root.Position + SHOULDER_EYE
	return CFrame.lookAt(eye, eye + SHOULDER_AIM)
end

-- where the marker is: 0 (bottom of the meter) .. 1 (top), 0 -> 1 -> 0
function ThrowController:_value(): number
	local frozen = self._frozen
	if frozen then
		return frozen
	end
	local phase = (os.clock() - self._sweepStart) / (T.ChargeSeconds * self._sweepScale)
	return 1 - math.abs((phase % 2) - 1)
end

-- the charge a marker height stands for: never below MinCharge
local function chargeOf(value: number): number
	return math.clamp(T.MinCharge + (1 - T.MinCharge) * value, T.MinCharge, 1)
end

-- the furthest zone the player's throw reaches (Power x food, stopped by a sealed gate)
function ThrowController:_reach(): number
	local state = self._state.State
	if not state then
		return 1
	end
	return Throw.reach(Config.Zones, state.power, state.rebirth or 0)
end

-- step the aim one zone back (-1) or further (+1); the furthest zone is "no aim"
function ThrowController:_stepAim(delta: number)
	if self._busy or self._mode ~= "throw" then
		return
	end
	local reach = self:_reach()
	local now = if self._aim > 0 then math.min(self._aim, reach) else reach
	local zone = math.clamp(now + delta, 1, reach)
	self._aim = if zone >= reach then 0 else zone
	self._zoneText = ""
end

function ThrowController:_canThrow(): boolean
	-- never ask before the server cooldown has passed: a refused throw gets
	-- no answer, and the pad would then sit locked waiting for one
	return self._mode == "throw"
		and not self._busy
		-- not while a purchase or its celebration has the screen, nor under a page (Store, ODDS)
		and not Celebrate.busy()
		and not Screens.isOpen()
		and player:GetAttribute("Carrying") == nil
		and self._state.State ~= nil
		and os.clock() - self._sentAt >= T.ServerCooldownSeconds + 0.1
end

function ThrowController:_send(value: number, auto: boolean)
	local charge = chargeOf(value)
	self._busy = true
	self._frozen = value
	self._autoThrown = auto
	self._sentAt = os.clock()
	self._request:FireServer(charge, self._useLucky, auto, self._aim)
	if self._charge then
		Sound:Stop(self._charge, 0.1)
		self._charge = nil
	end
	local perfect = Throw.isPerfect(T, charge)
	if self._tapLabel then
		self._tapLabel.Text = if perfect then "PERFECT!" else "NICE THROW!"
	end
	-- the release itself (owner, 2026-11-29): a PERFECT gets an impact frame, a normal throw a small
	-- NICE!, both in the middle of the screen. Not for Auto Throw, which lets go every few seconds
	if not auto then
		ThrowRelease.play(perfect)
	end
	-- a refused throw sends nothing back: free the pad again
	task.delay(2.5, function()
		if self._busy and os.clock() - self._sentAt >= 2.4 and not self._playing then
			self._busy = false
			self:_rearm()
		end
	end)
end

-- the marker slides again
function ThrowController:_rearm()
	self._frozen = nil
	self._sweepStart = os.clock()
	self._sweep = -1
	if self._tapLabel then
		self._tapLabel.Text = "TAP TO THROW!"
	end
end

-- One press of the throw input: a throw on the pad, a skip during the
-- sequence (the first jumps to the final beat, the second ends it).
function ThrowController:_tap()
	local now = os.clock()
	if self._playing then
		-- a skip counts only once the food has landed and a moment has passed (owner, 2026-11-27:
		-- a skip in the wind-up or the flight sometimes broke the sequence)
		local landedAt = self._landedAt
		if
			landedAt
			and now - landedAt > (T.SkipAfterLandSeconds or 0)
			and now - self._playStart > T.RevealSkipSeconds
			and now - self._tapAt > 0.2
			-- (owner, 2026-11-28) a hero never caught before is never skipped: the whole reveal plays
			and not self._revealNew
		then
			self._tapAt = now
			self._taps += 1
		end
	elseif self:_canThrow() then
		self._tapAt = now
		self:_send(self:_value(), false)
	end
end

-- ------------------------------------------------------------------- ui --
-- The ThrowMeter screen (src/ui): a vertical meter with a band per reachable
-- zone and the perfect band on top, the marker and the bonus it is worth, the
-- Lucky Throw toggle and (with the pass) AUTO.

-- the wrapper that holds a toggle in its layout, or the toggle itself
local function cellOf(gui: Instance, name: string): GuiObject
	local cell = gui:FindFirstChild(name .. "Cell", true)
	if cell and cell:IsA("GuiObject") then
		return cell
	end
	return Screens.button(gui, name)
end

-- the corner count badge on the LUCKY toggle: the HUD's own "!" badge (red pill, ink outline, white bevel,
-- Luckiest Guy), widened by its number, standing on the button's top-right corner like every badge in the HUD
local function luckyBadge(button: GuiButton): { cell: Frame, text: TextLabel }?
	local ok, made = pcall(function()
		local cell = Instance.new("Frame")
		cell.Name = "CountBadgeCell"
		cell.BackgroundTransparency = 1
		cell.AnchorPoint = Vector2.new(1, 0)
		-- on the button's CELL (the button's own UIListLayout would place it in the row): the button sits 3 in from
		-- the cell's top-right, so this stands the badge 5 past that corner
		cell.Position = UDim2.new(1, 5, 0, -5)
		cell.Size = UDim2.fromOffset(0, 26)
		cell.AutomaticSize = Enum.AutomaticSize.X
		cell.ZIndex = 20
		cell.Parent = button.Parent or button
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 2)
		pad.PaddingRight = UDim.new(0, 2)
		pad.PaddingTop = UDim.new(0, 2)
		pad.PaddingBottom = UDim.new(0, 2)
		pad.Parent = cell
		local face = Instance.new("Frame")
		face.Name = "Badge"
		face.BackgroundColor3 = Color3.fromHex("F04438")
		face.Size = UDim2.fromOffset(22, 22)
		face.AutomaticSize = Enum.AutomaticSize.X
		face.ZIndex = 20
		face.Parent = cell
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = face
		local grad = Instance.new("UIGradient")
		grad.Rotation = -90
		grad.Color = ColorSequence.new(Color3.fromHex("DBDBDB"), Color3.new(1, 1, 1))
		grad.Parent = face
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 2
		stroke.Color = Color3.fromHex("0B0D2B")
		stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		stroke.Parent = face
		local inner = Instance.new("UIPadding")
		inner.PaddingLeft = UDim.new(0, 6)
		inner.PaddingRight = UDim.new(0, 6)
		inner.Parent = face
		local text = Instance.new("TextLabel")
		text.Name = "BadgeText"
		text.BackgroundTransparency = 1
		text.Size = UDim2.fromOffset(10, 22)
		text.AutomaticSize = Enum.AutomaticSize.X
		text.FontFace = Font.new("rbxasset://fonts/families/LuckiestGuy.json")
		text.TextSize = 16
		text.TextColor3 = Color3.new(1, 1, 1)
		text.TextXAlignment = Enum.TextXAlignment.Center
		text.Text = "0"
		text.ZIndex = 21
		text.Parent = face
		local nudge = Instance.new("UIPadding")
		nudge.PaddingTop = UDim.new(0, 4)
		nudge.Parent = text
		local ink = Instance.new("UIStroke")
		ink.Thickness = 1.5
		ink.Color = Color3.fromHex("0D0F2B")
		ink.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		ink.LineJoinMode = Enum.LineJoinMode.Bevel
		ink.Parent = text
		cell.Visible = false
		return { cell = cell, text = text }
	end)
	if not ok then
		warn(`[ThrowController] lucky badge failed inert: {made}`)
		return nil
	end
	return made
end

function ThrowController:_bindUi()
	local gui = Screens.get("ThrowMeter")
	gui.Enabled = false
	self._gui = gui
	local bar = Screens.frame(gui, "MeterBar")
	self._marker = Screens.frame(bar, "MeterMarker")
	self._bonusLabel = Screens.label(self._marker, "BonusLabel")
	self._bands = Screens.frame(gui, "ZoneBands")
	self._zoneLabel = Screens.label(gui, "ZonePreviewLabel")
	self._tapLabel = Screens.label(gui, "TapLabel")
	self._foodIcon = Screens.image(gui, "FoodIcon")
	self._luckyCell = cellOf(gui, "LuckyThrowToggle")
	self._luckyButton = Screens.button(gui, "LuckyThrowToggle")
	self._luckyCount = Screens.label(gui, "LuckyCount")
	self._luckyBadge = luckyBadge(self._luckyButton)
	self._autoCell = cellOf(gui, "AutoToggle")
	self._autoButton = Screens.button(gui, "AutoToggle")
	self._autoState = Screens.label(gui, "AutoState")
	self._autoState.Text = ""
	self._bonusLabel.Text = ""
	self._zoneLabel.Text = ""
	self._luckyCount.Text = ""
	self._tapLabel.Text = "TAP TO THROW!"
	local exit = gui:FindFirstChild("ExitButton", true)
	if exit and exit:IsA("GuiButton") then
		exit.Activated:Connect(function()
			self:_exitPad()
		end)
	end
	self._luckyCell.Visible = false
	self._autoCell.Visible = false

	-- the perfect band is the top slice of the meter, as tall as the config says
	local band = Screens.frame(gui, "PerfectBand")
	band.Size =
		UDim2.new(band.Size.X.Scale, band.Size.X.Offset, T.PerfectWindow / (1 - T.MinCharge), 0)

	-- a zone's key colour is the one its tab carries in the Hero Index
	local index = Screens.get("HeroIndex")
	for zone in Config.Zones do
		local tab = index:FindFirstChild("ZoneTab" .. zone, true)
		local fill = tab and tab:FindFirstChild("Fill", true)
		self._zoneColors[zone] = if fill and fill:IsA("GuiObject")
			then fill.BackgroundColor3
			else Theme.WHITE
	end

	-- The tap is read on the way DOWN: the charge is the marker at that
	-- instant. ThrowButton is the big invisible tap area, ThrowButtonFace the
	-- button the player sees; both throw.
	local tapArea = Screens.button(gui, "ThrowButton")
	self._tapArea = tapArea
	tapArea.MouseButton1Down:Connect(function()
		self:_tap()
	end)
	Screens.button(gui, "ThrowButtonFace").MouseButton1Down:Connect(function()
		self:_tap()
	end)
	-- The tap area reaches the real screen edges (the canvas is 16:9 and
	-- centred, a window can be wider). On a phone its left 40% is left to
	-- the thumbstick, or the player could never walk off the pad.
	local authoredWidth = tapArea.Size.X.Offset
	local function layoutTapArea(extra: number)
		local full = authoredWidth + extra
		local keep = if UserInputService.TouchEnabled then full * 0.4 else 0
		tapArea.Position =
			UDim2.new(0, keep - extra / 2, tapArea.Position.Y.Scale, tapArea.Position.Y.Offset)
		tapArea.Size = UDim2.new(0, full - keep, tapArea.Size.Y.Scale, tapArea.Size.Y.Offset)
	end
	layoutTapArea(Screens.extraWidth())
	Screens.Fitted:Connect(layoutTapArea)

	-- "TAP TO THROW!" belongs under the meter, clear of the character on the
	-- left: centre it on the meter instead of on the screen
	local tapLabel = self._tapLabel
	-- (UI v5.8: the bar sits centred in its MeterCase; the case is placed on the canvas)
	local case = gui:FindFirstChild("MeterCase", true)
	local placed = if case and case:IsA("GuiObject") then case else bar
	tapLabel.Position = UDim2.new(
		placed.Position.X.Scale,
		placed.Position.X.Offset + (0.5 - placed.AnchorPoint.X) * placed.Size.X.Offset,
		tapLabel.Position.Y.Scale,
		tapLabel.Position.Y.Offset
	)
	-- While the beginner guide's box sits at the bottom (owner, 2026-11-29) the meter's foot, ODDS, the food icon
	-- and this line make room for it (_placeTap); this is where each goes home to.
	local odds = gui:FindFirstChild("OddsButtonCell", true)
	self._oddsCell = if odds and odds:IsA("GuiObject") then odds else nil
	self._meterBar = bar
	self._tapHome = {
		position = tapLabel.Position,
		anchor = tapLabel.AnchorPoint,
		size = tapLabel.Size,
		align = tapLabel.TextXAlignment,
		barSize = bar.Size,
		odds = if self._oddsCell then self._oddsCell.Position else nil,
		food = self._foodIcon.Position,
	}
	-- AIM: the arrows either side of the "Lands in" line step the zone (UI v5.1)
	-- (the cell carries the button's lip: hide the cell, not only the button)
	self._aimBack = cellOf(gui, "AimBack")
	self._aimFurther = cellOf(gui, "AimFurther")
	Screens.button(gui, "AimBack").MouseButton1Down:Connect(function()
		self:_stepAim(-1)
	end)
	Screens.button(gui, "AimFurther").MouseButton1Down:Connect(function()
		self:_stepAim(1)
	end)
	-- ODDS: the live odds of the next throw (Pages/ThrowOdds)
	-- Pages are blocked while the player is held on the spot ("throwpad" cinematic): the odds
	-- page lifts that for itself and puts it back when it closes.
	Screens.button(gui, "OddsButton").Activated:Connect(function()
		if self._busy or self._playing then
			return
		end
		local hud = self._hud :: any
		if hud and hud.SetCinematic then
			hud:SetCinematic("throwpad", false)
		end
		Screens.open("ThrowOdds")
	end)
	-- THE LUCK BOOST on the throw screen (owner, 2026-11-28, after the reference's "100x LUCK" card: "just the
	-- normal luck", not the game pass): ONE Lucky Throw, a developer product, so the card is always up. The green
	-- Robux button opens Roblox's purchase dialog, DETAILS the LUCKY THROW sheet (lifting the spot's page block like ODDS
	-- does); a bought throw is switched on at once (_refreshUi)
	local boost = nil
	for _, row in Config.Monetization.Products do
		if row.Key == LUCK_BOOST then
			boost = row
		end
	end
	local card = gui:FindFirstChild("LuckBoostCard", true)
	-- a tap on the card's face must not reach the full-screen tap area under it (that would throw)
	if card and card:IsA("GuiObject") then
		card.Active = true
		-- the meter's screen draws on one global layer: whatever is inside the card is lifted over the card's
		-- own face, order kept (the Robux icon shipped at layer 0 and drew under it)
		for _, d in card:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex += card.ZIndex
			end
		end
		-- the sunburst turns and the glow breathes (Epic pace), the twinkles twinkle
		UiFx.scan(card)
		UiFx.setRarity(card, "Epic")
		-- a gold frame that runs round the card (the face's inner Bevel ring, turned into a spinning gold shimmer)
		local face = card:FindFirstChild("Face")
		local bevel = face and face:FindFirstChild("Bevel")
		if bevel and bevel:IsA("UIStroke") then
			bevel.Thickness = 4
			bevel.Color = Color3.new(1, 1, 1)
			bevel.Transparency = 0
			local shimmer = Instance.new("UIGradient")
			shimmer.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromHex("FFB020")),
				ColorSequenceKeypoint.new(0.45, Color3.fromHex("FFE680")),
				ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
				ColorSequenceKeypoint.new(0.55, Color3.fromHex("FFE680")),
				ColorSequenceKeypoint.new(1, Color3.fromHex("FFB020")),
			})
			shimmer.Parent = bevel
			UiFx.spinGradient(shimmer, 120)
		end
	end
	Screens.label(gui, "LuckBoostTitle").Text = `x{Config.Throw.LuckyThrowLuck} LUCK`
	Screens.label(gui, "LuckBoostSub").Text =
		`NEXT THROW: {string.upper(Config.Throw.LuckyFloor or "Epic")}+`
	if boost then
		-- what THIS player pays (Ui/Prices), never config's default price
		Prices.bind(Screens.label(gui, "LuckBoostPrice"), boost)
		-- the product's own icon (the same art as on Roblox), else the clover
		local icon = gui:FindFirstChild("LuckBoostIcon", true)
		if icon and icon:IsA("ImageLabel") then
			local key = StoreText.icon(boost, "IconLuckBig")
			icon:SetAttribute("IconKey", key)
			Screens.setIcon(icon, key)
		end
	end
	Screens.button(gui, "LuckBoostBuy").Activated:Connect(function()
		local menu = Knit.GetController("MenuController") :: any
		if boost and menu and menu.Prompt then
			menu:Prompt(boost, false)
		end
	end)
	Screens.button(gui, "LuckBoostDetails").Activated:Connect(function()
		if self._busy or self._playing then
			return
		end
		local hud = self._hud :: any
		if hud and hud.SetCinematic then
			hud:SetCinematic("throwpad", false)
		end
		-- the LUCKY THROW sheet: normal next to lucky for every chance (Pages/LuckDetails), with its own buy button
		Screens.open("LuckDetails")
	end)
	Screens.Closed:Connect(function(name: string)
		local hud = self._hud :: any
		if
			(name == "ThrowOdds" or name == "Store" or name == "LuckDetails")
			and self._locked
			and hud
			and hud.SetCinematic
		then
			hud:SetCinematic("throwpad", true)
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local key = input.KeyCode
		if key == Enum.KeyCode.Q or key == Enum.KeyCode.ButtonL1 then
			self:_stepAim(-1)
		elseif key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonR1 then
			self:_stepAim(1)
		end
	end)
	self._luckyButton.Activated:Connect(function()
		self._useLucky = not self._useLucky
		self:_refreshUi()
		-- (owner 2026-11-30: "we can't know when lucky is enabled", "x2 feels like 2x luck") say what it does
		local hud = self._hud :: any
		if hud and hud.Toast then
			if self._useLucky then
				hud:Toast(
					`LUCKY THROW ON: x{T.LuckyThrowLuck} LUCK, NEVER BELOW {string.upper(
						T.LuckyFloor
					)}`,
					"good"
				)
			else
				hud:Toast("LUCKY THROW OFF: SAVED FOR LATER", "info")
			end
		end
	end)
	self._autoButton.Activated:Connect(function()
		self._auto = not self._auto
		self:_refreshUi()
	end)
	-- STOP AUTO (UI v5.8, owner 2026-11-28: "how to auto off throw, i cant do it"): the meter's AUTO
	-- toggle is up only for a moment between auto throws, so while Auto Throw runs a STOP AUTO button
	-- stays on the top layer (HudFx), over the throw's cinematic and the reveal too
	local fx = Screens.get("HudFx")
	local stop = Screens.button(fx, "AutoStop")
	-- (the cell carries the button's lip: show and hide the cell)
	local stopCell = cellOf(fx, "AutoStop")
	stopCell.Visible = false
	self._autoStop = stopCell
	stop.Activated:Connect(function()
		self:_stopAuto()
	end)
end

-- Auto Throw off: the throw in the air still lands, no new one starts
function ThrowController:_stopAuto()
	if not self._auto then
		return
	end
	self._auto = false
	Sound:Play("ui_close")
	local hud = self._hud :: any
	if hud and hud.Toast then
		hud:Toast("Auto Throw is OFF", "info")
	end
	self:_refreshUi()
end

-- the toggles and the food follow the state
function ThrowController:_refreshUi()
	local state = self._state.State
	if not state or not self._gui then
		return
	end
	local throws = state.luckyThrows or 0
	-- a Lucky Throw just bought (the card's Robux button) is switched on for the next throw
	if self._luckSeen ~= nil and throws > self._luckSeen then
		self._useLucky = true
	end
	self._luckSeen = throws
	if throws <= 0 then
		self._useLucky = false
	end
	-- the Lucky Throw card stays away while the beginner guide runs (owner, 2026-11-28: sell it after)
	local luckCard = self._gui:FindFirstChild("LuckBoostCard", true)
	if luckCard and luckCard:IsA("GuiObject") then
		luckCard.Visible = not Guide.active(state)
	end
	-- LUCKY reads like AUTO beside it: ON (gold) / OFF (grey); how many Lucky Throws are owned sits in the
	-- corner badge (owner 2026-11-30: "x2" read as 2x luck)
	self._luckyCount.Text = if self._useLucky then "ON" else "OFF"
	Screens.setButtonState(self._luckyButton, if self._useLucky then "gold" else "off")
	local badge = self._luckyBadge
	if badge then
		badge.text.Text = tostring(math.min(throws, 999))
		badge.cell.Visible = throws > 0
	end
	self._luckyCell.Visible = throws > 0
	self._autoCell.Visible = state.passes ~= nil and state.passes.AutoThrow == true
	Screens.setButtonState(self._autoButton, if self._auto then "afford" else "shipped")
	self._autoState.Text = if self._auto then "ON" else "OFF"
	-- the food this throw will use: the best one owned for the aimed zone, or the pinned one
	local aimed = if self._aim > 0 then math.min(self._aim, self:_reach()) else self:_reach()
	local thrown = FoodLook.current(state, aimed)
	local thrownId = if thrown then thrown.Id else state.food
	self._thrownId = thrownId
	if self._gui:GetAttribute("FoodShown") ~= thrownId then
		self._gui:SetAttribute("FoodShown", thrownId)
		Screens.setIcon(self._foodIcon, FoodLook.iconKey(thrownId))
	end

	self:_syncAim()
	-- the meter is a DEPTH meter now: the old zone marks are gone
	for _, band in self._zoneBands do
		band.Visible = false
	end
end

-- ROOM FOR THE GUIDE'S BOX (owner, 2026-11-29: the beginner guide's box sits at the bottom, between THROW and the
-- meter, and nothing may be covered or shrunk unreadable): while Screens' bottom reserve is up (the box is showing)
-- the meter is GUIDE_SQUEEZE shorter at its foot, ODDS and the food icon rise with that foot, and "TAP TO THROW!"
-- (whose home is under the meter, where the box now is) stands right-aligned to ODDS's left, on ODDS's line.
-- Everything goes home when the box goes. The meter's insides are all laid out by scale, so they follow.
local GUIDE_SQUEEZE = 30 -- canvas px: THROW's top (636) less ODDS's foot (511) is 125, the box needs 130 + two gaps
local TAP_GAP = 14 -- canvas px between the moved line and ODDS
local TAP_MOVED_WIDTH = 360
local function lifted(item: GuiObject, home: UDim2, by: number)
	local want = home + UDim2.fromOffset(0, -by)
	if item.Position ~= want then
		item.Position = want
	end
end
function ThrowController:_placeTap()
	local label, home, odds = self._tapLabel, self._tapHome, self._oddsCell
	if not (label and home) then
		return
	end
	local guided = Screens.getBottomReserve() > 0
	local squeeze = if guided then GUIDE_SQUEEZE else 0
	local bar, food = self._meterBar, self._foodIcon
	if bar and home.barSize then
		local want = home.barSize + UDim2.fromOffset(0, -squeeze)
		if bar.Size ~= want then
			bar.Size = want
		end
	end
	if odds and home.odds then
		lifted(odds, home.odds, squeeze)
	end
	if food and home.food then
		lifted(food, home.food, squeeze)
	end
	if guided and odds and home.odds then
		local left = odds.Position.X.Offset - odds.AnchorPoint.X * odds.Size.X.Offset
		local middle = odds.Position.Y.Offset + (0.5 - odds.AnchorPoint.Y) * odds.Size.Y.Offset
		label.AnchorPoint = Vector2.new(1, 0.5)
		label.Position =
			UDim2.new(odds.Position.X.Scale, left - TAP_GAP, odds.Position.Y.Scale, middle)
		label.Size = UDim2.new(0, TAP_MOVED_WIDTH, home.size.Y.Scale, home.size.Y.Offset)
		label.TextXAlignment = Enum.TextXAlignment.Right
	elseif label.Position ~= home.position then
		label.AnchorPoint = home.anchor
		label.Position = home.position
		label.Size = home.size
		label.TextXAlignment = home.align
	end
end

-- every frame the meter is up: the marker, what it is worth, where it lands
function ThrowController:_tickMeter()
	local state = self._state.State
	if not state then
		return
	end
	self:_placeTap()
	local value = self:_value()
	self._marker.Position = UDim2.fromScale(0.5, 1 - value)
	local charge = chargeOf(value)
	local full = state.power
	local tier = state.rebirth or 0
	local zoneIndex, depth =
		Throw.landing(T, Config.Zones, full, tier, if self._aim > 0 then self._aim else nil, charge)
	-- deeper in the zone = more luck: that is what the marker is worth
	local bonus = `+{math.floor(depth * T.DepthLuckBonus * 100 + 0.5)}% LUCK`
	if bonus ~= self._bonusText then
		self._bonusText = bonus
		self._bonusLabel.Text = bonus
	end
	local zone = Config.Zones[zoneIndex]
	local lands = `Lands in: {zone.Name}`
	if lands ~= self._zoneText then
		self._zoneText = lands
		self._zoneLabel.Text = lands
		-- an arrow shows only when the aim can move that way
		local reach = Throw.reach(Config.Zones, full, tier)
		self._aimBack.Visible = zoneIndex > 1
		self._aimFurther.Visible = zoneIndex < reach
	end
end

-- The meter's sounds and the lucky glow: throw_charge each time the marker
-- starts up the meter, LuckyThrow_Charge on the hand while a lucky throw is
-- armed (it goes when the food leaves the hand).
function ThrowController:_tickCharge()
	if not self._frozen and not self._busy then
		local sweep =
			math.floor((os.clock() - self._sweepStart) / (2 * T.ChargeSeconds * self._sweepScale))
		if sweep ~= self._sweep then
			self._sweep = sweep
			self._charge = Sound:Play("throw_charge")
		end
	end
	self:_setLuckyFx(self._useLucky)
end

function ThrowController:_setLuckyFx(on: boolean)
	local live = self._luckyFx
	if on and not live then
		local character = player.Character
		local hand = character and character:FindFirstChild("RightHand")
		if hand and hand:IsA("BasePart") then
			self._luckyFx = Vfx.play("LuckyThrow_Charge", hand, { loop = true })
		end
	elseif not on and live then
		live.stop()
		self._luckyFx = nil
	end
end

-- The furthest zone this player has caught a hero in (the index carries every
-- hero ever caught): a gate past it is a first, and fires Zone_Unlock.
function ThrowController:_readBestZone(state: any)
	local best = self._bestZone
	for id in state.index or {} do
		local character = MAPS.character[id]
		local zone = if character then ZONE_INDEX[character.Zone] else nil
		if zone and zone > best then
			best = zone
		end
	end
	self._bestZone = best
end

-- ----------------------------------------------------------------- lock --

local controls: any = nil
local function getControls(): any
	if controls then
		return controls
	end
	local ok, module = pcall(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local playerModule = scripts and scripts:FindFirstChild("PlayerModule")
		return if playerModule then (require :: any)(playerModule) else nil
	end)
	if ok and module then
		controls = module:GetControls()
	end
	return controls
end

-- The "YOUR SPOT" sign over the player's own circle on the stage (Map.HubV2.ThrowStage.SpotHint<i>):
-- every sign starts hidden; each client shows only its own, and only while it is not standing on it.
-- nil while the stage is not streamed in.
function ThrowController:_spotHint(): BillboardGui?
	local state = self._state.State
	local stage = workspace:FindFirstChild("Map")
	stage = stage and stage:FindFirstChild("HubV2")
	stage = stage and stage:FindFirstChild("ThrowStage")
	local anchor = stage and state and state.plot and stage:FindFirstChild("SpotHint" .. state.plot)
	local hint = anchor and anchor:FindFirstChild("Hint")
	return if hint and hint:IsA("BillboardGui") then hint else nil
end

-- Hold the player on the throw spot. The SERVER snaps them to the spot's centre facing the lane and
-- anchors them (ThrowService:SetPad, like training); here the controls go off, the HUD fades out
-- and the camera is throw mode's. Released by the Exit button (or X) only. Found in play
-- 2026-11-16: the client-only hold leaked (the player still walked off the pad), and the old exit
-- walked the character away with Humanoid:MoveTo, which could resume seconds later on its own.
function ThrowController:_lock(on: boolean, how: string?)
	if on == self._locked then
		return
	end
	self._locked = on
	self._lockedAt = os.clock()
	UiFx.activate("throwpad", on) -- the luck boost card's rays and twinkles
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local c = getControls()
	local root = rootPart()
	-- The client holds the player AT ONCE (owner's review 5: "after I enter the throwing area I
	-- can still move"): the server refused the lock whenever its copy of a walking player was
	-- still a few studs short of the pad, and this Roblox build has no control module to switch
	-- off, so the player walked straight through. Snap to the pad centre and anchor locally; the
	-- server's own snap and anchor follow (asked twice, in case the first ask arrives early).
	local state = self._state.State
	if on and root and state and state.plot then
		local x, z = World.throwSpot(W, state.plot, COUNT)
		local at = Vector3.new(x, root.Position.Y, z)
		root.AssemblyLinearVelocity = Vector3.zero
		root.CFrame = CFrame.lookAt(at, at + Vector3.zAxis)
		root.Anchored = true
	elseif not on and root then
		root.Anchored = false
	end
	if self._padRemote then
		local remote = self._padRemote
		remote:FireServer(if how then how else on)
		if on then
			task.delay(0.5, function()
				if self._locked then
					remote:FireServer(if how then how else true)
				end
			end)
		end
	end
	-- the spot's own "YOUR SPOT" sign is pointless while standing on it
	local hint = self:_spotHint()
	if hint then
		hint.Enabled = not on
	end
	if humanoid then
		-- cancel any walk target left over from before (a MoveTo resumes when walking is back)
		humanoid:Move(Vector3.zero)
		if root then
			humanoid:MoveTo(root.Position)
		end
		humanoid.AutoRotate = not on
	end
	if on then
		if c then
			c:Disable()
		end
		Sound:Play("pad_enter")
		-- the throw clip is fetched now, not on the first throw (owner's review 4: the wind-up came
		-- late, the food sat in a still hand)
		if humanoid then
			Motion.load(humanoid, "Throw")
		end
	elseif c then
		c:Enable()
	end
	local hud = self._hud :: any
	if hud and hud.SetCinematic then
		hud:SetCinematic("throwpad", on)
	end
end

-- Stepping onto the stage anywhere takes the player to the spot in the middle: a short glide
-- (anchored here, so nothing pushes back), then the lock (owner, 2026-11-27: "when we go to throw
-- it should take us to the centre automatically smoothly").
function ThrowController:_enter()
	local root = rootPart()
	local state = self._state.State
	if self._gliding or self._locked or not root or not state or not state.plot then
		return
	end
	self._gliding = true
	local c = getControls()
	if c then
		c:Disable()
	end
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:Move(Vector3.zero)
	end
	local x, z = World.throwSpot(W, state.plot, COUNT)
	local at = Vector3.new(x, root.Position.Y, z)
	local to = CFrame.lookAt(at, at + Vector3.zAxis)
	-- (owner, 2026-11-28: "why is it dragging me like that, I wanted a smooth fade in-out and put me in
	-- the centre") the player stops where they stepped on, the screen fades to dark, they are set on the
	-- spot while it is dark (no glide to watch) and it fades back in with the camera behind the shoulder
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	ScreenFade.dip(0.25, 0.25, 0.45, function()
		self._gliding = false
		if not root.Parent then
			return
		end
		root.CFrame = to
		self._snapCamera = true
		-- (the move was this client's alone: the server's copy still stands where the player stepped
		-- on, so it is asked to bring it, like the THROW button)
		self:_lock(true, "go")
	end)
end

--- The HUD's THROW button: to the spot from anywhere (the server brings the character).
function ThrowController:GoThrow()
	if self._locked or self._gliding or self._playing then
		return
	end
	-- (a hero in the hands goes back to the backpack on the server's side: nothing to refuse)
	self._leaving = false
	-- (owner, 2026-11-28: "when I click throw why does it teleport me first and then fade") the screen
	-- goes dark FIRST; only then does the server move the character, and it fades back in on the spot
	-- with the camera behind the shoulder
	self._gliding = true
	ScreenFade.dip(0.25, 0.35, 0.45, function()
		self._gliding = false
		self._snapCamera = true
		self:_lock(true, "go")
	end)
end

--- (plan 21) A tapped plot badge: to that base's entrance under a fade (the server moves the character, off the
--- throw spot and out of training). Refused while a throw plays or the player is on the spot (the stage's
--- camera is this controller's: leave with X first).
function ThrowController:GoBase(index: number): boolean
	if self._locked or self._gliding or self._playing then
		return false
	end
	local remote = self._padRemote
	if not remote then
		return false
	end
	self._gliding = true
	ScreenFade.dip(0.25, 0.35, 0.45, function()
		self._gliding = false
		remote:FireServer("base", index)
	end)
	return true
end

-- Everyone throws from the same spot, so whoever stands on it is hidden from everyone else
-- (the server marks the character OnThrowSpot): only here, only how it is drawn.
function ThrowController:_tickGhosts()
	for _, other in Players:GetPlayers() do
		local character = other.Character
		if other ~= player and character then
			local hidden = character:GetAttribute("OnThrowSpot") == true
			if hidden or self._ghosts[character] then
				for _, d in character:GetDescendants() do
					if d:IsA("BasePart") or d:IsA("Decal") then
						d.LocalTransparencyModifier = if hidden then 1 else 0
					elseif d:IsA("BillboardGui") then
						d.Enabled = not hidden
					end
				end
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.DisplayDistanceType = if hidden
						then Enum.HumanoidDisplayDistanceType.None
						else Enum.HumanoidDisplayDistanceType.Viewer
				end
				self._ghosts[character] = if hidden then true else nil
			end
		end
	end
	for character in self._ghosts do
		if not character.Parent then
			self._ghosts[character] = nil
		end
	end
end

-- (defined below, with the flight code)
local makeFood: (foodId: string) -> Part

-- THE FOOD IN THE HANDS (plan 13 phase C). On the throw spot the player holds the food the next
-- throw will use, in its own hold pose (Fx/FoodFx: one hand, both hands, or flat at the hip), so
-- the throw starts from a pose that already says what kind of throw it is. Gone while a throw's
-- cinematic plays (ThrowSequence makes its own food in the same hands) and off the spot.
function ThrowController:_dropHeld()
	local held = self._held
	if held then
		self._held = nil
		held.ball:Destroy()
		Motion.stop(held.track, 0.12)
	end
end

function ThrowController:_tickHeld()
	local foodId = if self._mode == "throw" and not self._playing then self._thrownId else nil
	local held = self._held
	if held and held.foodId ~= foodId then
		self:_dropHeld()
		held = nil
	end
	local character = player.Character
	if not foodId or not character then
		return
	end
	local class = FoodFx.throwClass(foodId)
	if not held then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local ball = makeFood(foodId)
		local trail = ball:FindFirstChildOfClass("Trail")
		if trail then
			trail.Enabled = false
		end
		held = {
			foodId = foodId,
			ball = ball,
			size = FoodHold.sizeOf(ball),
			track = if humanoid
				then Motion.play(humanoid, FoodFx.clips(foodId).hold, { fade = 0.2, looped = true })
				else nil,
		}
		self._held = held
		Sound:Play("food_ready")
	end
	local at = FoodHold.cframe(character, class, held.size)
	if at then
		held.ball.CFrame = at
	end
end

-- Leave the throw spot: the server sets the character down just behind the pad, facing the plot.
function ThrowController:_exitPad()
	-- X / Backspace while Auto Throw runs: that stops it first
	if self._auto then
		self:_stopAuto()
		if self._playing then
			return
		end
	end
	if not self._locked or self._playing then
		return
	end
	self._leaving = true
	self:_lock(false)
	Sound:Play("ui_close")
end

-- ----------------------------------------------------------------- mode --

function ThrowController:_setMode(mode: string)
	local was = self._mode
	if mode == was then
		return
	end
	self._mode = mode
	self._hud:SetMode(mode)
	self._heroes:SetPlatesHidden(mode == "cinematic")
	local camera = workspace.CurrentCamera
	if mode == "normal" then
		ContextActionService:UnbindAction(TAP_ACTION)
		camera.CameraType = Enum.CameraType.Custom
		self:_setLuckyFx(false)
		if self._charge then
			Sound:Stop(self._charge, 0.1)
			self._charge = nil
		end
		return
	end
	if was == "normal" then
		-- Space would jump off the pad: while throwing, it throws
		ContextActionService:BindActionAtPriority(
			TAP_ACTION,
			function(_, inputState: Enum.UserInputState)
				if inputState == Enum.UserInputState.Begin then
					self:_tap()
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value,
			table.unpack(TAP_KEYS)
		)
	end
	if mode == "throw" then
		camera.CameraType = Enum.CameraType.Scriptable
		local root = rootPart()
		if was == "cinematic" and root then
			-- back from a sequence, under its white flash: cut, do not travel
			camera.CFrame = shoulderCamera(root)
		end
		if was == "normal" then
			self:_rearm()
		end
	end
end

-- -------------------------------------------------------------- sequence --

-- The food's real model, if the place has it (ReplicatedStorage.Assets.Foods).
local function foodTemplate(foodId: string): Model?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local foods = assets and assets:FindFirstChild("Foods")
	local found = foods and foods:FindFirstChild(FoodLook.modelKey(foodId))
	return if found and found:IsA("Model") then found else nil
end

-- Thrown food is drawn bigger than it is in the hand: it has to read from the
-- far end of a lane on a phone.
local FLIGHT_SCALE = 1.7
local FLIGHT_GROW = 0.25 -- seconds from hand size to FLIGHT_SCALE after the release

-- How a food turns in flight, by its template's Throw attribute (design/foods.json, plan 13):
--   heave  a bowl, plate, tray or box flies LEVEL, its top leaning toward the chase camera behind
--          it, with a slow flat turn: the soup never points at the ground
--   spin   a skewer or a stick flips end over end, like a thrown knife
--   disc   a FLAT spin food (a pizza, a slice of toast) spins like a frisbee: flat, fast, its top
--          leaning toward the chase camera (end over end, a pizza showed its underside half the time)
--   else   a small solid food tumbles, slowly enough for its texture to be read
local HEAVE_LEAN = CFrame.Angles(math.rad(-22), 0, 0)
local function flightTurn(style: any, t: number): CFrame
	if style == "heave" then
		return HEAVE_LEAN * CFrame.Angles(0, t * 1.2, 0)
	elseif style == "disc" then
		return HEAVE_LEAN * CFrame.Angles(0, t * 14, 0)
	elseif style == "spin" then
		return CFrame.Angles(t * 7, 0, 0)
	end
	return CFrame.Angles(t * 2.6, t * 1.5, 0)
end

function makeFood(foodId: string): Part
	local food = MAPS.food[foodId]
	local ball = Instance.new("Part")
	ball.Name = "ThrownFood"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.8, 1.8, 1.8)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CanQuery = false
	ball.CanTouch = false
	ball.Material = Enum.Material.Neon
	ball.Color = FoodLook.color(food)
	local trail = Instance.new("Trail")
	local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
	a0.Position = Vector3.new(0, 0.9, 0)
	a1.Position = Vector3.new(0, -0.9, 0)
	a0.Parent = ball
	a1.Parent = ball
	trail.Attachment0 = a0
	trail.Attachment1 = a1
	trail.Lifetime = 0.55
	trail.LightEmission = 0.6
	trail.Color = ColorSequence.new(Color3.new(1, 1, 1), ball.Color)
	trail.Transparency = NumberSequence.new(0.1, 1)
	trail.Parent = ball
	local template = foodTemplate(foodId)
	if template then
		-- the ball stays as the invisible carrier (the flight code moves it and
		-- the trail hangs off it); the model rides on it
		ball.Transparency = 1
		-- in the hand the food is its own size (design/foods.json `size`); it grows to
		-- FLIGHT_SCALE as it leaves the hand (below), so it is not torso-sized in the wind-up
		-- (a template's own Scale is NOT 1: install_foods sized each to its `size` with ScaleTo,
		-- so every size here is relative to it; an absolute ScaleTo(1.7) flew foods 2-4.5x big)
		local model = template:Clone()
		local handScale = model:GetScale()
		local flightScale = handScale * FLIGHT_SCALE
		model:PivotTo(ball.CFrame)
		for _, piece in model:GetDescendants() do
			if piece:IsA("BasePart") then
				piece.Anchored = false
				piece.CanCollide = false
				piece.CanQuery = false
				piece.CanTouch = false
				piece.Massless = true
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = ball
				weld.Part1 = piece
				weld.Parent = piece
			end
		end
		model.Parent = ball
		local style = model:GetAttribute("Throw")
		if style == "spin" then
			-- a spin food much wider than it is tall is a disc
			local _, box = model:GetBoundingBox()
			if box.Y < 0.5 * math.max(box.X, box.Z) then
				style = "disc"
			end
		end
		-- tumble IN FLIGHT only (ThrowSequence sets "Tumble"); landed or in a hand it stays upright
		-- (owner's review 5: "rotating like a tyre even after landing and in the hand")
		local grownAt: number? = nil
		local spin = RunService.RenderStepped:Connect(function()
			if ball:GetAttribute("Tumble") == true then
				local t = os.clock()
				if grownAt == nil then
					grownAt = t
				end
				local g = math.clamp((t - (grownAt :: number)) / FLIGHT_GROW, 0, 1)
				if model.Parent and model:GetScale() < flightScale then
					model:ScaleTo(handScale + (flightScale - handScale) * (1 - (1 - g) * (1 - g)))
				end
				ball.CFrame = CFrame.new(ball.Position) * flightTurn(style, t)
			end
		end)
		-- landed (or the flight was skipped in a frame): flight size at once, which the
		-- pick-up in ThrowSequence shrinks back to hand size
		local landed = ball:GetAttributeChangedSignal("Tumble"):Connect(function()
			if ball:GetAttribute("Tumble") == false and model.Parent then
				model:ScaleTo(flightScale)
			end
		end)
		ball.Destroying:Once(function()
			spin:Disconnect()
			landed:Disconnect()
		end)
	end
	ball.Parent = workspace
	return ball
end

function ThrowController:_play(result: any)
	local state = self._state.State
	self._playing = true
	self:_dropHeld()
	self._busy = true
	self._abort = false
	self._taps = 0
	self._landedAt = nil
	self._playStart = os.clock()
	self:_setMode("cinematic")
	self._hud:HoldIncome(true)

	-- a NEW hero's reveal is never skipped or shortened by hand (Auto Throw keeps its fast reveal)
	self._revealNew = result.isNew == true and not self._autoThrown
	local fast = self._autoThrown
		or (state ~= nil and state.settings.fastReveal == true and not self._revealNew)
	local early = false
	local ok, err = pcall(function()
		early = ThrowSequence.play({
			result = result,
			-- the server says which food it threw (auto-pick); the pinned one is the fallback
			foodId = if typeof(result.food) == "string"
				then result.food
				elseif state then state.food
				else "",
			plot = if state and state.plot then state.plot else 1,
			fast = fast,
			noSkip = self._revealNew,
			-- a hand catch ends on a fade from the hero, and the player comes to in front of their base
			exitFade = result.uid ~= nil and not self._autoThrown,
			sentAt = self._sentAt,
			taps = function(): number
				return self._taps
			end,
			landed = function()
				self._landedAt = os.clock()
			end,
			aborted = function(): boolean
				return self._abort
			end,
			makeFood = makeFood,
			build = function(
				id: string,
				mut: string?,
				size: string?,
				bare: boolean?
			): (Model, number)
				return self._heroes:Build(id, mut, size, bare)
			end,
			animate = function(model: Model): any
				return self._heroes:Animate(model)
			end,
			land = function(model: Model, holding: boolean?)
				self._heroes:RevealAnimate(model, holding, result.flavorMatch == true)
			end,
			bestZone = self._bestZone,
			released = function()
				self:_setLuckyFx(false)
			end,
			zoneCross = function(index: number)
				local zone = Config.Zones[index]
				local hud = self._hud :: any
				if zone and hud and hud.ZoneCross then
					hud:ZoneCross(zone.Name, ZONE_COLORS[index] or Color3.new(1, 1, 1), index)
				else
					Sound:Play("zone_cross")
				end
			end,
		})
	end)
	if not ok then
		warn(`[ThrowController] throw sequence failed inert: {err}`)
	end
	-- it ended before the server's arrival time (skipped, or the fast
	-- version): the hero comes to the plot now instead of standing unseen
	if (early or not ok) and result.uid then
		self._heroes:ArriveNow(result.uid)
	end
	self._hud:HoldIncome(false)
	self._playing = false
	self._busy = false
	self._lastZone = result.zone
	self._bestZone = math.max(self._bestZone, result.zone or 0)
	-- a hand-thrown catch comes to the hands: the throw is over, the player steps off the pad
	-- holding it and walks to a pedestal (owner's review 3). Auto Throw seats its catches itself.
	-- (owner, 2026-11-27: "after we get them we should be there in our base": the server sets the
	-- player down in front of their own base, the pedestals right there)
	local carrying = result.uid ~= nil and player:GetAttribute("Carrying") ~= nil
	-- (owner, 2026-11-28: "when we get the npc after the throw we should be at the base plot entrance
	-- facing our plot, with the npc equipped in our hand") every hand catch: under a fade the server sets
	-- the player down in front of their own base, the hero in their hands, the camera behind them
	-- looking at their pedestals. Auto Throw keeps throwing from the spot.
	if result.uid ~= nil and not self._autoThrown and self._locked then
		self._leaving = true
		-- the sequence ended on a fade to dark from the hero: move home in the dark, then lift it there
		local wasCovered = ScreenFade.covered()
		local function home()
			self:_lock(false, "home")
			task.delay(0.3, function()
				local root = rootPart()
				local camera = workspace.CurrentCamera
				if root and not self._locked and camera.CameraType == Enum.CameraType.Custom then
					local at = root.Position
					camera.CFrame =
						CFrame.lookAt(at + Vector3.new(0, 9, 16), at + Vector3.new(0, 2, -12))
				end
				if wasCovered then
					task.wait(0.15)
					ScreenFade.uncover(0.55)
				end
			end)
		end
		if wasCovered then
			home()
		else
			ScreenFade.dip(0.25, 0.45, 0.5, home)
		end
	elseif ScreenFade.covered() then
		ScreenFade.uncover(0.4) -- never leave the screen dark
	end
	pcall(self._afterCatch, self, result, carrying)
	pcall(self._sealHint, self, result)
	self:_rearm()
	self:_setMode(self:_wantedMode())
end

-- The sealed gate stopped this throw (the server's `sealed`): the HUD and its REBIRTH notice are
-- hidden while the player is held on the stage, so the stage says it (phase F playtest: a player
-- past the seal kept throwing into the last open zone with no hint). Once per rebirth tier, then
-- every SEAL_HINT_EVERY sealed throws.
local SEAL_HINT_EVERY = 10
function ThrowController:_sealHint(result: any)
	local state = self._state.State
	if not result.sealed or not state then
		self._sealedThrows = 0
		return
	end
	local tier = state.rebirth or 0
	local nextTier = Progress.nextRebirth(Config, tier)
	if not nextTier then
		return
	end
	self._sealedThrows = (self._sealedThrows or 0) + 1
	if self._sealToldTier == tier and self._sealedThrows % SEAL_HINT_EVERY ~= 0 then
		return
	end
	self._sealToldTier = tier
	local opens = Config.Zones[nextTier.Unseals[1]]
	local hud = self._hud :: any
	if Progress.canRebirth(Config, tier, state.power, state.yen) then
		-- (a toast holds about 48 characters on one line)
		hud:Toast(
			`REBIRTH READY! Step off to open {if opens then opens.Name else "more zones"}`,
			"good"
		)
	else
		hud:Toast(`SEALED GATE: rebirth for {Format.short(nextTier.YenCost)} yen to go on`, "info")
	end
end

-- Back on the pad after a catch: a Rare or better makes the player
-- celebrate; a hero auto-sold for yen pops coins.
function ThrowController:_afterCatch(result: any, carrying: boolean?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootPart()
	local rarity = Config.Rarities[result.rarity]
	-- no cheer while the hands are full (CarryHold plays)
	if humanoid and rarity and rarity.Order >= CELEBRATE_ORDER and not carrying then
		Motion.play(humanoid, "Celebrate")
	end
	-- a hand throw's catch is in the hands (and on the hotbar): say how to set it down
	-- (not during the beginner guide: its own box is saying exactly this, plan 18)
	local state = self._state.State
	local guided = state ~= nil and Guide.active(state)
	if
		result.action == "bench"
		and (result.bar or result.held)
		and not self._autoThrown
		and not guided
	then
		local hud = self._hud :: any
		if hud and hud.Toast then
			hud:Toast("Walk to a pedestal and press E to place it!", "good")
			-- a full hotbar made room for it: say who went to the backpack
			local out = typeof(result.bumped) == "string" and MAPS.character[result.bumped] or nil
			if out then
				hud:Toast(`Hotbar full: {out.Name} to backpack`, "info")
			end
		end
	end
	if typeof(result.soldYen) == "number" and result.soldYen > 0 and root then
		Vfx.play("Coin_Pop", root.Position + Vector3.new(0, 2, 0))
		Sound:Play("coin_tick")
	end
end

-- Where another player's throw starts: over their own character if it is
-- there (their pad is a raised stage), else over their pad.
function ThrowController:_throwerPosition(plot: number): Vector3
	local plotState = self._state.Plots[plot]
	local owner = if plotState and plotState.owner
		then Players:GetPlayerByUserId(plotState.owner)
		else nil
	local character = owner and owner.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position + Vector3.new(0, 2.5, 3)
	end
	local x, z = World.throwSpot(W, plot, COUNT)
	return Vector3.new(x, W.GroundY + 8, z + 3)
end

-- another player's throw: only the food flying and a small burst, no camera
function ThrowController:_watch(seen: any)
	local from = self:_throwerPosition(seen.plot)
	local target = Vector3.new(seen.x, W.LaneY + 2, seen.z)
	local ball = makeFood(seen.food)
	local trailName, tint = ThrowSequence.trailFor(seen.food)
	local trailFx = Vfx.play(trailName, ball, { loop = true, tint = tint })
	local trail = ball:FindFirstChildOfClass("Trail")
	if trail and trailFx.authored then
		trail.Enabled = false
	end
	-- in flight: it grows to flight size and turns its own way (makeFood reads "Tumble")
	ball:SetAttribute("Tumble", true)
	task.spawn(function()
		local t0 = os.clock()
		while ball.Parent do
			local t = math.clamp((os.clock() - t0) / seen.flight, 0, 1)
			-- CFrame, never Position: setting Position re-welds the carrier and leaves the food behind
			ball.CFrame = ball.CFrame.Rotation + ThrowSequence.arcPoint(from, target, t)
			if t >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
		trailFx.stop()
		ball:SetAttribute("Tumble", false)
		ball.CFrame = CFrame.new(target)
		-- the dish's own landing, smaller and without sound or shake (it is someone else's throw)
		local floor = Vector3.new(seen.x, W.LaneY + 0.15, seen.z)
		local landName, landTint = FoodFx.landing(seen.food)
		local landed = Vfx.play(landName, floor, { scale = 0.7, tint = landTint, mult = 0.5 })
		if not landed.authored and landName ~= "Land_Impact" then
			Vfx.play("Land_Impact", floor, { scale = 0.7, mult = 0.5 })
		end
		task.wait(seen.reveal + T.LandPauseSeconds)
		-- a short reveal, no camera, no sound
		Vfx.play("Reveal_" .. tostring(seen.rarity), target, {
			scale = 0.6,
			tint = Theme.rarity(seen.rarity),
			mult = 0.3,
		})
		ball:Destroy()
	end)
end

function ThrowController:_wantedMode(): string
	if self._playing then
		return "cinematic"
	end
	return if self._locked and not self._leaving and not Screens.isOpen() then "throw" else "normal"
end

function ThrowController:KnitStart()
	-- the clips of a throw, its reveal, the carry and a rebirth are fetched at once, not on first use
	Motion.preload({
		"Throw",
		"ThrowHeave",
		"ThrowSpin",
		"HoldPitch",
		"HoldHeave",
		"HoldSpin",
		"HeroStalk",
		"HeroPickUp",
		"HeroMenace",
		"Eat",
		"CarryHold",
		"PlaceHero",
		"RebirthAwaken",
	})
	-- every food model is fetched in the background soon after joining: a food first shown on a
	-- "NEW FOOD!" card, in the shop or in the hand is then already there (found in play: about half
	-- of the cards came up with an empty stage the first time a food was shown)
	task.spawn(Vfx.preload)
	task.delay(4, function()
		local assets = ReplicatedStorage:FindFirstChild("Assets")
		local foods = assets and assets:FindFirstChild("Foods")
		if foods then
			pcall(function()
				ContentProvider:PreloadAsync(foods:GetChildren())
			end)
		end
	end)
	self._state = Knit.GetController("StateController")
	self._heroes = Knit.GetController("HeroController")
	self._hud = Knit.GetController("HudController")
	local request = Net.client("ThrowRequest")
	local result = Net.client("ThrowResult")
	local seen = Net.client("ThrowSeen")
	if not (request and result and seen) then
		warn("[ThrowController] throw remotes missing: throwing is disabled")
		return
	end
	self._request = request
	self._padRemote = Net.client("ThrowPad")
	self:_bindUi()

	result.OnClientEvent:Connect(function(payload: any)
		-- a new result while the last one is still on screen (Auto Throw, or a
		-- fast hand): end the old sequence, never run two cameras at once
		while self._playing do
			self._abort = true
			task.wait()
		end
		self:_play(payload)
	end)
	seen.OnClientEvent:Connect(function(payload: any)
		local ok, err = pcall(function()
			self:_watch(payload)
		end)
		if not ok then
			warn(`[ThrowController] watch failed inert: {err}`)
		end
	end)
	self._state:Observe(function(state: any)
		self:_refreshUi()
		if not self._playing then
			self:_readBestZone(state)
		end
	end)
	self._state.Ticked:Connect(function()
		-- power moves the zone bands while training
		if self._mode == "throw" then
			self:_refreshUi()
		end
	end)

	-- during the sequence any click, touch or gamepad A is a skip press (the
	-- throw keys reach _tap through the bound action)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		-- A throw key that reached here UNPROCESSED was not taken by the bound
		-- action (input injected by a test tool can bypass ContextActionService):
		-- it still throws. One the action took arrives processed, and so does
		-- a key typed into a text box, so neither is counted twice or by mistake.
		if
			not processed
			and self._locked
			and (not self._playing or self._auto)
			and (input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.X)
		then
			self:_exitPad()
			return
		end
		if not processed and self._mode ~= "normal" and table.find(TAP_KEYS, input.KeyCode) then
			self:_tap()
			return
		end
		if not self._playing then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.KeyCode == Enum.KeyCode.ButtonA
		then
			self:_tap()
		end
	end)

	player.CharacterAdded:Connect(function()
		self._locked = false
		UiFx.activate("throwpad", false)
		self._leaving = false
		local c = getControls()
		if c then
			c:Enable()
		end
		local hud = self._hud :: any
		if hud and hud.SetCinematic then
			hud:SetCinematic("throwpad", false)
		end
	end)

	local lastAuto = 0
	local lastHint = 0
	local lastGhost = 0
	RunService.RenderStepped:Connect(function(dt: number)
		local state = self._state.State
		local root = rootPart()
		if os.clock() - lastHint > 0.5 then
			-- the stage streams in after the player spawns: show the sign once it is there
			lastHint = os.clock()
			local hint = self:_spotHint()
			if hint then
				hint.Enabled = not self._locked
			end
		end
		if state and state.plot and root then
			local x, z = World.throwPad(W, state.plot, COUNT)
			local distance = World.distance(root.Position.X, root.Position.Z, x, z)
			-- the pad IS the spot on the stage since 2026-11-23 (no pad at the bases)
			local sx, sz = World.throwSpot(W, state.plot, COUNT)
			local held = World.distance(root.Position.X, root.Position.Z, sx, sz)
			-- locked, the player IS on the pad (the server holds them there); unlocked, stepping
			-- well onto it locks them
			local stageOn = World.onStage(W, root.Position.X, root.Position.Z)
			self._onPad = self._locked
				or self._gliding
				or stageOn
				or distance <= W.ThrowPadRadius + 1.5
			if self._leaving and not World.onStage(W, root.Position.X, root.Position.Z, 3) then
				-- set down off the stage: the next step onto it locks again
				self._leaving = false
			end
			-- (a hero in the hands goes back to the backpack when the spot locks: the server's SetPad)
			if self._onPad and not self._leaving and not self._locked and not self._gliding then
				self:_enter()
			elseif
				self._locked
				and held > W.ThrowPadRadius + 8
				and os.clock() - self._lockedAt > 2
			then
				-- moved off by something else (a teleport, a respawn): let go
				self:_lock(false)
			end
		else
			self._onPad = false
		end
		self:_tickHeld()
		if os.clock() - lastGhost > 0.25 then
			lastGhost = os.clock()
			self:_tickGhosts()
		end
		local mode = self:_wantedMode()
		if mode ~= self._mode then
			self:_setMode(mode)
		end

		-- the meter: up in throw mode, and for a moment into the wind-up
		local gui = self._gui
		local lingering = self._playing
			and not self._autoThrown
			and os.clock() - self._playStart < METER_LINGER
		local shown = mode == "throw" or lingering
		if gui.Enabled ~= shown then
			gui.Enabled = shown
		end
		local stop = self._autoStop
		local stopShown = self._auto and (self._locked or self._playing)
		if stop and stop.Visible ~= stopShown then
			stop.Visible = stopShown
		end
		if mode ~= "throw" then
			return
		end
		self:_tickMeter()
		self:_tickCharge()
		-- (owner, 2026-11-28) while a purchase or its celebration has the screen, the meter's full-screen tap
		-- area steps out of the way: it took every click meant for the bought luck's card (the card never
		-- opened, and each click threw)
		local tapArea = self._tapArea
		if tapArea then
			local free = not Celebrate.busy()
			if tapArea.Visible ~= free then
				tapArea.Visible = free
			end
		end
		if root then
			-- ease in behind the shoulder, and follow small steps on the pad
			local camera = workspace.CurrentCamera
			if self._snapCamera then
				-- arrived under a fade: start already behind the shoulder
				self._snapCamera = false
				camera.CFrame = shoulderCamera(root)
			else
				camera.CFrame = camera.CFrame:Lerp(shoulderCamera(root), 1 - math.exp(-7 * dt))
			end
		end
		-- Auto Throw pass: tap just under the perfect band, so throwing by hand
		-- is still worth a little more
		local now = os.clock()
		if self._auto and self:_canThrow() and now - lastAuto > 0.6 then
			if state and state.passes and state.passes.AutoThrow then
				lastAuto = now
				local charge = 1 - T.PerfectWindow - 0.01
				self:_send((charge - T.MinCharge) / (1 - T.MinCharge), true)
			end
		end
	end)
end

-- the aim the server remembers, taken once (the stage, the zone picker and the HUD chip all read it)
function ThrowController:_syncAim()
	local state = self._state.State
	if not self._aimSynced and state then
		self._aimSynced = true
		self._aim = if typeof(state.aim) == "number" then state.aim else 0
	end
end

--- The aim the player chose: a zone number, or 0 = as far as the Power reaches (AUTO).
function ThrowController:Aim(): number
	self:_syncAim()
	return self._aim
end

--- (plan 21) The zone picker: aim the next throws at `zone` (0 = AUTO, the furthest in reach). An aim past the
--- reach is kept (it is the reach until the Power gets there, as the server treats it) and saved at once.
function ThrowController:SetAim(zone: number)
	self:_syncAim()
	self._aimSynced = true
	self._aim = math.clamp(math.floor(zone), 0, #Config.Zones)
	self._zoneText = ""
	task.spawn(function()
		local remote = Net.client("SettingSet")
		if remote then
			remote:FireServer("aim", self._aim)
		end
	end)
end

--- The zone the next throw is aimed at (the furthest in reach when no aim is set).
function ThrowController:AimZone(): number
	self:_syncAim()
	local reach = self:_reach()
	return if self._aim > 0 then math.min(self._aim, reach) else reach
end

--- The meter's pace: 1 normal, more is slower (the beginner guide's first throws, plan 18). The sweep
--- restarts from the bottom so the marker never jumps.
function ThrowController:SetSweepScale(scale: number)
	local value = math.clamp(scale, 1, 3)
	if value ~= self._sweepScale then
		self._sweepScale = value
		if not self._frozen then
			self._sweepStart = os.clock()
			self._sweep = -1
		end
	end
end

--- True while the player is held on the throw spot (throw mode or a throw's sequence).
function ThrowController:Locked(): boolean
	return self._locked
end

--- True while a throw's sequence (wind-up, flight, reveal) plays.
function ThrowController:Playing(): boolean
	return self._playing
end

--- True while a Lucky Throw is switched on for the next throw.
function ThrowController:LuckyArmed(): boolean
	return self._useLucky
end

function ThrowController:OnPad(): boolean
	return self._onPad
end

--- The zone index the player's last throw landed in (for the tutorial).
function ThrowController:LastZone(): number?
	return self._lastZone
end

return ThrowController
