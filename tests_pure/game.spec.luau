--!nocheck
-- Whole games on the whole server (support/server.luau): from the opening film to the
-- card at the end, and round again. The days themselves are cut short here, as in
-- Studio (HuntSkip); hunt_server.spec.luau and last_night.spec.luau play them.

local Server = require("./support/server")

-- Writes down what everybody sees, one word for each thing that begins.
local function watch(s)
	s.log = {}
	local round = s.round
	local function note(word)
		if s.log[#s.log] ~= word then
			table.insert(s.log, word)
		end
	end
	local last = {}
	s.world.services.RunService.Heartbeat:Connect(function()
		local function changed(name, value)
			if last[name] ~= value then
				last[name] = value
				return true
			end
			return false
		end
		if changed("Scene", round:GetAttribute("Scene")) and (last.Scene or "") ~= "" then
			note("film:" .. s.read("Scene").kind)
		end
		if changed("DayScene", round:GetAttribute("DayScene")) and (last.DayScene or "") ~= "" then
			note("scene")
		end
		if changed("State", round:GetAttribute("State")) then
			note(last.State)
		end
		if changed("FirstJob", round:GetAttribute("FirstJob")) and last.FirstJob ~= "" and last.FirstJob ~= nil then
			note("job")
		end
		if changed("Break", round:GetAttribute("Break")) and (last.Break or "") ~= "" then
			note("break")
		end
	end)
end

-- Ends every day like this, and the last night like that.
local function play(s, days, night)
	local index, kinds = 0, {}
	local isDay, isNight = false, false
	local done = s.until_(1500, function()
		local state = s.round:GetAttribute("State")
		local space = s.services.Workspace
		if state == "Assault" and not isDay then
			isDay = true
			index += 1
			table.insert(kinds, s.read("Twist").name)
			space:SetAttribute("HuntSkip", if days[index] then "Win" else "Lose")
		elseif state ~= "Assault" then
			isDay = false
		end
		if state == "Launch" and not isNight then
			isNight = true
			space:SetAttribute("HuntSkip", night)
		end
		return (s.round:GetAttribute("GameEnd") or "") ~= ""
	end)
	return done, kinds
end

return function(t)
	t.test("a won game: opening, three days with films and rests between, the last night, an ending", function()
		local s = Server(2)
		watch(s)
		local done, kinds = play(s, { true, false, true, true }, "Copy")
		t.ok(done, "it ends: " .. table.concat(s.log, " "))
		print(table.concat(s.log, " "))
		t.eq(#kinds, 4)
		t.eq(kinds[1], "THE HUNT")
		print(s.round:GetAttribute("GameEnd"))
	end)
end
