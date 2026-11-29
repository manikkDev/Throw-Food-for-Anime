--!strict
-- Gifts - the rules of a gifted game pass that cannot be handed over at once. Pure.
--
-- A gift bought for a player who is not in the buyer's server (they left, or are in another server) goes to
-- that player's GIFT INBOX: a list in its own data store, read when they next join. Every entry carries the
-- purchase's id, so a retried purchase never sends the same gift twice, and the receiver's save records the
-- ids it has claimed, so a gift is never opened twice either.
--
-- Nobody pays for nothing: a gift whose receiver already owns the pass, or a gift with no receiver at all, is
-- turned into Lucky Throws worth what was paid (`compensation`).

local Gifts = {}

Gifts.MAX_INBOX = 200 -- far more than a player will ever have waiting

export type Entry = { id: string, pass: string, from: string, at: number }

--- A readable entry, or nil (an inbox can hold anything an older server wrote).
function Gifts.valid(entry: any): Entry?
	if
		type(entry) == "table"
		and type(entry.id) == "string"
		and #entry.id > 0
		and type(entry.pass) == "string"
		and type(entry.from) == "string"
		and type(entry.at) == "number"
	then
		return entry :: Entry
	end
	return nil
end

--- `list` with `entry` added once (an id already there is not added again). Returns the new list and whether
--- it changed; a full inbox refuses (nil), so the purchase is retried rather than a gift dropped.
function Gifts.add(list: any, entry: Entry): ({ Entry }?, boolean)
	local out: { Entry } = {}
	if type(list) == "table" then
		for _, item in list do
			local ok = Gifts.valid(item)
			if ok then
				if ok.id == entry.id then
					return list, false
				end
				table.insert(out, ok)
			end
		end
	end
	if #out >= Gifts.MAX_INBOX then
		return nil, false
	end
	table.insert(out, entry)
	return out, true
end

--- `list` without the entries whose id is in `ids` (claimed ones).
function Gifts.remove(list: any, ids: { string }): { Entry }
	local gone: { [string]: boolean } = {}
	for _, id in ids do
		gone[id] = true
	end
	local out: { Entry } = {}
	if type(list) == "table" then
		for _, item in list do
			local ok = Gifts.valid(item)
			if ok and not gone[ok.id] then
				table.insert(out, ok)
			end
		end
	end
	return out
end

--- Lucky Throws worth `robux` at the price of a single Lucky Throw (at least one).
function Gifts.compensation(cfg: any, robux: number): number
	local each = 0
	for _, product in cfg.Monetization.Products do
		if product.Kind == "lucky" and product.Amount == 1 then
			each = product.Robux
			break
		end
	end
	if each <= 0 or robux ~= robux or robux <= 0 then
		return 1
	end
	return math.max(1, math.floor(robux / each + 0.5))
end

return Gifts
