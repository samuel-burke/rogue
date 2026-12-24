--!strict
-- The table in the middle of the hall has a screen on a stalk, and from the door
-- that stands right in front of the big wall, where a hunting day is read
-- (client/HuntWall.luau). So on such a day a low table takes its place, without one.
-- Its foot and top are the room's own plain discs (Room.luau), which are always
-- there to bump into, so nobody ends up inside anything when they change over.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.Config)
local Kit = require(script.Parent.DecorKit)

local HuntTable = {}

local function build(room: Instance): Model
	local model = Instance.new("Model")
	model.Name = "HuntTable"
	local center = Vector3.new(Config.TablePosition.X, 0, Config.TablePosition.Z)
	-- The room's top is at 3.6.
	Kit.metal(Kit.disc(model, "Rim", 10.4, 0.34, center + Vector3.new(0, 3.28, 0), Kit.TRIM))
	Kit.neon(Kit.disc(model, "Glow", 8.5, 0.03, center + Vector3.new(0, 3.61, 0), Kit.GLOW))
	local glass = Kit.disc(model, "Glass", 8.2, 0.06, center + Vector3.new(0, 3.6, 0), Color3.fromRGB(9, 12, 15))
	glass.Reflectance = 0.06
	for index = 1, 8 do
		local turn = CFrame.new(center + Vector3.new(0, 1.9, 0)) * CFrame.Angles(0, (index - 0.5) / 8 * math.pi * 2, 0)
		Kit.metal(Kit.part(model, "Fin", Vector3.new(0.45, 2.6, 0.7), turn * CFrame.new(0, 0, 3.7), Kit.TRIM))
	end
	model.Parent = room
	return model
end

-- Which parts belong to which table, with how clear each is when it shows.
local function collect(root: Instance?, into: { [BasePart]: number })
	for _, item in if root then root:GetDescendants() else {} do
		if item:IsA("BasePart") then
			into[item] = item.Transparency
		end
	end
end

function HuntTable.setup(room: Instance, round: Instance)
	local usual: { [BasePart]: number } = {}
	local decor = room:FindFirstChild("Decor")
	collect(decor and decor:FindFirstChild("CommandTableProp"), usual)
	for _, name in { "TableScreen", "ScreenPost" } do
		local item = room:FindFirstChild(name)
		if item and item:IsA("BasePart") then
			usual[item] = item.Transparency
		end
	end
	local low: { [BasePart]: number } = {}
	collect(build(room), low)
	-- Unseen while the model stands on them.
	local discs: { [BasePart]: number } = {}
	for _, name in { "TableBase", "TableTop" } do
		local item = room:FindFirstChild(name)
		if item and item:IsA("BasePart") then
			discs[item] = item.Transparency
		end
	end

	local function set(parts: { [BasePart]: number }, isShown: boolean)
		for item, clear in parts do
			item.Transparency = if isShown then clear else 1
		end
	end
	local function read()
		local isHunt = (round:GetAttribute("Hunt") or "") ~= ""
		set(usual, not isHunt)
		set(low, isHunt)
		for item, clear in discs do
			item.Transparency = if isHunt then 0 else clear
		end
	end
	round:GetAttributeChangedSignal("Hunt"):Connect(read)
	read()
end

return HuntTable
