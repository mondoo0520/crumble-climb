--!strict
-- Icons drawn from frames, corners and strokes. No image assets.
-- Icons.draw(name, parent, size, color?) returns a square holder; the caller sets its position.

local Tokens = require(script.Parent.Tokens)

local COLOR = Tokens.Color
local WHITE = COLOR.Light

type Draw = (holder: Frame, size: number, color: Color3) -> ()

local Icons = {}

-- Center, size and corner radius as shares of the icon.
local function shape(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, round: number?, turn: number?): Frame
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Rotation = turn or 0
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(round, 0)
		corner.Parent = f
	end
	f.Parent = parent
	return f
end

local function ring(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, thickness: number, round: number): Frame
	local f = shape(parent, x, y, w, h, color, round)
	f.BackgroundTransparency = 1
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = f
	return f
end

-- Two bars that meet in a point. turn 0 points up, 90 right, 180 down.
local function chevron(parent: Instance, x: number, y: number, size: number, color: Color3, turn: number)
	local holder = shape(parent, x, y, size, size, color, nil, turn)
	holder.BackgroundTransparency = 1
	shape(holder, 0.29, 0.5, 0.7, 0.24, color, 0.5, -45)
	shape(holder, 0.71, 0.5, 0.7, 0.24, color, 0.5, 45)
end

local DRAW: { [string]: Draw } = {
	coin = function(holder, size)
		shape(holder, 0.5, 0.5, 1, 1, COLOR.GoldDark, 0.5)
		shape(holder, 0.5, 0.5, 0.8, 0.8, COLOR.Gold, 0.5)
		shape(holder, 0.5, 0.5, 0.18, 0.42, COLOR.GoldDark, 0.5)
	end,
	shop = function(holder, size, color)
		ring(holder, 0.5, 0.32, 0.36, 0.4, color, size * 0.09, 0.5)
		shape(holder, 0.5, 0.64, 0.84, 0.64, color, 0.2)
		shape(holder, 0.5, 0.66, 0.3, 0.3, WHITE, 0.2, 45) -- price tag
	end,
	calendar = function(holder, _size, color)
		shape(holder, 0.5, 0.55, 0.88, 0.82, color, 0.2)
		shape(holder, 0.5, 0.65, 0.7, 0.48, WHITE, 0.15)
		shape(holder, 0.28, 0.14, 0.12, 0.24, color, 0.5)
		shape(holder, 0.72, 0.14, 0.12, 0.24, color, 0.5)
		shape(holder, 0.4, 0.68, 0.24, 0.1, color, 0.5, 45)
		shape(holder, 0.57, 0.63, 0.38, 0.1, color, 0.5, -45)
	end,
	gear = function(holder, _size, color)
		for turn = 0, 135, 45 do
			shape(holder, 0.5, 0.5, 0.22, 1, color, 0.25, turn)
		end
		shape(holder, 0.5, 0.5, 0.74, 0.74, color, 0.5)
		shape(holder, 0.5, 0.5, 0.32, 0.32, WHITE, 0.5)
	end,
	close = function(holder, _size, color)
		shape(holder, 0.5, 0.5, 1, 0.24, color, 0.5, 45)
		shape(holder, 0.5, 0.5, 1, 0.24, color, 0.5, -45)
	end,
	check = function(holder, _size, color)
		shape(holder, 0.27, 0.62, 0.46, 0.2, color, 0.5, 45)
		shape(holder, 0.62, 0.5, 0.84, 0.2, color, 0.5, -45)
	end,
	lock = function(holder, size, color)
		ring(holder, 0.5, 0.34, 0.4, 0.46, color, size * 0.11, 0.5)
		shape(holder, 0.5, 0.68, 0.76, 0.56, color, 0.2)
		shape(holder, 0.5, 0.68, 0.13, 0.26, WHITE, 0.5)
	end,
	pointer = function(holder, _size, color) -- up; the caller turns it
		shape(holder, 0.5, 0.58, 0.22, 0.8, color, 0.5)
		chevron(holder, 0.5, 0.36, 0.9, color, 0)
	end,
	jump = function(holder, _size, color)
		chevron(holder, 0.5, 0.34, 0.72, color, 0)
		chevron(holder, 0.5, 0.7, 0.72, color, 0)
	end,
	dash = function(holder, _size, color)
		chevron(holder, 0.72, 0.5, 0.72, color, 90)
		shape(holder, 0.32, 0.26, 0.4, 0.13, color, 0.5)
		shape(holder, 0.26, 0.5, 0.5, 0.13, color, 0.5)
		shape(holder, 0.32, 0.74, 0.4, 0.13, color, 0.5)
	end,
	wall = function(holder, _size, color)
		shape(holder, 0.14, 0.5, 0.2, 1, color, 0.3)
		shape(holder, 0.6, 0.5, 0.66, 0.17, color, 0.5, -45)
		chevron(holder, 0.8, 0.3, 0.46, color, 45)
	end,
	trail = function(holder, _size, color)
		shape(holder, 0.72, 0.3, 0.48, 0.48, color, 0.5)
		shape(holder, 0.42, 0.6, 0.32, 0.32, color, 0.5).BackgroundTransparency = 0.25
		shape(holder, 0.18, 0.82, 0.2, 0.2, color, 0.5).BackgroundTransparency = 0.45
	end,
	land = function(holder, size, color)
		chevron(holder, 0.5, 0.36, 0.66, color, 180)
		ring(holder, 0.5, 0.8, 0.84, 0.22, color, size * 0.08, 0.5)
	end,
	bell = function(holder, _size, color)
		shape(holder, 0.5, 0.12, 0.18, 0.18, color, 0.5)
		shape(holder, 0.5, 0.44, 0.62, 0.62, color, 0.45)
		shape(holder, 0.5, 0.62, 0.62, 0.3, color)
		shape(holder, 0.5, 0.76, 0.92, 0.14, color, 0.5)
		shape(holder, 0.5, 0.91, 0.24, 0.16, color, 0.5)
	end,
	title = function(holder, _size, color) -- ribbon with a medal
		shape(holder, 0.34, 0.76, 0.2, 0.46, color, 0.2, 18)
		shape(holder, 0.66, 0.76, 0.2, 0.46, color, 0.2, -18)
		shape(holder, 0.5, 0.36, 0.68, 0.68, color, 0.5)
		shape(holder, 0.5, 0.36, 0.36, 0.36, WHITE, 0.5)
	end,
	person = function(holder, _size, color)
		shape(holder, 0.5, 0.26, 0.46, 0.46, color, 0.5)
		shape(holder, 0.5, 0.78, 0.84, 0.42, color, 0.45)
	end,
	invite = function(holder, _size, color) -- person with a plus
		shape(holder, 0.38, 0.28, 0.42, 0.42, color, 0.5)
		shape(holder, 0.38, 0.78, 0.74, 0.4, color, 0.45)
		shape(holder, 0.84, 0.32, 0.36, 0.12, color, 0.5)
		shape(holder, 0.84, 0.32, 0.12, 0.36, color, 0.5)
	end,
	mouse = function(holder, _size, color)
		shape(holder, 0.5, 0.5, 0.66, 1, color, 0.5)
		shape(holder, 0.5, 0.3, 0.1, 0.24, WHITE, 0.5)
	end,
	sound = function(holder, _size, color)
		shape(holder, 0.18, 0.5, 0.3, 0.36, color, 0.2)
		shape(holder, 0.36, 0.5, 0.42, 0.42, color, 0.12, 45)
		shape(holder, 0.72, 0.5, 0.11, 0.36, color, 0.5)
		shape(holder, 0.92, 0.5, 0.11, 0.7, color, 0.5)
	end,
	music = function(holder, _size, color)
		shape(holder, 0.24, 0.8, 0.36, 0.3, color, 0.5)
		shape(holder, 0.76, 0.72, 0.36, 0.3, color, 0.5)
		shape(holder, 0.37, 0.48, 0.11, 0.7, color)
		shape(holder, 0.89, 0.4, 0.11, 0.7, color)
		shape(holder, 0.63, 0.13, 0.62, 0.18, color, 0.2, -8)
	end,
	sparkle = function(holder, _size, color)
		shape(holder, 0.42, 0.55, 0.2, 0.86, color, 0.5)
		shape(holder, 0.42, 0.55, 0.86, 0.2, color, 0.5)
		shape(holder, 0.42, 0.55, 0.34, 0.34, color, 0.2, 45)
		shape(holder, 0.86, 0.16, 0.24, 0.24, color, 0.2, 45)
	end,
}

function Icons.has(name: string): boolean
	return DRAW[name] ~= nil
end

function Icons.draw(name: string, parent: Instance, size: number, color: Color3?): Frame
	local holder = Instance.new("Frame")
	holder.Name = "Icon"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(size, size)
	local draw = DRAW[name]
	if draw then
		draw(holder, size, color or COLOR.Accent)
	else
		warn(`[Icons] unknown icon {name}`)
	end
	holder.Parent = parent
	return holder
end

return Icons
