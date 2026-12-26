--!strict
-- The lights go out and something is in the hall (shared/ProwlRules.luau has the rules).
-- It is a walker of Raid.luau's with no gun, that holds still while it is lit.
--
--   Prowler.build(round, room)   once, after Hazards.build
--
-- On the round: Prowl, the server time the dark ends by itself, 0 when there is none.
-- Blackout (Lights.luau) goes along with it. The remote Beam: where a client's flashlight
-- points, while it is dark. That it is in the hand is the server's to say.
-- In Studio, on Workspace: HuntProwl = true begins one now.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.ProwlRules)
local Credits = require(script.Parent.Credits)
local Hazards = require(script.Parent.Hazards)
local HuntNews = require(script.Parent.HuntNews)
local Raid = require(script.Parent.Raid)
local Storm = require(script.Parent.Storm)
local Today = require(script.Parent.Today)

local STEP = 1 / 20
local HALL = Vector3.new(41.5, 20, 33.5)
local AMBER = Color3.fromRGB(255, 170, 60)
local BEAM_OLD = 0.6 -- seconds: after that it is where the body looks

local Prowler = {}

local random = Random.new()
local round: Instance
local folder: Folder
local state: Rules.State? = nil
local pack: Raid.Pack? = nil
local switches: { { prompt: ProximityPrompt, lamp: PointLight } } = {}
local wakesAt = 0
local passed = 0 -- seconds since the last look
local beams: { [Player]: { way: Vector3, at: number } } = {}
local dazed: { [any]: number } = {} -- seconds that each still stands there

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then root else nil
end

local function inHall(): { { player: Player, root: BasePart } }
	local list = {}
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root then
			local at = root.Position
			if math.abs(at.X) < HALL.X and at.Y > -3 and at.Y < HALL.Y and math.abs(at.Z) < HALL.Z then
				table.insert(list, { player = player, root = root })
			end
		end
	end
	return list
end

local sight = RaycastParams.new()
sight.FilterType = Enum.RaycastFilterType.Exclude
sight.RespectCanCollide = true

local function isClear(from: Vector3, to: Vector3): boolean
	local ignore: { Instance } = { folder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	sight.FilterDescendantsInstances = ignore
	return Workspace:Raycast(from, to - from, sight) == nil
end

local function isLit(at: Vector3): boolean
	local clock = os.clock()
	for _, player in Players:GetPlayers() do
		local root = if player:GetAttribute("InHand") == "Flashlight" then rootOf(player) else nil
		if root then
			local beam = beams[player]
			local way = if beam and clock - beam.at < BEAM_OLD then beam.way else root.CFrame.LookVector
			local from = root.Position + Vector3.new(0, 1.6, 0)
			for _, high in { 5.2, 2.4 } do -- its head, or its waist
				local spot = at + Vector3.new(0, high, 0)
				if Rules.isLit(from, way, spot) and isClear(from, spot) then
					return true
				end
			end
		end
	end
	return false
end

local function setSwitches(isOn: boolean)
	for _, switch in switches do
		switch.prompt.Enabled = isOn
		switch.lamp.Enabled = isOn
	end
end

local function dark(seconds: number)
	local ends = if seconds > 0 then Workspace:GetServerTimeNow() + seconds else 0
	round:SetAttribute("Prowl", ends)
	if seconds > 0 then
		round:SetAttribute("Surge", Workspace:GetServerTimeNow())
	end
	round:SetAttribute("Blackout", ends)
end

local function begin(day: number)
	dark(Rules.LASTS)
	local people = {}
	for _, one in inHall() do
		table.insert(people, one.root.Position)
	end
	local new = Raid.pack(folder, Vector3.zero, Rules.RADIUS)
	new.sees, new.rest = Rules.SEES, Rules.REST
	-- It stays, whether anybody sees it or not.
	new.after = function()
		return nil
	end
	table.clear(dazed)
	new.isHeld = function(walker)
		if os.clock() < wakesAt then
			return true
		end
		local left = Rules.dazzle(dazed[walker] or 0, passed, isLit(walker.at), #Players:GetPlayers() == 1)
		dazed[walker] = left
		return left > 0
	end
	local crew = #Players:GetPlayers()
	local spots = Rules.spots(people)
	for index = 1, Rules.count(crew, day) do
		-- From under the ceiling: the look for the floor begins 20 up.
		new.send(spots[index] - Vector3.new(0, 12, 0), crew)
	end
	for _, walker in new.list do
		walker.hull.most *= Rules.TOUGH
		walker.hull.left = walker.hull.most
		walker.frame.model:SetAttribute("Prowls", true)
	end
	pack = new
	wakesAt = os.clock() + Rules.WAKES
	setSwitches(true)
	HuntNews.say("The lights are out. Something came in with the dark.", "Bad")
end

local function finish(isLate: boolean)
	local old = pack
	pack = nil
	setSwitches(false)
	dark(0)
	if state then
		Rules.over(state, random:NextNumber())
	end
	if old then
		while old.count() > 0 and old.dropOne() do
			-- Whatever moved it is gone with the dark.
		end
	end
	if isLate then
		Raid.harm(Rules.HARM)
		HuntNews.say("The emergency power is up. It had all that time in here.", "Bad")
	end
end

local function clear()
	if pack then
		pack.clear()
		pack = nil
		dark(0)
	end
	setSwitches(false)
	state = nil
end

local function mayBegin(): boolean
	return round:GetAttribute("Siege") ~= true and ((round:GetAttribute("Horde") or 0) :: number) == 0 and #inHall() > 0 and Hazards.count() == 0 and Storm.thick() == 0 and #Raid.freeGuards() > 0 and ((round:GetAttribute("Blackout") or 0) :: number) < Workspace:GetServerTimeNow()
end

local function step(dt: number)
	local day = Raid.day()
	if not day then
		if state then
			clear()
		end
		return
	end
	local current = state
	if not current or current.day ~= day then
		clear()
		current = Rules.new(day, random:NextNumber(), Today.span("Dark"))
		state = current
	end
	assert(current)
	local isForced = RunService:IsStudio() and Workspace:GetAttribute("HuntProwl") == true and current.mood == "Quiet"
	if isForced then
		Workspace:SetAttribute("HuntProwl", nil)
		current.left, current.times = 0, 0
	end
	local what = Rules.step(current, dt, isForced or (current.left <= dt and mayBegin()))
	if what == "Dark" then
		begin(day)
	elseif what == "Late" then
		finish(true)
	end
	local own = pack
	if own then
		passed = dt
		own.step(dt * Rules.quick(day), inHall())
	end
end

-- One of the two main switches (MoreHazards.luau). Its amber lamp shows where it is.
local function offer(hub: Instance)
	local spot = Instance.new("Attachment")
	spot.Name = "Lights"
	spot.Parent = hub
	local lamp = Instance.new("PointLight")
	lamp.Color = AMBER
	lamp.Range = 14
	lamp.Brightness = 3
	lamp.Shadows = false
	lamp.Enabled = false
	lamp.Parent = spot
	local new = Instance.new("ProximityPrompt")
	new.Name = "LightsPrompt"
	new.ObjectText = "MAIN SWITCH"
	new.ActionText = "Lights"
	new.HoldDuration = Rules.HOLD
	new.MaxActivationDistance = 9
	new.RequiresLineOfSight = false
	new.Enabled = false
	new.Parent = spot
	new.Triggered:Connect(function(player: Player)
		if pack then
			Credits.add(player, "Switch", 1)
			finish(false)
			HuntNews.say("The lights are back, and it is down.", "Good")
		end
	end)
	table.insert(switches, { prompt = new, lamp = lamp })
end

function Prowler.build(newRound: Instance, room: Instance)
	round = newRound
	round:SetAttribute("Prowl", 0)
	folder = Instance.new("Folder")
	folder.Name = "Prowlers"
	folder.Parent = room
	local remote = Instance.new("UnreliableRemoteEvent")
	remote.Name = "Beam"
	remote.Parent = round
	remote.OnServerEvent:Connect(function(player: Player, way: unknown)
		if typeof(way) == "Vector3" and way.Magnitude > 0.5 and way.Magnitude < 2 then
			beams[player] = { way = way.Unit, at = os.clock() }
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		beams[player] = nil
	end)

	for _, switch in room:GetChildren() do
		local hub = if switch.Name == "MainSwitch" then switch:FindFirstChild("DecorHub") else nil
		if hub then
			offer(hub)
		end
	end

	local left = 0
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= STEP then
			local passed = math.min(left, 0.2)
			left = 0
			step(passed)
		end
	end)
end

return Prowler
