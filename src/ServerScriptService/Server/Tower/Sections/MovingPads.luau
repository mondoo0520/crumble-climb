--!strict
-- Moving pads: platforms that slide back and forth, with a fixed one after each.
-- Fairness: a pad is reached at one end of its slide and left at the other; both ends are slow.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.MovingPads

local MovingPads = { Id = "MovingPads", Tag = "basic", Moving = true }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng, tier = ctx.rng, ctx.tier
	local groups: { { Path.Step } } = {}
	for i = 1, SHAPE.Count[tier] do
		local step = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.Rise))
		step.mover = {
			travel = Path.range(ctx, SHAPE.Travel[tier]),
			period = SHAPE.Period[tier],
			phase = rng:NextNumber(0, 1),
		}
		groups[i] = { step }
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function MovingPads.layout(ctx: Validator.Context): Validator.Layout
	local layout: Validator.Layout = { elements = {}, hops = {} }
	for _ = 1, Config.Validate.Retries do
		layout = Path.climb(ctx, function(): Path.Plan
			return makePlan(ctx)
		end)
		if Validator.timing(layout, ctx) < math.huge then
			break -- at least one slide goes out of reach, so the timing matters
		end
	end
	return layout
end

return MovingPads
