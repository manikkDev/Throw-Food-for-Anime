-- playerlist_fit_check.luau - measure the Tab player list drawer IN THE GAME (design/plan/23-player-list.md v3).
--
-- Run in the CLIENT datamodel of a Studio play session, after loading has finished:
--   python ~/.claude/skills/create-roblox-game/scripts/studio_mcp.py luau --dm Client --file tools/studio/playerlist_fit_check.luau
-- It opens the drawer (Studio hook LocalPlayer.PlayerListTest), opens your row, steps through every RANK BY tab and
-- checks every visible element each time:
--   bounds   the element, with its outside outline, lies inside its clipping parent (or the drawer); inside a
--            scrolling list only the sideways bounds count (rows scrolled out of view are fine)
--   text     a fixed-size text fits its box (TextFits); a scaled text fits with 2 px to spare each side (outline
--            included) and is not shrunk under 10 canvas px
--   overlap  no two content siblings overlap (pieces marked with the attribute Layer are decoration and skipped)
--   place    the drawer is on the screen, under the top bar and clear of the HUD's right button column
-- Returns "OK: 0 problems" or the list. Leaves the drawer closed.

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")

local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui")
local hook = player:WaitForChild("PlayerListTest", 10)
if not hook then
	return "FAIL: no PlayerListTest hook (is this a Studio play session with the new client?)"
end
local gui = pg:WaitForChild("PlayerList", 10)
local drawer = gui and gui:FindFirstChild("Drawer")
if not drawer then
	return "FAIL: no PlayerList.Drawer"
end

local problems: { string } = {}
local seen: { [string]: boolean } = {}
local function report(text: string)
	if not seen[text] then
		seen[text] = true
		table.insert(problems, text)
	end
end

local function path(g: Instance): string
	return (g:GetFullName():gsub("^.-PlayerList%.Drawer%.?", "Drawer."))
end

local function shown(g: Instance): boolean
	local at: Instance? = g
	while at and at ~= pg do
		if at:IsA("GuiObject") and not at.Visible then
			return false
		end
		if at:IsA("LayerCollector") and not (at :: any).Enabled then
			return false
		end
		at = at.Parent
	end
	return true
end

local function isLayer(g: Instance): boolean
	local at: Instance? = g
	while at and at ~= drawer do
		if at:GetAttribute("Layer") == true then
			return true
		end
		at = at.Parent
	end
	return false
end

local scaleObj = drawer:FindFirstChildOfClass("UIScale")
local function scale(): number
	return if scaleObj then scaleObj.Scale else 1
end

-- how far an element's outline reaches outside its box (screen px)
local function outside(g: GuiObject): number
	local reach = 0
	for _, child in g:GetChildren() do
		if
			child:IsA("UIStroke")
			and child.Enabled
			and child.ApplyStrokeMode == Enum.ApplyStrokeMode.Border
			and child.BorderStrokePosition ~= Enum.BorderStrokePosition.Inner
		then
			local t = child.Thickness * scale()
			if child.BorderStrokePosition == Enum.BorderStrokePosition.Center then
				t /= 2
			end
			reach = math.max(reach, t)
		end
	end
	return reach
end

local function clipOf(g: GuiObject): GuiObject
	local at = g.Parent
	while at and at ~= drawer do
		if at:IsA("GuiObject") and at.ClipsDescendants then
			return at
		end
		at = at.Parent
	end
	return drawer
end

local TOL = 0.75

local function checkBounds(g: GuiObject)
	local clip = clipOf(g)
	local r = outside(g)
	local a0, a1 = g.AbsolutePosition - Vector2.new(r, r), g.AbsolutePosition + g.AbsoluteSize + Vector2.new(r, r)
	local c0, c1 = clip.AbsolutePosition, clip.AbsolutePosition + clip.AbsoluteSize
	if clip:IsA("ScrollingFrame") then
		c1 = c0 + clip.AbsoluteWindowSize
	end
	local scrolled = clip:IsA("ScrollingFrame")
	local out = {}
	if a0.X < c0.X - TOL then
		table.insert(out, string.format("left %.1f", c0.X - a0.X))
	end
	if a1.X > c1.X + TOL then
		table.insert(out, string.format("right %.1f", a1.X - c1.X))
	end
	if not scrolled then
		if a0.Y < c0.Y - TOL then
			table.insert(out, string.format("top %.1f", c0.Y - a0.Y))
		end
		if a1.Y > c1.Y + TOL then
			table.insert(out, string.format("bottom %.1f", a1.Y - c1.Y))
		end
	end
	if #out > 0 then
		report(`OUTSIDE {path(g)} past {path(clip)}: {table.concat(out, ", ")} px`)
	end
end

local function checkText(g: TextLabel)
	if g.Text == "" or g.TextTransparency >= 1 then
		return
	end
	if g.TextScaled then
		local pad = g:FindFirstChildOfClass("UIPadding")
		local room = g.AbsoluteSize
		if pad then
			room -= Vector2.new(
				pad.PaddingLeft.Offset + pad.PaddingRight.Offset,
				pad.PaddingTop.Offset + pad.PaddingBottom.Offset
			) * scale()
		end
		if g.TextBounds.X > room.X + 1 then
			report(`TEXT WIDE {path(g)} "{g.Text}"`)
		end
		-- breathing room: the text with its outline must leave 2 canvas px each side (text that touches its box's
		-- edges reads as spilling out of it, owner 2026-11-30); centred captions only: a left / right aligned label's
		-- far edge is an invisible box edge
		local ink = g:FindFirstChildOfClass("UIStroke")
		local inkW = if ink then ink.Thickness * scale() else 0
		if g.TextXAlignment == Enum.TextXAlignment.Center and g.TextBounds.X + 2 * inkW > room.X - 4 * scale() then
			report(`TEXT TIGHT {path(g)} "{g.Text}"`)
		end
		local px = g.TextBounds.Y / scale()
		if px < 10 and #g.Text > 0 then
			report(string.format('TEXT TINY %s "%s" %.1f px', path(g), g.Text, px))
		end
	elseif not g.TextFits then
		report(`TEXT CUT {path(g)} "{g.Text}"`)
	end
end

-- where a piece really draws: a text label's TEXT (by its alignment), anything else its box
local function drawn(g: GuiObject): (Vector2, Vector2)
	local p0, size = g.AbsolutePosition, g.AbsoluteSize
	if g:IsA("TextLabel") and g.BackgroundTransparency >= 1 and g.Text ~= "" then
		local tb = g.TextBounds
		local x = p0.X
		if g.TextXAlignment == Enum.TextXAlignment.Right then
			x = p0.X + size.X - tb.X
		elseif g.TextXAlignment == Enum.TextXAlignment.Center then
			x = p0.X + (size.X - tb.X) / 2
		end
		return Vector2.new(x, p0.Y), Vector2.new(x + tb.X, p0.Y + size.Y)
	end
	return p0, p0 + size
end

local function overlaps(a: GuiObject, b: GuiObject): boolean
	local a0, a1 = drawn(a)
	local b0, b1 = drawn(b)
	local w = math.min(a1.X, b1.X) - math.max(a0.X, b0.X)
	local h = math.min(a1.Y, b1.Y) - math.max(a0.Y, b0.Y)
	return w > 1 and h > 1
end

local function checkSiblings(parent: Instance)
	local kids = {}
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") and child.Visible and not isLayer(child) and child.AbsoluteSize.X > 0 then
			table.insert(kids, child)
		end
	end
	for i = 1, #kids do
		for j = i + 1, #kids do
			if overlaps(kids[i], kids[j]) then
				report(`OVERLAP {path(kids[i])} x {kids[j].Name}`)
			end
		end
	end
end

local function checkPlace()
	local camera = workspace.CurrentCamera
	local view = camera.ViewportSize
	local inset = GuiService:GetGuiInset()
	local p0 = drawer.AbsolutePosition + inset -- screen px (AbsolutePosition counts from under the top bar)
	local p1 = p0 + drawer.AbsoluteSize
	if p0.X < 0 or p1.X > view.X + 1 or p1.Y > view.Y + 1 then
		report(string.format("PLACE drawer off screen: %d,%d - %d,%d of %d x %d", p0.X, p0.Y, p1.X, p1.Y, view.X, view.Y))
	end
	if p0.Y < GuiService.TopbarInset.Max.Y then
		report("PLACE drawer under Roblox's top bar")
	end
	local hud = pg:FindFirstChild("HUD")
	local column = hud and hud:FindFirstChild("RightColumn", true)
	if column and column:IsA("GuiObject") and shown(column) and overlaps(drawer, column) then
		report("PLACE drawer covers the HUD's right button column")
	end
end

-- another screen drawn OVER the drawer (a prompt card, the guide box, a page): sample the drawer every 20 px
local function checkCovered()
	local order = gui.DisplayOrder
	local p0, size = drawer.AbsolutePosition, drawer.AbsoluteSize
	for x = p0.X + 10, p0.X + size.X - 10, 20 do
		for y = p0.Y + 10, p0.Y + size.Y - 10, 20 do
			for _, hit in pg:GetGuiObjectsAtPosition(x, y) do
				local screen = hit:FindFirstAncestorWhichIsA("LayerCollector")
				if screen and screen ~= gui and screen:IsA("ScreenGui") and screen.DisplayOrder >= order then
					local solid = hit.BackgroundTransparency < 1
						or (hit:IsA("ImageLabel") and hit.ImageTransparency < 1 and hit.Image ~= "")
						or (hit:IsA("TextLabel") and hit.Text ~= "")
					if solid and shown(hit) then
						report(`COVERED by {screen.Name}.{hit.Name}`)
					end
				end
			end
		end
	end
end

local function sweep(stage: string)
	local before = #problems
	if not drawer.Visible then
		report(`{stage}: the drawer is not showing`)
		return
	end
	checkPlace()
	checkCovered()
	for _, g in drawer:GetDescendants() do
		if g:IsA("GuiObject") and shown(g) and not isLayer(g) then
			checkBounds(g)
			if g:IsA("TextLabel") then
				checkText(g)
			end
			checkSiblings(g)
		end
	end
	checkSiblings(drawer)
	if #problems > before then
		table.insert(problems, before + 1, `-- {stage}`)
	end
end

hook:Fire("open")
task.wait(0.9)
sweep("open, rows closed")
hook:Fire("pick", player.UserId)
task.wait(0.6)
sweep("your row opened")
for i = 1, 4 do
	hook:Fire("sort", i)
	task.wait(0.5)
	sweep(`tab {i}`)
end
hook:Fire("pick", player.UserId)
task.wait(0.4)
hook:Fire("close")

local camera = workspace.CurrentCamera
local head = string.format(
	"viewport %d x %d, drawer scale %.2f: ",
	camera.ViewportSize.X,
	camera.ViewportSize.Y,
	scale()
)
local count = 0
for _, line in problems do
	if line:sub(1, 2) ~= "--" then
		count += 1
	end
end
if count == 0 then
	return head .. "OK: 0 problems"
end
return head .. `{count} problems\n` .. table.concat(problems, "\n")
