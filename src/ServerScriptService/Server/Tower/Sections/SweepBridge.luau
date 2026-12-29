--!strict
-- Sweep bridge: a narrow bridge with tall bars swinging across it.
-- Fairness: safe pockets. No bar ever reaches the stretch between two bars or the platforms
-- at both ends. The bars are too tall to jump.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.SweepBridge

local SweepBridge = { Id = "SweepBridge", Tag = "basic", Moving = true }

local function makePlan(ctx: Validator.Context): Path.Plan
	local tier = ctx.tier
	local groups: { { Path.Step } } = {}
	for i = 1, SHAPE.Count[tier] do
		local step = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.Rise))
		step.bridge = {
			width = SHAPE.Width[tier],
			bars = SHAPE.Bars[tier],
			margin = SHAPE.Margin,
			pocket = SHAPE.Pocket,
			bar = Vector3.new(SHAPE.BarThickness, SHAPE.BarHeight, SHAPE.BarLength),
			lift = SHAPE.BarLift,
			swing = SHAPE.Width[tier] / 2 + SHAPE.BarOver,
			period = SHAPE.Period[tier],
		}
		groups[i] = { step }
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function SweepBridge.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return SweepBridge
