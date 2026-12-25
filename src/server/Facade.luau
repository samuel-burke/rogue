--!strict
-- Makes a building of a plain box: bays of brick, cast panels or sheet steel, modelled in
-- Blender (assets/industry/kit.py), laid on its walls. Only looks: the box stays what is
-- bumped into, and nothing here can be hit. Without the models it does nothing and says
-- so, and whoever builds the box dresses it with parts.
--
--   Facade.has()                         the bays are uploaded
--   Facade.wall(parent, face, info)      one wall, floor by floor
--   Facade.top(parent, face, long, y)    the cornice and the parapet along it
--   Facade.box(parent, block, kind, on)  the sides of a block, `on` says which: 0 is its
--                                        front (-Z), 90 its left, 180 its back, 270 its right
--
-- `face` is the middle of the wall's foot, looking out along -Z.

local Props = require(script.Parent.Props)

local Facade = {}

export type Kind = "Brick" | "Stone" | "Sheet" | "Timber"
-- `pick` says what is in a bay: a window, or nothing but wall. Nil leaves it out.
export type Bay = "Window" | "Blind"
export type Wall = {
	kind: Kind,
	long: number,
	tall: number,
	floors: number,
	pick: (floor: number, bay: number, bays: number) -> Bay?,
	-- For what is put in a window: its middle on the wall, and how large it is.
	each: ((at: CFrame, wide: number, tall: number) -> ())?,
}

-- How far a bay stands out from the wall, and its window: the middle, from the foot, and
-- the size, for one 7 by 9.
Facade.OUT = { Brick = 0.45, Stone = 0.45, Sheet = 0.3, Timber = 0.36 } :: { [Kind]: number }
local PANES: { [Kind]: { y: number, wide: number, tall: number } } = {
	Brick = { y = 5.45, wide = 3.5, tall = 4.5 },
	Stone = { y = 5.4, wide = 5, tall = 4.8 },
	Sheet = { y = 6.7, wide = 5.2, tall = 2.2 },
	Timber = { y = 5.4, wide = 3.5, tall = 4.5 }, -- has no window of its own yet
}

function Facade.has(): boolean
	return Props.has("BrickWindow")
end

-- One made `by` as large. A shadow of each would cost, and the box under it has one.
-- There are hundreds, each of one mesh: without a model round it that is half the things.
function Facade.put(name: string, parent: Instance, at: CFrame, by: Vector3): BasePart?
	local prop = Props.place(name, parent, at)
	local mesh = Props.layer(prop, "Body")
	if not prop or not mesh then
		return nil
	end
	Props.stretch(prop, at, by)
	mesh.CastShadow = false
	mesh.Name = name
	mesh.Parent = parent
	prop:Destroy()
	return mesh
end

function Facade.wall(parent: Instance, face: CFrame, info: Wall)
	local bays = math.max(1, math.round(info.long / 7))
	local step, high = info.long / bays, info.tall / info.floors
	-- A hair larger than its place, so no light comes through where two meet.
	local by = Vector3.new(step / 7 + 0.004, high / 9 + 0.004, 1)
	local pane = PANES[info.kind]
	for floor = 1, info.floors do
		for bay = 1, bays do
			local what = info.pick(floor, bay, bays)
			if what then
				local at = face * CFrame.new((bay - (bays + 1) / 2) * step, (floor - 1) * high, 0)
				-- A crack in one here and there. In each of them it would be a stamp.
				local isCracked = info.kind == "Stone" and what == "Blind" and (floor * 3 + bay * 5 + math.floor(face.Position.X + face.Position.Z)) % 6 == 0
				Facade.put(if isCracked then "StoneCracked" else info.kind .. what, parent, at, by)
				if what == "Window" and info.each then
					info.each(at * CFrame.new(0, pane.y * by.Y, 0), pane.wide * by.X, pane.tall * by.Y)
				end
			end
		end
	end
end

-- `y` is the height of the roof: the cornice begins 2.2 under it.
function Facade.top(parent: Instance, face: CFrame, long: number, y: number)
	local count = math.max(1, math.round(long / 7))
	for index = 1, count do
		local at = face * CFrame.new((index - (count + 1) / 2) * long / count, y - Facade.TOP, 0)
		Facade.put("WallTop", parent, at, Vector3.new(long / count / 7, 1, 1))
	end
end
Facade.TOP = 2.2

function Facade.box(parent: Instance, block: BasePart, kind: Kind, on: { [number]: Bay }): number
	if not Facade.has() then
		return 0
	end
	local size, out = block.Size, Facade.OUT[kind]
	block:SetAttribute("Clad", out)
	for angle, what in on do
		local isEnd = angle % 180 ~= 0
		local long, deep = if isEnd then size.Z else size.X, if isEnd then size.X else size.Z
		local face = block.CFrame * CFrame.Angles(0, math.rad(angle), 0) * CFrame.new(0, -size.Y / 2, -deep / 2)
		Facade.wall(parent, face, {
			kind = kind,
			long = if isEnd then long else long + out * 2,
			tall = size.Y,
			floors = if kind == "Sheet" or kind == "Timber" then 1 else math.max(1, math.round(size.Y / 9)),
			pick = function(floor: number, bay: number): Bay?
				return if (bay + floor) % 2 == 0 then what else "Blind"
			end,
		})
	end
	return out
end

return Facade
