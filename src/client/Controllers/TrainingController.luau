--!strict
-- TrainingController - the training games, client side (plan 13 phase D). The server owns the
-- reps, the Power and every judgement (Services/TrainingService); this is what the player sees,
-- hears and presses.
--
-- While a session runs (state.trainSession = { station = court, ground, start, rep, seed, beat,
-- focus, awake }):
--   * the server has snapped the character onto the ground's stand point and locked it; here the
--     camera frames the ground its own way (Scriptable) and the ground's clip loops, RUN IN TIME:
--     its reps (config Marks) fall on the beats (Core/Beat.clipAt), so the fist lands as the ring
--     does and the breath is let out on the gold
--   * the game, one beat at a time (Core/Beat.upcoming), drawn in TrainingBar.TimingRing:
--       ring    (Striking Post)    the Shrink ring closes on the gold Target; TAP as it lands
--       breath  (Waterfall Focus)  the Fill disc swells out to the gold ring; HOLD, let go on it
--       sweep   (Boulder Breaker)  the Needle sweeps the SweepMeter; TAP as it crosses the gold zone
--                                  (the ring's judge, another picture)
--       reflex  (Thunder Peak)     lightning marks one of the three Rods; tap THAT one (its button, A / S /
--                                  D, the arrow keys, or that third of the screen) before the strike
--       rhythm  (Gravity Chamber)  the beats ride the BeatTrack as notes; TAP as each sits in the gold Hit
--                                  ring. One beat in four is a REST (a gap, a small dim note): no tap
--       charge  (Spirit Orb)       HOLD: the ChargeMeter's Fill climbs and the orb grows; let go in the gold
--                                  (the breath's judge with a long hold, another picture)
--     the grade is shown at once from the rule the server grades by; the server's answer
--     (TrainTap: Focus, the awakening) follows
--   * FOCUS lights the FocusRing round the button; full = AWAKENING: the awakening clip, the ground's own show and
--     the aura (Controllers/GroundController, for everyone), a closer camera, no input needed
--   * Exit: the TrainingBar's ExitButton (bound by Pages/TrainingBar), Backspace or X

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Knit = require(ReplicatedStorage.Packages.Knit)
local Net = require(ReplicatedStorage.Shared.Net)
local Config = require(ReplicatedStorage.Shared.Config.GameConfig)
local Format = require(ReplicatedStorage.Shared.Core.Format)
local Beat = require(ReplicatedStorage.Shared.Core.Beat)
local Levels = require(ReplicatedStorage.Shared.Core.Levels)
local Motion = require(script.Parent.Parent.Fx.Motion)
local Vfx = require(script.Parent.Parent.Fx.Vfx)
local Screens = require(script.Parent.Parent.Ui.Screens)
local Sound = require(script.Parent.SoundController)

local TR = Config.Training
local BEAT = TR.Beat
local player = Players.LocalPlayer

local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromHex("FFC93C")
-- where a rep's "+N" rises from: the screen's middle, a little over the trainee's head
local POP_HEIGHT = 0.36
-- how long an answered Gravity Chamber note takes to pop and fade on the Hit ring
local NOTE_POP_SECONDS = 0.2
local GREEN = Color3.fromHex("48D687")
local CYAN = Color3.fromHex("5FD8FF")
local PALE = Color3.fromHex("BFE9FF")
local JADE = Color3.fromHex("5CF0B4")
local GREY = Color3.fromHex("8A8FB8")
local MISS = Color3.fromHex("FF7A7A")
local DIM = Color3.fromHex("2A2F78")
local SEGS = 20 -- the Focus ring's segments (UI v5.7)
local TAP_GREEN = Color3.fromHex("46F08A")
local TRACK_INK = Color3.fromHex("0B0D2B") -- the Focus ring's track as the tree ships it
local FOV = 70

type Live = {
	court: number,
	row: any, -- the Training.Grounds row
	id: string,
	hold: boolean, -- a held game (breath): press, let go on the beat
	game: string, -- the picture: "ring", "breath", "sweep", "reflex", "rhythm", "charge"
	rests: number?, -- a game with gaps: one beat in every hand of this many is a rest
	lanes: number?, -- a reflex game: how many lanes; the input names one
	laneTrack: AnimationTrack?, -- the answer clip playing over the loop
	start: number, -- server time the session began at
	seed: number,
	beat: number, -- seconds between beats
	focus: number,
	awake: number, -- server time the awakening ends at
	judged: number, -- the last beat an input was graded for
	-- rhythm: the notes just answered (beat -> server time and colour): each pops and fades on the Hit ring
	pops: { [number]: { at: number, colour: Color3 } },
	grades: { [number]: string }, -- what this client graded each beat, until its rep has landed
	landed: number, -- the last beat whose rep has been shown
	combo: number,
	pressAt: number?, -- server time the current hold began at
	piece: Model?, -- the ground's set piece on the plot
	stand: CFrame, -- where the trainee stands, facing
	inward: number, -- +1 / -1: the world X side of the court that faces the walkway
	track: AnimationTrack?, -- the training loop
	awakeTrack: AnimationTrack?,
	finishTrack: AnimationTrack?,
	marks: { RBXScriptConnection },
	wasAwake: boolean,
}

local TrainingController = Knit.CreateController({
	Name = "TrainingController",
	_live = nil :: Live?,
	-- the lens of the shot the camera is on (or moving to)
	_fov = FOV,
	_warned = false,
	_tapGloss = nil :: ColorSequence?,
	_levelStamp = 0,
	_popSide = 1,
})

local function character(): (Model?, Humanoid?, BasePart?)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	return c, h, if r and r:IsA("BasePart") then r else nil
end

local function gui(): ScreenGui?
	local pg = player:FindFirstChildOfClass("PlayerGui")
	local g = pg and pg:FindFirstChild("TrainingBar")
	return if g and g:IsA("ScreenGui") then g else nil
end

local function find(name: string): GuiObject?
	local g = gui()
	local o = g and g:FindFirstChild(name, true)
	return if o and o:IsA("GuiObject") then o else nil
end

local function child(parent: Instance?, name: string): GuiObject?
	local o = parent and parent:FindFirstChild(name)
	return if o and o:IsA("GuiObject") then o else nil
end

-- colour a frame the UI build painted with a gradient (its own colour then multiplies it)
local function paint(frame: GuiObject, colour: Color3)
	local gradient = frame:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(colour:Lerp(WHITE, 0.4), colour)
		frame.BackgroundColor3 = WHITE
	else
		frame.BackgroundColor3 = colour
	end
end

-- --------------------------------------------------------------- camera --

-- The two framings of a ground: training and awakened. The ring sits right of centre on the HUD,
-- so every shot aims a little right of the trainee: they stand in the left third, clear of it.
function TrainingController:_shot(live: Live, awake: boolean): (CFrame, number)
	local at = live.stand.Position
	local forward = live.stand.LookVector
	local side = Vector3.new(live.inward, 0, 0)
	local eye: Vector3, look: Vector3, fov: number
	if live.game == "rhythm" then
		-- push-ups: side-on and LOW, the whole plank in profile along the floor
		if awake then
			-- they float up and so does everything loose: back and up
			-- (no further out: the pylon on the camera's side then stands in the shot)
			eye = at + side * 9.6 + forward * 0.4 + Vector3.new(0, 2.2, 0)
			look = at + forward * 0.4 + Vector3.new(0, 3.9, 0)
			fov = 72
		else
			eye = at + side * 9 + forward * 0.4 + Vector3.new(0, 1.5, 0)
			look = at + forward * 0.4 + Vector3.new(0, 1.5, 0)
			fov = FOV
		end
	elseif live.game == "charge" then
		-- the orb overhead: from the front, below eye level, hero and orb both in the shot
		if awake then
			-- the orb is enormous: well back, looking up at it
			-- (from the far side of the walkway: on its own side the notice board stood in the shot)
			eye = at + forward * 15 - side * 3.2 + Vector3.new(0, 1.6, 0)
			look = at + Vector3.new(0, 7.6, 0)
			fov = 74
		else
			eye = at + forward * 12.5 + side * 1.0 + Vector3.new(0, 2.2, 0)
			look = at + Vector3.new(0, 5.0, 0)
			fov = FOV
		end
	elseif live.lanes then
		-- on the peak, facing out, the three rods behind and above them: from the front and from
		-- BELOW eye level, so the rods' tips and the sky are in the shot
		-- (well to one side: straight on, the middle rod stood hidden behind the trainee)
		if awake then
			eye = at + forward * 11.5 + side * 3.6 + Vector3.new(0, 2.2, 0)
			look = at + Vector3.new(0, 5.4, 0)
			fov = 70
		else
			eye = at + forward * 12 + side * 3.6 + Vector3.new(0, 1.6, 0)
			look = at + Vector3.new(0, 5.6, 0)
			fov = 72
		end
	elseif live.hold then
		-- seated under the falls, facing out: from the front, the water behind them
		if awake then
			-- they float 1.6 up and the falls open: back and up, the whole column in frame
			eye = at + forward * 13 + side * 1.2 + Vector3.new(0, 3.2, 0)
			look = at + Vector3.new(0, 4.6, 0)
			fov = 66
		else
			-- (straight on: from the side the trainee hid the falls instead of sitting in them)
			eye = at + forward * 9.5 + side * 0.8 + Vector3.new(0, 2.6, 0)
			look = at + Vector3.new(0, 2.6, 0)
			fov = FOV
		end
	else
		-- striking: side-on, a touch toward the target, so every punch reads in profile
		if awake then
			eye = at + side * 7.2 + forward * 1.9 + Vector3.new(0, 2.2, 0)
			look = at + forward * 1.5 + Vector3.new(0, 3.3, 0)
			fov = 62
		else
			eye = at + side * 9 + forward * 1.6 + Vector3.new(0, 3.4, 0)
			look = at + forward * 1.1 + Vector3.new(0, 3.3, 0)
			fov = FOV
		end
	end
	local aim = CFrame.lookAt(eye, look)
	return CFrame.lookAt(eye, look + aim.RightVector * (if awake then 1.6 else 2.6)), fov
end

function TrainingController:_frameCamera(live: Live, awake: boolean, seconds: number)
	local camera = workspace.CurrentCamera
	local cf, fov = self:_shot(live, awake)
	camera.CameraType = Enum.CameraType.Scriptable
	-- the move and the lens are two tweens: a lens push (below) must not cut the move short
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(camera, info, { CFrame = cf }):Play()
	TweenService:Create(camera, info, { FieldOfView = fov }):Play()
	self._fov = fov
end

-- A quick push of the lens on a heavy blow, back to the shot's own lens (not to whatever the
-- lens was at that instant: when the push came after the camera had started back from the
-- awakening, it froze the lens at the awakened shot's 62; seen in a play test).
function TrainingController:_punch(amount: number)
	local camera = workspace.CurrentCamera
	local rest = self._fov
	camera.FieldOfView = rest - amount
	TweenService:Create(
		camera,
		TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ FieldOfView = rest }
	):Play()
end

-- ---------------------------------------------------------------- clips --

-- the training loop, started (or started again after an awakening)
function TrainingController:_loop(live: Live)
	local _, humanoid = character()
	live.track = Motion.play(humanoid, live.row.Clip or "TrainPost", { fade = 0.25, looped = true })
end

-- keep the loop in time: the clip's reps fall on the beats (a beat is jittered, so the clip is
-- run a little faster or slower between every two beats, and put right if it has drifted)
function TrainingController:_sync(live: Live, elapsed: number)
	local track = live.track
	local marks, length = live.row.Marks, live.row.ClipSeconds
	if not track or not marks or not length or track.Length <= 0 then
		return
	end
	local clip, speed = Beat.clipAt(live.beat, elapsed, live.seed, marks, length, live.rests)
	if math.abs(track.Speed - speed) > 0.02 then
		track:AdjustSpeed(speed)
	end
	local off = math.abs(track.TimePosition - clip)
	if math.min(off, length - off) > 0.12 then
		track.TimePosition = clip
	end
end

-- the reps whose beat has come: each one lands on the ground (GroundController), as hard as
-- the grade the player got for it
function TrainingController:_land(live: Live, elapsed: number)
	for _ = 1, 4 do
		local n = live.landed + 1
		local moment = Beat.moment(live.beat, n, live.seed)
		if moment > elapsed then
			return
		end
		live.landed = n
		-- a beat that passed long ago (the awakening ran over it) is not replayed; a rest has no rep
		if elapsed - moment < 0.4 and not Beat.rest(n, live.seed, live.rests) then
			self._ground:Contact(live.piece, live.id, live.grades[n], self:_laneOf(live, n))
		end
		live.grades[n] = nil
	end
end

-- the lane beat `n` falls on (a reflex game), else nil
function TrainingController:_laneOf(live: Live, n: number): number?
	return if live.lanes then Beat.lane(n, live.seed, live.lanes) else nil
end

-- --------------------------------------------------------------- a session --

function TrainingController:_begin(session: any)
	local state = self._state.State
	local row = TR.Grounds[session.ground or 1]
	local _, _, root = character()
	if not state or not state.plot or not row or not root then
		return
	end
	local court = session.station
	local piece, id = self._ground:Piece(state.plot, court)
	local live: Live = {
		court = court,
		row = row,
		id = id or row.Id,
		hold = row.MinHold ~= nil,
		game = row.Game,
		lanes = row.Lanes,
		rests = row.Rests,
		start = session.start,
		seed = session.seed or 1,
		beat = session.beat or row.BeatSeconds,
		focus = session.focus or 0,
		awake = session.awake or 0,
		judged = 0,
		pops = {},
		grades = {},
		landed = 0,
		combo = 0,
		piece = piece,
		-- the server has stood the character on the stand point, facing: read it from the root
		stand = root.CFrame - Vector3.new(0, root.Size.Y / 2 + 2, 0),
		inward = -TR.Courts[court].Side,
		marks = {},
		wasAwake = false,
	}
	local standPart = piece and piece:FindFirstChild("Stand")
	if standPart and standPart:IsA("BasePart") then
		live.stand = standPart.CFrame
	end
	-- a session picked up midway (a respawn of the page): do not replay the beats behind us
	live.landed =
		math.max(0, Beat.nearest(live.beat, self._state:ServerNow() - live.start, live.seed) - 1)
	self._live = live
	ProximityPromptService.Enabled = false
	-- the HUD stays (owner, 2026-11-27, second review: the shop and the rest are wanted while
	-- training); only the hero bar and THROW step aside for the level bar and STOP
	if self._hud and self._hud.SetTraining then
		self._hud:SetTraining(true)
	end
	self:_frameCamera(live, false, 0.5)
	self:_loop(live)
	-- Space / gamepad A would jump (the server has already zeroed the jump): they play instead
	ContextActionService:BindActionAtPriority(
		"TrainTap",
		function(_, inputState: Enum.UserInputState)
			if inputState == Enum.UserInputState.Begin then
				self:_press()
			elseif inputState == Enum.UserInputState.End then
				self:_release()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value,
		Enum.KeyCode.Space,
		Enum.KeyCode.ButtonA
	)
	-- the HUD: the ground's name is on its board in the world, not repeated by the ring
	local title = find("StationTitle")
	if title then
		title.Visible = false
	end
	-- one picture per game, in the ring's place
	local ring, rods = find("TimingRing"), find("Rods")
	local shrink, fill = child(ring, "Shrink"), child(ring, "Fill")
	if ring then
		ring.Visible = live.game == "ring" or live.game == "breath"
	end
	for name, game in
		{ SweepMeter = "sweep", Rods = "reflex", BeatTrack = "rhythm", ChargeMeter = "charge" }
	do
		local picture = find(name)
		if picture then
			picture.Visible = live.game == game
		end
	end
	if shrink then
		shrink.Visible = not live.hold
	end
	if fill then
		fill.Visible = live.hold
	end
	if live.lanes then
		-- the rods: their buttons, and A / S / D or the arrow keys
		for lane = 1, live.lanes do
			local button = child(rods, "Rod" .. lane)
			if button and button:IsA("GuiButton") then
				table.insert(
					live.marks,
					button.Activated:Connect(function()
						self:_press(lane)
					end)
				)
			end
		end
		local keys = {
			[Enum.KeyCode.A] = 1,
			[Enum.KeyCode.Left] = 1,
			[Enum.KeyCode.S] = 2,
			[Enum.KeyCode.Up] = 2,
			[Enum.KeyCode.Down] = 2,
			[Enum.KeyCode.D] = 3,
			[Enum.KeyCode.Right] = 3,
		}
		ContextActionService:BindActionAtPriority(
			"TrainLane",
			function(_, inputState: Enum.UserInputState, input: InputObject)
				local lane = keys[input.KeyCode]
				if
					inputState == Enum.UserInputState.Begin
					and lane
					and lane <= (live.lanes or 0)
				then
					self:_press(lane)
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value,
			Enum.KeyCode.A,
			Enum.KeyCode.S,
			Enum.KeyCode.D,
			Enum.KeyCode.Left,
			Enum.KeyCode.Up,
			Enum.KeyCode.Down,
			Enum.KeyCode.Right
		)
	end
	local hint = find("TapHint")
	if hint and hint:IsA("TextLabel") then
		hint.Text = row.Hint or "TAP AS THE RING LANDS"
		hint.Visible = true
	end
	-- the Focus ring: round the TAP button, or (a game with another picture) beside that picture,
	-- smaller, round its own FOCUS dial
	local focusRing = find("FocusRing")
	if focusRing then
		local home = focusRing:GetAttribute("Home")
		if typeof(home) ~= "UDim2" then
			home = focusRing.Position
			focusRing:SetAttribute("Home", home)
		end
		local onButton = live.game == "ring" or live.game == "breath"
		local scale = focusRing:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
		scale.Parent = focusRing
		scale.Scale = if onButton then 1 else 0.62
		local dial = child(focusRing, "FocusDial")
		if dial then
			dial.Visible = not onButton
		end
		local picture: GuiObject? = nil
		for name, game in
			{ SweepMeter = "sweep", Rods = "reflex", BeatTrack = "rhythm", ChargeMeter = "charge" }
		do
			if live.game == game then
				picture = find(name)
			end
		end
		focusRing.Position = if picture
			then (home :: UDim2) + UDim2.fromOffset(picture.Size.X.Offset / 2 + 84, 0)
			else home :: UDim2
		for i = 1, SEGS do
			local seg = child(focusRing, "Seg" .. i)
			if seg then
				seg:SetAttribute("Lit", false)
			end
		end
	end
	-- the grade flashes over the game's picture, except on the beat track: there it would hide the
	-- notes on every beat, so it flashes under the track
	local flash = find("PerfectLabel")
	if flash then
		local home = flash:GetAttribute("Home")
		if typeof(home) ~= "UDim2" then
			home = flash.Position
			flash:SetAttribute("Home", home)
		end
		flash.Position = if live.game == "rhythm" then home + UDim2.fromOffset(0, 58) else home
	end
	local combo = find("Combo")
	if combo then
		combo.Visible = false
	end
end

--- True while the local player is in a training session.
function TrainingController:IsTraining(): boolean
	return self._live ~= nil
end

function TrainingController:_end()
	local live = self._live
	if not live then
		return
	end
	self._live = nil
	if self._hud and self._hud.SetTraining then
		self._hud:SetTraining(false)
	end
	for _, c in live.marks do
		c:Disconnect()
	end
	Motion.stop(live.track, 0.3)
	Motion.stop(live.awakeTrack, 0.2)
	Motion.stop(live.finishTrack, 0.2)
	Motion.stop(live.laneTrack, 0.15)
	self._ground:Mark(live.piece, 0)
	self._ground:Hold(live.piece, live.id, false)
	self._ground:Charge(live.piece, 0)
	ContextActionService:UnbindAction("TrainTap")
	ContextActionService:UnbindAction("TrainLane")
	ProximityPromptService.Enabled = true
	local camera = workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Custom
	camera.FieldOfView = FOV
	local hint = find("TapHint")
	if hint then
		hint.Visible = false
	end
end

-- ------------------------------------------------------------ awakening --

function TrainingController:_awaken(live: Live)
	local _, humanoid = character()
	live.combo = 0
	live.pressAt = nil
	Motion.stop(live.track, 0.2)
	live.track = nil
	live.awakeTrack =
		Motion.play(humanoid, live.row.AwakeClip or "", { fade = 0.25, looped = true })
	-- the flurry: every blow of the awakening clip lands on the post
	local conn = Motion.onMarker(live.awakeTrack, "Hit", function()
		if self._live == live then
			self._ground:Flurry(live.piece, live.id)
		end
	end)
	if conn then
		table.insert(live.marks, conn)
	end
	Sound:Play("focus_full", nil)
	self:_flash("AWAKENING!", 1.4)
	self:_frameCamera(live, true, 0.45)
	local combo = find("Combo")
	if combo then
		combo.Visible = false
	end
end

-- the blow that ends the awakening (Striking Post): timed so it lands as the time runs out
function TrainingController:_finisher(live: Live)
	local _, humanoid = character()
	local track = Motion.play(humanoid, live.row.FinishClip, { fade = 0.08, looped = false })
	if not track then
		return
	end
	live.finishTrack = track
	Motion.stop(live.awakeTrack, 0.1)
	live.awakeTrack = nil
	-- (the blow of a strike, or the orb leaving the hands)
	for _, marker in { "Hit", "Release" } do
		local hit = Motion.onMarker(track, marker, function()
			if self._live == live then
				self:_punch(9)
			end
		end)
		if hit then
			table.insert(live.marks, hit)
		end
	end
	track.Stopped:Once(function()
		if self._live == live and live.finishTrack == track then
			live.finishTrack = nil
			if not live.track and not live.wasAwake then
				self:_loop(live)
			end
		end
	end)
end

function TrainingController:_calm(live: Live)
	Motion.stop(live.awakeTrack, 0.3)
	live.awakeTrack = nil
	if not live.finishTrack then
		self:_loop(live)
	end
	if live.game == "charge" then
		-- the orb has just left the hands: the camera follows it up, sees it burst over the court,
		-- and comes back down
		local at = live.stand.Position
		local eye = at
			+ live.stand.LookVector * 24
			- Vector3.new(live.inward, 0, 0) * 2
			+ Vector3.new(0, 1.5, 0)
		local camera = workspace.CurrentCamera
		local info = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(
			camera,
			info,
			{ CFrame = CFrame.lookAt(eye, at + Vector3.new(0, 23, 0)), FieldOfView = 74 }
		):Play()
		self._fov = 74
		task.delay(1.7, function()
			if self._live == live and not live.wasAwake then
				self:_frameCamera(live, false, 0.7)
			end
		end)
		return
	end
	self:_frameCamera(live, false, 0.6)
	if live.game == "rhythm" then
		-- gravity comes back: everything slams down
		self:_punch(8)
	end
end

-- ----------------------------------------------------------------- juice --

-- Every rep: the power icon and "+N" rise beside the trainee and fade (owner, 2026-11-27: the
-- number "should smoothly come and go and also with the icon"). RepPop is a hidden template: each
-- rep floats its own copy, so two reps close together never cut each other off.
function TrainingController:_repPop(text: string)
	local template = find("RepPop")
	local holder = template and template.Parent
	if not template or not holder then
		return
	end
	local pop = template:Clone()
	pop.Name = "RepPopLive"
	local label = pop:FindFirstChild("RepPower", true)
	local icon = pop:FindFirstChild("RepIcon", true)
	if not label or not label:IsA("TextLabel") then
		pop:Destroy()
		return
	end
	label.Text = text
	local stroke = label:FindFirstChildOfClass("UIStroke")
	-- (owner, 2026-11-29: it sat far up on the left, by a plot badge) it rises from round the middle
	-- of the screen, over the trainee, a little off centre each time and on the other side of the
	-- centre from the rep before, so two reps close together never stack
	self._popSide = -(self._popSide or 1)
	pop.AnchorPoint = Vector2.new(0.5, 0.5)
	local home =
		UDim2.new(0.5, self._popSide * math.random(24, 96), POP_HEIGHT, math.random(-22, 22))
	pop.Position = home + UDim2.fromOffset(0, 18)
	pop.Visible = true
	local scale = Instance.new("UIScale")
	scale.Scale = 0.5
	scale.Parent = pop
	pop.Parent = holder
	TweenService:Create(
		scale,
		TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
	TweenService:Create(
		pop,
		TweenInfo.new(1.0, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = home - UDim2.fromOffset(0, 54) }
	):Play()
	local fade = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.6)
	TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
	if stroke then
		TweenService:Create(stroke, fade, { Transparency = 1 }):Play()
	end
	if icon and icon:IsA("ImageLabel") then
		TweenService:Create(icon, fade, { ImageTransparency = 1 }):Play()
	end
	task.delay(1.05, function()
		pop:Destroy()
	end)
end

-- The game's centre on screen: the TAP button (ring and breath), else the game's picture.
local function centreObject(): GuiObject?
	for _, name in { "TimingRing", "SweepMeter", "Rods", "BeatTrack", "ChargeMeter" } do
		local found = find(name)
		if found and found.Visible then
			return found
		end
	end
	return nil
end

-- Where a hit's shockwaves and stars come from, in the picture's parent: its centre, except on the
-- beat track, where a note is struck on the Hit ring near its left end (owner, 2026-11-29: they burst
-- out of the middle of the track, away from the note that was hit)
local function burstAt(picture: GuiObject): UDim2
	if picture.Name == "BeatTrack" then
		local hit = picture:FindFirstChild("Hit")
		local x = if hit and hit:IsA("GuiObject") then hit.Position.X.Scale else 0.16
		return picture.Position
			+ UDim2.fromOffset((x - picture.AnchorPoint.X) * picture.Size.X.Offset, 0)
	end
	return picture.Position
end

-- Shockwaves out of the button (two on a Perfect, one on a Good) and, on a Perfect, a white flash
-- on its face and a squash.
function TrainingController:_shock(colour: Color3, perfect: boolean)
	local picture = centreObject()
	local holder = picture and picture.Parent
	if not picture or not holder then
		return
	end
	local face = child(find("TimingRing"), "TapFace")
	local start = if face and face.Visible
		then face.AbsoluteSize.X
		elseif picture.Name == "BeatTrack" then 56
		else 120
	for i = 1, if perfect then 2 else 1 do
		local ring = Instance.new("Frame")
		ring.Name = "Shockwave"
		ring.BackgroundTransparency = 1
		ring.AnchorPoint = Vector2.new(0.5, 0.5)
		ring.Position = burstAt(picture)
		ring.Size = UDim2.fromOffset(start, start)
		ring.ZIndex = 7
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = ring
		local stroke = Instance.new("UIStroke")
		stroke.Color = if i == 1 then colour else WHITE
		stroke.Thickness = if perfect then 10 else 6
		stroke.Parent = ring
		ring.Parent = holder
		local reach = start * (if perfect then 2.4 else 1.7) + (i - 1) * 60
		local info = TweenInfo.new(
			0.45 + 0.1 * i,
			Enum.EasingStyle.Quad,
			Enum.EasingDirection.Out,
			0,
			false,
			0.06 * (i - 1)
		)
		TweenService:Create(ring, info, { Size = UDim2.fromOffset(reach, reach) }):Play()
		TweenService:Create(stroke, info, { Transparency = 1, Thickness = 1 }):Play()
		task.delay(0.8, function()
			ring:Destroy()
		end)
	end
	if perfect and face and face.Visible then
		local glare = Instance.new("Frame")
		glare.Name = "Glare"
		glare.BackgroundColor3 = WHITE
		glare.BackgroundTransparency = 0.05
		glare.Size = UDim2.fromScale(1, 1)
		glare.ZIndex = face.ZIndex + 1
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = glare
		glare.Parent = face
		TweenService:Create(glare, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
		task.delay(0.35, function()
			glare:Destroy()
		end)
		Screens.pop(face, 1.18)
	end
end

-- A flash over the whole screen (ScreenFlash), from `alpha` to nothing in `seconds`.
function TrainingController:_screenFlash(colour: Color3, alpha: number, seconds: number)
	local flash = find("ScreenFlash")
	if not flash then
		return
	end
	flash.BackgroundColor3 = colour
	flash.BackgroundTransparency = 1 - alpha
	flash.Visible = true
	local tween = TweenService:Create(
		flash,
		TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	tween.Completed:Once(function()
		if flash.BackgroundTransparency >= 0.99 then
			flash.Visible = false
		end
	end)
	tween:Play()
end

-- A new LEVEL while training (owner, 2026-11-27: "it should do something cool, zoom in and out,
-- a flash"): the lens slams in and springs back, a white flash, LEVEL UP! over a turning sunburst
-- with the new number, a ring of stars and the power-up burst on the hero. A new TITLE has the big
-- banner as well (Pages/TrainingBar).
function TrainingController:_levelUp(level: number)
	local live = self._live
	if not live then
		return
	end
	self._levelStamp = (self._levelStamp or 0) + 1
	local stamp = self._levelStamp
	-- the lens: in hard, then out past the shot's own and back (a spring)
	local camera = workspace.CurrentCamera
	local rest = self._fov
	camera.FieldOfView = rest - 16
	local out = TweenService:Create(
		camera,
		TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ FieldOfView = rest }
	)
	out:Play()
	self:_screenFlash(WHITE, 0.75, 0.45)
	Sound:Play("level_up")
	local _, _, root = character()
	if root then
		Vfx.play("PowerUp_Burst", root)
	end
	local burst = find("LevelBurst")
	if not burst then
		return
	end
	local number = burst:FindFirstChild("LevelUpNum")
	if number and number:IsA("TextLabel") then
		number.Text = `LEVEL {level}`
	end
	local scale = burst:FindFirstChildOfClass("UIScale") or Instance.new("UIScale")
	scale.Parent = burst
	scale.Scale = 2.6
	burst.Visible = true
	for _, d in burst:GetDescendants() do
		if d:IsA("TextLabel") then
			d.TextTransparency = 0
		elseif d:IsA("UIStroke") then
			d.Transparency = 0
		elseif d:IsA("ImageLabel") then
			d.ImageTransparency = 0.35
		end
	end
	TweenService:Create(
		scale,
		TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
	local rays = burst:FindFirstChild("BurstRays")
	if rays and rays:IsA("ImageLabel") then
		rays.Rotation = 0
		TweenService:Create(rays, TweenInfo.new(1.6, Enum.EasingStyle.Linear), { Rotation = 120 })
			:Play()
	end
	-- a ring of stars out of the words
	local holder = burst.Parent
	if holder then
		local image = Screens.icon("IconStar")
		for i = 1, 16 do
			local star = Instance.new("ImageLabel")
			star.Name = "BurstStar"
			star.BackgroundTransparency = 1
			star.Image = image
			star.ImageColor3 = if i % 2 == 0 then GOLD else WHITE
			star.AnchorPoint = Vector2.new(0.5, 0.5)
			star.Size = UDim2.fromOffset(34, 34)
			star.Position = burst.Position
			star.ZIndex = 12
			star.Parent = holder
			local angle = i / 16 * math.pi * 2
			TweenService
				:Create(star, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = burst.Position
						+ UDim2.fromOffset(math.cos(angle) * 260, math.sin(angle) * 150),
					Size = UDim2.fromOffset(10, 10),
					Rotation = 180,
					ImageTransparency = 1,
				})
				:Play()
			task.delay(0.75, function()
				star:Destroy()
			end)
		end
	end
	-- hold, then up and away
	task.delay(1.1, function()
		if self._levelStamp ~= stamp then
			return
		end
		local fade = TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(scale, fade, { Scale = 1.25 }):Play()
		for _, d in burst:GetDescendants() do
			if d:IsA("TextLabel") then
				TweenService:Create(d, fade, { TextTransparency = 1 }):Play()
			elseif d:IsA("UIStroke") then
				TweenService:Create(d, fade, { Transparency = 1 }):Play()
			elseif d:IsA("ImageLabel") then
				TweenService:Create(d, fade, { ImageTransparency = 1 }):Play()
			end
		end
		task.delay(0.32, function()
			if self._levelStamp == stamp then
				burst.Visible = false
			end
		end)
	end)
end

-- A burst of stars out of the game's picture: gold for a Perfect, green for a Good.
function TrainingController:_burst(colour: Color3, count: number)
	local picture = centreObject()
	local holder = picture and picture.Parent
	if not picture or not holder then
		return
	end
	local image = Screens.icon("IconStar")
	for i = 1, count do
		local star = Instance.new("ImageLabel")
		star.Name = "BurstStar"
		star.BackgroundTransparency = 1
		star.Image = image
		star.ImageColor3 = colour
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Size = UDim2.fromOffset(30, 30)
		star.Position = burstAt(picture)
		star.ZIndex = 8
		star.Rotation = math.random(0, 360)
		star.Parent = holder
		local angle = (i / count + math.random() * 0.12) * math.pi * 2
		local reach = 80 + math.random() * 60
		local info = TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(star, info, {
			Position = burstAt(picture)
				+ UDim2.fromOffset(math.cos(angle) * reach, math.sin(angle) * reach),
			Size = UDim2.fromOffset(8, 8),
			Rotation = star.Rotation + 220,
			ImageTransparency = 1,
		}):Play()
		task.delay(0.6, function()
			star:Destroy()
		end)
	end
end

-- ---------------------------------------------------------------- input --

function TrainingController:_flash(text: string, hold: number, colour: Color3?)
	local label = find("PerfectLabel")
	if label and label:IsA("TextLabel") then
		label.Text = text
		label.TextColor3 = colour or WHITE
		label.Visible = true
		Screens.pop(label, if colour then 1.6 else 1.3)
		-- it lands with a tilt that rights itself
		label.Rotation = math.random(-9, 9)
		TweenService:Create(
			label,
			TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Rotation = 0 }
		):Play()
		task.delay(hold, function()
			if label.Text == text then
				label.Visible = false
			end
		end)
	end
end

-- a beat was graded here (the same rule the server uses): show it, keep it for the rep's landing
function TrainingController:_grade(
	live: Live,
	n: number,
	grade: string,
	gap: number,
	short: boolean
)
	live.judged = n
	if live.game == "rhythm" then
		live.pops[n] = {
			at = self._state:ServerNow(),
			colour = if grade == "perfect" then GOLD elseif grade == "good" then GREEN else MISS,
		}
	end
	local combo = find("Combo")
	if grade == "miss" then
		live.combo = 0
		if combo then
			combo.Visible = false
		end
		self:_flash(
			if short
				then (if live.lanes then "WRONG ROD" else "HOLD LONGER")
				elseif gap < 0 then "TOO EARLY"
				else "TOO LATE",
			0.4,
			MISS
		)
		return
	end
	live.combo += 1
	if n > live.landed then
		live.grades[n] = grade
	else
		-- a touch late: the rep has already landed, so its bonus lands now
		self._ground:Contact(live.piece, live.id, grade, self:_laneOf(live, n))
	end
	if not live.hold and not live.lanes then
		Sound:Play("perfect_ding", nil, {
			-- the ding climbs with the combo
			speed = 1 + 0.035 * math.min(live.combo, 12),
			volume = if grade == "perfect" then 1 else 0.6,
		})
	end
	local perfect = grade == "perfect"
	self:_flash(if perfect then "PERFECT!" else "GOOD", 0.5, if perfect then GOLD else GREEN)
	self:_burst(if perfect then GOLD else GREEN, if perfect then 14 else 5)
	-- the moment (owner, 2026-11-27: "when i tap perfectly it should do something interesting"):
	-- the button flashes and squashes, shockwaves run out of it, the camera kicks
	self:_shock(if perfect then GOLD else GREEN, perfect)
	if perfect then
		self:_punch(3.5)
	end
	if combo and combo:IsA("TextLabel") and live.combo >= 2 then
		combo.Text = `x{live.combo} COMBO`
		combo.Visible = true
		-- every fifth in a row lands bigger, with a gold flash over the screen
		local big = live.combo % 5 == 0
		Screens.pop(combo, if big then 1.7 else 1.2)
		if big then
			self:_burst(WHITE, 10)
			self:_screenFlash(GOLD, 0.55, 0.35)
		end
	end
end

-- a tap (ring, sweep), the start of a hold (breath), or an answer with a lane (reflex)
function TrainingController:_press(lane: number?)
	local live = self._live
	local now = self._state:ServerNow()
	if not live or now < live.awake then
		return
	end
	local face = child(find("TimingRing"), "TapFace")
	if face and face.Visible then
		Screens.pop(face, 0.86)
	end
	if live.lanes then
		local row = live.row
		local n, gap = Beat.upcoming(live.beat, now - live.start, live.seed, BEAT.GoodWindow)
		-- nothing is marked yet (or this beat is answered): the tap is not an answer
		if not lane or n <= live.judged or gap < -row.Lead then
			return
		end
		if self._tapRemote then
			self._tapRemote:FireServer(lane)
		end
		-- the hero reaches for that rod, right or wrong
		local _, humanoid = character()
		local clip = row.LaneClips and row.LaneClips[lane]
		if clip then
			Motion.stop(live.laneTrack, 0.05)
			live.laneTrack =
				Motion.play(humanoid, clip, { fade = 0.05, looped = false, priority = "Action2" })
		end
		local expected = Beat.lane(n, live.seed, live.lanes)
		local grade = Beat.gradeReflex(BEAT, gap, lane, expected, row.Lead, row.React)
		self:_grade(live, n, grade, gap, lane ~= expected)
		return
	end
	if live.hold then
		if not live.pressAt then
			live.pressAt = now
			if self._tapRemote then
				self._tapRemote:FireServer(true)
			end
			self._ground:Hold(live.piece, live.id, true)
		end
		return
	end
	local n, gap = Beat.upcoming(live.beat, now - live.start, live.seed, BEAT.GoodWindow)
	if n <= live.judged then
		return
	end
	if self._tapRemote then
		self._tapRemote:FireServer()
	end
	if Beat.rest(n, live.seed, live.rests) then
		-- a tap in the gap: a slip (the server takes a little Focus for it)
		live.judged = n
		live.pops[n] = { at = now, colour = MISS }
		live.combo = 0
		local combo = find("Combo")
		if combo then
			combo.Visible = false
		end
		self:_flash("REST!", 0.4, MISS)
		return
	end
	self:_grade(live, n, Beat.grade(BEAT, gap), gap, false)
end

-- the end of a hold: this is what is graded
function TrainingController:_release()
	local live = self._live
	if not live or not live.hold or not live.pressAt then
		return
	end
	local now = self._state:ServerNow()
	local held = now - live.pressAt
	live.pressAt = nil
	self._ground:Hold(live.piece, live.id, false)
	if now < live.awake then
		return
	end
	if self._tapRemote then
		self._tapRemote:FireServer(false)
	end
	local n, gap = Beat.upcoming(live.beat, now - live.start, live.seed, BEAT.GoodWindow)
	if n <= live.judged then
		return
	end
	local minHold = live.row.MinHold or 0
	self:_grade(live, n, Beat.gradeHold(BEAT, gap, held, minHold), gap, held < minHold)
end

-- the server's grade of an input: the Focus it left and when an awakening ends
function TrainingController:_graded(focus: number, awake: number)
	local live = self._live
	if not live then
		return
	end
	if focus > live.focus then
		Sound:Play(
			"stat_tick",
			nil,
			{ speed = 0.9 + 0.5 * math.clamp(focus / BEAT.FocusFull, 0, 1) }
		)
	end
	live.focus = focus
	if awake > live.awake then
		live.awake = awake
	end
end

-- ----------------------------------------------------------------- frame --

function TrainingController:_draw(live: Live, elapsed: number, awake: boolean, now: number)
	local upcoming, gap, progress = Beat.upcoming(live.beat, elapsed, live.seed, BEAT.GoodWindow)
	local ring = find("TimingRing")
	local targetScale = ((ring and ring:GetAttribute("TargetScale")) or 0.62) :: number
	local sweet = math.abs(gap) <= BEAT.PerfectWindow
	local holding = live.pressAt ~= nil
	if live.game == "charge" then
		-- the gauge: the level climbs to the gold band on the beat. Held, it is the Fill (grey when the
		-- hold began too late to count); not held, only the Marker shows where it would be
		local gauge = find("ChargeMeter")
		local fill, marker = child(gauge, "Fill"), child(gauge, "Marker")
		local sweetAt = ((gauge and gauge:GetAttribute("SweetAt")) or 0.84) :: number
		local level = if awake then sweetAt else math.min(sweetAt * progress, 0.98)
		local late = live.pressAt ~= nil
			and live.pressAt - live.start > elapsed - gap - (live.row.MinHold or 0)
		if fill then
			fill.Visible = awake or holding
			fill.Size = UDim2.new(1, -12, level, -6)
			paint(fill, if awake then GOLD elseif late then GREY elseif sweet then GREEN else JADE)
		end
		if marker then
			marker.Position = UDim2.fromScale(0.5, 1 - level)
			paint(marker, if awake then GOLD elseif sweet then GREEN else WHITE)
		end
		-- the orb over the hero grows with the hold (the show has it while awakened)
		self._ground:Charge(live.piece, if holding and not late then math.min(progress, 1.1) else 0)
	elseif live.game == "rhythm" then
		-- the notes: one per beat, riding right to left; a beat is in the Hit ring at its moment
		local track = find("BeatTrack")
		local hitAt = ((track and track:GetAttribute("HitAt")) or 0.16) :: number
		local perSecond = ((track and track:GetAttribute("PerSecond")) or 0.27) :: number
		-- every beat keeps ONE note frame (beat n -> Note((n - 1) mod 6 + 1)) for its whole ride: a frame
		-- takes a new beat only while it is hidden off the right end. (Owner, 2026-11-29: an answered note
		-- flashed back for a frame. All six frames used to move up one beat at once whenever the next beat
		-- came up, and Roblox drew one frame with only part of those writes: the answered note back on the
		-- Hit ring, a rest at full size.)
		local first = math.max(1, upcoming - 1)
		for n = first, first + 5 do
			local note = child(track, "Note" .. ((n - 1) % 6 + 1))
			if note then
				local x = hitAt + (Beat.moment(live.beat, n, live.seed) - elapsed) * perSecond
				local rest = Beat.rest(n, live.seed, live.rests)
				local stroke = note:FindFirstChildOfClass("UIStroke")
				local pop = live.pops[n]
				local popped = if pop then (now - pop.at) / NOTE_POP_SECONDS else 1
				if n <= live.judged and pop and popped < 1 and not awake then
					-- answered: it stays where it was hit, swells and fades in the grade's colour
					local hitX = hitAt
						+ (Beat.moment(live.beat, n, live.seed) - (pop.at - live.start))
							* perSecond
					local side = (if rest then 14 else 36) * (1 + 0.7 * popped)
					note.Visible = true
					note.Position = UDim2.fromScale(hitX, 0.5)
					note.Size = UDim2.fromOffset(side, side)
					note.BackgroundTransparency = 0.15 + 0.85 * popped
					if stroke then
						stroke.Transparency = popped
					end
					paint(note, pop.colour)
					continue
				end
				note.Visible = not awake and n > live.judged and x > hitAt - 0.07 and x < 1.02
				if note.Visible then
					local side = if rest then 14 else 36
					note.Position = UDim2.fromScale(x, 0.5)
					note.Size = UDim2.fromOffset(side, side)
					local fade = math.clamp((x - 0.86) / 0.14, 0, 1)
					note.BackgroundTransparency = if rest then 0.45 + 0.55 * fade else fade
					if stroke then
						stroke.Transparency = if rest then 1 else fade
					end
					paint(
						note,
						if rest then GREY elseif n == upcoming and sweet then GREEN else WHITE
					)
				end
			end
		end
		for n in live.pops do
			if n < first then
				live.pops[n] = nil
			end
		end
		local hit = child(track, "Hit")
		local stroke = hit and hit:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if awake
					or not sweet
					or Beat.rest(upcoming, live.seed, live.rests)
				then GOLD
				else GREEN
		end
	elseif live.hold then
		-- the breath: the disc swells out to the gold ring on the beat (and a little past it)
		local fill = child(ring, "Fill")
		if fill then
			local s = if awake then targetScale else targetScale * (0.16 + 0.84 * progress)
			fill.Size = UDim2.fromScale(s, s)
			fill.BackgroundTransparency = if awake then 1 elseif holding then 0.25 else 1
			paint(
				fill,
				if awake
					then GOLD
					elseif holding and sweet then GREEN
					elseif holding then CYAN
					else PALE
			)
		end
	elseif live.game == "sweep" then
		-- the needle runs along the meter and crosses the middle of the gold zone on the beat
		local meter = find("SweepMeter")
		local needle = child(meter, "Needle")
		if meter and needle then
			local sweetAt = (meter:GetAttribute("SweetAt") or 0.74) :: number
			local x = if awake then sweetAt else math.min(0.04 + (sweetAt - 0.04) * progress, 0.97)
			needle.Position = UDim2.fromScale(x, 0.5)
			paint(needle, if awake then GOLD elseif sweet then GREEN else WHITE)
		end
	elseif live.lanes then
		-- the marked rod: from Lead seconds before the strike until it has struck
		local rods = find("Rods")
		local n = Beat.upcoming(live.beat, elapsed, live.seed, BEAT.GoodWindow)
		local marked = if not awake
				and gap >= -live.row.Lead
				and gap < 0
			then Beat.lane(n, live.seed, live.lanes)
			else 0
		-- in the world too: the rod's tip crackles (it stays lit after the answer, until it strikes)
		self._ground:Mark(live.piece, marked)
		if n <= live.judged then
			marked = 0
		end
		for lane = 1, live.lanes do
			local button = child(rods, "Rod" .. lane)
			-- (the build puts the ring inside the button's face, not directly under the button)
			local mark = button and button:FindFirstChild("Mark", true)
			if mark and mark:IsA("GuiObject") then
				mark.Visible = awake or lane == marked
				local scale = mark:FindFirstChildOfClass("UIScale")
				if not scale then
					scale = Instance.new("UIScale")
					scale.Parent = mark
				end
				scale.Scale = 1 + 0.08 * math.sin(now * 18)
			end
		end
	else
		-- the ring closes on the gold target at the beat's moment; awake, it rests on it
		local shrink = child(ring, "Shrink")
		if shrink then
			local s = if awake then targetScale else 1 - (1 - targetScale) * math.min(progress, 1)
			shrink.Size = UDim2.fromScale(s, s)
			shrink.BackgroundTransparency = 1
			local stroke = shrink:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Color = if awake then GOLD elseif sweet then GREEN else WHITE
				-- a new ring fades in from the outside; an answered one is gone until the next
				stroke.Transparency = if awake
					then 0
					elseif upcoming <= live.judged then 1
					else math.clamp(1 - progress / 0.18, 0, 1)
				stroke.Thickness = if sweet and not awake then 9 else 6
			end
		end
	end
	local hint = find("TapHint")
	if hint and hint:IsA("TextLabel") then
		hint.Text = if awake
			then `AWAKENED!  x{Format.short(Beat.awakenedMult(BEAT))} POWER`
			elseif live.lanes then (if gap >= -live.row.Lead
				then "NOW!"
				else live.row.Hint or "")
			elseif not live.hold then live.row.Hint or ""
			elseif holding then "LET GO IN THE GOLD"
			elseif live.game == "charge" then live.row.Hint or "HOLD"
			else "HOLD"
	end
	-- Focus: fills with every good beat; awake, it is the time left, running down
	self._ground:Focus(live.piece, if awake then 1 else live.focus / BEAT.FocusFull)
	local text = find("FocusText")
	local fraction = if awake
		then math.clamp((live.awake - now) / BEAT.AwakeningSeconds, 0, 1)
		else math.clamp(live.focus / BEAT.FocusFull, 0, 1)
	-- the ring round the button: a segment lights as Focus passes it (the one being earned glows in
	-- part); awake, they all blaze and go out one by one with the seconds
	local focusRing = find("FocusRing")
	for i = 1, SEGS do
		local seg = child(focusRing, "Seg" .. i)
		if seg then
			local part = math.clamp(fraction * SEGS - (i - 1), 0, 1)
			local lit = part >= 1
			seg.BackgroundColor3 = if lit
				then (if awake
					then WHITE:Lerp(GOLD, 0.5 + 0.5 * math.sin(now * 14 + i * 0.6))
					else GOLD)
				else DIM:Lerp(GOLD, part * 0.5)
			seg.BackgroundTransparency = if lit or part > 0 then 0 else 0.35
			if lit and seg:GetAttribute("Lit") ~= true and not awake then
				Screens.pop(seg, 1.8)
			end
			seg:SetAttribute("Lit", lit)
		end
	end
	if text and text:IsA("TextLabel") then
		text.Visible = awake
		text.Text = `AWAKENED!  {math.max(1, math.ceil(live.awake - now))}s`
	end
	-- the button: its word and colour say what to do right now
	local face, word = child(ring, "TapFace"), child(ring, "TapWord")
	if face then
		-- the face ships a gold gloss gradient: the same gloss in green on the beat
		local gradient = face:FindFirstChildOfClass("UIGradient")
		if gradient then
			local shipped = self._tapGloss
			if not shipped then
				shipped = gradient.Color
				self._tapGloss = shipped
				-- (the gradient holds the whole colour: a coloured face under it darkens it twice)
				face.BackgroundColor3 = WHITE
			end
			-- (UI v5.8, owner 2026-11-28: the Perfect colour must stay longer and glow) green across the
			-- whole Perfect window, a lime "almost" in the Good window just before it, gold otherwise
			local armed = not awake and (holding or not live.hold) and upcoming > live.judged
			local look = if armed and sweet
				then "green"
				elseif armed and gap < 0 and -gap <= BEAT.GoodWindow then "near"
				else "gold"
			if look ~= face:GetAttribute("Look") then
				face:SetAttribute("Look", look)
				if look == "gold" then
					gradient.Color = shipped
				else
					local tint = if look == "green" then TAP_GREEN else GOLD:Lerp(TAP_GREEN, 0.55)
					local points = {}
					for _, point in shipped.Keypoints do
						-- (gold's red channel is its brightness: 1 at the top of the gloss)
						local k = point.Value.R
						table.insert(
							points,
							ColorSequenceKeypoint.new(
								point.Time,
								Color3.new(tint.R * k, tint.G * k, tint.B * k)
							)
						)
					end
					gradient.Color = ColorSequence.new(points)
				end
			end
			-- the Focus ring's dark track round the button lights up with it: the glow the player sees
			-- (a soft sprite behind the button is hidden by the button and the track)
			local track = child(find("FocusRing"), "FocusTrack")
			local trackStroke = track and track:FindFirstChildOfClass("UIStroke")
			if trackStroke then
				local pulse = 0.5 + 0.5 * math.sin(now * 16)
				trackStroke.Color = if look == "green"
					then TAP_GREEN:Lerp(WHITE, 0.25 * pulse)
					elseif look == "near" then DIM:Lerp(GOLD:Lerp(TAP_GREEN, 0.55), 0.6)
					else TRACK_INK
				trackStroke.Thickness = if look == "green" then 16 + 3 * pulse else 14
			end
			-- the glow behind the button: bright and breathing while green, faint while almost
			local glow = child(ring, "TapGlow")
			if glow and glow:IsA("ImageLabel") then
				glow.Visible = look ~= "gold"
				local pulse = 0.5 + 0.5 * math.sin(now * 16)
				glow.ImageTransparency = if look == "green" then 0.05 + 0.2 * pulse else 0.6
				-- (wide enough to show past the Focus ring's dark track round the button)
				local side = if look == "green" then 2.3 + 0.2 * pulse else 1.9
				glow.Size = UDim2.fromScale(side, side)
				glow.ImageColor3 = if look == "green" then TAP_GREEN else GOLD:Lerp(TAP_GREEN, 0.55)
			end
		end
	end
	if word and word:IsA("TextLabel") then
		word.Text = if awake
			then "MAX!"
			elseif not live.hold then "TAP!"
			elseif holding then "LET GO"
			else "HOLD"
	end
end

-- ROOM FOR THE GUIDE'S BOX (owner, 2026-11-29: the beginner guide's box sits at the bottom, nothing may be covered
-- or shrunk unreadable; on a phone a squeezed box cut its text): while Screens' bottom reserve is up (the box is
-- showing) the training game (the rings round TAP, the pictures, the hint and title over them, the grade, Focus)
-- rises just enough that a full-size box fits between it and STOP under it (the UPGRADE READY card stands right of
-- the game since UI v6.3, out of the box's way). Each item remembers what it was lifted by and where it was left, so a re-layout by the session code
-- (which sets these positions from their homes) is taken as the new base.
local GUIDE_LIFTED = {
	"FocusRing",
	"TimingRing",
	"StationTitle",
	"PerfectLabel",
	"SweepMeter",
	"Rods",
	"BeatTrack",
	"ChargeMeter",
	"TapHint",
	"FocusText",
	"Combo",
}
local GUIDE_ROOM = 130 + 2 * 10 + 6 -- GuideUi's box, its two gaps, the HUD's margin (canvas px)
-- what an item is lifted by now (0 when the session code has placed it again since)
local function liftOf(item: GuiObject): number
	local applied, left = item:GetAttribute("GuideLift"), item:GetAttribute("GuideLiftAt")
	if typeof(applied) == "number" and typeof(left) == "UDim2" and item.Position == left then
		return applied
	end
	return 0
end
-- an item's bottom edge where it stands without the lift (canvas px)
local function baseBottom(item: GuiObject): number
	return item.Position.Y.Scale * 720
		+ item.Position.Y.Offset
		+ (1 - item.AnchorPoint.Y) * item.Size.Y.Offset
		+ liftOf(item)
end
local function topOf(item: GuiObject): number
	return item.Position.Y.Scale * 720
		+ item.Position.Y.Offset
		- item.AnchorPoint.Y * item.Size.Y.Offset
end
function TrainingController:_guideRoom()
	local lift = 0
	if Screens.getBottomReserve() > 0 then
		local under = find("StopButtonCell")
		local ring, focus = find("TimingRing"), find("FocusText")
		if under and ring then
			local lowest = baseBottom(ring)
			if focus and focus.Visible then
				lowest = math.max(lowest, baseBottom(focus))
			end
			lift = math.max(0, math.ceil(lowest + GUIDE_ROOM - topOf(under)))
		end
	end
	for _, name in GUIDE_LIFTED do
		local item = find(name)
		if item then
			local done = liftOf(item)
			if done ~= lift or item:GetAttribute("GuideLiftAt") ~= item.Position then
				item.Position = item.Position + UDim2.fromOffset(0, done - lift)
				item:SetAttribute("GuideLift", lift)
				item:SetAttribute("GuideLiftAt", item.Position)
			end
		end
	end
end

function TrainingController:_frame()
	local live = self._live
	if not live then
		return
	end
	self:_guideRoom()
	local now = self._state:ServerNow()
	local elapsed = now - live.start
	local awake = now < live.awake
	-- the camera is ours for the whole session: something else that takes it and hands it back to
	-- the player (a rank or rebirth cinematic ending) is put right at once
	local camera = workspace.CurrentCamera
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		self:_frameCamera(live, awake, 0.3)
	end
	if awake and not live.wasAwake then
		live.wasAwake = true
		self:_awaken(live)
	elseif not awake and live.wasAwake then
		live.wasAwake = false
		self:_calm(live)
	end
	if awake then
		local lead = live.row.FinishAt
		if
			lead
			and live.row.FinishClip
			and live.awakeTrack
			and not live.finishTrack
			and live.awake - now <= lead
		then
			self:_finisher(live)
		end
	else
		self:_sync(live, elapsed)
		self:_land(live, elapsed)
	end
	self:_draw(live, elapsed, awake, now)
	if self._directorAuto and not awake then
		self:_directorTap(live, elapsed)
	end
end

--- DIRECTOR (plan 20, the gameplay video; TEMPORARY, Studio only, workspace attribute TFATrailer): a good
--- player's hands for the tap games (ring, sweep, rhythm): each beat is pressed inside its PERFECT window, a rest
--- is left alone. The press goes through the same path as a real tap, and the server grades it as usual.
function TrainingController:DirectorAuto(on: boolean)
	self._directorAuto = on
		and RunService:IsStudio()
		and workspace:GetAttribute("TFATrailer") == true
end

function TrainingController:_directorTap(live: any, elapsed: number)
	if live.hold or live.lanes then
		return
	end
	local n, gap = Beat.upcoming(live.beat, elapsed, live.seed, BEAT.GoodWindow)
	if n <= live.judged or Beat.rest(n, live.seed, live.rests) then
		return
	end
	if math.abs(gap) <= BEAT.PerfectWindow * 0.3 then
		self:_press()
	end
end

function TrainingController:KnitStart()
	self._state = Knit.GetController("StateController")
	self._ground = Knit.GetController("GroundController")
	self._hud = Knit.GetController("HudController")
	-- the grounds' clips, fetched now: a clip's first play otherwise waits for its download
	local clips = {}
	for _, row in TR.Grounds do
		for _, key in { "Clip", "AwakeClip", "FinishClip" } do
			if row[key] then
				table.insert(clips, row[key])
			end
		end
		for _, clip in row.LaneClips or {} do
			table.insert(clips, clip)
		end
	end
	Motion.preload(clips)
	self._tapRemote = Net.client("TrainTap")
	if self._tapRemote then
		self._tapRemote.OnClientEvent:Connect(
			function(_grade: unknown, focus: unknown, awake: unknown)
				if typeof(focus) == "number" and typeof(awake) == "number" then
					self:_graded(focus, awake)
				end
			end
		)
	end
	local exit = Net.client("TrainSet")
	self._state:Observe(function(state: any)
		local session = state and state.trainSession
		local live = self._live
		if
			session and (not live or live.court ~= session.station or live.start ~= session.start)
		then
			self:_end()
			local ok, err = pcall(function()
				self:_begin(session)
			end)
			if not ok then
				warn(`[TrainingController] start failed inert: {err}`)
			end
		elseif not session and live then
			self:_end()
		end
	end)
	-- every rep: "+N POWER" on the HUD
	local lastPower: number? = nil
	self._state.Ticked:Connect(function(_yen: number, power: number)
		if self._live and lastPower and power > lastPower then
			self:_repPop(`+{Format.short(power - lastPower)}`)
			local was, now = Levels.of(Config, lastPower), Levels.of(Config, power)
			-- a new level inside the same title (a new title raises the big banner instead)
			if now.level > was.level and now.rank == was.rank then
				self:_levelUp(now.level)
			end
		end
		lastPower = power
	end)
	local function pointer(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not self._live or processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.X then
			if exit then
				exit:FireServer(false)
			end
			return
		end
		if pointer(input) then
			local live = self._live
			if live and live.lanes then
				-- that third of the screen is that rod
				local width = workspace.CurrentCamera.ViewportSize.X
				local third =
					math.clamp(math.floor(input.Position.X / width * live.lanes) + 1, 1, live.lanes)
				self:_press(third)
			else
				self:_press()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if self._live and pointer(input) then
			self:_release()
		end
	end)
	-- Studio only: a play test driven by script cannot press keys (VirtualInputManager is closed to
	-- it), so it plays through this event: Fire("press", lane?) / Fire("release")
	if RunService:IsStudio() then
		local test = Instance.new("BindableEvent")
		test.Name = "TrainTestInput"
		test.Event:Connect(function(kind: unknown, lane: unknown)
			if kind == "press" then
				self:_press(if typeof(lane) == "number" then lane else nil)
			elseif kind == "release" then
				self:_release()
			end
		end)
		test.Parent = player
	end
	RunService.RenderStepped:Connect(function()
		if self._live then
			local ok, err = pcall(function()
				self:_frame()
			end)
			if not ok and not self._warned then
				self._warned = true
				warn(`[TrainingController] frame failed inert: {err}`)
			end
		end
	end)
	player.CharacterAdded:Connect(function()
		self:_end()
	end)
end

return TrainingController
