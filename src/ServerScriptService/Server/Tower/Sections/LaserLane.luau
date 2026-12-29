--!strict
-- Laser lane: dash gaps crossed by rows of beams that switch on and off.
-- Fairness: beams only stand in the gap, so both platforms are safe places to watch them.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.LaserLane

local LaserLane = { Id = "LaserLane", Tag = "dash", Moving = true }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng, tier = ctx.rng, ctx.tier
	local groups: { { Path.Step } } = {}
	for i = 1, SHAPE.Count[tier] do
		local step = Path.step(ctx, SHAPE, "dash", 0)
		local phase = rng:NextNumber(0, 1)
		local rows = SHAPE.Gates[tier]
		local boxes: { Validator.Element } = {}
		for row = 1, rows do
			for _, height in SHAPE.BeamHeights do
				table.insert(boxes, {
					kind = "hazard",
					shape = "box",
					pos = Vector3.new(0, height, (row - (rows + 1) / 2) * SHAPE.GateSpacing),
					size = Vector3.new(step.size + 2 * SHAPE.BeamOver, SHAPE.BeamThickness, SHAPE.BeamThickness),
					kinetic = {
						type = "vanish",
						period = SHAPE.Period[tier],
						on = SHAPE.On[tier],
						phase = phase - (row - 1) * SHAPE.GateLag,
					},
				})
			end
		end
		step.gate = { boxes = boxes }
		groups[i] = { step }
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function LaserLane.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return LaserLane
