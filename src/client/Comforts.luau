--!strict
-- This player's side of the small things that work (shared/Comforts.luau): which of
-- their prompts show, drinking from the mug in the hand, getting up from a chair, and
-- what is heard.
--
-- The prompts give way to everything. They are off unless the round says `Calm`, off at
-- once when an alarm comes in, and off while any other prompt can be used from here.
-- The server never touches `Enabled`, so what is set here stays.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Rules = require(ReplicatedStorage.Shared.Comforts)
local Foley = require(script.Parent.Foley)
local ItemsHud = require(script.Parent.ItemsHud)
local Loads = require(script.Parent.Loads)
local Moves = require(script.Parent.Moves)
local Pack = require(script.Parent.Pack)
local SoundSwap = require(script.Parent.SoundSwap)
local Soundtrack = require(script.Parent.Soundtrack)

local LOOK = 0.2
local STILL_FOR = 0.6 -- after sitting down, the stick may still be pushed this long
-- Past RADIO_FAR it is silent, and up to there the score is (Soundtrack.aside). So the
-- two are never heard together.
local RADIO_NEAR, RADIO_FAR = 5, 36
-- The Missing (c), KPM: slow strings, one of the score's own (Soundtrack.luau). Through
-- a small speaker: no lows, few highs. All three numbers are to be set by ear.
local MUSIC, MUSIC_VOLUME = 9043586295, 0.9
local HISS_UNDER, TALK_VOLUME = 0.03, 0.25
local SIP_AFTER = 0.7 -- until the mug is at the mouth (MoveData.luau)
local LOAD_SECONDS = 12

local player = Players.LocalPlayer
local Comforts = {}

-- SIPPING -------------------------------------------------------------------------

local sippedAt = -Rules.SIP_SECONDS

-- From the hotbar's button, where DROP is for anything else.
local function sip()
	local remote = ReplicatedStorage:FindFirstChild("ComfortSip")
	local now = os.clock()
	if player:GetAttribute("InHand") ~= "Mug" or not remote or not remote:IsA("RemoteEvent") or now - sippedAt < Rules.SIP_SECONDS then
		return
	end
	if player:GetAttribute("Sips") ~= 0 then
		sippedAt = now
		Moves.play("Sip")
	end
	remote:FireServer()
end

-- With a mouse, a click drinks too. There is nothing to shoot at while it is quiet
-- (Sidearm.luau), and a click on a prompt or a button never comes here.
local function watchClick()
	UserInputService.InputBegan:Connect(function(input: InputObject, isTaken: boolean)
		if isTaken or input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		elseif player:GetAttribute("InPanel") or player:GetAttribute("InScene") or player:GetAttribute("InCar") then
			return
		end
		sip()
	end)
end

-- PROMPTS -------------------------------------------------------------------------

local others: { [ProximityPrompt]: boolean } = {}

-- True if one of the game's own prompts can be used from here. The extinguishers are
-- left out: they are always there, and nothing burns while it is quiet.
local function isOtherNear(root: BasePart, character: Model): boolean
	for prompt in others do
		local spot = prompt.Parent
		if not prompt.Enabled or not spot or prompt.ObjectText == "EXTINGUISHER" then
			continue
		end
		local at: Vector3? = if spot:IsA("BasePart") then spot.Position elseif spot:IsA("Attachment") then spot.WorldPosition else nil
		if not at or (at - root.Position).Magnitude > prompt.MaxActivationDistance then
			continue
		end
		if not prompt.RequiresLineOfSight then
			return true
		end
		-- The fuse boxes on the outside of the wall are close, but not in reach.
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = { character }
		local hit = Workspace:Raycast(root.Position, at - root.Position, params)
		if not hit or hit.Instance == spot or (hit.Position - at).Magnitude < 0.5 then
			return true
		end
	end
	return false
end

-- Whether this one would do anything for this player now.
local function isUseful(kind: unknown, prompt: ProximityPrompt, humanoid: Humanoid): boolean
	local hasMug = player:GetAttribute("InHand") == "Mug"
	if kind == "Mug" then
		return not hasMug
	elseif kind == "Urn" then
		return hasMug and ((player:GetAttribute("Sips") or 0) :: number) < Rules.SIPS
	elseif kind == "Chair" then
		local seat = prompt.Parent
		return humanoid.SeatPart == nil and seat ~= nil and seat:IsA("Seat") and seat.Occupant == nil
	end
	return true
end

local function showPrompts(round: Instance)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local list = CollectionService:GetTagged("ComfortPrompt")
	local mayShow = round:GetAttribute("Calm") == true
		and Rules.isQuiet(function(name)
			return round:GetAttribute(name)
		end, Workspace:GetServerTimeNow())
		and player:GetAttribute("Load") == nil
		and not player:GetAttribute("InPanel")
		and not player:GetAttribute("InScene")
	if not mayShow or not character or not humanoid or humanoid.Health <= 0 or not root or not root:IsA("BasePart") or isOtherNear(root, character) then
		for _, prompt in list do
			prompt.Enabled = false
		end
		return
	end
	for _, prompt in list do
		prompt.Enabled = isUseful(prompt:GetAttribute("Comfort"), prompt, humanoid)
	end
end

local function watchPrompts(round: Instance)
	local function add(item: Instance)
		if item:IsA("ProximityPrompt") and item.Name ~= "ComfortPrompt" then
			others[item] = true
		end
	end
	Workspace.DescendantAdded:Connect(add)
	Workspace.DescendantRemoving:Connect(function(item: Instance)
		if item:IsA("ProximityPrompt") then
			others[item] = nil
		end
	end)
	for _, item in Workspace:GetDescendants() do
		add(item)
	end
	local function now()
		showPrompts(round)
	end
	-- An alarm does not wait for the next look.
	for _, name in { "Calm", "Crises", "Hazards", "Blind", "State", "HuntOrder" } do
		round:GetAttributeChangedSignal(name):Connect(now)
	end
	for _, name in { "InHand", "Sips", "Load", "InPanel", "InScene" } do
		player:GetAttributeChangedSignal(name):Connect(now)
	end
	-- Something of the game's own has just come up beside one of these.
	ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
		if prompt.Name ~= "ComfortPrompt" then
			now()
		end
	end)
end

-- CHAIRS ----------------------------------------------------------------------------

-- Pushing the stick or a key gets you up, so nobody has to look for a way out.
local satAt: number? = nil
local isFree = false
local function rise()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local seat = humanoid and humanoid.SeatPart
	if not humanoid or not seat or seat.Name ~= "ChairSeat" then
		satAt = nil
		return
	end
	local now = os.clock()
	local isPushing = humanoid.MoveDirection.Magnitude > 0.3
	if not satAt then
		satAt = now
		isFree = false
	end
	-- Whoever walked up to it is often still pushing when they land.
	isFree = isFree or not isPushing or now - (satAt :: number) > STILL_FOR
	if isPushing and isFree then
		humanoid.Sit = false
	end
end

-- RADIO -----------------------------------------------------------------------------

type Radio = { point: BasePart, emitter: AudioEmitter, turn: number }
local radios: { [BasePart]: Radio } = {}

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

local function tune(radio: Radio)
	radio.turn += 1
	local turn = radio.turn
	-- The players and their wires all hang on the emitter.
	radio.emitter:ClearAllChildren()
	local channel = radio.point:GetAttribute("Channel")
	-- A cutscene has its own sound.
	if channel == 0 or channel == nil or player:GetAttribute("InScene") then
		return
	end
	-- A little hiss under either.
	Pack.loop("Static", radio.emitter, HISS_UNDER, 1)
	if channel ~= 1 then
		Pack.loop("RadioTalk", radio.emitter, TALK_VOLUME, 1)
		return
	end
	local speaker = Instance.new("AudioEqualizer")
	speaker.MidRange = NumberRange.new(450, 3200)
	speaker.LowGain = -40
	speaker.MidGain = 0
	speaker.HighGain = -30
	speaker.Parent = radio.emitter
	wire(speaker, radio.emitter)
	local music = Instance.new("AudioPlayer")
	music.Name = "RadioMusic"
	music.Looping = true
	music.Volume = MUSIC_VOLUME
	music.Parent = radio.emitter
	wire(music, speaker)
	Loads.set(music, SoundSwap.asset(MUSIC), true)
	task.spawn(function()
		if SoundSwap.waitReady(music, LOAD_SECONDS) and radio.turn == turn then
			music:Play()
		end
	end)
end

local function addRadio(point: Instance, round: Instance)
	if not point:IsA("BasePart") or radios[point] then
		return
	end
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = "Rogue" -- the World bus (Mix.luau)
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.InverseTapered
	emitter.DistanceAttenuationBounds = NumberRange.new(RADIO_NEAR, RADIO_FAR)
	emitter.Parent = point
	local radio: Radio = { point = point, emitter = emitter, turn = 0 }
	radios[point] = radio
	point:GetAttributeChangedSignal("Channel"):Connect(function()
		tune(radio)
		if round:GetAttribute("Calm") == true then
			Foley.at("RadioDial", point.Position)
		end
	end)
	tune(radio)
end

local function makeRoom()
	local camera = Workspace.CurrentCamera
	local isNear = false
	for point in radios do
		if camera and (point:GetAttribute("Channel") or 0) ~= 0 and (camera.CFrame.Position - point.Position).Magnitude < RADIO_FAR then
			isNear = true
		end
	end
	Soundtrack.aside(isNear and not player:GetAttribute("InScene"))
end

-- WHAT ELSE IS HEARD ------------------------------------------------------------------

local function watchSounds(round: Instance)
	-- What an alarm puts back makes no sound: the alarm has one of its own.
	local lightsBefore = (round:GetAttribute("LightsOff") or "") :: string
	round:GetAttributeChangedSignal("LightsOff"):Connect(function()
		local off = (round:GetAttribute("LightsOff") or "") :: string
		for _, switch in Rules.SWITCHES do
			if (string.find(off, switch.bank, 1, true) == nil) ~= (string.find(lightsBefore, switch.bank, 1, true) == nil) then
				if round:GetAttribute("Calm") == true then
					Foley.at("LightSwitch", switch.at.Position)
				end
			end
		end
		lightsBefore = off
	end)

	local function addLocker(door: Instance)
		if door:IsA("BasePart") then
			door:GetAttributeChangedSignal("Open"):Connect(function()
				Foley.at("LockerOpen", door.Position, if door:GetAttribute("Open") then 0.7 else 0.5)
			end)
		end
	end
	CollectionService:GetInstanceAddedSignal("ComfortLocker"):Connect(addLocker)
	for _, door in CollectionService:GetTagged("ComfortLocker") do
		addLocker(door)
	end

	local function addChair(seat: Instance)
		if seat:IsA("Seat") then
			seat:GetPropertyChangedSignal("Occupant"):Connect(function()
				if seat.Occupant then
					Foley.at("ChairCreak", seat.Position)
				end
			end)
		end
	end
	CollectionService:GetInstanceAddedSignal("ComfortChair"):Connect(addChair)
	for _, seat in CollectionService:GetTagged("ComfortChair") do
		addChair(seat)
	end

	-- Anybody's mug. How much is left in it says what they have just done.
	local function addPlayer(other: Player)
		local before = other:GetAttribute("Sips") :: number?
		local function at(name: string)
			local character = other.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				Foley.at(name, root.Position)
			end
		end
		other:GetAttributeChangedSignal("Sips"):Connect(function()
			local last = before
			local left = other:GetAttribute("Sips") :: number?
			before = left
			if not last then
				return -- picked up
			elseif not left then
				if round:GetAttribute("Calm") == true then
					at("MugDown")
				end
			elseif left > last then
				at("MugFill")
			elseif left < last then
				task.delay(SIP_AFTER, function()
					if other:GetAttribute("Sips") == left then
						at("MugSip")
					end
				end)
			end
		end)
	end
	Players.PlayerAdded:Connect(addPlayer)
	for _, other in Players:GetPlayers() do
		addPlayer(other)
	end
end

local started = false

function Comforts.start(round: Instance)
	if started then
		return
	end
	started = true
	ItemsHud.sip = sip
	watchClick()
	watchPrompts(round)
	watchSounds(round)
	local function found(point: Instance)
		addRadio(point, round)
	end
	CollectionService:GetInstanceAddedSignal("ComfortRadio"):Connect(found)
	for _, point in CollectionService:GetTagged("ComfortRadio") do
		found(point)
	end
	player:GetAttributeChangedSignal("InScene"):Connect(function()
		for _, radio in radios do
			tune(radio)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(LOOK)
			showPrompts(round)
			rise()
			makeRoom()
		end
	end)
end

return Comforts
