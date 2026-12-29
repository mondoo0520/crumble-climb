--!strict
-- Components of the UI. Every size is in design pixels; the UIScale of the root turns them into screen pixels.
-- A component is a small table: `root` is the instance, the rest are functions. Guide: docs/ui/uikit.md

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Signal = require(ReplicatedStorage.Shared.Signal)
local Icons = require(script.Parent.Icons)
local Tokens = require(script.Parent.Tokens)

local COLOR = Tokens.Color
local TEXT = Tokens.Text
local RADIUS = Tokens.Radius
local TOUCH = Tokens.Touch

type Props = { [string]: any }

export type Button = { root: TextButton, setText: (string) -> (), setEnabled: (boolean) -> () }
export type IconButton = { root: TextButton, setDot: (boolean) -> () }
export type Tabs = { root: Frame, pick: (id: string) -> (), picked: () -> string, setDot: (id: string, on: boolean) -> () }
export type CardState = "normal" | "on" | "off"
export type Card = {
	root: TextButton,
	art: Frame,
	setName: (string) -> (),
	setLine: (text: string, color: Color3?) -> (),
	setState: (CardState) -> (),
}
export type Progress = { root: Frame, set: (ratio: number, instant: boolean?) -> () }
export type Toggle = { root: TextButton, set: (boolean) -> () }
export type Slider = { root: Frame, set: (number) -> () }
export type Row = { root: Frame, right: Frame }
export type Price = { root: Frame, set: (text: string, coin: boolean, color: Color3?) -> () }
export type ItemCard = {
	root: TextButton,
	art: Frame,
	setLine: (text: string, coin: boolean, color: Color3?) -> (),
	setState: (selected: boolean, on: boolean) -> (),
}
export type SwatchLook = { color: ColorSequence, ringWidth: number }
export type WindowFrame = {
	root: Frame,
	body: Frame, -- content goes here
	header: Frame, -- free space between title and close button, filled from the right
	close: TextButton,
	setTitle: (string) -> (),
}

-- What the HUD hands to each of its pieces.
export type Env = {
	top: Frame, -- strip and toasts, inside the device safe area
	hud: Frame, -- the whole device safe area
	core: Frame, -- the same without the Roblox top bar
	subject: Instance, -- the local player; its attributes carry the state
	round: Instance,
	movement: any, -- Controllers.Movement or nil
	view: { scale: number, size: Vector2, area: Vector2 }, -- sizes of `hud` and `core` in design pixels
	climbing: () -> boolean,
}

local pressed: Signal.Signal<> = Signal.new()
local UiKit = { Pressed = pressed } -- fires when any enabled button of the kit is activated (for sound)

-- Building blocks

function UiKit.make(class: string, props: Props, parent: Instance?): any
	local instance = Instance.new(class) :: any
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
	end
	for key, value in props do
		instance[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end
local make = UiKit.make

function UiKit.round(target: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
end

function UiKit.outline(target: Instance, color: Color3, thickness: number?): UIStroke
	return make("UIStroke", {
		Color = color,
		Thickness = thickness or Tokens.Stroke,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, target)
end

function UiKit.tween(target: Instance, info: TweenInfo, goal: Props): Tween
	local tween = TweenService:Create(target, info, goal)
	tween:Play()
	return tween
end
local tween = UiKit.tween

-- Invisible frame for layout.
function UiKit.group(parent: Instance, props: Props?): Frame
	local frame = make("Frame", { BackgroundTransparency = 1 })
	for key, value in props or {} do
		frame[key] = value
	end
	frame.Parent = parent
	return frame
end

-- Row or column with a gap. Children are ordered by LayoutOrder.
function UiKit.stack(parent: Instance, direction: "row" | "column", gap: number, props: Props?): UIListLayout
	local layout = make("UIListLayout", {
		FillDirection = if direction == "row" then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	for key, value in props or {} do
		layout[key] = value
	end
	layout.Parent = parent
	return layout
end

-- Centered text that fills its parent unless props say otherwise.
function UiKit.label(parent: Instance, text: string, size: number, props: Props?): TextLabel
	local label = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		FontFace = Tokens.Font.Strong,
		Text = text,
		TextSize = size,
		TextColor3 = COLOR.Text,
	})
	for key, value in props or {} do
		label[key] = value
	end
	label.Parent = parent
	return label
end

-- 1240 -> "1,240"
function UiKit.number(value: number): string
	local text = tostring(math.floor(math.abs(value)))
	local grouped = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1,")))
	return (if value < 0 then "-" else "") .. (string.gsub(grouped, "^,", ""))
end

-- At most six characters, for tight places: 123456 -> "12.3만"
function UiKit.shortNumber(value: number): string
	if value < 100000 then
		return UiKit.number(value)
	elseif value < 1000000 then
		return string.format("%.1f만", math.floor(value / 1000) / 10)
	end
	return UiKit.number(value / 10000) .. "만"
end

-- Light panel for windows, dark see-through panel for the HUD.
function UiKit.panel(parent: Instance, props: Props?): Frame
	local panel = UiKit.group(parent, props)
	panel.BackgroundTransparency = 0
	panel.BackgroundColor3 = COLOR.Card
	UiKit.round(panel, RADIUS.Medium)
	return panel
end

function UiKit.hudPanel(parent: Instance, radius: number, props: Props?): Frame
	local panel = UiKit.group(parent, props)
	panel.BackgroundTransparency = Tokens.HudFade
	panel.BackgroundColor3 = COLOR.Ink
	UiKit.round(panel, radius)
	return panel
end

function UiKit.scroller(parent: Instance, props: Props?): ScrollingFrame
	local scroller = make("ScrollingFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = COLOR.Soft,
	})
	for key, value in props or {} do
		scroller[key] = value
	end
	scroller.Parent = parent
	return scroller
end

-- Buttons

-- Press, hover and gamepad focus look for any button.
function UiKit.pressable(button: GuiButton, radius: number)
	button.AutoButtonColor = false
	local pop = make("UIScale", { Name = "Pop" }, button)
	local live: Tween? = nil
	button:GetPropertyChangedSignal("GuiState"):Connect(function()
		local state = button.GuiState
		if live then
			live:Cancel()
		end
		local goal = if state == Enum.GuiState.Press then 0.93 elseif state == Enum.GuiState.Hover then 1.04 else 1
		live = tween(pop, Tokens.Motion.Fast, { Scale = goal })
	end)
	local focus = make("Frame", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	UiKit.round(focus, radius)
	UiKit.outline(focus, COLOR.Sky, 4)
	button.SelectionImageObject = focus
end

local function rawButton(parent: Instance, radius: number, color: Color3, props: Props?): TextButton
	local button = make("TextButton", {
		BackgroundColor3 = color,
		Text = "",
		Size = UDim2.fromOffset(TOUCH, TOUCH),
	})
	for key, value in props or {} do
		button[key] = value
	end
	UiKit.round(button, radius)
	UiKit.pressable(button, radius)
	button.Activated:Connect(function()
		if button.Active then
			pressed:Fire()
		end
	end)
	button.Parent = parent
	return button
end

-- options: text, onClick, quiet (sand instead of accent), icon, props
function UiKit.button(parent: Instance, options: { text: string, onClick: () -> (), quiet: boolean?, icon: string?, props: Props? }): Button
	local base = if options.quiet then COLOR.Sand else COLOR.Accent
	local ink = if options.quiet then COLOR.Text else COLOR.Light
	local root = rawButton(parent, RADIUS.Large, base, { Size = UDim2.fromOffset(150, TOUCH) })
	for key, value in options.props or {} do
		(root :: any)[key] = value
	end
	local content = UiKit.group(root, { Size = UDim2.fromScale(1, 1) })
	UiKit.stack(content, "row", 6, {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})
	if options.icon then
		Icons.draw(options.icon, content, 18, ink)
	end
	local label = UiKit.label(content, options.text, TEXT.Strong, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = ink,
		LayoutOrder = 1,
	})
	local enabled = true
	root.Activated:Connect(function()
		if enabled then
			options.onClick()
		end
	end)
	return {
		root = root,
		setText = function(text)
			label.Text = text
		end,
		setEnabled = function(on)
			enabled = on
			root.Active = on
			root.BackgroundColor3 = if on then base else COLOR.Line
			label.TextColor3 = if on then ink else COLOR.Soft
		end,
	}
end

-- Small red mark with "!" at the top right corner of the parent.
function UiKit.dot(parent: Instance): Frame
	local dot = make("Frame", {
		Name = "Dot",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = COLOR.Red,
		Visible = false,
		ZIndex = 3,
	}, parent)
	UiKit.round(dot, 8)
	UiKit.label(dot, "!", TEXT.Small, { TextColor3 = COLOR.Light, ZIndex = 3 })
	return dot
end

-- Square button with an icon and a short label under it.
function UiKit.iconButton(parent: Instance, options: { icon: string, text: string, onClick: () -> (), size: number? }): IconButton
	local size = options.size or 52
	local root = rawButton(parent, RADIUS.Large - 4, COLOR.Cream, { Size = UDim2.fromOffset(size, size) })
	UiKit.outline(root, COLOR.Line)
	local icon = Icons.draw(options.icon, root, size * 0.46, COLOR.Accent)
	icon.AnchorPoint = Vector2.new(0.5, 0)
	icon.Position = UDim2.new(0.5, 0, 0, 7)
	UiKit.label(root, options.text, TEXT.Small, { Size = UDim2.new(1, 0, 0, 14), Position = UDim2.new(0, 0, 1, -18) })
	local dot = UiKit.dot(root)
	root.Activated:Connect(options.onClick)
	return {
		root = root,
		setDot = function(on)
			dot.Visible = on
		end,
	}
end

-- Row of equal tabs. onPick fires for clicks and for pick().
function UiKit.tabs(parent: Instance, options: { items: { { id: string, text: string, icon: string? } }, onPick: (id: string) -> (), props: Props? }): Tabs
	local root = UiKit.group(parent, { Size = UDim2.new(1, 0, 0, TOUCH) })
	for key, value in options.props or {} do
		(root :: any)[key] = value
	end
	local gap = 6
	local count = #options.items
	local buttons: { [string]: { root: TextButton, label: TextLabel, mark: Frame, dot: Frame, icons: { Frame } } } = {}
	local current = ""
	UiKit.stack(root, "row", gap)

	local function pick(id: string)
		if not buttons[id] or id == current then
			return
		end
		current = id
		for other, tab in buttons do
			local on = other == id
			tab.root.BackgroundColor3 = if on then COLOR.Accent else COLOR.Sand
			tab.label.TextColor3 = if on then COLOR.Light else COLOR.Text
			tab.mark.Visible = on -- the underline: not color alone
			if tab.icons[1] then
				tab.icons[1].Visible = on
				tab.icons[2].Visible = not on
			end
		end
		options.onPick(id)
	end

	for i, item in options.items do
		local button = rawButton(root, RADIUS.Medium, COLOR.Sand, {
			Name = item.id,
			Size = UDim2.new(1 / count, -gap * (count - 1) / count, 1, 0),
			LayoutOrder = i,
		})
		local icons = {}
		if item.icon then
			for k, color in { COLOR.Light, COLOR.Accent } do
				local icon = Icons.draw(item.icon, button, 18, color)
				icon.AnchorPoint = Vector2.new(0.5, 0)
				icon.Position = UDim2.new(0.5, 0, 0, 6)
				icon.Visible = k == 2
				icons[k] = icon
			end
		end
		local label = UiKit.label(button, item.text, if item.icon then TEXT.Small else TEXT.Body, {
			Size = if item.icon then UDim2.new(1, 0, 0, 14) else UDim2.fromScale(1, 1),
			Position = if item.icon then UDim2.new(0, 0, 1, -21) else UDim2.new(),
		})
		local mark = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -3),
			Size = UDim2.fromOffset(24, 3),
			BackgroundColor3 = COLOR.Light,
			Visible = false,
		}, button)
		UiKit.round(mark, 2)
		buttons[item.id] = { root = button, label = label, mark = mark, dot = UiKit.dot(button), icons = icons }
		button.Activated:Connect(function()
			pick(item.id)
		end)
	end
	return {
		root = root,
		pick = pick,
		picked = function()
			return current
		end,
		setDot = function(id, on)
			if buttons[id] then
				buttons[id].dot.Visible = on
			end
		end,
	}
end

-- Picture area, name, one line of state or price. `art` is free for the caller when no icon is given.
function UiKit.card(parent: Instance, options: { name: string, line: string?, icon: string?, onClick: (() -> ())?, props: Props? }): Card
	local root = rawButton(parent, RADIUS.Medium, COLOR.Card, { Size = UDim2.fromOffset(100, 104) })
	for key, value in options.props or {} do
		(root :: any)[key] = value
	end
	local stroke = UiKit.outline(root, COLOR.Line)
	local art = UiKit.group(root, { Name = "Art", Size = UDim2.new(1, -12, 1, -46), Position = UDim2.fromOffset(6, 6) })
	if options.icon then
		local icon = Icons.draw(options.icon, art, 34, COLOR.Sky)
		icon.AnchorPoint = Vector2.new(0.5, 0.5)
		icon.Position = UDim2.fromScale(0.5, 0.5)
	end
	local name = UiKit.label(root, options.name, TEXT.Body, {
		Size = UDim2.new(1, -8, 0, 17),
		Position = UDim2.new(0, 4, 1, -39),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local line = UiKit.label(root, options.line or "", TEXT.Small, {
		FontFace = Tokens.Font.Body,
		Size = UDim2.new(1, -8, 0, 15),
		Position = UDim2.new(0, 4, 1, -21),
		TextColor3 = COLOR.Soft,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local badge = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -5, 0, 5),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = COLOR.Mint,
		Visible = false,
	}, root)
	UiKit.round(badge, 10)
	local check = Icons.draw("check", badge, 12, COLOR.Light)
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.Position = UDim2.fromScale(0.5, 0.5)
	if options.onClick then
		root.Activated:Connect(options.onClick)
	end
	return {
		root = root,
		art = art,
		setName = function(text)
			name.Text = text
		end,
		setLine = function(text, color)
			line.Text = text
			line.TextColor3 = color or COLOR.Soft
		end,
		-- "on": check mark and green edge. "off": dimmed, still readable.
		setState = function(state)
			badge.Visible = state == "on"
			stroke.Color = if state == "on" then COLOR.Mint else COLOR.Line
			root.BackgroundColor3 = if state == "off" then COLOR.Sand else COLOR.Card
			name.TextColor3 = if state == "off" then COLOR.Soft else COLOR.Text
		end,
	}
end

-- Shop parts

-- One line of text with an optional coin in front. As wide as its content.
function UiKit.price(parent: Instance, size: number, props: Props?): Price
	local root = UiKit.group(parent, { Name = "Price", Size = UDim2.fromOffset(0, size + 4), AutomaticSize = Enum.AutomaticSize.X })
	for key, value in props or {} do
		(root :: any)[key] = value
	end
	UiKit.stack(root, "row", 4, { VerticalAlignment = Enum.VerticalAlignment.Center })
	local icon = Icons.draw("coin", root, size)
	local label = UiKit.label(root, "", size, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	})
	return {
		root = root,
		set = function(text, coin, color)
			label.Text = text
			label.TextColor3 = color or COLOR.Text
			icon.Visible = coin
		end,
	}
end

-- Card of the shop grid: picture area, a name of up to two lines, price or state. The grid sets its size.
function UiKit.itemCard(parent: Instance, options: { name: string, onClick: () -> (), props: Props? }): ItemCard
	local root = rawButton(parent, RADIUS.Medium, COLOR.Card, options.props)
	local stroke = UiKit.outline(root, COLOR.Line)
	local art = UiKit.group(root, { Name = "Art", Size = UDim2.new(1, -12, 1, -58), Position = UDim2.fromOffset(6, 6) })
	UiKit.label(root, options.name, 13, {
		Name = "ItemName",
		Size = UDim2.new(1, -8, 0, 31),
		Position = UDim2.new(0, 4, 1, -51),
		TextWrapped = true,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local line = UiKit.price(root, TEXT.Small, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4) })
	local badge = make("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(20, 20),
		BackgroundColor3 = COLOR.Mint,
		Visible = false,
		ZIndex = 2,
	}, root)
	UiKit.round(badge, 10)
	local check = Icons.draw("check", badge, 12, COLOR.Light)
	check.AnchorPoint = Vector2.new(0.5, 0.5)
	check.Position = UDim2.fromScale(0.5, 0.5)
	root.Activated:Connect(options.onClick)
	return {
		root = root,
		art = art,
		setLine = line.set,
		-- selected: shown in the detail panel. on: worn, with a check mark.
		setState = function(selected, on)
			badge.Visible = on
			stroke.Color = if selected then COLOR.Accent elseif on then COLOR.Mint else COLOR.Line
			stroke.Thickness = if selected then 3 else Tokens.Stroke
		end,
	}
end

-- Picture of an effect look on a dark plate. slot: "trail" (ring with sparks), "dash" (streaks), "land" (flat wave with dust).
function UiKit.swatch(parent: Instance, slot: string, look: SwatchLook, thickness: number): Frame
	local plate = make("Frame", { Name = "Swatch", Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLOR.Ink }, parent)
	UiKit.round(plate, RADIUS.Small)
	local area = UiKit.group(plate, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0.94, 0.94) })
	make("UIAspectRatioConstraint", { AspectRatio = 2 }, area)

	local function blob(x: number, y: number, w: number, h: number): Frame
		local frame = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(w, h),
			BackgroundColor3 = COLOR.Light,
		}, area)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, frame)
		return frame
	end
	local keys = look.color.Keypoints
	local first, last = keys[1].Value, keys[#keys].Value

	if slot == "dash" then
		for i, row in { { 0.5, 0.28, 0.5 }, { 0.5, 0.5, 0.8 }, { 0.5, 0.72, 0.6 } } do
			local streak = blob(row[1], row[2], row[3], if i == 2 then 0.16 else 0.09)
			make("UIGradient", { Color = look.color, Transparency = NumberSequence.new(0.75, 0) }, streak)
		end
	elseif slot == "land" then
		local fade = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.9),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(1, 0.9),
		})
		for i, row in { { 0.78, 0.86, 0.1 }, { 0.62, 0.5, 0.08 } } do
			local wave = blob(0.5, row[1], row[2], row[3] * (0.5 + look.ringWidth))
			make("UIGradient", { Color = look.color, Transparency = fade }, wave)
		end
		for i, spot in { { 0.22, 0.5, 0.07 }, { 0.36, 0.28, 0.06 }, { 0.64, 0.24, 0.06 }, { 0.78, 0.46, 0.08 } } do
			blob(spot[1], spot[2], spot[3], spot[3] * 2).BackgroundColor3 = first:Lerp(last, (i - 1) / 3)
		end
	else
		local ring = blob(0.44, 0.56, 0.3, 0.6)
		ring.BackgroundTransparency = 1
		make("UIGradient", { Color = look.color }, UiKit.outline(ring, COLOR.Light, math.max(1.5, thickness * look.ringWidth)))
		for i, spot in { { 0.24, 0.24, 0.05 }, { 0.66, 0.3, 0.07 }, { 0.76, 0.62, 0.09 } } do
			blob(spot[1], spot[2], spot[3], spot[3] * 2).BackgroundColor3 = first:Lerp(last, (i - 1) / 2)
		end
	end
	return plate
end

-- Values

function UiKit.progress(parent: Instance, options: { color: Color3?, height: number?, props: Props? }?): Progress
	local opts = options or {}
	local height = opts.height or 12
	local root = make("Frame", { BackgroundColor3 = COLOR.Line, Size = UDim2.new(1, 0, 0, height) })
	for key, value in opts.props or {} do
		root[key] = value
	end
	UiKit.round(root, height / 2)
	local fill = make("Frame", { BackgroundColor3 = opts.color or COLOR.Mint, Size = UDim2.fromScale(0, 1) }, root)
	UiKit.round(fill, height / 2)
	root.Parent = parent
	return {
		root = root,
		set = function(ratio, instant)
			local goal = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
			if instant then
				fill.Size = goal
			else
				tween(fill, Tokens.Motion.Move, { Size = goal })
			end
		end,
	}
end

-- Switch with the words 켬 / 끔.
function UiKit.toggle(parent: Instance, options: { value: boolean, onChange: (boolean) -> (), props: Props? }): Toggle
	local root = rawButton(parent, TOUCH / 2, COLOR.Line, { Size = UDim2.fromOffset(78, TOUCH), BackgroundTransparency = 1 })
	for key, value in options.props or {} do
		(root :: any)[key] = value
	end
	local track = make("Frame", { Size = UDim2.new(1, 0, 0, 32), Position = UDim2.new(0, 0, 0.5, -16) }, root)
	UiKit.round(track, 16)
	local label = UiKit.label(track, "", TEXT.Body, { Size = UDim2.new(1, -30, 1, 0) })
	local knob = make("Frame", { Size = UDim2.fromOffset(26, 26), BackgroundColor3 = COLOR.Light }, track)
	UiKit.round(knob, 13)
	local value = options.value
	local function show()
		track.BackgroundColor3 = if value then COLOR.Mint else COLOR.Soft
		label.Text = if value then "켬" else "끔"
		label.TextColor3 = COLOR.Light
		label.Position = UDim2.fromOffset(if value then 0 else 30, 0)
		knob.Position = if value then UDim2.new(1, -29, 0, 3) else UDim2.fromOffset(3, 3)
	end
	show()
	root.Activated:Connect(function()
		value = not value
		show()
		options.onChange(value)
	end)
	return {
		root = root,
		set = function(on)
			value = on
			show()
		end,
	}
end

-- Drag, tap, or left and right on a gamepad while it is selected. onChange fires for changes by the player only.
function UiKit.slider(
	parent: Instance,
	options: { min: number, max: number, step: number, value: number, format: (number) -> string, onChange: (number) -> (), props: Props? }
): Slider
	local root = UiKit.group(parent, { Size = UDim2.new(1, 0, 0, TOUCH) })
	for key, value in options.props or {} do
		(root :: any)[key] = value
	end
	local valueWidth, knobSize = 40, 24
	local track = make("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -valueWidth - knobSize - 4, 1, 0),
		Position = UDim2.fromOffset(knobSize / 2, 0),
	}, root) :: TextButton
	local bar = make("Frame", { BackgroundColor3 = COLOR.Line, Size = UDim2.new(1, 0, 0, 8), Position = UDim2.new(0, 0, 0.5, -4) }, track)
	UiKit.round(bar, 4)
	local fill = make("Frame", { BackgroundColor3 = COLOR.Accent, Size = UDim2.fromScale(0, 1) }, bar)
	UiKit.round(fill, 4)
	local knob = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(knobSize, knobSize),
		BackgroundColor3 = COLOR.Light,
	}, bar)
	UiKit.round(knob, knobSize / 2)
	UiKit.outline(knob, COLOR.Accent, 4)
	local label = UiKit.label(root, "", TEXT.Body, {
		Size = UDim2.new(0, valueWidth, 1, 0),
		Position = UDim2.new(1, -valueWidth, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
	})

	local current = options.value
	local function show()
		local share = math.clamp((current - options.min) / (options.max - options.min), 0, 1)
		fill.Size = UDim2.fromScale(share, 1)
		knob.Position = UDim2.fromScale(share, 0.5)
		label.Text = options.format(current)
	end
	show()
	local function change(new: number)
		local steps = math.round((new - options.min) / options.step)
		local snapped = math.clamp(options.min + steps * options.step, options.min, options.max)
		if math.abs(snapped - current) > 1e-4 then
			current = snapped
			show()
			options.onChange(snapped)
		end
	end

	local live: { RBXScriptConnection } = {}
	local function stop()
		for _, connection in live do
			connection:Disconnect()
		end
		table.clear(live)
	end
	local function moveTo(x: number)
		local width = track.AbsoluteSize.X
		if width > 0 then
			change(options.min + (x - track.AbsolutePosition.X) / width * (options.max - options.min))
		end
	end
	track.InputBegan:Connect(function(input)
		local isTouch = input.UserInputType == Enum.UserInputType.Touch
		if not isTouch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then
			return
		end
		stop()
		moveTo(input.Position.X)
		table.insert(live, UserInputService.InputChanged:Connect(function(moved)
			if moved == input or (not isTouch and moved.UserInputType == Enum.UserInputType.MouseMovement) then
				moveTo(moved.Position.X)
			end
		end))
		table.insert(live, UserInputService.InputEnded:Connect(function(ended)
			if ended == input or (not isTouch and ended.UserInputType == Enum.UserInputType.MouseButton1) then
				stop()
			end
		end))
	end)
	-- Gamepad: keep the selection here and step the value.
	track.NextSelectionLeft = track
	track.NextSelectionRight = track
	track.SelectionGained:Connect(function()
		stop()
		table.insert(live, UserInputService.InputBegan:Connect(function(input)
			if GuiService.SelectedObject ~= track then
				return
			elseif input.KeyCode == Enum.KeyCode.DPadLeft then
				change(current - options.step)
			elseif input.KeyCode == Enum.KeyCode.DPadRight then
				change(current + options.step)
			end
		end))
	end)
	track.SelectionLost:Connect(stop)
	root.Destroying:Connect(stop)
	return {
		root = root,
		set = function(value)
			current = value
			show()
		end,
	}
end

-- Icon and name on the left; put the control into `right`.
function UiKit.row(parent: Instance, options: { text: string, icon: string?, order: number?, rightWidth: number }): Row
	local root = UiKit.group(parent, { Size = UDim2.new(1, 0, 0, TOUCH), LayoutOrder = options.order or 0 })
	local left = 0
	if options.icon then
		local icon = Icons.draw(options.icon, root, 20, COLOR.Accent)
		icon.Position = UDim2.new(0, 0, 0.5, -10)
		left = 28
	end
	UiKit.label(root, options.text, TEXT.Body, {
		Size = UDim2.new(1, -left - options.rightWidth, 1, 0),
		Position = UDim2.fromOffset(left, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local right = UiKit.group(root, {
		Size = UDim2.new(0, options.rightWidth, 1, 0),
		Position = UDim2.new(1, -options.rightWidth, 0, 0),
	})
	return { root = root, right = right }
end

-- Short dark pill, as wide as its text.
function UiKit.toast(parent: Instance, text: string, color: Color3?): Frame
	local root = UiKit.hudPanel(parent, 13, {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 26),
	})
	make("UIPadding", { PaddingLeft = UDim.new(0, 14), PaddingRight = UDim.new(0, 14) }, root)
	UiKit.label(root, text, 15, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = color or COLOR.Light,
	})
	return root
end

-- Window frame: title at the top left, close button at the top right. The caller sets size and position of `root`.
function UiKit.windowFrame(parent: Instance, title: string, onClose: () -> ()): WindowFrame
	local headHeight = 44
	local root = UiKit.group(parent, { Name = "Window", AnchorPoint = Vector2.new(0.5, 0.5) })
	local shadow = make("Frame", {
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 4),
		BackgroundColor3 = COLOR.Ink,
		BackgroundTransparency = 0.65,
	}, root)
	UiKit.round(shadow, RADIUS.Large)
	local panel = make("Frame", {
		Name = "Panel",
		Active = true, -- clicks on the window do not reach the game
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Cream,
	}, root)
	UiKit.round(panel, RADIUS.Large)
	UiKit.outline(panel, COLOR.Line)

	local head = UiKit.group(panel, { Name = "Head", Size = UDim2.new(1, -TOUCH - 24, 0, headHeight), Position = UDim2.fromOffset(16, 0) })
	local label = UiKit.label(head, title, TEXT.Title, {
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local header = UiKit.group(head, { Name = "Header", Size = UDim2.fromScale(1, 1) })
	UiKit.stack(header, "row", 8, {
		HorizontalAlignment = Enum.HorizontalAlignment.Right,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	})

	-- The pressable area is larger than the visible disc.
	local close = rawButton(panel, TOUCH / 2, COLOR.Red, {
		Name = "Close",
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -TOUCH, 0, -2),
		Modal = true, -- frees a locked mouse while a window is open
	})
	local disc = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(34, 34),
		BackgroundColor3 = COLOR.Red,
	}, close)
	UiKit.round(disc, 17)
	local cross = Icons.draw("close", disc, 16, COLOR.Light)
	cross.AnchorPoint = Vector2.new(0.5, 0.5)
	cross.Position = UDim2.fromScale(0.5, 0.5)
	close.Activated:Connect(onClose)

	local body = UiKit.group(panel, {
		Name = "Body",
		Size = UDim2.new(1, -2 * Tokens.Space.Large, 1, -headHeight - 10),
		Position = UDim2.fromOffset(Tokens.Space.Large, headHeight),
	})
	return {
		root = root,
		body = body,
		header = header,
		close = close,
		setTitle = function(text)
			label.Text = text
		end,
	}
end

return UiKit
