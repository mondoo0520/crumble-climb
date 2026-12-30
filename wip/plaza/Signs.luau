--!strict
-- What is drawn on a zone sign: an icon and a word. Pure numbers; Builder turns them into frames.
-- The shapes are those of Client.Controllers.HUD.Icons, so that the sign and the menu button look alike.

-- Center, size and corner radius as shares of the icon. hole: color of the board. ring: only an outline, this thick.
export type Shape = { x: number, y: number, w: number, h: number, round: number?, turn: number?, hole: boolean?, ring: number? }
export type Plan = {
	letters: number,
	half: number, -- half the width of the board, without its round ends
	height: number, -- of the board
	textHalf: number, -- half the width of icon and word together
	iconAt: number, -- middle of the icon, from the left edge
	iconSize: number,
	wordAt: number, -- left edge of the word
	pixelsPerStud: number,
}

local Signs = {
	Text = 100, -- biggest text size the engine draws
	Glyph = 0.62, -- height of a Hangul letter as a share of the text size (measured on a sign)
}

local function shape(x: number, y: number, w: number, h: number, round: number?, turn: number?): Shape
	return { x = x, y = y, w = w, h = h, round = round, turn = turn }
end
local function hole(x: number, y: number, w: number, h: number, round: number?, turn: number?): Shape
	return { x = x, y = y, w = w, h = h, round = round, turn = turn, hole = true }
end

Signs.Icons = {
	bell = {
		shape(0.5, 0.12, 0.18, 0.18, 0.5),
		shape(0.5, 0.44, 0.62, 0.62, 0.45),
		shape(0.5, 0.62, 0.62, 0.3),
		shape(0.5, 0.76, 0.92, 0.14, 0.5),
		shape(0.5, 0.91, 0.24, 0.16, 0.5),
	},
	shop = {
		{ x = 0.5, y = 0.32, w = 0.36, h = 0.4, round = 0.5, ring = 0.09 },
		shape(0.5, 0.64, 0.84, 0.64, 0.2),
		hole(0.5, 0.66, 0.3, 0.3, 0.2, 45),
	},
	sparkle = {
		shape(0.42, 0.55, 0.2, 0.86, 0.5),
		shape(0.42, 0.55, 0.86, 0.2, 0.5),
		shape(0.42, 0.55, 0.34, 0.34, 0.2, 45),
		shape(0.86, 0.16, 0.24, 0.24, 0.2, 45),
	},
	title = {
		shape(0.34, 0.76, 0.2, 0.46, 0.2, 18),
		shape(0.66, 0.76, 0.2, 0.46, 0.2, -18),
		shape(0.5, 0.36, 0.68, 0.68, 0.5),
		hole(0.5, 0.36, 0.36, 0.36, 0.5),
	},
	calendar = {
		shape(0.5, 0.55, 0.88, 0.82, 0.2),
		hole(0.5, 0.65, 0.7, 0.48, 0.15),
		shape(0.28, 0.14, 0.12, 0.24, 0.5),
		shape(0.72, 0.14, 0.12, 0.24, 0.5),
		shape(0.4, 0.68, 0.24, 0.1, 0.5, 45),
		shape(0.57, 0.63, 0.38, 0.1, 0.5, -45),
	},
	jump = { -- two arrow heads
		shape(0.35, 0.34, 0.5, 0.17, 0.5, -45),
		shape(0.65, 0.34, 0.5, 0.17, 0.5, 45),
		shape(0.35, 0.7, 0.5, 0.17, 0.5, -45),
		shape(0.65, 0.7, 0.5, 0.17, 0.5, 45),
	},
} :: { [string]: { Shape } }

-- Sizes in studs of a board whose letters are this high.
function Signs.plan(word: string, glyph: number): Plan
	local _, letters = string.gsub(word, "[^\128-\191]", "") -- bytes that start a letter
	local icon, gap, edge = 1.2 * glyph, 0.45 * glyph, 0.1 * glyph
	local wide = letters * glyph -- a Hangul letter is about as wide as high
	local half = (icon + gap + wide) / 2 + edge
	return {
		letters = letters,
		half = half,
		height = 1.55 * glyph,
		textHalf = half - edge,
		iconAt = edge + icon / 2,
		iconSize = icon,
		wordAt = edge + icon + gap,
		pixelsPerStud = Signs.Text * Signs.Glyph / glyph,
	}
end

-- Instances of one drawn side: the gui, its back, the word, the icon and its shapes.
function Signs.count(icon: string): number
	local count = 4
	for _, row in Signs.Icons[icon] do
		count += 1 + (if row.round then 1 else 0) + (if row.ring then 1 else 0)
	end
	return count
end

return Signs
