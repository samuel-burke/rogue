--!strict
-- THE NIGHT IT WOKE: the opening. Nine shots, 28.6 seconds, storyboard in
-- docs/CUTSCENES.md. How a file like this works is at the top of init.luau.

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Parent.Cinema)
local Kit = require(script.Parent.Parent.ScreenKit)
local City = require(script.Parent.City)
local Sets = require(script.Parent.Sets)
local Types = require(script.Parent.Types)

local WALL = Vector3.new(0, 12, -33) -- the middle of the map wall
local WALL_BLUE = Color3.fromRGB(90, 190, 235)
local WALL_RED = Color3.fromRGB(255, 44, 30)

local function look(from: Vector3, to: Vector3): CFrame
	return CFrame.lookAt(from, to)
end

-- Just after joining, and on a slow phone, the picture has no lamps in it at all.
-- What a shot needs to be seen by is in the air as well.
local function air(stage: Types.Stage, color: Color3)
	stage.force(Lighting, "Ambient", color)
	stage.force(Lighting, "OutdoorAmbient", color)
end

-- Where one shot ends and the next goes on from.
local AT_SCREEN = look(Vector3.new(0, 5.25, -20.9), Vector3.new(0, 5.1, -26.2))
local AT_WALL = look(Vector3.new(0, 12, -6), Vector3.new(0, 12.2, -33))
local CLOSE, WIDE = 40, 66

-- Made in `prepare`, for the shots that share them.
type Plug = { model: Model, seat: (out: number) -> (), wake: (isAwake: boolean) -> () }
type Made = {
	lightsOn: () -> (),
	friendly: Sets.Friendly,
	curtain: Frame, -- over the big wall, until it is time to see it
	eye: Sets.Eye,
	plug: Plug,
	light: SurfaceLight, -- what the wall throws into the hall
}
local made: Made

-- THE PLUG -------------------------------------------------------------------------

-- High over the roof. Not further: lights take a second to show when the
-- camera jumps a long way.
local PLUG_AT = CFrame.new(0, 150, 60)
local PLUG_GOES = 1 -- the switch is heard at this second (SceneCues)
local PLUG_SECONDS = 0.5 -- to come all the way out
local PLUG_OUT = 2.4 -- studs
local STEEL = Color3.fromRGB(116, 120, 120)
local PANEL = Color3.fromRGB(78, 84, 76)
local RUBBER = Color3.fromRGB(26, 27, 29)
local BRASS = Color3.fromRGB(150, 122, 66)
local LAMP_OUT = Color3.fromRGB(52, 14, 12)
local SLEEVE = Color3.fromRGB(74, 82, 62)

local function buildPlug(): Plug
	local model = Instance.new("Model")
	model.Name = "ScenePlug"
	local function part(name: string, size: Vector3, at: CFrame, color: Color3, material: Enum.Material?): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = PLUG_AT * at
		p.Color = color
		p.Material = material or Enum.Material.Metal
		p.Parent = model
		return p
	end
	-- Round, with its length along Z.
	local function rod(name: string, radius: number, z0: number, z1: number, color: Color3, material: Enum.Material?): Part
		local at = CFrame.new(0, 0, (z0 + z1) / 2) * CFrame.Angles(0, math.pi / 2, 0)
		local p = part(name, Vector3.new(z1 - z0, radius * 2, radius * 2), at, color, material)
		p.Shape = Enum.PartType.Cylinder
		return p
	end

	-- The wall it goes into. Its face is at z 0.
	local panel = part("Panel", Vector3.new(16, 11, 1), CFrame.new(0, 0, -0.5), PANEL, Enum.Material.SmoothPlastic) -- paint: bare metal hardly takes light
	for _, x in { -3.4, 3.4 } do
		part("Seam", Vector3.new(0.08, 11, 0.04), CFrame.new(x, 0, 0), RUBBER)
		for _, y in { -2.6, 2.6 } do
			local bolt = part("Bolt", Vector3.new(0.12, 0.34, 0.34), CFrame.new(x * 0.88, y, 0.05) * CFrame.Angles(0, math.pi / 2, 0), STEEL)
			bolt.Shape = Enum.PartType.Cylinder
		end
	end
	part("Plate", Vector3.new(3.6, 3.6, 0.16), CFrame.new(0, 0, 0.05), STEEL)
	rod("Collar", 1.3, 0.1, 0.62, RUBBER)
	rod("Hole", 0.98, 0.6, 0.64, Color3.fromRGB(8, 8, 9), Enum.Material.SmoothPlastic)
	local gui = Kit.screen(panel, 60)
	gui.Name = "SceneLabel"
	gui.LightInfluence = 1
	gui.Parent = panel
	local w = 16 * 60
	Kit.centered(gui, 0, 126, w, 40, 34, Color3.fromRGB(206, 202, 186)).Text = "OUTSIDE LINE"
	Kit.centered(gui, 0, 494, w, 34, 26, Color3.fromRGB(214, 160, 62)).Text = "KEEP DISCONNECTED"

	-- One lamp, lit as long as there is a line to the outside.
	local lamp = part("Lamp", Vector3.new(0.2, 0.36, 0.36), CFrame.new(1.35, 1.35, 0.16) * CFrame.Angles(0, math.pi / 2, 0), LAMP_OUT, Enum.Material.SmoothPlastic)
	lamp.Shape = Enum.PartType.Cylinder
	local light = Instance.new("PointLight")
	light.Color = WALL_RED
	light.Range = 9
	light.Brightness = 0
	light.Shadows = false
	light.Parent = lamp

	-- What moves: the plug, its cable, and the hand of whoever is doing this.
	local moving: { { part: Part, at: CFrame } } = {}
	local function moves(p: Part)
		table.insert(moving, { part = p, at = PLUG_AT:ToObjectSpace(p.CFrame) })
	end
	moves(rod("Pins", 0.86, -0.1, 0.8, BRASS))
	moves(rod("Ring", 1.18, 0.7, 1.15, STEEL))
	moves(rod("Body", 0.98, 1.15, 2.7, RUBBER, Enum.Material.SmoothPlastic))
	moves(rod("Neck", 0.62, 2.7, 3.3, STEEL))
	moves(rod("Cable", 0.4, 3.3, 12, RUBBER, Enum.Material.SmoothPlastic))
	moves(part("Glove", Vector3.new(1.5, 2.3, 1.45), CFrame.new(-0.72, -0.1, 1.95), Color3.fromRGB(74, 66, 54), Enum.Material.SmoothPlastic))
	moves(part("Thumb", Vector3.new(1.5, 0.5, 0.55), CFrame.new(-0.1, 1.12, 1.75), Color3.fromRGB(74, 66, 54), Enum.Material.SmoothPlastic))
	local wrist, elbow = Vector3.new(-1.2, -0.5, 2.3), Vector3.new(-6, -3.6, 7)
	local arm = CFrame.lookAt((wrist + elbow) / 2, elbow)
	moves(part("Sleeve", Vector3.new(1.9, 1.9, (elbow - wrist).Magnitude), arm, SLEEVE, Enum.Material.SmoothPlastic))

	-- A work light over the shoulder.
	local spot = part("Spot", Vector3.new(0.2, 0.2, 0.2), look(Vector3.new(5, 6, 9), Vector3.new(0, 0, 0.8)), RUBBER)
	spot.Transparency = 1
	local beam = Instance.new("SpotLight")
	beam.Face = Enum.NormalId.Front
	beam.Angle = 50
	beam.Range = 24
	beam.Brightness = 3
	beam.Color = Color3.fromRGB(255, 232, 200)
	beam.Shadows = false
	beam.Parent = spot

	return {
		model = model,
		wake = function(isAwake: boolean)
			lamp.Material = if isAwake then Enum.Material.Neon else Enum.Material.SmoothPlastic
			lamp.Color = if isAwake then WALL_RED else LAMP_OUT
			light.Brightness = if isAwake then 2.5 else 0
		end,
		-- 0 is all the way in.
		seat = function(out: number)
			for _, m in moving do
				m.part.CFrame = PLUG_AT * CFrame.new(0, 0, out) * m.at
			end
		end,
	}
end

-- THE FILM -------------------------------------------------------------------------

local function prepare(stage: Types.Stage)
	-- The hall is dark until the crew walks in. First, so it leaves our own
	-- lights alone.
	local lightsOn = Sets.dim(stage, stage.room)
	-- The map is all ours until the film turns it (WarMap.luau).
	local me = game:GetService("Players").LocalPlayer
	me:SetAttribute("WallCalm", true)
	stage.own(function()
		me:SetAttribute("WallCalm", nil)
	end)
	local friendly = Sets.friendly(stage)
	local wall = stage.room:FindFirstChild("MapWall")
	assert(friendly and wall and wall:IsA("BasePart"), "the hall is not there")
	made = {
		lightsOn = lightsOn,
		friendly = friendly,
		curtain = Sets.cover(stage, wall, 4),
		eye = Sets.eye(stage, wall),
		plug = buildPlug(),
		light = Sets.wallLight(stage, WALL_BLUE),
	}
	-- Every light is here before the film starts: a new one shows late.
	stage.own(made.plug.model)
	made.plug.seat(0)
	made.plug.wake(true)
	made.plug.model.Parent = stage.folder
	made.eye.gui.Enabled = false
	friendly.setOn(false)
	City.get()
	City.park()
	stage.own(City.drop) -- a whole game goes by before anything needs it again
end

-- The first three shots are one move: the small screen, and the wall over it.
local function showPast(stage: Types.Stage, curtain: number)
	made.friendly.setOn(true)
	made.curtain.BackgroundTransparency = curtain
	stage.own(function()
		made.friendly.setOn(false)
		made.curtain.BackgroundTransparency = 1
		made.light.Brightness = 0
	end)
end

local shots: { [number]: Types.Picture } = {
	-- EON began as a chatbot.
	{
		camera = { from = look(Vector3.new(1.1, 5.9, -17.6), Vector3.new(0, 5.1, -26.2)), to = AT_SCREEN, view = CLOSE },
		start = function(stage)
			showPast(stage, 0)
			return made.friendly.draw
		end,
	},
	-- So we gave it the stations.
	{
		camera = { from = AT_SCREEN, to = AT_WALL, view = CLOSE, viewTo = WIDE },
		start = function(stage)
			showPast(stage, 0)
			local light = made.light
			light.Color = WALL_BLUE
			return function(t)
				local lit = math.clamp((t - 0.3) / 1.5, 0, 1)
				made.friendly.draw(t + 60)
				made.curtain.BackgroundTransparency = lit
				light.Brightness = 3 * lit
			end
		end,
	},
	-- Lately, strange things have been happening.
	{
		camera = { from = AT_WALL, to = AT_WALL + Vector3.new(0, 0, -1.6), view = WIDE },
		start = function(stage, seconds)
			showPast(stage, 1)
			local light = made.light
			light.Color = WALL_BLUE
			local tint = Sets.tintWall(stage, Kit.RED)
			return function(t)
				local share = math.clamp((t - 0.3) / (seconds - 0.7), 0, 1)
				made.friendly.draw(t + 8)
				tint.draw(share)
				light.Brightness = 3
				light.Color = WALL_BLUE:Lerp(WALL_RED, share)
			end
		end,
	},
	-- A city went dark. It goes in three parts, each further away, with
	-- the three power-downs in SceneCues.
	{
		camera = function()
			local at = City.get().at
			return {
				from = at * look(Vector3.new(-30, 60, 104), Vector3.new(-6, 36, -160)),
				to = at * look(Vector3.new(16, 55, 72), Vector3.new(6, 38, -180)),
				view = 56,
			}
		end,
		start = function(stage)
			local city = City.get()
			stage.own(City.park)
			return function(t)
				local out = 0
				for _, begins in { 0.2, 1.2, 2.2 } do
					out += math.clamp((t - begins) / 0.7, 0, 1) / 3
				end
				city.setOut(out)
			end
		end,
	},
	-- One base was never handed over. Every light out there is off but one.
	{
		camera = {
			from = look(Vector3.new(-186, 31, 206), Vector3.new(4, 14, 0)),
			to = look(Vector3.new(-168, 26, 186), Vector3.new(0, 14, 6)),
			view = 44,
		},
		start = function(stage)
			for _, name in { "Outside", "LaunchSite", "PowerPlant" } do
				local place = Workspace:FindFirstChild(name)
				if place then
					Sets.dim(stage, place)
				end
			end
			-- The city behind the roof has its windows drawn on (RoofDecor.luau).
			local decor = stage.room:FindFirstChild("Decor")
			for _, item in if decor then decor:GetChildren() else {} do
				local gui = if item.Name == "DecorTower" then item:FindFirstChildOfClass("SurfaceGui") else nil
				if gui then
					stage.force(gui, "Enabled", false)
				end
			end
			local window = Instance.new("Part")
			window.Name = "LitWindow"
			window.Anchored = true
			window.CanCollide = false
			window.CanQuery = false
			window.CanTouch = false
			window.CastShadow = false
			window.Size = Vector3.new(6.5, 3, 0.2)
			window.Position = Vector3.new(-24, 15, 34.7) -- on the garage side, up from the plates
			window.Color = Color3.fromRGB(255, 206, 134)
			window.Material = Enum.Material.Neon
			local light = Instance.new("PointLight")
			light.Color = window.Color
			light.Range = 26
			light.Brightness = 2
			light.Shadows = false
			light.Parent = window
			window.Parent = stage.folder
			return nil
		end,
	},
	-- Tonight, we pulled the last line out. EON says hello all the same.
	{
		camera = {
			from = PLUG_AT * look(Vector3.new(4.4, 1.9, 7.4), Vector3.new(-0.1, 0.1, 1)),
			to = PLUG_AT * look(Vector3.new(3.4, 1.5, 5.9), Vector3.new(0, 0.15, 0.6)),
			view = 42,
		},
		start = function(stage)
			local plug = made.plug
			air(stage, Color3.fromRGB(240, 222, 198))
			local isOut = false
			return function(t)
				-- It sits tight, and then it comes with a jerk.
				local out = if stage.isStill then (if t >= PLUG_GOES then 1 else 0) else 1 - (1 - math.clamp((t - PLUG_GOES) / PLUG_SECONDS, 0, 1)) ^ 3
				local strain = if stage.isStill or t >= PLUG_GOES then 0 else 0.03 * (t / PLUG_GOES) * (1 + math.sin(t * 40))
				plug.seat(PLUG_OUT * out + strain)
				plug.wake(t < PLUG_GOES)
				if t >= PLUG_GOES and not isOut then
					isOut = true
					if t < PLUG_GOES + 0.3 then
						Cinema.shake(0.3)
					end
				end
			end
		end,
	},
	-- Hello.
	{
		camera = function()
			local back = Cinema.lineUp()
			return {
				from = look(Vector3.new(-4, 8.5, 20.5 + back), Vector3.new(0, 11, -33)),
				to = look(Vector3.new(-0.5, 8.1, 17.5 + back), WALL),
				view = 58,
				viewTo = 48,
			}
		end,
		start = function(stage)
			local eye = made.eye
			eye.gui.Enabled = true
			local light = made.light
			light.Color = WALL_RED
			air(stage, Color3.fromRGB(215, 48, 36))
			stage.own(function()
				eye.gui.Enabled = false
				light.Brightness = 0
			end)
			return function(t)
				local open = 1 - (1 - math.clamp((t - 0.15) / (if stage.isStill then 1.4 else 0.6), 0, 1)) ^ 4
				eye.draw(open, if stage.isStill then 0 else t)
				light.Brightness = 5 * open
			end
		end,
	},
	-- The way in: the yard, then the hall, as it is now.
	{
		camera = {
			from = look(Vector3.new(26, 20, 92), Vector3.new(0, 6, 34)),
			to = look(Vector3.new(14, 12, 70), Vector3.new(0, 5, 34)),
			view = 58,
		},
		start = function()
			made.lightsOn()
			return nil
		end,
	},
	{
		camera = {
			from = look(Vector3.new(0, 7, 31), Vector3.new(0, 9, -33)),
			to = look(Vector3.new(0, 8.5, 20), Vector3.new(0, 11, -33)),
			view = 72,
		},
		start = function()
			made.lightsOn() -- for whoever joins just now
			return nil
		end,
	},
}

return { Opening = { prepare = prepare, shots = shots } :: Types.Film }
