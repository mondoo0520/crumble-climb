-- Climb test, step 1 of 2. Run in the Server datamodel while a round is Active (README.md).
-- Draws the layouts of the standing tower again, compares them with the real parts, numbers the parts
-- (attribute ClimbIndex) and leaves the hops in ReplicatedStorage.WT_ClimbPlan as JSON.
-- Everything it makes is gone when the play test stops.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local SEED_STEP = 7919 -- the same number as in Services.Tower
local NAMES = { platform = "Platform", wall = "Wall", hazard = "Hazard", bouncer = "Bouncer" }
local IS_ELEMENT = { Platform = true, Wall = true, Hazard = true, Bouncer = true }
local START, GOAL = 0, -1 -- pad numbers of the two fixed platforms

-- These are other copies than the ones the game runs. That is fine: they are pure math.
local Shared = ReplicatedStorage.Shared
local Modules = ServerScriptService.Server.Tower
local Config = require(Shared.Config)
local TowerGeometry = require(Shared.TowerGeometry)
local Planner = require(Modules.Planner)
local SectionList = require(Modules.SectionList)
local Validator = require(Modules.Validator)

local state = ServerStorage.WT_Debug:Invoke("state")
local tower = workspace:FindFirstChild("Tower")
assert(tower and state.towerReady, "no finished tower")

local sections = {}
for _, section in SectionList do
	sections[section.Id] = section
end

local function round(x: number): number
	return math.round(x * 1000) / 1000
end

-- The element a hop end rests on: the top of a platform first, then the side of a wall.
local function supportOf(elements: { any }, p: Vector3): number?
	for _, walls in { false, true } do
		local best: number?, nearest = nil, Config.Validate.OnSurface + 0.001
		for i, e in elements do
			if e.kind ~= "hazard" and (e.kind == "wall") == walls then
				local low, high = Validator.bounds(e, true)
				local floor = Vector3.new(low.X, if walls then low.Y else high.Y, low.Z)
				local gap = (p - p:Max(floor):Min(high)).Magnitude
				if gap < nearest then
					best, nearest = i, gap
				end
			end
		end
		if best then
			return best
		end
	end
	return nil
end

local plan = Planner.plan(state.seed) -- tiers and seeds; the hook "plan" only swaps section ids
local floors, summary = {}, {}

for n = 1, Config.Tower.Floors do
	local model = tower[`Floor{n}`]
	local id, attempts = model:GetAttribute("SectionId"), model:GetAttribute("Attempts")
	local origin = TowerGeometry.floorCFrame(n)
	local ctx = {
		-- Every attempt starts a fresh generator, so the last one can be drawn directly.
		rng = Random.new(plan[n].seed + (attempts - 1) % (Config.Validate.Retries + 1) * SEED_STEP),
		tier = plan[n].tier,
		start = Config.Tower.StartLocal,
		goal = Config.Tower.GoalLocal,
		move = Config.Move,
		validate = Config.Validate,
	}
	local layout = sections[id].layout(ctx)
	local valid = Validator.check(layout, ctx)

	-- The builder adds one part per element, in order.
	local parts = {}
	for _, part in model:GetChildren() do
		if IS_ELEMENT[part.Name] then
			table.insert(parts, part)
		end
	end
	local matched, worst = 0, 0
	for i, e in layout.elements do
		local part = parts[i]
		if part then
			local size = if e.shape == "cylinder" then Vector3.new(e.size.Y, e.size.X, e.size.Z) else e.size
			local off = math.max((part.Position - origin * e.pos).Magnitude, (part.Size - size).Magnitude)
			worst = math.max(worst, off)
			if part.Name == NAMES[e.kind] and off < 0.05 then
				matched += 1
				part:SetAttribute("ClimbIndex", i)
			end
		end
	end

	local hops, kinds, lost = {}, {}, 0
	for i, hop in layout.hops do
		local from, to = origin * hop.from, origin * hop.to
		local a = if i == 1 then START else supportOf(layout.elements, hop.from)
		local b = if i == #layout.hops then GOAL else supportOf(layout.elements, hop.to)
		if not a or not b then
			lost += 1
		end
		hops[i] = {
			round(from.X), round(from.Y), round(from.Z),
			round(to.X), round(to.Y), round(to.Z),
			hop.kind, hop.power or 0, a or START, b or GOAL,
		}
		kinds[hop.kind] = (kinds[hop.kind] or 0) + 1
	end

	-- One surplus part or one missing part spoils the floor, and so does a hop end in the air.
	local same = valid and lost == 0 and #parts == #layout.elements and matched == #parts
	floors[n] = { id = id, tier = plan[n].tier, elements = #layout.elements, same = same, hops = hops }
	summary[n] = {
		floor = n,
		id = id,
		tier = plan[n].tier,
		attempts = attempts,
		same = same,
		valid = valid,
		parts = `{matched}/{#parts}`,
		worstOffset = round(worst),
		lostEnds = lost,
		hops = kinds,
	}
end

local old = ReplicatedStorage:FindFirstChild("WT_ClimbPlan")
if old then
	old:Destroy()
end
local value = Instance.new("StringValue")
value.Name = "WT_ClimbPlan"
value.Value = HttpService:JSONEncode({ roundId = state.roundId, seed = state.seed, floors = floors })
value.Parent = ReplicatedStorage

return HttpService:JSONEncode({ seed = state.seed, phase = state.phase, floors = summary })
