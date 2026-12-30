--!strict
-- Thin strip at the top center: phase and clock, current floor, coins.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(HUD.Icons)
local Profile = require(HUD.Parent.Profile)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local COLOR = Tokens.Color
local LAYOUT = Config.Ui.Strip
local FLOORS = Config.Tower.Floors
local GAIN_TIME = 1.4

local env: UiKit.Env
local root: Frame
local stroke: UIStroke
local shrink: UIScale
local mark: TextLabel
local caption: TextLabel
local clock: TextLabel
local speed: TextLabel
local ghost: TextLabel
local floor: TextLabel
local coins: TextLabel
local gain: Frame
local gainLabel: TextLabel
local gainToken = 0

local Strip = {}

local function cell(parent: Instance, x: number, width: number): Frame
	local group = UiKit.group(parent, { Size = UDim2.new(0, width, 1, 0), Position = UDim2.fromOffset(x, 0) })
	UiKit.stack(group, "row", 3, {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
	return group
end

local function text(parent: Instance, order: number, size: number, color: Color3?): TextLabel
	return UiKit.label(parent, "", size, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		TextColor3 = color or COLOR.Light,
	})
end

function Strip.create(newEnv: UiKit.Env): Frame
	env = newEnv
	local size = LAYOUT.Size
	root = UiKit.hudPanel(env.top, size.Y / 2, {
		Name = "Strip",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, LAYOUT.Top),
		Size = UDim2.fromOffset(size.X, size.Y),
	})
	stroke = UiKit.outline(root, COLOR.RedLight)
	stroke.Enabled = false
	shrink = UiKit.make("UIScale", {}, root)

	local time = cell(root, 4, LAYOUT.TimeWidth - 4)
	mark = text(time, 1, 20, COLOR.RedLight)
	mark.Text = "!"
	caption = text(time, 2, 13)
	clock = text(time, 3, Tokens.Text.Clock)
	speed = text(time, 4, 13, COLOR.MintLight)

	local level = cell(root, LAYOUT.TimeWidth, LAYOUT.FloorWidth)
	ghost = text(level, 1, 13, COLOR.SkyLight)
	ghost.Text = "유령"
	floor = text(level, 2, 18)

	local wallet = cell(root, LAYOUT.TimeWidth + LAYOUT.FloorWidth, size.X - LAYOUT.TimeWidth - LAYOUT.FloorWidth - 6)
	Icons.draw("coin", wallet, 15).LayoutOrder = 1
	coins = text(wallet, 2, 17, COLOR.Gold)

	gain = UiKit.hudPanel(env.top, 12, {
		Name = "Gain",
		Position = UDim2.new(0.5, size.X / 2 + 6, 0, LAYOUT.Top + 4),
		Size = UDim2.fromOffset(54, 24),
		Visible = false,
	})
	gainLabel = UiKit.label(gain, "", 17, { TextColor3 = COLOR.Gold })
	return root
end

-- Big screens: keeps the strip at most MaxHeight screen pixels high. Returns the factor.
function Strip.fit(scale: number): number
	local factor = math.min(1, LAYOUT.MaxHeight / (LAYOUT.Size.Y * scale))
	shrink.Scale = factor
	gain.Position = UDim2.new(0.5, LAYOUT.Size.X * factor / 2 + 6, 0, LAYOUT.Top + 4)
	return factor
end

-- "+14" next to the coins for a moment.
function Strip.gain(amount: number)
	if amount <= 0 then
		return
	end
	gainToken += 1
	local token = gainToken
	gainLabel.Text = "+" .. UiKit.shortNumber(amount)
	gain.Visible = true
	task.delay(GAIN_TIME, function()
		if gainToken == token then
			gain.Visible = false
		end
	end)
end

local function numberOf(from: Instance, name: string): number
	local value = from:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- How much faster floors fall than at the start, from the number of finishers.
local function collapseSpeed(): number
	local round = Config.Round
	local interval = math.max(round.MinInterval, round.CollapseInterval * round.FinishSpeedup ^ numberOf(env.round, "Finishers"))
	return round.CollapseInterval / interval
end

function Strip.update()
	local phase = env.round:GetAttribute("Phase")
	local active = phase == "Active"
	local nextAt = numberOf(env.round, "NextCollapseAt")
	local falling = active and nextAt > 0
	local inTower = env.subject:GetAttribute("WT_InTower") == true
	local warned = active and inTower and numberOf(env.round, "WarnFloor") ~= 0
	local faster = if falling then collapseSpeed() else 1

	local left = math.max(0, math.ceil((if falling then nextAt else numberOf(env.round, "PhaseEndsAt")) - Workspace:GetServerTimeNow()))
	caption.Text = if falling
		then "붕괴"
		elseif active then "종료"
		elseif phase == "Ending" then "결과"
		else "시작"
	clock.Text = string.format("%d:%02d", left // 60, left % 60)

	-- Warning: mark and edge besides the color. Speed-up: the factor besides the color.
	local color = if warned then COLOR.RedLight elseif faster > 1 then COLOR.MintLight else COLOR.Light
	mark.Visible = warned
	stroke.Enabled = warned
	clock.TextColor3 = color
	caption.TextColor3 = color
	speed.Visible = faster > 1
	if faster > 1 then
		speed.Text = string.format("x%.1f", faster)
	end

	local current = math.max(1, numberOf(env.subject, "WT_Current"))
	floor.Text = if not active or not inTower then `{FLOORS}층` elseif current > FLOORS then "정상" else `{current}/{FLOORS}`
	ghost.Visible = active and inTower and env.subject:GetAttribute("WT_Ghost") == true
	floor.TextColor3 = if ghost.Visible then COLOR.SkyLight else COLOR.Light
	coins.Text = UiKit.shortNumber(Profile.coins())
end

return Strip
