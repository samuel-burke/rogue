--!strict
-- The shots of the legendary guns of shared/MoreSkins.luau: recordings the game has and has
-- measured (shared/SoundLevels.luau), at another speed and two at once. Only those of guns
-- that are in the game are given out, so nothing else is loaded.
-- NOBODY HAS LISTENED TO THESE YET.
--
--   MoreShots.add(GunSound.SOUNDS)     before GunSound.start (client/Rewards.luau)

local Skins = require(game:GetService("ReplicatedStorage").Shared.Skins)

local MoreShots = {}

local SHOTS: { [string]: any } = {
	-- The silenced one, high and dry. Medium Pressure Air Release 4: a seal that lets go
	AirGap = { ids = { 138728682241099, 83499239189264 }, volume = 0.8, cut = 0.3, speed = 1.14, copies = 2 },
	AirGapSeal = { ids = { 9116495977 }, volume = 0.55, cut = 0.24, speed = 1.6, copies = 2 },
	-- The Beretta, far down and short. Spaceship Interior Rocket Engine Constant 2: a lick of it
	Reentry = { ids = { 9114692325, 9114693911 }, volume = 0.78, cut = 0.3, speed = 0.62, copies = 3, spare = "Soft" },
	ReentryBurn = { ids = { 9119413402 }, volume = 0.5, cut = 0.16, speed = 1.9, copies = 3 },
	-- The same, tight. Neon Zaps Broken Intermittent Lights 2: something in it shorts
	ZeroDay = { ids = { 9114692325, 9114693911 }, volume = 0.66, cut = 0.2, speed = 0.98, copies = 3, spare = "Soft" },
	ZeroDayShort = { ids = { 9117070077 }, volume = 0.13, cut = 0.12, speed = 1.35, copies = 3 },
}
MoreShots.SHOTS = SHOTS

function MoreShots.add(sounds: { [string]: any })
	for _, skin in Skins.LIST do
		for _, sound in skin.sounds or {} do
			if SHOTS[sound.name] and not sounds[sound.name] then
				sounds[sound.name] = SHOTS[sound.name]
			end
		end
	end
end

return MoreShots
