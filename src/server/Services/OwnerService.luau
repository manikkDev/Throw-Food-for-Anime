--!strict
-- OwnerService - the owner's admin panel (plan 22, design/plan/22-owner-admin-panel.md).
--
-- ONE remote in (OwnerAction: action, targetUserId?, arg?) and one out (OwnerReply: a table with a `kind`). Every
-- call is checked here: the owner ALONE (Core/Owner: RealSwertz's user id), in a live server and in Studio alike
-- (owner, 2026-11-29: "only accessible by me ... not for any other developers too"). Nothing the client shows
-- decides anything.
--
-- Gives and nerfs go through the services the game itself uses, so snapshots, saves and leaderboards follow.
-- Restrictions are timed player attributes, never saved (a rejoin clears them, so a mistake cannot stick):
--   TFALockTrain   until (unix s): training earns no Power (TrainingService refuses to start)
--   TFALockThrow   until: throws are refused (ThrowService)
--   TFAFrozen      until: the character cannot walk or jump (held here, given back when it ends)
-- Every action lands in the audit log (this server's last LOG_MAX lines, the panel's LOGS section, the output).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local TextService = game:GetService("TextService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Lookup = require(ReplicatedStorage.Shared.Core.Lookup)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Owner = require(ReplicatedStorage.Shared.Core.Owner)
local Guard = require(script.Parent.Parent.Logic.Guard)

local MAPS = Lookup.of(Config)
local STUDIO = RunService:IsStudio()
local LOG_MAX = 200
local MAX_AMOUNT = 1e300 -- far past anything the game shows, short of inf
local LOCKS = { "TFALockTrain", "TFALockThrow", "TFAFrozen" }
local BAN_MAX = 60 * 60 * 24 * 365

local OwnerService = Knit.CreateService({
	Name = "OwnerService",
	_log = {} :: { { t: number, by: string, action: string, target: string, ok: boolean, note: string } },
	_joined = {} :: { [Player]: number },
	_held = {} :: { [Player]: { walk: number, jump: number, jumpPower: number } },
	_started = os.time(),
})

local function isOwner(player: Player): boolean
	return Owner.is(player.UserId)
end

--- May `player` use the panel? The owner only (Core/Owner), Studio or not.
function OwnerService:Allowed(player: Player): boolean
	return isOwner(player)
end

function OwnerService:KnitInit()
	self._action = Net.server("OwnerAction")
	self._reply = Net.server("OwnerReply")
end

-- ---------------------------------------------------------------- log

function OwnerService:_write(by: Player, action: string, target: string, ok: boolean, note: string)
	table.insert(
		self._log,
		1,
		{ t = os.time(), by = by.Name, action = action, target = target, ok = ok, note = note }
	)
	while #self._log > LOG_MAX do
		table.remove(self._log)
	end
	print(
		`[OwnerService] {by.Name}: {action} -> {target} ({if ok then "ok" else "refused"}) {note}`
	)
end

-- ---------------------------------------------------------------- views

local function untilOf(player: Player, key: string): number
	local value = player:GetAttribute(key)
	return if typeof(value) == "number" then value else 0
end

function OwnerService:_playerView(player: Player): { [string]: any }
	local profile = self._data:Get(player)
	local now = os.time()
	local locks = {}
	for _, key in LOCKS do
		local left = untilOf(player, key) - now
		if left > 0 then
			locks[key] = left
		end
	end
	local view: { [string]: any } = {
		userId = player.UserId,
		name = player.Name,
		display = player.DisplayName,
		accountAge = player.AccountAge,
		seconds = now - (self._joined[player] or now),
		owner = isOwner(player),
		locks = locks,
		training = self._training:IsTraining(player),
		onSpot = self._throw:OnPad(player),
		loaded = profile ~= nil,
	}
	if profile then
		local heroes = 0
		for _ in profile.heroes do
			heroes += 1
		end
		local passes = {}
		for key, has in self._store:Passes(player) do
			if has then
				table.insert(passes, key)
			end
		end
		table.sort(passes)
		view.yen = profile.yen
		view.power = profile.power
		view.rebirth = profile.rebirth
		view.bestZone = profile.bestZone or 1
		view.heroes = heroes
		view.luckyThrows = profile.luckyThrows
		view.passes = passes
		view.slots = profile.slots
		view.gear = profile.gear
	end
	return view
end

function OwnerService:_send(to: Player, what: { [string]: any })
	if to.Parent then
		self._reply:FireClient(to, what)
	end
end

function OwnerService:_refresh(to: Player)
	local list = {}
	for _, player in Players:GetPlayers() do
		table.insert(list, self:_playerView(player))
	end
	self:_send(to, { kind = "players", players = list })
	self:_send(to, {
		kind = "server",
		uptime = os.time() - self._started,
		count = #Players:GetPlayers(),
		max = Config.Server.MaxPlayers,
		luck = self._events:ServerLuck(),
		festival = self._events:FestivalActive(),
		version = game.PlaceVersion,
		job = if game.JobId ~= "" then string.sub(game.JobId, 1, 8) else "studio",
		studio = STUDIO,
	})
	self:_send(to, { kind = "log", log = self._log })
end

-- ---------------------------------------------------------------- characters

local function rootOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if root and root:IsA("BasePart") then root else nil, humanoid
end

-- off the throw spot and out of training: a held character can be moved
function OwnerService:_release(player: Player)
	if self._throw:OnPad(player) then
		self._throw:SetPad(player, false)
	end
	self._training:Stop(player)
end

function OwnerService:_moveTo(player: Player, at: CFrame): boolean
	self:_release(player)
	local root = rootOf(player)
	if not root or root.Anchored then
		return false
	end
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = at
	return true
end

-- the freeze: WalkSpeed / jump held at 0 while TFAFrozen runs, given back once (never over the throw spot's or
-- training's own hold, which keep theirs)
function OwnerService:_holdFrozen(player: Player)
	local _, humanoid = rootOf(player)
	if not humanoid then
		return
	end
	if not self._held[player] then
		self._held[player] = {
			walk = if humanoid.WalkSpeed > 0
				then humanoid.WalkSpeed
				else StarterPlayer.CharacterWalkSpeed,
			jump = if humanoid.JumpHeight > 0
				then humanoid.JumpHeight
				else StarterPlayer.CharacterJumpHeight,
			jumpPower = if humanoid.JumpPower > 0
				then humanoid.JumpPower
				else StarterPlayer.CharacterJumpPower,
		}
	end
	humanoid.WalkSpeed = 0
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
end

function OwnerService:_thaw(player: Player)
	local saved = self._held[player]
	self._held[player] = nil
	local _, humanoid = rootOf(player)
	if
		saved
		and humanoid
		and not self._throw:OnPad(player)
		and not self._training:IsTraining(player)
	then
		humanoid.WalkSpeed = saved.walk
		humanoid.JumpHeight = saved.jump
		humanoid.JumpPower = saved.jumpPower
	end
end

-- once a second: hold the frozen, end the locks whose time is up
function OwnerService:_tickLocks()
	local now = os.time()
	for _, player in Players:GetPlayers() do
		for _, key in LOCKS do
			local ends = untilOf(player, key)
			if ends > 0 and ends <= now then
				player:SetAttribute(key, nil)
				if key == "TFAFrozen" then
					self:_thaw(player)
				end
				self._state:Toast(player, "A restriction on you has ended", "info")
			end
		end
		if untilOf(player, "TFAFrozen") > now then
			self:_holdFrozen(player)
		end
	end
end

-- ---------------------------------------------------------------- amounts

local function amountOf(arg: any): number?
	if Guard.number(arg) and arg > 0 and arg <= MAX_AMOUNT then
		return arg
	end
	return nil
end

local function minutesOf(arg: any): number?
	if Guard.number(arg) and arg >= 0.5 and arg <= 24 * 60 then
		return arg
	end
	return nil
end

local function filtered(text: string, from: Player): string?
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, from.UserId):GetNonChatStringForBroadcastAsync()
	end)
	return if ok then result else nil
end

-- a random hero of `rarity` (catchable lineup)
local function heroOf(rarity: string): string?
	local pool = {}
	for _, row in Config.Characters do
		if row.Rarity == rarity then
			table.insert(pool, row.Id)
		end
	end
	return if #pool > 0 then pool[math.random(1, #pool)] else nil
end

-- ---------------------------------------------------------------- actions on a target

-- Returns (ok, note). `owner` is the panel's user, `target` the player chosen.
function OwnerService:_onTarget(
	owner: Player,
	target: Player,
	action: string,
	arg: any
): (boolean, string)
	local profile = self._data:Get(target)
	local needsProfile = action ~= "kick"
		and action ~= "ban"
		and action ~= "goto"
		and action ~= "bring"
	if needsProfile and not profile then
		return false, "their save has not loaded yet"
	end
	local p: any = profile
	if action == "giveYen" then
		local n = amountOf(arg)
		if not n then
			return false, "bad amount"
		end
		self._economy:Add(target, n, "owner")
		self._state:Toast(target, `The owner gave you {self:_short(n)} Yen!`, "good")
		return true, self:_short(n)
	elseif action == "givePower" then
		local n = amountOf(arg)
		if not n then
			return false, "bad amount"
		end
		self._training:AddPower(target, n)
		self._state:Toast(target, `The owner gave you {self:_short(n)} Power!`, "good")
		return true, self:_short(n)
	elseif action == "giveThrows" then
		if not Guard.integer(arg, 1, 1000) then
			return false, "bad amount"
		end
		p.luckyThrows += arg
		self._state:Toast(target, `The owner gave you {arg} Lucky Throws!`, "good")
		return true, tostring(arg)
	elseif action == "giveHero" then
		if typeof(arg) ~= "table" then
			return false, "bad hero"
		end
		local id = if typeof(arg.id) == "string"
				and (MAPS.character[arg.id] or MAPS.premium[arg.id])
			then arg.id
			elseif typeof(arg.rarity) == "string" and Config.Rarities[arg.rarity] then heroOf(
				arg.rarity
			)
			else nil
		if not id then
			return false, "no such hero"
		end
		local mut = if typeof(arg.mut) == "string" and MAPS.mutation[arg.mut] then arg.mut else nil
		local size = if typeof(arg.size) == "string" and MAPS.size[arg.size] then arg.size else nil
		local grant = self._squad:GrantAndShow(target, id, mut, size, "owner")
		if not grant then
			return false, "their backpack is full"
		end
		local row = MAPS.character[id] or MAPS.premium[id]
		return true,
			`{row and row.Name or id}{if mut then " " .. mut else ""}{if size
				then " " .. size
				else ""}`
	elseif action == "reachZone" then
		if not Guard.integer(arg, 1, #Config.Zones) then
			return false, "bad zone"
		end
		local zone = Config.Zones[arg]
		if (zone.RebirthReq or 0) > p.rebirth then
			return false, `zone {arg} needs rebirth {zone.RebirthReq}`
		end
		self._training:AddPower(target, math.max(0, zone.PowerReq * 1.01 - p.power))
		return true, `zone {arg}`
	elseif action == "rebirthReady" or action == "rebirthNow" then
		local tier = Config.Rebirth.Tiers[p.rebirth + 1]
		if not tier then
			return false, "already at the last rebirth"
		end
		self._training:AddPower(target, math.max(0, tier.PowerReq - p.power))
		self._economy:Add(target, math.max(0, tier.YenCost - p.yen), "owner")
		if action == "rebirthNow" then
			Knit.GetService("ProgressService"):Rebirth(target)
		end
		return true, `rebirth {p.rebirth + (if action == "rebirthNow" then 0 else 1)}`
	elseif action == "allFoods" then
		for _, food in Config.Foods do
			p.foods[food.Id] = true
		end
		return true, ""
	elseif action == "addSlot" then
		if p.slots >= Config.Plot.MaxSlots then
			return false, "all slots open"
		end
		p.slots += 1
		self._plots:Refresh(target)
		return true, `{p.slots} slots`
	elseif action == "resetDaily" then
		p.daily.day = 0
		p.gifts = { day = 0, claimed = {} }
		return true, ""
	elseif action == "togglePass" then
		if typeof(arg) ~= "string" or not MAPS.pass[arg] then
			return false, "no such pass"
		end
		if p.grantedPasses[arg] then
			p.grantedPasses[arg] = nil
			self._plots:Refresh(target)
			return true, `{arg} taken back (a bought pass stays)`
		end
		p.grantedPasses[arg] = true
		self._store:ApplyPass(target, arg)
		self._store:ShowPurchase(target, { kind = "giftReceived", key = arg, from = "The owner" })
		self._plots:Refresh(target)
		return true, `{arg} granted`
	elseif action == "takeYen" or action == "takePower" then
		local field = if action == "takeYen" then "yen" else "power"
		local have = p[field]
		local amount: number? = nil
		if typeof(arg) == "table" and Guard.number(arg.pct) and arg.pct > 0 and arg.pct <= 100 then
			amount = have * arg.pct / 100
		else
			amount = amountOf(arg)
		end
		if not amount then
			return false, "bad amount"
		end
		local taken = math.min(have, amount)
		p[field] = have - taken
		self._state:Tick(target)
		return true, `{self:_short(taken)} {field}`
	elseif action == "lockTrain" or action == "lockThrow" or action == "freeze" then
		local minutes = minutesOf(arg)
		if not minutes then
			return false, "bad time"
		end
		local key = if action == "lockTrain"
			then "TFALockTrain"
			elseif action == "lockThrow" then "TFALockThrow"
			else "TFAFrozen"
		target:SetAttribute(key, os.time() + math.floor(minutes * 60))
		if action == "lockTrain" then
			self._training:Stop(target)
		elseif action == "lockThrow" and self._throw:OnPad(target) then
			self._throw:SetPad(target, false)
		elseif action == "freeze" then
			self:_holdFrozen(target)
		end
		return true, `{minutes} min`
	elseif action == "unlockAll" then
		for _, key in LOCKS do
			target:SetAttribute(key, nil)
		end
		self:_thaw(target)
		self._state:Toast(target, "Your restrictions were lifted", "good")
		return true, ""
	elseif action == "clearCarry" then
		self._plots:ClearCarry(target)
		return true, ""
	elseif action == "sendBase" then
		local index = self._plots:IndexOf(target)
		if not index then
			return false, "they have no base"
		end
		self._throw:SendToBase(target, index)
		return true, `base {index}`
	elseif action == "bring" or action == "goto" then
		local mine = rootOf(owner)
		local theirs = rootOf(target)
		if not mine or not theirs then
			return false, "no character"
		end
		if action == "bring" then
			local at = mine.CFrame * CFrame.new(0, 0, -5)
			return self:_moveTo(target, CFrame.lookAt(at.Position, mine.Position)), ""
		end
		local at = theirs.CFrame * CFrame.new(0, 0, -5)
		return self:_moveTo(owner, CFrame.lookAt(at.Position, theirs.Position)), ""
	elseif action == "kick" then
		if isOwner(target) then
			return false, "the owner cannot be kicked or banned"
		end
		local reason = if Guard.text(arg, 200) and #arg > 0
			then arg
			else "Removed by the game's owner"
		target:Kick(reason)
		return true, reason
	elseif action == "ban" then
		if isOwner(target) then
			return false, "the owner cannot be kicked or banned"
		end
		if typeof(arg) ~= "table" or not Guard.number(arg.seconds) then
			return false, "bad ban"
		end
		local seconds = if arg.seconds < 0
			then -1
			else math.clamp(math.floor(arg.seconds), 60, BAN_MAX)
		local reason = if Guard.text(arg.reason, 200) and #arg.reason > 0
			then arg.reason
			else "Banned by the game's owner"
		local ok, err = pcall(function()
			Players:BanAsync({
				UserIds = { target.UserId },
				ApplyToUniverse = true,
				Duration = seconds,
				DisplayReason = reason,
				PrivateReason = `owner panel, by {owner.Name}`,
				ExcludeAltAccounts = false,
			})
		end)
		if not ok then
			return false, tostring(err)
		end
		return true, `{if seconds < 0 then "forever" else self:_short(seconds) .. " s"}: {reason}`
	end
	return false, "unknown action"
end

function OwnerService:_short(n: number): string
	return Format.short(n)
end

-- ---------------------------------------------------------------- actions without a target

function OwnerService:_global(owner: Player, action: string, arg: any): (boolean, string)
	if action == "festival" then
		local minutes = if Guard.integer(arg, 1, 180) then arg else 5
		self._events:ForceFestival(minutes)
		return true, `{minutes} min`
	elseif action == "serverLuck" then
		return true, `x{self._events:AddLuckStep(owner.DisplayName)}`
	elseif action == "throwsAll" then
		local amount = if Guard.integer(arg, 1, 100) then arg else 3
		for other, profile in self._data:All() do
			profile.luckyThrows += amount
			self._state:MarkDirty(other)
			self._state:Toast(other, `Everyone got {amount} Lucky Throws!`, "good")
		end
		return true, tostring(amount)
	elseif action == "yenAll" then
		local n = amountOf(arg)
		if not n then
			return false, "bad amount"
		end
		for other in self._data:All() do
			self._economy:Add(other, n, "owner")
			self._state:Toast(other, `The owner gave everyone {self:_short(n)} Yen!`, "good")
		end
		return true, self:_short(n)
	elseif action == "say" then
		if not Guard.text(arg, 120) or #arg == 0 then
			return false, "empty message"
		end
		local text = filtered(arg, owner)
		if not text then
			return false, "the text filter did not answer"
		end
		self._events:Announce("say", { text = text })
		return true, text
	elseif action == "tpZone" then
		-- the owner to zone `arg`'s gate in the lane (streamed in first: the lane is 6,120 studs long)
		if not Guard.integer(arg, 1, #Config.Zones) then
			return false, "bad zone"
		end
		local z = Config.World.LaneStartZ + 40
		for i = 1, (arg :: number) - 1 do
			z += Config.Zones[i].LengthStuds
		end
		local at = Vector3.new(0, Config.World.LaneY + 6, z)
		pcall(function()
			owner:RequestStreamAroundAsync(at)
		end)
		return self:_moveTo(owner, CFrame.lookAt(at, at + Vector3.zAxis)), `zone {arg}`
	elseif action == "unban" then
		if not Guard.integer(arg, 1, 2 ^ 53) then
			return false, "bad user id"
		end
		local ok, err = pcall(function()
			Players:UnbanAsync({ UserIds = { arg }, ApplyToUniverse = true })
		end)
		return ok, if ok then tostring(arg) else tostring(err)
	end
	return false, "unknown action"
end

local GLOBAL: { [string]: boolean } = {
	festival = true,
	serverLuck = true,
	throwsAll = true,
	yenAll = true,
	say = true,
	unban = true,
}

function OwnerService:_handle(owner: Player, action: unknown, targetId: unknown, arg: unknown)
	if typeof(action) ~= "string" or #action > 32 then
		return
	end
	if action == "refresh" then
		self:_refresh(owner)
		return
	end
	local ok, note, targetName = false, "", "server"
	local success, err = pcall(function()
		if GLOBAL[action] then
			ok, note = self:_global(owner, action, arg)
		else
			local target = if Guard.integer(targetId, 1, 2 ^ 53)
				then Players:GetPlayerByUserId(targetId :: number)
				else nil
			if not target then
				ok, note = false, "that player is not in this server"
			else
				targetName = target.Name
				ok, note = self:_onTarget(owner, target, action, arg)
				if ok and target.Parent then
					self._state:MarkDirty(target)
				end
			end
		end
	end)
	if not success then
		ok, note = false, `error: {err}`
	end
	self:_write(owner, action, targetName, ok, note)
	self:_send(
		owner,
		{ kind = "result", action = action, ok = ok, note = note, target = targetName }
	)
	self:_refresh(owner)
end

function OwnerService:KnitStart()
	self._data = Knit.GetService("DataService")
	self._state = Knit.GetService("StateService")
	self._events = Knit.GetService("EventService")
	self._economy = Knit.GetService("EconomyService")
	self._training = Knit.GetService("TrainingService")
	self._throw = Knit.GetService("ThrowService")
	self._squad = Knit.GetService("SquadService")
	self._store = Knit.GetService("StoreService")
	self._plots = Knit.GetService("PlotService")

	self._action.OnServerEvent:Connect(
		function(player: Player, action: unknown, targetId: unknown, arg: unknown)
			-- (a refused caller is not told why, nor logged with the owner's lines)
			if not self:Allowed(player) or not Guard.allow(player, "OwnerAction", 4, 8) then
				return
			end
			self:_handle(player, action, targetId, arg)
		end
	)

	local function joined(player: Player)
		self._joined[player] = os.time()
		player.CharacterAdded:Connect(function()
			self._held[player] = nil
			-- a freeze outlives a respawn
			task.defer(function()
				if untilOf(player, "TFAFrozen") > os.time() then
					self:_holdFrozen(player)
				end
			end)
		end)
	end
	Players.PlayerAdded:Connect(joined)
	for _, player in Players:GetPlayers() do
		joined(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		self._joined[player] = nil
		self._held[player] = nil
		-- the owner sees the server change
		for _, other in Players:GetPlayers() do
			if other ~= player and self:Allowed(other) then
				task.defer(function()
					self:_refresh(other)
				end)
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(self._tickLocks, self)
			if not ok then
				warn(`[OwnerService] lock tick failed inert: {err}`)
			end
		end
	end)
end

return OwnerService
