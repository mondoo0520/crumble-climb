--!strict
-- TEMPORARY M1 display. Part D's HUD replaces this whole module in M3.
-- Strip at the top center (time, floor, coins), short notices and results under it,
-- dash charge at the bottom right for keyboard and gamepad.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)

-- Layout in design pixels; one UIScale fits it to the screen.
local STRIP = Vector2.new(400, 46)
local STRIP_SHARE = Vector2.new(0.42, 0.09) -- largest share of the screen the strip may take (0.25 x 0.06 was unreadable on phones)
local MARGIN = 4
local ROW_HEIGHT = 32
local MAX_ROWS = 8
local UPDATE_INTERVAL = 0.1
local NOTICE_TIME = 2

local DARK = Color3.fromRGB(24, 26, 38)
local WHITE = Color3.fromRGB(255, 255, 255)
local GRAY = Color3.fromRGB(150, 155, 175)
local RED = Color3.fromRGB(255, 110, 95)
local GREEN = Color3.fromRGB(120, 240, 150)
local GOLD = Color3.fromRGB(255, 214, 92)
local BLUE = Color3.fromRGB(110, 200, 255)
local FONT = Font.fromEnum(Enum.Font.GothamBold)

local player = Players.LocalPlayer
local roundFolder: Folder
local movement: any = nil

local timer: TextLabel
local floorLabel: TextLabel
local coinLabel: TextLabel
local notice: TextLabel
local results: Frame
local charge: Frame
local dashFill: Frame
local dashLabel: TextLabel
local jumpLabel: TextLabel

local noticeUntil = 0
local noticePriority = 0

local TempHud = {}

local function frame(parent: Instance, size: UDim2, position: UDim2, anchor: Vector2): Frame
	local f = Instance.new("Frame")
	f.Size = size
	f.Position = position
	f.AnchorPoint = anchor
	f.BackgroundColor3 = DARK
	f.BackgroundTransparency = 0.3
	f.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = f
	f.Parent = parent
	return f
end

local function label(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local t = Instance.new("TextLabel")
	t.Size = size
	t.Position = position
	t.BackgroundTransparency = 1
	t.FontFace = FONT
	t.TextSize = textSize
	t.TextColor3 = WHITE
	t.Text = ""
	t.Parent = parent
	return t
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "TempHud"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets -- the middle of the top bar row is free

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = root
	local function fit()
		local size = gui.AbsoluteSize
		if size.X > 0 and size.Y > 0 then
			local s = math.min(1, size.X * STRIP_SHARE.X / STRIP.X, size.Y * STRIP_SHARE.Y / STRIP.Y)
			scale.Scale = s
			root.Size = UDim2.fromScale(1 / s, 1 / s) -- still covers the whole screen
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)

	local strip = frame(
		root,
		UDim2.fromOffset(STRIP.X, STRIP.Y),
		UDim2.new(0.5, 0, 0, MARGIN),
		Vector2.new(0.5, 0)
	)
	timer = label(strip, UDim2.fromScale(0.5, 1), UDim2.new(), 25)
	floorLabel = label(strip, UDim2.fromScale(0.2, 1), UDim2.fromScale(0.5, 0), 25)
	coinLabel = label(strip, UDim2.fromScale(0.3, 1), UDim2.fromScale(0.7, 0), 23)
	coinLabel.TextColor3 = GOLD

	notice = label(
		root,
		UDim2.fromOffset(STRIP.X * 1.5, 34),
		UDim2.new(0.5, -STRIP.X * 0.75, 0, STRIP.Y + MARGIN * 2),
		27
	)
	notice.TextStrokeTransparency = 0.4
	notice.Visible = false

	results = frame(
		root,
		UDim2.fromOffset(STRIP.X * 1.2, ROW_HEIGHT),
		UDim2.new(0.5, 0, 0, STRIP.Y + 34 + MARGIN * 4),
		Vector2.new(0.5, 0)
	)
	results.Visible = false

	charge = frame(root, UDim2.fromOffset(190, 62), UDim2.new(1, -16, 1, -16), Vector2.new(1, 1))
	charge.Visible = false
	dashLabel = label(charge, UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 4), 19)
	local bar = frame(charge, UDim2.new(1, -24, 0, 6), UDim2.fromOffset(12, 31), Vector2.zero)
	dashFill = frame(bar, UDim2.fromScale(1, 1), UDim2.new(), Vector2.zero)
	dashFill.BackgroundTransparency = 0
	dashFill.BackgroundColor3 = BLUE
	jumpLabel = label(charge, UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 39), 16)

	gui.Parent = player:WaitForChild("PlayerGui")
	fit()
end

-- A personal message (priority 1) is not replaced by a general one while it shows.
local function show(text: string, color: Color3, priority: number)
	local now = os.clock()
	if now < noticeUntil and priority < noticePriority then
		return
	end
	noticeUntil = now + NOTICE_TIME
	noticePriority = priority
	notice.Text = text
	notice.TextColor3 = color
	notice.Visible = true
end

-- How much faster floors fall than at the start, from the replicated finisher count.
local function collapseSpeed(): number
	local finishers = (roundFolder:GetAttribute("Finishers") :: number?) or 0
	local round = Config.Round
	local interval = math.max(round.MinInterval, round.CollapseInterval * round.FinishSpeedup ^ finishers)
	return round.CollapseInterval / interval
end

local function onNotice(code: string, a: any, b: any)
	if code == "RoundStart" then
		show("탑이 열렸습니다!", WHITE, 0)
	elseif code == "Warn" then
		show(`{a}층이 곧 무너집니다!`, RED, 0)
	elseif code == "Collapse" then
		show(`{a}층이 무너졌습니다`, RED, 0)
	elseif code == "Ghost" then
		show("유령이 되었습니다 (코인 절반)", BLUE, 1)
	elseif code == "Finish" then
		show(if a == 0 then "정상 도착! (유령은 순위 없음)" else `완등! {a}등`, GOLD, 1)
	elseif code == "Speedup" and type(b) == "number" and b > 0 then
		show(string.format("완등! 무너짐이 빨라집니다 x%.1f", 1 / b), GREEN, 0)
	end
end

local function resultCell(parent: Instance, x: number, width: number, text: string, color: Color3)
	local t = label(parent, UDim2.fromScale(width, 1), UDim2.fromScale(x, 0), 19)
	t.Text = text
	t.TextColor3 = color
	t.TextTruncate = Enum.TextTruncate.AtEnd
end

local function resultRow(index: number, color: Color3, name: string, floor: string, place: string, coins: string)
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.new(1, -16, 0, ROW_HEIGHT)
	row.Position = UDim2.fromOffset(8, index * ROW_HEIGHT)
	row.Parent = results
	resultCell(row, 0, 0.42, name, color)
	resultCell(row, 0.42, 0.16, floor, color)
	resultCell(row, 0.58, 0.18, place, color)
	resultCell(row, 0.76, 0.24, coins, color)
end

local function onResult(rows: { any })
	for _, child in results:GetChildren() do
		if child.Name == "Row" then
			child:Destroy()
		end
	end
	resultRow(0, GRAY, "이름", "층", "순위", "코인")
	local count = math.min(#rows, MAX_ROWS)
	local ownIndex = 0
	for i, row in rows do
		if row.userId == player.UserId then
			ownIndex = i
		end
	end
	for i = 1, count do
		-- The own row takes the last line when it would not fit.
		local row = if i == count and ownIndex > count then rows[ownIndex] else rows[i]
		resultRow(
			i,
			if row.userId == player.UserId then GOLD else WHITE,
			row.name .. (if row.ghost then " (유령)" else ""),
			`{row.floor}/{Config.Tower.Floors}`,
			if row.place > 0 then `{row.place}등` else "-",
			if row.bonus > 0 then `{row.coins} (+{row.bonus})` else tostring(row.coins)
		)
	end
	results.Size = UDim2.fromOffset(STRIP.X * 1.2, (count + 1) * ROW_HEIGHT)
	results.Visible = count > 0
end

local function clock(untilTime: number): string
	local left = math.max(0, math.ceil(untilTime - Workspace:GetServerTimeNow()))
	return string.format("%d:%02d", left // 60, left % 60)
end

local function updateStrip()
	local phase = roundFolder:GetAttribute("Phase")
	local endsAt = (roundFolder:GetAttribute("PhaseEndsAt") :: number?) or 0
	local floors = Config.Tower.Floors
	if phase == "Active" then
		local nextAt = (roundFolder:GetAttribute("NextCollapseAt") :: number?) or 0
		local speed = collapseSpeed()
		local text = if nextAt > 0 then "붕괴 " .. clock(nextAt) else "종료 " .. clock(endsAt)
		local color = WHITE
		if nextAt > 0 and speed > 1 then
			text ..= string.format(" x%.1f", speed)
			color = GREEN
		end
		if (roundFolder:GetAttribute("WarnFloor") or 0) ~= 0 then
			text = "! " .. text
			color = RED
		end
		timer.Text = text
		timer.TextColor3 = color
		local current = (player:GetAttribute("WT_Current") :: number?) or 1
		floorLabel.Text = if current > floors then "정상" else `{current}/{floors}`
	else
		timer.Text = (if phase == "Ending" then "결과 " else "시작 ") .. clock(endsAt)
		timer.TextColor3 = WHITE
		floorLabel.Text = `-/{floors}`
	end
	floorLabel.TextColor3 = if player:GetAttribute("WT_Ghost") then BLUE else WHITE
	coinLabel.Text = `코인 {player:GetAttribute("WT_Coins") or 0}`
end

local function updateCharge()
	local input = UserInputService.PreferredInput
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not movement or not humanoid or input == Enum.PreferredInput.Touch then
		charge.Visible = false
		return
	end
	charge.Visible = true
	local left = math.max(0, movement.dashReadyAt() - os.clock())
	local ready = movement.canDash()
	local key = if input == Enum.PreferredInput.Gamepad then "X" else "Shift"
	dashLabel.Text = if left > 0 then string.format("대시 [%s] %.1f", key, left) else `대시 [{key}]`
	dashLabel.TextColor3 = if ready then WHITE else GRAY
	dashFill.Size = UDim2.fromScale(math.clamp(1 - left / Config.Move.DashCooldown, 0, 1), 1)
	dashFill.BackgroundColor3 = if ready then BLUE else GRAY
	-- canAirJump is false on the ground, where the jump is in fact charged.
	local charged = humanoid.FloorMaterial ~= Enum.Material.Air or movement.canAirJump()
	jumpLabel.Text = if charged then "이단 점프 ●" else "이단 점프 ○"
	jumpLabel.TextColor3 = if charged then WHITE else GRAY
end

local function loadMovement()
	local module = script.Parent:FindFirstChild("Movement")
	if not module then
		warn("[TempHud] Controllers.Movement is missing, no dash indicator")
		return
	end
	local ok, result = pcall(require :: any, module)
	if ok and type(result) == "table" and result.dashReadyAt and result.canDash and result.canAirJump then
		movement = result
	else
		warn("[TempHud] Controllers.Movement has no charge functions, no dash indicator")
	end
end

function TempHud.init() end

function TempHud.start()
	roundFolder = Net.round()
	loadMovement()
	build()
	Net.get("Notice").OnClientEvent:Connect(onNotice)
	Net.get("RoundResult").OnClientEvent:Connect(onResult)
	Net.get("FloorCleared").OnClientEvent:Connect(function(floor: number, coins: number)
		show(`{floor}층 통과! +{coins} 코인`, GOLD, 0)
	end)
	roundFolder:GetAttributeChangedSignal("Phase"):Connect(function()
		if roundFolder:GetAttribute("Phase") ~= "Ending" then
			results.Visible = false
		end
	end)
	while true do
		updateStrip()
		updateCharge()
		if notice.Visible and os.clock() >= noticeUntil then
			notice.Visible = false
		end
		task.wait(UPDATE_INTERVAL)
	end
end

return TempHud
