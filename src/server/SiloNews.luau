--!strict
-- Tells every screen how it stands with the missiles (shared/Silo.luau): the round
-- attribute `Silo`. Hunt.luau and LastNight.luau call this on every step.

local HttpService = game:GetService("HttpService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Silo = require(ReplicatedStorage.Shared.Silo)
local Crisis = require(script.Parent.Crisis)

local SiloNews = {}
local launchAt: number? = nil

function SiloNews.tell(round: Instance, silo: Silo.Silo?, crew: number?)
	local text = ""
	if silo then
		-- Between two tries there is no alarm for a moment: the time stays what it was.
		local endsAt = if silo.stage == "Count" then Crisis.endsAt(Silo.SITE) else nil
		if endsAt then
			local at = endsAt + Silo.after(silo, crew or 1)
			if not launchAt or math.abs(at - launchAt) > 0.5 then
				launchAt = math.round(at * 10) / 10
			end
		elseif silo.stage ~= "Count" then
			launchAt = nil
		end
		text = HttpService:JSONEncode({ stage = silo.stage, try = silo.try, launchAt = launchAt })
	else
		launchAt = nil
	end
	-- No clock waits for anybody once they are counting.
	Crisis.setFirm(silo ~= nil and silo.stage == "Count")
	if round:GetAttribute("Silo") ~= text then
		round:SetAttribute("Silo", text)
	end
end

return SiloNews
