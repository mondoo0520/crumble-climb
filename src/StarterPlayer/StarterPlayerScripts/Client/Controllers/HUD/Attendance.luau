--!strict
-- Attendance window: the seven stamps of the card and one button. The server decides whether a stamp is due.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Toasts = require(HUD.Toasts)
local UiKit = require(HUD.UiKit)
local Windows = require(HUD.Windows)

-- TODO(Config.Ui): move these to Config.Ui.Attendance
local GAP = 6
local STAMP_HEIGHT = 124 -- at most; less when the window is low
local BUTTON_WIDTH = 250
local VIP_HEIGHT = 20
local ANSWER_TIME = 4 -- seconds to wait for AttendanceResult
local VIP_FACTOR = Config.Shop.VipStampBonus -- display only, the server pays
local STAMP_IN = TweenInfo.new(0.3, Enum.EasingStyle.Back)

local REASONS: { [string]: string } = {
	already = "오늘 도장은 이미 받았어요",
	notReady = "기록을 불러오는 중이에요",
}

type Stamp = { root: Frame, stroke: UIStroke, day: TextLabel, mark: Frame, pop: UIScale, price: UiKit.Price }
type Api = { open: () -> (), close: () -> (), debug: (op: string) -> any }

local api: Api? = nil

local Attendance = {
	title = "출석 도장",
	share = Vector2.new(0.5, 0.55),
	min = Vector2.new(560, 270),
}

local function clock(seconds: number): string
	local left = math.ceil(seconds)
	return string.format("%d:%02d:%02d", left // 3600, left // 60 % 60, left % 60)
end

function Attendance.build(ctx: Windows.Context)
	local kit, profile, tokens = ctx.kit, ctx.profile, ctx.tokens
	local color = tokens.Color
	local defs = profile.defs("Attendance") or { Rewards = {}, MaxFactor = 1, FullLevel = 2 }
	local rewards = defs.Rewards :: { number }
	local hasVip = profile.product("Vip") ~= nil
	local bottom = tokens.Touch + tokens.Space.Medium + (if hasVip then VIP_HEIGHT else 0)

	local area = kit.group(ctx.body, { Size = UDim2.new(1, 0, 1, -bottom) })
	local row = kit.group(area, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -4, 1, -4) })
	kit.make("UISizeConstraint", { MaxSize = Vector2.new(math.huge, STAMP_HEIGHT) }, row)
	kit.stack(row, "row", GAP)

	local stamps: { Stamp } = {}
	for i in rewards do
		local count = #rewards
		local root = kit.panel(row, { Name = "Day" .. i, LayoutOrder = i, Size = UDim2.new(1 / count, -GAP * (count - 1) / count, 1, 0) })
		local stroke = kit.outline(root, color.Line)
		local day = kit.label(root, `{i}일`, tokens.Text.Body, { Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 4) })
		local hole = kit.group(root, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, 0, 0.5, 2),
			Size = UDim2.fromOffset(44, 44),
			BackgroundTransparency = 0,
			BackgroundColor3 = color.Sand,
		})
		kit.round(hole, 22)
		local mark = kit.group(hole, { Name = "Mark", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = color.Mint, Rotation = -12, Visible = false })
		kit.round(mark, 22)
		local check = ctx.icons.draw("check", mark, 24, color.Light)
		check.AnchorPoint = Vector2.new(0.5, 0.5)
		check.Position = UDim2.fromScale(0.5, 0.5)
		local pop = kit.make("UIScale", {}, mark)
		local price = kit.price(root, tokens.Text.Body, { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -6) })
		stamps[i] = { root = root, stroke = stroke, day = day, mark = mark, pop = pop, price = price }
	end

	local live: { { Disconnect: (any) -> () } } = {}
	local session = 0 -- goes up on every opening and closing
	local waiting = 0 -- token of the claim without an answer, 0 for none
	local counter = 0
	local text, enabled, marked = "", false, 0

	local button: UiKit.Button
	local function refreshButton()
		enabled = waiting == 0 and profile.canClaim()
		if waiting ~= 0 then
			text = "확인 중"
		elseif enabled then
			text = "도장 받기"
		elseif profile.isSynced() and profile.stampIn() > 0 then
			text = "다음 도장까지 " .. clock(profile.stampIn())
		else
			text = "불러오는 중"
		end
		button.setText(text)
		button.setEnabled(enabled)
	end

	local vip: TextLabel? = nil
	if hasVip then
		vip = kit.label(ctx.body, "", tokens.Text.Small, {
			Name = "Vip",
			FontFace = tokens.Font.Body,
			TextColor3 = color.Soft,
			Size = UDim2.new(1, 0, 0, VIP_HEIGHT),
			Position = UDim2.new(0, 0, 1, -VIP_HEIGHT + 4),
		})
	end

	local function refresh()
		local open = profile.canClaim()
		marked = profile.get().attendance.day
		if open and marked >= #stamps then
			marked = 0 -- a full card starts over with the next stamp
		end
		local level = profile.level()
		local factor = 1 + (defs.MaxFactor - 1) * math.clamp((level - 1) / (defs.FullLevel - 1), 0, 1)
		local hasPass = hasVip and profile.hasPass("Vip")
		if hasPass then
			factor *= VIP_FACTOR
		end
		for i, stamp in stamps do
			local today = open and i == marked + 1
			stamp.mark.Visible = i <= marked
			stamp.root.BackgroundColor3 = if today then color.GoldPale elseif i <= marked then color.MintPale else color.Card
			stamp.stroke.Color = if today then color.Accent elseif i <= marked then color.Mint else color.Line
			stamp.day.Text = if today then "오늘" else `{i}일`
			stamp.price.set(kit.number(math.floor(rewards[i] * factor + 0.5)), true, if i <= marked then color.Soft else nil)
		end
		if vip then
			vip.Text = if hasPass then `VIP {VIP_FACTOR}배가 들어간 금액이에요` else `VIP는 출석 코인을 {VIP_FACTOR}배로 받아요`
		end
		refreshButton()
	end

	local function press(): boolean
		if waiting ~= 0 or not profile.canClaim() then
			return false
		end
		counter += 1
		local token = counter
		waiting = token
		task.delay(ANSWER_TIME, function()
			if waiting == token then
				waiting = 0
				if ctx.isOpen() then
					refresh()
				end
			end
		end)
		refreshButton()
		Net.get("Attendance"):FireServer()
		return true
	end
	button = kit.button(ctx.body, {
		text = "도장 받기",
		onClick = press :: any,
		props = { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, if hasVip then -VIP_HEIGHT else 0), Size = UDim2.fromOffset(BUTTON_WIDTH, tokens.Touch) },
	})

	local function onResult(ok: boolean, day: number, coins: number, reason: string)
		if not ok then
			waiting = 0
			Toasts.push(REASONS[reason] or REASONS.notReady, nil, true)
			refresh()
			return
		end
		-- The new snapshot may still be on its way: until then the button keeps waiting.
		if not profile.canClaim() then
			waiting = 0
		end
		refresh()
		local stamp = stamps[day]
		if stamp then
			stamp.mark.Visible = true
			stamp.pop.Scale = 1.8
			kit.tween(stamp.pop, STAMP_IN, { Scale = 1 })
		end
		Toasts.push(`{day}일째 도장! +{kit.number(coins)}코인`, color.Gold, true)
	end

	local function stop()
		session += 1
		waiting = 0
		for _, connection in live do
			connection:Disconnect()
		end
		table.clear(live)
	end

	api = {
		open = function()
			stop()
			local mine = session
			table.insert(live, profile.Changed:Connect(function(change)
				if change == "sync" and not profile.canClaim() then
					waiting = 0
				end
				if change == "sync" or change == "level" then
					refresh()
				end
			end))
			refresh()
			task.spawn(function()
				local due = profile.canClaim()
				while session == mine do
					if profile.canClaim() ~= due then
						due = not due
						refresh() -- the wait ran out while the window is open
					else
						refreshButton()
					end
					task.wait(1)
				end
			end)
			local remote = Net.get("AttendanceResult") -- may wait for the server
			if session == mine then
				table.insert(live, remote.OnClientEvent:Connect(onResult) :: any)
			end
		end,
		close = stop,
		debug = function(op)
			if not ctx.isOpen() then
				return { ok = false, error = "attendance is closed" }
			elseif op == "stamp" then
				return { ok = press() }
			elseif op == "stampState" then
				local shown = 0
				for _, stamp in stamps do
					shown += if stamp.mark.Visible then 1 else 0
				end
				return { ok = true, button = text, enabled = enabled, marked = shown, days = #stamps, vipLine = vip ~= nil }
			end
			return { ok = false, error = "unknown op" }
		end,
	}
end

function Attendance.onOpen()
	if api then
		api.open()
	end
end

function Attendance.onClose()
	if api then
		api.close()
	end
end

function Attendance.debug(op: string): any
	return if api then api.debug(op) else { ok = false, error = "attendance was not opened yet" }
end

return Attendance
