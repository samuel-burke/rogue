--!strict
-- What fire looks like. Samuel, Dec 26: "The fire looks really fake and Robloxy." It was
-- Roblox's own soft orange puff everywhere. These are photographs of flames, sixteen or
-- sixty-four in one picture, from the Creator Store (both by iiRainbowTaco).
--
--   FireLook.dress(emitter, "Rolling", 1.3)   thick balls of it: a jet, a blast, burning fuel
--   FireLook.dress(emitter, "Flames", 1.7)    tongues that stand up from what burns
--   FireLook.jet(part, face, long, wide)      what stands under an engine: a white heart in
--                                             rolling fire. Two emitters, off to begin with
--
-- Sets everything about the picture, and makes `Size` that much bigger: there is air round
-- each of them in its picture. How many, how fast and how long stay the caller's.
-- Off switch: FireLook.ENABLED = false, and it is all as it was.

local FireLook = { ENABLED = true }

export type Kind = "Rolling" | "Flames"

FireLook.PICTURES = {
	Rolling = "rbxassetid://14607272882", -- Heavy flame particle flipbook: sixteen different ones
	Flames = "rbxassetid://11205700865", -- Fire particle flipbook 2: sixty-four, one after the other
}
local OLD = "rbxasset://textures/particles/fire_main.dds"

local function grown(size: NumberSequence, by: number): NumberSequence
	local points = {}
	for _, point in size.Keypoints do
		table.insert(points, NumberSequenceKeypoint.new(point.Time, point.Value * by, point.Envelope * by))
	end
	return NumberSequence.new(points)
end

function FireLook.dress(e: ParticleEmitter, kind: Kind, by: number)
	if not FireLook.ENABLED then
		e.Texture = OLD
		return
	end
	e.Texture = FireLook.PICTURES[kind]
	e.Size = grown(e.Size, by)
	e.LightInfluence = 0
	e.FlipbookStartRandom = true
	-- The colour is in the picture: white hot when it is new, dull red as it goes out.
	e.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 235)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 205, 160)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 70, 40)),
	})
	if kind == "Rolling" then
		e.LightEmission = 0.55
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(0) -- each keeps the one it began with
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-110, 110)
	else
		e.LightEmission = 0.75
		e.ZOffset = 1.6 -- in front of the floor it stands on, which would cut it off straight
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(24, 30)
		e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		e.Rotation = NumberRange.new(-12, 12)
		e.RotSpeed = NumberRange.new(0)
	end
end

-- No solid shape in it: a Neon cylinder has edges, and looks like one.
function FireLook.jet(parent: BasePart, face: Enum.NormalId, long: number, wide: number): { ParticleEmitter }
	local function one(name: string, life: number, share: number, rate: number, size: NumberSequence): ParticleEmitter
		local e = Instance.new("ParticleEmitter")
		e.Name = name
		e.EmissionDirection = face
		e.LockedToPart = true -- it goes where the engine goes
		e.Lifetime = NumberRange.new(life * 0.8, life)
		e.Speed = NumberRange.new(long * share / life)
		e.SpreadAngle = Vector2.new(3, 3)
		e.Rate = rate
		e.Size = size
		e.Enabled = false
		FireLook.dress(e, "Rolling", 1.2)
		return e
	end
	local outer = one("JetFire", 0.34, 1, 90, NumberSequence.new({
		NumberSequenceKeypoint.new(0, wide * 0.7),
		NumberSequenceKeypoint.new(0.35, wide),
		NumberSequenceKeypoint.new(1, wide * 0.35),
	}))
	outer.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.6, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	outer.Parent = parent
	local heart = one("JetHeart", 0.2, 0.6, 80, NumberSequence.new(wide * 0.55, wide * 0.15))
	heart.Color = ColorSequence.new(Color3.fromRGB(255, 252, 244), Color3.fromRGB(255, 206, 140))
	heart.LightEmission = 1
	heart.Brightness = 3
	heart.ZOffset = 0.5
	heart.Transparency = NumberSequence.new(0.1, 1)
	heart.Parent = parent
	return { outer, heart }
end

return FireLook
