"""The leaderboards' in-engine fit check (design/plan/15, 4.2; the owner's second look at v3, 2026-11-28: "the money
button is moving out of the box and on top of the border; make sure in all of the leaderboards nothing behaves like
that").

    python tools/ui/board_fit_check.py          (Studio in EDIT mode, Rojo synced)

The layout gates (build_ui.py, fit_gate.py) check the spec's boxes; this checks what Roblox actually draws. It mounts
a copy of ReplicatedStorage.Ui.Leaderboard on a temporary part, fills it the way WorldUiController does for each of
the three boards with the LONGEST strings each can show (a 20-character username, the widest value), lets Roblox lay
it out (fonts, AutomaticSize, list layouts, text scaling), then measures every card (Row1..Row10, YouRow, and the
BoardHeader): each visible element inside it, its own Border stroke included, must stay inside the card's inner rim
(RIM px in from the edge, where the card's Bevel is drawn), and every text must fit its box (TextFits, and the glyphs
inside the card). Deletes what it made. Exit 1 on any violation.
"""
import os
import subprocess
import sys
import tempfile
import time

MCP = os.path.join(os.path.expanduser("~"), ".claude", "skills", "create-roblox-game", "scripts", "studio_mcp.py")

SETUP = r'''
local RS = game:GetService("ReplicatedStorage")
local old = workspace:FindFirstChild("_BoardFitCheck")
if old then old:Destroy() end
local folder = Instance.new("Folder")
folder.Name = "_BoardFitCheck"
local CASES = {
	{ title = "TOP YEN EARNED", sub = "Yen earned", score = "999.99Qi yen", you = "999.99Qi yen" },
	{ title = "MOST HEROES CAUGHT", sub = "Heroes caught", score = "1,234,567", you = "1,234,567" },
	{ title = "RAREST CATCH", sub = "Rarest hero caught", score = "1 in 48,400,000", you = "1 in 48,400,000" },
}
local LONG = "WWWWWWWWWWWWWWWWWWWW" -- a username is at most 20 characters; W is the widest glyph
for i, case in CASES do
	local p = Instance.new("Part")
	p.Name = "Board" .. i
	p.Anchored = true
	p.Size = Vector3.new(20, 14, 0.2)
	p.CFrame = CFrame.new(5000 + i * 30, 500, 5000)
	p.Parent = folder
	local gui = RS.Ui.Leaderboard:Clone()
	for _, d in gui:GetDescendants() do
		if d:GetAttribute("Sample") == true then d:Destroy() end
	end
	gui.Face = Enum.NormalId.Front
	gui.Parent = p
	gui:FindFirstChild("BoardTitle", true).Text = case.title
	gui:FindFirstChild("BoardSub", true).Text = case.sub
	for r = 1, 10 do
		local row = gui:FindFirstChild("Row" .. r, true)
		row:FindFirstChild("RankText", true).Text = tostring(r)
		row:FindFirstChild("PlayerName", true).Text = if r <= 8 then LONG else (if r == 9 then "OPEN SPOT" else "BE THE FIRST!")
		row:FindFirstChild("Score", true).Text = case.score
		row:FindFirstChild("EmptyMark", true).Visible = r > 8
		row:FindFirstChild("ScoreCell", true).Visible = r <= 8
	end
	gui:FindFirstChild("YouName", true).Text = LONG
	gui:FindFirstChild("YouRank", true).Text = "NOT IN TOP 10"
	gui:FindFirstChild("YouScore", true).Text = case.you
	gui:FindFirstChild("YouEmpty", true).Visible = false
end
folder.Parent = workspace
return "mounted 3 boards"
'''

MEASURE = r'''
local folder = workspace:FindFirstChild("_BoardFitCheck")
if not folder then return "nothing mounted" end
local RIM = %(rim)s
local SKIN = { Face = true, Lip = true, Rim = true, Pattern = true, Sheen = true, Highlight = true }
local out, bad, checked = {}, 0, 0
local function visible(g: Instance, stop: Instance): boolean
	local n: Instance? = g
	while n and n ~= stop do
		if n:IsA("GuiObject") and not n.Visible then return false end
		n = n.Parent
	end
	return true
end
local function strokeOut(g: GuiObject): number
	for _, c in g:GetChildren() do
		if c:IsA("UIStroke") and c.ApplyStrokeMode == Enum.ApplyStrokeMode.Border and c.Enabled then
			local inner = false
			pcall(function() inner = c.BorderStrokePosition == Enum.BorderStrokePosition.Inner end)
			if not inner then return c.Thickness end
		end
	end
	return 0
end
for _, part in folder:GetChildren() do
	local gui = part:FindFirstChildOfClass("SurfaceGui")
	local cards = {}
	for r = 1, 10 do table.insert(cards, gui:FindFirstChild("Row" .. r, true)) end
	table.insert(cards, gui:FindFirstChild("YouRow", true))
	table.insert(cards, gui:FindFirstChild("BoardHeader", true))
	local title = gui:FindFirstChild("BoardTitle", true).Text
	for _, card in cards do
		local rim = if card.Name == "BoardHeader" then 2 else RIM
		local a0 = card.AbsolutePosition + Vector2.new(rim, rim)
		local a1 = card.AbsolutePosition + card.AbsoluteSize - Vector2.new(rim, rim)
		for _, d in card:GetDescendants() do
			-- a container's own skin (its face, lip, rim, pattern, sheen: the layers that ARE its body) fills it on
			-- purpose and is not content
			local parent = d.Parent
			local skin = SKIN[d.Name] == true
				and parent
				and parent:IsA("GuiObject")
				and d:IsA("GuiObject")
				and d.AbsoluteSize.X >= parent.AbsoluteSize.X * 0.9
				and d.AbsoluteSize.Y >= parent.AbsoluteSize.Y * 0.9
			if skin then
				continue
			end
			if d:IsA("GuiObject") and d.BackgroundTransparency < 1 or d:IsA("TextLabel") or d:IsA("ImageLabel") then
				if d:IsA("GuiObject") and visible(d, card) and d.AbsoluteSize.X > 0 then
					checked += 1
					local s = strokeOut(d)
					local p0 = d.AbsolutePosition - Vector2.new(s, s)
					local p1 = d.AbsolutePosition + d.AbsoluteSize + Vector2.new(s, s)
					-- a text's glyphs: where TextBounds really lands (a label may be wider than its text)
					local what = "box"
					if d:IsA("TextLabel") and d.Text ~= "" then
						what = "text"
						local tb = d.TextBounds
						local pad = d:FindFirstChildOfClass("UIPadding")
						local top = if pad then pad.PaddingTop.Offset else 0
						local x0 = d.AbsolutePosition.X
						if d.TextXAlignment == Enum.TextXAlignment.Center then
							x0 += (d.AbsoluteSize.X - tb.X) / 2
						elseif d.TextXAlignment == Enum.TextXAlignment.Right then
							x0 += d.AbsoluteSize.X - tb.X
						end
						local y0 = d.AbsolutePosition.Y + top + (d.AbsoluteSize.Y - top - tb.Y) / 2
						p0, p1 = Vector2.new(x0, y0), Vector2.new(x0 + tb.X, y0 + tb.Y)
						if not d.TextFits then
							bad += 1
							table.insert(out, string.format("  %%s / %%s / %%s: text '%%s' does not fit its box", title, card.Name, d.Name, d.Text))
						end
					end
					local over = math.max(a0.X - p0.X, a0.Y - p0.Y, p1.X - a1.X, p1.Y - a1.Y)
					if over > 0.5 then
						bad += 1
						table.insert(out, string.format("  %%s / %%s / %%s (%%s): %%.1f px past the card's inner rim", title, card.Name, d:GetFullName():match(card.Name .. "%%.(.*)$") or d.Name, what, over))
					end
				end
			end
		end
	end
end
folder:Destroy()
table.sort(out)
table.insert(out, 1, string.format("board fit check: %%d elements measured on 3 boards, %%d past a card's rim or not fitting", checked, bad))
return table.concat(out, string.char(10))
'''


def run(code: str) -> str:
    with tempfile.NamedTemporaryFile("w", suffix=".luau", delete=False, encoding="utf8", newline="\n") as f:
        f.write(code)
        path = f.name
    try:
        out = subprocess.run([sys.executable, MCP, "luau", "--dm", "Edit", "--file", path], capture_output=True, text=True,
                             encoding="utf8", errors="replace")
        return ((out.stdout or "") + (out.stderr or "")).strip()
    finally:
        os.unlink(path)


def main() -> int:
    rim = sys.argv[1] if len(sys.argv) > 1 else "6"
    print(run(SETUP).splitlines()[-1])
    time.sleep(2)  # let Roblox lay the boards out (fonts, AutomaticSize, list layouts)
    result = run(MEASURE % {"rim": rim})
    print(result)
    first = result.splitlines()[0] if result else ""
    return 0 if ", 0 past" in first else 1


if __name__ == "__main__":
    sys.exit(main())
