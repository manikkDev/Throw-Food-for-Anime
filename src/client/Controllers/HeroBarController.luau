--!strict
-- HeroBarController - the hotbar at the bottom of the HUD (UI v5.6, owner 2026-11-27: "we should be
-- able to see below the characters that we get, equip and unequip them properly", a way to keep a
-- catch instead of placing it, and "a simple one" like the reference's hotbar).
--
--   HeroBar      five square tiles and two page buttons: every hero the player CAUGHT WITH A THROW
--                (owner, 2026-11-28: "only keep those which i obtain from the throwing, not all":
--                summons, store, gifts and test grants stay on the Squad page; heroes from before
--                `src` existed are kept, owner 2026-11-28), the ones in
--                the BACKPACK first (they are the ones waiting for a place), then the placed ones,
--                best earners first. A tile shows the hero, what it earns a second, its key (1 to
--                5) and where it is: a green tick on the base, the backpack in the backpack. A tap
--                (or its number key) puts a placed hero in the backpack or places one from it (on
--                a free pedestal, else in the weakest hero's place).
--   ThrowButton  to the throw spot from anywhere (ThrowController:GoThrow).
--   StoreButton  shown instead of THROW while a hero is in the hands: it goes to the backpack.
--
-- The server decides everything (SquadService: the same "place" / "bench" the Squad page sends);
-- HudController shows and hides the three pieces with the rest of the HUD.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Income = require(ReplicatedStorage.Shared.Core.Income)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local SquadRules = require(ReplicatedStorage.Shared.Core.Squad)
local Screens = require(script.Parent.Parent.Ui.Screens)
local Theme = require(script.Parent.Parent.Ui.Theme)
local Viewports = require(script.Parent.Parent.Ui.Viewports)

local MAPS = Lookup.of(Config)
local TILES = 5
local player = Players.LocalPlayer

local HeroBarController = Knit.CreateController({
	Name = "HeroBarController",
	_page = 1,
	_order = {} :: { string },
	_signature = "",
})

local function incomeOf(state: any): (any) -> number
	local best = Income.best(Config, MAPS, state.heroes)
	return function(hero: any): number
		return Income.hero(Config, MAPS, hero, best)
	end
end

-- the uid of the hero in the hands (player attribute Carrying = "uid|id|mut|size|stars")
local function carried(): string?
	local value = player:GetAttribute("Carrying")
	if typeof(value) ~= "string" or value == "" then
		return nil
	end
	return string.split(value, "|")[1]
end

function HeroBarController:_toggle(uid: string)
	local state = self._state.State
	local hero = state and state.heroes and state.heroes[uid]
	if not hero or not self._action then
		return
	end
	if hero.slot > 0 then
		self._action:FireServer("bench", uid)
		Screens.sound("ui_close")
		return
	end
	local slot = SquadRules.freeSlot(state.heroes, state.slots)
	if not slot then
		local weakest = SquadRules.weakest(state.heroes, true, incomeOf(state))
		slot = if weakest then state.heroes[weakest].slot else 1
	end
	self._action:FireServer("place", uid, slot)
	Screens.sound("ui_open")
end

function HeroBarController:_render()
	local hud = self._gui
	local state = self._state.State
	if not hud or not state or not state.heroes then
		return
	end
	local earn = incomeOf(state)
	local order: { string } = {}
	local worth: { [string]: number } = {}
	for uid, hero in state.heroes do
		-- (a hero from before heroes recorded where they came from has no `src`: it stays on the bar)
		if hero.src == nil or hero.src == "throw" then
			table.insert(order, uid)
			worth[uid] = earn(hero)
		end
	end
	table.sort(order, function(a: string, b: string): boolean
		local ha, hb = state.heroes[a], state.heroes[b]
		local sa, sb = ha.slot > 0, hb.slot > 0
		if sa ~= sb then
			return not sa -- the stored ones first
		elseif worth[a] ~= worth[b] then
			return worth[a] > worth[b]
		end
		return a < b
	end)
	self._order = order
	local pages = math.max(1, math.ceil(#order / TILES))
	self._page = math.clamp(self._page, 1, pages)
	local bar = Screens.frame(hud, "HeroBar")
	for i = 1, TILES do
		local tile = Screens.button(bar, "HeroTile" .. i)
		local uid = order[(self._page - 1) * TILES + i]
		local hero = uid and state.heroes[uid]
		tile.Visible = hero ~= nil
		tile:SetAttribute("Uid", uid)
		if hero then
			local character = MAPS.character[hero.id] or MAPS.premium[hero.id]
			local rarity = if character and character.Rarity then character.Rarity else "Premium"
			local thumb = Screens.viewport(tile, "Thumb")
			Viewports.hero(thumb, hero.id)
			local onPlot = hero.slot > 0
			Screens.frame(tile, "OnPlot").Visible = onPlot
			Screens.image(tile, "InBag").Visible = not onPlot
			-- one in the backpack is dimmed: it earns nothing until it is placed
			thumb.ImageTransparency = if onPlot then 0 else 0.25
			-- bottom-right: the mutation, else the rarity from Rare up, in its own colour
			local tag = Screens.label(tile, "Tag")
			local tier = if Config.Rarities[rarity] then Config.Rarities[rarity].Order else 99
			if hero.mut then
				tag.Text = string.upper(hero.mut)
				tag.TextColor3 = Theme.mutation(hero.mut)
			elseif tier >= 3 then
				tag.Text = if rarity == "Legendary" then "LEGEND" else string.upper(rarity)
				tag.TextColor3 = Theme.rarity(rarity)
			else
				tag.Text = ""
			end
			-- what it earns a second (what it WOULD earn, for one in the backpack)
			Screens.label(tile, "Earn").Text = `{Format.short(worth[uid])}/s`
		end
	end
	-- the page buttons only when there is more than one page
	local prev, nextButton = Screens.button(bar, "PagePrev"), Screens.button(bar, "PageNext")
	prev.Visible = pages > 1
	nextButton.Visible = pages > 1
	Screens.setButtonState(prev, if self._page > 1 then "normal" else "off")
	Screens.setButtonState(nextButton, if self._page < pages then "normal" else "off")
	local hudController = Knit.GetController("HudController") :: any
	if hudController.SetBarEmpty then
		hudController:SetBarEmpty(#order == 0)
	end
end

function HeroBarController:KnitStart()
	self._state = Knit.GetController("StateController")
	self._action = Net.client("SquadAction")
	local hudController = Knit.GetController("HudController") :: any
	local throw = Knit.GetController("ThrowController") :: any
	local ok, gui = pcall(Screens.get, "HUD")
	if not ok or not gui then
		return
	end
	self._gui = gui
	local bar = Screens.frame(gui, "HeroBar")
	for i = 1, TILES do
		local tile = Screens.button(bar, "HeroTile" .. i)
		tile.Visible = false
		tile.Activated:Connect(function()
			local uid = tile:GetAttribute("Uid")
			if typeof(uid) == "string" then
				self:_toggle(uid)
			end
		end)
	end
	-- the number keys 1 to 5 are the tiles (only while the bar is on screen and nothing is typed)
	local keys = {
		[Enum.KeyCode.One] = 1,
		[Enum.KeyCode.Two] = 2,
		[Enum.KeyCode.Three] = 3,
		[Enum.KeyCode.Four] = 4,
		[Enum.KeyCode.Five] = 5,
	}
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local index = keys[input.KeyCode]
		if processed or not index or not bar.Visible then
			return
		end
		local tile = Screens.button(bar, "HeroTile" .. index)
		local uid = tile:GetAttribute("Uid")
		if tile.Visible and typeof(uid) == "string" then
			Screens.pop(tile, 1.15)
			self:_toggle(uid)
		end
	end)
	Screens.button(bar, "PagePrev").Activated:Connect(function()
		self._page -= 1
		self:_render()
	end)
	Screens.button(bar, "PageNext").Activated:Connect(function()
		self._page += 1
		self:_render()
	end)
	local throwButton = Screens.button(gui, "ThrowButton")
	throwButton.Activated:Connect(function()
		throw:GoThrow()
	end)
	-- the one button a new player must find: it breathes
	local pulse = Instance.new("UIScale")
	pulse.Name = "Pulse"
	pulse.Parent = throwButton
	TweenService:Create(
		pulse,
		TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.06 }
	):Play()
	Screens.button(gui, "StoreButton").Activated:Connect(function()
		local uid = carried()
		if uid and self._action then
			self._action:FireServer("bench", uid)
			Screens.sound("ui_close")
		end
	end)
	local function carrying()
		if hudController.SetCarrying then
			hudController:SetCarrying(carried() ~= nil)
		end
	end
	player:GetAttributeChangedSignal("Carrying"):Connect(carrying)
	carrying()
	self._state:Observe(function(state: any)
		if not state or not state.heroes then
			return
		end
		-- only when who is owned, placed or stored changed
		local parts = {}
		for uid, hero in state.heroes do
			table.insert(parts, uid .. ":" .. hero.slot .. ":" .. (hero.stars or 0))
		end
		table.sort(parts)
		local signature = table.concat(parts, ",") .. "|" .. tostring(state.slots)
		if signature ~= self._signature then
			self._signature = signature
			local okRender, err = pcall(function()
				self:_render()
			end)
			if not okRender then
				warn(`[HeroBarController] render failed inert: {err}`)
			end
		end
	end)
end

return HeroBarController
