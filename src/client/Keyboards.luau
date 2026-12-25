--!strict
-- The caps on the keyboards of the watch desks. The server lays down a bare plate, tagged
-- "KeyBed" (Decor.luau). This puts real caps on it while somebody is near enough to see
-- them, and moves them: a few go down when it is clicked on (Fixtures.luau), and they
-- keep going down by themselves in front of whoever is at work at that desk.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local KeyRows = require(ReplicatedStorage.Shared.KeyRows)

local Keyboards = {}
Keyboards.ENABLED = true

local NEAR, FAR = 42, 50 -- studs from the camera: there, and gone again
local DOWN = 0.05 -- studs a key goes
local PRESS = 0.13 -- seconds, down and up
local AT_WORK = 7 -- studs from the desk of whoever has a panel open
local COLORS: { [string]: Color3 } = {
	Plain = Color3.fromRGB(74, 78, 77),
	Dull = Color3.fromRGB(54, 58, 58),
	Warm = Color3.fromRGB(122, 92, 56),
}

type Board = { bed: BasePart, folder: Folder?, caps: { { part: Part, rest: CFrame } }, down: { [number]: number }, nextAt: number }
local boards: { [BasePart]: Board } = {}

local function build(board: Board)
	local folder = Instance.new("Folder")
	folder.Name = "Caps"
	for _, cap in KeyRows.caps() do
		local p = Instance.new("Part")
		p.Name = "Cap"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = Vector3.new(cap.wide, KeyRows.TALL, cap.deep)
		p.Color = COLORS[cap.kind]
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = board.bed.CFrame * CFrame.new(cap.x, (KeyRows.BED.Y + KeyRows.TALL) / 2, cap.z)
		p.Parent = folder
		table.insert(board.caps, { part = p, rest = p.CFrame })
	end
	folder.Parent = board.bed
	board.folder = folder
end

local function press(board: Board, after: number)
	if #board.caps > 0 then
		board.down[math.random(#board.caps)] = os.clock() + after
	end
end

local function move(board: Board, clock: number)
	for index, from in board.down do
		local share = (clock - from) / PRESS
		local cap = board.caps[index]
		if share < 0 then
			continue
		elseif share >= 1 then
			cap.part.CFrame = cap.rest
			board.down[index] = nil
		else
			cap.part.CFrame = cap.rest * CFrame.new(0, -DOWN * math.sin(share * math.pi), 0)
		end
	end
end

local lookAt = 0
local function step()
	local clock = os.clock()
	if clock >= lookAt then
		lookAt = clock + 0.4
		local camera = Workspace.CurrentCamera
		for bed, board in boards do
			local away = if camera then (camera.CFrame.Position - bed.Position).Magnitude else math.huge
			if not board.folder and away < NEAR then
				build(board)
			elseif board.folder and away > FAR then
				board.folder:Destroy()
				board.folder = nil
				table.clear(board.caps)
				table.clear(board.down)
			end
		end
	end
	local player = Players.LocalPlayer
	local root = player.Character and player.Character.PrimaryPart
	local isBusy = root ~= nil and player:GetAttribute("InPanel") ~= nil and player:GetAttribute("InPanel") ~= false
	for bed, board in boards do
		if not board.folder then
			continue
		end
		if isBusy and root and clock >= board.nextAt and (root.Position - bed.Position).Magnitude < AT_WORK then
			board.nextAt = clock + 0.07 + math.random() * 0.3
			press(board, 0)
		end
		move(board, clock)
	end
end

local function watch(item: Instance)
	if not item:IsA("BasePart") or boards[item] then
		return
	end
	local board: Board = { bed = item, folder = nil, caps = {}, down = {}, nextAt = 0 }
	boards[item] = board
	-- Fixtures.luau: a click on it.
	item:GetAttributeChangedSignal("Typed"):Connect(function()
		for index = 0, 4 do
			press(board, index * 0.07)
		end
	end)
end

function Keyboards.start()
	if not Keyboards.ENABLED then
		return
	end
	for _, item in CollectionService:GetTagged("KeyBed") do
		watch(item)
	end
	CollectionService:GetInstanceAddedSignal("KeyBed"):Connect(watch)
	CollectionService:GetInstanceRemovedSignal("KeyBed"):Connect(function(item)
		boards[item :: BasePart] = nil
	end)
	RunService.Heartbeat:Connect(step)
end

return Keyboards
