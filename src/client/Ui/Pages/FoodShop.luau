--!strict
-- FoodShop - (UI v5.8, owner 2026-11-28: "proper categories") a CATEGORY RAIL on the left: ALL,
-- SNACKS, MEALS, SIGNATURES, OWNED, each with how many of its foods the player owns, and under it the
-- AUTO PICK switch (on: every throw takes the best owned food for the aimed world; off: the food in use
-- now stays pinned). The cards of the chosen category are in ONE row that scrolls sideways (touch drag, or the
-- mouse wheel: Screens reads the row's WheelScrollsX attribute): buy with
-- Yen, pin, and how many heroes not yet caught love each dish. Cards are built
-- once and updated in place; opening the page brings the NEXT food into view.
--
-- Plan 13: three dishes per world (Snack, Meal, Signature). A card shows the
-- worlds the player has reached and the next one. The game throws the BEST
-- owned food for the aimed world by itself (IN USE); pressing an owned food
-- PINS it instead, pressing the pinned one again goes back to auto.
--
-- What a card says about itself (design/ui/CHANGES-v3.md):
--   * its art tile is tinted by the food's role
--   * the first food the player does not own is NEXT: a NEXT tag and a gold
--     keyline; the foods after it are dimmed
--   * its button is a state: EQUIPPED (a flat pill), EQUIP, the price when
--     the player can pay, the price in the cannot-afford look when not
--     (re-checked every second, as Yen moves)

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Foods = require(ReplicatedStorage.Shared.Core.Foods)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local FoodLook = require(script.Parent.Parent.FoodLook)
local Screens = require(script.Parent.Parent.Screens)
local Theme = require(script.Parent.Parent.Theme)
local Viewports = require(script.Parent.Parent.Viewports)
local ZoneStyle = require(script.Parent.Parent.ZoneStyle)
local Types = require(script.Parent.Types)

local MAPS = Lookup.of(Config)
-- the categories: a food's Role, plus All and Owned; the rail's icon is that role's first dish
local CATEGORIES = { "All", "Snack", "Meal", "Signature", "Owned" }
local CATEGORY_ICON: { [string]: string } =
	{ Snack = "onigiri", Meal = "tricolor_dango", Signature = "legend_ramen" }
-- (owner, 2026-11-28: "what is W1, W2, how are players supposed to understand, also the signature foods") one line
-- over the cards says what the chosen category is; a card's kind chip wears its kind's colour
local CATEGORY_HINT: { [string]: string } = {
	All = "Every world has 3 dishes: a Snack, a Meal and its Signature",
	Snack = "Snacks: the cheapest luck of each world",
	Meal = "Meals: more luck than the world's snack",
	Signature = "Signatures: each world's star dish, the most luck",
	Owned = "Your foods: tap PIN to always throw that one",
}
local KIND_COLOR: { [string]: Color3 } = {
	Snack = Color3.fromHex("2FBF71"),
	Meal = Color3.fromHex("2F7BE0"),
	Signature = Color3.fromHex("F0A21A"),
}

local FoodShop = { name = "FoodShop" } :: Types.Page

local ctx: Types.Ctx
local scroller: ScrollingFrame
local cards: Screens.RowSet
local filterButtons: { [string]: GuiButton } = {}
local filter = "All"
local autoButton: GuiButton
local keys: { string } = {}
local keyline: Color3? = nil -- the card border as the tree ships it
local nextId: string? = nil -- the first food the player does not own

-- A food the player cannot buy yet (its world not reached, or a rebirth away) wears a LOCK over its picture
-- (owner, 2026-11-29: "show some lock kinda icon, professionally"): the dish dims under a dark veil, a gold-ringed
-- padlock badge sits in the middle and a line says what opens it. Made once per card, shown or hidden.
local LOCK_INK = Color3.fromHex("12153A")
local LOCK_GOLD = Color3.fromHex("FFC93C")
local LOCK_DISH = Color3.fromRGB(92, 96, 124) -- the dish's colour under the veil

local function lockVeil(card: GuiObject): Frame
	local art = Screens.frame(card, "ArtTile")
	local existing = art:FindFirstChild("LockVeil")
	if existing and existing:IsA("Frame") then
		return existing
	end
	local veil = Instance.new("Frame")
	veil.Name = "LockVeil"
	veil.Size = UDim2.fromScale(1, 1)
	veil.BackgroundColor3 = LOCK_INK
	veil.BackgroundTransparency = 0.28
	veil.BorderSizePixel = 0
	veil.ZIndex = 3
	veil.Visible = false
	local artCorner = art:FindFirstChildOfClass("UICorner")
	local corner = Instance.new("UICorner")
	corner.CornerRadius = if artCorner then artCorner.CornerRadius else UDim.new(0, 12)
	corner.Parent = veil
	-- the badge: a navy disc in a gold ring, the padlock in it
	local badge = Instance.new("Frame")
	badge.Name = "LockBadge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.5, 0.4)
	badge.Size = UDim2.fromOffset(60, 60)
	badge.BackgroundColor3 = Color3.fromHex("232A66")
	badge.ZIndex = 4
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = badge
	local shade = Instance.new("UIGradient")
	shade.Rotation = 90
	shade.Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("9AA2D8"))
	shade.Parent = badge
	local ring = Instance.new("UIStroke")
	ring.Color = LOCK_GOLD
	ring.Thickness = 3
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Parent = badge
	local icon = Instance.new("ImageLabel")
	icon.Name = "LockIcon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(40, 40)
	icon.BackgroundTransparency = 1
	icon.ZIndex = 5
	icon.Parent = badge
	Screens.setIcon(icon, "IconLockBig")
	badge.Parent = veil
	-- what opens it
	local line = Instance.new("TextLabel")
	line.Name = "LockText"
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.Position = UDim2.fromScale(0.5, 0.79)
	line.Size = UDim2.new(0.92, 0, 0, 20)
	line.BackgroundTransparency = 1
	line.Font = Enum.Font.FredokaOne
	line.TextScaled = true
	line.TextColor3 = Color3.new(1, 1, 1)
	line.ZIndex = 5
	local outline = Instance.new("UIStroke")
	outline.Color = LOCK_INK
	outline.Thickness = 2
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	outline.Parent = line
	line.Parent = veil
	veil.Parent = art
	return veil
end

-- show or hide a card's lock; `opens` says what opens it ("REACH WORLD 4", "REBIRTH 2")
local function setLocked(card: GuiObject, opens: string?)
	local art = Screens.frame(card, "ArtTile")
	local veil = art:FindFirstChild("LockVeil")
	if not opens and not veil then
		return
	end
	local made = lockVeil(card)
	made.Visible = opens ~= nil
	local line = made:FindFirstChild("LockText")
	if opens and line and line:IsA("TextLabel") then
		line.Text = opens
	end
	local viewport = art:FindFirstChild("Viewport")
	if viewport and viewport:IsA("ViewportFrame") then
		viewport.ImageColor3 = if opens then LOCK_DISH else Color3.new(1, 1, 1)
	end
end

local function press(foodId: string)
	local state = ctx.state()
	if not state then
		return
	end
	if state.foods[foodId] then
		-- owned: pin it; the pinned one again = back to auto-pick
		local pinned = state.autoFood == false and state.food == foodId
		ctx.fire("FoodEquip", if pinned then "auto" else foodId)
	else
		ctx.fire("ShopBuy", "food", foodId)
	end
end

function FoodShop.render(state: any)
	-- how many heroes not yet in the index love each dish
	local craving: { [string]: number } = {}
	for _, character in Config.Characters do
		if not state.index[character.Id] then
			craving[character.Favourite] = (craving[character.Favourite] or 0) + 1
		end
	end
	local inUse, target = FoodLook.current(state)
	-- the first food the player does not own is the next one to buy
	nextId = nil
	for _, food in Config.Foods do
		if not state.foods[food.Id] then
			nextId = food.Id
			break
		end
	end
	-- the rail: the chosen category lit, each with its owned count
	for name, button in filterButtons do
		Screens.setButtonState(button, if name == filter then "neutral" else "panel")
		local owned, total = 0, 0
		for _, food in Config.Foods do
			if name == "All" or name == "Owned" or food.Role == name then
				total += 1
				if state.foods[food.Id] then
					owned += 1
				end
			end
		end
		Screens.label(button, "CatCount").Text = if name == "Owned"
			then `{owned} FOOD{if owned == 1 then "" else "S"}`
			else `{owned} / {total} OWNED`
	end
	Screens.label(Screens.get("FoodShop"), "CategoryHint").Text = CATEGORY_HINT[filter] or ""
	-- AUTO PICK: on unless the player pinned a food
	local auto = state.autoFood ~= false
	Screens.setButtonState(autoButton, if auto then "afford" else "panel")
	Screens.label(autoButton, "AutoText").Text = if auto then "AUTO: ON" else "AUTO: OFF"

	local pastNext = false
	Screens.syncRows(cards, keys, function(card: GuiObject, foodId: string, _, isNew: boolean)
		local food = MAPS.food[foodId]
		local buy = Screens.button(card, "BuyButton")
		local face = Screens.frame(card, "Face")
		local stroke = face:FindFirstChildOfClass("UIStroke")
		if isNew then
			local tier = Screens.label(card, "TierText")
			tier.Text = `WORLD {food.Zone}`
			-- each world's tag in its own colour (owner, 2026-11-29)
			tier.TextColor3 = ZoneStyle.tag(food.Zone)
			Screens.tint(Screens.frame(card, "PowerStat"), KIND_COLOR[food.Role])
			Screens.label(card, "FoodName").Text = food.Name
			Screens.label(card, "PowerText").Text = food.Role:upper()
			Screens.image(card, "FlavorIcon").Visible = false
			Screens.image(card, "PowerIcon").Visible = false
			Screens.tint(Screens.frame(card, "ArtTile"), FoodLook.tile(food))
			Viewports.food(Screens.viewport(card, "Viewport"), foodId)
			if stroke and not keyline then
				keyline = stroke.Color
			end
			buy.Activated:Connect(function()
				press(foodId)
			end)
		end
		-- every food of the chosen category (owner, 2026-11-28: ALL must show all 51); the ones not open yet
		-- say which zone opens them on their button
		local inCategory = filter == "All"
			or (filter == "Owned" and state.foods[foodId] == true)
			or food.Role == filter
		card.Visible = inCategory
		-- its luck where the next throw goes: half past its own world
		local stale = Foods.isStale(food, target)
		Screens.label(card, "LuckText").Text =
			`{Format.mult(Foods.luckAt(Config, food, target))} LUCK`
		Screens.frame(card, "HalfTag").Visible = stale

		local isNext = foodId == nextId
		Screens.frame(card, "NextTagCell").Visible = isNext
		if stroke then
			stroke.Color = if isNext then Theme.NEXT_GOLD else keyline or stroke.Color
		end
		Screens.tint(card, if pastNext then Theme.CARD_DIM else nil)
		if isNext then
			pastNext = true
		end

		local waiting = craving[food.Id] or 0
		Screens.frame(card, "CravePill").Visible = waiting > 0
		Screens.label(card, "CraveHint").Text = if waiting == 1
			then "+1 hero"
			else `+{waiting} heroes`

		local price = Screens.label(buy, "PriceText")
		local lock = if state.foods[foodId]
			then nil
			else Progress.lock(food, state.bestZone or 1, state.rebirth or 0)
		setLocked(
			card,
			if lock and lock.zone
				then `REACH WORLD {lock.zone}`
				elseif lock and lock.rebirth then `REBIRTH {lock.rebirth}`
				else nil
		)
		if state.foods[foodId] and state.autoFood == false and state.food == foodId then
			price.Text = "PINNED"
			Screens.setButtonState(buy, "state")
		elseif state.foods[foodId] and inUse and inUse.Id == foodId then
			price.Text = "IN USE"
			Screens.setButtonState(buy, "state")
		elseif state.foods[foodId] then
			price.Text = "PIN"
			Screens.setButtonState(buy, "neutral", nil, "IconTick")
		else
			-- a food opens with its world (or a rebirth): until then the card wears its lock
			if lock then
				price.Text = "LOCKED"
				Screens.setButtonState(buy, "cannot", nil, "IconLock")
			else
				price.Text = Format.short(food.Cost)
				Screens.setButtonState(
					buy,
					if state.yen >= food.Cost then "afford" else "cannot",
					nil,
					"IconYen"
				)
			end
		end
	end, true)
end

FoodShop.tick = FoodShop.render

-- Bring the NEXT card (the first food not owned yet) into view, a little
-- left of the middle of the row. Measured on screen, so it does not care how
-- the row is laid out; run once the layout has settled.
local function seekNext()
	local card = nextId and cards.rows[nextId]
	local width = scroller.Size.X.Offset
	if not card or not card.Visible or width <= 0 or scroller.AbsoluteSize.X <= 0 then
		return
	end
	local scale = scroller.AbsoluteSize.X / width -- screen px per canvas unit
	local middle = card.AbsolutePosition.X + card.AbsoluteSize.X / 2
	local wanted = scroller.AbsolutePosition.X + 0.42 * scroller.AbsoluteSize.X
	scroller.CanvasPosition = Vector2.new(
		math.max(0, scroller.CanvasPosition.X + (middle - wanted) / scale),
		scroller.CanvasPosition.Y
	)
end

function FoodShop.opened()
	Viewports.spin(scroller)
	-- after this open's render and the layout pass that follows it
	task.spawn(function()
		task.wait()
		task.wait()
		if Screens.isOpen("FoodShop") then
			seekNext()
		end
	end)
end

function FoodShop.closed()
	Viewports.spin(nil)
end

function FoodShop.init(context: Types.Ctx)
	ctx = context
	local gui = Screens.get("FoodShop")
	scroller = Screens.scroller(gui, "FoodScroller")
	cards = Screens.rows(scroller, "FoodCardTemplate")
	for _, food in Config.Foods do
		table.insert(keys, food.Id)
	end
	for _, name in CATEGORIES do
		local button = Screens.button(gui, "Cat" .. name)
		filterButtons[name] = button
		local dish = CATEGORY_ICON[name]
		if dish then
			Screens.setIcon(Screens.image(button, "CatIcon"), FoodLook.iconKey(dish))
		end
		button.Activated:Connect(function()
			if filter == name then
				return
			end
			filter = name
			Screens.sound("ui_click")
			scroller.CanvasPosition = Vector2.zero
			local state = ctx.state()
			if state then
				FoodShop.render(state)
			end
		end)
	end
	-- the padlock is fetched now: seen in play, the first open showed the lock badges empty while it loaded
	task.spawn(function()
		local probe = Instance.new("ImageLabel")
		probe.Image = Screens.icon("IconLockBig")
		pcall(function()
			ContentProvider:PreloadAsync({ probe })
		end)
		probe:Destroy()
	end)
	autoButton = Screens.button(gui, "AutoPick")
	autoButton.Activated:Connect(function()
		local state = ctx.state()
		if not state then
			return
		end
		if state.autoFood == false then
			ctx.fire("FoodEquip", "auto")
		else
			-- off: the food in use now stays in the hands, whatever the aim
			local inUse = FoodLook.current(state)
			if inUse then
				ctx.fire("FoodEquip", inUse.Id)
			end
		end
	end)
end

return FoodShop
