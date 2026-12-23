--!strict
-- What the camera does by itself: shakes, kicks, colour hits, and the short
-- scenes: the start of an assault and the end of a round. The long ones, the
-- opening, the rocket and the endings, are in Scenes and use the same player.
-- A scene never outlasts the quiet before the first trouble, any press skips
-- it, and nobody sees one who is far from the base or in a seat. With reduced
-- motion there are no shakes, no flashes and no scenes, only a slow change of
-- colour. The picture never flashes more than twice a second.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Base = require(ReplicatedStorage.Shared.Base)
local Config = require(ReplicatedStorage.Shared.Config)
local Defeat = require(script.Parent.Defeat)
local Kit = require(script.Parent.ScreenKit)
local Moments = require(script.Parent.Moments)

export type Shot = {
	from: CFrame,
	to: CFrame,
	seconds: number,
	view: number?,
	viewTo: number?,
	on: BasePart?, -- from and to are measured from this, wherever it goes
	-- Looks at something that moves, this far under it, and shakes this much.
	follow: BasePart?,
	under: number?,
	rumble: number?,
}
type Scene = {
	shots: { Shot },
	words: string?,
	line: string?,
	color: Color3?,
	wordsAt: number?,
	reach: number?, -- how far from the middle of the hall it still plays
	grace: number?, -- presses this early are left over from the fight
	black: number?, -- seconds of black after the last shot
}

local BASE_REACH = 60
local WIDE_REACH = 90 -- the server room and the yard too
local FLASH_REST = 0.6
local BAR = 0.11
local DOOR = Vector3.new(0, 5, 34)

local player = Players.LocalPlayer
local Cinema = {}
Cinema.BAR = BAR

local trauma = 0
local kick = 0
local isPlaying = false
local skip = false
local skipFrom = 0

-- 0 to 1. Adds up, and dies away by itself.
function Cinema.shake(amount: number)
	trauma = math.min(1, trauma + amount)
end

-- A jolt of the lens, for a hit the player makes or takes.
function Cinema.kick(amount: number)
	kick = math.clamp(kick + amount, -12, 12)
end

local grade: ColorCorrectionEffect
local blur: BlurEffect
local flashAt = -FLASH_REST
function Cinema.flash(color: Color3, seconds: number)
	if not grade or GuiService.ReducedMotionEnabled or os.clock() - flashAt < FLASH_REST then
		return
	end
	flashAt = os.clock()
	grade.TintColor = color
	grade.Contrast = 0.25
	TweenService:Create(grade, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { TintColor = Color3.new(1, 1, 1), Contrast = 0 }):Play()
end

function Cinema.blur(size: number, seconds: number)
	if not blur or GuiService.ReducedMotionEnabled then
		return
	end
	blur.Size = size
	TweenService:Create(blur, TweenInfo.new(seconds), { Size = 0 }):Play()
end

-- Colour drains from the picture, or floods it, and comes back to where the base
-- has it: a little grey while it is close to falling.
local LOW_COLOR = -0.18
local tones = 0
local function tone(amount: number, hold: number, back: number)
	if not grade then
		return
	end
	tones += 1
	local mine = tones
	local isReduced = GuiService.ReducedMotionEnabled
	local seconds = if isReduced then 0.8 else 0.15
	TweenService:Create(grade, TweenInfo.new(seconds), { Saturation = if isReduced then amount * 0.4 else amount }):Play()
	task.delay(seconds + hold, function()
		if mine == tones then
			local rest = if Moments.isLow() then LOW_COLOR else 0
			TweenService:Create(grade, TweenInfo.new(back, Enum.EasingStyle.Sine), { Saturation = rest }):Play()
		end
	end)
end

-- What is left of a shake this frame.
local function jolt(): CFrame
	local power = trauma * trauma
	local t = os.clock() * 17
	return CFrame.Angles(
		math.noise(t, 1) * power * 0.09,
		math.noise(t, 2) * power * 0.09,
		math.noise(t, 3) * power * 0.12
	) * CFrame.new(math.noise(t, 4) * power * 0.7, math.noise(t, 5) * power * 0.7, 0)
end

function Cinema.isPlaying(): boolean
	return isPlaying
end

-- Any key, button or tap. It skips every scene.
function Cinema.isPress(input: InputObject): boolean
	local kind = input.UserInputType
	return kind == Enum.UserInputType.Keyboard
		or kind == Enum.UserInputType.MouseButton1
		or kind == Enum.UserInputType.Touch
		or kind == Enum.UserInputType.Gamepad1
end

-- The shots are framed for a wide screen. A narrow window sees more above and
-- below, so nothing is cut off at the sides.
local FRAMED_FOR = 1.45 -- width over height
local function fitted(view: number): number
	local camera = Workspace.CurrentCamera
	local size = camera.ViewportSize
	local narrow = FRAMED_FOR * size.Y / math.max(size.X, 1)
	if narrow <= 1 then
		return view
	end
	return math.min(math.deg(2 * math.atan(math.tan(math.rad(view) / 2) * narrow)), 100)
end

-- Runs the camera through one shot, for as long as `isLive` says so. `began` is
-- the os.clock() it started at, so a late start picks it up part way. `each` is
-- called every frame with the seconds into the shot. With reduced motion the
-- camera stands still where the shot would have ended.
function Cinema.shoot(shot: Shot, began: number, isLive: () -> boolean, each: ((number) -> ())?)
	local isStill = GuiService.ReducedMotionEnabled
	local view = shot.view or 60
	while isLive() do
		local camera = Workspace.CurrentCamera
		if not camera then
			RunService.RenderStepped:Wait()
			continue
		end
		local seconds = math.clamp(os.clock() - began, 0, shot.seconds)
		if each then
			each(seconds)
		end
		local done = if isStill then 1 else seconds / shot.seconds
		-- Slow in, slow out, never quite still.
		local eased = done * done * (3 - 2 * done)
		local at = shot.from:Lerp(shot.to, eased)
		if shot.on then
			at = shot.on.CFrame * at
		end
		if shot.follow then
			at = CFrame.lookAt(at.Position, shot.follow.Position - Vector3.new(0, shot.under or 0, 0))
		end
		if shot.rumble and not isStill then
			trauma = math.max(trauma, shot.rumble)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = if isStill then at else at * jolt()
		camera.Focus = camera.CFrame * CFrame.new(0, 0, -10)
		camera.FieldOfView = fitted(view + ((shot.viewTo or view) - view) * eased)
		if seconds >= shot.seconds then
			break
		end
		RunService.RenderStepped:Wait()
	end
end

-- Takes the camera, the controls and the rest of the screen for a long scene.
-- Gives back what returns them all, or nil before Cinema.start.
local takeAll: (() -> () -> ())? = nil
function Cinema.hold(): (() -> ())?
	return if takeAll then takeAll() else nil
end

-- Every one of us steps into line and faces the big wall. Gives back how much
-- further back a second row stands.
local lineUp: (() -> number)? = nil
function Cinema.lineUp(): number
	return if lineUp then lineUp() else 0
end

local function look(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(from, to)
end

-- Each twist is introduced by where it will come from.
local OPENINGS: { [string]: { Shot } } = {
	POLTERGEIST = {
		{ from = look(Vector3.new(-10, 8, 20), Vector3.new(-41, 12, 5)), to = look(Vector3.new(-26, 10, 12), Vector3.new(-41, 12, 5)), seconds = 2.1 },
		{ from = look(Vector3.new(0, 5, 24), Vector3.new(17, 4, 33)), to = look(Vector3.new(8, 5, 22), Vector3.new(17, 4, 33)), seconds = 1.9, view = 52 },
	},
	FIRESTORM = {
		{ from = look(Vector3.new(-34, 20, 26), Vector3.new(0, 4, -8)), to = look(Vector3.new(-16, 12, 24), Vector3.new(4, 4, -20)), seconds = 2.2 },
		{ from = look(Vector3.new(30, 3, 22), Vector3.new(14, 4, -4)), to = look(Vector3.new(24, 4, 12), Vector3.new(0, 5, -20)), seconds = 1.9, view = 48 },
	},
	["THE SWARM"] = {
		{ from = look(Vector3.new(3, 15, 78), DOOR), to = look(Vector3.new(1, 8, 48), DOOR), seconds = 2.2 },
		-- They stay out here now: from the door, up at where they come from.
		{ from = look(Vector3.new(6, 4, 41), Vector3.new(-10, 26, 90)), to = look(Vector3.new(2, 4.5, 45), Vector3.new(6, 34, 100)), seconds = 1.9, view = 62 },
	},
	SIEGE = {
		{ from = look(Vector3.new(-15, 2.5, 60), DOOR), to = look(Vector3.new(-5, 3, 46), DOOR), seconds = 2.1, view = 50 },
		{ from = look(Vector3.new(0, 4, 8), DOOR), to = look(Vector3.new(0, 5, 20), DOOR), seconds = 2, view = 55 },
	},
	MELTDOWN = {
		{ from = look(Vector3.new(24, 14, 16), Vector3.new(36, 2, 4)), to = look(Vector3.new(25, 7, 12), Vector3.new(37, 3, 4)), seconds = 2.1 },
		-- The way out with it.
		{ from = look(Vector3.new(-5, 4, 14), Vector3.new(0, 4, 34)), to = look(Vector3.new(-1, 4.5, 24), Vector3.new(0, 4, 44)), seconds = 2, view = 52 },
	},
	["HIGH WATER"] = {
		{ from = look(Vector3.new(26, 6, 14), Vector3.new(44, 5, 5)), to = look(Vector3.new(38, 5, 6), Vector3.new(60, 5, 6)), seconds = 2 },
		{ from = look(Vector3.new(46.5, 6.5, 15), Vector3.new(64, 6, 4)), to = look(Vector3.new(52, 7.5, 16), Vector3.new(64, 5, 2)), seconds = 2.1, view = 58 },
	},
	["LIGHTS OUT"] = {
		{ from = look(Vector3.new(0, 22.5, 20), Vector3.new(0, 0, 4)), to = look(Vector3.new(0, 21, 10), Vector3.new(0, 0, -6)), seconds = 2.1 },
		{ from = look(Vector3.new(-20, 6, 26), Vector3.new(0, 11, -33)), to = look(Vector3.new(-6, 7, 14), Vector3.new(0, 12, -33)), seconds = 2, view = 50 },
	},
}
if Config.BiggerBase then
	-- What burns first: the transformer, then the freezers' compressor.
	OPENINGS.FIRESTORM = {
		{ from = look(Vector3.new(39, -5, 26), Vector3.new(22, -14, 5)), to = look(Vector3.new(34, -12, 19), Vector3.new(20.5, -16, 5)), seconds = 2.2 },
		{ from = look(Vector3.new(-11, -14.5, -8), Vector3.new(-22, -16, -28)), to = look(Vector3.new(-16.5, -16, -15), Vector3.new(-22, -16.5, -28)), seconds = 1.9, view = 48 },
	}
	-- Across the cooling hall to the water room's doorway, and then in it.
	OPENINGS["HIGH WATER"] = {
		{ from = look(Vector3.new(-3, -13, -8), Vector3.new(14, -15, -23)), to = look(Vector3.new(8, -15, -21.5), Vector3.new(14, -15.2, -23)), seconds = 2 },
		{
			from = look(Vector3.new(46.5, 6.5, 15), Vector3.new(64, 6, 4)) + Base.WATER_SHIFT,
			to = look(Vector3.new(52, 7.5, 16), Vector3.new(64, 5, 2)) + Base.WATER_SHIFT,
			seconds = 2.1,
			view = 58,
		},
	}
end
Cinema.OPENINGS = OPENINGS

-- Where the server stands the crew after a win (LINE_Z in init.server.luau).
local LINE_Z = 7
local LINE_GAP = 3.4
local ROW, ROW_GAP = 4, 3.5 -- a big crew stands in two rows
local CHEERS = { "cheer", "dance", "dance2", "dance3", "wave", "laugh" }

local function celebrate()
	local character = Players.LocalPlayer.Character
	local animate = character and character:FindFirstChild("Animate")
	local emote = animate and animate:FindFirstChild("PlayEmote")
	if emote and emote:IsA("BindableFunction") then
		task.delay(0.5, function()
			pcall(function()
				emote:Invoke(CHEERS[math.random(#CHEERS)])
			end)
		end)
	end
end

local started = false
function Cinema.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "CinemaColor"
	grade.Parent = Lighting
	blur = Instance.new("BlurEffect")
	blur.Name = "CinemaBlur"
	blur.Size = 0
	blur.Parent = Lighting

	local gui = Instance.new("ScreenGui")
	gui.Name = "Cinema"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = 60
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local black = Color3.new()
	local top = Kit.frame(gui, 0, 0, 0, 0, black)
	local bottom = Kit.frame(gui, 0, 0, 0, 0, black)
	bottom.AnchorPoint = Vector2.new(0, 1)
	bottom.Position = UDim2.fromScale(0, 1)
	local title = Kit.text(gui, 0, 0, 100, 60, 54, Kit.WHITE)
	title.AnchorPoint = Vector2.new(0, 1)
	title.Position = UDim2.new(0.06, 0, 1 - BAR, -60)
	title.Size = UDim2.new(0.88, 0, 0, 60)
	title.TextWrapped = false
	local line = Kit.text(gui, 0, 0, 100, 28, 22, Kit.DIM)
	line.AnchorPoint = Vector2.new(0, 1)
	line.Position = UDim2.new(0.06, 0, 1 - BAR, -16)
	line.Size = UDim2.new(0.7, 0, 0, 44)
	line.TextYAlignment = Enum.TextYAlignment.Bottom
	Kit.fit(line)
	local note = Kit.text(gui, 0, 0, 100, 20, 14, Kit.DIM)
	note.AnchorPoint = Vector2.new(1, 0.5)
	note.Position = UDim2.new(0.96, 0, 1 - BAR / 2, 0)
	note.Size = UDim2.fromOffset(200, 20)
	note.TextXAlignment = Enum.TextXAlignment.Right
	local function hint()
		local preferred = UserInputService.PreferredInput
		note.Text = if preferred == Enum.PreferredInput.Touch
			then "TAP TO SKIP"
			elseif preferred == Enum.PreferredInput.Gamepad then "ANY BUTTON TO SKIP"
			else "ANY KEY TO SKIP"
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(hint)
	hint()

	-- The hard cut at the end of a lost round goes over everything.
	local coverGui = Instance.new("ScreenGui")
	coverGui.Name = "CinemaBlack"
	coverGui.ResetOnSpawn = false
	coverGui.ScreenInsets = Enum.ScreenInsets.None
	coverGui.DisplayOrder = 90
	coverGui.Enabled = false
	coverGui.Parent = player:WaitForChild("PlayerGui")
	local cover = Kit.frame(coverGui, 0, 0, 0, 0, black)
	cover.Size = UDim2.fromScale(1, 1)

	local function bars(isIn: boolean, seconds: number)
		local size = UDim2.fromScale(1, if isIn then BAR else 0)
		TweenService:Create(top, TweenInfo.new(seconds), { Size = size }):Play()
		TweenService:Create(bottom, TweenInfo.new(seconds), { Size = size }):Play()
	end

	local function setControls(isOn: boolean)
		player:SetAttribute("InScene", if isOn then nil else true)
		task.spawn(function()
			local scripts = player:FindFirstChild("PlayerScripts")
			local module = scripts and scripts:FindFirstChild("PlayerModule")
			if module and module:IsA("ModuleScript") then
				local controls = (require(module) :: any):GetControls()
				-- An open panel has its own hold on the controls.
				if not isOn then
					controls:Disable()
				elseif not player:GetAttribute("InPanel") then
					controls:Enable()
				end
			end
		end)
	end

	local function rootPart(): BasePart?
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") then
			return root
		end
		return nil
	end

	local function canPlay(reach: number): boolean
		local root = rootPart()
		return root ~= nil
			and not isPlaying
			and not GuiService.ReducedMotionEnabled
			and not player:GetAttribute("InPanel")
			and root.Position.Magnitude < reach
	end

	-- The rest of the screen's furniture steps aside. Only what was showing comes
	-- back, unless it has been put away since.
	local hidden: { GuiObject } = {}
	local function setList(isShown: boolean)
		if isShown then
			for _, item in hidden do
				item.Visible = true
			end
			table.clear(hidden)
		else
			local list = player.PlayerGui:FindFirstChild("CrisisList")
			for _, item in if list then list:GetChildren() else {} do
				if item:IsA("GuiObject") and item.Visible then
					item.Visible = false
					table.insert(hidden, item)
				end
			end
		end
		local phases = player.PlayerGui:FindFirstChild("PhaseHud")
		if phases and phases:IsA("ScreenGui") then
			phases.Enabled = isShown and ((round:GetAttribute("Phase") or 0) :: number) > 0
		end
	end

	-- Plays the shots, then hands the camera back.
	local scenes = 0
	local function play(scene: Scene)
		local camera = Workspace.CurrentCamera
		if not camera or not canPlay(scene.reach or BASE_REACH) then
			return
		end
		scenes += 1
		local mine = scenes
		isPlaying, skip = true, false
		skipFrom = os.clock() + (scene.grace or 0.5)
		-- A round that moves on takes its scene with it.
		local state = round:GetAttribute("State")
		local function isLive(): boolean
			return not skip and rootPart() ~= nil and round:GetAttribute("State") == state
		end
		title.Text, line.Text = scene.words or "", scene.line or ""
		title.TextColor3 = scene.color or Kit.WHITE
		title.TextTransparency, line.TextTransparency = 1, 1
		gui.Enabled = true
		bars(true, 0.25)
		task.delay(scene.wordsAt or 0, function()
			if isPlaying and scenes == mine and isLive() then
				TweenService:Create(title, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
				TweenService:Create(line, TweenInfo.new(0.8), { TextTransparency = 0 }):Play()
			end
		end)
		setControls(false)
		setList(false)
		for _, shot in scene.shots do
			Cinema.shoot(shot, os.clock(), isLive)
			if not isLive() then
				break
			end
		end
		local isBlack = scene.black ~= nil and isLive()
		if isBlack then
			cover.BackgroundTransparency = 0
			coverGui.Enabled = true
			gui.Enabled = false
			local back = os.clock() + (scene.black :: number)
			while os.clock() < back and isLive() do
				RunService.RenderStepped:Wait()
			end
		end
		camera.CameraType = Enum.CameraType.Custom
		setControls(true)
		setList(true)
		if isBlack then
			TweenService:Create(cover, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
			bars(false, 0)
			task.wait(0.5)
			coverGui.Enabled = false
		else
			Cinema.blur(10, 0.35)
			bars(false, 0.3)
			TweenService:Create(title, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
			TweenService:Create(line, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
			task.wait(0.35)
			gui.Enabled = false
		end
		isPlaying = false
	end

	-- Every other screen waits outside PlayerGui, so its own code can go on
	-- turning it on and off and nothing comes back that should not.
	local shelf = Instance.new("Folder")
	shelf.Name = "ScreensAside"
	shelf.Parent = player
	local KEPT = { StoryScene = true, Cinema = true, CinemaBlack = true, TouchGui = true }
	local function setScreens(isShown: boolean)
		local from: Instance = if isShown then shelf else player.PlayerGui
		local to: Instance = if isShown then player.PlayerGui else shelf
		for _, item in from:GetChildren() do
			if item:IsA("ScreenGui") and not KEPT[item.Name] and (isShown or not item.ResetOnSpawn) then
				pcall(function()
					item.Parent = to
				end)
			end
		end
	end

	takeAll = function(): () -> ()
		while isPlaying do
			skip = true -- a short scene gives way
			RunService.RenderStepped:Wait()
		end
		isPlaying = true
		scenes += 1
		local mine = scenes
		local before = Workspace.CurrentCamera
		local view = if before then before.FieldOfView else 70
		title.Text, line.Text = "", ""
		note.Visible = false -- the words on top have their own (StoryScreens.luau)
		bars(true, 0)
		gui.Enabled = true
		setControls(false)
		setScreens(false)
		ProximityPromptService.Enabled = false
		local isHeld = true
		return function()
			if not isHeld then
				return
			end
			isHeld = false
			local camera = Workspace.CurrentCamera
			if camera then
				camera.CameraType = Enum.CameraType.Custom
				camera.FieldOfView = view
			end
			ProximityPromptService.Enabled = not player:GetAttribute("InPanel")
			setScreens(true)
			setControls(true)
			bars(false, 0.3)
			isPlaying = false
			task.delay(0.35, function()
				note.Visible = true
				if scenes == mine then
					gui.Enabled = false
				end
			end)
		end
	end

	UserInputService.InputBegan:Connect(function(input)
		if isPlaying and os.clock() > skipFrom and Cinema.isPress(input) then
			skip = true
		end
	end)

	-- Long answers are on the wall and the table. A scene gets the first of it.
	local function summary(): string
		local text = (round:GetAttribute("Solution") or "") :: string
		local stop = string.find(text, ". ", 1, true)
		return if stop then string.sub(text, 1, stop) else text
	end

	-- Everyone who can be in the picture, in an order all of us agree on.
	local function crew(): { Player }
		local here = {}
		for _, other in Players:GetPlayers() do
			local body = other.Character
			local humanoid = body and body:FindFirstChildOfClass("Humanoid")
			local root = body and body:FindFirstChild("HumanoidRootPart")
			if humanoid and humanoid.Health > 0 and not humanoid.SeatPart and root and root:IsA("BasePart") and root.Position.Magnitude < WIDE_REACH then
				table.insert(here, other)
			end
		end
		table.sort(here, function(a, b)
			return a.UserId < b.UserId
		end)
		return here
	end

	-- After a loss each of us steps into place, up to four in a row, and faces
	-- the wall. The first cut hides the move.
	local function faceWall(here: { Player })
		local index = table.find(here, player)
		local root = rootPart()
		if not index or not root or not player.Character then
			return
		end
		local row = (index - 1) // ROW
		local inRow = math.min(#here - row * ROW, ROW)
		local x = ((index - 1) % ROW - (inRow - 1) / 2) * LINE_GAP
		if row > 0 and inRow % 2 == ROW % 2 then
			x += LINE_GAP / 2 -- between the shoulders of the row in front
		end
		local at = Vector3.new(x, 4, LINE_Z + row * ROW_GAP)
		player.Character:PivotTo(CFrame.lookAt(at, at - Vector3.zAxis))
		root.AssemblyLinearVelocity = Vector3.zero
	end

	lineUp = function(): number
		local here = crew()
		faceWall(here)
		return if #here > ROW then ROW_GAP else 0
	end

	-- As far out from `subject` as nothing solid is in the way.
	local function clear(subject: Vector3, from: Vector3): Vector3
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = if player.Character then { player.Character } else {}
		local along = from - subject
		local hit = Workspace:Raycast(subject, along, params)
		return if hit then subject + along.Unit * math.max(hit.Distance - 1, 1.5) else from
	end

	local function win()
		task.wait(0.6)
		-- A panel shows how it went for a moment first.
		local giveUp = os.clock() + 1.5
		while player:GetAttribute("InPanel") and os.clock() < giveUp do
			task.wait(0.05)
		end
		local root = rootPart()
		if not root then
			return
		end
		celebrate()
		local shots: { Shot }
		local station = round:GetAttribute("Station")
		if station == "PLANT" or station == "CORE" or station == "DRIVE" then
			-- Nobody was lined up for these, so it is about whoever is watching.
			local at = root.Position + Vector3.new(0, 1.2, 0)
			local ahead, right = root.CFrame.LookVector, root.CFrame.RightVector
			local from = clear(at, at + ahead * 9 + right * 5 - Vector3.new(0, 1, 0))
			local to = clear(at, at + ahead * 7 - right * 3 + Vector3.new(0, 1, 0))
			shots = { { from = look(from, at), to = look(to, at), seconds = 3.6, view = 50 } }
		else
			-- Along the faces, then back to take in the hall as its lights return.
			local many = #crew() > ROW
			local out = Vector3.new(0, 0, if many then ROW_GAP else 0)
			shots = {
				{ from = look(Vector3.new(-6.5, 3, 13.5) + out, Vector3.new(-2, 4.8, LINE_Z)), to = look(Vector3.new(5, 3.6, 13) + out, Vector3.new(1.5, 4.9, LINE_Z)), seconds = 2.4, view = if many then 56 else 44 },
				{ from = look(Vector3.new(0, 4.5, 15) + out, Vector3.new(0, 5, LINE_Z)), to = look(Vector3.new(0, 9, 26), Vector3.new(0, 8, 0)), seconds = 3, view = 56 },
			}
		end
		play({ shots = shots, words = "IT HELD", line = summary(), color = Kit.GREEN, reach = WIDE_REACH, grace = 1 })
	end

	-- The hall goes dark, the light of the wall lands on the crew, and then we
	-- see what they see. Defeat.luau has the times.
	local function lose(began: number)
		task.wait(0.6)
		while player:GetAttribute("InPanel") and os.clock() < began + 1.8 do
			task.wait(0.05)
		end
		if not canPlay(WIDE_REACH) or round:GetAttribute("State") ~= "Result" then
			return
		end
		local here = crew()
		local many = #here > ROW
		local back = if many then ROW_GAP else 0
		faceWall(here)
		-- The cards of who did what would lie over it.
		local credits = player.PlayerGui:FindFirstChild("Credits")
		if credits and credits:IsA("ScreenGui") then
			credits.Enabled = false
		end
		local faces = Defeat.EYE_AT - 0.6
		local reveal = faces + 2.4
		play({
			shots = {
				{ from = look(Vector3.new(9, 15, 31), Vector3.new(0, 6, -8)), to = look(Vector3.new(5, 12, 28), Vector3.new(0, 7, -12)), seconds = math.max(0.5, began + faces - os.clock()), view = 62 },
				{ from = look(Vector3.new(4.5, 4.4, 0), Vector3.new(0.5, 4.8, LINE_Z)), to = look(Vector3.new(2.2, 4.8, 1.2), Vector3.new(0, 4.9, LINE_Z)), seconds = reveal - faces, view = if many then 64 else 52 },
				{ from = look(Vector3.new(-5, 8.5, 21 + back), Vector3.new(0, 10, -33)), to = look(Vector3.new(-0.5, 8, 17 + back), Vector3.new(0, 12, -33)), seconds = Defeat.CUT_AT - reveal, view = 56, viewTo = 40 },
			},
			words = "IT GOT THROUGH",
			line = summary(),
			color = Kit.RED,
			wordsAt = math.max(0, began + reveal + 0.3 - os.clock()),
			reach = WIDE_REACH,
			grace = 1,
			black = Defeat.BACK_AT - Defeat.CUT_AT,
		})
		if credits and credits:IsA("ScreenGui") then
			credits.Enabled = true
		end
	end

	-- THE LAST WAY UP: the rocket's film, over the real countdown. The pictures are
	-- in Scenes/Launch.luau. This decides who sees it, and from when:
	--   in a seat of the rocket   from the first shot, or from when they sit down
	--   standing about indoors    from "Ten."
	--   everybody else            once the door has shut, when nobody can board any
	--                             more. Until then they may be running for it.
	-- Never in a car or at an open panel, and once skipped it stays away.
	local FILM_LEAD = 16 -- the film starts this long before liftoff (SceneCues)
	local STAY_FROM = 10
	local DOOR_SHUT = 2.5 -- a little after LOCK_AT in Rocket.luau
	local TOO_LATE, TOO_LATE_NEW = -3, -26 -- the second for whoever has just joined
	local NO_FIRE = -1.5 -- still dark this long after liftoff: it is not going
	local ORBIT_AT = -21 -- the ninth shot
	local STILL_FOR = 1
	local PARKED = 165.5 -- the cabin above the pad's dust, before it goes

	local flights = 0
	local function launchFilm(isNew: boolean)
		flights += 1
		local mine = flights
		task.wait(0.1) -- the clock may land after the state
		-- Scenes is built on this file, so it cannot be read at the top.
		local Scenes = (require :: any)(script.Parent.Scenes)
		local function clock(): number
			local ends = round:GetAttribute("EndsAt")
			return if type(ends) == "number" then ends else 0
		end
		local function isLit(name: string): boolean
			local rocket = Workspace:FindFirstChild("Rocket")
			local nozzle = rocket and rocket:FindFirstChild(name)
			local fire = nozzle and nozzle:FindFirstChildOfClass("PointLight")
			return fire ~= nil and fire.Enabled
		end

		local function hasLeft(): boolean
			local rocket = Workspace:FindFirstChild("Rocket")
			local ship = rocket and rocket:FindFirstChild("ShipRoot")
			local pad = rocket and rocket:FindFirstChild("PadDust")
			return ship ~= nil and pad ~= nil and ship:IsA("BasePart") and pad:IsA("BasePart") and ship.Position.Y - pad.Position.Y > PARKED + 2
		end

		-- While the state is Launch, the round's clock ends at liftoff. As the crew
		-- leaves, the server sets it again, to when they are in orbit.
		local liftoff = clock()
		if isNew and hasLeft() then
			local ends = clock()
			if ends > Workspace:GetServerTimeNow() then
				liftoff = ends - Config.ClimbSeconds
			end
		end
		local isShown, wasAboard, wasLit = false, false, false
		local at, movedAt = Vector3.zero, os.clock()
		while mine == flights and round:GetAttribute("State") == "Launch" do
			local left = liftoff - Workspace:GetServerTimeNow()
			local ends = clock()
			if liftoff == 0 and ends == 0 then
				task.wait(0.1) -- nobody has said when yet
				continue
			elseif math.abs(ends - liftoff) > 0.5 and (left > 1 or liftoff == 0) then
				-- The countdown was changed. The film starts over with the new one.
				liftoff = ends
				if isShown then
					isShown = false
					Scenes.stop()
				end
				continue
			end
			local body = player.Character
			local humanoid = body and body:FindFirstChildOfClass("Humanoid")
			local root = body and body:FindFirstChild("HumanoidRootPart")
			local seat = humanoid and humanoid.SeatPart
			local isAboard = seat ~= nil and seat.Name == "CrewSeat"
			if root and root:IsA("BasePart") and (root.Position - at).Magnitude > 0.3 then
				at, movedAt = root.Position, os.clock()
			end
			wasLit = wasLit or isLit("BoosterExhaust") or isLit("ShipExhaust")

			if isShown then
				if not isPlaying then
					-- Skipped, or over, or there was no picture. Nobody sits through this
					-- one as words on black.
					Scenes.stop()
					return
				elseif wasAboard and not isAboard and left > DOOR_SHUT then
					-- Out of the seat with time to get back in it.
					isShown = false
					Scenes.stop()
				elseif left < NO_FIRE and not wasLit then
					Scenes.stop()
					return
				elseif left < ORBIT_AT + 0.2 and ends < liftoff + 5 then
					-- Alone, it is only a flight: there is no orbit and no copy.
					Scenes.stop()
					return
				end
			elseif left < (if isNew then TOO_LATE_NEW else TOO_LATE) then
				return
			elseif
				left <= FILM_LEAD
				and not isPlaying
				and humanoid
				and humanoid.Health > 0
				and not player:GetAttribute("InPanel")
				and not (left < NO_FIRE and not wasLit)
				and not (left < ORBIT_AT + 1 and ends < liftoff + 5)
			then
				local isFree: boolean
				if isAboard then
					isFree = true
				elseif seat then
					isFree = false
				elseif left > DOOR_SHUT then
					local isIndoors = at.Z < DOOR.Z and at.Magnitude < WIDE_REACH
					isFree = left <= STAY_FROM and isIndoors and os.clock() - movedAt >= STILL_FOR
				else
					isFree = true
				end
				if isFree then
					wasAboard = isAboard
					isShown = Scenes.show("Launch", liftoff - FILM_LEAD)
					if not isShown then
						task.wait(1) -- the screens are not up yet
					end
				end
			end
			task.wait(if left > FILM_LEAD + 1 then 0.5 else 0.1)
		end
	end

	round:GetAttributeChangedSignal("State"):Connect(function()
		local state = round:GetAttribute("State")
		if state == "Assault" then
			-- The rest of the round's news lands with this, in any order.
			task.wait(0.1)
			local ok, twist = pcall(function()
				return HttpService:JSONDecode(round:GetAttribute("Twist") :: string)
			end)
			if ok and OPENINGS[twist.name] then
				play({ shots = OPENINGS[twist.name], words = twist.name, line = twist.line, color = Color3.fromRGB(255, 92, 60) })
			end
		elseif state == "Launch" then
			launchFilm(false)
		elseif state == "Result" then
			if round:GetAttribute("Outcome") == "Win" then
				win()
			else
				lose(os.clock())
			end
		end
	end)

	-- Somebody who joins while the rocket is on its way.
	if round:GetAttribute("State") == "Launch" then
		task.spawn(launchFilm, true)
	end

	-- Hits, from what the server says happened.
	local function near(point: Vector3, reach: number): number
		local camera = Workspace.CurrentCamera
		if not camera then
			return 0
		end
		return 1 - math.clamp((camera.CFrame.Position - point).Magnitude / reach, 0, 0.85)
	end
	round:GetAttributeChangedSignal("Bang"):Connect(function()
		Cinema.shake(0.55 * near(DOOR, 70))
	end)
	round:GetAttributeChangedSignal("Phase"):Connect(function()
		if ((round:GetAttribute("Phase") or 0) :: number) > 1 then
			task.wait(0.8)
			Cinema.shake(0.4)
			Cinema.flash(Color3.fromRGB(255, 150, 120), 0.9)
		end
	end)

	-- One short beat for each big moment. None of them takes the controls.
	Moments.start(round)
	Defeat.start(room, round)
	Moments.Happened:Connect(function(name: string)
		if name == "Taken" then
			-- The picture lurches in, and the colour goes out of it.
			Cinema.shake(0.6)
			Cinema.kick(-7)
			Cinema.flash(Color3.fromRGB(255, 70, 60), 1.4)
			Cinema.blur(16, 0.8)
			tone(-0.5, 0.3, 1.6)
		elseif name == "Freed" then
			-- And here it breathes out.
			Cinema.kick(5)
			Cinema.flash(Color3.fromRGB(200, 236, 255), 1)
			tone(0.25, 0.2, 1.4)
		elseif name == "Struck" then
			Cinema.flash(Color3.fromRGB(255, 130, 110), 0.7)
			Cinema.kick(5)
		elseif name == "Low" then
			-- Clear of the hit that did it.
			task.wait(1)
			Cinema.shake(0.45)
			Cinema.kick(-9)
			tone(-0.6, 0.6, 1.4)
		elseif name == "Steady" then
			tone(0, 0, 1.2)
		elseif name == "Last" then
			Cinema.shake(0.25)
			Cinema.kick(-5)
			tone(-0.35, 0.3, 1.2)
		elseif name == "Second" then
			Cinema.kick(-1.6)
		elseif name == "LastWave" then
			Cinema.shake(0.6)
			Cinema.kick(7)
			Cinema.flash(Color3.fromRGB(255, 150, 120), 1)
		end
	end)

	RunService:BindToRenderStep("RogueCinema", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera or (trauma <= 0 and math.abs(kick) < 0.05) then
			return
		end
		local reduced = GuiService.ReducedMotionEnabled
		trauma = math.max(0, trauma - dt * 1.3)
		kick *= math.exp(-7 * dt)
		if reduced or player:GetAttribute("InPanel") then
			return
		end
		-- A scene shakes its own camera, and keeps its own lens.
		if not isPlaying then
			camera.CFrame *= jolt()
			camera.FieldOfView += kick * dt * 8
		end
	end)
end

return Cinema
