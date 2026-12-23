--!strict
-- The client only shows the round and sends requests to the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local round = ReplicatedStorage:WaitForChild("Round")
local room = Workspace:WaitForChild("CommandRoom")

require(script.Hud).start()
require(script.View).start()
require(script.CarControls).start()
require(script.CarWheels).start()
require(script.ItemsHud).start()
require(script.RobotsView).start()
require(script.Lights).start(room, round)
require(script.PlantScreens).start(round, Workspace:WaitForChild("PowerPlant"))
require(script.RocketSeat).start()
require(script.SatelliteScreens).start(round)
require(script.Screens).start(room, round)
require(script.Sounds).start(room, round)
require(script.WorldSounds).start(room)
require(script.StoryScreens).start(room, round)
require(script.CrisisHud).start(room, round)
require(script.PhaseHud).start(round)
require(script.Compromise).start(room, round)
require(script.Pack).start(room, round)
require(script.Machines).start(room, round)
