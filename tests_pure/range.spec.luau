--!nocheck
-- The shooting range: its rules, what the server does with a hit, and that there is room.

local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")
local Vector3, CFrame = roblox.Vector3, roblox.CFrame

-- Always the lowest, or always the highest.
local function dice(share)
	return {
		NextNumber = function(_, a, b) return a + (b - a) * share end,
		NextInteger = function(_, a, b) return math.floor(a + (b - a) * share) end,
	}
end

return function(t)
	local Rules = Pretend.new(".").load("src/shared/RangeRules")

	t.test("free: one falls, and stands up again by itself", function()
		local range = Rules.new()
		t.ok(Rules.isStill(range))
		t.ok(Rules.hit(range, 3, dice(0)))
		t.ok(not Rules.hit(range, 3, dice(0)), "it lies there")
		t.ok(not Rules.isStill(range))
		for _ = 1, 40 do
			Rules.step(range, 0.1, dice(0))
		end
		t.eq(range.up[3], true)
		t.ok(Rules.isStill(range))
	end)

	t.test("a run: one at a time, never the same twice in a row, ten and it is over", function()
		for _, share in { 0, 0.5, 0.99 } do
			local range, random = Rules.new(), dice(share)
			t.ok(Rules.gong(range))
			t.ok(not Rules.gong(range), "one run at a time")
			local last, seen, over = 0, 0, nil
			for _ = 1, 2000 do
				local event = Rules.step(range, 0.05, random)
				if event and event.kind == "Over" then
					over = event
					break
				end
				if range.stage == "Up" and range.shown > seen then
					seen = range.shown
					local up = 0
					for _, isUp in range.up do
						up += if isUp then 1 else 0
					end
					t.eq(up, 1)
					t.ok(range.at ~= last and range.at >= 1 and range.at <= #Rules.PLATES)
					last = range.at
					if seen % 2 == 0 then
						Rules.step(range, 0.4, random)
						t.ok(Rules.hit(range, range.at, random))
					end
				end
			end
			t.eq(over.hits, 5)
			t.ok(over.seconds > 5 * 0.4 and over.seconds < 13)
			for _ = 1, 40 do
				Rules.step(range, 0.1, random)
			end
			t.ok(Rules.isStill(range), "all of them up again")
		end
	end)

	t.test("the last ones are still up long enough to aim", function()
		t.ok(Rules.stays(Rules.SHOWN) >= 1)
	end)

	t.test("more hits beat a better time", function()
		t.ok(Rules.isBetter(8, 14, 7, 6))
		t.ok(Rules.isBetter(8, 9, 8, 10))
		t.ok(not Rules.isBetter(7, 5, 8, 10))
		t.ok(not Rules.isBetter(0, 5, 0, math.huge))
	end)

	local function setup()
		local world = Pretend.new(".")
		local s = { world = world, targets = {}, crew = {} }
		world.stubs["src/server/Sidearm"] = {
			track = function(model, _, onHit) s.targets[model] = onHit end,
			drop = function(model) s.targets[model] = nil end,
		}
		for index = 1, 2 do
			s.crew[index] = world.addPlayer("P" .. index, index)
			s.crew[index].DisplayName = "P" .. index
		end
		world.load("src/server/Range").build()
		s.folder = world.services.Workspace.Range
		function s.up()
			local list = {}
			for _, item in s.folder:GetChildren() do
				if item.Name == "RangePlate" and item:GetAttribute("Up") then
					table.insert(list, item)
				end
			end
			return list
		end
		function s.words()
			local list = {}
			for _, item in s.folder:GetDescendants() do
				if item:IsA("TextLabel") then
					table.insert(list, item.Text)
				end
			end
			return table.concat(list, "|")
		end
		return s
	end

	t.test("a run on the server is the one's who rang, and the board says how it went", function()
		local s = setup()
		t.eq(#s.up(), 6)
		s.targets[s.folder.RangeGong](s.crew[1])
		t.eq(#s.up(), 0)
		local hits = 0
		for _ = 1, 600 do
			s.world.run(0.05)
			local up = s.up()
			if s.targets[up[1]] and #up == 1 then
				s.targets[up[1]](s.crew[2])
				t.eq(#s.up(), 1, "not theirs")
				s.targets[up[1]](s.crew[1])
				hits += 1
			end
			if hits == 10 then
				break
			end
		end
		t.eq(hits, 10)
		s.world.run(1.2)
		t.ok(s.words():find("10 / 10"), s.words())
		t.ok(s.words():find("BEST  P1  10"), s.words())
		s.world.run(4)
		t.eq(#s.up(), 6)
	end)

	t.test("there is room for it in the yard, and the walkers do not walk through it", function()
		local world = Pretend.new(".")
		world.useModels("Props")
		world.stubs["src/server/Hazards"] = { force = function() end }
		world.stubs["src/server/Ranks"] = { cleared = function() end }
		world.stubs["src/server/Upgrades"] = { has = function() return false end }
		local room = world.load("src/server/Room").build()
		world.load("src/server/WaterRoom").build(room)
		room.Parent = world.services.Workspace
		world.load("src/server/Outside").build()
		local x0, x1 = Rules.BENCH.X - Rules.WIDE / 2 - 1.5, Rules.BENCH.X + Rules.WIDE / 2 + 3
		for _, p in world.services.Workspace:GetDescendants() do
			if p:IsA("BasePart") and p.CFrame and p.Size.Magnitude < 120 and p.Size.Y > 0.3 and p.CFrame.Y - p.Size.Y / 2 < 9 and p.CFrame.Y + p.Size.Y / 2 > 0.2 then
				local reach = Vector3.new(math.abs(p.CFrame.RightVector.X) * p.Size.X + math.abs(p.CFrame.LookVector.X) * p.Size.Z, 0, math.abs(p.CFrame.RightVector.Z) * p.Size.X + math.abs(p.CFrame.LookVector.Z) * p.Size.Z) / 2
				local isIn = p.CFrame.X + reach.X > x0 and p.CFrame.X - reach.X < x1 and p.CFrame.Z + reach.Z > Rules.WALL - 1 and p.CFrame.Z - reach.Z < Rules.BENCH.Z + 3
				t.ok(not isIn, `{p.Parent.Name}.{p.Name} at {p.CFrame.Position}, {p.Size}`)
			end
		end
		local Raid = world.load("src/shared/RaidRules")
		for _, from in Raid.FROM do
			t.ok(from.Z > Rules.BENCH.Z + 10)
		end
	end)
end
