--!strict
-- Path search (`climb`) and path shapes (`paths`) shared by every section.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)
local Validator = require(script.Parent.Validator)

type Element = Validator.Element
type Hop = Validator.Hop
type Layout = Validator.Layout
type Context = Validator.Context
type Air = Validator.Air

-- A climb by wall kicks: two tall facing walls, or with `stagger` one short wall per kick,
-- each that much further along.
export type Shaft = {
	lead: number, -- height of the first wall contact above the shaft base
	kicks: number,
	kickRise: number,
	stagger: number?,
}
-- Hazards that belong to a step.
export type Bar = { size: Vector3, lift: number, period: number, phase: number, crossStep: number }
export type Gate = { boxes: { Element } } -- pos.X: across the hop, pos.Y: up from the platform, pos.Z: along the hop
export type Bridge = {
	width: number,
	bars: number,
	margin: number,
	pocket: number,
	bar: Vector3, -- size: across, up, along
	lift: number,
	swing: number, -- from the middle of the bridge to the end of a swing
	period: number,
}
-- One hop onto a new platform. With `shaft`, that platform is the shaft base.
export type Step = {
	kind: string,
	rise: number,
	size: number,
	shaft: Shaft?,
	power: number?, -- of a "bounce" hop
	bouncer: number?, -- the new platform is a bouncer with this power
	vanish: { period: number, on: number, phase: number }?, -- the new platform comes and goes
	mover: { travel: number, period: number, phase: number }?, -- the new platform slides
	bar: Bar?, -- a bar turns on the new platform
	gate: Gate?, -- hazards in the middle of the hop
	bridge: Bridge?, -- the new platform leads onto a bridge
}
export type Path = (progress: number) -> (number, number)
export type Plan = { steps: { Step }, path: Path, shape: string }

local SEARCH = {
	Attempts = 200, -- fresh plans tried before giving up
	Nodes = 45, -- platforms placed per attempt
	SlideSteps = 18, -- halvings used to set a gap
	Angles = 20, -- directions tried per platform
	Branches = 3, -- best directions followed per platform
	Noise = 5, -- studs of randomness when ranking directions
	Thickness = 1,
	EdgeMargin = 0.25,
	Headroom = 11, -- stacked platforms stay this far apart so jumps are not cut short
	Beyond = 1.03, -- dash hops are at least this much wider than a plain jump
	ShaftDepth = 7,
	ShaftBaseDepth = 6,
	ShaftMinWidth = 5.2,
	ShaftOffset = 3, -- sideways shift of a shaft against the platform before it
	WallThickness = 1.5,
	-- Walls end this far above the planned contact: a jump can carry the feet 3.2 above it, and a kick
	-- after that one 5.8. Movement looks for the wall at the feet, too.
	WallExtra = 6.5,
	StaggerDepth = 5, -- a staggered wall: length, and height below and above the contact
	StaggerBelow = 2.2, -- the wall two kicks further up starts just above this one
	StaggerAbove = 6.5,
	SpotSize = 0.3, -- bouncers are aimed at with this much of their middle
	Approach = 0.7, -- share of the shaft width covered by the jump onto the first wall
}

local hits, room = Validator.hits, Validator.room
local RADIUS = Config.Validate.PathRadius

local Path = {}

---- Geometry ----

local function clamp(value: number, center: number, half: number): number
	return math.max(center - half, math.min(center + half, value))
end

local function nearest(ca: number, ha: number, cb: number, hb: number): (number, number)
	if ca + ha <= cb - hb then
		return ca + ha, cb - hb
	elseif cb + hb <= ca - ha then
		return ca - ha, cb + hb
	end
	local middle = (math.max(ca - ha, cb - hb) + math.min(ca + ha, cb + hb)) / 2
	return middle, middle
end

-- Footprint of a platform: half sizes and whether it is round.
type Print = { hx: number, hz: number, round: boolean }

local function footprint(e: Element): Print
	return { hx = e.size.X / 2, hz = e.size.Z / 2, round = e.shape == "cylinder" }
end

-- Closest pair of edge points between two footprints, and the gap between them. Plain numbers
-- only: the search calls this thousands of times.
local function closest(ax: number, az: number, a: Print, bx: number, bz: number, b: Print): (number, number, number, number, number)
	local px, pz, qx, qz
	if not a.round and not b.round then
		px, qx = nearest(ax, a.hx, bx, b.hx)
		pz, qz = nearest(az, a.hz, bz, b.hz)
	else
		-- Aim at the other center (or its nearest box point), then pull back to each rim.
		px, pz, qx, qz = ax, az, bx, bz
		if not a.round then
			px, pz = clamp(bx, ax, a.hx), clamp(bz, az, a.hz)
		elseif not b.round then
			qx, qz = clamp(ax, bx, b.hx), clamp(az, bz, b.hz)
		end
		local dx, dz = qx - px, qz - pz
		local length = math.sqrt(dx * dx + dz * dz)
		local cutA = if a.round then a.hx else 0
		local cutB = if b.round then b.hx else 0
		if length <= cutA + cutB then
			qx, qz = px, pz -- overlapping
		else
			dx, dz = dx / length, dz / length
			px, pz, qx, qz = px + dx * cutA, pz + dz * cutA, qx - dx * cutB, qz - dz * cutB
		end
	end
	return px, pz, qx, qz, math.sqrt((qx - px) ^ 2 + (qz - pz) ^ 2)
end

-- The same between two platforms, as points on their tops.
local function span(a: Element, b: Element): (Vector3, Vector3, number)
	local px, pz, qx, qz, gap = closest(a.pos.X, a.pos.Z, footprint(a), b.pos.X, b.pos.Z, footprint(b))
	return Vector3.new(px, a.pos.Y + a.size.Y / 2, pz), Vector3.new(qx, b.pos.Y + b.size.Y / 2, qz), gap
end

local function stacked(a: Element, b: Element): boolean
	if
		math.abs(a.pos.X - b.pos.X) >= (a.size.X + b.size.X) / 2 + 1
		or math.abs(a.pos.Z - b.pos.Z) >= (a.size.Z + b.size.Z) / 2 + 1
	then
		return false
	end
	return math.abs(a.pos.Y - b.pos.Y) - (a.size.Y + b.size.Y) / 2 < SEARCH.Headroom
end

---- Path shapes: where the climb should be at progress 0..1 ----

local paths = {}
Path.paths = paths

-- Around the middle from the start side to the goal side, with extra full turns.
function paths.spiral(ctx: Context, radius: number, turns: number, clockwise: boolean): Path
	local first = math.atan2(ctx.start.Z, ctx.start.X)
	local sweep = (math.atan2(ctx.goal.Z, ctx.goal.X) - first) % (2 * math.pi)
	if clockwise then
		sweep -= 2 * math.pi
	end
	sweep += (if clockwise then -1 else 1) * turns * 2 * math.pi
	return function(progress: number): (number, number)
		local angle = first + sweep * progress
		return math.cos(angle) * radius, math.sin(angle) * radius
	end
end

-- Back and forth between two sides while drifting towards the goal.
function paths.zigzag(ctx: Context, lanes: number, reach: number, alongX: boolean): Path
	local points: { { number } } = { { ctx.start.X, ctx.start.Z } }
	local drift = if alongX then ctx.goal.Z else ctx.goal.X
	for i = 1, lanes do
		local side = if (lanes - i) % 2 == 0 then -reach else reach
		local across = -reach + (drift + reach) * (i - 0.5) / lanes
		table.insert(points, if alongX then { side, across } else { across, side })
	end
	table.insert(points, { ctx.goal.X, ctx.goal.Z })
	return function(progress: number): (number, number)
		local scaled = math.max(0, math.min(1, progress)) * (#points - 1)
		local i = math.min(math.floor(scaled), #points - 2)
		local a, b, t = points[i + 1], points[i + 2], scaled - i
		return a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t
	end
end

-- Splits a height into n random parts.
function Path.split(ctx: Context, total: number, n: number, jitter: number): { number }
	local parts, sum = {}, 0
	for i = 1, n do
		parts[i] = ctx.rng:NextNumber(1 - jitter, 1 + jitter)
		sum += parts[i]
	end
	for i = 1, n do
		parts[i] *= total / sum
	end
	return parts
end

---- Step lists ----

local function heightOf(step: Step): number
	local shaft = step.shaft
	return step.rise + if shaft then shaft.lead + shaft.kicks * shaft.kickRise else 0
end

function Path.step(ctx: Context, shape: any, kind: string, rise: number): Step
	local range = shape.Size[ctx.tier]
	return { kind = kind, rise = rise, size = ctx.rng:NextNumber(range[1], range[2]) }
end

function Path.range(ctx: Context, range: { number }): number
	return ctx.rng:NextNumber(range[1], range[2])
end

-- Special steps in groups, with plain jumps before, between (at least one) and after them.
-- `shape` is a table of Config.Sections.
function Path.mix(ctx: Context, shape: any, groups: { { Step } }): { Step }
	local steps: { Step } = {}
	local rest = ctx.goal.Y - ctx.start.Y
	for _, group in groups do
		for _, step in group do
			rest -= heightOf(step)
		end
	end
	local lead = shape.Lead
	if shape.LeadRise then
		for _ = 1, lead do
			local rise = Path.range(ctx, shape.LeadRise)
			table.insert(steps, Path.step(ctx, shape, "jump", rise))
			rest -= rise
		end
		lead = 0
	end
	local count = math.max(lead + #groups - 1 + shape.Tail, math.floor(rest / shape.JumpRise + 0.5))
	local rises = Path.split(ctx, rest, count, shape.JumpJitter)
	local used = 0
	local function jumps(upTo: number)
		while used < upTo do
			used += 1
			table.insert(steps, Path.step(ctx, shape, "jump", rises[used]))
		end
	end
	jumps(lead)
	local between = count - lead - shape.Tail
	for i, group in groups do
		table.move(group, 1, #group, #steps + 1, steps)
		jumps(lead + math.max(math.floor(between * i / #groups), math.min(i, #groups - 1)))
	end
	jumps(count)
	return steps
end

function Path.route(ctx: Context, shape: any): Path
	local flip = ctx.rng:NextInteger(0, 1) == 1
	local radius = Path.range(ctx, shape.SpiralRadius)
	if ctx.rng:NextInteger(1, 2) == 1 then
		return paths.spiral(ctx, radius, shape.Turns, flip)
	end
	return paths.zigzag(ctx, ctx.rng:NextInteger(shape.Lanes[1], shape.Lanes[2]), shape.LaneReach, flip)
end

---- Search ----

-- A hazard as the search sees it: all the space it ever takes up. `owner` is the platform
-- it belongs to, if hops from that platform may pass it.
type Guard = { space: Element, owner: Element? }
-- `elements` go into the layout; `solids` is the space the platforms and walls among them take up.
-- The next hop starts from `exit`, which is part of the solid `body`. `shift` is how far a
-- mover has come by then.
type Move = {
	elements: { Element },
	solids: { Element },
	guards: { Guard },
	hops: { Hop },
	airs: { Air },
	exit: Element,
	body: Element,
	shift: Vector3,
	score: number,
}

local STILL = Vector3.new(0, 0, 0)

-- Share of the max reach (under a ceiling `free` above the feet) a hop should use on this tier.
local function band(ctx: Context, kind: string, rise: number, free: number, power: number?): (number, number)
	local range = ctx.validate.TierUse[ctx.tier]
	local low, high = range[1], range[2]
	if kind == "dash" or kind == "dashjump" or kind == "double" then
		local plain = Reach.maxDistance("jump", rise, ctx.move)
		low = math.max(low, plain * SEARCH.Beyond / Reach.maxDistance(kind, rise, ctx.move, power, free))
	elseif kind == "wall" then
		low = math.max(low, SEARCH.ShaftMinWidth / Reach.maxDistance(kind, rise, ctx.move, nil, free))
	end
	return low, math.max(low, high)
end

-- Slides `target` away from `from` along a direction until the gap between them is right.
local function slide(from: Element, target: Element, dx: number, dz: number, ox: number, oz: number, gap: number)
	local fx, fz, a, b = from.pos.X, from.pos.Z, footprint(from), footprint(target)
	local near, far = 0, 2 * Config.Tower.FloorSize
	for _ = 1, SEARCH.SlideSteps do
		local t = (near + far) / 2
		local _, _, _, _, now = closest(fx, fz, a, fx + dx * t + ox, fz + dz * t + oz, b)
		if now < gap then
			near = t
		else
			far = t
		end
	end
	target.pos = Vector3.new(fx + dx * far + ox, target.pos.Y, fz + dz * far + oz)
end

local function platform(shape: string, x: number, top: number, z: number, sx: number, sz: number): Element
	local thickness = SEARCH.Thickness
	return {
		kind = "platform",
		shape = shape,
		pos = Vector3.new(x, top - thickness / 2, z),
		size = Vector3.new(sx, thickness, sz),
	}
end

local function hazard(pos: Vector3, size: Vector3, yaw: number, kinetic: Validator.Kinetic?): Element
	return { kind = "hazard", shape = "box", pos = pos, size = size, rot = Vector3.new(0, yaw, 0), kinetic = kinetic }
end

local function gapOf(ctx: Context, step: Step, free: number): number
	local low, high = band(ctx, step.kind, step.rise, free, step.power)
	return ctx.rng:NextNumber(low, high) * Reach.maxDistance(step.kind, step.rise, ctx.move, step.power, free)
end

-- The hazards of a gate, set up around the middle of a hop.
local function gateOf(gate: Gate, a: Vector3, b: Vector3): { Element }
	local d = b - a
	local length = math.sqrt(d.X * d.X + d.Z * d.Z)
	local ux, uz = d.X / length, d.Z / length
	local yaw = math.deg(math.atan2(ux, uz)) -- turns +Z along the hop, +X across it
	local function turned(v: Vector3): Vector3
		return Vector3.new(v.X * uz + v.Z * ux, v.Y, v.Z * uz - v.X * ux)
	end
	local list = {}
	for i, box in gate.boxes do
		local kinetic = box.kinetic
		if kinetic and kinetic.offset then
			kinetic = { type = kinetic.type, offset = turned(kinetic.offset), period = kinetic.period, phase = kinetic.phase }
		end
		list[i] = hazard((a + b) / 2 + turned(box.pos), box.size, yaw, kinetic)
	end
	return list
end

-- A random move onto one new platform, with whatever moves on it or in front of it.
local function proposePlatform(ctx: Context, from: Element, shift: Vector3, step: Step, shape: string, angle: number): Move
	local rng = ctx.rng
	local under = from.pos.Y + from.size.Y / 2
	local top = under + step.rise
	local gap = gapOf(ctx, step, room(under))
	local bouncer, mover, vanish, bar = step.bouncer, step.mover, step.vanish, step.bar
	local target = platform(if bar then "cylinder" else shape, 0, top, 0, step.size, step.size)
	local spot = if bouncer then platform("box", 0, top, 0, SEARCH.SpotSize, SEARCH.SpotSize) else target
	slide(from, spot, math.cos(angle), math.sin(angle), 0, 0, gap)
	target.pos = spot.pos
	local a, b = span(from, spot)
	local hop: Hop = { from = a - shift, to = b, kind = step.kind, power = step.power }
	local entry: Hop = { from = a, to = b, kind = step.kind, power = step.power }
	local move: Move = {
		elements = { target },
		solids = { target },
		guards = {},
		hops = { hop },
		airs = { Validator.hopAir(entry, ctx.move, RADIUS) },
		exit = spot,
		body = target,
		shift = STILL,
		score = 0,
	}
	if bouncer then
		target.kind = "bouncer"
		target.power = bouncer
	elseif vanish then
		target.kinetic = { type = "vanish", period = vanish.period, on = vanish.on, phase = vanish.phase }
	elseif mover then
		-- Reached at one end of its slide, left at the other.
		local way = rng:NextNumber(0, 2 * math.pi)
		local offset = Vector3.new(math.cos(way) * mover.travel, 0, math.sin(way) * mover.travel)
		target.kinetic = { type = "mover", offset = offset, period = mover.period, phase = mover.phase }
		move.shift = offset
		move.body = Validator.swept(target)
		move.solids = { move.body }
		move.exit = { kind = "platform", shape = target.shape, pos = target.pos + offset, size = target.size }
	elseif bar then
		local at = target.pos + Vector3.new(0, (SEARCH.Thickness + bar.size.Y) / 2 + bar.lift, 0)
		local blade = hazard(at, bar.size, 0, {
			type = "spinner",
			axis = Vector3.new(0, 1, 0),
			period = bar.period,
			phase = bar.phase,
		})
		table.insert(move.elements, blade)
		table.insert(move.guards, { space = Validator.swept(blade), owner = target })
		-- Room to jump the bar anywhere on the platform.
		table.insert(move.airs, {
			ax = target.pos.X,
			az = target.pos.Z,
			bx = target.pos.X,
			bz = target.pos.Z,
			low = top,
			high = top + ctx.move.JumpHeight + Config.Tower.CharacterHeight,
			radius = step.size / 2,
		})
	end
	if step.gate then
		for _, e in gateOf(step.gate, a, b) do
			table.insert(move.elements, e)
			table.insert(move.guards, { space = Validator.swept(e) })
		end
	end
	return move
end

-- A bridge with bars swinging across it. A platform at each end, a safe pocket between two bars.
local function proposeBridge(ctx: Context, from: Element, shift: Vector3, step: Step, shape: string, angle: number, bridge: Bridge): Move
	local move = proposePlatform(ctx, from, shift, step, "box", angle)
	local entry = move.exit
	local quarter = ctx.rng:NextInteger(1, 4)
	local dx, dz = ({ 1, 0, -1, 0 })[quarter], ({ 0, 1, 0, -1 })[quarter]
	local top = entry.pos.Y + entry.size.Y / 2
	local length = bridge.bars * bridge.bar.Z + (bridge.bars - 1) * bridge.pocket + 2 * bridge.margin
	local function at(along: number, across: number, y: number): Vector3
		return Vector3.new(entry.pos.X + dx * along + dz * across, y, entry.pos.Z + dz * along + dx * across)
	end
	local function sized(along: number, height: number, across: number): Vector3
		return if dx ~= 0 then Vector3.new(along, height, across) else Vector3.new(across, height, along)
	end
	local edge = step.size / 2
	local strip = platform("box", 0, top, 0, 1, 1)
	strip.pos, strip.size = at(edge + length / 2, 0, entry.pos.Y), sized(length, SEARCH.Thickness, bridge.width)
	local exit = platform("box", 0, top, 0, step.size, step.size)
	exit.pos = at(2 * edge + length, 0, entry.pos.Y)
	for _, e in { strip, exit } do
		table.insert(move.elements, e)
		table.insert(move.solids, e)
	end
	local stand = at(edge - Config.Validate.BodyRadius, 0, top)
	for i = 1, bridge.bars do
		local middle = edge + bridge.margin + bridge.bar.Z / 2 + (i - 1) * (bridge.bar.Z + bridge.pocket)
		local height = top + bridge.lift + bridge.bar.Y / 2
		local base = at(middle, -bridge.swing, height)
		local blade = hazard(base, sized(bridge.bar.Z, bridge.bar.Y, bridge.bar.X), 0, {
			type = "mover",
			offset = at(middle, bridge.swing, height) - base,
			period = bridge.period,
			phase = ctx.rng:NextNumber(0, 1),
		})
		table.insert(move.elements, blade)
		table.insert(move.guards, { space = Validator.swept(blade) })
		local after = middle + (bridge.bar.Z + bridge.pocket) / 2
		if i == bridge.bars then
			after = edge + length + Config.Validate.BodyRadius
		end
		local next = at(after, 0, top)
		table.insert(move.hops, { from = stand, to = next, kind = "walk" })
		stand = next
	end
	move.exit, move.body = exit, exit
	return move
end

-- A climb by wall kicks with its exit platform.
local function proposeShaft(ctx: Context, from: Element, shift: Vector3, step: Step, angle: number, wallId: number, shaft: Shaft): Move
	local rng = ctx.rng
	local under = from.pos.Y + from.size.Y / 2
	local top = under + step.rise
	local gap = gapOf(ctx, step, room(under))
	-- Enter through the open side: the walls stand left and right of the entry direction.
	local quarter = math.floor(angle / (math.pi / 2) + 0.5) % 4
	local dx, dz = ({ 1, 0, -1, 0 })[quarter + 1], ({ 0, 1, 0, -1 })[quarter + 1]
	local side = if rng:NextInteger(0, 1) == 0 then 1 else -1 -- first wall kicked
	local ux, uz = math.abs(dz) * side, math.abs(dx) * side
	local lastKick = room(top + shaft.lead + (shaft.kicks - 1) * shaft.kickRise) -- the one closest to the ceiling
	local wallLow, wallHigh = band(ctx, "wall", shaft.kickRise, lastKick)
	local width = rng:NextNumber(wallLow, wallHigh)
		* Reach.maxDistance("wall", shaft.kickRise, ctx.move, nil, lastKick)
	local stagger = shaft.stagger or 0
	width = math.max(math.sqrt(math.max(width * width - stagger * stagger, 0)), SEARCH.ShaftMinWidth)
	local function sized(along: number, height: number, depth: number): Vector3
		return if ux ~= 0 then Vector3.new(along, height, depth) else Vector3.new(depth, height, along)
	end

	local base = platform("box", 0, top, 0, 1, 1)
	base.size = sized(width, SEARCH.Thickness, SEARCH.ShaftBaseDepth)
	local sideways = rng:NextNumber(-SEARCH.ShaftOffset, SEARCH.ShaftOffset)
	slide(from, base, dx, dz, ux * sideways, uz * sideways, gap)
	local cx, cz = base.pos.X, base.pos.Z
	local function at(along: number, y: number, forward: number): Vector3
		return Vector3.new(cx + ux * along + dx * forward, y, cz + uz * along + dz * forward)
	end

	local a, b = span(from, base)
	local entry: Hop = { from = a, to = b, kind = step.kind }
	local hops: { Hop } = { { from = a - shift, to = b, kind = step.kind } }
	local face, y, ahead = 1, top + shaft.lead, 0
	table.insert(hops, {
		from = at(width * (0.5 - SEARCH.Approach), top, 0),
		to = at(width / 2, y, 0),
		kind = "jump",
	})
	local solids: { Element } = { base }
	local function wall(sign: number, low: number, high: number, depth: number)
		table.insert(solids, {
			kind = "wall",
			shape = "box",
			pos = at(sign * (width + SEARCH.WallThickness) / 2, (low + high) / 2, ahead),
			size = sized(SEARCH.WallThickness, high - low, depth),
			wallId = wallId + #solids - 1,
		})
	end
	for _ = 1, shaft.kicks do
		if stagger > 0 then
			wall(face, y - SEARCH.StaggerBelow, y + SEARCH.StaggerAbove, SEARCH.StaggerDepth)
		end
		table.insert(hops, {
			from = at(face * width / 2, y, ahead),
			to = at(-face * width / 2, y + shaft.kickRise, ahead + stagger),
			kind = "wall",
		})
		face, y, ahead = -face, y + shaft.kickRise, ahead + stagger
	end

	-- `face` is now the exit side and y the exit height. The exit sits on top of that wall.
	local exit = platform("box", 0, y, 0, 1, 1)
	exit.size = sized(step.size, SEARCH.Thickness, step.size)
	exit.pos = at(face * (width + step.size) / 2, y - SEARCH.Thickness / 2, ahead)
	if stagger == 0 then
		local bottom = top - SEARCH.Thickness
		wall(face, bottom, y - SEARCH.Thickness, SEARCH.ShaftDepth)
		wall(-face, bottom, y - shaft.kickRise + SEARCH.WallExtra, SEARCH.ShaftDepth)
	end
	table.insert(solids, exit)
	local first, last = at(0, 0, 0), at(0, 0, ahead)
	local inside: Air = {
		ax = first.X,
		az = first.Z,
		bx = last.X,
		bz = last.Z,
		low = top,
		high = y + Config.Tower.CharacterHeight,
		radius = width / 2 + RADIUS,
	}
	return {
		elements = solids,
		solids = solids,
		guards = {},
		hops = hops,
		airs = { Validator.hopAir(entry, ctx.move, RADIUS), inside },
		exit = exit,
		body = exit,
		shift = STILL,
		score = 0,
	}
end

local function propose(ctx: Context, from: Element, shift: Vector3, step: Step, shape: string, angle: number, wallId: number): Move
	if step.shaft then
		return proposeShaft(ctx, from, shift, step, angle, wallId, step.shaft)
	elseif step.bridge then
		return proposeBridge(ctx, from, shift, step, shape, angle, step.bridge)
	end
	return proposePlatform(ctx, from, shift, step, shape, angle)
end

-- Adds a "walk" hop wherever the way across a platform is too long to count as one spot, and
-- a jump over the bar where a hop landed on a platform with one.
local function withWalks(hops: { Hop }, bars: { [Hop]: Bar }): { Hop }
	local full: { Hop } = {}
	for i, hop in hops do
		local before = hops[i - 1]
		if before then
			local way = (hop.from - before.to).Magnitude
			local bar = bars[before]
			if bar and way > bar.crossStep then
				table.insert(full, { from = before.to, to = hop.from, kind = "jump" })
			elseif way > Config.Validate.WalkOver then
				table.insert(full, { from = before.to, to = hop.from, kind = "walk" })
			end
		end
		table.insert(full, hop)
	end
	return full
end

-- Whether a hazard comes too close to a platform or its riders, or into a wall.
local function menaces(space: Element, e: Element): boolean
	return math.abs(space.pos.X - e.pos.X) < (space.size.X + e.size.X) / 2 + RADIUS
		and math.abs(space.pos.Z - e.pos.Z) < (space.size.Z + e.size.Z) / 2 + RADIUS
		and space.pos.Y - space.size.Y / 2 < e.pos.Y + e.size.Y / 2 + Config.Validate.Headroom
		and space.pos.Y + space.size.Y / 2 > e.pos.Y - e.size.Y / 2
end

local function append(list: { any }, more: { any })
	table.move(more, 1, #more, #list + 1, list)
end

local function trim(list: { any }, count: number)
	for i = #list, count + 1, -1 do
		list[i] = nil
	end
end

-- One attempt at following a plan. Returns nil if it runs out of nodes.
local function attempt(ctx: Context, plan: Plan): Layout?
	local steps = plan.steps
	-- The first platform is wide on every tier.
	if not steps[1].shaft then
		steps[1].size = math.max(steps[1].size, Config.Sections.FirstWidth)
	end
	local start, goal = Validator.startPad(ctx), Validator.goalPad(ctx)
	local pillar = Validator.exitStep()
	local solids: { Element } = { start, goal, pillar }
	local elements: { Element } = {}
	local guards: { Guard } = {}
	local hops: { Hop } = {}
	local airs: { Air } = {}
	local bars: { [Hop]: Bar } = {}
	local walls = 0
	local nodes = SEARCH.Nodes
	local limit = Config.Tower.FloorSize / 2 - SEARCH.EdgeMargin
	local final = steps[#steps]
	local finalRoom = room(ctx.goal.Y - final.rise)
	local finalLow, finalHigh = band(ctx, final.kind, final.rise, finalRoom)
	local finalReach = Reach.maxDistance(final.kind, final.rise, ctx.move, nil, finalRoom)

	-- The goal platform without the corner taken by the pillar, as two overlapping landing zones.
	local zones: { Element } = {}
	for _, alongX in { true, false } do
		local cut = (if alongX then pillar.size.X else pillar.size.Z) + RADIUS
		local size = goal.size - (if alongX then Vector3.new(cut, 0, 0) else Vector3.new(0, 0, cut))
		local side = if alongX
			then Vector3.new(if pillar.pos.X < goal.pos.X then cut / 2 else -cut / 2, 0, 0)
			else Vector3.new(0, 0, if pillar.pos.Z < goal.pos.Z then cut / 2 else -cut / 2)
		table.insert(zones, { kind = "platform", shape = "box", pos = goal.pos + side, size = size })
	end
	-- Shortest last hop that stays clear of the pillar.
	local function landing(from: Element): (Hop?, number)
		local best: Hop?, shortest = nil, math.huge
		for _, zone in zones do
			local a, b, gap = span(from, zone)
			local hop: Hop = { from = a, to = b, kind = final.kind }
			if gap < shortest and not hits(Validator.hopAir(hop, ctx.move, RADIUS), pillar) then
				best, shortest = hop, gap
			end
		end
		return best, shortest
	end

	-- Furthest the rest of the climb can still travel after step i.
	local travel: { number } = {}
	travel[#steps] = 0
	for i = #steps - 1, 1, -1 do
		local after = steps[i + 1]
		local _, high = band(ctx, after.kind, after.rise, math.huge, after.power)
		local shaft, bridge = after.shaft, after.bridge
		travel[i] = travel[i + 1] + high * Reach.maxDistance(after.kind, after.rise, ctx.move, after.power) + after.size
		if shaft then
			travel[i] += Reach.maxDistance("wall", shaft.kickRise, ctx.move) + shaft.kicks * (shaft.stagger or 0)
		elseif bridge then
			travel[i] += after.size + bridge.bars * (bridge.bar.Z + bridge.pocket) + 2 * bridge.margin
		elseif after.mover then
			travel[i] += after.mover.travel
		end
	end

	local hole = Config.Tower.HoleLocal
	local holeHalf = Config.Tower.HoleSize / 2
	-- Inside the floor (`margin` from its edge) and out of the column above the entry hole.
	local function inside(e: Element, margin: number): boolean
		local hx, hz = e.size.X / 2, e.size.Z / 2
		return math.abs(e.pos.X) + hx <= limit - margin
			and math.abs(e.pos.Z) + hz <= limit - margin
			and (e.pos.X - hx >= hole.X + holeHalf or e.pos.Z - hz >= hole.Z + holeHalf)
	end
	local function free(move: Move, from: Element): boolean
		for _, e in move.solids do
			if not inside(e, if move.shift ~= STILL then Config.Validate.BodyRadius else 0) then
				return false
			end
			for _, other in solids do
				if stacked(e, other) then
					return false
				end
			end
			for _, air in airs do
				if hits(air, e) then
					return false
				end
			end
			for _, guard in guards do
				if menaces(guard.space, e) then
					return false
				end
			end
		end
		for i, air in move.airs do
			for _, other in solids do
				if other ~= from and hits(air, other) then
					return false
				end
			end
			for _, guard in guards do
				if guard.owner ~= from and hits(air, guard.space) then
					return false
				end
			end
			-- The hop into a shaft must also clear the shaft's own walls, and a bridge is entered at its end.
			if i == 1 then
				for k = 2, #move.solids do
					if hits(air, move.solids[k]) then
						return false
					end
				end
			end
		end
		for _, guard in move.guards do
			local space = guard.space
			if not inside(space, 0) then
				return false
			end
			for _, other in solids do
				if menaces(space, other) then
					return false
				end
			end
			for _, air in airs do
				if hits(air, space) then
					return false
				end
			end
			if not guard.owner and move.solids[2] == nil and menaces(space, move.solids[1]) then
				return false -- a gate leaves room to stand behind it
			end
		end
		return true
	end

	local function finish(from: Element, body: Element, shift: Vector3): Hop?
		local hop, gap = landing(from)
		if not hop or gap < finalLow * finalReach or gap > finalHigh * finalReach then
			return nil
		end
		local air = Validator.hopAir(hop, ctx.move, RADIUS)
		for _, other in solids do
			if other ~= body and other ~= goal and hits(air, other) then
				return nil
			end
		end
		for _, guard in guards do
			if guard.owner ~= body and hits(air, guard.space) then
				return nil
			end
		end
		hop.from -= shift
		return hop
	end

	local function place(index: number, from: Element, body: Element, shift: Vector3): boolean
		if index == #steps then
			local hop = finish(from, body, shift)
			if hop then
				table.insert(hops, hop)
			end
			return hop ~= nil
		end
		local step = steps[index]
		local wantX, wantZ = plan.path(index / #steps)
		local options: { Move } = {}
		local turn = ctx.rng:NextNumber(0, 2 * math.pi)
		for i = 1, SEARCH.Angles do
			local move = propose(ctx, from, shift, step, plan.shape, turn + 2 * math.pi * i / SEARCH.Angles, walls + 1)
			local _, _, toGoal = span(move.exit, goal)
			local usable = toGoal <= travel[index]
			if usable and index == #steps - 1 then
				local _, gap = landing(move.exit)
				usable = gap >= finalLow * finalReach and gap <= finalHigh * finalReach
			end
			if usable and free(move, body) then
				local dx, dz = move.exit.pos.X - wantX, move.exit.pos.Z - wantZ
				move.score = math.sqrt(dx * dx + dz * dz) + ctx.rng:NextNumber(0, SEARCH.Noise)
				table.insert(options, move)
			end
		end
		table.sort(options, function(a: Move, b: Move): boolean
			return a.score < b.score
		end)
		for i = 1, math.min(#options, SEARCH.Branches) do
			nodes -= 1
			if nodes < 0 then
				return false
			end
			local move = options[i]
			local solidCount, elementCount, guardCount = #solids, #elements, #guards
			local hopCount, airCount, wallCount = #hops, #airs, walls
			append(solids, move.solids)
			append(elements, move.elements)
			append(guards, move.guards)
			append(hops, move.hops)
			append(airs, move.airs)
			if step.bar then
				bars[move.hops[1]] = step.bar
			end
			if step.shaft then
				walls += #move.solids - 2
			end
			if place(index + 1, move.exit, move.body, move.shift) then
				return true
			end
			trim(solids, solidCount)
			trim(elements, elementCount)
			trim(guards, guardCount)
			trim(hops, hopCount)
			trim(airs, airCount)
			walls = wallCount
		end
		return false
	end

	if not place(1, start, start, STILL) then
		return nil
	end
	return { elements = elements, hops = withWalks(hops, bars) }
end

-- Tries fresh plans until one gives a valid layout. The rises of a plan must add up to the
-- full climb; its last step lands on the goal platform.
-- If nothing fits, the empty layout fails Validator.check and the caller draws a new seed.
function Path.climb(ctx: Context, makePlan: () -> Plan): Layout
	for _ = 1, SEARCH.Attempts do
		local layout = attempt(ctx, makePlan())
		if layout and Validator.check(layout, ctx) then
			return layout
		end
	end
	return { elements = {}, hops = {} }
end

return Path
