--!strict
-- RANSOMWARE for two. The rules, with nothing from Roblox in them, so they can
-- be tested outside Studio. The server plays this (server/Crisis.luau) and both
-- panels draw what `share` gives (client/MiniGames/BackupTwo.luau).
--
-- EON is scrambling a server, and one of its backups can bring it back: the
-- newest that is clean and whole. One player has the scanner and sees which
-- backups are scrambled. The other has the vault and sees which are damaged.
-- Neither can tell alone. A restore needs both to sign the same one, as it does
-- for real when a restore wipes what is there now. Then a second server, and
-- they swap.
--
-- With nobody at one end, the other sees both and signs for both.

local BackupPuzzle = require("./BackupPuzzle")

export type Server = {
	puzzle: BackupPuzzle.Puzzle,
	answer: number,
}
export type Game = {
	seed: number,
	level: number,
	round: number, -- which server: 1 or 2
	servers: { Server },
	picks: { number }, -- what each side has signed, or 0
	agreedAt: number, -- when both signed the same one, or 0
	tried: { [number]: string }, -- a wrong one, and why: a BackupPuzzle.Verdict
	news: { n: number, index: number, verdict: string },
	manned: { boolean },
	-- For the server: seconds to take off the clock, and whether it is won.
	cost: number,
	isWon: boolean,
}

local BackupDuo = {}

BackupDuo.ROUNDS = 2
BackupDuo.LEVELS = { 1, 2, 2, 3, 4 } -- the one-player level each is made at: five to eight backups
BackupDuo.SIGN_SECONDS = 1 -- both signed: this long to take it back
BackupDuo.WRONG_COST = 6

local NAMES = { "A", "B", "C", "D", "E", "F", "G", "H", "I" }
BackupDuo.NAMES = NAMES

-- The same seed and level always make the same two servers.
function BackupDuo.generate(seed: number, level: number): { Server }
	local tier = BackupDuo.LEVELS[math.clamp(math.floor(level), 1, 5)]
	local servers: { Server } = {}
	-- In one of the two at least, the newest clean backup is damaged. Which one
	-- comes from the seed, and sometimes it is both.
	local trap = math.floor(seed / 7) % 3 -- 0 both, 1 the first, 2 the second
	for round = 1, BackupDuo.ROUNDS do
		local isTrap = trap == 0 or trap == round
		local puzzle: BackupPuzzle.Puzzle
		local try = 0
		repeat
			try += 1
			puzzle = BackupPuzzle.generate(seed + round * 15013 + try * 977, tier)
		until puzzle.infectedFrom >= 3 or try >= 60
		local newest = puzzle.infectedFrom - 1
		for index, snapshot in puzzle.snapshots do
			snapshot.verified = false -- the scanner is a player now
			snapshot.checksumOk = true
			if index == newest and isTrap and newest >= 2 then
				snapshot.checksumOk = false
			end
		end
		-- Others that are damaged: one scrambled, and one old one if there is room.
		-- So a damaged backup says nothing about where the clean ones end.
		local count = #puzzle.snapshots
		if puzzle.infectedFrom < count then
			puzzle.snapshots[puzzle.infectedFrom + 1 + seed % (count - puzzle.infectedFrom)].checksumOk = false
		end
		local answer = if isTrap and newest >= 2 then newest - 1 else newest
		if answer >= 3 then
			puzzle.snapshots[1 + seed % (answer - 1)].checksumOk = false
		end
		puzzle.answer = answer
		servers[round] = { puzzle = puzzle, answer = answer }
	end
	return servers
end

-- Who has the scanner this round. The other has the vault.
function BackupDuo.scanner(round: number): number
	return if round % 2 == 1 then 1 else 2
end

function BackupDuo.new(seed: number, level: number, _clock: number): Game
	return {
		seed = seed,
		level = math.clamp(math.floor(level), 1, 5),
		round = 1,
		servers = BackupDuo.generate(seed, level),
		picks = { 0, 0 },
		agreedAt = 0,
		tried = {},
		news = { n = 0, index = 0, verdict = "" },
		manned = { false, false },
		cost = 0,
		isWon = false,
	}
end

-- What a player asked for. True if it changed anything.
function BackupDuo.act(game: Game, side: number, action: string, extra: unknown, clock: number): boolean
	if game.isWon or action ~= "Sign" or type(extra) ~= "number" then
		return false
	end
	local server = game.servers[game.round]
	if not server.puzzle.snapshots[extra] or game.tried[extra] then
		return false
	end
	-- The same one again takes the signature back.
	local pick = if game.picks[side] == extra then 0 else extra
	game.picks[side] = pick
	if not game.manned[3 - side] then
		game.picks[3 - side] = pick
	end
	game.agreedAt = if pick > 0 and game.picks[1] == game.picks[2] then clock else 0
	return true
end

-- Call often. True if the picture changed.
function BackupDuo.step(game: Game, clock: number, isFirst: boolean, isSecond: boolean): boolean
	if game.isWon then
		return false
	end
	local isChanged = game.manned[1] ~= isFirst or game.manned[2] ~= isSecond
	if (game.manned[1] and not isFirst) or (game.manned[2] and not isSecond) then
		-- Someone walked off, and their signature goes with them. So does the
		-- other one: whoever is left signs for both now, and should mean it.
		game.picks = { 0, 0 }
		game.agreedAt = 0
	end
	game.manned = { isFirst, isSecond }
	if game.agreedAt > 0 and clock - game.agreedAt >= BackupDuo.SIGN_SECONDS then
		local server = game.servers[game.round]
		local index = game.picks[1]
		local verdict = BackupPuzzle.verdict(server.puzzle, index)
		game.news = { n = game.news.n + 1, index = index, verdict = verdict }
		game.picks = { 0, 0 }
		game.agreedAt = 0
		if verdict ~= "Right" then
			game.tried[index] = verdict
			game.cost += BackupDuo.WRONG_COST
		elseif game.round >= BackupDuo.ROUNDS then
			game.isWon = true
		else
			game.round += 1
			game.tried = {}
		end
		isChanged = true
	end
	return isChanged
end

-- The picture for both panels. The panels make the backups from the seed.
function BackupDuo.share(game: Game): { [string]: any }
	local tried = {}
	for index = 1, #game.servers[game.round].puzzle.snapshots do
		tried[index] = game.tried[index] or ""
	end
	return {
		game = "BackupTwo",
		seed = game.seed,
		level = game.level,
		round = game.round,
		picks = game.picks,
		agreedAt = game.agreedAt,
		tried = tried,
		news = game.news,
		manned = game.manned,
	}
end

return BackupDuo
