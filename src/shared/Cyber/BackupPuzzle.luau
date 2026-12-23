--!strict
-- The puzzle behind RANSOMWARE. EON is scrambling a server's files. A row of
-- backup snapshots runs from oldest to newest, and from some point on EON's
-- encryption is in them. Encrypted data looks random, so its entropy sits near
-- the top: every snapshot over the line is infected. Restore the newest one
-- from before that. One older than needed throws away good work, and one that
-- fails its checksum is damaged and cannot be restored.
--
-- A big jump in files changed is not proof: an update can change thousands of
-- files, and the first infected snapshot may change only a few hundred. A
-- passing checksum is not proof either: a backup stores scrambled files as
-- faithfully as good ones. From level 3 EON's own scanner stamps VERIFIED
-- CLEAN on the first infected snapshot. Its entropy says otherwise.
--
-- Plain Luau only, so the tests can run it outside Roblox.

local function newRng(seed: number)
	local state = math.floor(seed) % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local rng = {}
	-- Park-Miller. Same numbers on every device for the same seed.
	function rng.next(): number
		state = (state * 48271) % 2147483647
		return (state - 1) / 2147483646
	end
	function rng.int(low: number, high: number): number
		return low + math.floor(rng.next() * (high - low + 1))
	end
	return rng
end

type Rng = typeof(newRng(1))

export type Snapshot = {
	clock: string, -- HH:MM
	hoursAgo: number,
	sizeGb: number,
	changed: number, -- files changed since the one before
	checksumOk: boolean,
	entropy: number, -- 0 to 100
	verified: boolean, -- stamped VERIFIED CLEAN by the scanner
	infected: boolean,
}

export type Verdict = "Right" | "Infected" | "Damaged" | "Older"

export type Puzzle = {
	server: string,
	snapshots: { Snapshot }, -- oldest first
	infectedFrom: number, -- the first infected snapshot
	answer: number, -- the newest one that is clean and whole
}

local Backup = {}

Backup.SNAPSHOTS = { 5, 6, 7, 8, 9 } -- by level
Backup.LINE = 75 -- entropy at or over this is scrambled
Backup.TRICK_FROM = 3
Backup.HOURS = { 4, 3, 2, 2, 1 } -- between snapshots

local SERVERS = { "grid.ops.base", "pumps.ops.base", "silo.cmd.base", "depot.cmd.base", "atc.relay.grid", "med.relay.grid" }

local function pick<T>(rng: Rng, list: { T }): T
	return list[rng.int(1, #list)]
end

-- How random clean data looks, by level. Photos and archives push it up.
local CLEAN_HIGH = { 45, 50, 58, 64, 66 }
-- The first infected snapshot, by level. The rest climb from there.
local FIRST_LOW = { 90, 88, 80, 78, 78 }
local FIRST_HIGH = { 99, 96, 88, 84, 82 }

function Backup.generate(seed: number, level: number): Puzzle
	local rng = newRng(seed)
	local tier = math.clamp(math.floor(level), 1, 5)
	local count = Backup.SNAPSHOTS[tier]

	-- Where the infection starts. At least one snapshot is infected, and
	-- from level 2 at least one clean one sits behind the answer.
	local lowest = if tier >= 2 then 3 else 2
	if tier >= 4 then
		lowest = 4 -- room for a damaged answer with a clean one behind it
	end
	local infectedFrom = rng.int(lowest, count - 1)
	if tier >= 4 then
		-- Keep a couple of infected ones on screen so the climb shows.
		infectedFrom = math.min(infectedFrom, count - 2)
	end

	-- From level 4 the newest clean snapshot is often damaged.
	local damagedAt = 0
	if tier >= 4 and rng.next() < 0.6 then
		damagedAt = infectedFrom - 1
	end
	-- An update that changed a lot of files, with nothing wrong in it.
	local updateAt = 0
	if tier >= 3 then
		updateAt = rng.int(1, infectedFrom - 1)
	end

	local step = Backup.HOURS[tier]
	local nowHour = rng.int(0, 23)
	local size = rng.int(180, 640)
	local snapshots: { Snapshot } = {}
	local entropy = 0
	for index = 1, count do
		local hoursAgo = (count - index) * step
		local hour = (nowHour - hoursAgo) % 24
		local infected = index >= infectedFrom
		local changed: number
		if not infected then
			entropy = rng.int(CLEAN_HIGH[tier] - 22, CLEAN_HIGH[tier])
			changed = rng.int(12, 420)
			if index == updateAt then
				changed = rng.int(2400, 6800)
			end
			size += rng.int(-3, 6)
		elseif index == infectedFrom then
			entropy = rng.int(FIRST_LOW[tier], FIRST_HIGH[tier])
			-- It has only just started at high levels.
			changed = if tier >= 3 then rng.int(560, 1900) else rng.int(4800, 9600)
			size += rng.int(0, 4)
		else
			entropy = math.min(99, entropy + rng.int(3, 9))
			changed = rng.int(5200, 12800)
			size += rng.int(0, 3)
		end
		table.insert(snapshots, {
			clock = string.format("%02d:00", hour),
			hoursAgo = hoursAgo,
			sizeGb = size,
			changed = changed,
			checksumOk = index ~= damagedAt,
			entropy = entropy,
			verified = false,
			infected = infected,
		})
	end

	-- A damaged snapshot or two deeper back, now and then.
	if tier >= 4 and infectedFrom >= 4 and rng.next() < 0.4 then
		snapshots[rng.int(1, infectedFrom - 3)].checksumOk = false
	end

	if tier >= Backup.TRICK_FROM then
		-- EON's scanner calls its own work clean. It stamps some real clean
		-- ones too, so the stamp means nothing either way.
		snapshots[infectedFrom].verified = true
		for index = 1, infectedFrom - 1 do
			if snapshots[index].checksumOk and rng.next() < 0.45 then
				snapshots[index].verified = true
			end
		end
	end

	local answer = infectedFrom - 1
	while answer >= 1 and not snapshots[answer].checksumOk do
		answer -= 1
	end
	return {
		server = pick(rng, SERVERS),
		snapshots = snapshots,
		infectedFrom = infectedFrom,
		answer = answer,
	}
end

-- What a careful reader decides from the screen alone.
function Backup.looksInfected(snapshot: Snapshot): boolean
	return snapshot.entropy >= Backup.LINE
end

function Backup.solve(puzzle: Puzzle): number
	local best = 0
	for index, snapshot in puzzle.snapshots do
		if Backup.looksInfected(snapshot) then
			break
		end
		if snapshot.checksumOk then
			best = index
		end
	end
	return best
end

function Backup.verdict(puzzle: Puzzle, index: number): Verdict
	local snapshot = puzzle.snapshots[index]
	if snapshot.infected then
		return "Infected"
	elseif not snapshot.checksumOk then
		return "Damaged"
	elseif index < puzzle.answer then
		return "Older"
	end
	return "Right"
end

-- One short line on why, shown after a wrong pick.
function Backup.reason(puzzle: Puzzle, index: number): string
	local snapshot = puzzle.snapshots[index]
	local verdict = Backup.verdict(puzzle, index)
	if verdict == "Infected" then
		if snapshot.verified then
			return `INFECTED: ENTROPY {snapshot.entropy}%. THE SCAN LIED`
		end
		return `INFECTED: ENTROPY {snapshot.entropy}% IS OVER THE LINE`
	elseif verdict == "Damaged" then
		return "DAMAGED: ITS CHECKSUM FAILED"
	elseif verdict == "Older" then
		local lost = snapshot.hoursAgo - puzzle.snapshots[puzzle.answer].hoursAgo
		return `CLEAN, BUT LOSES {lost} H OF WORK`
	end
	return "RESTORED: CLEAN AND WHOLE"
end

return Backup
