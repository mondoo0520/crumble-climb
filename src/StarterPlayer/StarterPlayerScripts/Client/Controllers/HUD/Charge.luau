--!strict
-- Dash and double jump charge for keyboard and gamepad, at the bottom right.
-- Touch players see the same on the dash button (Controllers.Movement.DashButton), so this hides there.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(HUD.Icons)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local COLOR = Tokens.Color
local LAYOUT = Config.Ui.Charge
local READY = Color3.fromRGB(240, 120, 40) -- the dash button's color
local RIM = 3

type Gauge = { root: Frame, disc: Frame, key: TextLabel, stroke: UIStroke }

local env: UiKit.Env
local root: Frame
local dash: Gauge
local jump: Gauge
local dashWasReady = true

local Charge = {}

local function gauge(index: number, icon: string): Gauge
	local size = LAYOUT.Size
	local base = UiKit.hudPanel(root, size / 2, {
		Size = UDim2.fromOffset(size, size),
		Position = UDim2.fromOffset((index - 1) * (size + LAYOUT.Gap), 0),
	})
	local stroke = UiKit.outline(base, COLOR.RedLight, 3)
	stroke.Enabled = false
	local disc = UiKit.make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -2 * RIM, 1, -2 * RIM),
		BackgroundColor3 = READY,
	}, base)
	UiKit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, disc)
	local picture = Icons.draw(icon, base, 16, COLOR.Light)
	picture.AnchorPoint = Vector2.new(0.5, 0)
	picture.Position = UDim2.new(0.5, 0, 0, 8)
	local key = UiKit.label(base, "", Tokens.Text.Tiny, {
		Size = UDim2.new(1, 0, 0, 12),
		Position = UDim2.new(0, 0, 1, -18),
		TextColor3 = COLOR.Light,
	})
	return { root = base, disc = disc, key = key, stroke = stroke }
end

local function refuse(target: Gauge)
	target.stroke.Enabled = true
	task.delay(0.2, function()
		target.stroke.Enabled = false
	end)
end

function Charge.create(newEnv: UiKit.Env): Frame
	env = newEnv
	local size = LAYOUT.Size
	root = UiKit.group(env.hud, {
		Name = "Charge",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -LAYOUT.Right, 1, -Config.Ui.Margin),
		Size = UDim2.fromOffset(2 * size + LAYOUT.Gap, size),
		Visible = false,
	})
	dash = gauge(1, "dash")
	jump = gauge(2, "jump")

	local movement = env.movement
	if movement then
		movement.Fired:Connect(function(name: string, info: any)
			if name == "Dash" then
				-- The disc grows back over the cooldown.
				local left = math.max(0.05, movement.dashReadyAt() - os.clock())
				dash.disc.Size = UDim2.new()
				UiKit.tween(dash.disc, TweenInfo.new(left, Enum.EasingStyle.Linear), {
					Size = UDim2.new(1, -2 * RIM, 1, -2 * RIM),
				})
			elseif name == "Denied" then
				refuse(if info.ability == "jump" then jump else dash)
			end
		end)
	end
	return root
end

function Charge.update()
	local movement = env.movement
	local input = UserInputService.PreferredInput
	local player = Players.LocalPlayer
	local character = player and player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not movement or not humanoid or input == Enum.PreferredInput.Touch then
		root.Visible = false
		return
	end
	root.Visible = true
	local gamepad = input == Enum.PreferredInput.Gamepad
	dash.key.Text = if gamepad then "X" else "Shift"
	jump.key.Text = if gamepad then "A" else "Space"

	local ready = movement.canDash()
	if ready ~= dashWasReady then
		dashWasReady = ready
		if ready then
			dash.disc.BackgroundColor3 = COLOR.Light -- short flash
			UiKit.tween(dash.disc, Tokens.Motion.Fast, { BackgroundColor3 = READY })
		else
			dash.disc.BackgroundColor3 = COLOR.Cooling
		end
	end
	-- canAirJump is false on the ground, where the jump is in fact charged.
	local charged = humanoid.FloorMaterial ~= Enum.Material.Air or movement.canAirJump()
	jump.disc.BackgroundColor3 = if charged then COLOR.Sky else COLOR.Cooling
	jump.disc.Size = if charged then UDim2.new(1, -2 * RIM, 1, -2 * RIM) else UDim2.fromScale(0.4, 0.4)
end

return Charge
