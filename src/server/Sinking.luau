--!strict
-- A car or a truck going down in the river (shared/River.luau has the numbers). It dips
-- in, floats for a moment with the nose down, and lies on the bed. The current takes it
-- along a little. The one who drove it does not steer it any more: the server holds it,
-- with two constraints of its own, so that it goes down as smoothly for everybody.
--
--   Sinking.start(model, high)   `high`: its middle over its own underside
--   Sinking.step(sinking, dt)
--   Sinking.beside(root, x, z)   up at the surface next to it, for whoever gets out
--   Sinking.stop(sinking)        as it was, wherever it is by then
--
-- Nobody bumps into it down there: they are getting out of it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local River = require(ReplicatedStorage.Shared.River)

export type Sinking = {
	root: BasePart,
	at: number, -- since when
	x: number,
	y: number, -- where it came in
	z: number,
	yaw: number,
	speed: Vector3,
	low: number,
	place: AlignPosition,
	turn: AlignOrientation,
	hold: Attachment,
	solids: { BasePart },
}

local ROOM = 10 -- from the walls
local DRAG = 2.4 -- how fast the water stops it
local MOST = 60 -- studs a second that it brings in with it

local Sinking = {}

local function pose(sinking: Sinking): CFrame
	local t = os.clock() - sinking.at
	local y, nose = River.sinks(t, sinking.y, sinking.low)
	-- It rolls a little on the water, and not on the bed.
	local roll = math.sin(t * 2.6) * 5 * math.clamp(1 - t / 4, 0, 1)
	return CFrame.new(sinking.x, y, sinking.z) * CFrame.Angles(0, sinking.yaw, 0) * CFrame.Angles(math.rad(-nose), 0, math.rad(roll))
end

function Sinking.start(model: Model, high: number): Sinking
	local root = model.PrimaryPart :: BasePart
	local look = root.CFrame.LookVector
	local speed = root.AssemblyLinearVelocity * Vector3.new(1, 0, 1)
	local solids: { BasePart } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.CanCollide then
			item.CanCollide = false
			table.insert(solids, item)
		end
	end
	local hold = Instance.new("Attachment")
	hold.Name = "Sinking"
	hold.Parent = root
	local place = Instance.new("AlignPosition")
	place.Mode = Enum.PositionAlignmentMode.OneAttachment
	place.Attachment0 = hold
	place.RigidityEnabled = true
	local turn = Instance.new("AlignOrientation")
	turn.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turn.Attachment0 = hold
	turn.RigidityEnabled = true
	local sinking: Sinking = {
		root = root,
		at = os.clock(),
		x = root.Position.X,
		y = root.Position.Y,
		z = root.Position.Z,
		yaw = math.atan2(-look.X, -look.Z),
		speed = if speed.Magnitude > MOST then speed.Unit * MOST else speed,
		low = River.FLOOR + high + 0.3,
		place = place,
		turn = turn,
		hold = hold,
		solids = solids,
	}
	local at = pose(sinking)
	place.Position = at.Position
	turn.CFrame = at.Rotation
	place.Parent = root
	turn.Parent = root
	root.Anchored = false
	return sinking
end

function Sinking.step(sinking: Sinking, dt: number)
	local root = sinking.root
	if root:CanSetNetworkOwnership() and root:GetNetworkOwner() ~= nil then
		root:SetNetworkOwner(nil)
	end
	sinking.speed *= math.exp(-DRAG * dt)
	local flowX, flowZ = River.flow(sinking.x, sinking.z)
	local x, z = sinking.x + (sinking.speed.X + flowX) * dt, sinking.z + (sinking.speed.Z + flowZ) * dt
	-- Off the wall, but not with a jerk.
	local inX, inZ = River.keepIn(x, z, ROOM)
	local ease = 1 - math.exp(-6 * dt)
	sinking.x, sinking.z = x + (inX - x) * ease, z + (inZ - z) * ease
	local at = pose(sinking)
	sinking.place.Position = at.Position
	sinking.turn.CFrame = at.Rotation
end

function Sinking.beside(root: BasePart, x: number, z: number): CFrame
	local look = root.CFrame.LookVector
	local turn = CFrame.Angles(0, math.atan2(-look.X, -look.Z), 0)
	local at = root.Position + turn * Vector3.new(x, 0, z)
	-- Never in the wall.
	local inX, inZ = River.keepIn(at.X, at.Z, 4)
	return CFrame.new(inX, River.SURFACE, inZ) * turn
end

function Sinking.stop(sinking: Sinking)
	sinking.place:Destroy()
	sinking.turn:Destroy()
	sinking.hold:Destroy()
	for _, item in sinking.solids do
		item.CanCollide = true
	end
end

return Sinking
