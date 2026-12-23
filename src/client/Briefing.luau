--!strict
-- The opening of a new game, as a player sees it (server/Opening.luau): the
-- commander's lines as subtitles, what the base does behind them, and one small
-- hint that says the next thing to do. Nobody is held still for any of it.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Kit = require(script.Parent.ScreenKit)
local Lights = require(script.Parent.Lights)
local Sounds = require(script.Parent.Sounds)

type Line = { text: string, seconds: number, cue: string? }
type Talk = { number: number, lines: { Line }, startsAt: number, canSkip: boolean }

-- As the voice of command in DutyHud.luau: warm, where EON is red.
local WARM = Color3.fromRGB(255, 226, 178)
local FADE = 0.3
local CUE_LATE = 0.6 -- somebody who joins later than this into a line misses its cue
local TICK = 0.1
-- The screen that slips, the first of these that is not dead.
local GLITCH_AT = { "SILOS", "AVIATION", "WATER", "FOOD", "POWER" }
local JUNK = { "#", "%", "/", "0", "1", "X", "?", "=", "7", ":" }

local player = Players.LocalPlayer
local Briefing = {}
local started = false

local function decode(round: Instance, name: string): any
	local value = round:GetAttribute(name)
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

-- WHAT THE BASE DOES --------------------------------------------------------------

local glitches: { [string]: { gui: SurfaceGui, bars: { Frame }, word: TextLabel } } = {}

local function glitch(room: Instance, round: Instance)
	local dead: { [string]: boolean } = {}
	for _, attribute in { "Broken", "Owned" } do
		for _, name in decode(round, attribute) or {} do
			dead[name] = true
		end
	end
	local name: string? = nil
	for _, other in GLITCH_AT do
		if not dead[other] then
			name = other
			break
		end
	end
	local stations = room:FindFirstChild("Stations")
	local station = if stations and name then stations:FindFirstChild(name) else nil
	local screen = station and station:FindFirstChild("LogScreen")
	if not name or not screen or not screen:IsA("BasePart") then
		return
	end
	local made = glitches[name]
	if not made then
		local w, h = 612, 384
		local gui = Kit.screen(screen, 120)
		gui.Name = "BriefingGlitch"
		gui.ZOffset = 3 -- over the station's own picture and its alarm (Compromise.luau)
		local back = Kit.frame(gui, 0, 0, w, h, Kit.BACK)
		back.ClipsDescendants = true
		local word = Kit.centered(back, 0, 132, w, 120, 96, Kit.RED)
		word.TextWrapped = false
		local bars: { Frame } = {}
		for index = 1, 7 do
			bars[index] = Kit.frame(back, 0, 0, w, 8, if index % 3 == 0 then Kit.RED else Kit.CYAN, 0.35)
		end
		made = { gui = gui, bars = bars, word = word }
		glitches[name] = made
	end
	local isReduced = GuiService.ReducedMotionEnabled
	made.gui.Enabled = true
	for turn = 1, 12 do
		-- It tears, says one word, and is a normal screen again.
		local isTorn = turn <= 6 and not isReduced
		for _, bar in made.bars do
			bar.Visible = isTorn
			bar.Position = UDim2.fromOffset(math.random(-60, 60), math.random(0, 370))
			bar.Size = UDim2.fromOffset(612, math.random(3, 26))
		end
		if isTorn then
			local letters = table.create(7)
			for index = 1, 7 do
				letters[index] = JUNK[math.random(#JUNK)]
			end
			made.word.Text = table.concat(letters)
		else
			made.word.Text = "HELLO"
		end
		task.wait(0.16)
	end
	made.gui.Enabled = false
end

local function cue(name: string, room: Instance, round: Instance)
	local isReduced = GuiService.ReducedMotionEnabled
	if name == "Lights" then
		if not isReduced then
			Lights.beat(0.3, 0.5)
			task.wait(0.55)
			Lights.beat(0.12, 0.9, 0.15)
		end
	elseif name == "Thud" then
		-- A deep hit a long way off.
		Sounds.play("Count")
		Cinema.shake(0.3)
	elseif name == "Glitch" then
		Sounds.play("Buzz")
		glitch(room, round)
	elseif name == "Dark" then
		Sounds.play("Breaker")
		if not isReduced then
			-- The assault puts the lights where it wants them.
			Lights.beat(0.03, 1.2, 1.2)
		end
	end
end

-- THE WORDS -----------------------------------------------------------------------

function Briefing.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	local skipRemote = round:WaitForChild("SkipBriefing") :: RemoteEvent
	local consoles = room:WaitForChild("Consoles")

	local gui = Instance.new("ScreenGui")
	gui.Name = "Briefing"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 61 -- over the bars of the way in (Cinema.luau)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")

	-- Low in the middle, above the hotbar and between the thumbs.
	local line = Kit.centered(gui, 0, 0, 100, 60, 24, WARM)
	line.AnchorPoint = Vector2.new(0.5, 1)
	line.FontFace = Kit.MEDIUM
	line.TextYAlignment = Enum.TextYAlignment.Bottom
	line.TextTransparency = 1
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(620, 60)
	limit.Parent = line
	local edge = Instance.new("UIStroke")
	edge.Color = Kit.INK
	edge.Thickness = 1.5
	edge.Transparency = 1
	edge.Parent = line

	local hint = Kit.frame(gui, 0, 0, 100, 34, Kit.INK, 0.25)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.AutomaticSize = Enum.AutomaticSize.X
	hint.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 5)
	corner.Parent = hint
	local hintText = Kit.centered(hint, 0, 0, 100, 34, 18, Kit.WHITE)
	hintText.AutomaticSize = Enum.AutomaticSize.X
	hintText.TextWrapped = false
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 14)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = hintText

	-- Big enough for a thumb, in the corner the alarms use later.
	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	skip.AnchorPoint = Vector2.new(1, 0)
	skip.Position = UDim2.new(1, -10, 0, 8)
	skip.Size = UDim2.fromOffset(110, 46)
	skip.BackgroundTransparency = 1
	skip.Selectable = false
	skip.FontFace = Kit.BOLD
	skip.TextSize = 16
	skip.TextColor3 = Kit.WHITE
	skip.TextStrokeTransparency = 0.6
	skip.Visible = false
	skip.Parent = gui

	local function lay()
		local camera = Workspace.CurrentCamera
		local isSmall = camera ~= nil and camera.ViewportSize.Y < 500
		local up = if isSmall then 74 else 104
		line.Position = UDim2.new(0.5, 0, 1, -up)
		line.Size = UDim2.new(0.7, 0, 0, 60)
		line.TextSize = if isSmall then 20 else 25
		hint.Position = UDim2.new(0.5, 0, 1, -up)
		local preferred = UserInputService.PreferredInput
		skip.Text = if preferred == Enum.PreferredInput.Touch
			then "SKIP"
			elseif preferred == Enum.PreferredInput.Gamepad then "B  SKIP"
			else "Q  SKIP"
	end

	local version = 0
	local current: Talk? = nil
	local isSkipped = false

	local function setText(isShown: boolean)
		local info = TweenInfo.new(FADE)
		TweenService:Create(line, info, { TextTransparency = if isShown then 0 else 1 }):Play()
		TweenService:Create(edge, info, { Transparency = if isShown then 0.3 else 1 }):Play()
	end

	local function play(talk: Talk)
		version += 1
		local mine = version
		current, isSkipped = talk, false
		-- True while this talk is still the one that is on.
		local function waitUntil(at: number): boolean
			while version == mine and Workspace:GetServerTimeNow() < at do
				task.wait(0.05)
			end
			return version == mine
		end
		task.spawn(function()
			local begins = talk.startsAt
			for _, said in talk.lines do
				local ends = begins + said.seconds
				local now = Workspace:GetServerTimeNow()
				-- Whoever joins late starts at the line that is on.
				if ends > now + 0.4 then
					if said.cue and now - begins < CUE_LATE then
						-- The base does it for everyone, whoever is still listening.
						task.spawn(cue, said.cue, room, round)
					end
					if said.text ~= "" and not isSkipped then
						line.Text = `“{said.text}”`
						setText(true)
					end
					if not waitUntil(ends - FADE) then
						return
					end
					setText(false)
					if not waitUntil(ends) then
						return
					end
				end
				begins = ends
			end
			if version == mine then
				current = nil
			end
		end)
	end

	local function read()
		local talk = decode(round, "Briefing")
		if talk then
			play(talk)
		else
			version += 1
			current = nil
			setText(false)
		end
	end
	round:GetAttributeChangedSignal("Briefing"):Connect(read)

	-- Somebody reading a paper wants that key for the paper.
	local wasReading = false
	local function isReading(): boolean
		local reader = player:WaitForChild("PlayerGui"):FindFirstChild("StoryReader")
		return reader ~= nil and reader:IsA("ScreenGui") and reader.Enabled
	end
	local function skipIt()
		local talk = current
		if talk and talk.canSkip and not isSkipped and skip.Visible then
			isSkipped = true
			skip.Visible = false
			setText(false)
			skipRemote:FireServer(talk.number)
		end
	end
	skip.Activated:Connect(skipIt)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or wasReading or isReading() then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonB then
			skipIt()
		end
	end)

	-- One thing at a time: where to go, and once there, what to press. Gone while
	-- somebody has the panel open.
	local function hintNow(): string
		local site = round:GetAttribute("FirstJob")
		if type(site) ~= "string" or site == "" or player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
			return ""
		end
		for _, item in decode(round, "Crises") or {} do
			if item.site == site and #item.users > 0 then
				return ""
			end
		end
		local marker = consoles:FindFirstChild(site)
		local prompt = marker and marker:FindFirstChild("CrisisPrompt")
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not marker or not marker:IsA("BasePart") or not prompt or not prompt:IsA("ProximityPrompt") then
			return ""
		elseif not root or not root:IsA("BasePart") then
			return ""
		elseif (root.Position - marker.Position).Magnitude > prompt.MaxActivationDistance then
			return `WALK TO {site}`
		end
		local preferred = UserInputService.PreferredInput
		if preferred == Enum.PreferredInput.Touch then
			return "TAP THE CONSOLE"
		elseif preferred == Enum.PreferredInput.Gamepad then
			return `PRESS {(string.gsub(prompt.GamepadKeyCode.Name, "Button", ""))}`
		end
		-- The letter on this keyboard, wherever that key is.
		local key = UserInputService:GetStringForKeyCode(prompt.KeyboardKeyCode)
		return `PRESS {if key ~= "" then key else prompt.KeyboardKeyCode.Name}`
	end

	read()
	task.spawn(function()
		while true do
			task.wait(TICK)
			wasReading = isReading()
			local text = hintNow()
			hint.Visible = text ~= ""
			hintText.Text = text
			local talk = current
			skip.Visible = talk ~= nil and talk.canSkip and not isSkipped and not player:GetAttribute("InScene")
			local isUp = talk ~= nil or text ~= "" or line.TextTransparency < 1
			if isUp then
				lay()
			end
			gui.Enabled = isUp
		end
	end)
end

return Briefing
