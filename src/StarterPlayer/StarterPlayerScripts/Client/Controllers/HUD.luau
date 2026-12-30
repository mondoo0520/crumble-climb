--!strict
-- The game's screen: strip, mini tower, charge, toasts, control cards, menu and windows.
-- Reads the replicated round state and Controllers.Profile; decides nothing about the game.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

local Cards = require(script.Cards)
local Charge = require(script.Charge)
local Hint = require(script.Hint)
local Lesson = require(script.Lesson)
local Menu = require(script.Menu)
local MiniTower = require(script.MiniTower)
local Strip = require(script.Strip)
local Toasts = require(script.Toasts)
local Tokens = require(script.Tokens)
local UiKit = require(script.UiKit)
local Windows = require(script.Windows)

local SCALE = Config.Ui.Scale
local HIT_TIPS = 2 -- how often a session explains why a hazard sent the player back

type Bounds = { name: string, x: number, y: number, w: number, h: number, core: boolean? }

local HUD = {}

local env: UiKit.Env
local guis: { ScreenGui } = {}
local always: { [string]: GuiObject } = {} -- on screen all the time while climbing
local cards: Frame
local menu: Frame
local wasClimbing = false

local function climbing(): boolean
	return env.round:GetAttribute("Phase") == "Active" and env.subject:GetAttribute("WT_InTower") == true
end

function HUD.open(name: string, arg: any): boolean
	return Windows.open(name, arg)
end

function HUD.close()
	Windows.close()
end

function HUD.isOpen(): boolean
	return Windows.current() ~= nil
end

-- Layers

-- IgnoreGuiInset stays untouched: ScreenInsets replaces it. The HUD layer uses DeviceSafeInsets, because the
-- middle of the top bar row is free; everything to press sits in the CoreUISafeInsets layer below that row.
local function layer(parent: Instance, name: string, insets: Enum.ScreenInsets, order: number): (ScreenGui, Frame, UIScale)
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	local root = UiKit.group(gui, { Name = "Root", Size = UDim2.fromScale(1, 1) })
	local scale = UiKit.make("UIScale", {}, root)
	gui.Parent = parent
	table.insert(guis, gui)
	return gui, root, scale
end

-- One scale for the whole UI, from the size of the screen.
function HUD.scaleFor(size: Vector2): number
	local wanted = math.min(size.X / SCALE.Reference.X, math.max(1, size.Y / SCALE.Reference.Y))
	return math.clamp(wanted, SCALE.Min, SCALE.Max)
end

-- Builds everything under `parent`. `subject` is the local player (a stand-in in Edit previews).
function HUD.mount(parent: Instance, subject: Instance, round: Instance, movement: any)
	local hudGui, hudRoot, hudScale = layer(parent, "WT_Hud", Enum.ScreenInsets.DeviceSafeInsets, 6)
	local coreGui, coreRoot, coreScale = layer(parent, "WT_Windows", Enum.ScreenInsets.CoreUISafeInsets, 5)
	local top = UiKit.group(hudRoot, { Name = "Top", Size = UDim2.new(1, 0, 0, 80) })
	env = {
		top = top,
		hud = hudRoot,
		core = coreRoot,
		subject = subject,
		round = round,
		movement = movement,
		view = { scale = 1, size = Vector2.zero, area = Vector2.zero },
		climbing = climbing,
	}

	Windows.setup(env)
	always.strip = Strip.create(env)
	always.tower = MiniTower.create(env)
	always.charge = Charge.create(env)
	Toasts.create(env)
	Hint.create(env)
	Lesson.create(env)
	for name, object in Lesson.objects() do
		always[name] = object
	end
	cards = Cards.create(env)
	menu = Menu.create(env)

	local function fit()
		local size, area = hudGui.AbsoluteSize, coreGui.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 or area.X <= 0 or area.Y <= 0 then
			return
		end
		local scale = HUD.scaleFor(size)
		env.view.scale = scale
		env.view.size = size / scale
		env.view.area = area / scale
		hudScale.Scale, coreScale.Scale = scale, scale
		hudRoot.Size = UDim2.fromScale(1 / scale, 1 / scale) -- the scaled root still covers the layer
		coreRoot.Size = hudRoot.Size

		-- The strip moves below the top bar only when the free part of the bar is too narrow for it.
		local free = GuiService.TopbarInset
		local half = Config.Ui.Strip.Size.X * scale * Strip.fit(scale) / 2
		local middle = hudGui.AbsolutePosition.X + size.X / 2
		local blocked = free.Width > 0 and (middle - half < free.Min.X or middle + half > free.Max.X)
		top.Position = UDim2.fromOffset(0, if blocked then (size.Y - area.Y) / scale else 0)
		Windows.fit()
	end
	hudGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	coreGui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	local topbar = GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(fit)
	hudGui.Destroying:Connect(function()
		topbar:Disconnect()
	end)
	fit()
end

-- On phones a window reaches over the control cards and the touch dash button: both wait until it closes.
-- The cards wait for the end of the lesson too.
local function clearSides(open: boolean)
	Cards.cover(open or Lesson.active())
	local parent = guis[1] and guis[1].Parent
	local touch = parent and parent:FindFirstChild("DashTouch")
	local dash = touch and touch:FindFirstChild("DashButton", true)
	if dash and dash:IsA("GuiObject") then
		dash.Visible = not open
	end
end

function HUD.update()
	local now = climbing()
	if now and not wasClimbing then
		Windows.close()
	end
	wasClimbing = now
	Strip.update()
	MiniTower.update()
	Charge.update()
	Menu.update()
	menu.Visible = menu.Visible and not Lesson.active()
	Lesson.update(Windows.current() == nil)
	Hint.update(Windows.current() == nil and not Lesson.active())
	clearSides(Windows.current() ~= nil)
end

function HUD.showResult(rows: { any })
	Windows.open("Result", rows, true)
end

-- Measuring

local function rectOf(name: string, object: GuiObject): Bounds
	local position, size = object.AbsolutePosition, object.AbsoluteSize
	return { name = name, x = position.X, y = position.Y, w = size.X, h = size.Y }
end

local function isShown(object: GuiObject): boolean
	local current: Instance? = object
	while current and current:IsA("GuiObject") do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	return current ~= nil and current:IsA("ScreenGui") and current.Enabled
end

-- A button of another screen gui under PlayerGui.
local function foreign(guiName: string, name: string): GuiObject?
	local parent = guis[1] and guis[1].Parent
	local gui = parent and parent:FindFirstChild(guiName)
	local found = gui and gui:FindFirstChild(name, true)
	return if found and found:IsA("GuiObject") and isShown(found) then found else nil
end

-- Screen rectangles of the always-on elements, plus the jump button (core = true, not ours).
function HUD.bounds(): { Bounds }
	local list = {}
	for name, object in always do
		if isShown(object) then
			table.insert(list, rectOf(name, object))
		end
	end
	local dash = foreign("DashTouch", "DashButton")
	if dash then
		table.insert(list, rectOf("dash", dash))
	end
	local jump = foreign("TouchGui", "JumpButton")
	if jump then
		local rect = rectOf("jump", jump)
		rect.core = true
		table.insert(list, rect)
	end
	return list
end

-- Share of the screen in percent: always-on elements, and the same with the first session's cards.
function HUD.share(): (number, number)
	local camera = Workspace.CurrentCamera
	local view = if camera then camera.ViewportSize else Vector2.one
	local area = view.X * view.Y
	local sum = 0
	for _, rect in HUD.bounds() do
		if not rect.core then
			sum += rect.w * rect.h
		end
	end
	local tip = Config.Ui.Cards.Size * env.view.scale
	return sum / area * 100, (sum + Cards.count() * tip.X * tip.Y) / area * 100
end

local function fakeRows(): { any }
	local player = Players.LocalPlayer
	local rows = {}
	for i, name in { "하늘다람쥐", "벽차기왕", "콩떡", "느긋한곰", "초코", "구름빵" } do
		local place = if i <= 2 then i else 0
		local floor = if i <= 2 then 8 else 9 - i
		table.insert(rows, { userId = -i, name = name, floor = floor, place = place, coins = 260 - 34 * i, bonus = 0, ghost = i == 6 })
	end
	table.insert(rows, {
		userId = if player then player.UserId else 0,
		name = if player then player.DisplayName else "나",
		floor = 2,
		place = 0,
		coins = 39,
		bonus = 13,
		ghost = false,
	})
	return rows
end

function HUD.debug(op: string, value: any): any
	if op == "state" then
		local camera = Workspace.CurrentCamera
		local view = if camera then camera.ViewportSize else Vector2.zero
		local share, withCards = HUD.share()
		return {
			ok = true,
			window = Windows.current() or "",
			scale = env.view.scale,
			viewport = { view.X, view.Y },
			share = share,
			shareWithCards = withCards,
			toasts = Toasts.count(),
			cards = Cards.count(),
			menu = menu.Visible,
			climbing = climbing(),
		}
	elseif op == "open" then
		return { ok = HUD.open(tostring(value)) }
	elseif op == "close" then
		HUD.close()
		return { ok = true }
	elseif op == "toast" then
		Toasts.push(tostring(value))
		return { ok = true, toasts = Toasts.count() }
	elseif op == "result" then
		HUD.showResult(fakeRows())
		return { ok = Windows.current() == "Result" }
	elseif op == "cards" then
		Cards.show()
		return { ok = true, cards = Cards.count() }
	elseif op == "bounds" then
		local list = HUD.bounds()
		if Cards.count() > 0 then
			table.insert(list, rectOf("cards", cards))
		end
		if isShown(menu) then
			table.insert(list, rectOf("menu", menu))
		end
		return { ok = true, bounds = list }
	end
	-- Ops of single windows: shop..., stamp..., profileState
	for prefix, name in { shop = "Shop", stamp = "Attendance", profile = "ProfileCard" } do
		local module = script:FindFirstChild(name)
		if module and string.sub(op, 1, #prefix) == prefix then
			return (require :: any)(module).debug(op, value)
		end
	end
	return { ok = false, error = "unknown op" }
end

local function loadMovement(): any
	local module = script.Parent:FindFirstChild("Movement")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require :: any, module)
		if ok and type(result) == "table" and result.Fired then
			return result
		end
	end
	warn("[HUD] Controllers.Movement is missing, no charge display")
	return nil
end

-- Says what happened the first times a hazard sends the player back.
local function explainHits()
	local module = script.Parent:FindFirstChild("Obstacles")
	if not module or not module:IsA("ModuleScript") then
		return
	end
	local ok, obstacles = pcall(require :: any, module)
	if not ok or type(obstacles) ~= "table" or not obstacles.Hit then
		return
	end
	local hits = 0
	obstacles.Hit:Connect(function()
		hits += 1
		if hits <= HIT_TIPS then
			Toasts.push("빨간 것에 닿으면 시작 발판으로 돌아가요", Tokens.Color.RedLight, true)
		end
	end)
end

function HUD.init() end

function HUD.start()
	local player = Players.LocalPlayer
	local round = Net.round()
	HUD.mount(player:WaitForChild("PlayerGui"), player, round, loadMovement())

	if RunService:IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "WT_UiDebug"
		hook.OnInvoke = HUD.debug
		hook.Parent = player
	end

	round:GetAttributeChangedSignal("Phase"):Connect(function()
		if round:GetAttribute("Phase") == "Active" and Windows.current() == "Result" then
			Windows.close()
		end
	end)
	task.spawn(Cards.start)
	explainHits()
	task.spawn(function()
		while true do
			HUD.update()
			task.wait(Config.Ui.Update)
		end
	end)

	Net.get("Notice").OnClientEvent:Connect(Toasts.notice)
	Net.get("RoundResult").OnClientEvent:Connect(function(rows: { any })
		for _, row in rows do
			if row.userId == player.UserId then -- nothing to show to somebody who stayed in the plaza
				HUD.showResult(rows)
				return
			end
		end
	end)
	Net.get("FloorCleared").OnClientEvent:Connect(function(floor: number, coins: number)
		Toasts.floorCleared(floor)
		Strip.gain(coins)
		Cards.finish()
	end)
end

return HUD
