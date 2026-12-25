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
local AbortArt = require(script.Parent.AbortArt)
local AbortPuzzle = require(ReplicatedStorage.Shared.Cyber.AbortPuzzle)

local H, PANEL_X, PANEL_W, SLOT_LONG, GRIP_H = AbortArt.H, AbortArt.PANEL_X, AbortArt.PANEL_W, AbortArt.SLOT_LONG, AbortArt.GRIP_H
local SILENCE = 0.55 -- after the last one, before it is told

type Handle = { art: AbortArt.Handle, button: TextButton }

local function start(area: Frame, level: number, seed: number, api: Types.Api): () -> ()
	local game_ = AbortPuzzle.new(seed, level)
	area.ClipsDescendants = true
	local clock = 0
	local wonAt: number? = nil
	local isTold = false
	local jolt = 0 -- how hard the panel is thrown about, dies away

	local stage = Kit.frame(area, 0, 0, 520, H, AbortArt.DARK, 1)
	stage.Name = "Stage"

	local shutTube, drawTubes = AbortArt.tubes(stage, AbortPuzzle.MISSILES)

	-- THE ARMS
	local handles: { Handle } = {}
	local pressed: { [number]: InputObject } = {}
	local keys: { boolean } = { false, false }
	local isBoth = false
	local function build()
		for _, handle in handles do
			handle.art.slot:Destroy()
			handle.art.grip:Destroy()
			handle.button:Destroy()
		end
		table.clear(handles)
		table.clear(pressed)
		local count = #game_.arms
		for index = 1, count do
			local wide = PANEL_W / count
			local x = PANEL_X + (index - 0.5) * wide
			local art = AbortArt.handle(stage, x)
			local slot = art.slot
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
			table.insert(handles, { art = art, button = button })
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
		shutTube(index, clock)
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
				handles[event.arm].art.thrownAt = clock
				jolt = 0.8
				api.sound("Stall")
				api.slip()
			elseif event.kind == "Locked" then
				api.sound("Breaker")
			elseif event.kind == "Slipped" then
				handles[event.arm].art.thrownAt = clock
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

		drawTubes(clock, function(index)
			return index == game_.missile
		end)

		for index, handle in handles do
			local arm = game_.arms[index]
			if not arm then
				continue
			end
			local isDown = arm.pull >= 1 or wonAt ~= nil
			local pull = if wonAt then 1 else arm.pull
			local isLoose = isDown and wonAt == nil and arm.slipsAt - game_.clock < AbortPuzzle.SHAKES
			AbortArt.drawHandle(handle.art, { pull = pull, mode = arm.mode, isDown = isDown, isLoose = isLoose, isHeld = held[index] == true }, clock, index, AbortPuzzle.NUMB)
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
