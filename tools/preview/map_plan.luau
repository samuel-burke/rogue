--!nocheck
-- Writes the country's plan (src/shared/MapPlan.luau) down for map_plan.py to draw:
--   lune run tools/preview/map_plan /tmp/plan.json
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Plan = require("../../src/shared/MapPlan")
local out = {}
for key, value in Plan do
	if type(value) ~= "function" then
		out[key] = value
	end
end
out.panels = Plan.panels()
out.trees = Plan.trees()
out.smooth = {}
for _, road in Plan.ROADS do
	table.insert(out.smooth, { name = road.name, wide = road.wide, isDirt = road.isDirt or false, points = Plan.smooth(road.points, road.bend or 0, 8) })
end
out.routes = {}
for part, list in Plan.ROUTES do
	out.routes[part] = {}
	for _, points in list do
		local path = Plan.smooth(points, 30, 8)
		table.insert(out.routes[part], { points = path, long = Plan.length(path) })
	end
end
local step, rows = 4, {}
for z = -300, 700, step do
	local row = {}
	for x = -860, 800, step do
		table.insert(row, math.floor(Plan.height(x, z) * 10) / 10)
	end
	table.insert(rows, row)
end
out.land = { x0 = -860, z0 = -300, step = step, rows = rows }
fs.writeFile(process.args[1], serde.encode("json", out))
for part, list in out.routes do
	print(part, math.round(list[1].long), math.round(list[2].long))
end
print(#out.trees, "trees")
