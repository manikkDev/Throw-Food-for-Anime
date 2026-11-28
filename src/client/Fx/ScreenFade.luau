--!strict
-- ScreenFade - one full-screen colour that fades in, holds while something jumps (the player moved to
-- the throw spot, the trip home), and fades out again (owner, 2026-11-28: "when i get into the entrance
-- it should fade in and put me into the center spot smoothly"). Its own ScreenGui, made on first use,
-- over the HUD and the pages and under nothing the player must read during a fade.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local ScreenFade = {}

local INK = Color3.fromHex("0B0D2B")
local ORDER = 45 -- over the toasts' layer (40), under the VFX overlay (50)

local cover: Frame? = nil
local running = 0

local function frame(): Frame
	local existing = cover
	if existing and existing.Parent then
		return existing
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "ScreenFade"
	gui.DisplayOrder = ORDER
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	local made = Instance.new("Frame")
	made.Name = "Cover"
	made.Size = UDim2.fromScale(1, 1)
	made.BorderSizePixel = 0
	made.BackgroundColor3 = INK
	made.BackgroundTransparency = 1
	made.Active = false
	made.Parent = gui
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	cover = made
	return made
end

--- Fade to the colour over `inSeconds`, run `midway` while covered, hold `hold` seconds, then fade
--- back out over `outSeconds`. Does not yield (the fade runs in its own thread).
function ScreenFade.dip(inSeconds: number, hold: number, outSeconds: number, midway: (() -> ())?)
	local made = frame()
	running += 1
	local mine = running
	task.spawn(function()
		local fadeIn = TweenService:Create(
			made,
			TweenInfo.new(inSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 0 }
		)
		fadeIn:Play()
		task.wait(inSeconds)
		if midway then
			local ok, err = pcall(midway)
			if not ok then
				warn(`[ScreenFade] midway failed inert: {err}`)
			end
		end
		task.wait(hold)
		if running ~= mine then
			return -- a newer fade owns the cover now
		end
		TweenService:Create(
			made,
			TweenInfo.new(outSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ BackgroundTransparency = 1 }
		):Play()
	end)
end

--- Fade to the colour over `seconds` and STAY dark (yields until it is). `ScreenFade.uncover` lifts it.
function ScreenFade.cover(seconds: number)
	local made = frame()
	running += 1
	TweenService:Create(
		made,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 0 }
	):Play()
	task.wait(seconds)
end

--- Lift a cover over `seconds` (does not yield).
function ScreenFade.uncover(seconds: number)
	local made = frame()
	running += 1
	TweenService:Create(
		made,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ BackgroundTransparency = 1 }
	):Play()
end

--- True while the screen is (being) covered.
function ScreenFade.covered(): boolean
	local made = cover
	return made ~= nil and made.Parent ~= nil and made.BackgroundTransparency < 0.5
end

return ScreenFade
