--!strict
-- The whole round as a state machine. Pure logic: time and positions in, commands out.
-- Services.Round feeds it and carries the commands out. Rules: docs/CONTRACT.md 5.5.

local Schedule = require(script.Parent.Schedule)

local PAUSED_ROUND_CAP = 600 -- TODO(Config): longest round while collapses are off
local MOVE_GRACE = 0.6 -- TODO(Config): fall checks pause this long after a move (old positions still arrive)
local MAX_DISTANCE = 2000 -- TODO(Config): positions further than this from the tower are ignored
local TRACK_GRACE = 1 -- TODO(Config): jump checks pause this long after a server move (old positions still arrive)

export type Phase = "Intermission" | "Active" | "Ending"
export type Record = {
	id: number,
	name: string,
	bot: boolean,
	connected: boolean,
	entered: boolean, -- has been inside the tower this round
	floor: number, -- floors cleared
	current: number, -- floor being climbed, 9 = only the summit is left
	ghost: boolean,
	place: number,
	done: boolean, -- reached the summit, ghosts too
	floorSince: number, -- when the current floor was entered
	nextFallCheck: number,
	coins: number,
	bonus: number,
	step: number, -- bots only: seconds per floor
	tookPart: boolean, -- was in the tower this round; a rejoin does not reset it
	dropUntil: number?, -- falling along with a floor until then
	newGhost: boolean, -- not told yet that this is a ghost now
	tried: boolean, -- left the ground of a floor at least once
	early: boolean, -- touched the goal of the current floor before the floor timer ran out
	lastAt: number, -- time of the last tracked position sample, 0 = none
	lastX: number,
	lastY: number,
	lastZ: number,
	trackFrom: number, -- jump checks start again at this time
	flatLeft: number, -- studs the character may still move sideways at once; refills with time
	upLeft: number, -- same, upward
	strikes: number, -- samples that moved farther than a character can
}
-- kind: "phase" (phase), "warn" / "collapse" (floor), "ghost" (id), "move" (id, floor; 0 = plaza),
-- "part" (id): climbed this round and is still here at the end,
-- "clear" (id, floor, ghost), "finish" (id, place; 0 = ghost), "speedup" (interval, factor),
-- "strike" (id): from now on position jumps of this player are undone
export type Command = {
	kind: string,
	id: number?,
	floor: number?,
	ghost: boolean?,
	place: number?,
	interval: number?,
	factor: number?,
	phase: Phase?,
}
export type Row = {
	userId: number,
	name: string,
	floor: number,
	place: number,
	coins: number,
	bonus: number,
	ghost: boolean,
	summit: boolean, -- reached it, ghosts too
}
export type State = {
	config: any,
	phase: Phase,
	roundId: number,
	phaseEndsAt: number,
	ready: boolean, -- the tower of this round is built
	skip: boolean, -- start as soon as the tower is ready
	collapseOn: boolean,
	capAt: number, -- end of a round without collapses
	fast: boolean, -- test mode: no floor timer, no jump checks
	finishers: number,
	doneAt: number?, -- since when everyone in the tower is on the summit
	schedule: any, -- Schedule.Schedule?, only during and after Active
	records: { [number]: Record },
	commands: { Command },
}

local State = {}

local function push(s: State, command: Command)
	table.insert(s.commands, command)
end

local function clearRecord(r: Record)
	r.entered = false
	r.floor = 0
	r.current = 1
	r.ghost = false
	r.place = 0
	r.done = false
	r.floorSince = 0
	r.nextFallCheck = 0
	r.coins = 0
	r.bonus = 0
	r.tookPart = false
	r.tried = false
	r.dropUntil = nil
	r.newGhost = false
	r.early = false
	r.lastAt = 0
	r.lastX = 0
	r.lastY = 0
	r.lastZ = 0
	r.trackFrom = 0
	r.flatLeft = 0
	r.upLeft = 0
	r.strikes = 0
end

function State.new(config: any, now: number): State
	return {
		config = config,
		phase = "Intermission",
		roundId = 1,
		phaseEndsAt = now + config.Round.Intermission,
		ready = false,
		skip = false,
		collapseOn = config.Round.CollapseEnabled,
		capAt = 0,
		fast = false,
		finishers = 0,
		doneAt = nil,
		schedule = nil,
		records = {},
		commands = {},
	}
end

local function collapsedFloors(s: State): number
	return if s.schedule then s.schedule.collapsed else 0
end
State.collapsed = collapsedFloors

-- Seconds a floor takes at the very least (n = Floors + 1: the way from the last goal to the summit).
local function minSeconds(s: State, n: number): number
	if s.fast then
		return 0
	end
	local anti = s.config.AntiCheat
	local tower = s.config.Tower
	if n > tower.Floors then
		return anti.MinSummitSeconds or 0
	end
	local value = anti.MinFloorSeconds
	if type(value) == "table" then
		local tiers = tower.TierByFloor
		return value[if tiers then tiers[n] or 1 else 1] or 0
	end
	return value
end

-- The server moves this character: the next samples jump and must not count as cheating.
local function move(s: State, r: Record, now: number, floor: number)
	r.dropUntil = nil
	if r.newGhost then
		r.newGhost = false
		push(s, { kind = "ghost", id = r.id })
	end
	r.nextFallCheck = now + MOVE_GRACE
	r.lastAt = 0
	r.trackFrom = now + TRACK_GRACE
	r.early = false
	push(s, { kind = "move", id = r.id, floor = floor })
end

-- Same for a move the state machine did not order (test hook).
function State.moved(s: State, id: number, now: number)
	local r = s.records[id]
	if r then
		r.nextFallCheck = now + MOVE_GRACE
		r.lastAt = 0
		r.trackFrom = now + TRACK_GRACE
		r.early = false
	end
end

-- The character is dead or missing: the next sample starts a new track (a respawn is not a teleport).
function State.lost(s: State, id: number)
	local r = s.records[id]
	if r then
		r.lastAt = 0
	end
end

-- True when the place is the start pad of the player's floor or of a lower one. Going there gains nothing,
-- and the client goes there by itself after a hazard hit.
local function atStart(s: State, r: Record, x: number, y: number, z: number): boolean
	local tower = s.config.Tower
	local start = tower.StartLocal
	local radius = s.config.AntiCheat.StartRadius
	if not start or not radius then
		return false
	end
	local dx, dz = x - start.X, z - start.Z
	if dx * dx + dz * dz > radius * radius then
		return false
	end
	local height = y - start.Y
	local below = math.floor(height / tower.FloorHeight + 0.5) -- floors below that pad
	return below >= 0 and below < r.current and math.abs(height - below * tower.FloorHeight) <= radius
end

-- True when this sample is farther from the last one than a character can move in that time.
-- Two budgets, sideways and upward: each refills with time up to a burst. Falling is not limited.
-- This stops plain teleports only: flying at the allowed speeds still passes.
local function jumped(s: State, r: Record, now: number, x: number, y: number, z: number): boolean
	local anti = s.config.AntiCheat
	if not anti.MaxFlatSpeed then
		return false
	end
	local far = false
	if r.lastAt > 0 and now >= r.trackFrom then
		local dt = now - r.lastAt
		local dx, dz = x - r.lastX, z - r.lastZ
		r.flatLeft = math.min(anti.FlatBurst, r.flatLeft + anti.MaxFlatSpeed * dt) - math.sqrt(dx * dx + dz * dz)
		r.upLeft = math.min(anti.UpBurst, r.upLeft + anti.MaxUpSpeed * dt) - math.max(y - r.lastY, 0)
		if r.flatLeft < 0 or r.upLeft < 0 then
			far = not atStart(s, r, x, y, z)
			r.flatLeft, r.upLeft = anti.FlatBurst, anti.UpBurst
		end
	else
		r.flatLeft, r.upLeft = anti.FlatBurst, anti.UpBurst
	end
	r.lastAt, r.lastX, r.lastY, r.lastZ = now, x, y, z
	return far
end

-- Floor `collapsed` is gone: everyone at or below it who has not finished becomes a ghost above it.
local function haunt(s: State, r: Record, collapsed: number, now: number)
	if r.done or r.current > collapsed then
		return
	end
	local wasGhost = r.ghost
	r.ghost = true
	r.current = collapsed + 1
	r.floorSince = now
	if r.entered and r.connected and not r.bot then
		r.newGhost = r.newGhost or not wasGhost
		-- After the last floor the round is over and everyone goes to the plaza anyway.
		if collapsed < s.config.Tower.Floors then
			local drop = s.config.Round.GhostDrop or 0
			if drop > 0 then
				r.dropUntil = now + drop -- tick moves them then
			else
				move(s, r, now, r.current)
			end
		end
	end
end

-- Adds a player, or brings back one who left during this round with the same progress.
function State.join(s: State, id: number, name: string, now: number, botStep: number?): Record
	local r = s.records[id]
	if not r then
		r = { id = id, name = name, bot = botStep ~= nil, step = botStep or 0, connected = true } :: any
		clearRecord(r)
		s.records[id] = r
	end
	r.connected = true
	r.entered = false
	r.dropUntil = nil
	r.newGhost = false
	r.floorSince = now
	r.lastAt = 0
	if s.phase == "Active" then
		haunt(s, r, collapsedFloors(s), now)
	end
	return r
end

function State.leave(s: State, id: number)
	local r = s.records[id]
	if r then
		r.connected = false
	end
end

local function startIntermission(s: State, now: number)
	s.phase = "Intermission"
	s.roundId += 1
	s.phaseEndsAt = now + s.config.Round.Intermission
	s.ready = false
	s.skip = false
	s.schedule = nil
	s.finishers = 0
	s.doneAt = nil
	for id, r in s.records do
		if r.connected and not r.bot then
			clearRecord(r)
		else
			s.records[id] = nil
		end
	end
	push(s, { kind = "phase", phase = "Intermission" })
end

local function startActive(s: State, now: number)
	s.phase = "Active"
	s.skip = false
	s.schedule = Schedule.new(s.config.Round, s.config.Tower.Floors, now)
	s.capAt = now + PAUSED_ROUND_CAP
	if not s.collapseOn then
		Schedule.setEnabled(s.schedule, false, now)
	end
	s.phaseEndsAt = if s.collapseOn then Schedule.endsAt(s.schedule) else s.capAt
	for _, r in s.records do
		r.floorSince = now
	end
	push(s, { kind = "phase", phase = "Active" })
end

local function startEnding(s: State, now: number)
	s.phase = "Ending"
	s.phaseEndsAt = now + s.config.Round.Ending
	-- Before the phase command, so that the result rows already hold these coins.
	for id, r in s.records do
		if r.connected and r.tried and not r.bot then
			push(s, { kind = "part", id = id })
		end
	end
	push(s, { kind = "phase", phase = "Ending" })
end

local function collapse(s: State, floor: number, now: number)
	push(s, { kind = "collapse", floor = floor })
	for _, r in s.records do
		haunt(s, r, floor, now)
	end
end

-- True when every connected player who entered the tower has reached the summit.
local function allDone(s: State): boolean
	local someone = false
	for _, r in s.records do
		if r.connected and r.entered and not r.bot then
			if not r.done then
				return false
			end
			someone = true
		end
	end
	return someone
end

local function enter(s: State, r: Record, now: number)
	r.entered = true
	r.tookPart = true
	r.floorSince = now
	r.lastAt = 0
	if r.ghost and not r.bot then
		push(s, { kind = "ghost", id = r.id })
	end
	-- From the door to the start pad of their floor. Late entry, or somebody who came back: that floor is higher up.
	if not r.bot then
		move(s, r, now, r.current)
	end
end

-- The player is in the goal box of floor n. Returns true when that clears the floor.
function State.touchGoal(s: State, id: number, n: number, now: number): boolean
	local r = s.records[id]
	if not r or s.phase ~= "Active" or r.done or r.current ~= n or n > s.config.Tower.Floors then
		return false
	end
	if not r.entered then
		r.entered = true
		r.tookPart = true
		r.floorSince = now
	end
	if not r.bot and now - r.floorSince < minSeconds(s, n) then
		r.early = true -- counts later, even if the player has climbed on by then
		return false
	end
	r.tried = true
	r.floor += 1
	r.current = n + 1
	r.floorSince = now
	r.early = false
	push(s, { kind = "clear", id = id, floor = n, ghost = r.ghost })
	return true
end

-- The player is in the summit box. Returns true the first time it counts.
function State.touchSummit(s: State, id: number, now: number): boolean
	local r = s.records[id]
	if not r or s.phase ~= "Active" or r.done or r.current ~= s.config.Tower.Floors + 1 then
		return false
	end
	if not r.bot and now - r.floorSince < minSeconds(s, s.config.Tower.Floors + 1) then
		return false
	end
	r.done = true
	if r.ghost then
		push(s, { kind = "finish", id = id, place = 0 })
		return true
	end
	s.finishers += 1
	r.place = s.finishers
	push(s, { kind = "finish", id = id, place = r.place })
	local schedule = s.schedule
	Schedule.speedup(schedule, now)
	push(s, {
		kind = "speedup",
		interval = schedule.interval,
		factor = schedule.interval / s.config.Round.CollapseInterval,
	})
	return true
end

-- One position sample. The three flags come from Services.Tower for this position;
-- inGoal is asked for the player's current floor.
function State.observe(
	s: State,
	id: number,
	now: number,
	position: Vector3,
	inTower: boolean,
	inGoal: boolean,
	inSummit: boolean
)
	local r = s.records[id]
	if not r or not r.connected then
		return
	end
	local tower = s.config.Tower
	local x = position.X - tower.Origin.X
	local y = position.Y - tower.Origin.Y
	local z = position.Z - tower.Origin.Z
	-- NaN fails every comparison, so this also drops NaN.
	if not (math.abs(x) < MAX_DISTANCE and math.abs(y) < MAX_DISTANCE and math.abs(z) < MAX_DISTANCE) then
		return
	end
	local half = tower.FloorSize / 2
	local fallMargin = s.config.Round.FallMargin
	local side = math.max(math.abs(x), math.abs(z))
	local low = y >= -fallMargin and y <= tower.FloorHeight
	local overBase = low and side <= half

	if s.phase ~= "Active" then
		r.lastAt = 0
		-- Nobody may stand where the next tower is built or wait behind the gate.
		if s.phase == "Intermission" and (overBase or inTower) and now >= r.nextFallCheck then
			move(s, r, now, 0)
		end
		return
	end

	if not r.entered then
		if inTower or (low and side <= half + tower.DoorMargin) then
			enter(s, r, now)
		end
		return
	end
	if r.dropUntil then
		r.lastAt = 0
		return
	end
	local try = s.config.Reward.TryHeight
	if try and y >= (r.current - 1) * tower.FloorHeight + try then
		r.tried = true
	end
	if not s.fast and jumped(s, r, now, x, y, z) then
		r.strikes += 1
		r.floorSince = now
		r.early = false
		-- The first ones may be lag. From MaxStrikes on, every jump is undone.
		local limit = s.config.AntiCheat.MaxStrikes
		if r.strikes >= limit then
			if r.strikes == limit then
				push(s, { kind = "strike", id = id })
			end
			move(s, r, now, r.current)
			return
		end
	end
	-- A goal touched too early counts once the timer is up, as long as the player is still up there.
	local reached = inGoal
	if not reached and r.early and r.current <= tower.Floors and tower.GoalLocal then
		reached = y >= (r.current - 1) * tower.FloorHeight + tower.GoalLocal.Y - 1
	end
	if reached and State.touchGoal(s, id, r.current, now) then
		return
	end
	if inSummit and State.touchSummit(s, id, now) then
		return
	end
	if now >= r.nextFallCheck then
		if y < (r.current - 1) * tower.FloorHeight - fallMargin then
			move(s, r, now, r.current)
		else
			r.nextFallCheck = now + s.config.Round.FallCheckInterval
		end
	end
end

-- The character came back after a reset.
function State.respawned(s: State, id: number, now: number)
	local r = s.records[id]
	if r and s.phase == "Active" and r.entered then
		move(s, r, now, r.current)
	end
end

-- Advances time: phases, collapses, bots, end of round.
function State.tick(s: State, now: number)
	if s.phase == "Intermission" then
		if s.ready and s.skip then
			startActive(s, now)
		elseif now >= s.phaseEndsAt then
			local players = 0
			for _, r in s.records do
				if r.connected and not r.bot then
					players += 1
				end
			end
			if players < s.config.Round.MinPlayers then
				s.phaseEndsAt = now + s.config.Round.Intermission
			elseif s.ready then
				startActive(s, now)
			end
		end
		return
	elseif s.phase == "Ending" then
		if now >= s.phaseEndsAt then
			startIntermission(s, now)
		end
		return
	end

	for _, r in s.records do
		if r.bot then
			r.entered = true
			r.tookPart = true
			if now - r.floorSince >= r.step then
				if r.current > s.config.Tower.Floors then
					State.touchSummit(s, r.id, now)
				else
					State.touchGoal(s, r.id, r.current, now)
				end
			end
		end
	end
	for _, r in s.records do
		if r.dropUntil and now >= r.dropUntil then
			move(s, r, now, r.current)
		end
	end
	local event, floor = Schedule.step(s.schedule, now)
	while event do
		if event == "warn" then
			push(s, { kind = "warn", floor = floor })
		else
			collapse(s, floor, now)
		end
		event, floor = Schedule.step(s.schedule, now)
	end
	s.phaseEndsAt = if s.collapseOn then Schedule.endsAt(s.schedule) else s.capAt
	-- The last one up gets a moment with the bell and the view.
	s.doneAt = if allDone(s) then s.doneAt or now else nil
	local rested = s.doneAt ~= nil and now - s.doneAt >= (s.config.Round.SummitStay or 0)
	if Schedule.done(s.schedule) or rested or (not s.collapseOn and now >= s.capAt) then
		startEnding(s, now)
	end
end

-- Debug: jump to a phase. "Active" waits until the tower is built.
function State.force(s: State, phase: string, now: number): boolean
	if phase == "Active" and s.phase ~= "Active" then
		if s.phase == "Ending" then
			startIntermission(s, now)
		end
		s.skip = true
	elseif phase == "Ending" and s.phase == "Active" then
		startEnding(s, now)
	elseif phase == "Intermission" and s.phase ~= "Intermission" then
		-- The next tick moves on, so that the results still go out with this round's records.
		if s.phase == "Active" then
			startEnding(s, now)
		end
		s.phaseEndsAt = now
	else
		return false
	end
	return true
end

-- Debug: the next floor falls now. Returns its number, or 0.
function State.collapseNow(s: State, now: number): number
	local floor = if s.phase == "Active" then Schedule.force(s.schedule, now) else nil
	if floor then
		collapse(s, floor, now)
		return floor
	end
	return 0
end

function State.setCollapse(s: State, on: boolean, now: number)
	if on ~= s.collapseOn then
		s.collapseOn = on
		s.capAt = now + PAUSED_ROUND_CAP
		if s.schedule then
			Schedule.setEnabled(s.schedule, on, now)
		end
	end
end

function State.credit(s: State, id: number, coins: number, bonus: number)
	local r = s.records[id]
	if r then
		r.coins += coins
		r.bonus += bonus
	end
end

function State.nextCollapseAt(s: State): number
	return if s.phase == "Active" then Schedule.nextCollapseAt(s.schedule) else 0
end

function State.warnFloor(s: State): number
	return if s.phase == "Active" then Schedule.warnFloor(s.schedule) else 0
end

-- How many took part this round, including those who left since.
function State.participants(s: State): number
	local count = 0
	for _, r in s.records do
		if r.tookPart then
			count += 1
		end
	end
	return count
end

-- Result table: finishers by place, then floors, coins, name. Only people who took part and are still here.
function State.rows(s: State): { Row }
	local rows: { Row } = {}
	for _, r in s.records do
		if r.connected and r.tookPart then
			table.insert(rows, {
				userId = r.id,
				name = r.name,
				floor = r.floor,
				place = r.place,
				coins = r.coins,
				bonus = r.bonus,
				ghost = r.ghost,
				summit = r.done,
			})
		end
	end
	table.sort(rows, function(a: Row, b: Row): boolean
		if a.place ~= b.place then
			return a.place > 0 and (b.place == 0 or a.place < b.place)
		elseif a.floor ~= b.floor then
			return a.floor > b.floor
		elseif a.coins ~= b.coins then
			return a.coins > b.coins
		elseif a.name ~= b.name then
			return a.name < b.name
		end
		return a.userId < b.userId
	end)
	return rows
end

return State
