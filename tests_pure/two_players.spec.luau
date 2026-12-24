--!nocheck
-- The two tests that Claude Code runs in Studio (tests_play), tried here
-- first, so that it is the game that fails there and never the test. Only the parts
-- that need no console or prompt on a real screen.

local Server = require("./support/server")

return function(t)
	local function try(args, file, attributes)
		local s = Server(2, attributes)
		local world, services = s.world, s.services
		local report = nil
		services.StudioTestService = {
			GetTestArgs = function()
				return args
			end,
			EndTest = function(_, text)
				report = text
			end,
		}
		services.LogService = {
			GetLogHistory = function()
				return {}
			end,
		}
		local Shared = services.ReplicatedStorage.Shared
		services.ServerScriptService.Server = Shared.Parent.server
		for _, name in { "ReplicatedStorage", "ServerScriptService" } do
			local service = services[name]
			local wait_ = service.WaitForChild
			service.WaitForChild = function(self, child)
				return if child == "Shared" or child == "Server" then self[child] else wait_(self, child)
			end
		end
		world.answer = function(player, what, name, ...)
			if what == "Fire" then
				s.round:FindFirstChild(name).OnServerEvent:Fire(player, ...)
			elseif what == "Move" then
				player.Character:PivotTo(...)
				player.Character.HumanoidRootPart.Position = (...).Position
			elseif what == "Problems" then
				return {}
			elseif what == "Exit" then
				services.Workspace.Car.Remote.OnServerEvent:Fire(player, "Exit")
			elseif what == "Leave" then
				table.remove(world.players, table.find(world.players, player))
				services.Players.PlayerRemoving:Fire(player)
			end
			return true
		end
		-- Whoever is told not to sit gets up.
		services.RunService.Heartbeat:Connect(function()
			for _, player in world.players do
				local human = player.Character.Humanoid
				if human.SeatPart and human.Sit == false then
					human.SeatPart.Occupant = nil
					human.SeatPart = nil
				end
			end
		end)
		world.preload("tests_play")
		world.spawn(function()
			world.load(file)
		end)
		s.until_(900, function()
			return report ~= nil
		end)
		t.ok(report ~= nil, "it comes to an end")
		local bad = {}
		for _, line in string.split(report, "\n") do
			-- Everybody has a body from the start in here.
			if string.find(line, "FAIL") and not string.find(line, "nobody has a character yet") then
				table.insert(bad, line)
			end
		end
		if #bad > 0 then
			error("\n" .. table.concat(bad, "\n") .. "\n\n" .. report)
		end
	end

	t.test("a game for two, played by the Studio test", function()
		try("TwoPlayers", "tests_play/TwoPlayerServer.server", {
			TwoPlayerOnly = "opening,the hunt,a call,car,line-up,three days,the last night,ending,leaving",
		})
	end)

	t.test("from the menu as one crew, two days lost, and round again", function()
		try("Crews", "tests_play/CrewServer.server", { Menu = true, Hunt = false })
	end)
end
