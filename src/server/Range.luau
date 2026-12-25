--!strict
-- The shooting range east of the base (shared/RangeRules.luau). Range.build() once.
--
-- A plate is a model tagged "RangePlate" with the attribute Up, and the gong one tagged
-- "RangeGong" with Rung. client/Range.luau lets them fall and ring. The server only knows
-- which are up, and what the board says.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RangeRules = require(ReplicatedStorage.Shared.RangeRules)
local Kit = require(script.Parent.DecorKit)
local Sidearm = require(script.Parent.Sidearm)

local STEEL = Color3.fromRGB(148, 150, 146)
local WHITE = Color3.fromRGB(214, 212, 200)
local WOOD = Color3.fromRGB(112, 92, 64)
local SAND = Color3.fromRGB(142, 128, 96)
local FONT = Font.new("rbxasset://fonts/families/RobotoCondensed.json", Enum.FontWeight.Bold)

local Range = {}

local function solid(p: Part): Part
	return Kit.solid(p)
end

local function buildPlate(parent: Instance, at: Vector3): Model
	local model = Instance.new("Model")
	model.Name = "RangePlate"
	local size = RangeRules.PLATE
	-- Seen first, so it is what the shot is checked against. Its foot stays outside the
	-- model, or the client would lay that down as well.
	local plate = Kit.metal(Kit.part(model, "Plate", size, CFrame.new(at + Vector3.new(0, RangeRules.FOOT + size.Y / 2, 0)), WHITE))
	plate.Name = "Plate"
	local spot = Kit.part(model, "Spot", Vector3.new(0.7, 0.7, 0.03), plate.CFrame * CFrame.new(0, 0.2, size.Z / 2 + 0.015), Color3.fromRGB(150, 48, 36))
	spot.Name = "Spot"
	model.PrimaryPart = plate
	for side = -1, 1, 2 do
		Kit.metal(Kit.part(parent, "PlateLeg", Vector3.new(0.18, RangeRules.FOOT, 0.18), CFrame.new(at + Vector3.new(side * 0.6, RangeRules.FOOT / 2, 0)), Kit.DARK))
	end
	Kit.metal(Kit.part(parent, "PlateAxle", Vector3.new(1.5, 0.16, 0.16), CFrame.new(at + Vector3.new(0, RangeRules.FOOT, 0)), STEEL))
	Kit.metal(Kit.part(parent, "PlateFoot", Vector3.new(2, 0.16, 1.4), CFrame.new(at + Vector3.new(0, 0.08, 0)), Kit.DARK))
	-- What turns the bullets down, in front of the axle.
	Kit.metal(Kit.part(parent, "PlateGuard", Vector3.new(2, 0.7, 0.14), CFrame.new(at + Vector3.new(0, 0.5, 0.5)) * CFrame.Angles(math.rad(-24), 0, 0), Kit.DARK))
	model:SetAttribute("Up", true)
	model.Parent = parent
	CollectionService:AddTag(model, "RangePlate")
	return model
end

local function buildGong(parent: Instance): Model
	local at = RangeRules.GONG
	local model = Instance.new("Model")
	model.Name = "RangeGong"
	local disc = Kit.metal(Kit.part(model, "Gong", Vector3.new(0.18, 2.2, 2.2), CFrame.new(at) * CFrame.Angles(0, math.pi / 2, 0), Color3.fromRGB(166, 116, 58)))
	disc.Shape = Enum.PartType.Cylinder
	disc.Name = "Gong"
	model.PrimaryPart = disc
	for side = -1, 1, 2 do
		Kit.metal(solid(Kit.part(parent, "GongPost", Vector3.new(0.3, at.Y + 1.7, 0.3), CFrame.new(at.X + side * 1.6, (at.Y + 1.7) / 2, at.Z), Kit.DARK)))
		Kit.metal(Kit.part(parent, "GongChain", Vector3.new(0.07, 0.8, 0.07), CFrame.new(at + Vector3.new(side * 0.5, 1.3, 0)), STEEL))
	end
	Kit.metal(Kit.part(parent, "GongBeam", Vector3.new(3.8, 0.3, 0.3), CFrame.new(at + Vector3.new(0, 1.75, 0)), Kit.DARK))
	model:SetAttribute("Rung", 0)
	model.Parent = parent
	CollectionService:AddTag(model, "RangeGong")
	return model
end

-- Chalk on a board: what the last run was, and the best one of the day.
local function buildBoard(parent: Instance): (string, string) -> ()
	local at = CFrame.new(RangeRules.BOARD) * CFrame.Angles(0, math.rad(18), 0)
	local board = Kit.part(parent, "RangeBoard", Vector3.new(4.6, 2.9, 0.16), at, Color3.fromRGB(34, 40, 36))
	for side = -1, 1, 2 do
		solid(Kit.part(parent, "BoardPost", Vector3.new(0.26, RangeRules.BOARD.Y + 1.6, 0.26), at * CFrame.new(side * 2.4, 1.6 - (RangeRules.BOARD.Y + 1.6) / 2, 0), WOOD))
		Kit.part(parent, "BoardRim", Vector3.new(4.9, 0.2, 0.28), at * CFrame.new(0, side * 1.5, 0), WOOD)
	end
	local gui = Kit.face(board, Enum.NormalId.Back, 50, 1)
	local function line(y: number, height: number, size: number): TextLabel
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromScale(0.05, y)
		label.Size = UDim2.fromScale(0.9, height)
		label.FontFace = FONT
		label.TextSize = size
		label.TextColor3 = Color3.fromRGB(226, 226, 214)
		label.Text = ""
		label.Parent = gui
		return label
	end
	local last, best = line(0.08, 0.46, 52), line(0.58, 0.34, 26)
	return function(now: string, record: string)
		last.Text = now
		best.Text = record
	end
end

local function buildGround(parent: Instance)
	local bench = RangeRules.BENCH
	-- A long bench to stand behind, and a painted line.
	solid(Kit.part(parent, "RangeBench", Vector3.new(RangeRules.WIDE - 4, 0.24, 1.6), CFrame.new(bench + Vector3.new(0, 3, -1.6)), WOOD))
	for _, x in { -6.4, 0, 6.4 } do
		solid(Kit.part(parent, "BenchLeg", Vector3.new(0.3, 2.9, 1.3), CFrame.new(bench + Vector3.new(x, 1.45, -1.6)), WOOD))
	end
	Kit.part(parent, "RangeLine", Vector3.new(RangeRules.WIDE - 4, 0.05, 0.2), CFrame.new(bench + Vector3.new(0, 0.03, 0.4)), Kit.PAINT)
	-- Sandbags behind the plates, in bond like bricks, and boards along both sides.
	local rows, long = 5, 2.9
	for row = 0, rows - 1 do
		local many = math.floor(RangeRules.WIDE / long) + (row + 1) % 2
		for index = 0, many - 1 do
			local x = bench.X + (index - (many - 1) / 2) * long
			local bag = Kit.part(parent, "Sandbag", Vector3.new(long - 0.08, 0.92, 1.6 - row * 0.12), CFrame.new(x, 0.46 + row * 0.86, RangeRules.WALL + row * 0.05), SAND:Lerp(Kit.DARK, (index * 3 + row * 5) % 4 * 0.05))
			bag.Material = Enum.Material.Fabric
		end
	end
	-- One unseen block to bump into and to stop a shot.
	local wall = solid(Kit.part(parent, "RangeWall", Vector3.new(RangeRules.WIDE, rows * 0.86, 1.4), CFrame.new(bench.X, rows * 0.43, RangeRules.WALL), SAND))
	wall.Transparency = 1
	wall.CastShadow = false
	for side = -1, 1, 2 do
		solid(Kit.part(parent, "RangeSide", Vector3.new(0.3, 3.4, 10), CFrame.new(bench.X + side * (RangeRules.WIDE / 2 + 1.2), 1.7, RangeRules.WALL + 4.6), WOOD))
	end
end

function Range.build()
	local folder = Instance.new("Folder")
	folder.Name = "Range"
	buildGround(folder)
	local plates: { Model } = {}
	for index, at in RangeRules.PLATES do
		plates[index] = buildPlate(folder, at)
	end
	local gong = buildGong(folder)
	local write = buildBoard(folder)
	folder.Parent = Workspace

	local range = RangeRules.new()
	local random = Random.new()
	local runner: Player? = nil
	local bestHits, bestSeconds, bestName = 0, math.huge, ""
	local clock: RBXScriptConnection? = nil
	local function say(now: string)
		write(now, if bestHits > 0 then string.format("BEST  %s  %d  %.1f s", bestName, bestHits, bestSeconds) else "HIT THE GONG")
	end

	local wake: () -> ()
	local onPlate: (index: number, player: Player) -> ()
	local shown: { boolean } = {}
	local function show()
		for index, plate in plates do
			local isUp = range.up[index]
			if shown[index] == isUp then
				continue
			end
			shown[index] = isUp
			plate:SetAttribute("Up", isUp)
			if isUp then
				Sidearm.track(plate, plate.PrimaryPart :: BasePart, function(player: Player)
					onPlate(index, player)
				end)
			else
				Sidearm.drop(plate)
			end
		end
	end
	onPlate = function(index: number, player: Player)
		-- A run belongs to whoever began it.
		if range.stage == "Up" and player ~= runner then
			return
		end
		if RangeRules.hit(range, index, random) then
			show()
			wake()
		end
	end
	wake = function()
		if clock then
			return
		end
		clock = RunService.Heartbeat:Connect(function(dt: number)
			local event = RangeRules.step(range, dt, random)
			if event and event.kind == "Over" then
				if runner and runner.Parent and RangeRules.isBetter(event.hits, event.seconds, bestHits, bestSeconds) then
					bestHits, bestSeconds, bestName = event.hits, event.seconds, runner.DisplayName
				end
				say(string.format("%d / %d   %.1f s", event.hits, RangeRules.SHOWN, event.seconds))
				runner = nil
			end
			if event then
				show()
			end
			if RangeRules.isStill(range) and clock then
				clock:Disconnect()
				clock = nil
			end
		end)
	end
	Sidearm.track(gong, gong.PrimaryPart :: BasePart, function(player: Player)
		gong:SetAttribute("Rung", (gong:GetAttribute("Rung") :: number) + 1)
		if RangeRules.gong(range) then
			runner = player
			say("READY")
			show()
			wake()
		end
	end)
	show()
	say("")
end

return Range
