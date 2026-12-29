--!strict
-- Checks a section layout: bounds, keep-out zones, hop chain, reach, part count, headroom,
-- and the timing windows of everything that moves.
-- A hop end on a mover is written for the mover at its base position (no offset).

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)
local TowerGeometry = require(Shared.TowerGeometry)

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

-- Free air a hop needs: a flat strip from a to b, between two heights.
export type Air = { ax: number, az: number, bx: number, bz: number, low: number, high: number, radius: number }

local EPSILON = 0.01

local Validator = {}

-- The fixed pieces the builder adds, as elements, so other code can measure against them.
function Validator.startPad(ctx: Context): Element
	local size = Config.Tower.StartSize
	return { kind = "platform", shape = "box", pos = ctx.start - Vector3.new(0, size.Y / 2, 0), size = size }
end

function Validator.goalPad(ctx: Context): Element
	local size = Config.Tower.GoalSize
	return { kind = "platform", shape = "box", pos = ctx.goal - Vector3.new(0, size.Y / 2, 0), size = size }
end

-- The pillar on the goal platform.
function Validator.exitStep(): Element
	return { kind = "platform", shape = "box", pos = Config.Tower.ExitStepLocal, size = Config.Tower.ExitStepSize }
end

-- How far feet at `y` can rise before the head hits the next floor's plate.
-- Holds everywhere but in the open shaft above the goal platform.
function Validator.room(y: number): number
	return Config.Tower.UsableHeight - Config.Tower.CharacterHeight - y
end

function Validator.hopAir(hop: Hop, move: Reach.Move, radius: number): Air
	local rise = math.min(Reach.maxRise(hop.kind, move, hop.power), math.max(Validator.room(hop.from.Y), 0))
	return {
		ax = hop.from.X,
		az = hop.from.Z,
		bx = hop.to.X,
		bz = hop.to.Z,
		low = math.min(hop.from.Y, hop.to.Y),
		high = math.max(hop.from.Y + rise, hop.to.Y) + Config.Tower.CharacterHeight,
		radius = radius,
	}
end

-- Whether an upright element sticks into the air of a hop.
function Validator.hits(air: Air, e: Element): boolean
	if e.pos.Y + e.size.Y / 2 <= air.low or e.pos.Y - e.size.Y / 2 >= air.high then
		return false
	end
	local t0, t1 = 0, 1
	local function slab(p: number, d: number, center: number, half: number): boolean
		if math.abs(d) < 1e-9 then
			return math.abs(p - center) < half
		end
		local u, v = (center - half - p) / d, (center + half - p) / d
		t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
		return t0 < t1
	end
	return slab(air.ax, air.bx - air.ax, e.pos.X, e.size.X / 2 + air.radius)
		and slab(air.az, air.bz - air.az, e.pos.Z, e.size.Z / 2 + air.radius)
end

-- Axis-aligned box of an element over its whole motion, or at its base position with `still`.
-- Rotation order matches CFrame.Angles. Spinners turn around the vertical axis.
function Validator.bounds(e: Element, still: boolean?): (Vector3, Vector3)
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
	local kinetic = if still then nil else e.kinetic
	if kinetic and kinetic.type == "spinner" then
		local radius = math.sqrt(e.size.X ^ 2 + e.size.Z ^ 2) / 2
		hx, hz = radius, radius
	end
	local half = Vector3.new(hx, hy, hz)
	local low, high = e.pos - half, e.pos + half
	if kinetic and kinetic.type == "mover" and kinetic.offset then
		local o = kinetic.offset
		low += Vector3.new(math.min(o.X, 0), math.min(o.Y, 0), math.min(o.Z, 0))
		high += Vector3.new(math.max(o.X, 0), math.max(o.Y, 0), math.max(o.Z, 0))
	end
	return low, high
end

-- The space an element ever takes up, as a plain upright box.
function Validator.swept(e: Element): Element
	local low, high = Validator.bounds(e)
	return { kind = e.kind, shape = "box", pos = (low + high) / 2, size = high - low }
end

local function overlaps(lowA: Vector3, highA: Vector3, lowB: Vector3, highB: Vector3): boolean
	return lowA.X < highB.X - EPSILON
		and lowB.X < highA.X - EPSILON
		and lowA.Y < highB.Y - EPSILON
		and lowB.Y < highA.Y - EPSILON
		and lowA.Z < highB.Z - EPSILON
		and lowB.Z < highA.Z - EPSILON
end

-- `low` and `high` cover the whole motion, `baseLow` and `baseHigh` the base position.
type Box = {
	low: Vector3,
	high: Vector3,
	baseLow: Vector3,
	baseHigh: Vector3,
	kind: string,
	name: string,
	element: Element,
}

local function boxOf(e: Element, name: string): Box
	local low, high = Validator.bounds(e)
	local baseLow, baseHigh = Validator.bounds(e, true)
	return { low = low, high = high, baseLow = baseLow, baseHigh = baseHigh, kind = e.kind, name = name, element = e }
end

local function isMover(e: Element): boolean
	return e.kinetic ~= nil and e.kinetic.type == "mover"
end

local function within(p: Vector3, box: Box, bottom: number, slack: number): boolean
	return p.X >= box.baseLow.X - slack
		and p.X <= box.baseHigh.X + slack
		and p.Z >= box.baseLow.Z - slack
		and p.Z <= box.baseHigh.Z + slack
		and p.Y >= bottom - slack
		and p.Y <= box.baseHigh.Y + slack
end

-- A platform is touched on its top, a wall anywhere on its surface.
local function touches(p: Vector3, box: Box): boolean
	if box.kind == "hazard" then
		return false
	end
	return within(p, box, if box.kind == "wall" then box.baseLow.Y else box.baseHigh.Y, Config.Validate.OnSurface)
end

-- The box a point rests on. The floor plate counts as support but has no box.
local function supportOf(p: Vector3, boxes: { Box }): (boolean, Box?)
	for _, box in boxes do
		if touches(p, box) then
			return true, box
		end
	end
	local half = Config.Tower.FloorSize / 2
	return math.abs(p.Y) <= Config.Validate.OnSurface and math.abs(p.X) <= half and math.abs(p.Z) <= half, nil
end

-- The open shaft above the goal platform, shrunk so the whole body fits in it.
local function inShaft(ctx: Context, p: Vector3): boolean
	local size, radius = Config.Tower.GoalSize, Config.Validate.BodyRadius
	return math.abs(p.X - ctx.goal.X) <= size.X / 2 - radius and math.abs(p.Z - ctx.goal.Z) <= size.Z / 2 - radius
end

-- Share of the max reach a hop needs, with the ceiling counted where there is one.
local function useOf(ctx: Context, hop: Hop): number
	if inShaft(ctx, hop.from) and inShaft(ctx, hop.to) then
		return Reach.use(hop, ctx.move)
	end
	return Reach.use(hop, ctx.move, Validator.room(hop.from.Y))
end

---- Timing ----

-- An element sampled over one cycle: where its center is relative to its base, how it is
-- turned, and whether it is there.
type Track = {
	home: Vector3,
	size: Vector3,
	x: { number },
	y: { number },
	z: { number },
	cos: { number },
	sin: { number },
	on: { boolean },
}
-- A spot on the route. `rest`: always there and never touched by a hazard, so a player can
-- wait on it. `present` is empty for those.
type Node = { p: Vector3, track: Track?, rest: boolean, present: { boolean } }
-- A movement between two spots. Without `hop` it is the way across a platform between two hops.
type Leg = {
	from: Node,
	to: Node,
	kind: string,
	power: number?,
	hop: number?,
	time: number,
	hazards: { Track },
	name: string,
}

local function trackOf(e: Element, count: number, step: number): Track
	local track: Track = { home = e.pos, size = e.size, x = {}, y = {}, z = {}, cos = {}, sin = {}, on = {} }
	local k = e.kinetic
	local base = CFrame.new(e.pos) * CFrame.Angles(0, if e.rot then math.rad(e.rot.Y) else 0, 0)
	for i = 1, count do
		local t = (i - 1) * step
		local at, on = base, true
		if k then
			at = TowerGeometry.kineticCFrame(k.type, base, k.offset, k.axis, k.period, k.phase, k.on, t)
			on = k.type ~= "vanish" or TowerGeometry.vanishOn(k.period, k.on or 1, k.phase, t)
		end
		local d, right = at.Position - e.pos, at.RightVector
		track.x[i], track.y[i], track.z[i] = d.X, d.Y, d.Z
		track.cos[i], track.sin[i], track.on[i] = right.X, -right.Z, on
	end
	return track
end

-- Whether a body with its feet at (x, feet, z) touches one of the hazards at sample i.
local function struck(hazards: { Track }, x: number, feet: number, z: number, i: number): boolean
	local margin = Config.Validate.HazardMargin
	local reach = Config.Validate.BodyRadius + margin
	for _, h in hazards do
		local half, y = h.size.Y / 2 + margin, h.home.Y + h.y[i]
		if h.on[i] and feet < y + half and feet + Config.Tower.CharacterHeight > y - half then
			local dx, dz, c, s = x - h.home.X - h.x[i], z - h.home.Z - h.z[i], h.cos[i], h.sin[i]
			local ex = math.max(math.abs(dx * c - dz * s) - h.size.X / 2, 0)
			local ez = math.max(math.abs(dx * s + dz * c) - h.size.Z / 2, 0)
			if ex * ex + ez * ez < reach * reach then
				return true
			end
		end
	end
	return false
end

local function flightTime(kind: string, power: number?, d: Vector3, move: Reach.Move): number
	local distance = math.sqrt(d.X * d.X + d.Z * d.Z)
	if kind == "walk" then
		return distance / move.Speed
	elseif kind == "dash" then
		return math.min(distance, move.DashDistance) * move.DashTime / move.DashDistance
			+ math.max(distance - move.DashDistance, 0) / move.Speed
	end
	local launch = Reach.jumpVelocity(Reach.maxRise(kind, move, power), move.Gravity)
	return Reach.airTime(launch, d.Y, move.Gravity) or 0
end

-- Longest run of true in a cyclic list.
local function longestRun(list: { boolean }): number
	local n, best, run = #list, 0, 0
	for i = 1, 2 * n do
		run = if list[(i - 1) % n + 1] then run + 1 else 0
		best = math.max(best, run)
	end
	return math.min(best, n)
end

-- One cycle is the longest period; every other period must fit into it a whole number of times.
local function cycleOf(layout: Layout, report: (string, ...any) -> ()): number
	local cycle = 0
	for i, e in layout.elements do
		local k = e.kinetic
		if k then
			if not (k.period > 0) then
				report("element %d has no period", i)
				continue
			end
			local axis, offset = k.axis, k.offset
			if k.type == "vanish" then
				if not (k.on and k.on > 0 and k.on < 1) then
					report("element %d has a bad on share", i)
				end
			elseif k.type == "spinner" then
				if e.kind ~= "hazard" or not axis or math.abs(axis.Unit.Y) < 1 - EPSILON then
					report("element %d: only hazards may spin, and only upright", i)
				end
			elseif k.type ~= "mover" or not offset or (e.kind ~= "hazard" and math.abs(offset.Y) > EPSILON) then
				report("element %d: a platform must slide flat", i)
			end
			cycle = math.max(cycle, k.period)
		end
		if e.kind == "hazard" and e.rot and (e.rot.X ~= 0 or e.rot.Z ~= 0) then
			report("element %d: a hazard must stand upright", i)
		end
	end
	for i, e in layout.elements do
		if e.kinetic and e.kinetic.period > 0 then
			local times = cycle / e.kinetic.period
			if math.abs(times - math.floor(times + 0.5)) > 1e-6 then
				report("element %d does not share the cycle", i)
			end
		end
	end
	return cycle
end

-- Walks the hop chain backwards and works out, for every moment of the cycle, whether a hop
-- started then gets the player to the next place to wait. Returns the shortest window found
-- (math.huge if nothing on the route depends on time) and the problems.
function Validator.timing(layout: Layout, ctx: Context): (number, { string })
	local problems: { string } = {}
	local function report(format: string, ...: any)
		table.insert(problems, string.format(format, ...))
	end
	local rules, move = Config.Validate, ctx.move

	local cycle = cycleOf(layout, report)
	local timed = false
	for _, e in layout.elements do
		timed = timed or e.kinetic ~= nil or e.kind == "hazard"
	end
	if not timed or #problems > 0 then
		return math.huge, problems
	end
	local count = math.max(math.ceil(cycle / rules.TimeStep), 1)
	local step = if cycle > 0 then cycle / count else rules.TimeStep

	local boxes: { Box } = {
		boxOf(Validator.startPad(ctx), "start pad"),
		boxOf(Validator.goalPad(ctx), "goal platform"),
	}
	local tracks: { [Element]: Track } = {}
	local hazards: { { track: Track, space: Element } } = {}
	for i, e in layout.elements do
		table.insert(boxes, boxOf(e, `element {i}`))
		if e.kind == "hazard" then
			table.insert(hazards, { track = trackOf(e, count, step), space = Validator.swept(e) })
		elseif e.kinetic then
			tracks[e] = trackOf(e, count, step)
		end
	end
	local radius = rules.BodyRadius + rules.HazardMargin
	local function threats(air: Air): { Track }
		air.low -= rules.HazardMargin
		air.high += rules.HazardMargin
		local list = {}
		for _, hazard in hazards do
			if Validator.hits(air, hazard.space) then
				table.insert(list, hazard.track)
			end
		end
		return list
	end

	-- The travel of a mover: how much wider the space around its riders is.
	local function travel(e: Element?): number
		local offset = e and e.kinetic and e.kinetic.offset
		return if offset then offset.Magnitude else 0
	end

	local function nodeAt(p: Vector3): (Node, Element?)
		local _, box = supportOf(p, boxes)
		local e = if box then box.element else nil
		local track = if e then tracks[e] else nil
		local near = threats({
			ax = p.X,
			az = p.Z,
			bx = p.X,
			bz = p.Z,
			low = p.Y,
			high = p.Y + Config.Tower.CharacterHeight,
			radius = radius + travel(e),
		})
		local node: Node = { p = p, track = track, rest = track == nil, present = {} }
		if track or #near > 0 then
			for i = 1, count do
				local dx = if track then track.x[i] else 0
				local dz = if track then track.z[i] else 0
				local here = (not track or track.on[i]) and not struck(near, p.X + dx, p.Y, p.Z + dz, i)
				node.present[i] = here
				node.rest = node.rest and here
			end
		end
		return node, e
	end

	local legs: { Leg } = {}
	local before: Node?, beforeOn: Element? = nil, nil
	for i, hop in layout.hops do
		local function add(a: Node, aOn: Element?, b: Node, bOn: Element?, kind: string, index: number?)
			local whole: Hop = { from = a.p, to = b.p, kind = kind, power = hop.power }
			table.insert(legs, {
				from = a,
				to = b,
				kind = kind,
				power = hop.power,
				hop = index,
				time = flightTime(kind, hop.power, b.p - a.p, move),
				hazards = threats(Validator.hopAir(whole, move, radius + travel(aOn) + travel(bOn))),
				name = if index then `hop {i}` else `the way to hop {i}`,
			})
		end
		local from, fromOn = nodeAt(hop.from)
		if before then
			add(before, beforeOn, from, fromOn, "walk", nil)
		end
		local to, toOn = nodeAt(hop.to)
		add(from, fromOn, to, toOn, hop.kind, i)
		before, beforeOn = to, toOn
	end
	if #legs == 0 then
		return math.huge, problems
	end
	if not legs[1].from.rest or not legs[#legs].to.rest then
		report("the start or the goal is not safe to stand on")
		return 0, problems
	end

	-- Never more than a few landings in a row without a place to wait and watch.
	local restless = 0
	for _, leg in legs do
		if leg.to.rest then
			restless = 0
		elseif leg.kind ~= "walk" then
			restless += 1
			if restless > rules.MaxRestless then
				report("%s: no place to wait for too long", leg.name)
			end
		end
	end

	local pillar = Validator.exitStep()
	local react = math.ceil(rules.Reaction / step)
	local stay = math.ceil(rules.MinStay / step)
	local needed = rules.MinWindow[ctx.tier]
	local launch = Reach.jumpVelocity(move.JumpHeight, move.Gravity)
	local shortest = math.huge
	local after: { boolean } = {} -- whether the next leg may start at sample i
	for k = #legs, 1, -1 do
		local leg = legs[k]
		local from, to = leg.from, leg.to
		local a, b = from.p, to.p
		local riding = leg.hop ~= nil and (from.track ~= nil or to.track ~= nil)
		local exposed = #leg.hazards > 0
		local arcs = leg.kind == "jump"
		if exposed and not arcs and leg.kind ~= "walk" and leg.kind ~= "dash" then
			report("%s (%s) passes a hazard", leg.name, leg.kind)
			return 0, problems
		elseif exposed and arcs and Validator.room(a.Y) < move.JumpHeight then
			report("%s jumps a hazard under a low ceiling", leg.name)
			return 0, problems
		end
		local late = math.floor(leg.time / step + 0.5)
		local samples = if exposed then math.max(late, math.ceil((b - a).Magnitude / rules.PathStep), 1) else 0

		-- The movement itself: both ends there, within reach, no hazard on the way.
		local function clear(i: number): boolean
			local j = (i - 1 + late) % count + 1
			if (#from.present > 0 and not from.present[i]) or (#to.present > 0 and not to.present[j]) then
				return false
			end
			local ax, az, bx, bz = a.X, a.Z, b.X, b.Z
			if from.track then
				ax, az = ax + from.track.x[i], az + from.track.z[i]
			end
			if to.track then
				bx, bz = bx + to.track.x[j], bz + to.track.z[j]
			end
			if riding then
				local hop: Hop = { from = Vector3.new(ax, a.Y, az), to = Vector3.new(bx, b.Y, bz), kind = leg.kind, power = leg.power }
				if
					not (useOf(ctx, hop) <= ctx.validate.MaxUse)
					or Validator.hits(Validator.hopAir(hop, move, rules.BodyRadius), pillar)
				then
					return false
				end
			end
			for s = 1, samples do
				local share = s / samples
				local time = leg.time * share
				local feet = if arcs
					then a.Y + launch * time - move.Gravity * time * time / 2
					else a.Y + (b.Y - a.Y) * share
				local at = (i - 1 + math.floor(time / step + 0.5)) % count + 1
				if struck(leg.hazards, ax + (bx - ax) * share, feet, az + (bz - az) * share, at) then
					return false
				end
			end
			return true
		end

		-- After arriving at sample i: after a landing, time to react and then a long enough chance
		-- to go on. A walk just goes on.
		local walks = leg.kind == "walk"
		local pause, chance = if walks then 0 else react, if walks then 1 else stay
		local function goesOn(i: number): boolean
			if to.rest then
				return true
			end
			local run = 0
			for wait = 0, count do
				local now = (i - 1 + wait) % count + 1
				if not to.present[now] then
					return false
				end
				run = if wait >= pause and after[now] then run + 1 else 0
				if run >= chance then
					return true
				end
			end
			return false
		end

		local good: { boolean } = {}
		local always = true
		for i = 1, count do
			good[i] = clear(i) and goesOn((i - 1 + late) % count + 1)
			always = always and good[i]
		end
		if not always then
			local window = longestRun(good) * step
			if window == 0 then
				report("%s can never be made", leg.name)
				return 0, problems
			elseif leg.hop and (exposed or not walks) then
				shortest = math.min(shortest, window)
				if window < needed then
					report("%s has a window of %.2f s, needs %.2f", leg.name, window, needed)
				end
			end
		end
		after = good
	end
	return shortest, problems
end

function Validator.check(layout: Layout, ctx: Context): (boolean, { string })
	local problems: { string } = {}
	local function report(format: string, ...: any)
		table.insert(problems, string.format(format, ...))
	end

	local tower, rules = Config.Tower, Config.Validate
	local half = tower.FloorSize / 2
	local holeHalf = tower.HoleSize / 2
	local hole = tower.HoleLocal
	local holeLow = Vector3.new(hole.X - holeHalf, 0, hole.Z - holeHalf)
	local holeHigh = Vector3.new(hole.X + holeHalf, tower.HoleClearHeight, hole.Z + holeHalf)
	local goalLow = ctx.goal + Vector3.new(-tower.GoalSize.X / 2, tower.GoalClearOffset, -tower.GoalSize.Z / 2)
	local goalHigh = Vector3.new(ctx.goal.X + tower.GoalSize.X / 2, tower.FloorHeight, ctx.goal.Z + tower.GoalSize.Z / 2)
	local pillar = Validator.exitStep()
	local pillarLow, pillarHigh = Validator.bounds(pillar)

	-- Bounds and keep-out zones.
	local boxes: { Box } = {}
	for i, e in layout.elements do
		local box = boxOf(e, `element {i}`)
		local low, high = box.low, box.high
		table.insert(boxes, box)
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
		if overlaps(low, high, pillarLow, pillarHigh) then
			report("element %d overlaps the exit step", i)
		end
		if (e.kind == "platform" or e.kind == "bouncer") and Validator.room(high.Y) < -EPSILON then
			report("element %d is too high to stand on", i)
		end
		local inner = half - rules.BodyRadius + EPSILON
		if e.kind ~= "hazard" and isMover(e) and (low.X < -inner or high.X > inner or low.Z < -inner or high.Z > inner) then
			report("element %d pushes its rider outside the floor", i)
		end
	end
	local budget = rules.MaxElements
	if #layout.elements > budget then
		report("%d elements, limit is %d", #layout.elements, budget)
	end

	-- Hazards keep a body's width away from the two fixed platforms.
	local startBox = boxOf(Validator.startPad(ctx), "start pad")
	local goalBox = boxOf(Validator.goalPad(ctx), "goal platform")
	local side = Vector3.new(rules.BodyRadius, 0, rules.BodyRadius)
	for _, pad in { startBox, goalBox } do
		local low, high = pad.low - side, pad.high + side + Vector3.new(0, rules.Headroom, 0)
		for _, box in boxes do
			if box.kind == "hazard" and overlaps(low, high, box.low, box.high) then
				report("%s is a hazard on the %s", box.name, pad.name)
			end
		end
	end
	table.insert(boxes, startBox)
	table.insert(boxes, goalBox)

	-- Nothing may cut into a platform or sit in the space above it. Walls may stand beside a
	-- fixed one. Hazards are left to the timing check.
	for i, box in boxes do
		if box.kind ~= "platform" and box.kind ~= "bouncer" then
			continue
		end
		local clearHigh = box.high + Vector3.new(0, rules.Headroom, 0)
		for j, other in boxes do
			if i == j or other.kind == "hazard" then
				continue
			end
			local limit = if other.kind == "wall" and not isMover(box.element) then box.high else clearHigh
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
		local fromOk, fromBox = supportOf(hop.from, boxes)
		local toOk, toBox = supportOf(hop.to, boxes)
		if not fromOk then
			report("hop %d starts in the air", i)
		end
		if not toOk then
			report("hop %d ends in the air", i)
		end
		local after = hops[i + 1]
		if after then
			local d = after.from - hop.to
			if math.sqrt(d.X * d.X + d.Z * d.Z) > rules.ChainHorizontal or math.abs(d.Y) > rules.ChainVertical then
				report("hop %d does not connect to hop %d", i, i + 1)
			end
		end
		-- A bouncer throws the player off at once, from the spot where they land.
		local bouncer = fromBox ~= nil and fromBox.kind == "bouncer"
		if hop.kind == "bounce" or bouncer then
			if hop.kind ~= "bounce" or not fromBox or not bouncer or not hop.power or fromBox.element.power ~= hop.power then
				report("hop %d does not match its bouncer", i)
			elseif i == 1 or (hop.from - hops[i - 1].to).Magnitude > rules.OnSurface then
				report("hop %d does not bounce from the landing spot", i)
			end
		end
		if (fromBox and isMover(fromBox.element)) or (toBox and isMover(toBox.element)) then
			continue -- reach depends on the moment: see Validator.timing
		end
		local use = Reach.use(hop, ctx.move)
		if not (use <= ctx.validate.MaxUse) then
			report("hop %d (%s) uses %.2f of the max reach", i, hop.kind, use)
		elseif not (useOf(ctx, hop) <= ctx.validate.MaxUse) then
			-- The full jump is cut short by the ceiling: what is left must still make the hop.
			report("hop %d (%s) lacks head room", i, hop.kind)
		end
		if Validator.hits(Validator.hopAir(hop, ctx.move, rules.BodyRadius), pillar) then
			report("hop %d goes through the exit step", i)
		end
		if hop.kind == "walk" then
			local steps = math.ceil((hop.to - hop.from).Magnitude)
			for s = 1, steps - 1 do
				if not supportOf(hop.from:Lerp(hop.to, s / steps), boxes) then
					report("hop %d walks over a gap", i)
					break
				end
			end
		end
	end
	if #problems == 0 then
		local _, late = Validator.timing(layout, ctx)
		problems = late
	end
	return #problems == 0, problems
end

return Validator
