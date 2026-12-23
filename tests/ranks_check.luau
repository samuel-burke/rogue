--!strict
-- Checks the lists behind the service record: ranks climb, names are used once,
-- looks build up, and the orders are the same however often they are asked for.

local ServerScriptService = game:GetService("ServerScriptService")

return function(): string
	local server = ServerScriptService:FindFirstChild("Server") or ServerScriptService:FindFirstChildWhichIsA("Script")
	assert(server, "no server script")
	local Service = (require :: any)(server:FindFirstChild("Service"))
	local Credits = { Alarm = true, Foam = true, Swat = true, Brace = true, Cell = true, Wheel = true, Kit = true }
	local Rounds = { Hold = true, Case = true, Game = true }

	assert(#Service.Ranks == 30 and #Service.Needs == 30, "there should be thirty ranks")
	local shorts = {}
	for index, rank in Service.Ranks do
		assert(not shorts[rank.short], `{rank.short} is used twice`)
		shorts[rank.short] = true
		assert(index == 1 or Service.Needs[index] > Service.Needs[index - 1], `{rank.name} costs less than the one before`)
		assert(Service.rankFor(Service.Needs[index]) == index, `{rank.name} is not reached at its own XP`)
		assert(index == 1 or Service.rankFor(Service.Needs[index] - 1) == index - 1, `{rank.name} comes too early`)
	end
	local top = Service.lookFor(30)
	assert(top.stars == 4 and top.stripes == 3 and top.ribbons == 3 and top.cord, "the top rank has lost something")
	assert(next(Service.lookFor(1)) == nil, "a recruit should wear nothing extra")

	local ids = {}
	for _, medal in Service.Medals do
		assert(not ids[medal.id], `{medal.id} is there twice`)
		ids[medal.id] = true
	end
	for _, job in Service.Jobs do
		assert(Service.patchFor(job, job.steps[1] - 1) == 0 and Service.patchFor(job, job.steps[3]) == 3, `{job.id} patches are off`)
	end

	local a, b = Service.daily(), Service.daily()
	assert(#a.orders == 3 and a.twist == b.twist and a.weekly.id == b.weekly.id, "the orders change by themselves")
	local seen = {}
	for index, order in a.orders do
		assert(order.id == b.orders[index].id and not seen[order.id], "the orders are not three different ones")
		assert(Credits[order.kind] or Rounds[order.kind], `nothing counts {order.kind}`)
		seen[order.id] = true
	end
	return `ranks ok: top at {Service.Needs[30]} XP, today {a.twist}, {a.orders[1].text}, {a.orders[2].text}, {a.orders[3].text}`
end
