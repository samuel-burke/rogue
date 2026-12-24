--!strict
-- Lights follow the round state, as in the lights and sound plan. A system
-- falling or coming back pulls every light down or up once, and a lost round
-- takes the hall one bank at a time (Defeat.luau has the times). The panel over a
-- system that EON holds, or that nobody has started again, is out.
--
-- Under all of that the hall gets darker for the whole game: each step of the
-- round's `Mood` dims the white lights and turns them redder, and they stay there
-- between rounds (shared/Decline.luau has the numbers). Only a round won brings the
-- clean light back, for as long as its result is up.

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Decline = require(ReplicatedStorage.Shared.Decline)
local DaySky = require(script.Parent.DaySky)
local Defeat = require(script.Parent.Defeat)
local Moments = require(script.Parent.Moments)
local Sounds = require(script.Parent.Sounds)

-- Calm is neutral and a little warm, like strip lights in a bunker.
local WHITE = Color3.fromRGB(255, 244, 226)
local AMBER = Color3.fromRGB(255, 112, 18)
local RED = Color3.fromRGB(255, 30, 20)
local OFF = Color3.fromRGB(16, 18, 22)
local LINE_WHITE = Color3.fromRGB(255, 234, 202)
local LINE_RED = Color3.fromRGB(255, 70, 52)
local CALM = Color3.fromRGB(255, 252, 246)
local WARM = Color3.fromRGB(255, 232, 226)
-- What white, the picture and the air in the hall turn into at the very worst.
-- This air is as bright as the calm one, so faces and floors stay readable.
local WORN = Color3.fromRGB(255, 178, 138)
local WORN_GRADE = Color3.fromRGB(255, 220, 206)
local WORN_AIR = Color3.new(0.41, 0.29, 0.27)
local STEP_SECONDS = 4 -- to sink one step, and from a result back into the round
local RELIEF = 1.2 -- the lamps after a win
-- A system won back is weak: its lamp and its panel burn low and sputter.
local WEAK_LAMP, WEAK_PANEL = 0.55, 0.8
local TRIM = {
	DecorPlatformEdge = true,
	DecorPlatformInlay = true,
	DecorRibLine = true,
	DecorMapTrim = true,
	DecorSlat = true,
}

-- What one moment does to every light: how far it goes, how long it stays there
-- and how long the way back takes.
local PULSES: { [string]: { to: number, hold: number, back: number } } = {
	Taken = { to = 0.2, hold = 0.25, back = 0.9 },
	Freed = { to = 1.5, hold = 0.1, back = 1.3 },
	Low = { to = 0.15, hold = 0.45, back = 1.4 },
	LastWave = { to = 0.1, hold = 0.5, back = 1.5 },
}
local PULSE_REST = 1
local ROOMS_LOW = 0.22 -- the other rooms' lamps in a blackout, red

local Lights = {}

-- Where each light should be once nothing is happening to it.
local goals: { [Light]: number } = {}
local colors: { [BasePart]: Color3 } = {}

local function set(part: BasePart, color: Color3, brightness: number, seconds: number)
	local info = TweenInfo.new(seconds)
	colors[part] = color
	TweenService:Create(part, info, { Color = color }):Play()
	part.Material = if brightness > 0 then Enum.Material.Neon else Enum.Material.SmoothPlastic
	local light = part:FindFirstChildWhichIsA("Light")
	if light then
		-- On its own: a pulse takes over the brightness, and would stop both.
		TweenService:Create(light, info, { Color = color }):Play()
		goals[light] = brightness
		TweenService:Create(light, info, { Brightness = brightness }):Play()
	end
end

-- Every light sinks to this share of itself and climbs back, in `seconds`. With
-- `hold` it stays down for that long first.
function Lights.beat(to: number, seconds: number, hold: number?)
	local down = TweenInfo.new(0.06)
	for light, goal in goals do
		if goal > 0 then
			TweenService:Create(light, down, { Brightness = goal * to }):Play()
		end
	end
	task.delay(0.08 + (hold or 0), function()
		local up = TweenInfo.new(math.max(0.1, seconds - 0.1), Enum.EasingStyle.Sine)
		for light, goal in goals do
			TweenService:Create(light, up, { Brightness = goal }):Play()
		end
	end)
end

function Lights.start(room: Instance, round: Instance)
	local grade = Lighting:WaitForChild("Grade")
	-- Eyes get used to the night: under the open sky the picture opens up.
	local inside = { exposure = Lighting.ExposureCompensation, sky = Lighting.OutdoorAmbient }
	local air = Lighting.Ambient
	local isOut = false
	local look = Decline.look(0, 0)
	-- Everything that hangs on both where the camera is and how dark the base is.
	local function setAir(seconds: number)
		-- Out there it depends on the time of day (DaySky.luau).
		local open = DaySky.look()
		local place = if isOut then { exposure = open.exposure, sky = open.sky } else inside
		TweenService:Create(Lighting, TweenInfo.new(seconds, Enum.EasingStyle.Sine), {
			ExposureCompensation = place.exposure + (if isOut then -look.outside else look.inside),
			OutdoorAmbient = place.sky,
			Ambient = air:Lerp(WORN_AIR, look.red),
		}):Play()
	end
	DaySky.follow(function()
		if isOut then
			setAir(0.4)
		end
	end)
	local ceiling = room:WaitForChild("CeilingLights")
	local strips = room:WaitForChild("FloorStrips")
	local stations = room:WaitForChild("Stations")
	-- Strip lights in the ribs, the beams and the platform. Soft white in calm,
	-- red in an attack, and out when the power goes.
	local trim: { BasePart } = {}
	for _, part in room:WaitForChild("Decor"):GetDescendants() do
		if part:IsA("BasePart") and TRIM[part.Name] then
			table.insert(trim, part)
			-- Only the wall lines light the room, and without shadows.
			if part.Name == "DecorRibLine" then
				local light = Instance.new("PointLight")
				light.Range = 16
				light.Brightness = 0
				light.Shadows = false
				light.Parent = part
			end
		end
	end
	-- Desk legs glow with the lamp of their station.
	local legs: { BasePart } = {}
	for _, part in room:WaitForChild("Decor"):GetDescendants() do
		if part:IsA("BasePart") and part.Name == "DecorDeskLeg" then
			table.insert(legs, part)
		end
	end
	local trimMode, trimKey = "White", ""
	local function setTrim(mode: string, seconds: number?)
		local key = `{mode}{look.red}{look.lift}`
		if key == trimKey then
			return
		end
		trimMode, trimKey = mode, key
		for _, part in trim do
			if mode == "Off" then
				set(part, OFF, 0, 0.1)
			else
				local white = LINE_WHITE:Lerp(LINE_RED, look.red)
				set(part, if mode == "Red" then LINE_RED elseif mode == "Amber" then AMBER else white, 0.4, seconds or 0.6)
			end
		end
		-- The whole picture leans the same way.
		TweenService:Create(grade, TweenInfo.new(seconds or 0.8), {
			TintColor = (if mode == "White" then CALM else WARM):Lerp(WORN_GRADE, look.red),
			Contrast = if mode == "White" then look.contrast else look.fight,
			Brightness = (if mode == "Off" then -0.04 else 0) + look.lift,
		}):Play()
	end

	-- The panel nearest each station goes out with it.
	local over: { [Instance]: string } = {}
	for _, info in Config.Stations do
		local best, nearest = nil, math.huge
		for index = 1, 3 do
			for _, panel in ceiling:WaitForChild("Bank" .. index):GetChildren() do
				local gap = (panel :: BasePart).Position - info.position
				local distance = Vector3.new(gap.X, 0, gap.Z).Magnitude
				if distance < nearest then
					best, nearest = panel, distance
				end
			end
		end
		if best then
			over[best] = info.name
		end
	end
	-- The lamps that give up as the base gets darker: the back corners, which no
	-- station needs. A dark station has to keep meaning a dead one.
	local corners: { Instance } = {}
	for _, panel in ceiling:WaitForChild("Bank1"):GetChildren() do
		if not over[panel] and math.abs((panel :: BasePart).Position.X) > 10 then
			table.insert(corners, panel)
		end
	end
	table.sort(corners, function(a, b)
		return (a :: BasePart).Position.X < (b :: BasePart).Position.X
	end)
	local down: { [string]: boolean } = {}
	local function readDown(): { [string]: boolean }
		local set: { [string]: boolean } = {}
		for _, name in { "Owned", "Broken" } do
			local ok, list = pcall(function()
				return HttpService:JSONDecode((round:GetAttribute(name) or "[]") :: string)
			end)
			for _, station in if ok and type(list) == "table" then list else {} do
				set[station] = true
			end
		end
		return set
	end
	down = readDown()
	local weak: { [string]: boolean } = {}
	local function readWeak()
		local ok, list = pcall(function()
			return HttpService:JSONDecode((round:GetAttribute("Scarred") or "[]") :: string)
		end)
		weak = {}
		for _, station in if ok and type(list) == "table" then list else {} do
			weak[station] = true
		end
	end
	readWeak()

	local function readLook()
		if round:GetAttribute("State") == "Result" and round:GetAttribute("Outcome") == "Win" then
			look = Decline.look(0, 0)
			look.power, look.lift = RELIEF, 0.03
			return
		end
		local count = 0
		for _ in down do
			count += 1
		end
		look = Decline.look((round:GetAttribute("Mood") or 0) :: number, count)
	end

	-- Goes up on every change, so a slow sequence stops when the state moves on.
	local version = 0

	local banks = { false, false, false }
	-- Two switches in the hall turn off the front and the back row, between fights only
	-- (server/Comforts.luau): "1", "3" or both. Bank 2 has none.
	local function isSwitchedOff(index: number): boolean
		return string.find((round:GetAttribute("LightsOff") or "") :: string, tostring(index), 1, true) ~= nil
	end
	local function setBank(index: number, on: boolean, seconds: number)
		banks[index] = on
		-- Alone, the middle row is all there is to see by.
		local power = if index == 2 and not (banks[1] and not isSwitchedOff(1)) and not (banks[3] and not isSwitchedOff(3)) then look.lone else look.power
		local color = WHITE:Lerp(WORN, look.red)
		for _, panel in ceiling:WaitForChild("Bank" .. index):GetChildren() do
			local corner = table.find(corners, panel)
			local isLit = on and not isSwitchedOff(index) and not down[over[panel] or ""] and not (corner and corner <= look.out)
			local own = 0.8 * power * (if weak[over[panel] or ""] then WEAK_PANEL else 1)
			set(panel :: BasePart, if isLit then color else OFF, if isLit then own else 0, seconds)
		end
	end

	-- Red light from the ceiling while the panels themselves stay dark.
	local function setAlarm()
		for _, index in { 1, 3 } do
			for _, panel in ceiling:WaitForChild("Bank" .. index):GetChildren() do
				local light = panel:FindFirstChildWhichIsA("Light")
				if light and not down[over[panel] or ""] then
					TweenService:Create(light, TweenInfo.new(0.6), { Color = RED }):Play()
					goals[light] = 0.9
					TweenService:Create(light, TweenInfo.new(0.6), { Brightness = 0.9 }):Play()
				end
			end
		end
	end

	-- In a base this far gone they never go right out, except when the dark is the
	-- point of it.
	local isStrips = false
	local function setStrips(on: boolean, seconds: number?)
		isStrips = on
		local state = round:GetAttribute("State")
		local low = if state == "Result" or state == "Silence" then 0 else look.strips
		local brightness = if on then 2 else low
		local color = if on then RED elseif low > 0 then OFF:Lerp(RED, 0.5) else OFF
		for _, strip in strips:GetChildren() do
			set(strip :: BasePart, color, brightness, seconds or 0.5)
		end
	end

	-- One bank at a time. Stops early if the state changes.
	local function sweepBanks(on: boolean, gap: number)
		local mine = version
		task.spawn(function()
			for index = 1, 3 do
				if version ~= mine then
					return
				end
				setBank(index, on, 0.2)
				task.wait(gap)
			end
		end)
	end

	local function allBanks(on: boolean, seconds: number?)
		for index = 1, 3 do
			setBank(index, on, seconds or 0.2)
		end
	end

	-- The rooms under the hall and on its roof (only in the bigger base). Their
	-- lamps are just on, on the emergency supply, or off.
	local rooms: { { part: BasePart, color: Color3, lights: { [Light]: number } } } = {}
	for _, part in room:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("RoomLamp") then
			local lights = {}
			for _, light in part:GetChildren() do
				if light:IsA("Light") then
					lights[light] = light.Brightness
				end
			end
			table.insert(rooms, { part = part, color = part.Color, lights = lights })
		end
	end
	local roomsMode = "On"
	local function setRooms(mode: "On" | "Low" | "Off")
		if mode == roomsMode then
			return
		end
		roomsMode = mode
		local info = TweenInfo.new(if mode == "On" then 0.5 else 0.1)
		local share = if mode == "On" then 1 elseif mode == "Low" then ROOMS_LOW else 0
		for _, lamp in rooms do
			local color = if mode == "On" then lamp.color elseif mode == "Low" then RED else OFF
			lamp.part.Material = if mode == "Off" then Enum.Material.SmoothPlastic else Enum.Material.Neon
			TweenService:Create(lamp.part, info, { Color = if mode == "Low" then OFF:Lerp(RED, 0.5) else color }):Play()
			for light, full in lamp.lights do
				goals[light] = full * share
				TweenService:Create(light, info, { Color = color, Brightness = full * share }):Play()
			end
		end
	end

	-- Every station glows in its own color, unless it is the one under attack.
	local function setLamps(hitColor: Color3?, hitBrightness: number, othersOn: boolean)
		local hit = round:GetAttribute("Station")
		for _, info in Config.Stations do
			local lamp = stations:WaitForChild(info.name):WaitForChild("Lamp") :: BasePart
			-- A station EON holds burns red whatever the rest of the room does.
			if string.find((round:GetAttribute("Owned") or "") :: string, `"{info.name}"`, 1, true) then
				set(lamp, RED, 3, 0.2)
				for _, leg in legs do
					if leg:GetAttribute("Station") == info.name then
						set(leg, RED, 2, 0.3)
					end
				end
				continue
			end
			-- A dead one has only a dull red pilot light to find it by.
			if down[info.name] and not (info.name == hit and hitColor) then
				set(lamp, RED, 0.7, 0.3)
				for _, leg in legs do
					if leg:GetAttribute("Station") == info.name then
						set(leg, OFF, 0, 0.3)
					end
				end
				continue
			end
			if info.name == hit and hitColor then
				set(lamp, hitColor, hitBrightness, 0.2)
			else
				local own = if weak[info.name] then WEAK_LAMP else 1
				set(lamp, if othersOn then info.color else OFF, if othersOn then own else 0, 0.3)
			end
			local isHit = info.name == hit and hitColor ~= nil
			for _, leg in legs do
				if leg:GetAttribute("Station") == info.name then
					set(
						leg,
						if isHit then hitColor :: Color3 elseif othersOn then info.color else OFF,
						if isHit then hitBrightness elseif othersOn then 1 else 0,
						0.3
					)
				end
			end
		end
	end

	-- The breakers go from the back of the hall to the wall, and only once EON
	-- has had its moment do the floor strips come on to see by.
	local function lose()
		local mine = version
		setStrips(false)
		allBanks(true)
		setLamps(nil, 0, true)
		for index, seconds in Defeat.DARK_AT do
			task.delay(seconds, function()
				if version ~= mine then
					return
				end
				setBank(index, false, 0.08)
				if index == #Defeat.DARK_AT then
					setRooms("Off")
					setTrim("Off")
					setLamps(OFF, 0, false)
				end
			end)
		end
		task.delay(Defeat.BACK_AT, function()
			if version == mine then
				setStrips(true)
			end
		end)
	end

	local lastState: unknown = nil
	local settledAt = 0
	local function apply()
		version += 1
		local state = round:GetAttribute("State")
		-- After a result the hall sinks back slowly to where the takeover has it.
		-- The rest of the round's news comes in the same moment and may ask again.
		if lastState == "Result" and state ~= "Result" then
			settledAt = os.clock() + STEP_SECONDS
		end
		lastState = state
		local settle = if settledAt - os.clock() > 0.5 then settledAt - os.clock() else nil
		readLook()
		setAir(settle or 0.7)
		if state == "Assault" then
			-- The room follows EON's phases: calm white, warm, red, then nearly
			-- dark. When the power goes, only the red emergency strips stay on.
			local phase = math.clamp((round:GetAttribute("Phase") or 1) :: number, 1, 4)
			local dark = (round:GetAttribute("Blackout") or 0) - Workspace:GetServerTimeNow()
			local isDark = dark > 0
			setRooms(if isDark then "Low" else "On")
			setStrips(isDark or phase >= 3)
			setTrim(if isDark then "Red" elseif phase == 1 then "White" elseif phase == 2 then "Amber" else "Red")
			setLamps(nil, 0, not isDark)
			allBanks(not isDark and phase == 1)
			if isDark then
				local mine = version
				task.delay(dark + 0.1, function()
					if version == mine then
						apply()
					end
				end)
				return
			end
			if phase >= 2 then
				setBank(2, true, 0.4)
			end
			if phase >= 3 then
				setAlarm()
			end
			return
		elseif state == "Result" and round:GetAttribute("Outcome") ~= "Win" then
			lose()
			return
		end
		setRooms(if state == "Silence" then "Off" else "On")
		setStrips(state == "Losing" or state == "Finale" or state == "Satellite" or state == "Trap")
		if state == "Hunt" or state == "Losing" or state == "Finale" or state == "Satellite" or state == "Trap" then
			setTrim("Red")
		elseif state == "Silence" then
			setTrim("Off")
		else
			setTrim("White", settle)
		end
		if state == "Quiet" or state == "Order" or state == "Launch" then
			allBanks(true, settle)
			setLamps(nil, 0, true)
		elseif state == "Alert" then
			allBanks(true)
			local mine = version
			task.spawn(function()
				for _ = 1, 3 do
					if version ~= mine then
						return
					end
					setLamps(OFF, 0, true)
					task.wait(0.3)
					if version ~= mine then
						return
					end
					setLamps(AMBER, 2, true)
					task.wait(0.4)
				end
			end)
		elseif state == "Hunt" then
			setLamps(AMBER, 2, true)
			sweepBanks(false, 5)
		elseif state == "Losing" then
			allBanks(false)
			setAlarm()
			setLamps(RED, 2, true)
		elseif state == "Plant" then
			allBanks(false)
			setBank(2, true, 0.2)
			setLamps(nil, 0, true)
		elseif state == "Finale" or state == "Satellite" or state == "Trap" then
			allBanks(false)
			setAlarm()
			setLamps(nil, 0, true)
		elseif state == "Silence" then
			allBanks(false)
			setLamps(RED, 2, false)
		elseif state == "Result" then
			setLamps(nil, 0, true)
			sweepBanks(true, 0.6)
		end
	end

	round:GetAttributeChangedSignal("State"):Connect(apply)
	round:GetAttributeChangedSignal("LightsOff"):Connect(function()
		for index = 1, 3 do
			if banks[index] then
				setBank(index, true, 0.12)
			end
		end
	end)
	-- One step darker. Only what burns now sinks, so nothing that runs its course
	-- (the breakers, the warning) starts again. A result keeps its own light.
	round:GetAttributeChangedSignal("Mood"):Connect(function()
		if round:GetAttribute("State") == "Result" then
			return
		end
		readLook()
		for index = 1, 3 do
			if banks[index] then
				setBank(index, true, STEP_SECONDS)
			end
		end
		setTrim(trimMode, STEP_SECONDS)
		setStrips(isStrips, STEP_SECONDS)
		setAir(STEP_SECONDS)
	end)
	-- A system going down takes its light with it, fighting for a second first.
	-- One coming back does the same the other way.
	local function readChange()
		local before = down
		down = readDown()
		local changed: { [string]: boolean } = {}
		for _, info in Config.Stations do
			if (before[info.name] == true) ~= (down[info.name] == true) then
				changed[info.name] = true
			end
		end
		local state = round:GetAttribute("State")
		if state == "Quiet" then
			for name in changed do
				if not down[name] then
					Sounds.play("Freed")
					break
				end
			end
		end
		if not next(changed) or round:GetAttribute("State") == "Result" then
			return
		end
		apply()
		if GuiService.ReducedMotionEnabled then
			return
		end
		local mine = version
		for panel, name in over do
			if changed[name] then
				task.spawn(function()
					for _, wait in { 0.05, 0.12, 0.04, 0.22, 0.05, 0.3 } do
						for _, on in { true, false } do
							if version ~= mine then
								return
							end
							set(panel :: BasePart, if on then WHITE:Lerp(WORN, look.red) else OFF, if on then 1.1 else 0, 0.03)
							task.wait(if on then 0.06 else wait)
						end
					end
					if version == mine then
						apply()
					end
				end)
			end
		end
	end
	for _, name in { "Owned", "Broken" } do
		round:GetAttributeChangedSignal(name):Connect(readChange)
	end
	for _, name in { "Blackout", "Phase" } do
		round:GetAttributeChangedSignal(name):Connect(function()
			if round:GetAttribute("State") == "Assault" then
				apply()
			end
		end)
	end
	apply()

	-- A weak system never burns quite steady: every few seconds one of them loses
	-- its grip once or twice. Runs only while there is one.
	local function dip(part: BasePart)
		local light = part:FindFirstChildWhichIsA("Light")
		local color = colors[part]
		if not light or not color or (goals[light] or 0) <= 0 then
			return
		end
		local fall = TweenInfo.new(0.05)
		TweenService:Create(light, fall, { Brightness = goals[light] * 0.3 }):Play()
		TweenService:Create(part, fall, { Color = color:Lerp(OFF, 0.7) }):Play()
		task.delay(0.14, function()
			local rise = TweenInfo.new(0.3)
			TweenService:Create(light, rise, { Brightness = goals[light] }):Play()
			TweenService:Create(part, rise, { Color = colors[part] }):Play()
		end)
	end
	local isSputtering = false
	local function sputter()
		if isSputtering then
			return
		end
		isSputtering = true
		task.spawn(function()
			while next(weak) do
				task.wait(3 + 4 * math.random())
				local names = {}
				for name in weak do
					if not down[name] then
						table.insert(names, name)
					end
				end
				if #names == 0 or GuiService.ReducedMotionEnabled or round:GetAttribute("State") == "Result" then
					continue
				end
				local name = names[math.random(#names)]
				for _ = 1, math.random(2) do
					dip(stations:WaitForChild(name):WaitForChild("Lamp") :: BasePart)
					for panel, station in over do
						if station == name then
							dip(panel :: BasePart)
						end
					end
					task.wait(0.6)
				end
			end
			isSputtering = false
		end)
	end
	round:GetAttributeChangedSignal("Scarred"):Connect(function()
		readWeak()
		sputter()
	end)
	sputter()

	-- One dip or one swell for the whole room, then back to where it was.
	local pulseAt = -PULSE_REST
	local function pulse(to: number, hold: number, back: number)
		if GuiService.ReducedMotionEnabled or os.clock() - pulseAt < PULSE_REST then
			return
		end
		pulseAt = os.clock()
		local mine = pulseAt
		local info = TweenInfo.new(0.12)
		for light, goal in goals do
			if goal > 0 then
				TweenService:Create(light, info, { Brightness = goal * to }):Play()
			end
		end
		task.delay(0.12 + hold, function()
			if mine ~= pulseAt then
				return
			end
			local slow = TweenInfo.new(back, Enum.EasingStyle.Sine)
			for light, goal in goals do
				TweenService:Create(light, slow, { Brightness = goal }):Play()
			end
		end)
	end
	-- The lamps on the roof cast shadows, which cost a lot on a phone. They are
	-- lit only for a camera that could see them.
	local roofLights: { Light } = {}
	for _, item in room:WaitForChild("Roof"):GetChildren() do
		local light = if item.Name == "RoofLamp" then item:FindFirstChildWhichIsA("Light") else nil
		if light then
			table.insert(roofLights, light)
		end
	end
	local half = Config.RoomSize / 2
	task.spawn(function()
		while true do
			local camera = Workspace.CurrentCamera
			if camera then
				local at = camera.CFrame.Position
				local isInHall = math.abs(at.X) < half.X and math.abs(at.Z) < half.Z and at.Y < half.Y * 2
				-- The server room and the water room, off the right wall.
				local isInSide = at.X >= half.X and at.X < 84 and math.abs(at.Z) < 24 and at.Y < 18
				if Config.BiggerBase and not isInSide then
					-- All of the basement, and the back stairs down to it.
					isInSide = at.Y < 0 or (at.X > -42 and at.X < 3 and at.Z < -34 and at.Z > -45 and at.Y < 11)
				end
				for _, light in roofLights do
					light.Enabled = not (isInHall or isInSide)
				end
				local isNowOut = not (isInHall or isInSide)
				if isNowOut ~= isOut then
					isOut = isNowOut
					setAir(0.7)
				end
			end
			task.wait(0.25)
		end
	end)

	Moments.start(round)
	Moments.Happened:Connect(function(name: string)
		local how = PULSES[name]
		if how then
			if name == "Low" then
				task.wait(1) -- with the camera (Cinema.luau)
			end
			pulse(how.to, how.hold, how.back)
		end
	end)
end

return Lights
