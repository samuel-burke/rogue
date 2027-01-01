--!strict
-- The main menu: who you are, who you are with, and going in. The crew stands
-- in the command room as they are, and the buttons are down the left.
--
-- In a game it is a small button at the top for the crew's code and the way
-- out, and the choice at the end: again, or back here. The rules are in
-- shared/Crews.luau, the server's half in server/Lobby.luau.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local SoundService = game:GetService("SoundService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Crews = require(ReplicatedStorage.Shared.Crews)
local SoundLevels = require(ReplicatedStorage.Shared.SoundLevels)
local Gait = require(script.Parent.Gait)
local Logo = require(script.Parent.Logo)
local Kit = require(script.Parent.ScreenKit)
local PhaseHud = require(script.Parent.PhaseHud)

local ownCode = "" -- only this player is told (CrewSecret)
local codeChanged = Instance.new("BindableEvent")

type Member = { id: number, name: string, look: number, ready: boolean }
type Info = {
	id: number,
	code: string,
	members: { Member },
	open: boolean,
	level: number,
	most: number,
	leavesAt: number,
	gone: boolean,
}
type Listed = { id: number, lead: number, name: string, count: number, open: boolean }
type Figure = { model: Model, look: number, tag: TextLabel, ready: TextLabel }

-- The eight, in the order they are built (assets/boxy2).
local NAMES = { "COLE", "AMARA", "WREN", "OKORO", "IRIS", "GRANT", "DELGADO", "HOLT" }
-- As on the pads in server/Threat.luau.
local LEVELS = {
	{ text = "DEFCON 5", color = Color3.fromRGB(80, 150, 255) },
	{ text = "DEFCON 4", color = Color3.fromRGB(90, 215, 120) },
	{ text = "DEFCON 3", color = Color3.fromRGB(250, 210, 70) },
	{ text = "DEFCON 2", color = Color3.fromRGB(255, 80, 55) },
	{ text = "DEFCON 1", color = Color3.fromRGB(240, 242, 246) },
}
-- Where the crew stands, their backs to the wall screen.
local LINE = Vector3.new(0, 0, 14)
local GAP = 3.1
local TALL = 400 -- the menu is drawn for a screen this high

local player = Players.LocalPlayer
local Menu = {}

local round: Instance
local ask: RemoteEvent
local isOpen = false
local closed = Instance.new("BindableEvent")
local cleanups: { () -> () } = {}

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function screen(name: string, order: number): ScreenGui
	local new = Instance.new("ScreenGui")
	new.Name = name
	new.DisplayOrder = order
	new.ResetOnSpawn = false
	new.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	new.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	new.Parent = player:WaitForChild("PlayerGui")
	return new
end

-- A frame that is always `TALL` high to whatever is in it.
local function canvas(parent: ScreenGui, onFit: (() -> ())?): (Frame, () -> Vector2)
	local area = Kit.frame(parent, 0, 0, 0, 0, Kit.BACK, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = area
	local size = Vector2.new(800, TALL)
	local function fit()
		local real = parent.AbsoluteSize
		if real.X < 1 or real.Y < 1 then
			return
		end
		local by = math.clamp(math.min(real.Y / TALL, real.X / 700), 0.5, 1.8)
		size = real / by
		scale.Scale = by
		area.Size = UDim2.fromOffset(size.X, size.Y)
		if onFit then
			onFit()
		end
	end
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return area, function()
		return size
	end
end

-- A small dry click under every button (Samuel, Dec 26). The game's own sounds are not there yet
-- in the menu, so this is one of theirs by itself: Relay Clicks 15 (SoundSwap.luau, Tick).
local CLICK = 9118138693
local clickSound: Sound? = nil
local function click()
	local sound = clickSound
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "MenuClick"
		sound.SoundId = `rbxassetid://{CLICK}`
		sound.Volume = 0.4
		sound.Parent = SoundService
		clickSound = sound
	end
	assert(sound)
	sound.PlaybackSpeed = 1.1 + math.random() * 0.1
	sound.TimePosition = SoundLevels.starts(CLICK)
	sound:Play()
end

local function button(parent: Instance, x: number, y: number, w: number, h: number, size: number, text: string, onPress: () -> ()): (TextButton, UIStroke)
	local b, stroke = Kit.button(parent, x, y, w, h, size, function()
		click()
		onPress()
	end)
	b.Text = text
	b.AutoButtonColor = true
	corner(b, 5)
	return b, stroke
end

-- What the server has to say, for a moment, over everything.
local toast: ((text: string) -> ())? = nil
local function buildToast()
	local over = screen("MenuToast", 210)
	local label = Kit.centered(over, 0, 0, 10, 34, 17, Kit.WHITE)
	label.AnchorPoint = Vector2.new(0.5, 0)
	label.Position = UDim2.new(0.5, 0, 0, 12)
	label.AutomaticSize = Enum.AutomaticSize.X
	label.Size = UDim2.fromOffset(0, 34)
	label.TextWrapped = false
	label.BackgroundTransparency = 0.15
	label.BackgroundColor3 = Kit.INK
	corner(label, 5)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16)
	pad.Parent = label
	label.Visible = false
	local count = 0
	toast = function(text: string)
		count += 1
		local mine = count
		label.Text = text
		label.Visible = true
		task.delay(3.5, function()
			if mine == count then
				label.Visible = false
			end
		end)
	end
end

local function invite(code: string)
	task.spawn(function()
		local ok, can = pcall(function()
			return SocialService:CanSendGameInviteAsync(player)
		end)
		if ok and can then
			local options = Instance.new("ExperienceInviteOptions")
			options.PromptMessage = "Bring them in"
			options.LaunchData = `crew:{code}`
			if pcall(function()
				SocialService:PromptGameInvite(player, options)
			end) then
				return
			end
		end
		if toast then
			toast(`Tell them the code: {code}`)
		end
	end)
end

-- Black, with the name on it. Up while a crew is on its way. The first thing a player
-- ever sees has the same name in the same place (first/Loading.client.luau).
local function cover(parent: ScreenGui, text: string): Frame
	local f = Kit.frame(parent, 0, 0, 0, 0, Kit.BACK)
	f.Size = UDim2.fromScale(1, 1)
	f.ZIndex = 50
	local name = Logo.put(f, 420, 51)
	name.AnchorPoint = Vector2.new(0.5, 1)
	name.Position = UDim2.fromScale(0.5, 0.54)
	local line = Kit.centered(f, 0, 0, 0, 30, 16, Kit.DIM)
	line.FontFace = Kit.MEDIUM
	line.Size = UDim2.new(1, 0, 0, 30)
	line.Position = UDim2.fromScale(0, 0.54)
	line.Text = text
	line.ZIndex = 51
	return f
end

local function setTravelScreen()
	local travel = Instance.new("ScreenGui")
	travel.Name = "TravelScreen"
	travel.ScreenInsets = Enum.ScreenInsets.None
	cover(travel, "")
	pcall(function()
		TeleportService:SetTeleportGui(travel)
	end)
end

-- THE CREW IN THE ROOM ---------------------------------------------------------------

local figures: { [number]: Figure } = {}

local function dropFigure(id: number)
	local figure = figures[id]
	if figure then
		figures[id] = nil
		figure.model:Destroy()
	end
end

local function makeFigure(member: Member): Figure?
	local looks = ReplicatedStorage:FindFirstChild("Looks")
	local source = looks and looks:FindFirstChild(tostring(member.look))
	if not source or not source:IsA("Model") then
		return nil
	end
	local model = source:Clone()
	model.Name = "MenuCrew"
	local head = model:FindFirstChild("Head")
	local board = Instance.new("BillboardGui")
	board.Size = UDim2.fromOffset(150, 44)
	board.StudsOffsetWorldSpace = Vector3.new(0, 1.75, 0)
	board.LightInfluence = 0
	board.Adornee = if head and head:IsA("BasePart") then head else nil
	local tag = Kit.centered(board, 0, 0, 150, 22, 16, Kit.WHITE)
	tag.TextStrokeTransparency = 0.4
	tag.TextWrapped = false
	tag.TextTruncate = Enum.TextTruncate.AtEnd
	local ready = Kit.centered(board, 0, 22, 150, 18, 13, Kit.GREEN)
	ready.TextStrokeTransparency = 0.4
	board.ResetOnSpawn = false
	board.Parent = player:WaitForChild("PlayerGui")
	model.Destroying:Connect(function()
		board:Destroy()
	end)
	model.Parent = Workspace
	-- Each on their own leg and with their own breath.
	Gait.stand(model, member.id)
	return { model = model, look = member.look, tag = tag, ready = ready }
end

-- The leader in the middle, the rest to either side and a step back.
local FRONT = 7
local function placeOf(index: number): Vector3
	local side = if index % 2 == 0 then 1 else -1
	if index > FRONT then
		-- A second row, in the gaps of the first.
		local out = (index - FRONT - 1) // 2 + 0.5
		return LINE + Vector3.new(side * out * GAP, 0, -(FRONT // 2) * 0.7 - 1.6)
	end
	local step = index // 2
	return LINE + Vector3.new(side * step * GAP, 0, -step * 0.7)
end

local function drawFigures(info: Info)
	local here: { [number]: boolean } = {}
	for index, member in info.members do
		here[member.id] = true
		local figure = figures[member.id]
		if figure and figure.look ~= member.look then
			dropFigure(member.id)
			figure = nil :: any
		end
		if not figure then
			local new = makeFigure(member)
			if not new then
				continue
			end
			figure = new
			figures[member.id] = new
		end
		local at = placeOf(index)
		local _, size = figure.model:GetBoundingBox()
		local root = figure.model:FindFirstChild("HumanoidRootPart")
		local human = figure.model:FindFirstChildOfClass("Humanoid")
		local up = if root and root:IsA("BasePart") and human then root.Size.Y / 2 + human.HipHeight else size.Y / 2
		local stand = at + Vector3.new(0, up, 0)
		figure.model:PivotTo(CFrame.lookAt(stand, stand + Vector3.new(-at.X * 0.12, 0, 1)))
		figure.tag.Text = member.name
		figure.tag.TextColor3 = if member.id == player.UserId then Kit.WHITE else Kit.CYAN
		figure.ready.Text = if index == 1 and #info.members > 1 then "LEADS" elseif member.ready then "READY" else ""
		figure.ready.TextColor3 = if index == 1 then Kit.AMBER else Kit.GREEN
	end
	for id in figures do
		if not here[id] then
			dropFigure(id)
		end
	end
end

-- EON on the big wall behind them, watching, and enough light to see who is who.
-- A slow phone draws no lamps at all, so the air itself is brighter in here.
local AIR = Color3.fromRGB(122, 126, 138)
local function buildSet(room: Instance): (dt: number) -> ()
	local folder = Instance.new("Folder")
	folder.Name = "MenuSet"
	folder.Parent = Workspace
	local function lamp(at: Vector3, to: Vector3, color: Color3, bright: number, angle: number)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
		p.Transparency = 1
		p.Size = Vector3.one
		p.CFrame = CFrame.lookAt(at, to)
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Color = color
		light.Brightness = bright
		light.Range = 34
		light.Angle = angle
		light.Shadows = false
		light.Parent = p
		p.Parent = folder
	end
	lamp(LINE + Vector3.new(-9, 10, 13), LINE + Vector3.new(0, 3, 0), Color3.fromRGB(255, 236, 210), 2.6, 60)
	lamp(LINE + Vector3.new(9, 8, 10), LINE + Vector3.new(0, 3, 0), Color3.fromRGB(150, 190, 255), 1.3, 60)
	lamp(LINE + Vector3.new(0, 11, -11), LINE + Vector3.new(0, 4, 0), Color3.fromRGB(255, 60, 40), 5, 80)

	local wall = room:WaitForChild("MapWall", 10)
	local iris: Frame? = nil
	local rings: { UIStroke } = {}
	local eye: SurfaceGui? = nil
	if wall and wall:IsA("BasePart") then
		local new = Kit.screen(wall, 20)
		new.Name = "MenuEye"
		new.ZOffset = 5
		new.Brightness = 1.6
		eye = new
		local w, h = wall.Size.X * 20, wall.Size.Y * 20
		local back = Kit.frame(new, 0, 0, w, h, Color3.fromRGB(7, 3, 4))
		back.ClipsDescendants = true
		Kit.grid(back, w, h, 41, Color3.fromRGB(120, 20, 16))
		local function disc(size: number, color: Color3, clear: number): Frame
			local f = Kit.frame(back, w / 2, h / 2, size, size, color, clear)
			f.AnchorPoint = Vector2.new(0.5, 0.5)
			corner(f, 1000)
			return f
		end
		for index = 6, 1, -1 do
			disc(90 + index * 74, Kit.RED, 0.955)
		end
		for index = 1, 3 do
			local ring = disc(150 + index * 66, Kit.RED, 1)
			rings[index] = Kit.stroke(ring, Kit.RED, 0.35 + index * 0.15, 5 - index)
		end
		iris = disc(118, Kit.RED, 0.05)
		disc(52, Color3.fromRGB(12, 2, 2), 0)
	end
	local ambient = Lighting.Ambient
	local wander, wanderTo, nextLook = Vector2.zero, Vector2.zero, 0
	table.insert(cleanups, function()
		folder:Destroy()
		if eye then
			eye:Destroy()
		end
		Lighting.Ambient = ambient
	end)
	return function(dt: number)
		Lighting.Ambient = AIR
		if not iris then
			return
		end
		local time = os.clock()
		if time > nextLook then
			nextLook = time + 1.5 + math.random() * 3
			wanderTo = Vector2.new((math.random() - 0.5) * 90, (math.random() - 0.3) * 40)
		end
		if GuiService.ReducedMotionEnabled then
			return
		end
		wander = wander:Lerp(wanderTo, 1 - math.exp(-6 * dt))
		local pupil = iris.Parent and iris.Parent:GetChildren()
		iris.Position = UDim2.new(0.5, wander.X, 0.5, wander.Y)
		if pupil then
			local last = pupil[#pupil] :: Frame
			last.Position = UDim2.new(0.5, wander.X * 1.15, 0.5, wander.Y * 1.15)
		end
		for index, ring in rings do
			ring.Transparency = 0.45 + index * 0.1 + math.sin(time * 1.4 - index) * 0.2
		end
	end
end

-- THE MENU -------------------------------------------------------------------------

local function build(room: Instance)
	local stepSet = buildSet(room)
	local menu = screen("MainMenu", 150)
	-- To the very edge of the screen, past a phone's notch.
	local under0 = screen("MainMenuShade", 149)
	under0.ScreenInsets = Enum.ScreenInsets.None
	local shade = Kit.frame(under0, 0, 0, 0, 0, Kit.BACK)
	shade.Size = UDim2.fromScale(0.5, 1)
	local fade = Instance.new("UIGradient")
	fade.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.12),
		NumberSequenceKeypoint.new(0.55, 0.4),
		NumberSequenceKeypoint.new(1, 1),
	})
	fade.Parent = shade
	local arrange: (() -> ())? = nil
	local area, sizeOf = canvas(menu, function()
		if arrange then
			arrange()
		end
	end)

	local info: Info? = nil
	local drawer = "" -- "Crews", "Looks" or ""
	local draw: () -> ()
	local function send(action: string, value: any?)
		ask:FireServer(action, value)
	end

	-- Down the left.
	local X, W = 24, 236
	-- Its letters begin where the buttons do, and are as wide as they are.
	local wide = W * Logo.SIZE.X / Logo.WIDE
	local title = Logo.put(area, wide)
	title.Position = UDim2.fromOffset(X - wide * Logo.LEFT / Logo.SIZE.X, 78 - wide * (Logo.TOP + Logo.TALL) / Logo.SIZE.X)
	local under = Kit.text(area, X, 86, W, 20, 15, Kit.RED)
	under.Text = "EON IS AWAKE"

	local go, goStroke = button(area, X, 122, W, 56, 26, "START", function()
		local crew = info
		if not crew then
			return
		end
		if crew.leavesAt > 0 then
			send("Stop")
		elseif crew.members[1].id == player.UserId then
			send("Start")
		else
			for _, member in crew.members do
				if member.id == player.UserId then
					send("Ready", not member.ready)
				end
			end
		end
	end)
	go.BackgroundTransparency = 0
	local inviteButton = button(area, X, 188, W, 42, 17, "INVITE FRIENDS", function()
		if info then
			invite(info.code)
		end
	end)
	local crewsButton, crewsStroke = button(area, X, 238, W, 42, 17, "JOIN A CREW", function()
		drawer = if drawer == "Crews" then "" else "Crews"
		draw()
	end)
	local looksButton, looksStroke = button(area, X, 288, W, 42, 17, "", function()
		drawer = if drawer == "Looks" then "" else "Looks"
		draw()
	end)

	-- Only for somebody whose own game is still going without them (server/Lobby.luau). Then
	-- it is the first thing, and the rest moves down.
	local rejoinButton, rejoinStroke = button(area, X, 122, W, 56, 22, "REJOIN SQUAD", function()
		send("Rejoin")
	end)
	rejoinButton.BackgroundTransparency = 0
	rejoinButton.BackgroundColor3 = Kit.GREEN
	rejoinButton.TextColor3 = Kit.INK
	rejoinStroke.Color = Kit.GREEN
	local function drawRejoin()
		local canRejoin = player:GetAttribute("Rejoin") ~= nil
		rejoinButton.Visible = canRejoin
		-- A phone has no room for all five.
		inviteButton.Visible = not canRejoin
		go.Position = UDim2.fromOffset(X, if canRejoin then 188 else 122)
		crewsButton.Position = UDim2.fromOffset(X, if canRejoin then 254 else 238)
		looksButton.Position = UDim2.fromOffset(X, if canRejoin then 302 else 288)
	end
	drawRejoin()

	-- Along the bottom: the code, how many, how hard.
	local foot = Kit.frame(area, X, 0, 0, 40, Kit.INK, 1)
	local codeWord = Kit.text(foot, 0, 0, 80, 14, 12, Kit.DIM)
	codeWord.Text = "CREW CODE"
	local codeText = Kit.text(foot, 0, 13, 100, 26, 26, Kit.WHITE)
	codeText.TextWrapped = false
	local countWord = Kit.text(foot, 100, 0, 60, 14, 12, Kit.DIM)
	countWord.Text = "CREW"
	local countText = Kit.text(foot, 100, 13, 70, 26, 22, Kit.WHITE)
	countText.TextWrapped = false
	local levelHolder = Kit.frame(foot, 176, 0, 190, 40, Kit.INK, 1)
	local levelText = Kit.centered(levelHolder, 40, 0, 110, 40, 18, Kit.WHITE)
	levelText.TextWrapped = false
	local easier = button(levelHolder, 0, 1, 38, 38, 18, "<", function()
		if info then
			send("Level", info.level - 1)
		end
	end)
	local harder = button(levelHolder, 152, 1, 38, 38, 18, ">", function()
		if info then
			send("Level", info.level + 1)
		end
	end)

	-- On the right, one at a time.
	local PANEL_W = 300
	local function panel(): Frame
		local f = Kit.frame(area, 0, 0, PANEL_W, 10, Kit.INK, 0.12)
		corner(f, 8)
		Kit.stroke(f, Kit.CYAN, 0.7)
		f.Visible = false
		return f
	end
	local crewsPanel = panel()
	local codeBox = Instance.new("TextBox")
	codeBox.Size = UDim2.fromOffset(170, 44)
	codeBox.Position = UDim2.fromOffset(14, 14)
	codeBox.BackgroundColor3 = Kit.ROW
	codeBox.BorderSizePixel = 0
	codeBox.FontFace = Kit.BOLD
	codeBox.TextSize = 22
	codeBox.TextColor3 = Kit.WHITE
	codeBox.PlaceholderText = "CODE"
	codeBox.PlaceholderColor3 = Kit.DIM
	codeBox.Text = ""
	codeBox.ClearTextOnFocus = true
	codeBox.Parent = crewsPanel
	corner(codeBox, 5)
	local function useCode()
		if codeBox.Text ~= "" then
			send("Code", codeBox.Text)
			codeBox.Text = ""
		end
	end
	codeBox.FocusLost:Connect(function(isEnter: boolean)
		if isEnter then
			useCode()
		end
	end)
	button(crewsPanel, 194, 14, 92, 44, 17, "JOIN", useCode)
	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(14, 70)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.CanvasSize = UDim2.new()
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.Parent = crewsPanel
	local rows = Instance.new("UIListLayout")
	rows.Padding = UDim.new(0, 6)
	rows.SortOrder = Enum.SortOrder.LayoutOrder
	rows.Parent = list
	local findButton, findStroke = button(crewsPanel, 14, 0, 272, 40, 15, "FIND A CREW", function()
		send("Find")
	end)
	findStroke.Color = Kit.AMBER
	local openButton, openStroke = button(crewsPanel, 14, 0, 272, 40, 15, "", function()
		if info then
			send("Open", not info.open)
		end
	end)
	local leaveButton, leaveStroke = button(crewsPanel, 14, 0, 272, 40, 15, "LEAVE THIS CREW", function()
		send("Leave")
	end)
	leaveStroke.Color = Kit.RED

	local looksPanel = panel()
	local cards: { { stroke: UIStroke, view: ViewportFrame, isDrawn: boolean } } = {}
	for index, name in NAMES do
		local card, stroke = button(looksPanel, 0, 0, 10, 10, 14, "", function()
			send("Look", index)
		end)
		card.Name = name
		local view = Instance.new("ViewportFrame")
		view.Size = UDim2.new(1, 0, 1, -18)
		view.BackgroundTransparency = 1
		view.Ambient = Color3.fromRGB(215, 220, 228)
		view.LightColor = Color3.fromRGB(255, 244, 228)
		view.LightDirection = Vector3.new(0.6, -0.7, -1)
		view.ZIndex = 4
		view.Parent = card
		local word = Kit.centered(card, 0, 0, 0, 18, 12, Kit.WHITE)
		word.Size = UDim2.new(1, 0, 0, 18)
		word.Position = UDim2.new(0, 0, 1, -19)
		word.Text = name
		word.ZIndex = 5
		cards[index] = { stroke = stroke, view = view, isDrawn = false }
	end
	-- A picture of each head, once they have come in.
	local function drawCards()
		local looks = ReplicatedStorage:FindFirstChild("Looks")
		for index, card in cards do
			local source = looks and looks:FindFirstChild(tostring(index))
			local head = source and source:FindFirstChild("Head")
			if card.isDrawn or not source or not source:IsA("Model") or not head or not head:IsA("BasePart") then
				continue
			end
			card.isDrawn = true
			local model = source:Clone()
			model.Parent = card.view
			local copy = model:FindFirstChild("Head") :: BasePart
			local camera = Instance.new("Camera")
			camera.FieldOfView = 30
			local face = copy.CFrame
			camera.CFrame = CFrame.lookAt((face * CFrame.new(0.9, 0.1, -3.9)).Position, face.Position - Vector3.new(0, 0.15, 0))
			camera.Parent = card.view
			card.view.CurrentCamera = camera
		end
	end

	-- Going.
	local count = Kit.centered(area, 0, 0, 200, 110, 100, Kit.AMBER)
	count.TextStrokeTransparency = 0.5
	count.Visible = false
	local gone = cover(menu, "GOING IN")
	gone.Visible = false

	local friends: { [number]: boolean } = {}
	local asked: { [number]: boolean } = {}
	local function drawList()
		for _, item in list:GetChildren() do
			if item:IsA("GuiObject") then
				item:Destroy()
			end
		end
		local shown = 0
		for _, other in (decode(round:GetAttribute("OpenCrews")) or {}) :: { Listed } do
			if info and other.id == info.id then
				continue
			end
			if not asked[other.lead] then
				asked[other.lead] = true
				task.spawn(function()
					local ok, isFriend = pcall(function()
						return player:IsFriendsWithAsync(other.lead)
					end)
					if ok and isFriend then
						friends[other.lead] = true
						if isOpen then
							drawList()
						end
					end
				end)
			end
			local isFriend = friends[other.lead] == true
			if not isFriend and not other.open or other.count >= Crews.MOST then
				continue
			end
			shown += 1
			local row, stroke = button(list, 0, 0, 264, 42, 16, "", function()
				send("Join", other.id)
			end)
			row.LayoutOrder = if isFriend then 0 else 1
			stroke.Color = if isFriend then Kit.GREEN else Kit.CYAN
			local name = Kit.text(row, 12, 0, 190, 42, 16, Kit.WHITE)
			name.Text = other.name
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.TextWrapped = false
			name.ZIndex = 4
			local many = Kit.text(row, 206, 0, 46, 42, 15, if isFriend then Kit.GREEN else Kit.CYAN)
			many.Text = `{other.count}/{Crews.MOST}`
			many.TextXAlignment = Enum.TextXAlignment.Right
			many.ZIndex = 4
		end
		if shown == 0 then
			local none = Kit.text(list, 0, 0, 264, 42, 15, Kit.DIM)
			none.Text = "No friends or open crews right now."
		end
	end

	local function place()
		local size = sizeOf()
		foot.Position = UDim2.fromOffset(X, size.Y - 52)
		count.Position = UDim2.fromOffset((size.X - 200) / 2 + 60, size.Y / 2 - 70)
		local tall = size.Y - 32
		for _, f in { crewsPanel, looksPanel } do
			f.Position = UDim2.fromOffset(size.X - PANEL_W - 16, 16)
			f.Size = UDim2.fromOffset(PANEL_W, tall)
		end
		leaveButton.Position = UDim2.fromOffset(14, tall - 54)
		local isMany = info ~= nil and #info.members > 1
		findButton.Position = UDim2.fromOffset(14, tall - 100)
		openButton.Position = UDim2.fromOffset(14, tall - (if isMany then 100 else 54))
		list.Size = UDim2.fromOffset(272, tall - 70 - 108)
		local w, h = (PANEL_W - 28 - 8) / 2, (tall - 28 - 24) / 4
		for index in cards do
			local card = looksPanel:FindFirstChild(NAMES[index]) :: TextButton
			card.Position = UDim2.fromOffset(14 + ((index - 1) % 2) * (w + 8), 14 + ((index - 1) // 2) * (h + 8))
			card.Size = UDim2.fromOffset(w, h)
		end
	end

	arrange = place

	function draw()
		local crew = info
		if not crew then
			return
		end
		local isLeader = crew.members[1].id == player.UserId
		local own: Member = crew.members[1]
		local ready = 0
		for index, member in crew.members do
			if member.id == player.UserId then
				own = member
			end
			ready += if index > 1 and member.ready then 1 else 0
		end
		local isGoing = crew.leavesAt > 0
		if isGoing then
			drawer = ""
		end
		local color = if isGoing then Kit.RED elseif isLeader then Kit.AMBER elseif own.ready then Kit.GREEN else Kit.AMBER
		go.Text = if isGoing then "WAIT" elseif isLeader then "START" elseif own.ready then "READY" else "READY?"
		go.BackgroundColor3 = color
		go.TextColor3 = Kit.INK
		goStroke.Color = color
		under.Text = if isGoing
			then "GOING IN"
			elseif #crew.members == 1 then "EON IS AWAKE"
			elseif isLeader then `{ready} OF {#crew.members - 1} READY`
			else `{crew.members[1].name} STARTS IT`
		codeText.Text = crew.code
		countText.Text = `{#crew.members}/{Crews.MOST}`
		levelHolder.Visible = false -- the hunting day sets its own pace
		levelText.Text = LEVELS[crew.level].text
		levelText.TextColor3 = LEVELS[crew.level].color
		easier.Visible = isLeader and crew.level > 1
		harder.Visible = isLeader and crew.level < crew.most
		looksButton.Text = `CHARACTER: {NAMES[own.look]}`
		looksStroke.Color = if drawer == "Looks" then Kit.AMBER else Kit.CYAN
		crewsStroke.Color = if drawer == "Crews" then Kit.AMBER else Kit.CYAN
		crewsButton.TextColor3 = Kit.WHITE
		crewsPanel.Visible = drawer == "Crews"
		looksPanel.Visible = drawer == "Looks"
		player:SetAttribute("MenuDrawer", drawer) -- Rewards.luau keeps out of its way
		openButton.Visible = isLeader
		openButton.Text = if crew.open then "ANYONE CAN JOIN YOU" else "FRIENDS ONLY"
		openStroke.Color = if crew.open then Kit.GREEN else Kit.CYAN
		leaveButton.Visible = #crew.members > 1
		findButton.Visible = #crew.members == 1
		local taken = {}
		for _, member in crew.members do
			taken[member.look] = true
		end
		for index, card in cards do
			local isOwn = index == own.look
			-- Somebody else in the crew has it on.
			card.view.ImageTransparency = if taken[index] and not isOwn then 0.75 else 0
			card.stroke.Color = if isOwn then Kit.AMBER else Kit.CYAN
			card.stroke.Thickness = if isOwn then 3 else 1
			card.stroke.Transparency = if isOwn then 0 else 0.6
		end
		gone.Visible = crew.gone
		place()
		drawFigures(crew)
		drawCards()
	end

	local function read()
		local new = decode(player:GetAttribute("CrewInfo"))
		if new and type(new.members) == "table" and #new.members > 0 then
			new.code = ownCode
			info = new
			draw()
			drawList()
		end
	end
	local connections: { RBXScriptConnection } = {
		player:GetAttributeChangedSignal("CrewInfo"):Connect(read),
		codeChanged.Event:Connect(read),
		player:GetAttributeChangedSignal("Rejoin"):Connect(drawRejoin),
		round:GetAttributeChangedSignal("OpenCrews"):Connect(drawList),
	}
	-- The figures come in one by one.
	task.spawn(function()
		local looks = ReplicatedStorage:WaitForChild("Looks", 60)
		if looks and isOpen then
			table.insert(connections, looks.ChildAdded:Connect(function()
				task.wait(0.1)
				if isOpen then
					draw()
				end
			end))
			draw()
		end
	end)
	read()
	place()

	-- The camera: the whole crew, or just you while you choose who to be.
	local near = 0
	RunService:BindToRenderStep("MenuCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		stepSet(dt)
		near += ((if drawer == "Looks" then 1 else 0) - near) * (1 - math.exp(-5 * dt))
		local crew = info
		local many = if crew then #crew.members else 1
		local own = LINE
		for index, member in if crew then crew.members else {} do
			if member.id == player.UserId then
				own = placeOf(index)
			end
		end
		local sway = if GuiService.ReducedMotionEnabled then 0 else math.sin(os.clock() * 0.25)
		local far = 10.5 + math.max(0, math.min(many, FRONT) - 2) * 1.5 -- no further: there is the garage door
		-- To the side, so nobody stands behind the buttons.
		local aside = far * 0.17
		local wide = CFrame.lookAt(
			LINE + Vector3.new(-aside + sway * 0.5, 3.9, far),
			LINE + Vector3.new(-aside, 3.3, 0)
		)
		local close = CFrame.lookAt(own + Vector3.new(0.35 + sway * 0.15, 4.4, 6.4), own + Vector3.new(0.1, 3.5, 0))
		camera.FieldOfView = 55
		camera.CFrame = wide:Lerp(close, near)
		local time = if crew then crew.leavesAt else 0
		local left = time - Workspace:GetServerTimeNow()
		count.Visible = time > 0 and not (crew :: Info).gone
		if count.Visible then
			count.Text = tostring(math.clamp(math.ceil(left), 1, 9))
		end
	end)
	if UserInputService.GamepadEnabled then
		GuiService.SelectedObject = go
	end

	table.insert(cleanups, function()
		RunService:UnbindFromRenderStep("MenuCamera")
		for _, connection in connections do
			connection:Disconnect()
		end
		for id in table.clone(figures) do
			dropFigure(id)
		end
		menu:Destroy()
		under0:Destroy()
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = 70
		end
	end)
end

-- What the card at the end of a game says. `ending` is the round's GameEnd
-- (server/Game.luau), read.
function Menu.endWords(ending: any): { headline: string, isWin: boolean, big: string, best: string, facts: string }
	local function number(value: unknown): number
		return if type(value) == "number" then value else 0
	end
	local function clock(seconds: unknown): string
		local whole = math.max(0, math.floor(number(seconds)))
		return string.format("%d:%02d", whole // 60, whole % 60)
	end
	local stats = if type(ending.stats) == "table" then ending.stats else {}
	-- Every fact is something that was done, out of all there was.
	local lies, fooled = number(stats.lies), number(stats.fooled)
	local facts = { `QUICK {number(stats.quick)} OF {number(stats.alarms)}` }
	if lies + fooled > 0 then
		table.insert(facts, `LIES CAUGHT {lies} OF {lies + fooled}`)
	end
	table.insert(facts, `CORES LOST {number(stats.coresLost)}`)
	return {
		headline = if type(ending.title) == "string" then ending.title else "EON HAS THE WORLD",
		isWin = ending.isWin == true,
		big = `{number(ending.won)} OF {number(ending.days)} DAYS`,
		best = if type(ending.best) == "number" then `{clock(ending.seconds)}  BEST {clock(ending.best)}` else clock(ending.seconds),
		facts = table.concat(facts, "  ·  "),
	}
end

-- IN A GAME ------------------------------------------------------------------------

local function buildInGame()
	-- In Roblox's own bar, right after its buttons.
	local bar = Instance.new("ScreenGui")
	bar.Name = "MenuButton"
	bar.DisplayOrder = 20
	bar.ResetOnSpawn = false
	bar.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	bar.Parent = player:WaitForChild("PlayerGui")

	local over = screen("CrewMenu", 160)
	over.Enabled = false
	local dim = Kit.frame(over, 0, 0, 0, 0, Kit.BACK, 0.45)
	dim.Size = UDim2.fromScale(1, 1)
	local area = canvas(over)
	local box = Kit.frame(area, 0, 0, 320, 268, Kit.INK, 0.05)
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.5)
	corner(box, 8)
	Kit.stroke(box, Kit.CYAN, 0.6)
	local word = Kit.centered(box, 0, 16, 320, 16, 13, Kit.DIM)
	word.Text = "CREW CODE"
	local code = Kit.centered(box, 0, 32, 320, 46, 44, Kit.WHITE)
	local function toggle(value: boolean)
		over.Enabled = value
		if value then
			code.Text = (round:GetAttribute("CrewCode") or "") :: string
			word.Visible = code.Text ~= ""
		end
	end
	button(box, 20, 92, 280, 46, 18, "INVITE FRIENDS", function()
		invite((round:GetAttribute("CrewCode") or "") :: string)
	end)
	local isSure = false
	local out, outStroke
	out, outStroke = button(box, 20, 148, 280, 46, 18, "MAIN MENU", function()
		if isSure then
			ask:FireServer("Menu")
			out.Text = "GOING BACK"
			return
		end
		isSure = true
		out.Text = "LEAVE YOUR CREW?"
		task.delay(3, function()
			isSure = false
			out.Text = "MAIN MENU"
		end)
	end)
	outStroke.Color = Kit.RED
	button(box, 20, 204, 280, 46, 18, "KEEP PLAYING", function()
		toggle(false)
	end)
	local open = button(bar, 4, 0, 44, 36, 13, "CREW", function()
		toggle(not over.Enabled)
	end)
	open.AnchorPoint = Vector2.new(0, 0.5)
	open.Position = UDim2.new(0, 4, 0.5, 0)
	open.BackgroundColor3 = Kit.INK
	open.BackgroundTransparency = 0.55
	open.FontFace = Kit.MEDIUM
	-- The mouse turns the view in a game (Pointer.luau), so this has a key as well.
	open:SetAttribute("Keyed", true)
	local function nameKey()
		local isKeys = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		open.Text = if isKeys then "M  CREW" else "CREW"
		open.Size = UDim2.fromOffset(if isKeys then 66 else 44, 36)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(nameKey)
	nameKey()
	UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		local isBusy = player:GetAttribute("InPanel") or player:GetAttribute("InScene") or decode(round:GetAttribute("Over")) ~= nil
		if input.KeyCode == Enum.KeyCode.M and not isTaken and bar.Enabled ~= false and (over.Enabled or not isBusy) then
			toggle(not over.Enabled)
		end
	end)
	-- On a phone the box at the top needs the room while a round is on.
	task.spawn(function()
		while true do
			local box = PhaseHud.rect()
			local at = open.AbsolutePosition - PhaseHud.origin()
			open.Visible = not box or at.X > box.Max.X or at.X + open.AbsoluteSize.X < box.Min.X or at.Y + open.AbsoluteSize.Y < box.Min.Y
			task.wait(0.2)
		end
	end)

	-- Until everybody is in.
	local wait = screen("CrewWaiting", 60)
	local waiting = Kit.centered(wait, 0, 0, 0, 40, 24, Kit.WHITE)
	waiting.Size = UDim2.new(1, 0, 0, 40)
	waiting.Position = UDim2.fromScale(0, 0.2)
	waiting.TextStrokeTransparency = 0.4
	local function drawWaiting()
		local value = round:GetAttribute("Waiting")
		local here, all = string.match(if type(value) == "string" then value else "", "^(%d+)/(%d+)$")
		wait.Enabled = here ~= nil and all ~= nil and (tonumber(all) or 0) > 1
		waiting.Text = `{here or 0} OF {all or 0} OF YOUR CREW ARE HERE`
	end
	round:GetAttributeChangedSignal("Waiting"):Connect(drawWaiting)
	drawWaiting()

	-- The end of a game.
	local last = screen("GameOver", 170)
	last.Enabled = false
	local back = Kit.frame(last, 0, 0, 0, 0, Kit.BACK, 0.25)
	-- Over the notch as well.
	back.Size = UDim2.new(1, 400, 1, 400)
	back.Position = UDim2.fromOffset(-200, -200)
	local lastArea = canvas(last)
	local holder = Kit.frame(lastArea, 0, 0, 360, 280, Kit.INK, 1)
	holder.Name = "Holder" -- RankHud.luau puts its card over this
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	local headline = Kit.centered(holder, 0, 0, 360, 60, 54, Kit.WHITE)
	Kit.fit(headline)
	local note = Kit.centered(holder, 0, 62, 360, 26, 18, Kit.DIM)
	local againButton = button(holder, 40, 108, 280, 60, 26, "PLAY AGAIN", function()
		ask:FireServer("Again")
	end)
	againButton.BackgroundTransparency = 0
	againButton.TextColor3 = Kit.INK
	local menuButton = button(holder, 40, 180, 280, 48, 19, "MAIN MENU", function()
		ask:FireServer("Menu")
	end)
	-- How the whole game went.
	local big = Kit.centered(holder, 0, 46, 360, 42, 40, Kit.WHITE)
	local best = Kit.centered(holder, 0, 88, 360, 18, 16, Kit.AMBER)
	local facts = Kit.centered(holder, 0, 107, 360, 18, 15, Kit.WHITE)
	facts.TextWrapped = false
	Kit.fit(facts)
	local clock = Kit.centered(holder, 0, 240, 360, 24, 17, Kit.DIM)
	headline.Size = UDim2.fromOffset(360, 44)
	note.Position = UDim2.fromOffset(0, 126)
	againButton.Position = UDim2.fromOffset(40, 154)
	againButton.Size = UDim2.fromOffset(280, 54)
	menuButton.Position = UDim2.fromOffset(40, 214)
	menuButton.Size = UDim2.fromOffset(280, 44)
	clock.Position = UDim2.fromOffset(0, 260)
	local endsAt = 0
	local function drawOver()
		local data = decode(round:GetAttribute("Over"))
		if data and not last.Enabled then
			toggle(false)
			-- The mouse may be held to the middle of the screen.
			local free = Instance.new("TextButton")
			free.Name = "FreeMouse"
			free.Modal = true
			free.Size = UDim2.new()
			free.Text = ""
			free.Parent = last
			if UserInputService.GamepadEnabled then
				GuiService.SelectedObject = againButton
			end
		elseif not data then
			local free = last:FindFirstChild("FreeMouse")
			if free then
				free:Destroy()
			end
		end
		last.Enabled = data ~= nil
		if not data then
			return
		end
		endsAt = data.endsAt
		local isIn = table.find(data.again, player.UserId) ~= nil
		againButton.BackgroundColor3 = if isIn then Kit.GREEN else Kit.AMBER
		againButton.Text = if isIn then "WAITING" else "PLAY AGAIN"
		note.Text = if #Players:GetPlayers() > 1 then `{#data.again} OF {#Players:GetPlayers()} GO AGAIN` else ""
		local words = Menu.endWords(decode(round:GetAttribute("GameEnd")) or { isWin = data.result == "Won" })
		headline.Text = words.headline
		headline.TextColor3 = if words.isWin then Kit.GREEN else Kit.RED
		big.Text, best.Text, facts.Text = words.big, words.best, words.facts
	end
	round:GetAttributeChangedSignal("GameEnd"):Connect(drawOver)
	round:GetAttributeChangedSignal("Over"):Connect(drawOver)
	drawOver()
	task.spawn(function()
		while true do
			if last.Enabled then
				clock.Text = tostring(math.max(0, math.ceil(endsAt - Workspace:GetServerTimeNow())))
			end
			task.wait(0.25)
		end
	end)
end

-- STARTING -------------------------------------------------------------------------

function Menu.isOpen(): boolean
	return isOpen
end

-- Returns once the player is in a game.
function Menu.wait()
	while isOpen do
		closed.Event:Wait()
	end
end

local function close()
	if not isOpen then
		return
	end
	isOpen = false
	for _, clean in cleanups do
		clean()
	end
	table.clear(cleanups)
	closed:Fire()
end

function Menu.start(room: Instance, newRound: Instance)
	round = newRound
	local mode = round:GetAttribute("MenuMode")
	-- Straight into a game in Studio: no menu, but its card at the end.
	local isJump = mode == "Skip" and Workspace:GetAttribute("Hunt") == true
	if mode == nil or (mode == "Skip" and not isJump) then
		return
	end
	ask = round:WaitForChild("CrewAsk") :: RemoteEvent
	;(round:WaitForChild("CrewSecret") :: RemoteEvent).OnClientEvent:Connect(function(text: unknown)
		if type(text) == "string" then
			ownCode = text
			codeChanged:Fire()
		end
	end)
	buildToast()
	;(round:WaitForChild("CrewSay") :: RemoteEvent).OnClientEvent:Connect(function(text: unknown)
		if toast and type(text) == "string" then
			toast(text)
		end
	end)
	setTravelScreen()
	buildInGame()
	if mode == "Crew" or isJump or player:GetAttribute("InMenu") == false then
		return
	end
	-- Only the buttons at the end belong to a game.
	local bar = player.PlayerGui:FindFirstChild("MenuButton") :: ScreenGui
	bar.Enabled = false
	isOpen = true
	build(room)
	player:GetAttributeChangedSignal("InMenu"):Connect(function()
		if player:GetAttribute("InMenu") == false then
			bar.Enabled = true
			close()
		end
	end)
	if player:GetAttribute("InMenu") == false then
		bar.Enabled = true
		close()
	end
end

return Menu
