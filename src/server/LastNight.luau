--!strict
-- Plays the last night (shared/LastNight.luau has the rules and the numbers): the
-- alarms at the base, the rocket, the copy in orbit and the main switch. The walkers out
-- at the rocket are in PadWalkers.luau.
--
--   LastNight.build(room, round, rocket)   once, before the round folder is shared
--   LastNight.run(count, options)          the whole night. Gives back how it went
--   LastNight.mend(amount)                 a repair kit
--
-- Shared: the round attribute LastNight, JSON or "" (LastNight.view, never which one
-- it is). State is "Launch" until the ship is up there, "Satellite" in orbit and
-- "Switch" after that. EndsAt is the clock of each.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rules = require(ReplicatedStorage.Shared.LastNight)
local Credits = require(script.Parent.Credits)
local Crisis = require(script.Parent.Crisis)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local LaunchSite = require(script.Parent.LaunchSite)
local PadWalkers = require(script.Parent.PadWalkers)
local SiloNews = require(script.Parent.SiloNews)
local Props = require(script.Parent.Props)
local Upgrades = require(script.Parent.Upgrades)

local BEAT = 0.1
local HOME_REACH = 125 -- studs from the middle of the hall: the base, its yard and the tower
local PICK_REST = 0.5
local HOLD_SECONDS = 3 -- on the main switch
local END_SECONDS = 3
local LAUNCH_SECONDS = 9 -- everybody watches the missiles go (client/SiloFx.luau)
local ARMOR = 0.8
local OPENING = {
	{ at = 0.5, text = "One copy of EON is left. It is in a satellite." },
	{ at = 5, text = "The rocket was built for this night. The base has to stand until it is up." },
	{ at = 12, text = "Every alarm you stop rules one satellite out." },
}

export type Result = { result: Rules.Result, base: number, seconds: number, wasManned: boolean, stats: { [string]: number } }
type Ship = {
	launch: (self: any, seconds: number?, holdInOrbit: boolean?) -> boolean,
	getSeated: (self: any) -> { Player },
	getPhase: (self: any) -> string,
	getConsolePosition: (self: any) -> Vector3,
	comeHome: (self: any) -> boolean,
}

local LastNight = {}

local round: Instance
local rocket: Ship
local switch: ProximityPrompt
local lever: BasePart
local random = Random.new()
local night: Rules.Night? = nil
local pickedAt: { [Player]: number } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then root else nil
end

local function whoIsWhere(): Rules.Crew
	local aboard = rocket:getSeated()
	local home = 0
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and not table.find(aboard, player) and (root.Position * Vector3.new(1, 0, 1)).Magnitude < HOME_REACH and root.Position.Y < 200 then
			home += 1
		end
	end
	return { home = home, aboard = #aboard }
end

local function share(current: Rules.Night?)
	local text = if current then HttpService:JSONEncode(Rules.view(current)) else ""
	if round:GetAttribute("LastNight") ~= text then
		round:SetAttribute("LastNight", text)
	end
end

local function setSwitch(isOn: boolean)
	switch.Enabled = isOn
	lever.Color = if isOn then Color3.fromRGB(255, 60, 40) else Color3.fromRGB(110, 34, 28)
	lever.Material = if isOn then Enum.Material.Neon else Enum.Material.SmoothPlastic
end

function LastNight.run(count: () -> number, options: Rules.Options?, openRoom: (() -> ())?): Result
	local set: Rules.Options = options or {}
	local current = Rules.new(random, count(), set)
	night = current
	local harm = current.harm
	local result: Rules.Result? = nil
	local told = 0
	local endsAt = -1

	local function shareClock()
		local ends = Workspace:GetServerTimeNow() + current.endsAt - current.clock
		-- Only when it was changed, or every step would be a new time.
		if math.abs(ends - endsAt) > 0.4 then
			endsAt = ends
			round:SetAttribute("EndsAt", ends)
		end
	end

	round:SetAttribute("Integrity", math.ceil(current.base))
	round:SetAttribute("Phase", 2)
	round:SetAttribute("Outcome", "")
	round:SetAttribute("Station", "CORE")
	round:SetAttribute("EonLine", "You unplugged everything I had down there.")
	shareClock()
	share(current)
	round:SetAttribute("State", "Launch")

	Crisis.start({
		onFail = function(_kind: string, site: string)
			Rules.failed(current, site)
		end,
		onClear = function(_kind: string, players: { Player }, site: string, left: number)
			for _, player in players do
				Credits.add(player, "Alarm", 1)
			end
			Rules.cleared(current, site, left)
		end,
		onRetake = function(site: string, player: Player?)
			if player then
				Credits.add(player, "Alarm", 1)
			end
			Rules.retaken(current, site)
		end,
	}, set.held)
	Hazards.start({
		crew = current.crew,
		onDamage = function(amount: number)
			Rules.burn(current, amount)
		end,
	})

	local pad = PadWalkers.start()
	local last = os.clock()
	while result == nil do
		task.wait(BEAT)
		local clock = os.clock()
		local dt = math.min(clock - last, 1)
		last = clock
		current.crew = math.max(1, count())
		current.harm = harm * (if Upgrades.has("Armor") then ARMOR else 1)
		local line = OPENING[told + 1]
		if line and current.clock >= line.at then
			told += 1
			HuntNews.say(line.text, "Plain")
		end
		local wanted = if RunService:IsStudio() then Workspace:GetAttribute("HuntSkip") else nil
		if wanted == "Copy" or wanted == "Switch" or wanted == "Gone" or wanted == "Base" or wanted == "Launched" then
			Workspace:SetAttribute("HuntSkip", nil)
			Rules.finish(current, wanted)
		end
		-- In Studio, on Workspace: HuntSilo = "Shut" is a last night without the missiles.
		if RunService:IsStudio() and Workspace:GetAttribute("HuntSilo") == "Shut" then
			Workspace:SetAttribute("HuntSilo", nil)
			current.silo.stage = "Shut"
		end
		local crew = whoIsWhere()
		-- No clock runs out on somebody who is watching the rocket, or in it alone.
		if Crisis.count() > 0 and (Rules.isQuiet(current) or (crew.home == 0 and current.crew == 1)) then
			Crisis.stall(dt)
		end
		Crisis.step()
		Hazards.step()
		if current.stage == "Count" then
			pad.step(dt, current.clock, current.endsAt - current.clock, current.crew)
		end
		if current.stage == "Climb" and rocket:getPhase() == "Orbit" then
			Rules.reached(current)
		end
		for _, effect in Rules.step(current, dt, crew) do
			if effect.kind == "Alarm" then
				if not Crisis.strikeAt(effect.site, effect.game, effect.level, effect.seconds, Crisis.NEVER_QUICK) then
					Rules.cancel(current, effect.site)
				end
			elseif effect.kind == "Ignite" then
				rocket:launch(Rules.IGNITE, true)
				round:SetAttribute("Phase", 3)
			elseif effect.kind == "Away" then
				pad.burn() -- they stood under it
				-- The film reads this as the moment they are in orbit (Cinema.luau).
				round:SetAttribute("Missed", not effect.isManned)
				if effect.isManned then
					round:SetAttribute("EndsAt", Workspace:GetServerTimeNow() + Config.ClimbSeconds)
				end
			elseif effect.kind == "Orbit" then
				round:SetAttribute("Phase", 4)
				endsAt = -1
				shareClock()
				share(current)
				round:SetAttribute("State", "Satellite")
			elseif effect.kind == "Home" then
				rocket:comeHome()
			elseif effect.kind == "Switch" then
				setSwitch(true)
				if openRoom then
					openRoom()
				end
				endsAt = -1
				shareClock()
				share(current)
				round:SetAttribute("State", "Switch")
			elseif effect.kind == "Say" then
				HuntNews.say(effect.text, effect.tone, effect.cue)
			elseif effect.kind == "Over" then
				result = effect.result
			end
		end
		HuntNews.tell()
		share(current)
		SiloNews.tell(round, current.silo, current.crew)
		if current.stage ~= "Climb" and result == nil then
			shareClock()
		end
		local base = math.ceil(current.base)
		if round:GetAttribute("Integrity") ~= base then
			round:SetAttribute("Integrity", base)
		end
	end

	local how = result :: Rules.Result
	night = nil
	setSwitch(false)
	Crisis.stop()
	pad.stop()
	Hazards.stop()
	rocket:comeHome()
	if how == "Copy" or how == "Switch" then
		round:SetAttribute("Surge", Workspace:GetServerTimeNow())
	end
	if how == "Switch" then
		round:SetAttribute("Blackout", Workspace:GetServerTimeNow() + 60)
	end
	round:SetAttribute("EonLine", "")
	task.wait(if how == "Launched" then LAUNCH_SECONDS else END_SECONDS)
	share(nil)
	SiloNews.tell(round, nil)
	return { result = how, base = current.base, seconds = current.clock, wasManned = current.isManned, stats = table.clone(current.stats) :: any }
end

-- False if there is nothing to mend.
function LastNight.mend(amount: number): boolean
	local current = night
	if not current or current.stage == "Over" or current.base >= 100 then
		return false
	end
	Rules.mend(current, amount)
	return true
end

function LastNight.build(room: Instance, newRound: Instance, newRocket: Ship)
	round, rocket = newRound, newRocket
	round:SetAttribute("LastNight", "")
	-- Where the lift up to the ship is (client/GoalHud.luau).
	round:SetAttribute("LiftAt", (LaunchSite.Pad * CFrame.new(-15, -6.4, 10)).Position)
	local remote = Instance.new("RemoteEvent")
	remote.Name = "ShutSatellite"
	remote.Parent = round
	remote.OnServerEvent:Connect(function(player: Player, index: unknown)
		local current = night
		local root = rootOf(player)
		local clock = os.clock()
		if not current or not root or type(index) ~= "number" or clock - (pickedAt[player] or 0) < PICK_REST then
			return
		end
		if (root.Position - rocket:getConsolePosition()).Magnitude > Config.ConsoleUseDistance then
			return
		end
		pickedAt[player] = clock
		Rules.shut(current, index)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		pickedAt[player] = nil
	end)

	-- One lever for everything, under the screen at the end of the server room.
	local at = CFrame.new(Config.CorePanelPosition + Vector3.new(1.4, -3, 0)) * CFrame.Angles(0, math.rad(90), 0)
	local model = Instance.new("Model")
	model.Name = "EverythingSwitch"
	local function part(name: string, size: Vector3, offset: CFrame, color: Color3): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = name == "Cabinet"
		p.Size = size
		p.CFrame = at * offset
		p.Color = color
		p.Material = Enum.Material.Metal
		p.Parent = model
		return p
	end
	local cabinet = part("Cabinet", Vector3.new(3, 4.4, 1.2), CFrame.new(0, 2.2, 0), Color3.fromRGB(58, 65, 76))
	if Props.place("BreakerUnit", model, at) then
		cabinet.Transparency = 1
	end
	lever = part("Lever", Vector3.new(0.4, 1.8, 0.4), CFrame.new(0, 3, -0.9), Color3.fromRGB(110, 34, 28))
	switch = Instance.new("ProximityPrompt")
	switch.ObjectText, switch.ActionText = "MAIN SWITCH", "Everything off"
	switch.HoldDuration = HOLD_SECONDS
	switch.MaxActivationDistance = Config.CorePanelUseDistance
	switch.RequiresLineOfSight = false
	switch.Enabled = false
	switch.Parent = lever
	switch.Triggered:Connect(function(player: Player)
		local current = night
		if current and rootOf(player) and Rules.pull(current) then
			Credits.add(player, "Switch", 8)
		end
	end)
	model.Parent = room
end

return LastNight
