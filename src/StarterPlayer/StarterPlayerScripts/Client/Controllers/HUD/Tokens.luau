--!strict
-- Look of the whole UI: colors, fonts, sizes in design pixels, motion. Numbers for layout are in Config.Ui.

local Tokens = {}

-- Builder Sans for Latin and digits. No built-in Roblox font family is made for Korean: Hangul always
-- comes from the engine's fallback font, so the choice only decides digits, Latin and weight.
local FAMILY = "rbxasset://fonts/families/BuilderSans.json"
Tokens.Font = {
	Body = Font.new(FAMILY, Enum.FontWeight.SemiBold),
	Strong = Font.new(FAMILY, Enum.FontWeight.ExtraBold),
}

Tokens.Color = {
	Ink = Color3.fromRGB(43, 34, 58), -- HUD panels
	Cream = Color3.fromRGB(255, 248, 236), -- windows
	Card = Color3.fromRGB(255, 255, 255),
	Sand = Color3.fromRGB(243, 232, 214), -- quiet buttons, idle tabs
	Line = Color3.fromRGB(234, 223, 206),
	Text = Color3.fromRGB(64, 48, 76),
	Soft = Color3.fromRGB(116, 100, 126), -- secondary text on light
	Light = Color3.fromRGB(255, 255, 255), -- text on dark
	Accent = Color3.fromRGB(226, 104, 28), -- main buttons; same family as the dash button
	Mint = Color3.fromRGB(47, 158, 120), -- on, owned, progress
	MintLight = Color3.fromRGB(141, 240, 180), -- the same on dark
	MintPale = Color3.fromRGB(223, 243, 234),
	Gold = Color3.fromRGB(255, 200, 70),
	GoldDark = Color3.fromRGB(217, 143, 28),
	GoldPale = Color3.fromRGB(255, 233, 201), -- own row
	Red = Color3.fromRGB(224, 80, 76),
	RedLight = Color3.fromRGB(255, 143, 134), -- the same on dark
	Sky = Color3.fromRGB(94, 170, 240),
	SkyLight = Color3.fromRGB(150, 210, 255),
	Cooling = Color3.fromRGB(96, 112, 150), -- charge not ready
	Gone = Color3.fromRGB(141, 135, 152), -- collapsed floor
}

-- Mini tower cells from floor 1 up. No red: red means danger.
Tokens.Floors = {
	Color3.fromRGB(150, 214, 122),
	Color3.fromRGB(110, 206, 146),
	Color3.fromRGB(95, 203, 180),
	Color3.fromRGB(88, 188, 208),
	Color3.fromRGB(94, 158, 240),
	Color3.fromRGB(138, 134, 238),
	Color3.fromRGB(183, 123, 224),
	Color3.fromRGB(228, 123, 176),
}

Tokens.Text = { Tiny = 10, Small = 12, Body = 14, Strong = 17, Title = 20, Clock = 24, Hero = 30 }
Tokens.Radius = { Small = 8, Medium = 12, Large = 18 }
Tokens.Space = { Small = 4, Medium = 8, Large = 14 }
Tokens.Stroke = 2
Tokens.Touch = 48 -- smallest side of anything to press
Tokens.HudFade = 0.16 -- transparency of HUD panels

Tokens.Motion = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad),
	Move = TweenInfo.new(0.22, Enum.EasingStyle.Quad),
	Pop = TweenInfo.new(0.25, Enum.EasingStyle.Back),
}

return Tokens
