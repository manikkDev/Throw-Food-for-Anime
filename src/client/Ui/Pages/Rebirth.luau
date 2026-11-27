--!strict
-- Rebirth - the next tier: what it needs, what it gives, what is kept and
-- lost. The server decides.
--
-- Economy v2 (plan 12): a rebirth resets Power and Yen ONLY and opens the next
-- zones. The need is a THROW that reaches the sealed gate (Power x the food).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Progress = require(ReplicatedStorage.Shared.Core.Progress)
local Screens = require(script.Parent.Parent.Screens)
local Types = require(script.Parent.Types)

local Rebirth = { name = "Rebirth" } :: Types.Page

-- UI v5.8: YOU KEEP is four icon tiles (heroes, gear, foods, plot slots: their captions ship in the
-- tree); YOU LOSE two tiles that show the yen and the power the player has now, which go to 0

local ctx: Types.Ctx
local gui: ScreenGui

local function percent(fraction: number): number
	return math.floor(fraction * 100 + 0.5)
end

function Rebirth.render(state: any)
	Screens.label(gui, "LoseYen").Text = `-{Format.short(state.yen)}`
	Screens.label(gui, "LosePower").Text = `-{Format.short(state.power)}`
	local tier = Progress.nextRebirth(Config, state.rebirth)
	local powerBar = Screens.frame(gui, "PowerBar")
	local yenBar = Screens.frame(gui, "YenBar")
	local confirm = Screens.button(gui, "ConfirmButton")
	local current = Screens.label(gui, "CurrentRebirth")
	current.Text = `You are at Rebirth {state.rebirth}`
	if not tier then
		Screens.label(gui, "NextTier").Text = "MAX REBIRTH"
		Screens.label(gui, "PowerReqText").Text = "MAX"
		Screens.label(gui, "YenReqText").Text = "MAX"
		for _, name in { "RewardIncome", "RewardTrain", "RewardLuck", "RewardThrows" } do
			Screens.label(gui, name).Text = "MAX"
		end
		Screens.image(gui, "PowerDone").Visible = true
		Screens.image(gui, "YenDone").Visible = true
		Screens.fill(Screens.frame(powerBar, "Fill"), 1)
		Screens.fill(Screens.frame(yenBar, "Fill"), 1)
		Screens.setButtonState(confirm, "off")
		return
	end
	-- the throw that must reach the sealed gate: Power alone (food gives luck only)
	local reach = state.power
	Screens.label(gui, "NextTier").Text = `REBIRTH {tier.Tier}`
	-- what this rebirth opens, on the chip under the lists: its world and, at the rebirths that
	-- open one (1, 2, 4, 5, 7), a training ground
	local opens: { string } = {}
	if #tier.Unseals > 0 then
		table.insert(opens, Config.Zones[tier.Unseals[1]].Name)
	end
	for _, ground in Config.Training.Grounds do
		if ground.Rebirth == tier.Tier then
			table.insert(opens, ground.Name)
		end
	end
	if #opens > 0 then
		current.Text = `Opens {table.concat(opens, " + ")}`
	end
	Screens.label(gui, "PowerReqText").Text =
		`{Format.short(reach)} / {Format.short(tier.PowerReq)}`
	Screens.label(gui, "YenReqText").Text =
		`{Format.short(state.yen)} / {Format.short(tier.YenCost)}`
	Screens.fill(Screens.frame(powerBar, "Fill"), reach / tier.PowerReq)
	Screens.fill(Screens.frame(yenBar, "Fill"), state.yen / tier.YenCost)
	-- a tick by each requirement that is met
	Screens.image(gui, "PowerDone").Visible = reach >= tier.PowerReq
	Screens.image(gui, "YenDone").Visible = state.yen >= tier.YenCost
	-- the four reward tiles (UI v5.6)
	Screens.label(gui, "RewardIncome").Text = `+{percent(tier.IncomeBonus)}%`
	Screens.label(gui, "RewardTrain").Text = `+{percent(tier.TrainBonus)}%`
	Screens.label(gui, "RewardLuck").Text = `+{percent(tier.LuckBonus)}%`
	Screens.label(gui, "RewardThrows").Text = `+{tier.LuckyThrows}`
	Screens.setButtonState(
		confirm,
		if Progress.canRebirth(Config, state.rebirth, state.power, state.yen)
			then "gold"
			else "cannot"
	)
end

-- Yen and power move every second: keep the bars honest while the page is up
Rebirth.tick = Rebirth.render

function Rebirth.init(context: Types.Ctx)
	ctx = context
	gui = Screens.get("Rebirth")
	-- the tiles take their card's colour: green for what is kept, red for what goes
	for panel, color in { Keeps = Color3.fromHex("1F8A55"), Resets = Color3.fromHex("A8303F") } do
		for _, item in Screens.frame(Screens.frame(gui, panel), "List"):GetChildren() do
			if item:IsA("GuiObject") and item.Name:match("^Item%d") then
				-- (the tile's colour is its gradient: the face under it goes white)
				item.BackgroundColor3 = Color3.new(1, 1, 1)
				item.BackgroundTransparency = 0
				local gradient = item:FindFirstChildOfClass("UIGradient")
				if gradient then
					gradient.Color = ColorSequence.new(
						color:Lerp(Color3.new(1, 1, 1), 0.12),
						color:Lerp(Color3.new(), 0.25)
					)
				end
				local stroke = item:FindFirstChildOfClass("UIStroke")
				if stroke then
					stroke.Color = color:Lerp(Color3.new(1, 1, 1), 0.55)
				end
			end
		end
	end
	Screens.button(gui, "ConfirmButton").Activated:Connect(function()
		ctx.fire("ProgressAction", "rebirth")
	end)
end

return Rebirth
