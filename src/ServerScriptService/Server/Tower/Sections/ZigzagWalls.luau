--!strict
-- Zigzag walls: short staggered walls, kicked across and up in turn.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.ZigzagWalls

local ZigzagWalls = { Id = "ZigzagWalls", Tag = "wall" }

local function makePlan(ctx: Validator.Context): Path.Plan
	local tier = ctx.tier
	local groups: { { Path.Step } } = {}
	local step = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.EntryRise))
	step.shaft = {
		lead = SHAPE.LeadHeight,
		kicks = SHAPE.Kicks[tier],
		kickRise = SHAPE.KickRise,
		stagger = SHAPE.Stagger[tier],
	}
	groups[1] = { step }
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function ZigzagWalls.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return ZigzagWalls
