--!strict
-- Gift - GIFT A FRIEND (plan 21, owner 2026-11-29: "a proper gift UI ... with proper details and information about
-- the players available and the gamepasses ... make sure you wire everything properly").
--
-- Opened by the Store's GIFT A FRIEND (back to the Store on close). Two views in one window:
--   PickView  every other player in the server: avatar, display name, @username, FRIEND for a Roblox friend, how
--             many of the passes they already own (the server's answer, StoreGiftInfo). GIFT picks them.
--   ItemView  the receiver, the server's price check (a gift may only go to a player at the same or a lower price
--             level: StoreService:_giftAllowed), and one card per giftable pass with what it grants and the price
--             THIS player pays (Ui/Prices). A pass the receiver has shows THEY OWN IT and cannot be bought.
-- GIFT asks the server for the target (StoreGiftTarget, checked again there); Roblox's dialog opens only on its
-- yes; the grant only ever happens in the server's receipt handler. Nothing here is trusted.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Net = require(ReplicatedStorage.Shared.Net)
local Prices = require(script.Parent.Parent.Prices)
local Screens = require(script.Parent.Parent.Screens)
local StoreText = require(script.Parent.Parent.StoreText)
local Types = require(script.Parent.Types)

local MAPS = Lookup.of(Config)

local Gift = { name = "Gift" } :: Types.Page

type Info = { owned: { [string]: boolean }, count: number, check: string?, gone: boolean? }

local ITEM_WELL = { -- the pass's icon well, in its own colour
	DoubleYen = { "FFD86B", "F59E1B" },
	DoubleTraining = { "7FD8FF", "2F8CFF" },
	Vip = { "FFE27A", "E0A419" },
	AutoThrow = { "9CF2B8", "26B566" },
	LuckyAura = { "8CF59C", "2EBD5A" },
	BigBench = { "D7A6FF", "8A4BE0" },
}

local player = Players.LocalPlayer
local ctx: Types.Ctx
local gui: ScreenGui
local playerRows: Screens.RowSet
local itemRows: Screens.RowSet
local passKeys: { string } = {} -- the passes that have a gift product, in the Store's order
local giftOf: { [string]: any } = {} -- pass key -> its "gift" product
local infos: { [number]: Info } = {} -- receiver userId -> what the server said
local friends: { [number]: boolean } = {}
local asked: { [number]: boolean } = {}
local target: Player? = nil
-- a gift waiting for the server's yes (StoreGiftTarget)
local pending: { key: string, userId: number, at: number }? = nil

local function headshot(userId: number): string
	return `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150`
end

local function round(image: ImageLabel)
	if not image:FindFirstChildOfClass("UICorner") then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = image
	end
end

local function others(): { Player }
	local list: { Player } = {}
	for _, other in Players:GetPlayers() do
		-- Studio test only (player attribute TFAGiftSelf): list yourself, to see the rows in a solo test (the
		-- server refuses a gift to yourself, so nothing can be bought this way)
		if
			other ~= player
			or (RunService:IsStudio() and player:GetAttribute("TFAGiftSelf") ~= nil)
		then
			table.insert(list, other)
		end
	end
	-- friends first, then by name
	table.sort(list, function(a: Player, b: Player): boolean
		local fa, fb = friends[a.UserId] == true, friends[b.UserId] == true
		if fa ~= fb then
			return fa
		end
		return a.DisplayName:lower() < b.DisplayName:lower()
	end)
	return list
end

local function ask(userId: number, check: boolean)
	if not check and asked[userId] then
		return
	end
	asked[userId] = true
	ctx.fire("StoreGiftInfo", userId, check)
end

local function learnFriend(other: Player)
	if friends[other.UserId] ~= nil then
		return
	end
	friends[other.UserId] = false
	task.spawn(function()
		local ok, yes = pcall(function()
			return player:IsFriendsWith(other.UserId)
		end)
		if ok and yes then
			friends[other.UserId] = true
			local state = ctx.state()
			if state and Screens.isOpen("Gift") then
				Gift.render(state)
			end
		end
	end)
end

local function statusText(info: Info?, who: Player): string
	if not who.Parent or (info and info.gone) then
		return `{who.DisplayName} left the server`
	end
	local check = info and info.check
	if check == "ok" then
		return "Ready: pick a pass to gift. You pay the price shown."
	elseif check == "region" then
		return `Can't gift {who.DisplayName}: passes cost them more where they live`
	elseif check == "unknown" then
		return "Gifts can't be checked right now. Try again soon."
	end
	return "Checking gift prices..."
end

local function showView(items: boolean)
	Screens.frame(gui, "PickView").Visible = not items
	Screens.frame(gui, "ItemView").Visible = items
end

local function choose(who: Player?)
	target = who
	showView(who ~= nil)
	if who then
		ask(who.UserId, true)
		local avatar = Screens.image(gui, "TargetAvatar")
		avatar.Image = headshot(who.UserId)
		round(avatar)
		Screens.label(gui, "TargetName").Text = `Gift to {who.DisplayName}`
		Screens.scroller(gui, "GiftItems").CanvasPosition = Vector2.zero
	end
	local state = ctx.state()
	if state then
		Gift.render(state)
	end
end

local function buy(key: string)
	local who = target
	local gift = giftOf[key]
	local info = who and infos[who.UserId]
	if not who or not who.Parent or not gift then
		Screens.sound("ui_error")
		return
	end
	if info and info.owned[key] then
		ctx.toast(`{who.DisplayName} already has that pass`, "info")
		return
	end
	if info and info.check and info.check ~= "ok" and info.check ~= "pending" then
		ctx.toast(statusText(info, who), "info")
		return
	end
	local request = { key = gift.Key, userId = who.UserId, at = os.clock() }
	pending = request
	ctx.fire("StoreGiftTarget", who.UserId, gift.Key)
	task.delay(6, function()
		if pending == request then
			pending = nil
			ctx.toast("The gift did not go through. Try again.", "info")
		end
	end)
end

local function renderPick()
	local list = others()
	local keys: { string } = {}
	local byKey: { [string]: Player } = {}
	for _, other in list do
		local key = tostring(other.UserId)
		table.insert(keys, key)
		byKey[key] = other
		learnFriend(other)
		ask(other.UserId, false)
	end
	Screens.label(gui, "NoPlayers").Visible = #list == 0
	Screens.syncRows(playerRows, keys, function(row: GuiObject, key: string, _, isNew: boolean)
		local other = byKey[key]
		if isNew then
			local avatar = Screens.image(row, "Avatar")
			avatar.Image = headshot(other.UserId)
			round(avatar)
			Screens.label(row, "FriendText").Text = "FRIEND"
			Screens.button(row, "PickButton").Activated:Connect(function()
				local who = Players:GetPlayerByUserId(other.UserId)
				if who then
					choose(who)
				end
			end)
		end
		Screens.label(row, "DisplayName").Text = other.DisplayName
		Screens.label(row, "UserName").Text = `@{other.Name}`
		local friend = friends[other.UserId] == true
		local tag = Screens.frame(row, "FriendTag")
		tag.Visible = friend
		local owns = Screens.label(row, "OwnsLine")
		-- the owns line takes the friend tag's place when there is none
		owns.Position = UDim2.fromOffset(if friend then 192 else 100, owns.Position.Y.Offset)
		local info = infos[other.UserId]
		local total = #passKeys
		local full = info ~= nil and info.count >= total
		owns.Text = if not info
			then "Checking passes..."
			elseif full then "Has every pass"
			else `Owns {info.count} of {total} passes`
		local pick = Screens.button(row, "PickButton")
		Screens.setButtonState(
			pick,
			if full then "state" else "neutral",
			if full then "HAS ALL" else "GIFT"
		)
	end)
end

local function renderItems()
	local who = target
	if not who then
		return
	end
	local info = infos[who.UserId]
	Screens.label(gui, "TargetStatus").Text = statusText(info, who)
	local blocked = not who.Parent
		or (
			info ~= nil
			and (
				info.gone == true
				or (info.check ~= nil and info.check ~= "ok" and info.check ~= "pending")
			)
		)
	Screens.syncRows(itemRows, passKeys, function(row: GuiObject, key: string, _, isNew: boolean)
		local pass = MAPS.pass[key]
		if isNew then
			Screens.label(row, "ItemName").Text = StoreText.passName(key)
			Screens.label(row, "ItemDesc").Text = StoreText.passDesc(pass)
			Screens.label(row, "OwnedText").Text = "THEY OWN IT"
			local icon = StoreText.PASS_ICONS[key] or "IconStar"
			Screens.setIcon(
				Screens.image(row, "ItemIcon"),
				if Icons[icon .. "Big"] then icon .. "Big" else icon
			)
			local well = ITEM_WELL[key]
			local face = Screens.frame(row, "ItemWell")
			if well then
				Screens.tint(face, Color3.fromHex(well[1]))
			end
			Screens.button(row, "GiftBuy").Activated:Connect(function()
				buy(key)
			end)
		end
		local owned = info ~= nil and info.owned[key] == true
		Screens.frame(row, "OwnedTag").Visible = owned
		local button = Screens.button(row, "GiftBuy")
		local price = Screens.label(button, "GiftPrice")
		if owned then
			Screens.setButtonState(button, "state", "OWNED")
		elseif blocked then
			price.Text = Prices.text(giftOf[key])
			Screens.setButtonState(button, "cannot", nil, "IconRobux")
		else
			price.Text = Prices.text(giftOf[key])
			Screens.setButtonState(button, "afford", nil, "IconRobux")
		end
	end)
end

function Gift.render(_state: any)
	if target and not target.Parent then
		-- the receiver left: their card says so until the player goes back
		infos[target.UserId] = infos[target.UserId] or { owned = {}, count = 0 }
		infos[target.UserId].gone = true
	end
	if target then
		renderItems()
	else
		renderPick()
	end
end

function Gift.opened()
	-- fresh answers every time the screen opens: passes change, players come and go
	table.clear(asked)
	target = nil
	showView(false)
	Screens.scroller(gui, "PlayerRows").CanvasPosition = Vector2.zero
	-- (Studio test: TFAGiftSelf = "items" opens straight on your own pass list)
	if RunService:IsStudio() and player:GetAttribute("TFAGiftSelf") == "items" then
		task.defer(choose, player)
	end
end

function Gift.init(context: Types.Ctx)
	ctx = context
	gui = Screens.get("Gift")
	playerRows = Screens.rows(Screens.scroller(gui, "PlayerRows"), "GiftPlayerTemplate")
	itemRows = Screens.rows(Screens.scroller(gui, "GiftItems"), "GiftItemTemplate")
	for _, product in Config.Monetization.Products do
		if product.Kind == "gift" and product.Pass then
			giftOf[product.Pass] = product
		end
	end
	for _, pass in Config.Monetization.Passes do
		if giftOf[pass.Key] then
			table.insert(passKeys, pass.Key)
		end
	end
	Screens.label(gui, "NoPlayers").Text =
		"Nobody else is in this server yet. Invite a friend and gift them a pass!"
	Screens.button(gui, "BackButton").Activated:Connect(function()
		choose(nil)
	end)

	task.spawn(function()
		-- the server's answers about a receiver
		local info = Net.client("StoreGiftInfo")
		if info then
			info.OnClientEvent:Connect(function(userId: unknown, answer: unknown)
				if typeof(userId) ~= "number" or typeof(answer) ~= "table" then
					return
				end
				local a = answer :: any
				local owned: { [string]: boolean } = {}
				local count = 0
				for _, key in (if typeof(a.owned) == "table" then a.owned else {}) do
					if typeof(key) == "string" and giftOf[key] then
						owned[key] = true
						count += 1
					end
				end
				local was = infos[userId]
				infos[userId] = {
					owned = owned,
					count = count,
					-- a plain owned-passes answer keeps the price check already known
					check = if typeof(a.check) == "string"
						then a.check
						elseif was then was.check
						else nil,
					gone = a.gone == true,
				}
				local state = ctx.state()
				if state and Screens.isOpen("Gift") then
					Gift.render(state)
				end
			end)
		end
		-- the server's yes / no to a gift target: only a yes for the gift still waiting opens Roblox's dialog
		local remote = Net.client("StoreGiftTarget")
		if remote then
			remote.OnClientEvent:Connect(function(key: unknown, ok: unknown, userId: unknown)
				local request = pending
				if not request or request.key ~= key or request.userId ~= userId then
					return
				end
				pending = nil
				local gift = MAPS.product[request.key]
				if ok == true and gift and os.clock() - request.at < 10 then
					ctx.prompt(gift, false)
				end
			end)
		end
		-- a gift that went through: the receiver owns it now
		local purchased = Net.client("Purchased")
		if purchased then
			purchased.OnClientEvent:Connect(function(shown: unknown)
				local who = target
				if typeof(shown) == "table" and (shown :: any).kind == "gift" and who then
					ask(who.UserId, true)
				end
			end)
		end
	end)

	-- players coming and going while the screen is open
	local function refresh()
		local state = ctx.state()
		if state and Screens.isOpen("Gift") then
			Gift.render(state)
		end
	end
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function(gone: Player)
		infos[gone.UserId] = nil
		asked[gone.UserId] = nil
		task.defer(refresh)
	end)
end

return Gift
