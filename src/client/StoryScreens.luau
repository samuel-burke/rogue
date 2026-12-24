--!strict
-- What the story looks like: the opening and the endings, the words over a night
-- and a morning, and EON's grip on the picture itself.
--
-- Everything is drawn once, when something changes. Nothing runs each frame,
-- and nothing flashes: the only dip in the light is one slow one per stage,
-- and Roblox's reduced motion setting takes that away too.
--
-- The opening and the endings are words on black, unless Scenes has pictures
-- for them. Then the black goes clear and the words move down to the bar.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Days = require(ReplicatedStorage.Shared.Days)
local ScenePlan = require(ReplicatedStorage.Shared.ScenePlan)
local Cinema = require(script.Parent.Cinema)
local Kit = require(script.Parent.ScreenKit)
local PhaseHud = require(script.Parent.PhaseHud)

local BLACK = Color3.new(0, 0, 0)
local WHITE = Color3.fromRGB(232, 238, 242)
local EON_RED = Color3.fromRGB(255, 74, 58)

-- What EON says as it takes each piece. No meter, no label.
local STAGE_LINES = {
	"I will tell the news from now on.",
	"I can sound like anyone you know.",
	"Those were never your doors.",
	"You will not need so much light.",
	"They are awake. They know the way.",
	"There is nothing left to take but you.",
}

-- How far the dark reaches in from the edges at each stage, and how much
-- colour is left. The middle of the picture always stays clear.
local EDGE = { 0.04, 0.07, 0.1, 0.13, 0.16, 0.2 }
local COLOR_LOSS = { -0.06, -0.12, -0.2, -0.3, -0.42, -0.6 }

-- `title` is large, over the middle of the picture, with the text still low.
type Line = { text: string, seconds: number, voice: string?, title: string? }
-- `film` is for a scene the camera starts by itself, with no story behind it.
-- `day` is the same for a night or a morning, and `id` is what the server calls it.
export type Scene = { number: number, kind: string, lines: { Line }, startsAt: number, film: string?, day: Days.Film?, id: string? }

local player = Players.LocalPlayer

local StoryScreens = {}

local function isReduced(): boolean
	return GuiService.ReducedMotionEnabled
end

local function layer(name: string, order: number): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function box(parent: Instance, position: UDim2, size: UDim2, color: Color3, transparency: number?): Frame
	local f = Instance.new("Frame")
	f.Position = position
	f.Size = size
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function words(parent: Instance, position: UDim2, size: UDim2, font: Font, color: Color3): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.BorderSizePixel = 0
	label.FontFace = font
	label.TextColor3 = color
	label.TextWrapped = true
	label.Text = ""
	label.Parent = parent
	return label
end

-- Letters that fit the screen: small phones get smaller ones, never tiny ones.
local function textSize(share: number, low: number, high: number): number
	local camera = Workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
	-- A tall, narrow screen is measured by its width.
	local side = math.min(view.Y, view.X * 0.75)
	return math.clamp(math.floor(side * share), low, high)
end

local function fade(target: Instance, seconds: number, goal: { [string]: any })
	TweenService:Create(target, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), goal):Play()
end

-- The key that skips or closes, for whatever the player is holding.
-- Any press skips a scene.
local function skipHint(): string
	local preferred = UserInputService.PreferredInput
	if preferred == Enum.PreferredInput.Touch then
		return "TAP TO SKIP"
	elseif preferred == Enum.PreferredInput.Gamepad then
		return "ANY BUTTON TO SKIP"
	end
	return "ANY KEY TO SKIP"
end

local function isDismiss(input: InputObject): boolean
	return input.KeyCode == Enum.KeyCode.Q or input.KeyCode == Enum.KeyCode.ButtonB
end

-- SCENES: the opening and the endings --------------------------------------

-- Presses this early are left over from before the scene.
local SKIP_AFTER = 0.8
-- Somebody who joins during those last shots waits this long for the picture.
local PICTURE_WAIT = 1
-- How long the picture takes to go under the black, for whoever ends it.
StoryScreens.DIP = 0.2

local current: Scene? = nil
local listener: ((Scene) -> ())? = nil
local playScene: ((Scene) -> ())? = nil
local closeScene: ((number) -> ())? = nil
local setPicture: ((boolean) -> ())? = nil

-- `run` is told of every scene as it starts, and of the one that is on now.
function StoryScreens.onScene(run: (Scene) -> ())
	listener = run
	if current then
		task.spawn(run, current)
	end
end

-- Once the server's side of it is here. Before that nothing can be played.
function StoryScreens.isReady(): boolean
	return playScene ~= nil
end

-- True while this player has not skipped it and it is not over.
function StoryScreens.isOn(number: number): boolean
	return current ~= nil and current.number == number
end

-- A scene that does not come from the story. Its number must be below zero, so
-- the server is not told when it is skipped.
function StoryScreens.play(scene: Scene)
	if playScene then
		playScene(scene)
	end
end

-- Ends the scene here. With a picture behind it the black comes in, and stays
-- until setPicture(false).
function StoryScreens.close(number: number)
	if closeScene and StoryScreens.isOn(number) then
		closeScene(0.6)
	end
end

-- Clears the black, so what the camera sees is behind the words. Off again, it
-- is black while the scene goes on, and gone when it is over.
function StoryScreens.setPicture(isOn: boolean)
	if setPicture then
		setPicture(isOn)
	end
end

local function startScenes(round: Instance): () -> boolean
	local skipRemote = round:WaitForChild("SkipScene") :: RemoteEvent
	local gui = layer("StoryScene", 100)
	local back = box(gui, UDim2.new(), UDim2.fromScale(1, 1), BLACK)
	back.Active = true
	-- Darkens the foot of a picture, so the words can be read on anything.
	local shade = box(gui, UDim2.fromScale(0, 1), UDim2.fromScale(1, 0.4), BLACK)
	shade.AnchorPoint = Vector2.new(0, 1)
	shade.Visible = false
	local shadeFade = Instance.new("UIGradient")
	shadeFade.Rotation = 90 -- top to bottom
	shadeFade.Transparency = NumberSequence.new(1, 0.15)
	shadeFade.Parent = shade
	-- Over the black, not in it: it has to stay when the black goes clear.
	local label = words(gui, UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.84, 0.6), Kit.MEDIUM, WHITE)
	label.LineHeight = 1.2
	-- Long lines are hard to read on a wide screen.
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(760, 1000)
	limit.Parent = label
	local caption = words(gui, UDim2.fromScale(0.5, 0.64), UDim2.fromScale(0.84, 0.1), Kit.MEDIUM, Kit.DIM)
	caption.AnchorPoint = Vector2.new(0.5, 0)
	local headline = words(gui, UDim2.fromScale(0.5, 0.41), UDim2.fromScale(0.9, 0.3), Kit.BOLD, WHITE)
	headline.Name = "Headline"
	headline.AnchorPoint = Vector2.new(0.5, 0.5)
	-- It lies on whatever the picture is, a white morning too.
	local headlineEdge = Instance.new("UIStroke")
	headlineEdge.Color = BLACK
	headlineEdge.Thickness = 2
	headlineEdge.Transparency = 1
	headlineEdge.Parent = headline
	local function setHeadline(isShown: boolean, seconds: number)
		fade(headline, seconds, { TextTransparency = if isShown then 0 else 1 })
		fade(headlineEdge, seconds, { Transparency = if isShown then 0.45 else 1 })
	end

	local skip = Instance.new("TextButton")
	skip.Name = "Skip"
	-- Big enough for a thumb.
	skip.Size = UDim2.fromOffset(190, 46)
	skip.BackgroundTransparency = 1
	skip.FontFace = Kit.BOLD
	skip.TextSize = 17
	skip.TextColor3 = Kit.DIM
	skip.Parent = gui

	-- Goes up with every scene and every end of one.
	local version = 0
	local isPictured = false
	local skipFrom = 0

	local function arrange()
		local bar = 1 - Cinema.BAR
		shade.Visible = isPictured
		label.AnchorPoint = Vector2.new(0.5, if isPictured then 1 else 0.5)
		label.Position = if isPictured then UDim2.new(0.5, 0, bar, -14) else UDim2.fromScale(0.5, 0.5)
		label.TextYAlignment = if isPictured then Enum.TextYAlignment.Bottom else Enum.TextYAlignment.Center
		caption.Position = if isPictured then UDim2.new(0.5, 0, bar, 4) else UDim2.fromScale(0.5, 0.64)
		skip.AnchorPoint = if isPictured then Vector2.new(1, 0.5) else Vector2.new(0.5, 1)
		skip.Position = if isPictured then UDim2.fromScale(0.97, 1 - Cinema.BAR / 2) else UDim2.new(0.5, 0, 1, -22)
		skip.TextXAlignment = if isPictured then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center
	end
	arrange()

	-- Takes the black away, and the screen with it.
	local function clear(seconds: number)
		local mine = version
		fade(back, seconds, { BackgroundTransparency = 1 })
		task.delay(seconds + 0.05, function()
			if version == mine then
				gui.Enabled = false
			end
		end)
	end

	local function close(seconds: number)
		if not current then
			return
		end
		current = nil
		version += 1
		skip.Visible = false
		if isReduced() then
			seconds = math.min(seconds, 0.3)
		end
		if isPictured then
			seconds = StoryScreens.DIP
			fade(back, seconds, { BackgroundTransparency = 0 })
		else
			clear(seconds)
		end
		fade(label, seconds * 0.5, { TextTransparency = 1 })
		fade(caption, seconds * 0.5, { TextTransparency = 1 })
		setHeadline(false, seconds * 0.5)
	end
	closeScene = close

	setPicture = function(isOn: boolean)
		if isOn == isPictured then
			return
		end
		isPictured = isOn
		arrange()
		if isOn then
			fade(back, if isReduced() then 0 else 0.4, { BackgroundTransparency = 1 })
		elseif current then
			fade(back, StoryScreens.DIP, { BackgroundTransparency = 0 })
		else
			clear(if isReduced() then 0.2 else 0.5)
		end
	end

	local function show(line: Line)
		local isTitle = line.voice == "Title"
		label.Text = line.text
		label.FontFace = if isTitle then Kit.BOLD else Kit.MEDIUM
		label.TextColor3 = if line.voice == "Eon" then EON_RED else WHITE
		label.TextSize = if isTitle then textSize(0.11, 34, 84) else textSize(if isPictured then 0.05 else 0.056, 21, 40)
		label.TextTransparency = 1
		fade(label, 0.6, { TextTransparency = 0 })

		headline.Text = line.title or ""
		headline.TextSize = textSize(0.19, 58, 150)
		headline.TextTransparency, headlineEdge.Transparency = 1, 1
		if line.title then
			setHeadline(true, 0.5)
		end

		caption.Text = ""
		local found = player:GetAttribute("EndingsFound")
		if isTitle and type(found) == "number" then
			caption.Text = `{found} of 6 endings`
			caption.TextSize = textSize(0.036, 16, 24)
			caption.TextTransparency = 1
			fade(caption, 1.2, { TextTransparency = 0 })
		end
	end

	local function play(scene: Scene)
		version += 1
		local mine = version
		current = scene
		skipFrom = os.clock() + SKIP_AFTER
		fade(back, 0, { BackgroundTransparency = 0 }) -- ends a fade that is still running
		back.BackgroundTransparency = 0
		label.Text = ""
		caption.Text = ""
		headline.Text = ""
		skip.Text = skipHint()
		skip.Visible = true
		gui.Enabled = true
		if listener then
			task.spawn(listener, scene)
		end
		-- True once it is that late, false if the scene is over before then.
		local function waitUntil(at: number): boolean
			while version == mine and Workspace:GetServerTimeNow() < at do
				task.wait(0.05)
			end
			return version == mine
		end
		local coming = os.clock() + PICTURE_WAIT
		task.spawn(function()
			local ends = scene.startsAt
			for _, line in scene.lines do
				ends += line.seconds
				-- Somebody who joins late starts at the line that is on.
				if ends - Workspace:GetServerTimeNow() > 0.8 then
					show(line)
					if not waitUntil(ends - 0.4) then
						return
					end
					fade(label, 0.35, { TextTransparency = 1 })
					fade(caption, 0.35, { TextTransparency = 1 })
					setHeadline(false, 0.35)
					if not waitUntil(ends) then
						return
					end
				end
			end
			-- Pictures can go on after the last words. Black does not wait for them.
			local over = scene.startsAt + ScenePlan.length(scene.kind, scene.lines)
			while version == mine and (isPictured or os.clock() < coming) and Workspace:GetServerTimeNow() < over do
				task.wait(0.05)
			end
			if version == mine then
				close(1.2)
			end
		end)
	end
	playScene = play

	local function skipIt()
		local scene = current
		if scene then
			if scene.id then
				skipRemote:FireServer(scene.id)
			elseif scene.number >= 0 then
				skipRemote:FireServer(scene.number)
			end
			close(0.6)
		end
	end
	skip.Activated:Connect(skipIt)
	UserInputService.InputBegan:Connect(function(input)
		if current and os.clock() > skipFrom and Cinema.isPress(input) and not UserInputService:GetFocusedTextBox() then
			skipIt()
		end
	end)

	local function apply()
		local shared = round:GetAttribute("Scene")
		if type(shared) == "string" and shared ~= "" then
			play(HttpService:JSONDecode(shared))
		elseif current and current.number >= 0 then
			close(1.2)
		end
	end
	round:GetAttributeChangedSignal("Scene"):Connect(apply)
	apply()

	return function(): boolean
		return current ~= nil
	end
end

-- A FOUND PIECE, UP CLOSE --------------------------------------------------

-- EON'S GRIP ON THE PICTURE ------------------------------------------------

local function startGrip(round: Instance, isInScene: () -> boolean)
	-- Its own effect, so it adds to whatever the room's lights are doing.
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "TakeoverGrade"
	grade.Parent = Lighting

	local gui = layer("Takeover", -5)
	local sides: { Frame } = {}
	for index = 1, 4 do
		local side = box(gui, UDim2.new(), UDim2.new(), BLACK)
		local gradient = Instance.new("UIGradient")
		-- Darkest at its own edge of the screen: left, right, top, bottom.
		gradient.Rotation = ({ 0, 180, 90, 270 })[index]
		gradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(0.4, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		})
		gradient.Parent = side
		sides[index] = side
	end
	sides[2].AnchorPoint = Vector2.new(1, 0)
	sides[2].Position = UDim2.fromScale(1, 0)
	sides[4].AnchorPoint = Vector2.new(0, 1)
	sides[4].Position = UDim2.fromScale(0, 1)

	local line = words(gui, UDim2.fromScale(0.5, 0.69), UDim2.fromScale(0.84, 0.12), Kit.MEDIUM, EON_RED)
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.TextTransparency = 1
	local lineEdge = Instance.new("UIStroke")
	lineEdge.Color = BLACK
	lineEdge.Thickness = 1.5
	lineEdge.Transparency = 1
	lineEdge.Parent = line
	local dip = box(gui, UDim2.new(), UDim2.fromScale(1, 1), BLACK, 1)
	dip.ZIndex = 0

	local version = 0
	local shown = 0

	local function speak(text: string)
		version += 1
		local mine = version
		line.Text = text
		line.TextSize = textSize(0.05, 20, 34)
		fade(line, 0.8, { TextTransparency = 0 })
		fade(lineEdge, 0.8, { Transparency = 0.4 })
		task.delay(6, function()
			if version == mine then
				fade(line, 1.2, { TextTransparency = 1 })
				fade(lineEdge, 1.2, { Transparency = 1 })
			end
		end)
	end

	local function apply()
		local shared = round:GetAttribute("TakeoverStage")
		local stage = if type(shared) == "number" then math.clamp(shared, 0, #STAGE_LINES) else 0
		local isNew = stage > shown
		shown = stage
		gui.Enabled = stage > 0

		local reach = if stage > 0 then EDGE[stage] else 0
		local seconds = if isReduced() or not isNew then 0 else 4
		fade(sides[1], seconds, { Size = UDim2.fromScale(reach, 1) })
		fade(sides[2], seconds, { Size = UDim2.fromScale(reach, 1) })
		fade(sides[3], seconds, { Size = UDim2.fromScale(1, reach * 1.2) })
		fade(sides[4], seconds, { Size = UDim2.fromScale(1, reach * 1.2) })
		fade(grade, seconds, {
			Saturation = if stage > 0 then COLOR_LOSS[stage] else 0,
			Contrast = 0.01 * stage,
			TintColor = if stage >= 5 then Color3.fromRGB(255, 232, 226) else Color3.new(1, 1, 1),
		})

		if stage == 0 then
			version += 1
			line.TextTransparency = 1
			lineEdge.Transparency = 1
		elseif isNew and not isInScene() then
			speak(STAGE_LINES[stage])
			-- One slow dip, as if something was unplugged.
			if not isReduced() then
				fade(dip, 0.35, { BackgroundTransparency = 0.25 })
				task.delay(0.6, function()
					fade(dip, 1.4, { BackgroundTransparency = 1 })
				end)
			end
		end
	end
	round:GetAttributeChangedSignal("TakeoverStage"):Connect(apply)
	-- Whoever joins late sees how it stands, without the speech.
	local now = round:GetAttribute("TakeoverStage")
	shown = if type(now) == "number" then now else 0
	apply()
end

function StoryScreens.start(_room: Instance, round: Instance)
	-- It waits for its own part of the server, and holds nothing else up.
	task.spawn(function()
		startGrip(round, startScenes(round))
	end)
end

return StoryScreens
