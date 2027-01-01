--!strict
-- What is known about where EON is, on the big wall (shared/Tricks.luau): the ring that the
-- echo leaves across the circle, and a line of words for what was seen and heard. It does not
-- say which places that leaves. server/Hunt.luau shares it as `clues` in the round's Hunt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HuntMap = require(ReplicatedStorage.Shared.HuntMap)
local Search = require(ReplicatedStorage.Shared.Search)
local Tricks = require(ReplicatedStorage.Shared.Tricks)
local Kit = require(script.Parent.ScreenKit)

local PAPER = Color3.fromRGB(232, 236, 238)
local RED = Color3.fromRGB(255, 60, 45)

local TrickWall = {}

-- PLAIN RULES (tests_pure/tricks.spec.luau) -----------------------------------------------

-- What the server sent, without anything that is not one.
function TrickWall.read(value: unknown): { Tricks.Clue }
	local list: { Tricks.Clue } = {}
	for _, one in if type(value) == "table" then value :: { any } else {} do
		if type(one) ~= "table" then
			continue
		elseif one.kind == "Echo" and type(one.from) == "number" and type(one.to) == "number" and one.to > one.from then
			table.insert(list, { kind = "Echo", word = nil, from = one.from, to = one.to })
		elseif (one.kind == "Sound" and Search.SOUNDS[one.word]) or (one.kind == "Witness" and Tricks.SEEN[one.word]) then
			table.insert(list, { kind = one.kind, word = one.word, from = nil, to = nil })
		end
	end
	return list
end

function TrickWall.words(clues: { Tricks.Clue }): string
	local words = {}
	for _, clue in clues do
		local text = if clue.kind == "Echo" then `ECHO: {clue.from} TO {clue.to} OUT` elseif clue.kind == "Witness" then `SEEN: {Tricks.SEEN[clue.word or ""]}` else `HEARD: {Search.SOUNDS[clue.word or ""]}`
		table.insert(words, string.upper((string.gsub(text, "%.$", ""))))
	end
	return table.concat(words, "   ")
end

-- THE WALL ------------------------------------------------------------------------------

-- `top` is where the words go, at x, y and that wide. `pins` lies on the map.
function TrickWall.new(top: Instance, pins: Instance, x: number, y: number, wide: number): (clues: { Tricks.Clue }?) -> ()
	local label = Kit.text(top, x, y, wide, 32, 28, PAPER)
	label.Name = "Known"
	label.TextWrapped = false
	Kit.fit(label)

	local ring = Instance.new("Frame")
	ring.Name = "Echo"
	ring.BackgroundTransparency = 1
	ring.Visible = false
	ring.Parent = pins
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = ring
	-- As thick as the echo is uncertain, and it lies outside of the frame.
	local band = Kit.stroke(ring, RED, 0.84, 1)

	return function(clues: { Tricks.Clue }?)
		local list = clues or {}
		label.Text = TrickWall.words(list)
		local echo: Tricks.Clue? = nil
		for _, clue in list do
			echo = if clue.kind == "Echo" then clue else echo
		end
		ring.Visible = echo ~= nil
		if echo and echo.from and echo.to then
			local bx, by = HuntMap.toWall(HuntMap.BASE.x, HuntMap.BASE.z)
			local r = math.max(1, echo.from) * HuntMap.SCALE
			ring.Position = UDim2.fromOffset(bx - r, by - r)
			ring.Size = UDim2.fromOffset(r * 2, r * 2)
			band.Thickness = (echo.to - echo.from) * HuntMap.SCALE
		end
	end
end

return TrickWall
