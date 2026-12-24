--!nocheck
-- The far city by day (src/client/Skyline.luau), on the real city of World.luau
-- and RoofDecor's names.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Color3, Enum, Vector3, CFrame = roblox.Color3, roblox.Enum, roblox.Vector3, roblox.CFrame

local function setup()
	local world = Pretend.new(".")
	local lighting = world.new("Lighting", "Lighting")
	world.services.Lighting = lighting
	lighting.ClockTime = 2.2
	local haze = world.new("Atmosphere", "Haze")
	haze.Color = Color3.fromRGB(200, 208, 216)
	haze.Parent = lighting
	local outside = world.new("Folder", "Outside")
	outside.Parent = world.services.Workspace
	local far = world.new("Folder", "World")
	far.Parent = outside
	local function part(name, x, color)
		local p = world.new("Part", name)
		p.Position, p.CFrame, p.Size, p.Color, p.Material = Vector3.new(x, 40, -300), CFrame.new(x, 40, -300), Vector3.new(90, 100, 24), color, Enum.Material.SmoothPlastic
		p.Parent = far
		return p
	end
	local s = { world = world, lighting = lighting, towers = {}, windows = {} }
	for index = 1, 12 do
		s.towers[index] = part("Tower", index * 31, Color3.fromRGB(42, 50, 72))
		s.windows[index] = part("Window", index * 17, Color3.fromRGB(255, 205, 130))
		s.windows[index].Material = Enum.Material.Neon
	end
	s.ridge = part("Hill", 5, Color3.fromRGB(62, 76, 92))
	local panel = part("Horizon", 0, Color3.new())
	local gui = world.new("SurfaceGui", "Gui")
	gui.Parent = panel
	s.glow = world.new("Frame", "Fill")
	s.glow.BackgroundColor3, s.glow.BackgroundTransparency = Color3.fromRGB(150, 182, 230), 0
	s.glow.Parent = gui
	s.module = world.load("src/client/Skyline")
	s.module.start()
	function s.at(hour)
		lighting.ClockTime = hour
		world.run(0.1)
	end
	function s.lit()
		local count = 0
		for _, window in s.windows do
			count += if window.Material == Enum.Material.Neon then 1 else 0
		end
		return count
	end
	return s
end

return function(t)
	t.test("navy with lit floors at night, stone with none by day, and back again", function()
		local s = setup()
		local night = s.towers[1].Color
		t.eq(s.lit(), 12)
		s.at(9)
		t.eq(s.lit(), 0)
		local tones = {}
		for _, tower in s.towers do
			t.ok(tower.Color.R > 0.4 and tower.Color.R > tower.Color.B - 0.12, "no navy by day")
			tones[tostring(tower.Color)] = true
			t.ok(tower.DayWindows.Enabled and tower.DayWindows:GetChildren()[1].BackgroundTransparency == 0)
		end
		local count = 0
		for _ in tones do
			count += 1
		end
		t.ok(count >= 3, "not all of them the same")
		t.eq(s.glow.BackgroundColor3, s.lighting.Haze.Color, "no blue glow under a red sky")
		t.eq(s.ridge.Color, Color3.fromRGB(62, 76, 92), "the hills are left alone")
		s.at(2.2)
		t.eq(s.lit(), 12)
		t.eq(s.towers[1].Color, night)
		t.eq(s.glow.BackgroundColor3, Color3.fromRGB(150, 182, 230))
		t.eq(s.glow.BackgroundTransparency, 0)
		t.eq(s.towers[1].DayWindows.Enabled, false)
	end)

	t.test("the lights come on one after another at dusk", function()
		local s = setup()
		s.at(17)
		local last, steps = s.lit(), 0
		for hour = 18, 19.5, 0.1 do
			s.at(hour)
			t.ok(s.lit() >= last, "none goes off again")
			steps += if s.lit() > last then 1 else 0
			last = s.lit()
		end
		t.eq(last, 12)
		t.ok(steps >= 3, "not all at once")
	end)

	t.test("day and night have no jump in them", function()
		local s = setup()
		local before = s.module.daylight(0)
		for hour = 0.1, 24, 0.1 do
			local now = s.module.daylight(hour)
			t.ok(now >= 0 and now <= 1 and math.abs(now - before) < 0.12, `at {hour}`)
			before = now
		end
		t.eq(before, 0)
	end)
end
