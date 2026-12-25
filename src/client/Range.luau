--!strict
-- The plates of the range fall back and stand up again, and its gong swings
-- (server/Range.luau says which are up).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RangeRules = require(ReplicatedStorage.Shared.RangeRules)

local Foley = require(script.Parent.Foley)

local Range = {}

local FALL, RISE = 0.16, 0.3 -- seconds
local LIES = math.rad(-82)
local SWING = 2.2 -- seconds until the gong hangs still

type Piece = { part: BasePart, rest: CFrame }
type Moving = { hinge: CFrame, pieces: { Piece }, share: number, goal: number, swingAt: number, isGong: boolean }
local moving: { [Instance]: Moving } = {}
local loop: RBXScriptConnection? = nil

local function pose(it: Moving, turn: number)
	local now = it.hinge * CFrame.Angles(turn, 0, 0)
	for _, piece in it.pieces do
		piece.part.CFrame = now * piece.rest
	end
end

local function step(dt: number)
	for model, it in moving do
		if not model.Parent then
			moving[model] = nil
		elseif it.isGong then
			local since = os.clock() - it.swingAt
			local left = math.max(0, 1 - since / SWING)
			pose(it, -0.42 * left * left * math.sin(since * 9))
			if left == 0 then
				moving[model] = nil
			end
		else
			it.share = if it.goal > it.share then math.min(it.goal, it.share + dt / FALL) else math.max(it.goal, it.share - dt / RISE)
			pose(it, LIES * it.share * it.share)
			if it.share == it.goal then
				moving[model] = nil
			end
		end
	end
	if next(moving) == nil and loop then
		loop:Disconnect()
		loop = nil
	end
end

local known: { [Instance]: boolean } = {}

local function watch(model: Instance, isGong: boolean)
	if known[model] then
		return
	end
	local main = model:FindFirstChild(if isGong then "Gong" else "Plate")
	if not main or not main:IsA("BasePart") then
		return
	end
	known[model] = true
	-- About its foot, or about the beam it hangs from.
	local hinge = CFrame.new(main.Position + Vector3.new(0, if isGong then 1.7 else -RangeRules.PLATE.Y / 2, 0))
	local it: Moving = { hinge = hinge, pieces = {}, share = 0, goal = 0, swingAt = 0, isGong = isGong }
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			table.insert(it.pieces, { part = p, rest = hinge:ToObjectSpace(p.CFrame) })
		end
	end
	local function start()
		moving[model] = it
		if not loop then
			loop = RunService.Heartbeat:Connect(step)
		end
	end
	if isGong then
		model:GetAttributeChangedSignal("Rung"):Connect(function()
			it.swingAt = os.clock()
			Foley.at("Gong", main.Position)
			start()
		end)
		return
	end
	local function turn()
		local isUp = model:GetAttribute("Up") ~= false
		it.goal = if isUp then 0 else 1
		start()
	end
	model:GetAttributeChangedSignal("Up"):Connect(function()
		Foley.at(if model:GetAttribute("Up") == false then "PlateRing" else "PlateUp", hinge.Position)
		turn()
	end)
	if model:GetAttribute("Up") == false then
		turn()
	end
end

function Range.start()
	for tag, isGong in { RangePlate = false, RangeGong = true } do
		for _, item in CollectionService:GetTagged(tag) do
			watch(item, isGong)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(item)
			task.defer(watch, item, isGong) -- once its parts are there
		end)
	end
end

return Range
