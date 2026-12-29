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

-- Under a ceiling
for _, kind in { "jump", "double", "dashjump", "doubledash", "wall" } do
	local rise = Reach.maxRise(kind, move)
	near(Reach.maxDistance(kind, 1, move, nil, rise), Reach.maxDistance(kind, 1, move), 0.01, `{kind} fits under its own rise`)
	local before = 0
	for room = 1, 13 do
		local reach = Reach.maxDistance(kind, 1, move, nil, room)
		check(reach >= before - 1e-6, `{kind}: more room gives less reach at {room}`)
		check(reach <= Reach.maxDistance(kind, 1, move) + 1e-6, `{kind}: a ceiling adds reach at {room}`)
		before = reach
	end
	check(Reach.maxDistance(kind, 3, move, nil, 2.5) == 0, `{kind} rises through the ceiling`)
end
near(Reach.maxDistance("jump", 0, move, nil, 3), 4.77, 0.01, "jump cut short at 3 studs")
check(Reach.maxDistance("dash", 0, move, nil, -1) == 0, "no dash where nobody fits")

-- 2..5. Sections
local top = Config.Tower.UsableHeight - Config.Tower.CharacterHeight
local stepLow = Config.Tower.ExitStepLocal - Config.Tower.ExitStepSize / 2
local stepHigh = Config.Tower.ExitStepLocal + Config.Tower.ExitStepSize / 2
-- Samples a hop and tells whether a character one stud wide on each side touches the exit step.
local function hitsStep(hop: any): boolean
	local highest = hop.from.Y + math.min(Reach.maxRise(hop.kind, move), top - hop.from.Y) + Config.Tower.CharacterHeight
	if highest <= stepLow.Y then
		return false
	end
	for i = 0, 40 do
		local p = hop.from:Lerp(hop.to, i / 40)
		if p.X > stepLow.X - 1 and p.X < stepHigh.X + 1 and p.Z > stepLow.Z - 1 and p.Z < stepHigh.Z + 1 then
			return true
		end
	end
	return false
end
local summary: { string } = {}
for _, section in SectionList do
	local means: { number } = {}
	local fewest, most = math.huge, 0
	local widths: { string } = {}
	for tier = 1, 3 do
		local sum, count = 0, 0
		local narrowest, widthSum, platforms = math.huge, 0, 0
		local seen: { [string]: number } = {}
		for seed = 1, SEEDS do
			local label = `{section.Id} tier {tier} seed {seed}`
			local ctx = context(tier, seed)
			local layout = section.layout(ctx)
			local ok, problems = Validator.check(layout, ctx)
			check(ok, `{label}: {table.concat(problems, "; ")}`)
			fewest, most = math.min(fewest, #layout.elements), math.max(most, #layout.elements)

			for _, e in layout.elements do
				if e.kind == "platform" then
					local width = math.min(e.size.X, e.size.Z)
					narrowest = math.min(narrowest, width)
					widthSum += width
					platforms += 1
				end
			end
			local clear, roomy = true, true
			for _, hop in layout.hops do
				clear = clear and not hitsStep(hop)
				roomy = roomy and hop.to.Y <= top
				roomy = roomy and Reach.use(hop, move, top - hop.from.Y) <= Config.Validate.MaxUse
			end
			check(clear, `{label}: a hop goes through the exit step`)
			check(roomy, `{label}: a hop lacks head room`)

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
		widths[tier] = string.format("%.1f/%.1f", narrowest, widthSum / platforms)
	end
	check(means[3] > means[1], `{section.Id}: tier 3 is not harder than tier 1`)
	table.insert(
		summary,
		string.format("%s: elements %d-%d, mean use %.3f / %.3f / %.3f, platform width min/mean by tier %s", section.Id, fewest, most, means[1], means[2], means[3], table.concat(widths, " "))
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

caught("element in the exit step", 1, "overlaps the exit step", function(layout)
	layout.elements[1].pos = Config.Tower.ExitStepLocal
end)
caught("landing in the exit step", 1, "goes through the exit step", function(layout)
	layout.hops[#layout.hops].to = Config.Tower.GoalLocal - Vector3.new(5, 0, 5)
end)
caught("flying over the exit step corner", 1, "goes through the exit step", function(layout)
	local hop = layout.hops[#layout.hops]
	hop.from, hop.to = Vector3.new(8, 28, 14), Vector3.new(18, 30, 14)
end)
caught("platform under the ceiling", 1, "too high to stand on", function(layout)
	layout.elements[2].pos = Vector3.new(0, top + 0.5, 0)
end)
caught("jump under the ceiling", 1, "lacks head room", function(layout)
	-- An easy jump in the open, but only one stud of room here.
	local hop = layout.hops[3]
	hop.from, hop.to = Vector3.new(0, top - 1, 0), Vector3.new(6, top - 1, 0)
end)

for _, line in summary do
	print(line)
end
print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
