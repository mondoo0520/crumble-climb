--!strict
-- Spin bars: discs with a slowly turning bar between plain platforms.
-- Fairness: a plain jump clears the bar, and the platform before each disc is out of its reach.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.SpinBars

local SpinBars = { Id = "SpinBars", Tag = "basic", Moving = true }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng, tier = ctx.rng, ctx.tier
	local groups: { { Path.Step } } = {}
	for i = 1, SHAPE.Count[tier] do
		local step = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.Rise))
		local width = SHAPE.DiscSize[tier]
		step.size = width
		step.bar = {
			size = Vector3.new(width + SHAPE.BarOver, SHAPE.BarThickness, SHAPE.BarThickness),
			lift = SHAPE.BarLift,
			period = SHAPE.Period[tier],
			phase = rng:NextNumber(0, 1),
			crossStep = SHAPE.CrossStep,
		}
		groups[i] = { step }
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function SpinBars.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return SpinBars
