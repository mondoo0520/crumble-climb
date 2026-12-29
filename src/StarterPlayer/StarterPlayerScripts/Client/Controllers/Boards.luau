--!strict
-- Draws the plaza leaderboards (tag WT_Board) and the names over the pedestals (tag WT_Pedestal).
-- The server builds those parts and streaming takes them in and out, so the tags lead.
-- Nothing here can be pressed and nothing mentions a price (CONTRACT 10).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Net = require(ReplicatedStorage.Shared.Net)
local Effects = require(script.Parent.Effects)
local Invite = require(script.Parent.HUD.Invite)
local Tokens = require(script.Parent.HUD.Tokens)
local UiKit = require(script.Parent.HUD.UiKit)

type Row = { userId: number, name: string, value: number }
type Payload = { finishes: { Row }, weekly: { Row }, week: number }
type Line = { root: Frame, rank: TextLabel, name: TextLabel, value: TextLabel }
type Board = { gui: SurfaceGui, title: TextLabel, empty: TextLabel, lines: { Line }, unit: string, key: string, textSize: number }
type Pedestal = { part: BasePart, gui: BillboardGui, name: TextLabel, rank: number, userId: number }

local BOARD_TAG, PEDESTAL_TAG = "WT_Board", "WT_Pedestal"
local LOOK = Config.Boards
local COLOR = Tokens.Color
local KINDS: { [string]: { title: string, unit: string } } = {
	finishes = { title = "완등 순위", unit = "회" },
	weekly = { title = "이번 주 층 순위", unit = "층" },
}
local MEDALS = { COLOR.Gold, COLOR.Line, COLOR.GoldPale } -- behind ranks 1 to 3
local WAITING = "순위를 불러오는 중이에요"
local EMPTY = "아직 기록이 없어요"
-- Columns as shares of the row width.
local NAME_X, NAME_WIDTH, VALUE_WIDTH = 0.13, 0.57, 0.27

local boards: { [Instance]: Board } = {}
local pedestals: { [Instance]: Pedestal } = {}
local payload: Payload? = nil

local Boards = {}

local function rowsOf(key: string): { Row }
	local data = payload
	return if not data then {} elseif key == "weekly" then data.weekly else data.finishes
end

-- Boards -------------------------------------------------------------------

-- Puts the text in and makes it smaller until it fits on one line.
local function fit(label: TextLabel, text: string, size: number, width: number)
	label.TextSize = size
	label.Text = text
	local wide = label.TextBounds.X
	if wide > width then
		size = math.floor(size * width / wide)
		label.TextSize = size
		while size > 1 and label.TextBounds.X > width do -- widths do not scale evenly
			size -= 1
			label.TextSize = size
		end
	end
end

local function renderBoard(board: Board)
	local player = Players.LocalPlayer
	local ownId = if player then player.UserId else 0
	local rows = rowsOf(board.key)
	local width = LOOK.Canvas - 2 * LOOK.Margin
	for i, line in board.lines do
		local row = rows[i]
		line.root.Visible = row ~= nil
		if row then
			local own = row.userId == ownId
			line.root.BackgroundColor3 = if own then COLOR.Accent else COLOR.Card
			line.name.TextColor3 = if own then COLOR.Light else COLOR.Text
			line.value.TextColor3 = line.name.TextColor3
			line.rank.TextColor3 = if own and i > #MEDALS then COLOR.Light else COLOR.Text
			fit(line.name, row.name, board.textSize, NAME_WIDTH * width)
			fit(line.value, UiKit.number(row.value) .. board.unit, board.textSize, VALUE_WIDTH * width)
		end
	end
	board.empty.Visible = #rows == 0
	board.empty.Text = if payload then EMPTY else WAITING
end

-- Public so that a layout check can draw a board without a server.
function Boards.buildBoard(part: BasePart, key: string, parent: Instance): Board?
	local kind = KINDS[key]
	if not kind then
		return nil
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "WT_Board_" .. key
	gui.Adornee = part
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(LOOK.Canvas, math.round(LOOK.Canvas * part.Size.Y / part.Size.X))
	gui.LightInfluence = 0
	gui.MaxDistance = LOOK.MaxDistance
	gui.Active = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local canvas = gui.CanvasSize
	local headHeight = math.round(canvas.Y * LOOK.Head)
	local back = UiKit.make("Frame", { Name = "Back", Size = UDim2.fromScale(1, 1), BackgroundColor3 = COLOR.Cream }, gui)
	local head = UiKit.make("Frame", { Name = "Head", Size = UDim2.new(1, 0, 0, headHeight), BackgroundColor3 = COLOR.Ink }, back)
	local title = UiKit.label(head, kind.title, math.floor(headHeight * LOOK.TextShare), { TextColor3 = COLOR.Light })

	local rowHeight = (canvas.Y - headHeight - LOOK.Margin * 2 + LOOK.RowGap) / LOOK.Top
	local textSize = math.min(100, math.floor((rowHeight - LOOK.RowGap) * LOOK.TextShare))
	local lines: { Line } = {}
	for i = 1, LOOK.Top do
		local root = UiKit.panel(back, {
			Name = "Row" .. i,
			Position = UDim2.fromOffset(LOOK.Margin, headHeight + LOOK.Margin + (i - 1) * rowHeight),
			Size = UDim2.new(1, -2 * LOOK.Margin, 0, rowHeight - LOOK.RowGap),
			Visible = false,
		})
		local badge = UiKit.make("Frame", {
			Name = "Badge",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(NAME_X / 2, 0.5),
			Size = UDim2.fromScale(NAME_X - 0.03, 0.94),
			BackgroundTransparency = if MEDALS[i] then 0 else 1,
			BackgroundColor3 = MEDALS[i] or COLOR.Card,
		}, root)
		UiKit.round(badge, Tokens.Radius.Medium)
		lines[i] = {
			root = root,
			rank = UiKit.label(badge, tostring(i), textSize, { Name = "Rank" }),
			name = UiKit.label(root, "", textSize, {
				Name = "PlayerName",
				AutoLocalize = false, -- names are not translated
				Position = UDim2.fromScale(NAME_X, 0),
				Size = UDim2.fromScale(NAME_WIDTH, 1),
				TextXAlignment = Enum.TextXAlignment.Left, -- no TextTruncate: it would hide the real width from fit
			}),
			value = UiKit.label(root, "", textSize, {
				Name = "Value",
				Position = UDim2.fromScale(1 - VALUE_WIDTH - 0.02, 0),
				Size = UDim2.fromScale(VALUE_WIDTH, 1),
				TextXAlignment = Enum.TextXAlignment.Right,
			}),
		}
	end
	local empty = UiKit.label(back, "", textSize, {
		Name = "Empty",
		Position = UDim2.fromOffset(0, headHeight),
		Size = UDim2.new(1, 0, 1, -headHeight),
		TextColor3 = COLOR.Soft,
	})
	gui.Parent = parent
	local board: Board = {
		gui = gui,
		title = title,
		empty = empty,
		lines = lines,
		unit = kind.unit,
		key = key,
		textSize = textSize,
	}
	renderBoard(board)
	return board
end

-- Pedestals ----------------------------------------------------------------

-- Middle of the top, however the part is turned (a cylinder stands on its X axis).
local function topOf(part: BasePart): Vector3
	local frame, size = part.CFrame, part.Size
	local half = math.abs(frame.RightVector.Y) * size.X
		+ math.abs(frame.UpVector.Y) * size.Y
		+ math.abs(frame.LookVector.Y) * size.Z
	return part.Position + Vector3.yAxis * half / 2
end

local function renderPedestal(pedestal: Pedestal)
	local row = rowsOf("finishes")[pedestal.rank]
	pedestal.gui.Enabled = row ~= nil
	pedestal.userId = if row then row.userId else 0
	pedestal.name.Text = if row then row.name else ""
end

function Boards.buildPedestal(part: BasePart, rank: number, parent: Instance): Pedestal
	local look = LOOK.Pedestal
	local gui = Instance.new("BillboardGui")
	gui.Name = "WT_Pedestal_" .. rank
	gui.Adornee = part
	gui.Size = UDim2.fromScale(look.Width, look.Height) -- studs
	gui.StudsOffsetWorldSpace = topOf(part) - part.Position + Vector3.yAxis * look.Offset
	gui.LightInfluence = 0
	gui.MaxDistance = look.MaxDistance
	gui.Active = false
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local pill = UiKit.make("Frame", {
		Name = "Pill",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLOR.Ink,
		BackgroundTransparency = Tokens.HudFade,
	}, gui)
	UiKit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, pill)
	local badge = UiKit.make("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.025, 0.5),
		Size = UDim2.fromScale(0.21, 0.78),
		BackgroundColor3 = MEDALS[rank] or COLOR.Line,
	}, pill)
	UiKit.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, badge)
	UiKit.label(badge, `{rank}등`, Tokens.Text.Body, {
		TextScaled = true,
		Position = UDim2.fromScale(0.08, 0.1),
		Size = UDim2.fromScale(0.84, 0.8),
	})
	local name = UiKit.label(pill, "", Tokens.Text.Body, {
		Name = "PlayerName",
		AutoLocalize = false,
		TextScaled = true,
		TextColor3 = COLOR.Light,
		Position = UDim2.fromScale(0.26, 0.14),
		Size = UDim2.fromScale(0.69, 0.72),
	})
	gui.Parent = parent
	local pedestal: Pedestal = { part = part, gui = gui, name = name, rank = rank, userId = 0 }
	renderPedestal(pedestal)
	return pedestal
end

-- Shows the equipped trail of the top players who are here, while the local player stands near.
local function showLooks(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if
		not root
		or not root:IsA("BasePart")
		or player:GetAttribute("WT_InTower") == true
		or player:GetAttribute("WT_ReduceFx") == true
	then
		return
	end
	local look = LOOK.Pedestal
	for _, pedestal in pedestals do
		local owner = if pedestal.userId ~= 0 then Players:GetPlayerByUserId(pedestal.userId) else nil
		local top = topOf(pedestal.part)
		if owner and (top - root.Position).Magnitude <= look.FxDistance then
			local style = owner:GetAttribute("WT_FxTrail")
			Effects.playAt(
				"DoubleJump",
				if type(style) == "string" then style else "",
				top + Vector3.yAxis * (Config.Effects.FeetOffset + look.FxLift), -- the ring lies at the feet
				pedestal.part.CFrame.LookVector
			)
		end
	end
end

-- Tags ---------------------------------------------------------------------

local function follow(tag: string, added: (Instance) -> (), removed: (Instance) -> ())
	CollectionService:GetInstanceAddedSignal(tag):Connect(added)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(removed)
	for _, instance in CollectionService:GetTagged(tag) do
		added(instance)
	end
end

local function followParts(gui: Instance)
	follow(BOARD_TAG, function(instance: Instance)
		if boards[instance] or not instance:IsA("BasePart") then
			return
		end
		local key = instance:GetAttribute("Board")
		local board = Boards.buildBoard(instance, tostring(key), gui)
		if board then
			boards[instance] = board
		else
			warn(`[Boards] {instance:GetFullName()} has an unknown Board attribute: {key}`)
		end
	end, function(instance: Instance)
		local board = boards[instance]
		boards[instance] = nil
		if board then
			board.gui:Destroy()
		end
	end)
	follow(PEDESTAL_TAG, function(instance: Instance)
		if pedestals[instance] or not instance:IsA("BasePart") then
			return
		end
		local rank = instance:GetAttribute("Rank")
		if type(rank) == "number" then
			pedestals[instance] = Boards.buildPedestal(instance, rank, gui)
		else
			warn(`[Boards] {instance:GetFullName()} has no Rank attribute`)
		end
	end, function(instance: Instance)
		local pedestal = pedestals[instance]
		pedestals[instance] = nil
		if pedestal then
			pedestal.gui:Destroy()
		end
	end)
end

-- Takes the payload of the Boards remote and redraws. Public for layout checks.
function Boards.show(data: any)
	payload = data
	for _, board in boards do
		renderBoard(board)
	end
	for _, pedestal in pedestals do
		renderPedestal(pedestal)
	end
end

-- Tests --------------------------------------------------------------------

local function boardState(): any
	local player = Players.LocalPlayer
	local result = { ok = true, received = payload ~= nil, boards = {}, pedestals = {} }
	for _, board in boards do
		local rows = rowsOf(board.key)
		local first, own, clipped = {}, false, 0
		for i, line in board.lines do
			if line.root.Visible then
				if i <= 3 then
					table.insert(first, `{line.rank.Text} {line.name.Text} {line.value.Text}`)
				end
				own = own or (player ~= nil and rows[i].userId == player.UserId)
				clipped += if line.name.TextFits and line.value.TextFits then 0 else 1
			end
		end
		result.boards[board.key] = {
			title = board.title.Text,
			rows = #rows,
			first = first,
			own = own, -- the own row is on the board and highlighted
			clipped = clipped,
			empty = if board.empty.Visible then board.empty.Text else "",
		}
	end
	for _, pedestal in pedestals do
		result.pedestals[tostring(pedestal.rank)] = pedestal.name.Text
	end
	return result
end

-- "boardState", "inviteState", "inviteForce" (shows the invite buttons where Studio says no).
function Boards.debug(op: string): any
	if op == "boardState" then
		return boardState()
	elseif op == "inviteForce" then
		Invite.force()
	elseif op ~= "inviteState" then
		return { ok = false, error = "unknown op" }
	end
	local state = Invite.state()
	return { ok = true, available = state.available, asked = state.asked, buttons = state.buttons }
end

-- Controller ---------------------------------------------------------------

function Boards.init() end

function Boards.start()
	local player = Players.LocalPlayer
	followParts(player:WaitForChild("PlayerGui"))
	if RunService:IsStudio() then
		local hook = Instance.new("BindableFunction")
		hook.Name = "WT_BoardDebug"
		hook.OnInvoke = Boards.debug
		hook.Parent = player
	end
	Net.get("Boards").OnClientEvent:Connect(Boards.show)
	while true do
		task.wait(LOOK.Pedestal.FxInterval)
		showLooks(player)
	end
end

return Boards
