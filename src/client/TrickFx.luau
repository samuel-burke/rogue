--!strict
-- EON with its lights out (shared/Tricks.luau, "Dark"): every radio out there crackles, and
-- the lights of the car shake, more the nearer it is. The server only says how near, as
-- "Crackle" on the player, never where (server/TrickSites.luau).
--
-- The sound is one the game has: the static of the radios in the base.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Pack = require(script.Parent.Pack)

local QUIET, LOUD = 0.05, 0.8
local LOW, HIGH = 0.8, 1.25 -- how fast it plays
local GLIDE = 3
local BEAT = 0.08
local NEAR = 60 -- studs: the lights of a car this near shake too

local TrickFx = {}

-- PLAIN RULES (tests_pure/tricks.spec.luau) -----------------------------------------------

function TrickFx.volume(much: number): number
	return if much <= 0 then 0 else QUIET + (LOUD - QUIET) * much
end

-- Whether the lights are down for this beat. `chance` is from 0 to 1.
function TrickFx.isDown(much: number, chance: number): boolean
	return much > 0.15 and chance < much * 0.6
end

local started = false
function TrickFx.start()
	if started then
		return
	end
	started = true
	local player = Players.LocalPlayer
	local sound: AudioPlayer? = nil
	local now, beat = 0, 0
	local dimmed: { [SpotLight]: number } = {}

	local function restore()
		for light, brightness in dimmed do
			light.Brightness = brightness
		end
		table.clear(dimmed)
	end

	RunService.Heartbeat:Connect(function(dt: number)
		local value = player:GetAttribute("Crackle")
		local much = if type(value) == "number" then value else 0
		if much <= 0 and now <= 0.001 then
			if sound then
				sound:Destroy()
				sound = nil
				restore()
			end
			return
		end
		now += (much - now) * math.min(1, GLIDE * dt)
		if much <= 0 and now < 0.01 then
			now = 0
		end
		local p = sound
		if not p then
			p = Pack.loop("Static", nil, 0, LOW)
			sound = p
		end
		if p then
			p.Volume = TrickFx.volume(now)
			p.PlaybackSpeed = LOW + (HIGH - LOW) * now
		end
		beat -= dt
		if beat > 0 then
			return
		end
		beat = BEAT
		restore()
		local car, camera = Workspace:FindFirstChild("Car"), Workspace.CurrentCamera
		if not car or not car:IsA("Model") or not camera or not TrickFx.isDown(now, math.random()) or (car:GetPivot().Position - camera.CFrame.Position).Magnitude > NEAR then
			return
		end
		for _, light in car:GetDescendants() do
			if light:IsA("SpotLight") then
				dimmed[light] = light.Brightness
				light.Brightness *= 0.12
			end
		end
	end)
end

return TrickFx
