--!strict
-- Skins, props and plaza templates. Run from the project folder: lune run tools/test_looks.luau
-- Numbers only: what the builders make of real models is checked in Studio.

local process = require("@lune/process")
local harness = require("./harness")

local Vector3 = harness.Vector3
local Config = harness.load("ReplicatedStorage/Shared/Config")
local Looks = harness.load("ServerScriptService/Server/Tower/Looks")
local Planner = harness.load("ServerScriptService/Server/Tower/Planner")
local SectionList = harness.load("ServerScriptService/Server/Tower/SectionList")
local Layout = harness.load("ServerScriptService/Server/Lobby/Layout")
local Pieces = harness.load("ServerScriptService/Server/Lobby/Pieces")
local Rules = harness.load("ServerScriptService/Server/Lobby/Rules")

local PLANS = 500
local LAYOUT_SEEDS = 10
local PROPS = { "Spring", "Bricks", "Door", "Emitter", "Gear", "Rocket", "Blocks", "Hourglass", "Dice" }
local SKINS = { "Plank", "Cookie", "Cushion", "Stone", "Brick", "Cake", "Cloud", "Drum" }

local passed, total = 0, 0
local function check(ok: any, name: string)
	total += 1
	if ok then
		passed += 1
	else
		print("FAIL " .. name)
	end
end
local function share(a: any, b: any): boolean
	for _, name in a.skins do
		if table.find(b.skins, name) then
			return true
		end
	end
	return false
end

-- 1. The table: every section has a row with names from CONTRACT section 14
check(#Looks.Skins == #SKINS, "eight skins")
for _, name in Looks.Skins do
	check(table.find(SKINS, name), `skin {name} is in the contract`)
end
local ids: { string } = {}
local seenProps: { [string]: boolean } = {}
for _, section in SectionList do
	table.insert(ids, section.Id)
	local row = Looks.Rows[section.Id]
	check(row ~= nil, `{section.Id} has a row`)
	if row then
		check(table.find(SKINS, row.skin) and table.find(SKINS, row.alt) and row.skin ~= row.alt, `{section.Id}: two different skins`)
		check(table.find(PROPS, row.prop), `{section.Id}: prop {row.prop}`)
		seenProps[row.prop] = true
	end
end
for _, name in PROPS do
	check(seenProps[name], `prop {name} is used`)
end
for id in Looks.Rows do
	check(table.find(ids, id), `row {id} has a section`)
end

-- 2. Neighbours never share a skin: every chain of three, then real plans
local function wanted(id: string): number
	return if Looks.Rows[id].mixed then Config.Looks.MixCount else 1
end
local chains = true
for _, a in ids do
	local first = Looks.after(nil, a)
	check(first.skins[1] == Looks.Rows[a].skin and #first.skins == wanted(a), `{a}: starts with its own skin`)
	for _, b in ids do
		local second = Looks.after(first, b)
		chains = chains and #second.skins == wanted(b) and not share(first, second)
		for _, c in ids do
			local third = Looks.after(second, c)
			chains = chains and #third.skins == wanted(c) and not share(second, third)
		end
	end
end
check(chains, "a chain of three sections repeats a skin")
local own, floors = 0, 0
for seed = 1, PLANS do
	local below: any = nil
	local clean = true
	for _, entry in Planner.plan(seed) do
		local look = Looks.after(below, entry.sectionId)
		clean = clean and not (below and share(below, look))
		floors += 1
		own += if look.skins[1] == Looks.Rows[entry.sectionId].skin then 1 else 0
		below = look
	end
	check(clean, `plan {seed}: neighbours share a skin`)
end
local medley = Looks.after(nil, "Medley")
check(Looks.skin(medley, 1) ~= Looks.skin(medley, 2) and Looks.skin(medley, 1) == Looks.skin(medley, 1 + #medley.skins), "Medley takes turns")

-- 3. Prop spots
local half = Config.Tower.FloorSize / 2
local nearest = math.huge
for _, section in SectionList do
	for tier = 1, 3 do
		for seed = 1, LAYOUT_SEEDS do
			local label = `{section.Id} tier {tier} seed {seed}`
			local layout = section.layout({
				rng = harness.rng(seed),
				tier = tier,
				start = Config.Tower.StartLocal,
				goal = Config.Tower.GoalLocal,
				move = Config.Move,
				validate = Config.Validate,
			})
			for _, ground in { false, true } do
				local spots = Looks.propSpots(layout.elements, ground)
				check(#spots == 2, `{label}: {#spots} spots`)
				local a, b = spots[1], spots[2]
				check((a.at + b.at).Magnitude < 0.01 and (a.out + b.out).Magnitude < 0.01, `{label}: spots are not opposite`)
				check(math.abs(a.at:Dot(a.out) - half) < 0.01, `{label}: spot is not on the plate's edge`)
				check(not ground or a.out.Z == 0, `{label}: floor 1 has a prop on the plaza side`)
				local again = Looks.propSpots(layout.elements, ground)
				check((again[1].at - a.at).Magnitude < 0.01, `{label}: spots are not repeatable`)
				for _, spot in spots do
					-- The camera behind somebody who has just arrived.
					local camera = Config.Tower.StartLocal - Vector3.new(Config.Looks.Prop.Camera, 0, 0)
					nearest = math.min(nearest, (spot.at - camera).Magnitude)
				end
			end
		end
	end
end
check(nearest > 5, `a prop stands {nearest} from the start camera`)

-- 4. Plaza templates: what stays of a piece, and room for all of them
local planned = Layout.items()
local kinds: { [string]: boolean } = {}
for _, item in planned do
	kinds[item.kind] = true
end
for kind, plan in Pieces.Copies do
	check(Pieces[kind] ~= nil, `{kind} is a piece`)
	check(kinds[kind] or kind == "Balloons", `{kind} is in the plan`)
	for variant = 1, 2 do
		for _, spec in Pieces[kind](variant) do
			check((spec.solid == true) == (spec.keep == true), `{kind}: exactly the solid parts stay`)
			check(not (spec.tag or spec.attributes) or spec.keep or spec.socket, `{kind}: a tag gets lost`)
			check(not (spec.light or spec.prompt) or spec.socket, `{kind}: a light or prompt gets lost`)
			check(not (spec.keep and (spec.light or spec.prompt)), `{kind}: a light twice`)
		end
		for _, copy in plan(variant) do
			check(copy.paint.Any ~= nil, `{kind}: no color for the rest`)
			for part, paint in copy.paint do
				check(Config.Lobby.Colors[paint.color] ~= nil, `{kind}.{part}: unknown color`)
			end
		end
	end
end
check(#Pieces.Copies.Fence() == 16, "16 fence segments")
local pedestals = Pieces.Copies.Pedestals()
for rank, height in Config.Lobby.PedestalHeights do
	check(pedestals[rank].height == height, `pedestal {rank} has its height`)
end

-- The same plan with the room every template needs.
local items: { any } = {}
for _, item in planned do
	if item.kind == "Lamp" or item.kind == "Tree" then
		item.template = item.kind
	end
	if item.kind == "Fence" then
		for i, copy in Pieces.Copies.Fence() do
			table.insert(items, { name = `Fence{i}`, kind = "Balloons", cframe = item.cframe * harness.CFrame.new(copy.at), template = "Fence" })
		end
	else
		table.insert(items, item)
	end
end
local extras = Pieces.extras()
check(#extras >= 4 and #extras <= 6, `{#extras} bunches of balloons`)
for _, item in extras do
	item.template = "Balloons"
	table.insert(items, item)
end
local report = Rules.check(items)
for _, failure in report.failures do
	print("RULE " .. failure)
end
passed += report.checks - #report.failures
total += report.checks

-- No balloon between the spawn (eye and camera) and what players should see from there.
local places, spawn = Config.Lobby.Places, Config.Lobby.Spawn
local width = Config.Lobby.Templates.Balloons.Width
for _, item in extras do
	local at = item.cframe.Position
	for _, name in { "Gate", "Stall", "StampStand", "Display", "Finishes", "Weekly", "Pedestals" } do
		local place = places[name]
		for _, back in { 0, 12.5 } do
			for _, side in { -7, 0, 7 } do -- along the front of the piece
				local turned = math.abs(place.Yaw) == 90
				local from = Vector3.new(spawn.X, 0, spawn.Z - back)
				local to = Vector3.new(place.X + (if turned then 0 else side), 0, place.Z + (if turned then side else 0))
				local way = to - from
				local flat = Vector3.new(at.X, 0, at.Z) - from
				local t = math.clamp(flat:Dot(way) / way:Dot(way), 0, 1)
				check((flat - way * t).Magnitude > width / 2, `{item.name} hides {name} from the spawn`)
			end
		end
	end
end

print(string.format("floors with their first skin %.1f%%, prop to start camera at least %.1f", own / floors * 100, nearest))
print(string.format("plaza stand-ins: %d instances, %d lights", report.numbers.instances, report.numbers.lights))
print(`{passed}/{total} passed`)
if passed < total then
	process.exit(1)
end
