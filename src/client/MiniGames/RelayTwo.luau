--!strict
-- RELAY for two. The board of Firewall.luau, but only every other piece is this player's:
-- those are bright and have white numbers. The rest are the partner's, dark, with amber
-- numbers. EON's hand shows on the partner's pieces only, so it has to be said which.
--
-- The server plays it (shared/Cyber/RelayDuo.luau). This only draws and asks.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local Relay = require(ReplicatedStorage.Shared.Cyber.RelayPuzzle)
local Rules = require(ReplicatedStorage.Shared.Cyber.RelayDuo)

type Piece = {
	button: TextButton,
	stroke: UIStroke,
	label: TextLabel,
	wires: Frame, -- turns as a whole
	parts: { Frame },
	kind: string,
	shown: number, -- how it is drawn, in degrees
	goal: number,
	flash: number,
	flashColor: Color3,
}

local W, H = 520, 270
local SIZE, GAP = 74, 5
local LEFT, TOP = 65, 30
local WIRE = 14
local DARK = Color3.fromRGB(62, 84, 98)
local BURNT = Color3.fromRGB(48, 14, 12)
local THEIRS = Color3.fromRGB(12, 17, 22)

local function round(target: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = target
end

local function middle(index: number): (number, number)
	local column, row = (index - 1) % Relay.COLUMNS, (index - 1) // Relay.COLUMNS
	return LEFT + column * (SIZE + GAP) + SIZE / 2, TOP + row * (SIZE + GAP) + SIZE / 2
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

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local state: any = nil
	local board: Relay.Board = { tiles = {}, burnt = {}, from = 1, to = 1 }
	local live: { [number]: boolean } = {}
	local pieces: { Piece } = {}
	local lamps: { Frame } = {}
	local connections: { RBXScriptConnection } = {}
	local clock, hopAt = 0, 0

	local function ending(name: string, x: number): (Frame, UIStroke, Frame)
		local plate = Kit.frame(root, x, 0, 50, 40, Kit.ROW)
		plate.Name = name
		plate.AnchorPoint = Vector2.new(0, 0.5)
		round(plate, 4)
		Kit.centered(plate, 0, 0, 50, 40, 15, Kit.WHITE).Text = string.upper(name)
		local stub = Kit.frame(plate, if x < 100 then 50 else -11, 13, 11, WIRE, DARK)
		return plate, Kit.stroke(plate, Kit.CYAN, 0, 2), stub
	end
	local base, _, baseStub = ending("Base", 4)
	local mast, mastStroke, mastStub = ending("Mast", W - 54)

	local dot = Kit.frame(root, 0, 0, 24, 24, Kit.WHITE)
	dot.Name = "Call"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.ZIndex = 8
	dot.Visible = false
	round(dot, 12)
	local dotRing = Kit.stroke(dot, Kit.CYAN, 0.2, 4)

	local function isAlone(): boolean
		return not state.manned[3 - side]
	end
	local function isMine(index: number): boolean
		return Rules.owner(index) == side or isAlone()
	end
	local function press(index: number)
		if not state or state.through >= state.calls then
			return
		elseif board.burnt[index] or not isMine(index) then
			api.sound("Thunk")
			return
		end
		api.sound("Tap")
		api.send("Turn", index)
	end

	local function make(index: number)
		local x, y = middle(index)
		local button = Instance.new("TextButton")
		button.Name = `Piece{index}`
		button.Text = ""
		button.AutoButtonColor = false
		button.BorderSizePixel = 0
		button.AnchorPoint = Vector2.new(0.5, 0.5)
		button.Position = UDim2.fromOffset(x, y)
		button.Size = UDim2.fromOffset(SIZE, SIZE)
		button.ZIndex = 2
		button.Parent = root
		round(button, 5)
		local wires = Kit.frame(button, SIZE / 2, SIZE / 2, SIZE, SIZE, Kit.ROW, 1)
		wires.Name = "Wires"
		wires.AnchorPoint = Vector2.new(0.5, 0.5)
		wires.ZIndex = 3
		local label = Kit.centered(button, 2, 2, 22, 22, 18, Kit.WHITE)
		label.Name = "Number"
		label.Text = tostring(Rules.number(index))
		label.ZIndex = 6
		local tile = board.tiles[index]
		wires.Rotation = tile.turn * 90
		pieces[index] = {
			button = button,
			stroke = Kit.stroke(button, Kit.CYAN, 0.8, 1),
			label = label,
			wires = wires,
			parts = arms(wires, tile.kind),
			kind = tile.kind,
			shown = tile.turn * 90,
			goal = tile.turn * 90,
			flash = 0,
			flashColor = Kit.WHITE,
		}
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

	local function flash(index: number, color: Color3)
		pieces[index].flash, pieces[index].flashColor = 1, color
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		if not state then
			return
		end
		local dt = math.min(delta, 0.1)
		clock += dt
		local isMoving = not GuiService.ReducedMotionEnabled
		local won = state.through >= state.calls
		for index, piece in pieces do
			local mine = isMine(index)
			-- On one's own piece it only shows with nobody there to say so.
			local isHeld = state.grip == index and (isAlone() or Rules.owner(index) ~= side)
			local isBurnt = board.burnt[index] == true
			piece.shown += (piece.goal - piece.shown) * (1 - math.exp(-24 * dt))
			piece.flash = math.max(0, piece.flash - dt * 2.5)
			piece.wires.Rotation = piece.shown + (if isHeld and isMoving then math.sin(clock * 60) * 5 else 0)
			local wire = if isBurnt then Color3.fromRGB(96, 30, 24) elseif isHeld then Kit.AMBER elseif live[index] then (if won then Kit.GREEN else Kit.CYAN) else DARK
			for _, part in piece.parts do
				part.BackgroundColor3 = wire
			end
			piece.button.BackgroundColor3 = (if isBurnt then BURNT elseif mine then Kit.ROW else THEIRS):Lerp(piece.flashColor, piece.flash * 0.6)
			piece.stroke.Color = if isBurnt then Kit.RED elseif isHeld then Kit.AMBER else Kit.CYAN
			piece.stroke.Transparency = if isHeld then 0 elseif isBurnt then 0.4 elseif mine then 0.35 else 0.9
			piece.stroke.Thickness = if isHeld then 5 elseif mine then 2 else 1
			piece.label.TextColor3 = if mine then Kit.WHITE else Kit.AMBER
			piece.label.TextSize = if isHeld then 22 else 18
			piece.label.Visible = not isAlone() and not isBurnt
		end
		local one = state.call
		baseStub.BackgroundColor3 = if live[Relay.at(1, board.from)] then Kit.CYAN else DARK
		mastStub.BackgroundColor3 = if one or won then Kit.CYAN else DARK
		mastStroke.Color = if won then Kit.GREEN else Kit.AMBER
		dot.Visible = one ~= nil
		if one then
			local x, y = middle(one.index)
			local inX, inY = (if one.side == 3 then -1 elseif one.side == 1 then 1 else 0), (if one.side == 0 then -1 elseif one.side == 2 then 1 else 0)
			local back = (1 - math.min(1, (clock - hopAt) / state.hop * 1.6)) * SIZE / 2
			dot.Position = UDim2.fromOffset(x + inX * back, y + inY * back)
			dot.BackgroundColor3 = if one.isStuck then (if math.sin(clock * 20) > 0 then Kit.RED else Kit.AMBER) else Kit.WHITE
			dotRing.Color = if one.isStuck then Kit.RED else Kit.CYAN
		end
	end))

	return {
		draw = function(new: any)
			local old = state
			state = new
			local before = board.tiles
			board = { tiles = {}, burnt = {}, from = new.from, to = new.to }
			for index, quarter in new.turns do
				board.tiles[index] = { kind = string.sub(new.kinds, index, index), turn = quarter }
			end
			for _, index in new.burnt do
				board.burnt[index] = true
			end
			live = Relay.live(board)
			base.Position = UDim2.fromOffset(4, TOP + (new.from - 1) * (SIZE + GAP) + SIZE / 2)
			mast.Position = UDim2.fromOffset(W - 54, TOP + (new.to - 1) * (SIZE + GAP) + SIZE / 2)
			for index = #lamps + 1, new.calls do
				local lamp = Kit.frame(root, W / 2 + (index - (new.calls + 1) / 2) * 26 - 8, 6, 16, 16, Kit.ROW)
				lamp.Name = "Lamp"
				round(lamp, 8)
				Kit.stroke(lamp, Kit.WHITE, 0.3, 2)
				lamps[index] = lamp
			end
			for index, lamp in lamps do
				lamp.BackgroundColor3 = if index <= new.through then Kit.GREEN else Kit.ROW
			end
			if not old then
				for index in board.tiles do
					make(index)
				end
				if api.isGamepad then
					GuiService.SelectedObject = pieces[if side == 1 then 7 else 8].button
				end
				return
			end
			for index, tile in board.tiles do
				local piece = pieces[index]
				local turned = (tile.turn - before[index].turn) % 4
				piece.goal += turned * 90
				if piece.kind ~= tile.kind then
					for _, part in piece.parts do
						part:Destroy()
					end
					piece.kind, piece.parts = tile.kind, arms(piece.wires, tile.kind)
					flash(index, Kit.AMBER)
				elseif turned > 0 and new.kicks > old.kicks and index == old.grip then
					flash(index, Kit.RED)
				end
			end
			if new.through > old.through then
				api.sound("Good")
				for _, index in new.burnt do
					if not table.find(old.burnt, index) then
						flash(index, Kit.RED)
						api.sound("Buzz")
					end
				end
			elseif new.lost > old.lost then
				api.sound("Bad")
				api.shake()
			elseif new.kicks > old.kicks then
				api.sound("Thunk")
			elseif new.held > old.held and old.grip then
				flash(old.grip, Kit.WHITE)
				api.sound("Bolt")
			end
			if new.grip and new.grip ~= old.grip and (isAlone() or Rules.owner(new.grip) ~= side) then
				api.sound("Tick")
			end
			local one, was = new.call, old.call
			if one and not was then
				api.sound("Unplug")
			end
			if one and (not was or was.index ~= one.index) then
				hopAt = clock
			end
		end,
		stop = function()
			for _, connection in connections do
				connection:Disconnect()
			end
			table.clear(connections)
			local selected = GuiService.SelectedObject
			if selected and selected:IsDescendantOf(root) then
				GuiService.SelectedObject = nil
			end
		end,
	}
end

local RelayTwo: Types.Duo = {
	start = start,
}

return RelayTwo
