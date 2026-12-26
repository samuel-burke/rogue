--!nocheck
-- The real lights (src/client/Lights.luau) in a pretend Roblox: darker round after
-- round, a win still brings clean light, and the picture outside keeps its own.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local function setup()
	local world = Pretend.new(".")
	local happened = world.new("BindableEvent", "Happened")
	world.stubs["src/client/Moments"] = { start = function() end, Happened = happened.Event }
	world.stubs["src/client/Sounds"] = { play = function() end }
	world.stubs["src/client/Defeat"] = { DARK_AT = { 1.2, 2.1, 3 }, BACK_AT = 11 }
	local lighting = world.new("Lighting", "Lighting")
	lighting.ExposureCompensation = -0.25
	lighting.OutdoorAmbient = roblox.Color3.new(0.4, 0.5, 0.6)
	lighting.Ambient = roblox.Color3.new(0.19, 0.21, 0.235)
	world.services.Lighting = lighting
	world.new("ColorCorrectionEffect", "Grade").Parent = lighting

	local room = world.new("Model", "Room")
	local function folder(name, parent)
		local f = world.new("Folder", name)
		f.Parent = parent
		return f
	end
	local function lamp(name, parent, at)
		local p = world.new("Part", name)
		p.Position = at
		local light = world.new("PointLight", "Light")
		light.Brightness = 0
		light.Parent = p
		p.Parent = parent
		return p
	end
	local ceiling = folder("CeilingLights", room)
	local panels = {}
	for bank, z in { 21, 0, -21 } do
		local group = folder("Bank" .. bank, ceiling)
		panels[bank] = {}
		for index, x in { -26, 0, 26 } do
			panels[bank][index] = lamp("Panel", group, roblox.Vector3.new(x, 25, z))
		end
	end
	local strip = lamp("Strip", folder("FloorStrips", room), roblox.Vector3.new(-40, 0, 0))
	local stations = folder("Stations", room)
	for _, name in { "POWER", "WATER", "FOOD", "AVIATION", "SILOS" } do
		lamp("Lamp", folder(name, stations), roblox.Vector3.new(0, 3, 0))
	end
	local below = lamp("Glow", folder("Basement", room), roblox.Vector3.new(0, -4, 0))
	below.Light.Brightness = 1.5
	below:SetAttribute("RoomLamp", true)
	folder("Decor", room)
	folder("Roof", room)
	local camera = world.new("Camera", "Camera")
	camera.CFrame = roblox.CFrame.new(0, 5, 0)
	world.services.Workspace.CurrentCamera = camera

	local round = world.new("Folder", "Round")
	for name, value in { State = "Quiet", Outcome = "", Owned = "[]", Broken = "[]", Scarred = "[]", Mood = 0, Phase = 1, Blackout = 0, Station = "" } do
		round:SetAttribute(name, value)
	end
	world.load("src/client/Lights").start(room, round)
	world.run(0.5)
	local s = { world = world, round = round, lighting = lighting, camera = camera, strip = strip, panels = panels, below = below }
	function s.set(values)
		for name, value in values do
			round:SetAttribute(name, value)
		end
	end
	function s.total(): number
		local sum = 0
		for _, bank in panels do
			for _, panel in bank do
				sum += panel.Light.Brightness
			end
		end
		return sum
	end
	return s
end

return function(t)
	t.test("each round leaves the hall darker and redder, and a win is bright", function()
		local s = setup()
		local calm = s.total()
		t.ok(math.abs(calm - 9 * 0.8) < 0.001, "all nine lamps in a new game")
		local before, green = calm, 2
		for round, mood in { 0.15, 0.3, 0.45, 0.6, 0.75, 0.9, 1 } do
			s.set({ State = "Assault" })
			s.world.run(1)
			s.set({ Outcome = "Win", State = "Result" })
			s.world.run(3)
			t.ok(s.total() > calm, `the win after round {round}`)
			t.ok(s.panels[1][1].Color.G > 0.9, "clean light")
			s.set({ Mood = mood })
			t.ok(s.total() > calm, "the news does not spoil it")
			s.set({ Outcome = "" })
			s.set({ State = "Quiet" })
			s.world.run(5)
			t.ok(s.total() < before, `round {round}`)
			local color = s.panels[2][2].Color
			t.ok(color.G < green and color.R > 0.95, "redder")
			before, green = s.total(), color.G
		end
		t.ok(before > calm * 0.5, "and still enough to see by")
		t.eq(s.panels[1][1].Light.Brightness, 0, "a corner is out")
		t.ok(s.strip.Light.Brightness > 0, "the floor lines help")
		t.ok(s.panels[1][2].Light.Brightness > 0 and s.panels[3][2].Light.Brightness > 0)
		s.set({ Mood = 0 })
		s.world.run(1)
		t.ok(math.abs(s.total() - calm) < 0.001, "a new game is clear")
		t.eq(s.strip.Light.Brightness, 0)
	end)

	t.test("a switch takes its own row out, and the round's own light still has the say", function()
		local s = setup()
		local function row(bank)
			return s.panels[bank][2].Light.Brightness
		end
		s.set({ LightsOff = "3" })
		t.eq(row(3), 0)
		t.ok(row(1) > 0 and row(2) > 0)
		s.set({ LightsOff = "13" })
		t.eq(row(1), 0)
		t.ok(row(2) > 0, "the middle row has no switch")
		s.set({ LightsOff = "" })
		t.ok(math.abs(s.total() - 9 * 0.8) < 0.001, "all as before")
		-- A row the round has put out does not come on by it.
		s.set({ State = "Losing" })
		s.world.run(1)
		local before = s.total()
		s.set({ LightsOff = "1" })
		s.set({ LightsOff = "" })
		t.eq(s.total(), before)
	end)

	t.test("a stage taken in a fight dims what burns and lights nothing", function()
		local s = setup()
		s.set({ State = "Assault", Phase = 2 })
		s.world.run(1)
		local before = s.total()
		s.set({ Mood = 0.5 })
		s.world.run(1)
		t.ok(s.total() < before and s.total() > before * 0.9, "the last row keeps most of it")
		t.eq(s.panels[1][2].Light.Brightness, 0)
	end)

	t.test("a blackout reaches the rooms below, and ends there too", function()
		local s = setup()
		t.eq(s.below.Light.Brightness, 1.5)
		s.set({ State = "Assault", Blackout = s.world.services.Workspace:GetServerTimeNow() + 5 })
		s.world.run(1)
		t.ok(s.below.Light.Brightness < 0.5 and s.below.Light.Brightness > 0, "only the emergency light")
		s.world.run(6)
		t.eq(s.below.Light.Brightness, 1.5, "and back")
	end)

	t.test("outside keeps its open eyes at every step", function()
		local s = setup()
		s.set({ Mood = 1 })
		s.world.run(1)
		t.eq(s.lighting.ExposureCompensation, 0.25, "inside, eyes get used to the dark")
		s.camera.CFrame = roblox.CFrame.new(0, 5, 200)
		s.world.run(1)
		t.ok(math.abs(s.lighting.ExposureCompensation - 0.43) < 0.001)
		s.set({ State = "Assault", Mood = 0 })
		s.world.run(1)
		t.ok(math.abs(s.lighting.ExposureCompensation - 0.55) < 0.001, "a change of round does not shut them")
		s.camera.CFrame = roblox.CFrame.new(0, 5, 0)
		s.world.run(1)
		t.eq(s.lighting.ExposureCompensation, -0.25)
	end)

	t.test("a weak system burns low, sputters and stops with a new game", function()
		local s = setup()
		s.set({ Scarred = '["SILOS"]' })
		s.set({ State = "Order" })
		s.world.run(0.1)
		local light = s.panels[3][2].Light
		local steady = light.Brightness
		t.ok(math.abs(steady - 0.8 * 0.8) < 0.001)
		local dips, was = 0, steady
		for _ = 1, 60 * 30 do
			s.world.run(1 / 60)
			if light.Brightness < was then
				dips += 1
			end
			was = light.Brightness
		end
		t.ok(dips >= 4 and dips <= 20, `{dips} dips in 30 seconds`)
		s.world.run(1)
		s.set({ Scarred = "[]" })
		s.set({ State = "Quiet" })
		s.world.run(10)
		t.ok(math.abs(light.Brightness - 0.8) < 0.001)
	end)

	t.test("with the power out eyes get used to it, and it is over when the power is back", function()
		local s = setup()
		local lighting = s.world.services.Lighting
		s.set({ State = "Assault" })
		s.world.run(3, 0.1)
		local exposure, air = lighting.ExposureCompensation, lighting.Ambient.R
		s.set({ Blackout = s.world.services.Workspace:GetServerTimeNow() + 5 })
		s.world.run(4, 0.1)
		t.ok(lighting.ExposureCompensation > exposure + 0.3, lighting.ExposureCompensation)
		t.ok(lighting.Ambient.R > air + 0.1)
		s.world.run(4, 0.1)
		t.ok(math.abs(lighting.ExposureCompensation - exposure) < 0.02, lighting.ExposureCompensation)
		-- A day lost in the dark does not keep it.
		s.set({ Blackout = s.world.services.Workspace:GetServerTimeNow() + 20 })
		s.world.run(3, 0.1)
		s.set({ State = "Result", Outcome = "Loss" })
		s.world.run(3, 0.1)
		t.ok(lighting.ExposureCompensation < exposure + 0.1, lighting.ExposureCompensation)
	end)
end
