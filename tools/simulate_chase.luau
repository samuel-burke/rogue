--!nocheck
-- EON's helicopter after a car, on every way of the map, out and home.
--   lune run tools/simulate_chase
local Pursuit = require("../tests_pure/support/pursuit")
local SEEDS = 8
local base = {}
for _, driver in { "Throttle", "Same", "Looks" } do
	local calm = Pursuit.many(driver, 1, false)
	local sum, list = Pursuit.many(driver, SEEDS)
	base[driver] = calm.time
	local worst, met, bursts = 0, 0, {}
	for _, run in list do
		worst = math.max(worst, run.hurt)
		met += if run.bursts > 0 then 1 else 0
		bursts[run.bursts] = (bursts[run.bursts] or 0) + 1
	end
	print(string.format("%-9s %.1f s (%.1f without it)  bursts %.2f, in %d%% of the drives  hits %.2f, %.0f off the car, %.0f at worst", driver, sum.time, calm.time, sum.bursts, 100 * met / #list, sum.hits, sum.hurt, worst))
	print(string.format("          boosted %.1f s  darts %.2f, hit %.2f  near misses %.2f  lost it under cover %.2f  overshot %.2f  bolder to %.1f", sum.boosted, sum.darts, sum.jams, sum.close, sum.slips, sum.overshoots, sum.stage))
	local text = {}
	for n = 0, 6 do
		table.insert(text, `{n}: {bursts[n] or 0}`)
	end
	print("          drives by bursts  " .. table.concat(text, "  "))
	local close = {}
	for _, run in list do
		for _, far in run.near or {} do
			table.insert(close, string.format("%.0f", far))
		end
	end
	print("          nearest round of each burst  " .. table.concat(close, " ", 1, math.min(40, #close)))
	local by = {}
	for _, run in list do
		by[run.name] = by[run.name] or { 0, 0, 0 }
		by[run.name][1] += run.bursts / SEEDS
		by[run.name][2] += run.time / SEEDS
		by[run.name][3] += run.hurt / SEEDS
	end
	if driver == "Throttle" then
		for name, two in by do
			print(string.format("            %-15s bursts %.1f in %.0f s, %.0f", name, two[1], two[2], two[3]))
		end
	end
end
