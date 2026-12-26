--!strict
-- The last seconds before something lands. Every light in the hall sinks with
-- each beat, and the lens creeps nearer. Nothing red at the edges: that is only for
-- whoever is hurt (Hurt.luau; Samuel, Dec 26). The beats come faster until it lands, or until somebody stops it, and then it
-- all lets go at once. The sound of it is the music's (Soundtrack.luau), with a
-- heartbeat that rises and races along.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Cinema = require(script.Parent.Cinema)
local Lights = require(script.Parent.Lights)
local Moments = require(script.Parent.Moments)
local Soundtrack = require(script.Parent.Soundtrack)

local YARD, AWAY = Vector3.new(0, 0, 50), 70
local FROM = 8 -- seconds left when it starts
local SLOW, FAST = 0.95, 0.3 -- between beats, at the start and at the end
local TIMED: { [string]: boolean } = { Assault = true, Launch = true, Satellite = true, Switch = true }

local player = Players.LocalPlayer
local Countdown = {}

local started = false
function Countdown.start(round: Instance)
	if started then
		return
	end
	started = true

	-- Seconds until the next bad thing, whichever clock it is on.
	local function left(): number?
		if not TIMED[round:GetAttribute("State") :: string] or round:GetAttribute("Outcome") ~= "" or player:GetAttribute("InScene") then
			return nil
		end
		local strike = Moments.landing()
		if strike then
			-- Out on a strike, what runs at the base is not over their head.
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and ((root.Position - YARD) * Vector3.new(1, 0, 1)).Magnitude > AWAY then
				strike = nil
			end
		end
		local whole = ((round:GetAttribute("EndsAt") or 0) :: number) - Workspace:GetServerTimeNow()
		-- The rocket leaving is not a bad thing, and it has a film.
		if round:GetAttribute("State") ~= "Launch" and whole > 0 and (not strike or whole < strike) then
			return whole
		end
		return strike
	end

	local isOn = false
	local beatAt, checkAt = 0, 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock < checkAt then
			return
		end
		checkAt = clock + 0.05
		local seconds = left()
		if not seconds or seconds > FROM then
			if isOn then
				isOn = false
				Soundtrack.race(0)
			end
			return
		end
		if not isOn then
			isOn = true
			beatAt = 0
		end
		if clock < beatAt then
			return
		end
		local near = 1 - math.clamp(seconds / FROM, 0, 1)
		Soundtrack.race(near)
		local gap = SLOW + (FAST - SLOW) * near
		beatAt = clock + gap
		if GuiService.ReducedMotionEnabled then
			return
		end
		Lights.beat(0.75 - 0.5 * near, gap)
		Cinema.kick(-0.6 - 1.4 * near)
	end)
end

return Countdown
