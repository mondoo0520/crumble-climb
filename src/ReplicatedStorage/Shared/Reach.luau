--!strict
-- Reach math for every move. Pure logic: ballistic arcs, no Roblox API calls.

export type Move = {
	Speed: number,
	JumpHeight: number,
	Gravity: number,
	DoubleJumpHeight: number,
	DashDistance: number,
	DashTime: number,
	WallKickHorizontal: number,
	WallKickVertical: number,
	[string]: number,
}
export type Hop = { from: Vector3, to: Vector3, kind: string, power: number? }

local SWEEP_STEPS = 120 -- resolution of the second-jump timing sweep
local EPSILON = 1e-6

local Reach = {}

function Reach.jumpVelocity(height: number, gravity: number): number
	return math.sqrt(2 * gravity * height)
end

-- Time until a body launched at v0 is back down at height dy. nil if it never gets that high.
function Reach.airTime(v0: number, dy: number, gravity: number): number?
	local square = v0 * v0 - 2 * gravity * dy
	if square < -EPSILON * gravity then
		return nil
	end
	return (v0 + math.sqrt(math.max(square, 0))) / gravity
end

-- Air time (dash itself excluded) when a dash zeroes vertical speed at the best moment.
-- Dashing s seconds after the apex gives s + sqrt(f*f - s*s), which peaks at sqrt(2)*f.
local function airTimeWithDash(v0: number, dy: number, gravity: number): number?
	local fall = v0 * v0 / (2 * gravity) - dy
	if fall < -EPSILON then
		return nil
	end
	return v0 / gravity + math.sqrt(2) * math.sqrt(2 * math.max(fall, 0) / gravity)
end

-- Longest air time with a second jump, over every moment from the first apex on.
local function doubleAirTime(dy: number, move: Move, dash: boolean): number?
	local g = move.Gravity
	local v1 = Reach.jumpVelocity(move.JumpHeight, g)
	local v2 = Reach.jumpVelocity(move.DoubleJumpHeight, g)
	local last = Reach.airTime(v1, dy - move.DoubleJumpHeight, g)
	if not last then
		return nil
	end
	local apex = v1 / g
	local finish = if dash then airTimeWithDash else Reach.airTime
	local best: number? = nil
	for i = 0, SWEEP_STEPS do
		local t = apex + (last - apex) * i / SWEEP_STEPS
		local height = v1 * t - g * t * t / 2
		local rest = finish(v2, dy - height, g)
		if rest and (best == nil or t + rest > best) then
			best = t + rest
		end
	end
	return best
end

-- Max height gain. `power` is the launch height of a bouncer.
function Reach.maxRise(kind: string, move: Move, power: number?): number
	if kind == "walk" or kind == "dash" then
		return 0
	elseif kind == "jump" or kind == "dashjump" then
		return move.JumpHeight
	elseif kind == "double" or kind == "doubledash" then
		return move.JumpHeight + move.DoubleJumpHeight
	elseif kind == "wall" then
		return move.WallKickVertical
	elseif kind == "bounce" then
		return power or 0
	end
	error("unknown hop kind: " .. kind)
end

-- Max horizontal reach at height difference dy. 0 if that height is out of reach.
-- "walk" means connected ground, so it has no limit unless it climbs.
function Reach.maxDistance(kind: string, dy: number, move: Move, power: number?): number
	local g = move.Gravity
	if dy > Reach.maxRise(kind, move, power) + EPSILON then
		return 0
	end
	if kind == "walk" then
		return math.huge
	elseif kind == "dash" then
		return move.DashDistance + move.Speed * (Reach.airTime(0, dy, g) or 0)
	elseif kind == "jump" then
		return move.Speed * (Reach.airTime(Reach.jumpVelocity(move.JumpHeight, g), dy, g) or 0)
	elseif kind == "double" then
		return move.Speed * (doubleAirTime(dy, move, false) or 0)
	elseif kind == "dashjump" then
		local air = airTimeWithDash(Reach.jumpVelocity(move.JumpHeight, g), dy, g) or 0
		return move.DashDistance + move.Speed * air
	elseif kind == "doubledash" then
		return move.DashDistance + move.Speed * (doubleAirTime(dy, move, true) or 0)
	elseif kind == "wall" then
		local v0 = Reach.jumpVelocity(move.WallKickVertical, g)
		local speed = move.WallKickHorizontal / (2 * v0 / g)
		return speed * (Reach.airTime(v0, dy, g) or 0)
	elseif kind == "bounce" then
		return move.Speed * (Reach.airTime(Reach.jumpVelocity(power or 0, g), dy, g) or 0)
	end
	error("unknown hop kind: " .. kind)
end

-- Share of the max reach a hop needs. Above 1 means it cannot be made.
function Reach.use(hop: Hop, move: Move): number
	local dx, dz = hop.to.X - hop.from.X, hop.to.Z - hop.from.Z
	local dy = hop.to.Y - hop.from.Y
	local rise = Reach.maxRise(hop.kind, move, hop.power)
	if dy > rise + EPSILON then
		return if rise > 0 then dy / rise else math.huge
	end
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance < EPSILON then
		return 0
	end
	local reach = Reach.maxDistance(hop.kind, dy, move, hop.power)
	return if reach > 0 then distance / reach else math.huge
end

return Reach
