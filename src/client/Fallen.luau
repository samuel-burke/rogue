--!strict
-- A body that is shot dead goes down whole and lies there, where Roblox would let it
-- fall to pieces. For whoever it was the picture goes black, and opens again on them
-- back at the base. When they come back, and where, is as it always was.
--
-- The poses are in shared/FallPose.luau. Moves.luau hands over each dead body it knows,
-- before the joints are used. server/Fallen.luau keeps it in one piece and holds it in
-- its place.
--
--   Fallen.step(character, humanoid, root, joints, floor, now)
--   Fallen.start()               the black, for this player
--   Fallen.onThud = function(position, hard) end       WorldSounds.luau listens
--
-- Off switch: FallPose.ENABLED, for the server as well.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FallPose = require(ReplicatedStorage.Shared.FallPose)
local HoldTogether = require(ReplicatedStorage.Shared.HoldTogether)

local DEEPEST = 80 -- studs down to a floor. Further, and it just falls
local AHEAD, BEHIND = 3.4, 2.6 -- the room a body needs to lie down, headfirst and after
local LEDGE = 0.8 -- a floor this much higher or lower is a step or an edge
local LYING = 2.4 -- studs from the middle, where the head and the knees come down
local LOW, HIGH = -1.9, 0.6 -- of the root's middle: what is looked for beside it

local FADE_OUT = 1.1
local SHOWN = 1.5 -- seconds the fall can be seen, at the least
local BLACK_FOR = 0.6 -- black already, when the new body comes
local FADE_IN = 1.1
local DRESS_WAIT = 1.5 -- the most to wait for their clothes
local GIVE_UP = 9 -- nobody is left in the dark, whatever the server does
local ORDER = 55 -- over the HUD, under the bars of a scene (Cinema.luau)

type Joints = { [string]: any } -- each with a `motor`, as in Moves.luau
type Down = {
	kind: string,
	from: FallPose.Pose,
	pose: FallPose.Pose,
	places: { FallPose.Place },
	base: CFrame, -- upright, as it was hit
	floorY: number,
	stand: number,
	high: number, -- over the ground, as it was hit
	speed: number,
	startedAt: number,
	lift: number?, -- a frame ago, and when that was
	drawnAt: number,
	isHeard: boolean,
	isStill: boolean,
}

local Fallen = {}
Fallen.onThud = nil :: ((position: Vector3, hard: number) -> ())?

local downs: { [Model]: Down | false } = setmetatable({}, { __mode = "k" }) :: any

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true -- they go to the bottom

-- From the root outward, so that each part is known before what hangs from it.
local CHAIN: { { string } } = {
	{ "R", "HumanoidRootPart", "LowerTorso" }, { "W", "LowerTorso", "UpperTorso" }, { "N", "UpperTorso", "Head" },
}
for _, side in { "Right", "Left" } do
	local short = string.sub(side, 1, 1)
	for _, link in {
		{ "S", "UpperTorso", side .. "UpperArm" }, { "E", side .. "UpperArm", side .. "LowerArm" }, { "W", side .. "LowerArm", side .. "Hand" },
		{ "H", "LowerTorso", side .. "UpperLeg" }, { "K", side .. "UpperLeg", side .. "LowerLeg" }, { "A", side .. "LowerLeg", side .. "Foot" },
	} do
		table.insert(CHAIN, { short .. link[1], link[2], link[3] })
	end
end

local function placesOf(joints: Joints): { FallPose.Place }
	local places = {}
	for _, link in CHAIN do
		local motor = joints[link[1]].motor
		table.insert(places, { joint = link[1], on = link[2], part = link[3], at = motor.C0.Position, own = motor.C1.Position })
	end
	return places
end

local function cast(from: Vector3, way: Vector3): RaycastResult?
	return Workspace:Raycast(from, way, params)
end

-- Nothing in the way at the height of the body as it lies, and floor under it.
local function isFree(at: Vector3, floorY: number, stand: number, way: Vector3, far: number): boolean
	local middle = Vector3.new(at.X, floorY + stand, at.Z)
	for _, y in { LOW, HIGH } do
		if cast(middle + Vector3.new(0, y, 0), way * far) then
			return false
		end
	end
	local below = cast(middle + way * LYING, Vector3.new(0, -stand - LEDGE, 0))
	return below ~= nil and math.abs(below.Position.Y - floorY) < LEDGE
end

local function begin(character: Model, humanoid: Humanoid, root: BasePart, joints: Joints, stand: number, now: FallPose.Pose?): Down | false
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore

	local at = root.Position
	local isSeated = humanoid.Sit or root:FindFirstChild("Slumped") ~= nil
	local hit = if isSeated then nil else cast(at, Vector3.new(0, -DEEPEST, 0))
	if not hit and not isSeated then
		return false -- into nothing
	end
	local floorY = if hit then hit.Position.Y else at.Y - stand
	local ahead = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	ahead = if ahead.Magnitude > 0.1 then ahead.Unit else -Vector3.zAxis
	local kind = "Seat"
	if not isSeated then
		local isLong = isFree(at, floorY, stand, ahead, BEHIND) and isFree(at, floorY, stand, -ahead, BEHIND)
		local player = Players:GetPlayerFromCharacter(character)
		kind = FallPose.choose(
			root.AssemblyLinearVelocity:Dot(ahead),
			isLong and isFree(at, floorY, stand, ahead, AHEAD),
			isLong and isFree(at, floorY, stand, -ahead, AHEAD),
			math.floor(at.X + at.Z) + (if player then player.UserId else 0)
		)
	end

	local from: FallPose.Pose = {}
	for short, joint in joints do
		from[short] = (if now then now[short] else nil) or joint.motor.Transform
	end
	-- Somebody who came later, or looked away, finds it lying.
	local since = character:GetAttribute("DownSince")
	local age = if type(since) == "number" then math.max(0, Workspace:GetServerTimeNow() - since) else 0
	local isLate = age > 1
	return {
		kind = kind,
		from = from,
		pose = {},
		places = placesOf(joints),
		base = CFrame.lookAt(Vector3.zero, ahead),
		floorY = floorY,
		stand = stand,
		high = if isLate then 0 else math.max(0, at.Y - floorY - stand),
		speed = math.clamp(root.AssemblyLinearVelocity.Y, -60, 40),
		startedAt = os.clock() - (if isLate then age else 0),
		lift = nil,
		drawnAt = os.clock(),
		isHeard = isLate,
		isStill = false,
	}
end

-- One frame of a dead body. `stand` is from the root's middle to the ground when it
-- stands, `now` the joints as they were last drawn. False: there is nothing to lie on,
-- or this is off, and the body is left alone.
function Fallen.step(character: Model, humanoid: Humanoid, root: BasePart, joints: Joints, stand: number, now: FallPose.Pose?): boolean
	if not FallPose.ENABLED then
		return false
	end
	local down = downs[character]
	if down and down.kind ~= "Seat" and root:FindFirstChild("Slumped") then
		-- The server had it in a seat after all. Held still here, it would hold the car.
		root.Anchored = false
		down = nil
	end
	if down == nil then
		HoldTogether.keep(character, humanoid)
		down = begin(character, humanoid, root, joints, stand, now)
		downs[character] = down
		-- Your own is yours to move until the server has heard, and would tip over like
		-- a plank for as long.
		if down and down.kind ~= "Seat" and character == (Players.LocalPlayer :: Player).Character then
			root.AssemblyLinearVelocity = Vector3.zero
			root.Anchored = true
		end
	end
	if not down then
		return false
	end
	local kind = FallPose.kinds[down.kind]
	local clock = os.clock()
	local seconds = clock - down.startedAt
	local above = FallPose.above(down.high, down.speed, seconds)
	if not down.isStill then
		FallPose.pose(down.kind, seconds, down.from, down.pose)
		down.isStill = seconds > kind.seconds + 0.1 and above <= 0
	end
	local pose = down.pose
	local hips = pose.R
	if not kind.isSeated then
		-- However the root part itself is turned by now, and wherever the server put it.
		local motor = joints.R.motor
		local joint = CFrame.new(motor.C0.Position)
		local upright = down.base + root.Position
		local lift = FallPose.settle(down.lift, -FallPose.lowest(down.places, pose), clock - down.drawnAt)
		down.lift, down.drawnAt = lift, clock
		local up = down.floorY + above + lift - root.Position.Y
		hips = (root.CFrame * joint):ToObjectSpace(upright * CFrame.new(0, up, 0) * joint * pose.R)
	end
	for short, joint in joints do
		joint.motor.Transform = if short == "R" then hips else pose[short]
	end
	if not down.isHeard and seconds >= kind.thud and above <= 0 then
		down.isHeard = true
		local heard = Fallen.onThud
		if heard and not kind.isSeated then
			local place = root.Position
			-- Harder after a drop.
			heard(Vector3.new(place.X, down.floorY, place.Z), math.clamp(down.high / 12, 0, 1))
		end
	end
	return true
end

-- YOUR OWN EYES ----------------------------------------------------------------------------

-- When it begins to go black, in seconds from the death: so that it is black before the
-- new body comes, but never before the fall was seen.
function Fallen.darkFrom(respawnIn: number): number
	return math.max(SHOWN, respawnIn - BLACK_FOR - FADE_OUT)
end

-- Where their eyes stay while they lie there: where they were, but above the body and a few
-- steps off. Roblox takes them down with the head, and into the ground.
local EYE_UP, EYE_BACK = 6.5, 9
local EYE_GOES = 0.7 -- seconds
local function eyeFor(from: Vector3, look: Vector3, body: Vector3): Vector3
	local flat = (from - body) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 3 then
		flat = -look * Vector3.new(1, 0, 1) -- they saw through their own eyes
	end
	flat = if flat.Magnitude > 0.1 then flat.Unit else Vector3.zAxis
	local start = body + Vector3.new(0, 1.5, 0)
	local way = body + flat * EYE_BACK + Vector3.new(0, EYE_UP, 0) - start
	local hit = cast(start, way)
	return start + way * (if hit then math.max(0.15, hit.Distance / way.Magnitude - 0.08) else 1)
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local started = false
function Fallen.start()
	if started or not FallPose.ENABLED then
		return
	end
	started = true
	local me = Players.LocalPlayer :: Player
	local gui = Instance.new("ScreenGui")
	gui.Name = "FallenBlack"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.DisplayOrder = ORDER
	gui.Enabled = false
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new()
	black.BackgroundTransparency = 1
	black.BorderSizePixel = 0
	black.Parent = gui
	gui.Parent = me:WaitForChild("PlayerGui")

	local eye: { from: CFrame, to: Vector3?, at: number }? = nil
	RunService:BindToRenderStep("FallenEye", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = Workspace.CurrentCamera
		local character = me.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not camera or not humanoid or not root or not root:IsA("BasePart") or humanoid.Health > 0 or camera.CameraSubject ~= humanoid or camera.CameraType == Enum.CameraType.Scriptable then
			eye = nil
			return
		end
		local now = eye or { from = camera.CFrame, to = nil, at = os.clock() }
		eye = now
		local seconds = os.clock() - now.at
		local body = root.Position
		if not now.to and seconds > 0.1 then -- the body is where it stays, and `params` know it
			now.to = eyeFor(now.from.Position, now.from.LookVector, body)
		end
		local to = now.to
		if to then
			local share = smooth((seconds - 0.1) / EYE_GOES)
			camera.CFrame = now.from:Lerp(CFrame.lookAt(to, body), share)
		else
			camera.CFrame = now.from
		end
	end)

	local diedAt: number? = nil
	local darkFrom = 0
	local backAt: number? = nil -- the new body is there, dressed
	local shade, shadeAtBack = 0, 1

	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if not humanoid or not humanoid:IsA("Humanoid") or me.Character ~= character then
			return
		end
		humanoid.Died:Connect(function()
			if me.Character == character and not diedAt then
				diedAt, backAt = os.clock(), nil
				darkFrom = Fallen.darkFrom(Players.RespawnTime)
			end
		end)
		if diedAt and humanoid.Health > 0 then
			local giveUp = os.clock() + DRESS_WAIT
			while not character:FindFirstChild("CrewGear") and os.clock() < giveUp do
				task.wait(0.05)
			end
			task.wait(0.15) -- the camera has to get there as well
			if me.Character == character and diedAt then
				backAt, shadeAtBack = os.clock(), shade
			end
		end
	end
	me.CharacterAdded:Connect(watch)
	if me.Character then
		task.spawn(watch, me.Character)
	end

	RunService.RenderStepped:Connect(function()
		local died = diedAt
		if not died then
			return
		end
		local clock = os.clock()
		-- Down for the day: they see the others from now on (client/Downed.luau).
		local isDown = me:GetAttribute("Down") ~= nil and clock - died > darkFrom + FADE_OUT + BLACK_FOR
		if not backAt and (isDown or clock - died > Players.RespawnTime + GIVE_UP) then
			backAt, shadeAtBack = clock, shade
		end
		local back = backAt
		if back then
			shade = shadeAtBack * (1 - smooth((clock - back) / FADE_IN))
			if clock - back >= FADE_IN then
				shade, diedAt, backAt = 0, nil, nil
			end
		else
			shade = smooth((clock - died - darkFrom) / FADE_OUT)
		end
		gui.Enabled = shade > 0
		black.BackgroundTransparency = 1 - shade
	end)
end

return Fallen
