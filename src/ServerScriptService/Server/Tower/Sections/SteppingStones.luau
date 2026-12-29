--!strict
-- Stepping stones: plain jumps only.

local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = {
	Size = { { 8, 9 }, { 5, 6 }, { 4, 5 } }, -- platform width per tier
	Rise = { 2.6, 3.4 }, -- average height per jump
	RiseJitter = 0.25,
	SpiralRadius = { 15, 18 },
	RingRadius = { 11, 13 },
	Lanes = { 3, 4 },
	LaneReach = 17,
}

local SteppingStones = { Id = "SteppingStones", Tag = "basic" }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng = ctx.rng
	local climb = ctx.goal.Y - ctx.start.Y
	local count = math.floor(climb / rng:NextNumber(SHAPE.Rise[1], SHAPE.Rise[2]) + 0.5)
	local size = SHAPE.Size[ctx.tier]
	local steps: { Path.Step } = {}
	for i, rise in Path.split(ctx, climb, count, SHAPE.RiseJitter) do
		steps[i] = { kind = "jump", rise = rise, size = rng:NextNumber(size[1], size[2]) }
	end

	local frame = rng:NextInteger(1, 3)
	local flip = rng:NextInteger(0, 1) == 1
	local path: Path.Path
	if frame == 1 then
		path = Path.paths.spiral(ctx, rng:NextNumber(SHAPE.SpiralRadius[1], SHAPE.SpiralRadius[2]), 1, flip)
	elseif frame == 2 then
		path = Path.paths.zigzag(ctx, rng:NextInteger(SHAPE.Lanes[1], SHAPE.Lanes[2]), SHAPE.LaneReach, flip)
	else
		path = Path.paths.spiral(ctx, rng:NextNumber(SHAPE.RingRadius[1], SHAPE.RingRadius[2]), 1, flip)
	end
	return { steps = steps, path = path, shape = if rng:NextInteger(0, 1) == 1 then "cylinder" else "box" }
end

function SteppingStones.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return SteppingStones
