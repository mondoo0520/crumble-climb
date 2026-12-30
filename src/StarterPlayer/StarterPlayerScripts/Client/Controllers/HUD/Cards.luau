--!strict
-- Control cards of the first session: double jump, dash, wall kick, with the right key for the current input.
-- A card goes away once its move was used; all go after the first cleared floor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Icons = require(HUD.Icons)
local Profile = require(HUD.Parent.Profile)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local COLOR = Tokens.Color
local LAYOUT = Config.Ui.Cards

type Info = { move: string, icon: string, name: string, keyboard: string, gamepad: string, touch: string }
local CARDS: { Info } = {
	{ move = "DoubleJump", icon = "jump", name = "이단 점프", keyboard = "공중에서 Space 한 번 더", gamepad = "공중에서 A 한 번 더", touch = "공중에서 한 번 더 점프" },
	{ move = "Dash", icon = "dash", name = "대시", keyboard = "Shift", gamepad = "X", touch = "대시 버튼" },
	{ move = "WallKick", icon = "wall", name = "벽 차기", keyboard = "벽 옆에서 Space", gamepad = "벽 옆에서 A", touch = "벽 옆에서 점프 버튼" },
}

local root: Frame
local cards: { [string]: { root: Frame, how: TextLabel, info: Info } } = {}
local finished = false -- no more cards in this session
local wanted, covered = false, false -- covered: a window is open

local Cards = {}

local function show(on: boolean)
	wanted = on
	root.Visible = wanted and not covered
end

local function refresh()
	local input = UserInputService.PreferredInput
	local touch = input == Enum.PreferredInput.Touch
	for _, card in cards do
		card.how.Text = if touch
			then card.info.touch
			elseif input == Enum.PreferredInput.Gamepad then card.info.gamepad
			else card.info.keyboard
	end
	-- Touch: under the top bar, away from the thumbstick. Otherwise the bottom, away from the chat.
	local y = if touch then 0 else 1
	root.AnchorPoint = Vector2.new(0, y)
	root.Position = UDim2.new(0, Config.Ui.Margin, y, if touch then 4 else -Config.Ui.Margin)
end

function Cards.create(env: UiKit.Env): Frame
	local size = LAYOUT.Size
	root = UiKit.group(env.core, {
		Name = "Cards",
		Size = UDim2.fromOffset(size.X, #CARDS * size.Y + (#CARDS - 1) * LAYOUT.Gap),
		Visible = false,
	})
	UiKit.stack(root, "column", LAYOUT.Gap)
	for i, info in CARDS do
		local card = UiKit.hudPanel(root, 12, { Name = info.move, Size = UDim2.fromOffset(size.X, size.Y), LayoutOrder = i })
		local tile = UiKit.make("Frame", {
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(0, 5, 0.5, -13),
			BackgroundColor3 = COLOR.Accent,
		}, card)
		UiKit.round(tile, 8)
		local icon = Icons.draw(info.icon, tile, 16, COLOR.Light)
		icon.Position = UDim2.fromOffset(5, 5)
		UiKit.label(card, info.name, 13, {
			Size = UDim2.new(1, -44, 0, 15),
			Position = UDim2.fromOffset(38, 3),
			TextColor3 = COLOR.Light,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		local how = UiKit.label(card, "", Tokens.Text.Small, {
			Size = UDim2.new(1, -42, 0, 14),
			Position = UDim2.fromOffset(38, 18),
			TextColor3 = COLOR.GoldPale,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		cards[info.move] = { root = card, how = how, info = info }
	end
	if env.movement then
		env.movement.Fired:Connect(function(move: string)
			if cards[move] then
				cards[move].root.Visible = false
			end
		end)
	end
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
	refresh()
	return root
end

function Cards.show()
	for _, card in cards do
		card.root.Visible = true
	end
	show(true)
end

-- Hides the cards while a window is open.
function Cards.cover(on: boolean)
	if covered ~= on then
		covered = on
		show(wanted)
	end
end

function Cards.count(): number
	local count = 0
	for _, card in cards do
		if root.Visible and card.root.Visible then
			count += 1
		end
	end
	return count
end

function Cards.finish()
	finished = true
	show(false)
end

-- Waits a moment for the saved state, so returning players do not see the cards flash.
function Cards.start()
	local waited = 0
	while not Profile.isSynced() and waited < LAYOUT.ProfileWait do
		waited += task.wait(0.2)
	end
	if finished or (Profile.get().stats.rounds or 0) > 0 then
		return
	end
	show(true)
	-- A slow profile may still say that this is not the first session.
	if not Profile.isSynced() then
		local connection
		connection = Profile.Changed:Connect(function(change)
			if change == "sync" then
				connection:Disconnect()
				if (Profile.get().stats.rounds or 0) > 0 then
					Cards.finish()
				end
			end
		end)
	end
end

return Cards
