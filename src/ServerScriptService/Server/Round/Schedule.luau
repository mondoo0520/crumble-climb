--!strict
-- When each floor warns and falls. Pure logic: the caller passes the time in.

export type ScheduleConfig = {
	FirstCollapse: number,
	CollapseInterval: number,
	CollapseWarn: number,
	FinishSpeedup: number,
	MinInterval: number,
	[string]: any,
}
export type Schedule = {
	config: ScheduleConfig,
	floors: number,
	collapsed: number, -- highest fallen floor
	warned: number, -- highest floor that was warned
	interval: number, -- current gap between two collapses
	lastAt: number?, -- time of the last collapse
	nextAt: number, -- time of the next collapse while running
	pausedLeft: number?, -- seconds that were left when collapses were turned off
}

local Schedule = {}

function Schedule.new(config: ScheduleConfig, floors: number, startAt: number): Schedule
	return {
		config = config,
		floors = floors,
		collapsed = 0,
		warned = 0,
		interval = config.CollapseInterval,
		lastAt = nil,
		nextAt = startAt + config.FirstCollapse,
		pausedLeft = nil,
	}
end

function Schedule.done(s: Schedule): boolean
	return s.collapsed >= s.floors
end

-- Makes the next floor fall at once and returns its number, or nil when none is left.
function Schedule.force(s: Schedule, now: number): number?
	if Schedule.done(s) then
		return nil
	end
	s.collapsed += 1
	s.warned = math.max(s.warned, s.collapsed)
	s.lastAt = now
	s.nextAt = now + s.interval
	if s.pausedLeft then
		s.pausedLeft = s.interval
	end
	return s.collapsed
end

-- Returns at most one event: "warn" or "collapse" with its floor.
function Schedule.step(s: Schedule, now: number): (string?, number)
	if s.pausedLeft or Schedule.done(s) then
		return nil, 0
	end
	local floor = s.collapsed + 1
	if s.warned < floor and now >= s.nextAt - s.config.CollapseWarn then
		s.warned = floor
		return "warn", floor
	end
	if now >= s.nextAt then
		Schedule.force(s, now)
		return "collapse", floor
	end
	return nil, 0
end

-- Somebody finished: later gaps get shorter. The running gap shrinks too, unless its floor
-- is already warned, and never so much that the warning would be cut short.
function Schedule.speedup(s: Schedule, now: number)
	s.interval = math.max(s.config.MinInterval, s.interval * s.config.FinishSpeedup)
	if s.lastAt and s.warned <= s.collapsed and not s.pausedLeft then
		s.nextAt = math.min(s.nextAt, math.max(s.lastAt + s.interval, now + s.config.CollapseWarn))
	end
end

function Schedule.setEnabled(s: Schedule, enabled: boolean, now: number)
	if enabled and s.pausedLeft then
		s.nextAt = now + s.pausedLeft
		s.pausedLeft = nil
	elseif not enabled and not s.pausedLeft then
		s.pausedLeft = math.max(0, s.nextAt - now)
	end
end

-- 0 when nothing is scheduled.
function Schedule.nextCollapseAt(s: Schedule): number
	return if s.pausedLeft or Schedule.done(s) then 0 else s.nextAt
end

-- Floor that is about to fall, 0 when none.
function Schedule.warnFloor(s: Schedule): number
	return if s.warned > s.collapsed and not s.pausedLeft then s.warned else 0
end

-- Planned time of the last collapse.
function Schedule.endsAt(s: Schedule): number
	if Schedule.done(s) then
		return s.lastAt or s.nextAt
	end
	return s.nextAt + s.interval * (s.floors - s.collapsed - 1)
end

return Schedule
