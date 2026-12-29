--!strict
-- Tests for the leaderboards. Run from the project folder: lune run tools/test_boards.luau
-- Part 1 tests Server.Data.BoardMath. Part 2 runs Services.Leaderboard against small fakes of the engine.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local task = require("@lune/task")
local harness = require("./harness")

local BoardMath = harness.load("ServerScriptService/Server/Data/BoardMath")
local AttendanceMath = harness.load("ServerScriptService/Server/Data/AttendanceMath")
local Config = harness.load("ReplicatedStorage/Shared/Config")

local passed, total = 0, 0
local function check(ok: any, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end
local function equal(value: any, expected: any, name: string)
	check(value == expected, `{name}: got {value}, expected {expected}`)
end
local function untilTrue(test: () -> any): boolean
	local deadline = os.clock() + 4
	while os.clock() < deadline do
		if test() then
			return true
		end
		task.wait(0.02)
	end
	return false
end

local NAMES = { finishes = "Board_Finishes", weekly = "Board_Weekly_" }
local DAY = 20000 -- a Friday
local WEEK = 2857
local FINISHES, WEEKLY = "Board_Finishes", "Board_Weekly_2857"

-- Part 1 -------------------------------------------------------------------

do -- week and store names
	equal(AttendanceMath.week(DAY), WEEK, "week number")
	equal(AttendanceMath.week(DAY + 2), WEEK, "same week on Sunday")
	equal(AttendanceMath.week(DAY + 3), WEEK + 1, "new week on Monday")
	equal(BoardMath.storeName(NAMES, "finishes", WEEK, ""), FINISHES, "finishes store")
	equal(BoardMath.storeName(NAMES, "weekly", WEEK, ""), WEEKLY, "weekly store")
	equal(BoardMath.storeName(NAMES, "weekly", WEEK, "_Studio"), WEEKLY .. "_Studio", "Studio store")
	equal(Config.Boards.Stores.finishes, NAMES.finishes, "Config: finishes name of the contract")
	equal(Config.Boards.Stores.weekly, NAMES.weekly, "Config: weekly name of the contract")
end

do -- scores
	local profile = { stats = { finishes = 7 }, weekly = { week = WEEK, floors = 31 } }
	local scores = BoardMath.scores(profile, WEEK)
	check(scores.finishes == 7 and scores.weekly == 31 and scores.week == WEEK, "scores of a profile")
	equal(BoardMath.scores(profile, WEEK + 1).weekly, 0, "floors of last week do not count")
	equal(BoardMath.whole(3.9), 3, "whole numbers")
	equal(BoardMath.whole(-4), 0, "no negative score")
	equal(BoardMath.whole(0 / 0), 0, "NaN")
	equal(BoardMath.whole("5"), 0, "text")
end

do -- change detection
	local written = {}
	local scores = { finishes = 0, weekly = 4, week = WEEK }
	local list = BoardMath.due(scores, written, NAMES, "")
	check(#list == 2 and list[1].store == FINISHES and list[1].value == 0, "a zero is written once")
	check(list[2].store == WEEKLY and list[2].value == 4, "weekly write")
	written[FINISHES], written[WEEKLY] = 0, 4
	equal(#BoardMath.due(scores, written, NAMES, ""), 0, "no write when equal")
	scores.finishes = 1
	list = BoardMath.due(scores, written, NAMES, "")
	check(#list == 1 and list[1].store == FINISHES, "only the board that changed")
	scores.finishes, scores.week = 0, WEEK + 1
	list = BoardMath.due(scores, written, NAMES, "")
	check(#list == 1 and list[1].store == "Board_Weekly_2858", "a new week has a new store")
end

do -- sorting, ties, top N
	local entries = {}
	for i = 1, 14 do
		table.insert(entries, { userId = 100 + i, value = i })
	end
	table.insert(entries, { userId = 50, value = 14 })
	table.insert(entries, { userId = 7, value = 0 })
	local top = BoardMath.top(entries, 10)
	equal(#top, 10, "top ten")
	check(top[1].userId == 50 and top[2].userId == 114, "a tie goes by user id")
	equal(top[10].value, 6, "tenth value")
	equal(#BoardMath.top({ { userId = 1, value = 0 } }, 10), 0, "zeros are not shown")
	equal(#BoardMath.top({}, 10), 0, "empty board")
end

do -- names
	local calls = 0
	local names = BoardMath.newNames(function(userId: number): string
		calls += 1
		if userId < 0 then
			error("no such user")
		end
		return "user" .. userId
	end, 3, "?")
	equal(names.get(5), "user5", "resolved name")
	equal(names.get(5), "user5", "cached name")
	equal(calls, 1, "one lookup per name")
	names.remember(6, "별명")
	check(names.get(6) == "별명" and calls == 1, "a player who is here needs no lookup")
	for _ = 1, 5 do
		equal(names.get(-1), "?", "fallback name")
	end
	equal(calls, 4, "three failed lookups at most")
end

do -- payload
	local rows = BoardMath.rows({ { userId = 3, value = 9 } }, function(userId: number): string
		return "n" .. userId
	end)
	local fields = 0
	for _ in rows[1] do
		fields += 1
	end
	check(rows[1].userId == 3 and rows[1].name == "n3" and rows[1].value == 9 and fields == 3, "row shape")
	local a = { finishes = rows, weekly = {}, week = WEEK }
	check(BoardMath.same(a, { finishes = { { userId = 3, name = "n3", value = 9 } }, weekly = {}, week = WEEK }), "equal payloads")
	check(not BoardMath.same(a, { finishes = { { userId = 3, name = "n4", value = 9 } }, weekly = {}, week = WEEK }), "other name")
	check(not BoardMath.same(a, { finishes = { { userId = 3, name = "n3", value = 8 } }, weekly = {}, week = WEEK }), "other value")
	check(not BoardMath.same(a, { finishes = {}, weekly = {}, week = WEEK }), "other length")
	check(not BoardMath.same(a, { finishes = rows, weekly = {}, week = WEEK + 1 }), "other week")
end

do -- retry
	local calls, waits = 0, {}
	local function wait(seconds: number)
		table.insert(waits, seconds)
	end
	local ok, result = BoardMath.retry(function(): any
		calls += 1
		return if calls < 3 then error("busy") else "done"
	end, 3, 2, wait)
	check(ok and result == "done" and waits[1] == 2 and waits[2] == 4 and #waits == 2, "waits get longer")
	calls = 0
	ok = BoardMath.retry(function(): any
		calls += 1
		error("down")
	end, 3, 2, wait)
	check(not ok and calls == 3 and #waits == 4, "gives up after the last attempt")
end

do -- memory store
	local store = BoardMath.memoryStore()
	store.raise("a", 1, 5)
	store.raise("a", 1, 3)
	store.raise("b", 1, 1)
	equal(store.top("a", 10)[1].value, 5, "raise never lowers")
	store.set("a", 1, 2)
	equal(store.top("a", 10)[1].value, 2, "set does")
	equal(store.top("b", 10)[1].value, 1, "stores are separate")
	equal(#store.top("c", 10), 0, "unknown store is empty")
end

-- Part 2: the service --------------------------------------------------------

local function event(): any
	local handlers = {}
	return {
		Connect = function(_, handler: any)
			table.insert(handlers, handler)
		end,
		Fire = function(_, ...: any)
			for _, handler in table.clone(handlers) do
				task.spawn(handler, ...)
			end
		end,
	}
end

type World = { studio: boolean, down: boolean, budget: number, records: any, writes: any, reads: number }

-- One fake server. Profiles come from a fake Services.Data.
local function boot(world: World): any
	local server: any = { sent = {}, warnings = {}, attributes = {}, day = DAY }
	local list: { any } = {}
	local profiles: { [any]: any } = {}
	local Players: any = { PlayerAdded = event(), PlayerRemoving = event() }
	function Players:GetPlayers(): { any }
		return table.clone(list)
	end
	function Players:GetPlayerByUserId(id: number): any
		for _, player in list do
			if player.UserId == id then
				return player
			end
		end
		return nil
	end
	function Players:GetNameFromUserIdAsync(id: number): string
		return if id < 0 then error("no such user") else "user" .. id
	end

	local Data: any = { Loaded = event(), Changed = event() }
	function Data.get(player: any): any
		return profiles[player]
	end
	function Data.today(): number
		return server.day
	end
	function server.join(id: number, finishes: number, floors: number): any
		local player = { UserId = id, DisplayName = "별명" .. id }
		table.insert(list, player)
		Players.PlayerAdded:Fire(player)
		profiles[player] = { stats = { finishes = finishes }, weekly = { week = AttendanceMath.week(server.day), floors = floors } }
		Data.Loaded:Fire(player, profiles[player])
		return player
	end
	function server.change(player: any, finishes: number, floors: number)
		profiles[player].stats.finishes = finishes
		profiles[player].weekly.floors = floors
		Data.Changed:Fire(player)
	end
	function server.leave(player: any)
		profiles[player] = nil -- Services.Data closes the profile first
		table.remove(list, assert(table.find(list, player)))
		Players.PlayerRemoving:Fire(player)
	end

	local RoundEnded = event()
	server.RoundEnded = RoundEnded
	local boards = {
		FireAllClients = function(_, payload: any)
			table.insert(server.sent, { payload = payload })
		end,
		FireClient = function(_, player: any, payload: any)
			table.insert(server.sent, { player = player, payload = payload })
		end,
	}
	local fakes: { [string]: any } = {
		["ReplicatedStorage/Shared/Net"] = {
			get = function(): any
				return boards
			end,
		},
		["ServerScriptService/Server/Services/Data"] = Data,
		["ServerScriptService/Server/Services/Round"] = { Ended = RoundEnded },
	}

	local function records(name: string): any
		world.records[name] = world.records[name] or {}
		return world.records[name]
	end
	local function reach()
		if world.down then
			error("403: API access is off")
		end
	end
	local services: { [string]: any } = {
		Players = Players,
		RunService = {
			IsStudio = function(): boolean
				return world.studio
			end,
		},
		Workspace = {
			SetAttribute = function(_, name: string, value: any)
				server.attributes[name] = value
			end,
		},
		DataStoreService = {
			GetRequestBudgetForRequestType = function(): number
				return world.budget
			end,
			GetOrderedDataStore = function(_, name: string): any
				return {
					GetAsync = reach,
					SetAsync = function(_, key: string, value: number)
						reach()
						records(name)[key] = value
					end,
					UpdateAsync = function(_, key: string, transform: any)
						task.wait(0.01)
						reach()
						local value = transform(records(name)[key])
						if value ~= nil then
							records(name)[key] = value
							table.insert(world.writes, `{name}/{key}={value}`)
						end
					end,
					GetSortedAsync = function(_, ascending: boolean, count: number, least: number): any
						reach()
						assert(not ascending)
						world.reads += 1
						local page = {}
						for key, value in records(name) do
							if value >= least then
								table.insert(page, { key = key, value = value })
							end
						end
						table.sort(page, function(a, b): boolean
							return a.value > b.value
						end)
						return {
							GetCurrentPage = function(): any
								return table.move(page, 1, math.min(count, #page), 1, {})
							end,
						}
					end,
				}
			end,
		},
	}
	-- Instance.new for the leaderstats folder: setting Parent files the child under its name.
	local Instance = {
		new = function(class: string): any
			local fields: any = { ClassName = class, Value = 0 }
			return setmetatable({}, {
				__index = fields,
				__newindex = function(self, key: string, value: any)
					fields[key] = value
					if key == "Parent" then
						value[fields.Name] = self
					end
				end,
			})
		end,
	}
	local types = { DataStoreRequestType = { OrderedRead = 1, OrderedWrite = 2 } }

	local loaded: { [string]: any } = {}
	local requirePath: (string) -> any
	local function node(path: string): any
		return setmetatable({
			path = path,
			FindFirstChild = function(_, name: string): any
				return node(path .. "/" .. name)
			end,
		}, {
			__index = function(_, name: string): any
				return node(if name == "Parent" then assert(string.match(path, "^(.*)/[^/]+$")) else path .. "/" .. name)
			end,
		})
	end
	function requirePath(path: string): any
		if fakes[path] then
			return fakes[path]
		end
		if loaded[path] == nil then
			local chunk: any = luau.load(fs.readFile("src/" .. path .. ".luau"), {
				debugName = path,
				injectGlobals = false,
				environment = {
					script = node(path), Enum = types, Instance = Instance, task = task,
					game = {
						GetService = function(_, name: string): any
							return services[name] or node(name)
						end,
					},
					require = function(target: any): any
						return requirePath(target.path)
					end,
					warn = function(message: string)
						table.insert(server.warnings, message)
					end,
					os = { clock = os.clock },
					Vector3 = harness.Vector3, Vector2 = harness.Vector2, CFrame = harness.CFrame,
					math = math, table = table, string = string, assert = assert, error = error,
					setmetatable = setmetatable, tostring = tostring, tonumber = tonumber, type = type,
					pairs = pairs, ipairs = ipairs, next = next, pcall = pcall, select = select,
				},
			} :: any)
			loaded[path] = chunk()
		end
		return loaded[path]
	end

	local settings = requirePath("ReplicatedStorage/Shared/Config").Boards
	settings.WriteDelay, settings.RetryDelay, settings.BudgetWait = 0.05, 0.01, 0
	server.board = requirePath("ServerScriptService/Server/Services/Leaderboard")
	server.board.init()
	task.spawn(server.board.start)
	return server
end

local function newWorld(): World
	return { studio = false, down = false, budget = 100, records = {}, writes = {}, reads = 0 }
end

do -- live server
	local world = newWorld()
	world.records[FINISHES] = { ["900"] = 40, ["901"] = 3, ["-5"] = 2 }
	local s = boot(world)
	local a = s.join(1, 0, 0)
	check(untilTrue(function()
		return #world.writes == 2
	end), "both boards on join")
	check(table.find(world.writes, FINISHES .. "/1=0") and table.find(world.writes, WEEKLY .. "/1=0"), "a default of zero for a new player")
	equal(s.attributes.WT_BoardMode, "store", "store mode")
	equal(world.reads, 2, "one read per board")
	local first = s.sent[1].payload
	check(#first.finishes == 3 and #first.weekly == 0 and first.week == WEEK, "first payload")
	check(first.finishes[1].name == "user900" and first.finishes[3].name == "알 수 없음", "names of others and fallback")
	local stats = a.leaderstats
	check(stats["완등"].Value == 0 and stats["이번 주 층"].Value == 0, "leaderstats")

	local b = s.join(2, 5, 12)
	check(s.sent[#s.sent].player == b and s.sent[#s.sent].payload == first, "a new player gets the last payload")
	check(untilTrue(function()
		return #world.writes == 4
	end), "second player is written")
	equal(b.leaderstats["완등"].Value, 5, "leaderstats of the profile")

	-- Round end: both changed, only one is in the rows.
	s.change(a, 1, 8)
	s.change(b, 6, 20)
	equal(#world.writes, 4, "a change alone writes nothing")
	equal(a.leaderstats["이번 주 층"].Value, 8, "leaderstats follow the profile")
	s.RoundEnded:Fire({ { userId = 1 }, { userId = -1000001 } })
	task.wait(0.3)
	equal(#world.writes, 6, "only the player in the rows is written")
	check(world.records[FINISHES]["1"] == 1 and world.records[FINISHES]["2"] == 5, "with the new value")
	s.RoundEnded:Fire({ { userId = 1 } })
	task.wait(0.2)
	equal(#world.writes, 6, "no write without a change")

	s.leave(b)
	task.wait(0.2)
	check(#world.writes == 8 and world.records[FINISHES]["2"] == 6 and world.records[WEEKLY]["2"] == 20, "leaving writes the last scores")

	local sent = #s.sent
	local payload = s.board.debug.refresh()
	equal(#s.sent, sent + 1, "a change is sent once to everybody")
	check(payload.finishes[2].name == "별명2" and payload.weekly[1].userId == 2, "names of players who were here")
	s.board.debug.refresh()
	equal(#s.sent, sent + 1, "nothing new, nothing sent")
	equal(s.board.debug.set("finishes", 9, 9), false, "no test rows on a live server")

	world.down = true
	s.change(a, 2, 9)
	s.RoundEnded:Fire({ { userId = 1 } })
	task.wait(0.4)
	equal(#s.board.debug.refresh().finishes, #payload.finishes, "a failed read keeps the rows")
	world.down = false
	s.RoundEnded:Fire({ { userId = 1 } })
	task.wait(0.3)
	equal(world.records[FINISHES]["1"], 2, "a failed write is made up for")

	s.day += 3 -- Monday
	payload = s.board.debug.refresh()
	check(payload.week == WEEK + 1 and #payload.weekly == 0, "a new week starts empty")
	equal(a.leaderstats["이번 주 층"].Value, 0, "also in the player list")

	world.budget = 0
	local count = #world.writes
	s.change(a, 3, 1)
	s.RoundEnded:Fire({ { userId = 1 } })
	task.wait(0.3)
	equal(#world.writes, count, "no write without request budget")

	-- A late write from another server must not lower the score.
	world.budget = 100
	world.records[FINISHES]["3"] = 50
	s.join(3, 49, 0)
	task.wait(0.2)
	equal(world.records[FINISHES]["3"], 50, "a stored score never goes down")
end

do -- Studio
	local world = newWorld()
	world.studio, world.down = true, true
	local s = boot(world)
	local p = s.join(-1, 2, 5)
	task.wait(0.2)
	equal(s.attributes.WT_BoardMode, "memory", "memory mode")
	equal(#s.warnings, 1, "one warning")
	check(s.board.debug.set("finishes", 77, 30) and s.board.debug.set("weekly", 78, 41), "test rows")
	equal(s.board.debug.set("coins", 77, 1), false, "unknown board")
	local payload = s.board.debug.refresh()
	check(payload.finishes[1].value == 30 and payload.finishes[2].name == "별명-1", "memory board")
	equal(payload.weekly[1].value, 41, "memory weekly board")
	equal(s.board.debug.snapshot(), payload, "snapshot is the last payload")
	s.change(p, 31, 13)
	s.RoundEnded:Fire({ { userId = -1 } })
	task.wait(0.2)
	equal(s.board.debug.refresh().finishes[1].userId, -1, "a round moves the player up")

	local online = newWorld()
	online.studio = true
	local t = boot(online)
	t.join(4, 1, 1)
	task.wait(0.2)
	check(t.attributes.WT_BoardMode == "store" and online.records[FINISHES .. "_Studio"] and not online.records[FINISHES], "Studio with API access has its own stores")
end

print(`test_boards: {passed}/{total} passed`)
process.exit(if passed == total then 0 else 1)
