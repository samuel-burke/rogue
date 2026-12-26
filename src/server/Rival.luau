--!strict
-- EON's roadster on the road (shared/RivalRules.luau says what it does).
--
--   Rival.build(folder, practice)   once. `practice` is what it goes by with no strike on, in Studio
--   Rival.leave(day, trip)    a strike goes out
--   Rival.tell(info)          ten times a second while it lasts, as RoadTraps.tell. When that
--                             stops it goes
--   Rival.isOut()             it is after them now: one fight at a time
--
-- The model has the tag "Rival" and Mode, Gap, Side, Way, Rams (how many have landed), and
-- From and Speed once it is down. Each client puts it beside the car that it sees
-- (client/RivalFx.luau). What is here is where the server has it, for the shots.
-- In Studio, on Workspace: HuntRival = true has it come now.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")

local Rules = require(ReplicatedStorage.Shared.RivalRules)
local Credits = require(script.Parent.Credits)
local Helicopter = require(script.Parent.Helicopter)
local HuntNews = require(script.Parent.HuntNews)
local Sidearm = require(script.Parent.Sidearm)

export type Info = {
	car: BasePart?, -- with somebody in it, or nil
	riders: { Player },
	isHomeward: boolean,
	isClose: boolean, -- to where they are going
	isBusy: boolean, -- others are after them
	hurt: (amount: number, at: Vector3) -> (),
	near: () -> (),
}

local STEP = 1 / 20
local FRESH = 0.5
local PAINT = Color3.fromRGB(26, 27, 30)
local GLASS = Color3.fromRGB(6, 6, 8)
local RED = Color3.fromRGB(255, 36, 22)
local ROOM = 15 -- studs beside the car that have to be free

local Rival = {}

local random = Random.new()
local folder: Folder
local info: Info? = nil
local toldAt = -math.huge
local today = 1
local plan: { isHomeward: boolean, after: number }? = nil
local it: Rules.Rival? = nil
local model: Model? = nil
local body: Part? = nil
local trail = Rules.trail()
local lastCar: BasePart? = nil
local practice: (() -> Info?)? = nil

local function roll(): number
	return random:NextNumber()
end

-- The crew's own car, painted over. Nothing on it stops a shot, a wheel or a look.
local function build(): (Model, Part)
	local new = Instance.new("Model")
	new.Name = "Rival"
	local root = Instance.new("Part")
	root.Name = "Body"
	root.Size = Vector3.new(7.4, 3.2, 14)
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide, root.CanTouch, root.CanQuery = false, false, false
	root.Parent = new
	new.PrimaryPart = root
	local function wear(source: Instance)
		if not source:IsA("MeshPart") then
			return
		end
		local mesh = source:Clone()
		mesh.CFrame = root.CFrame * source.CFrame
		mesh.Anchored, mesh.Massless = false, true
		mesh.CanCollide, mesh.CanTouch, mesh.CanQuery = false, false, false
		if string.find(mesh.Name, "Lights") then
			mesh.Color = RED
		elseif string.find(mesh.Name, "Glass") then
			mesh.Color = GLASS
			mesh.Transparency = 0
			mesh.Reflectance = 0.15
		else
			mesh.Color = PAINT
			local skin = mesh:FindFirstChildOfClass("SurfaceAppearance")
			if skin then
				skin.Color = PAINT
			end
		end
		local joint = Instance.new("Weld")
		joint.Part0, joint.Part1 = root, mesh
		joint.C0 = source.CFrame
		joint.Parent = mesh
		mesh.Parent = new
	end
	local models = script.Parent:FindFirstChild("Models")
	local shell = models and models:FindFirstChild("CarShell")
	for _, source in if shell then shell:GetChildren() else {} do
		wear(source)
	end
	local own = models and models:FindFirstChild("Car")
	for _, source in if own then own:GetChildren() else {} do
		if not shell or string.sub(source.Name, 1, 5) == "Wheel" then
			wear(source)
		end
	end
	for _, x in { -2.4, 2.4 } do
		local spot = Instance.new("Attachment")
		spot.Name = "Lamp"
		spot.Position = Vector3.new(x, 0.4, -7.6)
		spot.Parent = root
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Angle = 70
		light.Range = 46
		light.Brightness = 4
		light.Color = RED
		light.Shadows = false
		light.Parent = spot
	end
	return new, root
end

local function remove()
	if model then
		Sidearm.drop(model)
		model:Destroy()
	end
	it, model, body, lastCar = nil, nil, nil, nil
end

local function wreck(byShot: boolean)
	local now, shown, root = it, model, body
	if not now or not shown or not root then
		return
	end
	Sidearm.drop(shown)
	local told = info
	local speed = if told and told.car then (told.car.AssemblyLinearVelocity * Vector3.new(1, 0, 1)).Magnitude else 60
	shown:SetAttribute("From", root.CFrame)
	shown:SetAttribute("Speed", speed)
	shown:SetAttribute("Mode", "Down")
	HuntNews.say(if byShot then "EON's roadster is a wreck. Shot off the road." else "EON's roadster is a wreck. It did that by itself.", "Good")
	for _, player in if told then told.riders else {} do
		Credits.add(player, "Swat", 3)
	end
end

local function come(isForced: boolean)
	local new = Rules.new(if isForced then 2 else today, math.max(1, #Players:GetPlayers()), roll)
	local shown, root = build()
	it, model, body = new, shown, root
	trail = Rules.trail()
	shown:SetAttribute("Mode", new.mode)
	shown:SetAttribute("Gap", new.gap)
	shown:SetAttribute("Side", 0)
	shown:SetAttribute("Way", 1)
	shown:SetAttribute("Rams", 0)
	shown.Parent = folder
	CollectionService:AddTag(shown, "Rival")
	Sidearm.track(shown, root, function(player: Player, blow)
		if it ~= new then
			return
		end
		Credits.add(player, "Swat", 1)
		local isDown = Rules.shot(new, blow.much)
		shown:SetAttribute("Health", math.max(0, new.hull / new.hullMost))
		if isDown then
			wreck(true)
		end
	end, { takesBlow = true })
	HuntNews.say("There is another roadster on the road. Nobody is in it.", "Bad")
end

local look = RaycastParams.new()
look.FilterType = Enum.RaycastFilterType.Exclude
look.RespectCanCollide = true

local function viewOf(told: Info, car: BasePart): Rules.View
	local ignore: { Instance } = { folder, car.Parent :: Instance }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	look.FilterDescendantsInstances = ignore
	local from = car.Position + Vector3.new(0, 1.2, 0)
	local right = trail.look:Cross(Vector3.yAxis)
	-- A little ahead as well: that is where it will be.
	local ahead = trail.look * math.clamp(car.AssemblyLinearVelocity.Magnitude * 0.5, 10, 60)
	local function isFree(way: number): boolean
		for _, at in { from, from + ahead } do
			local hit = Workspace:Raycast(at, right * way * ROOM, look)
			if hit and (not hit.Instance:IsA("BasePart") or hit.Instance == Workspace.Terrain or Rules.isWall(hit.Instance.Size)) then
				return false
			end
		end
		return true
	end
	local ground = Workspace:Raycast(from, Vector3.new(0, -60, 0), look)
	return {
		speed = car.AssemblyLinearVelocity:Dot(trail.look),
		lift = if ground then car.Position.Y - ground.Position.Y - 1.6 else 60,
		isOver = told.isClose,
		left = isFree(-1),
		right = isFree(1),
	}
end

local function round(value: number): number
	return math.round(value * 8) / 8
end

local function step(dt: number)
	local told = if os.clock() - toldAt < FRESH then info else nil
	local car = told and told.car
	local isForced = RunService:IsStudio() and Workspace:GetAttribute("HuntRival") == true
	if not told and practice and RunService:IsStudio() and (isForced or it) then
		told = practice()
		car = if told then told.car else nil
		info = told
	end
	local now, shown, root = it, model, body
	if not now or not shown or not root then
		if not told or not car then
			return
		end
		local speed = car.AssemblyLinearVelocity.Magnitude
		local coming = plan
		if isForced and speed > Rules.FROM_SPEED then
			Workspace:SetAttribute("HuntRival", nil)
			come(true)
		elseif coming and coming.isHomeward == told.isHomeward and speed > Rules.FROM_SPEED then
			coming.after -= dt
			if coming.after <= 0 and not told.isClose and not told.isBusy and not Helicopter.isUp() then
				plan = nil
				come(false)
			end
		end
		return
	end
	if now.mode == "Down" then
		if Rules.step(now, dt, { speed = 0, lift = 0, isOver = true, left = false, right = false }) == "Gone" then
			remove()
		else
			root.CFrame = Rules.wreck(shown:GetAttribute("From") :: CFrame, shown:GetAttribute("Speed") :: number, now.way, now.since)
		end
		return
	elseif not told then
		remove()
		return
	end
	-- They have stopped to get out: it goes by.
	local isLeft = car == nil
	car = car or lastCar
	if not car or not car.Parent then
		remove()
		return
	end
	lastCar = car
	Rules.mark(trail, car.Position, car.CFrame.LookVector)
	local view = viewOf(told, car)
	view.isOver = view.isOver or isLeft
	local event = Rules.step(now, dt, view)
	if event == "Gone" then
		remove()
		return
	end
	root.CFrame = Rules.pose(trail, now.gap, now.side)
	shown:SetAttribute("Gap", round(now.gap))
	shown:SetAttribute("Side", round(now.side))
	shown:SetAttribute("Way", now.way)
	if event == "Hit" then
		shown:SetAttribute("Rams", now.rams)
		told.hurt(Rules.HARM, car.Position:Lerp(root.Position, 0.5))
	elseif event == "Miss" then
		told.near()
	elseif event == "Down" then
		told.near()
		wreck(false)
		return
	end
	if shown:GetAttribute("Mode") ~= now.mode then
		shown:SetAttribute("Mode", now.mode)
	end
end

function Rival.leave(day: number, trip: number)
	today = day
	plan = Rules.plan(day, trip, roll(), roll(), roll())
end

function Rival.tell(new: Info)
	info = new
	toldAt = os.clock()
end

function Rival.isOut(): boolean
	return it ~= nil and it.mode ~= "Down"
end

function Rival.build(parent: Instance, newPractice: (() -> Info?)?)
	practice = newPractice
	folder = Instance.new("Folder")
	folder.Name = "Rivals"
	folder.Parent = parent
	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= STEP then
			local passed = math.min(left, 0.2)
			left = 0
			step(passed)
		end
	end)
end

return Rival
