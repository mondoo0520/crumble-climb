--!strict
-- Vanish pads: platforms that come and go, one or two in a row between fixed ones.
-- Fairness: each row starts from a fixed platform, and the pads of a row appear one after the other.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.VanishPads

local VanishPads = { Id = "VanishPads", Tag = "basic", Moving = true }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng, tier = ctx.rng, ctx.tier
	local groups: { { Path.Step } } = {}
	local period = SHAPE.Period[tier]
	for i, count in SHAPE.Groups[tier] do
		local phase = rng:NextNumber(0, 1)
		groups[i] = {}
		for k = 1, count do
			local step = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.Rise))
			step.vanish = { period = period, on = SHAPE.On[tier], phase = phase - (k - 1) * SHAPE.Follow / period }
			groups[i][k] = step
		end
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function VanishPads.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return VanishPads
