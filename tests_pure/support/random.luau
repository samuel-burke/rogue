--!nocheck
-- A pretend Random, for rules that are handed one.
return function(seed: number)
	local self, state = {}, seed * 7919 % 2147483647
	function self:NextNumber(a, b)
		state = state * 48271 % 2147483647
		local x = state / 2147483647
		return if a then a + (b - a) * x else x
	end
	function self:NextInteger(a, b)
		return a + math.floor(self:NextNumber() * (b - a + 1))
	end
	function self:Shuffle(list)
		for index = #list, 2, -1 do
			local other = self:NextInteger(1, index)
			list[index], list[other] = list[other], list[index]
		end
	end
	return self
end
