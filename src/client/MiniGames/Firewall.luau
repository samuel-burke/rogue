--!strict
-- Intruders flash up on a wall of tiles. Hit the red ones before they get
-- through, and leave the blue ones with a tick alone.

local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

type State = "Idle" | "Intruder" | "Friend" | "Cooling"

type Tile = {
	button: TextButton,
	stroke: UIStroke,
	bar: Frame,
	tickShort: Frame,
	tickLong: Frame,
	state: State,
	left: number,
	life: number,
	flash: number,
	flashColor: Color3,
	isFalse: boolean, -- a friend that is about to turn
}

local W, H = 520, 270
local COLUMNS, ROWS = 5, 3
local TILE_W, TILE_H = 98, 72
local GAP = 6
local TOP = 40
local BLUE = Color3.fromRGB(70, 150, 255)

type Tune = {
	needed: { number },
	life: { number }, -- seconds an intruder shows
	slowGap: { number }, -- between two of them, at first and at the end
	fastGap: { number },
	friends: { number }, -- the share that must be left alone
	most: { number }, -- intruders at once
	turns: { number }, -- the share of friends that turn out not to be
}
local NORMAL: Tune = {
	needed = { 10, 12, 14, 17, 20 },
	life = { 1.65 - 0.11, 1.65 - 2 * 0.11, 1.65 - 3 * 0.11, 1.65 - 4 * 0.11, 1.65 - 5 * 0.11 },
	slowGap = { 1.0 - 0.07, 1.0 - 2 * 0.07, 1.0 - 3 * 0.07, 1.0 - 4 * 0.07, 1.0 - 5 * 0.07 },
	fastGap = { 0.72 - 0.06, 0.72 - 2 * 0.06, 0.72 - 3 * 0.06, 0.72 - 4 * 0.06, 0.72 - 5 * 0.06 },
	friends = { 0.2 + 0.02, 0.2 + 2 * 0.02, 0.2 + 3 * 0.02, 0.2 + 4 * 0.02, 0.2 + 5 * 0.02 },
	most = { 3, 3, 3, 4, 4 },
	turns = { 0, 0.15, 0.2, 0.3, 0.35 },
}
-- A hunting day. The next one comes as soon as the wall is clean, so a fast
-- hand is done sooner. There are blue ones to leave alone from the first
-- level. Then blue ones that turn red, several at once, and less time. One that gets
-- through costs no ground here: it is time lost, and the alarm has little.
local SHORT: Tune = {
	needed = { 8, 9, 12, 15, 18 },
	life = { 1.8, 1.7, 1.6, 1.35, 1.35 },
	slowGap = { 0.95, 0.85, 0.6, 0.55, 0.5 },
	fastGap = { 0.8, 0.7, 0.48, 0.44, 0.4 },
	friends = { 0.2, 0.25, 0.25, 0.25, 0.3 },
	most = { 1, 2, 3, 3, 4 },
	turns = { 0, 0.25, 0.3, 0.35, 0.45 },
}
local CLEAN_GAP = 0.12 -- short game: how soon after the wall is clean
local TURN_AT = 0.5 -- the part of its time a false friend stays blue

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local old = area:FindFirstChild("MiniGame")
	if old then
		old:Destroy()
	end
	local root = Kit.layer(area, W, H)
	root.Name = "MiniGame"

	local tier = math.clamp(math.floor(level), 1, 5)
	local rng = Random.new(seed)
	local connections: { RBXScriptConnection } = {}
	local stopped, won = false, false

	local isShort = api.isShort == true
	local tune = if isShort then SHORT else NORMAL
	local needed = tune.needed[tier]
	local life = tune.life[tier]
	local slowGap = tune.slowGap[tier]
	local fastGap = tune.fastGap[tier]
	local friendShare = tune.friends[tier]
	local mostIntruders = tune.most[tier]
	-- Moving a highlight across the wall takes longer than pointing.
	if api.isGamepad then
		life *= 1.7
		slowGap *= 1.45
		fastGap *= 1.45
	end

	local track = Kit.frame(root, 8, 6, W - 16, 24, Kit.ROW)
	local trackStroke = Kit.stroke(track, Kit.CYAN, 0.5)
	local bar = Kit.frame(track, 0, 0, 0, 24, Kit.CYAN, 0.45)
	bar.Size = UDim2.fromScale(0, 1)
	local barText = Kit.centered(track, 0, 0, W - 16, 24, 15, Kit.WHITE)
	barText.ZIndex = 2

	local tiles: { Tile } = {}
	local side = (W - COLUMNS * TILE_W - (COLUMNS - 1) * GAP) / 2
	for row = 1, ROWS do
		for column = 1, COLUMNS do
			local button = Instance.new("TextButton")
			button.Position = UDim2.fromOffset(side + (column - 1) * (TILE_W + GAP), TOP + (row - 1) * (TILE_H + GAP))
			button.Size = UDim2.fromOffset(TILE_W, TILE_H)
			button.BackgroundColor3 = Kit.ROW
			button.BorderSizePixel = 0
			button.AutoButtonColor = false
			button.FontFace = Kit.BOLD
			button.TextSize = 50
			button.TextColor3 = Kit.WHITE
			button.Text = ""
			button.Parent = root
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0, 4)
			corner.Parent = button

			-- The tick is two strokes meeting at its low point.
			local tickShort = Kit.frame(button, TILE_W / 2 - 11, TILE_H / 2 + 5, 18, 5, Kit.WHITE)
			tickShort.AnchorPoint = Vector2.new(0.5, 0.5)
			tickShort.Rotation = 45
			tickShort.Visible = false
			local tickLong = Kit.frame(button, TILE_W / 2 + 6, TILE_H / 2 - 1, 34, 5, Kit.WHITE)
			tickLong.AnchorPoint = Vector2.new(0.5, 0.5)
			tickLong.Rotation = -48
			tickLong.Visible = false

			local timer = Kit.frame(button, 6, TILE_H - 9, TILE_W - 12, 4, Kit.WHITE)
			timer.Visible = false

			table.insert(tiles, {
				button = button,
				stroke = Kit.stroke(button, Kit.CYAN, 0.75),
				bar = timer,
				tickShort = tickShort,
				tickLong = tickLong,
				state = "Idle" :: State,
				left = 0,
				life = 1,
				flash = 0,
				flashColor = Kit.CYAN,
				isFalse = false,
			})
		end
	end

	local hits = 0
	local clock = 0
	local spawnIn = if isShort then 0.3 else 0.5
	local lastTile = 0
	local spawned = 0
	local barFlash = 0
	local barColor = Kit.CYAN

	local function sound(name: string)
		if not stopped then
			api.sound(name)
		end
	end

	local function set(tile: Tile, state: State, seconds: number)
		tile.state = state
		tile.isFalse = false
		tile.left = seconds
		tile.life = math.max(seconds, 0.01)
		tile.button.Text = if state == "Intruder" then "!" else ""
		tile.tickShort.Visible = state == "Friend"
		tile.tickLong.Visible = state == "Friend"
		tile.bar.Visible = state == "Intruder"
	end

	local function flash(tile: Tile, color: Color3)
		tile.flash = 1
		tile.flashColor = color
		barFlash = 1
		barColor = color
	end

	local function drawBar()
		barText.Text = if won then "FIREWALL HOLDING" else `STOPPED  {hits} / {needed}`
	end

	local function mistake()
		sound("Bad")
		if not stopped then
			api.slip()
		end
	end

	local function loseOne()
		hits = math.max(0, hits - 1)
		drawBar()
		sound("Bad")
	end

	local function hit(tile: Tile)
		if stopped or won then
			return
		end
		if tile.state == "Intruder" then
			hits += 1
			set(tile, "Cooling", 0.3)
			flash(tile, Kit.GREEN)
			if hits >= needed then
				won = true
				for _, each in tiles do
					set(each, "Idle", 0)
					each.flash = 1
					each.flashColor = Kit.GREEN
				end
			end
			drawBar()
			sound("Good")
			if won and not stopped then
				api.win()
			end
		elseif tile.state == "Friend" then
			set(tile, "Cooling", 0.4)
			flash(tile, Kit.RED)
			mistake()
		elseif tile.state == "Idle" then
			-- Pressing everything gets nowhere.
			set(tile, "Cooling", 0.3)
			flash(tile, Kit.AMBER)
			loseOne()
		end
	end

	for _, tile in tiles do
		-- Pointers count on the press itself, so a fast hit feels instant.
		table.insert(connections, tile.button.InputBegan:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
				hit(tile)
			end
		end))
		table.insert(connections, tile.button.Activated:Connect(function(input: InputObject)
			local kind = input.UserInputType
			if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
				hit(tile)
			end
		end))
	end

	local function spawnOne()
		local idle: { number } = {}
		local intruders, friends = 0, 0
		for index, tile in tiles do
			if tile.state == "Idle" and index ~= lastTile then
				table.insert(idle, index)
			elseif tile.state == "Intruder" then
				intruders += 1
			elseif tile.state == "Friend" then
				friends += 1
			end
		end
		if #idle == 0 then
			return
		end
		local index = idle[rng:NextInteger(1, #idle)]
		local friendly = spawned >= 2 and friends < 2 and rng:NextNumber() < friendShare
		if not friendly and intruders >= mostIntruders then
			return
		end
		spawned += 1
		lastTile = index
		local tile = tiles[index]
		if friendly then
			set(tile, "Friend", life * 1.1)
			tile.isFalse = tune.turns[tier] > 0 and rng:NextNumber() < tune.turns[tier]
		else
			set(tile, "Intruder", life * (1 - 0.15 * hits / needed))
			sound("Tick")
		end
	end

	local function draw(tile: Tile, dt: number)
		tile.flash = math.max(0, tile.flash - dt * 3)
		local color, edge = Kit.ROW, Kit.CYAN
		local edgeClear, thickness = 0.75, 1
		if tile.state == "Intruder" then
			local part = math.clamp(tile.left / tile.life, 0, 1)
			-- The blink speeds up as the intruder is about to get through.
			local pulse = 0.5 + 0.5 * math.sin(clock * (if part < 0.4 then 38 else 16))
			color = Color3.fromRGB(120, 14, 12):Lerp(Kit.RED, pulse)
			edge = Kit.AMBER
			edgeClear, thickness = 0, 3
			tile.bar.Size = UDim2.fromOffset((TILE_W - 12) * part, 4)
			-- It pops up slightly too big and settles.
			local age = tile.life - tile.left
			tile.button.TextSize = 50 + math.floor(26 * math.max(0, 1 - age * 7))
		elseif tile.state == "Friend" then
			color = Color3.fromRGB(16, 52, 104)
			edge = BLUE
			edgeClear, thickness = 0, 2
		end
		tile.button.BackgroundColor3 = color:Lerp(tile.flashColor, tile.flash)
		tile.stroke.Color = edge:Lerp(tile.flashColor, tile.flash)
		tile.stroke.Transparency = edgeClear * (1 - tile.flash)
		tile.stroke.Thickness = thickness
	end

	table.insert(connections, RunService.RenderStepped:Connect(function(delta: number)
		local dt = math.min(delta, 0.1)
		clock += dt
		local through = 0

		if not won then
			for _, tile in tiles do
				if tile.state ~= "Idle" then
					tile.left -= dt
					if tile.isFalse and tile.left <= tile.life * TURN_AT then
						-- It was never one of ours.
						set(tile, "Intruder", life)
						sound("Tick")
					elseif tile.left <= 0 then
						if tile.state == "Intruder" then
							through += 1
							set(tile, "Cooling", 0.4)
							flash(tile, Kit.RED)
						else
							set(tile, "Idle", 0)
						end
					end
				end
			end
			spawnIn -= dt
			if isShort and spawnIn > CLEAN_GAP then
				local isClean = true
				for _, tile in tiles do
					isClean = isClean and tile.state ~= "Intruder"
				end
				if isClean then
					spawnIn = CLEAN_GAP
				end
			end
			if spawnIn <= 0 then
				spawnIn = slowGap + (fastGap - slowGap) * hits / needed
				spawnOne()
			end
		end

		for _, tile in tiles do
			draw(tile, dt)
		end
		barFlash = math.max(0, barFlash - dt * 3)
		local part = hits / needed
		local shown = bar.Size.X.Scale
		bar.Size = UDim2.fromScale(shown + (part - shown) * (1 - math.exp(-12 * dt)), 1)
		bar.BackgroundColor3 = (if won then Kit.GREEN else Kit.CYAN):Lerp(barColor, barFlash)
		trackStroke.Color = Kit.CYAN:Lerp(barColor, barFlash)

		-- One getting through costs ground, not the clock: the clock is enough.
		if through > 0 and not stopped then
			if isShort then
				sound("Bad")
			else
				loseOne()
			end
		end
	end))

	drawBar()
	if api.isGamepad then
		GuiService.SelectedObject = tiles[8].button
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
		if won then
			for _, tile in tiles do
				draw(tile, 0)
			end
			bar.Size = UDim2.fromScale(1, 1)
			bar.BackgroundColor3 = Kit.GREEN
		end
		local selected = GuiService.SelectedObject
		if selected and selected:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local Firewall: Types.Game = {
	goal = "Hit the red. Leave the blue",
	start = start,
}

return Firewall
