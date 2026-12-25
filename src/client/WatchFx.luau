--!strict
-- What the computer at home does out in the country, for whoever is there: an old siren
-- winds up and the lamps by it flash, a street lamp burns out in one white flash and comes
-- back slowly, a shutter comes down on its rails. server/WatchFixtures.luau says which is
-- on. The lamps are the country's own, found by where they stand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local WatchRules = require(ReplicatedStorage.Shared.WatchRules)
local Foley = require(script.Parent.Foley)
local Loads = require(script.Parent.Loads)
local SoundSwap = require(script.Parent.SoundSwap)
local WalkerFx = require(script.Parent.WalkerFx)

local SIREN = 9113073742 -- Air Raid Siren Old Fashioned 1, as in SiloFx.luau
local WHITE = Color3.fromRGB(235, 244, 255)
local STEEL = Color3.fromRGB(96, 100, 100)
local LAMPS = { TowerLight = true, CrossingLamp = true, DishLight = true, DamLamp = true, RoadLamp = true, Glow = true }
local SLATS = 8
local OPENS = 0.5 -- seconds

type Lamp = { light: PointLight, brightness: number, range: number, color: Color3 }
type Show = { set: (isOn: boolean) -> (), step: ((dt: number) -> ())? }

local WatchFx = {}

local function lampsBy(country: Instance, site: WatchRules.Site): { Lamp }
	local list: { Lamp } = {}
	for _, item in country:GetDescendants() do
		if LAMPS[item.Name] and item:IsA("BasePart") then
			local off = item.Position - Vector3.new(site.x, item.Position.Y, site.z)
			local light = item:FindFirstChildOfClass("PointLight")
			if light and off.Magnitude < site.near then
				table.insert(list, { light = light, brightness = light.Brightness, range = light.Range, color = light.Color })
			end
		end
	end
	return list
end

local function putBack(lamps: { Lamp }, seconds: number)
	for _, lamp in lamps do
		lamp.light.Color = lamp.color
		TweenService:Create(lamp.light, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Brightness = lamp.brightness, Range = lamp.range }):Play()
	end
end

local function horn(folder: Instance, site: WatchRules.Site, country: Instance): Show
	local lamps = lampsBy(country, site)
	local sound: AudioPlayer? = nil
	local turn, isOn = 0, false
	local function voice(): AudioPlayer
		if sound then
			return sound
		end
		local spot = Instance.new("Attachment")
		spot.WorldPosition = Vector3.new(site.x, site.y, site.z)
		spot.Parent = Workspace.Terrain
		local e = Instance.new("AudioEmitter")
		e.AudioInteractionGroup = "Rogue"
		e.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
		e.DistanceAttenuationBounds = NumberRange.new(45, 1500)
		e.Parent = spot
		local p = Instance.new("AudioPlayer")
		p.Volume = 0
		p.Parent = e
		local wire = Instance.new("Wire")
		wire.SourceInstance = p
		wire.TargetInstance = e
		wire.Parent = e
		sound = p
		task.spawn(Loads.set, p, SoundSwap.asset(SIREN), true)
		return p
	end
	return {
		set = function(now: boolean)
			isOn = now
			local p = voice()
			if not now then
				putBack(lamps, 0.4)
				-- It runs down.
				TweenService:Create(p, TweenInfo.new(2.2), { Volume = 0, PlaybackSpeed = 0.55 }):Play()
				return
			end
			task.spawn(function()
				if SoundSwap.waitReady(p, 3) and isOn then
					p.PlaybackSpeed = 1
					p.TimePosition = 0
					TweenService:Create(p, TweenInfo.new(0.5), { Volume = 0.9 }):Play()
					p:Play()
				end
			end)
		end,
		step = function(dt: number)
			if isOn then
				turn += dt
				for index, lamp in lamps do
					local share = math.max(0, math.sin(turn * 7 + index * math.pi)) ^ 2
					lamp.light.Brightness = lamp.brightness * (0.2 + 4 * share)
					lamp.light.Range = math.min(60, lamp.range * 1.6)
				end
			end
		end,
	}
end

local function flood(_folder: Instance, site: WatchRules.Site, country: Instance): Show
	local lamps = lampsBy(country, site)
	local at = Vector3.new(site.x, site.y, site.z)
	return {
		set = function(now: boolean)
			if not now then
				-- Dark for as long as it takes to load, and then it comes on again.
				for _, lamp in lamps do
					TweenService:Create(lamp.light, TweenInfo.new(0.25), { Brightness = 0 }):Play()
				end
				task.delay(WatchRules.REST.Flood - WatchRules.LASTS.Flood - 2, putBack, lamps, 2)
				return
			end
			Foley.at("Shock", at)
			WalkerFx.sparks(at, 26)
			for _, lamp in lamps do
				lamp.light.Color = WHITE
				lamp.light.Range = 60
				lamp.light.Brightness = 14
			end
			local ball = Instance.new("Part")
			ball.Name = "WatchFlash"
			ball.Shape = Enum.PartType.Ball
			ball.Anchored = true
			ball.CanCollide, ball.CanQuery, ball.CanTouch = false, false, false
			ball.CastShadow = false
			ball.Material = Enum.Material.Neon
			ball.Color = WHITE
			ball.Size = Vector3.one * 3
			ball.Transparency = 0.1
			ball.Position = at
			local up = Instance.new("SpotLight")
			up.Face = Enum.NormalId.Top
			up.Angle = 120
			up.Range = 60
			up.Brightness = 20
			up.Color = WHITE
			up.Parent = ball
			ball.Parent = Workspace
			TweenService:Create(ball, TweenInfo.new(WatchRules.LASTS.Flood), { Size = Vector3.one * 9, Transparency = 1 }):Play()
			TweenService:Create(up, TweenInfo.new(WatchRules.LASTS.Flood), { Brightness = 0 }):Play()
			task.delay(WatchRules.LASTS.Flood, function()
				ball:Destroy()
			end)
		end,
	}
end

-- Slats that hang behind each other in the drum, and one after the other come out of it.
local function gate(folder: Instance, site: WatchRules.Site): Show
	local wide, high = WatchRules.opening(site)
	local tall = high / SLATS
	local slats: { Part } = {}
	for index = 1, SLATS do
		local slat = Instance.new("Part")
		slat.Name = "WatchSlat"
		slat.Anchored = true
		slat.CanCollide, slat.CanQuery, slat.CanTouch = false, false, false
		slat.Material = Enum.Material.Metal
		slat.Color = STEEL
		slat.Size = Vector3.new(0.4 + index % 2 * 0.1, tall, wide - 0.8)
		slat.Position = Vector3.new(site.x, high, site.z)
		slat.Parent = folder
		slats[index] = slat
	end
	local down, isOn, isHome = 0, false, true
	local foot = Vector3.new(site.x, 1, site.z)
	return {
		set = function(now: boolean)
			isOn = now
			isHome = false
			Foley.at("MotorGate", foot)
		end,
		step = function(dt: number)
			if isHome then
				return
			end
			local before = down
			down = if isOn then math.min(1, down + dt / WatchRules.FALL) else math.max(0, down - dt / OPENS)
			-- It drops: slow, and then all at once.
			local share = down * down
			for index, slat in slats do
				local drop = math.max(0, share * high - (index - 1) * tall)
				slat.Position = Vector3.new(site.x, high - drop + math.min(tall, drop) / 2, site.z)
			end
			if down == 1 and before < 1 then
				Foley.at("Slam", foot)
				WalkerFx.dust(foot, 14, 4)
			end
			isHome = down == 0 and not isOn
		end,
	}
end

function WatchFx.start()
	if not Config.WideMap then
		return
	end
	task.spawn(function()
		local outside = Workspace:WaitForChild("Outside")
		local country = outside:WaitForChild("Country")
		local all = outside:WaitForChild("WatchFixtures")
		local steps: { (number) -> () } = {}
		for _, site in WatchRules.SITES do
			local folder = all:WaitForChild(site.id)
			local made = (if site.kind == "Horn" then horn elseif site.kind == "Flood" then flood else gate :: any)(folder, site, country) :: Show
			folder:GetAttributeChangedSignal("On"):Connect(function()
				made.set(folder:GetAttribute("On") == true)
			end)
			if made.step then
				table.insert(steps, made.step)
			end
		end
		RunService.Heartbeat:Connect(function(dt: number)
			for _, step in steps do
				step(dt)
			end
		end)
	end)
end

return WatchFx
