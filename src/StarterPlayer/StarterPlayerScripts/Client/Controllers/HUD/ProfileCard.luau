--!strict
-- Profile card: name, title, level with the way to the next one, four totals. Shows only, changes nothing.

local Players = game:GetService("Players")

local Windows = require(script.Parent.Windows)

local STAT_HEIGHT = 58 -- TODO(Config.Ui)
local STATS = {
	{ key = "rounds", text = "판" },
	{ key = "floors", text = "통과한 층" },
	{ key = "finishes", text = "완등" },
	{ key = "wins", text = "1등" },
}

type View = { name: string, title: string, level: string, xp: string, ratio: number, stats: { [string]: number } }
type Api = { open: () -> (), close: () -> (), state: () -> any }

local api: Api? = nil

local ProfileCard = {
	title = "내 정보",
	share = Vector2.new(0.33, 0.4),
	min = Vector2.new(340, 250),
}

function ProfileCard.build(ctx: Windows.Context)
	local kit, profile, tokens = ctx.kit, ctx.profile, ctx.tokens
	local color = tokens.Color
	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	kit.stack(ctx.body, "column", 0, { VerticalFlex = Enum.UIFlexAlignment.SpaceEvenly })

	local head = kit.group(ctx.body, { Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 1 })
	local name = kit.label(head, "", tokens.Text.Title, { Size = UDim2.new(1, 0, 0, 26), TextXAlignment = left, TextTruncate = Enum.TextTruncate.AtEnd })
	local ribbon = kit.group(head, { Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 27) })
	ctx.icons.draw("title", ribbon, 16).Position = UDim2.new(0, 0, 0.5, -8)
	local title = kit.label(ribbon, "", tokens.Text.Body, { Size = UDim2.new(1, -22, 1, 0), Position = UDim2.fromOffset(22, 0), TextXAlignment = left })

	local progress = kit.group(ctx.body, { Size = UDim2.new(1, 0, 0, 38), LayoutOrder = 2 })
	local level = kit.label(progress, "", tokens.Text.Strong, { Size = UDim2.new(0.5, 0, 0, 22), TextXAlignment = left })
	local xp = kit.label(progress, "", tokens.Text.Small, {
		FontFace = tokens.Font.Body,
		Size = UDim2.new(0.5, 0, 0, 22),
		Position = UDim2.fromScale(0.5, 0),
		TextXAlignment = right,
		TextColor3 = color.Soft,
	})
	local bar = kit.progress(progress, { props = { Position = UDim2.fromOffset(0, 25) } })

	local totals = kit.group(ctx.body, { Size = UDim2.new(1, 0, 0, STAT_HEIGHT), LayoutOrder = 3 })
	local gap = tokens.Space.Medium
	kit.stack(totals, "row", gap)
	local numbers: { [string]: TextLabel } = {}
	for i, stat in STATS do
		local cell = kit.panel(totals, { LayoutOrder = i, Size = UDim2.new(1 / #STATS, -gap * (#STATS - 1) / #STATS, 1, 0) })
		numbers[stat.key] = kit.label(cell, "0", tokens.Text.Strong, { Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 8) })
		kit.label(cell, stat.text, tokens.Text.Small, {
			FontFace = tokens.Font.Body,
			Size = UDim2.new(1, 0, 0, 16),
			Position = UDim2.fromOffset(0, 33),
			TextColor3 = color.Soft,
		})
	end

	local function view(): View
		local player = Players.LocalPlayer
		local snapshot = profile.get()
		local now, gathered, needed = profile.level()
		local wearing = "칭호 없음"
		local levels = profile.defs("Levels")
		for _, row in if levels then levels.Titles or {} else {} do
			if row.id == snapshot.title then
				wearing = row.name
			end
		end
		local stats = {}
		for _, stat in STATS do
			stats[stat.key] = tonumber(snapshot.stats[stat.key]) or 0
		end
		-- The server sends 0 for the needed xp at the level cap; before the first sync there is no level yet.
		local capped = needed <= 0 and profile.isSynced()
		return {
			name = if player then player.DisplayName else "나",
			title = wearing,
			level = `레벨 {now}`,
			xp = if capped then "최고 레벨" elseif needed > 0 then `{kit.number(gathered)} / {kit.number(needed)}` else "불러오는 중",
			ratio = if capped then 1 elseif needed > 0 then gathered / needed else 0,
			stats = stats,
		}
	end

	local function refresh()
		local now = view()
		name.Text = now.name
		title.Text = now.title
		title.TextColor3 = if profile.get().title == "" then color.Soft else color.Text
		level.Text = now.level
		xp.Text = now.xp
		bar.set(now.ratio)
		for key, label in numbers do
			label.Text = kit.shortNumber(now.stats[key])
		end
	end

	local live: { Disconnect: (any) -> () }? = nil
	local function stop()
		if live then
			live:Disconnect()
			live = nil
		end
	end
	api = {
		open = function()
			stop()
			live = profile.Changed:Connect(function(change)
				if change == "sync" or change == "level" then
					refresh()
				end
			end)
			refresh()
		end,
		close = stop,
		state = function()
			local now: any = view()
			now.ok = ctx.isOpen()
			return now
		end,
	}
end

function ProfileCard.onOpen()
	if api then
		api.open()
	end
end

function ProfileCard.onClose()
	if api then
		api.close()
	end
end

function ProfileCard.debug(op: string): any
	if op ~= "profileState" then
		return { ok = false, error = "unknown op" }
	end
	return if api then api.state() else { ok = false, error = "profile card was not opened yet" }
end

return ProfileCard
