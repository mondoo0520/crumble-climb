--!strict
-- Tests for the pure round logic. Run from the project folder: lune run tools/test_round.luau

local process = require("@lune/process")
local harness = require("./harness")

local Vector3 = harness.Vector3
local Config = harness.load("ReplicatedStorage/Shared/Config")
local RewardMath = harness.load("ServerScriptService/Server/Round/RewardMath")
local Schedule = harness.load("ServerScriptService/Server/Round/Schedule")
local State = harness.load("ServerScriptService/Server/Round/State")

-- Fixed numbers, so tuning Config does not break the tests.
local config = {
	Tower = { Origin = Vector3.new(0, 0.5, 0), Floors = 8, FloorHeight = 40, FloorSize = 48, DoorMargin = 6 },
	Round = {
		Intermission = 20, Ending = 6, MinPlayers = 1,
		FirstCollapse = 70, CollapseInterval = 38, CollapseWarn = 10,
		FinishSpeedup = 0.9, MinInterval = 22, CollapseEnabled = true,
		FallMargin = 8, FallCheckInterval = 0.2,
	},
	Reward = { FloorBase = 10, FloorStep = 2, Finish = 100, Place = { 50, 30, 20 }, GhostFactor = 0.5 },
	AntiCheat = { MinFloorSeconds = 3 },
}

local passed, total = 0, 0
local function check(ok: boolean, name: string)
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

-- Takes the queued commands and counts them by kind.
local function drain(s: any): ({ any }, { [string]: number })
	local list = s.commands
	s.commands = {}
	local counts = {}
	for _, command in list do
		counts[command.kind] = (counts[command.kind] or 0) + 1
	end
	return list, counts
end
local function find(list: { any }, kind: string, id: number?): any
	for _, command in list do
		if command.kind == kind and (id == nil or command.id == id) then
			return command
		end
	end
	return nil
end
local function active(ids: { number }, custom: any?): any
	local s = State.new(custom or config, 0)
	for _, id in ids do
		State.join(s, id, "p" .. id, 0)
	end
	s.ready = true
	State.tick(s, 20)
	drain(s)
	return s
end
local PLAZA = Vector3.new(-18, 3.5, -52)
local function on(floor: number): any
	return Vector3.new(0, 0.5 + (floor - 1) * 40 + 3, 0)
end
local function walkIn(s: any, id: number, now: number)
	State.observe(s, id, now, on(1), true, false, false)
end
-- Clears every floor and touches the summit. Returns the time of the finish.
local function climb(s: any, id: number, now: number): number
	walkIn(s, id, now)
	local anti = s.config.AntiCheat
	while s.records[id].current <= 8 do
		local need = anti.MinFloorSeconds
		if type(need) == "table" then
			need = need[s.config.Tower.TierByFloor[s.records[id].current]]
		end
		now += math.max(3, need)
		State.touchGoal(s, id, s.records[id].current, now)
	end
	now += anti.MinSummitSeconds or 0
	State.touchSummit(s, id, now)
	return now
end

-- 1. Schedule without speed-up
do
	local s = Schedule.new(config.Round, 8, 100)
	equal(Schedule.endsAt(s), 100 + 70 + 38 * 7, "planned end is 336 s")
	equal((Schedule.step(s, 159.9)), nil, "no event before the warning")
	local event, floor = Schedule.step(s, 160)
	check(event == "warn" and floor == 1, "warning 10 s ahead")
	equal(Schedule.warnFloor(s), 1, "warn floor")
	equal((Schedule.step(s, 169.9)), nil, "warned once")
	event, floor = Schedule.step(s, 170)
	check(event == "collapse" and floor == 1, "floor 1 falls at 70 s")
	equal(Schedule.warnFloor(s), 0, "warn floor resets")
	equal(Schedule.nextCollapseAt(s), 208, "next one 38 s later")
	for n = 2, 8 do
		local at = 170 + 38 * (n - 1)
		event, floor = Schedule.step(s, at - 10)
		check(event == "warn" and floor == n, `floor {n} warns`)
		event, floor = Schedule.step(s, at)
		check(event == "collapse" and floor == n, `floor {n} falls`)
	end
	check(Schedule.done(s), "schedule ends after floor 8")
	equal(Schedule.nextCollapseAt(s), 0, "nothing left")
	equal((Schedule.step(s, 9999)), nil, "no event after the end")
	equal(Schedule.force(s, 9999), nil, "nothing left to force")
end

-- 2. Speed-up and its floor
do
	local s = Schedule.new(config.Round, 8, 0)
	Schedule.speedup(s, 30)
	equal(s.interval, 34.2, "one finisher")
	equal(s.nextAt, 70, "first collapse does not move")
	Schedule.force(s, 70)
	equal(s.nextAt, 104.2, "shorter gap is used")
	Schedule.speedup(s, 75)
	equal(s.nextAt, 70 + 30.78, "running gap shrinks")
	Schedule.step(s, 95)
	Schedule.speedup(s, 96)
	equal(s.nextAt, 70 + 30.78, "warned floor keeps its time")
	for _ = 1, 10 do
		Schedule.speedup(s, 96)
	end
	equal(s.interval, 22, "gap never below 22 s")
	local late = Schedule.new(config.Round, 8, 0)
	Schedule.force(late, 70)
	for _ = 1, 10 do
		Schedule.speedup(late, 90)
	end
	equal(late.nextAt, 100, "a full warning is always left")
end

-- 3. Pause
do
	local s = Schedule.new(config.Round, 8, 0)
	Schedule.setEnabled(s, false, 20)
	equal((Schedule.step(s, 500)), nil, "no collapse while off")
	equal(Schedule.nextCollapseAt(s), 0, "no time shown while off")
	Schedule.setEnabled(s, true, 500)
	equal(s.nextAt, 550, "continues with the time that was left")
end

-- 4. Reward math
do
	local reward = config.Reward
	local sum, ghostSum = 0, 0
	for n = 1, 8 do
		sum += RewardMath.floor(reward, n, false)
		ghostSum += RewardMath.floor(reward, n, true)
	end
	equal(RewardMath.floor(reward, 1, false), 12, "floor 1 coins")
	equal(sum, 152, "all floors")
	equal(ghostSum, 76, "ghosts get half")
	equal(RewardMath.place(reward, 1), 50, "1st")
	equal(RewardMath.place(reward, 2), 30, "2nd")
	equal(RewardMath.place(reward, 3), 20, "3rd")
	equal(RewardMath.place(reward, 4), 0, "4th")
	equal(RewardMath.place(reward, 0), 0, "ghost place")
	local coins, bonus = RewardMath.apply(12, 1)
	check(coins == 12 and bonus == 0, "no multiplier")
	coins, bonus = RewardMath.apply(12, 2)
	check(coins == 24 and bonus == 12, "double")
	coins, bonus = RewardMath.apply(15, 1.5)
	check(coins == 23 and bonus == 8, "rounded")
	coins, bonus = RewardMath.apply(12, 0 / 0)
	check(coins == 12 and bonus == 0, "bad multiplier")
	coins, bonus = RewardMath.apply(-5, 2)
	check(coins == 0 and bonus == 0, "negative base")
	equal((RewardMath.apply(0 / 0, 1)), 0, "NaN base")
end

-- 5. Phases
do
	local s = State.new(config, 0)
	s.ready = true
	State.tick(s, 20)
	equal(s.phase, "Intermission", "waits for players")
	equal(s.phaseEndsAt, 40, "waiting restarts the countdown")
	State.join(s, 1, "a", 25)
	s.ready = false
	State.tick(s, 40)
	equal(s.phase, "Intermission", "waits for the tower")
	s.ready = true
	State.tick(s, 41)
	equal(s.phase, "Active", "starts")
	equal(s.phaseEndsAt, 41 + 336, "end time is the last collapse")
	check(State.force(s, "Ending", 50), "force ending")
	equal(s.phase, "Ending", "ending")
	State.tick(s, 55.9)
	equal(s.phase, "Ending", "ending lasts 6 s")
	State.tick(s, 56)
	equal(s.phase, "Intermission", "next round")
	equal(s.roundId, 2, "round id grows")
	check(not s.ready, "needs a new tower")
	State.force(s, "Active", 57)
	State.tick(s, 57)
	equal(s.phase, "Intermission", "forced start still waits for the tower")
	s.ready = true
	State.tick(s, 58)
	equal(s.phase, "Active", "forced start")
	check(not State.force(s, "nonsense", 58), "unknown phase")
end

-- 6. Clearing floors
do
	local s = active({ 1 })
	local r = s.records[1]
	State.observe(s, 1, 21, PLAZA, false, false, false)
	check(not r.entered, "the plaza is not the tower")
	walkIn(s, 1, 22)
	equal(find(drain(s), "move", 1).floor, 1, "the door leads to the start pad")
	check(r.entered, "and counts as inside")
	local door = active({ 1, 2, 3 })
	State.observe(door, 1, 21, Vector3.new(-18, 3.5, -30.6), false, false, false)
	check(not door.records[1].entered and #door.commands == 0, "in front of the door is still outside")
	State.observe(door, 1, 21.1, Vector3.new(-18, 3.5, -29.9), false, false, false)
	equal(find(drain(door), "move", 1).floor, 1, "the margin in front of the plate is the door")
	State.observe(door, 2, 21, Vector3.new(-18, 60, -29), false, false, false)
	State.observe(door, 3, 21, Vector3.new(-18, -20, -29), false, false, false)
	check(not door.records[2].entered and not door.records[3].entered, "far above or below the door is outside")
	State.observe(s, 1, 24.9, on(1), true, true, false)
	equal(r.current, 1, "too fast")
	State.observe(s, 1, 25, on(1), true, true, false)
	equal(r.current, 2, "cleared after 3 s")
	equal(r.floor, 1, "one floor counted")
	State.observe(s, 1, 25.1, on(1), true, true, false)
	equal(r.current, 2, "one floor per clear")
	local list = drain(s)
	local command = find(list, "clear", 1)
	check(command and command.floor == 1 and not command.ghost, "clear command")
	check(not State.touchGoal(s, 1, 5, 60), "cannot skip floors")
	check(not State.touchSummit(s, 1, 60), "summit needs all floors")
	s.fast = true
	for n = 2, 8 do
		check(State.touchGoal(s, 1, n, 60), `fast mode clears floor {n}`)
	end
	check(not State.touchGoal(s, 1, 9, 60), "there is no floor 9 goal")
	equal(r.current, 9, "only the summit left")
	local jumper = active({ 1 })
	State.observe(jumper, 1, 90, on(1), true, true, false)
	State.observe(jumper, 1, 90.1, on(1), true, true, false)
	equal(jumper.records[1].current, 1, "time counts from entering, not from the round start")
end

-- 7. Falls and bad positions
do
	local s = active({ 1 })
	walkIn(s, 1, 21)
	State.touchGoal(s, 1, 1, 25)
	drain(s)
	State.observe(s, 1, 26, Vector3.new(0, 40.5 - 7, 0), true, false, false)
	equal(#s.commands, 0, "7 below the plate is no fall")
	State.observe(s, 1, 27, Vector3.new(0, 40.5 - 8.5, 0), true, false, false)
	local move = find(drain(s), "move", 1)
	check(move and move.floor == 2, "a fall goes back to the floor start")
	State.observe(s, 1, 27.2, PLAZA, false, false, false)
	equal(#s.commands, 0, "old positions after a move are ignored")
	State.observe(s, 1, 28, Vector3.new(0 / 0, 0, 0), false, false, false)
	State.observe(s, 1, 28, Vector3.new(0, -1e9, 0), false, false, false)
	equal(#s.commands, 0, "NaN and far positions are ignored")
	State.respawned(s, 1, 30)
	move = find(drain(s), "move", 1)
	check(move and move.floor == 2, "a reset goes back to the floor start")
end

-- 8. Collapse, ghosts, plaza, late entry
do
	local s = active({ 1, 2, 3 }) -- 1 stays on floor 1, 2 is on floor 2, 3 never leaves the plaza
	walkIn(s, 1, 21)
	walkIn(s, 2, 21)
	State.touchGoal(s, 2, 1, 25)
	drain(s)
	State.tick(s, 80)
	local list, counts = drain(s)
	equal(find(list, "warn").floor, 1, "floor 1 warns")
	State.tick(s, 90)
	list, counts = drain(s)
	equal(find(list, "collapse").floor, 1, "floor 1 falls")
	check(find(list, "ghost", 1) ~= nil, "caught player becomes a ghost")
	equal(find(list, "move", 1).floor, 2, "and goes one floor up")
	check(s.records[1].ghost and s.records[1].current == 2 and s.records[1].floor == 0, "ghost record")
	check(not s.records[2].ghost and find(list, "move", 2) == nil, "player above is safe")
	check(s.records[3].ghost and s.records[3].current == 2, "plaza player is a ghost too")
	check(find(list, "move", 3) == nil and find(list, "ghost", 3) == nil, "plaza player is left alone")
	equal(counts.move, 1, "only one move")

	State.join(s, 4, "late", 95)
	check(s.records[4].ghost and s.records[4].current == 2 and not s.records[4].entered, "late joiner is a ghost")
	State.observe(s, 4, 96, PLAZA, false, false, false)
	State.respawned(s, 4, 96)
	equal(#s.commands, 0, "late joiner stays in the plaza")
	State.observe(s, 4, 97, Vector3.new(20, 4, 20), false, false, false)
	list = drain(s)
	equal(find(list, "move", 4).floor, 2, "stepping into the footprint lifts them up")
	check(find(list, "ghost", 4) ~= nil and s.records[4].entered, "and tells them they are a ghost")
	State.touchGoal(s, 4, 2, 101)
	check(find(drain(s), "clear", 4).ghost, "ghost clear is marked")

	State.leave(s, 2)
	equal(State.collapseNow(s, 110), 2, "forced collapse")
	check(find(drain(s), "move", 2) == nil, "nobody moves a player who left")
	State.join(s, 2, "p2", 112)
	check(s.records[2].ghost and s.records[2].floor == 1, "coming back keeps the progress")
	equal(s.schedule.nextAt, 148, "forced collapse restarts the gap")
end

-- 9. Finishing
do
	local s = active({ 1, 2, 3, 4, 5 })
	walkIn(s, 5, 20)
	local now = climb(s, 1, 20)
	local list = drain(s)
	equal(find(list, "finish", 1).place, 1, "1st place")
	local speed = find(list, "speedup")
	equal(speed.interval, 34.2, "new gap in the notice")
	equal(speed.factor, 0.9, "factor in the notice")
	check(not State.touchSummit(s, 1, now), "finishing counts once")
	climb(s, 2, 20)
	climb(s, 3, 20)
	climb(s, 4, 20)
	list = drain(s)
	equal(find(list, "finish", 2).place, 2, "2nd place")
	equal(find(list, "finish", 4).place, 4, "4th place")
	equal(s.finishers, 4, "finisher count")
	State.tick(s, 50)
	equal(s.phase, "Active", "round goes on while somebody climbs")
	State.leave(s, 5)
	State.tick(s, 50.1)
	equal(s.phase, "Ending", "ends when everyone left has finished")

	local g = active({ 1 })
	walkIn(g, 1, 21)
	State.collapseNow(g, 30)
	climb(g, 1, 30)
	list = drain(g)
	equal(find(list, "finish", 1).place, 0, "ghost has no place")
	check(find(list, "speedup") == nil and g.finishers == 0, "ghost does not speed things up")
	State.tick(g, 60)
	equal(g.phase, "Ending", "a ghost on the summit can end the round")
end

-- 10. Other round ends
do
	local s = active({ 1, 2 })
	walkIn(s, 1, 21)
	State.tick(s, 60)
	equal(s.phase, "Active", "running")
	for _ = 1, 8 do
		State.collapseNow(s, 60)
	end
	local list = drain(s)
	local last = list[#list]
	check(not (last.kind == "move" and last.floor == 9), "no move to the summit after the last collapse")
	State.tick(s, 60.1)
	equal(s.phase, "Ending", "floor 8 fell")

	s = active({ 1 })
	climb(s, 1, 20)
	State.join(s, 2, "idle", 40)
	State.tick(s, 60)
	equal(s.phase, "Ending", "plaza players do not hold the round")

	local calm = table.clone(config) :: any
	calm.Round = table.clone(config.Round)
	calm.Round.CollapseEnabled = false
	s = active({ 1 }, calm)
	State.tick(s, 400)
	equal(s.phase, "Active", "no collapses, no end")
	check(find(drain(s), "collapse") == nil and State.nextCollapseAt(s) == 0, "collapses are off")
	State.tick(s, 620)
	equal(s.phase, "Ending", "safety cap")

	-- The last climber gets a moment on the summit.
	local slow = table.clone(config) :: any
	slow.Round = table.clone(config.Round)
	slow.Round.SummitStay = 7
	s = active({ 1 }, slow)
	climb(s, 1, 20)
	State.tick(s, 60)
	State.tick(s, 66.9)
	equal(s.phase, "Active", "stays on the summit for a moment")
	State.tick(s, 67)
	equal(s.phase, "Ending", "then the round ends")

	-- A player on a falling floor falls with it for a moment and is moved then.
	local drop = table.clone(config) :: any
	drop.Round = table.clone(config.Round)
	drop.Round.GhostDrop = 0.6
	s = active({ 1 }, drop)
	walkIn(s, 1, 21)
	drain(s)
	State.collapseNow(s, 30)
	local fell = drain(s)
	check(find(fell, "move") == nil and find(fell, "ghost") == nil, "falls first")
	State.observe(s, 1, 30.4, drop.Tower.Origin + Vector3.new(0, -20, 0), false, false, false)
	State.tick(s, 30.5)
	check(find(drain(s), "move") == nil, "the fall check leaves them alone")
	State.tick(s, 30.6)
	fell = drain(s)
	check(find(fell, "ghost") ~= nil and find(fell, "move").floor == 2, "then goes on one floor up as a ghost")
	State.tick(s, 31)
	check(find(drain(s), "move") == nil, "moved once")
	equal(s.records[1].strikes, 0, "the fall is no cheating")

	-- Coins for taking part: only for players who left the ground, and before the results go out.
	local fair = table.clone(config) :: any
	fair.Reward = table.clone(config.Reward)
	fair.Reward.TryHeight = 6
	s = active({ 1, 2, 3 }, fair)
	walkIn(s, 1, 21)
	walkIn(s, 2, 21)
	State.observe(s, 1, 22, fair.Tower.Origin + Vector3.new(0, 7, 0), true, false, false)
	check(s.records[1].tried and not s.records[2].tried and not s.records[3].tried, "a jump counts as climbing, standing does not")
	drain(s)
	State.force(s, "Ending", 30)
	list = drain(s)
	equal(find(list, "part").id, 1, "coins for taking part")
	check(find(list, "part", 2) == nil and find(list, "part", 3) == nil, "none for standing around")
	check(list[1].kind == "part" and list[2].kind == "phase", "they come before the results")

	s = active({ 1 })
	State.tick(s, 20 + 336) -- one long hitch
	equal(s.schedule.collapsed, 1, "a long hitch drops one floor, not all")
end

-- 11. Outside a round
do
	local s = State.new(config, 0)
	State.join(s, 1, "a", 0)
	State.observe(s, 1, 1, PLAZA, false, false, false)
	equal(#s.commands, 0, "plaza is fine in the intermission")
	State.observe(s, 1, 2, on(1), false, false, false)
	equal(find(drain(s), "move", 1).floor, 0, "the building site is cleared")
	State.respawned(s, 1, 3)
	check(not State.touchGoal(s, 1, 1, 3) and #s.commands == 0, "nothing counts before the start")
end

-- 12. Bots and result rows
do
	local s = State.new(config, 0)
	State.join(s, 1, "me", 0)
	State.join(s, 2, "idle", 0)
	State.join(s, -1, "bot", 0, 4)
	s.ready = true
	State.tick(s, 20)
	walkIn(s, 1, 20)
	State.touchGoal(s, 1, 1, 23)
	State.credit(s, 1, 24, 12)
	for step = 0, 9 * 40 do
		State.tick(s, 20 + step / 10)
	end
	local bot = s.records[-1]
	check(bot.place == 1 and bot.floor == 8, "bot climbs in order and finishes")
	equal(s.phase, "Active", "a bot does not end the round")
	local rows = State.rows(s)
	equal(#rows, 2, "only people who took part")
	equal(rows[1].userId, -1, "finisher first")
	check(rows[2].coins == 24 and rows[2].bonus == 12, "coins and bonus")
	check(rows[2].floor == 1 and rows[2].place == 0 and rows[2].name == "me" and not rows[2].ghost, "row fields")
	State.force(s, "Intermission", 70)
	check(s.phase == "Ending" and #State.rows(s) == 2, "forced end still has its results")
	State.tick(s, 70)
	equal(s.phase, "Intermission", "forced intermission")
	check(s.records[-1] == nil and s.records[1].floor == 0 and s.records[1].coins == 0, "next round starts clean")
end

-- 13. The real Config has what the logic reads
do
	local s = State.new(Config, 0)
	State.join(s, 1, "a", 0)
	s.ready = true
	State.tick(s, Config.Round.Intermission)
	climb(s, 1, Config.Round.Intermission)
	equal(s.finishers, 1, "a full climb with the real Config")
end

-- 14. Position jumps (teleports), floor times by tier, who took part
do
	local custom = table.clone(config)
	custom.Tower = {
		Origin = Vector3.new(0, 0.5, 0), Floors = 8, FloorHeight = 40, FloorSize = 48, DoorMargin = 6,
		StartLocal = Vector3.new(-18, 0, -4), GoalLocal = Vector3.new(18, 30, 18),
		TierByFloor = { 1, 1, 1, 2, 2, 2, 3, 3 },
	}
	custom.AntiCheat = {
		MinFloorSeconds = { 5, 6, 7 }, MinSummitSeconds = 1.5,
		MaxFlatSpeed = 40, MaxUpSpeed = 40, FlatBurst = 30, UpBurst = 22, StartRadius = 10, MaxStrikes = 3,
	}
	-- Where a character's root is, floor-local, on floor n.
	local function at(x: number, y: number, z: number, n: number?): any
		return Vector3.new(x, 0.5 + ((n or 1) - 1) * 40 + y, z)
	end
	local PAD = at(-18, 3, -4)
	local GOAL = at(18, 33, 18)
	-- A player who came in at second 21 and stands on the start pad. Jump checks start a second after that move.
	local function entered(): (any, any)
		local s = active({ 1 }, custom)
		State.observe(s, 1, 21, PAD, true, false, false)
		State.observe(s, 1, 21.1, PAD, false, false, false)
		drain(s)
		return s, s.records[1]
	end
	-- A straight line with a sample every 0.1 s. Returns the time of the last sample.
	local function walk(s: any, from: any, to: any, seconds: number, start: number): number
		local steps = math.max(1, math.floor(seconds / 0.1 + 0.5))
		for i = 1, steps do
			local a = i / steps
			local p = Vector3.new(from.X + (to.X - from.X) * a, from.Y + (to.Y - from.Y) * a, from.Z + (to.Z - from.Z) * a)
			State.observe(s, 1, start + i * 0.1, p, false, false, false)
		end
		return start + steps * 0.1
	end

	do -- ordinary movement
		local s, r = entered()
		local t = walk(s, PAD, at(22, 3, -4), 2, 21.1)
		equal(r.strikes, 0, "walking is no jump")
		local x = 22
		for _ = 1, 3 do -- a dash of 18 studs in 0.2 s every 1.5 s
			t = walk(s, at(x, 3, -4), at(x + 18, 3, -4), 0.2, t)
			t = walk(s, at(x + 18, 3, -4), at(x + 44, 3, -4), 1.3, t)
			x += 44
		end
		equal(r.strikes, 0, "dashing on cooldown is no jump")
		for _ = 1, 3 do -- a bouncer: 20 studs up in 0.4 s
			t = walk(s, at(x, 3, -4), at(x, 23, -4), 0.4, t)
			t = walk(s, at(x, 23, -4), at(x, 3, -4), 0.5, t)
		end
		equal(r.strikes, 0, "bouncing is no jump")
	end

	do -- a teleport to the goal
		local s, r = entered()
		State.observe(s, 1, 22.1, PAD, false, false, false)
		State.observe(s, 1, 22.5, GOAL, false, true, false)
		equal(r.strikes, 1, "start pad to goal in one sample is a jump")
		equal(r.current, 1, "and clears nothing")
		State.observe(s, 1, 27.4, GOAL, false, true, false)
		equal(r.current, 1, "the floor time started again at the jump")
		State.observe(s, 1, 27.5, GOAL, false, true, false)
		equal(r.current, 2, "waiting the whole floor time there still counts")
		equal(r.strikes, 1, "standing still adds no strike")
	end

	do -- straight up
		local s, r = entered()
		State.observe(s, 1, 26, at(-18, 23, -4), false, false, false)
		equal(r.strikes, 0, "20 up at once is a bounce")
		State.observe(s, 1, 31, at(-18, 53, -4), false, false, false)
		equal(r.strikes, 1, "30 up at once is a jump")
	end

	do -- start pads
		local s, r = entered()
		local t = walk(s, PAD, at(22, 3, 10), 2.2, 21.1)
		State.observe(s, 1, t + 0.1, PAD, false, false, false)
		equal(r.strikes, 0, "back to the own start pad never counts (hazard hit)")
		s.fast = true
		State.touchGoal(s, 1, 1, t + 1)
		State.touchGoal(s, 1, 2, t + 1)
		s.fast = false
		State.moved(s, 1, t + 1)
		State.observe(s, 1, t + 2.5, at(10, 3, 10, 3), false, false, false)
		State.observe(s, 1, t + 2.6, at(-18, 3, -4, 2), false, false, false)
		equal(r.strikes, 0, "a lower start pad never counts")
		State.observe(s, 1, t + 4, at(-18, 3, -4, 4), false, false, false)
		equal(r.strikes, 1, "a higher start pad does")
	end

	do -- the third jump and every later one is undone
		local s, r = entered()
		local far = at(22, 3, 20)
		State.observe(s, 1, 23, far, false, false, false)
		State.observe(s, 1, 25, at(-20, 3, 20), false, false, false)
		equal(r.strikes, 2, "two jumps")
		check(find(drain(s), "move") == nil, "are let through: they may be lag")
		State.observe(s, 1, 27, far, false, false, false)
		local list = drain(s)
		equal(r.strikes, 3, "third jump")
		local back = find(list, "move", 1)
		check(back and back.floor == 1 and find(list, "strike", 1) ~= nil, "is undone, with one note for the log")
		State.observe(s, 1, 27.1, PAD, false, false, false)
		State.observe(s, 1, 27.2, far, false, false, false)
		State.observe(s, 1, 27.3, PAD, false, false, false)
		equal(r.strikes, 3, "no strike while the server's move settles")
		State.observe(s, 1, 28.5, PAD, false, false, false)
		State.observe(s, 1, 30, far, false, false, false)
		list = drain(s)
		equal(r.strikes, 4, "fourth jump")
		check(find(list, "move", 1) ~= nil and find(list, "strike", 1) == nil, "is undone again, without another note")
	end

	do -- a fall and the move back
		local s, r = entered()
		local t = walk(s, PAD, at(22, 3, -4), 2, 21.1)
		State.observe(s, 1, t + 0.3, at(22, -20, -4), false, false, false)
		State.observe(s, 1, t + 0.6, at(22, -40, -4), false, false, false)
		check(find(drain(s), "move", 1) ~= nil, "a fall is moved back")
		State.observe(s, 1, t + 0.7, PAD, false, false, false)
		State.observe(s, 1, t + 0.8, at(22, -45, -4), false, false, false)
		State.observe(s, 1, t + 0.9, PAD, false, false, false)
		equal(r.strikes, 0, "falling and being moved back is no jump")
	end

	do -- a respawn
		local s, r = entered()
		State.lost(s, 1)
		State.observe(s, 1, 22, at(-18, 3, -52), false, false, false)
		equal(r.strikes, 0, "a new character somewhere else is no jump")
	end

	do -- the goal reached before the floor time is up
		local s, r = entered()
		local t = walk(s, PAD, GOAL, 2, 21.1)
		State.observe(s, 1, t + 0.1, GOAL, false, true, false)
		equal(r.current, 1, "too early: not cleared yet")
		State.observe(s, 1, 25.9, at(18, 45, 18), false, false, false)
		equal(r.current, 1, "still too early above the goal")
		State.observe(s, 1, 26, at(18, 45, 18), false, false, false)
		equal(r.current, 2, "counts when the time is up, although the player has climbed on")
		equal(r.strikes, 0, "without a strike")
	end

	do -- dropped again before the time is up
		local s, r = entered()
		local t = walk(s, PAD, GOAL, 2, 21.1)
		State.observe(s, 1, t + 0.1, GOAL, false, true, false)
		State.observe(s, 1, 26, at(18, 5, 18), false, false, false)
		equal(r.current, 1, "a goal touched early does not count from below")
	end

	do -- floor times by tier, summit time
		local s, r = entered()
		check(not State.touchGoal(s, 1, 1, 25.9) and State.touchGoal(s, 1, 1, 26), "a tier 1 floor takes 5 s")
		s.fast = true
		State.touchGoal(s, 1, 2, 26)
		State.touchGoal(s, 1, 3, 26)
		s.fast = false
		check(not State.touchGoal(s, 1, 4, 31.9) and State.touchGoal(s, 1, 4, 32), "a tier 2 floor takes 6 s")
		s.fast = true
		State.touchGoal(s, 1, 5, 32)
		State.touchGoal(s, 1, 6, 32)
		s.fast = false
		check(not State.touchGoal(s, 1, 7, 38.9) and State.touchGoal(s, 1, 7, 39), "a tier 3 floor takes 7 s")
		check(not State.touchGoal(s, 1, 8, 45.9) and State.touchGoal(s, 1, 8, 46), "the last floor too")
		check(not State.touchSummit(s, 1, 47.4) and State.touchSummit(s, 1, 47.5), "the summit takes 1.5 s more")
		equal(r.place, 1, "and then the finish counts")
	end

	do -- bots are test dummies: no floor time
		local s = active({ 1 }, custom)
		State.join(s, -1, "bot", 20, 2)
		for i = 1, 40 do
			State.tick(s, 20 + i * 0.5)
		end
		equal(s.records[-1].floor, 8, "a bot with 2 s per floor is not held back")
	end

	do -- who took part
		local s = active({ 1, 2 }, custom)
		State.observe(s, 1, 21, PAD, true, false, false)
		State.observe(s, 2, 21, PAD, true, false, false)
		equal(State.participants(s), 2, "two took part")
		State.leave(s, 2)
		equal(#State.rows(s), 1, "someone who left has no row")
		equal(State.participants(s), 2, "but still counts as an opponent")
		State.join(s, 2, "p2", 30)
		equal(#State.rows(s), 2, "and has the row again after coming back, before walking in")
	end
end

print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
