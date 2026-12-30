--!strict
-- One line under the toasts for players in the plaza: what the goal is and how to get in.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local HUD = script.Parent
local Config = require(ReplicatedStorage.Shared.Config)
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local LAYOUT = Config.Ui.Toast
local GAP = 6

local env: UiKit.Env
local root: Frame
local label: TextLabel

local Hint = {}

-- left: seconds until the next tower opens at the latest.
function Hint.text(phase: string, inTower: boolean, collapsed: number, left: number): string?
	if phase == "Intermission" then
		return "층이 무너지기 전에 꼭대기 종을 울리세요! 곧 문이 열려요"
	elseif phase ~= "Active" or inTower then
		return nil
	elseif collapsed == 0 then
		return "문으로 들어가서 꼭대기 종까지 올라가세요"
	elseif collapsed >= Config.Tower.Floors - 1 then
		return string.format("새 탑까지 최대 %d:%02d", left // 60, left % 60)
	end
	return string.format("문으로 가면 유령으로 %d층부터 올라요 · 새 탑까지 최대 %d:%02d", collapsed + 1, left // 60, left % 60)
end

function Hint.create(newEnv: UiKit.Env)
	env = newEnv
	root = UiKit.toast(env.top, "", Tokens.Color.GoldPale)
	root.Name = "Hint"
	root.Position = UDim2.new(0.5, 0, 0, LAYOUT.Top + LAYOUT.Height + GAP)
	root.Visible = false
	label = root:FindFirstChildWhichIsA("TextLabel") :: TextLabel
end

local function numberOf(name: string): number
	local value = env.round:GetAttribute(name)
	return if type(value) == "number" then value else 0
end

-- free: no window is open.
function Hint.update(free: boolean)
	local phase = env.round:GetAttribute("Phase")
	local left = math.max(0, math.ceil(numberOf("PhaseEndsAt") + Config.Round.Ending + Config.Round.Intermission - Workspace:GetServerTimeNow()))
	local text = if free and type(phase) == "string"
		then Hint.text(phase, env.subject:GetAttribute("WT_InTower") == true, numberOf("Collapsed"), left)
		else nil
	root.Visible = text ~= nil
	if text then
		label.Text = text
	end
end

return Hint
