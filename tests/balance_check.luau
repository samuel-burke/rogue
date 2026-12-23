--!strict
-- Checks that the difficulty follows the team and stays inside its limits.

local ServerScriptService = game:GetService("ServerScriptService")

return function(): string
	local server = ServerScriptService:FindFirstChild("Server") or ServerScriptService:FindFirstChildWhichIsA("Script")
	assert(server, "no server script")
	local Balance = (require :: any)(server:FindFirstChild("Balance"))
	local out = {}
	local function run(name: string, players: number, results: { { any } })
		Balance.reset()
		local times = { tostring(Balance.seconds(240, players)) }
		for _, r in results do
			Balance.record(r[1], r[2], r[3])
			local seconds = Balance.seconds(240, players)
			assert(seconds >= 150 and seconds <= 430, `{name}: {seconds} is out of range`)
			table.insert(times, tostring(seconds))
		end
		table.insert(out, `{name}: {table.concat(times, " ")}`)
	end
	local fast, slow, lost = { true, 0.7, 0 }, { true, 0.15, 1 }, { false, 0, 2 }
	run("solo, losing", 1, { lost, lost, lost })
	run("two, average", 2, { slow, slow, slow })
	run("four, fast", 4, { fast, fast, fast, fast })
	run("three, mixed", 3, { fast, lost, fast, slow })
	Balance.reset()
	return table.concat(out, "\n")
end
