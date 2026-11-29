--!strict
-- HeroBarController - the hotbar at the bottom of the HUD (UI v5.6, owner 2026-11-27: "we should be
-- able to see below the characters that we get, equip and unequip them properly", a way to keep a
-- catch instead of placing it, and "a simple one" like the reference's hotbar).
--
--   HeroBar      five square tiles and two page buttons: the heroes ON THE HOTBAR (hero.bar, off the
--                plot; owner, 2026-11-28: "we should get them at the hotbar when we throw and catch,
--                equip in hand and not equip, and place it"). A hand throw's catch lands here, newest
--                first; PUT IN BACKPACK takes the held one off it into the backpack (the Squad page),
--                whose EQUIP brings a hero back (Config.Plot.HotbarSlots at most). A tap (or its number key) puts
--                that hero IN THE HANDS (SquadAction "hold"; the one held before goes back), the same
--                tap puts it away. Held, the pedestals light up with "Place hero" (CarryController):
--                placed, it leaves the bar; a hero it replaces comes back to it. The held tile is gold.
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
local Screens = require(script.Parent.Parent.Ui.Screens)
local Theme = require(script.Parent.Parent.Ui.Theme)
local UiFx = require(script.Parent.Parent.Ui.UiFx)
local Viewports = require(script.Parent.Parent.Ui.Viewports)

local MAPS = Lookup.of(Config)
local TILES = 5
local HELD_GOLD = Color3.fromHex("FFC93C")
local player = Players.LocalPlayer

-- (owner, 2026-11-29: "depending on rarity mutation give them cool shiny border gradient") THE TILE RIM: a turning
-- gradient just inside the ink outline, in the hero's mutation colours (a mutation outranks the rarity) or its
-- rarity's (the Squad cards' tier colours, UiFx.tierColours) from Rare up; Common / Uncommon keep the plain
-- outline. From Legendary up, and on every mutation, a light sweeps across the tile now and then.
local W = Color3.new(1, 1, 1)
local MUTATION_RIM: { [string]: { Color3 } } = {
	Golden = {
		Color3.fromHex("FFF3B0"),
		Color3.fromHex("FFC93C"),
		W,
		Color3.fromHex("F59E0B"),
		Color3.fromHex("FFF3B0"),
	},
	Flame = {
		Color3.fromHex("FFE14D"),
		Color3.fromHex("FF7A1A"),
		Color3.fromHex("FF2E1A"),
		Color3.fromHex("FFB020"),
		Color3.fromHex("FFE14D"),
	},
	Lightning = {
		Color3.fromHex("E0F7FF"),
		Color3.fromHex("38BDF8"),
		W,
		Color3.fromHex("7DD3FC"),
		Color3.fromHex("E0F7FF"),
	},
	Galaxy = {
		Color3.fromHex("7C3AED"),
		Color3.fromHex("EC4899"),
		Color3.fromHex("38BDF8"),
		Color3.fromHex("A855F7"),
		Color3.fromHex("7C3AED"),
	},
}
local RIM_SPIN: { [string]: number } =
	{ Rare = 40, Epic = 150, Legendary = 90, Mythic = 120, Secret = 160, Premium = 90 }
local MUTATION_SPIN = 130
local SHINY: { [string]: boolean } =
	{ Legendary = true, Mythic = true, Secret = true, Premium = true }
local RIM_THICK = 4
local SWEEP_EVERY = 3.2 -- seconds between two lights across a shiny tile

local function sequence(colours: { Color3 }): ColorSequence
	local points = {}
	for i, c in colours do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#colours - 1), c))
	end
	return ColorSequence.new(points)
end

local HeroBarController = Knit.CreateController({
	Name = "HeroBarController",
	_page = 1,
	_order = {} :: { string },
	_signature = "",
	_newest = nil :: string?,
	_shiny = {} :: { [GuiButton]: Frame },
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

-- a tile: that hero into the hands, or (held already) back into the backpack
function HeroBarController:_toggle(uid: string)
	local state = self._state.State
	local hero = state and state.heroes and state.heroes[uid]
	if not hero or not self._action then
		return
	end
	if carried() == uid then
		self._action:FireServer("drop", uid)
		Screens.sound("ui_close")
	else
		self._action:FireServer("hold", uid)
		Screens.sound("ui_open")
	end
end

-- the rim and the shine of one tile (see THE TILE RIM)
function HeroBarController:_rim(tile: GuiButton, rarity: string, mutation: string?)
	local face = tile:FindFirstChild("Face")
	if not face or not face:IsA("GuiObject") then
		return
	end
	local colours = if mutation then MUTATION_RIM[mutation] else nil
	if not colours and RIM_SPIN[rarity] then
		colours = UiFx.tierColours(rarity)
	end
	local rim = face:FindFirstChild("TierRim") :: UIStroke?
	if not rim then
		local made = Instance.new("UIStroke")
		made.Name = "TierRim"
		made.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		made.LineJoinMode = Enum.LineJoinMode.Round
		made.BorderStrokePosition = Enum.BorderStrokePosition.Inner
		made.Thickness = RIM_THICK
		made.Color = W
		local spin = Instance.new("UIGradient")
		spin.Name = "Spin"
		spin.Parent = made
		made.Parent = face
		rim = made
	end
	local stroke = rim :: UIStroke
	local spin = stroke:FindFirstChild("Spin") :: UIGradient
	local bevel = face:FindFirstChild("Bevel")
	stroke.Enabled = colours ~= nil
	-- the pale inner bevel steps aside for the rim (both would sit just inside the outline)
	if bevel and bevel:IsA("UIStroke") then
		bevel.Enabled = colours == nil
	end
	if colours and spin then
		local key = mutation or rarity
		if spin:GetAttribute("Look") ~= key then
			spin:SetAttribute("Look", key)
			spin.Color = sequence(colours)
			UiFx.spinGradient(spin, if mutation then MUTATION_SPIN else RIM_SPIN[rarity] or 60)
		end
	end
	if mutation ~= nil or SHINY[rarity] then
		self._shiny[tile] = UiFx.makeShine(face, face)
	else
		self._shiny[tile] = nil
	end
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
		if hero.slot == 0 and hero.bar == true then
			table.insert(order, uid)
			worth[uid] = earn(hero)
		end
	end
	-- the newest catch first (uids count up: "h12" after "h11")
	local function number(uid: string): number
		return tonumber(uid:match("%d+")) or 0
	end
	table.sort(order, function(a: string, b: string): boolean
		return number(a) > number(b)
	end)
	local held = carried()
	-- a new catch: back to the first page, where it is, and its tile pops
	local fresh = order[1]
	local isNew = fresh ~= nil and self._newest ~= nil and number(fresh) > number(self._newest)
	if isNew then
		self._page = 1
	end
	self._newest = fresh or self._newest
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
			-- the held one: a gold outline, a tick badge and a little bigger
			local inHand = uid == held
			Screens.frame(tile, "OnPlot").Visible = inHand
			Screens.image(tile, "InBag").Visible = false
			thumb.ImageTransparency = 0
			local face = tile:FindFirstChild("Face")
			local ink = face and face:FindFirstChild("Stroke")
			if ink and ink:IsA("UIStroke") then
				if ink:GetAttribute("Ink") == nil then
					ink:SetAttribute("Ink", ink.Color)
					ink:SetAttribute("Thick", ink.Thickness)
				end
				ink.Color = if inHand then HELD_GOLD else ink:GetAttribute("Ink") :: Color3
				ink.Thickness = if inHand then 4 else ink:GetAttribute("Thick") :: number
			end
			local grow = tile:FindFirstChild("Held")
			if not grow then
				grow = Instance.new("UIScale")
				grow.Name = "Held"
				grow.Parent = tile
			end
			-- (no growing: a tile stays in place; the gold outline and the tick say "in hand")
			(grow :: UIScale).Scale = 1
			if isNew and i == 1 and self._page == 1 then
				Screens.pop(tile, 1.25)
			end
			-- bottom-right: the mutation, else the rarity from Rare up, in its own colour
			local tag = Screens.label(tile, "Tag")
			local tier = if Config.Rarities[rarity] then Config.Rarities[rarity].Order else 99
			if hero.mut then
				tag.Text = string.upper(hero.mut)
				tag.TextColor3 = Theme.mutation(hero.mut)
			elseif hero.size then
				-- a bigger catch (BIG, HUGE, TITAN...) says so too (owner: "if they have further type")
				tag.Text = string.upper(hero.size)
				tag.TextColor3 = Color3.fromHex("FFD24A")
			elseif tier >= 3 then
				tag.Text = if rarity == "Legendary" then "LEGEND" else string.upper(rarity)
				tag.TextColor3 = Theme.rarity(rarity)
			else
				tag.Text = ""
			end
			-- what it earns a second (what it WOULD earn, for one in the backpack), money-signed
			Screens.label(tile, "Earn").Text = `${Format.short(worth[uid])}/s`
			-- fitted to their boxes inside the tile (set on every render: something at start-up resets it)
			for _, name in { "Earn", "Tag" } do
				local label = Screens.label(tile, name)
				if not label.TextScaled then
					label.TextScaled = true
				end
			end
			-- (owner, 2026-11-28) the tile wears the hero's rarity: its face's gradient in that colour
			local tileFace = tile:FindFirstChild("Face")
			local gradient = tileFace and tileFace:FindFirstChildOfClass("UIGradient")
			if tileFace and tileFace:IsA("GuiObject") and gradient then
				local tint = Theme.rarity(rarity)
				tileFace.BackgroundColor3 = Color3.new(1, 1, 1)
				gradient.Color = ColorSequence.new(
					tint:Lerp(Color3.new(1, 1, 1), 0.18),
					tint:Lerp(Color3.fromHex("161A48"), 0.55)
				)
			end
			self:_rim(tile, rarity, hero.mut)
		else
			self._shiny[tile] = nil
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
	-- (owner, 2026-11-29: "make sure the texts don't go out of the box") the money and the tag fill their boxes
	-- inside the tile (TextScaled, set in _render) and shrink for a long "$230Qa/s" or "LIGHTNING"; their caps
	-- follow the screen's scale
	Screens.followScale(bar)
	-- the rims turn on UiFx's loop while the bar is on screen
	UiFx.activate("hotbar", bar.Visible)
	bar:GetPropertyChangedSignal("Visible"):Connect(function()
		UiFx.activate("hotbar", bar.Visible)
	end)
	-- a light across every shiny tile now and then, one after another
	task.spawn(function()
		while true do
			task.wait(SWEEP_EVERY)
			if bar.Visible then
				local order = 0
				for tile, shine in self._shiny do
					if tile.Visible and shine.Parent then
						order += 1
						task.delay(order * 0.12, UiFx.sweep, shine, 0.7)
					end
				end
			end
		end
	end)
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
	-- a phone gets a full-size tap area round the slim pill (Screens.touchPad)
	Screens.touchPad(throwButton, function()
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
	local function storeHeld()
		local uid = carried()
		if uid and self._action then
			self._action:FireServer("bench", uid)
			Screens.sound("ui_close")
		end
	end
	local storeButton = Screens.button(gui, "StoreButton")
	storeButton.Activated:Connect(storeHeld)
	Screens.touchPad(storeButton, storeHeld)
	local function carrying()
		if hudController.SetCarrying then
			hudController:SetCarrying(carried() ~= nil)
		end
		-- the held tile lights up (or goes back)
		pcall(function()
			self:_render()
		end)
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
			table.insert(
				parts,
				uid .. ":" .. hero.slot .. ":" .. (hero.stars or 0) .. ":" .. tostring(hero.bar)
			)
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
