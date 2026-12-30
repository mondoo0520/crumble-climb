-- Two-player test, client half. Answers what this player sees. Does nothing outside that test.

local LogService = game:GetService("LogService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StudioTestService = game:GetService("StudioTestService")
local Workspace = game:GetService("Workspace")

local ask = ReplicatedStorage:WaitForChild("WT_TwoAsk", 15)
if not ask then
	return
end
local player = Players.LocalPlayer
local problems = {}
LogService.MessageOut:Connect(function(text, kind)
	if (kind == Enum.MessageType.MessageError or kind == Enum.MessageType.MessageWarning) and #problems < 20 then
		table.insert(problems, string.sub(text, 1, 200))
	end
end)

-- Texts on the screen, without the ones of hidden parents.
local function texts(root: Instance?): { string }
	local found = {}
	local function walk(object: Instance)
		if (object:IsA("GuiObject") and not object.Visible) or (object:IsA("ScreenGui") and not object.Enabled) then
			return
		end
		if (object:IsA("TextLabel") or object:IsA("TextButton")) and object.Text ~= "" and #found < 60 then
			table.insert(found, object.Text)
		end
		for _, child in object:GetChildren() do
			walk(child)
		end
	end
	if root then
		walk(root)
	end
	return found
end

-- From the spawn into the tower on foot, like somebody who is here for the first time.
local function walkIn(): any
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = humanoid and humanoid.RootPart
	local tower = Workspace:FindFirstChild("Tower")
	local floor = tower and tower:FindFirstChild("Floor1")
	local pad = floor and floor:FindFirstChild("StartPad", true)
	if not humanoid or not root or not pad then
		return "nothing to walk to"
	end
	local from, start = root.Position, os.clock()
	local found, controls = pcall(function()
		return (require :: any)((player :: any).PlayerScripts.PlayerModule):GetControls()
	end)
	if found and controls then
		pcall(controls.Disable, controls)
	end
	local driver = RunService.PreAnimation:Connect(function()
		local way = (pad.Position - root.Position) * Vector3.new(1, 0, 1)
		humanoid:Move(if way.Magnitude > 2 then way.Unit else Vector3.zero, false)
	end)
	while os.clock() - start < 7 and ((pad.Position - root.Position) * Vector3.new(1, 0, 1)).Magnitude > 3 do
		task.wait(0.1)
	end
	driver:Disconnect()
	humanoid:Move(Vector3.zero, false)
	if found and controls then
		pcall(controls.Enable, controls)
	end
	return {
		seconds = math.round((os.clock() - start) * 10) / 10,
		walked = math.round((root.Position - from).Magnitude),
		left = math.round((pad.Position - root.Position).Magnitude),
		inTower = player:GetAttribute("WT_InTower"),
	}
end

ask.OnClientInvoke = function(what: string, _value: any): any
	local gui = player:WaitForChild("PlayerGui")
	if what == "look" then
		local glow = gui:FindFirstChild("WT_NextStep")
		local part = if glow and glow.Enabled then glow.Adornee else nil
		local others, count = {}, 0
		for _, other in Players:GetPlayers() do
			local character = other.Character
			count += 1
			others[if other == player then "me" else `other{count}`] = {
				ghostLook = character ~= nil and character:FindFirstChild("WT_GhostLook") ~= nil,
				floor = other:GetAttribute("WT_Floor"),
				current = other:GetAttribute("WT_Current"),
			}
		end
		local windows = gui:FindFirstChild("WT_Windows")
		local result = windows and windows:FindFirstChild("Result", true)
		local alone = result and result:FindFirstChild("Alone", true)
		return {
			cameraZ = math.round(Workspace.CurrentCamera.CFrame.LookVector.Z * 100) / 100,
			next = if part then `{(part.Parent :: Instance).Name} {part.Name} {part:GetAttribute("Step") or ""}` else "none",
			players = others,
			hud = texts(gui:FindFirstChild("WT_Hud")),
			result = if result and result.Visible then texts(result) else "closed",
			alone = alone ~= nil and alone.Visible,
		}
	elseif what == "effects" then
		local hook = player:FindFirstChild("WT_FxDebug")
		return if hook then hook:Invoke("state").received else "no hook"
	elseif what == "walk" then
		return walkIn()
	elseif what == "move" then
		local hook = player:FindFirstChild("WT_MoveDebug")
		if not hook then
			return "no hook"
		end
		local first = hook:Invoke("fire", "Jump")
		task.wait(0.3)
		local second = hook:Invoke("fire", "Jump")
		task.wait(0.2)
		return { first, second, hook:Invoke("fire", "Dash") }
	elseif what == "problems" then
		return problems
	elseif what == "leave" then
		task.delay(0.5, function()
			if StudioTestService:CanLeaveTest() then
				StudioTestService:LeaveTest()
			end
		end)
		return true
	end
	return nil
end
