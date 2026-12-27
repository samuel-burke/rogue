--!strict
-- Who is with whom on the main menu. The rules only, with nothing from Roblox
-- in them, so they can be tested outside Studio. server/Lobby.luau plays this
-- and client/Menu.luau draws it.
--
-- Everybody is always in a crew. Alone, it is a crew of one, so there is
-- nothing to make before a game can start: friends just join.

export type Member = { id: number, name: string, look: number, isReady: boolean }
export type Crew = {
	id: number,
	code: string, -- what a friend types to join
	members: { Member }, -- the first one leads
	isOpen: boolean, -- anybody may join, not only friends and those with the code
	level: number, -- how hard, 1 is the easiest
	leavesAt: number, -- when they go, or 0
	isGone: boolean, -- on their way: nobody joins or leaves now
	own: string?, -- the server they went to, for one who was left behind
}
export type Board = { crews: { Crew }, nextId: number }

local Crews = {}

Crews.MOST = 12
Crews.LOOKS = 8 -- so in a crew of more than that some faces are there twice, in other clothes
Crews.LEAVE_SECONDS = 4
-- No letters that look or sound like another one when said out loud.
Crews.LETTERS = "ACEFHJKLMNPRTUVWXY"
Crews.CODE_LENGTH = 4

function Crews.board(): Board
	return { crews = {}, nextId = 1 }
end

-- `random` gives a whole number from 1 to the number it is given.
function Crews.code(random: (most: number) -> number): string
	local text = ""
	for _ = 1, Crews.CODE_LENGTH do
		local at = random(#Crews.LETTERS)
		text ..= string.sub(Crews.LETTERS, at, at)
	end
	return text
end

-- What somebody typed, as a code, or nil if it cannot be one.
function Crews.read(text: unknown): string?
	if type(text) ~= "string" or #text > 24 then
		return nil
	end
	local clean = string.upper((string.gsub(text, "[^%a]", "")))
	if #clean ~= Crews.CODE_LENGTH then
		return nil
	end
	for index = 1, #clean do
		if not string.find(Crews.LETTERS, string.sub(clean, index, index), 1, true) then
			return nil
		end
	end
	return clean
end

function Crews.of(board: Board, user: number): (Crew?, Member?)
	for _, crew in board.crews do
		for _, member in crew.members do
			if member.id == user then
				return crew, member
			end
		end
	end
	return nil, nil
end

function Crews.byId(board: Board, id: unknown): Crew?
	for _, crew in board.crews do
		if crew.id == id then
			return crew
		end
	end
	return nil
end

function Crews.byCode(board: Board, code: string): Crew?
	for _, crew in board.crews do
		if crew.code == code then
			return crew
		end
	end
	return nil
end

function Crews.leads(crew: Crew, user: number): boolean
	return crew.members[1] ~= nil and crew.members[1].id == user
end

local function take(board: Board, user: number): Member?
	for index, crew in board.crews do
		for place, member in crew.members do
			if member.id == user then
				table.remove(crew.members, place)
				-- Whoever is left has to say so again.
				crew.leavesAt = 0
				if #crew.members == 0 then
					table.remove(board.crews, index)
				end
				return member
			end
		end
	end
	return nil
end

local function found(board: Board, member: Member, code: string): Crew
	member.isReady = false
	local crew: Crew = {
		id = board.nextId,
		code = code,
		members = { member },
		isOpen = false,
		level = 1,
		leavesAt = 0,
		isGone = false,
	}
	board.nextId += 1
	table.insert(board.crews, crew)
	return crew
end

-- Somebody new, in a crew of their own.
function Crews.add(board: Board, user: number, name: string, look: number, code: string): Crew
	take(board, user)
	return found(board, { id = user, name = name, look = look, isReady = false }, code)
end

-- They are gone from this server.
function Crews.remove(board: Board, user: number)
	take(board, user)
end

-- Everybody in a crew wears something else: `want`, or the next one nobody has. Once all
-- are taken, whatever they want.
function Crews.freeLook(taken: { [number]: boolean }, want: number): number
	for step = 0, Crews.LOOKS - 1 do
		local look = (want - 1 + step) % Crews.LOOKS + 1
		if not taken[look] then
			return look
		end
	end
	return want
end

local function worn(crew: Crew, but: number): { [number]: boolean }
	local taken = {}
	for _, member in crew.members do
		if member.id ~= but then
			taken[member.look] = true
		end
	end
	return taken
end

-- True if they are in it now.
function Crews.join(board: Board, user: number, crew: Crew): boolean
	local own = Crews.of(board, user)
	if own == crew then
		return true
	end
	if crew.isGone or #crew.members >= Crews.MOST or (own and own.isGone) then
		return false
	end
	local member = take(board, user)
	if not member then
		return false
	end
	member.isReady = false
	member.look = Crews.freeLook(worn(crew, user), member.look)
	table.insert(crew.members, member)
	crew.leavesAt = 0
	return true
end

-- For somebody who takes any crew: the fullest open one here with room.
function Crews.best(board: Board, user: number): Crew?
	local best: Crew? = nil
	for _, crew in board.crews do
		if crew.isOpen and not crew.isGone and #crew.members < Crews.MOST and Crews.of(board, user) ~= crew then
			if not best or #crew.members > #best.members then
				best = crew
			end
		end
	end
	return best
end

-- Back to a crew of one. True if that changed anything.
function Crews.leave(board: Board, user: number, code: string): boolean
	local crew = Crews.of(board, user)
	if not crew or crew.isGone or #crew.members < 2 then
		return false
	end
	local member = take(board, user)
	if member then
		found(board, member, code)
	end
	return member ~= nil
end

-- What a player asked for about the crew they are in. True if it changed.
-- `open` is the hardest this crew may pick.
function Crews.act(board: Board, user: number, action: string, value: unknown, clock: number, open: number): boolean
	local crew, member = Crews.of(board, user)
	if not crew or not member or crew.isGone then
		return false
	end
	local isLeader = Crews.leads(crew, user)
	if action == "Look" then
		if type(value) ~= "number" or value % 1 ~= 0 or value < 1 or value > Crews.LOOKS then
			return false
		end
		local taken = worn(crew, user)
		if taken[value] and Crews.freeLook(taken, value) ~= value then
			return false
		end
		member.look = value
		return true
	elseif action == "Ready" and type(value) == "boolean" then
		member.isReady = value
		return true
	elseif action == "Open" and type(value) == "boolean" and isLeader then
		crew.isOpen = value
		return true
	elseif action == "Level" and type(value) == "number" and isLeader and crew.leavesAt == 0 then
		if value % 1 ~= 0 or value < 1 or value > open then
			return false
		end
		crew.level = value
		return true
	elseif action == "Start" and isLeader and crew.leavesAt == 0 then
		crew.leavesAt = clock + Crews.LEAVE_SECONDS
		return true
	elseif action == "Stop" and crew.leavesAt > 0 then
		-- Anybody may ask for a moment.
		crew.leavesAt = 0
		member.isReady = false
		return true
	end
	return false
end

-- The crews whose time has come. Each is given once.
function Crews.leaving(board: Board, clock: number): { Crew }
	local list = {}
	for _, crew in board.crews do
		if crew.leavesAt > 0 and not crew.isGone and clock >= crew.leavesAt then
			crew.isGone = true
			table.insert(list, crew)
		end
	end
	return list
end

-- It did not work: they are all still here.
function Crews.stay(crew: Crew)
	crew.isGone = false
	crew.leavesAt = 0
end

return Crews
