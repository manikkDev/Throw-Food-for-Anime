--!strict
-- StoreService - everything bought with Robux.
--
-- The rules that protect players' money:
--   * a grant happens ONLY inside ProcessReceipt (or the pass-ownership check),
--     never because a client said it bought something. The "pass purchase
--     finished" signal is raised by the client, so it is a hint: nothing is
--     written to the save until Roblox confirms the player owns the pass
--   * every grant is idempotent: the PurchaseId is recorded in the profile and
--     a receipt seen before is acknowledged without granting again
--   * Roblox is told "granted" only after EVERY profile holding the grant has
--     been SAVED (the buyer's, and the receiver's for a gift); anything else
--     returns NotProcessedYet and Roblox retries
--   * summon scrolls are paid random items: PolicyService decides who may see
--     them, and the odds on screen are the same table the roll uses
--   * Managed Pricing (regional prices): what a player pays is Roblox's, and a
--     gift may go only to a player at the same or a LOWER price level
--     (GetUsersPriceLevelsAsync, asked fresh for every gift; unknown = no), so
--     nobody buys passes for others at a cheaper region's price. The server
--     answers every gift request; the client opens the dialog only on a yes.
--   * a gift is never lost and never charged for nothing (Core/Gifts): a receiver
--     who is not in this server gets it through their GIFT INBOX (its own data
--     store, opened on their next join, or at once in their server through
--     MessagingService); a receiver who already owns the pass, or a gift with no
--     receiver, turns into Lucky Throws worth what was paid

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Collection = require(ReplicatedStorage.Shared.Core.Collection)
local Gifts = require(ReplicatedStorage.Shared.Core.Gifts)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Pricing = require(ReplicatedStorage.Shared.Core.Pricing)
local Roll = require(ReplicatedStorage.Shared.Core.Roll)
local Guard = require(script.Parent.Parent.Logic.Guard)

local MAPS = Lookup.of(Config)
local GIFT_TOPIC = "TFAGiftInbox" -- MessagingService: "player <userId> has a gift waiting"
local NO_TARGET = { userId = 0, key = "", name = "", at = 0 }

local SUMMON_ODDS = {}
for _, hero in Config.PremiumCharacters do
	if hero.Source == "Summon" then
		table.insert(SUMMON_ODDS, hero)
	end
end

local StoreService = Knit.CreateService({
	Name = "StoreService",
	_owned = {} :: { [Player]: { [string]: boolean } },
	_restricted = {} :: { [Player]: boolean },
	_giftTarget = {} :: { [Player]: { userId: number, key: string, name: string } },
	-- each gift request's number: an answer that arrives after a newer request is dropped
	_giftSeq = {} :: { [Player]: number },
	-- receipts granted in memory whose save has not been confirmed yet
	_unsaved = {} :: { [Player]: { [string]: { also: Player? } } },
	-- players whose gift inbox is being opened right now
	_claiming = {} :: { [Player]: boolean },
	_inbox = nil :: any,
	_random = Random.new(),
})

function StoreService:KnitInit()
	self._giftRemote = Net.server("StoreGiftTarget")
	self._giftInfo = Net.server("StoreGiftInfo")
	self._purchased = Net.server("Purchased")
end

--- Celebrate a purchase on `player`'s screen (Ui/Celebrate). The receipt and pass paths call it;
--- the Studio TEST panel's pass toggle does too, so the moment can be seen without buying.
function StoreService:ShowPurchase(player: Player, shown: { [string]: any })
	self._purchased:FireClient(player, shown)
end

--- Does the player have pass `key`, bought or gifted?
function StoreService:Has(player: Player, key: string): boolean
	local owned = self._owned[player]
	if owned and owned[key] then
		return true
	end
	local profile = self._data:Get(player)
	return profile ~= nil and profile.grantedPasses[key] == true
end

--- Every pass key the player has, as a set.
function StoreService:Passes(player: Player): { [string]: boolean }
	local set = {}
	for _, pass in Config.Monetization.Passes do
		if self:Has(player, pass.Key) then
			set[pass.Key] = true
		end
	end
	return set
end

--- True when this player must not be shown or sold paid random items. Unknown
--- counts as restricted: that is what Roblox asks for when the check fails.
function StoreService:RandomItemsRestricted(player: Player): boolean
	return self._restricted[player] ~= false
end

-- Ask Roblox whether the player owns a pass. true / false, or nil when the
-- check itself failed (which must never be remembered as "not owned").
local function ownsPass(player: Player, passId: number): boolean?
	local ok, has = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)
	end)
	if not ok then
		return nil
	end
	return has == true
end

--- Things a pass gives once, when it is first seen on the profile. Call this
--- only for a pass Roblox has CONFIRMED (or a gift bought through a receipt).
function StoreService:ApplyPass(player: Player, key: string)
	local profile = self._data:Get(player)
	if not profile then
		return
	end
	if key == "Vip" and profile.bonusSlots == 0 then
		profile.bonusSlots = Config.Plot.VipBonusSlots
		profile.slots += Config.Plot.VipBonusSlots
	end
	self._plots:Refresh(player)
	self._state:MarkDirty(player)
end

--- Apply a product's effect. Errors are the caller's signal NOT to tell Roblox
--- the purchase was handled. Returns a second player whose profile also
--- changed (the receiver of a gift) and must be saved too. `spent` is the Robux
--- the receipt says were paid (regional prices differ from the config's).
function StoreService:GrantProduct(
	player: Player,
	product: any,
	spent: number?,
	receiptId: string?
): Player?
	local profile = self._data:Get(player)
	assert(profile, "no profile")
	local also: Player? = nil
	local kind = product.Kind
	-- what the buyer is shown (Ui/Celebrate): the facts; the client words them
	local shown: { [string]: any } = { kind = "product", key = product.Key }
	if kind == "lucky" then
		profile.luckyThrows += product.Amount
		shown.amount = product.Amount
		shown.total = profile.luckyThrows
	elseif kind == "serverluck" then
		shown.luck = self._events:AddLuckStep(player.DisplayName)
	elseif kind == "yen" then
		local amount = self._economy:MinutesOfIncome(player, product.Minutes)
		self._economy:Add(player, amount, "yenpack")
		shown.yen = amount
	elseif kind == "boostyen" then
		-- timed 2x Yen: added after any boost already running; stacks with the pass (Core/Income)
		local now = os.time()
		profile.doubleYenUntil = math.max(profile.doubleYenUntil, now) + product.Minutes * 60
		shown.seconds = profile.doubleYenUntil - now
	elseif kind == "boosttrain" then
		-- timed 2x Training: added after any boost already running; stacks with the pass (Core/Progress)
		local now = os.time()
		profile.doubleTrainUntil = math.max(profile.doubleTrainUntil, now) + product.Minutes * 60
		shown.seconds = profile.doubleTrainUntil - now
	elseif kind == "festival" then
		shown.seconds = self._events:BuyFestival(player.DisplayName, product.Minutes)
	elseif kind == "train" then
		shown.power = self._training:GrantMinutes(player, product.Minutes)
	elseif kind == "offline2x" then
		local claimed = self._economy:ClaimOffline(player, 2)
		if claimed == 0 then
			-- bought with nothing pending: still worth something
			claimed = self._economy:MinutesOfIncome(player, 30)
			self._economy:Add(player, claimed, "yenpack")
		end
		shown.yen = claimed
	elseif kind == "summon" then
		shown.heroes = {}
		for _ = 1, product.Amount do
			local hero = Roll.byPercent(SUMMON_ODDS, self._random:NextNumber())
			local grant = self._squad:GrantAndShow(player, hero.Id, nil, nil, "summon")
			table.insert(shown.heroes, self:_heroShown(hero.Id, grant))
		end
	elseif kind == "starter" then
		shown.heroes = {}
		if not profile.starterPack then
			profile.starterPack = true
			local grant = self._squad:GrantAndShow(player, product.Hero, nil, nil, "starter")
			table.insert(shown.heroes, self:_heroShown(product.Hero, grant))
		end
		profile.luckyThrows += Config.Rewards.StarterPackLuckyThrows
		local seconds = Config.Rewards.StarterPackDoubleYenMinutes * 60
		profile.doubleYenUntil = math.max(profile.doubleYenUntil, os.time()) + seconds
	elseif kind == "character" then
		local grant = self._squad:GrantAndShow(player, product.Hero, nil, nil, "store")
		shown.heroes = { self:_heroShown(product.Hero, grant) }
	elseif kind == "gift" then
		local passKey = product.Pass
		assert(MAPS.pass[passKey], `gift of unknown pass {passKey}`)
		-- who it is for: chosen in this server, or (a receipt retried after a rejoin or a crash) saved on the buyer
		local live = self._giftTarget[player]
		local saved = profile.giftTarget
		local targetId, targetName = 0, ""
		if live and live.key == product.Key then
			targetId, targetName = live.userId, live.name
		elseif saved.userId > 0 and saved.key == product.Key then
			targetId, targetName = saved.userId, saved.name
		end
		local worth = Gifts.compensation(Config, spent or product.Robux)
		local receiver = if targetId > 0 then Players:GetPlayerByUserId(targetId) else nil
		local theirs = if receiver then self._data:Get(receiver) else nil
		if targetId == 0 or targetId == player.UserId then
			-- nobody to give it to: the buyer keeps the pass, or its worth when they own it already
			if self:Has(player, passKey) then
				profile.luckyThrows += worth
				shown = {
					kind = "product",
					key = product.Key,
					amount = worth,
					total = profile.luckyThrows,
				}
				self._state:Toast(
					player,
					`Your gift had no friend to go to: +{worth} Lucky Throws`,
					"info"
				)
			else
				profile.grantedPasses[passKey] = true
				self:ApplyPass(player, passKey)
				shown = { kind = "pass", key = passKey }
				self._state:Toast(
					player,
					"Your gift had no friend to go to: the pass is yours",
					"info"
				)
			end
		elseif receiver and theirs then
			if self:Has(receiver, passKey) then
				-- they got it a moment ago (another gift, or bought it): the buyer gets its worth
				profile.luckyThrows += worth
				shown = {
					kind = "product",
					key = product.Key,
					amount = worth,
					total = profile.luckyThrows,
				}
				self._state:Toast(
					player,
					`{receiver.DisplayName} already had it: +{worth} Lucky Throws for you`,
					"info"
				)
			else
				theirs.grantedPasses[passKey] = true
				self:ApplyPass(receiver, passKey)
				also = receiver
				shown.kind = "gift"
				shown.key = passKey
				shown.to = receiver.DisplayName
				self._purchased:FireClient(
					receiver,
					{ kind = "giftReceived", key = passKey, from = player.DisplayName }
				)
			end
		else
			-- not in this server: their gift inbox, opened on their next join (or now, in their server). An
			-- error here returns NotProcessedYet and Roblox retries; the purchase id keeps it to one gift.
			local id = receiptId or HttpService:GenerateGUID(false)
			local sent = self:_sendGift(
				targetId,
				{ id = id, pass = passKey, from = player.DisplayName, at = os.time() }
			)
			assert(sent, "the gift inbox could not be written")
			shown.kind = "gift"
			shown.key = passKey
			shown.to = if targetName ~= "" then targetName else "your friend"
			shown.pending = true
			self._state:Toast(player, `Gift sent! {shown.to} gets it when they next join`, "good")
		end
		self._giftTarget[player] = nil
		profile.giftTarget = table.clone(NO_TARGET)
	else
		error(`unknown product kind {kind}`)
	end
	self._state:MarkDirty(player)
	self._plots:Refresh(player)
	self._telemetry:Custom(player, "Purchase", spent or product.Robux, product.Key)
	self._purchased:FireClient(player, shown)
	return also
end

-- one bought hero as the celebration shows it
function StoreService:_heroShown(id: string, grant: any): { [string]: any }
	local row = MAPS.character[id] or MAPS.premium[id]
	return {
		id = id,
		rarity = if row and row.Rarity then row.Rarity else "Premium",
		isNew = grant ~= nil and grant.isNew == true,
		action = if grant then grant.action else nil,
	}
end

-- Save what a receipt changed. True once it is on disk (or there is nothing
-- left to save for it).
function StoreService:_settle(player: Player, receiptId: string): boolean
	local pending = self._unsaved[player]
	local entry = pending and pending[receiptId]
	if not pending or not entry then
		return true
	end
	if not self._data:SaveNow(player) then
		return false
	end
	local also = entry.also
	if also and self._data:Get(also) and not self._data:SaveNow(also) then
		return false
	end
	pending[receiptId] = nil
	return true
end

function StoreService:_processReceipt(info: any): Enum.ProductPurchaseDecision
	local NOT_YET = Enum.ProductPurchaseDecision.NotProcessedYet
	local player = Players:GetPlayerByUserId(info.PlayerId)
	local profile = player and self._data:Get(player)
	if not player or not profile then
		return NOT_YET
	end
	local receiptId = tostring(info.PurchaseId)
	local GRANTED = Enum.ProductPurchaseDecision.PurchaseGranted
	if Collection.receiptSeen(profile.receipts, receiptId) then
		-- seen before: never grant twice, but if its save failed last time it
		-- is still only in memory, so it must be saved before saying "granted"
		return if self:_settle(player, receiptId) then GRANTED else NOT_YET
	end
	local product = MAPS.productById[info.ProductId]
	if not product then
		warn(`[StoreService] receipt for unknown product {info.ProductId}`)
		return NOT_YET
	end
	local spent = tonumber(info.CurrencySpent)
	local ok, result = pcall(function()
		return self:GrantProduct(player, product, spent, receiptId)
	end)
	if not ok then
		warn(`[StoreService] grant of {product.Key} failed for {player.Name}: {result}`)
		return NOT_YET
	end
	Collection.recordReceipt(profile.receipts, receiptId, Config.Server.ReceiptHistory)
	-- lifetime stats: what Roblox actually charged (CurrencySpent), and one more purchase; saved with the grant
	profile.stats.purchases += 1
	if spent and spent == spent and spent > 0 then
		profile.stats.robuxSpent += spent
	end
	local pending = self._unsaved[player] or {}
	self._unsaved[player] = pending
	pending[receiptId] = { also = result }
	-- the grant is in memory and marked, so a retry in this session will not
	-- double it; if the server dies before the save, Roblox retries and it is
	-- granted then
	return if self:_settle(player, receiptId) then GRANTED else NOT_YET
end

--- May `player` gift to `receiver` under regional prices? Asks Roblox for both price levels now
--- (YIELDS). (false, "unknown") when Roblox does not answer: a gift is never let through blind.
function StoreService:_giftAllowed(player: Player, receiver: Player): (boolean, string?)
	local ok, result = pcall(function()
		return MarketplaceService:GetUsersPriceLevelsAsync({ player.UserId, receiver.UserId })
	end)
	if not ok then
		warn(`[StoreService] price levels unavailable: {result}`)
		return false, "unknown"
	end
	return Pricing.canGift(Pricing.levels(result), player.UserId, receiver.UserId)
end

-- A pass Roblox confirmed: remember it and give what it gives once.
function StoreService:_confirmPass(player: Player, pass: any)
	local owned = self._owned[player]
	if not owned then
		return
	end
	owned[pass.Key] = true
	self:ApplyPass(player, pass.Key)
end

-- Keep asking about passes whose ownership check failed at join. Without this
-- one hiccup would leave a paying player without their pass until they rejoin.
function StoreService:_recheck(player: Player, failed: { any })
	for attempt = 1, 4 do
		task.wait(5 * attempt)
		if not self._owned[player] then
			return -- left
		end
		for i = #failed, 1, -1 do
			local has = ownsPass(player, failed[i].ProductId)
			if has ~= nil then
				if has then
					self:_confirmPass(player, failed[i])
				end
				table.remove(failed, i)
			end
		end
		if #failed == 0 then
			return
		end
	end
end

-- The purchase prompt closed saying "bought". The client raises that signal,
-- so confirm with Roblox before anything is saved. Roblox may keep answering
-- "not owned" for the rest of this server's life after a real purchase (it
-- remembers the answer it gave at join), so an unconfirmed purchase still
-- turns the pass on for THIS session only; nothing is written to the save,
-- and the next join's check is what makes it permanent.
function StoreService:_passBought(player: Player, pass: any)
	-- the buyer sees the celebration as soon as the prompt says "bought"; what is saved
	-- waits for Roblox to confirm it (below)
	self._purchased:FireClient(player, { kind = "pass", key = pass.Key })
	for attempt = 1, 3 do
		if ownsPass(player, pass.ProductId) == true then
			self:_confirmPass(player, pass)
			self._telemetry:Custom(player, "Purchase", pass.Robux, pass.Key)
			-- lifetime stats: a pass bought in the game, once Roblox confirmed it
			local profile = self._data:Get(player)
			if profile then
				profile.stats.passesBought += 1
			end
			return
		end
		task.wait(attempt * 2)
	end
	local owned = self._owned[player]
	if not owned then
		return
	end
	owned[pass.Key] = true
	self._plots:Refresh(player)
	self._state:MarkDirty(player)
	if pass.Key == "Vip" then
		self._state:Toast(player, "VIP is on! Your bonus slots unlock when you rejoin.", "good")
	end
	self._telemetry:Custom(player, "PurchaseUnconfirmed", pass.Robux, pass.Key)
end

-- Put a gift in player `userId`'s inbox (Core/Gifts). True once it is stored (or was already there: a
-- retried purchase). Their server, if they are online, is told to open it now.
function StoreService:_sendGift(userId: number, entry: Gifts.Entry): boolean
	local store = self._inbox
	if not store then
		return false
	end
	local ok, err = pcall(function()
		store:UpdateAsync("g_" .. tostring(userId), function(old: any): any
			local list, changed = Gifts.add(old, entry)
			if list == nil then
				error("the gift inbox is full")
			end
			return if changed then list else nil
		end)
	end)
	if not ok then
		warn(`[StoreService] gift inbox write failed for {userId}: {err}`)
		return false
	end
	task.spawn(function()
		pcall(function()
			MessagingService:PublishAsync(GIFT_TOPIC, { userId = userId })
		end)
	end)
	return true
end

-- Open `player`'s gift inbox: each new gift becomes theirs (or Lucky Throws worth it when they own the pass
-- already), the save is written, and only THEN are the opened gifts taken out of the inbox. Ids recorded on
-- the save keep a gift from being opened twice if taking them out fails.
function StoreService:_claimGifts(player: Player)
	local store = self._inbox
	if not store or self._claiming[player] then
		return
	end
	self._claiming[player] = true
	local key = "g_" .. tostring(player.UserId)
	local ok, list = pcall(function()
		return store:GetAsync(key)
	end)
	local profile = self._data:Get(player)
	if not ok or type(list) ~= "table" or #list == 0 or not profile or not player.Parent then
		self._claiming[player] = nil
		return
	end
	local opened: { string } = {}
	local fresh = 0
	for _, item in list do
		local gift = Gifts.valid(item)
		if gift then
			table.insert(opened, gift.id)
			local pass = MAPS.pass[gift.pass]
			if pass and not Collection.receiptSeen(profile.giftsClaimed, gift.id) then
				Collection.recordReceipt(
					profile.giftsClaimed,
					gift.id,
					Config.Server.ReceiptHistory
				)
				fresh += 1
				if self:Has(player, gift.pass) then
					local worth = Gifts.compensation(Config, pass.Robux)
					profile.luckyThrows += worth
					self._state:Toast(
						player,
						`{gift.from} sent you a pass you have: +{worth} Lucky Throws`,
						"good"
					)
				else
					profile.grantedPasses[gift.pass] = true
					self:ApplyPass(player, gift.pass)
					self._purchased:FireClient(
						player,
						{ kind = "giftReceived", key = gift.pass, from = gift.from }
					)
				end
			end
		end
	end
	if fresh > 0 then
		self._state:MarkDirty(player)
		self._plots:Refresh(player)
		if not self._data:SaveNow(player) then
			-- not on disk yet: the inbox keeps them, and the ids on the save stop a second opening
			self._claiming[player] = nil
			return
		end
	end
	pcall(function()
		store:UpdateAsync(key, function(old: any): any
			return Gifts.remove(old, opened)
		end)
	end)
	self._claiming[player] = nil
end

function StoreService:KnitStart()
	self._data = Knit.GetService("DataService")
	self._state = Knit.GetService("StateService")
	self._plots = Knit.GetService("PlotService")
	self._economy = Knit.GetService("EconomyService")
	self._squad = Knit.GetService("SquadService")
	self._training = Knit.GetService("TrainingService")
	self._events = Knit.GetService("EventService")
	self._telemetry = Knit.GetService("TelemetryService")

	-- This handler YIELDS on purpose: later lifecycle handlers (offline pay,
	-- the first snapshot) must see pass ownership.
	self._data:OnLoaded(function(player: Player, profile: any)
		local owned = {}
		local failed = {}
		self._owned[player] = owned
		for _, pass in Config.Monetization.Passes do
			if pass.ProductId ~= 0 then
				local has = ownsPass(player, pass.ProductId)
				owned[pass.Key] = has == true
				if has == nil then
					table.insert(failed, pass)
				end
			end
		end
		if #failed > 0 then
			task.spawn(function()
				self:_recheck(player, failed)
			end)
		end
		local ok, policy = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		self._restricted[player] = not ok or policy.ArePaidRandomItemsRestricted == true
		if self:Has(player, "Vip") and profile.bonusSlots == 0 then
			profile.bonusSlots = Config.Plot.VipBonusSlots
			profile.slots += Config.Plot.VipBonusSlots
		end
	end)
	-- the gift inbox (Core/Gifts): its own store, so a gift can wait for a player who is not here
	pcall(function()
		self._inbox = DataStoreService:GetDataStore(
			if RunService:IsStudio() then Config.Server.GiftStoreStudio else Config.Server.GiftStore
		)
	end)
	self._data:OnReady(function(player: Player)
		task.spawn(function()
			self:_claimGifts(player)
		end)
	end)
	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(GIFT_TOPIC, function(message: any)
				local data = message.Data
				local userId = if type(data) == "table" then data.userId else nil
				local player = if type(userId) == "number"
					then Players:GetPlayerByUserId(userId)
					else nil
				if player and self._data:Get(player) then
					self:_claimGifts(player)
				end
			end)
		end)
	end)

	self._data:OnReleasing(function(player: Player)
		self._claiming[player] = nil
		self._owned[player] = nil
		self._restricted[player] = nil
		self._giftTarget[player] = nil
		self._giftSeq[player] = nil
		self._unsaved[player] = nil
	end)
	-- a gift target can be chosen before the profile loads; a player who never
	-- gets one is never "released"
	Players.PlayerRemoving:Connect(function(player: Player)
		self._giftTarget[player] = nil
		self._giftSeq[player] = nil
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			local pass = MAPS.passById[passId]
			if purchased and pass and self._owned[player] and not self:Has(player, pass.Key) then
				task.spawn(function()
					self:_passBought(player, pass)
				end)
			end
		end
	)

	MarketplaceService.ProcessReceipt = function(info: any): Enum.ProductPurchaseDecision
		local ok, decision = pcall(function()
			return self:_processReceipt(info)
		end)
		if not ok then
			warn(`[StoreService] ProcessReceipt errored: {decision}`)
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		return decision
	end

	self._giftRemote.OnServerEvent:Connect(function(player: Player, userId: unknown, key: unknown)
		if not Guard.allow(player, "StoreGiftTarget", 2, 4) then
			return
		end
		if not Guard.integer(userId, 1, 2 ^ 53) or not Guard.text(key, 40) then
			return
		end
		-- every request replaces the last: a refused or older target never stays behind
		self._giftTarget[player] = nil
		local seq = (self._giftSeq[player] or 0) + 1
		self._giftSeq[player] = seq
		local function answer(yes: boolean)
			self._giftRemote:FireClient(player, key, yes, userId)
		end
		local product = MAPS.product[key :: string]
		local receiver = Players:GetPlayerByUserId(userId :: number)
		if not product or product.Kind ~= "gift" or not receiver or receiver == player then
			answer(false)
			return
		end
		if self:Has(receiver, product.Pass) then
			self._state:Toast(player, `{receiver.DisplayName} already has that pass`, "info")
			answer(false)
			return
		end
		local allowed, why = self:_giftAllowed(player, receiver)
		-- Roblox took a moment to answer: a newer request, or either player leaving, wins
		if self._giftSeq[player] ~= seq or not player.Parent or not receiver.Parent then
			return
		end
		if not allowed then
			self._state:Toast(
				player,
				if why == "region"
					then `Can't gift {receiver.DisplayName}: prices differ`
					else "Gifts can't be checked now. Try again soon.",
				"info"
			)
			answer(false)
			return
		end
		self._giftTarget[player] =
			{ userId = userId :: number, key = key :: string, name = receiver.DisplayName }
		-- kept on the buyer's save too: Roblox may deliver the receipt after a rejoin or a crash
		local buyerProfile = self._data:Get(player)
		if buyerProfile then
			buyerProfile.giftTarget = {
				userId = userId :: number,
				key = key :: string,
				name = receiver.DisplayName,
				at = os.time(),
			}
			task.spawn(function()
				self._data:SaveNow(player)
			end)
		end
		answer(true)
	end)

	-- (plan 21) the Gift screen asks about one receiver: which passes they already have (a pass they own
	-- cannot be gifted to them) and, when `check` is set, whether a gift may go to them at all (price levels,
	-- asked fresh). Answers (userId, info); grants nothing: the purchase still goes through StoreGiftTarget
	-- and ProcessReceipt, which check everything again.
	self._giftInfo.OnServerEvent:Connect(function(player: Player, userId: unknown, check: unknown)
		if not Guard.allow(player, "StoreGiftInfo", 3, 8) then
			return
		end
		if not Guard.integer(userId, 1, 2 ^ 53) then
			return
		end
		local receiver = Players:GetPlayerByUserId(userId :: number)
		if not receiver or receiver == player or not self._data:Get(receiver) then
			self._giftInfo:FireClient(player, userId, { gone = true })
			return
		end
		local owned: { string } = {}
		for _, pass in Config.Monetization.Passes do
			if self:Has(receiver, pass.Key) then
				table.insert(owned, pass.Key)
			end
		end
		if check ~= true then
			self._giftInfo:FireClient(player, userId, { owned = owned })
			return
		end
		self._giftInfo:FireClient(player, userId, { owned = owned, check = "pending" })
		local allowed, why = self:_giftAllowed(player, receiver)
		if not player.Parent then
			return
		end
		self._giftInfo:FireClient(player, userId, {
			owned = owned,
			check = if allowed then "ok" else (why or "unknown"),
			gone = not receiver.Parent,
		})
	end)
end

return StoreService
