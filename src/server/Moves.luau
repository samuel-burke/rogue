--!strict
-- Says which body does what, so that everybody sees it. The moves themselves
-- are in shared/MoveData.luau, and every client plays them (client/Moves.luau).
-- All that is sent is one attribute on the character, "Move".
--
-- It is only for show: nothing here waits, blocks or decides anything.
--
-- Moves.play(player, name, target?)   one move, or one that goes round until stopped
-- Moves.stop(player)                  ends it
-- Moves.hit(player, from, strength)   thrown back by something at `from`
--
-- Prompts need no code. They are known by their words, or a prompt can say so
-- itself with the attributes "MoveHold" (while held) and "Move" (once done).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MoveData = require(ReplicatedStorage.Shared.MoveData)

local REMOTE_REST = 0.2 -- between two moves a client's own requests can start
local REACH = 16 -- from a player to what they work on
local RESEAT_REST = 1 -- the car and the rocket put people back in their seats
local OUT_DELAY = 0.2

type Held = { prompt: ProximityPrompt, name: string }

local Moves = {}
local held: { [Player]: Held } = {}
local lastRemote: { [Player]: number } = {}
local playedAt: { [Player]: number } = {}

local function living(player: Player): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return nil, nil, nil
end

function Moves.play(player: Player, name: string, target: Vector3?)
	local character = living(player)
	if not character or not MoveData.moves[name] then
		return
	end
	playedAt[player] = os.clock()
	character:SetAttribute("Move", MoveData.write(name, Workspace:GetServerTimeNow(), target))
end

function Moves.stop(player: Player)
	local character = player.Character
	if character then
		character:SetAttribute("Move", "")
	end
end

function Moves.hit(player: Player, from: Vector3, strength: number)
	local _, humanoid, root = living(player)
	if not humanoid or not root or humanoid.SeatPart then
		return
	end
	local name = "Stagger"
	if strength <= 30 then
		name = "ShieldFace"
	elseif strength <= 34 then
		name = "BraceJolt" -- one blow on the garage door
	elseif root.CFrame.LookVector:Dot(from - root.Position) < 0 then
		name = "StaggerOn"
	end
	Moves.play(player, name)
end

-- PROMPTS -----------------------------------------------------------------------

local function endHold(player: Player)
	if held[player] then
		held[player] = nil
		Moves.stop(player)
	end
end

local function watchPrompts()
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt: ProximityPrompt, player: Player)
		local name = MoveData.ofPrompt(prompt, player)
		if name then
			local mine: Held = { prompt = prompt, name = name }
			held[player] = mine
			Moves.play(player, name, MoveData.placeOf(prompt))
			-- What it was for can be over before they let go.
			local link: RBXScriptConnection
			link = prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
				link:Disconnect()
				if held[player] == mine then
					endHold(player)
				end
			end)
		end
	end)
	ProximityPromptService.PromptButtonHoldEnded:Connect(function(_: ProximityPrompt, player: Player)
		endHold(player)
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		local _, name = MoveData.ofPrompt(prompt, player)
		if name then
			held[player] = nil
			Moves.play(player, name, MoveData.placeOf(prompt))
		end
	end)
end

-- SCREENS WITH A BUTTON ----------------------------------------------------------

local function mayRequest(player: Player, target: Vector3): boolean
	local _, _, root = living(player)
	local clock = os.clock()
	if not root or clock - (lastRemote[player] or 0) < REMOTE_REST or (root.Position - target).Magnitude > REACH then
		return false
	end
	lastRemote[player] = clock
	return true
end

local function plantPart(folder: string, model: string, name: string): Vector3?
	local plant = Workspace:FindFirstChild("PowerPlant")
	local group = plant and plant:FindFirstChild(folder)
	local device = group and group:FindFirstChild(model)
	local part = device and device:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part.Position else nil
end

local function nearestDrone(player: Player): Vector3?
	local _, _, root = living(player)
	local room = Workspace:FindFirstChild("CommandRoom")
	local world = room and room:FindFirstChild("Hazards")
	if not root or not world then
		return nil
	end
	local best: Vector3? = nil
	local nearest = REACH
	for _, item in world:GetChildren() do
		local body = if item.Name == "Drone" then item:FindFirstChild("Body") else nil
		if body and body:IsA("BasePart") then
			local distance = (body.Position - root.Position).Magnitude
			if distance < nearest then
				best, nearest = body.Position, distance
			end
		end
	end
	return best
end

local function watchRequests(round: Instance)
	local function on(parent: Instance, name: string, choose: (player: Player, first: unknown) -> (string?, Vector3?))
		local remote = parent:FindFirstChild(name)
		if not remote or not remote:IsA("RemoteEvent") then
			return
		end
		remote.OnServerEvent:Connect(function(player: Player, first: unknown)
			local move, target = choose(player, first)
			if move and target and mayRequest(player, target) then
				Moves.play(player, move, target)
			end
		end)
	end
	local function fixed(name: string, move: string, target: Vector3)
		on(round, name, function()
			return move, target
		end)
	end
	fixed("RequestBlock", "TypeOnce", Config.TablePosition)
	fixed("RequestStall", "TypeOnce", Config.TablePosition)
	fixed("RequestTrap", "TypeOnce", Config.TablePosition)
	fixed("RequestCut", "Cut", Config.CorePanelPosition)
	on(round, "RequestAntenna", function(_, action)
		return if action == "Cut" then "Cut" else "PlugIn", Config.RoofPanelPosition
	end)
	on(round, "RequestBreaker", function(_, index)
		if type(index) ~= "number" then
			return nil, nil
		end
		return "PullLever", plantPart("Breakers", `Breaker{index}`, "Lever")
	end)
	on(round, "RequestUnplug", function(_, box)
		if type(box) ~= "string" then
			return nil, nil
		end
		return "PullOut", plantPart("Boxes", `Box{box}`, "Plug")
	end)
	on(round, "RequestSatellite", function(player)
		local _, _, root = living(player)
		return "Press", if root then (root.CFrame * CFrame.new(0.3, 0.6, -2.2)).Position else nil
	end)
	on(round, "HazardAction", function(player, action)
		if action ~= "Swat" then
			return nil, nil
		end
		return "Swat", nearestDrone(player)
	end)
	on(ReplicatedStorage, "ItemsDrop", function(player, first)
		-- Taking out and putting away send a word or a number, and need no bow.
		if first ~= nil then
			return nil, nil
		end
		local _, _, root = living(player)
		local carried = player:GetAttribute("Carrying")
		if not root or type(carried) ~= "string" or carried == "" or carried == "[]" then
			return nil, nil
		end
		return "SetDown", root.Position
	end)
end

-- SEATS -------------------------------------------------------------------------

local function intoSeat(player: Player, seat: BasePart)
	local vehicle = seat.Parent
	local isTruck = vehicle ~= nil and vehicle.Name == "Truck"
	if seat.Name == "CrewSeat" then
		if not player:GetAttribute("RocketLocked") then
			Moves.play(player, "StrapIn")
		end
	elseif seat.Name == "DriverSeat" then
		Moves.play(player, if isTruck then "ClimbUpL" else "ClimbInL")
	elseif seat.Name == "PassengerSeat" then
		Moves.play(player, if isTruck then "ClimbUpR" else "ClimbInR")
	else
		Moves.play(player, "SitDown")
	end
end

local function watchCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 20)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local last: BasePart? = nil
	local leftAt = -RESEAT_REST
	humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
		local seat = humanoid.SeatPart
		if seat then
			local isBack = seat == last and os.clock() - leftAt < RESEAT_REST
			last = seat
			if not isBack then
				intoSeat(player, seat)
			end
			return
		end
		leftAt = os.clock()
		local from = last
		task.delay(OUT_DELAY, function()
			-- Not in a new seat, and not only for a moment.
			if from and from == last and not humanoid.SeatPart and humanoid.Health > 0 and character.Parent then
				Moves.play(player, "ClimbOut")
			end
		end)
	end)
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		held[player] = nil
		watchCharacter(player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end
	-- Too hot to hold.
	player:GetAttributeChangedSignal("BurntUntil"):Connect(function()
		if player:GetAttribute("BurntUntil") then
			Moves.play(player, "Burnt")
		end
	end)
	-- Whatever they carried is down, unless something else took it from them.
	player:GetAttributeChangedSignal("Burden"):Connect(function()
		if player:GetAttribute("Burden") then
			return
		end
		task.defer(function()
			if os.clock() - (playedAt[player] or 0) > 0.15 then
				Moves.play(player, "SetDown")
			end
		end)
	end)
end

local started = false
-- Once the round folder has all of its remotes.
function Moves.start(round: Instance)
	if started then
		return
	end
	started = true
	watchPrompts()
	watchRequests(round)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		held[player] = nil
		lastRemote[player] = nil
		playedAt[player] = nil
	end)
end

return Moves
