--!strict
-- What a player sees of dead air, the tower mission (server/DeadAir.luau): a small
-- strip with its clock and what to do, markers to the places that need somebody,
-- the panel at the desk and at the tower, and a card once it is over.
--
-- The panel only asks, and draws what comes back. Everything it shows goes through
-- DeadAir.view, so neither side is shown what only the other can see.

local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DeadAir = require(ReplicatedStorage.Shared.DeadAir)
local Kit = require(script.Parent.ScreenKit)
local Markers = require(script.Parent.Markers)
local Sounds = require(script.Parent.Sounds)

type Picture = { [string]: any }
type View = { frame: Frame, draw: (Picture) -> () }
type Panel = {
	side: string,
	isHandset: boolean,
	gui: ScreenGui,
	frame: Frame,
	bar: Frame,
	time: TextLabel,
	draw: (Picture) -> (),
	stop: () -> (),
	isOver: boolean,
}

local R = DeadAir.RULES
local W, H = 548, 350
local BAR_H = 44
local AREA_W, AREA_H = 520, 212 -- between the line of help and the row of words
local WORDS_Y = 290
local HURRY = 10
local HOLD_BEAT = 0.15 -- three to one beat of the server's, so one lost is not felt
local FEED_WARNING = 12
local CARD_SECONDS = 4
local KEEP_OPEN_SECONDS = 0.9
local MARKERS = 3
local HEARD_SECONDS = 2.4

local player = Players.LocalPlayer
local DeadAirHud = {}

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function corner(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function layer(name: string, order: number, insets: Enum.ScreenInsets): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.DisplayOrder = order
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui
end

local function decode(value: unknown): Picture?
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

local function rootOf(): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function isBusy(): boolean
	return player:GetAttribute("InPanel") == true or player:GetAttribute("InScene") == true
end

local function vector(spot: any): Vector3
	return Vector3.new(spot.x, spot.y, spot.z)
end

-- Walking, jumping and the prompts stop while the panel is open, as in CrisisHud.
local function setBusy(value: boolean)
	player:SetAttribute("InPanel", if value then true else nil)
	ProximityPromptService.Enabled = not value
	task.spawn(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		if module and module:IsA("ModuleScript") then
			local controls = (require(module) :: any):GetControls()
			if value then
				controls:Disable()
			else
				controls:Enable()
			end
		end
	end)
end

-- THE PANEL'S PARTS ---------------------------------------------------------------

-- What is held down now, sent again and again until it is let go. So a player who
-- dies or drops out lets go by itself.
type Holds = { set: (action: string, value: any) -> (), press: (button: TextButton, action: string, value: any) -> (), stop: () -> () }

local function newHolds(send: (string, any?) -> ()): Holds
	local held: { [string]: any } = {}
	local pointer: { [string]: InputObject } = {}
	local sentAt = 0
	local function set(action: string, value: any)
		if held[action] == value then
			return
		end
		held[action] = value
		send(action, value or if action == "Hold" then false else 0)
		if value then
			Sounds.play(if action == "Hold" then "Tap" else "Valve")
		end
	end
	local beat = RunService.Heartbeat:Connect(function()
		if os.clock() - sentAt >= HOLD_BEAT then
			sentAt = os.clock()
			for action, value in held do
				if value then
					send(action, value)
				end
			end
		end
	end)
	-- Letting go counts wherever the finger or the mouse is by then.
	local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
		for action, by in table.clone(pointer) do
			local isMouse = input.UserInputType == Enum.UserInputType.MouseButton1 and by.UserInputType == input.UserInputType
			if by == input or isMouse then
				pointer[action] = nil
				set(action, nil)
			end
		end
	end)
	return {
		set = set,
		press = function(button: TextButton, action: string, value: any)
			button.InputBegan:Connect(function(input: InputObject)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					pointer[action] = input
					set(action, value)
				end
			end)
		end,
		stop = function()
			beat:Disconnect()
			ended:Disconnect()
			for action, value in table.clone(held) do
				if value then
					set(action, nil)
				end
			end
		end,
	}
end

-- A bar that fills while something is held long enough.
local function progress(parent: Instance, y: number): (since: number, needs: number) -> ()
	local back = Kit.frame(parent, 110, y, 300, 12, Kit.ROW)
	corner(back, 6)
	local fill = Kit.frame(back, 0, 0, 0, 12, Kit.GREEN)
	corner(fill, 6)
	return function(since: number, needs: number)
		local share = if since > 0 then math.clamp((now() - since) / needs, 0, 1) else 0
		fill.Size = UDim2.fromOffset(300 * share, 12)
	end
end

local WAYS = { turn = { [-1] = "LEFT", [0] = "GOOD", [1] = "RIGHT" }, tilt = { [-1] = "DOWN", [0] = "GOOD", [1] = "UP" } }

-- How strong the signal is, and which way is better. The desk's, or the handset's.
local function signalView(parent: Frame, isSmall: boolean): (Picture) -> ()
	local strength = Kit.text(parent, 0, 0, 120, 34, 30, Kit.WHITE)
	strength.Name = "Signal"
	local back = Kit.frame(parent, 124, 8, 396, 18, Kit.ROW)
	corner(back, 4)
	local fill = Kit.frame(back, 0, 0, 0, 18, Kit.CYAN)
	corner(fill, 4)
	local size = if isSmall then { y = 40, h = 40, text = 24 } else { y = 48, h = 104, text = 44 }
	local boxes: { [string]: { word: TextLabel, stroke: UIStroke } } = {}
	for index, name in { "turn", "tilt" } do
		local box = Kit.frame(parent, (index - 1) * 265, size.y, 255, size.h, Kit.ROW)
		corner(box, 6)
		local title = Kit.text(box, 10, if isSmall then 0 else 6, 70, if isSmall then size.h else 20, 16, Kit.DIM)
		title.Text = string.upper(name)
		local word = if isSmall
			then Kit.centered(box, 70, 0, 180, size.h, size.text, Kit.WHITE)
			else Kit.centered(box, 0, 28, 255, 66, size.text, Kit.WHITE)
		word.Name = "Way" .. name
		boxes[name] = { word = word, stroke = Kit.stroke(box, Kit.CYAN, 0.5, 2) }
	end
	local still = Kit.centered(parent, 0, 164, AREA_W, 24, 20, Kit.GREEN)
	still.Visible = not isSmall
	local bar = if isSmall then nil else progress(parent, 194)
	return function(picture: Picture)
		strength.Text = if picture.isDark then "NO POWER" else `{picture.signal}%`
		strength.TextSize = if picture.isDark then 20 else 30
		fill.Size = UDim2.fromOffset(396 * picture.signal / 100, 18)
		for name, box in boxes do
			local way = picture.way[name]
			box.word.Text = if picture.isDark then "" else (WAYS :: any)[name][way]
			local color = if way == 0 then Kit.GREEN else Kit.AMBER
			box.word.TextColor3 = color
			box.stroke.Color = color
		end
		still.Text = if picture.linedAt > 0 then "HOLD IT THERE" else ""
		if bar then
			bar(picture.linedAt, R.LINED_SECONDS)
		end
	end
end

-- The tower's two wheels, each with a button for either way.
local function wheelView(parent: Frame, y: number, h: number, holds: Holds): (Picture, (string) -> boolean) -> ()
	type Wheel = { value: TextLabel, buttons: { TextButton } }
	local wheels: { [string]: Wheel } = {}
	for index, info in
		{
			{ name = "turn", action = "Turn", words = { "LEFT", "RIGHT" } },
			{ name = "tilt", action = "Tilt", words = { "DOWN", "UP" } },
		}
	do
		local box = Kit.frame(parent, (index - 1) * 265, y, 255, h, Kit.ROW)
		corner(box, 6)
		local title = Kit.text(box, 10, 6, 70, 24, 16, Kit.DIM)
		title.Text = string.upper(info.name)
		local value = Kit.centered(box, 70, 2, 115, 34, 28, Kit.WHITE)
		local buttons = {}
		for place, word in info.words do
			local button = Kit.button(box, 8 + (place - 1) * 122, 40, 117, h - 48, 24, function() end)
			button.Name = word
			button.Text = word
			corner(button, 6)
			holds.press(button, info.action, if place == 1 then -1 else 1)
			buttons[place] = button
		end
		wheels[info.name] = { value = value, buttons = buttons }
	end
	return function(picture: Picture, isFar: (string) -> boolean)
		for name, wheel in wheels do
			-- A compass for the turn, plain degrees for the tilt.
			local degrees = picture[name]
			wheel.value.Text = if isFar(name) then "TOO FAR" elseif name == "turn" then string.format("%03d", degrees % 360) else tostring(degrees)
			for _, button in wheel.buttons do
				button.TextTransparency = if isFar(name) or picture.isDark then 0.6 else 0
			end
		end
	end
end

-- The four channels. A first press marks one, the second button uses it, so a slip
-- of the thumb does not cost twenty seconds.
local function listView(parent: Frame, y: number, send: (string, any?) -> ()): (Picture, () -> (), (number) -> ())
	local picked = 0
	local latest: Picture? = nil
	local rows: { { button: TextButton, stroke: UIStroke, tag: TextLabel } } = {}
	local use: TextButton
	local function mark()
		local picture = latest
		if not picture then
			return
		end
		if picture.tried[picked] then
			picked = 0
		end
		for index, row in rows do
			local isTried = picture.tried[index] == true
			row.button.Text = picture.channels[index] or ""
			row.button.TextColor3 = if isTried then Kit.DIM else Kit.WHITE
			row.button.BackgroundColor3 = if index == picked then Color3.fromRGB(30, 74, 96) else Kit.ROW
			row.stroke.Transparency = if index == picked then 0 else 0.6
			row.tag.Text = if isTried then "NOT IT" elseif picture.fake == index then "VERIFIED" else ""
			row.tag.TextColor3 = if isTried then Kit.RED else Kit.GREEN
		end
		use.TextTransparency = if picked > 0 then 0 else 0.6
	end
	local function choose(index: number)
		if latest and not latest.tried[index] and latest.channels[index] then
			picked = index
			Sounds.play("Tap")
			mark()
		end
	end
	local function confirm()
		if picked > 0 then
			send("Pick", picked)
		end
	end
	for index = 1, DeadAir.CHANNELS do
		local column, row = (index - 1) % 2, (index - 1) // 2
		local button, stroke = Kit.button(parent, column * 265, y + row * 60, 255, 54, 24, function()
			choose(index)
		end)
		button.Name = "Channel" .. index
		corner(button, 6)
		local tag = Kit.centered(button, 0, 36, 255, 16, 13, Kit.GREEN)
		tag.ZIndex = 4
		rows[index] = { button = button, stroke = stroke, tag = tag }
	end
	use = Kit.button(parent, 110, y + 122, 300, 44, 21, confirm)
	use.Name = "Use"
	use.Text = "USE THIS CHANNEL"
	corner(use, 6)
	return function(picture: Picture)
		latest = picture
		mark()
	end, confirm, function(step: number)
		-- For a gamepad: the next one that is still open.
		for offset = 1, DeadAir.CHANNELS do
			local index = (picked - 1 + step * offset) % DeadAir.CHANNELS + 1
			if latest and not latest.tried[index] then
				choose(index)
				return
			end
		end
	end
end

local function sendView(parent: Frame, side: string, holds: Holds): (Picture, (string) -> boolean) -> ()
	local lamps: { [string]: Frame } = {}
	local deskBox: Frame? = nil
	for index, name in { "desk", "tower" } do
		local box = Kit.frame(parent, (index - 1) * 370, 0, 150, 60, Kit.ROW)
		corner(box, 6)
		Kit.centered(box, 0, 34, 150, 22, 17, Kit.DIM).Text = string.upper(name)
		local dot = Kit.frame(box, 65, 10, 20, 20, Kit.DIM)
		corner(dot, 10)
		lamps[name] = dot
		deskBox = deskBox or box
	end
	local name = Kit.centered(parent, 150, 6, 220, 30, 24, Kit.CYAN)
	Kit.fit(name)
	local bar = progress(parent, 74)
	local button = Kit.button(parent, 110, 98, 300, 106, 26, function() end)
	button.Name = "Send"
	corner(button, 8)
	holds.press(button, "Hold", true)
	return function(picture: Picture, isFar: (string) -> boolean)
		for each, dot in lamps do
			dot.BackgroundColor3 = if picture.holding[each] then Kit.GREEN else Kit.DIM
		end
		-- One key is enough with the handset.
		if deskBox then
			deskBox.Visible = not picture.handset
		end
		name.Text = picture.name
		bar(picture.sendingAt, R.SEND_SECONDS)
		local isHeld = picture.holding[string.lower(side)]
		button.Text = if picture.isDark then "NO POWER" elseif side == "Tower" and isFar("key") then "GO TO THE KEY" else "HOLD TO SEND"
		button.BackgroundColor3 = if isHeld then Kit.CYAN else Kit.ROW
		button.TextColor3 = if isHeld then Kit.INK else Kit.WHITE
	end
end

-- For a player without a voice: a row of words under the panel.
local function wordRow(parent: Frame, side: string, send: (string, any?) -> ()): (Picture) -> ()
	local buttons: { TextButton } = {}
	local words: { string } = {}
	return function(picture: Picture)
		local latest = DeadAir.words(picture, side)
		if table.concat(latest, ",") == table.concat(words, ",") then
			return
		end
		words = latest
		for _, button in buttons do
			button:Destroy()
		end
		table.clear(buttons)
		local width = math.min(170, (AREA_W + 6) / math.max(#words, 1) - 6)
		local left = 14 + (AREA_W - (#words * (width + 6) - 6)) / 2
		for index, word in words do
			local button = Kit.button(parent, left + (index - 1) * (width + 6), WORDS_Y, width, 48, 18, function()
				send("Say", word)
				Sounds.play("Tap")
			end)
			button.Name = "Word" .. index
			button.Text = word
			Kit.fit(button :: any)
			corner(button, 6)
			buttons[index] = button
		end
	end
end

-- EVERYTHING ELSE -------------------------------------------------------------------

local started = false

function DeadAirHud.start(round: Instance)
	-- Without the bigger base there is no tower and nobody to answer.
	if started or not Config.BiggerBase then
		return
	end
	started = true
	task.spawn(function()
		local remote = round:WaitForChild("DeadAirAction") :: RemoteEvent
		local shared: Picture? = nil
		local mySide = ""
		local panel: Panel? = nil

		local function send(action: string, extra: any?)
			remote:FireServer(action, extra)
		end

		-- THE STRIP: at the left, where the drive's strip is. Never both at once.
		local gui = layer("DeadAirHud", 6, Enum.ScreenInsets.DeviceSafeInsets)
		gui.Enabled = false
		local strip = Kit.frame(gui, 0, 0, 236, 96, Kit.INK, 0.25)
		strip.Name = "Strip"
		strip.AnchorPoint = Vector2.new(0, 0.5)
		strip.Position = UDim2.new(0, 10, 0.3, 0)
		corner(strip, 5)
		local stripScale = Instance.new("UIScale")
		stripScale.Parent = strip
		local title = Kit.text(strip, 10, 4, 150, 20, 17, Kit.CYAN)
		title.TextWrapped = false
		local clock = Kit.text(strip, 166, 4, 60, 20, 19, Kit.WHITE)
		clock.Name = "Clock"
		clock.TextXAlignment = Enum.TextXAlignment.Right
		local goal = Kit.text(strip, 10, 26, 216, 42, 16, Kit.WHITE)
		goal.Name = "Goal"
		goal.TextYAlignment = Enum.TextYAlignment.Top
		local posts: { [string]: { dot: Frame, label: TextLabel } } = {}
		for index, name in { "desk", "tower" } do
			local dot = Kit.frame(strip, 10 + (index - 1) * 74, 76, 10, 10, Kit.DIM)
			corner(dot, 5)
			local label = Kit.text(strip, 24 + (index - 1) * 74, 73, 54, 16, 13, Kit.DIM)
			label.Text = string.upper(name)
			posts[name] = { dot = dot, label = label }
		end
		local feedBack = Kit.frame(strip, 166, 78, 60, 6, Kit.ROW)
		local feedFill = Kit.frame(feedBack, 0, 0, 60, 6, Kit.GREEN)

		-- THE MARKERS
		local over = layer("DeadAirMarkers", 4, Enum.ScreenInsets.None)
		type Marker = { frame: Frame, note: TextLabel, distance: TextLabel, scale: UIScale }
		local markers: { Marker } = {}
		for index = 1, MARKERS do
			local frame = Kit.frame(over, 0, 0, 150, 42, Kit.INK, 0.2)
			frame.Name = "Marker" .. index
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			frame.Visible = false
			corner(frame, 5)
			Kit.stroke(frame, Kit.CYAN, 0.2, 2)
			local scale = Instance.new("UIScale")
			scale.Parent = frame
			local note = Kit.centered(frame, 4, 3, 142, 20, 17, Kit.WHITE)
			note.Name = "Note"
			note.TextWrapped = false
			local distance = Kit.centered(frame, 4, 22, 142, 16, 14, Kit.CYAN)
			markers[index] = { frame = frame, note = note, distance = distance, scale = scale }
		end

		-- THE CARD
		local cardGui = layer("DeadAirCard", 44, Enum.ScreenInsets.DeviceSafeInsets)
		cardGui.Enabled = false
		local card = Kit.frame(cardGui, 0, 0, 320, 74, Kit.INK, 0.15)
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale(0.5, 0.36)
		corner(card, 6)
		local cardStroke = Kit.stroke(card, Kit.GREEN, 0.1, 2)
		local cardTitle = Kit.centered(card, 8, 8, 304, 34, 28, Kit.GREEN)
		cardTitle.Name = "CardTitle"
		local cardNote = Kit.centered(card, 8, 44, 304, 20, 17, Kit.WHITE)

		-- THE PANEL
		local function close()
			local p = panel
			if not p then
				return
			end
			panel = nil
			p.stop()
			p.gui:Destroy()
			GuiService.SelectedObject = nil
			setBusy(false)
		end

		local function shake()
			local p = panel
			if not p or GuiService.ReducedMotionEnabled then
				return
			end
			task.spawn(function()
				for step = 5, 0, -1 do
					if panel ~= p then
						return
					end
					p.frame.Position = UDim2.new(0.5, (if step % 2 == 0 then 1 else -1) * step * 2.5, 0.5, 0)
					task.wait(0.03)
				end
			end)
		end

		-- Too far from one of the tower's things to work it.
		local function isFar(name: string): boolean
			local root = rootOf()
			local at = shared and shared.places and shared.places[name]
			return not root or not at or (root.Position - vector(at)).Magnitude > R.USE_DISTANCE
		end

		local function open(side: string)
			local current = shared
			if panel or isBusy() or not current or current.result ~= "" or not rootOf() then
				return
			end
			local panelGui = layer("DeadAirPanel", 50, Enum.ScreenInsets.DeviceSafeInsets)
			local frame = Kit.frame(panelGui, 0, 0, W, H, Kit.BACK, 0.04)
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			frame.Position = UDim2.fromScale(0.5, 0.5)
			frame.Active = true
			Kit.stroke(frame, Kit.CYAN, 0.3)
			local scale = Instance.new("UIScale")
			scale.Parent = frame
			local function fit()
				local size = panelGui.AbsoluteSize
				scale.Scale = math.clamp(math.min((size.Y - 12) / H, (size.X - 24) / W), 0.5, 1.35)
			end
			fit()
			panelGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

			local bar = Kit.frame(frame, 0, 0, W, BAR_H, Kit.AMBER)
			local name = Kit.text(bar, 14, 0, 340, BAR_H, 22, Kit.INK)
			name.Text = `DEAD AIR  {if side == "Desk" then "ROOF DESK" else "TOWER"}`
			local time = Kit.text(bar, 372, 0, 90, BAR_H, 26, Kit.INK)
			time.TextXAlignment = Enum.TextXAlignment.Right
			local leave = Kit.button(bar, W - 76, 0, 76, BAR_H, 16, close)
			leave.Name = "Leave"
			leave.BackgroundColor3 = Kit.INK
			leave.Selectable = false
			leave.Modal = true -- frees the mouse, even in first person
			local preferred = UserInputService.PreferredInput
			leave.Text = if preferred == Enum.PreferredInput.Touch
				then "LEAVE"
				elseif preferred == Enum.PreferredInput.Gamepad then "B  EXIT"
				else "Q  EXIT"
			local help = Kit.centered(frame, 14, 46, AREA_W, 24, 18, Kit.WHITE)
			help.Name = "Help"
			Kit.fit(help)

			local holds = newHolds(send)
			local function area(step: string): Frame
				local f = Kit.frame(frame, 14, 74, AREA_W, AREA_H, Kit.BACK, 1)
				f.Name = step
				return f
			end
			-- One view for each step. The handset has both halves, so its views differ.
			local isHandset = current.handset == true
			local views: { [string]: View } = {}
			local confirm: () -> () = function() end
			local move: (number) -> () = function(_step: number) end

			local line = area("LineUp")
			if side == "Desk" then
				views.LineUp = { frame = line, draw = signalView(line, false) }
			else
				local drawSignal = if isHandset then signalView(line, true) else nil
				local drawWheels = wheelView(line, if isHandset then 88 else 12, if isHandset then 122 else 150, holds)
				views.LineUp = {
					frame = line,
					draw = function(picture)
						if drawSignal then
							drawSignal(picture)
						end
						drawWheels(picture, isFar)
					end,
				}
			end

			local naming = area("Name")
			if side == "Desk" or isHandset then
				local plate = if isHandset then Kit.centered(naming, 0, 0, AREA_W, 34, 26, Kit.AMBER) else nil
				local drawList, use, step = listView(naming, if isHandset then 40 else 20, send)
				confirm, move = use, step
				views.Name = {
					frame = naming,
					draw = function(picture)
						if plate then
							plate.Text = `THE PLATE SAYS {picture.plate}`
						end
						drawList(picture)
					end,
				}
			else
				local metal = Kit.frame(naming, 80, 40, 360, 110, Color3.fromRGB(142, 150, 158))
				corner(metal, 6)
				local plate = Kit.centered(metal, 10, 10, 340, 90, 48, Kit.INK)
				plate.Name = "Plate"
				Kit.fit(plate)
				views.Name = {
					frame = naming,
					draw = function(picture)
						plate.Text = picture.plate
					end,
				}
			end

			local sending = area("Send")
			local drawSend = sendView(sending, side, holds)
			views.Send = {
				frame = sending,
				draw = function(picture)
					drawSend(picture, isFar)
				end,
			}
			local drawWords = wordRow(frame, side, send)

			-- KEYS: arrows or WASD on the wheels, space on the key.
			local pads: { [Enum.KeyCode]: { action: string, value: any } } = {
				[Enum.KeyCode.A] = { action = "Turn", value = -1 },
				[Enum.KeyCode.Left] = { action = "Turn", value = -1 },
				[Enum.KeyCode.DPadLeft] = { action = "Turn", value = -1 },
				[Enum.KeyCode.D] = { action = "Turn", value = 1 },
				[Enum.KeyCode.Right] = { action = "Turn", value = 1 },
				[Enum.KeyCode.DPadRight] = { action = "Turn", value = 1 },
				[Enum.KeyCode.S] = { action = "Tilt", value = -1 },
				[Enum.KeyCode.Down] = { action = "Tilt", value = -1 },
				[Enum.KeyCode.DPadDown] = { action = "Tilt", value = -1 },
				[Enum.KeyCode.W] = { action = "Tilt", value = 1 },
				[Enum.KeyCode.Up] = { action = "Tilt", value = 1 },
				[Enum.KeyCode.DPadUp] = { action = "Tilt", value = 1 },
				[Enum.KeyCode.Space] = { action = "Hold", value = true },
				[Enum.KeyCode.ButtonA] = { action = "Hold", value = true },
			}
			local step = current.step
			local began = UserInputService.InputBegan:Connect(function(input: InputObject)
				-- Not while they type in the chat, which is how some of them talk.
				if UserInputService:GetFocusedTextBox() then
					return
				end
				local code = input.KeyCode
				if code == Enum.KeyCode.Q or code == Enum.KeyCode.ButtonB then
					close()
					return
				end
				local pad = pads[code]
				if not pad then
					return
				elseif step == "Name" then
					if pad.action == "Hold" then
						confirm()
					else
						move(if pad.action == "Tilt" then -pad.value else pad.value)
					end
				elseif (step == "Send") == (pad.action == "Hold") and (side == "Tower" or pad.action == "Hold") then
					holds.set(pad.action, pad.value)
				end
			end)
			local ended = UserInputService.InputEnded:Connect(function(input: InputObject)
				local pad = pads[input.KeyCode]
				if pad then
					holds.set(pad.action, nil)
				end
			end)

			local p: Panel = {
				side = side,
				isHandset = isHandset,
				gui = panelGui,
				frame = frame,
				bar = bar,
				time = time,
				isOver = false,
				stop = function()
					began:Disconnect()
					ended:Disconnect()
					holds.stop()
				end,
				draw = function(whole: Picture)
					local picture = DeadAir.view(whole, side)
					if picture.step ~= step then
						-- A key held for the step before must not run on into this one.
						step = picture.step
						for _, action in { "Turn", "Tilt", "Hold" } do
							holds.set(action, nil)
						end
					end
					help.Text = DeadAir.goal(picture, side)
					help.TextColor3 = if picture.isDark then Kit.RED else Kit.WHITE
					for each, view in views do
						view.frame.Visible = each == step
						if each == step then
							view.draw(picture)
						end
					end
					drawWords(picture)
				end,
			}
			panel = p
			setBusy(true)
			Sounds.play("Open")
			p.draw(current)
		end

		-- The partner's word, big over the title for a moment.
		local heardCount = 0
		local function hear(word: string)
			local p = panel
			if not p then
				return
			end
			heardCount += 1
			local mine = heardCount
			local old = p.frame:FindFirstChild("Heard")
			if old then
				old:Destroy()
			end
			local banner = Kit.frame(p.frame, 6, 4, 360, 60, Kit.CYAN)
			banner.Name = "Heard"
			banner.ZIndex = 30
			corner(banner, 6)
			local label = Kit.centered(banner, 8, 0, 344, 60, 40, Kit.INK)
			label.ZIndex = 31
			label.Text = word
			Kit.fit(label)
			Sounds.play("Good")
			task.delay(HEARD_SECONDS, function()
				if heardCount == mine then
					banner:Destroy()
				end
			end)
		end

		local function showCard(isWin: boolean)
			local color = if isWin then Kit.GREEN else Kit.RED
			cardTitle.Text = if isWin then "COMMS ARE BACK" else "STILL NO COMMS"
			cardTitle.TextColor3 = color
			cardStroke.Color = color
			cardNote.Text = if isWin then "You will see its next targets coming." else "It strikes sooner next time."
			cardGui.Enabled = true
			Sounds.play(if isWin then "Phase" else "Bad")
			task.delay(CARD_SECONDS, function()
				cardGui.Enabled = false
			end)
		end

		-- STATE
		local lastId, lastNews, lastSaid = 0, 0, 0
		local NEWS: { [string]: string } = {
			Power = "Good",
			LineUp = "Breaker",
			Name = "Good",
			Send = "Good",
			Knock = "Strike",
			Bomb = "Strike",
			Wrong = "Bad",
			Fake = "Bad",
			Fed = "Breaker",
			Handset = "Alert",
		}
		local function read()
			local latest = decode(round:GetAttribute("Tower"))
			shared = latest
			if not latest then
				mySide = ""
				close()
				return
			end
			mySide = ""
			for side, ids in { Desk = latest.crew.desk, Tower = latest.crew.tower } do
				if table.find(ids, player.UserId) then
					mySide = side
				end
			end
			local isNew = latest.id ~= lastId
			if isNew then
				-- Somebody who joins in the middle hears nothing of what came before.
				lastId, lastNews, lastSaid = latest.id, latest.news.n, latest.said.n
				Sounds.play("Klaxon")
			end
			local isNews = latest.news.n ~= lastNews
			lastNews = latest.news.n
			if isNews and latest.result == "" then
				Sounds.play(NEWS[latest.news.kind] or "Tick")
			end
			local p = panel
			if p and not p.isOver then
				if latest.result ~= "" then
					p.isOver = true
					p.bar.BackgroundColor3 = if latest.result == "Win" then Kit.GREEN else Kit.RED
					task.delay(KEEP_OPEN_SECONDS, function()
						if panel == p then
							close()
						end
					end)
				elseif mySide ~= p.side then
					-- Not there any more, whatever took them away.
					close()
				elseif p.isHandset ~= (latest.handset == true) then
					-- The handset's views are other ones.
					close()
					open(mySide)
				else
					p.draw(latest)
					if isNews and (latest.news.kind == "Wrong" or latest.news.kind == "Fake" or latest.news.kind == "Knock" or latest.news.kind == "Bomb") then
						shake()
					end
				end
			end
			if latest.said.n ~= lastSaid then
				lastSaid = latest.said.n
				if latest.said.side ~= mySide then
					hear(latest.said.word)
				end
			end
			if isNews and latest.result ~= "" then
				showCard(latest.result == "Win")
			end
		end
		round:GetAttributeChangedSignal("Tower"):Connect(read)
		read()

		remote.OnClientEvent:Connect(function(what: unknown, side: unknown)
			if what == "Open" and (side == "Desk" or side == "Tower") and side == mySide then
				open(side)
			end
		end)
		-- Dying takes a player away from it some seconds before the respawn does.
		local function watchLife(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.Died:Connect(close)
			end
		end
		player.CharacterRemoving:Connect(close)
		player.CharacterAdded:Connect(watchLife)
		if player.Character then
			task.spawn(watchLife, player.Character)
		end

		-- Where somebody is needed, for this player.
		local function targets(current: Picture): { { place: string, note: string } }
			local list = {}
			local step = current.step
			if mySide == "Tower" then
				if step == "Power" then
					table.insert(list, { place = "breaker", note = "BREAKER" })
				elseif step == "LineUp" then
					table.insert(list, { place = "turn", note = "TURN" })
					table.insert(list, { place = "tilt", note = "TILT" })
				elseif step == "Name" then
					table.insert(list, { place = "plate", note = "PLATE" })
				elseif step == "Send" then
					table.insert(list, { place = "key", note = "KEY" })
				end
				return list
			elseif mySide == "Desk" then
				return list
			end
			-- The power first: without it the other two can do nothing.
			if current.emptyAt > 0 and current.emptyAt - now() < FEED_WARNING then
				table.insert(list, { place = "power", note = "FEED THE ANTENNA" })
			end
			if not current.manned.tower then
				table.insert(list, { place = "tower", note = "COMMS TOWER" })
			end
			if not current.manned.desk and not current.handset then
				table.insert(list, { place = "desk", note = "ROOF DESK" })
			end
			return list
		end

		local function placeMarkers(current: Picture, camera: Camera, isSmall: boolean)
			local root = rootOf()
			local list = if root and not isBusy() then targets(current) else {}
			local view = camera.ViewportSize
			for index, marker in markers do
				local target = list[index]
				marker.frame.Visible = target ~= nil
				if target and root then
					local at = vector(current.places[target.place])
					marker.scale.Scale = if isSmall then 0.75 else 1
					marker.note.Text = target.note
					marker.distance.Text = tostring(math.round((root.Position - at).Magnitude))
					local middle = view / 2
					local seen = camera:WorldToViewportPoint(Markers.toward(root.Position, at) + Vector3.new(0, 2, 0))
					local way = Vector2.new(seen.X, seen.Y) - middle
					if seen.Z < 0 then
						way = -way
						way = (if way.Magnitude < 1 then Vector2.yAxis else way.Unit) * view.Magnitude
					end
					local put = Markers.place(way, Vector2.new(154, 46) * marker.scale.Scale, view)
					marker.frame.Position = UDim2.fromOffset(put.X, put.Y)
				end
			end
		end

		local ticked = 0
		RunService.RenderStepped:Connect(function()
			local current = shared
			local camera = Workspace.CurrentCamera
			local isOn = current ~= nil and current.result == ""
			gui.Enabled = isOn and not isBusy()
			if not current or not isOn or not camera then
				for _, marker in markers do
					marker.frame.Visible = false
				end
				return
			end
			local isSmall = camera.ViewportSize.Y < 500
			stripScale.Scale = if isSmall then 0.8 else 1

			local left = math.max(0, math.ceil(current.endsAt - now()))
			local text = string.format("%d:%02d", left // 60, left % 60)
			local isHurry = left <= HURRY
			clock.Text = text
			clock.TextColor3 = if isHurry then Kit.RED else Kit.WHITE
			if isHurry and left > 0 and left ~= ticked then
				Sounds.play("Tick")
			end
			ticked = left
			title.Text = `DEAD AIR  {current.number}/{#DeadAir.STEPS}`
			goal.Text = DeadAir.goal(DeadAir.view(current, mySide), mySide)
			for name, post in posts do
				local isManned = current.manned[name] == true
				post.dot.BackgroundColor3 = if isManned then Kit.GREEN else Kit.DIM
				post.label.TextColor3 = if isManned then Kit.WHITE else Kit.DIM
				local isNeeded = name == "tower" or not current.handset
				post.dot.Visible, post.label.Visible = isNeeded, isNeeded
			end
			feedBack.Visible = current.emptyAt > 0
			local share = math.clamp((current.emptyAt - now()) / R.FEED_SECONDS, 0, 1)
			feedFill.Size = UDim2.fromOffset(60 * share, 6)
			feedFill.BackgroundColor3 = if share > 0.4 then Kit.GREEN elseif share > 0.15 then Kit.AMBER else Kit.RED

			local p = panel
			if p and not p.isOver then
				p.time.Text = text
				p.time.TextColor3 = if isHurry then Color3.fromRGB(170, 20, 10) else Kit.INK
				-- The bars run on between two pictures.
				p.draw(current)
			end
			placeMarkers(current, camera, isSmall)
		end)
	end)
end

return DeadAirHud
