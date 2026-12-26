--!strict
-- What machines wreck when nobody is there to stop them: the desks in the hall, one by one, and
-- the car where it stands (shared/DoorRules.luau). A smashed one is dark, cracked and smoking,
-- and nothing can be done at it until somebody has been there with a wrench.
--
--   Smash.build(room)          once
--   Smash.near(at, isFree)     the nearest thing left: where to stand, and what it is
--   Smash.hit(thing, dt)       true if that was the end of it
--   Smash.car(), Smash.hitCar(dt)   where to stand at the car if it is parked at home
--   Smash.reset()              all whole, for a new day

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.DoorRules)
local CarDamage = require(script.Parent.CarDamage)
local Credits = require(script.Parent.Credits)

export type Thing = { name: string, at: Vector3, stands: Vector3, screens: { BasePart }, left: number, isDown: boolean, shows: { Instance }, prompt: ProximityPrompt?, quiet: { [ProximityPrompt]: number } }

local FLAT = Vector3.new(1, 0, 1)
local HOME = Vector3.new(0, 0, 60)
local BLACK, CRACK = Color3.fromRGB(4, 4, 5), Color3.fromRGB(150, 160, 166)

local Smash = {}
local things: { Thing } = {}
local folder: Folder
local random = Random.new()

local function emitter(parent: Instance, set: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	for key, value in set do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- A dark pane over the screen with a star of cracks in it.
local function crack(thing: Thing, screen: BasePart)
	local deep = screen.Size.Z / 2
	local function piece(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
		p.Size, p.CFrame, p.Color, p.Material = size, screen.CFrame * at, color, material
		p.Parent = folder
		table.insert(thing.shows, p)
		return p
	end
	-- On both faces: a table's screen is read from behind.
	for _, side in { 1, -1 } do
		local face = CFrame.new(0, 0, side * (deep + 0.05))
		piece("DeadScreen", Vector3.new(screen.Size.X * 0.99, screen.Size.Y * 0.99, 0.06), face, BLACK, Enum.Material.SmoothPlastic)
		local middle = Vector3.new(random:NextNumber(-0.2, 0.2) * screen.Size.X, random:NextNumber(-0.2, 0.2) * screen.Size.Y, side * (deep + 0.09))
		local rays = 9
		for ray = 1, rays do
			local turn = ray / rays * math.pi * 2 + random:NextNumber(-0.25, 0.25)
			local from = middle
			for _ = 1, 3 do
				turn += random:NextNumber(-0.35, 0.35)
				local to = from + Vector3.new(math.cos(turn), math.sin(turn), 0) * random:NextNumber(0.25, 0.6)
				if math.abs(to.X) > screen.Size.X / 2 or math.abs(to.Y) > screen.Size.Y / 2 then
					break
				end
				local way = to - from
				piece("ScreenCrack", Vector3.new(way.Magnitude, 0.025, 0.01), CFrame.new((from + to) / 2) * CFrame.Angles(0, 0, math.atan2(way.Y, way.X)), CRACK, Enum.Material.SmoothPlastic)
				from = to
			end
		end
	end
end

local function burst(at: Vector3)
	local spot = Instance.new("Attachment")
	spot.WorldPosition = at
	spot.Parent = Workspace.Terrain
	emitter(spot, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Enabled = false, Lifetime = NumberRange.new(0.3, 0.8), Speed = NumberRange.new(10, 24),
		SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -45, 0), Size = NumberSequence.new(0.35, 0), LightEmission = 1, Color = ColorSequence.new(Color3.fromRGB(190, 220, 255)),
	}):Emit(40)
	Debris:AddItem(spot, 2)
end

local function mend(thing: Thing)
	if not thing.isDown then
		return
	end
	thing.isDown = false
	thing.left = Rules.SMASH_SECONDS
	for _, show in thing.shows do
		show:Destroy()
	end
	table.clear(thing.shows)
	for prompt, reach in thing.quiet do
		prompt.MaxActivationDistance = reach
	end
	table.clear(thing.quiet)
	thing.prompt = nil
end

local function smash(thing: Thing)
	thing.isDown = true
	burst(thing.at)
	for _, screen in thing.screens do
		crack(thing, screen)
		-- Nothing to be done at it.
		for _, item in screen:GetDescendants() do
			if item:IsA("ProximityPrompt") then
				thing.quiet[item] = item.MaxActivationDistance
				item.MaxActivationDistance = 0
			end
		end
	end
	local heart = Instance.new("Part")
	heart.Name = "Smashed"
	heart.Anchored, heart.CanCollide, heart.CanQuery, heart.CanTouch = true, false, false, false
	heart.Transparency = 1
	heart.Size = Vector3.one
	heart.Position = thing.at
	emitter(heart, {
		Texture = "rbxasset://textures/particles/smoke_main.dds", Rate = 9, Lifetime = NumberRange.new(1.5, 3), Speed = NumberRange.new(1.5, 3.5), Size = NumberSequence.new(0.8, 3.4),
		Transparency = NumberSequence.new(0.55, 1), Color = ColorSequence.new(Color3.fromRGB(52, 52, 56)), SpreadAngle = Vector2.new(14, 14),
	})
	emitter(heart, {
		Texture = "rbxasset://textures/particles/sparkles_main.dds", Rate = 5, Lifetime = NumberRange.new(0.2, 0.5), Speed = NumberRange.new(5, 13), Size = NumberSequence.new(0.22, 0),
		SpreadAngle = Vector2.new(120, 120), Acceleration = Vector3.new(0, -40, 0), LightEmission = 1, Color = ColorSequence.new(Color3.fromRGB(200, 225, 255)),
	})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MendDesk"
	prompt.ActionText = "Repair"
	prompt.ObjectText = "Computer"
	prompt.HoldDuration = Rules.SMASH_MEND
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = heart
	prompt.Triggered:Connect(function(player: Player)
		if thing.isDown then
			mend(thing)
			Credits.add(player, "Mend", 1)
		end
	end)
	heart.Parent = folder
	table.insert(thing.shows, heart)
	thing.prompt = prompt
end

function Smash.near(at: Vector3, isFree: ((Thing) -> boolean)?): Thing?
	local best: Thing?, least = nil, math.huge
	for _, thing in things do
		local away = ((thing.stands - at) * FLAT).Magnitude
		if not thing.isDown and away < least and (not isFree or isFree(thing)) then
			best, least = thing, away
		end
	end
	return best
end

function Smash.isDown(name: string): boolean
	for _, thing in things do
		if thing.name == name then
			return thing.isDown
		end
	end
	return false
end

function Smash.hit(thing: Thing, dt: number): boolean
	if thing.isDown then
		return false
	end
	local was = thing.left
	thing.left -= dt
	if math.floor(was / 0.7) ~= math.floor(thing.left / 0.7) then
		burst(thing.at)
	end
	if thing.left <= 0 then
		smash(thing)
		return true
	end
	return false
end

-- Beside it, if it stands in the yard with nobody in it and something left to break.
-- Where the one with this number stands at it: some on its left, some on its right.
function Smash.car(number: number?): Vector3?
	local car = Workspace:FindFirstChild("Car")
	local root = car and car:IsA("Model") and car.PrimaryPart
	if not root or CarDamage.isBroken() or root.AssemblyLinearVelocity.Magnitude > 3 or ((root.Position - HOME) * FLAT).Magnitude > 60 then
		return nil
	end
	for _, player in Players:GetPlayers() do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local seat = humanoid and humanoid.SeatPart
		if seat and seat:IsDescendantOf(car :: Model) then
			return nil
		end
	end
	local side = if (number or 0) % 2 == 0 then 1 else -1
	return (root.CFrame * CFrame.new(5.6 * side, 0, if (number or 0) % 4 < 2 then -4 else 3)).Position * FLAT
end

function Smash.carAt(): Vector3?
	local car = Workspace:FindFirstChild("Car")
	local root = car and car:IsA("Model") and car.PrimaryPart
	return if root then root.Position else nil
end

function Smash.hitCar(dt: number)
	local car = Workspace:FindFirstChild("Car") :: Model
	local root = car.PrimaryPart :: BasePart
	CarDamage.hit(Rules.CAR_BLOW * dt, (root.CFrame * CFrame.new(5, 0, -4)).Position)
end

function Smash.reset()
	for _, thing in things do
		mend(thing)
		thing.left = Rules.SMASH_SECONDS
	end
end

local function add(name: string, stands: Vector3, screens: { Instance? })
	local list: { BasePart } = {}
	for _, screen in screens do
		if screen and screen:IsA("BasePart") then
			table.insert(list, screen)
		end
	end
	if #list > 0 then
		table.insert(things, { name = name, at = list[1].Position, stands = stands * FLAT, screens = list, left = Rules.SMASH_SECONDS, isDown = false, shows = {}, prompt = nil, quiet = {} })
	end
end

-- After the room, its desks and the consoles are there.
function Smash.build(room: Instance)
	folder = Instance.new("Folder")
	folder.Name = "Smashed"
	folder.Parent = room
	for _, info in Config.Stations do
		local station = room:FindFirstChild(info.name, true)
		if station and station:IsA("Model") then
			local base = CFrame.new(info.position.X, 0, info.position.Z) * CFrame.Angles(0, info.turn, 0)
			local consoles = room:FindFirstChild("Consoles")
			add(info.name, (base * CFrame.new(0, 0, 4.4)).Position, {
				station:FindFirstChild("LogScreen"), station:FindFirstChild("LeftScreen"), station:FindFirstChild("RightScreen"),
				-- Only the silos are fought at their own desk.
				if info.name == "SILOS" and consoles then consoles:FindFirstChild("SILOS") else nil,
			})
		end
	end
	add("TABLE", Vector3.new(Config.TablePosition.X, 0, Config.TablePosition.Z + 6.8), { room:FindFirstChild("TableScreen") })
end

return Smash
