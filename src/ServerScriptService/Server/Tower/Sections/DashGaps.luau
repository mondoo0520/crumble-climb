--!strict
-- Dash gaps: gaps wider than a plain jump, crossed by a dash or a jump plus air dash.

local SteppingStones = require(script.Parent.SteppingStones)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = {
	Size = { { 7, 8.5 }, { 6, 7 }, { 5, 6 } }, -- platform width per tier
	Dashes = { 2, 3 },
	DashJumpRise = { 2, 3.5 },
	LeadJumps = 2, -- climb out of plain-jump range of the floor before the first dash
	LeadRise = { 3.8, 4.5 },
	JumpRise = 3.6, -- average height of the plain jumps between dashes
	JumpJitter = 0.15,
	SpiralRadius = { 16, 19 },
	Lanes = { 3, 5 },
	LaneReach = 18,
}

local DashGaps = { Id = "DashGaps", Tag = "dash" }

local function makePlan(ctx: Validator.Context): SteppingStones.Plan
	local rng = ctx.rng
	local range = SHAPE.Size[ctx.tier]
	local function step(kind: string, rise: number): SteppingStones.Step
		return { kind = kind, rise = rise, size = rng:NextNumber(range[1], range[2]) }
	end

	local rest = ctx.goal.Y - ctx.start.Y
	local steps: { SteppingStones.Step } = {}
	for i = 1, SHAPE.LeadJumps do
		local rise = rng:NextNumber(SHAPE.LeadRise[1], SHAPE.LeadRise[2])
		steps[i] = step("jump", rise)
		rest -= rise
	end
	local dashes: { SteppingStones.Step } = {}
	for i = 1, rng:NextInteger(SHAPE.Dashes[1], SHAPE.Dashes[2]) do
		if rng:NextInteger(0, 1) == 0 then
			dashes[i] = step("dash", 0)
		else
			local rise = rng:NextNumber(SHAPE.DashJumpRise[1], SHAPE.DashJumpRise[2])
			dashes[i] = step("dashjump", rise)
			rest -= rise
		end
	end

	-- Every dash is followed by at least one jump, which also gives the cooldown time to pass.
	local jumps = math.max(#dashes, math.floor(rest / SHAPE.JumpRise + 0.5))
	local given = 0
	local rises = SteppingStones.split(ctx, rest, jumps, SHAPE.JumpJitter)
	for i, dash in dashes do
		table.insert(steps, dash)
		local upTo = math.floor(jumps * i / #dashes)
		for k = given + 1, upTo do
			table.insert(steps, step("jump", rises[k]))
		end
		given = upTo
	end

	local flip = rng:NextInteger(0, 1) == 1
	local radius = rng:NextNumber(SHAPE.SpiralRadius[1], SHAPE.SpiralRadius[2])
	local path = if rng:NextInteger(1, 2) == 1
		then SteppingStones.paths.spiral(ctx, radius, 1, flip)
		else SteppingStones.paths.zigzag(ctx, rng:NextInteger(SHAPE.Lanes[1], SHAPE.Lanes[2]), SHAPE.LaneReach, flip)
	return { steps = steps, path = path, shape = "box" }
end

function DashGaps.layout(ctx: Validator.Context): Validator.Layout
	return SteppingStones.climb(ctx, function(): SteppingStones.Plan
		return makePlan(ctx)
	end)
end

return DashGaps
