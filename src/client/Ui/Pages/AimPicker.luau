--!strict
-- AimPicker - THROW TARGET (plan 21, owner 2026-11-29: "add a gear icon near the strength icon ... with which we
-- can switch between zones, we can decide the power where we wanna throw").
--
-- Opened by the gear beside the HUD's Power number. AUTO (the furthest zone the Power reaches, the default) and
-- every zone: its picture, number, name and what stands between the player and it (IN REACH, NEEDS n POWER, SEALED
-- until a rebirth). AIM sets ThrowController's aim (the same one the stage's arrows step) and saves it; the server
-- still clamps every throw to the reach, so nothing here is trusted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Throw = require(ReplicatedStorage.Shared.Core.Throw)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Screens = require(script.Parent.Parent.Screens)
local ZoneStyle = require(script.Parent.Parent.ZoneStyle)
local Types = require(script.Parent.Types)

local AimPicker = { name = "AimPicker" } :: Types.Page

local AIMED_TINT = Color3.fromHex("5B3FC4")
local ROW_TINT = Color3.fromHex("2A3088")
local LOCKED_TINT = Color3.fromHex("1E2160")

local ctx: Types.Ctx
local gui: ScreenGui
local rows: Screens.RowSet

local function throwController(): any
	return Knit.GetController("ThrowController")
end

-- the zone's painted picture, cropped into the row's well (AUTO keeps the throw icon)
local function dressThumb(row: GuiObject, zoneIndex: number)
	local thumb = Screens.image(row, "Thumb")
	local zone = Config.Zones[zoneIndex]
	local picture = if zone then Icons["ZoneBg_" .. zone.Id] else nil
	if picture then
		thumb.Image = picture
		thumb.ScaleType = Enum.ScaleType.Crop
		thumb.AnchorPoint = Vector2.new(0.5, 0.5)
		thumb.Position = UDim2.fromScale(0.5, 0.5)
		thumb.Size = UDim2.new(1, -6, 1, -6)
		if not thumb:FindFirstChildOfClass("UICorner") then
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0, 9)
			round.Parent = thumb
		end
	end
end

function AimPicker.render(state: any)
	local throw = throwController()
	local aim: number = throw:Aim()
	local tier = state.rebirth or 0
	local reach = Throw.reach(Config.Zones, state.power, tier)
	local open = Throw.openZones(Config.Zones, tier)

	Screens.label(gui, "AimPower").Text = `POWER {Format.short(state.power)}`
	Screens.label(gui, "AimReach").Text = `REACHES ZONE {reach}`

	local keys: { string } = { "0" }
	for i in Config.Zones do
		table.insert(keys, tostring(i))
	end
	Screens.syncRows(rows, keys, function(row: GuiObject, key: string, _, isNew: boolean)
		local index = tonumber(key) :: number
		local zone = Config.Zones[index]
		local picked = (index == 0 and aim == 0) or (index > 0 and aim == index)
		local usable = index == 0 or index <= reach
		if isNew then
			dressThumb(row, index)
			Screens.button(row, "AimSelect").Activated:Connect(function()
				local now = ctx.state()
				if not now then
					return
				end
				local canReach = Throw.reach(Config.Zones, now.power, now.rebirth or 0)
				if index > canReach then
					Screens.sound("ui_error")
					ctx.toast("Train more Power to reach that zone", "info")
					return
				end
				throwController():SetAim(index)
				ctx.toast(
					if index == 0
						then "Aiming as far as your Power reaches"
						else `Aiming at zone {index}: {Config.Zones[index].Name}`,
					"info"
				)
				AimPicker.render(now)
			end)
		end
		Screens.label(row, "ZoneChipText").Text = if index == 0 then "AUTO" else `ZONE {index}`
		local chip = Screens.frame(row, "ZoneChip")
		Screens.tint(chip, if index == 0 then Color3.fromHex("A855F7") else ZoneStyle.tag(index))
		Screens.label(row, "ZoneName").Text = if index == 0
			then `FURTHEST: ZONE {reach}`
			else zone.Name
		Screens.label(row, "ZoneNeed").Text = if index == 0
			then "As far as your Power reaches"
			elseif index > open then `SEALED: REBIRTH {zone.RebirthReq or 0}`
			elseif index > reach then `NEEDS {Format.short(zone.PowerReq)} POWER`
			else "IN REACH"
		Screens.tint(row, if picked then AIMED_TINT elseif usable then ROW_TINT else LOCKED_TINT)
		local select = Screens.button(row, "AimSelect")
		Screens.label(select, "AimSelectText").Text = if picked
			then "AIMED"
			elseif usable then "AIM"
			else "LOCKED"
		Screens.setButtonState(
			select,
			if picked then "state" elseif usable then "afford" else "cannot"
		)
	end)
end

function AimPicker.init(context: Types.Ctx)
	ctx = context
	gui = Screens.get("AimPicker")
	rows = Screens.rows(Screens.scroller(gui, "AimRows"), "AimRowTemplate")
	Screens.label(gui, "AimNote").Text =
		"Deeper zones hold rarer heroes. AUTO always throws as far as your Power reaches."
end

return AimPicker
