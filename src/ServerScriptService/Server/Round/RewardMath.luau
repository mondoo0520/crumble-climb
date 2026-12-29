--!strict
-- Coin amounts. Pure logic. Only Services.Reward turns these into coins.

export type RewardConfig = {
	FloorBase: number,
	FloorStep: number,
	Finish: number,
	Place: { number },
	GhostFactor: number,
}

local RewardMath = {}

local function round(value: number): number
	return math.floor(value + 0.5)
end

-- Base coins for clearing floor n.
function RewardMath.floor(config: RewardConfig, n: number, ghost: boolean): number
	local base = config.FloorBase + config.FloorStep * n
	return round(if ghost then base * config.GhostFactor else base)
end

-- Extra coins for the first few finishers, 0 for everyone else.
function RewardMath.place(config: RewardConfig, place: number): number
	return config.Place[place] or 0
end

-- Applies a multiplier to a base amount. Returns the total and the part above the base.
-- Bad input grants nothing extra; a multiplier can never take coins away.
function RewardMath.apply(base: number, multiplier: number): (number, number)
	if base ~= base or base <= 0 or base == math.huge then
		return 0, 0
	end
	local whole = round(base)
	if multiplier ~= multiplier or multiplier < 1 or multiplier == math.huge then
		multiplier = 1
	end
	local total = round(whole * multiplier)
	return total, total - whole
end

return RewardMath
