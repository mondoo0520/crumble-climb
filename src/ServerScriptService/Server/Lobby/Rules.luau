--!strict
-- Checks the plaza plan with numbers only. tools/test_lobby.luau runs it; the game does not.

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local Reach = require(Shared.Reach)
local Layout = require(script.Parent.Layout)
local Pieces = require(script.Parent.Pieces)

local lobby = Config.Lobby
local tower = Config.Tower
local move = Config.Move :: any

type Box = { min: Vector3, max: Vector3 }
export type Placed = { item: Layout.Item, spec: Pieces.Spec, box: Box }
export type Report = { failures: { string }, checks: number, numbers: { [string]: number } }

local SLACK = 0.01
local FLAT = 0.6 -- things this low count as ground on the path
local TAGS = { WT_Stall = 1, WT_StampStand = 1, WT_Display = 1, WT_Board = 2, WT_Pedestal = 3 }

local Rules = {}

local function boxOf(cframe: CFrame, size: Vector3): Box
	local x = cframe:VectorToWorldSpace(Vector3.new(size.X / 2, 0, 0))
	local y = cframe:VectorToWorldSpace(Vector3.new(0, size.Y / 2, 0))
	local z = cframe:VectorToWorldSpace(Vector3.new(0, 0, size.Z / 2))
	local half = Vector3.new(
		math.abs(x.X) + math.abs(y.X) + math.abs(z.X),
		math.abs(x.Y) + math.abs(y.Y) + math.abs(z.Y),
		math.abs(x.Z) + math.abs(y.Z) + math.abs(z.Z)
	)
	return { min = cframe.Position - half, max = cframe.Position + half }
end

function Rules.localCFrame(spec: Pieces.Spec): CFrame
	local rot = spec.rot or Vector3.new(0, 0, 0)
	return CFrame.new(spec.at) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
end

-- The room a template needs, as one box, or one on each side of its opening.
local function templateBoxes(item: Layout.Item): { Placed }
	local room = (lobby.Templates :: any)[item.template]
	local boxes = {}
	local function add(x: number, width: number)
		local size = Vector3.new(width, room.Height, room.Depth)
		local spec: Pieces.Spec =
			{ name = "template", shape = "box", at = Vector3.new(x, room.Height / 2, 0), size = size, color = "Cream" }
		table.insert(boxes, { item = item, spec = spec, box = boxOf(item.cframe * CFrame.new(spec.at), size) })
	end
	if room.Opening then
		local side = (room.Width - room.Opening) / 2
		add((room.Opening + side) / 2, side)
		add(-(room.Opening + side) / 2, side)
	else
		add(0, room.Width)
	end
	return boxes
end

-- Every part of these items with its world box.
function Rules.place(items: { Layout.Item }): { Placed }
	local placed = {}
	for _, item in items do
		for _, spec in (Pieces :: any)[item.kind](item.variant) do
			table.insert(placed, { item = item, spec = spec, box = boxOf(item.cframe * Rules.localCFrame(spec), spec.size) })
		end
	end
	return placed
end

-- What Builder makes: one model per item, and what hangs on the parts.
function Rules.count(items: { Layout.Item }, placed: { Placed }): (number, number)
	local instances, lights = 1 + #items, 0 -- the outer model counts too
	for _, p in placed do
		local spec = p.spec
		instances += 1 + (if spec.light then 1 else 0) + (if spec.prompt then 1 else 0) + (if spec.text then 2 else 0)
		lights += if spec.light then 1 else 0
	end
	return instances, lights
end

local function overlap(a: Box, b: Box): boolean
	return a.min.X < b.max.X - SLACK and b.min.X < a.max.X - SLACK
		and a.min.Y < b.max.Y - SLACK and b.min.Y < a.max.Y - SLACK
		and a.min.Z < b.max.Z - SLACK and b.min.Z < a.max.Z - SLACK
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
	-- Counted before the template boxes come in: the stand-ins have more instances than the templates.
	local instances, lights = Rules.count(items, placed)
	for _, item in items do
		if item.template then
			table.move(templateBoxes(item), 1, 2, #placed + 1, placed)
		end
	end
	local floor = Layout.DeckTop

	-- 1. Nothing in the tower's place, in the path or off the deck.
	local keep = tower.FloorSize / 2 + lobby.TowerMargin
	local towerBox = { min = Vector3.new(-keep, -1e4, -keep), max = Vector3.new(keep, 1e4, keep) }
	local path, deck = lobby.Path, lobby.Deck
	local pathBox = {
		min = Vector3.new(path.X - path.Width / 2, floor + FLAT, path.Back),
		max = Vector3.new(path.X + path.Width / 2, floor + path.Clear, -keep),
	}
	check(path.Width >= 14, "path is narrower than 14")
	for _, p in placed do
		local at = `{p.item.name} {p.spec.name or p.spec.shape} at {p.spec.at}`
		check(not overlap(p.box, towerBox), `{at}: in the tower's place`)
		check(not overlap(p.box, pathBox), `{at}: in the path`)
		check(
			p.box.min.X >= deck.MinX - SLACK and p.box.max.X <= deck.MaxX + SLACK
				and p.box.min.Z >= deck.MinZ - SLACK and p.box.max.Z <= deck.MaxZ + SLACK,
			`{at}: off the deck`
		)
		check((lobby.Colors :: any)[p.spec.color] ~= nil, `{at}: unknown color {p.spec.color}`)
	end

	-- 2. No two pieces stand in each other.
	for i, a in placed do
		for j = i + 1, #placed do
			local b = placed[j]
			if a.item ~= b.item and not a.item.flat and not b.item.flat and overlap(a.box, b.box) then
				check(false, `{a.item.name} and {b.item.name} overlap`)
			end
		end
	end
	check(true, "overlap scan ran")

	-- 3. Spawn, walk and the way in.
	local spawn, start = lobby.Spawn, tower.StartLocal
	check(math.abs(spawn.X - path.X) < SLACK and math.abs(start.X - path.X) < SLACK, "spawn, path and tower start are not in line")
	local walk = (-tower.FloorSize / 2 - (spawn.Z - spawn.Size / 2)) / move.Speed
	report.numbers.walkSeconds = walk
	check(walk < lobby.MaxWalk, "the walk to the tower is too long")

	-- 4. Tags, and how far the useful pieces are from the path.
	local tags: { [string]: number } = {}
	for _, p in placed do
		local tag = p.spec.tag
		if tag then
			tags[tag] = (tags[tag] or 0) + 1
			if tag == "WT_Stall" or tag == "WT_StampStand" or tag == "WT_Display" then
				local near = math.max(pathBox.min.X - p.box.max.X, p.box.min.X - pathBox.max.X)
				report.numbers[`{tag}FromPath`] = near
				check(near > 0 and near <= lobby.Near, `{tag} is {near} from the path`)
			end
		end
	end
	for tag, wanted in TAGS do
		check(tags[tag] == wanted, `{tag}: {tags[tag] or 0} parts instead of {wanted}`)
	end

	-- 5. Budget.
	report.numbers.instances, report.numbers.lights = instances, lights
	check(instances <= lobby.Budget.Instances, "too many instances")
	check(lights <= lobby.Budget.Lights, "too many lights")

	-- 6. Practice: every move is possible, and each lesson needs its ability.
	local p, cfg = Layout.practice(), lobby.Practice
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
