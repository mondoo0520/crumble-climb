--!strict
-- The lesson of the first visit (CONTRACT 15.5): the keys to press and one short line under the messages, a dot for
-- every step, and a button that ends it. The server counts the steps, attribute WT_Lesson of the player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Toasts = require(HUD.Toasts)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local COLOR = Tokens.Color
local LESSON, LAYOUT, TOAST = Config.Lesson, Config.Ui.Lesson, Config.Ui.Toast

type Step = { text: string, keyboard: { string }, gamepad: { string }, touch: { string } }
local STEPS: { Step } = {
	{ text = "발판으로 뛰어올라요", keyboard = { "WASD", "Space" }, gamepad = { "왼쪽 스틱", "A" }, touch = { "왼쪽 밀기", "점프" } },
	{ text = "공중에서 한 번 더!", keyboard = { "Space", "Space" }, gamepad = { "A", "A" }, touch = { "점프", "점프" } },
	{ text = "뛴 다음 대시로 건너요", keyboard = { "Space", "Shift" }, gamepad = { "A", "X" }, touch = { "점프", "대시" } },
	{ text = "벽에 닿을 때마다 점프!", keyboard = { "Space" }, gamepad = { "A" }, touch = { "점프" } },
}

local env: UiKit.Env
local panel: Frame
local pop: UIScale
local line: TextLabel
local skip: UiKit.Button
local keys: { { root: Frame, label: TextLabel } } = {}
local dots: { Frame } = {}
local shown = 0

local Lesson = {}

local function current(): number
	local step = env.subject:GetAttribute("WT_Lesson")
	return if type(step) == "number" then step else 0
end

-- From the first step until the way back to the tower: other help and the menu stay away.
function Lesson.active(): boolean
	local step = current()
	return step >= 1 and step <= LESSON.Done
end

local function write()
	local step = STEPS[shown]
	if not step then
		return
	end
	local input = UserInputService.PreferredInput
	local touch = input == Enum.PreferredInput.Touch
	local names = if touch then step.touch elseif input == Enum.PreferredInput.Gamepad then step.gamepad else step.keyboard
	for i, key in keys do
		key.root.Visible = names[i] ~= nil
		key.label.Text = names[i] or ""
	end
	line.Text = step.text
	for i, dot in dots do
		dot.BackgroundColor3 = if i < shown then COLOR.MintLight elseif i == shown then COLOR.Gold else COLOR.Light
		dot.BackgroundTransparency = if i <= shown then 0 else 0.7
	end
	-- Where the control cards stand: away from the chat, and on touch away from the thumbstick.
	local y = if touch then 0 else 1
	skip.root.AnchorPoint = Vector2.new(0, y)
	skip.root.Position = UDim2.new(0, Config.Ui.Margin, y, if touch then 4 else -Config.Ui.Margin)
end

function Lesson.create(newEnv: UiKit.Env)
	env = newEnv
	panel = UiKit.hudPanel(env.top, 14, {
		Name = "Lesson",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOAST.Top + TOAST.Height + LAYOUT.Gap),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, LAYOUT.Height),
		Visible = false,
	})
	pop = UiKit.make("UIScale", {}, panel)
	UiKit.make("UIPadding", { PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 14) }, panel)
	local row = UiKit.group(panel, {
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.new(0, 0, 1, -10),
	})
	UiKit.stack(row, "row", 6, { VerticalAlignment = Enum.VerticalAlignment.Center })
	for i = 1, 2 do
		local root = UiKit.panel(row, {
			Name = "Key",
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 24),
			LayoutOrder = i,
		})
		UiKit.make("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }, root)
		local label = UiKit.label(root, "", 15, { Size = UDim2.fromScale(0, 1), AutomaticSize = Enum.AutomaticSize.X })
		table.insert(keys, { root = root, label = label })
	end
	line = UiKit.label(row, "", 18, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = COLOR.Light,
		LayoutOrder = 3,
	})
	for i = 1, LESSON.Steps do
		local dot = UiKit.make("Frame", {
			Name = "Dot",
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(18, 4),
			Position = UDim2.new(0.5, (i - (LESSON.Steps + 1) / 2) * 23, 1, -5),
		}, panel)
		UiKit.round(dot, 2)
		table.insert(dots, dot)
	end
	skip = UiKit.button(env.core, {
		text = "건너뛰기",
		quiet = true,
		onClick = function()
			Net.get("Lesson"):FireServer()
		end,
		props = { Name = "Skip", Size = UDim2.fromOffset(LAYOUT.Skip, Tokens.Touch), Visible = false },
	})
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(write)
	write()
end

-- free: no window is open.
function Lesson.update(free: boolean)
	local step = current()
	if step ~= shown then
		local onward = step > 1 and shown >= 1
		shown = step
		write()
		if step == LESSON.Done then
			Toasts.push("성공! 이제 진짜 탑으로 가요", COLOR.Gold, true)
		elseif onward and step <= LESSON.Steps then
			pop.Scale = 1.15
			UiKit.tween(pop, Tokens.Motion.Pop, { Scale = 1 })
		end
	end
	local on = free and step >= 1 and step <= LESSON.Steps
	panel.Visible = on
	skip.root.Visible = on
end

-- What is on screen, for measuring.
function Lesson.objects(): { [string]: GuiObject }
	return { lesson = panel, skip = skip.root }
end

return Lesson
