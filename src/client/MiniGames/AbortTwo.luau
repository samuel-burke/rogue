--!strict
-- THE CORE for two, while the missiles count down: one arm in the server room, one at the
-- silo desk. Each player's own is theirs to haul, the partner's is only seen. The server
-- plays it (shared/Cyber/AbortDuo.luau). This draws, and says when there is a hand on it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Kit = require(script.Parent.Parent.ScreenKit)
local Types = require(script.Parent.Types)
local AbortArt = require(script.Parent.AbortArt)
local AbortPuzzle = require(ReplicatedStorage.Shared.Cyber.AbortPuzzle)

local SAY_EVERY = 0.12 -- that the hand is still on it

local function start(area: Frame, side: number, api: Types.DuoApi): Types.DuoView
	area.ClipsDescendants = true
	local stage = Kit.frame(area, 0, 0, 520, AbortArt.H, AbortArt.DARK, 1)
	stage.Name = "Stage"
	local shutTube, drawTubes = AbortArt.tubes(stage, AbortPuzzle.MISSILES)

	local state: any = nil
	local clock, jolt = 0, 0
	local shown = { 0, 0 } -- where the arms are drawn
	local pressed: { [number]: InputObject } = {}
	local keys = { false, false }
	local isAny = false
	local isSaid = { false, false }
	local saidAt = { -1, -1 }

	local handles: { AbortArt.Handle } = {}
	local names: { TextLabel } = {}
	for index = 1, 2 do
		local wide = AbortArt.PANEL_W / 2
		local left = AbortArt.PANEL_X + (index - 1) * wide
		handles[index] = AbortArt.handle(stage, left + wide / 2)
		local name = Kit.centered(stage, left, 0, wide, 20, 15, if index == side then Kit.WHITE else Kit.DIM)
		name.Name = "Whose"
		names[index] = name
		local button = Instance.new("TextButton")
		button.Name = "Arm"
		button.Text = ""
		button.BackgroundTransparency = 1
		button.Position = UDim2.fromOffset(left, 0)
		button.Size = UDim2.fromOffset(wide, AbortArt.H)
		button.ZIndex = 8
		button.Parent = stage
		button.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				pressed[index] = input
			end
		end)
	end

	local function mayHold(index: number): boolean
		return index == side or (state ~= nil and not state.manned[index])
	end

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
			isAny = true
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		local index = indexOf(input.KeyCode)
		if index then
			keys[index] = false
		elseif isAll(input.KeyCode) then
			isAny = false
		end
		for arm, own in pressed do
			if own == input or (input.UserInputType == Enum.UserInputType.MouseButton1 and own.UserInputType == input.UserInputType) then
				pressed[arm] = nil
			end
		end
	end)

	local step = RunService.RenderStepped:Connect(function(delta: number)
		if not state then
			return
		end
		local dt = math.min(delta, 0.1)
		clock += dt
		jolt = math.max(0, jolt - dt * 2.4)
		-- Somebody with a partner has one arm, so every key is that one.
		local isPair = state.manned[3 - side]
		local burning = 0
		for _, isStopped in state.stopped do
			burning += if isStopped then 0 else 1
		end
		for index, handle in handles do
			local arm = state.arms[index]
			local isDown = arm.pull >= 1 or (not state.isLast and state.stopped[index])
			local isHeld = mayHold(index) and (isAny or pressed[index] ~= nil or keys[index] or (isPair and keys[3 - index]))
			if isHeld and clock - saidAt[index] >= SAY_EVERY then
				api.send("Grip", index)
				isSaid[index], saidAt[index] = true, clock
			elseif not isHeld and isSaid[index] then
				api.send("Let", index)
				isSaid[index], saidAt[index] = false, -1
			end
			-- Ahead of the server while it gives, and gently back to what is so.
			if isHeld and not isDown and arm.mode ~= "Surge" then
				shown[index] = math.min(0.99, shown[index] + dt / AbortPuzzle.PULL[state.level] / state.haul)
			end
			shown[index] += (arm.pull - shown[index]) * (1 - math.exp(-6 * dt))
			AbortArt.drawHandle(handle, {
				pull = if isDown then 1 else shown[index],
				mode = arm.mode,
				isDown = isDown,
				isLoose = arm.isLoose == true,
				isHeld = isHeld,
			}, clock, index, AbortPuzzle.NUMB)
			names[index].Text = if index == side then "YOU" elseif isPair then "PARTNER" else ""
		end
		local shake = (if burning > 0 then 0.7 + 0.5 * (AbortPuzzle.MISSILES - burning) else 0) + 7 * jolt * jolt
		stage.Position = UDim2.fromOffset(math.noise(clock * 17, 1) * 2 * shake, math.noise(clock * 17, 9) * 2 * shake)
		drawTubes(clock, function(index)
			return if state.isLast then index == 3 else index ~= 3
		end)
	end)

	return {
		draw = function(new: any)
			local old = state
			state = new
			for index, isStopped in new.stopped do
				if isStopped and not (old and old.stopped[index]) then
					shutTube(index, if old then clock else clock - 1)
					if old then
						jolt = 1
						api.sound("Thunk")
						api.sound("Bolt")
					end
				end
			end
			if not old then
				for index, arm in new.arms do
					shown[index] = arm.pull
				end
				return
			end
			for index, arm in new.arms do
				local before = old.arms[index]
				if mayHold(index) then
					if arm.mode == "Warn" and before.mode ~= "Warn" then
						api.sound("Tick")
					elseif arm.mode == "Surge" and before.mode ~= "Surge" then
						api.sound("Buzz")
					end
				end
				if arm.pull < before.pull - 0.2 then
					handles[index].thrownAt = clock
				end
			end
			if new.torn > old.torn then
				jolt = 0.8
				api.sound("Stall")
				api.shake()
			end
			if new.slipped > old.slipped then
				jolt = math.max(jolt, 0.4)
				api.sound("Thunk")
			end
			if new.locked > old.locked then
				api.sound("Breaker")
			end
		end,
		stop = function()
			for index = 1, 2 do
				if isSaid[index] then
					api.send("Let", index)
				end
			end
			step:Disconnect()
			began:Disconnect()
			ended:Disconnect()
		end,
	}
end

local AbortTwo: Types.Duo = {
	start = start,
}

return AbortTwo
