--!strict
-- Timing. A marker sweeps along a power bar; stop it in the green zone. Each
-- hit adds a power cell and makes the next one faster and narrower. From the
-- second hit on EON drags the zone along the bar.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local WIDTH = 520
local HEIGHT = 270
local BAR_X = 4
local BAR_Y = 70
local BAR_W = 512
local BAR_H = 64
local HITS_NEEDED = { 4, 5, 5, 6, 6 } -- by level
local HIT_PAUSE = 0.5
local MISS_PAUSE = 0.45
-- Seconds of forgiveness at each edge, for the delay between eye and screen.
local GRACE = 0.02
local GHOSTS = 4

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local rng = Random.new(seed)
	local grade = math.clamp(math.floor(level), 1, 5)
	local hard = (grade - 1) / 4
	local needed = HITS_NEEDED[grade]
	-- Speeds are in bars a second, widths in parts of the bar.
	local firstSpeed = 0.7 + 0.25 * hard
	local speedUp = 1.1 - 0.02 * hard
	local firstWidth = 0.22 - 0.06 * hard
	local shrink = 0.88 + 0.01 * hard
	local drag = 0.07 + 0.09 * hard -- bars a second, once it starts

	local connections: { RBXScriptConnection } = {}
	local stopped = false
	local won = false

	-- Power cells, one for each hit.
	local cells: { Frame } = {}
	local cellW = (BAR_W - (needed - 1) * 6) / needed
	for index = 1, needed do
		local cell = Kit.frame(area, BAR_X + (index - 1) * (cellW + 6), 26, cellW, 18, Kit.ROW)
		Kit.stroke(cell, Kit.CYAN, 0.65)
		table.insert(cells, cell)
	end
	local power = Kit.text(area, BAR_X, 2, 200, 18, 15, Kit.DIM)
	local verdict = Kit.text(area, 316, 2, 200, 18, 15, Kit.DIM)
	verdict.TextXAlignment = Enum.TextXAlignment.Right

	-- The bar, its scale marks, the zone and the marker.
	local bar = Kit.frame(area, BAR_X, BAR_Y, BAR_W, BAR_H, Kit.BACK, 0.1)
	corner(bar, 4)
	local barStroke = Kit.stroke(bar, Kit.CYAN, 0.4)
	for mark = 1, 19 do
		local tall = if mark % 5 == 0 then 16 else 8
		Kit.frame(bar, mark * BAR_W / 20, BAR_H - tall, 1, tall, Kit.DIM, 0.4)
	end
	local zone = Kit.frame(bar, 0, 0, 10, BAR_H, Kit.GREEN, 0.45)
	zone.AnchorPoint = Vector2.new(0.5, 0)
	zone.ZIndex = 2
	local zoneStroke = Kit.stroke(zone, Kit.GREEN, 0, 2)
	local flash = Kit.frame(bar, 0, 0, BAR_W, BAR_H, Kit.GREEN, 1)
	flash.ZIndex = 5
	local ghosts: { Frame } = {}
	for index = 1, GHOSTS do
		local ghost = Kit.frame(bar, 0, 0, 5, BAR_H, Kit.CYAN, 0.5 + index * 0.1)
		ghost.AnchorPoint = Vector2.new(0.5, 0)
		ghost.ZIndex = 3
		table.insert(ghosts, ghost)
	end
	local marker = Kit.frame(bar, 0, -8, 5, BAR_H + 16, Kit.WHITE)
	marker.AnchorPoint = Vector2.new(0.5, 0)
	marker.ZIndex = 4

	-- The button. The clear sheet over everything takes taps anywhere; the
	-- button under it is there to be seen and to be selected by a gamepad.
	local button = Instance.new("TextButton")
	button.Name = "Stop"
	button.AnchorPoint = Vector2.new(0.5, 0.5)
	button.Position = UDim2.fromOffset(WIDTH / 2, 212)
	button.Size = UDim2.fromOffset(300, 84)
	button.BackgroundColor3 = Kit.ROW
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.FontFace = Kit.BOLD
	button.TextSize = 32
	button.TextColor3 = Kit.WHITE
	button.Text = "STOP"
	button.Parent = area
	corner(button, 6)
	local buttonStroke = Kit.stroke(button, Kit.CYAN, 0.2, 2)
	local sheet = Instance.new("TextButton")
	sheet.Name = "TapAnywhere"
	sheet.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	sheet.BackgroundTransparency = 1
	sheet.AutoButtonColor = false
	sheet.Selectable = false
	sheet.Text = ""
	sheet.ZIndex = 20
	sheet.Parent = area

	local hits = 0
	local place = 0 -- where the marker is, 0 to 1
	local heading = 1
	local pause = 0.5 -- a moment to look before it moves
	local clock = 0
	local glow = 0
	local pushed = 0
	local zoneAt = 0.5
	local zoneWidth = firstWidth
	local speed = firstSpeed
	local zoneHeading = if rng:NextNumber() < 0.5 then -1 else 1
	local drawnAt = 0.5
	local drawnWidth = firstWidth

	local function retune()
		speed = firstSpeed * speedUp ^ hits
		zoneWidth = firstWidth * shrink ^ hits
	end

	-- The next zone is always a good way from the last one.
	local function moveZone()
		local last = zoneAt
		local edge = zoneWidth / 2 + 0.03
		for _ = 1, 30 do
			zoneAt = rng:NextNumber(edge, 1 - edge)
			if math.abs(zoneAt - last) >= 0.25 then
				break
			end
		end
	end

	local function drawCells()
		for index, cell in cells do
			cell.BackgroundColor3 = if index <= hits then Kit.GREEN else Kit.ROW
		end
		power.Text = `POWER {math.floor(hits / needed * 100 + 0.5)}%`
	end

	local function press()
		if won or pause > 0 then
			return
		end
		pushed = 1
		glow = 1
		if math.abs(place - zoneAt) <= zoneWidth / 2 + speed * GRACE then
			hits += 1
			flash.BackgroundColor3 = Kit.GREEN
			verdict.Text = "HIT"
			verdict.TextColor3 = Kit.GREEN
			pause = HIT_PAUSE
			drawCells()
			api.sound("Good")
			if hits >= needed then
				won = true
				button.Text = "POWER ON"
				button.TextColor3 = Kit.GREEN
				buttonStroke.Color = Kit.GREEN
				api.win()
				return
			end
			retune()
			moveZone()
		else
			hits = math.max(0, hits - 1)
			flash.BackgroundColor3 = Kit.RED
			verdict.Text = "MISSED"
			verdict.TextColor3 = Kit.RED
			pause = MISS_PAUSE
			retune()
			drawCells()
			api.sound("Bad")
			api.slip()
		end
	end

	table.insert(connections, sheet.InputBegan:Connect(function(input: InputObject)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			if input.UserInputState == Enum.UserInputState.Begin then
				press()
			end
		end
	end))

	table.insert(connections, UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.KeyCode == Enum.KeyCode.Space then
			if not processed then
				press()
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonA then
			-- While our button is selected, its A press counts as processed.
			if not processed or GuiService.SelectedObject == button then
				press()
			end
		end
	end))

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		if pause > 0 and not won then
			pause -= dt
		elseif not won then
			place += heading * speed * dt
			if place >= 1 then
				place = 2 - place
				heading = -1
				api.sound("Tick")
			elseif place <= 0 then
				place = -place
				heading = 1
				api.sound("Tick")
			end
		end

		if hits >= 2 and pause <= 0 and not won then
			local edge = zoneWidth / 2 + 0.03
			local before = zoneAt
			zoneAt = math.clamp(zoneAt + zoneHeading * drag * dt, edge, 1 - edge)
			if zoneAt == edge or zoneAt == 1 - edge then
				zoneHeading = -zoneHeading
			end
			drawnAt += zoneAt - before -- what is drawn is where it is
		end

		-- The zone glides to its new place, and is there before the marker moves.
		local ease = math.min(1, dt * 18)
		drawnAt += (zoneAt - drawnAt) * ease
		drawnWidth += (zoneWidth - drawnWidth) * ease
		zone.Position = UDim2.fromOffset(drawnAt * BAR_W, 0)
		zone.Size = UDim2.fromOffset(drawnWidth * BAR_W, BAR_H)
		zoneStroke.Transparency = 0.25 + 0.25 * math.sin(clock * 9)

		marker.Position = UDim2.fromOffset(place * BAR_W, -8)
		for index, ghost in ghosts do
			local behind = math.clamp(place - heading * index * speed * 0.016, 0, 1)
			ghost.Position = UDim2.fromOffset(behind * BAR_W, 0)
			ghost.Visible = pause <= 0 and not won
		end

		glow = math.max(0, glow - dt * 3)
		flash.BackgroundTransparency = 1 - glow * 0.55
		barStroke.Color = Kit.CYAN:Lerp(flash.BackgroundColor3, glow)
		pushed = math.max(0, pushed - dt * 6)
		button.Size = UDim2.fromOffset(300 - 12 * pushed, 84 - 6 * pushed)
		button.BackgroundColor3 = Kit.ROW:Lerp(flash.BackgroundColor3, glow * 0.45)
	end))

	moveZone()
	drawnAt = zoneAt
	drawCells()
	if api.isGamepad then
		GuiService.SelectedObject = button
	end

	return function()
		if stopped then
			return
		end
		stopped = true
		won = true
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(area) then
			GuiService.SelectedObject = nil
		end
	end
end

local Reboot: Types.Game = {
	goal = "Stop the marker in the green zone",
	start = start,
}

return Reboot
