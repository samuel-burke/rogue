--!nocheck
-- The missile field (server/SiloField.luau) stands where nothing else is, and what is
-- seen and heard of it (client/SiloFx.luau) follows the round's `Silo` attribute.

local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3 = roblox.Vector3

-- With the models from Blender (assets/silo), or the parts that stand there without.
local isModelled = false
local function newField()
	local world = Pretend.new(".")
	if isModelled then
		world.useModels("Props")
	end
	world.services.Workspace:SetAttribute("WideMap", true)
	local field = world.load("src/server/SiloField").build()
	return world, field
end

-- With the screens of one player, who stands at the garage.
local function newFx(value)
	local world, field = newField()
	local seen = { shake = 0, foley = {}, flash = 0, alarm = 0 }
	world.stubs["src/client/Cinema"] = {
		shake = function(amount)
			seen.shake += amount
		end,
		kick = function() end,
		flash = function()
			seen.flash += 1
		end,
	}
	world.stubs["src/client/Foley"] = { at = function(name)
		table.insert(seen.foley, name)
		return true
	end }
	world.stubs["src/client/Loads"] = { set = function(p, asset)
		p.Asset = asset
	end }
	world.stubs["src/client/Mix"] = { hold = function()
		seen.alarm += 1
	end }
	world.stubs["src/client/SoundSwap"] = {
		asset = function(id)
			return `rbxassetid://{id}`
		end,
		waitReady = function()
			return true
		end,
	}
	local camera = world.new("Camera", "Camera")
	camera.CFrame = roblox.CFrame.new(0, 6, 40)
	world.services.Workspace.CurrentCamera = camera
	local beats = 0
	local beat = world.services.RunService.Heartbeat
	local connect = beat.Connect
	beat.Connect = function(self, fn)
		beats += 1
		local link = connect(self, fn)
		local drop = link.Disconnect
		link.Disconnect = function(...)
			beats -= 1
			drop(...)
		end
		return link
	end
	local round = world.new("Folder", "Round")
	round:SetAttribute("Silo", value or "")
	local Fx = world.load("src/client/SiloFx")
	Fx.start(round)
	local silo = field.Silo07
	return {
		world = world,
		field = field,
		silo = silo,
		seen = seen,
		Fx = Fx,
		set = function(stage, try, left)
			local item = { stage = stage, try = try or 0 }
			if left then
				item.launchAt = world.clock + left
			end
			round:SetAttribute("Silo", if stage == "" then "" else serde.encode("json", item))
		end,
		beats = function()
			return beats
		end,
		find = function(name)
			return field:FindFirstChild(name, true)
		end,
		leaf = function()
			return silo.LeafSouth.Slab.CFrame.Position.Z - silo.LeafNorth.Slab.CFrame.Position.Z
		end,
		nose = function(which)
			-- The body's middle is 24 under the tip.
			return (which or silo).Missile.DecorBody.CFrame.Position.Y + 24
		end,
	}
end

-- What is lit or smoking on the field, but for the two flood lamps.
local function countOn(field)
	local count = 0
	for _, item in field:GetDescendants() do
		local class = item.ClassName
		local isKind = class == "PointLight" or class == "SpotLight" or class == "Beam" or class == "ParticleEmitter"
		if isKind and item.Parent.Name ~= "DecorFloodLight" and item.Enabled then
			count += 1
		end
	end
	return count
end

local function all(t)
	t.test("the field is clear of all that is on the map", function()
		local world = newField()
		local Plan = world.load("src/shared/MapPlan")
		local Hide = world.load("src/shared/HidePlaces")
		local r = Plan.SILOS.area
		local function apart(o, margin, what)
			t.ok(o.x1 + margin <= r.x0 or o.x0 - margin >= r.x1 or o.z1 + margin <= r.z0 or o.z0 - margin >= r.z1, what)
		end
		local s = Plan.SITE
		t.ok(r.x0 > s.x0 and r.x1 < s.x1 and r.z0 > s.z0 and r.z1 < s.z1, "on the launch site's flat ground")
		for x = r.x0, r.x1, 2 do
			for z = r.z0, r.z1, 1 do
				t.ok(Plan.toRoad(x, z) >= 2.5, `a road at {x}, {z}`)
				t.ok(not Plan.isWater(x, z), "water")
				t.eq(Plan.height(x, z), 0, "a hill")
				t.ok(not Hide.isOn(x, z, 8), "a hiding place")
				t.ok(Plan.isBuilt(x, z, 1), "nothing grows here")
			end
		end
		for _, lane in Plan.runways() do
			apart(lane, 10, "a landing")
		end
		for _, h in Plan.HOUSES do
			local half = math.max(h.wide, h.deep) / 2
			apart({ x0 = h.x - half, x1 = h.x + half, z0 = h.z - half, z1 = h.z + half }, 10, "a house")
		end
		for _, eye in Plan.CAMERAS do
			apart({ x0 = eye.x, x1 = eye.x, z0 = eye.z, z1 = eye.z }, 20, "a film camera")
		end
		-- The three ramps of the launch site, and the big one's run from the road.
		apart({ x0 = 121, x1 = 139, z0 = 175, z1 = 400 }, 3, "the big ramp")
		apart({ x0 = -140, x1 = 20, z0 = 236, z1 = 254 }, 3, "the pair of ramps")
		-- Where they walk to and fight at the rocket, and where people walk to it.
		local far = math.sqrt(r.x0 ^ 2 + (340 - r.z1) ^ 2)
		t.ok(far > 100, `{far} from the rocket`)
		t.ok(r.x0 > 14, "the way from the garage to the rocket")
		for _, tree in Plan.trees() do
			apart({ x0 = tree.x, x1 = tree.x, z0 = tree.z, z1 = tree.z }, 5, "a tree")
		end
	end)

	t.test("nothing of it stands outside the fence, or in what was there before", function()
		local world, field = newField()
		local Plan = world.load("src/shared/MapPlan")
		local r = Plan.SILOS.area
		local parts = 0
		for _, p in field:GetDescendants() do
			if p:IsA("BasePart") then
				parts += 1
				local at = p.CFrame.Position
				t.ok(p.Anchored)
				t.ok(at.X > r.x0 - 1 and at.X < r.x1 + 1 and at.Z > r.z0 - 5 and at.Z < r.z1 + 1, `{p.Name} at {at}`)
				t.ok(p.Name ~= "DecorTrack" or at.Z - p.Size.Z / 2 > 185, "gravel on the road")
			end
		end
		t.ok(parts < 450, `{parts} parts`)
		world.useModels("Props")
		world.useModels("Rocket")
		world.load("src/server/LaunchSite").build()
		for _, p in world.services.Workspace.LaunchSite:GetDescendants() do
			if p:IsA("BasePart") and p.Name ~= "Ground" and p.Name ~= "Road" then
				local at, x, y, z = p.CFrame.Position, p.CFrame.RightVector * p.Size.X / 2, p.CFrame.UpVector * p.Size.Y / 2, p.CFrame.LookVector * p.Size.Z / 2
				local wide, deep = math.abs(x.X) + math.abs(y.X) + math.abs(z.X), math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)
				t.ok(at.X + wide < r.x0 or at.X - wide > r.x1 or at.Z + deep < r.z0 or at.Z - deep > r.z1, `{p.Name} at {at}`)
			end
		end
	end)

	t.test("nobody can fall into a tube, open or shut", function()
		local x = newFx()
		x.set("Open")
		x.world.run(9)
		for _, name in { "Silo07", "Silo08", "Silo09" } do
			local silo = x.field[name]
			local lid = silo.Lid
			t.ok(lid.CanCollide and lid.Transparency == 1)
			-- As wide as the tube, 6.8 to each side.
			t.ok(lid.Size.X / 2 > 6.8 and lid.Size.Z / 2 > 6.8)
			for _, p in silo.LeafNorth:GetDescendants() do
				t.ok(not p:IsA("BasePart") or not p.CanCollide, "a door that shoves somebody")
			end
		end
	end)

	t.test("shut: nothing runs, nothing glows, the missile is not seen", function()
		for _, value in { "", "not json", '{"stage":"Shut","try":0}' } do
			local x = newFx(value)
			x.world.run(3)
			t.eq(x.beats(), 0)
			t.eq(countOn(x.field), 0)
			t.eq(#x.seen.foley, 0)
			t.ok(x.nose() < x.silo.LeafNorth.Slab.CFrame.Position.Y - 0.7, "under the doors")
		end
	end)

	t.test("open: the doors take four seconds, then the nose comes up, and it wails once", function()
		local x = newFx()
		local shut, low = x.leaf(), x.nose()
		x.set("Open")
		x.world.run(2)
		local half = x.leaf()
		t.ok(half > shut + 5 and half < shut + 12, "on their way")
		t.eq(x.nose(), low)
		x.world.run(6)
		t.ok(math.abs(x.leaf() - shut - 16.8) < 0.01, "all the way")
		t.ok(math.abs(x.nose() - low - 11) < 0.01, "up")
		t.eq(table.concat(x.seen.foley, " "), "MotorDish Slam MotorDoor")
		t.eq(x.seen.alarm, 1, "one wail")
		t.ok(x.silo.Beacon.Material == roblox.Enum.Material.Neon)
		t.ok(countOn(x.field) > 0)
		x.world.run(20)
		t.eq(x.seen.alarm, 1, "and no more")
		t.ok(not x.find("SiloSiren").IsPlaying)
	end)

	t.test("the count: the board, the lamps round the clock, and a rumble that grows", function()
		local x = newFx()
		x.set("Open")
		x.world.run(8)
		x.set("Count", 1, 83)
		x.world.run(3.1)
		local rumble = x.find("SiloRumble")
		t.ok(rumble.IsPlaying)
		local early = rumble.Volume
		t.eq(x.field.CountBoard:FindFirstChildWhichIsA("TextLabel", true).Text, "1:20")
		local function lit()
			local count = 0
			for _, lamp in x.silo.Lamps:GetChildren() do
				count += if lamp.Material == roblox.Enum.Material.Neon then 1 else 0
			end
			return count
		end
		t.eq(lit(), 1)
		x.world.run(38)
		t.eq(lit(), 6)
		local calm = x.seen.shake
		t.ok(calm < 1, "no shaking yet")
		x.set("Count", 2, 42)
		x.world.run(40)
		t.eq(lit(), 12)
		t.ok(rumble.Volume > early * 4, `{early} to {rumble.Volume}`)
		t.ok(x.seen.shake > calm + 0.5, "the ground shakes")
		t.eq(x.seen.alarm, 2, "one more wail, at the start of the count")
	end)

	t.test("stopped: the steam dies, the nose sinks, the doors shut, and then nothing runs", function()
		local x = newFx()
		local shut, low = x.leaf(), x.nose()
		x.set("Open")
		x.world.run(8)
		x.set("Count", 1, 83)
		x.world.run(20)
		t.ok(x.beats() == 1)
		x.set("Shut")
		x.world.run(1)
		t.ok(x.find("Fire").Enabled, "the engines have caught, held down")
		t.ok(x.leaf() > shut + 16, "not at once")
		x.world.run(1)
		t.ok(not x.find("Fire").Enabled, "and they choke")
		local slams = 0
		x.world.run(8)
		for _, name in x.seen.foley do
			slams += if name == "Slam" then 1 else 0
		end
		t.ok(slams >= 3, "one after the other")
		t.ok(not x.find("Steam").Enabled)
		t.ok(math.abs(x.leaf() - shut) < 0.01 and math.abs(x.nose() - low) < 0.01)
		t.eq(x.seen.foley[#x.seen.foley], "Slam")
		t.eq(countOn(x.field), 0)
		t.eq(x.beats(), 0)
		t.ok(not x.find("SiloRumble").IsPlaying)
		-- And it can all happen again.
		x.set("Open")
		x.world.run(8)
		t.ok(math.abs(x.leaf() - shut - 16.8) < 0.01)
	end)

	t.test("gone: one after the other, out of sight in eight seconds, and then quiet", function()
		local x = newFx()
		local shut, low = x.leaf(), x.nose()
		x.set("Open")
		x.world.run(8)
		x.set("Count", 3, 5)
		x.world.run(5)
		x.set("Gone", 3)
		x.world.run(1.2)
		local first, second = x.nose(), x.nose(x.field.Silo08)
		t.ok(first > low + 12 and second < low + 11.01, "the second one waits")
		x.world.run(3.5)
		t.ok(x.nose() > 400, `{x.nose()}`)
		t.ok(x.nose(x.field.Silo08) > x.nose(x.field.Silo09))
		t.ok(x.seen.shake > 0.7)
		t.eq(x.seen.flash, 1)
		x.world.run(5)
		t.eq(countOn(x.field), 0)
		t.eq(x.beats(), 0)
		t.ok(not x.find("SiloRumble").IsPlaying)
		t.ok(x.nose() < 5 and x.leaf() > shut + 16, "empty tubes, open doors")
		-- The next game finds all three back.
		x.set("")
		x.world.run(0.1)
		t.ok(math.abs(x.leaf() - shut) < 0.01 and math.abs(x.nose() - low) < 0.01)
		x.set("Open")
		x.world.run(8)
		t.ok(math.abs(x.nose() - low - 11) < 0.01)
	end)

	t.test("who joins late finds it as it is", function()
		local open = newFx('{"stage":"Open","try":0}')
		open.world.run(0.1)
		t.ok(open.nose() > 11)
		t.eq(open.seen.alarm + #open.seen.foley, 0)
		local gone = newFx('{"stage":"Gone","try":3}')
		gone.world.run(0.1)
		t.ok(gone.nose() < 5)
		t.eq(gone.beats(), 0)
		t.eq(#gone.seen.foley + gone.seen.flash, 0)
	end)
end

return function(t)
	all(t)

	-- And all of it again with the models, once they are there (ROGUE_MODELS for a look
	-- at them before that: tools/make_models.py --pretend).
	local world = Pretend.new(".")
	world.useModels("Props")
	if not world.load("src/server/Props").has("SiloMouth") then
		return
	end
	all({
		ok = t.ok,
		eq = t.eq,
		test = function(name, run)
			t.test("with the models: " .. name, function()
				isModelled = true
				local isFine, why = pcall(run)
				isModelled = false
				if not isFine then
					error(why, 0)
				end
			end)
		end,
	})

	t.test("the models change nothing that one can bump into, and leave no part showing", function()
		local function solids()
			local list = {}
			local _, field = newField()
			for _, p in field:GetDescendants() do
				if p:IsA("BasePart") and p.CanCollide and p.Name ~= "DecorCabinet" then
					table.insert(list, `{p.Name} {p.Size} {p.CFrame.Position}`)
				end
			end
			table.sort(list)
			return list, field
		end
		local plain = solids()
		isModelled = true
		local dressed, field = solids()
		isModelled = false
		t.eq(#dressed, #plain)
		for index, what in plain do
			t.eq(dressed[index], what)
		end
		local seen = {}
		for _, p in field:GetDescendants() do
			if p:IsA("BasePart") and p.ClassName ~= "MeshPart" and p.Transparency < 1 then
				seen[p.Name] = true
			end
		end
		for name in seen do
			t.ok(table.find({ "Floor", "CountBoard", "DecorTrack", "DecorYard", "DecorFloodPost", "DecorFloodLight" }, name), name)
		end
		for _, name in { "07", "08", "09" } do
			local silo = field["Silo" .. name]
			local at = silo.Floor.CFrame.Position
			t.eq(silo.Beacon.ClassName, "MeshPart")
			t.eq(#silo.TubeRing:GetChildren(), 1)
			t.eq(#silo.Lamps:GetChildren(), 12)
			for _, lamp in silo.Lamps:GetChildren() do
				local away = lamp.CFrame.Position - at
				t.ok(math.abs(math.sqrt(away.X ^ 2 + away.Z ^ 2) - 12.4) < 0.1, "a lamp out of its can")
			end
			-- Each door on its own side, and shut they meet.
			local north, south = silo.LeafNorth.SiloDoorProp.Body, silo.LeafSouth.SiloDoorProp.Body
			local toNorth, toSouth = north.CFrame.Position - at, south.CFrame.Position - at
			t.ok((toNorth + toSouth).Magnitude < 2 * toNorth.Y + 0.01)
			t.ok(math.abs(toNorth.X + toSouth.X) < 0.01 and math.abs(toNorth.Z + toSouth.Z) < 0.01)
			-- The tip is under the doors.
			local nose = silo.Missile.SiloMissileProp.Nose
			local tip = nose.CFrame.Position.Y + nose.Size.Y / 2
			t.ok(math.abs(tip - (silo.Missile.DecorBody.CFrame.Position.Y + 24)) < 0.05, `{tip}`)
		end
	end)
end
