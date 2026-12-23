--!strict
-- An order to connect a roof antenna. Sometimes the AI sent it. A real order
-- uses the exact number in the directory, for a line that is on air tonight.

export type Line = { name: string, number: string, status: string }
export type Order = { target: string, line: string, isTrick: boolean, directory: { Line } }

local PLACES = {
	{ name = "CANADA RELAY", code = "CAN" },
	{ name = "COAST GUARD", code = "CGD" },
	{ name = "AIR RESCUE", code = "AIR" },
	{ name = "OCEAN CABLE", code = "OCN" },
	{ name = "STORM CENTER", code = "STM" },
}

local Order = {}

local function digits(random: Random): string
	return string.format("%04d", random:NextInteger(1000, 9999))
end

function Order.new(random: Random, trickChance: number): Order
	local places = table.clone(PLACES)
	random:Shuffle(places)

	local directory: { Line } = {}
	for index = 1, 4 do
		table.insert(directory, {
			name = places[index].name,
			number = `{places[index].code}-{digits(random)}`,
			status = if random:NextNumber() < 0.5 then "ON AIR" else "OFF AIR",
		})
	end

	local target = directory[random:NextInteger(1, #directory)]
	local isTrick = random:NextNumber() < trickChance
	local line = target.number
	target.status = "ON AIR"
	if isTrick then
		if random:NextNumber() < 0.4 then
			-- The number is right, but nobody is on that line tonight.
			target.status = "OFF AIR"
		else
			-- One digit off, so it only shows if somebody really checks.
			local at = random:NextInteger(5, 8)
			local old = tonumber(string.sub(line, at, at)) :: number
			local new = (old + random:NextInteger(1, 9)) % 10
			line = string.sub(line, 1, at - 1) .. new .. string.sub(line, at + 1)
		end
	end

	return { target = target.name, line = line, isTrick = isTrick, directory = directory }
end

return Order
