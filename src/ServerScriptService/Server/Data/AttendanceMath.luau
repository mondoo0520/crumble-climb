--!strict
-- Attendance rules on UTC day numbers. Pure logic; the table is in Shared.Defs.Attendance.

export type Stamps = { day: number, lastDay: number }
export type Defs = { Rewards: { number }, MaxFactor: number, FullLevel: number }

local DAY = 86400

local AttendanceMath = {}

function AttendanceMath.day(unixTime: number): number
	return math.floor(unixTime / DAY)
end

function AttendanceMath.secondsLeft(unixTime: number): number
	return DAY - math.floor(unixTime) % DAY
end

-- Week number of a UTC day; weeks start on Monday (day 0 was a Thursday).
function AttendanceMath.week(day: number): number
	return math.floor((day + 3) / 7)
end

-- A last stamp more than a day ahead cannot come from clock drift, so it does not block.
function AttendanceMath.claimable(stamps: Stamps, today: number): boolean
	return today > stamps.lastDay or stamps.lastDay > today + 1
end

-- Stamps to show in the current cycle. A full card counts as empty once the next stamp is due.
function AttendanceMath.shown(stamps: Stamps, today: number, size: number): number
	if stamps.day >= size and AttendanceMath.claimable(stamps, today) then
		return 0
	end
	return stamps.day
end

-- Takes today's stamp and returns its number, or nil when it was taken already.
-- Missed days do not reset the cycle.
function AttendanceMath.claim(stamps: Stamps, today: number, size: number): number?
	if not AttendanceMath.claimable(stamps, today) then
		return nil
	end
	stamps.day = AttendanceMath.shown(stamps, today, size) + 1
	stamps.lastDay = today
	return stamps.day
end

function AttendanceMath.levelFactor(defs: Defs, level: number): number
	local share = math.clamp((level - 1) / (defs.FullLevel - 1), 0, 1)
	return 1 + (defs.MaxFactor - 1) * share
end

function AttendanceMath.reward(defs: Defs, stamp: number, level: number, bonus: number): number
	local base = defs.Rewards[stamp] or 0
	return math.floor(base * AttendanceMath.levelFactor(defs, level) * bonus + 0.5)
end

return AttendanceMath
