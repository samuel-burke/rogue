--!strict
-- What a player without a voice can say in a game for two: a few short words
-- for each console, sent with one press and shown big on the partner's panel.
-- Only words from this list are ever sent, so there is nothing to filter.
--
-- Used by the server (server/Crisis.luau), which checks the word, and by the
-- client (client/Callouts.luau), which draws the buttons. Plain Luau, so the
-- tests can run it outside Roblox.

local BackupDuo = require("./Cyber/BackupDuo")
local DecryptDuo = require("./Cyber/DecryptDuo")
local IsolateDuo = require("./Cyber/IsolateDuo")

local Callouts = {}

Callouts.MOST = 10 -- buttons that fit in the row
Callouts.REST = 0.4 -- seconds between two words from one player

local NUMBERS = { "1", "2", "3", "4", "5", "6", "7", "8", "9" }

-- By kind, then by side: 1 is the console that was struck, 2 the other one.
local WORDS: { [string]: { { string } } } = {
	Keys = { { "READY", "WAIT", "NOW" }, { "READY", "WAIT", "NOW" } },
	-- Side 1 sees the wires and has to describe them. Side 2 has the page.
	Disarm = {
		{ "YES", "NO", "RED", "BLUE", "GREEN", "GOLD", "WHITE", "EVEN", "ODD" },
		{ "CUT 1", "CUT 2", "CUT 3", "CUT 4", "CUT 5", "YES", "NO" },
	},
	-- The bomb's pads are a circle, a square, a diamond and a cross.
	Faces = {
		{ "1 EYE", "2 EYES", "3 EYES", "4 EYES", "YES", "NO" },
		{ "CIRCLE", "SQUARE", "DIAMOND", "CROSS", "YES", "NO" },
	},
	Pump = { { "PULL", "SLOWER", "FASTER" }, { "PULL", "SLOWER", "FASTER" } },
	Shaft = {
		{ "LOWER IT", "WAIT", "READY" },
		{ "LEFT", "RIGHT", "MORE", "STOP", "GOOD" },
	},
	RadarTwo = {
		{ "FIRE", "WAIT", "WRONG ONE", "NEXT" },
		{ "FIRED", "WAIT", "LOCK ONE", "NEXT" },
	},
	ValvesTwo = {
		{ "LET GO", "WIND", "ALMOST SHUT" },
		{ "LET GO", "WIND", "ALMOST SHUT" },
	},
	OverrideTwo = { NUMBERS, NUMBERS },
}

-- The words for one console. `picture` is what the game's `share` gives, for the
-- games where the words depend on it. An empty list: no callouts here.
function Callouts.words(kind: string, side: number, picture: any): { string }
	local fixed = WORDS[kind]
	if fixed then
		return fixed[side] or {}
	elseif not picture then
		return {}
	end
	local words = {}
	if kind == "IsolateTwo" then
		for gap = 1, IsolateDuo.COLS[picture.level] + 1 do
			table.insert(words, tostring(gap))
		end
		table.insert(words, "YES")
		table.insert(words, "NO")
	elseif kind == "BackupTwo" then
		local server = BackupDuo.generate(picture.seed, picture.level)[picture.round]
		for index = 1, #server.puzzle.snapshots do
			table.insert(words, BackupDuo.NAMES[index])
		end
		table.insert(words, "YES")
		table.insert(words, "NO")
	elseif kind == "DecryptTwo" then
		-- The letters the partner needs, and the wheel each is for.
		local wheels = DecryptDuo.generate(picture.seed, picture.level)
		for index, wheel in wheels do
			if DecryptDuo.sideOf(index) ~= side and picture.stopped[index] == 0 then
				local name = if index % 2 == 1 then "LEFT" else "RIGHT"
				table.insert(words, `{name}: {wheel.letters[picture.want[index]]}`)
			end
		end
		table.insert(words, "NEW LETTERS")
	end
	return words
end

return Callouts
