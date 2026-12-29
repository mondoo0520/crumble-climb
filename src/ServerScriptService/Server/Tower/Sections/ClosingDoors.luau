--!strict
-- Closing doors: a doorway in the middle of a dash gap that opens and shuts on a period.
-- Fairness: the platform in front is out of the door's reach, so a player can wait for it to open.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Path = require(script.Parent.Parent.Path)
local Validator = require(script.Parent.Parent.Validator)

local SHAPE = Config.Sections.ClosingDoors

local ClosingDoors = { Id = "ClosingDoors", Tag = "dash", Moving = true }

local function makePlan(ctx: Validator.Context): Path.Plan
	local rng, tier = ctx.rng, ctx.tier
	local groups: { { Path.Step } } = {}
	for i = 1, SHAPE.Count[tier] do
		local step = Path.step(ctx, SHAPE, "dash", 0)
		local half = step.size / 2 + SHAPE.DoorOver
		local period, phase = SHAPE.Period[tier], rng:NextNumber(0, 1)
		local boxes: { Validator.Element } = {}
		local function panel(x: number, width: number, offset: Vector3)
			table.insert(boxes, {
				kind = "hazard",
				shape = "box",
				pos = Vector3.new(x, SHAPE.DoorHeight / 2, 0),
				size = Vector3.new(width, SHAPE.DoorHeight, SHAPE.DoorThickness),
				kinetic = { type = "mover", offset = offset, period = period, phase = phase },
			})
		end
		if rng:NextInteger(0, 1) == 0 then
			panel(-half / 2, half, Vector3.new(-SHAPE.SlideTravel, 0, 0))
			panel(half / 2, half, Vector3.new(SHAPE.SlideTravel, 0, 0))
		else
			panel(0, 2 * half, Vector3.new(0, SHAPE.LiftTravel, 0))
		end
		step.gate = { boxes = boxes }
		groups[i] = { step }
	end
	return { steps = Path.mix(ctx, SHAPE, groups), path = Path.route(ctx, SHAPE), shape = "box" }
end

function ClosingDoors.layout(ctx: Validator.Context): Validator.Layout
	return Path.climb(ctx, function(): Path.Plan
		return makePlan(ctx)
	end)
end

return ClosingDoors
