--!strict
-- What each player has in their hands, for everything that can be held.
--
-- A light thing (a tool, the extinguisher, a sidearm) fills one hand. Only one
-- is out at a time: taking out another puts the first one away. A heavy load (a
-- crate, a cable, a fuel cell, a rocket part) fills both, so whatever was out
-- goes away first and nothing comes out until the load is down.
--
-- One button puts away or puts down whatever it is: `Hands.away`. So nothing can
-- get stuck in a hand, as long as whoever gives it says how to let go of it:
--
--   Hands.take(player, "Crowbar", stow)     take it out. False if it cannot be
--   Hands.offer(player, "Sidearm", stow)    the same, but never pushes anything
--                                           out, and not after "put away"
--   Hands.free(player, "Crowbar")           it is gone from the hand
--   Hands.load(player, "CRATE", putDown)    before setting `Burden`
--
-- `stow` and `putDown` take it off the player. They may call `free`.
--
-- The clients read two attributes on the player: `InHand`, the light thing that
-- is out, and `Load`, the heavy one. Both are nil when there is none. A load ends
-- by itself when `Burden` is cleared.

local Players = game:GetService("Players")

type Held = { what: string, letGo: () -> () }

local Hands = {}

local light: { [Player]: Held } = {}
local heavy: { [Player]: Held } = {}
-- Who put their hands empty on purpose. Until they take something out again.
local emptied: { [Player]: boolean } = {}

local function share(player: Player)
	local out, load = light[player], heavy[player]
	player:SetAttribute("InHand", if out then out.what else nil)
	player:SetAttribute("Load", if load then load.what else nil)
end

-- Alive, on foot and with a hand free.
function Hands.canTake(player: Player): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or humanoid.SeatPart then
		return false
	end
	return heavy[player] == nil and player:GetAttribute("Burden") == nil
end

-- Puts away the light thing, and says if there was one.
function Hands.stow(player: Player): boolean
	local old = light[player]
	if not old then
		return false
	end
	-- Cleared first, so a `free` from inside `letGo` finds nothing left to do.
	light[player] = nil
	old.letGo()
	share(player)
	return true
end

function Hands.take(player: Player, what: string, stow: () -> ()): boolean
	if not Hands.canTake(player) then
		return false
	end
	Hands.stow(player)
	light[player] = { what = what, letGo = stow }
	emptied[player] = nil
	share(player)
	return true
end

function Hands.offer(player: Player, what: string, stow: () -> ()): boolean
	if light[player] or emptied[player] then
		return false
	end
	return Hands.take(player, what, stow)
end

function Hands.free(player: Player, what: string)
	local old = light[player]
	if old and old.what == what then
		light[player] = nil
		share(player)
	end
end

function Hands.load(player: Player, what: string, putDown: () -> ())
	local old = heavy[player]
	if old then
		heavy[player] = nil
		old.letGo()
	end
	Hands.stow(player)
	heavy[player] = { what = what, letGo = putDown }
	share(player)
end

-- The button. A load goes down before anything goes away.
function Hands.away(player: Player): boolean
	local load = heavy[player]
	if load then
		heavy[player] = nil
		load.letGo()
		share(player)
		return true
	end
	if Hands.stow(player) then
		emptied[player] = true
		return true
	end
	return false
end

function Hands.holding(player: Player): string?
	local out = light[player]
	return if out then out.what else nil
end

local function watch(player: Player)
	-- A load that ended some other way: delivered, dropped by a shock, dead.
	player:GetAttributeChangedSignal("Burden"):Connect(function()
		if player:GetAttribute("Burden") == nil then
			if heavy[player] then
				heavy[player] = nil
				share(player)
			end
		else
			Hands.stow(player)
		end
	end)
	-- Nobody drives with a crowbar in their fist.
	local function arrive(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 20)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid:GetPropertyChangedSignal("SeatPart"):Connect(function()
				if humanoid.SeatPart then
					Hands.stow(player)
				end
			end)
		end
	end
	player.CharacterAdded:Connect(arrive)
	if player.Character then
		task.spawn(arrive, player.Character)
	end
	share(player)
end

local started = false

function Hands.start()
	if started then
		return
	end
	started = true
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		light[player] = nil
		heavy[player] = nil
		emptied[player] = nil
	end)
end

return Hands
