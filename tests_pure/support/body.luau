--!nocheck
-- A pretend body for src/shared/GaitPose.luau: walks it about, and says where each
-- part is. The joints are the ones of Roblox's own R15 block body
-- (assets/boxy2/parts.json).

local roblox = require("@lune/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local Body = {}

-- joint, the part it hangs on, the part it moves, and its place on both.
local LIMBS = {
	{ "R", "HumanoidRootPart", "LowerTorso", Vector3.new(0, -1, 0), Vector3.new(0, -0.2, 0) },
	{ "W", "LowerTorso", "UpperTorso", Vector3.new(0, 0.2, 0), Vector3.new(0, -0.8, 0) },
	{ "N", "UpperTorso", "Head", Vector3.new(0, 0.8, 0), Vector3.new(0, -0.6, 0) },
}
for side, sign in { Right = 1, Left = -1 } do
	local s = string.sub(side, 1, 1)
	for _, limb in {
		{ s .. "S", "UpperTorso", side .. "UpperArm", Vector3.new(sign, 0.563, 0), Vector3.new(-0.5 * sign, 0.394, 0) },
		{ s .. "E", side .. "UpperArm", side .. "LowerArm", Vector3.new(0, -0.334, 0), Vector3.new(0, 0.259, 0) },
		{ s .. "W", side .. "LowerArm", side .. "Hand", Vector3.new(0, -0.501, 0), Vector3.new(0, 0.125, 0) },
		{ s .. "H", "LowerTorso", side .. "UpperLeg", Vector3.new(0.5 * sign, -0.2, 0), Vector3.new(0, 0.421, 0) },
		{ s .. "K", side .. "UpperLeg", side .. "LowerLeg", Vector3.new(0, -0.401, 0), Vector3.new(0, 0.379, 0) },
		{ s .. "A", side .. "LowerLeg", side .. "Foot", Vector3.new(0, -0.547, 0), Vector3.new(0, 0.102, 0) },
	} do
		table.insert(LIMBS, limb)
	end
end
Body.LIMBS = LIMBS

-- Each part from the middle of the root part.
function Body.parts(pose)
	local parts = { HumanoidRootPart = CFrame.identity }
	for _, limb in LIMBS do
		parts[limb[3]] = parts[limb[2]] * CFrame.new(limb[4]) * pose[limb[1]] * CFrame.new(-limb[5])
	end
	return parts
end

local SOLE, TOE, HEEL = -0.15, -0.62, 0.46

-- The toe and the heel of one boot, from the middle of the root part.
function Body.boot(parts, side)
	local foot = parts[side .. "Foot"]
	return foot * Vector3.new(0, SOLE, TOE), foot * Vector3.new(0, SOLE, HEEL)
end

function Body.new(Gait, seed)
	local self = { state = Gait.new(seed or 1), x = 0, z = 0, yaw = 0, y = 3 }
	-- One frame. `v` is in the world.
	function self.frame(dt, v, vy, mode)
		self.x += v.X * dt
		self.z += v.Z * dt
		Gait.step(self.state, Gait.RIG, dt, self.x, self.z, self.yaw, v.X, v.Z, vy or 0, mode or "Ground")
	end
	-- `more`: spin in radians a second, up and pull for a jump (from a height), climb for
	-- a ladder.
	function self.go(seconds, v, more, seen)
		more = more or {}
		local up = more.up
		if not up and not more.climb then
			self.y = 3
		end
		self.y = more.from or self.y
		for _ = 1, math.floor(seconds * 60 + 0.5) do
			self.yaw += (more.spin or 0) / 60
			if up then
				up += more.pull / 60
				self.y += up / 60
				self.frame(1 / 60, v, up, "Air")
			elseif more.climb then
				self.y += more.climb / 60
				self.frame(1 / 60, v, more.climb, "Climb")
			else
				self.frame(1 / 60, v)
			end
			if seen then
				seen(self)
			end
		end
	end
	function self.untilPhase(phase, v)
		for _ = 1, 600 do
			local before = self.state.phase
			self.frame(1 / 240, v)
			if (before < phase and self.state.phase >= phase) then
				return
			end
		end
		error("never came to " .. phase)
	end
	return self
end

return Body
