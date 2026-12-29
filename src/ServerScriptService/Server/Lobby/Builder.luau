--!strict
-- Turns the plaza plan into anchored parts. A model in ServerStorage.Templates replaces the look of a piece:
-- its pivot goes to the bottom center of the spot, its front is -Z.

local CollectionService = game:GetService("CollectionService")
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Layout = require(script.Parent.Layout)
local Pieces = require(script.Parent.Pieces)

local lobby = Config.Lobby
local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a Roblox cylinder lies along X
local SHAPES = { box = Enum.PartType.Block, cylinder = Enum.PartType.Cylinder, ball = Enum.PartType.Ball }

local Builder = {}

function Builder.color(name: string): Color3
	local rgb = (lobby.Colors :: any)[name]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- Everything of a spec that a template does not bring along: tag, attributes, prompt, light.
local function equip(part: BasePart, spec: Pieces.Spec, front: Vector3)
	for name, value in spec.attributes or {} do
		part:SetAttribute(name, value)
	end
	if spec.facing then
		part:SetAttribute(spec.facing, front)
	end
	local ask = spec.prompt
	if ask then
		local prompt = Instance.new("ProximityPrompt")
		prompt.ObjectText = ask.object
		prompt.ActionText = ask.action
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = lobby.Prompt.Distance
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("WT_Open", ask.open)
		prompt.Parent = part
	end
	if spec.light then
		local light = Instance.new("PointLight")
		light.Range = spec.light.range
		light.Brightness = spec.light.brightness
		light.Color = Builder.color("Glow")
		light.Shadows = false
		light.Parent = part
	end
	if spec.tag then
		CollectionService:AddTag(part, spec.tag)
	end
end

local function write(part: BasePart, words: string, color: string)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = lobby.Text.PixelsPerStud
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.9, 0.86)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.FontFace = Font.new(lobby.Text.Font, Enum.FontWeight.ExtraBold)
	label.Text = words
	label.TextColor3 = Builder.color(color)
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = part
end

local function make(spec: Pieces.Spec, origin: CFrame): Part
	local rot = spec.rot or Vector3.zero
	local cframe = origin * CFrame.new(spec.at) * CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
	local solid = spec.solid == true
	local part = Instance.new("Part")
	part.Name = spec.name or "Piece"
	part.Anchored = true
	part.CanCollide = solid
	part.CanQuery = solid
	part.CanTouch = false
	part.CastShadow = solid
	part.Shape = SHAPES[spec.shape]
	if spec.shape == "cylinder" then
		part.Size = Vector3.new(spec.size.Y, spec.size.X, spec.size.Z)
		part.CFrame = cframe * UPRIGHT
	else
		part.Size = spec.size
		part.CFrame = cframe
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Color = Builder.color(spec.color)
	part.Material = if spec.material then (Enum.Material :: any)[spec.material] else Enum.Material.SmoothPlastic
	part.Transparency = if spec.hidden then 1 else 0
	if spec.wallId then
		part:SetAttribute("WallId", spec.wallId)
	end
	if spec.text then
		write(part, spec.text.words, spec.text.color)
	end
	equip(part, spec, origin.LookVector)
	return part
end

-- A copy of the template at its spot, or nil when there is none or it lacks a part we need.
local function fromTemplate(item: Layout.Item, specs: { Pieces.Spec }, templates: Instance?): Model?
	local source = templates and item.template and templates:FindFirstChild(item.template)
	if not source or not source:IsA("Model") then
		return nil
	end
	local copy = source:Clone()
	copy:PivotTo(item.cframe)
	for _, spec in specs do
		if spec.socket then
			local part = copy:FindFirstChild(spec.socket)
			if not part or not part:IsA("BasePart") then
				warn(`[Lobby] template {item.template} has no part {spec.socket}, using the stand-in`)
				copy:Destroy()
				return nil
			end
			equip(part, spec, item.cframe.LookVector)
		end
	end
	return copy
end

-- The model's attribute Source tells which way it was built: "template" or "parts".
function Builder.piece(item: Layout.Item, templates: Instance?): Model
	local specs: { Pieces.Spec } = (Pieces :: any)[item.kind](item.variant)
	local model = fromTemplate(item, specs, templates)
	if model then
		model:SetAttribute("Source", "template")
	else
		local own = Instance.new("Model")
		own:SetAttribute("Source", "parts")
		for _, spec in specs do
			make(spec, item.cframe).Parent = own
		end
		model = own
	end
	assert(model).Name = item.name
	return model :: Model
end

function Builder.build(parent: Instance, templates: Instance?): Model
	local plaza = Instance.new("Model")
	plaza.Name = "Plaza"
	for _, item in Layout.items() do
		local ok, result = pcall(Builder.piece, item, templates)
		if ok then
			result.Parent = plaza
		else
			warn(`[Lobby] {item.name} failed: {result}`)
		end
	end
	plaza.Parent = parent
	return plaza
end

-- The place's own baseplate and spawn: only their paint changes.
function Builder.dress(baseplate: Instance?, spawnPad: Instance?)
	local function paint(target: Instance?, color: string)
		if target and target:IsA("BasePart") then
			target.Color = Builder.color(color)
			target.Material = Enum.Material.SmoothPlastic
			for _, child in target:GetChildren() do
				if child:IsA("Decal") then -- Texture is a Decal too
					child.Transparency = 1
				end
			end
		end
	end
	paint(baseplate, "Ground")
	paint(spawnPad, "Cream")
end

return Builder
