--!strict
-- The sounds of a hunting day that belong to no screen: the trace moving, FOUND
-- IT, the call and what it turned out to be, the plugs, EON's machine, and the
-- end. It reads what the server already says about the round (server/Hunt.luau).
-- The guards are in SortieHud.luau, the music in HuntMusic.luau and Soundtrack.
--
-- The files are fetched when the day starts, so a normal game never loads them.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HuntDay = require(ReplicatedStorage.Shared.HuntDay)
local Foley = require(script.Parent.Foley)
local Pack = require(script.Parent.Pack)
local Sounds = require(script.Parent.Sounds)
local SoundSwap = require(script.Parent.SoundSwap)
local Soundtrack = require(script.Parent.Soundtrack)

type View = { stage: string, trace: number, most: number, place: string?, out: { string }, plugs: { string }, pulled: { string } }

local HuntSound = {}

local CUE_FIRST = 1 -- the trace moves this long after the sound of a call, not on top of it
local NEAR_NEST = 160 -- further away a plug is only a far thud
local HUM_VOLUME = 0.5

-- What the news is about (`cue` in HuntSay), and what is heard for it. Each has
-- a sound, a sting, or both. The ones that are "" have their own sound already.
local CUES: { [string]: { sound: string?, sting: string? } } = {
	True = { sound = "CallTrue" },
	Caught = { sound = "CallFake" },
	Fooled = { sound = "CallFake", sting = "Fear" },
	Refused = { sound = "LineDead" },
	Dead = { sound = "LineDead" },
	Trace = {},
	CoreHome = { sound = "Freed", sting = "Freed" },
	CoreLost = { sting = "Fear" },
	Won = { sting = "Won" },
	Gone = { sound = "Taken", sting = "Fear" },
	Dark = { sting = "Low" },
}
HuntSound.CUES = CUES

local function decode(value: unknown): any
	if type(value) ~= "string" or value == "" then
		return nil
	end
	local ok, result = pcall(function()
		return HttpService:JSONDecode(value)
	end)
	return if ok and type(result) == "table" then result else nil
end

-- What is heard when the round's Hunt goes from one to the other.
function HuntSound.changes(before: View?, after: View?): { string }
	local heard: { string } = {}
	if not before or not after then
		return heard
	end
	if #after.pulled > #before.pulled then
		table.insert(heard, if #after.pulled >= #after.plugs then "PlugLast" else "PlugOut")
	end
	if after.place and not before.place then
		table.insert(heard, "Found")
	elseif before.stage == "Strike" and after.stage ~= "Strike" then
		return heard -- home or lost: a new trace starts, and the news has the sound
	elseif after.most ~= before.most then
		return heard
	elseif after.trace > before.trace then
		table.insert(heard, "TraceUp")
	elseif after.trace < before.trace then
		table.insert(heard, "TraceDown")
	end
	return heard
end

local function nest(): Model?
	local model = CollectionService:GetTagged("Nest")[1]
	return if model and model:IsA("Model") then model else nil
end

local function playPlug(name: string)
	local model = nest()
	local camera = Workspace.CurrentCamera
	if model and camera and (camera.CFrame.Position - model:GetPivot().Position).Magnitude < NEAR_NEST then
		if Foley.at(name, model:GetPivot().Position) then
			return
		end
	end
	SoundSwap.play("PlugFar")
end

-- EON's machine hums, less with every plug, and it creaks while one is pulled.
local function watchNest(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local spot = model:WaitForChild("Cradle", 5) or model:FindFirstChildWhichIsA("BasePart", true)
	if not spot then
		return
	end
	local emitter = Instance.new("AudioEmitter")
	emitter.AudioInteractionGroup = "Rogue"
	emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
	emitter.DistanceAttenuationBounds = NumberRange.new(14, 110)
	emitter.Parent = spot
	local hum = Pack.loop("NestHum", emitter, HUM_VOLUME, 1)
	model:GetAttributeChangedSignal("Pulled"):Connect(function()
		local pulled = decode(model:GetAttribute("Pulled")) or {}
		if hum then
			hum.Volume = HUM_VOLUME * math.max(0, 1 - #pulled / #HuntDay.PLUGS)
		end
	end)
	local function watch(item: Instance)
		local plug = item.Parent
		if item:IsA("ProximityPrompt") and plug and plug:IsA("BasePart") then
			item.PromptButtonHoldBegan:Connect(function()
				Foley.at("Pry", plug.Position)
			end)
		end
	end
	model.DescendantAdded:Connect(watch)
	for _, item in model:GetDescendants() do
		watch(item)
	end
end

local started = false
function HuntSound.start(room: Instance, round: Instance)
	if started then
		return
	end
	started = true

	local view: View? = nil
	local cueAt = -100
	local function read()
		local new = decode(round:GetAttribute("Hunt")) :: View?
		if new then
			-- Both do it once, however often they are asked.
			SoundSwap.loadHunt()
			Foley.loadHunt()
		end
		for _, name in HuntSound.changes(view, new) do
			if name == "PlugOut" or name == "PlugLast" then
				playPlug(name)
			elseif os.clock() - cueAt < CUE_FIRST then
				task.delay(CUE_FIRST, Sounds.play, name)
			else
				Sounds.play(name)
			end
		end
		view = new
	end
	round:GetAttributeChangedSignal("Hunt"):Connect(read)
	read()

	-- Whoever joins does not hear old news.
	local old = decode(round:GetAttribute("HuntSay"))
	local lastN = if old then old.n else nil
	round:GetAttributeChangedSignal("HuntSay"):Connect(function()
		local data = decode(round:GetAttribute("HuntSay"))
		local cue = data and CUES[data.cue]
		if not cue or data.n == lastN then
			return
		end
		lastN = data.n
		if cue.sound then
			cueAt = os.clock()
			Sounds.play(cue.sound)
		end
		if cue.sting then
			Soundtrack.sting(cue.sting)
		end
	end)

	-- It stops ringing once somebody has answered, or nobody has.
	round:GetAttributeChangedSignal("HuntOrder"):Connect(function()
		if not decode(round:GetAttribute("HuntOrder")) then
			SoundSwap.still("Ring", 0.08)
		end
	end)

	-- The board over the table turns over when the shift does, and when a place
	-- is crossed out.
	local lastBoard = round:GetAttribute("HuntBoard")
	local lastOut = -1
	local function flip()
		local board = room:FindFirstChild("HuntBoard")
		if board and board:IsA("BasePart") then
			Foley.at("BoardFlip", board.Position)
		end
	end
	round:GetAttributeChangedSignal("HuntBoard"):Connect(function()
		local board = round:GetAttribute("HuntBoard")
		if board ~= "" and lastBoard ~= "" and board ~= lastBoard then
			flip()
		end
		lastBoard = board
	end)
	round:GetAttributeChangedSignal("Hunt"):Connect(function()
		local count = if view then #view.out else -1
		if lastOut >= 0 and count > lastOut then
			flip()
		end
		lastOut = count
	end)

	CollectionService:GetInstanceAddedSignal("Nest"):Connect(watchNest)
	for _, model in CollectionService:GetTagged("Nest") do
		task.spawn(watchNest, model)
	end
end

return HuntSound
