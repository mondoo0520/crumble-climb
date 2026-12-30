--!strict
-- Round result: my place or floor, my coins, the top list, the way to the next cosmetic.
-- Alone there is no list to show: my floors of this round and my totals take its place.
-- The last line (double coins) exists only while that pass is on sale and not owned.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Invite = require(script.Parent.Invite)
local Windows = require(script.Parent.Windows)

export type ResultRow = {
	userId: number,
	name: string,
	floor: number,
	place: number,
	coins: number,
	bonus: number,
	ghost: boolean,
	summit: boolean?,
}
type Line = { root: Frame, place: TextLabel, name: TextLabel, floor: TextLabel, coins: TextLabel }

local TOP = Config.Ui.Result.Rows
local FLOORS = Config.Tower.Floors
local HERO, GOAL, OFFER, GAP = 40, 34, 18, 6
local TOTALS = { -- when alone
	{ key = "rounds", text = "해 본 판" },
	{ key = "floors", text = "통과한 층 모두" },
	{ key = "finishes", text = "완등" },
}
local COUNT_TIME = TweenInfo.new(0.6, Enum.EasingStyle.Quad)

local showRows: ({ ResultRow }) -> ()

local Result = {
	title = "이번 판 결과",
	share = Vector2.new(0.4, 0.6),
	min = Vector2.new(404, 292),
}

local function titleFor(own: ResultRow?): string
	if not own then
		return "이번 판 결과"
	elseif own.place > 0 then
		return `{own.place}등으로 정상 도착!`
	elseif own.summit then
		return "유령으로 정상 도착!"
	elseif own.floor >= FLOORS then
		return "꼭대기 층까지 통과했어요"
	elseif own.floor > 0 then
		return `{own.floor}개 층을 통과했어요` -- a count: ghosts skip the floor that fell
	end
	return "다음 탑에서 다시 올라가요"
end

function Result.build(ctx: Windows.Context)
	local kit, profile, tokens = ctx.kit, ctx.profile, ctx.tokens
	local color = tokens.Color
	local left = Enum.TextXAlignment.Left

	Invite.whenAvailable(function()
		Invite.headerButton(ctx.header)
	end)

	-- Coins of this round
	local hero = kit.group(ctx.body, { Size = UDim2.new(1, 0, 0, HERO) })
	kit.stack(hero, "row", 8, { VerticalAlignment = Enum.VerticalAlignment.Center })
	ctx.icons.draw("coin", hero, 28).LayoutOrder = 1
	local amount = kit.label(hero, "", tokens.Text.Hero, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
	})
	local bonus = kit.group(hero, { Size = UDim2.fromOffset(110, 24), BackgroundTransparency = 0, BackgroundColor3 = color.MintPale, LayoutOrder = 3 })
	kit.round(bonus, 12)
	local bonusText = kit.label(bonus, "", 13, { TextColor3 = Color3.fromRGB(28, 104, 78) })
	local counter = Instance.new("NumberValue")
	counter.Parent = hero
	counter.Changed:Connect(function(value)
		amount.Text = "+" .. kit.number(value)
	end)

	-- Top list
	local list = kit.panel(ctx.body, { Position = UDim2.fromOffset(0, HERO + GAP) })
	local lines: { Line } = {}
	for i = 1, TOP + 1 do
		local line = kit.group(list, {
			Size = UDim2.new(1, -8, 1 / (TOP + 1), -2),
			Position = UDim2.new(0, 4, (i - 1) / (TOP + 1), 1),
			BackgroundColor3 = color.GoldPale,
		})
		kit.round(line, tokens.Radius.Small)
		local function cell(x: number, width: number, align: Enum.TextXAlignment): TextLabel
			return kit.label(line, "", 13, {
				Position = UDim2.fromScale(x, 0),
				Size = UDim2.fromScale(width, 1),
				TextXAlignment = align,
				TextTruncate = Enum.TextTruncate.AtEnd,
			})
		end
		lines[i] = {
			root = line,
			place = cell(0.03, 0.11, left),
			name = cell(0.15, 0.45, left),
			floor = cell(0.61, 0.15, left),
			coins = cell(0.77, 0.2, Enum.TextXAlignment.Right),
		}
	end

	-- Instead of the list when nobody else climbed
	local alone = kit.group(ctx.body, { Name = "Alone", Position = list.Position, Visible = false })
	local climbed = kit.panel(alone, { Size = UDim2.new(1, 0, 0.5, -GAP / 2) })
	local climbedText = kit.label(climbed, "", tokens.Text.Body, { Size = UDim2.new(1, -24, 0.5, 0), Position = UDim2.fromOffset(12, 2), TextXAlignment = left })
	local climbedCount = kit.label(climbed, "", tokens.Text.Strong, {
		Size = UDim2.new(1, -24, 0.5, 0),
		Position = UDim2.fromOffset(12, 2),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local strip = kit.group(climbed, { Size = UDim2.new(1, -24, 0.5, -14), Position = UDim2.new(0, 12, 0.5, 2) })
	kit.stack(strip, "row", 4)
	local cells: { Frame } = {}
	for n = 1, FLOORS do
		cells[n] = kit.group(strip, { LayoutOrder = n, Size = UDim2.new(1 / FLOORS, -4 * (FLOORS - 1) / FLOORS, 1, 0), BackgroundTransparency = 0 })
		kit.round(cells[n], 5)
	end
	local totals = kit.group(alone, { Size = UDim2.new(1, 0, 0.5, -GAP / 2), Position = UDim2.new(0, 0, 0.5, GAP / 2) })
	kit.stack(totals, "row", GAP)
	local numbers: { [string]: TextLabel } = {}
	for i, total in TOTALS do
		local cell = kit.panel(totals, { LayoutOrder = i, Size = UDim2.new(1 / #TOTALS, -GAP * (#TOTALS - 1) / #TOTALS, 1, 0) })
		numbers[total.key] = kit.label(cell, "0", tokens.Text.Title, { Size = UDim2.fromScale(1, 0.55), Position = UDim2.fromScale(0, 0.06) })
		kit.label(cell, total.text, tokens.Text.Small, {
			FontFace = tokens.Font.Body,
			Size = UDim2.fromScale(1, 0.3),
			Position = UDim2.fromScale(0, 0.6),
			TextColor3 = color.Soft,
		})
	end
	local function refreshTotals()
		local stats = profile.get().stats
		for key, label in numbers do
			label.Text = kit.shortNumber(tonumber(stats[key]) or 0)
		end
	end
	local function showAlone(own: ResultRow)
		local top = own.place > 0 or own.summit == true
		climbedText.Text = if own.ghost then "이번 판에 통과한 층 (유령)" else "이번 판에 통과한 층"
		climbedCount.Text = `{own.floor} / {FLOORS}`
		for n, cell in cells do
			cell.BackgroundColor3 = if n <= own.floor then tokens.Floors[n] or color.Mint elseif top then color.GoldPale else color.Line
		end
		refreshTotals()
	end

	-- Next cosmetic
	local goal = kit.group(ctx.body, { AnchorPoint = Vector2.new(0, 1), Size = UDim2.new(1, 0, 0, GOAL) })
	local goalName = kit.label(goal, "", 13, { Size = UDim2.new(0.66, 0, 0, 18), TextXAlignment = left, TextTruncate = Enum.TextTruncate.AtEnd })
	local goalLeft = kit.label(goal, "", 13, {
		Size = UDim2.new(0.34, 0, 0, 18),
		Position = UDim2.fromScale(0.66, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = color.Soft,
	})
	local goalBar = kit.progress(goal, { props = { Position = UDim2.fromOffset(0, 20) } })

	local offer: TextLabel? = nil -- made only when it is needed

	local function layout(hasGoal: boolean, hasOffer: boolean)
		local offerSpace = if hasOffer then OFFER else 0
		local goalSpace = if hasGoal then GOAL + GAP else 0
		goal.Visible = hasGoal
		goal.Position = UDim2.new(0, 0, 1, -offerSpace)
		list.Size = UDim2.new(1, 0, 1, -(HERO + GAP + goalSpace + offerSpace))
		alone.Size = list.Size
	end

	local shown: ResultRow? = nil
	local function refreshGoal()
		local cosmetic = profile.nextCosmetic()
		if cosmetic then
			local price = cosmetic.price :: number
			local missing = math.max(0, price - profile.coins())
			goalName.Text = "다음 치장까지: " .. cosmetic.name
			goalLeft.Text = if missing > 0 then `{kit.number(missing)}코인 남음` else "코인이 다 모였어요"
			goalBar.set(profile.coins() / price)
		end
		local own = shown
		local extra = if own then own.coins - own.bonus else 0
		local hasOffer = extra > 0 and profile.product("DoubleCoins") ~= nil and not profile.hasPass("DoubleCoins")
		if offer and not hasOffer then
			offer:Destroy()
			offer = nil
		elseif hasOffer then
			local label = offer
				or kit.label(ctx.body, "", tokens.Text.Small, {
					Name = "Offer",
					FontFace = tokens.Font.Body,
					Size = UDim2.new(1, 0, 0, OFFER),
					Position = UDim2.new(0, 0, 1, -OFFER + 4),
					TextColor3 = color.Soft,
				})
			label.Text = `코인 2배였다면 +{kit.number(extra)}`
			offer = label
		end
		layout(cosmetic ~= nil, hasOffer)
	end

	showRows = function(rows)
		local localPlayer = Players.LocalPlayer
		local myId = if localPlayer then localPlayer.UserId else 0
		local ownIndex = 0
		for i, row in rows do
			if row.userId == myId then
				ownIndex = i
			end
		end
		local own = rows[ownIndex] :: ResultRow?
		shown = own
		ctx.setTitle(titleFor(own))
		counter.Value = 0
		amount.Text = "+0"
		kit.tween(counter, COUNT_TIME, { Value = if own then own.coins else 0 })
		bonus.Visible = own ~= nil and own.bonus > 0
		if own and own.bonus > 0 then
			bonusText.Text = "보너스 +" .. kit.shortNumber(own.bonus)
		end
		local solo = own ~= nil and #rows == 1
		list.Visible, alone.Visible = not solo, solo
		if own and solo then
			showAlone(own)
		end
		for i, line in lines do
			local index = if i <= TOP then i elseif ownIndex > TOP then ownIndex else 0
			local row = rows[index]
			line.root.Visible = row ~= nil
			if row then
				line.root.BackgroundTransparency = if index == ownIndex then 0 else 1
				line.place.Text = if row.place > 0 then `{row.place}등` else "-"
				line.name.Text = row.name .. (if row.ghost then " (유령)" else "")
				line.floor.Text = if row.place > 0 or row.summit
					then "정상"
					elseif row.floor > 0 then `{row.floor}개 층`
					elseif row.coins > 0 then "참가" -- the coins of taking part need a name
					else "0개 층"
				line.coins.Text = "+" .. kit.number(row.coins)
			end
		end
		refreshGoal()
	end

	profile.Changed:Connect(function()
		if ctx.isOpen() then
			refreshGoal()
			refreshTotals()
		end
	end)
end

function Result.onOpen(rows: any)
	showRows(if type(rows) == "table" then rows else {})
end

return Result
