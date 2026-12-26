--!nocheck
-- Which lights are out because nobody can see them (shared/LightRooms.luau), and that they
-- come back as they were (client/LightRooms.luau).

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3 = roblox.Vector3

return function(t)
	local L = Pretend.new(".").load("src/shared/LightRooms")
	local HALL, BELOW, ROOF, YARD = Vector3.new(0, 6, 10), Vector3.new(0, -16, 0), Vector3.new(31, 32, 20), Vector3.new(10, 6, 70)

	local function seen(at, eye, reach)
		return L.isSeen(L.of(at), at, reach or 20, eye)
	end

	t.test("a room always has its own lights, and the hall none of those below or above", function()
		for _, at in { HALL, BELOW, ROOF, YARD, Vector3.new(60, 6, -14), Vector3.new(50, -10, 5), Vector3.new(-20, -6, -40) } do
			t.ok(seen(at, at), tostring(at))
		end
		t.ok(not seen(BELOW, HALL))
		t.ok(not seen(ROOF, HALL))
		t.ok(not seen(BELOW, YARD))
		t.ok(not seen(HALL, Vector3.new(-400, 6, 200)))
	end)

	t.test("they are on before anybody can look in", function()
		t.ok(seen(HALL, YARD), "through the garage")
		t.ok(seen(YARD, Vector3.new(0, 6, 20)), "and out of it")
		t.ok(seen(Vector3.new(44, -3, 4), Vector3.new(36, 6, 5), 34), "at the stairs")
		t.ok(seen(Vector3.new(30, -4, 14), Vector3.new(24, 6, 24)), "down the pole")
		t.ok(seen(Vector3.new(30, -4, 14), Vector3.new(0, -14, 8)), "one room into the next")
		t.ok(not seen(Vector3.new(30, -4, 14), Vector3.new(-25, -14, -15)), "but not two")
		t.ok(seen(HALL, Vector3.new(50, -6, 5)), "on the way up")
		t.ok(seen(Vector3.new(60, 13, -14), Vector3.new(35, 6, -14)), "the server room")
		t.ok(seen(YARD, ROOF), "from the control room")
	end)

	t.test("one that is put out keeps its reach, also a new one", function()
		local world = Pretend.new(".")
		local room = world.new("Model", "CommandRoom")
		local lamp = world.new("Part", "Lamp")
		lamp.Anchored = true
		lamp.Position = BELOW
		local light = world.new("PointLight", "Light")
		light.Range = 21
		light.Brightness = 1
		light.Enabled = true
		light.Parent = lamp
		lamp.Parent = room
		room.Parent = world.services.Workspace
		world.services.Workspace.CurrentCamera = nil
		local C = world.load("src/client/LightRooms")
		C.start()
		C.look(HALL)
		t.eq(light.Range, 0)
		t.eq(light.Enabled, true)
		light.Range = 30
		C.look(HALL)
		t.eq(light.Range, 0)
		C.look(BELOW)
		t.eq(light.Range, 30)
		-- Turned down to nothing it is out, and comes back with its brightness.
		light.Brightness = 0
		C.look(BELOW)
		t.eq(light.Range, 0)
		light.Brightness = 0.5
		C.look(BELOW)
		t.eq(light.Range, 30)
	end)
end
