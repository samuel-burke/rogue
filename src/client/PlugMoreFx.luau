--!strict
-- What is seen and heard of the ways of shared/PlugMore.luau. The server builds the things
-- (server/PlugMoreGear.luau) and says what begins when; here they move, for PlugFx.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlugMore = require(ReplicatedStorage.Shared.PlugMore)

local PlugMoreFx = {}

-- As in PlugFx.luau: what each noise of the server's sounds like.
PlugMoreFx.NOISES = {
	BreakerClack = { "Lever" },
	BreakerTrip = { "Shock", "Slam" },
	MirrorTurn = { "ValveTurn" },
	BeamCharge = { "HeliCharge" },
	BeamFire = { "WarRail" },
	CoreCrack = { "DroneSmash", "PlateUp" },
	CoreWind = { "WarWind" },
	CoreGlare = { "EyeSeen", "Shock" },
	ShutterRing = { "PlateRing" },
} :: { [string]: { string } }

local RED = Color3.fromRGB(255, 52, 34)
local AMBER = Color3.fromRGB(255, 158, 58)
local HOT = Color3.fromRGB(255, 226, 170)
local PALE = Color3.fromRGB(226, 238, 255)
local DEAD = Color3.fromRGB(20, 21, 24)
local BEAM = Color3.fromRGB(255, 74, 48)
local OUT = CFrame.Angles(0, math.rad(90), 0)

type Gear = { [string]: Instance }
-- One for each place. `mine` is a folder that only this screen has.
export type Show = { mine: Instance, turns: { [string]: number }, beams: { Part }, glow: PointLight?, last: number }

function PlugMoreFx.new(mine: Instance): Show
	return { mine = mine, turns = {}, beams = {}, glow = nil, last = 0 }
end

-- Another lock, or none.
function PlugMoreFx.clear(show: Show)
	table.clear(show.turns)
	for _, beam in show.beams do
		beam:Destroy()
	end
	table.clear(show.beams)
end

local function paint(item: Instance?, color: Color3, isLit: boolean)
	if item and item:IsA("BasePart") then
		item.Color = color
		item.Material = if isLit then Enum.Material.Neon else Enum.Material.SmoothPlastic
	end
end

local function place(item: Instance?, at: CFrame)
	if item and item:IsA("BasePart") then
		item.CFrame = at
	end
end

-- Towards it, and not at once: a needle swings, a handle snaps.
local function ease(show: Show, key: string, goal: number, pace: number, dt: number): number
	local now = show.turns[key]
	now = if now == nil then goal else now + (goal - now) * (1 - math.exp(-pace * dt))
	show.turns[key] = now
	return now
end

local function read(item: Instance?, text: string, color: Color3)
	local gui = item and item:FindFirstChild("Gui")
	local label = gui and gui:FindFirstChild("Text")
	if label and label:IsA("TextLabel") then
		if label.Text ~= text then
			label.Text = text
		end
		label.TextColor3 = color
	end
end

-- BREAKERS

local function showBreakers(show: Show, view: any, frame: CFrame, gear: Gear, now: number, dt: number)
	local isOut = view.isTripped and now % 0.3 < 0.15
	for index, isDown in view.on do
		local at = frame * CFrame.new(PlugMore.BREAKER_AT[index])
		-- Up is on, as it is on a real one.
		local up = ease(show, `b{index}`, if isDown then 1 else 0, 26, dt)
		place(gear[`Handle{index}`], at * CFrame.new(0, 0.05 + 0.6 * up, -0.36) * CFrame.Angles(math.rad(-22 + 44 * up), 0, 0))
		paint(gear[`Lamp{index}`], if isDown then AMBER else DEAD, isDown)
	end
	local meter = frame * CFrame.new(PlugMore.METER_AT) * CFrame.new(0, -2.1 * 0.3, -0.22)
	-- The dial ends well after the line, and never in the same place.
	local most = math.max(60, math.ceil(view.target * 1.45 / 10) * 10)
	local function turn(load: number): CFrame
		return meter * CFrame.Angles(0, 0, math.rad(PlugMore.NEEDLE * (2 * math.clamp(load / most, 0, 1.04) - 1)))
	end
	local load = ease(show, "load", if view.isTripped then 0 else view.load, 9, dt)
	local shake = if view.load > 0 then math.noise(now * 7, 0.3, 0.1) * 0.8 else 0
	place(gear.Needle, turn(load + shake) * CFrame.new(0, PlugMore.NEEDLE_LONG / 2, 0))
	place(gear.Mark, turn(view.target) * CFrame.new(0, PlugMore.NEEDLE_LONG + 0.02, 0.01))
	local isRight = view.load == view.target and not view.isTripped
	paint(gear.Needle, if isRight then AMBER else PALE, true)
	read(gear.Reads, if isOut then "" else tostring(view.load), if isRight then AMBER else PALE)
	read(gear.Rated, if isOut then "" else tostring(view.target), RED)
end

-- MIRRORS

-- Which way the glass looks, in degrees: "/" and "\" from above (PlugMore.trace).
local function facing(isTurned: boolean): number
	return if isTurned then -135 else -45
end

local function showMirrors(show: Show, view: any, frame: CFrame, gear: Gear, now: number, dt: number)
	local index = 1
	while gear[`Glass{index}`] do
		local glass = gear[`Glass{index}`]
		if glass:IsA("BasePart") and view.turned[index] ~= nil then
			local goal = facing(view.turned[index])
			local way = math.rad(ease(show, `m{index}`, goal, 14, dt))
			local at = CFrame.new(glass.Position) * frame.Rotation * CFrame.Angles(0, way, 0)
			glass.CFrame = at
			place(gear[`Head{index}`], at * CFrame.new(0, -0.2, 0))
		end
		index += 1
	end
	local share = math.clamp((now - view.from) / math.max(0.01, view.ends - view.from), 0, 1)
	local lens = gear.LaserLens
	if view.phase == "Charge" then
		-- It whines, and flickers faster and faster.
		paint(lens, DEAD:Lerp(BEAM, share), now * (8 + 22 * share) % 1 < 0.35 + 0.6 * share)
	else
		paint(lens, if view.phase == "Lit" then HOT else DEAD, view.phase == "Lit")
	end
	local path = if view.phase == "Lit" then view.path else nil
	local count = if path then #path - 1 else 0
	for number = 1, math.max(count, #show.beams) do
		local beam = show.beams[number]
		if not beam and path then
			beam = Instance.new("Part")
			beam.Name = "LaserBeam"
			beam.Shape = Enum.PartType.Cylinder
			beam.Anchored = true
			beam.CanCollide, beam.CanQuery, beam.CanTouch, beam.CastShadow = false, false, false, false
			beam.Material = Enum.Material.Neon
			beam.Color = BEAM
			local light = Instance.new("PointLight")
			light.Color = BEAM
			light.Range = 12
			light.Brightness = 3
			light.Parent = beam
			beam.Parent = show.mine
			show.beams[number] = beam
		end
		if beam then
			local isOn = path ~= nil and number <= count
			beam.Transparency = if isOn then 0.05 + 0.5 * share ^ 3 else 1
			local light = beam:FindFirstChildOfClass("PointLight")
			if light then
				light.Enabled = isOn
			end
			if isOn and path then
				local a = frame * Vector3.new(path[number][1], path[number][2], path[number][3])
				local b = frame * Vector3.new(path[number + 1][1], path[number + 1][2], path[number + 1][3])
				local wide = 0.34 + 0.08 * math.sin(now * 60)
				beam.Size = Vector3.new(math.max(0.05, (b - a).Magnitude), wide, wide)
				beam.CFrame = CFrame.lookAt((a + b) / 2, b) * OUT
			end
		end
	end
end

-- SHUTTERS

local function showShutters(show: Show, view: any, frame: CFrame, gear: Gear, now: number, dt: number)
	local middle = frame * CFrame.new(PlugMore.CORE_AT)
	local isShut = now < view.shut
	local plates = 0
	while gear[`Shut1_{plates + 1}`] do
		plates += 1
	end
	if plates == 0 then
		return
	end
	-- For a moment after a layer is gone they close altogether.
	local wide = ease(show, "wide", if isShut then 4 else view.wide, 10, dt)
	for ring, slit in view.slits do
		local way = PlugMore.slitAt(slit, now)
		local each = (360 - wide) / plates
		local far = if ring == 1 then 2.05 else 1.7
		for index = 1, plates do
			local plate = gear[`Shut{ring}_{index}`]
			if plate and plate:IsA("BasePart") then
				-- Bearings go to +X, turns about Y the other way.
				local turn = -(way + wide / 2 + (index - 0.5) * each)
				plate.Size = Vector3.new(2 * far * math.tan(math.rad(each / 2)) + 0.05, 2.7, 0.24)
				plate.CFrame = middle * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, 0, -far)
			end
		end
	end
	local target = gear.CoreTarget
	local core = target and target:FindFirstChild("Core")
	if core and core:IsA("BasePart") then
		local isTold = view.tell ~= nil
		local share = if isTold then 1 - math.clamp((view.tell - now) / PlugMore.GLARE_TELL, 0, 1) else 0
		local color = if isTold then RED:Lerp(PALE, share) else RED:Lerp(AMBER, view.hurt)
		core.Color = color
		local size = 1.7 + 0.5 * share + (if view.hurt > 0 then 0.06 * math.sin(now * 40) else 0)
		core.Size = Vector3.one * size
		local light = core:FindFirstChildOfClass("PointLight")
		if light then
			light.Color = color
			light.Range = 14 + 26 * share
			light.Brightness = 2 + 8 * share
		end
	end
end

local SHOW: { [string]: (show: Show, view: any, frame: CFrame, gear: Gear, now: number, dt: number) -> () } = {
	Breakers = showBreakers,
	Mirrors = showMirrors,
	Shutters = showShutters,
}

-- Every frame. `now` is on the fight's own clock. False if it is not one of these.
function PlugMoreFx.step(show: Show, way: string, view: any, frame: CFrame, gear: Gear, now: number): boolean
	local draw = SHOW[way]
	if not draw then
		return false
	end
	local dt = math.clamp(now - show.last, 0, 0.1)
	show.last = now
	draw(show, view, frame, gear, now, dt)
	return true
end

-- It is open: nothing of it burns or turns any more.
function PlugMoreFx.stop(show: Show, gear: Gear)
	for _, beam in show.beams do
		beam.Transparency = 1
		local light = beam:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = false
		end
	end
	paint(gear.LaserLens, DEAD, false)
	local target = gear.CoreTarget
	local core = target and target:FindFirstChild("Core")
	if core and core:IsA("BasePart") then
		paint(core, DEAD, false)
		local light = core:FindFirstChildOfClass("PointLight")
		if light then
			light.Enabled = false
		end
	end
end

return PlugMoreFx
