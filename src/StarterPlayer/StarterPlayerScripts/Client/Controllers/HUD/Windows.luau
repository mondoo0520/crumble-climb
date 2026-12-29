--!strict
-- Window manager: one window at a time, built on first use, closed by its button, Escape or gamepad B.
-- A window is a ModuleScript next to this one whose name is in NAMES. Missing modules are skipped.

local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local HUD = script.Parent
local Icons = require(HUD.Icons)
local Profile = require(HUD.Parent.Profile)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

export type Context = {
	body: Frame,
	header: Frame, -- between title and close button, filled from the right
	kit: typeof(UiKit),
	icons: typeof(Icons),
	tokens: typeof(Tokens),
	profile: typeof(Profile),
	setTitle: (string) -> (),
	close: () -> (),
	isOpen: () -> boolean,
}
export type Window = {
	title: string,
	share: Vector2, -- wanted share of the screen
	min: Vector2, -- design pixels; wins over share on small screens
	build: (Context) -> (), -- once, before the first opening
	onOpen: ((arg: any) -> ())?,
	onClose: (() -> ())?,
}
type Built = { frame: UiKit.WindowFrame, pop: UIScale }

local NAMES = { "Result", "Settings", "Shop", "Attendance", "ProfileCard" }
local EDGE = 4 -- free space around a window that fills the screen
local INPUT_PRIORITY = 1100 -- above the movement input

local env: UiKit.Env
local windows: { [string]: Window } = {}
local built: { [string]: Built } = {}
local current: string? = nil
local input: InputContext? = nil

local Windows = {}

-- The Roblox player list lies over the top right corner, where windows have their close button.
local function showPlayerList(on: boolean)
	pcall(StarterGui.SetCoreGuiEnabled, StarterGui, Enum.CoreGuiType.PlayerList, on)
end

local function resize(name: string)
	local window, entry = windows[name], built[name]
	local view = env.view
	if window and entry then
		local width = math.max(window.min.X, window.share.X * view.size.X)
		local height = math.max(window.min.Y, window.share.Y * view.size.Y)
		entry.frame.root.Size = UDim2.fromOffset(
			math.min(width, view.area.X - 2 * EDGE),
			math.min(height, view.area.Y - 2 * EDGE)
		)
	end
end

local function ensureBuilt(name: string): boolean
	if built[name] then
		return true
	end
	local window = windows[name]
	local frame = UiKit.windowFrame(env.core, window.title, Windows.close)
	frame.root.Name = name
	frame.root.Position = UDim2.fromScale(0.5, 0.5)
	frame.root.Visible = false
	frame.root.ZIndex = 5
	built[name] = { frame = frame, pop = UiKit.make("UIScale", {}, frame.root) }
	resize(name)
	local ok, err = pcall(window.build, {
		body = frame.body,
		header = frame.header,
		kit = UiKit,
		icons = Icons,
		tokens = Tokens,
		profile = Profile,
		setTitle = frame.setTitle,
		close = Windows.close,
		isOpen = function()
			return current == name
		end,
	} :: Context)
	if not ok then
		warn(`[HUD] window {name} failed to build: {err}`)
		frame.root:Destroy()
		built[name] = nil
		windows[name] = nil
	end
	return ok
end

function Windows.has(name: string): boolean
	return windows[name] ~= nil
end

function Windows.current(): string?
	return current
end

function Windows.close()
	local name = current
	if not name then
		return
	end
	current = nil
	showPlayerList(true)
	if input then
		input.Enabled = false
	end
	local root = built[name].frame.root
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(root) then
		GuiService.SelectedObject = nil
	end
	root.Visible = false
	local onClose = windows[name].onClose
	if onClose then
		task.spawn(onClose)
	end
end

-- Refused while climbing unless forced (the result comes at the very end of a climb).
function Windows.open(name: string, arg: any, force: boolean?): boolean
	if not windows[name] or (env.climbing() and not force) or not ensureBuilt(name) then
		return false
	end
	if current ~= name then
		Windows.close()
	end
	current = name
	showPlayerList(false)
	local entry = built[name]
	local onOpen = windows[name].onOpen
	if onOpen then
		task.spawn(onOpen, arg)
	end
	entry.frame.root.Visible = true
	entry.pop.Scale = 0.94
	UiKit.tween(entry.pop, Tokens.Motion.Pop, { Scale = 1 })
	if input then
		input.Enabled = true
	end
	if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService:Select(entry.frame.root)
	end
	return true
end

-- After the screen size changed.
function Windows.fit()
	for name in built do
		resize(name)
	end
end

local function bindInput(player: Instance)
	local context = Instance.new("InputContext")
	context.Name = "WindowInput"
	context.Priority = INPUT_PRIORITY
	context.Sink = true
	context.Enabled = false
	local action = Instance.new("InputAction")
	action.Name = "CloseWindow"
	action.Type = Enum.InputActionType.Bool
	action.Parent = context
	for _, key in { Enum.KeyCode.ButtonB, Enum.KeyCode.Escape } do
		local binding = Instance.new("InputBinding")
		binding.Name = key.Name
		binding.KeyCode = key
		binding.Parent = action
	end
	action.Pressed:Connect(Windows.close)
	context.Parent = player
	input = context
	-- Escape also opens the Roblox menu, which may keep the key to itself.
	GuiService.MenuOpened:Connect(Windows.close)
end

function Windows.setup(newEnv: UiKit.Env)
	env = newEnv
	for _, name in NAMES do
		local module = HUD:FindFirstChild(name)
		if module and module:IsA("ModuleScript") then
			local ok, result = pcall(require :: any, module)
			if ok and type(result) == "table" and type(result.build) == "function" then
				windows[name] = result
			else
				warn(`[HUD] window {name} not loaded: {result}`)
			end
		end
	end
	if env.subject:IsA("Player") then
		bindInput(env.subject)
	end
end

return Windows
