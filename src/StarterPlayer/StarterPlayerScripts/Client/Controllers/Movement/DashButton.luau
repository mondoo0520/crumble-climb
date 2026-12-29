--!strict
-- Touch dash button above the default jump button. Always shows the charge state:
-- ready (full, bright), cooling (inner disc grows back), air (used up until landing).

local TweenService = game:GetService("TweenService")

export type State = "ready" | "cooling" | "air"

-- TODO(Config): layout numbers, to move to the UI kit with the real HUD
local MIN_SIZE = 44
local MAX_SIZE = 84
local SHARE_OF_JUMP = 0.85
local GAP = 12
local FALLBACK_SIZE = 60
local FLASH = TweenInfo.new(0.15)
local BASE_COLOR = Color3.fromRGB(28, 32, 48)
local FLASH_COLOR = Color3.new(1, 1, 1)
local COLORS: { [State]: Color3 } = {
	ready = Color3.fromRGB(240, 120, 40),
	cooling = Color3.fromRGB(96, 112, 150),
	air = Color3.fromRGB(80, 80, 88),
}
local TEXTS: { [State]: string } = { ready = "대시", cooling = "대시", air = "착지 후" }

local DashButton = {}

local gui: ScreenGui? = nil
local button: TextButton? = nil
local disc: Frame? = nil
local label: TextLabel? = nil
local current: State = "ready"
local growTween: Tween? = nil
local flashTween: Tween? = nil
local follow: { RBXScriptConnection } = {}

local function round(parent: GuiObject)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = parent
end

function DashButton.create(playerGui: PlayerGui): GuiButton
	local screen = Instance.new("ScreenGui")
	screen.Name = "DashTouch"
	screen.ResetOnSpawn = false
	screen.Enabled = false

	local base = Instance.new("TextButton")
	base.Name = "DashButton"
	base.AnchorPoint = Vector2.new(0.5, 1)
	base.Position = UDim2.new(1, -60, 1, -180) -- until the jump button is known
	base.Size = UDim2.fromOffset(FALLBACK_SIZE, FALLBACK_SIZE)
	base.BackgroundColor3 = BASE_COLOR
	base.BackgroundTransparency = 0.35
	base.AutoButtonColor = false
	base.Text = ""
	base.Parent = screen
	round(base)

	local fill = Instance.new("Frame")
	fill.Name = "Charge"
	fill.AnchorPoint = Vector2.new(0.5, 0.5)
	fill.Position = UDim2.fromScale(0.5, 0.5)
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = COLORS.ready
	fill.BackgroundTransparency = 0.15
	fill.BorderSizePixel = 0
	fill.Parent = base
	round(fill)

	local text = Instance.new("TextLabel")
	text.Name = "Label"
	text.AnchorPoint = Vector2.new(0.5, 0.5)
	text.Position = UDim2.fromScale(0.5, 0.5)
	text.Size = UDim2.fromScale(0.76, 0.32)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.GothamBold
	text.Text = TEXTS.ready
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextScaled = true
	text.ZIndex = 2
	text.Parent = base
	local outline = Instance.new("UIStroke")
	outline.Color = BASE_COLOR
	outline.Thickness = 1.5
	outline.Parent = text

	screen.Parent = playerGui
	gui, button, disc, label = screen, base, fill, text
	return base
end

-- Keeps the button centered above the default jump button on every screen size.
function DashButton.placeAbove(jumpButton: GuiButton)
	for _, connection in follow do
		connection:Disconnect()
	end
	table.clear(follow)
	local function place()
		local jumpSize = jumpButton.AbsoluteSize.X
		if not gui or not button or jumpSize <= 0 then
			return
		end
		local size = math.clamp(jumpSize * SHARE_OF_JUMP, MIN_SIZE, MAX_SIZE)
		local corner = jumpButton.AbsolutePosition - gui.AbsolutePosition
		button.Size = UDim2.fromOffset(size, size)
		button.Position = UDim2.fromOffset(corner.X + jumpSize / 2, corner.Y - GAP)
	end
	table.insert(follow, jumpButton:GetPropertyChangedSignal("AbsolutePosition"):Connect(place))
	table.insert(follow, jumpButton:GetPropertyChangedSignal("AbsoluteSize"):Connect(place))
	if gui then
		table.insert(follow, gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(place))
	end
	place()
end

function DashButton.setVisible(on: boolean)
	if gui then
		gui.Enabled = on
	end
end

-- Called every step; does work only when the state changes.
function DashButton.setState(state: State)
	if state == current or not disc or not label then
		return
	end
	current = state
	label.Text = TEXTS[state]
	if flashTween then
		flashTween:Cancel()
		flashTween = nil
	end
	if state == "ready" then
		if growTween then
			growTween:Cancel()
			growTween = nil
		end
		disc.Size = UDim2.fromScale(1, 1)
		disc.BackgroundColor3 = FLASH_COLOR
		local new = TweenService:Create(disc, FLASH, { BackgroundColor3 = COLORS.ready })
		flashTween = new
		new:Play()
	else
		disc.BackgroundColor3 = COLORS[state]
	end
end

function DashButton.cooldown(seconds: number)
	if not disc then
		return
	end
	if growTween then
		growTween:Cancel()
	end
	disc.Size = UDim2.fromScale(0, 0)
	local new = TweenService:Create(
		disc,
		TweenInfo.new(seconds, Enum.EasingStyle.Linear),
		{ Size = UDim2.fromScale(1, 1) }
	)
	growTween = new
	new:Play()
end

return DashButton
