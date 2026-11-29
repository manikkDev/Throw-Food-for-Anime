--!strict
-- Pricing - the pure rules for Robux prices under Roblox's Managed Pricing (regional pricing +
-- price optimization, plan: the owner's go-ahead 2026-11-29).
--
-- What each player PAYS is Roblox's, never the config's: a regional price (30% to 100% of the
-- default), a price-test price, a Roblox Plus discount. The client reads it from
-- MarketplaceService:GetProductInfoAsync (PriceInRobux: the number the purchase dialog charges)
-- and shows only that (Ui/Prices). config.Monetization's Robux is the DEFAULT price.
--
-- Gifts are the one way value moves between players, so they follow Roblox's rule: a player may
-- gift only to someone at the same or a LOWER price level (GetUsersPriceLevelsAsync, 1..1000,
-- 1000 = the full price). Otherwise a player in a cheap region could buy passes for everyone
-- else at their price.

local Pricing = {}

--- GetUsersPriceLevelsAsync's answer as userId -> level. Roblox documents both a list of
--- { UserId, PriceLevel } and a map keyed by the user id as a string; both are read. Anything
--- malformed is left out (a missing level never counts as allowed).
function Pricing.levels(result: unknown): { [number]: number }
	local out: { [number]: number } = {}
	if typeof(result) ~= "table" then
		return out
	end
	for key, value in result :: { [any]: any } do
		local userId: number?, level: number? = nil, nil
		if typeof(value) == "table" then
			userId = tonumber(value.UserId)
			level = tonumber(value.PriceLevel)
		elseif typeof(value) == "number" then
			userId = tonumber(key)
			level = value
		end
		if userId and level and level == level and level >= 1 then
			out[userId] = level
		end
	end
	return out
end

--- May `sender` gift to `receiver`? Only when both levels are known and the sender's is the same
--- or higher. Returns the reason when not: "unknown" (a level missing: ask again later) or
--- "region" (the receiver pays more).
function Pricing.canGift(
	levels: { [number]: number },
	sender: number,
	receiver: number
): (boolean, string?)
	local mine, theirs = levels[sender], levels[receiver]
	if not mine or not theirs then
		return false, "unknown"
	end
	if mine < theirs then
		return false, "region"
	end
	return true, nil
end

--- A bulk buy's struck-through "was" price and its saving: what `units` cost bought `baseUnits`
--- at a time at `basePrice`, against `price`. Nil (no strike-through) when any price is unknown,
--- the product IS the base size, or it saves nothing: a strike-through never claims a saving
--- the player does not get at the prices THEY pay.
function Pricing.bulk(
	units: number,
	price: number?,
	baseUnits: number,
	basePrice: number?
): (number?, number?)
	if not price or not basePrice or price <= 0 or basePrice <= 0 or baseUnits <= 0 then
		return nil, nil
	end
	if units <= baseUnits then
		return nil, nil
	end
	local was = math.floor(units / baseUnits * basePrice + 0.5)
	if was <= price then
		return nil, nil
	end
	local save = math.floor((1 - price / was) * 100 + 0.5)
	if save <= 0 then
		return nil, nil
	end
	return was, save
end

return Pricing
