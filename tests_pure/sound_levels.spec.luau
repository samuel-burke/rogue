--!nocheck
-- Every sound can be heard, and none hurts: its volume times how loud the recording really is
-- (shared/SoundLevels.luau). Samuel, Dec 25: "I don't hear a sound for the gun".

local Pretend = require("./support/roblox")

-- Of full scale, at its loudest, where the sound is made. Feet and knees of the walkers stay
-- low on purpose: a line of them must not become a drum.
local LEAST, MOST = 0.045, 1.05
local LOW = { WalkerServo = 0.03 }

return function(t)
	local world = Pretend.new(".")
	local Levels = world.load("src/shared/SoundLevels")
	for _, name in { "Foley", "GunSound", "SoundSwap" } do
		t.test(`{name}: all measured, none too quiet, none too loud`, function()
			local count = 0
			for sound, entry in world.load(`src/client/{name}`).SOUNDS do
				for _, id in entry.ids do
					local level = Levels.LEVELS[id]
					t.ok(level, `{sound}: {id} was never measured`)
					local peak = level.peak * Levels.volume(entry.volume, entry.ids, id)
					t.ok(peak >= (LOW[sound] or LEAST), string.format("%s: %d is lost at %.3f", sound, id, peak))
					t.ok(peak <= MOST, string.format("%s: %d is too loud at %.2f", sound, id, peak))
					t.ok(not entry.cut or entry.cut > 0.1, `{sound}: cut before it is heard`)
					count += 1
				end
			end
			t.ok(count > 5)
		end)
	end

	t.test("your own shot is louder than the clicks of the gun", function()
		local G = world.load("src/client/GunSound").SOUNDS
		local function peak(name)
			return Levels.LEVELS[G[name].ids[1]].peak * G[name].volume
		end
		for _, name in { "Rack", "MagIn", "MagOut", "Click", "Hit" } do
			t.ok(peak("Sidearm") > peak(name) * 1.3, name)
		end
	end)

	t.test("quiet takes come up to the loud one, and the player's limit holds", function()
		local loud, quiet = 9126103903, 9126104015
		local ids = { loud, quiet }
		t.eq(Levels.volume(0.35, ids, loud), 0.35)
		t.ok(Levels.volume(0.35, ids, quiet) > 0.9)
		t.ok(Levels.volume(2.9, ids, quiet) <= 3)
		t.eq(Levels.volume(0.5, { 1 }, 1), 0.5)
		t.eq(Levels.starts(1), 0)
	end)
end
