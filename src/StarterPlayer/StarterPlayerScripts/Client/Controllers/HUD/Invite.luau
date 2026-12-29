--!strict
-- Friend invite. Opens the Roblox invite window, only when a button is pressed.
-- Where Roblox does not allow invites the buttons are never made.

local Players = game:GetService("Players")
local SocialService = game:GetService("SocialService")

local HUD = script.Parent
local Tokens = require(HUD.Tokens)
local UiKit = require(HUD.UiKit)

local POLL = 0.1
local WIDTH, PILL = 92, 34 -- button in a window header; the pressable area is a full touch target

local answer: boolean? = nil
local asking = false
local builders: { () -> () } = {} -- buttons that wait for the answer
local buttons = 0

local Invite = {}

-- Asks Roblox once. Yields the first time.
function Invite.available(): boolean
	if answer == nil and not asking then
		asking = true
		local player = Players.LocalPlayer
		local ok, can = pcall(function(): boolean
			return player ~= nil and SocialService:CanSendGameInviteAsync(player)
		end)
		if answer == nil then
			answer = ok and can == true
		end
	end
	while answer == nil do
		task.wait(POLL)
	end
	return answer == true
end

function Invite.prompt()
	if answer ~= true then
		return
	end
	local ok, err = pcall(function()
		SocialService:PromptGameInvite(Players.LocalPlayer)
	end)
	if not ok then
		warn(`[Invite] prompt failed: {err}`)
	end
end

local function buildWaiting()
	local list = builders
	builders = {}
	for _, build in list do
		buttons += 1
		build()
	end
end

-- Runs `build` (which makes one button) as soon as invites are known to work, or never.
function Invite.whenAvailable(build: () -> ())
	table.insert(builders, build)
	task.spawn(function()
		if Invite.available() then
			buildWaiting()
		end
	end)
end

-- Small button for the header of a window.
function Invite.headerButton(header: Frame)
	local button = UiKit.button(header, {
		text = "초대",
		icon = "invite",
		quiet = true,
		onClick = Invite.prompt,
		props = { Name = "Invite", Size = UDim2.fromOffset(WIDTH, Tokens.Touch), BackgroundTransparency = 1 },
	})
	local pill = UiKit.make("Frame", {
		Name = "Pill",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 0, 0, PILL),
		BackgroundColor3 = Tokens.Color.Sand,
		ZIndex = 0,
	}, button.root)
	UiKit.round(pill, PILL / 2)
end

function Invite.state(): { available: boolean, asked: boolean, buttons: number }
	return { available = answer == true, asked = answer ~= nil, buttons = buttons }
end

-- Studio only (through Controllers.Boards.debug): shows the buttons where Studio says no.
function Invite.force()
	answer = true
	buildWaiting()
end

return Invite
