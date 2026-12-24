--!strict
-- The line to command, on the day EON cuts it (HuntDay "Silence"). It has to be
-- mended from two places far apart before anything can be traced.
--
-- In the bigger base that is the tower mission (DeadAir.luau, CommsTower.luau).
-- Without it, it is this: a box on the roof by the dish and one on the mast in the
-- yard. Hold each for a while. With two or more in the crew it has to be both at
-- once; one player alone gets a little time to run from one to the other.
--
--   Line.build(room, round)      once
--   Line.start(rules)            EON has cut it
--   Line.step()                  often
--   Line.stop()                  whatever it was, it is over
--
-- Shared: the round attribute LineJob, JSON or "": { roof, yard } from 0 to 1,
-- `endsAt`, and `places` with where they are (client/GoalHud.luau).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local BiggerBase = Config.BiggerBase
local DeadAir = if BiggerBase then require(script.Parent.DeadAir) else nil
local CommsTower = if BiggerBase then require(script.Parent.CommsTower) else nil
local ControlRoom = if BiggerBase then require(script.Parent.ControlRoom) else nil
local Drones = require(script.Parent.Drones)
local DroneRules = require(ReplicatedStorage.Shared.DroneRules)
local Hazards = require(script.Parent.Hazards)

export type Rules = {
	strike: () -> (), -- one easy alarm at the base, if none is on
	onEnd: (isWin: boolean) -> (),
}
type Box = { name: string, at: Vector3, prompt: ProximityPrompt, lamp: BasePart, by: { [Player]: boolean }, level: number, words: string }

local SECONDS = 110
local HOLD_SECONDS = 6
local REACH = 12
local SHOWN_SECONDS = 4
local LINGER, LINGER_ALONE = 0.5, 45 -- how long a box stays set once nobody holds it
local RED, GREEN = Color3.fromRGB(255, 70, 50), Color3.fromRGB(110, 255, 160)

local Line = {}

local round: Instance
local rules: Rules? = nil
local boxes: { Box } = {}
local endsAt = 0
local lastAt = 0

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then root else nil
end

local function buildBox(parent: Instance, name: string, words: string, at: CFrame): Box
	local model = Instance.new("Model")
	model.Name = name
	local function part(size: Vector3, offset: CFrame, color: Color3, material: Enum.Material): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.Size = size
		p.CFrame = at * offset
		p.Color = color
		p.Material = material
		p.Parent = model
		return p
	end
	part(Vector3.new(0.4, 3.4, 0.4), CFrame.new(0, 1.7, 0.3), Color3.fromRGB(58, 65, 76), Enum.Material.Metal)
	local face = part(Vector3.new(2.2, 2.6, 0.7), CFrame.new(0, 3.9, 0), Color3.fromRGB(84, 92, 80), Enum.Material.Metal)
	local lamp = part(Vector3.new(0.5, 0.5, 0.2), CFrame.new(0.6, 4.7, -0.4), Color3.fromRGB(30, 30, 32), Enum.Material.SmoothPlastic)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText, prompt.ActionText = words, "Hold the line"
	-- It never triggers: the server counts how long it is held.
	prompt.HoldDuration = 60
	prompt.MaxActivationDistance = REACH - 2
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = face
	model.Parent = parent
	local box: Box = { name = name, at = face.Position, prompt = prompt, lamp = lamp, by = {}, level = 0, words = words }
	prompt.PromptButtonHoldBegan:Connect(function(player: Player)
		if prompt.Enabled then
			box.by[player] = true
		end
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player: Player)
		box.by[player] = nil
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		box.by[player] = nil
	end)
	return box
end

local function light(box: Box, color: Color3?)
	box.lamp.Color = color or Color3.fromRGB(30, 30, 32)
	box.lamp.Material = if color then Enum.Material.Neon else Enum.Material.SmoothPlastic
end

local function publish()
	local places, levels = {}, {}
	for _, box in boxes do
		places[box.name] = { x = box.at.X, y = box.at.Y, z = box.at.Z, words = box.words }
		levels[box.name] = math.floor(box.level * 20) / 20
	end
	local text = HttpService:JSONEncode({ endsAt = endsAt, places = places, levels = levels })
	if round:GetAttribute("LineJob") ~= text then
		round:SetAttribute("LineJob", text)
	end
end

function Line.build(room: Instance, newRound: Instance)
	round = newRound
	round:SetAttribute("LineJob", "")
	if DeadAir then
		DeadAir.setup(round)
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "LineBoxes"
	folder.Parent = room
	local roof = Config.RoofPanelPosition
	boxes = {
		buildBox(folder, "Roof", "ROOF DISH", CFrame.new(roof.X - 14, Config.RoomSize.Y + 1, roof.Z - 2)),
		buildBox(folder, "Yard", "YARD MAST", CFrame.new(34, 0, 58)),
	}
end

local function over(isWin: boolean)
	local current = rules
	if DeadAir then
		-- How it went stays on the screens there for a moment.
		rules = nil
		Drones.goFor()
		task.delay(SHOWN_SECONDS, function()
			if not rules then
				DeadAir.stop()
			end
		end)
	else
		Line.stop()
	end
	if current then
		current.onEnd(isWin)
	end
end

function Line.start(new: Rules)
	Line.stop()
	rules = new
	if DeadAir and CommsTower and ControlRoom then
		Drones.goFor(DroneRules.TOWER, DeadAir.bombed)
		DeadAir.start({
			works = CommsTower.works() :: any,
			desk = ControlRoom.desk(),
			drone = function(kind)
				Hazards.force(kind)
			end,
			strike = new.strike,
		})
		return
	end
	endsAt = Workspace:GetServerTimeNow() + SECONDS
	lastAt = os.clock()
	for _, box in boxes do
		box.level = 0
		table.clear(box.by)
		box.prompt.Enabled = true
		light(box, RED)
	end
	publish()
end

function Line.step()
	if not rules then
		return
	end
	if DeadAir then
		DeadAir.step()
		local result = DeadAir.result()
		if result ~= "" then
			over(result == "Win")
		end
		return
	end
	local clock = os.clock()
	local dt = math.min(clock - lastAt, 0.5)
	lastAt = clock
	local linger = if #Players:GetPlayers() <= 1 then LINGER_ALONE else LINGER
	local isWhole = true
	for _, box in boxes do
		local isHeld = false
		for player in box.by do
			local root = rootOf(player)
			isHeld = isHeld or (root ~= nil and (root.Position - box.at).Magnitude < REACH)
		end
		-- Full, it stays full for a moment, so that two people can meet each other.
		box.level = math.clamp(box.level + (if isHeld then dt / HOLD_SECONDS else -dt / linger), 0, 1)
		light(box, if box.level >= 0.9 then GREEN else RED)
		isWhole = isWhole and box.level >= (if linger > 1 then 0.35 else 0.9)
	end
	if isWhole then
		over(true)
	elseif Workspace:GetServerTimeNow() >= endsAt then
		over(false)
	else
		publish()
	end
end

function Line.isOn(): boolean
	return rules ~= nil
end

function Line.stop()
	rules = nil
	if DeadAir then
		DeadAir.stop()
		Drones.goFor()
		return
	end
	for _, box in boxes do
		box.prompt.Enabled = false
		table.clear(box.by)
		light(box, nil)
	end
	round:SetAttribute("LineJob", "")
end

return Line
