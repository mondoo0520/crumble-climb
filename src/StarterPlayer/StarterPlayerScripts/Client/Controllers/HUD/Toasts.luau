--!strict
-- Short messages under the strip, one at a time. At most three are alive; news about the player
-- pushes out general news.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local COLOR = Tokens.Color
local LAYOUT = Config.Ui.Toast
local STEP = 0.1

type Item = { text: string, color: Color3, personal: boolean }

local env: UiKit.Env
local waiting: { Item } = {}
local running = false

local Toasts = {}

function Toasts.create(newEnv: UiKit.Env)
	env = newEnv
end

-- Shown and waiting together.
function Toasts.count(): number
	return #waiting + (if running then 1 else 0)
end

local function show(item: Item)
	local toast = UiKit.toast(env.top, item.text, item.color)
	toast.Position = UDim2.new(0.5, 0, 0, LAYOUT.Top - 8)
	UiKit.tween(toast, Tokens.Motion.Fast, { Position = UDim2.new(0.5, 0, 0, LAYOUT.Top) })
	local shown = 0
	while shown < (if #waiting > 0 then LAYOUT.Fast else LAYOUT.Time) do
		shown += task.wait(STEP)
	end
	toast:Destroy()
end

local function run()
	running = true
	while #waiting > 0 do
		local item = table.remove(waiting, 1) :: Item
		local ok, err = pcall(show, item)
		if not ok then
			warn(`[HUD] toast failed: {err}`)
		end
	end
	running = false
end

function Toasts.push(text: string, color: Color3?, personal: boolean?)
	if Toasts.count() >= LAYOUT.Queue then
		local victim = nil
		for i, item in waiting do
			if not item.personal then
				victim = i
				break
			end
		end
		if not victim and personal then
			victim = 1
		end
		if not victim then
			return
		end
		table.remove(waiting, victim)
	end
	table.insert(waiting, { text = text, color = color or COLOR.Light, personal = personal == true })
	if not running then
		task.spawn(run)
	end
end

-- Notice remote, codes in CONTRACT section 4.
function Toasts.notice(code: string, a: any, b: any)
	if (code == "Warn" or code == "Collapse" or code == "Speedup") and env.subject:GetAttribute("WT_InTower") ~= true then
		return -- nothing falls in the plaza
	end
	if code == "RoundStart" then
		Toasts.push("탑이 열렸어요!")
	elseif code == "Warn" then
		Toasts.push(`! {a}층이 곧 무너져요`, COLOR.RedLight)
	elseif code == "Collapse" then
		Toasts.push(`{a}층이 무너졌어요`, COLOR.RedLight)
	elseif code == "Ghost" then
		Toasts.push("유령이 됐어요! 여기서 계속 올라요 (코인은 절반)", COLOR.SkyLight, true)
	elseif code == "Finish" then
		Toasts.push(if type(a) == "number" and a > 0 then `{a}등으로 정상 도착!` else "정상 도착!", COLOR.Gold, true)
	elseif code == "Speedup" then
		local factor = if type(b) == "number" and b > 0 then string.format(" x%.1f", 1 / b) else ""
		Toasts.push("완등자가 나왔어요! 붕괴가 빨라져요" .. factor, COLOR.MintLight)
	end
end

function Toasts.floorCleared(floor: number)
	Toasts.push(`{floor}층 통과!`, COLOR.Gold, true)
end

return Toasts
