--!strict
-- HudController - the always-on readouts: Yen, income, Power and rank, luck,
-- the equipped food, the slim objective line, the notice card, the
-- server-luck bar, the announcement banner and toasts.
--
-- The instances are the authored HUD screen (src/ui, reached through
-- Ui/Screens). The METHODS here (Toast, Notice, SetObjective, SetMode, Flash,
-- Banner, Reveal, HideReveal, HoldIncome, CurrentLuck, and since v4.1
-- ZoneCross, LevelUp, SetCinematic) are the contract the rest of the client
-- uses. The animated moments themselves are in Ui/HudMoments.
--
-- The HUD has three modes. "normal": everything. "throw" (standing on the
-- throw pad): the button columns and every notice step aside, the stats and
-- the hint line stay. "cinematic" (a throw sequence is playing): the whole
-- HUD is off, and toasts that arrive wait until it is back, so nothing ever
-- appears over the lane.
--
-- SetCinematic(reason, on) is the softer, reason-stacked version: every HUD
-- group (side buttons, stats, hint, notice, luck bar) fades out in 0.35 s and
-- back when the last reason clears, pages cannot open meanwhile, and toasts,
-- the announcement banner and the HudFx moments (ZoneCross, LevelUp, which
-- draw above the Reveal screen) keep showing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Luck = require(ReplicatedStorage.Shared.Core.Luck)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local Vfx = require(script.Parent.Parent.Fx.Vfx)
local RevealUi = require(script.Parent.Parent.Ui.RevealUi)
local FoodLook = require(script.Parent.Parent.Ui.FoodLook)
local Screens = require(script.Parent.Parent.Ui.Screens)
local HudMoments = require(script.Parent.Parent.Ui.HudMoments)
local Celebrate = require(script.Parent.Parent.Ui.Celebrate)
local Moments = require(script.Parent.Parent.Ui.Moments)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Viewports = require(script.Parent.Parent.Ui.Viewports)
local Sound = require(script.Parent.SoundController)

local MAPS = Lookup.of(Config)

local TOAST_SECONDS = 5 -- (owner, 2026-11-28: "make the alert stay a little longer"; was 3.2)
local TOAST_MAX = 3 -- on screen at once; an older one makes room
local ANNOUNCE_SECONDS = 5

local NOTICE_SECONDS = 12 -- a notice nobody answers steps aside by itself
local CINEMATIC_FADE = 0.35
-- the HUD groups a cinematic fades (never the toasts, the announcement or the
-- flash line)
local CINEMATIC_GROUPS = {
	"HeroBar",
	"ThrowButton",
	"StoreButton",
	"LeftColumn",
	"RightColumn",
	"BtnSettings",
	"FoodChip",
	"PowerCounter",
	"YenCounter",
	"LuckChip",
	"TutorialHint",
	"NoticeCard",
	"BuffTray",
}
-- headline over an announcement that is not a catch
local ANNOUNCE_HEADS: { [string]: string } = {
	luck = "SERVER LUCK",
	festival = "FESTIVAL HOUR",
	rebirth = "REBIRTH",
	say = "ANNOUNCEMENT",
}

local HudController = Knit.CreateController({
	Name = "HudController",
	_state = nil :: any,
	_hud = nil :: ScreenGui?,
	_mode = "normal",
	_parts = {} :: { [string]: GuiObject | boolean },
	_pendingToasts = {} :: { { text: string, kind: string? } },
	_notice = nil :: string?,
	_noticePage = nil :: string?,
	_noticeAction = nil :: (() -> ())?, -- a notice's button that does something other than open a page
	_noticeSeen = {} :: { [string]: boolean },
	_noticeStamp = 0,
	_noticeDrain = nil :: Tween?,
	_topPush = 0,
	-- the beginner guide (plan 18): while it runs the notices stay away, and the top-centre pieces step down
	-- under its box (`_guideReserve` canvas px from the top of the screen)
	_guideOn = false,
	_guideReserve = 0,
	_buffCount = 0,
	_buffOpen = false,
	_buffPinned = false,
	_aimGear = nil :: any,
	_buffSeen = {} :: { [string]: boolean },
	_buffStamp = 0,
	_labels = {} :: { [string]: TextLabel },
	_toastHolder = nil :: GuiObject?,
	_toastsLive = {} :: { GuiObject },
	_toastsSpare = {} :: { GuiObject },
	_toastCount = 0,
	_objective = "",
	_announceId = 0,
	_announcing = false,
	_envAt = 0,
	_holdIncome = false,
	_fx = nil :: ScreenGui?,
	_cinematic = {} :: { [string]: boolean },
	_cinHidden = false,
	_carrying = false,
	_barEmpty = true,
	_training = false,
	_cinStamp = 0,
	_fade = HudMoments.newFade(),
	_announceQueue = {} :: { any },
	_announceRunning = false,
	_ownedFoods = nil :: { [string]: boolean }?,
	_slots = nil :: number?,
})

--- The luck multiplier the player would throw with right now (equipped food,
--- no depth, not perfect), and its breakdown lines.
function HudController:CurrentLuck(): (number, { Luck.Line })
	local state = if self._state then self._state.State else nil
	if not state or not state.luck then
		return 1, {}
	end
	local sources = table.clone(state.luck)
	sources.foodLuck = FoodLook.luck(state)
	local env = self._state.Env
	if env then
		sources.serverMult = env.luck
	end
	return Luck.total(Config, sources), Luck.breakdown(Config, sources)
end

function HudController:_retire(toast: GuiObject, now: boolean?)
	local at = table.find(self._toastsLive, toast)
	if not at then
		return
	end
	table.remove(self._toastsLive, at)
	local function gone()
		toast.Visible = false
		if not table.find(self._toastsSpare, toast) then
			table.insert(self._toastsSpare, toast)
		end
	end
	if now then
		gone()
	else
		HudMoments.toastOut(toast, function()
			-- the same instance may have been taken again meanwhile
			if not table.find(self._toastsLive, toast) then
				gone()
			end
		end)
	end
end

--- A short notice. kind: "good" | "bad" | "info" (a "good" one that hands
--- something out is shown as a gold reward). Slides in with a pop, its icon
--- bounces, a shine crosses it; sound per kind (toast_good / toast_warn /
--- toast_pop); eases out after TOAST_SECONDS.
function HudController:Toast(text: string, kind: string?)
	local holder = self._toastHolder
	if not holder then
		return
	end
	if kind == "bad" then
		-- a refused action (not enough yen, bench full, bad code)
		Sound:Play("ui_error")
	end
	if self._mode == "cinematic" then
		-- nothing over the lane during a throw: it is shown when the HUD is back
		table.insert(self._pendingToasts, { text = text, kind = kind })
		while #self._pendingToasts > TOAST_MAX do
			table.remove(self._pendingToasts, 1)
		end
		return
	end
	-- the same words already on screen (the client and the server can both say "place your hero
	-- first"): that toast gets its time again and a pop, no second copy
	for _, live in self._toastsLive do
		if Screens.label(live, "Text").Text == text then
			self._toastCount += 1
			local again = self._toastCount
			live:SetAttribute("Stamp", again)
			Screens.pop(live, 1.12)
			task.delay(TOAST_SECONDS, function()
				if live:GetAttribute("Stamp") == again then
					self:_retire(live)
				end
			end)
			return
		end
	end
	while #self._toastsLive >= TOAST_MAX do
		self:_retire(self._toastsLive[1], true)
	end
	local toast = table.remove(self._toastsSpare)
	if not toast then
		toast = Screens.template("ToastTemplate")
		toast.Name = "Toast"
		-- the pill hugs its words: the template's width is the longest sample's, kept only as a minimum by
		-- AutomaticSize, so a short message had empty pill (and timer bar) past its end
		for _, piece in { toast, toast:FindFirstChild("Face"), toast:FindFirstChild("Row", true) } do
			if piece and piece:IsA("GuiObject") then
				piece.Size = UDim2.new(0, 0, piece.Size.Y.Scale, piece.Size.Y.Offset)
			end
		end
		toast.Parent = holder
	end
	self._toastCount += 1
	local stamp = self._toastCount
	toast:SetAttribute("Stamp", stamp)
	toast.LayoutOrder = stamp
	Screens.label(toast, "Text").Text = text
	toast.Visible = true
	table.insert(self._toastsLive, toast)
	HudMoments.toastIn(toast, HudMoments.toastKind(text, kind))
	task.delay(TOAST_SECONDS, function()
		-- the same instance may already be showing a newer toast
		if toast:GetAttribute("Stamp") == stamp then
			self:_retire(toast)
		end
	end)
end

-- Toasts draw above EVERY page and dialog (owner's review of section 5: "Sold for ..." came up
-- behind the Squad page, purchase notices behind the Store). The HUD sits under the pages
-- (DisplayOrder 1), so its Toasts stack moves into a top layer of its own whose canvas copies
-- the HUD canvas's size, position and scale as Screens fits them: every toast keeps the same
-- place on screen, only its draw order changes.
local TOAST_LAYER_ORDER = 40 -- pages 10-12, Confirm 14, HudFx 15; under the VFX overlay (50)
function HudController:_raiseToasts(hud: ScreenGui, holder: GuiObject)
	local canvas = hud:FindFirstChild("CanvasFrame")
	if not canvas or not canvas:IsA("GuiObject") then
		return
	end
	local layer = Instance.new("ScreenGui")
	layer.Name = "ToastLayer"
	layer.DisplayOrder = TOAST_LAYER_ORDER
	layer.IgnoreGuiInset = hud.IgnoreGuiInset
	layer.ScreenInsets = hud.ScreenInsets
	layer.ZIndexBehavior = hud.ZIndexBehavior
	layer.ResetOnSpawn = false
	local mirror = Instance.new("Frame")
	mirror.Name = "CanvasFrame"
	mirror.BackgroundTransparency = 1
	local scale = Instance.new("UIScale")
	scale.Name = "Scale"
	scale.Parent = mirror
	local source = canvas:FindFirstChild("Scale")
	local function sync()
		mirror.AnchorPoint = canvas.AnchorPoint
		mirror.Position = canvas.Position
		mirror.Size = canvas.Size
		if source and source:IsA("UIScale") then
			scale.Scale = source.Scale
		end
	end
	sync()
	for _, property in { "AnchorPoint", "Position", "Size" } do
		canvas:GetPropertyChangedSignal(property):Connect(sync)
	end
	if source and source:IsA("UIScale") then
		source:GetPropertyChangedSignal("Scale"):Connect(sync)
	end
	mirror.Parent = layer
	holder.Parent = mirror
	layer.Parent = hud.Parent
	self._toastLayer = layer
end

--- While held, the income line does not move. The throw sequence holds it so
--- the number cannot give the catch away before the reveal.
function HudController:HoldIncome(hold: boolean)
	self._holdIncome = hold
	if not hold then
		self:_refresh()
	end
end

-- Show or hide a top-level piece of the HUD by name. Looked up once, and
-- quietly: a piece the tree does not carry is simply skipped.
-- A top-level piece of the HUD by name. Looked up once, and quietly: a piece
-- the tree does not carry is nil. A piece in a `<Name>Cell` is its cell (the
-- cell also carries its shadow).
function HudController:_part(name: string): GuiObject?
	local hud = self._hud
	if not hud then
		return nil
	end
	local part = self._parts[name]
	if part == nil then
		local found = hud:FindFirstChild(name, true)
		local cell = found and found.Parent
		if cell and cell:IsA("GuiObject") and cell.Name == name .. "Cell" then
			found = cell
		end
		part = if found and found:IsA("GuiObject") then found else false
		self._parts[name] = part
	end
	return if typeof(part) == "Instance" then part else nil
end

-- Show or hide a top-level piece of the HUD by name.
function HudController:_setVisible(name: string, visible: boolean)
	local part = self:_part(name)
	if part and part.Visible ~= visible then
		part.Visible = visible
	end
end

-- who is on screen, given the mode and what there is to say
function HudController:_layout()
	local open = self._mode == "normal" and not self._cinHidden
	self:_setVisible("LeftColumn", open)
	self:_setVisible("BtnSettings", open)
	self:_setVisible("RightColumn", open)
	self:_setVisible("FoodChip", open)
	-- the counters go too in a soft cinematic (the throw pad, a rebirth): the owner asked for
	-- nothing on screen but the throw
	self:_setVisible("PowerCounter", not self._cinHidden)
	self:_setVisible("YenCounter", not self._cinHidden)
	self:_setVisible("LuckChip", not self._cinHidden)
	-- a notice never sits under a page: it steps aside while one is open and
	-- comes back, if it is still true, when the page closes
	-- (the announcement is 760 wide and reaches over the corner: the card waits for it to finish)
	self:_setVisible(
		"NoticeCard",
		open and self._notice ~= nil and not Screens.isOpen() and not self._announcing
	)
	-- the announcement keeps showing on the throw pad and in a soft cinematic
	self:_setVisible("Announcement", self._mode ~= "cinematic" and self._announcing)
	-- v4.7 (owner's review of section 5): every active boost lives in the BOOSTS tray in the
	-- top-right corner under the settings gear, folded to its header unless opened
	self:_setVisible("BuffTray", open and self._buffCount > 0)
	-- the hint belongs to the normal HUD: not in throw mode, not in a sequence
	self:_setVisible("TutorialHint", open and self._objective ~= "")
	-- the hero bar (UI v5.5) belongs to the normal HUD and steps aside for a page; while a hero is
	-- in the hands STORE HERO stands where THROW does
	local bar = open and not Screens.isOpen() and not self._training
	self:_setVisible("HeroBar", bar and not self._barEmpty)
	self:_setVisible("ThrowButton", bar and not self._carrying)
	-- (owner, 2026-11-29: not while the beginner guide runs: PUT IN BACKPACK stacked with the guide's box and pulled
	-- the player off the steps; the guide tells them where the hero goes)
	self:_setVisible("StoreButton", bar and self._carrying and not self._guideOn)
	self:_placeToasts()
end

-- (owner, 2026-11-28, second pass: "the alert should always come on top of the screen") THE TOASTS hold the
-- very top centre, over everything; the top-centre pieces (the hint, the announcement, the notice card) step
-- down under them while any toast shows and go back up after.
local TOP_STACK = { "TutorialHint", "Announcement", "NoticeCard" }
local TOAST_TOP = 12 -- the toast lane's top edge (canvas px)
local TOAST_CLEAR = 10 -- px between the toasts and what steps down under them

-- the height of the live toasts, in canvas px (0 when none shows)
function HudController:_toastHeight(): number
	local holder = self._toastHolder
	local layout = holder and holder:FindFirstChildOfClass("UIListLayout")
	if not holder or not layout then
		return 0
	end
	local scale = 1
	local canvas = holder.Parent
	local uiScale = canvas and canvas:FindFirstChildOfClass("UIScale")
	if uiScale and uiScale.Scale > 0 then
		scale = uiScale.Scale
	end
	return layout.AbsoluteContentSize.Y / scale
end

function HudController:_placeToasts()
	local holder = self._toastHolder
	if not holder then
		return
	end
	-- a page is open: the stack drops to the bottom centre, under the window, so a toast never
	-- covers the page's title (owner's review of section 5) and stays in plain sight
	local layout = holder:FindFirstChildOfClass("UIListLayout")
	local atBottom = Screens.isOpen()
	local anchor = if atBottom then Vector2.new(0.5, 1) else Vector2.new(0.5, 0)
	local goal = if atBottom
		then UDim2.new(0.5, 0, 1, -TOAST_CLEAR)
		else UDim2.new(0.5, 0, 0, TOAST_TOP)
	if holder.AnchorPoint ~= anchor or holder.Position ~= goal then
		holder.AnchorPoint = anchor
		holder.Position = goal
	end
	-- the stack grows from its own edge (the template's layout centred it in its box: the first toast
	-- sat 27 px down and the second ran into the announcement)
	if layout then
		local align = if atBottom then Enum.VerticalAlignment.Bottom else Enum.VerticalAlignment.Top
		if layout.VerticalAlignment ~= align then
			layout.VerticalAlignment = align
		end
	end
	-- the hint and the announcement step down under the toasts (together, keeping their own spacing)
	local height = if atBottom then 0 else self:_toastHeight()
	-- what the stack must clear: the toasts (the guide's box is at the bottom since 2026-11-29)
	local below = if height > 0 then TOAST_TOP + height + TOAST_CLEAR else 0
	-- measured from the highest of them that shows: the announcement alone (y 62) clears one toast as it is
	local first = math.huge
	for _, name in TOP_STACK do
		local part = self:_part(name)
		if part and part.Visible then
			local base = part:GetAttribute("BaseHome")
			local at = if typeof(base) == "UDim2" then base else part.Position
			first = math.min(first, at.Y.Offset - part.AnchorPoint.Y * part.Size.Y.Offset)
		end
	end
	local push = if below > 0 and first < math.huge then math.max(0, below - first) else 0
	push = math.floor(push + 0.5)
	if push == self._topPush then
		return
	end
	self._topPush = push
	for _, name in TOP_STACK do
		local part = self:_part(name)
		if part then
			local base = part:GetAttribute("BaseHome")
			if typeof(base) ~= "UDim2" then
				base = part.Position
				part:SetAttribute("BaseHome", base)
			end
			local at = (base :: UDim2) + UDim2.fromOffset(0, push)
			-- the announcement's own entrance and exit read their home from this attribute
			part:SetAttribute("HomePosition", at)
			if part.Visible then
				TweenService
					:Create(part, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Position = at })
					:Play()
			else
				part.Position = at
			end
		end
	end
end

-- a notice nobody answers steps aside by itself, NOTICE_SECONDS after it was
-- last put on screen
function HudController:_armNotice()
	local id = self._notice
	if not id then
		return
	end
	self._noticeStamp += 1
	local stamp = self._noticeStamp
	-- the bar along the card's bottom drains over the same time; when it is empty the card goes
	local hud = self._hud
	local timer = hud and hud:FindFirstChild("NoticeTimer", true)
	local fill = timer and timer:FindFirstChild("Fill")
	if fill and fill:IsA("GuiObject") then
		if self._noticeDrain then
			self._noticeDrain:Cancel()
		end
		fill.Size = UDim2.fromScale(1, 1)
		local drain = TweenService:Create(
			fill,
			TweenInfo.new(NOTICE_SECONDS, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(0, 1) }
		)
		self._noticeDrain = drain
		drain:Play()
	end
	task.delay(NOTICE_SECONDS, function()
		if self._noticeStamp == stamp and self._notice == id then
			self:_closeNotice()
		end
	end)
end

--- "normal" | "throw" | "cinematic" (see the top of this file).
function HudController:SetMode(mode: string)
	if mode == self._mode then
		return
	end
	local was = self._mode
	self._mode = mode
	local hud = self._hud
	if not hud then
		return
	end
	hud.Enabled = mode ~= "cinematic"
	self:_layout()
	if was == "cinematic" then
		local pending = self._pendingToasts
		self._pendingToasts = {}
		for _, toast in pending do
			self:Toast(toast.text, toast.kind)
		end
	end
end

--- The mode the HUD is in now.
function HudController:Mode(): string
	return self._mode
end

function HudController:_closeNotice()
	self._notice = nil
	self._noticePage = nil
	self._noticeAction = nil
	self:_layout()
end

--- A compact card: an icon, a title, one line, and (with `page`) one button
--- that opens that page. Each `id` is shown once per session.
function HudController:Notice(
	id: string,
	spec: {
		icon: string?,
		title: string,
		body: string,
		button: string?,
		buttonIcon: string?,
		page: string?,
		--- the button runs this instead of opening a page (a NEW ZONE! card's THROW)
		action: (() -> ())?,
	}
)
	local hud = self._hud
	if not hud or self._noticeSeen[id] then
		return
	end
	if self._mode ~= "normal" or next(self._cinematic) ~= nil then
		return -- it is raised again when the HUD is back
	end
	if self._guideOn then
		return -- one voice at a time: it is raised again when the beginner guide is done
	end
	self._noticeSeen[id] = true
	self._notice = id
	self._noticePage = spec.page
	self._noticeAction = spec.action
	local card = Screens.frame(hud, "NoticeCard")
	Screens.label(card, "NoticeTitle").Text = spec.title
	Screens.label(card, "NoticeBody").Text = spec.body
	Screens.label(card, "NoticeButtonText").Text = spec.button or "OPEN"
	local button = Screens.button(card, "NoticeButton")
	local buttonCell = button.Parent
	if buttonCell and buttonCell:IsA("GuiObject") and buttonCell.Name == "NoticeButtonCell" then
		buttonCell.Visible = spec.page ~= nil or spec.action ~= nil
	else
		button.Visible = spec.page ~= nil or spec.action ~= nil
	end
	Screens.setIcon(Screens.image(button, "Icon"), spec.buttonIcon or "IconArrow")
	Screens.setIcon(Screens.image(card, "NoticeIcon"), spec.icon or "IconInfo")
	self:_layout()
	self:_armNotice()
	Sound:Play("toast_pop")
end

--- Take a notice down because it is no longer true (the food was bought).
function HudController:ClearNotice(id: string)
	if self._notice == id then
		self:_closeNotice()
	end
end

--- The line at the top that says what to do next. "" hides it.
function HudController:SetObjective(text: string)
	if text == self._objective then
		return
	end
	self._objective = text
	local label = self._labels.ObjectiveLine
	if label then
		label.Text = text
	end
	self:_layout()
end

--- The beginner guide is running (or not), and how much of the BOTTOM of the screen its box takes (canvas px,
--- its gap included; 0 when it is hidden). While it runs no notice card comes up (a notice already up is
--- taken down and may come back afterwards). THROW / PUT IN BACKPACK lift over its box (owner, 2026-11-29: the
--- box sits at the bottom, as dialogue does in games) and pages lay themselves out above it.
function HudController:SetGuide(on: boolean, reserve: number)
	local changed = false
	if on ~= self._guideOn then
		self._guideOn = on
		changed = true
		local id = self._notice
		if on and id then
			self._noticeSeen[id] = nil
			self:_closeNotice()
		end
	end
	local want = math.max(0, math.floor(reserve + 0.5))
	if want ~= self._guideReserve then
		self._guideReserve = want
		changed = true
	end
	if changed then
		self:_layout()
		-- pages lay themselves out above the guide's box
		Screens.setTopReserve(0)
		-- (Screens' HUD layout stands THROW / PUT IN BACKPACK on the box from the same reserve)
		Screens.setBottomReserve(if want > 0 then want + 6 else 0)
	end
end

--- The live toasts' height in canvas px (0 when none shows): the beginner guide's card steps down under
--- them like the top-centre pieces here do.
function HudController:ToastHeight(): number
	if Screens.isOpen() then
		return 0 -- the toasts drop to the bottom centre while a page is open
	end
	return self:_toastHeight()
end

--- One big line that fades by itself ("RANK UP!  FIGHTER").
function HudController:Banner(text: string)
	local label = self._labels.FlashText
	if not label then
		return
	end
	label.Text = text
	label.Visible = true
	Screens.fadeText(label, 0, 1, 1.4)
end

--- "PERFECT!" / "LUCKY THROW!".
function HudController:Flash(perfect: boolean, lucky: boolean)
	if perfect or lucky then
		self:Banner(if lucky then "LUCKY THROW!" else "PERFECT!")
	end
end

--- Show a hero the player was GIVEN (store, gift): the final beat of the
--- reveal, without the throw. A thrown catch is Fx/ThrowSequence's.
function HudController:Reveal(result: any)
	RevealUi.enable(true)
	RevealUi.final(result)
end

function HudController:HideReveal()
	RevealUi.enable(false)
end

-- The sound and effect of a hero GIVEN outside a throw: a summon opens a
-- portal over the player, anything else (store, gift) is a purchase or a gift.
function HudController:_grantMoment(payload: any)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if payload.reason == "summon" then
		Sound:Play("summon_open")
		if root and root:IsA("BasePart") then
			Vfx.play("Summon_Portal", root.Position + Vector3.new(0, 4, 0))
		end
	elseif payload.reason == "gift" then
		Sound:Play("daily_claim")
	else
		Sound:Play("buy_success")
	end
	if payload.isNew then
		task.delay(0.5, function()
			Sound:Play("index_new")
		end)
	end
end

-- A banner for everyone: a rare catch, server luck, a festival, a rebirth.
-- One at a time (queued), never while the Reveal screen is up (it would sit
-- over the reveal's own top lines): it waits for the reveal to end.
function HudController:_announce(payload: any)
	-- the local player's own rebirth is told by its cinematic (one banner, never two)
	if payload.kind == "rebirth" then
		local me = Players.LocalPlayer
		local text = tostring(payload.text or "")
		if
			payload.userId == me.UserId
			or payload.player == me.Name
			or text:sub(1, #me.DisplayName + 1) == me.DisplayName .. " "
		then
			return
		end
	end
	table.insert(self._announceQueue, payload)
	while #self._announceQueue > 4 do
		table.remove(self._announceQueue, 1)
	end
	if self._announceRunning then
		return
	end
	self._announceRunning = true
	task.spawn(function()
		while #self._announceQueue > 0 do
			local waited = 0
			while (Screens.get("Reveal").Enabled or self._mode == "cinematic") and waited < 20 do
				task.wait(0.25)
				waited += 0.25
			end
			self:_showAnnouncement(table.remove(self._announceQueue, 1))
			task.wait(ANNOUNCE_SECONDS + 0.4)
		end
		self._announceRunning = false
	end)
end

function HudController:_showAnnouncement(payload: any)
	local labels = self._labels
	local text = tostring(payload.text)
	local player, hero, odds = "", text, ""
	local heroId: string? = nil
	if payload.kind == "catch" then
		-- "<name> caught <TAGS> <hero>  (1 in N)": the hero name is the big
		-- line, the size / mutation tags join the small "caught by" line
		local who, what, chance = text:match("^(.-) caught (.-)%s+%((.-)%)$")
		if who and what and chance then
			local tags = ""
			hero = ""
			-- the longest roster name the text ends with (a short name can end a longer one)
			for id, character in MAPS.character do
				local name = character.Name
				if #name > #hero and #what >= #name and what:sub(-#name) == name then
					heroId = id
					hero = name
					tags = what:sub(1, #what - #name):match("^%s*(.-)%s*$") or ""
				end
			end
			if heroId == nil then
				hero = what
			end
			player = `CAUGHT BY {who:upper()}` .. (if tags ~= "" then `  ·  {tags}` else "")
			odds = chance
		end
	else
		player = ANNOUNCE_HEADS[payload.kind] or ""
	end
	labels.AnnouncePlayer.Text = player
	labels.AnnounceHero.Text = hero
	labels.AnnounceOdds.Text = odds
	local rarity = if payload.rarity then tostring(payload.rarity) else nil
	labels.AnnounceRarity.Text = if rarity then rarity:upper() else ""
	local banner = Screens.frame(self._hud :: ScreenGui, "Announcement")
	local chip = Screens.frame(banner, "RarityChip")
	chip.Visible = rarity ~= nil
	if rarity then
		Screens.tint(chip, Theme.rarity(rarity))
	end
	HudMoments.dressAnnouncement(banner, tostring(payload.kind), rarity)
	-- the hero's portrait in the round well when the catch names one; the
	-- event icon otherwise
	local portrait = banner:FindFirstChild("AnnouncePortrait", true)
	if portrait and portrait:IsA("ViewportFrame") then
		Viewports.hero(portrait, heroId)
		Screens.image(banner, "AnnounceIcon").Visible = heroId == nil
	end

	self._announceId += 1
	local id = self._announceId
	self._announcing = true
	self:_layout()
	HudMoments.announceIn(banner)
	task.delay(ANNOUNCE_SECONDS, function()
		if self._announceId == id then
			HudMoments.announceOut(banner, function()
				if self._announceId == id then
					self._announcing = false
					self:_layout()
					-- a notice that waited under the announcement gets its full time again
					self:_armNotice()
				end
			end)
		end
	end)
end

-- --------------------------------------------------------- v4.1 moments --

--- A thrown food crossed into zone `index` (1-based) named `name`: the region
--- banner at the TOP centre, under the letterbox bar and below the flight's
--- luck line: "ZONE n", then the name slams in with an echo, a glow and rays
--- in the zone colour, a sheen. Later zones hype harder ("zone_hype" from
--- zone 4). Shows during cinematics.
function HudController:ZoneCross(name: string, color: Color3, index: number)
	local fx = self._fx
	if fx then
		HudMoments.zoneCross(fx, name, color, index)
	end
end

--- THE celebratory banner (rank up, rebirth): one glossy plate at the top
--- centre with `title` small over `sub` big inside it (an empty `sub` puts
--- the title on the big line). `color` tints the plate (gold when nil). Shows
--- during cinematics, above the reveal. A moment that shows this never also
--- toasts.
function HudController:LevelUp(title: string, sub: string, color: Color3?)
	local fx = self._fx
	if fx then
		HudMoments.levelUp(fx, title, sub, color)
	end
end

--- An unboxing reward at screen centre (Ui/Moments): info = { title, name,
--- sub?, model? (a Model / BasePart template, cloned into a viewport), image?
--- (an icon key or a content id, used when there is no model), color?,
--- rarity? }. Queued; a tap or 2.8 s dismisses each. Never errors.
function HudController:Reward(info: any)
	Moments.reward(info)
end

-- (owner, 2026-11-29: "after claiming daily reward the alert should come up like a cool pop up with amazing effects
-- and shines ... and that money sound", the free gifts "not a lame approach", a cookbook "like when we got the
-- lucky throw after the tutorial") The server's RewardShown, as the unboxing reward popup (Ui/Moments: the plate,
-- the turning light, the shine sweep), gold, with the cash register on the yen ones.
local REWARD_GOLD = Color3.fromHex("FFC93C")
local REWARD_HOLD = 7 -- seconds these stay up (owner, 2026-11-29: "it should stay longer on the screen"); a tap closes it
local YEN_CHIP = Color3.fromHex("C98A00")
local THROW_CHIP = Color3.fromHex("2E9E5B")
function HudController:_rewardShown(p: any)
	local yen = tonumber(p.yen) or 0
	local throws = tonumber(p.luckyThrows) or 0
	local throwText = if throws == 1 then "+1 LUCKY THROW" else `+{throws} LUCKY THROWS`
	local yenText = `+{Format.short(yen)} YEN`
	if p.kind == "daily" then
		local streak = tonumber(p.streak) or 1
		local chips = {
			{ text = `DAY {streak} STREAK`, icon = "IconDaily", color = Color3.fromHex("D9480F") },
		}
		if throws > 0 then
			table.insert(chips, { text = throwText, icon = "IconLuckyThrow", color = THROW_CHIP })
		end
		self:Reward({
			title = "DAILY REWARD!",
			name = yenText,
			chips = chips,
			image = "IconYenBig",
			color = REWARD_GOLD,
			rarity = "Legendary",
			sound = "buy_success",
			hold = REWARD_HOLD,
		})
	elseif p.kind == "gift" then
		self:Reward({
			title = "FREE GIFT!",
			name = yenText,
			chips = if throws > 0
				then {
					{ text = yenText, icon = "IconYen", color = YEN_CHIP },
					{ text = throwText, icon = "IconLuckyThrow", color = THROW_CHIP },
				}
				else nil,
			sub = "Keep playing: more gifts are on the way!",
			image = "IconGiftBig",
			color = REWARD_GOLD,
			rarity = "Legendary",
			sound = "buy_success",
			hold = REWARD_HOLD,
		})
	elseif p.kind == "code" then
		local chips = {
			{
				text = `CODE: {tostring(p.code or "")}`,
				icon = "IconCodes",
				color = Color3.fromHex("6D28D9"),
			},
		}
		if yen > 0 and throws > 0 then
			table.insert(chips, { text = throwText, icon = "IconLuckyThrow", color = THROW_CHIP })
		end
		self:Reward({
			title = "CODE REDEEMED!",
			name = if yen > 0 then yenText else throwText,
			chips = chips,
			image = if yen > 0 then "IconYenBig" else "IconLuckyThrowBig",
			color = REWARD_GOLD,
			rarity = "Legendary",
			sound = if yen > 0 then "buy_success" else "daily_claim",
			hold = REWARD_HOLD,
		})
	elseif p.kind == "cookbook" then
		self:Reward({
			title = "COOKBOOK COMPLETE!",
			name = `{tostring(p.zone or "World")} Cookbook`,
			chips = {
				{ text = throwText, icon = "IconLuckyThrow", color = THROW_CHIP },
				{
					text = `x{Config.Throw.LuckyThrowLuck} LUCK ON A THROW`,
					icon = "IconLuck",
					color = YEN_CHIP,
				},
			},
			image = "IconLuckyThrowBig",
			color = REWARD_GOLD,
			rarity = "Legendary",
			sound = "daily_claim",
			hold = REWARD_HOLD,
		})
	end
end

-- A free gift's hero (RewardsService: gift 1 is a guaranteed hero) as the FREE GIFT! reward popup, with the hero
-- itself turning on the stage, its rarity and what it earns
function HudController:_giftHero(p: any)
	local id = tostring(p.id or "")
	local row = MAPS.character[id] or MAPS.premium[id]
	local rarity = tostring(p.rarity or (row and row.Rarity) or "Rare")
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local characters = assets and assets:FindFirstChild("Characters")
	local template = characters and characters:FindFirstChild("Char_" .. id)
	local chips = {
		{ text = string.upper(rarity), icon = "IconStar", color = Theme.rarity(rarity) },
	}
	local income = tonumber(p.income) or 0
	if income > 0 then
		table.insert(
			chips,
			{ text = `+{Format.short(income)} YEN/S`, icon = "IconYen", color = YEN_CHIP }
		)
	end
	self:Reward({
		title = "FREE GIFT!",
		name = if row then string.upper(row.Name) else "A NEW HERO",
		chips = chips,
		model = template,
		image = "IconGiftBig",
		color = REWARD_GOLD,
		rarity = rarity,
		sound = "daily_claim",
		hold = REWARD_HOLD,
	})
	if p.isNew then
		task.delay(0.5, function()
			Sound:Play("index_new")
		end)
	end
end

--- The modal confirmation dialog (Ui/Moments): info = { title, name, model?,
--- image? / icon?, rows = { { label, from?, to, icon? } }, cost?, costKind?
--- ("yen" | "robux"), canAfford?, confirmText?, color?, onConfirm,
--- onCancel? }. Returns a handle with :Close(). Escape / B cancels.
function HudController:Confirm(info: any): any
	return Moments.confirm(info)
end

--- The stats panel the rebirth cinematic fills one row at a time (Ui/Moments):
--- info = { title, color?, rows = { { label, from?, to, icon? } }, step?
--- (0.5 s), hold? }. Shows over a cinematic. Returns a handle with :Close().
function HudController:StatTicks(info: any): any
	return Moments.statTicks(info)
end

-- Purchases told by the state itself (the server no longer toasts them): a
-- new food, a new plot slot. Gear is the TrainingBar's (Ui/Pages/TrainingBar).
-- The first snapshot only sets the baseline.
function HudController:_purchases(state: any)
	local foods = state.foods
	if typeof(foods) == "table" then
		local known = self._ownedFoods
		local now: { [string]: boolean } = {}
		for id, owned in foods do
			if owned then
				now[id] = true
			end
		end
		if known then
			for _, food in Config.Foods do
				if now[food.Id] and not known[food.Id] then
					local assets = ReplicatedStorage:FindFirstChild("Assets")
					local folder = assets and assets:FindFirstChild("Foods")
					self:Reward({
						title = "NEW FOOD!",
						name = food.Name,
						sub = `Luck {Format.mult(food.Luck)} in {Config.Zones[food.Zone].Name}`,
						chips = {
							{ text = `Luck {Format.mult(food.Luck)}`, icon = "IconLuck" },
							{
								text = tostring(food.Role):upper(),
								icon = "IconShop",
								color = FoodLook.tile(food),
							},
						},
						model = folder and folder:FindFirstChild(FoodLook.modelKey(food.Id)),
						image = FoodLook.iconKey(food.Id),
						color = FoodLook.tile(food),
					})
				end
			end
		end
		self._ownedFoods = now
	end
	local slots = state.slots
	if typeof(slots) == "number" then
		local was = self._slots
		if was and slots == was + 1 then
			self:Reward({
				title = "NEW SLOT!",
				name = `Slot {slots}`,
				sub = "One more hero on your plot",
				chips = {
					{ text = `Slot {slots} of {Config.Plot.MaxSlots}`, icon = "IconPlace" },
					{ text = "+1 hero on your plot", icon = "IconStar" },
				},
				image = "IconPlaceBig",
				color = Color3.fromHex("37D67A"),
			})
		end
		self._slots = slots
	end
end

--- Fade the HUD out for `reason` (on) or let that reason go (off). Reasons
--- stack: the HUD comes back when the last one clears. While any reason
--- holds, every HUD group and side-button group is faded out (0.35 s) and
--- hidden, and pages cannot open; the ThrowMeter, TrainingBar, reveal,
--- toasts, announcements, ZoneCross and LevelUp are not touched.
function HudController:SetCinematic(reason: string, on: boolean)
	local was = next(self._cinematic) ~= nil
	self._cinematic[reason] = if on then true else nil
	local now = next(self._cinematic) ~= nil
	if was == now then
		return
	end
	Screens.setBlocked(now)
	self._cinStamp += 1
	local stamp = self._cinStamp
	local groups: { GuiObject } = {}
	for _, name in CINEMATIC_GROUPS do
		local part = self:_part(name)
		if part then
			table.insert(groups, part)
		end
	end
	if now then
		HudMoments.fadeOut(self._fade, groups, CINEMATIC_FADE, function()
			if self._cinStamp == stamp then
				self._cinHidden = true
				self:_layout()
				HudMoments.restore(self._fade)
			end
		end)
	else
		local hidden = self._cinHidden
		self._cinHidden = false
		if hidden then
			HudMoments.clear(self._fade, groups)
		end
		self:_layout()
		HudMoments.fadeIn(self._fade, groups, CINEMATIC_FADE)
	end
end

--- The hero bar has no hero to show (a new player): it stays away until there is one.
function HudController:SetBarEmpty(empty: boolean)
	if self._barEmpty ~= empty then
		self._barEmpty = empty
		self:_layout()
	end
end

--- While the player trains the hero bar, THROW and STORE step aside (the level bar and STOP stand
--- there); the rest of the HUD stays.
function HudController:SetTraining(on: boolean)
	if self._training ~= on then
		self._training = on
		self:_layout()
	end
end

--- A hero is (or is no longer) in the player's hands: STORE HERO takes THROW's place.
function HudController:SetCarrying(on: boolean)
	if self._carrying ~= on then
		self._carrying = on
		self:_layout()
	end
end

--- True while any SetCinematic reason holds.
function HudController:IsCinematic(): boolean
	return next(self._cinematic) ~= nil
end

function HudController:_bind()
	local hud = Screens.get("HUD")
	self._hud = hud
	self._fx = Screens.get("HudFx")
	-- every UI sound (hover, toasts, moments) goes through the SoundController
	Screens.setSound(function(role: string)
		Sound:Play(role)
	end)
	RevealUi.bind()

	local labels = self._labels
	for _, name in
		{
			"YenAmount",
			"IncomePerSecond",
			"PowerAmount",
			"RankName",
			"LuckAmount",
			"FoodName",
			"FoodFlavor",
			"ObjectiveLine",
			"FlashText",
		}
	do
		labels[name] = Screens.label(hud, name)
	end
	local banner = Screens.frame(hud, "Announcement")
	labels.AnnouncePlayer = Screens.label(banner, "PlayerName")
	labels.AnnounceHero = Screens.label(banner, "HeroName")
	labels.AnnounceRarity = Screens.label(banner, "RarityText")
	labels.AnnounceOdds = Screens.label(banner, "OneInN")

	-- nothing shows its mockup placeholder: empty until there is real data
	for _, label in labels do
		label.Text = ""
	end
	labels.FlashText.Visible = false

	-- the notice card: one button that opens a page, and a close
	local card = Screens.frame(hud, "NoticeCard")
	-- (owner, 2026-11-28: "make the text of this bigger") its words follow the screen's scale
	Screens.followScale(card)
	for _, name in { "NoticeTitle", "NoticeBody", "NoticeButtonText" } do
		Screens.label(card, name).Text = ""
	end
	Screens.button(card, "NoticeButton").Activated:Connect(function()
		local page = self._noticePage
		local action = self._noticeAction
		self:_closeNotice()
		if action then
			action()
		elseif page then
			Screens.open(page)
		end
	end)
	Screens.button(card, "NoticeClose").Activated:Connect(function()
		self:_closeNotice()
	end)

	-- live toasts are clones of ToastTemplate; the tree's own ToastSample rows
	-- are mockup data and Screens has already destroyed them
	self._toastHolder = Screens.frame(hud, "Toasts")
	self:_raiseToasts(hud, self._toastHolder)
	-- where the top-centre pieces were authored (before any entrance moves them)
	for _, name in TOP_STACK do
		local part = self:_part(name)
		if part then
			part:SetAttribute("BaseHome", part.Position)
		end
	end
	local toastLayout = self._toastHolder:FindFirstChildOfClass("UIListLayout")
	if toastLayout then
		toastLayout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
			self:_placeToasts()
		end)
	end

	self:_mountAimGear(hud)
	-- phones: every small HUD button gets a full-size tap area, same look (Screens.touchPad)
	for _, name in
		{
			"BtnShop",
			"BtnSquad",
			"BtnIndex",
			"BtnStore",
			"BtnDaily",
			"BtnGift",
			"BtnRebirth",
			"BtnSettings",
			"FoodChip",
			"BuffToggle",
			"AimGear",
		}
	do
		local button = hud:FindFirstChild(name, true)
		if button and button:IsA("GuiButton") then
			Screens.touchPad(button)
		end
	end

	-- the boosts tray: the header opens and closes it; it stays as the player left it
	Screens.button(hud, "BuffToggle").Activated:Connect(function()
		Screens.sound("ui_click")
		self._buffPinned = true
		self._buffOpen = not self._buffOpen
		self:_refreshBuffs()
	end)
	self:_layout()
end

-- (plan 21, owner 2026-11-29: "add a gear icon near the strength icon ... with which we can switch between
-- zones") THE AIM GEAR: the settings gear's own button, cloned into the Power counter, sitting just after the
-- number (it follows the number's width) and opening THROW TARGET (Pages/AimPicker). Its corner badge shows the
-- zone aimed at while one is chosen (AUTO shows none).
local AIM_GEAR_SIDE = 46
local AIM_GEAR_GAP = 10 -- canvas px after the number
local AIM_TINT = Color3.fromHex("A855F7")

function HudController:_mountAimGear(hud: ScreenGui)
	local source = hud:FindFirstChild("BtnSettings", true)
	local counter = hud:FindFirstChild("PowerCounter", true)
	local amount = counter and counter:FindFirstChild("PowerAmount")
	if
		not source
		or not source:IsA("GuiButton")
		or not counter
		or not counter:IsA("GuiObject")
		or not amount
		or not amount:IsA("TextLabel")
	then
		return
	end
	local cell = Instance.new("Frame")
	cell.Name = "AimGearCell"
	cell.BackgroundTransparency = 1
	cell.AnchorPoint = Vector2.new(0, 0.5)
	cell.Size = UDim2.fromOffset(AIM_GEAR_SIDE, AIM_GEAR_SIDE)
	local gear = source:Clone()
	gear.Name = "AimGear"
	gear:SetAttribute("OpensPage", "AimPicker")
	gear.AnchorPoint = Vector2.new(0.5, 0.5)
	gear.Position = UDim2.fromScale(0.5, 0.5)
	gear.Size = UDim2.fromScale(1, 1)
	for _, d in gear:GetDescendants() do
		if d:IsA("UIScale") then
			d:Destroy() -- the original's motion scales: Screens makes fresh ones
		end
	end
	gear.Parent = cell
	cell.Parent = counter
	-- wire it like every shipped button (motion, click sound, OpensPage)
	Screens.prepare(cell)
	local badge = gear:FindFirstChild("BadgeCell")
	if badge and badge:IsA("GuiObject") then
		badge.Visible = false
		local face = badge:FindFirstChild("Badge")
		if face and face:IsA("GuiObject") then
			Screens.tint(face, AIM_TINT)
		end
	end
	self._aimGear = { cell = cell, badge = badge, text = gear:FindFirstChild("BadgeText", true) }
	-- just after the number: TextBounds is in screen px, the counter's children in canvas px
	local function place()
		local per = counter.AbsoluteSize.X / math.max(1, counter.Size.X.Offset)
		local width = if per > 0 then amount.TextBounds.X / per else 0
		local x = amount.Position.X.Offset + math.max(width, 24) + AIM_GEAR_GAP
		cell.Position = UDim2.fromOffset(
			math.floor(x + 0.5),
			amount.Position.Y.Offset + amount.Size.Y.Offset / 2
		)
	end
	amount:GetPropertyChangedSignal("TextBounds"):Connect(place)
	counter:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()
end

-- the gear's corner badge: the zone aimed at (none on AUTO)
function HudController:_paintAimGear()
	local made = self._aimGear
	if not made then
		return
	end
	local throw = Knit.GetController("ThrowController") :: any
	local aim: number = throw:Aim()
	if made.badge then
		made.badge.Visible = aim > 0
	end
	if made.text and made.text:IsA("TextLabel") then
		made.text.Text = tostring(aim)
	end
end

function HudController:_refresh()
	self:_paintAimGear()
	local state = self._state.State
	local hud = self._hud
	if not state or not hud then
		return
	end
	local labels = self._labels
	local rank = Progress.rank(Config, state.power)
	local luck = self:CurrentLuck()
	local food = FoodLook.current(state)
	labels.YenAmount.Text = Format.short(state.yen)
	if not self._holdIncome then
		labels.IncomePerSecond.Text = `+{Format.short(state.income or 0)}/s`
	end
	labels.PowerAmount.Text = Format.short(state.power)
	labels.RankName.Text = rank.name:upper()
	labels.LuckAmount.Text = Format.mult(luck)
	labels.FoodName.Text = if food then food.Name else ""
	labels.FoodFlavor.Text = if not food
		then ""
		elseif state.autoFood == false then "PINNED"
		else "AUTO"
	if food and hud:GetAttribute("FoodShown") ~= food.Id then
		hud:SetAttribute("FoodShown", food.Id)
		local chip = Screens.button(hud, "FoodChip")
		Screens.setIcon(Screens.image(chip, "Icon"), FoodLook.iconKey(food.Id))
		Screens.image(chip, "FlavorIcon").Visible = false
	end
end

-- The BOOSTS tray (v4.7): one row per active boost (server luck, Festival Hour, timed 2x Yen,
-- lucky throws), a count on the header. Folded it is only the header; a boost that was not there
-- before opens it for BUFF_PEEK seconds (unless the player has opened or closed it by hand).
local BUFF_PEEK = 5
-- each row: the row, its value label, its clock label (spelled out: the dead-label gate reads them)
local BUFF_ROWS = {
	{ "BuffServerLuck", "BuffServerLuckValue", "BuffServerLuckTime" },
	{ "BuffFestival", "BuffFestivalValue", "BuffFestivalTime" },
	{ "BuffDoubleYen", "BuffDoubleYenValue", "BuffDoubleYenTime" },
	{ "BuffDoubleTrain", "BuffDoubleTrainValue", "BuffDoubleTrainTime" },
	{ "BuffLucky", "BuffLuckyValue", "BuffLuckyTime" },
}
function HudController:_refreshEnv()
	self:_refreshBuffs()
end

function HudController:_refreshBuffs()
	local hud = self._hud
	if not hud then
		return
	end
	local env = self._state.Env
	local state = self._state.State
	local now = if env then env.unixNow + (os.clock() - self._envAt) else os.time()
	local active: { [string]: { value: string, time: string } } = {}
	if env and env.luck > 1 then
		active.BuffServerLuck =
			{ value = `{Format.mult(env.luck)} LUCK`, time = Screens.clock(env.luckUntil - now) }
	end
	if env and env.festival == true then
		active.BuffFestival =
			{ value = "2x MUTATIONS", time = Screens.clock(env.festivalEnds - now) }
	end
	-- a timed 2x Yen stacks with the pass (Core/Income), so it shows for pass owners too
	local yenUntil = if state then tonumber(state.doubleYenUntil) or 0 else 0
	if yenUntil > now then
		active.BuffDoubleYen = { value = "x2 INCOME", time = Screens.clock(yenUntil - now) }
	end
	-- the timed 2x Training (plan 16), also stacking with its pass
	local trainUntil = if state then tonumber(state.doubleTrainUntil) or 0 else 0
	if trainUntil > now then
		active.BuffDoubleTrain = { value = "x2 POWER", time = Screens.clock(trainUntil - now) }
	end
	local lucky = if state then tonumber(state.luckyThrows) or 0 else 0
	if lucky > 0 then
		active.BuffLucky = { value = `{lucky} LEFT`, time = "" }
	end

	local count = 0
	local fresh = false
	for key in active do
		count += 1
		if not self._buffSeen[key] then
			fresh = true
		end
	end
	for key in self._buffSeen do
		if not active[key] then
			self._buffSeen[key] = nil
		end
	end
	for key in active do
		self._buffSeen[key] = true
	end
	if fresh and not self._buffPinned then
		-- a new boost: show the rows for a moment, then fold them away again
		self._buffOpen = true
		self._buffStamp += 1
		local stamp = self._buffStamp
		task.delay(BUFF_PEEK, function()
			if self._buffStamp == stamp and not self._buffPinned then
				self._buffOpen = false
				self:_refreshBuffs()
			end
		end)
	end

	local changed = (count > 0) ~= (self._buffCount > 0)
	self._buffCount = count
	Screens.label(hud, "BuffCountText").Text = tostring(count)
	for _, names in BUFF_ROWS do
		local row = Screens.frame(hud, names[1])
		local data = active[names[1]]
		row.Visible = data ~= nil
		if data then
			Screens.label(row, names[2]).Text = data.value
			Screens.label(row, names[3]).Text = data.time
			-- v6 tray: the clock sits in its own chip, hidden for a boost with no clock (lucky throws)
			local chip = row:FindFirstChild(names[1] .. "TimeChip", true)
			if chip and chip:IsA("GuiObject") then
				chip.Visible = data.time ~= ""
			end
		end
	end
	local rows = Screens.frame(hud, "BuffRows")
	local open = self._buffOpen and count > 0
	if rows.Visible ~= open then
		rows.Visible = open
		if open then
			Screens.pop(rows, 0.9)
		end
	end
	local chevron = Screens.image(hud, "Chevron")
	-- IconArrow points up: down while folded, up while open
	chevron.Rotation = if open then 0 else 180
	if changed then
		self:_layout()
	end
end

function HudController:KnitInit()
	self._state = Knit.GetController("StateController")
end

function HudController:KnitStart()
	self:_bind()

	Screens.Opened:Connect(function()
		self:_layout()
	end)
	Screens.Closed:Connect(function()
		-- a notice that waited under the page gets its full time again
		if not Screens.isOpen() then
			self:_armNotice()
		end
		self:_layout()
	end)

	self._state:Observe(function(state: any)
		self:_refresh()
		self:_refreshBuffs()
		if typeof(state) == "table" then
			local ok, err = pcall(self._purchases, self, state)
			if not ok then
				warn(`[HudController] purchase moment failed inert: {err}`)
			end
		end
	end)
	self._state.Ticked:Connect(function()
		self:_refresh()
	end)
	self._state.EnvChanged:Connect(function()
		self._envAt = os.clock()
		self:_refreshEnv()
		self:_refresh()
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			self:_refreshEnv()
		end
	end)

	local toast = Net.client("Toast")
	if toast then
		toast.OnClientEvent:Connect(function(text: string, kind: string)
			self:Toast(text, kind)
		end)
	end
	-- a reward handed out with no purchase (the daily reward, a free gift, a cookbook): the big reward popup
	local rewardShown = Net.client("RewardShown")
	if rewardShown then
		rewardShown.OnClientEvent:Connect(function(payload: any)
			if typeof(payload) == "table" then
				self:_rewardShown(payload)
			end
		end)
	end
	-- a Robux purchase: the celebration over every screen (Ui/Celebrate)
	local purchased = Net.client("Purchased")
	if purchased then
		Celebrate.bind()
		purchased.OnClientEvent:Connect(function(payload: any)
			if typeof(payload) == "table" then
				-- the shop steps away once something is bought (owner's review): the celebration
				-- then has the whole screen, and the player is back in the game after it
				for _ = 1, 3 do
					local open = Screens.current()
					if open ~= "Store" and open ~= "SummonOdds" then
						break
					end
					Screens.close()
				end
				Celebrate.show(payload)
			end
		end)
	end
	local announce = Net.client("Announce")
	if announce then
		announce.OnClientEvent:Connect(function(payload: any)
			if typeof(payload) == "table" then
				self:_announce(payload)
			end
		end)
	end
	local granted = Net.client("HeroGranted")
	if granted then
		-- heroes from the store or a gift: a short card each, one after another
		local queue: { any } = {}
		local running = false
		-- heroes BOUGHT with Robux are presented by the purchase celebration (Ui/Celebrate,
		-- the "Purchased" event), above the Store page; the Reveal screen sits under it
		local BOUGHT = { summon = true, starter = true, store = true }
		granted.OnClientEvent:Connect(function(payload: any)
			if typeof(payload) == "table" and BOUGHT[payload.reason] then
				return
			end
			table.insert(queue, payload)
			if running then
				return
			end
			running = true
			while #queue > 0 do
				-- never over a throw sequence: wait for it to finish
				while self._mode == "cinematic" do
					task.wait(0.2)
				end
				local nextUp = table.remove(queue, 1)
				if typeof(nextUp) == "table" and nextUp.reason == "gift" then
					-- the free gift's hero (gift 1) gets the FREE GIFT! popup every other free gift gets
					-- (owner, 2026-11-29: "the first gift is not showing that pop up animation effect")
					self:_giftHero(nextUp)
				else
					self:_grantMoment(nextUp)
					self:Reveal(nextUp)
					task.wait(1.6)
					self:HideReveal()
					task.wait(0.15)
				end
			end
			running = false
		end)
	end
end

return HudController
