--!nocheck
-- The legendary guns that are a model of their own (shared/LegendaryGuns.luau): each fits the
-- meshes of assets/<name>/parts.json, comes into the hand with its skin and goes again with it,
-- and its pieces, its magazine and the left hand are where they should be.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("./support/roblox")
local Vector3, CFrame, Color3 = roblox.Vector3, roblox.CFrame, roblox.Color3

local NAMES = { "Vesper", "Halberd", "Breakwater" }
local KIND = { Vesper = "Sidearm", Halberd = "Rifle", Breakwater = "Shotgun" }
-- Everything with a file of its own: those three, and the plain guns by their kinds.
local HEARD = { "Vesper", "Halberd", "Breakwater", "Sidearm", "Rifle", "Shotgun" }
local function kindOf(name)
	return KIND[name] or name
end

local function parts(name)
	return serde.decode("json", fs.readFile(`assets/{string.lower(name)}/parts.json`)).props[name]
end

-- A world with these uploaded, and with these in the cases.
local function setup(uploaded, picked)
	local world = Pretend.new(".")
	local folder = world.new("Folder", "Props")
	for _, name in uploaded or NAMES do
		for id, info in parts(name).meshes do
			local mesh = world.new("MeshPart", id)
			mesh.Size, mesh.CFrame = Vector3.new(table.unpack(info.size)), CFrame.new(table.unpack(info.center))
			mesh.Transparency, mesh.Color = info.transparency or 0, Color3.new(1, 1, 1)
			if not info.plain then
				world.new("SurfaceAppearance").Parent = mesh
			end
			mesh.Parent = folder
		end
	end
	world.files["src/server/Models/Props"] = folder
	-- The flags are read as Skins is loaded, so this is what setting them does.
	local Skins = world.load("src/shared/Skins")
	return world, Skins, picked
end

-- Skins.luau with these flags on, and the others off.
local function skins(picked)
	local world = Pretend.new(".")
	local source = fs.readFile("src/shared/Skins.luau")
	for _, name in NAMES do
		source = string.gsub(source, name .. " = true", name .. " = false")
	end
	for _, name in picked do
		source = string.gsub(source, name .. " = false", name .. " = true")
	end
	local luau = require("@lune/luau")
	local Shared = { Parent = {} }
	return luau.load(source, { debugName = "Skins", environment = {
		script = { Parent = { EpicSkins = "EpicSkins", MoreSkins = "MoreSkins", Salvage = "Salvage" } },
		require = function(name)
			return world.load("src/shared/" .. name)
		end,
		Color3 = Color3, Shared = Shared,
	} })(), world
end

-- One player, who has hands, with these on.
local function play(name, uploaded)
	local world, Skins = setup(uploaded)
	local real = Skins.get
	local _, designs = nil, skins(NAMES)
	Skins.get = function(id)
		return real(id) or designs.get(id)
	end
	local player = world.addPlayer("P1", 1)
	world.localPlayer = player
	for _, limb in { "RightHand", "LeftHand", "RightUpperArm", "RightLowerArm", "LeftUpperArm", "LeftLowerArm", "LowerTorso", "UpperTorso" } do
		local part = world.new("Part", limb)
		part.Size = Vector3.new(0.9, if string.find(limb, "Hand") then 0.3 else 1.2, 0.9)
		part.CFrame = CFrame.new(0, 3, 0)
		part.Parent = player.Character
	end
	player.Character.HumanoidRootPart.CFrame = CFrame.new(0, 3, 0)
	if name then
		player:SetAttribute("Skin" .. KIND[name], name)
	end
	local Items = world.load("src/server/Items")
	Items.build()
	local s = { world = world, player = player, Items = Items, Guns = world.load("src/shared/LegendaryGuns"), Pose = world.load("src/shared/GunPose") }
	function s.give(kind)
		Items.spawn(kind, CFrame.new(1, 0, 0))
		for _, model in world.services.Workspace.Items:GetChildren() do
			if model.Name == kind then
				s.lying = model
				world.run(0.5)
				model.PrimaryPart.ProximityPrompt.Triggered:Fire(player)
			end
		end
	end
	function s.gun(kind)
		for _, model in player.Character:GetChildren() do
			if model:GetAttribute("Gun") == kind then
				return model
			end
		end
		return nil
	end
	return s
end

local function part(model, name)
	for _, item in model:GetDescendants() do
		if item.Name == name and item.ClassName == "MeshPart" then
			return item
		end
	end
	return nil
end

return function(t)
	t.test("none can be won before its model is uploaded, and then it is a legendary with the boost", function()
		local plain = Pretend.new(".").load("src/shared/Skins")
		local none, all = skins({}), skins(NAMES)
		t.eq(#all.LIST, #none.LIST + 3)
		for _, name in NAMES do
			t.eq(none.get(name), nil)
			local skin = all.get(name)
			t.eq(skin.rarity, "Legendary")
			t.eq(skin.boost, all.BOOST)
			t.eq(skin.slot, KIND[name])
			t.eq(skin.model, name)
			t.eq(plain.MODELS_IN[name] and "in" or "out", if plain.get(name) then "in" else "out")
		end
		t.eq(#skins({ "Vesper" }).LIST, #none.LIST + 1, "one at a time")
	end)

	t.test("the numbers fit the meshes", function()
		local Guns = Pretend.new(".").load("src/shared/LegendaryGuns")
		for _, name in NAMES do
			local look, prop = Guns.LOOKS[name], parts(name)
			t.eq(look.kind, KIND[name])
			t.ok(prop.triangles < 15000, `{name}: {prop.triangles} triangles`)
			local front, top, back, right = 0, 0, 0, 0
			for id, info in prop.meshes do
				t.ok(info.triangles < 10000, id)
				front = math.min(front, info.center[3] - info.size[3] / 2)
				back = math.max(back, info.center[3] + info.size[3] / 2)
				top = math.max(top, info.center[2] + info.size[2] / 2)
				right = math.max(right, info.center[1] + info.size[1] / 2)
			end
			t.ok(math.abs(look.gun.tip.Z - front) < 0.06, `{name}: the flash is at {look.gun.tip.Z}, the barrel ends at {front}`)
			t.ok(look.gun.sight < top + 0.02 and look.gun.sight > top - 0.12, `{name}: sights at {look.gun.sight}, top at {top}`)
			t.ok(math.abs(look.gun.port.X - right) < 0.06, `{name}: port at {look.gun.port.X}, side at {right}`)
			for piece in look.runs do
				t.ok(piece == "Counter" or prop.meshes[`{name}_{piece}`], `{name} has no {piece}`)
			end
			t.ok((look.magazine == nil) ~= (look.shells == nil), name)
			if look.magazine then
				local info = prop.meshes[`{name}_Magazine`]
				local foot = info.center[2] - info.size[2] / 2
				t.ok(math.abs(look.magazine.at.Y - foot) < 0.14, `{name}: the hand is at {look.magazine.at.Y}, the foot at {foot}`)
				t.ok(-look.magazine.out.Y > info.size[2], "it comes all the way out")
			end
			-- Under the line of the sights, and behind the gun's own front.
			local counter = look.counter
			t.ok(counter.at.Position.Y + counter.size.Y / 2 < look.gun.sight - 0.02, `{name}: the number is in the way`)
			t.ok(counter.at.Position.Z < back + 0.02)
		end
	end)

	t.test("the skin brings its model, and without it the plain gun is back", function()
		for _, name in NAMES do
			local kind = KIND[name]
			local s = play(name)
			if not s.Items.has(s.player, kind) then
				s.give(kind)
				t.eq(s.lying:GetAttribute("Look"), nil, "on the floor it is anybody's")
			end
			local gun = s.gun(kind)
			t.eq(gun:GetAttribute("Look"), name)
			t.ok(part(gun, "Body"), name)
			local counter = gun:FindFirstChild("Counter")
			t.ok(counter, name)
			t.eq(counter.Size, s.Guns.LOOKS[name].counter.size)
			s.player:SetAttribute("Skin" .. kind, nil)
			gun = s.gun(kind)
			t.eq(gun:GetAttribute("Look"), nil)
			t.eq(part(gun, "Magazine") or part(gun, "Pump"), nil, name)
			s.player:SetAttribute("Skin" .. kind, name)
			t.eq(s.gun(kind):GetAttribute("Look"), name)
			local same = s.gun(kind)
			s.player:SetAttribute("SkinPacker", "PackerTan")
			t.eq(s.gun(kind), same, "a vehicle's paint is no reason to make it again")
		end
	end)

	t.test("not uploaded: the plain gun, whatever the skin says", function()
		local s = play("Vesper", { "Halberd" })
		s.give("Sidearm")
		local gun = s.gun("Sidearm")
		t.ok(gun)
		t.eq(gun:GetAttribute("Look"), nil)
		t.eq(s.Guns.gun(gun, "Sidearm"), s.world.load("src/shared/ItemKinds").Kinds.Sidearm.gun)
	end)

	t.test("a shot: the bolt back and home, the barrel home even when it is empty", function()
		local s = play("Halberd")
		local look = s.Guns.LOOKS.Halberd
		local function at(since, isEmpty)
			local reload = if isEmpty then 0.5 else 1
			return s.Guns.pose(look, s.Pose.slide("Rifle", since, isEmpty, reload), since, isEmpty, reload)
		end
		t.ok(at(0.025, false).at.Carrier.Z > 0.18)
		t.ok(at(0.025, false).at.Barrel.Z > 0.08)
		t.ok(at(1, false).at.Carrier.Z < 1e-6)
		t.ok(at(1, true).at.Carrier.Z > 0.18, "it stays open")
		t.ok(at(1, true).at.Barrel.Z < 1e-6, "the barrel does not")
		t.ok(at(1, false).stamp ~= at(1, true).stamp)
	end)

	t.test("loading: the magazine goes with the hand, out and in again, and nothing jumps", function()
		local s = play("Vesper")
		local Gunplay = s.world.load("src/shared/Gunplay")
		for _, name in NAMES do
			local look = s.Guns.LOOKS[name]
			for _, isEmpty in { false, true } do
				local long = if isEmpty then Gunplay.GUNS[look.kind].emptyReload else Gunplay.GUNS[look.kind].reload
				local last, far, steps = nil, 0, math.floor(long * 60)
				for step = 0, steps do
					local reload = step / steps
					local hand = s.Guns.support(look, 0, isEmpty, reload)
					local pose = s.Guns.pose(look, 0, 5, isEmpty, reload)
					if last then
						t.ok((hand - last).Magnitude < 0.28, `{name}: the hand jumps {(hand - last).Magnitude} at {reload}`)
					end
					last = hand
					if look.magazine then
						local out = pose.at.Magazine.Magnitude
						far = math.max(far, out)
						if out > 0.01 then
							t.ok((hand - look.magazine.at - pose.at.Magazine).Magnitude < 1e-4, `{name}: it floats`)
						end
						if reload * long > 0.73 then
							t.ok(out < 1e-4, `{name}: still out when the sound of it going in is over`)
						end
					end
				end
				t.ok((last - look.gun.support).Magnitude < 1e-4, `{name}: the hand ends {last}`)
				t.ok(not look.magazine or far > 0.9, name)
			end
		end
	end)

	t.test("before the eyes: its own sights in the middle, its pieces run, two arms hold it", function()
		for _, name in NAMES do
			local kind = KIND[name]
			local s = play(name)
			if not s.Items.has(s.player, kind) then
				s.give(kind)
			end
			local camera = s.world.new("Camera", "Camera")
			camera.CFrame = CFrame.lookAt(Vector3.new(4, 6, 9), Vector3.new(20, 9, -30))
			rawget(s.world.services.Workspace, "_").props.CurrentCamera = camera
			local View = s.world.load("src/client/GunView")
			-- The pretend hand is at the world's middle: that is where the gun is measured from.
			local gun = s.gun(kind)
			View.show(gun, s.player.Character)
			t.ok(View.isShown(), name)
			local view = camera:FindFirstChild("GunView")
			local state = { aim = 1, since = 5, draw = 1, run = 0, step = 0, phase = 0, swayX = 0, swayY = 0, reload = 1 }
			View.step(camera, kind, state, false)
			local look = s.Guns.LOOKS[name]
			local tip = camera.CFrame:PointToObjectSpace(View.tip())
			t.ok(math.abs(tip.X) < 1e-4 and math.abs(tip.Y - (look.gun.tip.Y - look.gun.sight)) < 1e-4, `{name}: {tip}`)
			local function find(what)
				for _, item in view:GetChildren() do
					if item.Name == what and item.ClassName == (if what == "Counter" then "Part" else "MeshPart") then
						return item
					end
				end
				return nil
			end
			for piece, run in look.runs do
				state.since = 5
				View.step(camera, kind, state, false)
				local rest = find(piece).CFrame.Position
				state.since = if kind == "Shotgun" then 0.36 else 0.025
				View.step(camera, kind, state, false)
				state.since = 5
				local kicked = camera.CFrame:VectorToObjectSpace(find(piece).CFrame.Position - rest)
				local body = find("Body")
				t.ok(kicked.Z > run.back * 0.9, `{name} {piece}: {kicked}`)
				t.ok(body)
			end
			-- From the hip it is where its own shape asks for.
			state.aim = 0
			View.step(camera, kind, state, false)
			local from = camera.CFrame:PointToObjectSpace(View.tip())
			t.ok((from - look.hip * look.gun.tip).Magnitude < 1e-3, `{name}: {from}`)
			t.ok(View.counter(), name)
		end
	end)

	t.test("on a body the same pieces run, by their own joints", function()
		for _, name in NAMES do
			local kind = KIND[name]
			local s = play(name)
			if not s.Items.has(s.player, kind) then
				s.give(kind)
			end
			s.world.services.Lighting = s.world.new("Lighting", "Lighting")
			s.world.stubs["src/client/Foley"] = { at = function() end }
			s.world.stubs["src/client/Cinema"] = { shake = function() end, kick = function() end, flash = function() end }
			local Fx = s.world.load("src/client/GunFx")
			local gun, look = s.gun(kind), s.Guns.LOOKS[name]
			local joints, before = {}, {}
			for piece in look.runs do
				local p = if piece == "Counter" then gun:FindFirstChild("Counter") else part(gun, piece)
				joints[piece] = p:FindFirstChildOfClass("Weld")
				before[piece] = joints[piece].C0
			end
			Fx.slide(gun, kind, 1, s.Guns.pose(look, 1, 0.025, false, 1))
			for piece, run in look.runs do
				local moved = (joints[piece].C0.Position - before[piece].Position).Magnitude
				-- The pump does not go with the kick, but the barrel of a rifle does.
				t.ok(math.abs(moved - run.back) < 1e-4, `{name} {piece}: {moved}`)
			end
			Fx.slide(gun, kind, 0, s.Guns.pose(look, 0, 5, false, 1))
			for piece in look.runs do
				t.ok((joints[piece].C0.Position - before[piece].Position).Magnitude < 1e-4, piece)
			end
		end
	end)

	t.test("until the files are up: all measured, heard, each its own, and the handling only of its own gun", function()
		local world = Pretend.new(".")
		local Levels, Shots = world.load("src/shared/SoundLevels"), world.load("src/client/LegendaryShots")
		local sounds, seen = {}, {}
		Shots.add(sounds)
		for name, entry in sounds do
			for _, id in entry.ids do
				t.ok(Levels.LEVELS[id], `{name}: {id} was never measured`)
				local peak = Levels.LEVELS[id].peak * Levels.volume(entry.volume, entry.ids, id)
				t.ok(peak >= 0.045 and peak <= 1.05, `{name}: {peak}`)
			end
			local key = `{entry.ids[1]} {entry.speed}`
			t.ok(not seen[key], `{name} sounds like {seen[key]}`)
			seen[key] = name
		end
		for _, name in NAMES do
			local list = skins(NAMES).get(name).sounds
			local first = sounds[list[1].name]
			for index, sound in list do
				t.ok(sounds[sound.name], sound.name)
				local entry = sounds[sound.name]
				if index > 1 then
					t.ok(Levels.LEVELS[first.ids[1]].peak * first.volume > 1.8 * Levels.LEVELS[entry.ids[1]].peak * entry.volume, sound.name)
				end
			end
		end
		t.eq(Shots.of("MagOut", "Vesper"), "VesperMagOut")
		t.eq(Shots.of("MagOut", "Breakwater"), "MagOut", "it has no magazine")
		t.eq(Shots.of("Pump", "Breakwater"), "BreakwaterPump")
		t.eq(Shots.of("Pump", nil), "Pump")
		t.eq(Shots.of("Bolt", "Vesper"), "Bolt", "only what the game asks for by name")
	end)

	-- A world where the files have been uploaded.
	local function heard(roof)
		local world = Pretend.new(".")
		local player = world.addPlayer("P1", 1)
		world.localPlayer = player
		world.new("Camera", "Camera").Parent = world.services.Workspace
		local camera = world.services.Workspace:FindFirstChild("Camera")
		camera.CFrame = CFrame.new(0, 5, 0)
		rawget(world.services.Workspace, "_").props.CurrentCamera = camera
		rawset(world.services.Workspace, "Raycast", function(_, _, way)
			return if roof and way.Y > 12 then { Distance = 12 } else nil
		end)
		local Shots, Cuts = world.load("src/client/LegendaryShots"), world.load("src/shared/LegendaryCuts")
		local s = { world = world, player = player, Shots = Shots, Cuts = Cuts }
		for index, name in HEARD do
			Shots.FILES[name] = 100 + index
		end
		for _, name in NAMES do
			player:SetAttribute("Skin" .. kindOf(name), name)
		end
		local Skins, designs = world.load("src/shared/Skins"), skins(NAMES)
		local real = Skins.get
		Skins.get = function(id)
			return real(id) or designs.get(id)
		end
		Shots.start(player)
		world.run(2)
		-- What is playing now, by the piece it is.
		function s.pieces(name)
			local list, count = {}, 0
			for _, p in world.services.SoundService.LegendarySounds:GetChildren() do
				if p.IsPlaying and p.Asset == "rbxassetid://" .. tostring(Shots.FILES[name]) then
					for piece, cut in Cuts[name] do
						if math.abs(p.PlaybackRegion.Min - cut[1]) < 1e-4 then
							t.ok(math.abs(p.TimePosition - cut[1]) < 1e-3 and math.abs(p.PlaybackRegion.Max - cut[2]) < 1e-3, piece)
							list[piece] = p
							count += 1
						end
					end
				end
			end
			return list, count
		end
		function s.quiet()
			for _, p in world.services.SoundService.LegendarySounds:GetChildren() do
				p:Stop()
			end
		end
		return s
	end

	t.test("their own files: every piece is in its file, and at its level", function()
		local Cuts = Pretend.new(".").load("src/shared/LegendaryCuts")
		for _, name in HEARD do
			local file = fs.readFile(`audio/{if KIND[name] then "legend" else "gun"}_{string.lower(name)}.wav`)
			local long = (#file - 44) / (48000 * 4)
			local pieces = {}
			for piece, cut in Cuts[name] do
				t.ok(cut[2] > cut[1] and cut[2] <= long, `{name} {piece}`)
				t.ok(cut[3] <= 0.97 and cut[3] >= 0.06, `{name} {piece}: {cut[3]}`)
				table.insert(pieces, { piece = piece, from = cut[1], to = cut[2] })
			end
			table.sort(pieces, function(a, b)
				return a.from < b.from
			end)
			for index = 2, #pieces do
				t.ok(pieces[index].from >= pieces[index - 1].to + 0.1, `{name}: {pieces[index].piece} is too near the one before`)
			end
		end
	end)

	t.test("their own files: next to the plain guns, neither quieter nor much louder", function()
		local world = Pretend.new(".")
		local Levels, Cuts = world.load("src/shared/SoundLevels"), world.load("src/shared/LegendaryCuts")
		local sounds, Level = world.load("src/client/GunSound").SOUNDS, world.load("src/client/LegendaryShots").LEVEL
		local function plain(name)
			local id = sounds[name].ids[1]
			return Levels.LEVELS[id].peak * Levels.volume(sounds[name].volume, sounds[name].ids, id)
		end
		local SAME = { Rack = "Rack", MagOut = "MagOut", MagIn = "MagIn", PumpBack = "Pump", PumpHome = "Pump", Dry = "Click" }
		for _, name in HEARD do
			for piece, cut in Cuts[name] do
				local shot = string.find(piece, "^Shot") or piece == "Last"
				if shot or SAME[piece] then
					local db = 20 * math.log10(cut[3] * (if shot then Level[name] else Level.Hand) / plain(if shot then kindOf(name) else SAME[piece]))
					t.ok(db > -3 and db < 4, `{name} {piece}: {db} dB`)
				end
			end
		end
	end)

	t.test("their own files: the right piece for everything the game asks for", function()
		local s = heard(false)
		local asks = {
			{ "Vesper", "Rack", 0.7, nil, "Draw" }, { "Vesper", "Rack", nil, nil, "Rack" }, { "Vesper", "MagOut", nil, nil, "MagOut" },
			{ "Halberd", "MagIn", nil, nil, "MagIn" }, { "Halberd", "Click", nil, nil, "Dry" }, { "Breakwater", "Pump", nil, 0.94, "PumpBack" },
			{ "Breakwater", "Pump", nil, 1.1, "PumpHome" }, { "Breakwater", "Shell", nil, 1.12, "ShellFull" }, { "Breakwater", "Rack", nil, nil, "PumpHome" },
			{ "Breakwater", "Rack", 0.7, nil, "Draw" }, { "Sidearm", "MagOut", nil, nil, "MagOut" }, { "Rifle", "Rack", 0.7, nil, "Draw" },
			{ "Shotgun", "Pump", nil, 0.94, "PumpBack" }, { "Shotgun", "Shell", nil, 1.12, "ShellFull" }, { "Rifle", "Click", nil, nil, "Dry" },
		}
		for _, ask in asks do
			s.quiet()
			t.ok(s.Shots.play(ask[1], ask[2], ask[3], ask[4]), ask[2])
			local list, count = s.pieces(ask[1])
			t.ok(list[ask[5]] and count == 1, `{ask[1]} {ask[2]}: not {ask[5]}`)
		end
		s.quiet()
		t.ok(s.Shots.play("Breakwater", "Shell"))
		local shells = s.pieces("Breakwater")
		t.ok(shells.Shell1 or shells.Shell2 or shells.Shell3)
		-- The last round has its own, and a sound that is nobody's goes the usual way.
		s.quiet()
		t.ok(s.Shots.play("Halberd", "Rifle", nil, nil, true))
		t.ok(s.pieces("Halberd").Last and s.pieces("Halberd").Outside)
		t.eq(s.Shots.play("Halberd", "Mark"), false)
		t.eq(s.Shots.play(nil, "Rifle"), false)
	end)

	t.test("their own files: never the same shot twice running, and a room round it when there is one", function()
		for _, roof in { false, true } do
			local s = heard(roof)
			for _, name in HEARD do
				local last
				for _ = 1, 30 do
					s.quiet()
					t.ok(s.Shots.play(name, kindOf(name)))
					local now
					for piece in s.pieces(name) do
						now = string.match(piece, "^Shot%d$") or now
					end
					t.ok(now and now ~= last, `{name}: {last} and then {now}`)
					last = now
					s.world.run(1)
				end
				t.ok(s.Shots.play(name, kindOf(name)))
				local list = s.pieces(name)
				-- A pistol keeps the ring it has outdoors: in a room nothing was left but a click.
				local isRoom = roof and kindOf(name) ~= "Sidearm"
				t.ok((list.Inside ~= nil) == isRoom and (list.Outside ~= nil) == not isRoom, name)
			end
		end
	end)

	t.test("their own files: full auto starts no more at once than it may, and the old echo goes", function()
		local s = heard(false)
		for _, name in { "Vesper", "Halberd", "Sidearm", "Rifle" } do
			local function echoes()
				local count, all = 0, 0
				for _, p in s.world.services.SoundService.LegendarySounds:GetChildren() do
					if p.Asset == "rbxassetid://" .. tostring(s.Shots.FILES[name]) then
						all += 1
						if p.IsPlaying and math.abs(p.PlaybackRegion.Min - s.Cuts[name].Outside[1]) < 1e-4 then
							count += 1
						end
					end
				end
				return count, all
			end
			local most = 0
			for _ = 1, 40 do
				s.Shots.play(name, kindOf(name))
				most = math.max(most, (echoes()))
				s.world.run(0.1, 1 / 60)
			end
			t.eq(most, 2, "the new one and the one that is going")
			s.world.run(0.3, 1 / 60)
			local left, all = echoes()
			t.eq(left, 1, "and then the last one alone")
			t.eq(all, 11, "four shots, two echoes, three for the hands, two of other people's")
		end
	end)

	t.test("what the game asks for goes to the file of the gun in the hand, and only that", function()
		local s = heard(false)
		local old = {}
		s.world.stubs["src/client/GunSound"] = {
			SOUNDS = {},
			play = function(name)
				table.insert(old, name)
			end,
		}
		local GunSound = s.world.stubs["src/client/GunSound"]
		s.world.services.Players.LocalPlayer = s.player
		s.world.load("src/client/Rewards")
		local function ask(name, share, speed)
			s.quiet()
			table.clear(old)
			GunSound.play(name, share, speed)
			for _, look in HEARD do
				for piece in s.pieces(look) do
					if piece ~= "Outside" then
						return `{look} {string.gsub(piece, "%d", "")}`
					end
				end
			end
			return table.concat(old, " ")
		end
		for _, name in NAMES do
			local kind = KIND[name]
			s.player:SetAttribute("InHand", kind)
			t.eq(ask(kind), `{name} Shot`)
			t.eq(ask("Click"), `{name} Dry`)
			s.player:SetAttribute("Skin" .. kind, nil)
			t.eq(ask(kind), `{kind} Shot`)
			t.eq(ask("Click"), `{kind} Dry`)
		end
		GunSound.isLast = true
		t.eq(ask("Shotgun"), "Shotgun Last")
		GunSound.isLast = false
		-- A paint with sounds of its own puts them over the gun's own shot, never in its place.
		s.player:SetAttribute("SkinRifle", "Nightjar")
		s.player:SetAttribute("InHand", "Rifle")
		t.eq(ask("Rifle"), "Rifle Shot")
		t.eq(table.concat(old, " "), "NightjarArc")
		t.eq(ask("MagOut"), "Rifle MagOut")
		-- The kite's shot is not a gun's, and nothing is in the hand there.
		s.player:SetAttribute("InHand", nil)
		t.eq(ask("Sidearm", 0.8, 0.82), "Sidearm")
		t.eq(ask("MagIn"), "MagIn")
		-- Samuel: the answer to a hit stays, whichever of the six it is, and leaves the shot alone.
		for _, name in HEARD do
			local kind = kindOf(name)
			s.player:SetAttribute("InHand", kind)
			s.player:SetAttribute("Skin" .. kind, if KIND[name] then name else nil)
			for _, answer in { "Hit", "Weak", "Down", "SomethingNewer" } do
				t.eq(ask(answer), answer, name)
			end
			t.eq(ask(kind), `{name} Shot`)
			GunSound.play("Hit", 1, 1.2)
			GunSound.play("Weak")
			local list = s.pieces(name)
			t.ok(list.Shot1 or list.Shot2 or list.Shot3 or list.Shot4, `{name}: the hit cut its shot off`)
			t.eq(table.concat(old, " "), "Hit Weak")
		end
		local plain, foley = s.world.load("src/client/Foley").SOUNDS, fs.readFile("src/client/LegendaryShots.luau")
		for _, name in { "GuardMiss", "BulletStone", "BulletMetal", "NearMiss" } do
			t.ok(plain[name] and not string.find(foley, name), name)
		end
	end)

	t.test("not uploaded: nothing is loaded and everything goes the old way", function()
		local world = Pretend.new(".")
		local player = world.addPlayer("P1", 1)
		world.localPlayer = player
		local Shots = world.load("src/client/LegendaryShots")
		for _, name in HEARD do
			if Shots.FILES[name] == 0 then
				t.eq(Shots.play(name, kindOf(name)), false)
				t.eq(Shots.play(name, "MagOut"), false)
				t.eq(Shots.at(name, Vector3.new(0, 0, 0)), false)
			end
		end
		t.eq(world.services.SoundService:FindFirstChild("LegendarySounds"), nil)
	end)
end
