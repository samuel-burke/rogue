--!strict
-- When every shot of a scene is on, the ones after its last words too. The
-- times all come from SceneCues, so picture, sound and server keep one clock.
--
--   ScenePlan.of("Opening", lines)   { shot, at, seconds }, from the first line
--   ScenePlan.of("Launch", {})       no story lines: every shot at its own length
--
-- No Roblox in here, so it can be tested outside Studio.

local Days = require(script.Parent.Days)
local SceneCues = require(script.Parent.SceneCues)

local ScenePlan = {}

function ScenePlan.of(name: string, lines: { SceneCues.Line }): { SceneCues.Step }
	local shots = SceneCues.SCENES[name].shots
	local steps = SceneCues.plan(name, lines)
	local last = steps[#steps]
	local at = if last then last.at + last.seconds else 0
	for index = (if last then last.shot else 0) + 1, #shots do
		table.insert(steps, { shot = index, at = at, seconds = shots[index].seconds })
		at += shots[index].seconds
	end
	return steps
end

-- The same for a night or a morning, whose list of shots is its own.
function ScenePlan.day(film: Days.Film): { SceneCues.Step }
	local steps: { SceneCues.Step } = {}
	local at = 0
	for index, shot in film.shots do
		table.insert(steps, { shot = index, at = at, seconds = shot.seconds })
		at += shot.seconds
	end
	return steps
end

-- How long a story scene goes on, with the shots after its last words. One that
-- has no storyboard is as long as its lines.
function ScenePlan.length(kind: string, lines: { SceneCues.Line }): number
	local name = SceneCues.nameOf(kind, lines)
	if name then
		local steps = ScenePlan.of(name, lines)
		local last = steps[#steps]
		return last.at + last.seconds
	end
	local seconds = 0
	for _, line in lines do
		seconds += line.seconds
	end
	return seconds
end

return ScenePlan
