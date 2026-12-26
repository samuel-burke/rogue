--!strict
-- A blow from one of EON's machines takes you off your feet: the body flies, limp, rolls, and
-- gets up again (server/Raid.luau says who and which way, shared/DuelRules.luau for how long).
--
-- The body itself is Roblox's to throw about: whoever it is lets go of it (PlatformStand).
-- What the arms and legs do meanwhile is drawn here, for everybody, by Moves.luau.
--
--   Knockdown.since(character)          seconds since the blow, or nil when they are up
--   Knockdown.pose(character, joints)   one frame of it. False: nothing to do
--   Knockdown.start()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DuelRules = require(ReplicatedStorage.Shared.DuelRules)

local Knockdown = {}

local TOTAL = DuelRules.DOWN + DuelRules.RISE

function Knockdown.since(character: Instance?): number?
	local at = character and character:GetAttribute("Knocked")
	if type(at) ~= "number" then
		return nil
	end
	local since = Workspace:GetServerTimeNow() - at
	return if since > -0.5 and since < TOTAL then math.max(0, since) else nil
end

-- How each joint hangs, and how far it is flung: degrees about x, y and z.
type Hang = { at: Vector3, swing: Vector3 }
local function hang(x: number, y: number, z: number, a: number, b: number, c: number): Hang
	return { at = Vector3.new(x, y, z), swing = Vector3.new(a, b, c) }
end
local HANGS: { [string]: Hang } = {
	W = hang(-8, 0, 0, 26, 22, 14),
	N = hang(-14, 0, 0, 34, 30, 16),
	RS = hang(50, 0, 62, 85, 40, 40),
	LS = hang(50, 0, -62, 85, 40, 40),
	RE = hang(34, 0, 0, 34, 0, 0),
	LE = hang(34, 0, 0, 34, 0, 0),
	RH = hang(24, 0, 12, 48, 10, 14),
	LH = hang(24, 0, -12, 48, 10, 14),
	RK = hang(-46, 0, 0, 40, 0, 0),
	LK = hang(-46, 0, 0, 40, 0, 0),
	RA = hang(-24, 0, 0, 12, 0, 0),
	LA = hang(-24, 0, 0, 12, 0, 0),
}

function Knockdown.pose(character: Instance, joints: { [string]: any }): boolean
	local since = Knockdown.since(character)
	local share = if since then DuelRules.limp(since) else 0
	if not since or share <= 0 then
		return false
	end
	-- Flung about at first, and then they only lie there.
	local wild = math.clamp(1.15 - since / DuelRules.DOWN, 0.08, 1)
	local seed = ((character:GetAttribute("Knocked") :: number) * 7.31) % 100
	for index, short in { "W", "N", "RS", "LS", "RE", "LE", "RH", "LH", "RK", "LK", "RA", "LA" } do
		local joint = joints[short]
		if joint then
			local how = HANGS[short]
			local function to(axis: number): number
				return math.clamp(math.noise(since * 4.5, index * 3.7 + axis * 11.3, seed) * 2, -1, 1) * wild
			end
			local v = how.at + how.swing * Vector3.new(to(1), to(2), to(3))
			local limp = CFrame.Angles(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
			local now = joint.motor.Transform
			joint.base = now
			joint.motor.Transform = now:Lerp(limp, share)
			joint.wrote = joint.motor.Transform
		end
	end
	return true
end

-- YOUR OWN ------------------------------------------------------------------------------------

local function fall(character: Model, humanoid: Humanoid, root: BasePart)
	if Knockdown.since(character) == nil or humanoid.Health <= 0 or humanoid.SeatPart or root.Anchored then
		return
	end
	local way = character:GetAttribute("KnockedBy")
	if typeof(way) ~= "Vector3" then
		return
	end
	local mark = character:GetAttribute("Knocked")
	humanoid.PlatformStand = true
	root.AssemblyLinearVelocity = way
	local flat = way * Vector3.new(1, 0, 1)
	if flat.Magnitude > 1 then
		-- Over backwards, the way it goes.
		root.AssemblyAngularVelocity = Vector3.yAxis:Cross(flat.Unit) * 7 + Vector3.new(0, 2.5, 0)
	end
	task.delay(DuelRules.DOWN, function()
		if character:GetAttribute("Knocked") == mark and humanoid.Parent then
			humanoid.PlatformStand = false
			if humanoid.Health > 0 then
				humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
			end
		end
	end)
end

local started = false
function Knockdown.start()
	if started then
		return
	end
	started = true
	local me = Players.LocalPlayer :: Player
	local function watch(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if not humanoid or not humanoid:IsA("Humanoid") or not root or not root:IsA("BasePart") then
			return
		end
		character:GetAttributeChangedSignal("Knocked"):Connect(function()
			fall(character, humanoid, root)
		end)
	end
	me.CharacterAdded:Connect(watch)
	if me.Character then
		task.spawn(watch, me.Character)
	end
end

return Knockdown
