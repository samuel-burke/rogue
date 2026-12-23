--!strict
-- What the camera does by itself: shakes, kicks, colour hits, and the short
-- scenes that open an assault and close a round. A scene never outlasts the
-- quiet before the first trouble, any press skips it, and nobody sees one who
-- is far from the base or in a seat. With reduced motion there are no shakes
-- and no scenes.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Kit = require(script.Parent.ScreenKit)

type Shot = { from: CFrame, to: CFrame, seconds: number, view: number? }

local BASE_REACH = 60
local BAR = 0.11
local DOOR = Vector3.new(0, 5, 34)

local player = Players.LocalPlayer
local Cinema = {}

local trauma = 0
local kick = 0
local isPlaying = false
local skip = false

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
function Cinema.flash(color: Color3, seconds: number)
	if not grade or GuiService.ReducedMotionEnabled then
		return
	end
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

function Cinema.isPlaying(): boolean
	return isPlaying
end

local function look(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(from, to)
end

-- Where the server stands the crew after a win (LINE_Z in init.server.luau).
local LINE_Z = 7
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
function Cinema.start(_room: Instance, round: Instance)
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
	note.Text = "ANY KEY TO SKIP"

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

	local function canPlay(): boolean
		local root = rootPart()
		return root ~= nil
			and not isPlaying
			and not GuiService.ReducedMotionEnabled
			and not player:GetAttribute("InPanel")
			and root.Position.Magnitude < BASE_REACH
	end

	-- The rest of the screen's furniture steps aside.
	local function setList(isShown: boolean)
		local list = player.PlayerGui:FindFirstChild("CrisisList")
		for _, item in if list then list:GetChildren() else {} do
			if item:IsA("GuiObject") then
				item.Visible = isShown
			end
		end
	end

	-- Plays the shots, then hands the camera back. `words` go up on the first.
	local function play(shots: { Shot }, words: string, under: string, color: Color3)
		local camera = Workspace.CurrentCamera
		if not camera or not canPlay() then
			return
		end
		isPlaying, skip = true, false
		title.Text, line.Text = words, under
		title.TextColor3 = color
		title.TextTransparency, line.TextTransparency = 1, 1
		gui.Enabled = true
		bars(true, 0.25)
		TweenService:Create(title, TweenInfo.new(0.35), { TextTransparency = 0 }):Play()
		TweenService:Create(line, TweenInfo.new(0.8), { TextTransparency = 0 }):Play()
		setControls(false)
		setList(false)
		camera.CameraType = Enum.CameraType.Scriptable
		for _, shot in shots do
			local began = os.clock()
			while not skip and rootPart() do
				local done = math.min(1, (os.clock() - began) / shot.seconds)
				-- Slow in, slow out, never quite still.
				local eased = done * done * (3 - 2 * done)
				camera.CFrame = shot.from:Lerp(shot.to, eased)
				camera.FieldOfView = shot.view or 60
				if done >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
			if skip then
				break
			end
		end
		camera.CameraType = Enum.CameraType.Custom
		setControls(true)
		setList(true)
		Cinema.blur(10, 0.35)
		bars(false, 0.3)
		TweenService:Create(title, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		TweenService:Create(line, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
		task.wait(0.35)
		gui.Enabled = false
		isPlaying = false
	end

	UserInputService.InputBegan:Connect(function(input)
		if isPlaying and (input.UserInputType == Enum.UserInputType.Keyboard
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.Gamepad1)
		then
			skip = true
		end
	end)

	-- Each twist is introduced by where it will come from.
	local OPENINGS: { [string]: { Shot } } = {
		FIRESTORM = {
			{ from = look(Vector3.new(-34, 20, 26), Vector3.new(0, 4, -8)), to = look(Vector3.new(-16, 12, 24), Vector3.new(4, 4, -20)), seconds = 2.2 },
			{ from = look(Vector3.new(30, 3, 22), Vector3.new(14, 4, -4)), to = look(Vector3.new(24, 4, 12), Vector3.new(0, 5, -20)), seconds = 1.9, view = 48 },
		},
		["THE SWARM"] = {
			{ from = look(Vector3.new(3, 15, 78), DOOR), to = look(Vector3.new(1, 8, 48), DOOR), seconds = 2.2 },
			{ from = look(Vector3.new(0, 7, 40), Vector3.new(0, 7, 0)), to = look(Vector3.new(0, 8, 16), Vector3.new(0, 9, -26)), seconds = 1.9, view = 78 },
		},
		SIEGE = {
			{ from = look(Vector3.new(-15, 2.5, 60), DOOR), to = look(Vector3.new(-5, 3, 46), DOOR), seconds = 2.1, view = 50 },
			{ from = look(Vector3.new(0, 4, 8), DOOR), to = look(Vector3.new(0, 5, 20), DOOR), seconds = 2, view = 55 },
		},
		MELTDOWN = {
			{ from = look(Vector3.new(24, 16, 26), Vector3.new(36, 2, 4)), to = look(Vector3.new(26, 7, 16), Vector3.new(38, 3, 4)), seconds = 2.1 },
			{ from = look(Vector3.new(-26, 4, 4), Vector3.new(-38, 4, -4)), to = look(Vector3.new(-14, 5, 22), Vector3.new(0, 4, 38)), seconds = 2, view = 52 },
		},
		["HIGH WATER"] = {
			{ from = look(Vector3.new(26, 6, 14), Vector3.new(44, 5, 5)), to = look(Vector3.new(38, 5, 6), Vector3.new(60, 5, 6)), seconds = 2 },
			{ from = look(Vector3.new(47, 3, 14), Vector3.new(64, 6, 4)), to = look(Vector3.new(52, 7, 16), Vector3.new(64, 5, 2)), seconds = 2.1, view = 58 },
		},
		["LIGHTS OUT"] = {
			{ from = look(Vector3.new(0, 24, 20), Vector3.new(0, 0, 4)), to = look(Vector3.new(0, 21, 10), Vector3.new(0, 0, -6)), seconds = 2.1 },
			{ from = look(Vector3.new(-20, 6, 26), Vector3.new(0, 11, -33)), to = look(Vector3.new(-6, 7, 14), Vector3.new(0, 12, -33)), seconds = 2, view = 50 },
		},
	}

	round:GetAttributeChangedSignal("State"):Connect(function()
		local state = round:GetAttribute("State")
		if state == "Assault" then
			-- The rest of the round's news lands with this, in any order.
			task.wait(0.1)
			local ok, twist = pcall(function()
				return HttpService:JSONDecode(round:GetAttribute("Twist") :: string)
			end)
			if ok and OPENINGS[twist.name] then
				play(OPENINGS[twist.name], twist.name, twist.line, Color3.fromRGB(255, 92, 60))
			end
		elseif state == "Result" then
			task.wait(0.6)
			local root = rootPart()
			if not root then
				return
			end
			local at = root.Position + Vector3.new(0, 1.5, 0)
			local ahead = root.CFrame.LookVector
			if round:GetAttribute("Outcome") == "Win" then
				-- The server has lined the crew up in front of the wall.
				celebrate()
				local middle = Vector3.new(0, 4.6, LINE_Z)
				play({
					{ from = look(middle + Vector3.new(9, -1.6, 9), middle), to = look(middle + Vector3.new(-3, 0.4, 13), middle + Vector3.new(0, 0.6, 0)), seconds = 4.6, view = 48 },
				}, "IT HELD", (round:GetAttribute("Solution") or "") :: string, Kit.GREEN)
			else
				play({
					{ from = look(at + ahead * 5 + Vector3.new(0, 3, 0), at), to = look(Vector3.new(0, 24, 14), at), seconds = 3.6, view = 62 },
				}, "IT GOT THROUGH", (round:GetAttribute("Solution") or "") :: string, Kit.RED)
			end
		end
	end)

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
	local ownedText = "[]"
	round:GetAttributeChangedSignal("Owned"):Connect(function()
		local text = (round:GetAttribute("Owned") or "[]") :: string
		if #text > #ownedText then
			Cinema.shake(0.6)
			Cinema.flash(Color3.fromRGB(255, 70, 60), 1.4)
			Cinema.blur(16, 0.8)
		end
		ownedText = text
	end)
	round:GetAttributeChangedSignal("Struck"):Connect(function()
		Cinema.flash(Color3.fromRGB(255, 130, 110), 0.7)
		Cinema.kick(5)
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
		local power = trauma * trauma
		local t = os.clock() * 17
		camera.CFrame *= CFrame.Angles(
			math.noise(t, 1) * power * 0.09,
			math.noise(t, 2) * power * 0.09,
			math.noise(t, 3) * power * 0.12
		) * CFrame.new(math.noise(t, 4) * power * 0.7, math.noise(t, 5) * power * 0.7, 0)
		if not isPlaying then
			camera.FieldOfView += kick * dt * 8
		end
	end)
end

return Cinema
