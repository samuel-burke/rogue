--!strict
-- The client only shows the round and sends requests to the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

require(script.ChatLook).start()
require(script.Hud).quiet()

local round = ReplicatedStorage:WaitForChild("Round")
local room = Workspace:WaitForChild("CommandRoom")

-- The main menu first (server/Lobby.luau). On a menu server it never ends, so
-- nothing below is ever started there but the lights and the music.
local menu = require(script.Menu)
menu.start(room, round)
local wasInMenu = menu.isOpen()
-- The black over the start can go (first/Loading.client.luau).
local function sayUp()
	Players.LocalPlayer:SetAttribute("ClientUp", true)
end
if wasInMenu then
	sayUp()
	require(script.Lights).start(room, round)
	require(script.Soundtrack).start(round)
	menu.wait()
end

require(script.Hud).start()
require(script.View).start()
require(script.CarControls).start()
require(script.CarWheels).start()
require(script.CarFx).start()
require(script.Breaking).start()
require(script.Fixtures).start()
require(script.Keyboards).start()
require(script.Range).start()
require(script.TruckControls).start()
require(script.ItemsHud).start()
require(script.Comforts).start(round)
if not wasInMenu then
	require(script.Lights).start(room, round)
end
require(script.RocketSeat).start()
require(script.OrbitScreens).start(round)
require(script.Screens).start(room, round)
require(script.Sounds).start(room, round)
require(script.WorldSounds).start(room)
require(script.StoryScreens).start(room, round)
require(script.CrisisHud).start(room, round)
require(script.PhaseHud).start(round)
require(script.Compromise).start(room, round)
require(script.Pack).start(room, round)
require(script.Soundtrack).start(round)
require(script.Cinema).start(room, round)
require(script.Countdown).start(round)
require(script.Machines).start(room, round)
require(script.HazardHud).start(room, round)
require(script.BreakHud).start(round)
require(script.CreditsHud).start(round)
require(script.RankHud).start(room, round)
require(script.SystemEffects).start(round)
require(script.EonVoice).start(room, round)
require(script.Dread).start(round)
require(script.SceneSounds).start(round)
require(script.Foley).start(room)
require(script.SortieHud).start(round)
require(script.HideoutFx).start(round)
require(script.GoalHud).start(round)
require(script.Moves).start(room, round)
require(script.CarDoors).start()
require(script.Fallen).start()
require(script.Hurt).start()
if require(ReplicatedStorage.Shared.Config).BiggerBase then
	require(script.PoleSlide).start()
	require(script.DeadAirHud).start(round)
end
require(script.Briefing).start(room, round)
require(script.WallScenes).start(round)
require(script.Scenes).start(room, round)
sayUp()
require(script.DaySky).start(round)
require(script.DroneFx).start(room, round)
require(script.Walkers).start()
require(script.Sidearm).start(round)
require(script.HuntHud).start(round)
require(script.HuntSound).start(room, round)
require(script.PlugFx).start(round)
