--!strict
-- Being hurt, the way a film shows it, in place of Roblox's health bar: the edges of
-- the picture go dark red, more the worse it is, and a hit comes in from the side it
-- was fired from. Badly hurt, the colour drains as well. No number and no bar. It all
-- goes again as the wounds do.
--
-- Under the HUD, so that nothing that has to be read is covered. The colour is an effect
-- of its own next to the hall's (Lights.luau) and the scenes' (Cinema.luau). It touches
-- neither, nor the exposure, and is off while nobody is hurt.
--
-- With reduced motion nothing beats or jumps: it only gets darker, slowly.
--
-- Off switch: Hurt.ENABLED = false, and being shot is the shake and the red flash of
-- before, with nothing to tell how badly.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Hurt = { ENABLED = true }

local BLOOD, FRESH = Color3.fromRGB(46, 3, 2), Color3.fromRGB(112, 9, 6)
local MOST = 0.78 -- of an edge: the picture is never shut
local PULSE = 0.5 -- a hit, on top, and more from where it came
local PULSE_SECONDS = 0.45 -- to a third of itself
local PALE_FROM, PALEST = 0.55, 0.6 -- health where colour starts to go, and how much goes
local BEAT_UNDER = 0.4 -- health under which the edges beat, slowly
local BEAT, BEAT_SECONDS = 0.09, 1.15
local EASE = 5 -- how fast the picture follows, going up and healing

-- Where each edge is, which way it fades, and which way it looks from the middle.
local EDGES = {
	{ at = Vector2.new(0, 0), size = Vector2.new(1, 0.4), turn = 90, way = Vector2.new(0, 1) }, -- ahead
	{ at = Vector2.new(0, 0.6), size = Vector2.new(1, 0.4), turn = -90, way = Vector2.new(0, -1) }, -- behind
	{ at = Vector2.new(0, 0), size = Vector2.new(0.3, 1), turn = 0, way = Vector2.new(-1, 0) },
	{ at = Vector2.new(0.7, 0), size = Vector2.new(0.3, 1), turn = 180, way = Vector2.new(1, 0) },
}

-- How dark the edges are and how much colour is gone, at this share of full health.
function Hurt.look(health: number): (number, number)
	health = math.clamp(health, 0, 1)
	return math.min(MOST, (1 - health) * 0.85), PALEST * math.clamp((PALE_FROM - health) / (PALE_FROM - 0.1), 0, 1)
end

-- How much of a hit each edge gets, for one from `toward`: right and ahead, as the
-- camera sees it. Without it they all get the same.
function Hurt.shares(toward: Vector2?): { number }
	local shares = {}
	for index, edge in EDGES do
		shares[index] = if toward and toward.Magnitude > 0.01 then 0.25 + 0.95 * math.max(0, edge.way:Dot(toward.Unit)) else 0.6
	end
	return shares
end

-- The guard that has just fired, if it can be seen which: the one that was after you,
-- or else any whose shot is in the air (server/Nest.luau, server/Raid.luau).
local function shooter(userId: number): Vector3?
	local sorties = Workspace:FindFirstChild("Sorties")
	local swarm = sorties and sorties:FindFirstChild("Swarm")
	local found: Vector3? = nil
	local list = if swarm then swarm:GetChildren() else {}
	for _, walker in CollectionService:GetTagged("Walker") do
		table.insert(list, walker)
	end
	for _, drone in list do
		local core = if drone:GetAttribute("Aim") == "Fire" then drone:FindFirstChild("Body") else nil
		if core and core:IsA("BasePart") then
			if drone:GetAttribute("Target") == userId then
				return core.Position
			end
			found = core.Position
		end
	end
	return found
end

local started = false
function Hurt.start()
	if started or not Hurt.ENABLED then
		return
	end
	started = true
	local me = Players.LocalPlayer :: Player

	local gui = Instance.new("ScreenGui")
	gui.Name = "Hurt"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = -2
	gui.Enabled = false
	local frames: { Frame } = {}
	for index, edge in EDGES do
		local frame = Instance.new("Frame")
		frame.Name = `Edge{index}`
		frame.Position = UDim2.fromScale(edge.at.X, edge.at.Y)
		frame.Size = UDim2.fromScale(edge.size.X, edge.size.Y)
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Active = false
		local fade = Instance.new("UIGradient")
		fade.Rotation = edge.turn
		-- A curve, so that no line shows where it ends.
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.25, 0.42),
			NumberSequenceKeypoint.new(0.5, 0.74),
			NumberSequenceKeypoint.new(0.75, 0.93),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = frame
		frame.Parent = gui
		frames[index] = frame
	end
	gui.Parent = me:WaitForChild("PlayerGui")
	local drain = Instance.new("ColorCorrectionEffect")
	drain.Name = "HurtColor"
	drain.Enabled = false
	drain.Parent = game:GetService("Lighting")

	local goal, pale = 0, 0 -- where it should be
	local dark, drained = 0, 0 -- and where it is
	local pulses = { 0, 0, 0, 0 }
	local isBeating = false
	local beatAt = 0

	local function hit()
		local camera = Workspace.CurrentCamera
		local character = me.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local from = shooter(me.UserId)
		local toward: Vector2? = nil
		if camera and from and root and root:IsA("BasePart") then
			local ahead = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
			local way = (from - root.Position) * Vector3.new(1, 0, 1)
			if ahead.Magnitude > 0.05 and way.Magnitude > 0.5 then
				ahead = ahead.Unit
				toward = Vector2.new(way:Dot(ahead:Cross(Vector3.yAxis)), way:Dot(ahead))
			end
		end
		for index, share in Hurt.shares(toward) do
			pulses[index] = math.max(pulses[index], PULSE * share)
		end
	end

	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid or not humanoid:IsA("Humanoid") or me.Character ~= character then
			return
		end
		local last = humanoid.Health
		local function read()
			if me.Character ~= character then
				return
			end
			local health = humanoid.Health
			local share = health / math.max(humanoid.MaxHealth, 1)
			goal, pale = Hurt.look(share)
			isBeating = share > 0 and share < BEAT_UNDER
			-- A body that comes with less than it should has not been hit.
			if health < last - 0.5 and not GuiService.ReducedMotionEnabled then
				hit()
			end
			last = health
		end
		humanoid.HealthChanged:Connect(read)
		read()
		if humanoid.Health > 0 then
			table.clear(pulses)
			for index in EDGES do
				pulses[index] = 0
			end
		end
	end
	me.CharacterAdded:Connect(watch)
	if me.Character then
		task.spawn(watch, me.Character)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local pulse = math.max(pulses[1], pulses[2], pulses[3], pulses[4])
		if goal <= 0 and dark < 0.005 and drained < 0.005 and pulse < 0.01 then
			if gui.Enabled then
				dark, drained = 0, 0
				gui.Enabled, drain.Enabled = false, false
			end
			return
		end
		local isStill = GuiService.ReducedMotionEnabled
		local step = 1 - math.exp(-(if isStill then 1.5 else EASE) * dt)
		dark += (goal - dark) * step
		drained += (pale - drained) * step
		local beat = 0
		if isBeating and not isStill then
			-- Once down and a softer second, like a heart, and nothing in between.
			beatAt = (beatAt + dt / BEAT_SECONDS) % 1
			beat = BEAT * (math.exp(-((beatAt - 0.15) / 0.07) ^ 2) + 0.6 * math.exp(-((beatAt - 0.4) / 0.09) ^ 2))
		end
		local isAway = me:GetAttribute("InScene") == true
		gui.Enabled = not isAway
		local fall = math.exp(-dt / PULSE_SECONDS)
		for index, frame in frames do
			local strength = math.min(MOST + 0.12, dark + beat + pulses[index])
			frame.BackgroundTransparency = 1 - strength
			frame.BackgroundColor3 = BLOOD:Lerp(FRESH, math.clamp(pulses[index] / PULSE, 0, 1))
			pulses[index] *= fall
		end
		drain.Enabled = drained > 0.005 and not isAway
		drain.Saturation = -drained
		drain.Contrast = 0.08 * drained
	end)
end

return Hurt
