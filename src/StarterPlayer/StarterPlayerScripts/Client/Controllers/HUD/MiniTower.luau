--!strict
-- Small tower at the right edge: one cell per floor, my floor outlined, dots for the others.
-- Collapsed floors turn grey and narrow from the bottom, the warned floor blinks with a "!".

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local COLOR = Tokens.Color
local LAYOUT = Config.Ui.Tower
local FLOORS = Config.Tower.Floors
local PADDING = 2

type Cell = { root: Frame, stroke: UIStroke, warn: TextLabel, dots: { Frame } }

local env: UiKit.Env
local root: Frame
local summit: UIStroke
local cells: { Cell } = {}
local counts: { number } = table.create(FLOORS, 0)
local nextCount = 0

local MiniTower = {}

local function makeCell(parent: Instance, index: number): Cell
	local height = 1 / FLOORS
	local cell = UiKit.make("Frame", {
		Name = `Floor{index}`,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 1 - index * height),
		Size = UDim2.new(1, 0, height, -1),
		BackgroundColor3 = Tokens.Floors[(index - 1) % #Tokens.Floors + 1],
	}, parent)
	UiKit.round(cell, 3)
	local stroke = UiKit.outline(cell, COLOR.Light)
	stroke.Enabled = false
	local dots = {}
	for i = 1, LAYOUT.DotsPerFloor do
		local dot = UiKit.make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(i / (LAYOUT.DotsPerFloor + 1), 0.5),
			Size = UDim2.fromOffset(3, 3),
			BackgroundColor3 = COLOR.Ink,
			Visible = false,
		}, cell)
		UiKit.round(dot, 2)
		dots[i] = dot
	end
	local warn = UiKit.label(cell, "!", 14, { TextColor3 = COLOR.Light, Visible = false, ZIndex = 2 })
	return { root = cell, stroke = stroke, warn = warn, dots = dots }
end

function MiniTower.create(newEnv: UiKit.Env): Frame
	env = newEnv
	root = UiKit.hudPanel(env.hud, 5, {
		Name = "MiniTower",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -LAYOUT.Margin, LAYOUT.Top, 0),
		Size = UDim2.new(0, LAYOUT.Width, LAYOUT.Height, 0),
		Visible = false,
	})
	-- The summit is a thin gold cap above the eight cells.
	local cap = UiKit.make("Frame", {
		Name = "Summit",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, PADDING),
		Size = UDim2.fromOffset(10, 5),
		BackgroundColor3 = COLOR.Gold,
	}, root)
	UiKit.round(cap, 2)
	summit = UiKit.outline(cap, COLOR.Light)
	summit.Enabled = false
	local stack = UiKit.group(root, {
		Position = UDim2.fromOffset(PADDING, 9),
		Size = UDim2.new(1, -2 * PADDING, 1, -9 - PADDING),
	})
	for index = 1, FLOORS do
		cells[index] = makeCell(stack, index)
	end
	return root
end

-- Every half second: how many others are on each floor. Attribute reads only.
local function countOthers()
	for index = 1, FLOORS do
		counts[index] = 0
	end
	for _, other in Players:GetPlayers() do
		if other ~= env.subject and other:GetAttribute("WT_InTower") == true then
			local current = other:GetAttribute("WT_Current")
			if type(current) == "number" and counts[current] then
				counts[current] += 1
			end
		end
	end
	for index, cell in cells do
		for i, dot in cell.dots do
			dot.Visible = i <= counts[index]
		end
	end
end

function MiniTower.update()
	local active = env.round:GetAttribute("Phase") == "Active"
	root.Visible = active
	if not active then
		return
	end
	local now = os.clock()
	local collapsed = env.round:GetAttribute("Collapsed") or 0
	local warned = env.round:GetAttribute("WarnFloor") or 0
	local mine = env.subject:GetAttribute("WT_Current") or 1
	local lit = now * LAYOUT.BlinkRate % 1 < 0.5
	for index, cell in cells do
		local gone = index <= collapsed
		local warn = index == warned
		cell.root.BackgroundColor3 = if gone
			then COLOR.Gone
			elseif warn and lit then COLOR.Red
			else Tokens.Floors[(index - 1) % #Tokens.Floors + 1]
		cell.root.Size = UDim2.new(if gone then 0.6 else 1, 0, 1 / FLOORS, -1)
		cell.root.BackgroundTransparency = if gone then 0.4 else 0
		cell.warn.Visible = warn
		cell.stroke.Enabled = index == mine
		cell.root.ZIndex = if index == mine then 2 else 1
	end
	summit.Enabled = mine > FLOORS
	if now >= nextCount then
		nextCount = now + LAYOUT.DotInterval
		countOthers()
	end
end

return MiniTower
