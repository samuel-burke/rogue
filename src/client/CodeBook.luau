--!strict
-- The code book on the table in the hall (server/HuntTable.luau): twelve words, a column
-- for each line the phone has and a row for each watch of the day. A call says which line
-- it is on and what time it is, and the word it gives has to be the one in that square
-- (shared/HuntOrder.luau). Nothing on the page is marked: finding the square is the job.
--
-- It is written on the page itself, so somebody who leans over the table can read it.
-- READ holds the same page up. It goes down again with READ, or a few steps away. When
-- EON moves, the page is turned and every word is another one.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local HuntOrder = require(ReplicatedStorage.Shared.HuntOrder)
local DaySky = require(script.Parent.DaySky)
local Foley = require(script.Parent.Foley)
local Kit = require(script.Parent.ScreenKit)

local W, H = 480, 320
local LEFT, TOP = 124, 84 -- of the squares
local COLUMN, ROW = 112, 54
local AWAY = 12 -- studs from the book
local PAPER, PRINT = Color3.fromRGB(226, 218, 196), Color3.fromRGB(46, 40, 36)
local RULE, STAMP = Color3.fromRGB(166, 154, 130), Color3.fromRGB(150, 44, 36)
local TYPED = Font.fromEnum(Enum.Font.SpecialElite)
local DIM, LIT = Color3.fromRGB(140, 128, 108), Color3.fromRGB(255, 226, 170)

local DIGITS = Color3.fromRGB(255, 150, 60)

local player = Players.LocalPlayer
local CodeBook = {}

export type Page = { write: (board: any) -> () }

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function typed(parent: Instance, x: number, y: number, w: number, size: number, words: string, color: Color3?): TextLabel
	local label = Kit.text(parent, x, y, w, size + 6, size, color or PRINT)
	label.FontFace = TYPED
	label.TextWrapped = false
	label.Text = words
	return label
end

-- One sheet, W by H.
function CodeBook.page(parent: Instance): Page
	typed(parent, 18, 14, 260, 24, "CODE BOOK")
	local number = typed(parent, 300, 18, 162, 18, "", STAMP)
	number.Name = "Number"
	number.TextXAlignment = Enum.TextXAlignment.Right
	Kit.frame(parent, 18, 46, W - 36, 2, PRINT)
	local words: { { TextLabel } } = {}
	for line = 1, HuntOrder.LINES do
		typed(parent, LEFT + (line - 1) * COLUMN, 56, COLUMN, 18, `LINE {line}`)
		Kit.frame(parent, LEFT + (line - 1) * COLUMN - 10, 54, 1, H - 70, RULE)
	end
	for watch = 1, #HuntOrder.WATCHES do
		local y = TOP + (watch - 1) * ROW
		words[watch] = {}
		Kit.frame(parent, 18, y - 2, W - 36, 1, RULE)
		-- On two lines, so that it is large enough.
		local span = typed(parent, 18, y + 6, LEFT - 32, 17, (string.gsub(HuntOrder.span(watch), " to ", "\nto ")))
		span.Size = UDim2.fromOffset(LEFT - 32, 42)
		for line = 1, HuntOrder.LINES do
			local word = typed(parent, LEFT + (line - 1) * COLUMN, y + 14, COLUMN - 14, 22, "")
			word.Name = `Word{watch}{line}`
			words[watch][line] = word
		end
	end
	return {
		write = function(board: any)
			number.Text = if board then `PAGE {board.shift or 1}` else ""
			for watch, row in words do
				local from = if board and type(board.book) == "table" then board.book[watch] else nil
				for line, label in row do
					label.Text = if type(from) == "table" then tostring(from[line] or "") else ""
				end
			end
		end,
	}
end

-- The clock on the table. `order` is the call there is, or nil: then it is the time of day.
function CodeBook.clock(order: any, hour: number): (string, string)
	if type(order) == "table" and type(order.hour) == "number" and type(order.line) == "number" then
		return HuntOrder.time(order.hour), `LINE {order.line}`
	end
	-- In steps of five minutes: a day goes by in less than a quarter of an hour.
	return HuntOrder.time(math.floor(hour * 12) / 12), ""
end

local started = false
function CodeBook.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true
	task.spawn(function()
		local model = room:WaitForChild("HuntTable")
		local sheet = model:WaitForChild("DecorCodePage") :: BasePart
		local lamp = model:WaitForChild("DecorCodeLamp") :: BasePart
		local prompt = sheet:WaitForChild("CodeBookPrompt") :: ProximityPrompt
		local face = model:WaitForChild("DecorClockFace") :: BasePart
		local dial = Kit.screen(face, 100)
		dial.MaxDistance = 60
		local digits = Kit.centered(dial, 0, 14, 146, 46, 44, DIGITS)
		digits.Name = "Time"
		local line = Kit.centered(dial, 0, 1, 146, 17, 15, DIGITS)
		line.Name = "Line"

		local flat = Kit.screen(sheet, W / sheet.Size.Z)
		flat.Face = Enum.NormalId.Top
		flat.LightInfluence = 0.6
		flat.MaxDistance = 60
		local onTable = CodeBook.page(flat)

		local gui = Instance.new("ScreenGui")
		gui.Name = "CodeBook"
		gui.ResetOnSpawn = false
		gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
		gui.DisplayOrder = 42 -- under a call (HuntHud.luau)
		gui.Enabled = false
		gui.Parent = player:WaitForChild("PlayerGui")
		local held = Kit.frame(gui, 0, 0, W, H, PAPER)
		held.Name = "Page"
		held.AnchorPoint = Vector2.new(0.5, 0.5)
		held.Rotation = -1.5
		local scale = Instance.new("UIScale")
		scale.Parent = held
		local inHand = CodeBook.page(held)

		local glow = Instance.new("SpotLight")
		glow.Face = Enum.NormalId.Bottom
		glow.Angle = 120
		glow.Range = 9
		glow.Brightness = 0
		glow.Color = LIT
		glow.Parent = lamp

		local function setHeld(isUp: boolean)
			if gui.Enabled == isUp then
				return
			end
			gui.Enabled = isUp
			prompt.ActionText = if isUp then "PUT DOWN" else "READ"
			Foley.at("BoardFlip", sheet.Position, 0.35)
			if isUp then
				local camera = Workspace.CurrentCamera
				local view = if camera then camera.ViewportSize else Vector2.new(1280, 720)
				-- Right of the middle, clear of the call on the left and of the character.
				scale.Scale = math.clamp(view.Y / 720, 0.72, 1.6)
				held.Position = UDim2.fromScale(if view.Y < 500 then 0.56 else 0.71, 0.75)
				TweenService:Create(held, TweenInfo.new(0.18, Enum.EasingStyle.Quad), { Position = UDim2.fromScale(held.Position.X.Scale, 0.46) }):Play()
			end
		end
		prompt.Triggered:Connect(function()
			setHeld(not gui.Enabled)
		end)

		local function read()
			local board = decode(round:GetAttribute("HuntBoard"))
			onTable.write(board)
			inHand.write(board)
			if not board then
				setHeld(false)
			end
		end
		round:GetAttributeChangedSignal("HuntBoard"):Connect(read)
		read()

		local sinceLook = 0
		RunService.Heartbeat:Connect(function(dt: number)
			sinceLook += dt
			if sinceLook < 0.1 then
				return
			end
			sinceLook = 0
			-- The page is nothing but light, so it goes with the table it lies on.
			flat.Enabled = sheet.Transparency < 0.5
			local call = decode(round:GetAttribute("HuntOrder"))
			local isCall = call ~= nil
			digits.Text, line.Text = CodeBook.clock(call, DaySky.hour())
			lamp.Color = if isCall then LIT else DIM
			glow.Brightness = if isCall then 2.2 else 0
			if gui.Enabled then
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				local isNear = root ~= nil and root:IsA("BasePart") and (root.Position - sheet.Position).Magnitude < AWAY
				if not isNear or player:GetAttribute("InPanel") or player:GetAttribute("InScene") then
					setHeld(false)
				end
			end
		end)
	end)
end

return CodeBook
