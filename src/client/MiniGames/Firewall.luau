--!strict
-- RELAY. The line from the base to the mast lies in fifteen pieces, and a press turns one
-- a quarter. Once the ends are joined a call goes along it, and it has to arrive.
-- (It was a wall of tiles to hit once, and that is where the name of the file is from.)
--
-- EON fights for the line. While the call is on its way it turns a piece ahead of it: the
-- piece is amber first, and a press in that moment holds it still. When a call is through
-- it burns out a piece of that line and moves the mast, so the next one needs another way.
-- And at the last step it turns pieces that are joined already while the line is
-- being laid. The rules are in shared/Cyber/RelayPuzzle.luau.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Relay = require(ReplicatedStorage.Shared.Cyber.RelayPuzzle)

type Piece = {
	button: TextButton,
	stroke: UIStroke,
	wires: Frame, -- turns as a whole
	parts: { Frame },
	kind: string,
	shown: number, -- how it is drawn, in degrees
	goal: number,
	flash: number,
	flashColor: Color3,
}
type Tune = {
	calls: { number }, -- that have to arrive
	first: { NumberRange }, -- presses for the first line, from and to
	after: { NumberRange }, -- and for each one after EON was there
	hop: { number }, -- seconds a call takes for one piece
	hands: { number }, -- pieces EON turns ahead of each call
	warn: { number }, -- how long a piece is amber
	patience: { number }, -- how long a call waits at a break
	creep: { number }, -- seconds between the pieces it turns while the line is laid, or 0
}
local TUNE: Tune = {
	calls = { 1, 1, 2, 2, 2 },
	first = { NumberRange.new(3, 5), NumberRange.new(5, 7), NumberRange.new(3, 4), NumberRange.new(4, 5), NumberRange.new(3, 5) },
	after = { NumberRange.new(2, 3), NumberRange.new(2, 3), NumberRange.new(2, 3), NumberRange.new(2, 3), NumberRange.new(2, 3) },
	hop = { 0.28, 0.28, 0.24, 0.24, 0.24 },
	hands = { 1, 2, 1, 1, 1 },
	warn = { 1.15, 1, 0.9, 0.85, 0.8 },
	patience = { 4, 3.6, 3.2, 3, 2.8 },
	creep = { 0, 0, 0, 0, 8 },
}
local FIRST_HAND = 0.2 -- after a call sets out
local SECOND_HAND = 1
local KEEP_BURNT = 2

local W = 520
local SIZE, GAP = 74, 5
local LEFT, TOP = 65, 30
local WIRE = 14
local DARK = Color3.fromRGB(62, 84, 98)
local BURNT = Color3.fromRGB(48, 14, 12)

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local tier = math.clamp(math.floor(level), 1, 5)
	local random = Relay.rng(seed)
	for _ = 1, 3 do
		random()
	end
	local after = TUNE.after[tier]
	local board = Relay.new(random, TUNE.first[tier].Min, TUNE.first[tier].Max)
	local burns: { number } = {}
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false
	local clock = 0
	local through = 0
	local live = Relay.live(board)

	-- The call on its way: the piece it is on, the side it came in at, how far it is.
	local call: { index: number, side: number, along: number, waits: number, line: { number } }? = nil
	local handsLeft, handAt = 0, 0
	-- The piece EON has its hand on, and when it turns.
	local grip: { index: number, at: number }? = nil
	local creepAt = TUNE.creep[tier]

	local root = Kit.layer(area, W, 270)
	root.Name = "MiniGame"
	local function middle(index: number): (number, number)
		local column, row = (index - 1) % Relay.COLUMNS, (index - 1) // Relay.COLUMNS
		return LEFT + column * (SIZE + GAP) + SIZE / 2, TOP + row * (SIZE + GAP) + SIZE / 2
	end

	-- The two ends, with a stub that touches the first and the last piece.
	local function ending(name: string, x: number): (Frame, UIStroke, Frame)
		local plate = Kit.frame(root, x, 0, 50, 40, Kit.ROW)
		plate.Name = name
		plate.AnchorPoint = Vector2.new(0, 0.5)
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 4)
		corner.Parent = plate
		local label = Kit.centered(plate, 0, 0, 50, 40, 15, Kit.WHITE)
		label.Text = string.upper(name)
		local stub = Kit.frame(plate, if x < 100 then 50 else -11, 13, 11, WIRE, DARK)
		return plate, Kit.stroke(plate, Kit.CYAN, 0, 2), stub
	end
	local base, baseStroke, baseStub = ending("Base", 4)
	local mast, mastStroke, mastStub = ending("Mast", W - 54)

	-- One lamp for each call that has to arrive.
	local lamps: { Frame } = {}
	for index = 1, TUNE.calls[tier] do
		local lamp = Kit.frame(root, W / 2 + (index - (TUNE.calls[tier] + 1) / 2) * 26 - 8, 6, 16, 16, Kit.ROW)
		lamp.Name = "Lamp"
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = lamp
		Kit.stroke(lamp, Kit.WHITE, 0.3, 2)
		lamps[index] = lamp
	end

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local pieces: { Piece } = {}
	local function flash(index: number, color: Color3)
		pieces[index].flash, pieces[index].flashColor = 1, color
	end

	local function turn(index: number)
		board.tiles[index].turn = (board.tiles[index].turn + 1) % 4
		pieces[index].goal += 90
		live = Relay.live(board)
	end

	local function press(index: number)
		if stopped or won then
			return
		elseif board.burnt[index] then
			sound("Thunk")
			return
		elseif grip and grip.index == index then
			-- Held still, and EON lets go.
			grip = nil
			flash(index, Kit.WHITE)
			sound("Thunk")
			return
		end
		turn(index)
		sound("Tap")
	end

	-- An arm for each open side of a piece that is not turned, from the middle to the edge.
	local function arms(wires: Frame, kind: string): { Frame }
		local parts = {}
		local long, across = (SIZE + WIRE) / 2, (SIZE - WIRE) / 2
		for side = 0, 3 do
			if Relay.isOpen(kind, 0, side) then
				local isUpright = side % 2 == 0
				local x = if side == 1 or isUpright then across else 0
				local y = if side == 2 or not isUpright then across else 0
				local arm = Kit.frame(wires, x, y, if isUpright then WIRE else long, if isUpright then long else WIRE, DARK)
				arm.ZIndex = 3
				table.insert(parts, arm)
			end
		end
		return parts
	end

	for index, tile in board.tiles do
		local x, y = middle(index)
		local button = Instance.new("TextButton")
		button.Name = `Piece{index}`
		button.Text = ""
		button.AutoButtonColor = false
		button.BorderSizePixel = 0
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.fromOffset(x, y)
		button.Size = UDim2.fromOffset(SIZE, SIZE)
		button.BackgroundColor3 = Kit.ROW
		button.ZIndex = 2
		button.Parent = root
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 5)
		corner.Parent = button
		local wires = Kit.frame(button, SIZE / 2, SIZE / 2, SIZE, SIZE, Kit.ROW, 1)
		wires.Name = "Wires"
		wires.AnchorPoint = Vector2.new(0.5, 0.5)
		wires.Rotation = tile.turn * 90
		wires.ZIndex = 3
		pieces[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.8, 1),
			wires = wires,
			parts = arms(wires, tile.kind),
			kind = tile.kind,
			shown = tile.turn * 90,
			goal = tile.turn * 90,
			flash = 0,
			flashColor = Kit.WHITE,
		}
		-- A pointer counts on the press itself, so a fast hand feels it at once.
		table.insert(connections, button.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				press(index)
			end
		end))
		table.insert(connections, button.Activated:Connect(function(input: InputObject)
			if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then
				press(index)
			end
		end))
	end

	local dot = Kit.frame(root, 0, 0, 24, 24, Kit.WHITE)
	dot.Name = "Call"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.ZIndex = 8
	dot.Visible = false
	local dotCorner = Instance.new("UICorner")
	dotCorner.CornerRadius = UDim.new(0, 12)
	dotCorner.Parent = dot
	local dotRing = Kit.stroke(dot, Kit.CYAN, 0.2, 4)

	local function placeEnds()
		base.Position = UDim2.fromOffset(4, TOP + (board.from - 1) * (SIZE + GAP) + SIZE / 2)
		mast.Position = UDim2.fromOffset(W - 54, TOP + (board.to - 1) * (SIZE + GAP) + SIZE / 2)
	end
	placeEnds()

	-- EON takes hold of a piece the call has yet to go over, not the very next one.
	local function reach(list: { number }, from: number)
		if grip or #list < from then
			return
		end
		local index = list[from + math.floor(random() * (#list - from + 1))]
		grip = { index = index, at = clock + TUNE.warn[tier] }
		sound("Tick")
	end

	local function arrive(line: { number })
		call, grip = nil, nil
		through += 1
		lamps[through].BackgroundColor3 = Kit.GREEN
		sound("Good")
		if through == #lamps then
			won = true
			if not stopped then
				api.win()
			end
			return
		end
		for _, index in line do
			flash(index, Kit.GREEN)
		end
		local before = {}
		for index, tile in board.tiles do
			before[index] = tile.turn
		end
		local hit = Relay.strike(board, line, burns, random, after.Min, after.Max, KEEP_BURNT)
		for index, tile in board.tiles do
			local piece = pieces[index]
			piece.goal += (tile.turn - before[index]) % 4 * 90
			if piece.kind ~= tile.kind then
				for _, part in piece.parts do
					part:Destroy()
				end
				piece.kind, piece.parts = tile.kind, arms(piece.wires, tile.kind)
				flash(index, Kit.AMBER)
			end
		end
		if hit then
			flash(hit, Kit.RED)
			sound("Buzz")
		end
		placeEnds()
		live = Relay.live(board)
		creepAt = clock + TUNE.creep[tier]
	end

	-- The call goes on, waits where the line is broken, and is lost if it stays so.
	local function travel(dt: number)
		local one = call
		if not one then
			local line = Relay.route(board)
			if line then
				call = { index = line[1], side = 3, along = 0, waits = 0, line = { line[1] } }
				handsLeft, handAt = TUNE.hands[tier], clock + FIRST_HAND
				grip = nil
				sound("Unplug")
			end
			return
		end
		local ahead = Relay.route(board, one.index, one.side)
		if handsLeft > 0 and clock >= handAt and ahead and not grip then
			handsLeft -= 1
			handAt = clock + SECOND_HAND
			reach(ahead, 4)
		end
		if not ahead then
			one.waits += dt
			if one.waits >= TUNE.patience[tier] then
				flash(one.index, Kit.RED)
				call, grip = nil, nil
				sound("Bad")
				if not stopped then
					api.slip()
				end
			end
			return
		end
		one.waits = 0
		one.along += dt / TUNE.hop[tier]
		if one.along >= 1 then
			one.along = 0
			local nextOne = ahead[2]
			if not nextOne then
				arrive(one.line)
				return
			end
			for side = 0, 3 do
				if Relay.beside(one.index, side) == nextOne then
					one.side = (side + 2) % 4
				end
			end
			one.index = nextOne
			table.insert(one.line, nextOne)
		end
	end

	local function eon()
		if not call and TUNE.creep[tier] > 0 and clock >= creepAt then
			creepAt = clock + TUNE.creep[tier]
			local list: { number } = {}
			for index in live do
				table.insert(list, index)
			end
			table.sort(list)
			if #list >= 2 then
				reach(list, 1)
			end
		end
		if grip and clock >= grip.at then
			local index = grip.index
			grip = nil
			turn(index)
			flash(index, Kit.RED)
			sound("Thunk")
		end
	end

	local function draw(dt: number)
		local isMoving = not GuiService.ReducedMotionEnabled
		for index, piece in pieces do
			piece.shown += (piece.goal - piece.shown) * (1 - math.exp(-24 * dt))
			piece.flash = math.max(0, piece.flash - dt * 2.5)
			local isHeld = grip ~= nil and grip.index == index
			local isBurnt = board.burnt[index] == true
			local isLive = live[index] == true
			local shake = if isHeld and isMoving then math.sin(clock * 60) * 5 else 0
			piece.wires.Rotation = piece.shown + shake
			local wire = if isBurnt then Color3.fromRGB(96, 30, 24) elseif isHeld then Kit.AMBER elseif isLive then (if won then Kit.GREEN else Kit.CYAN) else DARK
			for _, part in piece.parts do
				part.BackgroundColor3 = wire
			end
			piece.button.BackgroundColor3 = (if isBurnt then BURNT else Kit.ROW):Lerp(piece.flashColor, piece.flash * 0.6)
			piece.stroke.Color = if isBurnt then Kit.RED elseif isHeld then Kit.AMBER else Kit.CYAN
			piece.stroke.Transparency = if isHeld then 0 elseif isBurnt then 0.4 else 0.8
			piece.stroke.Thickness = if isHeld then 4 else 1
		end
		local isJoined = call ~= nil or won
		baseStub.BackgroundColor3 = if live[Relay.at(1, board.from)] then Kit.CYAN else DARK
		mastStub.BackgroundColor3 = if isJoined then Kit.CYAN else DARK
		baseStroke.Color = Kit.CYAN
		mastStroke.Color = if won then Kit.GREEN else Kit.AMBER
		local one = call
		dot.Visible = one ~= nil
		if one then
			-- From the side it came in at to the middle, and out again.
			local x, y = middle(one.index)
			local inX, inY = (if one.side == 3 then -1 elseif one.side == 1 then 1 else 0), (if one.side == 0 then -1 elseif one.side == 2 then 1 else 0)
			local back = (1 - math.min(1, one.along * 1.6)) * SIZE / 2
			dot.Position = UDim2.fromOffset(x + inX * back, y + inY * back)
			-- It blinks while it waits, faster the longer it does.
			local isLit = one.waits == 0 or math.sin(clock * (10 + 12 * one.waits)) > 0
			dot.BackgroundColor3 = if one.waits > 0 then (if isLit then Kit.RED else Kit.AMBER) else Kit.WHITE
			dotRing.Color = if one.waits > 0 then Kit.RED else Kit.CYAN
		end
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		if not won then
			eon()
			travel(dt)
		end
		draw(dt)
	end))
	draw(1)
	if api.isGamepad then
		GuiService.SelectedObject = pieces[8].button
	end

	-- The last picture stays up; whoever owns the area clears it.
	return function()
		if stopped then
			return
		end
		stopped = true
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Firewall: Types.Game = {
	goal = "",
	start = start,
}

return Firewall
