--!strict
-- Movement ability math and rules. Pure logic: numbers in, results out.

export type Move = {
	Speed: number,
	JumpHeight: number,
	Gravity: number,
	DoubleJumpHeight: number,
	DashDistance: number,
	DashTime: number,
	AirDashes: number,
	WallKickHorizontal: number,
	WallKickVertical: number,
	[string]: number,
}
export type JumpAction = "ground" | "coyote" | "wall" | "double" | "buffer"

local Abilities = {}

local function launchSpeed(height: number, gravity: number): number
	return math.sqrt(2 * gravity * height)
end

function Abilities.groundJumpVelocity(move: Move): number
	return launchSpeed(move.JumpHeight, move.Gravity)
end

function Abilities.doubleJumpVelocity(move: Move): number
	return launchSpeed(move.DoubleJumpHeight, move.Gravity)
end

function Abilities.dashSpeed(move: Move): number
	return move.DashDistance / move.DashTime
end

-- Horizontal and vertical speed. The horizontal distance is covered when back at kick height.
function Abilities.wallKickVelocity(move: Move): (number, number)
	local vertical = launchSpeed(move.WallKickVertical, move.Gravity)
	return move.WallKickHorizontal * move.Gravity / (2 * vertical), vertical
end

-- What one jump press does. One press never triggers two moves.
function Abilities.chooseJump(airborne: boolean, inCoyote: boolean, hasWall: boolean, airJumpUsed: boolean): JumpAction
	if not airborne then
		return "ground"
	elseif inCoyote then
		return "coyote"
	elseif hasWall then
		return "wall"
	elseif not airJumpUsed then
		return "double"
	end
	return "buffer"
end

function Abilities.canDash(now: number, readyAt: number, airborne: boolean, airDashesUsed: number, move: Move): boolean
	return now >= readyAt and (not airborne or airDashesUsed < move.AirDashes)
end

-- Dash speed for the next step of dt seconds. The last step is scaled down so the
-- distance is the same at every frame rate. 0 means the dash is over.
function Abilities.dashStepSpeed(elapsed: number, dt: number, move: Move): number
	local remaining = move.DashTime - elapsed
	if remaining <= 1e-4 or dt <= 0 then
		return 0
	end
	return Abilities.dashSpeed(move) * math.min(1, remaining / dt)
end

return Abilities
