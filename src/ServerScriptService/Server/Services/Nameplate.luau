--!strict
-- Name plate over each character: level, display name, title. Replaces the default name label.
-- Sized in studs, so it shrinks with distance; hidden from its owner, whose view of the climb stays free.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Levels = require(ReplicatedStorage.Shared.Defs.Levels)

type Plate = { gui: BillboardGui, level: TextLabel, name: TextLabel, title: TextLabel }
type Entry = { plate: Plate?, connections: { RBXScriptConnection } }

local WATCHED = { "WT_Level", "WT_Title", "WT_Vip" }
local LOAD_TIMEOUT = 10

local look = Config.Shop.Nameplate
local FONT = Font.new(look.Font, Enum.FontWeight.ExtraBold)

local titleNames: { [string]: string } = {}
for _, title in Levels.Titles do
	titleNames[title.id] = title.name
end

local entries: { [Player]: Entry } = {}

local Nameplate = {}

local function color(value: { number }): Color3
	return Color3.fromRGB(value[1], value[2], value[3])
end

local function round(target: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = target
end

local function label(name: string, position: UDim2, size: UDim2, parent: Instance): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.Position = position
	text.Size = size
	text.FontFace = FONT
	text.TextScaled = true
	text.TextColor3 = color(look.Light)
	text.Parent = parent
	return text
end

-- Builds the plate over a part. Public so that a layout check can call it without a player.
function Nameplate.build(adornee: BasePart): Plate
	local gui = Instance.new("BillboardGui")
	gui.Name = "WT_Nameplate"
	gui.Size = UDim2.fromScale(look.Width, look.Height)
	gui.StudsOffsetWorldSpace = Vector3.new(0, look.Offset, 0)
	gui.MaxDistance = look.MaxDistance
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Adornee = adornee

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Size = UDim2.fromScale(1, 0.6)
	pill.BackgroundColor3 = color(look.Ink)
	pill.BackgroundTransparency = look.Fade
	pill.BorderSizePixel = 0
	pill.Parent = gui
	round(pill)

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.fromScale(0.02, 0.5)
	badge.Size = UDim2.fromScale(0.2, 0.84)
	badge.BackgroundColor3 = color(look.Mint)
	badge.BorderSizePixel = 0
	badge.Parent = pill
	round(badge)

	local level = label("Level", UDim2.fromScale(0.1, 0.1), UDim2.fromScale(0.8, 0.8), badge)
	local name = label("DisplayName", UDim2.fromScale(0.25, 0.12), UDim2.fromScale(0.69, 0.76), pill)
	local title = label("Title", UDim2.fromScale(0, 0.63), UDim2.fromScale(1, 0.37), gui)
	title.TextColor3 = color(look.Title)
	title.TextStrokeColor3 = color(look.Ink)
	title.TextStrokeTransparency = 0.2 -- no panel behind this line
	gui.Parent = adornee
	return { gui = gui, level = level, name = name, title = title }
end

-- Fills in the texts. A VIP without a title gets the VIP line.
function Nameplate.fill(plate: Plate, displayName: string, level: number, titleId: string, vip: boolean)
	plate.name.Text = displayName
	plate.name.TextColor3 = color(if vip then look.Vip else look.Light)
	plate.level.Text = tostring(level)
	local title = titleNames[titleId] or (if vip then "VIP" else "")
	plate.title.Text = title
	plate.title.Visible = title ~= ""
end

local function refresh(player: Player)
	local entry = entries[player]
	local plate = entry and entry.plate
	if plate then
		local level = player:GetAttribute("WT_Level")
		local title = player:GetAttribute("WT_Title")
		Nameplate.fill(
			plate,
			player.DisplayName,
			if type(level) == "number" then level else 1,
			if type(title) == "string" then title else "",
			player:GetAttribute("WT_Vip") == true
		)
	end
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", LOAD_TIMEOUT)
	local root = character:WaitForChild("HumanoidRootPart", LOAD_TIMEOUT)
	local entry = entries[player]
	if not entry or player.Character ~= character or not humanoid or not root then
		return
	end
	(humanoid :: Humanoid).DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	if entry.plate then
		entry.plate.gui:Destroy() -- the old character may still be around
	end
	-- On the root, not the head: the head is replaced when the avatar loads.
	local plate = Nameplate.build(root :: BasePart)
	plate.gui.PlayerToHideFrom = player
	entry.plate = plate
	refresh(player)
end

local function onPlayer(player: Player)
	if entries[player] then
		return
	end
	local entry: Entry = { plate = nil, connections = {} }
	entries[player] = entry
	for _, name in WATCHED do
		table.insert(
			entry.connections,
			player:GetAttributeChangedSignal(name):Connect(function()
				refresh(player)
			end)
		)
	end
	table.insert(
		entry.connections,
		player.CharacterAdded:Connect(function(character: Model)
			onCharacter(player, character)
		end)
	)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

local function onLeave(player: Player)
	local entry = entries[player]
	entries[player] = nil
	if entry then
		for _, connection in entry.connections do
			connection:Disconnect()
		end
		if entry.plate then
			entry.plate.gui:Destroy()
		end
	end
end

function Nameplate.init() end

function Nameplate.start()
	Players.PlayerAdded:Connect(onPlayer)
	Players.PlayerRemoving:Connect(onLeave)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return Nameplate
