--!strict
-- Level from total xp. Pure logic; the curve is in Shared.Defs.Levels.

export type Curve = { Cap: number, First: number, Step: number }

local LevelMath = {}

-- Xp needed to go from this level to the next, 0 at the cap.
function LevelMath.need(curve: Curve, level: number): number
	if level >= curve.Cap then
		return 0
	end
	return curve.First + curve.Step * (level - 1)
end

-- Total xp at which this level is reached.
function LevelMath.total(curve: Curve, level: number): number
	local steps = math.clamp(level, 1, curve.Cap) - 1
	return curve.First * steps + curve.Step * steps * (steps - 1) / 2
end

-- Returns the level, the xp gathered in it and the xp it needs. Both are 0 at the cap.
function LevelMath.at(curve: Curve, xp: number): (number, number, number)
	local left = if xp == xp then math.max(0, xp) else 0
	local level = 1
	while level < curve.Cap do
		local need = LevelMath.need(curve, level)
		if left < need then
			return level, left, need
		end
		left -= need
		level += 1
	end
	return level, 0, 0
end

return LevelMath
