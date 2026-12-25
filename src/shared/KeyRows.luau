--!strict
-- Where the caps of a watch desk's keyboard are (client/Keyboards.luau). No letters:
-- Samuel, Dec 24: "Just the bumps no letters needed."
--
-- The same rows as assets/desk/build_desk.py. One unit is U studs. A number is a gap,
-- a table is a run of caps: how many, how wide, and which kind.

local KeyRows = {}

export type Kind = "Plain" | "Dull" | "Warm"
export type Cap = { x: number, z: number, wide: number, deep: number, kind: Kind }

KeyRows.U = 0.138
KeyRows.WIDE = 22.5
KeyRows.DEEP = 6.25
KeyRows.TALL = 0.09
KeyRows.GAP = 0.02 -- studs between two of them
KeyRows.BED = Vector3.new(3.24, 0.05, 1.1) -- the plate they stand on

type Run = { many: number, wide: number?, kind: Kind?, deep: number? }
local ROWS: { { from: number, runs: { Run | number } } } = {
	{ from = 0, runs = { { many = 1, kind = "Warm" }, 1, { many = 4 }, 0.5, { many = 4 }, 0.5, { many = 4 }, 0.25, { many = 3, kind = "Dull" } } },
	{ from = 1.25, runs = { { many = 13 }, { many = 1, wide = 2, kind = "Dull" }, 0.25, { many = 3, kind = "Dull" }, 0.25, { many = 4, kind = "Dull" } } },
	{ from = 2.25, runs = { { many = 1, wide = 1.5, kind = "Dull" }, { many = 12 }, { many = 1, wide = 1.5 }, 0.25, { many = 3, kind = "Dull" }, 0.25, { many = 3 }, { many = 1, kind = "Dull", deep = 2 } } },
	{ from = 3.25, runs = { { many = 1, wide = 1.75, kind = "Dull" }, { many = 11 }, { many = 1, wide = 2.25, kind = "Warm" }, 3.5, { many = 3 } } },
	{ from = 4.25, runs = { { many = 1, wide = 2.25, kind = "Dull" }, { many = 10 }, { many = 1, wide = 2.75, kind = "Dull" }, 1.25, { many = 1, kind = "Dull" }, 1.25, { many = 3 }, { many = 1, kind = "Dull", deep = 2 } } },
	{ from = 5.25, runs = { { many = 3, wide = 1.25, kind = "Dull" }, { many = 1, wide = 6.25 }, { many = 4, wide = 1.25, kind = "Dull" }, 0.25, { many = 3, kind = "Dull" }, 0.25, { many = 1, wide = 2 }, { many = 1 } } },
}

-- From the middle of the plate, +X to the right and +Z to whoever types.
function KeyRows.caps(): { Cap }
	local list: { Cap } = {}
	local unit = KeyRows.U
	for _, row in ROWS do
		local x = 0
		for _, run in row.runs do
			if type(run) == "number" then
				x += run
				continue
			end
			local wide, deep = run.wide or 1, run.deep or 1
			for _ = 1, run.many do
				table.insert(list, {
					x = (x + wide / 2 - KeyRows.WIDE / 2) * unit,
					z = (row.from + deep / 2 - KeyRows.DEEP / 2) * unit,
					wide = wide * unit - KeyRows.GAP,
					deep = deep * unit - KeyRows.GAP,
					kind = run.kind or "Plain",
				})
				x += wide
			end
		end
	end
	return list
end

return KeyRows
