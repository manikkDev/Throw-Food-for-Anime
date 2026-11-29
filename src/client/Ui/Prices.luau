--!strict
-- Prices - what THIS player pays for every pass and developer product, as Roblox says it.
--
-- Under Managed Pricing (regional pricing + price optimization) and Roblox Plus discounts, the
-- Robux in config.Monetization is only the DEFAULT price: Roblox charges each player their own
-- (a regional price is 30% to 100% of the default; a price test can show some players another
-- price; Roblox Plus takes 10% off). MarketplaceService:GetProductInfoAsync, called on THIS
-- client, answers with PriceInRobux: exactly what the purchase dialog will charge this player.
-- Every Robux price on screen comes from here, never from config, or the screen and the dialog
-- disagree (Roblox's Dynamic Price Check tool flags such labels and Managed Pricing refuses to
-- turn on).
--
--   Prices.bind(label, row, format?)  the label shows the row's price and follows every change
--   Prices.text(row)                  "23"; "..." while Roblox has not answered; "--" off sale
--   Prices.value(row)                 the number, or nil while unknown (never guess a number)
--   Prices.changed(fn)                called once after each fetch that changed a price
--
-- Roblox is asked for everything at once (the engine batches concurrent calls), each item tried
-- up to TRIES times, again every REFRESH seconds (prices "update periodically") and shortly after
-- any purchase dialog closes. If Roblox never answers for an item, the default price is shown:
-- the most any player pays, so the dialog can only ask for less than the button said.

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.GameConfig)

local TRIES = 3
local REFRESH = 600
local AFTER_PROMPT = 3
local LOADING = "..."
local OFF_SALE = "--"

type Entry = { row: any, pass: boolean }
type Binding = { row: any, format: ((string) -> string)? }

local Prices = {}

local entries: { [string]: Entry } = {}
local live: { [string]: number } = {} -- key -> PriceInRobux
local offSale: { [string]: boolean } = {}
local gaveUp: { [string]: boolean } = {} -- Roblox never answered: show the default
-- STRONG keys, dropped when the label is destroyed: a weak-keyed table of Instances loses entries
-- whose Luau wrapper nothing else holds, though the label still shows (seen in play: two labels
-- stuck on "..." while every other price had arrived)
local bindings: { [TextLabel]: Binding } = {}
local signal = Instance.new("BindableEvent")
local started = false
local fetching = false
local again = false

for _, pass in Config.Monetization.Passes do
	entries[pass.Key] = { row = pass, pass = true }
end
for _, product in Config.Monetization.Products do
	entries[product.Key] = { row = product, pass = false }
end

-- One item: (price, forSale) from Roblox, or nil, nil when the call failed.
local function ask(entry: Entry): (number?, boolean?)
	local ok, info = pcall(function()
		return MarketplaceService:GetProductInfoAsync(
			entry.row.ProductId,
			if entry.pass then Enum.InfoType.GamePass else Enum.InfoType.Product
		)
	end)
	if not ok or typeof(info) ~= "table" then
		return nil, nil
	end
	local price = (info :: any).PriceInRobux
	if (info :: any).IsForSale == false or typeof(price) ~= "number" or price < 0 then
		return nil, false
	end
	return math.floor(price + 0.5), true
end

--- The row's price for this player, or nil while it is not known (or the item is off sale).
function Prices.value(row: any): number?
	if not row then
		return nil
	end
	local key = row.Key
	if row.ProductId == 0 then
		return row.Robux -- not minted (a Studio-only row): there is nothing to ask
	end
	if offSale[key] then
		return nil
	end
	local price = live[key]
	if price then
		return price
	end
	if gaveUp[key] then
		return row.Robux
	end
	return nil
end

--- The row's price as the buy buttons show it.
function Prices.text(row: any): string
	if not row then
		return ""
	end
	if row.ProductId ~= 0 and offSale[row.Key] then
		return OFF_SALE
	end
	local price = Prices.value(row)
	return if price then tostring(price) else LOADING
end

local function apply(label: TextLabel, binding: Binding)
	local text = Prices.text(binding.row)
	label.Text = if binding.format then binding.format(text) else text
end

--- Show the row's price on `label` now and after every change. `format` wraps it ("2X  23").
function Prices.bind(label: TextLabel, row: any, format: ((string) -> string)?)
	Prices.start()
	local binding = { row = row, format = format }
	if not bindings[label] then
		label.Destroying:Once(function()
			bindings[label] = nil
		end)
	end
	bindings[label] = binding
	apply(label, binding)
end

--- Run `fn` after every fetch that changed a price (labels from bind are already updated).
function Prices.changed(fn: () -> ()): RBXScriptConnection
	return signal.Event:Connect(fn)
end

local function fetch()
	if fetching then
		again = true
		return
	end
	fetching = true
	local dirty = false
	local done = Instance.new("BindableEvent")
	-- counted BEFORE any call starts: a call that answers without yielding must not see 0 early
	local asked: { string } = {}
	for key, entry in entries do
		if entry.row.ProductId ~= 0 then
			table.insert(asked, key)
		end
	end
	local pending = #asked
	for _, key in asked do
		local entry = entries[key]
		do
			task.spawn(function()
				local price, forSale = nil, nil
				for attempt = 1, TRIES do
					price, forSale = ask(entry)
					if forSale ~= nil then
						break
					end
					if attempt < TRIES then
						task.wait(2 ^ attempt)
					end
				end
				if forSale == true and price then
					if live[key] ~= price or offSale[key] or gaveUp[key] then
						dirty = true
					end
					live[key] = price
					offSale[key] = nil
					gaveUp[key] = nil
				elseif forSale == false then
					if not offSale[key] then
						dirty = true
					end
					offSale[key] = true
					live[key] = nil
				elseif not live[key] and not gaveUp[key] then
					-- never answered and nothing known from before: the default price
					gaveUp[key] = true
					dirty = true
				end
				pending -= 1
				if pending == 0 then
					done:Fire()
				end
			end)
		end
	end
	if pending > 0 then
		done.Event:Wait()
	end
	done:Destroy()
	fetching = false
	if dirty then
		for label, binding in bindings do
			if label.Parent then
				apply(label, binding)
			end
		end
		signal:Fire()
	end
	if again then
		again = false
		task.spawn(fetch)
	end
end

--- Ask Roblox for every price, then keep them fresh. Safe to call more than once.
function Prices.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		while true do
			fetch()
			task.wait(REFRESH)
		end
	end)
	-- a dialog shows the price Roblox charges now: read them again after it closes
	local function soon()
		task.delay(AFTER_PROMPT, fetch)
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(soon)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(soon)
end

return Prices
