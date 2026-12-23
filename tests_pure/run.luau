--!strict
-- Runs the pure-logic tests outside Roblox Studio, with Lune
-- (https://lune-org.github.io/docs). From the repo folder:
--
--   lune run tests_pure/run
--   lune run tests_pure/run radar flood    only the files named, to run some side by side
--
-- Each *.spec.luau file here returns `function(t)` and calls t.test for each
-- check. Only modules with no `game` in them can be tested this way: today the
-- puzzle makers in src/shared/Cyber.

local fs = require("@lune/fs")
local process = require("@lune/process")

local passed, failed = 0, 0
local failures: { string } = {}

local function fmt(value: any): string
	if type(value) == "string" then
		return string.format("%q", value)
	end
	return tostring(value)
end

local function makeT(file: string)
	local t = {}
	function t.test(name: string, fn: () -> ())
		local ok, err = pcall(fn)
		if ok then
			passed += 1
		else
			failed += 1
			table.insert(failures, `{file} > {name}\n    {err}`)
		end
	end
	function t.ok(condition: any, message: string?)
		if not condition then
			error(message or "expected a true value", 2)
		end
	end
	function t.eq(actual: any, expected: any, message: string?)
		if actual ~= expected then
			error(`{message or "not equal"}: got {fmt(actual)}, wanted {fmt(expected)}`, 2)
		end
	end
	return t
end

local here = "tests_pure"
local names = fs.readDir(here)
table.sort(names)
for _, name in names do
	local isWanted = #process.args == 0 or table.find(process.args, (string.gsub(name, "%.spec%.luau$", ""))) ~= nil
	if isWanted and string.match(name, "%.spec%.luau$") then
		local path = `./{string.gsub(name, "%.luau$", "")}`
		local ok, spec = pcall(require, path)
		if not ok then
			failed += 1
			table.insert(failures, `{name} did not load\n    {spec}`)
		else
			(spec :: any)(makeT(name))
		end
	end
end

print(`{passed} passed, {failed} failed`)
for _, line in failures do
	print("FAIL " .. line)
end
process.exit(if failed == 0 then 0 else 1)
