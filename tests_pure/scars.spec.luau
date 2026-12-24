--!nocheck
-- Scars, on the real strike server in a pretend Roblox (support/roblox.luau): a
-- system won back stays weak for the rest of the game, and only a new one resets it.

local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local Pretend = require("./support/roblox")

local function setup()
	local world = Pretend.new(".")
	-- In the bigger base a clock also has the run in it (fronts.spec.luau), and
	-- here only the scar is measured.
	local config = table.clone(world.load("src/shared/Config"))
	config.BiggerBase = false
	world.stubs["src/shared/Config"] = config
	world.stubs["src/server/Hazards"] = { force = function() end, hurry = function() return 0 end }
	world.stubs["src/server/Props"] = { place = function()
		return false
	end }
	world.stubs["src/server/Ranks"] = { cleared = function() end }
	world.stubs["src/server/Upgrades"] = { has = function()
		return false
	end }
	world.stubs["src/server/WaterRoom"] = { CONSOLE = roblox.CFrame.new(-60, 0, 20) }
	local one = world.addPlayer("P1", 1)
	world.addPlayer("P2", 2)
	local round = world.new("Folder", "Round")
	round:SetAttribute("Wins", 1)
	round:SetAttribute("Losses", 0)
	local room = world.new("Model", "CommandRoom")
	local Crisis = world.load("src/server/Crisis")
	Crisis.build(room, round)
	local s = { world = world, round = round, Crisis = Crisis }
	function s.start()
		Crisis.start({ level = 3, gap = 1e6, atOnce = 0, onFail = function() end, onClear = function() end }, 1e6)
	end
	function s.run(seconds)
		for _ = 1, math.ceil(seconds / 0.1) do
			world.run(0.1, 0.1)
			Crisis.step()
		end
	end
	function s.scars()
		return round:GetAttribute("Scarred")
	end
	-- The first player walks up and beats it.
	function s.win(item)
		one.Character.HumanoidRootPart.Position = room.Consoles:FindFirstChild(item.site.name).Position
		round.RequestCrisis.OnServerEvent:Fire(one, "Open", item.id)
		s.run(3)
		round.RequestCrisis.OnServerEvent:Fire(one, "Win", item.id)
	end
	s.start()
	return s
end

return function(t)
	t.test("a system won back is weak, and does not heal", function()
		local s = setup()
		local plain = s.Crisis.force("Breakers", 3)
		local whole = plain.seconds
		s.run(plain.seconds + 1)
		t.eq(s.round:GetAttribute("Owned"), '["POWER"]')
		t.eq(s.scars(), "[]", "not while EON has it")
		s.win(s.Crisis.peek()[1])
		t.eq(s.round:GetAttribute("Owned"), "[]")
		t.eq(s.scars(), '["POWER"]')
		local weak = s.Crisis.force("Breakers", 3)
		t.ok(math.abs(weak.seconds - whole * 0.85) < 0.01, `{weak.seconds} of {whole}`)
		s.win(weak)
		s.run(900)
		t.eq(s.scars(), '["POWER"]', "a quarter of an hour later")
		t.ok(math.abs(s.Crisis.force("Breakers", 3).seconds - whole * 0.85) < 0.01, "still weak")
	end)

	t.test("losing it twice does not make it weaker still", function()
		local s = setup()
		local whole = s.Crisis.force("Breakers", 3).seconds
		for _ = 1, 2 do
			s.run(whole + 1)
			s.win(s.Crisis.peek()[1])
			local item = s.Crisis.force("Breakers", 3)
			t.ok(math.abs(item.seconds - whole * 0.85) < 0.01, `{item.seconds} of {whole}`)
		end
	end)

	t.test("other consoles keep their usual time", function()
		local s = setup()
		local before = s.Crisis.force("Valves", 3)
		local whole = before.seconds
		s.win(before)
		local lost = s.Crisis.force("Breakers", 3)
		s.run(lost.seconds + 1)
		s.win(s.Crisis.peek()[1])
		t.eq(s.Crisis.force("Valves", 3).seconds, whole)
	end)

	t.test("what EON holds when a round ends stays weak through the next rounds", function()
		local s = setup()
		s.Crisis.seize()
		local held = serde.decode("json", s.round:GetAttribute("Owned"))[1]
		s.Crisis.stop()
		t.eq(s.round:GetAttribute("Owned"), "[]")
		for wins = 2, 4 do
			t.eq(s.scars(), `["{held}"]`)
			s.round:SetAttribute("Wins", wins)
			s.start()
			s.run(150)
			s.Crisis.stop()
		end
		t.eq(s.scars(), `["{held}"]`)
	end)

	t.test("a new game starts whole", function()
		local s = setup()
		s.Crisis.seize()
		s.Crisis.stop()
		t.ok(s.scars() ~= "[]")
		s.round:SetAttribute("Wins", 0)
		t.eq(s.scars(), "[]", "at once, not at the first assault")
		s.start()
		t.eq(s.scars(), "[]")
	end)
end
