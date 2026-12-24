--!strict
-- What every picture of the days shares: the same crew, one sky, and what is
-- dead or weak. Days.luau makes one for each film.

local Build = require(script.Parent.Build)
local Figures = require(script.Parent.Figures)
local Types = require(script.Parent.Types)

export type Kit = {
	crew: () -> { Figures.Figure }, -- made once a film. Out of the picture until put
	sky: Build.Sky,
	dead: { [string]: boolean },
	weak: { [string]: boolean },
}
-- Runs once, behind the black. `set.folder` is this picture's own: whatever is
-- in it can only be seen while the picture is on.
export type Builder = (kit: Kit, set: Types.Stage) -> Types.Picture

local DayKit = {}

-- The last three get worse on purpose. Nothing here is what the game's own sky
-- is set to, so it all goes back when the film ends.
DayKit.SKIES = {
	Pale = {
		air = Color3.fromRGB(96, 98, 108),
		outdoor = Color3.fromRGB(150, 156, 176),
		light = { ClockTime = 6.35, Brightness = 2.2, ColorShift_Top = Color3.fromRGB(44, 28, 10), ExposureCompensation = 0.3 },
		haze = { Density = 0.27, Haze = 1.6, Color = Color3.fromRGB(236, 204, 176), Decay = Color3.fromRGB(150, 128, 130) },
		grade = { TintColor = Color3.fromRGB(255, 248, 240), Contrast = 0.07, Brightness = 0.01, Saturation = 0.04 },
	},
	Dust = {
		air = Color3.fromRGB(112, 92, 72),
		outdoor = Color3.fromRGB(170, 138, 104),
		light = { ClockTime = 6.9, Brightness = 1.7, ColorShift_Top = Color3.fromRGB(58, 34, 8), ExposureCompensation = 0.2 },
		haze = { Density = 0.46, Haze = 6, Color = Color3.fromRGB(214, 164, 108), Decay = Color3.fromRGB(150, 104, 66) },
		grade = { TintColor = Color3.fromRGB(255, 236, 208), Contrast = 0.05, Brightness = 0, Saturation = -0.12 },
	},
	White = {
		air = Color3.fromRGB(150, 152, 156),
		outdoor = Color3.fromRGB(206, 210, 216),
		light = { ClockTime = 9.4, Brightness = 3.4, ColorShift_Top = Color3.new(), ExposureCompensation = 0.1 },
		haze = { Density = 0.33, Haze = 2.4, Color = Color3.fromRGB(226, 228, 230), Decay = Color3.fromRGB(190, 196, 204) },
		grade = { TintColor = Color3.fromRGB(250, 252, 255), Contrast = 0.16, Brightness = 0.03, Saturation = -0.4 },
	},
	Red = {
		air = Color3.fromRGB(110, 54, 48),
		outdoor = Color3.fromRGB(170, 82, 66),
		light = { ClockTime = 6.1, Brightness = 1.8, ColorShift_Top = Color3.fromRGB(80, 20, 4), ExposureCompensation = 0.2 },
		haze = { Density = 0.4, Haze = 4.5, Color = Color3.fromRGB(214, 84, 54), Decay = Color3.fromRGB(120, 34, 30) },
		grade = { TintColor = Color3.fromRGB(255, 218, 204), Contrast = 0.12, Brightness = 0, Saturation = 0.08 },
	},
	Black = {
		air = Color3.fromRGB(46, 44, 54),
		outdoor = Color3.fromRGB(66, 60, 74),
		light = { ClockTime = 5.2, Brightness = 1, ColorShift_Top = Color3.new(), ExposureCompensation = 0.25 },
		haze = { Density = 0.36, Haze = 3, Color = Color3.fromRGB(70, 34, 32), Decay = Color3.fromRGB(40, 18, 20) },
		grade = { TintColor = Color3.fromRGB(255, 232, 226), Contrast = 0.14, Brightness = -0.01, Saturation = -0.2 },
	},
	Stars = {
		air = Color3.fromRGB(70, 80, 112),
		outdoor = Color3.fromRGB(96, 112, 156),
		light = { ClockTime = 2.2, Brightness = 4, ColorShift_Top = Color3.new(), ExposureCompensation = 0.6 },
		haze = { Density = 0.14, Haze = 0.7, Color = Color3.fromRGB(96, 124, 170), Decay = Color3.fromRGB(40, 56, 84) },
		grade = { Contrast = 0.1, Brightness = 0.01 },
	},
	-- A city with no light of its own. What is in the way stands out from the haze.
	Moon = {
		air = Color3.fromRGB(104, 118, 154),
		outdoor = Color3.fromRGB(140, 160, 206),
		light = { ClockTime = 2.2, Brightness = 5, ColorShift_Top = Color3.new(), ExposureCompensation = 0.5 },
		haze = { Density = 0.3, Haze = 3, Color = Color3.fromRGB(120, 148, 204), Decay = Color3.fromRGB(74, 94, 138) },
		grade = { Contrast = 0.1, Brightness = 0.01 },
	},
	-- The game's own night, for what is not outside, whatever time it is by now.
	Night = {
		air = Color3.fromRGB(64, 69, 77),
		outdoor = Color3.fromRGB(112, 132, 168),
		light = { ClockTime = 2.2, Brightness = 4, ColorShift_Top = Color3.new(), ExposureCompensation = 0 },
		haze = { Density = 0.32, Haze = 2.2, Color = Color3.fromRGB(96, 124, 170), Decay = Color3.fromRGB(40, 56, 84) },
		grade = {},
	},
} :: Build.Skies

return DayKit
