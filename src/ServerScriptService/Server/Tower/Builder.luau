--!strict
-- Turns layouts and the fixed floor pieces into anchored parts.
-- Colors and materials come from the theme table, so a seasonal theme only has to swap that.
-- Shapes come from ServerStorage.Templates.Tower (CONTRACT section 14); without a template a piece is a plain part.

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Looks = require(script.Parent.Looks)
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

---- Templates ----

type Piece = { part: BasePart, offset: CFrame } -- offset from the bottom center
type Kit = { source: Instance, size: Vector3, pieces: { Piece } }

local kits: { [string]: Kit } = {} -- cleaned copies by template name, made on first use
local warned: { [string]: boolean } = {}

local function warnOnce(key: string, text: string)
	if not warned[key] then
		warned[key] = true
		warn(`[Tower] {text}`)
	end
end

-- A copy with the properties of a new anchored Part: only its shape is left of the template.
local function clean(source: BasePart): BasePart
	local part = source:Clone()
	part:ClearAllChildren()
	for name in part:GetAttributes() do
		part:SetAttribute(name, nil)
	end
	for _, tag in CollectionService:GetTags(part) do
		CollectionService:RemoveTag(part, tag)
	end
	part.Anchored = true
	part.CanCollide = true
	part.CanTouch = true
	part.CanQuery = true
	part.CastShadow = true
	part.Massless = false
	part.Reflectance = 0
	part.CollisionGroup = "Default"
	part.CustomPhysicalProperties = nil
	part.PivotOffset = CFrame.identity
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if part:IsA("MeshPart") then
		part.TextureID = "" -- a texture would cover the theme's color
	end
	return part
end

-- The template of this name, or nil. A single part stands on its bottom center, a model on its pivot.
local function kit(name: string): Kit?
	local templates = ServerStorage:FindFirstChild("Templates")
	local folder = templates and templates:FindFirstChild("Tower")
	if not folder then
		warnOnce("Tower", "no Templates.Tower, building with plain parts")
		return nil
	end
	local source = folder:FindFirstChild(name)
	if not source then
		warnOnce(name, `no template {name}, using plain parts`)
		return nil
	end
	local known = kits[name]
	if known and known.source == source then
		return known
	end
	local pieces: { Piece } = {}
	local size = Vector3.zero
	if source:IsA("BasePart") then
		size = source.Size
		pieces[1] = { part = clean(source), offset = CFrame.new(0, size.Y / 2, 0) }
	elseif source:IsA("Model") then
		size = source:GetExtentsSize()
		local pivot = source:GetPivot()
		for _, part in source:GetDescendants() do
			if part:IsA("BasePart") and part.Transparency < 1 then -- not its colliders
				table.insert(pieces, { part = clean(part), offset = pivot:ToObjectSpace(part.CFrame) })
			end
		end
	end
	if #pieces == 0 then
		warnOnce(name, `template {name} has no visible part`)
		return nil
	end
	local made: Kit = { source = source, size = size, pieces = pieces }
	kits[name] = made
	return made
end

-- A shell to stretch over a box. Its collision must be the box itself.
local function skin(name: string): BasePart?
	local found = kit(name)
	if not found then
		return nil
	end
	local part = found.pieces[1].part
	local read, fidelity = pcall(function()
		return (part :: any).CollisionFidelity
	end)
	if #found.pieces > 1 or (part:IsA("MeshPart") and read and fidelity ~= Enum.CollisionFidelity.Box) then
		warnOnce(name, `template {name} is not one part with box collision, using plain parts`)
		return nil
	end
	return part
end

-- A template at the size it was made, as loose parts of the floor so they fall with it. Nothing collides with it.
local function decorate(parent: Instance, name: string, found: Kit, frame: CFrame, look: Surface, shadow: boolean)
	for _, piece in found.pieces do
		local part = piece.part:Clone()
		part.Name = name
		part.CFrame = frame * piece.offset
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = shadow
		Builder.paint(part, look)
		part.Parent = parent
	end
end

-- A part whose look is a template now: it stays only for its collision.
local function hide(part: BasePart)
	part.Transparency = 1
	part.CastShadow = false
end

---- Parts ----

-- `shell` is a skin for a box.
local function spawnPart(
	parent: Instance,
	name: string,
	cframe: CFrame,
	size: Vector3,
	shape: string,
	look: Surface,
	shell: BasePart?
): BasePart
	local part: BasePart
	if shell then
		part = shell:Clone()
		part.Size = size
		part.CFrame = cframe
	else
		local plain = Instance.new("Part")
		plain.TopSurface = Enum.SurfaceType.Smooth
		plain.BottomSurface = Enum.SurfaceType.Smooth
		if shape == "cylinder" then
			plain.Shape = Enum.PartType.Cylinder
			plain.Size = Vector3.new(size.Y, size.X, size.Z)
			plain.CFrame = cframe * UPRIGHT
		elseif shape == "ball" then
			plain.Shape = Enum.PartType.Ball
			plain.Size = size
			plain.CFrame = cframe
		else
			plain.Size = size
			plain.CFrame = cframe
		end
		part = plain
	end
	part.Name = name
	part.Anchored = true
	Builder.paint(part, look)
	part.Parent = parent
	return part
end

local function box(
	parent: Instance,
	name: string,
	origin: CFrame,
	pos: Vector3,
	size: Vector3,
	look: Surface,
	shell: BasePart?
): BasePart
	return spawnPart(parent, name, origin * CFrame.new(pos), size, "box", look, shell)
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

-- `steps` numbers the platforms in climbing order (Tower.Steps).
function Builder.build(
	layout: Validator.Layout,
	floorModel: Model,
	floorCFrame: CFrame,
	theme: Theme,
	wear: Looks.Look,
	steps: { [Validator.Element]: number }?
)
	local looks: { [string]: Surface } = {
		platform = theme.platform,
		wall = theme.wall,
		hazard = theme.hazard,
		bouncer = theme.bouncer,
	}
	local names: { [string]: string } =
		{ platform = "Platform", wall = "Wall", hazard = "Hazard", bouncer = "Bouncer" }
	local skinned = 0
	for _, e in layout.elements do
		local look = assert(looks[e.kind], `unknown element kind {e.kind}`)
		local rot = e.rot or Vector3.zero
		local turn = CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		local frame = floorCFrame * CFrame.new(e.pos) * turn
		local shell: BasePart? = nil
		if e.shape == "box" then
			if e.kind == "platform" then
				skinned += 1
				shell = skin("Skin_" .. Looks.skin(wear, skinned))
			elseif e.kind == "hazard" and math.min(e.size.X, e.size.Y, e.size.Z) >= Config.Looks.SpikesMinThickness then
				shell = skin("Hazard_Spikes")
			end
		end
		local part = spawnPart(floorModel, names[e.kind], frame, e.size, e.shape, look, shell)

		part:SetAttribute("Step", if steps then steps[e] else nil)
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

-- The section's landmark, on brackets outside two opposite sides. `ground`: floor 1.
function Builder.props(layout: Validator.Layout, floorModel: Model, floorCFrame: CFrame, theme: Theme, wear: Looks.Look, ground: boolean)
	local found = kit("Prop_" .. wear.prop)
	if not found then
		return
	end
	local cfg, size = Config.Looks.Prop, found.size
	local shelf = Vector3.new(size.X * cfg.Shelf.Share, cfg.Shelf.Thick, cfg.Gap + size.Z * cfg.Shelf.Share)
	for _, spot in Looks.propSpots(layout.elements, ground) do
		-- At the rim, facing away from the tower.
		local rim = spot.at + spot.out * FRAME.Rim
		local frame = floorCFrame * CFrame.lookAt(rim, rim + spot.out)
		decorate(floorModel, "Prop", found, frame * CFrame.new(0, 0, -cfg.Gap - size.Z / 2), theme.trim, false)
		local at = frame * CFrame.new(0, -shelf.Y / 2, -shelf.Z / 2)
		local part = spawnPart(floorModel, "PropShelf", at, shelf, "box", theme.trim)
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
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
	local segment = kit("Post")
	for _, x in { -far, far } do
		for _, z in { -far, far } do
			local pos = Vector3.new(x, height / 2 - tower.PlateThickness, z)
			local post = box(model, "Post", origin, pos, Vector3.new(FRAME.Post, height, FRAME.Post), theme.trim)
			if segment then
				post.Name = "PostCollider" -- the warning paints every "Post", which would show it again
				hide(post)
				local count = math.max(1, math.round(height / segment.size.Y))
				for i = 0, count - 1 do
					local foot = Vector3.new(x, i * height / count - tower.PlateThickness, z)
					decorate(model, "Post", segment, origin * CFrame.new(foot), theme.trim, true)
				end
			end
		end
	end

	local start, goal = tower.StartSize, tower.GoalSize
	local startAt = tower.StartLocal - Vector3.new(0, start.Y / 2, 0) + Vector3.new(0, 0.05, 0)
	box(model, "StartPad", origin, startAt, start, theme.start, skin("Pad_Start"))
	box(model, "GoalPlatform", origin, tower.GoalLocal - Vector3.new(0, goal.Y / 2, 0), goal, theme.goal, skin("Pad_Goal"))
	box(model, "ExitStep", origin, tower.ExitStepLocal, tower.ExitStepSize, theme.exitStep, skin("Pad_Step"))
	local pad = Vector3.new(goal.X, tower.GoalPadHeight, goal.Z)
	marker(model, "GoalPad", origin, tower.GoalLocal + Vector3.new(0, pad.Y / 2, 0), pad, theme.goal)
	local flag = kit("GoalFlag")
	if flag then
		local cfg = Config.Looks.Flag
		local foot = tower.GoalLocal + Vector3.new(goal.X / 2 + cfg.Out, -cfg.Drop, cfg.Along)
		decorate(model, "GoalFlag", flag, origin * CFrame.lookAt(foot, foot + Vector3.xAxis), theme.goal, true)
	end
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
	-- The parts below also stay behind the templates: players can stand on them.
	local belfry, ringer = kit("Belfry"), kit("Bell")
	local post, height = BELL.Post, BELL.Height
	local function frame(name: string, pos: Vector3, size: Vector3)
		local part = box(bell, name, origin, pos, size, theme.bellFrame)
		if belfry then
			hide(part)
		end
	end
	for _, sign in { -1, 1 } do
		local pos = Vector3.new(sign * BELL.Span / 2, height / 2, 0)
		frame("Post", pos, Vector3.new(post, height, post))
	end
	local beam = Vector3.new(BELL.Span + 3 * post, post, post)
	frame("Beam", Vector3.new(0, height + post / 2, 0), beam)
	local function round(name: string, y: number, size: Vector3, shape: string?, look: Surface?)
		local part = spawnPart(bell, name, origin * CFrame.new(0, y, 0), size, shape or "cylinder", look or theme.bell)
		if ringer then
			hide(part)
		end
	end
	local bodyY = height - BELL.Cap.Y - BELL.Body.Y / 2
	round("Cap", height - BELL.Cap.Y / 2, BELL.Cap)
	round("Body", bodyY, BELL.Body)
	local lipY = bodyY - (BELL.Body.Y + BELL.Lip.Y) / 2
	round("Lip", lipY, BELL.Lip)
	local clapper = Vector3.one * BELL.Clapper
	round("Clapper", lipY - BELL.Lip.Y, clapper, "ball", theme.bellFrame)
	if belfry then
		decorate(bell, "BelfryLook", belfry, origin, theme.bellFrame, true)
	end
	if ringer then
		local foot = CFrame.new(0, Config.Looks.BellTop - ringer.size.Y, 0)
		decorate(bell, "BellLook", ringer, origin * foot, theme.bell, true)
	end
	bell.Parent = summit
	summit.Parent = parent
	return summit
end

return Builder
