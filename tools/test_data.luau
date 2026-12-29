--!strict
-- Tests for saving and progression. Run from the project folder: lune run tools/test_data.luau
-- Part 1 tests the pure modules. Part 2 runs the real services against small fakes of the engine.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local task = require("@lune/task")
local harness = require("./harness")

local Schema = harness.load("ServerScriptService/Server/Data/Schema")
local Session = harness.load("ServerScriptService/Server/Data/Session")
local LevelMath = harness.load("ServerScriptService/Server/Data/LevelMath")
local AttendanceMath = harness.load("ServerScriptService/Server/Data/AttendanceMath")
local Levels = harness.load("ReplicatedStorage/Shared/Defs/Levels")
local AttendanceDefs = harness.load("ReplicatedStorage/Shared/Defs/Attendance")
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
	local same = value == expected
	if type(value) == "number" and type(expected) == "number" then
		same = math.abs(value - expected) < 1e-6
	end
	check(same, `{name}: got {value}, expected {expected}`)
end
local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Part 1 -------------------------------------------------------------------

-- 1. Schema
do
	local fresh = Schema.default()
	check(same(Schema.migrate(nil), fresh), "nil becomes the default")
	check(same(Schema.migrate("junk"), fresh), "text becomes the default")
	check(same(Schema.migrate({ version = 0, coins = 5 }).coins, 5), "older version keeps its coins")
	equal(Schema.migrate({ version = 0 }).version, 1, "older version is raised")
	check(Schema.default().owned ~= Schema.default().owned, "defaults share no table")

	local bad = Schema.migrate({
		version = 0 / 0,
		coins = 0 / 0,
		xp = -50,
		owned = { soda = true, broken = "yes", [3] = true },
		equipped = { trail = 7, dash = "soda" },
		title = "never_earned",
		titles = "none",
		stats = { rounds = 2.9, floors = math.huge, wins = "4" },
		weekly = 12,
		attendance = { day = 99, lastDay = 20000 },
		settings = { sensitivity = 50, sound = 0 / 0, music = -1, reduceFx = "on" },
		receipts = { "a", 5, "b" },
		hacked = true,
	})
	equal(bad.coins, 0, "NaN coins")
	equal(bad.xp, 0, "negative xp")
	check(same(bad.owned, { soda = true }), "only real owned ids stay")
	check(bad.equipped.trail == "" and bad.equipped.dash == "soda" and bad.equipped.bell == "", "equipped slots")
	equal(bad.title, "", "an unearned title comes off")
	equal(bad.stats.rounds, 2, "stats are whole numbers")
	equal(bad.stats.floors, 0, "infinite stat")
	equal(bad.stats.wins, 0, "text stat")
	equal(bad.weekly.floors, 0, "damaged weekly")
	equal(bad.attendance.day, 7, "stamps are clamped")
	equal(bad.settings.sensitivity, 3, "sensitivity is clamped")
	equal(bad.settings.sound, fresh.settings.sound, "NaN sound falls back")
	equal(bad.settings.music, 0, "music is clamped")
	equal(bad.settings.reduceFx, false, "reduceFx must be a boolean")
	check(same(bad.receipts, { "a" , "b" }), "only text receipts stay")
	equal(bad.hacked, nil, "unknown fields go")
	equal(Schema.migrate({ coins = 1e300 }).coins, Schema.MAX_NUMBER, "huge coins are clamped")

	local many = {}
	for i = 1, 60 do
		many[i] = "r" .. i
	end
	local receipts = Schema.migrate({ receipts = many }).receipts
	check(#receipts == 50 and receipts[1] == "r11" and receipts[50] == "r60", "the newest receipts stay")

	local full = Schema.default()
	full.coins, full.owned.soda, full.titles.wins_5, full.title = 10, true, true, "wins_5"
	full.stats.wins, full.weekly = 5, { week = 3, floors = 9 }
	full.attendance = { day = 4, lastDay = 100 }
	local again = Schema.migrate(full)
	check(same(again, full), "a valid profile passes unchanged")
	check(again ~= full and again.owned ~= full.owned, "and shares no table")

	equal(Schema.setting("sound", 2), 1, "setting is clamped")
	equal(Schema.setting("sound", "1"), nil, "setting of the wrong type")
	equal(Schema.setting("sound", 0 / 0), nil, "NaN setting")
	equal(Schema.setting("coins", 1), nil, "unknown setting")
	equal(Schema.setting({}, 1), nil, "setting key of the wrong type")
	equal(Schema.setting("reduceFx", true), true, "boolean setting")
end

-- 2. Session: fake clock, waits only move the clock.
local LIMITS = {
	AutosaveInterval = 60, LockRefresh = 90, FailedSaveDelay = 20,
	RetryAttempts = 5, RetryDelay = 1, RetryMaxDelay = 8,
	LockExpiry = 180, LockAttempts = 35, LockRetryDelay = 6,
}
local clock = 1000
local waits: { number } = {}
local onWait: (() -> ())? = nil
-- A store that fails the next `failures` calls and counts all of them.
local function flaky(): any
	local memory = Session.memoryStore()
	local store = { failures = 0, calls = 0, commitThenFail = false, userIds = nil :: any }
	function store.update(key: string, transform: any): any
		store.calls += 1
		if store.failures > 0 then
			store.failures -= 1
			if store.commitThenFail then
				memory.update(key, transform)
			end
			error("store is down")
		end
		return memory.update(key, function(raw: any): any
			local value, userIds = transform(raw)
			if value ~= nil then
				store.userIds = userIds
			end
			return value
		end)
	end
	function store.peek(): any
		local seen
		memory.update("User_1", function(raw: any): any
			seen = raw
			return nil
		end)
		return seen
	end
	return store
end
local function session(store: any, owner: string): any
	return Session.new({
		key = "User_1", userId = 1, owner = owner, store = store, settings = LIMITS, clean = Schema.migrate,
		tooNew = Schema.isNewer,
		now = function(): number
			return clock
		end,
		wait = function(seconds: number)
			table.insert(waits, seconds)
			clock += seconds
			if onWait then
				onWait()
			end
		end,
	})
end

do -- plain load, save, close
	local store = flaky()
	local a = session(store, "A")
	equal(Session.save(a), false, "no save before the load")
	equal(store.calls, 0, "and no store call")
	equal(Session.load(a), true, "first load")
	equal(a.profile.coins, 0, "new player starts at 0")
	check(same(store.userIds, { 1 }), "user id goes with the write")
	equal(store.peek().lock.owner, "A", "load takes the lock")
	a.profile.coins = 70
	Session.markDirty(a)
	equal(Session.save(a), true, "save")
	equal(Session.isDirty(a), false, "clean after the save")
	check(store.peek().profile.coins == 70 and store.peek().lock.owner == "A", "saved, lock kept")
	a.profile.coins = 80
	equal(store.peek().profile.coins, 70, "the store holds its own copy")
	equal(Session.close(a), true, "close")
	check(store.peek().profile.coins == 80 and store.peek().lock == nil, "final save gives the lock back")
	equal(Session.save(a), false, "no save after the close")
	equal(Session.close(a), false, "no second close")
	local b = session(store, "B")
	check(Session.load(b) and b.profile.coins == 80, "next server reads it")
end

do -- lock of another server
	local store = flaky()
	Session.load(session(store, "A"))
	local b = session(store, "B")
	local start = clock
	onWait = function()
		if clock - start >= 30 then
			b.cancelled = true
		end
	end
	equal(Session.load(b), false, "fresh lock of another server blocks")
	onWait = nil
	equal(b.status, "failed", "blocked session")
	equal(Session.save(b), false, "blocked session never saves")
	equal(store.peek().lock.owner, "A", "the lock is untouched")

	clock = start + 181
	local c = session(store, "C")
	waits = {}
	check(Session.load(c) and #waits == 0, "an expired lock is taken at once")

	-- B waits long enough for a dead server's lock to run out.
	local d = session(store, "D")
	equal(Session.load(d), true, "waiting outlives a dead lock")

	-- C comes back to life: it must not overwrite D.
	c.profile.coins = 999
	Session.markDirty(c)
	equal(Session.save(c), false, "old server cannot save")
	equal(c.status, "lost", "old server knows it lost the lock")
	equal(store.peek().profile.coins, 0, "data of the new server stays")
	equal(Session.close(c), false, "nor on leave")
	equal(store.peek().lock.owner, "D", "lock of the new server stays")
end

do -- own lock, deleted record
	local store = flaky()
	Session.load(session(store, "A"))
	waits = {}
	check(Session.load(session(store, "A")) and #waits == 0, "own lock does not block")
	local other = flaky()
	local a = session(other, "A")
	Session.load(a)
	a.options.store = flaky() -- the record is gone, as after a deletion request
	equal(Session.save(a), false, "a deleted record is not brought back")
end

do -- lock never released: gives up
	local store = flaky()
	local a = session(store, "A")
	Session.load(a)
	onWait = function()
		Session.save(a) -- A stays alive and refreshes its lock
	end
	local calls = 0
	local b = session(store, "B")
	local update = store.update
	b.options.store = {
		update = function(key: string, transform: any): any
			calls += 1
			return update(key, transform)
		end,
	}
	equal(Session.load(b), false, "gives up on a live lock")
	equal(calls, 35, "after LockAttempts tries")
	onWait = nil
end

do -- store errors
	local store = flaky()
	local seed = session(store, "A")
	Session.load(seed)
	seed.profile.coins = 500
	Session.close(seed)

	waits = {}
	store.failures = 3
	local a = session(store, "A")
	check(Session.load(a) and a.profile.coins == 500, "load survives three errors")
	check(same(waits, { 1, 2, 4 }), "with growing pauses")
	Session.close(a)

	store.failures, store.calls = 99, 0
	local b = session(store, "B")
	equal(Session.load(b), false, "load gives up")
	equal(store.calls, 5, "after RetryAttempts calls")
	store.failures = 0
	Session.markDirty(b)
	check(not Session.save(b) and not Session.close(b), "a failed load never saves")
	check(not Session.shouldSave(b), "and asks for no autosave")
	equal(store.calls, 5, "no further store call")
	equal(store.peek().profile.coins, 500, "stored coins are safe")

	local c = session(store, "C")
	Session.load(c)
	c.profile.coins = 600
	Session.markDirty(c)
	store.failures, store.calls = 99, 0
	equal(Session.save(c), false, "save gives up")
	equal(store.calls, 5, "save tries RetryAttempts times")
	check(Session.isDirty(c) and c.status == "ready", "changes wait for the next save")
	clock += 100
	c.retryAt = clock + 1
	equal(Session.shouldSave(c), false, "pause after a failed save")
	clock += 1
	equal(Session.shouldSave(c), true, "then again")
	store.failures = 0
	check(Session.save(c) and store.peek().profile.coins == 600, "next save works")
	store.failures = 99
	equal(Session.close(c), false, "failed close")
	equal(c.status, "ready", "can be tried again")

	-- The write arrived but the answer got lost.
	local late = flaky()
	late.failures, late.commitThenFail = 1, true
	equal(Session.load(session(late, "A")), true, "load after a lost answer")
end

do -- autosave timing
	local store = flaky()
	local a = session(store, "A")
	Session.load(a)
	clock += 60
	equal(Session.shouldSave(a), false, "no changes: nothing at 60 s")
	clock += 30
	equal(Session.shouldSave(a), true, "no changes: lock refresh at 90 s")
	Session.save(a)
	equal(store.peek().lock.at, clock, "refreshed")
	Session.markDirty(a)
	clock += 59
	equal(Session.shouldSave(a), false, "changes: not yet at 59 s")
	clock += 1
	equal(Session.shouldSave(a), true, "changes: at 60 s")
	-- A change that comes in after the write stays dirty.
	local update = store.update
	store.update = function(key: string, transform: any): any
		local value = update(key, transform)
		a.profile.coins = 5
		Session.markDirty(a)
		return value
	end
	Session.save(a)
	equal(Session.isDirty(a), true, "a change during the save is not forgotten")
	check(LIMITS.LockExpiry > LIMITS.LockRefresh + 40, "test limits")
	local data = Config.Data
	check(data.LockAttempts * data.LockRetryDelay > data.LockExpiry, "Config: waiting outlives a dead lock")
	check(data.LockExpiry > data.LockRefresh + data.FailedSaveDelay + 15, "Config: one failed save does not lose the lock")
	for key, value in LIMITS :: any do
		check(data[key] == value, "Config.Data." .. key .. " as tested")
	end
end

-- 3. Levels
do
	local curve = Levels.Curve
	equal((LevelMath.at(curve, 0)), 1, "level 1")
	equal((LevelMath.at(curve, 59)), 1, "just below level 2")
	local level, gathered, need = LevelMath.at(curve, 60)
	check(level == 2 and gathered == 0 and need == 210, "level 2 at 60 xp")
	equal((LevelMath.at(curve, 120)), 2, "one average round is enough for level 2")
	equal(LevelMath.total(curve, 10), 5940, "level 10 total")
	equal((LevelMath.at(curve, 5939)), 9, "just below level 10")
	equal((LevelMath.at(curve, 5940)), 10, "level 10")
	equal(LevelMath.total(curve, 50), 179340, "cap total")
	equal((LevelMath.at(curve, 179339)), 49, "just below the cap")
	level, gathered, need = LevelMath.at(curve, 1e12)
	check(level == 50 and gathered == 0 and need == 0, "the cap holds")
	equal((LevelMath.at(curve, 0 / 0)), 1, "NaN xp")
	equal(#Levels.Titles, 6, "six titles")
	local stats = Schema.default().stats
	for _, title in Levels.Titles do
		check(title.stat == "stamps" or stats[title.stat] ~= nil, title.id .. " uses a real stat")
	end
end

-- 4. Attendance
do
	local size = #AttendanceDefs.Rewards
	equal(size, 7, "seven stamps")
	local stamps = { day = 0, lastDay = 0 }
	equal(AttendanceMath.claim(stamps, 20000, size), 1, "first stamp")
	equal(AttendanceMath.claim(stamps, 20000, size), nil, "same day again")
	equal(AttendanceMath.claim(stamps, 20001, size), 2, "next day")
	equal(AttendanceMath.claim(stamps, 20006, size), 3, "missed days do not reset")
	for day = 20007, 20010 do
		AttendanceMath.claim(stamps, day, size)
	end
	equal(stamps.day, 7, "full card")
	equal(AttendanceMath.shown(stamps, 20010, size), 7, "shown full on that day")
	equal(AttendanceMath.shown(stamps, 20011, size), 0, "shown empty the day after")
	equal(AttendanceMath.claim(stamps, 20011, size), 1, "the cycle restarts")
	equal(AttendanceMath.claimable({ day = 1, lastDay = 101 }, 100), false, "clock drift of a day blocks")
	equal(AttendanceMath.claimable({ day = 1, lastDay = 900 }, 100), true, "a nonsense date does not")
	equal(AttendanceMath.day(86400 * 5 + 86399), 5, "day number")
	equal(AttendanceMath.secondsLeft(86400 * 5 + 86399), 1, "a second to midnight")
	equal(AttendanceMath.week(4), AttendanceMath.week(3) + 1, "weeks start on Monday 1970-01-05")
	equal(AttendanceMath.week(10), AttendanceMath.week(4), "and last until Sunday")

	local low, high = 0, 0
	for stamp = 1, size do
		low += AttendanceMath.reward(AttendanceDefs, stamp, 1, 1)
		high += AttendanceMath.reward(AttendanceDefs, stamp, 50, 1)
	end
	equal(low, 900, "week at level 1")
	equal(high, 1800, "week at the cap")
	equal(AttendanceMath.reward(AttendanceDefs, 7, 99, 1), 480, "factor stays capped")
	equal(AttendanceMath.reward(AttendanceDefs, 1, 1, 1.5), 90, "bonus source")
end

-- Part 2: the services -----------------------------------------------------

local warnings: { string } = {}

-- One fake server. `shared` holds what outlives it: the stored records and the clock.
local function boot(shared: any): any
	local server: any = { economy = {}, sent = {}, close = {} }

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

	local remotes: { [string]: any } = {}
	local Net = {}
	function Net.get(name: string): any
		if not remotes[name] then
			remotes[name] = {
				OnServerEvent = event(),
				FireClient = function(_, player: any, ...: any)
					table.insert(server.sent, { name = name, player = player, args = { ... } })
				end,
			}
		end
		return remotes[name]
	end
	server.Net = Net

	local list: { any } = {}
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
	function server.join(id: number): any
		local attributes = {}
		local player = { UserId = id, Parent = Players }
		function player:SetAttribute(name: string, value: any)
			attributes[name] = value
		end
		function player:GetAttribute(name: string): any
			return attributes[name]
		end
		table.insert(list, player)
		Players.PlayerAdded:Fire(player)
		return player
	end
	function server.leave(player: any)
		Players.PlayerRemoving:Fire(player)
		table.remove(list, assert(table.find(list, player)))
		player.Parent = nil :: any
	end

	local RoundEnded = event()
	server.RoundEnded = RoundEnded
	local fakes: { [string]: any } = {
		["ReplicatedStorage/Shared/Net"] = Net,
		["ServerScriptService/Server/Services/Round"] = { Ended = RoundEnded },
		["ServerScriptService/Server/Services/Purchase"] = {
			owns = function(_: any, key: string): boolean
				return key == "vip"
			end,
		},
		["ReplicatedStorage/Shared/Defs/Products"] = {
			{ key = "vip", kind = "pass" }, { key = "double", kind = "pass" }, { key = "pack", kind = "product" },
		},
	}
	local services: { [string]: any } = {
		Players = Players,
		RunService = {
			IsStudio = function(): boolean
				return shared.studio
			end,
		},
		HttpService = {},
		AnalyticsService = {
			LogEconomyEvent = function(_, _player: any, flow: any, _: any, amount: number, balance: number, kind: string, sku: string)
				if shared.noAnalytics then
					error("analytics is off")
				end
				table.insert(server.economy, { flow = flow, amount = amount, balance = balance, kind = kind, sku = sku })
			end,
		},
		DataStoreService = {
			GetDataStore = function(_, name: string): any
				shared.storeName = name
				return {
					GetAsync = function()
						if shared.down then
							error("403: API access is off")
						end
					end,
					UpdateAsync = function(_, key: string, transform: any): any
						shared.updates += 1
						task.wait(shared.latency)
						if shared.down then
							error("store is down")
						end
						return shared.memory.update(key, transform)
					end,
				}
			end,
		},
	}
	-- Enum.A.B.Name is "B".
	local Enum = setmetatable({}, {
		__index = function(_, _name: string)
			return setmetatable({}, {
				__index = function(_, item: string)
					return { Name = item }
				end,
			})
		end,
	})

	local loaded: { [string]: any } = {}
	local nodes: { [string]: any } = {}
	local requirePath: (string) -> any
	local function node(path: string): any
		if nodes[path] then
			return nodes[path]
		end
		local self: any = { path = path }
		function self:FindFirstChild(name: string): any
			return node(path .. "/" .. name)
		end
		setmetatable(self, {
			__index = function(_, name: string): any
				return node(if name == "Parent" then assert(string.match(path, "^(.*)/[^/]+$")) else path .. "/" .. name)
			end,
		})
		nodes[path] = self
		return self
	end
	local gameFake = {
		JobId = shared.jobId,
		GetService = function(_, name: string): any
			return services[name] or node(name)
		end,
		BindToClose = function(_, handler: any)
			table.insert(server.close, handler)
		end,
	}
	function requirePath(path: string): any
		if fakes[path] then
			return fakes[path]
		end
		if loaded[path] == nil then
			local chunk: any = luau.load(fs.readFile("src/" .. path .. ".luau"), {
				debugName = path,
				injectGlobals = false,
				environment = {
					script = node(path), game = gameFake, Enum = Enum, task = task,
					require = function(target: any): any
						return requirePath(target.path)
					end,
					warn = function(message: string)
						table.insert(warnings, message)
					end,
					os = {
						time = function(): number
							return shared.now
						end,
						clock = os.clock,
					},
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

	-- Same waits in the same order, just faster.
	local data = requirePath("ReplicatedStorage/Shared/Config").Data
	data.LockRetryDelay, data.RetryDelay, data.RetryMaxDelay = 0.05, 0.02, 0.05
	data.ReloadDelay, data.SaveTick = 0.3, 0.1
	local order = {}
	for _, name in { "Data", "Reward", "Progress", "Attendance" } do
		server[name] = requirePath("ServerScriptService/Server/Services/" .. name)
		table.insert(order, server[name])
	end
	for _, service in order do
		service.init()
	end
	for _, service in order do
		task.spawn(service.start)
	end
	return server
end

local function world(): any
	return {
		studio = false, down = false, noAnalytics = false, latency = 0.03, updates = 0, storeName = "",
		now = 86400 * 20000 + 3600, jobId = "job-1", memory = Session.memoryStore(),
	}
end
local function stored(shared: any, id: number): any
	local seen
	shared.memory.update("User_" .. id, function(raw: any): any
		seen = raw
		return nil
	end)
	return seen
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
local function ready(player: any): boolean
	return untilTrue(function()
		return player:GetAttribute("WT_DataReady")
	end)
end
local function last(server: any, name: string): any
	for i = #server.sent, 1, -1 do
		if server.sent[i].name == name then
			return server.sent[i].args
		end
	end
	return nil
end

do -- coins, xp, spending
	local shared = world()
	local s = boot(shared)
	local p = s.join(1)
	s.Reward.resetRound(p)
	equal(p:GetAttribute("WT_DataReady"), false, "not ready while loading")
	equal(s.Data.get(p), nil, "no profile while loading")
	equal(s.Data.update(p, function() end), false, "no update while loading")
	equal(s.Reward.spend(p, 1, "x"), false, "no spending while loading")
	equal((s.Reward.floor(p, 1, false)), 12, "a floor before the load")
	equal(p:GetAttribute("WT_Coins"), 12, "its coins show at once")
	s.RoundEnded:Fire({ { userId = 1, floor = 1, place = 0, ghost = true } })
	check(ready(p), "load finishes")
	equal(shared.storeName, "Profiles", "live store name")
	equal(p:GetAttribute("WT_DataMode"), "store", "store mode")
	equal(s.Data.get(p).coins, 12, "early coins are in the profile")
	equal(s.Data.get(p).xp, 12, "early xp too")
	equal(s.Data.get(p).stats.rounds, 1, "early round too")
	equal(#s.economy, 1, "early coins are logged once")

	s.Reward.addMultiplierSource("double", function(): number
		return 2
	end)
	local sum, bonus = s.Reward.finish(p, 1)
	check(sum == 300 and bonus == 150, "finish and place are doubled")
	equal(s.Data.get(p).xp, 162, "xp takes the base only")
	equal(p:GetAttribute("WT_RoundCoins"), 312, "round coins")
	equal(p:GetAttribute("WT_RoundBonus"), 150, "round bonus")
	sum, bonus = s.Reward.grant(p, 100, "attendance")
	check(sum == 100 and bonus == 0, "attendance is not doubled")
	s.Reward.grant(p, 1000, "purchase", "pack")
	s.Reward.grant(p, 10, "debug")
	equal(s.Data.get(p).xp, 162, "no xp from other coins")
	equal(p:GetAttribute("WT_RoundCoins"), 312, "nor round coins")
	equal(p:GetAttribute("WT_Coins"), 1422, "all coins")
	check(p:GetAttribute("WT_Level") == 2 and p:GetAttribute("WT_Xp") == 102 and p:GetAttribute("WT_XpNext") == 210, "level attributes")
	check(not pcall(s.Reward.grant, p, 5, "gift"), "unknown reason errors")
	local event = s.economy[#s.economy - 1]
	check(event.flow.Name == "Source" and event.kind == "IAP" and event.sku == "pack" and event.balance == 1412, "purchase event")

	local before, events = s.Data.debug.snapshot(p), #s.economy
	for _, amount in { 1423, 0, -5, 1.5, 0 / 0, math.huge, "5" } :: { any } do
		equal(s.Reward.spend(p, amount, "soda"), false, `spend {amount} fails`)
	end
	check(same(s.Data.debug.snapshot(p), before) and #s.economy == events, "failed spending changes nothing")
	equal(s.Reward.spend(p, 1422, "soda"), true, "spend everything")
	equal(p:GetAttribute("WT_Coins"), 0, "coins are gone")
	event = s.economy[#s.economy]
	check(event.flow.Name == "Sink" and event.amount == 1422 and event.balance == 0 and event.kind == "Shop" and event.sku == "soda", "sink event")

	equal(s.Data.update(p, function(profile: any)
		profile.coins = 777
		profile.owned.soda = true
		error("shop broke")
	end), false, "a failing update reports it")
	check(s.Data.get(p).coins == 0 and not s.Data.get(p).owned.soda, "and leaves nothing behind")
	shared.noAnalytics = true
	local count = #warnings
	s.Reward.grant(p, 1, "debug")
	s.Reward.grant(p, 1, "debug")
	check(s.Data.get(p).coins == 2 and #warnings == count + 1, "analytics errors warn once and cost nothing")

	-- ProfileSync
	task.wait(0.4)
	local sync = last(s, "ProfileSync")[1]
	check(sync.passes.vip and not sync.passes.double and not sync.passes.pack, "passes in the sync")
	check(sync.attendance.claimable and sync.attendance.nextIn == 0 and sync.attendance.day == 0, "attendance in the sync")
	local sends = #s.sent
	for _ = 1, 20 do
		s.Reward.grant(p, 1, "debug")
	end
	task.wait(0.4)
	equal(#s.sent - sends, 1, "twenty changes make one sync")

	-- Settings remote
	local remote = s.Net.get("Settings").OnServerEvent
	remote:Fire(p, "sound", 5)
	remote:Fire(p, "music", "loud")
	remote:Fire(p, "coins", 1)
	remote:Fire(p, nil, nil)
	equal(s.Data.get(p).settings.sound, 1, "setting is clamped and stored")
	equal(s.Data.get(p).settings.music, 0.5, "bad setting is ignored")
	for i = 1, 100 do
		remote:Fire(p, "music", i / 100)
	end
	check(s.Data.get(p).settings.music < 0.3, "settings are rate limited")
end

do -- titles, stats, week, attendance, rejoin
	local shared = world()
	local s = boot(shared)
	local p = s.join(1)
	ready(p)
	equal(({ s.Progress.equipTitle(p, "first_finish") })[2], "notOwned", "title not earned")
	equal(({ s.Progress.equipTitle(p, 5) })[2], "unknown", "title of the wrong type")
	local rows = { { userId = 1, floor = 8, place = 1, ghost = false } }
	p:SetAttribute("WT_Hits", 3)
	s.RoundEnded:Fire(rows)
	local stats = s.Data.get(p).stats
	check(stats.rounds == 1 and stats.floors == 8 and stats.finishes == 1 and stats.hits == 3, "round stats")
	equal(stats.wins, 0, "first place alone is no win")
	equal(stats.cleanFinishes, 0, "three hits are not clean")
	check(s.Data.get(p).titles.first_finish and not s.Data.get(p).titles.clean_finish, "first title")
	check(s.Progress.equipTitle(p, "first_finish") and p:GetAttribute("WT_Title") == "first_finish", "equip title")
	table.insert(rows, { userId = -1000001, floor = 3, place = 0, ghost = true })
	p:SetAttribute("WT_Hits", 0)
	for _ = 1, 9 do
		s.RoundEnded:Fire(rows)
	end
	stats = s.Data.get(p).stats
	check(stats.wins == 9 and stats.cleanFinishes == 9 and stats.finishes == 10, "wins against another")
	local titles = s.Data.get(p).titles
	check(titles.finish_10 and titles.clean_finish and titles.wins_5 and not titles.floors_100, "titles by condition")
	equal(s.Progress.award(p, "finish_10"), false, "no title twice")
	equal(s.Progress.award(p, "nope"), false, "no unknown title")
	equal(s.Data.get(p).weekly.floors, 80, "weekly floors")

	-- 1970-01-01 + 20000 days is a Friday: +2 is Sunday, +3 is Monday.
	s.Attendance.debug.setDayOffset(2)
	s.RoundEnded:Fire({ { userId = 1, floor = 1, place = 0, ghost = true } })
	equal(s.Data.get(p).weekly.floors, 81, "same week on Sunday")
	s.Attendance.debug.setDayOffset(3)
	s.RoundEnded:Fire({ { userId = 1, floor = 2, place = 0, ghost = true } })
	equal(s.Data.get(p).weekly.floors, 2, "Monday starts at 0")
	equal(s.Data.get(p).stats.floors, 83, "lifetime floors go on")
	s.Attendance.debug.setDayOffset(0)

	local remote = s.Net.get("Attendance").OnServerEvent
	remote:Fire(p)
	check(same(last(s, "AttendanceResult"), { true, 1, 60, "ok" }), "first stamp pays 60")
	local count = #s.sent
	remote:Fire(p)
	equal(#s.sent, count, "too fast: no answer")
	equal(({ s.Attendance.debug.claim(p) })[4], "already", "same day again")
	s.Attendance.addBonusSource("vip", function(): number
		return 1.5
	end)
	s.Reward.addMultiplierSource("double", function(): number
		return 2
	end)
	s.Attendance.debug.setDayOffset(1)
	equal(({ s.Attendance.debug.claim(p) })[3], 120, "day 2 with VIP, without the coin multiplier")
	for day = 5, 9 do
		s.Attendance.debug.setDayOffset(day)
		s.Attendance.debug.claim(p)
	end
	equal(s.Data.get(p).attendance.day, 7, "card full despite the gap")
	check(s.Data.get(p).titles.stamps_7, "attendance title")
	task.wait(0.4)
	local view = last(s, "ProfileSync")[1].attendance
	check(view.day == 7 and not view.claimable and view.nextIn == 82800, "sync after the last stamp")
	s.Attendance.debug.setDayOffset(10)
	equal(({ s.Attendance.debug.claim(p) })[2], 1, "new card")

	s.Data.debug.reload(p)
	equal(s.Data.get(p).weekly.floors, 0, "a load in a new week clears the weekly count")
	local before = s.Data.debug.snapshot(p)
	equal(s.Data.debug.reload(p), true, "reload")
	check(same(s.Data.debug.snapshot(p), before), "reload keeps everything")
	equal(p:GetAttribute("WT_DataReady"), true, "ready again")

	-- Leave and come back to the same server at once.
	s.Reward.grant(p, 5, "debug")
	s.leave(p)
	local back = s.join(1)
	check(ready(back) and s.Data.get(back).coins == before.coins + 5, "fast rejoin waits for the final save")
	s.leave(back)
	check(untilTrue(function()
		return stored(shared, 1).lock == nil
	end), "leaving gives the lock back")
end

do -- leaving while loading, shutdown, another server
	local shared = world()
	local s = boot(shared)
	shared.latency = 0.3
	local p = s.join(1)
	task.wait(0.2) -- the load call is under way
	s.Reward.grant(p, 40, "floor")
	s.leave(p)
	check(untilTrue(function()
		local record = stored(shared, 1)
		return record and record.lock == nil and record.profile.coins == 40
	end), "coins of a player who left during the load are saved")

	shared.latency = 0.03
	local a, b = s.join(1), s.join(2)
	ready(a)
	ready(b)
	s.Reward.grant(a, 7, "debug")
	s.Reward.grant(b, 9, "debug")
	shared.jobId = "job-2"
	local other = boot(shared)
	local moved = other.join(1)
	task.wait(0.3)
	equal(moved:GetAttribute("WT_DataReady"), false, "the other server waits for the lock")
	s.close[1]()
	check(stored(shared, 1).profile.coins == 47 and stored(shared, 2).profile.coins == 9, "shutdown saves everybody")
	equal(stored(shared, 2).lock, nil, "and frees the locks")
	check(ready(moved) and other.Data.get(moved).coins == 47, "then the other server loads")
end

do -- store down, autosave
	local shared = world()
	shared.down = true
	local s = boot(shared)
	local p = s.join(1)
	s.Reward.grant(p, 30, "floor")
	task.wait(0.35)
	check(s.Data.get(p) == nil and p:GetAttribute("WT_DataReady") == false, "no profile while the store is down")
	equal(stored(shared, 1), nil, "nothing written")
	equal(({ s.Attendance.debug.claim(p) })[4], "notReady", "no stamp without a profile")
	shared.down = false
	check(ready(p) and s.Data.get(p).coins == 30, "a later try loads and pays")
	task.wait(0.3)
	equal(stored(shared, 1).profile.coins, 0, "no autosave yet")
	shared.now += 61
	check(untilTrue(function()
		return stored(shared, 1).profile.coins == 30
	end), "autosave after a minute")
	shared.now += 91
	check(untilTrue(function()
		return stored(shared, 1).lock.at == shared.now
	end), "lock refresh without changes")
	s.Reward.grant(p, 5, "debug")
	check(s.Data.flush(p) and stored(shared, 1).profile.coins == 35, "flush writes at once")
end

do -- Studio
	local shared = world()
	shared.studio, shared.down = true, true
	local count = #warnings
	local s = boot(shared)
	local p = s.join(-1)
	check(ready(p), "memory mode loads")
	equal(p:GetAttribute("WT_DataMode"), "memory", "memory mode is marked")
	equal(#warnings, count + 1, "one warning")
	equal(shared.updates, 0, "no store writes")
	s.Reward.grant(p, 250, "debug")
	check(s.Data.debug.reload(p) and s.Data.get(p).coins == 250, "reload keeps values in memory mode")

	local online = world()
	online.studio = true
	local t = boot(online)
	check(ready(t.join(-1)) and online.storeName == "Profiles_Studio", "Studio with API access has its own store")
end

do -- data saved by a newer build is neither loaded nor overwritten
	local store = flaky()
	local a = session(store, "A")
	Session.load(a)
	a.profile.coins = 70
	Session.markDirty(a)
	Session.close(a)
	local version = Schema.VERSION + 1
	store.update("User_1", function(raw: any): any
		raw.profile.version = version
		raw.profile.future = "kept"
		return raw
	end)
	local calls = store.calls
	local b = session(store, "B")
	equal(Session.load(b), false, "newer data does not load")
	equal(b.status, "failed", "the session failed")
	equal(b.reason, "saved by a newer version", "and says why")
	equal(store.calls, calls + 1, "without trying again")
	equal(Session.save(b), false, "nothing is written")
	local seen = store.peek()
	check(
		seen.profile.version == version and seen.profile.future == "kept" and seen.profile.coins == 70 and seen.lock == nil,
		"the newer data is untouched"
	)
	equal(Schema.isNewer({ version = Schema.VERSION }), false, "the own version is not newer")
	equal(Schema.isNewer(nil), false, "no data is not newer")
	equal(Schema.isNewer({ version = "9" }), false, "a damaged version is not newer")
end

print(`test_data: {passed}/{total} passed`)
process.exit(if passed == total then 0 else 1)
