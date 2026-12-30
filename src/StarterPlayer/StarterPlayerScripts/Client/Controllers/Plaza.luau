--!strict
-- Plaza on the client: prompts open windows, and the display shows the cosmetics for coins one after another.
-- The display only shows what exists: no purchase text, no prompt. Buying happens in the shop window.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Effects = require(script.Parent.Effects)
local HUD = require(script.Parent.HUD)
local Profile = require(script.Parent.Profile)
local Tokens = require(script.Parent.HUD.Tokens)

local TAG = "WT_Display"
local cfg = Config.Lobby.Display
-- Slots that can be shown, the effect that shows them and their name on the label.
local SLOTS: { [string]: { effect: string, name: string } } = {
	trail = { effect = "DoubleJump", name = "점프 효과" },
	dash = { effect = "Dash", name = "대시 효과" },
	land = { effect = "Land", name = "착지 효과" },
}

type Show = { label: BillboardGui?, thread: thread?, index: number }

local player = Players.LocalPlayer
local shows: { [BasePart]: Show } = {} -- displays that are streamed in

local Plaza = {}

local function textLine(parent: Instance, y: number, height: number, font: Font, color: Color3): TextLabel
	local line = Instance.new("TextLabel")
	line.BackgroundTransparency = 1
	line.Position = UDim2.fromScale(0.06, y)
	line.Size = UDim2.fromScale(0.88, height)
	line.FontFace = font
	line.TextColor3 = color
	line.TextScaled = true
	line.Text = ""
	line.Parent = parent
	return line
end

local function makeLabel(spot: BasePart): BillboardGui
	local size = cfg.Label
	local gui = Instance.new("BillboardGui")
	gui.Name = "WT_DisplayLabel"
	gui.Adornee = spot
	gui.Size = UDim2.fromScale(size.Width, size.Height)
	gui.StudsOffsetWorldSpace = Vector3.new(0, size.Offset, 0)
	gui.MaxDistance = cfg.Range * 1.5
	gui.LightInfluence = 0
	gui.ResetOnSpawn = false
	gui.Enabled = false
	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromScale(1, 1)
	card.BackgroundColor3 = Tokens.Color.Cream
	card.BorderSizePixel = 0
	card.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.28, 0)
	corner.Parent = card
	textLine(card, 0.08, 0.48, Tokens.Font.Strong, Tokens.Color.Text).Name = "Title"
	textLine(card, 0.56, 0.34, Tokens.Font.Body, Tokens.Color.Soft).Name = "Price"
	gui.Parent = player:FindFirstChildOfClass("PlayerGui")
	return gui
end

-- "1400" -> "1,400"
local function grouped(value: number): string
	local text = tostring(math.floor(value))
	while true do
		local new, count = string.gsub(text, "^(%d+)(%d%d%d)", "%1,%2")
		text = new
		if count == 0 then
			return text
		end
	end
end

local function goods(): { Profile.Cosmetic }
	local rows = {}
	for _, row in Profile.cosmetics() do
		if SLOTS[row.slot] and not row.pass and row.price and row.price > 0 then
			table.insert(rows, row)
		end
	end
	return rows
end

local function isNear(spot: BasePart): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root ~= nil and root:IsA("BasePart") and (root.Position - spot.Position).Magnitude <= cfg.Range
end

local function playOnce(spot: BasePart, row: Profile.Cosmetic)
	if player:GetAttribute("WT_ReduceFx") == true then
		return
	end
	local direction = spot:GetAttribute("Direction")
	local front = if typeof(direction) == "Vector3" then direction else spot.CFrame.LookVector
	local position = spot.Position
	if row.slot == "dash" then
		position -= front * Config.Move.DashDistance -- the band ends at the doll
	end
	Effects.playAt(SLOTS[row.slot].effect, row.id, position, front)
end

local function present(show: Show, label: BillboardGui, row: Profile.Cosmetic)
	local card = label:FindFirstChild("Card") :: Frame
	(card:FindFirstChild("Title") :: TextLabel).Text = row.name;
	(card:FindFirstChild("Price") :: TextLabel).Text = `{SLOTS[row.slot].name} · {grouped(row.price or 0)}코인`
	label.Enabled = true
	show.index += 1
end

-- Runs while the display is streamed in and the player is not in the tower.
local function run(spot: BasePart, show: Show, label: BillboardGui)
	local rows = goods()
	if #rows == 0 then
		return
	end
	while true do
		if not isNear(spot) then
			label.Enabled = false
			task.wait(cfg.Check)
			continue
		end
		local row = rows[show.index % #rows + 1]
		present(show, label, row)
		for _ = 1, cfg.Plays do
			playOnce(spot, row)
			task.wait(cfg.Interval / cfg.Plays)
			if not isNear(spot) then
				break
			end
		end
	end
end

local function halt(show: Show)
	if show.thread then
		task.cancel(show.thread)
		show.thread = nil
	end
	if show.label then
		show.label.Enabled = false
	end
end

local function refresh()
	local climbing = player:GetAttribute("WT_InTower") == true
	for spot, show in shows do
		if climbing then
			halt(show)
		elseif not show.thread then
			local label = show.label or makeLabel(spot)
			show.label = label
			show.thread = task.spawn(run, spot, show, label)
		end
	end
end

local function onAdded(instance: Instance)
	if instance:IsA("BasePart") and not shows[instance] then
		shows[instance] = { index = 0 }
		refresh()
	end
end

local function onRemoved(instance: Instance)
	local show = shows[instance :: BasePart]
	if show then
		halt(show)
		if show.label then
			show.label:Destroy()
		end
		shows[instance :: BasePart] = nil
	end
end

local function onPrompt(prompt: ProximityPrompt)
	local window = prompt:GetAttribute("WT_Open")
	if type(window) == "string" then
		HUD.open(window) -- refuses while the player is in the tower
	end
end

function Plaza.init() end

-- These connections live as long as the client does; everything per display ends in onRemoved.
function Plaza.start()
	player:WaitForChild("PlayerGui") -- so that makeLabel never yields
	ProximityPromptService.PromptTriggered:Connect(onPrompt)
	player:GetAttributeChangedSignal("WT_InTower"):Connect(refresh)
	CollectionService:GetInstanceAddedSignal(TAG):Connect(onAdded)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(onRemoved)
	for _, instance in CollectionService:GetTagged(TAG) do
		onAdded(instance)
	end
end

return Plaza
