--!strict
-- Ghosts glow pale blue, for themselves and for everybody else. Looks only.

local Players = game:GetService("Players")

local FILL = Color3.fromRGB(150, 215, 255)
local EDGE = Color3.fromRGB(235, 250, 255)
local NAME = "WT_GhostLook"

local GhostLook = {}

local function refresh(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local found = character:FindFirstChild(NAME)
	local wanted = player:GetAttribute("WT_Ghost") == true and player:GetAttribute("WT_InTower") == true
	if wanted and not found then
		local glow = Instance.new("Highlight")
		glow.Name = NAME
		glow.FillColor = FILL
		glow.FillTransparency = 0.45
		glow.OutlineColor = EDGE
		glow.OutlineTransparency = 0.2
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Adornee = character
		glow.Parent = character
	elseif found and not wanted then
		found:Destroy()
	end
end

-- The connections end with the player.
local function watch(player: Player)
	local function update()
		refresh(player)
	end
	player:GetAttributeChangedSignal("WT_Ghost"):Connect(update)
	player:GetAttributeChangedSignal("WT_InTower"):Connect(update)
	player.CharacterAdded:Connect(update)
	update()
end

function GhostLook.init() end

function GhostLook.start()
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return GhostLook
