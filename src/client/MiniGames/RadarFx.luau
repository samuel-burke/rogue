--!strict
-- What the two radar panels (Radar.luau and RadarTwo.luau) share to draw: a drone
-- without its stolen callsign, the track a missile leaves behind it, and a drone
-- that has been hit and falls off the scope.

local Kit = require(script.Parent.Parent.ScreenKit)

local FALL_SECONDS = 0.6
local FALL_PULL = 170 -- pixels a second, every second
local SMOKE_EVERY = 0.07
local SMOKE_SECONDS = 0.35
local PIECES = 6
local SMOKE = Color3.fromRGB(150, 140, 130)
local FLAME = Color3.fromRGB(255, 170, 70)

type Wreck = { frame: Frame, x: number, y: number, vx: number, vy: number, age: number, smokeIn: number }
type Bit = { frame: Frame, x: number, y: number, vx: number, vy: number, age: number, seconds: number }
export type Wrecks = { fall: (x: number, y: number) -> (), step: (dt: number) -> () }

local RadarFx = {}

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

-- Four arms and a body, seen from above. `z` is how far in front it is.
function RadarFx.drone(parent: Instance, size: number, z: number): Frame
	local frame = Kit.frame(parent, 0, 0, size, size, Kit.RED, 1)
	frame.Name = "DroneMark"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.ZIndex = z
	local half = size / 2
	for _, turn in { 45, -45 } do
		local arm = Kit.frame(frame, half, half, size * 1.15, 3, Kit.RED)
		arm.AnchorPoint = Vector2.new(0.5, 0.5)
		arm.Rotation = turn
		arm.ZIndex = z
	end
	for _, x in { 0.1, 0.9 } do
		for _, y in { 0.1, 0.9 } do
			local rotor = Kit.frame(frame, size * x, size * y, size * 0.36, size * 0.36, Kit.RED, 0.25)
			rotor.AnchorPoint = Vector2.new(0.5, 0.5)
			rotor.ZIndex = z
			round(rotor, 99)
		end
	end
	local body = Kit.frame(frame, half, half, size * 0.42, size * 0.42, Kit.WHITE)
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.ZIndex = z
	round(body, 2)
	return frame
end

-- The line of light behind a missile.
function RadarFx.track(parent: Instance, z: number): Frame
	local line = Kit.frame(parent, 0, 0, 0, 2, FLAME, 0.35)
	line.Name = "Track"
	line.AnchorPoint = Vector2.new(0.5, 0.5)
	line.ZIndex = z
	return line
end

function RadarFx.stretch(line: Frame, x1: number, y1: number, x2: number, y2: number)
	line.Position = UDim2.fromOffset((x1 + x2) / 2, (y1 + y2) / 2)
	line.Size = UDim2.fromOffset(math.sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2), 2)
	line.Rotation = math.deg(math.atan2(y2 - y1, x2 - x1))
end

-- The ones that are falling. `step` on every frame.
function RadarFx.wrecks(root: Instance, z: number): Wrecks
	local wrecks: { Wreck } = {}
	local bits: { Bit } = {}
	local function bit(x: number, y: number, size: number, color: Color3, vx: number, vy: number, seconds: number)
		local frame = Kit.frame(root, x, y, size, size, color, 0.2)
		frame.AnchorPoint = Vector2.new(0.5, 0.5)
		frame.ZIndex = z
		round(frame, 99)
		table.insert(bits, { frame = frame, x = x, y = y, vx = vx, vy = vy, age = 0, seconds = seconds })
	end
	return {
		fall = function(x: number, y: number)
			local frame = RadarFx.drone(root, 16, z + 1)
			frame.Name = "Wreck"
			frame.Position = UDim2.fromOffset(x, y)
			table.insert(wrecks, { frame = frame, x = x, y = y, vx = if x > 260 then 26 else -26, vy = -14, age = 0, smokeIn = 0 })
			for index = 1, PIECES do
				local way = index / PIECES * math.pi * 2 + 0.4
				bit(x, y, 4, FLAME, math.cos(way) * 95, math.sin(way) * 95, 0.4)
			end
		end,
		step = function(dt: number)
			for index = #wrecks, 1, -1 do
				local wreck = wrecks[index]
				wreck.age += dt
				wreck.vy += FALL_PULL * dt
				wreck.x += wreck.vx * dt
				wreck.y += wreck.vy * dt
				wreck.smokeIn -= dt
				if wreck.smokeIn <= 0 then
					wreck.smokeIn = SMOKE_EVERY
					bit(wreck.x, wreck.y, 7, SMOKE, 0, -8, SMOKE_SECONDS)
				end
				local part = math.clamp(wreck.age / FALL_SECONDS, 0, 1)
				wreck.frame.Position = UDim2.fromOffset(wreck.x, wreck.y)
				wreck.frame.Rotation = wreck.age * 560
				for _, child in wreck.frame:GetChildren() do
					if child:IsA("Frame") then
						child.BackgroundTransparency = part * part
					end
				end
				if part >= 1 then
					wreck.frame:Destroy()
					table.remove(wrecks, index)
				end
			end
			for index = #bits, 1, -1 do
				local b = bits[index]
				b.age += dt
				b.x += b.vx * dt
				b.y += b.vy * dt
				b.frame.Position = UDim2.fromOffset(b.x, b.y)
				b.frame.BackgroundTransparency = 0.2 + 0.8 * math.min(b.age / b.seconds, 1)
				if b.age >= b.seconds then
					b.frame:Destroy()
					table.remove(bits, index)
				end
			end
		end,
	}
end

return RadarFx
