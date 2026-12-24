--!nocheck
-- The poses of src/shared/GaitPose.luau for tools/preview/gait.py to draw: where
-- each part of a body is, standing, walking, running, landing and the rest.
--
--   lune run tools/preview/gait <out.json>

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local Pretend = require("../../tests_pure/support/roblox")
local Body = require("../../tests_pure/support/body")
local Vector3 = roblox.Vector3

local world = Pretend.new(".")
local Gait = world.load("src/shared/GaitPose")
local shots = {}

-- Goes on for a while, then hands over what it looks like at some moments.
local function play(row, seed, look, plan)
	local walker = Body.new(Gait, seed)
	for _, part in plan do
		if part.shot then
			local parts = {}
			for name, cf in Body.parts(walker.state.pose) do
				local at = { cf:GetComponents() }
				at[2] += walker.y
				parts[name] = at
			end
			table.insert(shots, { row = row, name = part.shot, look = look, parts = parts })
			continue
		end
		if part.phase then
			walker.untilPhase(part.phase, part.v)
			continue
		end
		walker.go(part.seconds, part.v or Vector3.zero, part)
	end
end

local WALK, RUN = Vector3.new(0, 0, -13), Vector3.new(0, 0, -24)
play("stand", 1, 1, { { seconds = 3 }, { shot = "standing" } })
play("stand", 2, 2, { { seconds = 5 }, { shot = "standing, another" } })
play("stand", 3, 3, { { seconds = 9 }, { shot = "and another" } })
play("stand", 4, 4, { { seconds = 3 }, { seconds = 0.13, spin = 6 }, { shot = "turning on the spot" } })
play("stand", 1, 1, { { seconds = 3 }, { seconds = 0.1, v = WALK }, { shot = "setting off" } })
for name, v in { slow = Vector3.new(0, 0, -6), walk = WALK, run = RUN } do
	for index, phase in { 0.02, 0.14, 0.27, 0.4 } do
		play(name, 1, 1, { { seconds = 1 }, { seconds = 1.5, v = v }, { v = v, phase = phase }, { shot = `{name} {index}` } })
	end
end
play("other", 1, 1, { { seconds = 1 }, { seconds = 1, v = WALK }, { seconds = 0.12 }, { shot = "stopping" } })
play("other", 5, 5, { { seconds = 1 }, { seconds = 1, v = Vector3.new(13, 0, 0) }, { v = Vector3.new(13, 0, 0), phase = 0.02 }, { shot = "sideways" } })
play("other", 5, 5, { { seconds = 1 }, { seconds = 1, v = Vector3.new(0, 0, 13) }, { v = Vector3.new(0, 0, 13), phase = 0.1 }, { shot = "backwards" } })
play("other", 6, 6, { { seconds = 1 }, { seconds = 0.6, climb = 6 }, { shot = "ladder" } })
local FALL = -196.2
play("air", 1, 1, { { seconds = 1 }, { seconds = 0.05, up = 34, pull = FALL }, { shot = "taking off" } })
play("air", 1, 1, { { seconds = 1 }, { seconds = 0.2, up = 34, pull = FALL }, { shot = "in the air" } })
play("air", 1, 1, { { seconds = 1 }, { seconds = 0.4, from = 19, up = 0, pull = FALL }, { shot = "a long fall" } })
play("air", 1, 1, { { seconds = 1 }, { seconds = 0.35, up = 0, pull = FALL }, { seconds = 0.07 }, { shot = "landing, 12 studs" } })
play("air", 1, 1, { { seconds = 1 }, { seconds = 0.34, up = 34, pull = FALL }, { seconds = 0.07 }, { shot = "landing, a jump" } })

fs.writeFile(process.args[1], serde.encode("json", shots))
print(#shots, "poses")
