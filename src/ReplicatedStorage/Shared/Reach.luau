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

-- When and how high a launch peaks if the feet can rise at most `room`.
-- A head that hits the ceiling loses all vertical speed there and falls.
local function peak(v0: number, gravity: number, room: number): (number, number)
	local height = math.min(v0 * v0 / (2 * gravity), room)
	return (v0 - math.sqrt(math.max(v0 * v0 - 2 * gravity * height, 0))) / gravity, height
end

-- Air time under a ceiling. With `dash` (dash itself excluded) the dash zeroes vertical speed at
-- the best moment: s seconds after the peak gives s + sqrt(f*f - s*s), at most sqrt(2)*f.
local function airTimeUnder(v0: number, dy: number, gravity: number, room: number, dash: boolean): number?
	local time, height = peak(v0, gravity, room)
	local fall = height - dy
	if fall < -EPSILON then
		return nil
	end
	return time + (if dash then math.sqrt(2) else 1) * math.sqrt(2 * math.max(fall, 0) / gravity)
end

-- Longest air time with a second jump, over every moment from the first peak on.
local function doubleAirTime(dy: number, move: Move, dash: boolean, room: number): number?
	local g = move.Gravity
	local v2 = Reach.jumpVelocity(move.DoubleJumpHeight, g)
	local apex, top = peak(Reach.jumpVelocity(move.JumpHeight, g), g, room)
	local drop = top - (dy - move.DoubleJumpHeight)
	if drop < -EPSILON then
		return nil
	end
	local longest = math.sqrt(2 * math.max(drop, 0) / g)
	local best: number? = nil
	for i = 0, SWEEP_STEPS do
		local after = longest * i / SWEEP_STEPS
		local t = apex + after
		local height = top - g * after * after / 2
		local rest = airTimeUnder(v2, dy - height, g, room - height, dash)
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
-- `room` is how far the feet can rise above the takeoff before the head hits a ceiling.
function Reach.maxDistance(kind: string, dy: number, move: Move, power: number?, room: number?): number
	local g = move.Gravity
	local free = room or math.huge
	if free < -EPSILON or dy > math.min(Reach.maxRise(kind, move, power), free) + EPSILON then
		return 0
	end
	free = math.max(free, 0)
	local function air(height: number, dash: boolean): number
		return airTimeUnder(Reach.jumpVelocity(height, g), dy, g, free, dash) or 0
	end
	if kind == "walk" then
		return math.huge
	elseif kind == "dash" then
		return move.DashDistance + move.Speed * (Reach.airTime(0, dy, g) or 0)
	elseif kind == "jump" then
		return move.Speed * air(move.JumpHeight, false)
	elseif kind == "double" then
		return move.Speed * (doubleAirTime(dy, move, false, free) or 0)
	elseif kind == "dashjump" then
		return move.DashDistance + move.Speed * air(move.JumpHeight, true)
	elseif kind == "doubledash" then
		return move.DashDistance + move.Speed * (doubleAirTime(dy, move, true, free) or 0)
	elseif kind == "wall" then
		local speed = move.WallKickHorizontal / (2 * Reach.jumpVelocity(move.WallKickVertical, g) / g)
		return speed * air(move.WallKickVertical, false)
	elseif kind == "bounce" then
		return move.Speed * air(power or 0, false)
	end
	error("unknown hop kind: " .. kind)
end

-- Share of the max reach a hop needs. Above 1 means it cannot be made.
function Reach.use(hop: Hop, move: Move, room: number?): number
	local dx, dz = hop.to.X - hop.from.X, hop.to.Z - hop.from.Z
	local dy = hop.to.Y - hop.from.Y
	local rise = Reach.maxRise(hop.kind, move, hop.power)
	if dy > rise + EPSILON then
		return if rise > 0 then dy / rise else math.huge
	end
	if room and math.max(dy, 0) > room + EPSILON then
		return math.huge
	end
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance < EPSILON then
		return 0
	end
	local reach = Reach.maxDistance(hop.kind, dy, move, hop.power, room)
	return if reach > 0 then distance / reach else math.huge
end

return Reach
