--!strict
-- What a player without a voice can say in a game for two: a few short words
-- for each console, sent with one press and shown big on the partner's panel.
-- Only words from this list are ever sent, so there is nothing to filter.
--
-- Used by the server (server/Crisis.luau), which checks the word, and by the
-- client (client/Callouts.luau), which draws the buttons. Plain Luau, so the
-- tests can run it outside Roblox.

local IsolateDuo = require("./Cyber/IsolateDuo")

local Callouts = {}

Callouts.MOST = 10 -- buttons that fit in the row
Callouts.REST = 0.4 -- seconds between two words from one player

-- By kind, then by side: 1 is the console that was struck, 2 the other one.
local WORDS: { [string]: { { string } } } = {
	Keys = { { "READY", "WAIT", "NOW" }, { "READY", "WAIT", "NOW" } },
	RadarTwo = {
		{ "FIRE", "WAIT", "WRONG ONE", "NEXT" },
		{ "FIRED", "WAIT", "LOCK ONE", "NEXT" },
	},
	ValvesTwo = {
		{ "SHUT IT", "OPEN IT", "STOP", "A LITTLE", "HOLD IT" },
		{ "SHUT IT", "OPEN IT", "STOP", "A LITTLE", "HOLD IT" },
	},
	-- The partner's pieces by number: turn it, or hold it. The first side has eight.
	RelayTwo = {
		{ "1", "2", "3", "4", "5", "6", "7", "YES", "WAIT" },
		{ "1", "2", "3", "4", "5", "6", "7", "8", "YES", "WAIT" },
	},
	AbortTwo = { { "PULL", "HOLD IT", "WAIT", "MINE IS DOWN" }, { "PULL", "HOLD IT", "WAIT", "MINE IS DOWN" } },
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
	end
	return words
end

return Callouts
