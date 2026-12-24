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
	function s.start(held)
		Crisis.start({ onFail = function() end, onClear = function() end }, held)
	end
	function s.strike(site, kind)
		local id = Crisis.strikeAt(site, kind, 3, 40, 0.5)
		for _, item in Crisis.peek() do
			if item.id == id then
				return item
			end
		end
		return nil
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
		local plain = s.strike("POWER", "Breakers")
		local whole = plain.seconds
		s.run(plain.seconds + 1)
		t.eq(s.round:GetAttribute("Owned"), '["POWER"]')
		t.eq(s.scars(), "[]", "not while EON has it")
		s.win(s.Crisis.peek()[1])
		t.eq(s.round:GetAttribute("Owned"), "[]")
		t.eq(s.scars(), '["POWER"]')
		local weak = s.strike("POWER", "Breakers")
		t.ok(math.abs(weak.seconds - whole * 0.85) < 0.01, `{weak.seconds} of {whole}`)
		s.win(weak)
		s.run(900)
		t.eq(s.scars(), '["POWER"]', "a quarter of an hour later")
		t.ok(math.abs(s.strike("POWER", "Breakers").seconds - whole * 0.85) < 0.01, "still weak")
	end)

	t.test("losing it twice does not make it weaker still", function()
		local s = setup()
		local whole = s.strike("POWER", "Breakers").seconds
		for _ = 1, 2 do
			s.run(whole + 1)
			s.win(s.Crisis.peek()[1])
			local item = s.strike("POWER", "Breakers")
			t.ok(math.abs(item.seconds - whole * 0.85) < 0.01, `{item.seconds} of {whole}`)
		end
	end)

	t.test("other consoles keep their usual time", function()
		local s = setup()
		local before = s.strike("WATER", "Valves")
		local whole = before.seconds
		s.win(before)
		local lost = s.strike("POWER", "Breakers")
		s.run(lost.seconds + 1)
		s.win(s.Crisis.peek()[1])
		t.eq(s.strike("WATER", "Valves").seconds, whole)
	end)

	t.test("weak from one day to the next, and whole in a new game", function()
		local s = setup()
		s.Crisis.stop()
		s.start({ "WATER" })
		s.win(s.Crisis.peek()[1])
		for _ = 1, 3 do
			s.Crisis.stop()
			t.eq(s.scars(), '["WATER"]')
			s.start()
			s.run(150)
		end
		s.Crisis.stop()
		s.Crisis.heal()
		t.eq(s.scars(), "[]")
	end)
end
