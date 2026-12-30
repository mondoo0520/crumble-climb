--!strict
-- Checks the plaza plan with numbers only. tools/test_lobby.luau runs it; the game does not.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)
local Layout = require(script.Parent.Layout)
local Pieces = require(script.Parent.Pieces)
local Signs = require(script.Parent.Signs)

local lobby = Config.Lobby
local tower = Config.Tower
local move = Config.Move :: any

type Box = { min: Vector3, max: Vector3 }
-- A turned box in the world. axes: from its middle to the middle of three sides. box: the upright box around it.
export type Placed = { item: Layout.Item, spec: Pieces.Spec, cframe: CFrame, half: Vector3, axes: { Vector3 }, box: Box }
export type Report = { failures: { string }, checks: number, numbers: { [string]: number } }

local SLACK = 0.01
local FLAT = 0.6 -- things this low count as ground
local BODY = 5 -- width of the line a player walks along
local SKY = 60 -- far things may hang over the plaza from this height on
local MAX_TURN = 40 -- degrees between the front of a sign and the direction of the spawn
local TAGS = { WT_Stall = 1, WT_StampStand = 1, WT_Display = 3, WT_Board = 2, WT_Pedestal = 3, WT_Lesson = 1 }
local SLOTS = { "trail", "dash", "land" }

local Rules = {}

local function v3(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local function put(item: Layout.Item, spec: Pieces.Spec, cframe: CFrame, size: Vector3): Placed
	local half = size / 2
	local x = cframe:VectorToWorldSpace(v3(half.X, 0, 0))
	local y = cframe:VectorToWorldSpace(v3(0, half.Y, 0))
	local z = cframe:VectorToWorldSpace(v3(0, 0, half.Z))
	local reach = v3(
		math.abs(x.X) + math.abs(y.X) + math.abs(z.X),
		math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
		math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)
	)
	local middle = cframe.Position
	return { item = item, spec = spec, cframe = cframe, half = half, axes = { x, y, z }, box = { min = middle - reach, max = middle + reach } }
end

local function putSpec(item: Layout.Item, spec: Pieces.Spec): Placed
	local scale, rot = item.scale or 1, spec.rot or v3(0, 0, 0)
	local turn = CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
	return put(item, spec, item.cframe * CFrame.new(spec.at * scale) * turn, spec.size * scale)
end

-- A box that belongs to no piece, from one place on the ground to another.
local function lane(x0: number, z0: number, x1: number, z1: number, width: number, low: number, high: number): Placed
	local dx, dz = x1 - x0, z1 - z0
	local middle = CFrame.new((x0 + x1) / 2, Layout.DeckTop + (low + high) / 2, (z0 + z1) / 2)
	return put(nil :: any, nil :: any, middle * CFrame.Angles(0, math.atan2(dx, dz), 0), v3(width, high - low, math.sqrt(dx * dx + dz * dz)))
end

-- The room the templates of an item need, as boxes. Solid: players bump into the template itself.
local function rooms(item: Layout.Item): { Placed }
	local list = {}
	local function add(at: Vector3, size: Vector3, solid: boolean)
		table.insert(list, putSpec(item, { name = "template", shape = "box", at = at, size = size, color = "Cream", solid = solid }))
	end
	local templates, props = lobby.Templates :: any, lobby.Props :: any
	if item.template then
		local room = templates[item.template]
		if room.Opening then
			local side = (room.Width - room.Opening) / 2
			for _, sign in { -1, 1 } do
				add(v3(sign * (room.Opening + side) / 2, room.Height / 2, 0), v3(side, room.Height, room.Depth), true)
			end
		elseif room.Tiers then
			local low = 0
			for _, tier in room.Tiers do
				add(v3(0, (low + tier[2]) / 2, 0), v3(tier[1], tier[2] - low, tier[1]), true)
				low = tier[2]
			end
		else
			add(v3(0, room.Height / 2, 0), v3(room.Width, room.Height, room.Depth), true)
		end
	end
	local plan = Pieces.Copies[item.kind]
	for _, copy in if plan then plan(item) else {} do
		local room, prop = templates[copy.template] or templates[copy.spare], props[copy.template]
		local size = copy.size
		if not size then
			size = (if prop then v3(prop[1], prop[2], prop[3]) else v3(room.Width, copy.height or room.Height, room.Depth)) * (copy.scale or 1)
		end
		add(copy.at + v3(0, size.Y / 2, 0), size, false)
	end
	return list
end

-- Every part of these items and the room of their templates.
function Rules.place(items: { Layout.Item }): { Placed }
	local placed = {}
	for _, item in items do
		for _, spec in (Pieces :: any)[item.kind](item) do
			table.insert(placed, putSpec(item, spec))
		end
		for _, room in rooms(item) do
			table.insert(placed, room)
		end
	end
	return placed
end

-- What Builder makes: one model per item, its parts and what hangs on them. The bigger one of parts and templates counts.
function Rules.count(items: { Layout.Item }): (number, number)
	local instances, lights = 1, 0 -- the outer model counts too
	for _, item in items do
		local plan = Pieces.Copies[item.kind]
		local own, copied = 1, 1
		for _, spec in (Pieces :: any)[item.kind](item) :: { Pieces.Spec } do
			local hung = (if spec.light then 1 else 0) + (if spec.prompt then 1 else 0) + (if spec.text then 2 else 0) + (if spec.water then 1 else 0)
			if spec.sign then
				hung += 2 * Signs.count(spec.sign.icon)
			end
			own += 1 + hung
			copied += (if spec.keep or spec.stay then 1 else 0) + (if spec.socket then hung else 0)
			lights += if spec.light then 1 else 0
		end
		for _, copy in if plan then plan(item) else {} do
			copied += copy.parts or 1
		end
		instances += math.max(own, copied)
	end
	return instances, lights
end

local function overlap(a: Box, b: Box): boolean
	return a.min.X < b.max.X - SLACK and b.min.X < a.max.X - SLACK
		and a.min.Y < b.max.Y - SLACK and b.min.Y < a.max.Y - SLACK
		and a.min.Z < b.max.Z - SLACK and b.min.Z < a.max.Z - SLACK
end

local function apart(a: Placed, b: Placed, axis: Vector3): boolean
	local length = axis.Magnitude
	if length < 1e-3 then
		return false
	end
	local reach = 0
	for i = 1, 3 do
		reach += math.abs(a.axes[i]:Dot(axis)) + math.abs(b.axes[i]:Dot(axis))
	end
	return math.abs((b.cframe.Position - a.cframe.Position):Dot(axis)) >= reach - SLACK * length
end

-- Do two turned boxes share room? A hill is round: for it the nearest place of the other box counts.
local function meet(a: Placed, b: Placed): boolean
	if not overlap(a.box, b.box) then
		return false
	end
	if b.spec and b.spec.shape == "dome" then
		a, b = b, a
	end
	if a.spec and a.spec.shape == "dome" then
		local at = b.cframe:PointToObjectSpace(v3(a.cframe.Position.X, b.cframe.Position.Y, a.cframe.Position.Z))
		local near = v3(math.max(0, math.abs(at.X) - b.half.X), math.max(0, math.abs(at.Y) - b.half.Y), math.max(0, math.abs(at.Z) - b.half.Z))
		return near.Magnitude < a.half.X
	end
	for i = 1, 3 do
		if apart(a, b, a.axes[i]) or apart(a, b, b.axes[i]) then
			return false
		end
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if apart(a, b, a.axes[i]:Cross(b.axes[j])) then
				return false
			end
		end
	end
	return true
end

-- Does the straight line between two places go through the box?
local function crosses(p: Placed, from: Vector3, to: Vector3): boolean
	local a, b = p.cframe:PointToObjectSpace(from), p.cframe:PointToObjectSpace(to)
	local way, half = b - a, p.half
	local enter, leave = 0, 1
	for _, axis in { { a.X, way.X, half.X }, { a.Y, way.Y, half.Y }, { a.Z, way.Z, half.Z } } do
		local start, step, reach = axis[1], axis[2], axis[3]
		if math.abs(step) < 1e-6 then
			if math.abs(start) > reach then
				return false
			end
		else
			local t0, t1 = (-reach - start) / step, (reach - start) / step
			enter, leave = math.max(enter, math.min(t0, t1)), math.min(leave, math.max(t0, t1))
		end
	end
	return enter < leave
end

function Rules.check(items: { Layout.Item }): Report
	local report: Report = { failures = {}, checks = 0, numbers = {} }
	local function check(ok: boolean, text: string)
		report.checks += 1
		if not ok then
			table.insert(report.failures, text)
		end
	end
	local placed = Rules.place(items)
	local spawn, deck, floor = lobby.Spawn, lobby.Deck, Layout.DeckTop

	-- 1. Nothing in the tower's place or off the deck.
	local keep = tower.FloorSize / 2 + lobby.TowerMargin
	local towerBox = { min = v3(-keep, -1e4, -keep), max = v3(keep, 1e4, keep) }
	local plazaBox = { min = v3(deck.MinX, -1e4, deck.MinZ), max = v3(deck.MaxX, floor + SKY, deck.MaxZ) }
	local function where(p: Placed): string
		return `{p.item.name} {p.spec.name or p.spec.shape} at {p.spec.at}`
	end
	for _, p in placed do
		local ground = p.spec.shape == "dome" -- hills go over the rim of the deck
		check(not overlap(p.box, towerBox), `{where(p)}: in the tower's place`)
		if p.item.far then
			check(not overlap(p.box, plazaBox), `{where(p)}: far, but on the plaza`)
		else
			check(
				ground
					or p.box.min.X >= deck.MinX - SLACK and p.box.max.X <= deck.MaxX + SLACK
						and p.box.min.Z >= deck.MinZ - SLACK and p.box.max.Z <= deck.MaxZ + SLACK,
				`{where(p)}: off the deck`
			)
		end
		check((lobby.Colors :: any)[p.spec.color] ~= nil, `{where(p)}: unknown color {p.spec.color}`)
	end

	-- 2. No two pieces stand in each other. Only what was lifted onto a hill may stand in it.
	local found: { [string]: boolean } = {}
	local function lifted(p: Placed): boolean
		return p.item.base == true or p.item.cframe.Position.Y > floor + SLACK
	end
	for i, a in placed do
		if a.spec.hidden and not a.spec.solid or a.item.far then
			continue
		end
		for j = i + 1, #placed do
			local b = placed[j]
			if a.item == b.item or b.item.far or b.spec.hidden and not b.spec.solid or not overlap(a.box, b.box) then
				continue
			end
			local deep = math.min(a.box.max.Y, b.box.max.Y) - math.max(a.box.min.Y, b.box.min.Y)
			if (a.item.flat or b.item.flat) and (a.item.flat == b.item.flat or deep <= FLAT) then
				continue
			elseif (a.spec.shape == "dome" or b.spec.shape == "dome") and lifted(a) and lifted(b) then
				continue
			end
			local text = `{a.item.name} and {b.item.name} overlap`
			if not found[text] and meet(a, b) then
				found[text] = true
				check(false, text)
			end
		end
	end
	check(true, "overlap scan ran")

	-- 3. The ways are wide, free and not steep.
	local terrace = lobby.Terrace
	local function clear(region: Placed, name: string, onGround: boolean, bump: boolean)
		for _, p in placed do
			if not (p.item.flat and not onGround) and (p.spec.solid or not bump) and not (p.spec.hidden and not p.spec.solid) then
				if overlap(region.box, p.box) and meet(region, p) then
					return check(false, `{where(p)}: in the way {name}`)
				end
			end
		end
		check(true, name)
	end
	for _, way in lobby.Ways :: { any } do
		check(way.Width >= lobby.MinWay, `the way {way.Name} is narrower than {lobby.MinWay}`)
		local high = lobby.WayClear + (if way.Bare then terrace.Top else 0)
		clear(lane(way.X0, way.Z0, way.X1, way.Z1, way.Width, FLAT, high), way.Name, not way.Bare, false)
	end
	local slope = math.deg(math.atan(terrace.Top / terrace.Ramp))
	report.numbers.rampDegrees = slope
	check(slope <= lobby.MaxSlope, "the ramp is too steep")
	for _, p in placed do
		if p.spec.shape == "dome" and not p.item.far then
			local rim = math.deg(2 * math.atan(p.spec.size.Y / p.half.X))
			check(rim <= lobby.MaxSlope, `{p.item.name} is {rim} degrees steep`)
		end
	end

	-- 4. Every zone is close, and nothing stands on the line to it.
	check(math.abs(spawn.X - tower.StartLocal.X) < SLACK, "spawn and tower start are not in line")
	local prompts: { Placed } = {}
	for _, zone in lobby.Zones :: { any } do
		local x, z, length = spawn.X, spawn.Z, 0
		local stops = table.clone(zone.Via or {})
		table.insert(stops, zone.Goal)
		for i, stop in stops do
			clear(lane(x, z, stop.X, stop.Z, BODY, FLAT, 6), `to {zone.Key} {i}`, zone.Key ~= "Rank", true)
			length += math.sqrt((stop.X - x) ^ 2 + (stop.Z - z) ^ 2)
			x, z = stop.X, stop.Z
		end
		local seconds = length / lobby.Speed
		report.numbers[`seconds{zone.Key}`] = seconds
		check(seconds <= (if zone.Key == "Tower" then lobby.MaxSeconds.Tower else lobby.MaxSeconds.Zone), `{zone.Key} is {seconds} seconds away`)
	end

	-- 5. Every sign can be read from the spawn: big enough, turned to it, nothing in front of it.
	local signs = 0
	for _, p in placed do
		if p.spec.tag ~= nil and p.spec.prompt then
			table.insert(prompts, p)
		end
		local sign = p.spec.sign
		if not sign then
			continue
		end
		signs += 1
		local at, plan = p.cframe.Position, sign.plan
		local dx, dz = at.X - spawn.X, at.Z - spawn.Z
		local far = math.sqrt(dx * dx + dz * dz)
		local glyph = Signs.Text * Signs.Glyph / plan.pixelsPerStud
		report.numbers[`letters{p.item.name}`] = glyph / far
		check(glyph / far >= lobby.MinSign, `the letters of {p.item.name} are only {glyph / far} of the distance`)
		local look = p.cframe:VectorToWorldSpace(v3(0, 0, -1))
		local turned = math.deg(math.acos(math.min(1, -(look.X * dx + look.Z * dz) / far)))
		check(turned <= MAX_TURN, `{p.item.name} is turned {turned} degrees away from the spawn`)
		local back = lobby.Eye.Back / far
		local eye = v3(spawn.X - dx * back, floor + lobby.Eye.Height, spawn.Z - dz * back)
		local hider: string? = nil
		for i = -4, 4 do
			for j = -1, 1 do
				local spot = p.cframe:PointToWorldSpace(v3(plan.half * i / 4, plan.height * j * 0.45, -p.half.Z))
				for _, other in placed do
					if not hider and other.item ~= p.item and not other.spec.hidden and crosses(other, eye, spot) then
						hider = other.item.name
					end
				end
			end
		end
		check(hider == nil, `{p.item.name} is hidden behind {hider}`)
	end
	check(signs == #lobby.Zones, `{signs} signs for {#lobby.Zones} zones`)

	-- 6. Tags, slots and prompts, and how far the things to buy are from the way to the tower.
	local tags: { [string]: number } = {}
	local slots: { [string]: number } = {}
	local walk = lobby.Ways[1]
	for _, p in placed do
		local tag = p.spec.tag
		if not tag then
			continue
		end
		tags[tag] = (tags[tag] or 0) + 1
		if tag == "WT_Stall" or tag == "WT_Display" then
			local near = math.max(walk.X0 - walk.Width / 2 - p.box.max.X, p.box.min.X - walk.X0 - walk.Width / 2)
			report.numbers[`fromWay{p.item.name}`] = near
			check(near > 0 and near <= lobby.Near, `{p.item.name} is {near} from the path`)
		end
		if tag == "WT_Display" and p.spec.attributes then
			slots[p.spec.attributes.Slot] = (slots[p.spec.attributes.Slot] or 0) + 1
		end
	end
	for tag, wanted in TAGS do
		check(tags[tag] == wanted, `{tag}: {tags[tag] or 0} parts instead of {wanted}`)
	end
	for _, slot in SLOTS do
		check(slots[slot] == 1, `{slots[slot] or 0} displays for {slot}`)
	end
	for i, a in prompts do
		for j = i + 1, #prompts do
			local gap = (a.cframe.Position - prompts[j].cframe.Position).Magnitude
			check(gap > lobby.Prompt.Apart, `the prompts of {a.item.name} and {prompts[j].item.name} are {gap} apart`)
		end
	end
	local dash = lobby.Places.DisplayDash
	clear(lane(dash.X, dash.Z + 4.2, dash.X, dash.Z + move.DashDistance, 3, 1.2, 6), "of the dash streak", true, false)

	-- 7. Budget.
	local instances, lights = Rules.count(items)
	report.numbers.instances, report.numbers.lights = instances, lights
	check(instances <= lobby.Budget.Instances, "too many instances")
	check(lights <= lobby.Budget.Lights, "too many lights")

	-- 8. Practice: numbered platforms in the slow zone, and a free start for the lesson that looks along the course.
	local p, cfg = Layout.practice(), lobby.Practice
	local zone, start, lesson = cfg.Zone, cfg.Start, cfg.Lesson
	local steps: { [number]: Placed } = {}
	for _, part in placed do
		if part.item.kind ~= "Practice" then
			continue
		end
		local box, step = part.box, part.spec.attributes and part.spec.attributes.Step
		check(box.min.X >= zone.MinX and box.max.X <= zone.MaxX and box.min.Z >= zone.MinZ and box.max.Z <= zone.MaxZ, `{where(part)}: not in the practice zone`)
		if step then
			check(steps[step] == nil and part.spec.name == "Platform" and part.spec.solid == true, `{where(part)}: step {step} twice, or not a platform`)
			steps[step] = part
		end
	end
	for i, block in { p.step, p.first, p.second, p.third, p.exit } do
		local part = steps[i]
		check(part ~= nil and math.abs(part.box.max.Y - floor - block.top) < SLACK, `practice step {i} is missing or not the platform {i}`)
	end
	check(#steps == 5, `{#steps} practice steps`)
	for name, at in { Start = start, Lesson = lesson } :: { [string]: any } do
		check(at.X > zone.MinX and at.X < zone.MaxX and at.Z > zone.MinZ and at.Z < zone.MaxZ, `practice {name} is not in the zone`)
	end
	local gap = p.step.x0 - start.X
	check(gap >= 3 and gap <= 7 and math.abs(start.Z - cfg.Z) < 1, `the lesson starts {gap} from the first platform`)
	check(Layout.at(0, 0, start.Yaw):VectorToWorldSpace(v3(0, 0, -1)).X > 0.99, "the lesson does not start with a look along the course")
	clear(lane(start.X - 2, start.Z, start.X + 2, start.Z, 4, FLAT, 7), "of the lesson start", true, false)
	check(math.abs(lesson.Z - cfg.Z) > cfg.First.Depth / 2 + 2, "the prompt of the lesson stands on the course")

	-- 9. Every move is possible, and each lesson needs its ability.
	for i, hop in p.hops do
		local use = Reach.use(hop, move)
		report.numbers[`hop{i}_{hop.kind}`] = use
		check(use <= cfg.MaxUse, `practice hop {i} ({hop.kind}) uses {use}`)
	end
	-- A body stands with its middle on the edge, so the gap to fly is up to a body width shorter.
	local lean = 2 * Config.Validate.BodyRadius
	local function reaches(kind: string, gap: number, rise: number): boolean
		return Reach.maxDistance(kind, rise, move) >= gap - lean
	end
	local rise = p.second.top - p.first.top
	check(cfg.DoubleGap > Reach.maxDistance("jump", 0, move), "double jump gap: a single jump covers it")
	for _, kind in { "jump", "dash", "dashjump" } do
		check(not reaches(kind, cfg.DoubleGap, rise), `double jump gap: possible with {kind}`)
	end
	for _, kind in { "jump", "dash", "double" } do
		check(not reaches(kind, cfg.DashGap, p.third.top - p.second.top), `dash gap: possible with {kind}`)
	end
	local high = Reach.maxRise("double", move)
	check(p.exit.top - p.third.top > high, "chimney: a double jump gets out")
	check(math.min(p.second.top, p.third.top) > high, "a double jump from the ground skips a station")
	check(cfg.Shaft.Kicks >= 2, "chimney: fewer than two kicks")
	-- The running part at full speed plus the air time of each move.
	local seconds = (p.shaftX - p.step.x0) / move.Speed
	for _, hop in p.hops do
		if hop.kind == "wall" or hop.from.X == hop.to.X then
			seconds += 2 * move.WallKickVertical / Reach.jumpVelocity(move.WallKickVertical, move.Gravity)
		end
	end
	report.numbers.practiceSeconds = seconds
	check(seconds <= cfg.Seconds, "practice course is too long")
	return report
end

return Rules
