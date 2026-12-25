--!strict
-- The country live, for the screen on the middle table and for whoever uses its computer
-- (Watch.luau): roads and water, those who are out there, what is in the air, and a beam
-- that goes round from the base. Whatever the beam finds throws a ring from where it is.
-- What is on it comes from server/Watch.luau. No words: the map wall has the names.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HuntMap = require(ReplicatedStorage.Shared.HuntMap)
local MapPlan = require(ReplicatedStorage.Shared.MapPlan)
local WatchRules = require(ReplicatedStorage.Shared.WatchRules)
local Kit = require(script.Parent.ScreenKit)

export type Map = {
	frame: Frame,
	scale: number, -- pixels for a stud
	spot: (x: number, z: number) -> (number, number),
	draw: (frame: any) -> (),
	step: (dt: number) -> (),
}
type Blip = { item: Frame, x: number, y: number, toX: number, toY: number, isUsed: boolean }
type Pool = { draw: (list: { number }, each: number, look: ((Frame, number) -> ())?) -> (), step: (dt: number) -> () }

local BOUNDS = MapPlan.BOUNDS
local WIDE, DEEP = BOUNDS.x1 - BOUNDS.x0, BOUNDS.z1 - BOUNDS.z0
local ROAD, WATER, ROOF = Color3.fromRGB(66, 96, 116), Color3.fromRGB(16, 52, 74), Color3.fromRGB(44, 66, 80)
local JUMP = 45 -- studs: further than this between two frames it is somewhere else, not on its way
local RING = 1.7 -- seconds

local WatchMap = {}
WatchMap.SHAPE = DEEP / WIDE

local function round(item: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = item
end

local function middled(parent: Instance, name: string, size: number, color: Color3, isRound: boolean): Frame
	local item = Kit.frame(parent, 0, 0, size, size, color)
	item.Name = name
	item.AnchorPoint = Vector2.new(0.5, 0.5)
	if isRound then
		round(item)
	end
	return item
end

-- As many of one sort as there are now. From one frame to the next each goes to the place
-- nearest to where it was.
local function pool(make: () -> Frame, spot: (number, number) -> (number, number), jump: number): Pool
	local blips: { Blip } = {}
	local function nearest(x: number, y: number): Blip
		local best: Blip?, least = nil, jump
		local spare: Blip? = nil
		for _, blip in blips do
			if not blip.isUsed then
				local far = math.sqrt((blip.toX - x) ^ 2 + (blip.toY - y) ^ 2)
				if blip.item.Visible and far < least then
					best, least = blip, far
				elseif not blip.item.Visible then
					spare = blip
				end
			end
		end
		if best then
			return best
		end
		local blip: Blip = spare or { item = make(), x = 0, y = 0, toX = 0, toY = 0, isUsed = false }
		if not spare then
			table.insert(blips, blip)
		end
		blip.x, blip.y = x, y
		return blip
	end
	return {
		draw = function(list, each, look)
			for _, blip in blips do
				blip.isUsed = false
			end
			for index = 1, #list, each do
				local x, y = spot(list[index], list[index + 1])
				local blip = nearest(x, y)
				blip.toX, blip.toY, blip.isUsed = x, y, true
				blip.item.Visible = true
				if look then
					look(blip.item, list[index + 2])
				end
			end
			for _, blip in blips do
				if not blip.isUsed then
					blip.item.Visible = false
				end
			end
		end,
		step = function(dt)
			local share = 1 - math.exp(-14 * dt)
			for _, blip in blips do
				if blip.item.Visible then
					blip.x += (blip.toX - blip.x) * share
					blip.y += (blip.toY - blip.y) * share
					blip.item.Position = UDim2.fromOffset(blip.x, blip.y)
				end
			end
		end,
	}
end

local function drawLand(parent: Frame, spot: (number, number) -> (number, number), scale: number)
	for _, water in HuntMap.water() do
		local x, y = spot(water.x - water.wide / 2, water.z - water.deep / 2)
		Kit.frame(parent, x, y, water.wide * scale, water.deep * scale, WATER)
	end
	for _, house in HuntMap.houses() do
		local x, y = spot(house.x - house.wide / 2, house.z - house.deep / 2)
		Kit.frame(parent, x, y, house.wide * scale, house.deep * scale, ROOF)
	end
	for _, road in HuntMap.roads() do
		local points = {}
		for index = 1, #road, 2 do
			local x, y = spot(road[index], road[index + 1])
			table.insert(points, x)
			table.insert(points, y)
		end
		Kit.path(parent, points, ROAD, math.max(1.5, 8 * scale))
	end
	local x, y = spot(0, 0)
	local home = middled(parent, "Base", 34 * scale, Kit.WHITE, false)
	home.Position = UDim2.fromOffset(x, y)
end

-- `width` pixels wide, and as high as the country is deep for that.
function WatchMap.new(parent: Instance, x: number, y: number, width: number): Map
	local scale = width / WIDE
	local frame = Kit.frame(parent, x, y, width, DEEP * scale, Kit.BACK)
	frame.Name = "WatchMap"
	frame.ClipsDescendants = true
	local function spot(at: number, z: number): (number, number)
		return (at - BOUNDS.x0) * scale, (z - BOUNDS.z0) * scale
	end
	drawLand(Kit.layer(frame, width, DEEP * scale, 1), spot, scale)
	local over = Kit.layer(frame, width, DEEP * scale, 2)
	local unit = math.max(scale, 0.55)

	-- THE BEAM. Twice as long as it is seen: it turns about its middle.
	local homeX, homeY = spot(0, 0)
	local beam = Kit.frame(over, homeX, homeY, width * 2.4, 2, Kit.GREEN)
	beam.Name = "Beam"
	beam.AnchorPoint = Vector2.new(0.5, 0.5)
	local half = Instance.new("UIGradient")
	half.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.499, 1),
		NumberSequenceKeypoint.new(0.5, 0.45),
		NumberSequenceKeypoint.new(1, 0.75),
	})
	half.Parent = beam
	local beamAt = 0

	local rings: { { item: Frame, stroke: UIStroke, since: number } } = {}
	local function ring(at: number, z: number)
		local free = nil
		for _, one in rings do
			if one.since >= RING then
				free = one
				break
			end
		end
		if not free then
			local item = middled(over, "Echo", 10, Kit.GREEN, true)
			item.BackgroundTransparency = 1
			free = { item = item, stroke = Kit.stroke(item, Kit.GREEN, 0, 2), since = 0 }
			table.insert(rings, free :: any)
		end
		local one = free :: any
		local px, py = spot(at, z)
		one.item.Position = UDim2.fromOffset(px, py)
		one.item.Visible = true
		one.since = 0
	end

	local place = middled(over, "Machine", 16 * unit, Kit.RED, false)
	place.Rotation = 45
	place.Visible = false
	local people = pool(function()
		return middled(over, "Person", 9 * unit, Kit.WHITE, true)
	end, spot, JUMP * scale)
	local drones = pool(function()
		return middled(over, "Drone", 7 * unit, Kit.AMBER, true)
	end, spot, JUMP * scale)
	-- A hub and two blades.
	local blades: { Frame } = {}
	local air = pool(function()
		local item = middled(over, "Helicopter", 12 * unit, Kit.AMBER, true)
		item.ZIndex = 3
		for turn = 0, 1 do
			local blade = middled(item, "Blade", 34 * unit, Kit.AMBER, false)
			blade.Size = UDim2.fromOffset(34 * unit, math.max(2, 3 * unit))
			blade.Position = UDim2.fromScale(0.5, 0.5)
			blade.Rotation = turn * 90
			table.insert(blades, blade)
		end
		return item
	end, spot, JUMP * scale)
	local car = pool(function()
		local item = middled(over, "Car", 20 * unit, Kit.CYAN, false)
		item.Size = UDim2.fromOffset(20 * unit, 11 * unit)
		return item
	end, spot, JUMP * scale)

	return {
		frame = frame,
		scale = scale,
		spot = spot,
		draw = function(now: any)
			car.draw(now.car, 3, function(item, turn)
				item.Rotation = turn
			end)
			people.draw(now.people, 2)
			drones.draw(now.drones, 2)
			air.draw(now.air, 3, function(item, isHot)
				local color = if isHot == 1 then Kit.RED else Kit.AMBER
				item.BackgroundColor3 = color
				for _, blade in item:GetChildren() do
					if blade:IsA("Frame") then
						blade.BackgroundColor3 = color
					end
				end
			end)
			for index = 1, #now.echo, 2 do
				ring(now.echo[index], now.echo[index + 1])
			end
			place.Visible = now.place ~= nil
			if now.place then
				local px, py = spot(now.place[1], now.place[2])
				place.Position = UDim2.fromOffset(px, py)
			end
			beamAt = now.beam
		end,
		step = function(dt: number)
			for _, one in { car, people, drones, air } do
				one.step(dt)
			end
			for _, blade in blades do
				blade.Rotation += dt * 500
			end
			beamAt = (beamAt + dt / WatchRules.TURN) % 1
			beam.Rotation = beamAt * 360
			for _, one in rings do
				if one.since < RING then
					one.since += dt
					local size = (10 + 34 * one.since / RING) * unit
					one.item.Size = UDim2.fromOffset(size, size)
					one.stroke.Transparency = math.min(1, one.since / RING)
					one.item.Visible = one.since < RING
				end
			end
		end,
	}
end

return WatchMap
