--!strict
-- The one line of news on the crew's screens (client/HuntHud.luau, HuntSay). What
-- is said in one step is one line, so that the reason for something is not lost
-- under what came of it.
--
--   HuntNews.say(text, tone, cue)   as often as there is something
--   HuntNews.tell()                 once a step: everybody hears it

local HttpService = game:GetService("HttpService")

local HuntNews = {}

local round: Instance
local number = 0
local lines: { string } = {}
local toneNow = "Plain"
local cueNow: string? = nil -- the first that comes with it, for the ears

function HuntNews.setup(newRound: Instance)
	round = newRound
	round:SetAttribute("HuntSay", "")
end

function HuntNews.say(text: string, tone: string, cue: string?)
	if #lines == 0 or toneNow == "Plain" then
		toneNow = tone
	end
	cueNow = cueNow or cue
	table.insert(lines, text)
end

function HuntNews.tell()
	if #lines > 0 then
		number += 1
		round:SetAttribute("HuntSay", HttpService:JSONEncode({ n = number, text = table.concat(lines, " "), tone = toneNow, cue = cueNow }))
		cueNow = nil
		table.clear(lines)
	end
end

return HuntNews
