--!strict
-- Turns layouts and the fixed floor pieces into anchored parts.
-- The whole look comes from the theme table, so a seasonal theme only has to swap that.

local CollectionService = game:GetService("CollectionService")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Validator = require(script.Parent.Validator)

export type Surface = { color: Color3, material: Enum.Material, transparency: number? }
export type Theme = {
	plate: Surface,
	trim: Surface, -- plate rim and corner posts
	start: Surface,
	goal: Surface,
	exitStep: Surface,
	platform: Surface,
	wall: Surface,
	hazard: Surface, -- the only self-lit surface
	bouncer: Surface,
	warn: Surface, -- plate, rim and posts of a floor about to fall
	gate: Surface,
	bell: Surface,
	bellFrame: Surface,
}

-- One hue per floor. Red stays free for hazards and warnings.
local HUES = { 0.35, 0.22, 0.14, 0.47, 0.58, 0.68, 0.77, 0.87 }
local SUMMIT_HUE = 0.12

local FRAME = {
	Rim = 0.5, -- width of the strip around a plate
	Post = 1.5,
}
local BELL = {
	Span = 18, -- distance between the posts: wider than the summit pad
	Height = 16,
	Post = 1.5,
	Body = Vector3.new(5, 5, 5),
	Lip = Vector3.new(7, 1, 7),
	Cap = Vector3.new(3, 1, 3),
	Clapper = 1.6,
}

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a Roblox cylinder lies along X

local Builder = {}

-- Clients find obstacle parts by these tags; the values are in the attributes.
Builder.Tags = { Kinetic = "WT_Kinetic", Hazard = "WT_Hazard", Bounce = "WT_Bounce" }

local function surface(h: number, s: number, v: number, material: Enum.Material, transparency: number?): Surface
	return { color = Color3.fromHSV(h, s, v), material = material, transparency = transparency }
end

-- Default look of floor n (Floors + 1 is the summit).
function Builder.defaultTheme(n: number): Theme
	local hue = if n > Config.Tower.Floors then SUMMIT_HUE else HUES[(n - 1) % #HUES + 1]
	local smooth = Enum.Material.SmoothPlastic
	return {
		plate = surface(hue, 0.6, 0.55, smooth),
		trim = surface(hue, 0.75, 0.85, smooth),
		start = surface(hue, 0.2, 0.95, smooth),
		goal = surface(0.12, 0.1, 1, smooth),
		exitStep = surface(0.12, 0.35, 1, smooth),
		platform = surface(hue, 0.6, 1, smooth),
		wall = surface(0.64, 0.6, 0.4, Enum.Material.Slate),
		hazard = surface(0, 0.85, 1, Enum.Material.Neon),
		bouncer = surface(0.5, 0.9, 1, Enum.Material.Rubber),
		warn = surface(0.03, 0.85, 0.95, smooth),
		gate = surface(0.55, 0.35, 1, Enum.Material.Glass, 0.65),
		bell = surface(0.12, 0.7, 0.95, Enum.Material.Metal),
		bellFrame = surface(0.07, 0.6, 0.45, Enum.Material.WoodPlanks),
	}
end

function Builder.paint(part: BasePart, look: Surface)
	part.Color = look.color
	part.Material = look.material
	part.Transparency = look.transparency or 0
end

local function spawnPart(parent: Instance, name: string, cframe: CFrame, size: Vector3, shape: string, look: Surface): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape == "cylinder" then
		part.Shape = Enum.PartType.Cylinder
		part.Size = Vector3.new(size.Y, size.X, size.Z)
		part.CFrame = cframe * UPRIGHT
	elseif shape == "ball" then
		part.Shape = Enum.PartType.Ball
		part.Size = size
		part.CFrame = cframe
	else
		part.Size = size
		part.CFrame = cframe
	end
	Builder.paint(part, look)
	part.Parent = parent
	return part
end

local function box(parent: Instance, name: string, origin: CFrame, pos: Vector3, size: Vector3, look: Surface): Part
	return spawnPart(parent, name, origin * CFrame.new(pos), size, "box", look)
end

-- An invisible box that only marks a place.
local function marker(parent: Instance, name: string, origin: CFrame, pos: Vector3, size: Vector3, look: Surface)
	local part = box(parent, name, origin, pos, size, look)
	part.Transparency = 1
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
end

-- A light disc on top, so a bouncer reads as a trampoline and not as a platform.
local function bouncerCap(parent: Instance, frame: CFrame, size: Vector3, look: Surface)
	local cfg = Config.Obstacles
	local width = math.min(size.X, size.Z) * cfg.BouncerCapShare
	local thick = cfg.BouncerCapThickness
	local light: Surface = { color = look.color:Lerp(Color3.new(1, 1, 1), 0.7), material = look.material }
	local at = frame * CFrame.new(0, size.Y / 2, 0) -- half sunk, so only half its thickness shows
	local cap = spawnPart(parent, "BouncerCap", at, Vector3.new(width, thick, width), "cylinder", light)
	cap.CanCollide = false
	cap.CanTouch = false
	cap.CanQuery = false
	cap.CastShadow = false
end

function Builder.build(layout: Validator.Layout, floorModel: Model, floorCFrame: CFrame, theme: Theme)
	local looks: { [string]: Surface } = {
		platform = theme.platform,
		wall = theme.wall,
		hazard = theme.hazard,
		bouncer = theme.bouncer,
	}
	local names: { [string]: string } =
		{ platform = "Platform", wall = "Wall", hazard = "Hazard", bouncer = "Bouncer" }
	for _, e in layout.elements do
		local look = assert(looks[e.kind], `unknown element kind {e.kind}`)
		local rot = e.rot or Vector3.zero
		local turn = CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		local frame = floorCFrame * CFrame.new(e.pos) * turn
		local part = spawnPart(floorModel, names[e.kind], frame, e.size, e.shape, look)

		if e.kind == "wall" then
			part:SetAttribute("WallId", e.wallId)
		elseif e.kind == "hazard" then
			part:SetAttribute("Hazard", true)
			part.Material = Enum.Material.Neon -- always self-lit, whatever the theme says
			part.CanCollide = false -- the client sends the player back; nobody stands on a hazard
			part.CanTouch = false
			part.CastShadow = false
			CollectionService:AddTag(part, Builder.Tags.Hazard)
		elseif e.kind == "bouncer" then
			part:SetAttribute("Bounce", e.power or Config.Obstacles.BounceHeight)
			CollectionService:AddTag(part, Builder.Tags.Bounce)
			if not e.kinetic then -- a moving bouncer would leave its cap behind
				bouncerCap(floorModel, frame, e.size, look)
			end
		end

		-- K_* values are in world space, except K_Axis, which is in the space of K_Base.
		local k = e.kinetic
		if k then
			part:SetAttribute("K_Type", k.type)
			part:SetAttribute("K_Base", part.CFrame)
			part:SetAttribute("K_Period", k.period)
			part:SetAttribute("K_Phase", k.phase)
			part:SetAttribute("K_On", k.on)
			if k.offset then
				part:SetAttribute("K_Offset", floorCFrame:VectorToWorldSpace(k.offset))
			end
			if k.axis then
				local axis = if e.shape == "cylinder" then UPRIGHT:VectorToObjectSpace(k.axis) else k.axis
				part:SetAttribute("K_Axis", axis)
			end
			CollectionService:AddTag(part, Builder.Tags.Kinetic)
		end
	end
end

-- The plate and its rim. `hole` leaves the entry corner open.
function Builder.plate(model: Model, origin: CFrame, theme: Theme, hole: boolean)
	local tower = Config.Tower
	local size, thick, cut = tower.FloorSize, tower.PlateThickness, tower.HoleSize
	local y = -thick / 2
	if hole then
		-- The hole is the (-X, -Z) corner: one slab beside it, one behind it.
		box(model, "Plate", origin, Vector3.new(cut / 2, y, 0), Vector3.new(size - cut, thick, size), theme.plate)
		local side = Vector3.new((cut - size) / 2, y, cut / 2)
		box(model, "Plate", origin, side, Vector3.new(cut, thick, size - cut), theme.plate)
	else
		box(model, "Plate", origin, Vector3.new(0, y, 0), Vector3.new(size, thick, size), theme.plate)
	end
	local rim, edge = FRAME.Rim, (size + FRAME.Rim) / 2
	for _, sign in { -1, 1 } do
		box(model, "Rim", origin, Vector3.new(0, y, sign * edge), Vector3.new(size + 2 * rim, thick, rim), theme.trim)
		box(model, "Rim", origin, Vector3.new(sign * edge, y, 0), Vector3.new(rim, thick, size), theme.trim)
	end
end

-- Everything a floor has whatever its section is.
function Builder.fixed(model: Model, origin: CFrame, theme: Theme, hole: boolean)
	local tower = Config.Tower
	Builder.plate(model, origin, theme, hole)

	local far = tower.FloorSize / 2 + FRAME.Rim + FRAME.Post / 2
	local height = tower.FloorHeight
	for _, x in { -far, far } do
		for _, z in { -far, far } do
			local pos = Vector3.new(x, height / 2 - tower.PlateThickness, z)
			box(model, "Post", origin, pos, Vector3.new(FRAME.Post, height, FRAME.Post), theme.trim)
		end
	end

	local start, goal = tower.StartSize, tower.GoalSize
	box(model, "StartPad", origin, tower.StartLocal - Vector3.new(0, start.Y / 2, 0) + Vector3.new(0, 0.05, 0), start, theme.start)
	box(model, "GoalPlatform", origin, tower.GoalLocal - Vector3.new(0, goal.Y / 2, 0), goal, theme.goal)
	box(model, "ExitStep", origin, tower.ExitStepLocal, tower.ExitStepSize, theme.exitStep)
	local pad = Vector3.new(goal.X, tower.GoalPadHeight, goal.Z)
	marker(model, "GoalPad", origin, tower.GoalLocal + Vector3.new(0, pad.Y / 2, 0), pad, theme.goal)
end

-- See-through walls around floor 1.
function Builder.gate(parent: Instance, origin: CFrame, theme: Theme): Model
	local tower = Config.Tower
	local gate = Instance.new("Model")
	gate.Name = "Gate"
	local thick, height = tower.GateThickness, tower.UsableHeight
	local far = tower.FloorSize / 2 + tower.GateGap + thick / 2
	for _, sign in { -1, 1 } do
		box(gate, "GateWall", origin, Vector3.new(0, height / 2, sign * far), Vector3.new(2 * far + thick, height, thick), theme.gate)
		box(gate, "GateWall", origin, Vector3.new(sign * far, height / 2, 0), Vector3.new(thick, height, 2 * far - thick), theme.gate)
	end
	gate.Parent = parent
	return gate
end

-- The top plate, its finish marker and the bell. `Bell` stays its own model: finish effects use it.
function Builder.summit(parent: Instance, origin: CFrame, theme: Theme): Model
	local summit = Instance.new("Model")
	summit.Name = "Summit"
	Builder.plate(summit, origin, theme, true)
	local pad = Config.Tower.SummitPadSize
	marker(summit, "SummitPad", origin, Vector3.new(0, pad.Y / 2, 0), pad, theme.goal)

	local bell = Instance.new("Model")
	bell.Name = "Bell"
	local post, height = BELL.Post, BELL.Height
	for _, sign in { -1, 1 } do
		local pos = Vector3.new(sign * BELL.Span / 2, height / 2, 0)
		box(bell, "Post", origin, pos, Vector3.new(post, height, post), theme.bellFrame)
	end
	local beam = Vector3.new(BELL.Span + 3 * post, post, post)
	box(bell, "Beam", origin, Vector3.new(0, height + post / 2, 0), beam, theme.bellFrame)
	local function round(name: string, y: number, size: Vector3)
		spawnPart(bell, name, origin * CFrame.new(0, y, 0), size, "cylinder", theme.bell)
	end
	local bodyY = height - BELL.Cap.Y - BELL.Body.Y / 2
	round("Cap", height - BELL.Cap.Y / 2, BELL.Cap)
	round("Body", bodyY, BELL.Body)
	local lipY = bodyY - (BELL.Body.Y + BELL.Lip.Y) / 2
	round("Lip", lipY, BELL.Lip)
	local clapper = Vector3.one * BELL.Clapper
	spawnPart(bell, "Clapper", origin * CFrame.new(0, lipY - BELL.Lip.Y, 0), clapper, "ball", theme.bellFrame)
	bell.Parent = summit
	summit.Parent = parent
	return summit
end

return Builder
