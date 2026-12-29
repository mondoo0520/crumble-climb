--!strict
-- Checks a section layout: bounds, keep-out zones, hop chain, reach, part count, headroom.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)

export type Kinetic = {
	type: string,
	period: number,
	phase: number,
	offset: Vector3?,
	axis: Vector3?,
	on: number?,
}
export type Element = {
	kind: string,
	shape: string, -- a cylinder stands upright: size = (diameter, height, diameter)
	pos: Vector3,
	size: Vector3,
	rot: Vector3?,
	kinetic: Kinetic?,
	power: number?,
	wallId: number?,
}
export type Hop = Reach.Hop
export type Layout = { elements: { Element }, hops: { Hop } }
export type Rng = {
	NextNumber: (self: Rng, min: number, max: number) -> number,
	NextInteger: (self: Rng, min: number, max: number) -> number,
}
export type Context = {
	rng: Rng,
	tier: number,
	start: Vector3,
	goal: Vector3,
	move: Reach.Move,
	validate: { MaxUse: number, TierUse: { { number } }, [string]: any },
}

-- Fixed pieces and tolerances from the contract (section 2) that Config does not hold.
local FIXED = {
	StartSize = Vector3.new(10, 0.4, 10),
	GoalSize = Vector3.new(12, 1, 12),
	HoleClearHeight = 8, -- keep-out above the entry hole
	GoalClearOffset = 1, -- keep-out above the goal starts this far over its top
	Headroom = 6, -- free space above a platform
	ChainHorizontal = 6,
	ChainVertical = 1,
	OnSurface = 0.5, -- how far a hop end may be from the surface it names
}
local EPSILON = 0.01

local Validator = {}

-- The two pads the builder adds, as elements, so other code can measure against them.
function Validator.startPad(ctx: Context): Element
	local size = FIXED.StartSize
	return { kind = "platform", shape = "box", pos = ctx.start - Vector3.new(0, size.Y / 2, 0), size = size }
end

function Validator.goalPad(ctx: Context): Element
	local size = FIXED.GoalSize
	return { kind = "platform", shape = "box", pos = ctx.goal - Vector3.new(0, size.Y / 2, 0), size = size }
end

-- Axis-aligned box of an element, including the full travel of a mover.
-- Rotation order matches CFrame.Angles. Spinners are measured at rest.
function Validator.bounds(e: Element): (Vector3, Vector3)
	local hx, hy, hz = e.size.X / 2, e.size.Y / 2, e.size.Z / 2
	local rot = e.rot
	if rot then
		local cx, sx = math.cos(math.rad(rot.X)), math.sin(math.rad(rot.X))
		local cy, sy = math.cos(math.rad(rot.Y)), math.sin(math.rad(rot.Y))
		local cz, sz = math.cos(math.rad(rot.Z)), math.sin(math.rad(rot.Z))
		local abs = math.abs
		hx, hy, hz =
			abs(cy * cz) * hx + abs(cy * sz) * hy + abs(sy) * hz,
			abs(cx * sz + cz * sx * sy) * hx + abs(cx * cz - sx * sy * sz) * hy + abs(cy * sx) * hz,
			abs(sx * sz - cx * cz * sy) * hx + abs(cz * sx + cx * sy * sz) * hy + abs(cx * cy) * hz
	end
	local half = Vector3.new(hx, hy, hz)
	local low, high = e.pos - half, e.pos + half
	local kinetic = e.kinetic
	if kinetic and kinetic.type == "mover" and kinetic.offset then
		local o = kinetic.offset
		low += Vector3.new(math.min(o.X, 0), math.min(o.Y, 0), math.min(o.Z, 0))
		high += Vector3.new(math.max(o.X, 0), math.max(o.Y, 0), math.max(o.Z, 0))
	end
	return low, high
end

local function overlaps(lowA: Vector3, highA: Vector3, lowB: Vector3, highB: Vector3): boolean
	return lowA.X < highB.X - EPSILON
		and lowB.X < highA.X - EPSILON
		and lowA.Y < highB.Y - EPSILON
		and lowB.Y < highA.Y - EPSILON
		and lowA.Z < highB.Z - EPSILON
		and lowB.Z < highA.Z - EPSILON
end

type Box = { low: Vector3, high: Vector3, kind: string, name: string }

local function within(p: Vector3, box: Box, bottom: number, slack: number): boolean
	return p.X >= box.low.X - slack
		and p.X <= box.high.X + slack
		and p.Z >= box.low.Z - slack
		and p.Z <= box.high.Z + slack
		and p.Y >= bottom - slack
		and p.Y <= box.high.Y + slack
end

-- A platform is touched on its top, a wall anywhere on its surface.
local function touches(p: Vector3, box: Box): boolean
	if box.kind == "hazard" then
		return false
	end
	return within(p, box, if box.kind == "wall" then box.low.Y else box.high.Y, FIXED.OnSurface)
end

local function supported(p: Vector3, boxes: { Box }): boolean
	local half = Config.Tower.FloorSize / 2
	if math.abs(p.Y) <= FIXED.OnSurface and math.abs(p.X) <= half and math.abs(p.Z) <= half then
		return true -- the floor plate itself
	end
	for _, box in boxes do
		if touches(p, box) then
			return true
		end
	end
	return false
end

function Validator.check(layout: Layout, ctx: Context): (boolean, { string })
	local problems: { string } = {}
	local function report(format: string, ...: any)
		table.insert(problems, string.format(format, ...))
	end

	local tower = Config.Tower
	local half = tower.FloorSize / 2
	local holeHalf = tower.HoleSize / 2
	local hole = tower.HoleLocal
	local holeLow = Vector3.new(hole.X - holeHalf, 0, hole.Z - holeHalf)
	local holeHigh = Vector3.new(hole.X + holeHalf, FIXED.HoleClearHeight, hole.Z + holeHalf)
	local goalLow = ctx.goal + Vector3.new(-FIXED.GoalSize.X / 2, FIXED.GoalClearOffset, -FIXED.GoalSize.Z / 2)
	local goalHigh = Vector3.new(ctx.goal.X + FIXED.GoalSize.X / 2, tower.FloorHeight, ctx.goal.Z + FIXED.GoalSize.Z / 2)

	-- Bounds and keep-out zones.
	local boxes: { Box } = {}
	for i, e in layout.elements do
		local low, high = Validator.bounds(e)
		table.insert(boxes, { low = low, high = high, kind = e.kind, name = `element {i}` })
		if
			low.X < -half - EPSILON
			or high.X > half + EPSILON
			or low.Z < -half - EPSILON
			or high.Z > half + EPSILON
			or low.Y < -EPSILON
			or high.Y > tower.UsableHeight + EPSILON
		then
			report("element %d is outside the usable space", i)
		end
		if overlaps(low, high, holeLow, holeHigh) then
			report("element %d blocks the entry hole", i)
		end
		if overlaps(low, high, goalLow, goalHigh) then
			report("element %d blocks the space above the goal", i)
		end
	end
	local budget = tower.MaxPartsPerFloor / 2
	if #layout.elements > budget then
		report("%d elements, limit is %d", #layout.elements, budget)
	end

	local startLow, startHigh = Validator.bounds(Validator.startPad(ctx))
	local goalPadLow, goalPadHigh = Validator.bounds(Validator.goalPad(ctx))
	local startBox: Box = { low = startLow, high = startHigh, kind = "platform", name = "start pad" }
	local goalBox: Box = { low = goalPadLow, high = goalPadHigh, kind = "platform", name = "goal platform" }
	table.insert(boxes, startBox)
	table.insert(boxes, goalBox)

	-- Nothing may cut into a platform or sit in the space above it. Walls may stand beside one.
	for i, box in boxes do
		if box.kind ~= "platform" and box.kind ~= "bouncer" then
			continue
		end
		local clearHigh = box.high + Vector3.new(0, FIXED.Headroom, 0)
		for j, other in boxes do
			if i == j then
				continue
			end
			local limit = if other.kind == "wall" then box.high else clearHigh
			if overlaps(box.low, limit, other.low, other.high) then
				report("%s blocks %s", other.name, box.name)
			end
		end
	end

	-- Hop chain and reach.
	local hops = layout.hops
	if #hops == 0 then
		report("no hops")
		return false, problems
	end
	if not touches(hops[1].from, startBox) then
		report("first hop does not leave the start pad")
	end
	if not touches(hops[#hops].to, goalBox) then
		report("last hop does not land on the goal platform")
	end
	for i, hop in hops do
		if not supported(hop.from, boxes) then
			report("hop %d starts in the air", i)
		end
		if not supported(hop.to, boxes) then
			report("hop %d ends in the air", i)
		end
		local use = Reach.use(hop, ctx.move)
		if not (use <= ctx.validate.MaxUse) then
			report("hop %d (%s) uses %.2f of the max reach", i, hop.kind, use)
		end
		if hop.kind == "walk" then
			local steps = math.ceil((hop.to - hop.from).Magnitude)
			for s = 1, steps - 1 do
				if not supported(hop.from:Lerp(hop.to, s / steps), boxes) then
					report("hop %d walks over a gap", i)
					break
				end
			end
		end
		local after = hops[i + 1]
		if after then
			local d = after.from - hop.to
			if math.sqrt(d.X * d.X + d.Z * d.Z) > FIXED.ChainHorizontal or math.abs(d.Y) > FIXED.ChainVertical then
				report("hop %d does not connect to hop %d", i, i + 1)
			end
		end
	end
	return #problems == 0, problems
end

return Validator
