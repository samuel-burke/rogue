--!strict
-- The legendary guns that are a model of their own: VESPER (a silenced pistol), HALBERD (a
-- short rifle with its magazine behind the grip) and BREAKWATER (a door opener). Made in
-- assets/vesper, assets/halberd and assets/breakwater; the skins are in Skins.luau.
--
-- Such a gun does not have the shape of the plain one, so what ItemKinds.luau says of that
-- does not fit it: here is where its barrel ends, where its sights are, where the left hand
-- goes, and which of its pieces move and how far. Everything else is that of the plain gun:
-- how fast it fires, how it is loaded and how long that takes.
--
-- server/Items.luau writes the name on the model as `Look`. No `game` in here.
--
-- Measured from the middle of the grip, along -Z is ahead, as in ItemKinds.luau.

local GunPose = require(script.Parent.GunPose)
local Gunplay = require(script.Parent.Gunplay)
local ItemKinds = require(script.Parent.ItemKinds)

-- How a piece moves with a shot. `back`: how far. `frees`: it comes home even when the
-- magazine is empty, as the barrel does, where the bolt stays open.
type Run = { back: number, frees: boolean? }
-- The magazine: where the hand takes it, and the way it comes out.
type Magazine = { at: Vector3, out: Vector3 }
export type Look = {
	kind: string,
	gun: ItemKinds.Gun,
	hip: CFrame, -- in front of the eye when it is not aimed, in place of that in GunPose.luau
	runs: { [string]: Run },
	magazine: Magazine?,
	shells: { Vector3 }?, -- or, if it goes shell by shell, the way of the hand for each
	counter: { at: CFrame, size: Vector3 }, -- the number of rounds left
	flash: number?, -- how much of the fire in front there is, next to the plain gun's
}
-- Where each piece is, from where it rests. `stamp` changes when any of them does.
export type Pose = { stamp: number, at: { [string]: Vector3 } }

local LegendaryGuns = {}

-- On its left side, this far from the ground.
local function side(high: number): CFrame
	return CFrame.fromMatrix(Vector3.new(0, high, 0), Vector3.yAxis, -Vector3.zAxis, -Vector3.xAxis)
end

local LOOKS: { [string]: Look } = {
	-- The front half is the silencer and never moves. Only the short bolt behind it runs back.
	Vesper = {
		kind = "Sidearm",
		gun = {
			tip = Vector3.new(0, 0.47, -1.62), sight = 0.648, port = Vector3.new(0.11, 0.51, -0.25), support = Vector3.new(-0.1, -0.2, -0.12),
			slides = { "Bolt", "Counter" }, run = 0.235, rest = side(0.12),
		},
		hip = CFrame.new(0.58, -0.84, -1.7) * CFrame.Angles(math.rad(1.5), math.rad(4), 0),
		runs = { Bolt = { back = 0.235 }, Counter = { back = 0.235 } },
		magazine = { at = Vector3.new(-0.06, -0.62, 0.15), out = Vector3.new(0, -0.94, 0.28) },
		counter = { at = CFrame.new(0, 0.47, 0.389), size = Vector3.new(0.14, 0.107, 0.012) },
		flash = 0.35,
	},
	-- The whole barrel slides back into the body with each shot, and the bolt further back with it.
	Halberd = {
		kind = "Rifle",
		gun = {
			tip = Vector3.new(0, 0.405, -2.24), sight = 0.697, port = Vector3.new(0.09, 0.42, 0.65), support = Vector3.new(-0.03, 0.1, -0.98),
			slides = { "Carrier", "Barrel" }, run = 0.19, rest = side(0.2),
		},
		hip = CFrame.new(0.56, -0.86, -1.22) * CFrame.Angles(math.rad(1), math.rad(3.5), 0),
		runs = { Carrier = { back = 0.19 }, Barrel = { back = 0.085, frees = true } },
		magazine = { at = Vector3.new(-0.05, -0.66, 0.56), out = Vector3.new(-0.05, -0.95, 0.05) },
		counter = { at = CFrame.new(0, 0.627, 0.172), size = Vector3.new(0.085, 0.053, 0.03) },
	},
	-- The barrel lies under the tube. Six more shells are in the rack on its left.
	Breakwater = {
		kind = "Shotgun",
		gun = {
			tip = Vector3.new(0, 0.33, -2.34), sight = 0.661, port = Vector3.new(0.09, 0.335, -0.22), support = Vector3.new(-0.03, 0.1, -0.98),
			slides = { "Pump", "Bolt" }, run = 0.24, rest = side(0.2),
		},
		hip = CFrame.new(0.56, -0.84, -1.22) * CFrame.Angles(math.rad(1), math.rad(3.5), 0),
		runs = { Pump = { back = 0.24 }, Bolt = { back = 0.26 } },
		shells = { Vector3.new(-0.24, 0.24, -0.12), Vector3.new(-0.08, 0.06, -0.48) },
		counter = { at = CFrame.new(0, 0.56, 0.345), size = Vector3.new(0.1, 0.0765, 0.02) },
	},
}
LegendaryGuns.LOOKS = LOOKS

function LegendaryGuns.get(name: unknown): Look?
	return if type(name) == "string" then LOOKS[name] else nil
end

-- That of a gun as it is in a hand, or nil for any other.
function LegendaryGuns.of(model: Instance?): Look?
	return if model then LegendaryGuns.get(model:GetAttribute("Look")) else nil
end

-- The numbers of a gun as it is in a hand, whichever it is.
function LegendaryGuns.gun(model: Instance?, kind: string): ItemKinds.Gun?
	local look = LegendaryGuns.of(model)
	if look and look.kind == kind then
		return look.gun
	end
	local info = ItemKinds.Kinds[kind]
	return if info then info.gun else nil
end

-- LOADING -------------------------------------------------------------------------------

-- In seconds from the press, because the sounds come then (client/Sidearm.luau): the old one
-- is out at once, and the new one is in at 0.72.
local TAKEN, OUT, BACK, IN, HOME = 0.16, 0.34, 0.42, 0.72, 1.04

local function seconds(kind: string, isEmpty: boolean, reload: number): number
	local gun = Gunplay.GUNS[kind]
	return reload * (if isEmpty then gun.emptyReload else gun.reload)
end

-- How far out the magazine is, 0 to 1, so many seconds into it.
local function pulled(t: number): number
	return GunPose.smooth((t - TAKEN) / (OUT - TAKEN)) - GunPose.smooth((t - BACK) / (IN - BACK))
end

-- Where the left hand is, from the grip. In place of GunPose.support.
function LegendaryGuns.support(look: Look, slide: number, isEmpty: boolean, reload: number): Vector3
	local hold = look.gun.support
	local shells, magazine = look.shells, look.magazine
	if shells then
		-- On the pump, which it works. For a shell: to the rack, to the port under it, and back.
		hold += Vector3.new(0, 0, look.gun.run * slide)
		if reload <= 0 or reload >= 1 then
			return hold
		elseif reload < 0.35 then
			return hold:Lerp(shells[1], GunPose.smooth(reload / 0.35))
		elseif reload < 0.68 then
			return shells[1]:Lerp(shells[2], GunPose.smooth((reload - 0.35) / 0.33))
		end
		return shells[2]:Lerp(hold, GunPose.smooth((reload - 0.68) / 0.32))
	elseif magazine and reload > 0 and reload < 1 then
		local t = seconds(look.kind, isEmpty, reload)
		if t < TAKEN then
			return hold:Lerp(magazine.at, GunPose.smooth(t / TAKEN))
		elseif t < IN then
			return magazine.at + magazine.out * pulled(t)
		end
		return magazine.at:Lerp(hold, GunPose.smooth((t - IN) / (HOME - IN)))
	end
	return hold
end

-- Where its pieces are. `slide` is GunPose.slide for it, `isEmpty` and `reload` as there.
function LegendaryGuns.pose(look: Look, slide: number, since: number, isEmpty: boolean, reload: number): Pose
	local at: { [string]: Vector3 } = {}
	local stamp = slide
	for name, run in look.runs do
		local amount = if run.frees then GunPose.slide(look.kind, since, false, 1) else slide
		at[name] = Vector3.new(0, 0, run.back * amount)
		stamp += amount * 3
	end
	local magazine = look.magazine
	if magazine then
		local out = if reload > 0 and reload < 1 then pulled(seconds(look.kind, isEmpty, reload)) else 0
		at.Magazine = magazine.out * out
		stamp += out * 7
	end
	return { stamp = stamp, at = at }
end

return LegendaryGuns
