--!strict
-- THE HAND PUMP. One long beam with a player at each end, as on a railway
-- handcar. When your end is up, haul it down. That lifts theirs. Pull before it
-- has swung over and the pump jams.

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)

local H = 270
local PIVOT_X, PIVOT_Y = 260, 124
local ARM = 190 -- from the pivot to a handle
local TILT = 17 -- degrees
local TRAVEL = 70 -- how far a finger pulls for a whole stroke
local WAIT_SECONDS = 0.7 -- for the server to answer a pull
local JAM_SECONDS = 0.45
local TANK_W, TANK_H = 96, 246
local IRON = Color3.fromRGB(70, 76, 86)
local DARK = Color3.fromRGB(16, 20, 25)
local WATER = Color3.fromRGB(50, 150, 235)
local WOOD = Color3.fromRGB(190, 120, 50)

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function centred(parent: Instance, w: number, h: number, color: Color3, zindex: number): Frame
	local f = Kit.frame(parent, 0, 0, w, h, color)
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.ZIndex = zindex
	return f
end

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	-- The tank in the middle fills to the green line.
	local tank = Kit.frame(area, PIVOT_X - TANK_W / 2, 12, TANK_W, TANK_H, DARK)
	tank.ClipsDescendants = true
	Kit.stroke(tank, IRON, 0, 4)
	local water = Kit.frame(tank, 0, TANK_H, TANK_W, TANK_H, WATER)
	local line = Kit.frame(area, PIVOT_X - TANK_W / 2 - 14, 26, TANK_W + 28, 5, Kit.GREEN)
	line.ZIndex = 3

	-- The other player, across the pump. Grey while nobody is there.
	local body = Kit.frame(area, 462, 186, 40, 60, IRON)
	round(body, 5)
	local head = Kit.frame(area, 467, 152, 30, 30, IRON)
	round(head, 6)

	local beam = centred(area, ARM * 2, 16, WOOD, 5)
	beam.Position = UDim2.fromOffset(PIVOT_X, PIVOT_Y)
	round(beam, 6)
	local bolt = centred(area, 34, 34, IRON, 6)
	bolt.Position = UDim2.fromOffset(PIVOT_X, PIVOT_Y)
	round(bolt, 17)
	local theirs = centred(area, 54, 30, IRON, 6)
	round(theirs, 8)
	local mine = centred(area, 108, 60, IRON, 7)
	round(mine, 12)
	local mineStroke = Kit.stroke(mine, Kit.WHITE, 0.3, 3)
	for index = -1, 1 do
		local groove = centred(mine, 5, 34, DARK, 8)
		groove.Position = UDim2.fromOffset(54 + index * 26, 30)
	end
	-- Chevrons run down under the handle when it is time to pull.
	local chevrons: { Frame } = {}
	for index = 1, 3 do
		local holder = Kit.frame(area, PIVOT_X - ARM - 22, 0, 44, 20, Kit.GREEN, 1)
		for _, half in { -1, 1 } do
			local stick = centred(holder, 26, 7, Kit.GREEN, 4)
			stick.Position = UDim2.fromOffset(22 + half * 9, 10)
			stick.Rotation = half * -35
		end
		chevrons[index] = holder
	end

	-- The whole left side takes the hand, so nobody misses the handle.
	local zone = Instance.new("TextButton")
	zone.Text = ""
	zone.AutoButtonColor = false
	zone.Selectable = false
	zone.BackgroundTransparency = 1
	zone.Size = UDim2.fromOffset(205, H)
	zone.ZIndex = 10
	zone.Parent = area

	local latest: any = nil
	local clock = 0
	local swungAt = 0 -- when the beam last changed ends, on our clock
	local pulledAt = -10 -- when we last asked
	local jamUntil = 0
	local angle = if side == 1 then TILT else -TILT -- positive: our end is up
	local level = 0
	local hand: InputObject? = nil
	local from, pulled = 0, 0

	-- Our end is up, and the last pull has been answered.
	local function canPull(): boolean
		return latest ~= nil and latest.up == side and clock - pulledAt > WAIT_SECONDS
	end
	local function pull()
		pulled = 0
		if canPull() then
			pulledAt = clock
			api.sound("Valve")
			api.send("Pull")
		end
	end

	zone.InputBegan:Connect(function(input)
		local isPress = input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
		if isPress and input.UserInputState == Enum.UserInputState.Begin then
			hand = input
			from = input.Position.Y
			pulled = 0
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input)
		local held = hand
		if not held then
			return
		end
		local isMouse = input.UserInputType == Enum.UserInputType.MouseMovement and held.UserInputType == Enum.UserInputType.MouseButton1
		if input ~= held and not isMouse then
			return
		end
		local y = input.Position.Y
		if not canPull() then
			-- Nothing to pull yet. The stroke starts from wherever the hand is.
			from, pulled = y, 0
			return
		end
		-- The hand may slide back up without letting go.
		from = math.min(from, y)
		local scale = math.max(area.AbsoluteSize.Y / H, 0.1)
		pulled = math.clamp((y - from) / scale / TRAVEL, 0, 1)
		if pulled >= 1 then
			pull()
			from = y
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		local held = hand
		if held and (input == held or (input.UserInputType == Enum.UserInputType.MouseButton1 and held.UserInputType == input.UserInputType)) then
			hand = nil
			pulled = 0
		end
	end)
	local began = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA then
			pull()
		end
	end)

	local step = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		local state = latest
		if not state then
			return
		end
		local isUp = canPull()
		local isReady = isUp and clock - swungAt >= state.swing
		local isJammed = clock < jamUntil

		local goal = if isUp then TILT - pulled * TILT * 2 else -TILT
		angle += (goal - angle) * (1 - math.exp(-(if pulled > 0 then 30 else 11) * dt))
		local shown = angle + (if isJammed then math.sin(clock * 80) * 2 else 0)
		beam.Rotation = shown
		local x, y = math.cos(math.rad(shown)) * ARM, math.sin(math.rad(shown)) * ARM
		mine.Position = UDim2.fromOffset(PIVOT_X - x, PIVOT_Y - y)
		theirs.Position = UDim2.fromOffset(PIVOT_X + x, PIVOT_Y + y)

		mine.BackgroundColor3 = if isJammed then Kit.RED elseif isReady then Kit.GREEN elseif isUp then Kit.AMBER else IRON
		mineStroke.Transparency = if isReady then 0 else 0.6
		theirs.BackgroundColor3 = if state.up == side then IRON else Kit.GREEN
		for index, chevron in chevrons do
			chevron.Visible = isReady and pulled < 0.2
			local run = (clock * 1.6 + index / 3) % 1
			chevron.Position = UDim2.fromOffset(PIVOT_X - ARM - 22, 118 + run * 90)
		end

		level += (state.strokes / math.max(state.need, 1) - level) * (1 - math.exp(-10 * dt))
		-- Full means level with the line.
		local height = (TANK_H - 16) * math.clamp(level, 0, 1) + math.sin(clock * 5) * 2
		water.Position = UDim2.fromOffset(0, TANK_H - height)
		water.BackgroundColor3 = if isJammed then Kit.RED else WATER
	end)

	return {
		draw = function(state: any)
			local old = latest
			latest = state
			local isThere = state.manned[3 - side] == true
			body.BackgroundColor3 = if isThere then Kit.CYAN else IRON
			head.BackgroundColor3 = if isThere then Color3.fromRGB(235, 190, 150) else IRON
			if not old then
				return
			end
			if state.jams > old.jams then
				jamUntil = clock + JAM_SECONDS
				swungAt = clock
				pulledAt = -10
				api.sound("Bad")
				api.shake()
			elseif state.up ~= old.up then
				swungAt = clock
				pulledAt = -10
				pulled = 0
				if state.up == side then
					api.sound("Tick")
				end
			end
		end,
		stop = function()
			moved:Disconnect()
			ended:Disconnect()
			began:Disconnect()
			step:Disconnect()
		end,
	}
end

local Pump: Types.Duo = { start = start }

return Pump
