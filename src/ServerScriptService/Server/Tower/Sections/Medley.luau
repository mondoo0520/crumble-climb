--!strict
-- Medley: one double jump gap, one dash gap and one wall-kick shaft, in random order.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.Medley

local Medley = { Id = "Medley", Tag = "mixed" }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng = ctx.rng
	local groups: { { Path.Step } } = {}
	local double = Path.step(ctx, SHAPE, "double", Path.range(ctx, SHAPE.DoubleRise))
	local shaft = Path.step(ctx, SHAPE, "jump", Path.range(ctx, SHAPE.EntryRise))
	shaft.shaft = { lead = SHAPE.LeadHeight, kicks = SHAPE.Kicks, kickRise = SHAPE.KickRise }
	for _, step in { double, Path.step(ctx, SHAPE, "dash", 0), shaft } do
		table.insert(groups, rng:NextInteger(1, #groups + 1), { step })
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function Medley.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return Medley
