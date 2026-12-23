--!strict
-- The lists behind the service record: ranks and what they unlock, medals, the
-- patches for each job, and the orders of the day and week. Only words and
-- numbers. Ranks.luau decides who has earned what.

export type Look = {
	band: Color3?, -- a thin ring over the arm band
	stripes: number?, -- on the right sleeve
	boards: Color3?, -- the line on the shoulder boards
	stars: number?, -- on the shoulder boards
	ribbons: number?, -- rows on the chest
	buckle: Color3?,
	cuffs: Color3?,
	tabs: Color3?, -- on the collar
	cord: Color3?, -- from the shoulder to the chest
	title: string?,
}
export type Rank = { name: string, short: string, unlock: string?, look: Look? }
export type Medal = { id: string, name: string, line: string, isSecret: boolean? }
export type Job = { id: string, name: string, steps: { number } }
export type Order = { id: string, kind: string, text: string, need: number }

local STEEL = Color3.fromRGB(142, 150, 158)
local BRONZE = Color3.fromRGB(176, 112, 62)
local SILVER = Color3.fromRGB(205, 212, 220)
local GOLD = Color3.fromRGB(226, 176, 62)
local BLACK = Color3.fromRGB(26, 28, 32)
local WHITE = Color3.fromRGB(240, 240, 236)
local OLIVE = Color3.fromRGB(96, 104, 72)

local Service = {}

Service.Metals = { BRONZE, SILVER, GOLD }

-- What each rank adds. Everything before it stays on, unless it is replaced.
Service.Ranks = {
	{ name = "RECRUIT", short = "RCT" },
	{ name = "PRIVATE", short = "PVT", unlock = "STEEL ARM RING", look = { band = STEEL } },
	{ name = "PRIVATE FIRST CLASS", short = "PFC", unlock = "FIRST STRIPE", look = { stripes = 1 } },
	{ name = "SPECIALIST", short = "SPC", unlock = "SHOULDER BOARDS", look = { boards = OLIVE } },
	{ name = "CORPORAL", short = "CPL", unlock = "BRONZE ARM RING", look = { band = BRONZE } },
	{ name = "SERGEANT", short = "SGT", unlock = "SECOND STRIPE", look = { stripes = 2 } },
	{ name = "STAFF SERGEANT", short = "SSG", unlock = "SERVICE RIBBONS", look = { ribbons = 1 } },
	{ name = "SERGEANT FIRST CLASS", short = "SFC", unlock = "BRONZE SHOULDER BOARDS", look = { boards = BRONZE } },
	{ name = "MASTER SERGEANT", short = "MSG", unlock = "SILVER ARM RING", look = { band = SILVER } },
	{ name = "FIRST SERGEANT", short = "1SG", unlock = "THIRD STRIPE", look = { stripes = 3 } },
	{ name = "SERGEANT MAJOR", short = "SGM", unlock = "SECOND ROW OF RIBBONS", look = { ribbons = 2 } },
	{ name = "COMMAND SERGEANT MAJOR", short = "CSM", unlock = "SILVER SHOULDER BOARDS", look = { boards = SILVER } },
	{ name = "WARRANT OFFICER", short = "WO", unlock = "BRASS BUCKLE", look = { buckle = GOLD } },
	{ name = "CHIEF WARRANT OFFICER", short = "CWO", unlock = "SILVER CUFFS", look = { cuffs = SILVER } },
	{ name = "SECOND LIEUTENANT", short = "2LT", unlock = "GOLD ARM RING", look = { band = GOLD } },
	{ name = "FIRST LIEUTENANT", short = "1LT", unlock = "COLLAR TABS", look = { tabs = SILVER } },
	{ name = "CAPTAIN", short = "CPT", unlock = "GOLD SHOULDER BOARDS", look = { boards = GOLD } },
	{ name = "WATCH CAPTAIN", short = "WCP", unlock = "TITLE: OLD HAND", look = { title = "OLD HAND" } },
	{ name = "MAJOR", short = "MAJ", unlock = "THIRD ROW OF RIBBONS", look = { ribbons = 3 } },
	{ name = "LIEUTENANT COLONEL", short = "LTC", unlock = "GOLD CUFFS", look = { cuffs = GOLD } },
	{ name = "COLONEL", short = "COL", unlock = "SILVER CORD", look = { cord = SILVER } },
	{ name = "SENIOR COLONEL", short = "SCO", unlock = "TITLE: NIGHT WATCH", look = { title = "NIGHT WATCH" } },
	{ name = "BRIGADIER GENERAL", short = "BG", unlock = "ONE STAR", look = { stars = 1 } },
	{ name = "MAJOR GENERAL", short = "MG", unlock = "TWO STARS", look = { stars = 2 } },
	{ name = "LIEUTENANT GENERAL", short = "LTG", unlock = "THREE STARS", look = { stars = 3 } },
	{ name = "GENERAL", short = "GEN", unlock = "FOUR STARS", look = { stars = 4 } },
	{ name = "SECTOR MARSHAL", short = "SMR", unlock = "GOLD CORD", look = { cord = GOLD, tabs = GOLD } },
	{ name = "BASE COMMANDER", short = "BCO", unlock = "TITLE: IRON DOOR", look = { title = "IRON DOOR" } },
	{ name = "SUPREME COMMANDER", short = "SUP", unlock = "BLACK ARM RING", look = { band = BLACK } },
	{ name = "DIRECTOR", short = "DIR", unlock = "WHITE ARM RING", look = { band = WHITE, title = "DOES NOT EXIST" } },
} :: { Rank }

-- XP to reach each rank. A game earns about a thousand. The first promotion
-- comes inside the first one, then each takes a little longer than the last.
local EARLY = { 0, 300, 1000, 2000, 3200, 4600, 6200, 8000 }
Service.Needs = {} :: { number }
for index = 1, #Service.Ranks do
	Service.Needs[index] = EARLY[index] or Service.Needs[index - 1] + 2000 + (index - #EARLY) * 250
end

function Service.rankFor(xp: number): number
	local rank = 1
	for index, need in Service.Needs do
		if xp >= need then
			rank = index
		end
	end
	return rank
end

function Service.lookFor(rank: number): Look
	local look: { [string]: any } = {}
	for index = 1, math.min(rank, #Service.Ranks) do
		for name, value in (Service.Ranks[index].look or {}) :: { [string]: any } do
			look[name] = value
		end
	end
	return look :: any
end

-- Secret ones have no name until they are earned.
Service.Medals = {
	{ id = "FirstWatch", name = "FIRST WATCH", line = "Hold the base" },
	{ id = "Untouched", name = "BARELY A SCRATCH", line = "Hold it with 95% left" },
	{ id = "ByAThread", name = "BY A THREAD", line = "Hold it with 10% left or less" },
	{ id = "QuickDraw", name = "QUICK DRAW", line = "Beat a console in 8 seconds" },
	{ id = "LastSecond", name = "DOWN TO THE WIRE", line = "Beat an alarm in its last second" },
	{ id = "Switchboard", name = "SWITCHBOARD", line = "Beat 8 alarms in one round" },
	{ id = "ColdCase", name = "OPEN AND SHUT", line = "Close a case without a mistake" },
	{ id = "CleanSheet", name = "CLEAN SHEET", line = "Win a game without losing a round" },
	{ id = "DeepEnd", name = "THE DEEP END", line = "Win a game at DEFCON 1" },
	{ id = "TwoKeys", name = "TWO-MAN RULE", line = "Turn two keys together" },
	{ id = "SteadyVoice", name = "STEADY VOICE", line = "Take a device apart as a team" },
	{ id = "AllHands", name = "ALL HANDS", line = "Hold it with nobody idle, three or more" },
	{ id = "Shoulder", name = "SHOULDER TO SHOULDER", line = "Three of you brace one door" },
	{ id = "HotPotato", name = "HOT POTATO", line = "Three of you carry in one round" },
	{ id = "TakenBack", name = "OURS AGAIN", line = "Take a system back" },
	{ id = "StandingOrders", name = "STANDING ORDERS", line = "Finish every order of a day" },
	{ id = "Butterfingers", name = "BUTTERFINGERS", line = "Burnt three times in one round", isSecret = true },
	{ id = "MoralSupport", name = "SUPERVISOR", line = "Won it without lifting a finger", isSecret = true },
	{ id = "YesSir", name = "SIR, YES SIR", line = "Obeyed the wrong voice", isSecret = true },
	{ id = "WrongNumber", name = "WRONG NUMBER", line = "Hung up on a friend", isSecret = true },
	{ id = "MissedTheBus", name = "MISSED THE BUS", line = "It left with nobody aboard", isSecret = true },
	{ id = "HighGround", name = "HIGH GROUND", line = "Finished it from above", isSecret = true },
	{ id = "Trapped", name = "LIGHTNING IN A JAR", line = "It is very small in there", isSecret = true },
	{ id = "Blackout", name = "CANDLELIGHT", line = "Turned everything off", isSecret = true },
	{ id = "LetYouWin", name = "TOO EASY", line = "Stopped looking", isSecret = true },
	{ id = "AllEndings", name = "THE WHOLE STORY", line = "Saw every way it can end", isSecret = true },
} :: { Medal }
Service.Endings = 6

-- Bronze, silver and gold. Seconds of work, or things done.
Service.Jobs = {
	{ id = "Fires", name = "FIRES", steps = { 60, 300, 1000 } },
	{ id = "Drones", name = "DRONES", steps = { 25, 120, 400 } },
	{ id = "Floods", name = "FLOODS", steps = { 40, 200, 700 } },
	{ id = "Keys", name = "KEYS & DEVICES", steps = { 5, 25, 80 } },
	{ id = "Consoles", name = "CONSOLES", steps = { 25, 120, 400 } },
	{ id = "Repairs", name = "REPAIRS", steps = { 3, 12, 40 } },
} :: { Job }

-- 0 for no patch yet, then 1 to 3.
function Service.patchFor(job: Job, amount: number): number
	local step = 0
	for index, need in job.steps do
		if amount >= need then
			step = index
		end
	end
	return step
end

-- The whole crew works on these together. One person alone can finish any of
-- them, so none asks for a pair.
local DAILY: { Order } = {
	{ id = "Alarm", kind = "Alarm", text = "BEAT 15 ALARMS", need = 15 },
	{ id = "Foam", kind = "Foam", text = "40 SECONDS OF FOAM", need = 40 },
	{ id = "Swat", kind = "Swat", text = "HIT DRONES 20 TIMES", need = 20 },
	{ id = "Brace", kind = "Brace", text = "TAKE 12 BLOWS AT THE DOOR", need = 12 },
	{ id = "Cell", kind = "Cell", text = "CARRY FUEL FOR 20 SECONDS", need = 20 },
	{ id = "Wheel", kind = "Wheel", text = "40 SECONDS ON THE WHEELS", need = 40 },
	{ id = "Kit", kind = "Kit", text = "FIT A REPAIR KIT", need = 1 },
	{ id = "Hold", kind = "Hold", text = "HOLD THE BASE 3 TIMES", need = 3 },
	{ id = "Case", kind = "Case", text = "CLOSE A CASE", need = 1 },
}
local WEEKLY: { Order } = {
	{ id = "Hold", kind = "Hold", text = "HOLD THE BASE 15 TIMES", need = 15 },
	{ id = "Alarm", kind = "Alarm", text = "BEAT 120 ALARMS", need = 120 },
	{ id = "Game", kind = "Game", text = "WIN 3 GAMES", need = 3 },
	{ id = "Case", kind = "Case", text = "CLOSE 4 CASES", need = 4 },
	{ id = "Swat", kind = "Swat", text = "HIT DRONES 120 TIMES", need = 120 },
}
Service.DailyXp = 150
Service.WeeklyXp = 1000

-- The names in TWISTS (init.server.luau).
local TWISTS = { "FIRESTORM", "THE SWARM", "SIEGE", "MELTDOWN", "HIGH WATER", "LIGHTS OUT" }

export type Daily = { day: number, week: number, twist: string, orders: { Order }, weekly: Order }

-- The same for every server in the world, all day.
function Service.daily(): Daily
	local day = os.time() // 86400
	local week = (day + 3) // 7 -- from Monday
	local random = Random.new(day)
	local pool = table.clone(DAILY)
	random:Shuffle(pool)
	return {
		day = day,
		week = week,
		twist = TWISTS[random:NextInteger(1, #TWISTS)],
		orders = { pool[1], pool[2], pool[3] },
		weekly = WEEKLY[Random.new(week):NextInteger(1, #WEEKLY)],
	}
end

return Service
