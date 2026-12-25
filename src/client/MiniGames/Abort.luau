--!strict
-- THE CORE, in the server room, while the missiles count down. The rules are in
-- shared/Cyber/AbortPuzzle.luau.
--
-- On the left the three tubes, each with its missile burning. On the right the arm, or
-- both: hold it and it comes down. The slot goes amber when EON is about to pull, and
-- red when it does. An arm that is down locks, and that tube goes dark and shuts.
-- Of two arms the one that is down shakes before it slips again.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local AbortPuzzle = require(ReplicatedStorage.Shared.Cyber.AbortPuzzle)

local H = 270
local STEEL = Color3.fromRGB(112, 118, 126)
local DARK = Color3.fromRGB(24, 25, 28)
local SLOT = Color3.fromRGB(36, 38, 43)
local RED = Color3.fromRGB(255, 38, 28)
local AMBER = Color3.fromRGB(255, 170, 40)
local FIRE = Color3.fromRGB(255, 140, 50)
local HOT = Color3.fromRGB(255, 232, 190)
local BONE = Color3.fromRGB(196, 198, 190)
local COLD = Color3.fromRGB(62, 66, 70)
local TUBE_W, TUBE_GAP, TUBE_H = 62, 10, 246
local PANEL_X = 236 -- where the arms begin
local PANEL_W = 520 - PANEL_X
local SLOT_TOP, SLOT_LONG = 22, 196
local GRIP_H = 46
local SHUT_SECONDS = 0.28
local SILENCE = 0.55 -- after the last one, before it is told

type Tube = { frame: Frame, missile: { Frame }, flame: Frame, core: Frame, left: Frame, right: Frame, shutAt: number? }
type Handle = { slot: Frame, stroke: UIStroke, grip: Frame, bar: Frame, button: TextButton, x: number, thrownAt: number }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local game_ = AbortPuzzle.new(seed, level)
	area.ClipsDescendants = true
	local clock = 0
	local wonAt: number? = nil
	local isTold = false
	local jolt = 0 -- how hard the panel is thrown about, dies away

	local stage = Kit.frame(area, 0, 0, 520, H, DARK, 1)
	stage.Name = "Stage"

	-- THE TUBES
	local tubes: { Tube } = {}
	for index = 1, AbortPuzzle.MISSILES do
		local tube = Kit.frame(stage, 4 + (index - 1) * (TUBE_W + TUBE_GAP), 12, TUBE_W, TUBE_H, Kit.INK)
		tube.Name = "Tube"
		tube.ClipsDescendants = true
		round(tube, 4)
		Kit.stroke(tube, STEEL, 0, 2)
		-- Its own fire under it, and what that lights up.
		local flame = Kit.frame(tube, 6, TUBE_H - 60, TUBE_W - 12, 70, FIRE, 0.15)
		flame.Name = "Flame"
		round(flame, 22)
		local core = Kit.frame(tube, 18, TUBE_H - 58, TUBE_W - 36, 60, HOT, 0)
		core.ZIndex = 2
		round(core, 13)
		local parts = {}
		local function piece(x: number, y: number, w: number, h: number, color: Color3, corner: number?)
			local f = Kit.frame(tube, x, y, w, h, color)
			f.ZIndex = 3
			if corner then
				round(f, corner)
			end
			table.insert(parts, f)
		end
		piece(19, 44, 24, 60, BONE, 12) -- the nose
		piece(19, 74, 24, 116, BONE)
		piece(19, 98, 24, 5, RED)
		piece(19, 150, 24, 4, COLD)
		piece(11, 164, 8, 28, COLD)
		piece(43, 164, 8, 28, COLD)
		local function leaf(x: number): Frame
			local f = Kit.frame(tube, x, 0, TUBE_W / 2 + 1, TUBE_H, STEEL)
			f.ZIndex = 5
			for stripe = 0, 5 do
				Kit.frame(f, 6, 12 + stripe * 42, TUBE_W / 2 - 11, 16, if stripe % 2 == 0 then Color3.fromRGB(150, 116, 34) else DARK).ZIndex = 6
			end
			return f
		end
		tubes[index] = { frame = tube, missile = parts, flame = flame, core = core, left = leaf(-TUBE_W / 2 - 2), right = leaf(TUBE_W + 2), shutAt = nil }
	end

	-- THE ARMS
	local handles: { Handle } = {}
	local pressed: { [number]: InputObject } = {}
	local keys: { boolean } = { false, false }
	local isBoth = false
	local function build()
		for _, handle in handles do
			handle.slot:Destroy()
			handle.grip:Destroy()
			handle.button:Destroy()
		end
		table.clear(handles)
		table.clear(pressed)
		local count = #game_.arms
		for index = 1, count do
			local wide = PANEL_W / count
			local x = PANEL_X + (index - 0.5) * wide
			local slot = Kit.frame(stage, x - 17, SLOT_TOP, 34, SLOT_LONG + GRIP_H, SLOT)
			slot.Name = "Slot"
			round(slot, 8)
			local stroke = Kit.stroke(slot, STEEL, 0, 3)
			-- What is behind it by now.
			local bar = Kit.frame(slot, 5, 5, 24, 0, Kit.GREEN, 0.35)
			bar.ZIndex = 2
			round(bar, 5)
			local grip = Kit.frame(stage, x - 58, SLOT_TOP, 116, GRIP_H, Color3.fromRGB(150, 24, 18))
			grip.Name = "Grip"
			grip.ZIndex = 4
			round(grip, 7)
			Kit.stroke(grip, DARK, 0, 3)
			for line = 0, 2 do
				Kit.frame(grip, 16, 11 + line * 10, 84, 4, DARK, 0.35).ZIndex = 5
			end
			local button = Instance.new("TextButton")
			button.Name = "Arm"
			button.Text = ""
			button.BackgroundTransparency = 1
			button.Position = UDim2.fromOffset(PANEL_X + (index - 1) * wide, 0)
			button.Size = UDim2.fromOffset(wide, H)
			button.ZIndex = 8
			button.Parent = stage
			button.InputBegan:Connect(function(input)
				if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
					pressed[index] = input
				end
			end)
			if count > 1 and not api.isTouch then
				local key = Kit.centered(stage, x - 20, H - 24, 40, 22, 18, Kit.DIM)
				key.Text = tostring(index)
				key.Parent = slot
				key.Position = UDim2.fromOffset(-3, SLOT_LONG + GRIP_H - 30)
				key.ZIndex = 3
			end
			table.insert(handles, { slot = slot, stroke = stroke, grip = grip, bar = bar, button = button, x = x, thrownAt = -9 })
		end
	end
	build()

	local function indexOf(code: Enum.KeyCode): number?
		if code == Enum.KeyCode.One or code == Enum.KeyCode.A or code == Enum.KeyCode.ButtonL1 then
			return 1
		elseif code == Enum.KeyCode.Two or code == Enum.KeyCode.D or code == Enum.KeyCode.ButtonR1 then
			return 2
		end
		return nil
	end
	local function isAll(code: Enum.KeyCode): boolean
		return code == Enum.KeyCode.Space or code == Enum.KeyCode.ButtonA
	end
	local began = UserInputService.InputBegan:Connect(function(input)
		local index = indexOf(input.KeyCode)
		if index then
			keys[index] = true
		elseif isAll(input.KeyCode) then
			isBoth = true
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		local index = indexOf(input.KeyCode)
		if index then
			keys[index] = false
		elseif isAll(input.KeyCode) then
			isBoth = false
		end
		for arm, own in pressed do
			if own == input or (input.UserInputType == Enum.UserInputType.MouseButton1 and own.UserInputType == input.UserInputType) then
				pressed[arm] = nil
			end
		end
	end)

	local function shut(index: number)
		local tube = tubes[index]
		tube.shutAt = clock
		tube.flame.Visible, tube.core.Visible = false, false
		for _, part in tube.missile do
			part.BackgroundColor3 = COLD
		end
		jolt = 1
		api.sound("Thunk")
		api.sound("Bolt")
	end

	local step = RunService.RenderStepped:Connect(function(dt)
		clock += dt
		jolt = math.max(0, jolt - dt * 2.4)
		local held = {}
		for index = 1, #game_.arms do
			-- With one arm any of the keys will do.
			held[index] = isBoth or pressed[index] ~= nil or keys[index] or (#game_.arms == 1 and keys[2])
		end
		for _, event in AbortPuzzle.step(game_, dt, held) do
			if event.kind == "Warn" then
				api.sound("Tick")
			elseif event.kind == "Surge" then
				api.sound("Buzz")
			elseif event.kind == "Torn" then
				handles[event.arm].thrownAt = clock
				jolt = 0.8
				api.sound("Stall")
				api.slip()
			elseif event.kind == "Locked" then
				api.sound("Breaker")
			elseif event.kind == "Slipped" then
				handles[event.arm].thrownAt = clock
				jolt = 0.4
				api.sound("Thunk")
			elseif event.kind == "Stopped" then
				shut(event.arm)
				build()
			elseif event.kind == "Won" then
				shut(event.arm)
				wonAt = clock
			end
		end

		-- All of it shakes with the engines that are still burning, and the last one is
		-- the worst. Then it is still.
		local burning = AbortPuzzle.MISSILES + 1 - game_.missile
		local shake = (if burning > 0 then 0.7 + 0.5 * (AbortPuzzle.MISSILES - burning) else 0) + 7 * jolt * jolt
		stage.Position = UDim2.fromOffset(math.noise(clock * 17, 1) * 2 * shake, math.noise(clock * 17, 9) * 2 * shake)

		for index, tube in tubes do
			local at = tube.shutAt
			if at then
				local done = math.clamp((clock - at) / SHUT_SECONDS, 0, 1) ^ 2
				tube.left.Position = UDim2.fromOffset(math.round(-(TUBE_W / 2 + 2) * (1 - done)), 0)
				tube.right.Position = UDim2.fromOffset(math.round(TUBE_W + 2 - (TUBE_W / 2 + 2) * done), 0)
			else
				local flicker = math.noise(clock * 9, index * 7)
				local high = 62 + 26 * flicker + (if index == game_.missile then 16 else 0)
				tube.flame.Position = UDim2.fromOffset(6, TUBE_H - high)
				tube.flame.Size = UDim2.fromOffset(TUBE_W - 12, high + 24)
				tube.core.Position = UDim2.fromOffset(18, TUBE_H - high * 0.72)
				tube.core.Size = UDim2.fromOffset(TUBE_W - 36, high)
			end
		end

		for index, handle in handles do
			local arm = game_.arms[index]
			if not arm then
				continue
			end
			local isDown = arm.pull >= 1 or wonAt ~= nil
			local pull = if wonAt then 1 else arm.pull
			local isLoose = isDown and wonAt == nil and arm.slipsAt - game_.clock < AbortPuzzle.SHAKES
			local color = if isDown then Kit.GREEN elseif arm.mode == "Surge" then RED elseif arm.mode == "Warn" then AMBER else STEEL
			handle.stroke.Color = color
			handle.slot.BackgroundColor3 = if isDown or arm.mode == "Calm" then SLOT else SLOT:Lerp(color, 0.45)
			handle.bar.Size = UDim2.fromOffset(24, math.max(0, pull * SLOT_LONG))
			-- It trembles in the hand, and it kicks when EON has it.
			local tremble = if isLoose then 4 elseif isDown then 0 elseif arm.mode == "Surge" then 5 elseif arm.mode == "Warn" then 2 elseif held[index] then 1 else 0
			local thrown = math.max(0, 1 - (clock - handle.thrownAt) / 0.3)
			handle.grip.Position = UDim2.fromOffset(
				handle.x - 58 + math.noise(clock * 30, index) * 2 * tremble,
				SLOT_TOP + pull * SLOT_LONG - thrown * 12 + math.noise(clock * 30, index + 5) * 2 * tremble
			)
			handle.grip.BackgroundColor3 = if isLoose and clock * 6 % 1 < 0.5
				then AMBER
				elseif isDown
				then Color3.fromRGB(44, 92, 60)
				elseif held[index] and clock - handle.thrownAt > AbortPuzzle.NUMB then Color3.fromRGB(206, 40, 28)
				else Color3.fromRGB(150, 24, 18)
		end

		if wonAt and not isTold and clock - wonAt >= SILENCE then
			isTold = true
			api.win()
		end
	end)

	return function()
		began:Disconnect()
		ended:Disconnect()
		step:Disconnect()
	end
end

local Game: Types.Game = {
	goal = "Haul it down. Let go when it goes red",
	start = start,
}

return Game
