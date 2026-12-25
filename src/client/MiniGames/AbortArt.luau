--!strict
-- What the launch looks like at the core: the three tubes with their missiles burning, and
-- the heavy arms. Abort.luau draws it for one, AbortTwo.luau for two.

local Kit = require(script.Parent.Parent.ScreenKit)

local H = 270
local STEEL = Color3.fromRGB(112, 118, 126)
local DARK = Color3.fromRGB(24, 25, 28)
local SLOT = Color3.fromRGB(36, 38, 43)
local RED = Color3.fromRGB(255, 38, 28)
local AMBER = Color3.fromRGB(255, 170, 40)
local FIRE = Color3.fromRGB(255, 140, 50)
local HOT = Color3.fromRGB(255, 232, 190)
local BONE = Color3.fromRGB(196, 198, 190)
local COLD = Color3.fromRGB(62, 66, 70)
local TUBE_W, TUBE_GAP, TUBE_H = 62, 10, 246
local SLOT_TOP, SLOT_LONG = 22, 196
local GRIP_H = 46
local SHUT_SECONDS = 0.28

type Tube = { frame: Frame, missile: { Frame }, flame: Frame, core: Frame, left: Frame, right: Frame, shutAt: number? }
export type Handle = { slot: Frame, stroke: UIStroke, grip: Frame, bar: Frame, x: number, thrownAt: number }
export type Look = { pull: number, mode: string, isDown: boolean, isLoose: boolean, isHeld: boolean }

local function round(target: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = target
end

local AbortArt = {}

AbortArt.PANEL_X = 236 -- where the arms begin
AbortArt.PANEL_W = 520 - AbortArt.PANEL_X
AbortArt.H = H
AbortArt.DARK = DARK
AbortArt.SLOT_LONG, AbortArt.GRIP_H = SLOT_LONG, GRIP_H

-- Gives back how to shut one, and how to draw them all. `burnsMost` is whether that one is
-- being fought for now.
function AbortArt.tubes(stage: Frame, count: number): ((index: number, clock: number) -> (), (clock: number, burnsMost: (index: number) -> boolean) -> ())
	local tubes: { Tube } = {}
	for index = 1, count do
		local tube = Kit.frame(stage, 4 + (index - 1) * (TUBE_W + TUBE_GAP), 12, TUBE_W, TUBE_H, Kit.INK)
		tube.Name = "Tube"
		tube.ClipsDescendants = true
		round(tube, 4)
		Kit.stroke(tube, STEEL, 0, 2)
		-- Its own fire under it, and what that lights up.
		local flame = Kit.frame(tube, 6, TUBE_H - 60, TUBE_W - 12, 70, FIRE, 0.15)
		flame.Name = "Flame"
		round(flame, 22)
		local core = Kit.frame(tube, 18, TUBE_H - 58, TUBE_W - 36, 60, HOT, 0)
		core.ZIndex = 2
		round(core, 13)
		local parts = {}
		local function piece(x: number, y: number, w: number, h: number, color: Color3, corner: number?)
			local f = Kit.frame(tube, x, y, w, h, color)
			f.ZIndex = 3
			if corner then
				round(f, corner)
			end
			table.insert(parts, f)
		end
		piece(19, 44, 24, 60, BONE, 12) -- the nose
		piece(19, 74, 24, 116, BONE)
		piece(19, 98, 24, 5, RED)
		piece(19, 150, 24, 4, COLD)
		piece(11, 164, 8, 28, COLD)
		piece(43, 164, 8, 28, COLD)
		local function leaf(x: number): Frame
			local f = Kit.frame(tube, x, 0, TUBE_W / 2 + 1, TUBE_H, STEEL)
			f.ZIndex = 5
			for stripe = 0, 5 do
				Kit.frame(f, 6, 12 + stripe * 42, TUBE_W / 2 - 11, 16, if stripe % 2 == 0 then Color3.fromRGB(150, 116, 34) else DARK).ZIndex = 6
			end
			return f
		end
		tubes[index] = { frame = tube, missile = parts, flame = flame, core = core, left = leaf(-TUBE_W / 2 - 2), right = leaf(TUBE_W + 2), shutAt = nil }
	end

	local function shut(index: number, clock: number)
		local tube = tubes[index]
		tube.shutAt = clock
		tube.flame.Visible, tube.core.Visible = false, false
		for _, part in tube.missile do
			part.BackgroundColor3 = COLD
		end
	end
	local function draw(clock: number, burnsMost: (index: number) -> boolean)
		for index, tube in tubes do
			local at = tube.shutAt
			if at then
				local done = math.clamp((clock - at) / SHUT_SECONDS, 0, 1) ^ 2
				tube.left.Position = UDim2.fromOffset(math.round(-(TUBE_W / 2 + 2) * (1 - done)), 0)
				tube.right.Position = UDim2.fromOffset(math.round(TUBE_W + 2 - (TUBE_W / 2 + 2) * done), 0)
			else
				local flicker = math.noise(clock * 9, index * 7)
				local high = 62 + 26 * flicker + (if burnsMost(index) then 16 else 0)
				tube.flame.Position = UDim2.fromOffset(6, TUBE_H - high)
				tube.flame.Size = UDim2.fromOffset(TUBE_W - 12, high + 24)
				tube.core.Position = UDim2.fromOffset(18, TUBE_H - high * 0.72)
				tube.core.Size = UDim2.fromOffset(TUBE_W - 36, high)
			end
		end
	end
	return shut, draw
end

function AbortArt.handle(stage: Frame, x: number): Handle
	local slot = Kit.frame(stage, x - 17, SLOT_TOP, 34, SLOT_LONG + GRIP_H, SLOT)
	slot.Name = "Slot"
	round(slot, 8)
	local stroke = Kit.stroke(slot, STEEL, 0, 3)
	-- What is behind it by now.
	local bar = Kit.frame(slot, 5, 5, 24, 0, Kit.GREEN, 0.35)
	bar.ZIndex = 2
	round(bar, 5)
	local grip = Kit.frame(stage, x - 58, SLOT_TOP, 116, GRIP_H, Color3.fromRGB(150, 24, 18))
	grip.Name = "Grip"
	grip.ZIndex = 4
	round(grip, 7)
	Kit.stroke(grip, DARK, 0, 3)
	for line = 0, 2 do
		Kit.frame(grip, 16, 11 + line * 10, 84, 4, DARK, 0.35).ZIndex = 5
	end
	return { slot = slot, stroke = stroke, grip = grip, bar = bar, x = x, thrownAt = -9 }
end

function AbortArt.drawHandle(handle: Handle, look: Look, clock: number, index: number, numb: number)
	local isDown, isLoose, pull = look.isDown, look.isLoose, look.pull
	local color = if isDown then Kit.GREEN elseif look.mode == "Surge" then RED elseif look.mode == "Warn" then AMBER else STEEL
	handle.stroke.Color = color
	handle.slot.BackgroundColor3 = if isDown or look.mode == "Calm" then SLOT else SLOT:Lerp(color, 0.45)
	handle.bar.Size = UDim2.fromOffset(24, math.max(0, pull * SLOT_LONG))
	-- It trembles in the hand, and it kicks when EON has it.
	local tremble = if isLoose then 4 elseif isDown then 0 elseif look.mode == "Surge" then 5 elseif look.mode == "Warn" then 2 elseif look.isHeld then 1 else 0
	local thrown = math.max(0, 1 - (clock - handle.thrownAt) / 0.3)
	handle.grip.Position = UDim2.fromOffset(
		handle.x - 58 + math.noise(clock * 30, index) * 2 * tremble,
		SLOT_TOP + pull * SLOT_LONG - thrown * 12 + math.noise(clock * 30, index + 5) * 2 * tremble
	)
	handle.grip.BackgroundColor3 = if isLoose and clock * 6 % 1 < 0.5
		then AMBER
		elseif isDown
		then Color3.fromRGB(44, 92, 60)
		elseif look.isHeld and clock - handle.thrownAt > numb then Color3.fromRGB(206, 40, 28)
		else Color3.fromRGB(150, 24, 18)
end

return AbortArt
