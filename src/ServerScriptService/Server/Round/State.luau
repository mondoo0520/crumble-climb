--!strict
-- The whole round as a state machine. Pure logic: time and positions in, commands out.
-- Services.Round feeds it and carries the commands out. Rules: docs/CONTRACT.md 5.5.

local Schedule = require(script.Parent.Schedule)

local PAUSED_ROUND_CAP = 600 -- TODO(Config): longest round while collapses are off
local MOVE_GRACE = 0.6 -- TODO(Config): fall checks pause this long after a move (old positions still arrive)
local MAX_DISTANCE = 2000 -- TODO(Config): positions further than this from the tower are ignored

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
}
-- kind: "phase" (phase), "warn" / "collapse" (floor), "ghost" (id), "move" (id, floor; 0 = plaza),
-- "clear" (id, floor, ghost), "finish" (id, place; 0 = ghost), "speedup" (interval, factor)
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
	minFloorSeconds: number,
	finishers: number,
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
		minFloorSeconds = config.AntiCheat.MinFloorSeconds,
		finishers = 0,
		schedule = nil,
		records = {},
		commands = {},
	}
end

local function collapsedFloors(s: State): number
	return if s.schedule then s.schedule.collapsed else 0
end
State.collapsed = collapsedFloors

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
		if not wasGhost then
			push(s, { kind = "ghost", id = r.id })
		end
		-- After the last floor the round is over and everyone goes to the plaza anyway.
		if collapsed < s.config.Tower.Floors then
			r.nextFallCheck = now + MOVE_GRACE
			push(s, { kind = "move", id = r.id, floor = r.current })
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
	r.floorSince = now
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
	r.floorSince = now
	if r.ghost and not r.bot then
		push(s, { kind = "ghost", id = r.id })
	end
	-- Late entry, or somebody who came back: their floor is higher up.
	if r.current > 1 and not r.bot then
		r.nextFallCheck = now + MOVE_GRACE
		push(s, { kind = "move", id = r.id, floor = r.current })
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
		r.floorSince = now
	end
	if now - r.floorSince < s.minFloorSeconds then
		return false
	end
	r.floor += 1
	r.current = n + 1
	r.floorSince = now
	push(s, { kind = "clear", id = id, floor = n, ghost = r.ghost })
	return true
end

-- The player is in the summit box. Returns true the first time it counts.
function State.touchSummit(s: State, id: number, now: number): boolean
	local r = s.records[id]
	if not r or s.phase ~= "Active" or r.done or r.current ~= s.config.Tower.Floors + 1 then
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
	local overBase = math.abs(x) <= half and math.abs(z) <= half and y >= -fallMargin and y <= tower.FloorHeight

	if s.phase ~= "Active" then
		-- Nobody may stand where the next tower is built or wait behind the gate.
		if s.phase == "Intermission" and (overBase or inTower) and now >= r.nextFallCheck then
			r.nextFallCheck = now + MOVE_GRACE
			push(s, { kind = "move", id = id, floor = 0 })
		end
		return
	end

	if not r.entered then
		if inTower or (overBase and collapsedFloors(s) >= 1) then
			enter(s, r, now)
		end
		return
	end
	if inGoal and State.touchGoal(s, id, r.current, now) then
		return
	end
	if inSummit and State.touchSummit(s, id, now) then
		return
	end
	if now >= r.nextFallCheck then
		if y < (r.current - 1) * tower.FloorHeight - fallMargin then
			r.nextFallCheck = now + MOVE_GRACE
			push(s, { kind = "move", id = id, floor = r.current })
		else
			r.nextFallCheck = now + s.config.Round.FallCheckInterval
		end
	end
end

-- The character came back after a reset.
function State.respawned(s: State, id: number, now: number)
	local r = s.records[id]
	if r and s.phase == "Active" and r.entered then
		r.nextFallCheck = now + MOVE_GRACE
		push(s, { kind = "move", id = id, floor = r.current })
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
			if now - r.floorSince >= r.step then
				if r.current > s.config.Tower.Floors then
					State.touchSummit(s, r.id, now)
				else
					State.touchGoal(s, r.id, r.current, now)
				end
			end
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
	if Schedule.done(s.schedule) or allDone(s) or (not s.collapseOn and now >= s.capAt) then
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

-- Result table: finishers by place, then floors, coins, name. Only people who took part.
function State.rows(s: State): { Row }
	local rows: { Row } = {}
	for _, r in s.records do
		if r.connected and r.entered then
			table.insert(rows, {
				userId = r.id,
				name = r.name,
				floor = r.floor,
				place = r.place,
				coins = r.coins,
				bonus = r.bonus,
				ghost = r.ghost,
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
