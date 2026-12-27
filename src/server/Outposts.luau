--!strict
-- EON's masts in the open country and the machines that guard them (shared/OutpostRules.luau
-- has where, when and how many). The guards are a pack of Raid.luau's. They are only there
-- while somebody is near; those that were shot stay down.
--
--   Outposts.build()                    once
--   Outposts.step(dt, clock, day)       by Hunt.luau, ten times a second. When some fell: the dots for it
--   Outposts.stop()                     the day is over
--
-- In Studio, on Workspace: HuntPost = a number puts one up at that place now, and HuntPostWar =
-- "Tracker" and so on puts that war machine there with it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local CrewScale = require(ReplicatedStorage.Shared.CrewScale)
local DropRules = require(ReplicatedStorage.Shared.DropRules)
local Rules = require(ReplicatedStorage.Shared.OutpostRules)
local Credits = require(script.Parent.Credits)
local Drops = require(script.Parent.Drops)
local HuntNews = require(script.Parent.HuntNews)
local Props = require(script.Parent.Props)
local Raid = require(script.Parent.Raid)
local Ride = require(script.Parent.Ride)
local Sidearm = require(script.Parent.Sidearm)
local War = require(script.Parent.War)
local WarRules = require(ReplicatedStorage.Shared.WarRules)

type Post = { site: Rules.Site, day: number, mast: any, left: number, guards: number, gunners: number, hasHeavy: boolean, pack: Raid.Pack?, places: { [any]: Vector3 }, isRoused: boolean, hasCalled: boolean, isCalling: boolean, war: WarRules.Kind?, warLeft: number, machine: War.Machine?, dots: number }

local FLAT = Vector3.new(1, 0, 1)
local RED = Color3.fromRGB(255, 40, 25)
local HEAD = Vector3.new(0, 18.8, -1.9) -- its red eye, from the foot. That is what a shot looks for
local TALL = 23
local FALLS, LIES = 1.3, 12 -- seconds

local Outposts = {}

local random = Random.new()
local folder: Folder? = nil
local plan: Rules.Plan? = nil
local last: { number } = {}
local posts: { Post } = {}
local fallen = 0 -- dots, since the last look
local raised = 0 -- masts so far today
local left = 0

local function people(): { any }
	local list = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 and (not humanoid.SeatPart or Ride.of(humanoid)) then
			table.insert(list, { player = player, root = root })
		end
	end
	return list
end

local function rouse(post: Post)
	post.isRoused = true
	local pack = post.pack
	if pack then
		pack.isWild, pack.sees, pack.radius, pack.reach = true, Rules.ROUSED_SEES, Rules.ROUSED_KEEPS, Rules.REACH
	end
	if post.machine and post.machine.post then
		post.machine.post.isRoused = true
	end
end

local function add(post: Post, pack: Raid.Pack, turn: number, off: number, isHeavy: boolean, isQuick: boolean, isArmed: boolean)
	local crew = #Players:GetPlayers()
	local from = post.site.at + Vector3.new(math.cos(turn), 0, math.sin(turn)) * off
	pack.send(from, crew, isHeavy, isQuick, isArmed)
	local walker = pack.list[#pack.list]
	if crew <= 1 then
		walker.hull.most = math.ceil(walker.hull.most * Rules.ALONE)
		walker.hull.left = walker.hull.most
	end
	walker.look = Vector3.new(math.cos(turn), 0, math.sin(turn)) -- outwards
	post.places[walker] = from
end

-- Who is still up, for when they are put there again: a gun that was shot off stays off.
local function tally(post: Post, pack: Raid.Pack)
	post.hasHeavy, post.gunners = false, 0
	for _, walker in pack.list do
		if walker.hull.left > 0 then
			post.hasHeavy = post.hasHeavy or walker.isHeavy
			post.gunners += if walker.hull.turret > 0 then 1 else 0
		end
	end
end

-- Somebody is near enough to see them.
local function wake(post: Post)
	local pack = Raid.pack(folder :: Folder, post.site.at, Rules.KEEPS)
	pack.sees = Rules.SEES
	pack.reach = Rules.SEES
	pack.holds = true
	pack.fell = function(at: Vector3)
		post.guards -= 1
		tally(post, pack)
		Drops.fell(at)
		rouse(post)
	end
	pack.harder = function(): number
		return if Drops.isOn("Charge") then DropRules.TIMES else 1
	end
	pack.isStunned = function(): boolean
		return Drops.isOn("Pulse")
	end
	pack.after = function(walker: any, isBusy: boolean, dt: number): string?
		local place = post.places[walker]
		if isBusy and not post.isRoused then
			rouse(post) -- one of them is at it, so all of them are
		end
		if isBusy or not place then
			return nil
		elseif ((place - walker.at) * FLAT).Magnitude > 2.2 then
			Raid.stalk(walker, pack, place, dt)
			return "Walk"
		end
		return "Stand"
	end
	post.pack = pack
	local gunners = post.gunners
	for index = 1, post.guards do
		add(post, pack, index / post.guards * math.pi * 2, Rules.STANDS, post.hasHeavy and index == post.guards, false, index <= gunners)
	end
	local kind = post.war
	if kind then
		local turn = random:NextNumber(0, math.pi * 2)
		local at = post.site.at + Vector3.new(math.cos(turn), 0, math.sin(turn)) * Rules.WAR_STANDS
		local machine = War.guard(kind, at, post.site.at, #Players:GetPlayers(), post.day, function()
			post.war, post.machine = nil, nil
			rouse(post)
		end)
		machine.hull.left = math.max(1, machine.hull.most * post.warLeft)
		machine.model:SetAttribute("Health", machine.hull.left / machine.hull.most)
		post.machine = machine
	end
	if post.isRoused then
		rouse(post)
	end
end

local function sleep(post: Post)
	if post.pack then
		tally(post, post.pack)
		post.pack.clear()
		post.pack = nil
		table.clear(post.places)
	end
	local machine = post.machine
	if machine then
		post.warLeft = machine.hull.left / machine.hull.most
		post.machine = nil
		War.dismiss(machine)
	end
end

-- EON's own mast from Blender in place of the short one on the base's roof.
local function dress(model: Model, at: Vector3)
	local foot = CFrame.new(at) * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
	local isModelled = Props.place("EonMast", model, foot) ~= nil
	local body = model.PrimaryPart
	for _, item in model:GetDescendants() do
		if item:IsA("ProximityPrompt") then
			item:Destroy() -- this one is for guns
		elseif item:IsA("BasePart") and item.Name == "DecorRay" then
			local low = if isModelled then TALL else item.Position.Y - item.Size.Y / 2 - at.Y
			item.Size = Vector3.new(0.22, Rules.RAY, 0.22)
			item.CFrame = CFrame.new(at + Vector3.new(0, low + Rules.RAY / 2, 0))
		elseif isModelled and item:IsA("BasePart") and (item == body or string.sub(item.Name, 1, 5) == "Decor") then
			item.Transparency = 1
			item.CastShadow = false
		end
	end
	if isModelled and body then
		local light = model:FindFirstChildWhichIsA("PointLight", true)
		body.CFrame = foot * CFrame.new(HEAD)
		if light then
			light.Range = 34
			light.Brightness = 1.6
			light.Parent = body
		end
		Props.place("EonMastHead", model, body.CFrame, RED)
	end
	if body then
		body.PivotOffset = body.CFrame:ToObjectSpace(foot) -- it falls round its foot
	end
end

-- Over it goes, and lies there for a while.
local function topple(model: Model)
	Sidearm.drop(model)
	for _, item in model:GetDescendants() do
		if item:IsA("PointLight") or (item:IsA("BasePart") and (item.Name == "DecorRay" or string.find(item.Name, "Glow"))) then
			item:Destroy()
		end
	end
	local foot = model:GetPivot()
	task.spawn(function()
		local began = os.clock()
		repeat
			task.wait()
			local far = math.min(1, (os.clock() - began) / FALLS)
			model:PivotTo(foot * CFrame.Angles(math.rad(-84) * far * far * far, 0, 0))
		until far >= 1 or not model.Parent
		task.wait(LIES)
		model:Destroy()
	end)
end

local function hit(post: Post, player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if post.left <= 0 or not root or not root:IsA("BasePart") or ((root.Position - post.site.at) * FLAT).Magnitude > Rules.FROM then
		return
	end
	post.left -= 1 / CrewScale.tough(#Players:GetPlayers())
	local model = post.mast.model
	model:SetAttribute("Knock", post.left)
	if not post.isRoused then
		rouse(post)
	end
	if post.left <= Rules.HITS / 2 and not post.hasCalled then
		post.hasCalled, post.isCalling = true, true
	end
	if post.left <= 0.01 then
		post.left = 0
		model:SetAttribute("Hits", 1)
		topple(model)
		Credits.add(player, "Swat", 1)
		HuntNews.say(`EON's mast {post.site.name} is down.`, "Good")
		fallen += post.dots
	end
end

local function put(site: Rules.Site, day: number, war: WarRules.Kind?)
	local post: Post = {
		site = site,
		mast = nil,
		left = Rules.HITS,
		day = day,
		guards = Rules.guards(day, #Players:GetPlayers()) - (if war then 1 else 0),
		gunners = Rules.gunners(day),
		hasHeavy = war == nil and Rules.hasHeavy(day),
		war = war,
		warLeft = 1,
		machine = nil,
		dots = if war then Rules.WAR_DOTS else Rules.DOTS,
		places = {},
		isRoused = false,
		hasCalled = false,
		isCalling = false,
	}
	post.mast = Raid.mast(site.at, function(player: Player)
		hit(post, player)
	end)
	dress(post.mast.model, site.at)
	table.insert(posts, post)
	HuntNews.say(`EON has put up a mast {site.name}. It listens to us.`, "Bad")
end

function Outposts.step(dt: number, clock: number, day: number): number?
	if not folder then
		return nil
	end
	local current = plan
	if not current then
		current = Rules.plan(function()
			return random:NextNumber()
		end, last)
		plan = current
		last = table.clone(current.sites)
	end
	for index = #current.sites, 1, -1 do
		if clock >= current.dueAt[index] then
			raised += 1
			local kind = WarRules.GUARDS[random:NextInteger(1, #WarRules.GUARDS)]
			put(Rules.SITES[current.sites[index]], day, if Rules.hasWar(day, raised) and War.has(kind) then kind else nil)
			table.remove(current.sites, index)
			table.remove(current.dueAt, index)
		end
	end
	if RunService:IsStudio() then
		local forced = Workspace:GetAttribute("HuntPost")
		if type(forced) == "number" and Rules.SITES[forced] then
			Workspace:SetAttribute("HuntPost", nil)
			local kind = Workspace:GetAttribute("HuntPostWar")
			put(Rules.SITES[forced], day, if type(kind) == "string" and WarRules.KINDS[kind :: any] then kind :: any else nil)
		end
	end
	local dots = fallen
	fallen = 0
	return if dots > 0 then dots else nil
end

function Outposts.stop()
	plan = nil
	fallen, raised = 0, 0
	for _, post in posts do
		sleep(post)
		if post.left > 0 then
			topple(post.mast.model)
			post.left = 0
		end
	end
	table.clear(posts)
end

local function move(dt: number)
	if #posts == 0 and not War.isOnGuard() then -- those by the road are stepped here too
		return
	end
	local crowd = people()
	for index = #posts, 1, -1 do
		local post = posts[index]
		local least = math.huge
		for _, near in crowd do
			least = math.min(least, ((near.root.Position - post.site.at) * FLAT).Magnitude)
		end
		if not post.pack and (post.guards > 0 or post.war) and least < Rules.WAKES then
			wake(post)
		elseif post.pack and least > Rules.SLEEPS then
			sleep(post)
			post.isRoused = false
		end
		local guard = post.machine and post.machine.post
		if guard and guard.isRoused and not post.isRoused then
			rouse(post) -- the big one is at it, so all of them are
		end
		local pack = post.pack
		if pack then
			if post.isCalling then
				post.isCalling = false
				for number = 1, Rules.CALLS do
					post.guards += 1
					add(post, pack, random:NextNumber(0, math.pi * 2), 30 + number * 3, false, true, false)
				end
			end
			pack.step(dt, crowd)
		end
		if post.left <= 0 and (not pack or (pack.count() == 0 and not post.machine)) then
			sleep(post)
			table.remove(posts, index)
		end
	end
	War.stepGuards(dt, crowd)
end

function Outposts.build()
	if not Config.Outposts or not Config.WideMap then
		return
	end
	local new = Instance.new("Folder")
	new.Name = "Outposts"
	new.Parent = Workspace
	folder = new
	RunService.Heartbeat:Connect(function(dt: number)
		left += dt
		if left >= 1 / 30 then
			move(math.min(left, 0.1))
			left = 0
		end
	end)
end

return Outposts
