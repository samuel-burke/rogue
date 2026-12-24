--!strict
-- Runs one hunting day (docs/HUNT_DAY.md). The rules and the numbers are in
-- shared/HuntDay.luau. This tells them what happened in the base and out there,
-- and does what they answer.
--
-- Hunt.setup(round, room)   once, before the round folder is shared
-- Hunt.run(count)           one whole day. Gives back true if EON was unplugged
--
-- What it shares is in the table at the end of docs/HUNT_DAY.md.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Crisis = require(script.Parent.Crisis)
local Hazards = require(script.Parent.Hazards)
local Sortie = require(script.Parent.Sortie)

local BEAT = 0.1
local END_SECONDS = 2.5 -- the last news stands for a moment before the card
-- A win gets an ending first: everything goes dark, and then the sun comes up
-- (client/DaySky.luau) with the music (client/Soundtrack.luau).
local WIN_SECONDS = 10
local WIN_DARK = 2.2
local WIN_MORNING_AT = 4.5
local ANSWER_REST = 0.3
-- Over the command table, so that a look up is enough from anywhere in the hall.
local BOARD_SIZE = Vector3.new(13, 7.6, 0.3)
-- Low enough that the rows at the top of the screen do not cover it from the door.
local BOARD_AT = Vector3.new(0, 12, -4)

local OPENING = {
	{ at = 0.5, text = "EON hides out there. Find it before dark." },
	{ at = 4.6, text = "Stop alarms to trace it. Quick counts double." },
}
-- What EON says as it loses something.
local HURT = {
	HANDS = "You have taken my hands. I do not need hands.",
	EYES = "I can still hear you.",
	VOICE = "...",
}

local Hunt = {}
local round: Instance
local random = Random.new()
local day: HuntDay.Day? = nil
local news = 0
local best: { seconds: number, grade: string }? = nil -- in this server

local function share(name: string, value: { [string]: any }?)
	local text = if value then HttpService:JSONEncode(value) else ""
	if round:GetAttribute(name) ~= text then
		round:SetAttribute(name, text)
	end
end

-- What is said in one step is one line, so that the reason for something is not
-- lost under what came of it.
local lines: { string } = {}
local toneNow = "Plain"
local cueNow: string? = nil -- the first that comes with it, for the ears
local function say(text: string, tone: string, cue: string?)
	if #lines == 0 or toneNow == "Plain" then
		toneNow = tone
	end
	cueNow = cueNow or cue
	table.insert(lines, text)
end
local function tellNews()
	if #lines > 0 then
		news += 1
		share("HuntSay", { n = news, text = table.concat(lines, " "), tone = toneNow, cue = cueNow })
		cueNow = nil
		table.clear(lines)
	end
end

-- The way out to where EON is, and what comes back from there.
local function openWay(current: HuntDay.Day, place: string)
	Sortie.hunt({
		part = place,
		plugs = function()
			return current.plugs :: { string }
		end,
		allowed = function()
			return current.allowed
		end,
		guards = function()
			return HuntDay.guards(current)
		end,
		wakes = function()
			return HuntDay.wakes(current)
		end,
		chasers = function()
			return HuntDay.chasers(current)
		end,
		onLeave = function()
			return HuntDay.leave(current)
		end,
		onPull = function(plug: string, _player: Player)
			return HuntDay.pull(current, plug :: any)
		end,
		onHome = function()
			HuntDay.home(current)
		end,
		onLost = function()
			HuntDay.coreLost(current)
		end,
	})
end

-- `count` says how many are in the game now.
function Hunt.run(count: () -> number): boolean
	local current = HuntDay.new(random, count())
	day = current
	local startedAt = Workspace:GetServerTimeNow()
	local result: boolean? = nil
	local isBombed = false
	local told = 0
	local seconds = 0

	round:SetAttribute("Integrity", 100)
	round:SetAttribute("EndsAt", startedAt + HuntDay.SECONDS)
	round:SetAttribute("Phase", 1)
	round:SetAttribute("Outcome", "")
	round:SetAttribute("EonLine", "")
	share("HuntEnd", nil)
	share("HuntOrder", nil)
	share("Hunt", HuntDay.view(current))
	round:SetAttribute("State", "Assault")

	Crisis.start({
		level = 1,
		gap = math.huge,
		atOnce = 0,
		isHunt = true,
		onFail = function(_kind: string, site: string)
			HuntDay.failed(current, site)
		end,
		onClear = function(_kind: string, _player: Player?, site: string, left: number)
			HuntDay.cleared(current, site, left)
		end,
	}, math.huge)
	Hazards.start({
		gap = math.huge,
		atOnce = 0,
		crew = current.crew,
		isEasy = true,
		onDamage = function(amount: number, kind: string)
			if kind == "Bomb" then
				-- The rules know what a bomb costs.
				isBombed = true
			else
				-- A fire that a bomb has started.
				HuntDay.burn(current, amount * Sortie.ease())
			end
		end,
		onClear = function(kind: string)
			if kind == "Bomber" then
				HuntDay.bomberOver(current, not isBombed)
				isBombed = false
			end
		end,
	}, math.huge)

	local last = os.clock()
	while result == nil do
		task.wait(BEAT)
		local clock = os.clock()
		local dt = math.min(clock - last, 1)
		last = clock
		HuntDay.setCrew(current, count())
		local line = OPENING[told + 1]
		if line and current.clock >= line.at then
			told += 1
			say(line.text, "Plain")
		end
		if RunService:IsStudio() then
			Hunt.shortcuts(current)
		end
		Crisis.step()
		Hazards.step()
		for _, effect in HuntDay.step(current, dt, Sortie.isOutAlone()) do
			if effect.kind == "Alarm" then
				if not Crisis.strikeAt(effect.site, effect.game, effect.level, effect.seconds, HuntDay.quick(effect.level)) then
					HuntDay.cancel(current, effect.site)
				end
			elseif effect.kind == "Bomber" then
				isBombed = false
				Hazards.force("Bomber")
				say("Something is coming over the yard. Shoot it down.", "Bad")
			elseif effect.kind == "Order" then
				-- Never whether it is a lie, or a client could read it.
				local order = effect.order
				share("HuntOrder", {
					id = order.id,
					name = order.name,
					word = order.word,
					place = order.place,
					endsAt = Workspace:GetServerTimeNow() + order.seconds,
					seconds = order.seconds,
				})
			elseif effect.kind == "OrderOver" then
				share("HuntOrder", nil)
			elseif effect.kind == "Board" then
				share("HuntBoard", effect.board :: any)
			elseif effect.kind == "Found" then
				openWay(current, effect.place)
			elseif effect.kind == "Lost" then
				Sortie.endHunt()
			elseif effect.kind == "Help" then
				Sortie.help()
			elseif effect.kind == "Wake" then
				Sortie.wake()
			elseif effect.kind == "Hurt" then
				local names = table.concat(effect.plugs, " and ")
				say(`{names} {if #effect.plugs == 1 then "is" else "are"} gone for good. {#current.plugs} left.`, "Good", "CoreHome")
				-- The whole building feels it.
				round:SetAttribute("Surge", Workspace:GetServerTimeNow())
				round:SetAttribute("EonLine", HURT[effect.plugs[#effect.plugs]])
			elseif effect.kind == "Say" then
				say(effect.text, effect.tone, effect.cue)
			elseif effect.kind == "Over" then
				result = effect.isWin
				seconds = current.clock
			end
		end
		tellNews()
		share("Hunt", HuntDay.view(current))
		local base = math.ceil(current.base)
		if round:GetAttribute("Integrity") ~= base then
			round:SetAttribute("Integrity", base)
		end
		-- The lights and the music close in with every notch.
		local phase = 1 + math.min(3, if current.stage == "Strike" then current.allowed else HuntDay.ready(current))
		if round:GetAttribute("Phase") ~= phase then
			round:SetAttribute("Phase", phase)
		end
	end

	local isWin = result == true
	Crisis.stop()
	Hazards.stop()
	Sortie.endHunt()
	share("HuntOrder", nil)
	round:SetAttribute("Outcome", if isWin then "Win" else "Lose")
	say(
		if isWin then "EON is dark. All of it." elseif current.base <= 0 then "The base is gone." else "It is dark. EON has the night.",
		if isWin then "Good" else "Bad",
		if isWin then "Won" elseif current.base <= 0 then "Gone" else "Dark"
	)
	tellNews()
	if isWin then
		local clock = Workspace:GetServerTimeNow()
		round:SetAttribute("Surge", clock)
		round:SetAttribute("Blackout", clock + WIN_DARK)
		round:SetAttribute("Dawn", true)
		round:SetAttribute("Phase", 1) -- the lamps come back white, not red
		task.wait(WIN_MORNING_AT)
		say("It is morning. Nothing is watching you.", "Good")
		tellNews()
		task.wait(WIN_SECONDS - WIN_MORNING_AT)
	else
		task.wait(END_SECONDS)
	end
	local grade = HuntDay.grade(current, isWin)
	local before = best
	if isWin and (not before or seconds < before.seconds) then
		best = { seconds = seconds, grade = grade }
	end
	share("HuntEnd", {
		isWin = isWin,
		grade = grade,
		left = #current.plugs,
		seconds = seconds,
		base = math.ceil(current.base),
		stats = current.stats,
		best = before,
	})
	round:SetAttribute("Phase", 0)
	round:SetAttribute("Dawn", nil)
	share("Hunt", nil)
	share("HuntBoard", nil)
	round:SetAttribute("State", "Quiet")
	day = nil
	return isWin
end

-- After the card at the end.
function Hunt.clear()
	share("HuntEnd", nil)
end

-- In Studio, on Workspace: HuntTrace = a number of dots sets the trace now,
-- HuntCall = "True" or "Fake" makes the phone ring, HuntBase sets the base.
function Hunt.shortcuts(current: HuntDay.Day)
	local dots, call, base = Workspace:GetAttribute("HuntTrace"), Workspace:GetAttribute("HuntCall"), Workspace:GetAttribute("HuntBase")
	if type(dots) == "number" then
		Workspace:SetAttribute("HuntTrace", nil)
		HuntDay.setTrace(current, dots)
	end
	if call ~= nil then
		Workspace:SetAttribute("HuntCall", nil)
		HuntDay.ring(current, call == "Fake")
	end
	if type(base) == "number" then
		Workspace:SetAttribute("HuntBase", nil)
		current.base = math.clamp(base, 1, 100)
	end
end

function Hunt.setup(newRound: Instance, room: Instance)
	round = newRound
	for _, name in { "Hunt", "HuntBoard", "HuntOrder", "HuntSay", "HuntEnd" } do
		round:SetAttribute(name, "")
	end
	local remote = Instance.new("RemoteEvent")
	remote.Name = "HuntAnswer"
	remote.Parent = round
	local answeredAt: { [Player]: number } = {}
	remote.OnServerEvent:Connect(function(player: Player, id: unknown, isTrusted: unknown)
		local current = day
		local clock = os.clock()
		if not current or type(id) ~= "number" or type(isTrusted) ~= "boolean" or clock - (answeredAt[player] or 0) < ANSWER_REST then
			return
		end
		answeredAt[player] = clock
		HuntDay.answer(current, id, isTrusted)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		answeredAt[player] = nil
	end)

	local board = Instance.new("Part")
	board.Name = "HuntBoard"
	board.Anchored = true
	board.CanCollide = false
	board.CanQuery = false
	board.CanTouch = false
	board.CastShadow = false
	board.Size = BOARD_SIZE
	board.Position = BOARD_AT
	board.Color = Color3.fromRGB(10, 12, 15)
	board.Material = Enum.Material.SmoothPlastic
	board.Transparency = 1
	board.Parent = room
	-- Only there on a hunting day.
	round:GetAttributeChangedSignal("Hunt"):Connect(function()
		board.Transparency = if round:GetAttribute("Hunt") ~= "" then 0 else 1
	end)
end

return Hunt
