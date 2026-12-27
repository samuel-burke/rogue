--!strict
-- Who is killed on a hunting day lies there for the rest of it, unless somebody gets them
-- up again. With nobody left standing the day is lost. Samuel, Dec 25: "If a player dies,
-- they are out for that day unless someone revives them."
--
--   Downed.build(round)     once
--   Downed.begin()          a day begins: nobody comes back by themself
--   Downed.step(dt)         by Hunt.luau. True once everybody is down
--   Downed.finish()         the day is over: everybody is back
--
-- On the player: Down, the server time it happened (client/Downed.luau).
-- server/Fallen.luau keeps the body where it fell. Off switch: Config.Downed.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DownRules = require(ReplicatedStorage.Shared.DownRules)
local Credits = require(script.Parent.Credits)
local HuntNews = require(script.Parent.HuntNews)

local Downed = {}

local isOn = false
local links: { [Player]: { RBXScriptConnection } } = {}
local prompts: { [Player]: ProximityPrompt } = {}
local places: { [Player]: Part } = {} -- where they lie
local lostFor = 0
local left: { [number]: Vector3 } = {} -- who dropped out of the game while down, and where

local function bodyOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if root and root:IsA("BasePart") then root else nil, humanoid
end

local function isUp(player: Player): boolean
	local root, humanoid = bodyOf(player)
	return root ~= nil and humanoid ~= nil and humanoid.Health > 0
end

local function forget(player: Player)
	if prompts[player] then
		prompts[player]:Destroy()
		prompts[player] = nil
	end
	if places[player] then
		places[player]:Destroy()
		places[player] = nil
	end
	player:SetAttribute("Down", nil)
end

local function back(player: Player, at: Vector3?)
	forget(player)
	player:LoadCharacterAsync()
	local root, humanoid = bodyOf(player)
	if at and root and humanoid and player.Character then
		player.Character:PivotTo(CFrame.new(at + Vector3.new(0, 3, 0)))
		humanoid.Health = humanoid.MaxHealth * DownRules.HEALTH
		local guard = Instance.new("ForceField")
		guard.Visible = false
		guard.Parent = player.Character
		task.delay(DownRules.DAZED, function()
			guard:Destroy()
		end)
	end
end

local function revive(player: Player, by: Player)
	if not isOn or by == player or not isUp(by) or not player:GetAttribute("Down") then
		return
	end
	local where = places[player] or (bodyOf(player))
	local byRoot = (bodyOf(by))
	if not where or not byRoot or (where.Position - byRoot.Position).Magnitude > DownRules.REACH + 5 then
		return
	end
	local at = where.Position
	-- Not in the wall or the wreck they lie in: where the other one stands.
	at = at:Lerp(byRoot.Position, 0.6)
	Credits.add(by, "Revive", 1)
	HuntNews.say(`{player.DisplayName} is up again.`, "Good")
	back(player, at)
end

local function fell(player: Player)
	if not isOn or player:GetAttribute("Down") or player.Parent ~= Players then
		return
	end
	local root = (bodyOf(player))
	-- In the river or out of the world: they are found before the garage.
	local at = if root and not DownRules.isLost(root.Position) then root.Position else DownRules.FOUND
	-- The same place on every screen (Dec 25: to the others a dead body was still where it had
	-- come in), so it lies still, and what they are helped up by is not on it.
	local character = player.Character
	if character and root then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local ground = Workspace:Raycast(at + Vector3.new(0, 1, 0), Vector3.new(0, -30, 0), params)
		if ground then
			at = ground.Position
		end
		local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
		local ahead = if look.Magnitude > 0.1 then look.Unit else Vector3.zAxis
		root.Anchored = true
		character:PivotTo(CFrame.lookAt(at + Vector3.new(0, 0.9, 0), at + Vector3.new(0, 0.9, 0) + ahead) * CFrame.Angles(math.rad(90), 0, 0))
	end
	local where = Instance.new("Part")
	where.Name = "FoundHere"
	where.Size = Vector3.one
	where.Transparency = 1
	where.Anchored = true
	where.CanCollide, where.CanQuery, where.CanTouch = false, false, false
	where.Position = at + Vector3.new(0, 1.2, 0)
	where.Parent = Workspace
	places[player] = where
	player:SetAttribute("Down", Workspace:GetServerTimeNow())
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Revive"
	prompt.ActionText = "Get up"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = DownRules.HOLD
	prompt.MaxActivationDistance = DownRules.REACH
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("MoveHold", "HelpUp")
	prompt.Parent = where
	prompt.Triggered:Connect(function(by: Player)
		revive(player, by)
	end)
	prompts[player] = prompt
	if #Players:GetPlayers() > 1 then
		HuntNews.say(`{player.DisplayName} is down.`, "Bad")
	end
end

local function watch(player: Player)
	local function arrive(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.BreakJointsOnDeath = false -- they lie there whole
			humanoid.Died:Connect(function()
				if player.Character == character then
					fell(player)
				end
			end)
		end
	end
	links[player] = { player.CharacterAdded:Connect(arrive) }
	if player.Character then
		task.spawn(arrive, player.Character)
	end
end

function Downed.begin()
	if not Config.Downed then
		return
	end
	isOn, lostFor = true, 0
	table.clear(left)
	Players.CharacterAutoLoads = false
	for _, player in Players:GetPlayers() do
		if not isUp(player) then
			task.spawn(back, player)
		end
	end
end

function Downed.step(dt: number): boolean
	if not isOn then
		return false
	end
	local down = 0
	for _, player in Players:GetPlayers() do
		if isUp(player) then
			lostFor = 0
			return false
		elseif player:GetAttribute("Down") then
			down += 1
		end
	end
	lostFor = if down > 0 then lostFor + dt else 0
	return lostFor >= DownRules.LOST_AFTER
end

function Downed.finish()
	if not isOn then
		return
	end
	isOn = false
	table.clear(left)
	Players.CharacterAutoLoads = true
	for _, player in Players:GetPlayers() do
		if not isUp(player) then
			task.spawn(back, player)
		end
	end
end

function Downed.build()
	Players.PlayerAdded:Connect(function(player: Player)
		watch(player)
		-- Nobody else gives them a body while a day is on.
		if isOn and not player.Character then
			local at = left[player.UserId]
			left[player.UserId] = nil
			player:LoadCharacterAsync()
			-- Coming back into the game is no way to get up again.
			local _, humanoid = bodyOf(player)
			if at and isOn and humanoid and player.Character then
				player.Character:PivotTo(CFrame.new(at + Vector3.new(0, 3, 0)))
				task.wait(0.2) -- for `watch` to have seen the body
				humanoid.Health = 0
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local where = places[player]
		if isOn and where then
			left[player.UserId] = where.Position
		end
		forget(player)
		for _, link in links[player] or {} do
			link:Disconnect()
		end
		links[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return Downed
