--!strict
-- Somebody who reads the news: head and shoulders at a desk, in a ViewportFrame.
-- The face is built as the crew's is (server/CrewFace.luau): level eyes under a
-- heavy lid, flat brows and a straight mouth. Not round and not smiling: Samuel
-- turned that down.
--
--   Anchor.on(page, 0, 0, 280, 220, Anchor.PEOPLE[2])
--
-- Nothing in it moves, so a phone draws each one once. Places are from the
-- middle of the head, which looks towards -Z.

local Anchor = {}

export type Look = { skin: Color3, hair: Color3, long: boolean, coat: Color3, tie: Color3, iris: Color3, light: Color3 }

local PLAIN = Color3.fromRGB(226, 230, 238)
Anchor.PEOPLE = {
	{ skin = Color3.fromRGB(204, 158, 128), hair = Color3.fromRGB(92, 88, 86), long = false, coat = Color3.fromRGB(46, 52, 66), tie = Color3.fromRGB(116, 40, 40), iris = Color3.fromRGB(84, 98, 104), light = PLAIN },
	{ skin = Color3.fromRGB(122, 82, 60), hair = Color3.fromRGB(28, 22, 21), long = true, coat = Color3.fromRGB(110, 48, 52), tie = Color3.fromRGB(110, 48, 52), iris = Color3.fromRGB(44, 30, 24), light = PLAIN },
	{ skin = Color3.fromRGB(94, 62, 46), hair = Color3.fromRGB(24, 20, 20), long = false, coat = Color3.fromRGB(70, 66, 58), tie = Color3.fromRGB(52, 74, 104), iris = Color3.fromRGB(40, 27, 21), light = PLAIN },
	{ skin = Color3.fromRGB(218, 176, 150), hair = Color3.fromRGB(116, 78, 48), long = true, coat = Color3.fromRGB(48, 74, 80), tie = Color3.fromRGB(48, 74, 80), iris = Color3.fromRGB(76, 92, 74), light = PLAIN },
} :: { Look }
-- Everybody's face, once EON has the channels. No color in it but the eyes.
Anchor.EON = {
	skin = Color3.fromRGB(170, 166, 164),
	hair = Color3.fromRGB(34, 36, 42),
	long = false,
	coat = Color3.fromRGB(24, 28, 36),
	tie = Color3.fromRGB(14, 16, 20),
	iris = Color3.fromRGB(255, 36, 24),
	light = Color3.fromRGB(196, 214, 238),
} :: Look

local FRONT = -0.56 -- where the skin is
local EYE_X, EYE_Y = 0.22, 0.05
local LINE = Color3.fromRGB(30, 20, 17)
local SHIRT = Color3.fromRGB(196, 198, 200)

function Anchor.on(page: Instance, x: number, y: number, wide: number, tall: number, who: Look): ViewportFrame
	local view = Instance.new("ViewportFrame")
	view.Name = "Anchor"
	view.BorderSizePixel = 0
	view.BackgroundTransparency = 1
	view.Position = UDim2.fromOffset(x, y)
	view.Size = UDim2.fromOffset(wide, tall)
	view.Ambient = who.light:Lerp(Color3.new(), 0.42)
	view.LightColor = who.light
	view.LightDirection = Vector3.new(0.7, -0.8, 1)

	local function add(size: Vector3, at: CFrame, color: Color3)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
		p.Material = Enum.Material.SmoothPlastic
		p.Size = size
		p.CFrame = at
		p.Color = color
		p.Parent = view
	end
	-- Something on the face. `out` is how far it stands off the skin.
	local function onFace(px: number, py: number, w: number, h: number, out: number, color: Color3, turn: number?)
		add(Vector3.new(w, h, out + 0.03), CFrame.new(px, py, FRONT - (out - 0.03) / 2) * CFrame.Angles(0, 0, math.rad(turn or 0)), color)
	end
	local shade = who.skin:Lerp(Color3.fromRGB(60, 34, 30), 0.32)

	-- The head: narrower at the jaw, so that it is no plain block.
	add(Vector3.new(1.12, 0.86, 1.12), CFrame.new(0, 0.16, 0), who.skin)
	add(Vector3.new(0.98, 0.42, 1.06), CFrame.new(0, -0.4, 0.02), who.skin)
	add(Vector3.new(0.62, 0.12, 0.96), CFrame.new(0, -0.63, 0.04), who.skin)
	for side = -1, 1, 2 do
		add(Vector3.new(0.12, 0.3, 0.24), CFrame.new(side * 0.6, 0, 0.05), shade)
		onFace(side * EYE_X, EYE_Y, 0.2, 0.09, 0.004, Color3.fromRGB(176, 172, 164))
		onFace(side * (EYE_X - 0.006), EYE_Y, 0.085, 0.09, 0.01, who.iris)
		onFace(side * EYE_X, EYE_Y + 0.066, 0.24, 0.055, 0.035, who.skin, side * 2)
		onFace(side * EYE_X, EYE_Y + 0.036, 0.22, 0.02, 0.028, LINE, side * 2)
		onFace(side * EYE_X, EYE_Y - 0.075, 0.18, 0.016, 0.006, shade, side * -3)
		onFace(side * (EYE_X + 0.01), EYE_Y + 0.15, 0.27, 0.055, 0.04, who.hair, side * 6)
		-- The collar and the coat's edge over it.
		add(Vector3.new(0.3, 0.86, 0.1), CFrame.new(side * 0.17, -1.27, -0.5) * CFrame.Angles(0, 0, side * -0.3), SHIRT)
		add(Vector3.new(0.34, 1.3, 0.14), CFrame.new(side * 0.46, -1.44, -0.54) * CFrame.Angles(0, 0, side * -0.3), who.coat:Lerp(Color3.new(), 0.25))
		add(Vector3.new(0.85, 1.7, 1), CFrame.new(side * 1.28, -1.86, 0.05) * CFrame.Angles(0, 0, side * 0.12), who.coat)
		add(if who.long then Vector3.new(0.17, 1.05, 0.9) else Vector3.new(0.1, 0.4, 0.8), CFrame.new(side * 0.6, if who.long then 0.02 else 0.36, 0.16), who.hair)
	end
	onFace(0, -0.08, 0.12, 0.2, 0.07, who.skin)
	onFace(0, -0.185, 0.12, 0.016, 0.055, shade)
	onFace(0, -0.33, 0.28, 0.026, 0.01, LINE)
	onFace(0, -0.39, 0.15, 0.018, 0.008, shade)
	add(Vector3.new(1.2, 0.24, 1.2), CFrame.new(0, 0.66, 0.03), who.hair)
	add(Vector3.new(1.18, 0.9, 0.3), CFrame.new(0, 0.2, 0.5), who.hair)
	add(Vector3.new(0.56, 0.5, 0.56), CFrame.new(0, -0.84, 0.08), shade)
	add(Vector3.new(2, 1.8, 0.95), CFrame.new(0, -1.94, 0), who.coat)
	add(Vector3.new(0.2, 0.9, 0.07), CFrame.new(0, -1.5, -0.55), who.tie)
	view.Parent = page

	local camera = Instance.new("Camera")
	camera.FieldOfView = 26
	camera.CFrame = CFrame.lookAt(Vector3.new(0.5, 0.05, -7.2), Vector3.new(0, -0.36, 0))
	camera.Parent = view
	view.CurrentCamera = camera
	return view
end

return Anchor
