-- Two-player test, server half. See README "두 명 테스트". Runs only inside a test started with the argument below.

local HttpService = game:GetService("HttpService")
local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local StudioTestService = game:GetService("StudioTestService")

local ARG = "wt-two"
local LIMIT = 240 -- seconds for the whole test

local ok, args = pcall(function()
	return StudioTestService:GetTestArgs()
end)
if not ok or args ~= ARG then
	return
end

local ask = Instance.new("RemoteFunction")
ask.Name = "WT_TwoAsk"
ask.Parent = ReplicatedStorage

local report = { steps = {}, problems = {} }
LogService.MessageOut:Connect(function(text, kind)
	if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning) and #report.problems < 20 then
		table.insert(report.problems, "server: " .. string.sub(text, 1, 200))
	end
end)

local finished = false
local function finish()
	if not finished then
		finished = true
		StudioTestService:EndTest(HttpService:JSONEncode(report))
	end
end
task.delay(LIMIT, function()
	table.insert(report.steps, { "time limit" })
	finish()
end)

local function note(name: string, value: any)
	table.insert(report.steps, { name, value })
end

-- What a client sees; nil when it does not answer.
local function see(player: Player, what: string, value: any?): any
	local result: any = nil
	local done = false
	task.spawn(function()
		local fine, answer = pcall(ask.InvokeClient, ask, player, what, value)
		result, done = if fine then answer else tostring(answer), true
	end)
	local stop = os.clock() + 8
	while not done and os.clock() < stop do
		task.wait(0.1)
	end
	return result
end

local function run()
	local hook = ServerStorage:WaitForChild("WT_Debug", 20)
	while #Players:GetPlayers() < 2 do
		task.wait(0.2)
	end
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		return a.UserId > b.UserId
	end)
	local a, b = list[1], list[2]
	local function phase(): string
		return hook:Invoke("state").phase
	end
	local function waitFor(name: string, seconds: number): boolean
		local stop = os.clock() + seconds
		while phase() ~= name and os.clock() < stop do
			task.wait(0.2)
		end
		return phase() == name
	end
	local function both(name: string, what: string, value: any?)
		note(name, { a = see(a, what, value), b = see(b, what, value) })
	end
	local function clear(player: Player, floor: number): boolean
		for _ = 1, 12 do
			if hook:Invoke("clear", player.UserId, floor).ok then
				return true
			end
			task.wait(0.25)
		end
		return false
	end

	task.wait(3)
	both("joined", "look")
	note("active", waitFor("Active", 40))
	hook:Invoke("collapseOn", false)
	hook:Invoke("fast", true)
	both("walk in", "walk")
	task.wait(1)
	both("on floor 1", "look")

	-- B jumps and dashes, A must see the effects
	local before = see(a, "effects")
	see(b, "move")
	task.wait(1)
	note("effects of B seen by A", { before = before, after = see(a, "effects") })

	-- A stays behind and becomes a ghost, B is one floor up
	note("B clears 1", clear(b, 1))
	hook:Invoke("tp", b.UserId, 2)
	task.wait(1)
	note("collapse", hook:Invoke("collapse"))
	task.wait(3)
	note("server after collapse", hook:Invoke("state").players)
	both("A is a ghost", "look")

	-- B wins, the round goes on for A
	local cleared = {}
	for floor = 2, 8 do
		table.insert(cleared, clear(b, floor))
	end
	hook:Invoke("tp", b.UserId, 9)
	task.wait(0.5)
	note("B clears", { cleared, clear(b, 9) })
	task.wait(3)
	note("phase with one on top", phase())
	both("B on top", "look")

	-- The end: both get the list
	hook:Invoke("phase", "Ending")
	task.wait(2)
	both("results", "look")
	note("stats A", (hook:Invoke("profile", a.UserId).profile or {}).stats)
	note("stats B", (hook:Invoke("profile", b.UserId).profile or {}).stats)

	-- Second round: both reach the top, A first. B sees the collapse speed up.
	note("second intermission", waitFor("Intermission", 30))
	note("second active", waitFor("Active", 40))
	both("walk in, second", "walk")
	for floor = 1, 8 do
		clear(a, floor)
		clear(b, floor)
	end
	hook:Invoke("tp", a.UserId, 9)
	note("A first", clear(a, 9))
	task.wait(0.7)
	note("B sees A on top", see(b, "look"))
	hook:Invoke("tp", b.UserId, 9)
	note("B second", clear(b, 9))
	note("ends by itself", waitFor("Ending", 20))
	task.wait(1.5)
	both("results, both on top", "look")

	-- Third round: A leaves in the middle, then somebody new joins. Never more than two clients at once.
	hook:Invoke("fast", false)
	note("next intermission", waitFor("Intermission", 30))
	note("next active", waitFor("Active", 40))
	both("walk in again", "walk")
	note("problems A", see(a, "problems"))
	see(a, "leave")
	local stop = os.clock() + 15
	while #Players:GetPlayers() > 1 and os.clock() < stop do
		task.wait(0.2)
	end
	task.wait(2)
	note("players after A left", #Players:GetPlayers())
	note("phase after A left", phase())
	note("B after A left", see(b, "look"))
	if #Players:GetPlayers() == 1 then
		StudioTestService:AddPlayers(1)
		stop = os.clock() + 40
		while #Players:GetPlayers() < 2 and os.clock() < stop do
			task.wait(0.2)
		end
		task.wait(5)
		for _, player in Players:GetPlayers() do
			if player ~= b then
				note("late player", see(player, "look"))
				note("problems late", see(player, "problems"))
			end
		end
	end
	note("problems B", see(b, "problems"))
end

task.spawn(function()
	local fine, err = pcall(run)
	if not fine then
		note("driver error", tostring(err))
	end
	finish()
end)
