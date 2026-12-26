--!nocheck
-- How a gun is held (src/shared/GunPose.luau): the sights come to the middle, the
-- slide goes back and home in time, and an arm reaches what it is to hold.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

return function(t)
	local world = Pretend.new(".")
	local Pose = world.load("src/shared/GunPose")
	local Gun = world.load("src/shared/Gunplay")
	local Kinds = world.load("src/shared/ItemKinds")
	local KINDS = { "Sidearm", "Shotgun", "Rifle" }

	local function state(changes)
		local s = { aim = 0, since = 10, draw = 1, run = 0, step = 0, phase = 0, swayX = 0, swayY = 0, reload = 1 }
		for key, value in changes or {} do
			s[key] = value
		end
		return s
	end

	t.test("aimed, the sights are on the middle of the screen and the barrel is straight", function()
		for _, kind in KINDS do
			local gun = Kinds.Kinds[kind].gun
			local at = Pose.view(kind, gun.sight, state({ aim = 1 }))
			local front = at * Vector3.new(0, gun.sight, gun.tip.Z)
			t.ok(math.abs(front.X) < 1e-3 and math.abs(front.Y) < 1e-3, `{kind}: {front}`)
			t.ok(at.LookVector:Dot(Vector3.new(0, 0, -1)) > 0.9999)
		end
	end)

	t.test("from the hip it is low on the right, and the barrel in front of the eye", function()
		for _, kind in KINDS do
			local gun = Kinds.Kinds[kind].gun
			local at = Pose.view(kind, gun.sight, state())
			t.ok(at.X > 0.3 and at.Y < -0.5)
			t.ok((at * gun.tip).Z < -2)
		end
	end)

	t.test("a shot throws it back and up, less when aimed, and it comes back", function()
		for _, kind in KINDS do
			local sight = Kinds.Kinds[kind].gun.sight
			local function tipAfter(since, aim)
				return (Pose.view(kind, sight, state({ since = since, aim = aim })) * Kinds.Kinds[kind].gun.tip)
			end
			local rest = tipAfter(10, 0)
			-- Ten a second: each of the rifle's is a small one.
			local least = if kind == "Rifle" then 0.05 else 0.1
			t.ok(tipAfter(0, 0).Y > rest.Y + least and tipAfter(0, 0).Z > rest.Z + least, kind)
			t.ok((tipAfter(0, 1) - tipAfter(10, 1)).Magnitude < (tipAfter(0, 0) - rest).Magnitude)
			t.ok((tipAfter(0.6, 0) - rest).Magnitude < 0.02)
		end
	end)

	t.test("the slide and the pump are home before the next shot, and nothing jumps", function()
		for _, kind in KINDS do
			local gap = Gun.GUNS[kind].gap
			local most, last = 0, 0
			for frame = 0, 240 do
				local since = frame / 240 * gap
				local at = Pose.slide(kind, since, false, 1)
				t.ok(at >= 0 and at <= 1)
				t.ok(math.abs(at - last) < 0.35, `{kind} jumps at {since}`)
				most, last = math.max(most, at), at
			end
			t.ok(most > 0.95, `{kind} never opens`)
			t.ok(last < 0.05, `{kind} is still open`)
		end
		t.eq(Pose.slide("Sidearm", 1, true, 0.5), 1, "empty, it stays open")
		t.eq(Pose.slide("Sidearm", 1, true, 1), 0)
	end)

	t.test("the other hand leaves for the magazine and is back at the end", function()
		for _, kind in KINDS do
			local gun = Kinds.Kinds[kind].gun
			t.ok((Pose.support(kind, gun.support, gun.run, 0, 1) - gun.support).Magnitude < 1e-3)
			t.ok((Pose.support(kind, gun.support, gun.run, 0, 0.45) - gun.support).Magnitude > 0.5)
			local last = gun.support
			for step = 0, 100 do
				local at = Pose.support(kind, gun.support, gun.run, 0, step / 100)
				t.ok((at - last).Magnitude < 0.16, `{kind} jumps at {step}`)
				last = at
			end
		end
	end)

	t.test("an arm bends to where the hand is to be, or is straight if that is too far", function()
		local from = Vector3.new(1, 4, 0)
		for _, to in { Vector3.new(0.2, 4, -1.5), Vector3.new(0.4, 3.2, -1), Vector3.new(1, 5.5, -0.5), Vector3.new(0, 2.6, -0.4) } do
			local up, down = Pose.bend(from, to, 1.05, 1, Vector3.new(0.5, -1, 0.3))
			local hand = from + up * 1.05 + down * 1
			t.ok((hand - to).Magnitude < 0.02, `{hand} for {to}`)
		end
		local up, down = Pose.bend(from, from + Vector3.new(0, 0, -9), 1, 1, Vector3.new(0, -1, 0))
		t.ok(up:Dot(down) > 0.99)
		local limb = Pose.limb(Vector3.new(1, 0, -1).Unit)
		t.ok((limb * Vector3.new(0, -1, 0) - Vector3.new(1, 0, -1).Unit).Magnitude < 1e-3)
	end)

	-- Roblox's own R15 block body: where each joint is on both of its parts.
	local RIG = {
		waist = { c0 = Vector3.new(0, 0.2, 0), c1 = Vector3.new(0, -0.8, 0) },
		upper = { c0 = Vector3.new(1, 0.563, 0), c1 = Vector3.new(-0.5, 0.394, 0) },
		lower = { c0 = Vector3.new(0, -0.334, 0), c1 = Vector3.new(0, 0.259, 0) },
		hand = { c0 = Vector3.new(0, -0.5, 0), c1 = Vector3.new(0, 0.125, 0) },
	}
	local HAND = Vector3.new(1, 0.3, 1)

	t.test("both hands get to the gun on Roblox's own body, wherever it points", function()
		for _, kind in KINDS do
			local gun = Kinds.Kinds[kind].gun
			for _, degrees in { -35, 0, 25, 50 } do
				local pitch = math.rad(degrees)
				local way = Vector3.new(0, math.sin(pitch), -math.cos(pitch))
				local torso = CFrame.new(RIG.waist.c0) * Pose.chest(kind, pitch, 10) * CFrame.new(-RIG.waist.c1)
				local function flip(v, side)
					return Vector3.new(v.X * side, v.Y, v.Z)
				end
				local middle = (torso * RIG.upper.c0 + torso * flip(RIG.upper.c0, -1)) / 2
				local eye = CFrame.lookAt(middle, middle + way)
				local grip = eye * Pose.held(kind, 10)
				for _, side in { 1, -1 } do
					local goal = if side == 1
						then grip * Kinds.hold(HAND):Inverse()
						else grip * CFrame.new(Pose.support(kind, gun.support, gun.run, 0, 1)) * Pose.palm(kind)
					local c1 = flip(RIG.upper.c1, side)
					local first, second = RIG.lower.c0 - c1, RIG.hand.c0 - RIG.lower.c1
					local shoulder, wrist = torso * flip(RIG.upper.c0, side), goal * RIG.hand.c1
					local up, down = Pose.bend(shoulder, wrist, first.Magnitude, second.Magnitude, eye:VectorToWorldSpace(Vector3.new(0.7 * side, -1, 0.3)))
					-- As the joints would put it.
					local a = CFrame.new(shoulder) * Pose.limb(up, first) * CFrame.new(-c1)
					local b = CFrame.new(a * RIG.lower.c0) * Pose.limb(down, second) * CFrame.new(-RIG.lower.c1)
					local off = (b * RIG.hand.c0 - wrist).Magnitude
					t.ok(off < (if side == 1 then 0.12 else 0.3), `{kind} at {degrees}: hand {side} is {off} off`)
				end
			end
		end
	end)
end
