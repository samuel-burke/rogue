--!nocheck
-- EON's war machines: their rules, and the real server/War.luau on a pretend field.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

local function setup(where, wall)
	local world = Pretend.new(".")
	local function no() end
	local s = { harm = 0, door = 100, shots = {}, hits = {}, said = {}, world = world, clock = 0 }
	world.stubs["src/server/Sidearm"] = {
		track = function(model, _, onHit) s.shots[model] = onHit model:SetAttribute("Health", 1) end,
		drop = function(model) s.shots[model] = nil end,
		firedAt = function() return -100 end,
	}
	world.stubs["src/server/RoofTurret"] = { cut = function(seconds) s.cut = seconds end }
	world.stubs["src/server/Storm"] = { thick = function() return 0 end }
	world.stubs["src/server/Drops"] = { isOn = function() return false end, fell = no }
	world.stubs["src/server/HuntNews"] = { say = no }
	world.stubs["src/server/CarDamage"] = { isBroken = function() return false end, hit = no }
	world.stubs["src/server/VehicleHull"] = { isBroken = function() return false end, hit = no }
	world.stubs["src/server/GarageDoor"] = {
		isShut = function() return s.door > 0 end,
		hit = function(much) s.door -= much return s.door <= 0 end,
	}
	local function clear(from, to)
		-- A wall across the field at z = wall, eight studs either side of the middle and `high`.
		if (from.Z > 34) ~= (to.Z > 34) then return false end
		if wall and (from.Z > wall) ~= (to.Z > wall) then
			local x = from.X + (to.X - from.X) * (wall - from.Z) / (to.Z - from.Z)
			if math.abs(x) < 8 then return false end
		end
		return true
	end
	world.stubs["src/server/Raid"] = {
		look = no, clear = clear,
		seenAt = function(from, _, root) return if clear(from, root.Position) then root.Position else nil end,
		strike = function(_, _, near, much) table.insert(s.hits, much) end,
		credit = function() return 1 end,
		stalk = function(m, _, to, dt)
			local way = (to - m.at) * Vector3.new(1, 0, 1)
			m.at += way.Unit * math.min(way.Magnitude, 13 * dt)
		end,
	}
	local space = rawget(world.services.Workspace, "_").props
	space.Raycast = function(_, from, way)
		if from.Y > 0 and from.Y + way.Y < 0 then
			return { Position = from + way * (from.Y / -way.Y), Instance = world.new("Part", "Floor") }
		end
		return nil
	end
	local player = world.addPlayer("P1", 1)
	s.player, s.root = player, player.Character.HumanoidRootPart
	s.root.Position = where or Vector3.new(0, 3, 60)
	rawget(player.Character:FindFirstChildOfClass("Humanoid"), "_").props.TakeDamage = function(_, much) table.insert(s.hits, much) end
	local room = world.new("Folder", "Room")
	room.Parent = world.services.Workspace
	s.War = world.load("src/server/War")
	s.War.build(room)
	s.crowd = { { player = player, root = s.root } }
	function s.run(seconds, each, nobody)
		local walls = 0
		for _ = 1, math.ceil(seconds * 20) do
			world.run(0.05, 0.05)
			walls += s.War.step(0.05, if nobody then {} else s.crowd)
			if each then each() end
		end
		return walls
	end
	-- At that place on it, as it sees it itself: a knee, or with nothing said its middle.
	function s.hit(machine, from, much, place)
		local base = CFrame.lookAt(machine.at, machine.at + machine.look)
		local soft = Vector3.new(table.unpack(s.world.load("src/shared/WarRules").SOFT[machine.state.kind][1], 1, 3))
		s.shots[machine.model](s.player, { much = much or 1, isWeak = false, from = from, eye = from, way = base:PointToWorldSpace(place or soft) - from })
	end
	return s
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/WarRules")
	t.test("the first day shows one after the other, and later days are not all the same", function()
		t.eq(Rules.wave(1, 1, 1, 0.9)[1], "Breacher")
		t.eq(Rules.wave(2, 1, 1, 0.9)[1], "Dropgun")
		for crew = 1, 8 do
			local met, all = {}, 0
			for push = 1, 5 do for _, kind in Rules.wave(push, 1, crew, 0.9) do
				all += if met[kind] then 0 else 1
				met[kind] = true
			end end
			t.eq(all, #Rules.ORDER + 1, "all of them in the first five waves, with " .. crew)
		end
		t.eq(#Rules.wave(1, 1, 1, 0.5), 1)
		local seen = {}
		for roll = 0, 0.99, 0.05 do seen[Rules.wave(1, 2, 2, roll)[1]] = true end
		t.ok(seen.Breacher and seen.Tracker and seen.Longshot)
		for push = 1, 8 do for day = 1, 5 do for crew = 1, 8 do
			local list = Rules.wave(push, day, crew, 0.7)
			t.ok(#list >= 1 and #list <= Rules.MOST + 1 + (if crew >= 7 then 1 else 0))
		end end end
	end)
	t.test("every one says what is coming, long enough to do something", function()
		for kind, info in Rules.KINDS do
			local state = Rules.new(kind)
			local order = {}
			for _ = 1, 400 do
				local new = Rules.step(state, 0.05, true)
				if new then table.insert(order, new) end
			end
			t.eq(order[1], "Warn", kind)
			t.eq(order[if info.LOCK > 0 then 3 else 2], "Act", kind)
			t.ok(info.WARN + info.LOCK >= 0.9, kind)
			t.ok(info.HARM < 100, kind .. " takes more than one")
			t.ok(info.HITS >= 35, kind .. " is hard to take down")
		end
		t.ok(Rules.WEAK <= 1.3, "a good aim is not everything")
	end)
	t.test("it turns the short way, and no faster than it can", function()
		local look = Rules.turn(Vector3.new(0, 0, 1), Vector3.new(-1, 0, 0), 0.3)
		t.ok(math.abs(math.atan2(look.X, look.Z) - (-0.3)) < 1e-4)
		look = Rules.turn(Vector3.new(0, 0, 1), Vector3.new(0.1, 0, 1), 3)
		t.ok(math.abs(look.X / look.Z - (0.1)) < 1e-4)
	end)
	t.test("the Breacher's shield turns most of it, until it swings that aside", function()
		local s = setup(Vector3.new(0, 3, 140))
		local it = s.War.send("Breacher", Vector3.new(0, 0, 80), 1, 1)
		local full = it.hull.left
		it.look = Vector3.new(0, 0, 1)
		local want = full
		local function took(much, what)
			want -= much
			t.ok(math.abs(it.hull.left - want) < 1e-6, what .. " " .. it.hull.left .. " not " .. want)
		end
		-- The shield is what hangs in front of its left half: next to nothing gets through.
		local behind = Vector3.new(-4, 7, 0)
		s.hit(it, Vector3.new(0, 3, 140), 1, behind)
		took(Rules.PLATE, "shield")
		t.eq(it.model:GetAttribute("Plated"), 1)
		-- Past it on the other side there is a hip, and next to that thick plate.
		s.hit(it, Vector3.new(0, 3, 140))
		took(1, "joint")
		s.hit(it, Vector3.new(0, 3, 140), 1, Vector3.new(2.5, 6, 0))
		took(Rules.ARMOR, "armor")
		t.eq(it.model:GetAttribute("Armored"), 1)
		-- From behind there is no shield.
		s.hit(it, Vector3.new(0, 3, 40), 1, behind)
		took(Rules.ARMOR, "its back")
		-- And none while it charges.
		it.state.phase = "Warn"
		s.hit(it, Vector3.new(0, 3, 140), 1, behind)
		took(Rules.ARMOR, "shield aside")
	end)
	t.test("a shield is worth next to nothing to shoot at, armor much less than a joint", function()
		t.ok(Rules.PLATE <= 0.05)
		t.ok(Rules.ARMOR <= 0.5 and Rules.ARMOR > Rules.PLATE)
		for _, kind in Rules.ORDER do
			t.ok(#Rules.SOFT[kind] >= 3, kind .. " has somewhere to hit")
			for _, soft in Rules.SOFT[kind] do
				t.ok(soft[4] <= 2, "and it has to be aimed at")
			end
		end
	end)
	t.test("a good aim is worth a little more, and only that", function()
		local s = setup(Vector3.new(0, 3, 60))
		local it = s.War.send("Tracker", Vector3.new(0, 0, 90), 1, 1)
		local full = it.hull.left
		s.shots[it.model](s.player, { much = 2, isWeak = true, from = Vector3.new(0, 3, 60), eye = Vector3.new(0, 3, 60), way = Vector3.new(0, 0, 1) }) -- as Sidearm.luau says it
		t.ok(math.abs(it.hull.left - (full - Rules.WEAK)) < 1e-6, it.hull.left)
	end)
	t.test("the Breacher charges, hits once, and somebody who steps aside is not there any more", function()
		local s = setup(Vector3.new(0, 3, 100))
		s.War.send("Breacher", Vector3.new(0, 0, 70), 1, 1)
		s.run(7)
		t.ok(#s.hits >= 1 and #s.hits <= 3, #s.hits)
		t.eq(s.hits[1], Rules.KINDS.Breacher.HARM)
		local s2 = setup(Vector3.new(0, 3, 100))
		local it = s2.War.send("Breacher", Vector3.new(0, 0, 76), 1, 1)
		s2.run(8, function()
			if it.state.phase == "Act" then s2.root.Position = it.at + Vector3.new(-it.look.Z, 0, it.look.X) * 12 + Vector3.new(0, 3, 0) end
		end)
		t.eq(#s2.hits, 0)
	end)
	t.test("it beats the garage door in, and stays outside", function()
		local s = setup(Vector3.new(0, 3, 0))
		local it = s.War.send("Breacher", Vector3.new(30, 0, 80), 1, 1)
		local low = math.huge
		s.run(45, function() low = math.min(low, it.at.Z) end)
		t.ok(s.door <= 0, s.door)
		t.ok(low > 34, low)
	end)
	t.test("with nobody about it runs into the front of the base", function()
		local s = setup()
		s.War.send("Breacher", Vector3.new(-60, 0, 80), 1, 1)
		t.ok(s.run(30, nil, true) >= 2)
	end)
	t.test("the Longshot hits who stands there, and not who is behind something", function()
		local s = setup(Vector3.new(0, 3, 50))
		local it = s.War.send("Longshot", Vector3.new(0, 0, 130), 1, 1)
		s.run(7)
		t.ok(#s.hits >= 1, "hit")
		t.eq(it.model:GetAttribute("Shots"), #s.hits)
		local s2 = setup(Vector3.new(0, 3, 50), 60)
		local it2 = s2.War.send("Longshot", Vector3.new(0, 0, 130), 1, 1)
		s2.run(2.5)
		t.eq(it2.model:GetAttribute("Shots"), nil)
		-- And out of the line once that is bright.
		local s3 = setup(Vector3.new(0, 3, 50))
		local it3 = s3.War.send("Longshot", Vector3.new(0, 0, 130), 1, 1)
		s3.run(4.5, function() if it3.state.phase == "Lock" then s3.root.Position = Vector3.new(9, 3, 50) end end)
		t.eq(#s3.hits, 0)
		t.eq(it3.model:GetAttribute("Shots"), 1)
	end)
	t.test("the Tracker's guns take somebody who stands, and lag behind who runs across", function()
		local s = setup(Vector3.new(0, 3, 60))
		s.War.send("Tracker", Vector3.new(0, 0, 90), 1, 1)
		s.run(5)
		local sum = 0
		for _, much in s.hits do sum += much end
		t.ok(sum > 60, sum)
		local s2 = setup(Vector3.new(0, 3, 60))
		local it = s2.War.send("Tracker", Vector3.new(0, 0, 90), 1, 1)
		local turn = 0
		s2.run(5, function()
			if it.state.phase == "Act" then
				turn += 24 * 0.05 / 24
				s2.root.Position = it.at + Vector3.new(math.sin(turn), 0, -math.cos(turn)) * 24 + Vector3.new(0, 3, 0)
			end
		end)
		local less = 0
		for _, much in s2.hits do less += much end
		t.ok(less < sum * 0.5, `{less} of {sum}`)
	end)
	local function sum(list)
		local all = 0
		for _, much in list do all += much end
		return all
	end
	t.test("the Scorcher burns who stands before it, leaves fire, and goes up when it goes down", function()
		local s = setup(Vector3.new(0, 3, 60))
		local it = s.War.send("Scorcher", Vector3.new(0, 0, 90), 1, 1)
		s.run(7)
		t.ok(sum(s.hits) > 45, sum(s.hits))
		-- Out of reach nothing, but there is fire where it stood.
		s.root.Position = Vector3.new(0, 3, it.at.Z - 9)
		for index = #s.hits, 1, -1 do s.hits[index] = nil end
		local near = s.root.Position
		for _ = 1, Rules.hits("Scorcher", 1, 1) do s.hit(it, Vector3.new(0, 3, 60)) end
		t.ok(it.isGone)
		s.root.Position = near
		s.run(0.05)
		t.ok(table.find(s.hits, Rules.TANK_HARM) ~= nil)
		s.War.clear()
		local before = #s.hits
		s.run(2)
		t.eq(#s.hits, before)
	end)
	t.test("the Volley stays far off and hits who stands still, less who keeps going", function()
		local s = setup(Vector3.new(0, 3, 60))
		local it = s.War.send("Volley", Vector3.new(0, 0, 150), 1, 1)
		s.run(10)
		t.ok(it.model:GetAttribute("Rocket") ~= nil)
		t.ok(sum(s.hits) > 15, sum(s.hits))
		t.ok((it.at - s.root.Position).Magnitude > 50)
	end)
	t.test("the Crusher brings its hammer down on people, on the door, and on the wall", function()
		local s = setup(Vector3.new(0, 3, 60))
		s.War.send("Crusher", Vector3.new(0, 0, 90), 1, 1)
		s.run(8)
		t.ok(#s.hits > 0 and math.max(table.unpack(s.hits)) > 40)
		-- Somebody is inside: to the door.
		local s2 = setup(Vector3.new(0, 3, 10))
		s2.War.send("Crusher", Vector3.new(0, 0, 80), 1, 1)
		s2.run(12)
		t.ok(s2.door < 100, s2.door)
		-- Nobody to be seen: at the wall.
		local s3 = setup()
		s3.War.send("Crusher", Vector3.new(0, 0, 80), 1, 1)
		t.ok(s3.run(20, nil, true) > 0)
		-- Next to nothing of what hits its blade.
		local s4 = setup(Vector3.new(0, 3, 140))
		local it = s4.War.send("Crusher", Vector3.new(0, 0, 80), 1, 1)
		it.look = Vector3.new(0, 0, 1)
		local full = it.hull.left
		s4.hit(it, Vector3.new(0, 3, 140), 1, Vector3.new(0, 2, 0))
		t.ok(math.abs(it.hull.left - (full - Rules.PLATE)) < 1e-6)
		s4.hit(it, Vector3.new(0, 3, 20))
		t.ok(math.abs(it.hull.left - (full - Rules.PLATE - 1)) < 1e-6)
	end)
	t.test("the Sapper circles, throws mines round you and not on you, and they go off under who comes near", function()
		local s = setup(Vector3.new(0, 3, 100))
		local it = s.War.send("Sapper", Vector3.new(0, 0, 150), 1, 1)
		local least, mines = math.huge, {}
		s.run(9, function()
			least = math.min(least, ((it.at - s.root.Position) * Vector3.new(1, 0, 1)).Magnitude)
			for model in s.shots do
				if model.Name == "WarMine" then mines[model] = true end
			end
		end)
		local count, one = 0, nil
		for model in mines do
			count += 1
			one = model
			local far = ((model.Body.Position - s.root.Position) * Vector3.new(1, 0, 1)).Magnitude
			t.ok(far > 6 and far < 11, far)
		end
		t.ok(count >= 2, count)
		t.ok(least > 14, least)
		t.eq(#s.hits, 0, "standing still is safe, going on is not")
		s.root.Position = one.Body.Position + Vector3.new(1, 3, 0)
		s.run(Rules.MINE_FLIGHT + Rules.MINE_ARMS + Rules.MINE_FUSE + 0.5) -- it may be in the air yet
		t.ok(#s.hits >= 1)
		t.eq(one:GetAttribute("Burst"), true)
		s.War.clear()
		t.eq(next(s.shots), nil)
	end)
	t.test("a shot sets a mine off, and that costs a machine next to it", function()
		local s = setup(Vector3.new(0, 3, 100))
		local it = s.War.send("Sapper", Vector3.new(0, 0, 130), 1, 1)
		local mine
		s.run(12, function() for model in s.shots do if model.Name == "WarMine" then mine = mine or model end end end)
		local other = s.War.send("Crusher", mine.Body.Position, 1, 1)
		local before = other.hull.left
		if s.shots[mine] then
			s.root.Position = Vector3.new(0, 3, 300)
			s.shots[mine](s.player, { much = 1, isWeak = false })
			s.run(0.1)
			t.ok(before - other.hull.left >= Rules.MINE_OWN - 0.01, before - other.hull.left)
		end
		t.ok(it.hull.most > 0)
	end)
	t.test("the Blackout puts the lights and the roof guns out, and stays back", function()
		local s = setup(Vector3.new(0, 3, 60))
		local dark = 0
		s.War.onPulse = function(seconds) dark = seconds end
		local it = s.War.send("Blackout", Vector3.new(0, 0, 150), 1, 1)
		s.run(14)
		t.eq(dark, Rules.DARK)
		t.eq(s.cut, Rules.DARK)
		t.ok(it.model:GetAttribute("Shots") >= 1)
		t.ok((it.at - s.root.Position).Magnitude > 20)
		t.ok(Rules.BEHIND < Rules.PULSE_WIDE - 10, 'its pulse gets to who it stands off from')
		t.ok(#s.hits >= 1, 'and costs them something')
	end)
	t.test("the Drop Gun lands next to somebody and not on them, and is shut until it fires", function()
		local s = setup(Vector3.new(0, 3, 80))
		local it = s.War.send("Dropgun", Vector3.new(0, 0, 200), 1, 1)
		t.eq(it.model:GetAttribute("Mode"), "Fall")
		s.run(0.2)
		local far = ((it.at - s.root.Position) * Vector3.new(1, 0, 1)).Magnitude
		t.ok(far > Rules.LAND_WIDE and far < 24, far)
		s.run(Rules.FALL + 0.1)
		t.eq(it.model:GetAttribute("Mode"), "Stand")
		t.eq(#s.hits, 0)
		local full = it.hull.left
		it.state.phase = "Move"
		s.hit(it, Vector3.new(0, 3, 80))
		t.ok(math.abs(full - it.hull.left - Rules.PLATE) < 1e-6, "shut")
		it.state.phase = "Rest"
		s.hit(it, Vector3.new(0, 3, 80))
		t.ok(math.abs(full - it.hull.left - Rules.PLATE - 1) < 1e-6, "open")
		s.run(7)
		t.ok(#s.hits > 8, #s.hits)
		-- Somebody under it when it comes down.
		local s2 = setup(Vector3.new(0, 3, 80))
		local it2 = s2.War.send("Dropgun", Vector3.new(0, 0, 200), 1, 1)
		s2.run(1)
		s2.root.Position = it2.at + Vector3.new(2, 3, 0)
		s2.run(1.1)
		t.eq(s2.hits[1], Rules.LAND_HARM)
	end)
	t.test("the Overseer shells who it sees, and stamps on who stands right under it", function()
		local s = setup(Vector3.new(0, 3, 70))
		local it = s.War.send("Overseer", Vector3.new(0, 0, 130), 1, 1)
		s.run(8)
		t.ok(it.model:GetAttribute("Shots") >= 3, it.model:GetAttribute("Shots"))
		t.ok(#s.hits >= 2, "standing still")
		t.ok(math.max(table.unpack(s.hits)) <= Rules.KINDS.Overseer.HARM)
		t.eq(Rules.shell(Rules.SHELL_WIDE + 0.1), 0)
		local s2 = setup(Vector3.new(0, 3, 92))
		local it2 = s2.War.send("Overseer", Vector3.new(0, 0, 100), 1, 1)
		s2.run(0.3)
		t.eq(it2.model:GetAttribute("Stomps"), 1)
		t.eq(#s2.hits, 0, "it lifts it first")
		s2.root.Position = Vector3.new(0, 3, 70) -- away in time
		s2.run(Rules.STOMP_WARN)
		t.eq(it2.model:GetAttribute("Struck"), 1)
		t.eq(#s2.hits, 0)
	end)
	t.test("the others are quicker while it stands, and lost for a moment when it falls", function()
		local s = setup(Vector3.new(0, 3, 60))
		local all = s.world.new("Folder", "WarModels")
		s.world.new("Model", "Dropgun").Parent = all
		all.Parent = s.world.services.ReplicatedStorage
		local other = s.War.send("Tracker", Vector3.new(20, 0, 120), 1, 1)
		s.run(0.1)
		t.ok(not other.state.isLed)
		local it = s.War.send("Overseer", Vector3.new(0, 0, 140), 5, 1)
		s.run(0.1)
		t.ok(other.state.isLed and not it.state.isLed)
		local a, b = Rules.new("Tracker"), Rules.new("Tracker")
		b.isLed = true
		Rules.go(a, "Warn") Rules.go(b, "Warn")
		Rules.step(a, 0.5, true) Rules.step(b, 0.5, true)
		t.eq(a.left, b.left, "as long a warning")
		Rules.go(a, "Rest") Rules.go(b, "Rest")
		Rules.step(a, 0.5, true) Rules.step(b, 0.5, true)
		t.ok(b.left < a.left)
		-- Half of it gone: it has more of them sent, once.
		s.hit(it, Vector3.new(0, 3, 60), it.hull.most * 0.55)
		s.run(1)
		t.eq(#s.War.list, 2 + Rules.calls(5))
		s.run(3)
		t.eq(#s.War.list, 2 + Rules.calls(5))
		s.hit(it, Vector3.new(0, 3, 60), it.hull.most)
		t.ok(it.isGone)
		t.eq(other.state.phase, "Rest")
		t.ok(other.state.left > 2.5)
		s.run(0.1)
		t.ok(not other.state.isLed)
	end)
	t.test("shot to pieces it is down, and nothing is left when they are cleared", function()
		local s = setup(Vector3.new(0, 3, 60))
		local it = s.War.send("Tracker", Vector3.new(0, 0, 100), 3, 1)
		for _ = 1, Rules.hits("Tracker", 3, 1) - 1 do s.hit(it, Vector3.new(0, 3, 60)) end
		t.ok(not it.isGone)
		s.hit(it, Vector3.new(0, 3, 60))
		t.ok(it.isGone)
		t.eq(it.model:GetAttribute("Mode"), "Down")
		t.eq(#s.War.list, 0)
		s.War.send("Longshot", Vector3.new(0, 0, 100), 1, 1)
		s.War.clear()
		t.eq(#s.War.list, 0)
		t.eq(next(s.shots), nil)
	end)
end
