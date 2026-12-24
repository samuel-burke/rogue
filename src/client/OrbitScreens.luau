--!strict
-- The console in the ship's cabin on the last night (server/LastNight.luau): the
-- five satellites, with the ones the base has ruled out crossed off. Hold on one to
-- shut it off. Which one it is, is never sent here. Off unless this player is
-- aboard.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.ScreenKit)
local Pointer = require(script.Parent.Pointer)
local Sounds = require(script.Parent.Sounds)

-- The layout's size in pixels, and the smallest console it is made for.
local WIDTH, HEIGHT = 720, 420
local MIN_SIZE = Vector2.new(6, 3.5)
local ROWS = 5
local ROW_Y, ROW_H, ROW_GAP = 92, 58, 6
local HOLD_SECONDS = 1 -- so that nobody shuts one off by mistake
local TICK = 0.5

export type View = { stage: string, names: { string }, out: { number }, wrong: number, left: number }
export type RowState = { text: string, note: string, isOpen: boolean }

local OrbitScreens = {}

-- The round's LastNight, read. Nil on any other night.
function OrbitScreens.view(value: unknown): View?
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(data) == "table" and type(data.names) == "table" then data else nil
end

-- What each row says, top to bottom.
function OrbitScreens.rows(view: View): { RowState }
	local list: { RowState } = {}
	for index, name in view.names do
		local isOut = table.find(view.out, index) ~= nil
		list[index] = {
			text = name,
			note = if isOut then "ONLY A SATELLITE" elseif view.stage == "Orbit" then "HOLD: SHUT IT OFF" else "",
			isOpen = not isOut and view.stage == "Orbit",
		}
	end
	return list
end

function OrbitScreens.words(view: View): string
	if view.stage == "Orbit" then
		return if view.left == 1 then "THIS ONE IS EON" else `ONE OF THESE {view.left} IS EON`
	elseif view.stage == "Count" or view.stage == "Climb" then
		return "NOT IN ORBIT YET"
	end
	return "SIGNAL LOST"
end

local function findConsole(rocket: Instance): BasePart
	while true do
		for _, item in rocket:GetDescendants() do
			if item.Name == "Console" and item:IsA("BasePart") and item.Size.X >= MIN_SIZE.X and item.Size.Y >= MIN_SIZE.Y then
				return item
			end
		end
		task.wait(1)
	end
end

local function build(round: Instance, console: BasePart, remote: RemoteEvent)
	local pixels = math.ceil(math.max(WIDTH / console.Size.X, HEIGHT / console.Size.Y))
	local gui = Kit.screen(console, pixels)
	gui.Name = "OrbitGui"
	gui.Enabled = false
	local canvasW, canvasH = math.floor(console.Size.X * pixels), math.floor(console.Size.Y * pixels)
	Kit.backing(gui, canvasW, canvasH)
	local root = Kit.layer(gui, WIDTH, HEIGHT, 2)
	root.Position = UDim2.fromOffset((canvasW - WIDTH) // 2, (canvasH - HEIGHT) // 2)
	local header = Kit.header(root, WIDTH, 44, 28)
	header.title.Text = "ORBIT CONSOLE"
	local words = Kit.centered(root, 0, 50, WIDTH, 34, 28, Kit.AMBER)

	local view: View? = nil
	local held, heldFor = 0, 0
	local rows: { { button: TextButton, stroke: UIStroke, fill: Frame, name: TextLabel, note: TextLabel, line: Frame } } = {}
	for index = 1, ROWS do
		local button, stroke = Kit.button(root, 4, ROW_Y + (index - 1) * (ROW_H + ROW_GAP), WIDTH - 8, ROW_H, 24, function() end)
		button.Text = ""
		button.ClipsDescendants = true
		local fill = Kit.frame(button, 0, 0, 0, ROW_H, Kit.RED, 0.45)
		fill.ZIndex = 3
		local name = Kit.text(button, 20, 0, 320, ROW_H, 34, Kit.WHITE)
		name.ZIndex = 4
		local note = Kit.text(button, 380, 0, 312, ROW_H, 24, Kit.DIM)
		note.TextXAlignment = Enum.TextXAlignment.Right
		note.ZIndex = 4
		local line = Kit.frame(button, 12, ROW_H / 2 - 2, 230, 4, Kit.DIM)
		line.ZIndex = 5
		line.Visible = false
		rows[index] = { button = button, stroke = stroke, fill = fill, name = name, note = note, line = line }
		local function let()
			if held == index then
				held, heldFor = 0, 0
				fill.Size = UDim2.fromOffset(0, ROW_H)
			end
		end
		button.InputBegan:Connect(function(input)
			local kind = input.UserInputType
			local isPress = kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch or input.KeyCode == Enum.KeyCode.ButtonA
			if isPress and view and OrbitScreens.rows(view)[index].isOpen then
				held, heldFor = index, 0
				Sounds.play("Tap")
			end
		end)
		button.InputEnded:Connect(let)
	end
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			for _, row in rows do
				row.fill.Size = UDim2.fromOffset(0, ROW_H)
			end
			held, heldFor = 0, 0
		end
	end)

	local function draw()
		view = OrbitScreens.view(round:GetAttribute("LastNight"))
		local current = view
		if not current then
			return
		end
		words.Text = OrbitScreens.words(current)
		words.TextColor3 = if current.stage == "Orbit" and current.left == 1 then Kit.RED else Kit.AMBER
		for index, state in OrbitScreens.rows(current) do
			local row = rows[index]
			if row then
				row.name.Text = state.text
				row.name.TextColor3 = if state.isOpen then Kit.WHITE else Kit.DIM
				row.note.Text = state.note
				row.note.TextColor3 = if state.isOpen then Kit.RED else Kit.DIM
				row.line.Visible = table.find(current.out, index) ~= nil
				row.stroke.Color = if state.isOpen then Kit.CYAN else Kit.DIM
			end
		end
	end

	local checkAt = 0
	RunService.Heartbeat:Connect(function(dt: number)
		if gui.Enabled and held > 0 then
			heldFor += dt
			local row = rows[held]
			row.fill.Size = UDim2.fromOffset((WIDTH - 8) * math.min(1, heldFor / HOLD_SECONDS), ROW_H)
			if heldFor >= HOLD_SECONDS then
				remote:FireServer(held)
				row.fill.Size = UDim2.fromOffset(0, ROW_H)
				held, heldFor = 0, 0
				Sounds.play("Bolt")
			end
		end
		if os.clock() < checkAt then
			return
		end
		checkAt = os.clock() + TICK
		local character = Players.LocalPlayer.Character
		local body = character and character:FindFirstChild("HumanoidRootPart")
		local isHere = view ~= nil and body ~= nil and body:IsA("BasePart") and (body.Position - console.Position).Magnitude <= Config.ConsoleUseDistance
		if gui.Enabled ~= isHere then
			gui.Enabled = isHere
			for _, row in rows do
				row.button.Active = isHere
			end
		end
		-- The rows are pressed and held, in a hurry: with a pointer, once one can be.
		Pointer.want("Orbit", isHere and view ~= nil and view.stage == "Orbit")
		if isHere then
			local ends = round:GetAttribute("EndsAt")
			local left = if type(ends) == "number" then math.max(0, math.ceil(ends - Workspace:GetServerTimeNow())) else 0
			header.time.Text = string.format("%d:%02d", left // 60, left % 60)
		end
	end)
	round:GetAttributeChangedSignal("LastNight"):Connect(draw)
	draw()
end

-- Returns at once. The console is set up when the rocket has one.
function OrbitScreens.start(round: Instance)
	task.spawn(function()
		local remote = round:WaitForChild("ShutSatellite") :: RemoteEvent
		build(round, findConsole(Workspace:WaitForChild("Rocket")), remote)
	end)
end

return OrbitScreens
