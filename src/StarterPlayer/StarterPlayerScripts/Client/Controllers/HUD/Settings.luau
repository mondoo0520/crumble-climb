--!strict
-- Settings window. Profile applies each change at once and sends it to the server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Windows = require(script.Parent.Windows)

local LIMITS = Config.Ui.Settings
local SLIDER_WIDTH = 196

local refresh: () -> ()

local function percent(value: number): string
	return string.format("%d%%", math.round(value * 100))
end

local Settings = {
	title = "설정",
	share = Vector2.new(0.33, 0.4),
	min = Vector2.new(340, 250),
}

function Settings.build(ctx: Windows.Context)
	local kit, profile = ctx.kit, ctx.profile
	local values = profile.get().settings
	kit.stack(ctx.body, "column", 0, { VerticalFlex = Enum.UIFlexAlignment.SpaceEvenly })

	local function slider(order: number, key: string, icon: string, text: string, min: number, max: number, step: number, format: (number) -> string)
		local row = kit.row(ctx.body, { text = text, icon = icon, order = order, rightWidth = SLIDER_WIDTH })
		local control = kit.slider(row.right, {
			min = min,
			max = max,
			step = step,
			value = (values :: any)[key],
			format = format,
			onChange = function(value)
				profile.set(key, value)
			end,
		})
		return row, control
	end

	local range = LIMITS.Sensitivity
	local mouseRow, mouse = slider(1, "sensitivity", "mouse", "마우스 감도", range.Min, range.Max, range.Step, function(value)
		return string.format("%.1f", value)
	end)
	local _, sound = slider(2, "sound", "sound", "효과음", 0, 1, LIMITS.VolumeStep, percent)
	local _, music = slider(3, "music", "music", "음악", 0, 1, LIMITS.VolumeStep, percent)

	local effects = kit.row(ctx.body, { text = "남의 효과 줄이기", icon = "sparkle", order = 4, rightWidth = 78 })
	local reduce = kit.toggle(effects.right, {
		value = values.reduceFx,
		onChange = function(on)
			profile.set("reduceFx", on)
		end,
	})

	refresh = function()
		local now = profile.get().settings
		mouse.set(now.sensitivity)
		sound.set(now.sound)
		music.set(now.music)
		reduce.set(now.reduceFx)
		-- The engine lets scripts change mouse sensitivity only.
		mouseRow.root.Visible = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	end
	profile.Changed:Connect(function(change)
		if change == "sync" and ctx.isOpen() then
			refresh()
		end
	end)
end

function Settings.onOpen()
	refresh()
end

return Settings
