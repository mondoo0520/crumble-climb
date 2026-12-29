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

-- A vertical shaft climbed by kicking off two facing walls in turn.
export type Shaft = {
	lead: number, -- height of the first wall contact above the shaft base
	kicks: number,
	kickRise: number,
}
-- One hop onto a new platform. With `shaft`, that platform is the shaft base.
export type Step = { kind: string, rise: number, size: number, shaft: Shaft? }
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
	WallExtra = 4, -- wall left above the last contact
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

---- Search ----

type Move = { solids: { Element }, hops: { Hop }, airs: { Air }, exit: Element, score: number }

-- Share of the max reach (under a ceiling `free` above the feet) a hop should use on this tier.
local function band(ctx: Context, kind: string, rise: number, free: number): (number, number)
	local range = ctx.validate.TierUse[ctx.tier]
	local low, high = range[1], range[2]
	if kind == "dash" or kind == "dashjump" then
		local plain = Reach.maxDistance("jump", rise, ctx.move)
		low = math.max(low, plain * SEARCH.Beyond / Reach.maxDistance(kind, rise, ctx.move, nil, free))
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

-- A random move for one step: the new platform, or a whole shaft with its exit platform.
local function propose(ctx: Context, from: Element, step: Step, shape: string, angle: number, wallId: number): Move
	local rng = ctx.rng
	local under = from.pos.Y + from.size.Y / 2
	local top, free = under + step.rise, room(under)
	local low, high = band(ctx, step.kind, step.rise, free)
	local gap = rng:NextNumber(low, high) * Reach.maxDistance(step.kind, step.rise, ctx.move, nil, free)
	local shaft = step.shaft
	if not shaft then
		local target = platform(shape, 0, top, 0, step.size, step.size)
		slide(from, target, math.cos(angle), math.sin(angle), 0, 0, gap)
		local a, b = span(from, target)
		local hop: Hop = { from = a, to = b, kind = step.kind }
		return { solids = { target }, hops = { hop }, airs = { Validator.hopAir(hop, ctx.move, RADIUS) }, exit = target, score = 0 }
	end

	-- Enter through the open side: the walls stand left and right of the entry direction.
	local quarter = math.floor(angle / (math.pi / 2) + 0.5) % 4
	local dx, dz = ({ 1, 0, -1, 0 })[quarter + 1], ({ 0, 1, 0, -1 })[quarter + 1]
	local side = if rng:NextInteger(0, 1) == 0 then 1 else -1 -- first wall kicked
	local ux, uz = math.abs(dz) * side, math.abs(dx) * side
	local lastKick = room(top + shaft.lead + (shaft.kicks - 1) * shaft.kickRise) -- the one closest to the ceiling
	local wallLow, wallHigh = band(ctx, "wall", shaft.kickRise, lastKick)
	local width = rng:NextNumber(wallLow, wallHigh)
		* Reach.maxDistance("wall", shaft.kickRise, ctx.move, nil, lastKick)
	local function sized(along: number, height: number, depth: number): Vector3
		return if ux ~= 0 then Vector3.new(along, height, depth) else Vector3.new(depth, height, along)
	end

	local base = platform("box", 0, top, 0, 1, 1)
	base.size = sized(width, SEARCH.Thickness, SEARCH.ShaftBaseDepth)
	local shift = rng:NextNumber(-SEARCH.ShaftOffset, SEARCH.ShaftOffset)
	slide(from, base, dx, dz, ux * shift, uz * shift, gap)
	local cx, cz = base.pos.X, base.pos.Z
	local function at(along: number, y: number): Vector3
		return Vector3.new(cx + ux * along, y, cz + uz * along)
	end

	local a, b = span(from, base)
	local entry: Hop = { from = a, to = b, kind = step.kind }
	local hops: { Hop } = { entry }
	local face, y = 1, top + shaft.lead
	table.insert(hops, {
		from = at(width * (0.5 - SEARCH.Approach), top),
		to = at(width / 2, y),
		kind = "jump",
	})
	for _ = 1, shaft.kicks do
		table.insert(hops, {
			from = at(face * width / 2, y),
			to = at(-face * width / 2, y + shaft.kickRise),
			kind = "wall",
		})
		face, y = -face, y + shaft.kickRise
	end

	-- `face` is now the exit side and y the exit height. The exit sits on top of that wall.
	local exit = platform("box", 0, y, 0, 1, 1)
	exit.size = sized(step.size, SEARCH.Thickness, step.size)
	exit.pos = at(face * (width + step.size) / 2, y - SEARCH.Thickness / 2)
	local bottom = top - SEARCH.Thickness
	local function wall(sign: number, wallTop: number, id: number): Element
		return {
			kind = "wall",
			shape = "box",
			pos = at(sign * (width + SEARCH.WallThickness) / 2, (bottom + wallTop) / 2),
			size = sized(SEARCH.WallThickness, wallTop - bottom, SEARCH.ShaftDepth),
			wallId = id,
		}
	end
	local exitWall = wall(face, y - SEARCH.Thickness, wallId)
	local farWall = wall(-face, y - shaft.kickRise + SEARCH.WallExtra, wallId + 1)
	local left, right = at(-width / 2, 0), at(width / 2, 0)
	local inside: Air = {
		ax = left.X,
		az = left.Z,
		bx = right.X,
		bz = right.Z,
		low = top,
		high = y + Config.Tower.CharacterHeight,
		radius = RADIUS,
	}
	return {
		solids = { base, exitWall, farWall, exit },
		hops = hops,
		airs = { Validator.hopAir(entry, ctx.move, RADIUS), inside },
		exit = exit,
		score = 0,
	}
end

-- Adds a "walk" hop wherever the way across a platform is too long to count as one spot.
local function withWalks(hops: { Hop }): { Hop }
	local full: { Hop } = {}
	for i, hop in hops do
		local before = hops[i - 1]
		if before and (hop.from - before.to).Magnitude > Config.Validate.WalkOver then
			table.insert(full, { from = before.to, to = hop.from, kind = "walk" })
		end
		table.insert(full, hop)
	end
	return full
end

-- One attempt at following a plan. Returns nil if it runs out of nodes.
local function attempt(ctx: Context, plan: Plan): Layout?
	local steps = plan.steps
	local start, goal = Validator.startPad(ctx), Validator.goalPad(ctx)
	local pillar = Validator.exitStep()
	local solids: { Element } = { start, goal, pillar }
	local fixed = #solids
	local hops: { Hop } = {}
	local airs: { Air } = {}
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
		local _, high = band(ctx, after.kind, after.rise, math.huge)
		local shaft = after.shaft
		travel[i] = travel[i + 1] + high * Reach.maxDistance(after.kind, after.rise, ctx.move) + after.size
		if shaft then
			travel[i] += Reach.maxDistance("wall", shaft.kickRise, ctx.move)
		end
	end

	local hole = Config.Tower.HoleLocal
	local holeHalf = Config.Tower.HoleSize / 2
	local function free(move: Move, from: Element): boolean
		for _, e in move.solids do
			local hx, hz = e.size.X / 2, e.size.Z / 2
			if math.abs(e.pos.X) + hx > limit or math.abs(e.pos.Z) + hz > limit then
				return false
			end
			if e.pos.X - hx < hole.X + holeHalf and e.pos.Z - hz < hole.Z + holeHalf then
				return false -- keep the whole column above the entry hole open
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
		end
		for i, air in move.airs do
			for _, other in solids do
				if other ~= from and hits(air, other) then
					return false
				end
			end
			-- The hop into a shaft must also clear the shaft's own walls.
			if i == 1 and #move.solids > 1 and (hits(air, move.solids[2]) or hits(air, move.solids[3])) then
				return false
			end
		end
		return true
	end

	local function finish(from: Element): Hop?
		local hop, gap = landing(from)
		if not hop or gap < finalLow * finalReach or gap > finalHigh * finalReach then
			return nil
		end
		local air = Validator.hopAir(hop, ctx.move, RADIUS)
		for _, other in solids do
			if other ~= from and other ~= goal and hits(air, other) then
				return nil
			end
		end
		return hop
	end

	local function place(index: number, from: Element): boolean
		if index == #steps then
			local hop = finish(from)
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
			local move = propose(ctx, from, step, plan.shape, turn + 2 * math.pi * i / SEARCH.Angles, walls + 1)
			local _, _, toGoal = span(move.exit, goal)
			local usable = toGoal <= travel[index]
			if usable and index == #steps - 1 then
				local _, gap = landing(move.exit)
				usable = gap >= finalLow * finalReach and gap <= finalHigh * finalReach
			end
			if usable and free(move, from) then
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
			local solidCount, hopCount, airCount, wallCount = #solids, #hops, #airs, walls
			for _, e in move.solids do
				table.insert(solids, e)
			end
			for _, hop in move.hops do
				table.insert(hops, hop)
			end
			for _, air in move.airs do
				table.insert(airs, air)
			end
			if step.shaft then
				walls += 2
			end
			if place(index + 1, move.exit) then
				return true
			end
			for k = #solids, solidCount + 1, -1 do
				solids[k] = nil
			end
			for k = #hops, hopCount + 1, -1 do
				hops[k] = nil
			end
			for k = #airs, airCount + 1, -1 do
				airs[k] = nil
			end
			walls = wallCount
		end
		return false
	end

	if not place(1, start) then
		return nil
	end
	return { elements = table.move(solids, fixed + 1, #solids, 1, {}), hops = withWalks(hops) }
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
