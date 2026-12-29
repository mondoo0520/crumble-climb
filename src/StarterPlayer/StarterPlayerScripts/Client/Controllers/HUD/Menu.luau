--!strict
-- Shop, attendance, profile and settings buttons at the bottom center. Gone while climbing and while a window is open.
-- A button exists only when its window module exists.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Profile = require(HUD.Parent.Profile)
local Invite = require(HUD.Invite)
local UiKit = require(HUD.UiKit)
local Windows = require(HUD.Windows)

local LAYOUT = Config.Ui.Menu
local ITEMS = {
	{ window = "Shop", icon = "shop", text = "상점" },
	{ window = "Attendance", icon = "calendar", text = "출석" },
	{ window = "ProfileCard", icon = "person", text = "내 정보" },
	{ window = "Settings", icon = "gear", text = "설정" },
}

local env: UiKit.Env
local root: Frame
local attendance: UiKit.IconButton? = nil

local Menu = {}

function Menu.create(newEnv: UiKit.Env): Frame
	env = newEnv
	local count = 0
	root = UiKit.group(env.core, { Name = "Menu", AnchorPoint = Vector2.new(0.5, 1), Visible = false })
	UiKit.stack(root, "row", LAYOUT.Gap)
	for i, item in ITEMS do
		if Windows.has(item.window) then
			count += 1
			local button = UiKit.iconButton(root, {
				icon = item.icon,
				text = item.text,
				size = LAYOUT.Size,
				onClick = function()
					Windows.open(item.window)
				end,
			})
			button.root.LayoutOrder = i
			button.root.Name = item.window
			if item.window == "Attendance" then
				attendance = button
			end
		end
	end
	local function resize()
		root.Size = UDim2.fromOffset(count * LAYOUT.Size + math.max(0, count - 1) * LAYOUT.Gap, LAYOUT.Size)
	end
	resize()
	Invite.whenAvailable(function()
		local button = UiKit.iconButton(root, { icon = "invite", text = "초대", size = LAYOUT.Size, onClick = Invite.prompt })
		button.root.LayoutOrder = #ITEMS + 1
		button.root.Name = "Invite"
		count += 1
		resize()
	end)
	root.Position = UDim2.new(0.5, 0, 1, -Config.Ui.Margin)
	return root
end

function Menu.update()
	root.Visible = not env.climbing() and Windows.current() == nil
	if attendance then
		attendance.setDot(Profile.canClaim())
	end
end

return Menu
