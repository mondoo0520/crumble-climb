--!strict
-- Chimney: vertical shafts climbed by kicking off two facing walls in turn.

local SteppingStones = require(script.Parent.SteppingStones)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = {
	Size = { { 7, 8 }, { 6, 7 }, { 5, 6 } }, -- platform width per tier
	-- Each frame lists its shafts. Every shaft is taller than a double jump (13.2).
	Frames = {
		{ shafts = { { lead = 4, kicks = 5, kickRise = 4.5 } } }, -- one tall shaft
		{ shafts = { { lead = 4, kicks = 3, kickRise = 4.6 } } }, -- a shorter one, more jumps
		{ shafts = { { lead = 4.4, kicks = 2, kickRise = 4.9 }, { lead = 4.4, kicks = 2, kickRise = 4.9 } } }, -- twins
	},
	JumpRise = 2.8, -- average height of the plain jumps
	JumpJitter = 0.2,
	SpiralRadius = { 13, 18 },
	LaneReach = 16,
}

local Chimney = { Id = "Chimney", Tag = "wall" }

local function makePlan(ctx: Validator.Context): SteppingStones.Plan
	local rng = ctx.rng
	local range = SHAPE.Size[ctx.tier]
	local shafts = SHAPE.Frames[rng:NextInteger(1, #SHAPE.Frames)].shafts
	local rest = ctx.goal.Y - ctx.start.Y
	for _, shaft in shafts do
		rest -= shaft.lead + shaft.kicks * shaft.kickRise
	end

	-- One jump leads into each shaft and one lands on the goal.
	local jumps = math.max(#shafts + 1, math.floor(rest / SHAPE.JumpRise + 0.5))
	local steps: { SteppingStones.Step } = {}
	for i, rise in SteppingStones.split(ctx, rest, jumps, SHAPE.JumpJitter) do
		steps[i] = { kind = "jump", rise = rise, size = rng:NextNumber(range[1], range[2]) }
	end
	local first = rng:NextInteger(1, jumps - #shafts)
	for i, shaft in shafts do
		steps[first + i - 1].shaft = shaft
	end

	local flip = rng:NextInteger(0, 1) == 1
	local radius = rng:NextNumber(SHAPE.SpiralRadius[1], SHAPE.SpiralRadius[2])
	local path = if rng:NextInteger(1, 2) == 1
		then SteppingStones.paths.spiral(ctx, radius, 0, flip)
		else SteppingStones.paths.zigzag(ctx, 2, SHAPE.LaneReach, flip)
	return { steps = steps, path = path, shape = "box" }
end

function Chimney.layout(ctx: Validator.Context): Validator.Layout
	return SteppingStones.climb(ctx, function(): SteppingStones.Plan
		return makePlan(ctx)
	end)
end

return Chimney
