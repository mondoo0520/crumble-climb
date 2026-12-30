--!strict
-- The full-screen cover: joining the game, and going between the plaza and the tower.
-- Eight columns rise from below and crash down again, like the tower does. There is only one cover; it is built once
-- and nothing in it runs while it is down. A cover that nobody takes down goes by itself after its limit.
-- Needs nothing outside this folder, because the folder arrives before everything else.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Look = require(script.Parent:WaitForChild("Look"))
local Tips = require(script.Parent:WaitForChild("Tips"))

local ORDER = 1000 -- above every other screen of the game
local DEBUG_LIMIT = 600
local TIME, COLUMNS, LINES, TOWER = Look.Time, Look.Columns, Look.Lines, Look.Tower

type Props = { [string]: any }
type Text = { label: string?, place: string?, line: string? }
-- instant: up at once, and swallows clicks and touches, because nothing below it is ready.
-- limit: seconds after which the cover goes by itself.
export type Info = { label: string?, place: string?, line: string?, instant: boolean?, limit: number? }

-- Something that slides in from below and falls back there.
type Slider = { frame: Frame, up: UDim2, down: UDim2, rise: TweenInfo, fall: TweenInfo }
type Drifter = { frame: Frame, home: UDim2, tilt: number, info: TweenInfo, goal: Props }
type Cell = { frame: Frame, home: UDim2, above: UDim2, drop: Props, crash: Props }
type Parts = {
	back: ScreenGui, -- whole screen, also under a notch
	front: ScreenGui, -- inside the device safe area: all text
	root: Frame,
	scale: UIScale,
	field: Frame, -- the drifting blocks
	fieldScale: UIScale,
	shield: Frame,
	sliders: { Slider },
	drift: { Drifter },
	cells: { Cell },
	label: TextLabel,
	place: TextLabel,
	line: TextLabel,
	window: Frame,
	row: Frame,
	tip: TextLabel,
}

local Cover = {}

local parts: Parts? = nil
local up = false
local upSince = 0
local turn = 0 -- grows with every cover, so a late cleanup knows it is stale
local armed = 0 -- the same for the limit
local live: { [Instance]: Tween } = {} -- the running movement of each thing
local threads: { thread } = {}
local connections: { RBXScriptConnection } = {}
local random = Random.new()
local tipIndex: number? = nil
local pinned = false -- a debug call keeps this tip

-- Building -----------------------------------------------------------------

local function paint(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local INK, LIGHT = paint(Look.Color.Ink), paint(Look.Color.Light)
local GOLD, GOLD_PALE = paint(Look.Color.Gold), paint(Look.Color.GoldPale)
local BODY = Font.new(Look.Font.Family, (Enum.FontWeight :: any)[Look.Font.Body])
local STRONG = Font.new(Look.Font.Family, (Enum.FontWeight :: any)[Look.Font.Strong])

local DROP = TweenInfo.new(TOWER.DropTime, Enum.EasingStyle.Bounce)
local CRASH = TweenInfo.new(TOWER.CrashTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local TIP_OUT = TweenInfo.new(TIME.TipOut, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local TIP_IN = TweenInfo.new(TIME.TipIn, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TIP_BELOW, TIP_HOME = { Position = UDim2.fromScale(0, 1.1) }, { Position = UDim2.new() }

local function make(class: string, props: Props, parent: Instance?): any
	local instance = Instance.new(class) :: any
	if instance:IsA("GuiObject") then
		instance.BorderSizePixel = 0
	end
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function round(target: Instance, radius: number)
	make("UICorner", { CornerRadius = UDim.new(0, radius) }, target)
end

local function label(parent: Instance, text: string, size: number, color: Color3, props: Props?): TextLabel
	local made = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		FontFace = STRONG,
		Text = text,
		TextSize = size,
		TextColor3 = color,
	})
	for key, value in props or {} do
		made[key] = value
	end
	made.Parent = parent
	return made
end

local function screen(name: string, insets: Enum.ScreenInsets, order: number): ScreenGui
	return make("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		ScreenInsets = insets,
		SafeAreaCompatibility = Enum.SafeAreaCompatibility.None,
		ClipToDeviceSafeArea = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = order,
		Enabled = false,
	})
end

local function slider(frame: Frame, home: UDim2, away: UDim2, rise: number, riseDelay: number, fall: number, fallDelay: number): Slider
	frame.Position = away
	return {
		frame = frame,
		up = home,
		down = away,
		rise = TweenInfo.new(rise, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, riseDelay),
		fall = TweenInfo.new(fall, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, fallDelay),
	}
end

-- Returns how long one column takes to rise, the delay of the last one, and how long one takes to fall.
local function buildColumns(back: ScreenGui, sliders: { Slider }): (number, number, number)
	local count = #Look.Floors
	local lastDelay = (count - 1) * COLUMNS.RiseStep
	local rise = TIME.Rise - lastDelay
	local fall = TIME.Fall - (count - 1) * COLUMNS.FallStep
	for i, color in Look.Floors do
		local x = (i - 1) / count
		local column = make("Frame", {
			Name = "Column",
			Size = UDim2.new(1 / count, 1, 1, 0), -- one pixel over the next one: no seams
			BackgroundColor3 = INK,
		}, back)
		make("Frame", { -- above the screen while the cover is up
			Name = "Cap",
			AnchorPoint = Vector2.new(0, 1),
			Size = UDim2.fromScale(1, COLUMNS.Cap),
			BackgroundColor3 = paint(color),
		}, column)
		table.insert(sliders, slider(
			column,
			UDim2.fromScale(x, 0),
			UDim2.new(x, 0, 1 + COLUMNS.Cap, 2),
			rise,
			(i - 1) * COLUMNS.RiseStep,
			fall,
			(COLUMNS.FallRank[i] - 1) * COLUMNS.FallStep
		))
	end
	return rise, lastDelay, fall
end

-- A frame that covers its parent and counts in design pixels, see fit.
local function design(parent: Frame, name: string): (Frame, UIScale)
	local frame = make("Frame", { Name = name, Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, parent)
	return frame, make("UIScale", {}, frame)
end

local function buildDrift(parent: Frame): { Drifter }
	local drift = Look.Drift
	local drifters = {}
	for _, block in drift.Blocks do
		local frame = make("Frame", {
			Name = "Block",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(block.x, block.y),
			Size = UDim2.fromOffset(block.size, block.size),
			Rotation = block.tilt,
			BackgroundColor3 = paint(Look.Floors[block.floor]),
			BackgroundTransparency = drift.Fade,
		}, parent)
		round(frame, block.size * 0.18)
		table.insert(drifters, {
			frame = frame,
			home = frame.Position,
			tilt = block.tilt,
			info = TweenInfo.new(block.time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			goal = { Position = UDim2.fromScale(block.x, block.y - drift.Sway), Rotation = block.tilt + drift.Turn },
		})
	end
	return drifters
end

local function buildTitle(root: Frame)
	local title = Look.Title
	local size = title.Size
	local width = 0
	for _, block in title.Blocks do
		width += block.gap + size
	end
	local holder = make("Frame", {
		Name = "Title",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, title.Center),
		Size = UDim2.fromOffset(width, size),
		BackgroundTransparency = 1,
	}, root)
	local x = 0
	for _, block in title.Blocks do
		x += block.gap
		local color = paint(Look.Floors[block.floor])
		local side = make("Frame", {
			Name = "Block",
			Position = UDim2.fromOffset(x, -block.lift),
			Size = UDim2.fromOffset(size, size),
			Rotation = block.tilt,
			BackgroundColor3 = color:Lerp(INK, 0.45),
		}, holder)
		round(side, 13)
		local face = make("Frame", {
			Size = UDim2.new(1, 0, 1, -title.Shade),
			BackgroundColor3 = color,
		}, side)
		round(face, 13)
		make("UIGradient", { -- a little shine, like plastic
			Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(226, 226, 226)),
			Rotation = 90,
		}, face)
		label(face, block.glyph, title.Text, INK)
		x += size
	end
end

local function buildTower(root: Frame): { Cell }
	local count = #Look.Floors
	local pitch = TOWER.Cell + TOWER.Gap
	local holder = make("Frame", {
		Name = "Progress",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -TOWER.Right, 1, -TOWER.Bottom),
		Size = UDim2.fromOffset(TOWER.Width, count * pitch),
		BackgroundTransparency = 1,
	}, root)
	local cells = {}
	for i, color in Look.Floors do
		local home = UDim2.new(0.5, 0, 1, -(i - 0.5) * pitch)
		local way = if i % 2 == 0 then 1 else -1
		local frame = make("Frame", {
			Name = "Cell",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = home,
			Size = UDim2.fromOffset(TOWER.Width, TOWER.Cell),
			BackgroundColor3 = paint(color),
			BackgroundTransparency = 1,
		}, holder)
		round(frame, 3)
		table.insert(cells, {
			frame = frame,
			home = home,
			above = home - UDim2.fromOffset(0, TOWER.Drop),
			drop = { Position = home, BackgroundTransparency = 0 },
			crash = {
				Position = UDim2.new(0.5, way * TOWER.CrashSide, 1, 0),
				Rotation = way * TOWER.CrashTurn,
				BackgroundTransparency = 1,
			},
		})
	end
	return cells
end

local function buildLine(root: Frame, name: string, spot: { Up: number, Size: number }, color: Color3): TextLabel
	return label(root, "", spot.Size, color, {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -spot.Up),
		Size = UDim2.new(1, 0, 0, spot.Size),
	})
end

local function buildTip(root: Frame): (Frame, Frame, TextLabel)
	local spot = LINES.Tip
	local window = make("Frame", {
		Name = "Tip",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, -spot.Up),
		Size = UDim2.new(1, -2 * spot.Side, 0, spot.Height),
		BackgroundTransparency = 1,
		ClipsDescendants = true, -- tips slide out below and in from above
	}, root)
	local row = make("Frame", { Name = "Row", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, window)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, spot.Gap),
	}, row)
	local badge = make("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(spot.Badge, spot.Height - 6),
		BackgroundColor3 = GOLD,
	}, row)
	round(badge, 8)
	label(badge, "팁", spot.BadgeText, INK)
	local text = label(row, "", spot.Size, LIGHT, {
		Name = "Text",
		FontFace = BODY,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
	})
	return window, row, text
end

local function build(): Parts
	local back = screen("WT_CoverBack", Enum.ScreenInsets.None, ORDER)
	local front = screen("WT_Cover", Enum.ScreenInsets.DeviceSafeInsets, ORDER + 1)
	local sliders: { Slider } = {}
	local rise, lastDelay, fall = buildColumns(back, sliders)

	-- Drifting blocks and text come with the last column and go with the first: they never hang in the air.
	local blocks = make("Frame", { Name = "Drift", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 2 }, back)
	table.insert(sliders, slider(blocks, UDim2.new(), UDim2.fromScale(0, 1.3), rise, lastDelay, fall, 0))
	local text = make("Frame", { Name = "Text", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 }, front)
	table.insert(sliders, slider(text, UDim2.new(), UDim2.fromScale(0, 1.3), rise, lastDelay, fall, 0))

	local shield = make("Frame", {
		Name = "Shield",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
		ZIndex = 3,
	}, back)
	local field, fieldScale = design(blocks, "Field")
	local root, scale = design(text, "Root")
	buildTitle(root)
	local window, row, tip = buildTip(root)
	local made: Parts = {
		back = back,
		front = front,
		root = root,
		scale = scale,
		field = field,
		fieldScale = fieldScale,
		shield = shield,
		sliders = sliders,
		drift = buildDrift(field),
		cells = buildTower(root),
		label = buildLine(root, "Label", LINES.Label, GOLD),
		place = buildLine(root, "Place", LINES.Place, LIGHT),
		line = buildLine(root, "Line", LINES.Line, GOLD_PALE),
		window = window,
		row = row,
		tip = tip,
	}
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	back.Parent = playerGui
	front.Parent = playerGui
	return made
end

-- Running ------------------------------------------------------------------

local function halt(target: Instance)
	local tween = live[target]
	if tween then
		live[target] = nil
		tween:Cancel() -- leaves the target where it is
	end
end

-- Always a new tween: one that was cancelled half way does not move when it is played again.
local function play(target: Instance, info: TweenInfo, goal: Props)
	halt(target)
	local tween = TweenService:Create(target, info, goal)
	live[target] = tween
	tween:Play()
end

-- Players who asked Roblox for less motion get a cover that is simply there and simply gone.
local function calm(): boolean
	return GuiService.ReducedMotionEnabled
end

local function inputName(): string
	local input = UserInputService.PreferredInput
	return if input == Enum.PreferredInput.Touch
		then "touch"
		elseif input == Enum.PreferredInput.Gamepad then "gamepad"
		else "keyboard"
end

local function fit(p: Parts)
	local size = p.front.AbsoluteSize
	if size.X > 0 and size.Y > 0 then
		local scale = Look.scaleFor(size.X, size.Y)
		local whole = UDim2.fromScale(1 / scale, 1 / scale) -- scaled up again it still covers the parent
		p.scale.Scale, p.fieldScale.Scale = scale, scale
		p.root.Size, p.field.Size = whole, whole
	end
end

local function write(p: Parts, text: Text)
	p.label.Text = text.label or p.label.Text
	p.place.Text = text.place or p.place.Text
	p.line.Text = text.line or p.line.Text
end

local function setTip(p: Parts, index: number)
	tipIndex = index
	p.tip.Text = Tips.List[index].text
end

local function swapTip(p: Parts, index: number)
	if calm() then
		setTip(p, index)
		return
	end
	play(p.row, TIP_OUT, TIP_BELOW)
	task.wait(TIME.TipOut)
	setTip(p, index)
	halt(p.row)
	p.row.Position = UDim2.fromScale(0, -1.1)
	play(p.row, TIP_IN, TIP_HOME)
end

local function nextTip(): number
	return Tips.pick(inputName(), tipIndex, random:NextNumber())
end

local function turnTips(p: Parts)
	while true do
		task.wait(TIME.Tip)
		if not pinned then
			swapTip(p, nextTip())
		end
	end
end

local function clearCells(p: Parts)
	for _, cell in p.cells do
		halt(cell.frame)
		cell.frame.Rotation = 0
		cell.frame.BackgroundTransparency = 1
	end
end

-- The small tower: stacks up, stands, tumbles down.
local function runTower(p: Parts)
	while true do
		local still = calm()
		clearCells(p)
		for _, cell in p.cells do
			if still then
				cell.frame.Position = cell.home
				cell.frame.BackgroundTransparency = 0
			else
				cell.frame.Position = cell.above
				play(cell.frame, DROP, cell.drop)
			end
			task.wait(TOWER.Step)
		end
		task.wait(TOWER.Stand)
		if not still then
			for _, cell in p.cells do
				play(cell.frame, CRASH, cell.crash)
				task.wait(TOWER.CrashStep)
			end
			task.wait(TOWER.CrashTime)
		end
		task.wait(TOWER.Pause)
	end
end

-- The cover is down: stops everything in it.
local function rest(p: Parts)
	p.back.Enabled = false
	p.front.Enabled = false
	for _, thread in threads do
		task.cancel(thread)
	end
	table.clear(threads)
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearCells(p)
	for _, tween in live do
		tween:Cancel()
	end
	table.clear(live)
	pinned = false
end

local function wake(p: Parts)
	rest(p) -- the last cover may still be falling
	p.back.Enabled = true
	p.front.Enabled = true
	fit(p)
	p.row.Position = UDim2.new()
	setTip(p, nextTip())
	for _, one in p.drift do
		one.frame.Position, one.frame.Rotation = one.home, one.tilt
		if not calm() then
			play(one.frame, one.info, one.goal)
		end
	end
	table.insert(threads, task.spawn(turnTips, p))
	table.insert(threads, task.spawn(runTower, p))
	table.insert(connections, p.front:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		fit(p)
	end))
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
		local tip = tipIndex and Tips.List[tipIndex]
		if tip and not pinned and not Tips.fits(tip, inputName()) then
			setTip(p, nextTip()) -- names a button this player does not have
		end
	end))
end

local function arm(limit: number?)
	armed += 1
	local mine = armed
	task.delay((limit or TIME.Limit) + Cover.extra(), function()
		if armed == mine then
			Cover.hide()
		end
	end)
end

-- Public -------------------------------------------------------------------

-- Raises the cover. If it is up already, only the text and the limit change.
function Cover.show(info: Info)
	local p = parts or build()
	parts = p
	arm(info.limit)
	if up then
		write(p, info)
		return
	end
	up = true
	upSince = os.clock()
	turn += 1
	write(p, { label = info.label or "이동 중", place = info.place or "", line = info.line or "" })
	wake(p)
	p.shield.Visible = info.instant == true
	local snap = info.instant or calm()
	for _, one in p.sliders do
		if snap then
			one.frame.Position = one.up
		else
			play(one.frame, one.rise, { Position = one.up }) -- a cover that was still falling turns around
		end
	end
end

-- New text on a cover that is up. Fields left out stay.
function Cover.change(text: Text)
	if parts and up then
		write(parts, text)
	end
end

function Cover.hide()
	local p = parts
	if not p or not up then
		return
	end
	up = false
	p.shield.Visible = false
	if calm() then
		rest(p)
		for _, one in p.sliders do
			one.frame.Position = one.down
		end
		return
	end
	for _, one in p.sliders do
		play(one.frame, one.fall, { Position = one.down })
	end
	local mine = turn
	task.delay(TIME.Fall + 0.05, function()
		if not up and turn == mine then
			rest(p)
		end
	end)
end

-- True from show until hide; false while the columns fall.
function Cover.visible(): boolean
	return up
end

-- Seconds since the cover came up, 0 while there is none.
function Cover.shownFor(): number
	return if up then os.clock() - upSince else 0
end

-- Extra seconds every cover stays, for looking at it: attribute DebugHold of this folder, Studio only.
function Cover.extra(): number
	local hold = script.Parent and script.Parent:GetAttribute("DebugHold")
	return if RunService:IsStudio() and type(hold) == "number" and hold > 0 then hold else 0
end

-- Behind Players.LocalPlayer.WT_CoverDebug, Studio only.
-- show(info?) stays up until hide. tip(n) shows tip n and keeps it; next goes on.
function Cover.debug(op: string, value: any): any
	if op == "show" then
		local info: any = if type(value) == "table" then value else {}
		Cover.show({
			label = info.label,
			place = info.place or "탑 앞 광장",
			line = info.line or "어서 와요! 오늘은 몇 층까지 갈까요?",
			instant = info.instant,
			limit = info.limit or DEBUG_LIMIT,
		})
	elseif op == "hide" then
		Cover.hide()
	elseif op == "tip" or op == "next" then
		local index = if op == "tip" then tonumber(value) else nextTip()
		if not parts or not up or not index or not Tips.List[index] then
			return { ok = false, error = "no cover or no such tip" }
		end
		pinned = op == "tip"
		swapTip(parts, index)
	elseif op ~= "state" then
		return { ok = false, error = "unknown op" }
	end
	local p = parts
	local running = #threads + #connections
	for _ in live do
		running += 1
	end
	return {
		ok = true,
		visible = up,
		shownFor = Cover.shownFor(),
		extra = Cover.extra(),
		input = inputName(),
		tip = tipIndex or 0,
		tips = #Tips.List,
		running = running, -- threads, connections and tweens: 0 when the cover is down
		label = if p then p.label.Text else "",
		place = if p then p.place.Text else "",
		line = if p then p.line.Text else "",
		tipText = if p then p.tip.Text else "",
		scale = if p then p.scale.Scale else 0,
		tipWidth = if p then p.tip.AbsoluteSize.X else 0,
		tipRoom = if p then p.window.AbsoluteSize.X - (LINES.Tip.Badge + LINES.Tip.Gap) * p.scale.Scale else 0,
	}
end

return Cover
