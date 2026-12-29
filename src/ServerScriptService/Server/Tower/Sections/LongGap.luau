--!strict
-- Long gaps: wider than a plain jump, crossed with the double jump.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.LongGap

local LongGap = { Id = "LongGap", Tag = "double" }

local function makePlan(ctx: Validator.Context): Path.Plan
	local tier = ctx.tier
	local groups: { { Path.Step } } = {}
	for i = 1, SHAPE.Count[tier] do
		groups[i] = { Path.step(ctx, SHAPE, "double", Path.range(ctx, SHAPE.Rise)) }
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function LongGap.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return LongGap
