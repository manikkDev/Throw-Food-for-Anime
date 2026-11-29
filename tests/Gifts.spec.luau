--!strict
local Support = require("./Support")
local Gifts = require("../src/shared/Core/Gifts")

local C = Support.Config

local function entry(id: string): any
	return { id = id, pass = "Vip", from = "Buyer", at = 1 }
end

return {
	["a gift is added to an empty inbox"] = function()
		local list, changed = Gifts.add(nil, entry("p1"))
		assert(changed and list and #list == 1 and list[1].id == "p1")
	end,

	["the same purchase never lands twice"] = function()
		local list = Gifts.add(nil, entry("p1"))
		local again, changed = Gifts.add(list, entry("p1"))
		assert(not changed and again and #again == 1, "a retried purchase added a second gift")
	end,

	["unreadable entries are dropped, good ones kept"] = function()
		local list = Gifts.add({ "junk", { id = 5 }, entry("p1") }, entry("p2"))
		assert(list and #list == 2 and list[1].id == "p1" and list[2].id == "p2")
	end,

	["a full inbox refuses instead of dropping a gift"] = function()
		local list = {}
		for i = 1, Gifts.MAX_INBOX do
			table.insert(list, entry("p" .. i))
		end
		local out, changed = Gifts.add(list, entry("new"))
		assert(out == nil and not changed)
	end,

	["claimed gifts leave the inbox, the rest stay"] = function()
		local list = Gifts.add(Gifts.add(nil, entry("a")), entry("b"))
		local left = Gifts.remove(list, { "a" })
		assert(#left == 1 and left[1].id == "b")
		assert(#Gifts.remove(nil, { "a" }) == 0)
	end,

	["an undeliverable gift is worth Lucky Throws at their own price"] = function()
		local each = 0
		for _, p in C.Monetization.Products do
			if p.Kind == "lucky" and p.Amount == 1 then
				each = p.Robux
			end
		end
		assert(each > 0, "no single Lucky Throw product")
		assert(Gifts.compensation(C, each * 11) == 11)
		assert(Gifts.compensation(C, 1) == 1, "always at least one")
		assert(Gifts.compensation(C, 0 / 0) == 1)
	end,
}
