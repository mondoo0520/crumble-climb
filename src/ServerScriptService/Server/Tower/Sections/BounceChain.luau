--!strict
-- Bounce chain: bouncers that throw the player to the next bouncer or platform.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.BounceChain

local BounceChain = { Id = "BounceChain", Tag = "mixed" }

local function makePlan(ctx: Validator.Context): Path.Plan
	local tier = ctx.tier
	local groups: { { Path.Step } } = {}
	for i, count in SHAPE.Groups[tier] do
		local power: number? = nil
		groups[i] = {}
		for _ = 1, count do
			local step = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.EntryRise))
			if power then
				step.kind, step.power, step.rise = "bounce", power, Path.range(ctx, SHAPE.BounceRise)
			end
			power = Path.range(ctx, SHAPE.Power)
			step.bouncer, step.size = power, SHAPE.BouncerSize[tier]
			table.insert(groups[i], step)
		end
		local last = Path.step(ctx, SHAPE, "bounce", Path.range(ctx, SHAPE.BounceRise))
		last.power = power
		table.insert(groups[i], last)
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function BounceChain.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return BounceChain
