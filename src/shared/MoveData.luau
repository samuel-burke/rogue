--!strict
-- Every move a body makes, as short tables of joint angles. Nothing is
-- uploaded: client/Moves.luau plays them, and server/Moves.luau says who does
-- what. The numbers are for a blocky R15 body, in degrees.
--
-- A key is { seconds, { channel = value }, ease }. Between two keys that name a
-- channel it eases from one to the other. A channel no key names is left to
-- Roblox's own walk, idle or sit.
--
--   R W N          the hips on the root, the waist, the neck
--   RS RE RW       right shoulder, elbow, wrist (LS LE LW the left)
--   RH RK RA       right hip, knee, ankle (LH LK LA the left)
--   RP             moves the whole body from its root, in studs
--   RO LO          where each hand goes, from the target, in studs
--   RI LI          how much each hand goes there, 0 to 1
--
-- X is a bend: + lifts an arm or a leg forward, shuts an elbow and leans back.
-- - shuts a knee and leans forward. Y turns, + to the left. Z on the right
-- shoulder is + for outward, on the left -.

export type Frame = "World" | "Torso" | "Root"
export type Key = { any }
export type Move = {
	seconds: number,
	-- Goes round between these two until it is stopped.
	loop: NumberRange?,
	keys: { Key },
	-- What the hands' places are measured from: the target, the chest or the root.
	frame: Frame?,
	-- Turns to face the target. Only the player it belongs to does the turning.
	faces: boolean?,
	-- Goes on in the upper body while the legs walk. Otherwise walking ends it.
	walks: boolean?,
	-- Can be done in a seat.
	sits: boolean?,
	-- Puts the target this far above the root, whatever its own height.
	level: number?,
	-- Leans this many degrees toward the target.
	leans: number?,
	-- What the prop answers, and when (client/MoveProps.luau). The first is the beat.
	cues: { { any } }?,
	-- Something held in the right hand for as long as it lasts.
	tool: string?,
}

local MoveData = {}

local function v(x: number, y: number?, z: number?): Vector3
	return Vector3.new(x, y or 0, z or 0)
end
local ON, OFF = v(1), v(0)

local moves: { [string]: Move } = {}
MoveData.moves = moves

-- HITTING THINGS ---------------------------------------------------------------

local SMASH: { Key } = {
	{ 0, { RS = v(35, 0, 10), RE = v(40), LS = v(20, 0, -8), LE = v(30), W = OFF, N = OFF, RI = OFF, RO = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	{ 0.17, { RS = v(168, 0, 14), RE = v(75), LS = v(55, 0, -14), LE = v(45), W = v(9, -30), N = v(-4, 24), RI = OFF, RH = v(-14), RK = v(-12), LH = v(20), LK = v(-14) }, "out" },
	{ 0.28, { RS = v(78, 0, -14), RE = v(12), LS = v(10, 0, -24), LE = v(40), W = v(-20, 24), N = v(8, -16), RI = ON, RH = v(-26), RK = v(-14), LH = v(38), LK = v(-40) }, "in" },
	{ 0.34, { RS = v(98, 0, 0), RE = v(48), W = v(-8, 12), RI = OFF, LH = v(30), LK = v(-30) }, "out" },
	{ 0.75, { RS = v(35, 0, 10), RE = v(40), LS = v(20, 0, -8), LE = v(30), W = OFF, N = OFF, RI = OFF, RO = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
}
moves.Smash = { seconds = 0.75, keys = SMASH, faces = true, walks = true, cues = { { 0.28, "Hit" } } }
moves.SmashGlass = { seconds = 0.75, keys = SMASH, faces = true, walks = true, cues = { { 0.28, "Glass" } } }
-- Blow after blow, for a prompt that is held.
moves.SmashHold = { seconds = 0.75, loop = NumberRange.new(0, 0.75), keys = SMASH, faces = true, cues = { { 0.28, "Hit" } } }

moves.Swat = {
	seconds = 0.44, walks = true,
	-- The server has already counted it, so the blow lands almost at once.
	cues = { { 0.09, "Swat" } },
	keys = {
		{ 0, { RS = v(150, 0, 40), RE = v(50), LS = v(30, 0, -30), LE = v(40), W = v(6, -34), N = v(0, 26), RI = OFF } },
		{ 0.09, { RS = v(98, 0, -8), RE = v(8), W = v(-12, 26), N = v(4, -16), RI = v(0.9) }, "in" },
		{ 0.2, { RS = v(48, 0, -36), RE = v(28), LS = v(6, 0, -40), W = v(-18, 40), RI = OFF }, "out" },
		{ 0.44, { RS = v(25, 0, 5), RE = v(30), LS = v(12, 0, -8), LE = v(25), W = OFF, N = OFF } },
	},
}

-- DOORS --------------------------------------------------------------------------

moves.Pry = {
	seconds = 1.3, loop = NumberRange.new(0.2, 1.3), faces = true,
	cues = { { 0.75, "Creak" } },
	keys = {
		{ 0, { RS = v(60, 0, 0), RE = v(30), LS = v(60, 0, 10), LE = v(30), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.1, 0.1, 0.3), LO = v(-0.1, -0.15, 0.6), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.2, { RS = v(68, 0, -8), RE = v(30), LS = v(60, 0, 20), LE = v(35), W = v(-14, 8), N = v(6), RI = ON, LI = ON, RO = v(0.1, 0.1, 0.25), LO = v(-0.1, -0.15, 0.55), RH = v(-24), RK = v(-20), RA = v(18), LH = v(38), LK = v(-46), LA = v(8) } },
		{ 0.75, { RS = v(52, 0, -8), RE = v(66), LS = v(46, 0, 20), LE = v(66), W = v(12, -14), N = v(-8), RO = v(0.55, 0.05, 0.75), LO = v(0.2, -0.2, 0.95), RH = v(8), RK = v(-52), RA = v(28), LH = v(48), LK = v(-24), LA = v(-10) }, "out" },
		{ 0.95, { W = v(9, -12), RO = v(0.48, 0.1, 0.66), LO = v(0.14, -0.15, 0.88) } },
		{ 1.3, { RS = v(68, 0, -8), RE = v(30), LS = v(60, 0, 20), LE = v(35), W = v(-14, 8), N = v(6), RI = ON, LI = ON, RO = v(0.1, 0.1, 0.25), LO = v(-0.1, -0.15, 0.55), RH = v(-24), RK = v(-20), RA = v(18), LH = v(38), LK = v(-46), LA = v(8) } },
	},
}
moves.PryOpen = {
	seconds = 0.9, walks = true, cues = { { 0.1, "Break" } },
	keys = {
		{ 0, { RS = v(55, 0, -8), RE = v(60), LS = v(50, 0, 18), LE = v(60), W = v(6, -10), N = OFF, RI = v(0.8), LI = v(0.8), RO = v(0.4, 0, 0.6), LO = v(0.1, -0.2, 0.9), RH = v(8), RK = v(-46), LH = v(44), LK = v(-24) } },
		{ 0.14, { RS = v(48, 0, 30), RE = v(80), LS = v(40, 0, -6), LE = v(70), W = v(22, -36), N = v(-6, 20), RI = OFF, LI = OFF, RH = v(-6), RK = v(-36), LH = v(34), LK = v(-10) }, "in" },
		{ 0.42, { RS = v(34, 0, 26), RE = v(50), LS = v(20, 0, -20), LE = v(36), W = v(8, -20), N = v(0, 14), RH = v(-20), RK = v(-14), LH = v(18), LK = v(-14) }, "out" },
		{ 0.9, { RS = v(15, 0, 5), RE = v(20), LS = v(8, 0, -5), LE = v(15), W = OFF, N = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	},
}
-- Bare hands on a door that will not move.
moves.TryDoor = {
	seconds = 0.9, loop = NumberRange.new(0.15, 0.9), faces = true, cues = { { 0.4, "Rattle" }, { 0.58, "Rattle" } },
	keys = {
		{ 0, { RS = v(60), RE = v(30), LS = v(20, 0, -10), LE = v(30), W = OFF, RI = OFF, RO = v(0, 0, 0.15), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.15, { RS = v(66, 0, -6), RE = v(30), LS = v(70, 0, -14), LE = v(40), W = v(-8, 10), RI = ON, RO = v(0, 0, 0.15), RH = v(-14), RK = v(-14), LH = v(22), LK = v(-24) } },
		{ 0.4, { RE = v(60), LS = v(60, 0, -14), W = v(10, -10), RO = v(0, 0, 0.4) }, "out" },
		{ 0.48, { W = v(2, -2), RO = v(0, 0, 0.15) } },
		{ 0.58, { W = v(10, -10), RO = v(0, 0, 0.4) }, "out" },
		{ 0.9, { RS = v(66, 0, -6), RE = v(30), LS = v(70, 0, -14), LE = v(40), W = v(-8, 10), RI = ON, RO = v(0, 0, 0.15), RH = v(-14), RK = v(-14), LH = v(22), LK = v(-24) } },
	},
}
-- Hand on it, and swing it wide.
moves.OpenDoor = {
	seconds = 1, faces = true, walks = true, cues = { { 0.3, "Open" } },
	keys = {
		{ 0, { RS = v(20), RE = v(30), W = OFF, N = OFF, RI = OFF, RO = v(0, 0, 0.1), RW = OFF } },
		{ 0.2, { RS = v(70, 0, -4), RE = v(25), W = v(-8, 10), N = v(-4), RI = ON, RO = v(0, 0, 0.1), RW = OFF }, "out" },
		{ 0.3, { RW = v(0, 0, 40), RO = v(0, -0.12, 0.1) } },
		{ 0.62, { RS = v(48, 0, 44), RE = v(60), W = v(6, -24), N = v(0, 14), RI = v(0.8), RO = v(1.1, -0.1, 1.2), RW = OFF } },
		{ 1, { RS = v(12), RE = v(16), W = OFF, N = OFF, RI = OFF } },
	},
}
-- The same, one-handed and lighter.
moves.OpenLocker = {
	seconds = 0.8, faces = true, walks = true, cues = { { 0.24, "Open" } },
	keys = {
		{ 0, { RS = v(20), RE = v(30), W = OFF, N = OFF, RI = OFF, RO = v(0, 0, 0.1) } },
		{ 0.18, { RS = v(74, 0, -6), RE = v(24), W = v(-6, 8), N = v(-6), RI = ON, RO = v(0, 0, 0.1) }, "out" },
		{ 0.5, { RS = v(56, 0, 40), RE = v(56), W = v(2, -16), RI = v(0.8), RO = v(0.8, 0, 0.9) } },
		{ 0.8, { RS = v(12), RE = v(16), W = OFF, N = OFF, RI = OFF } },
	},
}
moves.TapCard = {
	seconds = 0.6, faces = true, walks = true, cues = { { 0.2, "Tap" } },
	keys = {
		{ 0, { RS = v(20), RE = v(40), W = OFF, N = OFF, RI = OFF, RO = v(0, 0, 0.3) } },
		{ 0.2, { RS = v(80, 0, -6), RE = v(20), W = v(-5, 12), N = v(-4), RI = ON, RO = v(0, 0, 0.1) }, "out" },
		{ 0.34, { RS = v(80, 0, -6), RE = v(24), RI = ON, RO = v(0, -0.1, 0.12) } },
		{ 0.6, { RS = v(10), RE = v(16), W = OFF, N = OFF, RI = OFF } },
	},
}
moves.Press = {
	seconds = 0.5, faces = true, walks = true, sits = true, cues = { { 0.16, "Press" } },
	keys = {
		{ 0, { RS = v(20), RE = v(50), W = OFF, RI = OFF, RO = v(0, 0, 0.35), RW = OFF } },
		{ 0.16, { RS = v(78, 0, -6), RE = v(14), W = v(-8, 14), RI = ON, RO = OFF, RW = v(30) }, "in" },
		{ 0.24, { RI = ON, RO = v(0, 0, 0.05) } },
		{ 0.5, { RS = v(10), RE = v(16), W = OFF, RI = OFF, RO = v(0, 0, 0.3), RW = OFF } },
	},
}

-- Both palms on the garage door, and everything behind them.
moves.BraceDoor = {
	seconds = 1.6, loop = NumberRange.new(0.2, 1.6), faces = true, level = 0.7,
	keys = {
		{ 0, { RS = v(80, 0, 0), RE = v(30), LS = v(80, 0, 0), LE = v(30), W = OFF, N = OFF, R = OFF, RI = OFF, LI = OFF, RO = v(0.8), LO = v(-0.8), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.2, { RS = v(88, 0, 6), RE = v(26), LS = v(88, 0, -6), LE = v(26), W = v(-8), N = v(14), R = v(-14), RI = ON, LI = ON, RO = v(0.8), LO = v(-0.8), RH = v(-26), RK = v(-10), RA = v(24), LH = v(52), LK = v(-62), LA = v(14) } },
		{ 0.9, { W = v(-11), R = v(-16), N = v(17), RK = v(-14), LH = v(56), LK = v(-66) } },
		{ 1.6, { RS = v(88, 0, 6), RE = v(26), LS = v(88, 0, -6), LE = v(26), W = v(-8), N = v(14), R = v(-14), RI = ON, LI = ON, RO = v(0.8), LO = v(-0.8), RH = v(-26), RK = v(-10), RA = v(24), LH = v(52), LK = v(-62), LA = v(14) } },
	},
}
-- What each blow does to them.
moves.BraceJolt = {
	seconds = 0.6, walks = true,
	keys = {
		{ 0, { W = v(-8), N = v(14), RE = v(30), LE = v(30) } },
		{ 0.06, { W = v(18, 8), N = v(-18), RE = v(85), LE = v(85) }, "out" },
		{ 0.24, { W = v(-14, -3), N = v(18), RE = v(20), LE = v(20) } },
		{ 0.6, { W = v(-8), N = v(14), RE = v(28), LE = v(28) } },
	},
}

-- WHEELS, LEVERS, SWITCHES ------------------------------------------------------

-- The wheels turn to the left as you face them. One hand pulls while the other
-- goes back for a new grip.
moves.TurnWheel = {
	seconds = 1.4, loop = NumberRange.new(0, 1.4), faces = true, cues = { { 0.2, "Squeal" }, { 0.9, "Squeal" } },
	keys = {
		{ 0, { RS = v(70, 0, 6), RE = v(40), LS = v(90, 0, 0), LE = v(30), W = v(-6, 10), N = OFF, RI = ON, LI = ON, RO = v(1.05, -0.55, 0.1), LO = v(-0.2, 1.1, 0.1), RH = v(-16), RK = v(-20), LH = v(24), LK = v(-34) } },
		{ 0.35, { RO = v(1.15, 0.45, 0.1), LO = v(-1, 0.55, 0.1), W = v(-8, 0) } },
		{ 0.7, { RS = v(96, 0, 0), RE = v(26), LS = v(60, 0, -8), LE = v(50), RO = v(0.2, 1.1, 0.1), LO = v(-1.05, -0.55, 0.1), W = v(-4, -10), RK = v(-26), LK = v(-28) } },
		{ 1.05, { RO = v(0.85, 0.35, 0.5), LO = v(-0.7, 0.35, 0.5), W = v(-3, 0) } },
		{ 1.4, { RS = v(70, 0, 6), RE = v(40), LS = v(90, 0, 0), LE = v(30), RI = ON, LI = ON, RO = v(1.05, -0.55, 0.1), LO = v(-0.2, 1.1, 0.1), W = v(-6, 10), RK = v(-20), LK = v(-34) } },
	},
}
moves.TurnDial = {
	seconds = 1.1, loop = NumberRange.new(0, 1.1), faces = true, level = 0.7,
	keys = {
		{ 0, { RS = v(70), RE = v(35), LS = v(66), LE = v(40), W = v(-6, 4), N = v(-6), RI = ON, LI = ON, RO = v(0.55, 0.1), LO = v(-0.6, -0.1), RW = v(0, 0, -40), LW = OFF } },
		{ 0.5, { RW = v(0, 0, 45), RO = v(0.55, 0.16), LO = v(-0.6, 0.2), LW = v(0, 0, -30), W = v(-7, -4), N = v(-6, 12) } },
		{ 1.1, { RW = v(0, 0, -40), RO = v(0.55, 0.1), LO = v(-0.6, -0.1), LW = OFF, W = v(-6, 4), N = v(-6), RI = ON, LI = ON, RS = v(70), RE = v(35), LS = v(66), LE = v(40) } },
	},
}

local PULL: { Key } = {
	{ 0, { RS = v(60), RE = v(30), LS = v(20, 0, -8), LE = v(30), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.1, 0.5, 0.1), LO = v(-0.15, 0.2, 0.2), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	{ 0.14, { RS = v(96), RE = v(20), LS = v(80, 0, 10), LE = v(30), W = v(-6, 10), N = v(-4), RI = ON, LI = v(0.9), RO = v(0.1, 0.6, 0.1), LO = v(-0.15, 0.35, 0.2), RH = v(-12), RK = v(-10), LH = v(20), LK = v(-22) }, "out" },
	{ 0.42, { RS = v(50), RE = v(40), LS = v(46, 0, 12), LE = v(46), W = v(-24, 2), N = v(10), RO = v(0.1, -0.75, 0.4), LO = v(-0.15, -0.55, 0.5), RH = v(4), RK = v(-48), LH = v(50), LK = v(-60) }, "in" },
	{ 0.58, { W = v(-20, 2), RI = ON, LI = v(0.9), RO = v(0.1, -0.7, 0.4), LO = v(-0.15, -0.5, 0.5) } },
	{ 0.95, { RS = v(12), RE = v(18), LS = v(8), LE = v(15), W = OFF, N = OFF, RI = OFF, LI = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
}
moves.PullLever = { seconds = 0.95, keys = PULL, faces = true, walks = true, cues = { { 0.42, "Lever" } } }
moves.WorkLevers = {
	seconds = 1.5, loop = NumberRange.new(0, 1.5), faces = true, level = 0.6,
	cues = { { 0.36, "Click" }, { 1.1, "Click" } },
	keys = {
		{ 0, { RS = v(84), RE = v(24), LS = v(60), LE = v(40), W = v(-6, 8), N = v(-4), RI = ON, LI = ON, RO = v(0.6, 0.7), LO = v(-0.6, -0.2) } },
		{ 0.36, { RO = v(0.6, -0.3, 0.1), W = v(-12, 4), RS = v(60), RE = v(36) }, "in" },
		{ 0.72, { LO = v(-0.6, 0.7), LS = v(84), LE = v(24), W = v(-6, -8) } },
		{ 1.1, { LO = v(-0.6, -0.2, 0.1), LS = v(60), LE = v(40), W = v(-12, -4), RO = v(0.6, -0.1, 0.2) }, "in" },
		{ 1.5, { RS = v(84), RE = v(24), W = v(-6, 8), RO = v(0.6, 0.7), LO = v(-0.6, -0.2), RI = ON, LI = ON } },
	},
}
-- A breaker thrown up from below. The lever goes over with the first push.
moves.ThrowUp = {
	seconds = 0.6, faces = true, walks = true, cues = { { 0.1, "Throw" } },
	keys = {
		{ 0, { RS = v(50), RE = v(40), W = v(-12, 6), RI = ON, RO = v(0, -0.5, 0.2), RH = v(4), RK = v(-36), LH = v(34), LK = v(-44) } },
		{ 0.12, { RS = v(124), RE = v(16), W = v(8, 10), N = v(8), RI = ON, RO = v(0, 0.6, 0.2), RH = v(-8), RK = v(-6), LH = v(12), LK = v(-12) }, "in" },
		{ 0.25, { W = v(6, 8), RI = ON, RO = v(0, 0.6, 0.2) } },
		{ 0.6, { RS = v(12), RE = v(16), W = OFF, N = OFF, RI = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	},
}
-- One end of the hand pump, down and up again.
moves.Pump = {
	seconds = 1.1, loop = NumberRange.new(0, 1.1), faces = true, level = 0.4,
	keys = {
		{ 0, { RS = v(90), RE = v(30), LS = v(90), LE = v(30), W = v(-4), N = OFF, RI = ON, LI = ON, RO = v(0.3, 0.6), LO = v(-0.3, 0.6), RH = v(-8), RK = v(-14), LH = v(20), LK = v(-22) } },
		{ 0.45, { RS = v(50), RE = v(24), LS = v(50), LE = v(24), W = v(-28), N = v(16), RO = v(0.3, -0.7), LO = v(-0.3, -0.7), RH = v(0), RK = v(-46), LH = v(46), LK = v(-56) }, "in" },
		{ 1.1, { RS = v(90), RE = v(30), LS = v(90), LE = v(30), W = v(-4), N = OFF, RI = ON, LI = ON, RO = v(0.3, 0.6), LO = v(-0.3, 0.6), RH = v(-8), RK = v(-14), LH = v(20), LK = v(-22) } },
	},
}
-- All of the body's weight on a switch that wants to come back up.
moves.HoldDown = {
	seconds = 0.9, loop = NumberRange.new(0.25, 0.9), faces = true, cues = { { 0.2, "Lever" } },
	keys = {
		{ 0, { RS = v(90), RE = v(20), LS = v(90), LE = v(20), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.25, 0.2, 0), LO = v(-0.25, 0.2, 0), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.25, { RS = v(62, 0, -6), RE = v(14), LS = v(62, 0, 6), LE = v(14), W = v(-26), N = v(20), RI = ON, LI = ON, RO = v(0.25, -0.75, 0), LO = v(-0.25, -0.75, 0), RH = v(-10), RK = v(-36), LH = v(48), LK = v(-52) } },
		{ 0.55, { W = v(-23), RO = v(0.25, -0.67, 0), LO = v(-0.25, -0.69, 0), N = v(16) } },
		{ 0.72, { W = v(-27), RO = v(0.25, -0.78, 0), LO = v(-0.25, -0.76, 0) } },
		{ 0.9, { RS = v(62, 0, -6), RE = v(14), LS = v(62, 0, 6), LE = v(14), W = v(-26), N = v(20), RI = ON, LI = ON, RO = v(0.25, -0.75, 0), LO = v(-0.25, -0.75, 0), RH = v(-10), RK = v(-36), LH = v(48), LK = v(-52) } },
	},
}
-- A key held round, one hand on the console, looking over at the other key.
moves.HoldKey = {
	seconds = 1.2, loop = NumberRange.new(0.25, 1.2), faces = true, level = 0.6,
	keys = {
		{ 0, { RS = v(70), RE = v(30), LS = v(60), LE = v(40), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.3, 0), LO = v(-0.8, -0.3), RW = OFF } },
		{ 0.25, { RI = ON, LI = v(0.9), RW = v(0, 0, 60), W = v(-10, 6), N = v(0, 6), RO = v(0.3, 0), LO = v(-0.8, -0.3) } },
		{ 0.8, { RW = v(0, 0, 66), W = v(-11, 7), N = v(0, 28) } },
		{ 1.2, { RS = v(70), RE = v(30), LS = v(60), LE = v(40), RI = ON, LI = v(0.9), RW = v(0, 0, 60), W = v(-10, 6), N = v(0, 6), RO = v(0.3, 0), LO = v(-0.8, -0.3) } },
	},
}
moves.Screw = {
	seconds = 0.7, loop = NumberRange.new(0, 0.7), faces = true,
	keys = {
		{ 0, { RS = v(66, 0, -4), RE = v(34), LS = v(60, 0, 10), LE = v(40), W = v(-14, 8), N = v(-10), RI = ON, LI = v(0.9), RO = v(0, 0, 0.35), LO = v(-0.5, 0.1, 0.1), RW = v(0, 60, 0), RH = v(-6), RK = v(-48), LH = v(44), LK = v(-56) } },
		{ 0.42, { RW = v(0, -70, 0), RO = v(0, 0, 0.3), W = v(-16, 6) } },
		{ 0.7, { RS = v(66, 0, -4), RE = v(34), LS = v(60, 0, 10), LE = v(40), W = v(-14, 8), N = v(-10), RI = ON, LI = v(0.9), RO = v(0, 0, 0.35), LO = v(-0.5, 0.1, 0.1), RW = v(0, 60, 0), RH = v(-6), RK = v(-48), LH = v(44), LK = v(-56) } },
	},
}

-- CABLES AND PLUGS --------------------------------------------------------------

moves.Cut = {
	seconds = 0.95, faces = true, walks = true, tool = "Cutters", cues = { { 0.36, "Snip" } },
	keys = {
		{ 0, { RS = v(40), RE = v(50), LS = v(40), LE = v(50), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.45, -0.15, 0.5), LO = v(-0.45, -0.15, 0.5) } },
		{ 0.22, { RS = v(74), RE = v(26), LS = v(74), LE = v(26), W = v(-10), N = v(-8), RI = ON, LI = ON, RO = v(0.45, -0.1, 0.35), LO = v(-0.45, -0.1, 0.35) }, "out" },
		{ 0.36, { RO = v(0.12, -0.1, 0.35), LO = v(-0.12, -0.1, 0.35), W = v(-15), RI = ON, LI = ON }, "in" },
		-- It gives, and the shoulders come back.
		{ 0.46, { RS = v(60), RE = v(60), LS = v(60), LE = v(60), W = v(7), N = v(-14), RI = v(0.5), LI = v(0.5), RO = v(0.2, 0.1, 0.8), LO = v(-0.2, 0.1, 0.8) }, "out" },
		{ 0.95, { RS = v(12), RE = v(20), LS = v(12), LE = v(20), W = OFF, N = OFF, RI = OFF, LI = OFF } },
	},
}
-- Head down in a panel of wires.
moves.WorkWires = {
	seconds = 1.7, loop = NumberRange.new(0, 1.7), faces = true, level = 0.7, tool = "Cutters", cues = { { 0.5, "Spark" } },
	keys = {
		{ 0, { RS = v(70), RE = v(36), LS = v(70), LE = v(36), W = v(-10, 5), N = v(-10), RI = ON, LI = ON, RO = v(0.35, 0.2, 0.3), LO = v(-0.35, 0, 0.15), RW = OFF, LW = OFF } },
		{ 0.4, { RO = v(0.1, 0.05, 0.25), LO = v(-0.3, 0, 0.12), W = v(-14, 2) } },
		{ 0.5, { RO = v(0.12, 0.05, 0.2), RW = v(24) }, "in" },
		{ 0.8, { RO = v(0.45, -0.15, 0.4), RW = OFF, LO = v(-0.05, 0.35, 0.12), W = v(-9, -4), N = v(-6, -8) } },
		{ 1.25, { LO = v(-0.45, -0.1, 0.15), LW = v(0, 40), RO = v(0.3, 0.1, 0.35), N = v(-10, 6) } },
		{ 1.7, { RS = v(70), RE = v(36), LS = v(70), LE = v(36), W = v(-10, 5), N = v(-10), RI = ON, LI = ON, RO = v(0.35, 0.2, 0.3), LO = v(-0.35, 0, 0.15), LW = OFF } },
	},
}
moves.PlugIn = {
	seconds = 1, faces = true, walks = true, cues = { { 0.34, "PlugIn" } },
	keys = {
		{ 0, { RS = v(50), RE = v(80), LS = v(50), LE = v(80), W = v(4), N = OFF, RI = v(0.6), LI = v(0.6), RO = v(0.3, 0.1, 1.3), LO = v(-0.3, 0, 1.4), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.16, { W = v(8), RI = ON, LI = ON, RO = v(0.3, 0.1, 1.2), LO = v(-0.3, 0, 1.3), RH = v(-10), RK = v(-26), LH = v(26), LK = v(-22) } },
		{ 0.34, { RS = v(76), RE = v(10), LS = v(76), LE = v(10), W = v(-20), N = v(12), RO = v(0.3, 0.1, 0.3), LO = v(-0.3, 0, 0.4), RH = v(-34), RK = v(-10), LH = v(46), LK = v(-52) }, "in" },
		{ 0.55, { W = v(-17), RI = ON, LI = ON, RO = v(0.3, 0.1, 0.34), LO = v(-0.3, 0, 0.44), RH = v(-32), LH = v(44), LK = v(-50) } },
		{ 1, { RS = v(14), RE = v(24), LS = v(14), LE = v(24), W = OFF, N = OFF, RI = OFF, LI = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	},
}
-- Set the feet, heave, and it lets go all at once.
moves.PullOut = {
	seconds = 1.5, faces = true, walks = true, cues = { { 0.5, "PlugOut" } },
	keys = {
		{ 0, { RS = v(60), RE = v(30), LS = v(60), LE = v(30), W = OFF, N = OFF, R = OFF, RI = OFF, LI = OFF, RO = v(0.25, 0.1, 0.3), LO = v(-0.25, 0, 0.35), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.15, { RS = v(74), RE = v(14), LS = v(74), LE = v(14), W = v(-16), N = v(8), RI = ON, LI = ON, RH = v(-12), RK = v(-30), LH = v(40), LK = v(-40), RO = v(0.25, 0.1, 0.3), LO = v(-0.25, 0, 0.35) }, "out" },
		{ 0.4, { W = v(8), N = v(-4), R = v(8), RO = v(0.25, 0.1, 0.5), LO = v(-0.25, 0, 0.55), RH = v(12), RK = v(-58), LH = v(56), LK = v(-28), LA = v(-18) } },
		{ 0.5, { RS = v(56), RE = v(80), LS = v(56), LE = v(80), W = v(18), RI = v(0.7), LI = v(0.7), RO = v(0.25, 0.2, 1.4), LO = v(-0.25, 0.1, 1.5) }, "in" },
		{ 0.68, { RS = v(64, 0, 40), RE = v(50), LS = v(64, 0, -40), LE = v(50), W = v(24, 8), N = v(-16), R = v(10), RI = OFF, LI = OFF, RH = v(-34), RK = v(-12), LH = v(30), LK = v(-14), LA = OFF }, "out" },
		{ 0.95, { RS = v(40, 0, 30), LS = v(40, 0, -30), RE = v(36), LE = v(36), W = v(-10, -4), N = v(6), R = v(-4), RH = v(20), RK = v(-30), LH = v(-22), LK = v(-16) } },
		{ 1.5, { RS = v(10), RE = v(16), LS = v(10), LE = v(16), W = OFF, N = OFF, R = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
	},
}
moves.Tug = {
	seconds = 1, loop = NumberRange.new(0.2, 1), faces = true, cues = { { 0.6, "Rattle" } },
	keys = {
		{ 0, { RS = v(60), RE = v(30), LS = v(60), LE = v(30), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.2, 0.1, 0.2), LO = v(-0.2, 0, 0.25), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.2, { RS = v(74), RE = v(18), LS = v(74), LE = v(18), W = v(-12), N = v(6), RI = ON, LI = ON, RO = v(0.2, 0.1, 0.2), LO = v(-0.2, 0, 0.25), RH = v(-8), RK = v(-34), LH = v(42), LK = v(-40) } },
		{ 0.6, { W = v(12), N = v(-6), RE = v(46), LE = v(46), RO = v(0.2, 0.1, 0.4), LO = v(-0.2, 0, 0.45), RH = v(10), RK = v(-56), LH = v(54), LK = v(-28) }, "out" },
		{ 1, { RS = v(74), RE = v(18), LS = v(74), LE = v(18), W = v(-12), N = v(6), RI = ON, LI = ON, RO = v(0.2, 0.1, 0.2), LO = v(-0.2, 0, 0.25), RH = v(-8), RK = v(-34), LH = v(42), LK = v(-40) } },
	},
}
-- One plug after another out of a frame.
moves.WorkPlugs = {
	seconds = 1.6, loop = NumberRange.new(0, 1.6), faces = true, level = 0.8, cues = { { 0.55, "Spark" } },
	keys = {
		{ 0, { RS = v(80), RE = v(20), LS = v(70), LE = v(34), W = v(-10, 12), N = v(-4), RI = ON, LI = v(0.9), RO = v(0.4, 0.3), LO = v(-0.7, -0.2) } },
		{ 0.4, { RO = v(0.4, 0.25, 0.1), W = v(-6, 6) } },
		{ 0.55, { RE = v(80), RO = v(0.7, 0.1, 1), W = v(8, -18), N = v(0, 10) }, "in" },
		{ 0.95, { RO = v(0.2, -0.3, 0.5), W = v(-4, 0), N = v(-6, -6), LO = v(-0.5, 0.1) } },
		{ 1.6, { RS = v(80), RE = v(20), RI = ON, LI = v(0.9), RO = v(0.4, 0.3), LO = v(-0.7, -0.2), W = v(-10, 12), N = v(-4) } },
	},
}

-- AT A CONSOLE -------------------------------------------------------------------

moves.Type = {
	seconds = 0.96, loop = NumberRange.new(0, 0.96), faces = true, walks = true, level = 0.25,
	keys = {
		{ 0, { RS = v(52), RE = v(44), LS = v(52), LE = v(44), W = v(-8), N = v(-8), RI = ON, LI = ON, RO = v(0.35, 0.02), LO = v(-0.4, 0.16) } },
		{ 0.12, { RO = v(0.45, 0.17), LO = v(-0.4, 0.02) } },
		{ 0.24, { RO = v(0.3, 0.02), LO = v(-0.5, 0.17) } },
		{ 0.36, { RO = v(0.5, 0.17), LO = v(-0.3, 0.02), W = v(-9, 3), N = v(-4, -4) } },
		{ 0.48, { RO = v(0.5, 0.02), LO = v(-0.45, 0.16) } },
		{ 0.6, { RO = v(0.25, 0.2), LO = v(-0.55, 0.02) } },
		{ 0.72, { RO = v(0.25, 0.02), LO = v(-0.35, 0.16), N = v(6, 4) } },
		{ 0.84, { RO = v(0.4, 0.17), LO = v(-0.35, 0.02) } },
		{ 0.96, { RO = v(0.35, 0.02), LO = v(-0.4, 0.16), W = v(-8), N = v(-8), RI = ON, LI = ON, RS = v(52), RE = v(44), LS = v(52), LE = v(44) } },
	},
}
-- A few keys, then away.
moves.TypeOnce = {
	seconds = 0.8, faces = true, walks = true, sits = true, level = 0.25, cues = { { 0.16, "Tap" } },
	keys = {
		{ 0, { RS = v(20), RE = v(40), LS = v(20), LE = v(40), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.35, 0.2), LO = v(-0.4, 0.2) } },
		{ 0.16, { RS = v(56), RE = v(40), LS = v(56), LE = v(40), W = v(-9), N = v(-9), RI = ON, LI = ON, RO = v(0.35, 0), LO = v(-0.4, 0.2) }, "out" },
		{ 0.28, { RO = v(0.45, 0.17), LO = v(-0.4, 0) } },
		{ 0.4, { RI = ON, LI = ON, RO = v(0.25, 0), LO = v(-0.5, 0.17), W = v(-9), N = v(-9) } },
		{ 0.8, { RS = v(10), RE = v(16), LS = v(10), LE = v(16), W = OFF, N = OFF, RI = OFF, LI = OFF } },
	},
}
-- A page held up to read aloud.
moves.Read = {
	seconds = 3, loop = NumberRange.new(0.3, 3), walks = true, frame = "Root",
	keys = {
		{ 0, { RS = v(40), RE = v(70), LS = v(40), LE = v(70), N = OFF, W = OFF, RI = OFF, LI = OFF, RO = v(0.4, 0.5, -1.3), LO = v(-0.4, 0.5, -1.3) } },
		{ 0.3, { RI = ON, LI = ON, N = v(-14), W = v(3) } },
		{ 1.6, { N = v(-20, 5), RO = v(0.4, 0.55, -1.3), LO = v(-0.4, 0.53, -1.3) } },
		{ 3, { RS = v(40), RE = v(70), LS = v(40), LE = v(70), RI = ON, LI = ON, N = v(-14), W = v(3), RO = v(0.4, 0.5, -1.3), LO = v(-0.4, 0.5, -1.3) } },
	},
}

-- CARRYING ----------------------------------------------------------------------

moves.PickUp = {
	seconds = 0.7, faces = true, walks = true, sits = false, cues = { { 0.2, "Grab" } },
	keys = {
		{ 0, { RS = v(20), RE = v(20), LS = v(5, 0, -8), LE = v(20), W = OFF, N = OFF, R = OFF, RI = OFF, RO = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.2, { RS = v(70, 0, 0), RE = v(10), LS = v(-20, 0, -20), LE = v(30), W = v(-34, 12), N = v(12), R = v(-16), RI = ON, RH = v(30), RK = v(-84), RA = v(30), LH = v(88), LK = v(-84), LA = v(14) }, "out" },
		{ 0.3, { RI = ON, W = v(-32, 12), R = v(-14), RH = v(30), RK = v(-84), LH = v(88), LK = v(-84) } },
		{ 0.7, { RS = v(20), RE = v(40), LS = v(5, 0, -5), LE = v(15), W = OFF, N = OFF, R = OFF, RI = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
	},
}
moves.SetDown = {
	seconds = 0.7, walks = true, frame = "Root",
	keys = {
		{ 0, { RS = v(30), RE = v(50), W = OFF, N = OFF, R = OFF, RI = OFF, RO = v(0.6, -1.9, -2), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.22, { RS = v(60), RE = v(12), W = v(-34, 10), N = v(12), R = v(-14), RI = v(0.9), RH = v(30), RK = v(-84), RA = v(30), LH = v(86), LK = v(-84), LA = v(14) } },
		{ 0.7, { RS = v(8), RE = v(14), W = OFF, N = OFF, R = OFF, RI = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
	},
}
-- Squat and lift with both arms. What is lifted is already against the chest.
moves.Lift = {
	seconds = 0.6, walks = true, frame = "Torso", cues = { { 0.05, "Grab" } },
	keys = {
		{ 0, { RS = v(50), RE = v(40), LS = v(50), LE = v(40), W = v(-30), N = v(16), RI = v(0.8), LI = v(0.8), RO = v(0.7, -0.5, -1.3), LO = v(-0.7, -0.5, -1.3), RH = v(66), RK = v(-88), LH = v(74), LK = v(-88), RA = v(22), LA = v(14) } },
		{ 0.3, { W = v(-10), RI = ON, LI = ON, RH = v(34), RK = v(-46), LH = v(40), LK = v(-46), RA = v(12), LA = v(8) } },
		{ 0.6, { RS = v(48), RE = v(44), LS = v(48), LE = v(44), W = v(8), N = v(-4), RI = ON, LI = ON, RO = v(0.7, -0.5, -1.3), LO = v(-0.7, -0.5, -1.3), RH = v(6), RK = v(-12), LH = v(8), LK = v(-12), RA = OFF, LA = OFF } },
	},
}
moves.CarryHeavy = {
	seconds = 1.2, loop = NumberRange.new(0, 1.2), walks = true, frame = "Torso",
	keys = {
		{ 0, { RS = v(48), RE = v(44), LS = v(48), LE = v(44), W = v(8, 2), N = v(-4), RI = ON, LI = ON, RO = v(0.7, -0.5, -1.3), LO = v(-0.7, -0.5, -1.3) } },
		{ 0.6, { W = v(10, -2), N = v(-6) } },
		{ 1.2, { RS = v(48), RE = v(44), LS = v(48), LE = v(44), W = v(8, 2), N = v(-4), RI = ON, LI = ON, RO = v(0.7, -0.5, -1.3), LO = v(-0.7, -0.5, -1.3) } },
	},
}
moves.TakeDown = {
	seconds = 0.5, walks = true, frame = "Torso", cues = { { 0.05, "Grab" } },
	keys = {
		{ 0, { RS = v(80), RE = v(20), LS = v(70), LE = v(30), W = v(-6), RI = OFF, LI = v(0.6), RO = v(1.15, 0.05, -0.8), LO = v(0.2, -0.3, -1.3) } },
		{ 0.25, { RI = ON, LI = v(0.8), W = v(6, -8) } },
		{ 0.5, { RS = v(30), RE = v(60), LS = v(20), LE = v(30), W = OFF, RI = ON, LI = OFF, RO = v(1.15, 0.05, -0.8), LO = v(0.2, -0.3, -1.3) } },
	},
}
moves.HoldCan = {
	seconds = 1, loop = NumberRange.new(0, 1), walks = true, frame = "Torso",
	keys = {
		{ 0, { RS = v(30), RE = v(60), RI = ON, RO = v(1.15, 0.05, -0.8) } },
		{ 1, { RS = v(30), RE = v(60), RI = ON, RO = v(1.15, 0.05, -0.8) } },
	},
}
-- A mug of coffee, upright in front of the chest, on foot or in a chair.
moves.HoldMug = {
	seconds = 3, loop = NumberRange.new(0, 3), walks = true, sits = true, frame = "Torso",
	keys = {
		{ 0, { RS = v(20), RE = v(70), RI = ON, RO = v(0.6, -0.35, -1.1), RW = v(4, 22, -2) } },
		{ 1.5, { RO = v(0.6, -0.32, -1.1) } },
		{ 3, { RS = v(20), RE = v(70), RI = ON, RO = v(0.6, -0.35, -1.1), RW = v(4, 22, -2) } },
	},
}
-- Up to the mouth, a slow mouthful, and down again.
moves.Sip = {
	seconds = 2, walks = true, sits = true, frame = "Torso",
	keys = {
		{ 0, { RS = v(20), RE = v(70), RI = ON, RO = v(0.6, -0.35, -1.1), RW = v(4, 22, -2), N = OFF } },
		{ 0.55, { RS = v(60, 0, -10), RE = v(100), RO = v(0.33, 0.9, -0.93), RW = v(-44, 4, -2), N = v(-3) } },
		{ 0.85, { RO = v(0.32, 0.97, -0.93), RW = v(-36, 16, -2), N = v(6) } },
		{ 1.3, { RO = v(0.32, 0.98, -0.95), RW = v(-32, 22, -2), N = v(8) } },
		{ 2, { RS = v(20), RE = v(70), RI = ON, RO = v(0.6, -0.35, -1.1), RW = v(4, 22, -2), N = OFF } },
	},
}
-- Feet apart, one hand on the nozzle, and it never stops kicking.
moves.Spray = {
	seconds = 0.24, loop = NumberRange.new(0, 0.24), walks = true, frame = "Torso",
	keys = {
		{ 0, { RS = v(62), RE = v(34), LS = v(58, 0, 26), LE = v(50), W = v(-9, 6), N = v(6, -4), RI = ON, LI = v(0.8), RO = v(1.1, 0.3, -1.25), LO = v(0.35, -0.3, -1.3), RH = v(-26), RK = v(-12), RA = v(14), LH = v(34), LK = v(-42), LA = v(8) } },
		{ 0.07, { RO = v(1.1, 0.36, -1.13), W = v(-6, 5), N = v(3, -4) }, "out" },
		{ 0.16, { RO = v(1.1, 0.27, -1.22), W = v(-8, 7) } },
		{ 0.24, { RS = v(62), RE = v(34), LS = v(58, 0, 26), LE = v(50), W = v(-9, 6), N = v(6, -4), RI = ON, LI = v(0.8), RO = v(1.1, 0.3, -1.25), LO = v(0.35, -0.3, -1.3), RH = v(-26), RK = v(-12), RA = v(14), LH = v(34), LK = v(-42), LA = v(8) } },
	},
}
-- Down on one knee with the kit open.
moves.FitKit = {
	seconds = 1.2, loop = NumberRange.new(0.25, 1.2), faces = true, tool = "Wrench", cues = { { 0.5, "Click" }, { 0.95, "Click" } },
	keys = {
		{ 0, { RS = v(50), RE = v(40), LS = v(50), LE = v(40), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.4, 0, 0.3), LO = v(-0.4, 0, 0.3), RW = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.25, { RS = v(74), RE = v(26), LS = v(70), LE = v(34), W = v(-12, 6), N = v(-4), RI = ON, LI = ON, RW = v(0, 50), RH = v(-4), RK = v(-88), RA = v(-30), LH = v(88), LK = v(-88), LA = OFF, RO = v(0.4, 0, 0.3), LO = v(-0.4, 0, 0.3) } },
		{ 0.72, { RW = v(0, -60), RO = v(0.3, 0.1, 0.2), LO = v(-0.45, -0.1, 0.3), W = v(-16, 2) } },
		{ 1.2, { RS = v(74), RE = v(26), LS = v(70), LE = v(34), W = v(-12, 6), N = v(-4), RI = ON, LI = ON, RW = v(0, 50), RO = v(0.4, 0, 0.3), LO = v(-0.4, 0, 0.3), RH = v(-4), RK = v(-88), RA = v(-30), LH = v(88), LK = v(-88), LA = OFF } },
	},
}

-- Bent over an engine, one hand on the edge, and pull after pull on a bolt. Between two
-- pulls the wrench comes off, goes back and is set again.
moves.Wrench = {
	seconds = 1.5, loop = NumberRange.new(0.3, 1.5), faces = true, tool = "Wrench", cues = { { 0.62, "Click" }, { 1.22, "Click" } },
	keys = {
		{ 0, { RS = v(50), RE = v(40), LS = v(50), LE = v(40), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.5, 0.5, 0.3), LO = v(-0.8, 0.1, 0.3), RW = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.3, { RS = v(78, 0, 8), RE = v(44), LS = v(66, 0, 10), LE = v(22), W = v(-26, 10), N = v(-6, 6), RI = ON, LI = ON, RO = v(0.6, 0.6, 0.25), LO = v(-0.8, 0.1, 0.3), RW = v(20, 0, 30), RH = v(-8), RK = v(-20), LH = v(34), LK = v(-36) } },
		{ 0.62, { RO = v(-0.15, 0.1, 0.3), RW = v(-10, 0, -40), W = v(-34, -10), N = v(-10, 10) }, "in" },
		{ 0.74, { RO = v(-0.05, 0.4, 0.55), W = v(-30, -4) }, "out" },
		{ 0.92, { RO = v(0.6, 0.65, 0.3), RW = v(20, 0, 30), W = v(-25, 11), N = v(-5, 4) } },
		{ 1.22, { RO = v(-0.2, 0.05, 0.3), RW = v(-14, 0, -46), W = v(-35, -12), N = v(-12, 12) }, "in" },
		{ 1.34, { RO = v(0, 0.4, 0.55), W = v(-30, -4) }, "out" },
		{ 1.5, { RS = v(78, 0, 8), RE = v(44), LS = v(66, 0, 10), LE = v(22), W = v(-26, 10), N = v(-6, 6), RI = ON, LI = ON, RO = v(0.6, 0.6, 0.25), LO = v(-0.8, 0.1, 0.3), RW = v(20, 0, 30), RH = v(-8), RK = v(-20), LH = v(34), LK = v(-36) } },
	},
}
-- On one knee beside somebody who is down, both hands on their chest.
moves.HelpUp = {
	seconds = 1.05, loop = NumberRange.new(0.3, 1.05), faces = true,
	keys = {
		{ 0, { RS = v(50), RE = v(30), LS = v(50), LE = v(30), W = OFF, N = OFF, RI = OFF, LI = OFF, RO = v(0.15, 0.7, 0), LO = v(-0.15, 0.7, 0), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.3, { RS = v(70, 0, -8), RE = v(10), LS = v(70, 0, 8), LE = v(10), W = v(-24), N = v(-8), RI = ON, LI = ON, RO = v(0.12, 0.55, 0), LO = v(-0.12, 0.6, 0), RH = v(-4), RK = v(-88), RA = v(-30), LH = v(88), LK = v(-88) } },
		{ 0.52, { W = v(-34), RO = v(0.12, 0.25, 0), LO = v(-0.12, 0.3, 0) }, "in" },
		{ 0.72, { W = v(-25), RO = v(0.12, 0.55, 0), LO = v(-0.12, 0.6, 0), N = v(2) }, "out" },
		{ 1.05, { RS = v(70, 0, -8), RE = v(10), LS = v(70, 0, 8), LE = v(10), W = v(-24), N = v(-8), RI = ON, LI = ON, RO = v(0.12, 0.55, 0), LO = v(-0.12, 0.6, 0), RH = v(-4), RK = v(-88), RA = v(-30), LH = v(88), LK = v(-88) } },
	},
}

-- SEATS -------------------------------------------------------------------------

-- In by the left door. The seat already has them: the body is only drawn
-- outside it at first. ClimbInR is made from this.
moves.ClimbInL = {
	seconds = 1.45, sits = true,
	keys = {
		{ 0, { RP = v(-3, 0.95, 0.1), R = v(0, -35), W = v(-6), N = OFF, RS = v(30), RE = v(30), LS = v(14), LE = v(20), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		-- The handle, and up it goes.
		{ 0.16, { RP = v(-3, 0.85, 0.1), RS = v(44), RE = v(16), W = v(-16), R = v(0, -40) } },
		{ 0.5, { RP = v(-2.9, 0.95, 0.1), RS = v(150, 0, 12), RE = v(16), W = v(6), N = v(16), R = v(0, -30) } },
		-- One leg in, then down and across.
		{ 0.75, { RP = v(-1.9, 0.7, 0), R = v(-8, -10), W = v(-20), N = v(6), RS = v(70), RE = v(30), LS = v(60, 0, -30), LE = v(30), RH = v(88), RK = v(-70), LH = v(10), LK = v(-14) } },
		{ 1.05, { RP = v(-0.25, 0.12, 0), R = v(6, 4), W = v(-6, 6), RS = v(66), RE = v(30), LS = v(60, 0, -60), LE = v(20), RH = v(90), RK = v(-60), LH = v(74), LK = v(-60) } },
		-- And the door down after them.
		{ 1.2, { RP = OFF, R = OFF, W = v(0, 10), N = v(0, 20), LS = v(96, 0, -50), LE = v(20), LH = v(88), LK = v(-58) } },
		{ 1.45, { RP = OFF, R = OFF, W = OFF, N = OFF, RS = v(66), RE = v(26), LS = v(60, 0, -10), LE = v(40), RH = v(86), RK = v(-50), LH = v(86), LK = v(-50) } },
	},
}
-- Up into the truck's cab: a hand on the rail, a foot on the step, swing in.
moves.ClimbUpL = {
	seconds = 1.05, sits = true,
	keys = {
		{ 0, { RP = v(-2.4, -1.3, -0.2), R = v(0, -30), W = v(-6), N = v(14), RS = v(124, 0, 16), RE = v(40), LS = v(96, 0, -36), LE = v(30), RH = v(88), RK = v(-84), LH = v(4), LK = v(-10) } },
		{ 0.35, { RP = v(-1.9, -0.1, -0.2), R = v(-8, -24), W = v(-10), N = v(8), RS = v(96, 0, 10), RE = v(66), LS = v(70, 0, -50), LE = v(50), RH = v(34), RK = v(-40), LH = v(-10), LK = v(-24) } },
		{ 0.65, { RP = v(-0.5, 0.25, 0), R = v(4, 0), W = v(-14, 4), RS = v(70), RE = v(30), LS = v(70, 0, -60), LE = v(20), RH = v(90), RK = v(-60), LH = v(60), LK = v(-60) } },
		{ 0.85, { RP = OFF, R = OFF, W = v(0, 10), N = v(0, 20), LS = v(96, 0, -50), LE = v(20), LH = v(88), LK = v(-58) } },
		{ 1.05, { RP = OFF, R = OFF, W = OFF, N = OFF, RS = v(66), RE = v(26), LS = v(60, 0, -10), LE = v(40), RH = v(86), RK = v(-50), LH = v(86), LK = v(-50) } },
	},
}
-- Down onto a bench, hands on the knees.
moves.SitDown = {
	seconds = 0.8, sits = true,
	keys = {
		{ 0, { RP = v(0, 0.9, -1), R = v(-4), W = v(-20), N = v(10), RS = v(20, 0, 24), RE = v(30), LS = v(20, 0, -24), LE = v(30), RH = v(10), RK = v(-14), LH = v(10), LK = v(-14) } },
		{ 0.4, { RP = v(0, 0.1, -0.1), R = OFF, W = v(-24), RS = v(-20, 0, 20), LS = v(-20, 0, -20), RH = v(82), RK = v(-78), LH = v(82), LK = v(-78) } },
		{ 0.8, { RP = OFF, R = OFF, W = v(-4), N = OFF, RS = v(40), RE = v(24), LS = v(40), LE = v(24), RH = v(88), RK = v(-84), LH = v(88), LK = v(-84) } },
	},
}
-- Out of it: a hand on the sill, then up straight.
moves.ClimbOut = {
	seconds = 0.8, walks = true,
	keys = {
		{ 0, { R = v(-14), W = v(-26), N = v(18), RS = v(20, 0, 50), RE = v(20), LS = v(20, 0, -50), LE = v(20), RH = v(76), RK = v(-88), RA = v(16), LH = v(50), LK = v(-80), LA = v(20) } },
		{ 0.35, { R = v(-6), W = v(-14), N = v(8), RS = v(6, 0, 24), LS = v(6, 0, -24), RH = v(34), RK = v(-46), LH = v(14), LK = v(-34) } },
		{ 0.8, { R = OFF, W = OFF, N = OFF, RS = OFF, RE = v(10), LS = OFF, LE = v(10), RH = OFF, RK = OFF, RA = OFF, LH = OFF, LK = OFF, LA = OFF } },
	},
}
-- Both hands on the wheel. client/Moves.luau turns them as the car turns.
moves.Drive = {
	seconds = 1.4, loop = NumberRange.new(0, 1.4), walks = true, sits = true,
	keys = {
		{ 0, { RP = v(0, 0, -0.4), W = v(-6), N = v(4), RS = v(66), RE = v(26), LS = v(66), LE = v(26), RI = ON, LI = ON, RO = v(0.52, 0.05, 0.12), LO = v(-0.52, 0.05, 0.12) } },
		{ 0.7, { W = v(-7), RO = v(0.52, 0.07, 0.12), LO = v(-0.52, 0.07, 0.12) } },
		{ 1.4, { RP = v(0, 0, -0.4), W = v(-6), N = v(4), RS = v(66), RE = v(26), LS = v(66), LE = v(26), RI = ON, LI = ON, RO = v(0.52, 0.05, 0.12), LO = v(-0.52, 0.05, 0.12) } },
	},
}
-- Back into the couch, both straps down from the shoulders, and the buckle.
moves.StrapIn = {
	seconds = 1.9, sits = true, frame = "Torso", cues = { { 1.28, "Buckle" } },
	keys = {
		{ 0, { RP = v(0, 1, -1.5), R = v(-6), W = v(-14), N = v(8), RS = v(-10, 0, 20), RE = v(30), LS = v(-10, 0, -20), LE = v(30), RI = OFF, LI = OFF, RO = v(0.75, 0.75, -0.35), LO = v(-0.75, 0.75, -0.35), RH = v(6), RK = v(-10), LH = v(6), LK = v(-10) } },
		{ 0.45, { RP = v(0, 0.1, -0.2), R = v(4), W = v(-20), RH = v(82), RK = v(-74), LH = v(82), LK = v(-74), RS = v(-20, 0, 24), LS = v(-20, 0, -24) } },
		{ 0.65, { RP = OFF, R = OFF, W = v(6), N = v(-4), RI = OFF, LI = OFF, RH = v(88), RK = v(-84), LH = v(88), LK = v(-84) } },
		{ 0.85, { RS = v(90), RE = v(120), LS = v(90), LE = v(120), RI = ON, LI = ON, RO = v(0.75, 0.75, -0.4), LO = v(-0.75, 0.75, -0.4) } },
		{ 1.2, { RS = v(30), RE = v(80), LS = v(30), LE = v(80), RO = v(0.22, -0.45, -0.75), LO = v(-0.22, -0.45, -0.75), N = v(-26), W = v(-4) } },
		{ 1.28, { RO = v(0.1, -0.5, -0.7), LO = v(-0.1, -0.5, -0.7) }, "in" },
		{ 1.5, { RI = ON, LI = ON, N = v(-10), W = OFF } },
		{ 1.9, { RP = OFF, R = OFF, W = OFF, N = OFF, RS = v(44), RE = v(24), LS = v(44), LE = v(24), RI = OFF, LI = OFF, RH = v(88), RK = v(-84), LH = v(88), LK = v(-84) } },
	},
}

-- TAKING IT ---------------------------------------------------------------------

moves.Stagger = {
	seconds = 0.9, walks = true,
	keys = {
		{ 0, { W = OFF, N = OFF, R = OFF, RS = v(20), RE = v(20), LS = v(20), LE = v(20), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.09, { W = v(26, 14), N = v(-24), R = v(12), RS = v(70, 0, 60), RE = v(30), LS = v(60, 0, -50), LE = v(36), RH = v(-34), RK = v(-10), LH = v(36), LK = v(-16) }, "out" },
		{ 0.38, { W = v(-22, -8), N = v(8), R = v(-6), RS = v(30, 0, 44), LS = v(36, 0, -40), RH = v(24), RK = v(-40), LH = v(-24), LK = v(-24) } },
		{ 0.62, { W = v(6, 3), N = v(-2), R = v(2), RS = v(18, 0, 18), LS = v(18, 0, -18), RH = v(-8), RK = v(-10), LH = v(10), LK = v(-14) } },
		{ 0.9, { W = OFF, N = OFF, R = OFF, RS = OFF, RE = v(8), LS = OFF, LE = v(8), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	},
}
-- The same from behind.
moves.StaggerOn = {
	seconds = 0.9, walks = true,
	keys = {
		{ 0, { W = OFF, N = OFF, R = OFF, RS = v(10), RE = v(20), LS = v(10), LE = v(20), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.1, { W = v(22, -10), N = v(-34), R = v(-12), RS = v(-50, 0, 40), RE = v(20), LS = v(-50, 0, -40), LE = v(20), RH = v(40), RK = v(-40), LH = v(-30), LK = v(-14) }, "out" },
		{ 0.4, { W = v(-36, 6), N = v(16), R = v(-10), RS = v(80, 0, 24), LS = v(76, 0, -24), RH = v(-26), RK = v(-20), LH = v(46), LK = v(-46) } },
		{ 0.9, { W = OFF, N = OFF, R = OFF, RS = OFF, RE = v(8), LS = OFF, LE = v(8), RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	},
}
moves.ShieldFace = {
	seconds = 1.2, walks = true,
	keys = {
		{ 0, { RS = v(40), RE = v(50), LS = v(40), LE = v(50), W = OFF, N = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
		{ 0.1, { RS = v(112, 0, -50), RE = v(100), LS = v(104, 0, 56), LE = v(100), W = v(-14, 26), N = v(-24, 10), RH = v(24), RK = v(-46), LH = v(36), LK = v(-50) }, "out" },
		{ 0.7, { RS = v(110, 0, -48), RE = v(100), LS = v(102, 0, 54), LE = v(100), W = v(-16, 24), N = v(-20, 10), RH = v(24), RK = v(-46), LH = v(36), LK = v(-50) } },
		{ 1.2, { RS = v(8), RE = v(16), LS = v(8), LE = v(16), W = OFF, N = OFF, RH = OFF, RK = OFF, LH = OFF, LK = OFF } },
	},
}
-- Too close to a fire: an arm up against the heat.
moves.HotFace = {
	seconds = 1.4, loop = NumberRange.new(0, 1.4), walks = true,
	keys = {
		{ 0, { LS = v(112, 0, 54), LE = v(98), N = v(-10, -14), W = v(6, -8) } },
		{ 0.7, { LS = v(118, 0, 50), LE = v(94), W = v(8, -10) } },
		{ 1.4, { LS = v(112, 0, 54), LE = v(98), N = v(-10, -14), W = v(6, -8) } },
	},
}
moves.LeanWind = {
	seconds = 1.1, loop = NumberRange.new(0, 1.1), walks = true, leans = 17,
	keys = {
		{ 0, { LS = v(78, 0, 24), LE = v(80), N = v(-12), W = v(-6) } },
		{ 0.5, { LS = v(84, 0, 22), LE = v(76), W = v(-10, 3) } },
		{ 1.1, { LS = v(78, 0, 24), LE = v(80), N = v(-12), W = v(-6) } },
	},
}
moves.Burnt = {
	seconds = 1.1, walks = true,
	keys = {
		{ 0, { RS = v(50), RE = v(60), LS = v(50), LE = v(60), W = OFF, N = OFF, RW = OFF, LW = OFF } },
		{ 0.1, { RS = v(60, 0, 30), RE = v(100), LS = v(60, 0, -30), LE = v(100), W = v(12), N = v(-20) }, "out" },
		{ 0.24, { RW = v(50), LW = v(-50), RE = v(80), LE = v(80) } },
		{ 0.38, { RW = v(-50), LW = v(50), RE = v(100), LE = v(100) } },
		{ 0.52, { RW = v(50), LW = v(-50), RE = v(80), LE = v(80) } },
		{ 0.66, { RW = v(-50), LW = v(50), RE = v(100), LE = v(100), W = v(-6) } },
		{ 1.1, { RS = v(8), RE = v(16), LS = v(8), LE = v(16), RW = OFF, LW = OFF, W = OFF, N = OFF } },
	},
}

-- IT IS OVER -----------------------------------------------------------------------

-- What a crew does when a day is won, in place of a cheer: it lets go. One each, by
-- their number (client/Moves.luau). Walking ends it.
MoveData.RELIEF = { "EaseNod", "EaseKnees", "EaseFace", "EaseLook" }

-- A long breath out, the shoulders come down, and a nod to the others.
moves.EaseNod = {
	seconds = 4.6,
	keys = {
		{ 0, { W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
		{ 0.8, { W = v(6), N = v(7), RS = v(3, 0, 13), RE = v(18), LS = v(3, 0, -13), LE = v(20) } },
		{ 2, { W = v(-9, 2), N = v(-15, 2), RS = v(8, 0, 2), RE = v(8), LS = v(8, 0, -2), LE = v(8) } },
		{ 2.7, { W = v(-6, 6), N = v(-4, 22) } },
		{ 3, { N = v(-17, 22) }, "out" },
		{ 3.5, { N = v(-3, 18) } },
		{ 4.6, { W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
	},
}
-- Hands on the knees, until the breath is back.
moves.EaseKnees = {
	seconds = 5,
	keys = {
		{ 0, { R = OFF, W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 0.9, { R = v(-26), W = v(-34), N = v(8), RS = v(58, 0, 10), RE = v(12), LS = v(58, 0, -10), LE = v(12), RH = v(56, 0, 6), RK = v(-44), RA = v(14), LH = v(56, 0, -6), LK = v(-44), LA = v(14) } },
		{ 1.6, { W = v(-29), N = v(-8) } },
		{ 2.3, { W = v(-35), N = v(2) } },
		{ 3, { R = v(-26), W = v(-29), N = v(-6), RS = v(58, 0, 10), RE = v(12), LS = v(58, 0, -10), LE = v(12), RH = v(56, 0, 6), RK = v(-44), RA = v(14), LH = v(56, 0, -6), LK = v(-44), LA = v(14) } },
		{ 4, { R = v(1), W = v(5), N = v(8), RS = v(6, 0, 6), RE = v(16), LS = v(6, 0, -6), LE = v(18), RH = OFF, RK = OFF, LH = OFF, LK = OFF, RA = OFF, LA = OFF } },
		{ 5, { R = OFF, W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
	},
}
-- A forearm across the brow, down over the face, and the hand drops.
moves.EaseFace = {
	seconds = 4.2,
	keys = {
		{ 0, { W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
		{ 0.9, { W = v(-3, 8), N = v(-8, 4), RS = v(122, 0, -48), RE = v(96), LS = v(7, 0, -3), LE = v(10) } },
		{ 1.5, { W = v(-6, 12), N = v(-14, -6), RS = v(116, 0, -40), RE = v(92) } },
		{ 2.3, { W = v(-9, 6), N = v(-20, 2), RS = v(88, 0, -38), RE = v(100) } },
		{ 3.2, { W = v(-6), N = v(-10), RS = v(8, 0, 4), RE = v(16) } },
		{ 4.2, { W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
	},
}
-- Up at the lights, for as long as a breath takes, and down.
moves.EaseLook = {
	seconds = 4.6,
	keys = {
		{ 0, { W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
		{ 1, { W = v(9), N = v(24), RS = v(-4, 0, 10), RE = v(10), LS = v(-4, 0, -10), LE = v(10) } },
		{ 2.1, { W = v(10), N = v(27) } },
		{ 3.2, { W = v(-8), N = v(-20), RS = v(8, 0, 3), RE = v(8), LS = v(8, 0, -3), LE = v(8) } },
		{ 4.6, { W = OFF, N = OFF, RS = v(5, 0, 4), RE = v(14), LS = v(5, 0, -4), LE = v(16) } },
	},
}

-- The other side of a move: left for right.
local OTHER: { [string]: string } = {}
for _, name in { "S", "E", "W", "H", "K", "A", "O", "I" } do
	OTHER["R" .. name], OTHER["L" .. name] = "L" .. name, "R" .. name
end
local PLACES: { [string]: boolean } = { RP = true, RO = true, LO = true }
local function mirror(move: Move): Move
	local copy = table.clone(move)
	local keys: { Key } = {}
	for index, key in move.keys do
		local pose: { [string]: Vector3 } = {}
		for channel, value in key[2] :: { [string]: Vector3 } do
			local flip = if PLACES[channel] then Vector3.new(-1, 1, 1) else Vector3.new(1, -1, -1)
			pose[OTHER[channel] or channel] = value * flip
		end
		keys[index] = { key[1], pose, key[3] }
	end
	copy.keys = keys
	return copy
end
moves.ClimbInR = mirror(moves.ClimbInL)
moves.ClimbUpR = mirror(moves.ClimbUpL)

-- READING THEM ------------------------------------------------------------------

export type Track = { times: { number }, values: { Vector3 }, eases: { string } }
export type Tracks = { [string]: Track }
local compiled: { [string]: Tracks } = {}

function MoveData.tracks(name: string): Tracks
	local done = compiled[name]
	if done then
		return done
	end
	local tracks: Tracks = {}
	for _, key in moves[name].keys do
		for channel, value in key[2] :: { [string]: Vector3 } do
			local track = tracks[channel]
			if not track then
				track = { times = {}, values = {}, eases = {} }
				tracks[channel] = track
			end
			table.insert(track.times, key[1])
			table.insert(track.values, value)
			table.insert(track.eases, key[3] or "both")
		end
	end
	compiled[name] = tracks
	return tracks
end

function MoveData.sample(track: Track, time: number): Vector3
	local times, values = track.times, track.values
	local count = #times
	if time <= times[1] then
		return values[1]
	elseif time >= times[count] then
		return values[count]
	end
	local at = 2
	while times[at] < time do
		at += 1
	end
	local share = (time - times[at - 1]) / (times[at] - times[at - 1])
	local ease = track.eases[at]
	if ease == "in" then
		share *= share
	elseif ease == "out" then
		share = 1 - (1 - share) * (1 - share)
	else
		share = share * share * (3 - 2 * share)
	end
	return values[at - 1]:Lerp(values[at], share)
end

-- When the blow lands, the lever drops or the plug lets go, in seconds from the
-- start. For whoever wants the prop to answer then.
function MoveData.beat(name: string): number
	local move = moves[name]
	local cues = move and move.cues
	return if cues then cues[1][1] else 0
end

-- PROMPTS -----------------------------------------------------------------------

-- What the hands do while a prompt is held, and once it goes through. A prompt
-- can say so itself with the attributes MoveHold and Move. The rest are told
-- by their words.
local BY_ACTION: { [string]: { hold: string?, done: string? } } = {
	["Pick up"] = { done = "PickUp" },
	["Read"] = { done = "PickUp" },
	["Listen"] = { done = "Press" },
	["Touch"] = { done = "TapCard" },
	["Turn it"] = { hold = "TurnWheel" },
	["Wind it shut"] = { hold = "TurnWheel" },
	["Wind it"] = { hold = "TurnWheel" },
	["Throw it"] = { hold = "Tug", done = "ThrowUp" },
	["Hold it down"] = { hold = "HoldDown" },
	["Fit it"] = { hold = "FitKit" },
	["Repair"] = { hold = "Wrench" },
	["Put the drive in"] = { hold = "Tug", done = "PlugIn" },
	["Go down to the ground"] = { done = "OpenDoor" },
}

local function has(player: Player, kind: string): boolean
	local carried = player:GetAttribute("Carrying")
	return type(carried) == "string" and string.find(carried, `"{kind}"`, 1, true) ~= nil
end

function MoveData.ofPrompt(prompt: ProximityPrompt, player: Player): (string?, string?)
	local hold, done = prompt:GetAttribute("MoveHold"), prompt:GetAttribute("Move")
	if hold ~= nil or done ~= nil then
		return if type(hold) == "string" and moves[hold] then hold else nil,
			if type(done) == "string" and moves[done] then done else nil
	end
	local action, object = prompt.ActionText, prompt.ObjectText
	local known = BY_ACTION[action]
	if known then
		return known.hold, known.done
	elseif action == "Take it" then
		return nil, if object == "EXTINGUISHER" then "TakeDown" else "Lift"
	elseif action == "Pull" then
		if object == "Fuse box" then
			return "Tug", "PullOut"
		elseif has(player, "Crowbar") then
			return "Pry", "PryOpen"
		end
		return "TryDoor", nil
	elseif action == "Turn" then
		return if has(player, "Screwdriver") then "Screw" else "TryDoor", nil
	elseif object == "Army truck" then
		return nil, if action == "Climb in" then nil else "OpenLocker"
	elseif object == "Lift" then
		return nil, "Press"
	end
	return nil, nil
end

-- The point a prompt's hands go to.
function MoveData.placeOf(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if parent and parent:IsA("BasePart") then
		return parent.Position
	elseif parent and parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent and parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

-- THE ONE ATTRIBUTE -------------------------------------------------------------

-- "Move" on a character: what it does, since when, and where the hands go.
-- Empty when a held move ends.
function MoveData.write(name: string, startedAt: number, target: Vector3?): string
	local at = if target then string.format("%.1f,%.1f,%.1f", target.X, target.Y, target.Z) else ""
	return string.format("%s|%.2f|%s", name, startedAt, at)
end

function MoveData.read(text: unknown): (string?, number, Vector3?)
	if type(text) ~= "string" or text == "" then
		return nil, 0, nil
	end
	local parts = string.split(text, "|")
	local name = parts[1]
	if not moves[name] then
		return nil, 0, nil
	end
	local target: Vector3? = nil
	local place = string.split(parts[3] or "", ",")
	local x, y, z = tonumber(place[1]), tonumber(place[2]), tonumber(place[3])
	if x and y and z then
		target = Vector3.new(x, y, z)
	end
	return name, tonumber(parts[2]) or 0, target
end

return MoveData
