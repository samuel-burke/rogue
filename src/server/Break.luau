--!strict
-- The pause between two rounds: how the last one went, what the score is, and
-- when the next one starts. Everybody pressing READY starts it early.
--
-- Shared: the round attribute Break (client/BreakHud.luau).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

export type Score = { number: number, isWin: boolean, wins: number, losses: number, need: number, allowed: number }

local TITLE_SECONDS = 2.4 -- as long as client/BreakHud.luau shows it

local Break = {}
local round: Instance
local ready: { [Player]: boolean } = {}
local isOn = false

-- `first` runs before the clock starts, such as choosing an upgrade.
function Break.run(score: Score, seconds: number, first: (() -> ())?)
	table.clear(ready)
	local function share(endsAt: number, list: { number })
		round:SetAttribute("Break", HttpService:JSONEncode({
			number = score.number,
			isWin = score.isWin,
			wins = score.wins,
			losses = score.losses,
			need = score.need,
			allowed = score.allowed,
			endsAt = endsAt,
			ready = list,
		}))
	end
	if first then
		share(0, {})
		first()
	end
	local endsAt = Workspace:GetServerTimeNow() + seconds
	isOn = true
	local before = -1
	while Workspace:GetServerTimeNow() < endsAt do
		local list = {}
		for _, player in Players:GetPlayers() do
			if ready[player] then
				table.insert(list, player.UserId)
			end
		end
		if #list ~= before then
			before = #list
			share(endsAt, list)
		end
		if #list > 0 and #list >= #Players:GetPlayers() then
			task.wait(0.6)
			break
		end
		task.wait(0.15)
	end
	isOn = false
	round:SetAttribute("Break", "")
	-- The number of the next round has the screen to itself.
	task.wait(TITLE_SECONDS)
end

function Break.start(newRound: Instance)
	round = newRound
	round:SetAttribute("Break", "")
	local remote = Instance.new("RemoteEvent")
	remote.Name = "BreakReady"
	remote.Parent = round
	remote.OnServerEvent:Connect(function(player: Player)
		if isOn then
			ready[player] = true
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		ready[player] = nil
	end)
end

return Break
