--!strict
-- Owns Workspace.Tower: builds it from a seed, drops floors, answers position questions.
-- The Round service drives it. Position checks are plain math, never Touched.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local TowerGeometry = require(ReplicatedStorage.Shared.TowerGeometry)
local Modules = script.Parent.Parent.Tower
local Builder = require(Modules.Builder)
local Looks = require(Modules.Looks)
local Planner = require(Modules.Planner)
local SectionList = require(Modules.SectionList)
local Steps = require(Modules.Steps)
local Validator = require(Modules.Validator)

local FLOORS = Config.Tower.Floors
local SUMMIT = FLOORS + 1
local SEED_STEP = 7919 -- moves a rejected floor to another seed
-- What the collapse warning repaints on a floor.
local WARNED = { Plate = true, Rim = true, Post = true, Prop = true, PropShelf = true } :: { [string]: boolean }

local Tower = {}

local current: Model? = nil
local buildId = 0 -- grows with every build and clear, so an older build knows it is stale
local states: { [number]: string } = {} -- per floor, nil while there is no such floor
local planned: { string }? = nil -- section ids asked for with setPlan, from floor 1 up

local sections: { [string]: SectionList.Section } = {}
for _, section in SectionList do
	sections[section.Id] = section
end

---- Transforms ----

local origins: { CFrame } = {}
for n = 1, SUMMIT do
	origins[n] = TowerGeometry.floorCFrame(n)
end

---- Theme ----

type ThemeModule = {
	pick: (seed: number) -> number,
	get: (index: number, floor: number) -> Builder.Theme,
	lighting: (index: number) -> { [string]: any },
	name: (index: number) -> string,
}

local themes: ThemeModule? = nil
local themeIndex = 0 -- 0: the builder's own colors

local themeSource = Modules:FindFirstChild("Themes")
if themeSource then
	local ok, result = pcall(require :: any, themeSource)
	if ok then
		themes = result
	else
		warn(`[Tower] themes failed to load: {result}`)
	end
end

local function themeFor(n: number): Builder.Theme
	if themes and themeIndex > 0 then
		local ok, theme = pcall(themes.get, themeIndex, n)
		if ok and type(theme) == "table" then
			return theme
		end
		warn(`[Tower] theme {themeIndex} has no floor {n}: {theme}`)
	end
	return Builder.defaultTheme(n)
end

local function chooseTheme(seed: number)
	themeIndex = 0
	if themes then
		local ok, index = pcall(themes.pick, seed)
		if ok and type(index) == "number" then
			themeIndex = index
		else
			warn(`[Tower] no theme picked: {index}`)
		end
	end
	if not RunService:IsRunning() then
		return -- an Edit test must not change the place
	end
	Net.round():SetAttribute("Theme", themeIndex)
	if themes and themeIndex > 0 then
		Net.round():SetAttribute("ThemeName", themes.name(themeIndex)) -- the travel screen shows it
		local ok, look = pcall(themes.lighting, themeIndex)
		if not ok or type(look) ~= "table" then
			warn(`[Tower] no lighting for theme {themeIndex}: {look}`)
			return
		end
		for property, value in look do
			local set, err = pcall(function()
				(Lighting :: any)[property] = value
			end)
			if not set then
				warn(`[Tower] Lighting.{property}: {err}`)
			end
		end
	end
end

---- Building ----

local function draw(sectionId: string, tier: number, seed: number): Validator.Layout?
	local ctx: Validator.Context = {
		rng = Random.new(seed) :: any,
		tier = tier,
		start = Config.Tower.StartLocal,
		goal = Config.Tower.GoalLocal,
		move = Config.Move :: any,
		validate = Config.Validate :: any,
	}
	local ok, layout = pcall(sections[sectionId].layout, ctx)
	if not ok then
		warn(`[Tower] {sectionId} failed: {layout}`)
		return nil
	end
	return if Validator.check(layout, ctx) then layout else nil
end

-- A valid layout for one plan entry: other seeds first, then the fallback section.
local function layoutFor(entry: Planner.Entry): (Validator.Layout?, string, number)
	local attempts = 0
	for _, id in { entry.sectionId, Config.Validate.FallbackSection } do
		for try = 0, Config.Validate.Retries do
			attempts += 1
			local layout = draw(id, entry.tier, entry.seed + try * SEED_STEP)
			if layout then
				return layout, id, attempts
			end
		end
	end
	return nil, Config.Validate.FallbackSection, attempts
end

-- Where the first jump of a floor lands, floor-local. Clients turn the camera there.
local function firstStep(layout: Validator.Layout): Vector3?
	local start, half = Config.Tower.StartLocal, Config.Tower.StartSize / 2
	for _, hop in layout.hops do
		local off = hop.to - start
		if math.abs(off.X) > half.X or math.abs(off.Z) > half.Z then
			return hop.to
		end
	end
	return nil
end

-- Section ids for floor 1 and up, used by every build until setPlan(nil). Tiers and seeds stay as planned.
function Tower.setPlan(ids: { string }?)
	planned = if ids then table.clone(ids) else nil
end

local function planFor(seed: number): { Planner.Entry }
	local plan = Planner.plan(seed)
	if planned then
		for n, id in planned do
			if plan[n] and sections[id] then
				plan[n].sectionId = id
			else
				warn(`[Tower] setPlan: no section {id} for floor {n}`)
			end
		end
	end
	return plan
end

function Tower.clear()
	buildId += 1
	table.clear(states)
	if current then
		current:Destroy()
		current = nil
	end
end

-- Yields once per floor. If clear() or another build() runs meanwhile, this one stops:
-- its model is already destroyed by then.
function Tower.build(seed: number)
	Tower.clear()
	local id = buildId
	local model = Instance.new("Model")
	model.Name = "Tower"
	current = model
	chooseTheme(seed)
	Builder.gate(model, origins[1], themeFor(1))
	model.Parent = Workspace

	local wear: Looks.Look? = nil -- of the floor below
	for n, entry in planFor(seed) do
		local layout, sectionId, attempts = layoutFor(entry)
		local look = Looks.after(wear, sectionId)
		wear = look
		local theme = themeFor(n)
		local floor = Instance.new("Model")
		floor.Name = `Floor{n}`
		Builder.fixed(floor, origins[n], theme, n > 1)
		if layout then
			Builder.build(layout, floor, origins[n], theme, look, Steps.order(layout))
			Builder.props(layout, floor, origins[n], theme, look, n == 1)
			local first = firstStep(layout)
			floor:SetAttribute("First", if first then origins[n] * first else nil)
		else
			warn(`[Tower] floor {n} has no valid layout (seed {seed})`)
		end
		floor:SetAttribute("Index", n)
		floor:SetAttribute("SectionId", sectionId)
		floor:SetAttribute("Tier", entry.tier)
		floor:SetAttribute("Attempts", attempts)
		floor:SetAttribute("State", "Ready")
		local parts = #floor:GetChildren()
		if parts > Config.Tower.MaxPartsPerFloor then
			warn(`[Tower] floor {n} has {parts} parts`)
		end
		floor.Parent = model
		states[n] = "Ready"
		task.wait()
		if id ~= buildId then
			return
		end
	end
	Builder.summit(model, origins[SUMMIT], themeFor(SUMMIT))
	states[SUMMIT] = "Ready"
end

function Tower.openGate()
	local gate = current and current:FindFirstChild("Gate")
	if gate then
		gate:Destroy()
	end
end

---- Collapse ----

local function floorModel(n: number): Model?
	local floor = current and current:FindFirstChild(`Floor{n}`)
	return if floor and floor:IsA("Model") then floor else nil
end

function Tower.setWarn(n: number)
	local floor = floorModel(n)
	if not floor or states[n] ~= "Ready" then
		return
	end
	states[n] = "Warn"
	floor:SetAttribute("State", "Warn")
	local look = themeFor(n).warn
	for _, part in floor:GetChildren() do
		if part:IsA("BasePart") and WARNED[part.Name] then
			Builder.paint(part, look)
		end
	end
end

-- The floor stops counting at once. Its parts fall through everything and are removed later;
-- the empty model stays, so late joiners can still read its State.
function Tower.collapse(n: number)
	local floor = floorModel(n)
	if not floor or states[n] == "Collapsed" then
		return
	end
	states[n] = "Collapsed"
	floor:SetAttribute("State", "Collapsed")
	local rng = Random.new()
	local spread = Config.Tower.CollapseSpread
	for _, part in floor:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		if part.Name == "GoalPad" then
			part:Destroy()
			continue
		end
		-- Falling pieces do nothing any more. Attributes go first: clients read K_Type when a tag goes.
		for _, name in { "Hazard", "Bounce", "WallId", "K_Type" } do
			part:SetAttribute(name, nil)
		end
		for _, tag in Builder.Tags do
			CollectionService:RemoveTag(part, tag)
		end
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Anchored = false
		part.AssemblyLinearVelocity =
			Vector3.new(rng:NextNumber(-spread, spread), rng:NextNumber(-spread, 0), rng:NextNumber(-spread, spread))
		part.AssemblyAngularVelocity =
			Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1))
	end
	task.delay(Config.Tower.CollapseCleanup, function()
		floor:ClearAllChildren()
	end)
end

---- Position questions ----

-- Whether pos is in an upright box standing on `base` (floor-local bottom center).
local function inBox(n: number, pos: Vector3, base: Vector3, size: Vector3): boolean
	local p = origins[n]:PointToObjectSpace(pos) - base
	return math.abs(p.X) <= size.X / 2 and math.abs(p.Z) <= size.Z / 2 and p.Y >= 0 and p.Y <= size.Y
end

local function gone(n: number): boolean
	return states[n] == nil or states[n] == "Collapsed"
end

function Tower.startCFrame(n: number): CFrame
	return TowerGeometry.startCFrame(n)
end

function Tower.floorAt(pos: Vector3): number
	local tower = Config.Tower
	local n = math.floor((pos.Y - tower.Origin.Y) / tower.FloorHeight) + 1
	if not (n >= 1 and n <= SUMMIT) or gone(n) then
		return 0
	end
	local size = Vector3.new(tower.FloorSize, tower.FloorHeight, tower.FloorSize)
	return if inBox(n, pos, Vector3.zero, size) then n else 0
end

function Tower.inGoal(n: number, pos: Vector3): boolean
	if not (n >= 1 and n <= FLOORS) or gone(n) then
		return false
	end
	local goal = Config.Tower.GoalSize
	return inBox(n, pos, Config.Tower.GoalLocal, Vector3.new(goal.X, Config.Tower.GoalPadHeight, goal.Z))
end

function Tower.inSummit(pos: Vector3): boolean
	return not gone(SUMMIT) and inBox(SUMMIT, pos, Vector3.zero, Config.Tower.SummitPadSize)
end

function Tower.init() end

function Tower.start() end

return Tower
