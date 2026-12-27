--!strict
-- The sound of things being handled: doors, car doors, prying, smashing,
-- levers, valves, motors, tools. All of them are recordings from Pro Sound
-- Effects on Roblox's Creator Store, played from where the thing is.
--
-- This client works out what happened from what it can already see, so the
-- server and the screens need no new calls. Two rules keep it from being noise
-- (Mix.luau does the rest): something small gets something short, and what is
-- far away is left out.
--
-- Foley.at(name, position) plays one from anywhere. It gives back false only
-- when the recording has not loaded, so the caller can play its old sound.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local SoundLevels = require(game:GetService("ReplicatedStorage").Shared.SoundLevels)
local Loads = require(script.Parent.Loads)
local Mix = require(script.Parent.Mix)
local SoundSwap = require(script.Parent.SoundSwap)

local Foley = {}
Foley.ENABLED = true

-- `cut` fades it out after so many seconds. `near` and `far` are studs: full
-- loudness inside near, not played at all beyond far. `with` plays another one
-- with it. `hold` makes the rest of the mix step back, for the biggest ones.
type Entry = {
	ids: { number },
	volume: number,
	cut: number?,
	speed: number?,
	near: number?,
	far: number?,
	gap: number?,
	with: string?,
	hold: number?,
	hunt: boolean?, -- only fetched once a hunting day starts (Foley.loadHunt)
}
local SOUNDS: { [string]: Entry } = {
	-- DOORS
	-- Steel Door 4: a heavy door with a rattle in it
	DoorOpen = { ids = { 9119630175 }, volume = 0.5, cut = 1.3, with = "Air" },
	-- Prison Door 2: it closes, and the latch goes home
	DoorShut = { ids = { 9117911726 }, volume = 1.8, cut = 2.4 },
	-- THROUGH IT WITH THE CAR (Breaking.luau)
	-- Metal Crash 4, 2; Metal Bangs Large Aircraft Fuselage; Foot Stomp 3, slow
	SmashFence = { ids = { 9116546593, 9116546326 }, volume = 0.35, cut = 0.9, near = 25, far = 260, gap = 0.1 },
	SmashPole = { ids = { 9125661443, 9125661444 }, volume = 0.6, cut = 1.2, near = 25, far = 260, gap = 0.1 },
	SmashWood = { ids = { 9114523345 }, volume = 1.4, cut = 0.8, speed = 0.7, near = 25, far = 260, gap = 0.1 },
	-- File Cabinet Drawer 5: the wall locker is thin sheet metal
	LockerOpen = { ids = { 9114408980 }, volume = 0.9, cut = 1.6 },
	-- Phones Hang Up Small Group 3: the card reader says no, with a clunk
	Denied = { ids = { 9117307194 }, volume = 0.2, cut = 0.5, far = 45 },
	-- Medium Pressure Air Release 2: a seal letting go
	Air = { ids = { 9116495722 }, volume = 0.9, cut = 0.8 },
	-- Motor Whir Floor Raising Lowering 1, 2, 1: the big server room door, the
	-- roof dish, the gate
	MotorDoor = { ids = { 9116983417 }, volume = 0.9, cut = 2.8, near = 16, far = 140 },
	MotorDish = { ids = { 9116982942 }, volume = 0.6, cut = 3.8, near = 20, far = 160 },
	MotorGate = { ids = { 9116983420 }, volume = 0.9, cut = 2.5, near = 14, far = 120 },
	-- Prison Door 1: iron on iron, and a long room behind it
	Slam = { ids = { 9117911872 }, volume = 0.7, cut = 3, near = 16, far = 160 },

	-- CARS
	-- 2007 Dodge Charger doors 7, 6 and 14
	CarDoor = { ids = { 9113022904, 9113015345, 9113015925 }, volume = 0.6, cut = 1.6, far = 90 },
	-- The same doors, lower: the truck's cab
	TruckDoor = { ids = { 9113015345, 9113015925 }, volume = 0.7, cut = 1.8, speed = 0.8, far = 110 },
	-- Mack Truck 2: its rear cargo door
	Tailgate = { ids = { 9116362998 }, volume = 1.6, cut = 2.6, near = 14, far = 130 },
	-- Vehicle Drop 1: the car comes down hard
	CarLand = { ids = { 9120378686 }, volume = 0.8, cut = 1.8, near = 16, far = 220, gap = 0.6 },

	-- Tire Chirp Engine Car In Short Punchy Skids 2, 1: the back lets go
	TyreChirp = { ids = { 9126104015, 9126103903 }, volume = 0.35, cut = 1.1, near = 14, far = 160, gap = 0.8 },
	-- Metal Crash 8, 9: the car runs into something
	CarCrash = { ids = { 9116546968, 9116547012 }, volume = 0.75, cut = 2, near = 16, far = 220, gap = 0.5, hold = 0.4 },
	-- Metal Tank Scrape 3: along a wall
	CarScrape = { ids = { 9116893799 }, volume = 0.4, cut = 0.9, near = 12, far = 140, gap = 0.7 },
	-- Fast Whoosh Bys Air Mass Pass Bys 1, Fast Pass By Airy Whooshes Windy 4,
	-- 10: something big goes by, close
	NearMiss = { ids = { 9114377713, 9114373678, 9114374050 }, volume = 0.6, cut = 1.6, near = 20, far = 140, gap = 0.4 },

	-- PRYING AND TAKING APART
	-- Underwater Sheet Metal Bending Whining Creak, Robot Arm Large Metal
	-- Creaks 7, Metal Tank Scrape 3: metal that does not want to give
	Pry = { ids = { 9126149486, 9118199054, 9116893799 }, volume = 0.6, cut = 2.2, gap = 1 },
	-- Metal Impacts 7: and then it does
	PryBreak = { ids = { 9116699396 }, volume = 0.8, cut = 2.2, with = "ToolDown", hold = 0.4 },
	-- Crowbar Drop 1
	ToolDown = { ids = { 9114007186 }, volume = 0.3, cut = 1.6 },
	-- Ratchet Wrench Gear Winding 1
	Screw = { ids = { 9118046160 }, volume = 0.3, cut = 0.9, far = 50 },
	-- Metal Ladder Drop 2: a plate hits the floor
	PanelFall = { ids = { 9116718912 }, volume = 0.5, cut = 1.6 },
	-- Switch Impact On Flip Up Large Metal 2: a fuse out of its clips, a breaker
	FusePull = { ids = { 9119727134 }, volume = 0.5, speed = 1.1, far = 60 },
	Lever = { ids = { 9119727134 }, volume = 0.8, speed = 0.8, near = 12, far = 110 },
	-- Metal Hinge Open Locker Series Of Squeaks 1, 3, 2: an old valve wheel
	ValveTurn = { ids = { 9116646197, 9116646419, 9116646433 }, volume = 0.3, cut = 1.1, speed = 0.75, gap = 1.6, far = 60 },

	-- SMASHING
	-- Robot Debris Metal Parts Target Drone 2 (short), 2 (long)
	DroneHit = { ids = { 9118201324 }, volume = 0.3, cut = 1 },
	DroneSmash = { ids = { 9118201896 }, volume = 0.42, cut = 2.4, near = 10 },
	-- Dumpster Impact 1: the garage shutter tears out
	Smash = { ids = { 9114205783, 9114206542 }, volume = 1, cut = 3.5, near = 20, far = 200, hold = 0.9 },
	-- Earthquake Explosion 3: the fuel cell goes
	Blast = { ids = { 9114224432 }, volume = 1, cut = 5, near = 30, far = 300, hold = 1.4 },

	-- GUNS (GunFx.luau, Sidearm.luau). Whoever fires hears their own from GunSound.luau.
	-- Picked by title only.
	-- Gun 9 Mm Beretta 102, 12 Gauge Shotgun 1: somebody else's
	SidearmFar = { ids = { 9114692325 }, volume = 0.9, cut = 0.9, near = 16, far = 230, gap = 0.1 },
	RifleFar = { ids = { 9114692325 }, volume = 0.9, speed = 0.8, cut = 0.45, near = 16, far = 250, gap = 0.05 },
	ShotgunFar = { ids = { 9112910429 }, volume = 0.6, cut = 1.6, near = 20, far = 260 },
	-- Bullet Impact 9, and Metal Impact 3
	BulletStone = { ids = { 9113632396 }, volume = 0.3, cut = 0.5, near = 10, far = 90, gap = 0.1 },
	BulletMetal = { ids = { 9116669896 }, volume = 0.5, cut = 0.5, speed = 1.5, near = 10, far = 90, gap = 0.1 },
	-- Bullet Casings Drop 4
	CaseDrop = { ids = { 9113630798 }, volume = 0.4, cut = 0.7, near = 5, far = 25, gap = 0.45 },
	ShellDrop = { ids = { 9113630798 }, volume = 0.5, cut = 0.7, speed = 0.75, near = 5, far = 25, gap = 0.4 },
	-- Metal Crash 4: a drone hits the ground
	DroneCrash = { ids = { 9116546593 }, volume = 0.5, cut = 1.6, near = 14, far = 170, gap = 0.3 },

	-- THE HELICOPTER (Helicopter.luau). The same recordings as above, slower.
	-- 12 Gauge Shotgun 1: one round of its cannon. Bullet Impact 9: where that lands
	HeliShot = { ids = { 9112910429 }, volume = 0.75, cut = 0.5, speed = 0.62, near = 30, far = 320, gap = 0.1, hunt = true },
	HeliRound = { ids = { 9113632396 }, volume = 0.6, cut = 0.5, speed = 0.6, near = 18, far = 170, gap = 0.1, hunt = true },
	-- Robot Servo 25 and 3: its light has stopped on somebody
	HeliSeen = { ids = { 9118348761, 9118358110 }, volume = 1.8, cut = 0.6, speed = 0.8, near = 40, far = 260, hunt = true },
	-- Dumpster Impact 1: all of it hits the ground
	HeliWreck = { ids = { 9114205783, 9114206542 }, volume = 1, cut = 3.5, speed = 0.75, near = 30, far = 300, hold = 0.9 },

	-- Robot Servo 3, slow and low: its light goes blue, and something winds up
	HeliCharge = { ids = { 9118327718 }, volume = 1.2, cut = 1.3, speed = 0.45, near = 40, far = 260, hunt = true },
	-- Medium Pressure Air Release 4, Lightning Quick Electrical Bursts 13: the dart leaves, and goes off
	HeliDart = { ids = { 9116495977 }, volume = 1.8, cut = 0.7, speed = 1.3, near = 36, far = 260, hunt = true },
	HeliPulse = { ids = { 9116275998 }, volume = 0.9, cut = 1.2, speed = 0.7, near = 30, far = 260, hold = 0.4, hunt = true },
	-- Fast Whoosh Bys Air Mass Pass Bys 1, slow: it goes over, and one it could not stop
	HeliWash = { ids = { 9114377713 }, volume = 0.55, cut = 1.6, speed = 0.55, near = 30, far = 160, gap = 0.8, hunt = true },
	HeliOver = { ids = { 9114377713, 9114373678 }, volume = 0.9, cut = 1.8, speed = 0.7, near = 40, far = 220, gap = 1, hunt = true },
	-- THE CAR AT SPEED (ChaseFx.luau). Fast Pass By Airy Whooshes Windy 4, 10: a post goes by
	PassBy = { ids = { 9114373678, 9114374050 }, volume = 3, cut = 0.45, speed = 1.35, near = 12, far = 70, gap = 0.14, hunt = true },
	-- Power Down 2, quick: the boost is out. Medium Pressure Air Release 2: and back
	BoostDies = { ids = { 9117873333 }, volume = 1.6, cut = 1.5, speed = 1.3, near = 18, far = 160, hunt = true },
	BoostBack = { ids = { 9116495722 }, volume = 1.4, cut = 0.8, speed = 1.2, near = 14, far = 110, hunt = true },

	-- EON'S ROAD (RoadTrapFx.luau). Motor Whir Floor Raising Lowering 1, quick: the arm comes
	-- down. Mack Truck 2, and the same whir: a truck wakes with nobody in it
	ArmMotor = { ids = { 9116983420 }, volume = 0.9, cut = 1.6, speed = 1.35, near = 40, far = 260, hunt = true },
	HaulerWakes = { ids = { 9116983417 }, volume = 1, cut = 2.6, speed = 0.7, near = 45, far = 280, with = "HaulerDoor", hunt = true },
	HaulerDoor = { ids = { 9116362998 }, volume = 1.8, cut = 1.4, speed = 0.8, near = 45, far = 280, hunt = true },
	-- Robot Arm Large Metal Creaks 7, slow: the pole goes. Earthquake Explosion 3, lighter:
	-- its transformer
	PoleCreak = { ids = { 9118199054 }, volume = 1, cut = 1.4, speed = 0.8, near = 30, far = 200, hunt = true },
	PoleBlast = { ids = { 9114224432 }, volume = 0.9, cut = 3, speed = 1.3, near = 40, far = 320, hold = 0.8, with = "HeliPulse", hunt = true },

	-- HANDS
	-- Wood Grab Muted Thuds 17, 15: hands and sleeves on something heavy
	Lift = { ids = { 9120880314, 9120880067 }, volume = 1.6, far = 50 },
	-- Wood Hits 2: a crate set down
	CrateDown = { ids = { 9120888623 }, volume = 0.6, cut = 0.9 },
	-- Electric Arcing 6
	Shock = { ids = { 9114237705 }, volume = 0.6 },
	-- Medium Pressure Air Release 4
	Burn = { ids = { 9116495977 }, volume = 1, cut = 1.2 },
	-- Water Hose Gun 3: a pipe bursts
	WaterBurst = { ids = { 9120560453 }, volume = 0.9, cut = 3, near = 18, far = 120 },

	-- SMALL THINGS THAT WORK (Comforts.luau). Quiet, and only heard
	-- close by. Picked by title and description only.
	-- Sip Coffee 1: a sip, a breath, two gulps
	MugSip = { ids = { 9119159035 }, volume = 3, cut = 2.4, near = 4, far = 25 },
	-- Mug Quieter At Tail 8: a full mug set down, on wood. None on steel was found
	MugDown = { ids = { 9117037749 }, volume = 0.5, cut = 1.2, near = 5, far = 35 },
	-- Coffee Pot 6: poured into a mug
	MugFill = { ids = { 9113846674 }, volume = 0.3, cut = 4.2, near = 5, far = 35 },
	-- Wood Chair Creak 2, 1: sitting down, the weight shifts
	ChairCreak = { ids = { 9120806410, 9120806242 }, volume = 3, cut = 1, speed = 0.9, near = 5, far = 35 },
	-- Wall Light Switch 2: one of its two clicks
	LightSwitch = { ids = { 9120484518 }, volume = 0.45, cut = 0.35, near = 6, far = 45 },
	-- THE RANGE (Range.luau): the bullet on metal, longer, and lower for the gong
	PlateRing = { ids = { 9116669896 }, volume = 0.45, cut = 1.2, speed = 1.15, near = 14, far = 90, gap = 0.05 },
	PlateUp = { ids = { 9120484518 }, volume = 0.3, cut = 0.35, speed = 0.7, near = 10, far = 60, gap = 0.05 },
	Gong = { ids = { 9116669896 }, volume = 0.7, cut = 2.6, speed = 0.45, near = 16, far = 130, gap = 0.2 },
	-- The same switch, small and quick: the keys of a keyboard
	KeyClick = { ids = { 9120484518 }, volume = 0.35, cut = 0.2, speed = 1.7, near = 4, far = 25 },
	-- Old Radio Click On Off Tuning Buzz 1: a click and the static finding its place
	RadioDial = { ids = { 9117158538 }, volume = 0.7, cut = 1.6, near = 5, far = 35 },

	-- THE HUNTING DAY (SortieHud.luau, HuntSound.luau)
	-- Robot Servo 3 and 2, short high whines: a guard's line is on you
	GuardAim = { ids = { 9118327718, 9118365353 }, volume = 1, cut = 1, near = 25, far = 180, gap = 0.3, hunt = true },
	-- Robot Servo 25 and 3, big low clunks: it has stopped, now it fires
	GuardLock = { ids = { 9118348761, 9118358110 }, volume = 1.5, cut = 0.6, near = 25, far = 180, gap = 0.2, hunt = true },
	-- Lightning Flashes Quick Electrical Bursts 13, 21, 11
	GuardShot = { ids = { 9116275998, 9116276946, 9116276051 }, volume = 0.7, cut = 1, near = 18, far = 140, hunt = true },
	-- Stun Gun Ricochets 5: it hit what you stand behind
	GuardMiss = { ids = { 9119651975 }, volume = 1.3, cut = 1.3, far = 60, hunt = true },
	-- Power Down 2 and 4: a plug comes out, and the last one
	PlugOut = { ids = { 9117873333 }, volume = 1.6, cut = 3.6, near = 20, far = 180, hold = 0.6, with = "Shock", hunt = true },
	PlugLast = { ids = { 9117873396 }, volume = 2, cut = 5, near = 25, far = 220, hold = 1, with = "Shock", hunt = true },
	-- THE FIGHT FOR A PLUG (PlugFx.luau). The same recordings as above, at other speeds.
	-- Robot Servo 3 and 2, slow: an arm takes aim
	ArmWind = { ids = { 9118327718, 9118365353 }, volume = 1.2, cut = 1, speed = 0.55, near = 18, far = 120, gap = 0.2, hunt = true },
	-- Fast Whoosh Bys Air Mass Pass Bys 1, Airy Whooshes Windy 4: the low one comes round
	ArmSweep = { ids = { 9114377713, 9114373678 }, volume = 0.7, cut = 1.1, speed = 0.8, near = 16, far = 110, gap = 0.3 },
	-- Metal Crash 4, slow: the high one hits the ground
	ArmSlam = { ids = { 9116546593 }, volume = 0.9, cut = 1.4, speed = 0.7, near = 18, far = 150, gap = 0.3 },
	-- Robot Debris Metal Parts Target Drone 2: shot limp
	ArmLimp = { ids = { 9118201896 }, volume = 0.5, cut = 2, speed = 0.8, near = 16, far = 120, gap = 0.3 },
	-- Foot Stomp 3, slower: a walker puts its foot down (Walkers.luau). Hardly there: a
	-- line of them must not become a drum
	WalkerStep = { ids = { 9114523345 }, volume = 0.4, cut = 0.35, speed = 0.85, near = 10, far = 55, gap = 0.16 },
	-- Robot Servo 25 and 3, light and quick: its knees, every other step. Quieter than the step
	-- THE WAR MACHINES (WarMachines.luau): the same recordings, lower and heavier. Foot Stomp 3
	-- and Metal Crash 4 for a step, Robot Servo 3 to turn and to wind up, Metal Crash 4, 2 for
	-- the ram, the bullet on metal for its shield, Motor Whir for the guns and the engine
	WarStep = { ids = { 9114523345 }, volume = 1.2, cut = 0.6, speed = 0.5, near = 18, far = 150, gap = 0.15, with = "WarClank", hunt = true },
	WarClank = { ids = { 9116546593 }, volume = 0.16, cut = 0.35, speed = 0.85, near = 16, far = 120, gap = 0.12, hunt = true },
	WarServo = { ids = { 9118348761, 9118358110 }, volume = 0.9, cut = 0.7, speed = 0.6, near = 14, far = 110, gap = 0.35, hunt = true },
	WarWind = { ids = { 9118327718, 9118365353 }, volume = 1.6, cut = 1.2, speed = 0.36, near = 26, far = 220, gap = 0.3, hunt = true },
	WarRam = { ids = { 9116546593, 9116546326 }, volume = 1.1, cut = 1.7, speed = 0.5, near = 28, far = 300, gap = 0.2, hold = 0.4, hunt = true },
	WarPlate = { ids = { 9116669896 }, volume = 0.6, cut = 0.5, speed = 0.75, near = 16, far = 130, gap = 0.08, hunt = true },
	WarSteam = { ids = { 9116495722 }, volume = 1.2, cut = 1, speed = 0.7, near = 16, far = 110, gap = 0.4, hunt = true },
	WarFind = { ids = { 9118327718, 9118365353 }, volume = 1.2, cut = 1, speed = 0.8, near = 40, far = 300, gap = 0.3, hunt = true },
	WarLock = { ids = { 9118348761, 9118358110 }, volume = 1.7, cut = 0.6, speed = 1.25, near = 40, far = 300, gap = 0.2, hunt = true },
	WarRail = { ids = { 9116275998 }, volume = 1.2, cut = 1.8, speed = 0.45, near = 50, far = 420, gap = 0.2, hold = 0.6, with = "HeliShot", hunt = true },
	WarSpin = { ids = { 9116983420 }, volume = 1.1, cut = 1.3, speed = 1.9, near = 26, far = 240, gap = 0.3, hunt = true },
	WarGun = { ids = { 9112910429 }, volume = 0.5, cut = 0.25, speed = 0.85, near = 28, far = 300, gap = 0.09, hunt = true },
	WarEngine = { ids = { 9116983417 }, volume = 0.55, cut = 1, speed = 0.6, near = 14, far = 120, gap = 0.75, hunt = true },
	-- Spaceship Interior Rocket Engine Constant 2, faster: a flamethrower. Medium Pressure Air
	-- Release 6: its valve, and a rocket off the rail. Explosion for where that comes down
	WarFlame = { ids = { 9119413402 }, volume = 2.6, cut = 0.75, speed = 1.7, near = 24, far = 190, gap = 0.28, hunt = true },
	WarValve = { ids = { 9116495977 }, volume = 1.8, cut = 1, speed = 0.55, near = 22, far = 180, gap = 0.3, hunt = true },
	WarRocket = { ids = { 9116495977 }, volume = 2.6, cut = 0.8, speed = 0.8, near = 45, far = 380, gap = 0.1, hunt = true },
	WarBurst = { ids = { 9114224432 }, volume = 0.75, cut = 1.6, speed = 1.35, near = 35, far = 340, gap = 0.12, hunt = true },
	WarDown = { ids = { 9114205783, 9114206542 }, volume = 0.9, cut = 3, speed = 0.9, near = 30, far = 300, hold = 0.6, hunt = true },
	WalkerServo = { ids = { 9118348761, 9118358110 }, volume = 0.4, cut = 0.45, speed = 1.35, near = 8, far = 42, gap = 0.7 },
	-- Robot Servo 3 and 2, low: it comes to again
	WalkerWake = { ids = { 9118327718, 9118365353 }, volume = 1.1, cut = 1.4, speed = 0.4, near = 14, far = 90, gap = 0.4 },
	-- Switch Impact On Flip Up Large Metal 2: the light goes out, and on again on you
	EyeDark = { ids = { 9119727134 }, volume = 0.8, speed = 0.6, near = 22, far = 140 },
	EyeOpen = { ids = { 9119727134 }, volume = 0.9, speed = 0.95, near = 22, far = 140 },
	-- Deep Hits Big Reverberant Booms 1: seen
	EyeSeen = { ids = { 9125484526 }, volume = 0.45, cut = 1.4, speed = 1, near = 22, far = 160 },
	-- Metal Impacts 7: through a cable
	CableCut = { ids = { 9116699396 }, volume = 0.5, cut = 1.2, speed = 1.3, near = 14, far = 100 },
	-- Old Radio Click On Off Tuning Buzz 1: it opens its mouth
	VoiceHiss = { ids = { 9117158538 }, volume = 1, cut = 0.8, speed = 0.8, near = 14, far = 90 },
	-- The siege walker (SiegeFx.luau): what the others have, bigger and lower
	SiegeHorn = { ids = { 9116983417 }, volume = 2.4, cut = 3.4, speed = 0.42, near = 90, far = 520, hunt = true },
	SiegeStep = { ids = { 9116546593, 9116546326 }, volume = 1.1, cut = 1.3, speed = 0.5, near = 40, far = 330, gap = 0.1, hunt = true },
	SiegePlate = { ids = { 9116669896 }, volume = 1.4, cut = 2.4, speed = 0.38, near = 40, far = 320, gap = 0.2, hunt = true },
	SiegeBurst = { ids = { 9114224432 }, volume = 0.8, cut = 2.6, speed = 1.25, near = 40, far = 340, gap = 0.2, hunt = true },
	SiegeCharge = { ids = { 9118327718 }, volume = 2, cut = 4, speed = 0.3, near = 60, far = 380, hunt = true },
	SiegeShot = { ids = { 9112910429 }, volume = 1.3, cut = 2, speed = 0.45, near = 60, far = 420, hunt = true },
	SiegeHit = { ids = { 9114205783, 9114206542 }, volume = 1, cut = 3, speed = 0.8, near = 40, far = 340, hold = 0.5, hunt = true },
	SiegeMortar = { ids = { 9116495977 }, volume = 1.6, cut = 0.8, speed = 0.6, near = 40, far = 300, gap = 0.1, hunt = true },
	SiegeFall = { ids = { 9114205783 }, volume = 1.4, cut = 4, speed = 0.5, near = 60, far = 460, hold = 1.2, hunt = true },
	-- Relay Clicks 15, 14: the big wall clicks over on a hunting day
	BoardFlip = { ids = { 9118138693, 9118138684 }, volume = 0.5, near = 20, far = 90, gap = 0.5, hunt = true },
}
Foley.SOUNDS = SOUNDS
-- What loads first is what a player meets first.
local ORDER = {
	"DoorOpen", "Air", "DoorShut", "SmashFence", "SmashPole", "SmashWood", "WalkerStep", "WalkerServo", "WalkerWake", "CarDoor", "TruckDoor", "Pry", "PryBreak", "ToolDown", "Denied", "Lift", "CrateDown", "FusePull", "Lever", "DroneHit",
	"DroneSmash", "BulletStone", "BulletMetal", "CaseDrop", "SidearmFar", "RifleFar", "ShotgunFar", "DroneCrash", "ShellDrop", "ValveTurn", "Shock", "Burn", "LockerOpen", "PanelFall", "Screw", "Slam", "MotorDoor", "Smash", "Blast",
	"WaterBurst", "Tailgate", "CarLand", "TyreChirp", "CarCrash", "NearMiss", "CarScrape", "MotorDish", "MotorGate",
	"MugSip", "MugDown", "MugFill", "ChairCreak", "LightSwitch", "KeyClick", "PlateRing", "PlateUp", "Gong", "RadioDial",
	"WarStep", "WarClank", "WarServo", "WarWind", "WarRam", "WarPlate", "WarSteam", "WarFind", "WarLock", "WarRail", "WarSpin", "WarGun", "WarEngine", "WarDown", "WarFlame", "WarValve", "WarRocket", "WarBurst",
	"GuardAim", "GuardLock", "GuardShot", "GuardMiss", "ArmWind", "ArmSweep", "ArmSlam", "ArmLimp", "EyeDark", "EyeOpen", "EyeSeen", "CableCut", "VoiceHiss", "HeliShot", "HeliRound", "HeliSeen", "HeliWreck", "HeliCharge", "HeliDart", "HeliPulse", "HeliWash", "HeliOver", "PassBy", "BoostDies", "BoostBack", "ArmMotor", "HaulerWakes", "HaulerDoor", "PoleCreak", "PoleBlast", "PlugOut", "BoardFlip", "PlugLast", "SiegeHorn", "SiegeStep", "SiegeCharge", "SiegeShot", "SiegeHit", "SiegeMortar", "SiegePlate", "SiegeBurst", "SiegeFall",
}

local NEAR, FAR = 9, 80
local LOAD_AFTER, LOAD_GAP = 26, 0.5
local FADE_OUT = 0.25
local DOOR_REACH = 8
local LOCKER_AT = Vector3.new(40, 4, 23.5) -- the wall locker (server/Doors.luau)
local PRY_FRESH = 0.6 -- a door that opens this soon after a heave was forced

type Voice = { id: number, player: AudioPlayer, spot: Part, emitter: AudioEmitter, turn: number }
local voices: { [number]: Voice } = {}
local waiting: { { player: AudioPlayer, id: number } } = {} -- for a hunting day
local started = false

local function pick(ids: { number }): Voice?
	local from = math.random(#ids)
	local busy: Voice? = nil
	for step = 0, #ids - 1 do
		local voice = voices[ids[(from + step - 1) % #ids + 1]]
		if voice and voice.player.IsReady then
			if not voice.player.IsPlaying then
				return voice
			end
			busy = busy or voice
		end
	end
	return busy
end

function Foley.at(name: string, position: Vector3, share: number?): boolean
	local entry = SOUNDS[name]
	if not started or not entry then
		return false
	end
	local near, far = entry.near or NEAR, entry.far or FAR
	local camera = Workspace.CurrentCamera
	if camera and (camera.CFrame.Position - position).Magnitude > far then
		return true -- too far to matter
	end
	local voice = pick(entry.ids)
	if not voice then
		return false
	end
	if not Mix.allow(name, "World", entry.cut or 1, entry.gap) then
		return true -- enough is sounding already
	end
	if entry.hold then
		Mix.hold("Impact", entry.hold)
	end
	voice.turn += 1
	local turn = voice.turn
	local p = voice.player
	voice.spot.Position = position
	voice.emitter.DistanceAttenuationBounds = NumberRange.new(near, far)
	p:Stop()
	p.TimePosition = SoundLevels.starts(voice.id)
	-- Ends a fade that is still running, which would pull this one down too.
	TweenService:Create(p, TweenInfo.new(0), { Volume = SoundLevels.volume(entry.volume * (share or 1), entry.ids, voice.id) }):Play()
	p.PlaybackSpeed = (entry.speed or 1) * (0.94 + math.random() * 0.12)
	p:Play()
	local cut = entry.cut
	if cut then
		task.delay(cut, function()
			if voice.turn == turn and p.IsPlaying then
				TweenService:Create(p, TweenInfo.new(FADE_OUT), { Volume = 0 }):Play()
				task.delay(FADE_OUT, function()
					if voice.turn == turn then
						p:Stop()
					end
				end)
			end
		end)
	end
	if entry.with then
		Foley.at(entry.with, position, share)
	end
	return true
end

local function makeVoices()
	local folder = Instance.new("Folder")
	folder.Name = "RogueFoley"
	folder.Parent = SoundService
	local spots = Instance.new("Folder")
	spots.Name = "RogueFoleySpots"
	spots.Parent = Workspace
	local count = 0
	for _, name in ORDER do
		for _, id in SOUNDS[name].ids do
			if voices[id] then
				continue
			end
			local spot = Instance.new("Part")
			spot.Name = `Foley{id}`
			spot.Size = Vector3.new(0.2, 0.2, 0.2)
			spot.Transparency = 1
			spot.Anchored = true
			spot.CanCollide = false
			spot.CanQuery = false
			spot.CanTouch = false
			spot.Parent = spots
			local emitter = Instance.new("AudioEmitter")
			emitter.AudioInteractionGroup = "Rogue" -- the World bus
			emitter.DistanceAttenuationMode = Enum.DistanceAttenuationMode.Inverse
			emitter.Parent = spot
			local p = Instance.new("AudioPlayer")
			p.Name = `Foley{id}`
			p.Volume = 0
			p.Parent = folder
			local wire = Instance.new("Wire")
			wire.SourceInstance = p
			wire.TargetInstance = emitter
			wire.Parent = emitter
			voices[id] = { id = id, player = p, spot = spot, emitter = emitter, turn = 0 }
			if SOUNDS[name].hunt then
				table.insert(waiting, { player = p, id = id })
				continue
			end
			task.delay(LOAD_AFTER + count * LOAD_GAP, Loads.set, p, SoundSwap.asset(id))
			count += 1
		end
	end
end

function Foley.loadHunt()
	local list = waiting
	waiting = {}
	for _, item in list do
		task.spawn(Loads.set, item.player, SoundSwap.asset(item.id)) -- each waits its turn
	end
end

-- THINGS THAT MOVE ---------------------------------------------------------------

-- Watched ten times a second. `start` and `stop` play when it begins and ends,
-- `during` again and again while it goes, `fall` when it drops in one step.
type Mover = {
	item: PVInstance,
	last: CFrame,
	moving: boolean,
	still: number,
	start: string?,
	stop: string?,
	during: string?,
	fall: string?,
}
local movers: { Mover } = {}
local function watchMove(item: PVInstance, kind: { start: string?, stop: string?, during: string?, fall: string? })
	table.insert(movers, {
		item = item,
		last = item:GetPivot(),
		moving = false,
		still = 0,
		start = kind.start,
		stop = kind.stop,
		during = kind.during,
		fall = kind.fall,
	})
end

local function followMovers()
	for index = #movers, 1, -1 do
		local m = movers[index]
		if not m.item:IsDescendantOf(Workspace) then
			table.remove(movers, index)
			continue
		end
		local now = m.item:GetPivot()
		if now ~= m.last then
			m.still = 0
			local at = now.Position
			if m.fall and m.last.Position.Y - at.Y > 0.8 then
				Foley.at(m.fall, at)
			end
			if not m.moving then
				m.moving = true
				if m.start then
					Foley.at(m.start, at)
				end
			end
			if m.during then
				Foley.at(m.during, at)
			end
			m.last = now
		elseif m.moving then
			m.still += 1
			if m.still >= 2 then
				m.moving = false
				if m.stop then
					Foley.at(m.stop, now.Position)
				end
			end
		end
	end
end

-- WHAT HAPPENS -------------------------------------------------------------------

local function watchDoors()
	local doors = Workspace:WaitForChild("Doors")
	-- All four doors are in one model, so what belongs together is what is close.
	local priedAt: { [BasePart]: number } = {}
	local readers: { [BasePart]: TextLabel } = {}
	local function wasPried(at: Vector3): boolean
		for handle, when in priedAt do
			if os.clock() - when < PRY_FRESH and (handle.Position - at).Magnitude < DOOR_REACH then
				return true
			end
		end
		return false
	end
	local function isOpenAt(at: Vector3): boolean
		for reader, label in readers do
			if label.Text == "OPEN" and (reader.Position - at).Magnitude < DOOR_REACH then
				return true
			end
		end
		return false
	end
	local function watch(item: Instance)
		if item:IsA("TextLabel") then
			local gui = item.Parent
			local reader = gui and gui.Parent
			if not reader or reader.Name ~= "CardReader" or not reader:IsA("BasePart") then
				return
			end
			if string.find("OPEN LOCKED DENIED", item.Text, 1, true) and item.Text ~= "" then
				readers[reader] = item -- the line under it has EON's words
			end
			local before = item.Text
			item:GetPropertyChangedSignal("Text"):Connect(function()
				local text = item.Text
				if text == "OPEN" then
					readers[reader] = item
					local at = reader.Position
					local isLocker = (at - LOCKER_AT).Magnitude < DOOR_REACH
					Foley.at(if wasPried(at) then "PryBreak" elseif isLocker then "LockerOpen" else "DoorOpen", at)
				elseif before == "OPEN" and (text == "LOCKED" or text == "DENIED") then
					Foley.at("DoorShut", reader.Position)
				end
				before = text
			end)
		elseif not item:IsA("BasePart") then
			return
		elseif item.Name == "CardReader" then
			item:GetAttributeChangedSignal("Buzz"):Connect(function()
				Foley.at("Denied", item.Position)
			end)
		elseif item.Name == "Handle" then
			item:GetAttributeChangedSignal("Pried"):Connect(function()
				priedAt[item] = os.clock()
				-- The last heave is the one that breaks it: that sound comes with
				-- the door, a moment later.
				task.wait(0.1)
				if not isOpenAt(item.Position) then
					Foley.at("Pry", item.Position)
				end
			end)
		elseif item.Name == "FuseInBox" then
			item:GetPropertyChangedSignal("Transparency"):Connect(function()
				if item.Transparency >= 1 then
					Foley.at("FusePull", item.Position)
				end
			end)
		elseif item.Name == "Hinge plate" or item.Name == "Vent" then
			watchMove(item, { fall = "PanelFall" })
			-- Turning the screws out takes a while.
			local prompt = item:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				local isTurning = false
				prompt.PromptButtonHoldBegan:Connect(function()
					isTurning = true
					while isTurning and prompt.Enabled do
						Foley.at("Screw", item.Position)
						task.wait(1.7)
					end
				end)
				prompt.PromptButtonHoldEnded:Connect(function()
					isTurning = false
				end)
			end
		end
	end
	doors.DescendantAdded:Connect(watch)
	for _, item in doors:GetDescendants() do
		watch(item)
	end
end

local function watchCars()
	local function watch(tag: string, onAdded: (model: Model) -> ())
		local function add(item: Instance)
			if item:IsA("Model") then
				onAdded(item)
			end
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
		for _, item in CollectionService:GetTagged(tag) do
			add(item)
		end
	end
	watch("ThrusterCar", function(model)
		for _, name in { "DriverId", "PassengerId" } do
			model:GetAttributeChangedSignal(name):Connect(function()
				Foley.at("CarDoor", model:GetPivot().Position)
			end)
		end
	end)
	watch("TownCar", function(model)
		for _, name in { "DoorL", "DoorR", "RearL", "BackL", "BackR" } do
			model:GetAttributeChangedSignal(name):Connect(function()
				Foley.at(if model:GetAttribute("Kind") == "Carrier" then "TruckDoor" else "CarDoor", model:GetPivot().Position)
			end)
		end
	end)
	watch("ArmyTruck", function(model)
		for _, name in { "DoorL", "DoorR", "Tailgate" } do
			model:GetAttributeChangedSignal(name):Connect(function()
				local part = model:FindFirstChild(name)
				local at = if part and part:IsA("BasePart") then part.Position else model:GetPivot().Position
				Foley.at(if name == "Tailgate" then "Tailgate" else "TruckDoor", at)
			end)
		end
	end)
end

local function watchPlayers()
	local function watch(player: Player)
		local function onPlayer(name: string, sound: string, isOthers: boolean)
			player:GetAttributeChangedSignal(name):Connect(function()
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
				local value = player:GetAttribute(name)
				-- A player's own are played by the screens (HazardHud, MoreHazardsHud).
				if value and root and root:IsA("BasePart") and not (isOthers and player == Players.LocalPlayer) then
					Foley.at(sound, root.Position)
				end
			end)
		end
		onPlayer("ZappedAt", "Shock", true)
		onPlayer("BurntUntil", "Burn", true)
		player:GetAttributeChangedSignal("Burden"):Connect(function()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") then
				Foley.at(if player:GetAttribute("Burden") then "Lift" else "CrateDown", root.Position - Vector3.new(0, 2.5, 0))
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

local function watchHazards(room: Instance)
	local world = room:WaitForChild("Hazards")
	world.ChildAdded:Connect(function(child: Instance)
		if child.Name == "Drone" then
			local body = child:WaitForChild("Body", 5)
			child:GetAttributeChangedSignal("Hits"):Connect(function()
				if body and body:IsA("BasePart") then
					Foley.at(if child:GetAttribute("Hits") == 2 then "DroneSmash" else "DroneHit", body.Position)
				end
			end)
		elseif child.Name == "Shutter" then
			local base = child:WaitForChild("Shutter", 5)
			if base and base:IsA("BasePart") then
				-- It drops, and later it either lifts again or is torn out.
				task.delay(1.1, function()
					Foley.at("Slam", base.Position)
				end)
				base:GetPropertyChangedSignal("Anchored"):Connect(function()
					if not base.Anchored then
						Foley.at("Smash", base.Position)
					end
				end)
			end
		end
	end)
	Workspace.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Explosion") then
			Foley.at("Blast", child.Position)
		end
	end)
end

local function watchRoom(room: Instance)
	local door = room:FindFirstChild("Door", true)
	if door and door:IsA("BasePart") then
		watchMove(door, { start = "MotorDoor", stop = "Slam" })
	end
	local dish = room:FindFirstChild("Dish", true)
	if dish and dish:IsA("BasePart") then
		watchMove(dish, { start = "MotorDish" })
	end
	-- Breaker levers, valve wheels and the gate, wherever they stand.
	local function watch(item: Instance)
		if item.Name == "Lever" and item:IsA("BasePart") and item.Parent and item.Parent.Name == "MastBreaker" then
			watchMove(item, { start = "Lever" })
		elseif item.Name == "Turns" and item:IsA("Model") then
			watchMove(item, { during = "ValveTurn" })
		elseif item.Name == "Arm" and item:IsA("BasePart") and item.Parent and string.find(item.Parent.Name, "GateArm", 1, true) then
			watchMove(item, { start = "MotorGate" })
		elseif item.Name == "Flood" and item:IsA("BasePart") then
			item:GetAttributeChangedSignal("Bursting"):Connect(function()
				if item:GetAttribute("Bursting") then
					local burst = item.Parent and item.Parent:FindFirstChild("Burst")
					Foley.at("WaterBurst", if burst and burst:IsA("BasePart") then burst.Position else item.Position)
				end
			end)
		end
	end
	Workspace.DescendantAdded:Connect(watch)
	for _, item in Workspace:GetDescendants() do
		watch(item)
	end
end

function Foley.start(room: Instance)
	if started or not Foley.ENABLED or not SoundSwap.ENABLED then
		return
	end
	started = true
	makeVoices()
	task.spawn(watchDoors)
	task.spawn(watchHazards, room)
	watchCars()
	watchPlayers()
	watchRoom(room)
	local tickAt = 0
	RunService.Heartbeat:Connect(function()
		local clock = os.clock()
		if clock >= tickAt then
			tickAt = clock + 0.1
			followMovers()
		end
	end)
end

return Foley
