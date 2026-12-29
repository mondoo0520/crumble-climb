--!strict
-- High steps: ledges taller than one jump, so each needs the double jump.

local SteppingStones = require(script.Parent.SteppingStones)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = {
	Size = { { 7.5, 9 }, { 6.5, 7.5 }, { 5.5, 6.5 } }, -- platform width per tier
	Ledges = 3,
	LedgeRise = { 1.08, 1.2 }, -- ledge height as a share of the plain jump height
	JumpRise = 3.2, -- average height of the plain jumps in between
	JumpJitter = 0.2,
	TailJumps = 2, -- the climb ends with plain jumps: no room under the ceiling for a double
	SpiralRadius = { 14, 18 },
	Lanes = { 2, 3 },
	LaneReach = 16,
}

local HighSteps = { Id = "HighSteps", Tag = "double" }

local function makePlan(ctx: Validator.Context): SteppingStones.Plan
	local rng = ctx.rng
	local range = SHAPE.Size[ctx.tier]
	local function step(kind: string, rise: number): SteppingStones.Step
		return { kind = kind, rise = rise, size = rng:NextNumber(range[1], range[2]) }
	end

	local steps: { SteppingStones.Step } = {}
	local rest = ctx.goal.Y - ctx.start.Y
	for i = 1, SHAPE.Ledges do
		local rise = ctx.move.JumpHeight * rng:NextNumber(SHAPE.LedgeRise[1], SHAPE.LedgeRise[2])
		steps[i] = step("double", rise)
		rest -= rise
	end
	local count = math.max(SHAPE.TailJumps, math.floor(rest / SHAPE.JumpRise + 0.5))
	for i, rise in SteppingStones.split(ctx, rest, count, SHAPE.JumpJitter) do
		local jump = step("jump", rise)
		if i <= SHAPE.TailJumps then
			table.insert(steps, jump)
		else
			table.insert(steps, rng:NextInteger(1, SHAPE.Ledges), jump)
		end
	end

	local flip = rng:NextInteger(0, 1) == 1
	local radius = rng:NextNumber(SHAPE.SpiralRadius[1], SHAPE.SpiralRadius[2])
	local path = if rng:NextInteger(1, 2) == 1
		then SteppingStones.paths.spiral(ctx, radius, 0, flip)
		else SteppingStones.paths.zigzag(ctx, rng:NextInteger(SHAPE.Lanes[1], SHAPE.Lanes[2]), SHAPE.LaneReach, flip)
	return { steps = steps, path = path, shape = "box" }
end

function HighSteps.layout(ctx: Validator.Context): Validator.Layout
	return SteppingStones.climb(ctx, function(): SteppingStones.Plan
		return makePlan(ctx)
	end)
end

return HighSteps
