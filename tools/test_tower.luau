--!strict
-- Tests for the pure tower logic. Run from the project folder: lune run tools/test_tower.luau

local process = require("@lune/process")
local harness = require("./harness")

local SEEDS = 200
local VARIETY_SEEDS = 20
local Vector3 = harness.Vector3
local Config = harness.load("ReplicatedStorage/Shared/Config")
local Reach = harness.load("ReplicatedStorage/Shared/Reach")
local Validator = harness.load("ServerScriptService/Server/Tower/Validator")
local Planner = harness.load("ServerScriptService/Server/Tower/Planner")
local SectionList = harness.load("ServerScriptService/Server/Tower/SectionList")
local move = Config.Move

local passed, total, shown = 0, 0, 0
local function check(ok: boolean, name: string)
	total += 1
	if ok then
		passed += 1
	elseif shown < 40 then
		shown += 1
		print("FAIL " .. name)
	end
end
local function near(value: number, expected: number, slack: number, name: string)
	check(math.abs(value - expected) <= slack, `{name}: got {value}, expected {expected}`)
end

local function context(tier: number, seed: number): any
	return {
		rng = harness.rng(seed),
		tier = tier,
		start = Config.Tower.StartLocal,
		goal = Config.Tower.GoalLocal,
		move = move,
		validate = Config.Validate,
	}
end
local function useAs(hop: any, kind: string): number
	return Reach.use({ from = hop.from, to = hop.to, kind = kind }, move)
end

-- 1. Reach values
near(Reach.maxDistance("jump", 0, move), 10.84, 0.01, "jump distance")
near(Reach.maxRise("jump", move), 7.2, 1e-6, "jump rise")
near(Reach.maxRise("double", move), 13.2, 1e-6, "double rise")
near(Reach.maxDistance("dash", 0, move), 18, 1e-6, "dash distance")
near(Reach.maxDistance("wall", 0, move), 12, 1e-6, "wall distance")
near(Reach.maxDistance("bounce", 0, move, move.JumpHeight), Reach.maxDistance("jump", 0, move), 1e-6, "bounce = jump")
check(Reach.airTime(Reach.jumpVelocity(7.2, move.Gravity), 7.3, move.Gravity) == nil, "airTime above the apex is nil")
check(Reach.maxDistance("double", 13.2, move) > 0, "double reaches its own max rise")
check(Reach.maxDistance("double", 0, move) > Reach.maxDistance("jump", 0, move), "double beats jump")
check(Reach.maxDistance("doubledash", 0, move) > Reach.maxDistance("dashjump", 0, move), "doubledash beats dashjump")
for kind, rise in { jump = 7.2, double = 13.2, dash = 0, dashjump = 7.2, doubledash = 13.2, wall = 7 } :: { [string]: number } do
	local hop = { from = Vector3.new(0, 0, 0), to = Vector3.new(1, rise + 0.2, 0), kind = kind }
	check(Reach.use(hop, move) > 1, `{kind} too high`)
	check(Reach.maxDistance(kind, rise + 0.2, move) == 0, `{kind} has no reach when too high`)
end

-- 2..5. Sections
local summary: { string } = {}
for _, section in SectionList do
	local means: { number } = {}
	local fewest, most = math.huge, 0
	for tier = 1, 3 do
		local sum, count = 0, 0
		local seen: { [string]: number } = {}
		for seed = 1, SEEDS do
			local label = `{section.Id} tier {tier} seed {seed}`
			local ctx = context(tier, seed)
			local layout = section.layout(ctx)
			local ok, problems = Validator.check(layout, ctx)
			check(ok, `{label}: {table.concat(problems, "; ")}`)
			fewest, most = math.min(fewest, #layout.elements), math.max(most, #layout.elements)

			local special, plain = 0, true
			local base: any = nil
			for i, hop in layout.hops do
				if hop.kind ~= "walk" then
					sum += Reach.use(hop, move)
					count += 1
				end
				local kind = hop.kind
				if kind ~= "jump" and kind ~= "walk" then
					plain = false
				end
				if section.Tag == "dash" and (kind == "dash" or kind == "dashjump") then
					special += 1
					check(useAs(hop, "jump") > 1, `{label}: hop {i} works as a plain jump`)
				elseif section.Tag == "double" and kind == "double" then
					special += 1
					check(useAs(hop, "jump") > 1, `{label}: hop {i} works as a plain jump`)
				elseif section.Tag == "wall" and kind == "wall" then
					-- A jump cannot start on a wall, so compare the whole shaft with one jump.
					if layout.hops[i - 1].kind ~= "wall" then
						base = layout.hops[i - 1].from
					end
					if layout.hops[i + 1].kind ~= "wall" then
						special += 1
						local shaft = { from = base, to = hop.to }
						check(useAs(shaft, "jump") > 1 and useAs(shaft, "double") > 1, `{label}: shaft can be jumped`)
					end
				end
			end
			if section.Tag == "basic" then
				check(plain, `{label}: needs more than plain jumps`)
			else
				check(special > 0, `{label}: never needs its move`)
			end
			if section.Tag == "wall" then
				local walls: { [number]: boolean } = {}
				local distinct = true
				for _, e in layout.elements do
					if e.kind == "wall" then
						distinct = distinct and e.wallId ~= nil and not walls[e.wallId]
						walls[e.wallId or 0] = true
					end
				end
				check(distinct and next(walls) ~= nil, `{label}: walls share a wallId`)
			end

			if seed <= VARIETY_SEEDS then
				local key = ""
				for i = 1, math.min(5, #layout.elements) do
					local p = layout.elements[i].pos
					key ..= string.format("%.2f,%.2f,%.2f;", p.X, p.Y, p.Z)
				end
				check(seen[key] == nil, `{label}: same layout as seed {seen[key]}`)
				seen[key] = seed
			end
		end
		means[tier] = sum / count
	end
	check(means[3] > means[1], `{section.Id}: tier 3 is not harder than tier 1`)
	table.insert(
		summary,
		string.format("%s: elements %d-%d, mean use %.3f / %.3f / %.3f", section.Id, fewest, most, means[1], means[2], means[3])
	)
end

-- 6. Planner
local tags: { [string]: string } = {}
for _, section in SectionList do
	tags[section.Id] = section.Tag
end
local function planText(plan: any): string
	local parts = {}
	for _, entry in plan do
		table.insert(parts, `{entry.sectionId}/{entry.tier}/{entry.seed}`)
	end
	return table.concat(parts, " ")
end
local plans: { [string]: boolean } = {}
local different = 0
for seed = 1, SEEDS do
	local plan = Planner.plan(seed)
	local text = planText(plan)
	check(#plan == 8, `plan {seed}: {#plan} floors`)
	check(tags[plan[1].sectionId] == "basic", `plan {seed}: floor 1 is not basic`)
	check(text == planText(Planner.plan(seed)), `plan {seed}: not repeatable`)
	local clean, seeds = true, {}
	for i, entry in plan do
		clean = clean and entry.tier == Config.Tower.TierByFloor[i] and not seeds[entry.seed]
		clean = clean and (i == 1 or entry.sectionId ~= plan[i - 1].sectionId)
		seeds[entry.seed] = true
	end
	check(clean, `plan {seed}: repeat, wrong tier or shared seed`)
	if not plans[text] then
		plans[text] = true
		different += 1
	end
end
check(different == SEEDS, `only {different} different plans`)

-- 7. Broken layouts must be caught
local function caught(name: string, sectionIndex: number, expected: string, breakIt: (layout: any) -> ())
	local ctx = context(2, 7)
	local layout = SectionList[sectionIndex].layout(ctx)
	check((Validator.check(layout, ctx)), `{name}: sound before breaking`)
	breakIt(layout)
	local ok, problems = Validator.check(layout, ctx)
	check(not ok and string.find(table.concat(problems, "; "), expected, 1, true) ~= nil, `{name}: not caught`)
end
caught("doubled gap", 1, "of the max reach", function(layout)
	-- Push everything after hop 3 away by the width of that gap.
	local hop = layout.hops[3]
	local push = Vector3.new(hop.to.X - hop.from.X, 0, hop.to.Z - hop.from.Z)
	for i = 3, #layout.elements do
		layout.elements[i].pos += push
	end
	hop.to += push
	for i = 4, #layout.hops do
		layout.hops[i].from += push
		layout.hops[i].to += push
	end
end)
caught("platform out of bounds", 1, "outside the usable space", function(layout)
	layout.elements[2].pos += Vector3.new(60, 0, 0)
end)
caught("platform moved, hops kept", 1, "in the air", function(layout)
	layout.elements[2].pos += Vector3.new(0, 3, 0)
end)
caught("missing hop", 2, "does not connect", function(layout)
	table.remove(layout.hops, 3)
end)
caught("last hop missing", 2, "does not land on the goal", function(layout)
	table.remove(layout.hops)
end)
caught("blocked hole", 1, "entry hole", function(layout)
	layout.elements[1].pos = Vector3.new(-18, 4, -18)
end)
caught("blocked goal", 1, "above the goal", function(layout)
	layout.elements[1].pos = Vector3.new(18, 36, 18)
end)
caught("low ceiling", 1, "element 3 blocks element 2", function(layout)
	layout.elements[3].pos = layout.elements[2].pos + Vector3.new(0, 4, 0)
end)
caught("too many parts", 1, "limit is", function(layout)
	for _ = 1, 101 do
		table.insert(layout.elements, layout.elements[1])
	end
end)
caught("fake walk", 1, "walks over a gap", function(layout)
	local hop = layout.hops[3]
	hop.kind = "walk"
	hop.to = Vector3.new(hop.to.X, hop.from.Y, hop.to.Z)
end)

for _, line in summary do
	print(line)
end
print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
