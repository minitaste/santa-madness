--!strict
--[[
	UIController.luau
	Manages the persistent Top Profile Bar (Candy Canes, Level/XP, Equipped Title),
	Active Neighborhood Round HUD (Houses Cleared, Score, Chaos Meter, Timer),
	Toast Notifications / Comedic Reaction Feed, and the End-of-Round Tally Screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local CutsceneController = require(script.Parent:WaitForChild("CutsceneController"))

local UIController = {}

type PendingTallyData = {
	State: Types.MatchState,
	Reward: Types.RewardResult,
	Config: Types.MatchConfig,
}
local pendingTally: PendingTallyData? = nil

local screenGui: ScreenGui
local canesLabel: TextLabel
local levelLabel: TextLabel
local titleBadgeLabel: TextLabel

local matchHudFrame: Frame
local matchHudStroke: UIStroke
local housesProgressLabel: TextLabel
local scoreValueLabel: TextLabel
local chaosValueLabel: TextLabel
local timerValueLabel: TextLabel
local noiseFillFrame: Frame
local noiseValueLabel: TextLabel
local noiseStrikesLabel: TextLabel
local noiseBarStroke: UIStroke
local noiseStrikesStroke: UIStroke
local noiseCalloutLabel: TextLabel
local noiseHighlightThread: thread? = nil
local backToLobbyButton: TextButton
local busTicketsBadge: TextLabel
local dogBiscuitsBadge: TextLabel
local noiseResetBoostBtn: TextButton
local timeFreezeBoostBtn: TextButton
local sleighDashPill: TextLabel
local toastLabel: TextLabel

local tallyModal: Frame
local tallyStroke: UIStroke
local tallyHeader: TextLabel
local tallyGradeLabel: TextLabel
local tallyStatsLabel: TextLabel
local tallyRewardsLabel: TextLabel
local tallyUnlocksLabel: TextLabel

local activeMatchId: string? = nil

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
	return stroke
end

local function formatClock(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	local mins = math.floor(clamped / 60)
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

function UIController:ShowToast(message: string, color: Color3?)
	if not toastLabel then
		return
	end
	toastLabel.Text = message
	toastLabel.TextColor3 = color or Color3.fromRGB(255, 240, 140)
	toastLabel.Visible = true

	local currentText = message
	task.delay(4.2, function()
		if toastLabel and toastLabel.Text == currentText then
			toastLabel.Visible = false
		end
	end)
end

function UIController:IsPlayerInActiveMatch(): boolean
	return activeMatchId ~= nil
end

function UIController:SetNoiseHudHighlight(enabled: boolean)
	if noiseHighlightThread then
		task.cancel(noiseHighlightThread)
		noiseHighlightThread = nil
	end

	if not noiseCalloutLabel then
		return
	end

	noiseCalloutLabel.Visible = enabled
	if not enabled then
		if noiseBarStroke then
			noiseBarStroke.Color = Color3.fromRGB(85, 110, 148)
			noiseBarStroke.Thickness = 1.5
		end
		if noiseStrikesStroke then
			noiseStrikesStroke.Color = Color3.fromRGB(245, 185, 70)
			noiseStrikesStroke.Thickness = 1.2
		end
		return
	end

	noiseHighlightThread = task.spawn(function()
		local bright = true
		while noiseCalloutLabel and noiseCalloutLabel.Visible do
			if noiseBarStroke then
				noiseBarStroke.Color = if bright
					then Color3.fromRGB(255, 225, 70)
					else Color3.fromRGB(255, 140, 45)
				noiseBarStroke.Thickness = if bright then 3.5 else 2.2
			end
			if noiseStrikesStroke then
				noiseStrikesStroke.Color = if bright
					then Color3.fromRGB(255, 225, 70)
					else Color3.fromRGB(255, 140, 45)
				noiseStrikesStroke.Thickness = if bright then 3.2 else 2.0
			end
			bright = not bright
			task.wait(0.35)
		end
	end)
end

function UIController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SantaSquadMainHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	-- 1. Top-Left Persistent Player Profile Bar
	local profileBar = Instance.new("Frame")
	profileBar.Name = "ProfileBar"
	profileBar.Size = UDim2.fromOffset(370, 52)
	profileBar.Position = UDim2.fromOffset(18, 52)
	profileBar.BackgroundColor3 = Color3.fromRGB(20, 28, 45)
	profileBar.BackgroundTransparency = 0.12
	profileBar.Parent = screenGui
	addCorner(profileBar, 12)
	addStroke(profileBar, Color3.fromRGB(245, 200, 75), 2)

	canesLabel = Instance.new("TextLabel")
	canesLabel.Size = UDim2.new(0.38, -8, 0.55, 0)
	canesLabel.Position = UDim2.fromOffset(12, 4)
	canesLabel.BackgroundTransparency = 1
	canesLabel.Font = Enum.Font.FredokaOne
	canesLabel.TextColor3 = Color3.fromRGB(255, 115, 130)
	canesLabel.TextSize = 18
	canesLabel.TextXAlignment = Enum.TextXAlignment.Left
	canesLabel.Text = "🍬 100 Canes"
	canesLabel.Parent = profileBar

	levelLabel = Instance.new("TextLabel")
	levelLabel.Size = UDim2.new(0.6, -12, 0.55, 0)
	levelLabel.Position = UDim2.new(0.38, 0, 0, 4)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = Enum.Font.GothamBold
	levelLabel.TextColor3 = Color3.fromRGB(130, 235, 255)
	levelLabel.TextSize = 15
	levelLabel.TextXAlignment = Enum.TextXAlignment.Right
	levelLabel.Text = "Lv. 1 • 0 XP"
	levelLabel.Parent = profileBar

	titleBadgeLabel = Instance.new("TextLabel")
	titleBadgeLabel.Size = UDim2.new(1, -24, 0.4, 0)
	titleBadgeLabel.Position = UDim2.fromOffset(12, 29)
	titleBadgeLabel.BackgroundTransparency = 1
	titleBadgeLabel.Font = Enum.Font.GothamMedium
	titleBadgeLabel.TextColor3 = Color3.fromRGB(255, 225, 130)
	titleBadgeLabel.TextSize = 13
	titleBadgeLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleBadgeLabel.Text = "🎖️ Title: Rookie Elf | Skin: Classic Red Coat"
	titleBadgeLabel.Parent = profileBar

	-- 2. Top-Center Active Match Round HUD
	matchHudFrame = Instance.new("Frame")
	matchHudFrame.Name = "MatchHUD"
	matchHudFrame.Size = UDim2.fromOffset(580, 112)
	matchHudFrame.AnchorPoint = Vector2.new(0.5, 0)
	matchHudFrame.Position = UDim2.new(0.5, 0, 0, 48)
	matchHudFrame.BackgroundColor3 = Color3.fromRGB(18, 26, 42)
	matchHudFrame.BackgroundTransparency = 0.08
	matchHudFrame.Visible = false
	matchHudFrame.Parent = screenGui
	addCorner(matchHudFrame, 14)
	matchHudStroke = addStroke(matchHudFrame, Color3.fromRGB(95, 215, 255), 2.5)

	housesProgressLabel = Instance.new("TextLabel")
	housesProgressLabel.Size = UDim2.new(0.35, -10, 0, 32)
	housesProgressLabel.Position = UDim2.fromOffset(14, 6)
	housesProgressLabel.BackgroundTransparency = 1
	housesProgressLabel.Font = Enum.Font.FredokaOne
	housesProgressLabel.TextColor3 = Color3.fromRGB(115, 255, 155)
	housesProgressLabel.TextSize = 19
	housesProgressLabel.TextXAlignment = Enum.TextXAlignment.Left
	housesProgressLabel.Text = "🏠 Houses: 0 / 4"
	housesProgressLabel.Parent = matchHudFrame

	timerValueLabel = Instance.new("TextLabel")
	timerValueLabel.Size = UDim2.new(0.3, 0, 0, 34)
	timerValueLabel.Position = UDim2.new(0.35, 0, 0, 4)
	timerValueLabel.BackgroundTransparency = 1
	timerValueLabel.Font = Enum.Font.FredokaOne
	timerValueLabel.TextColor3 = Color3.fromRGB(255, 235, 110)
	timerValueLabel.TextSize = 24
	timerValueLabel.Text = "⏱️ 04:00"
	timerValueLabel.Parent = matchHudFrame

	scoreValueLabel = Instance.new("TextLabel")
	scoreValueLabel.Size = UDim2.new(0.35, -14, 0, 32)
	scoreValueLabel.Position = UDim2.new(0.65, 0, 0, 6)
	scoreValueLabel.BackgroundTransparency = 1
	scoreValueLabel.Font = Enum.Font.FredokaOne
	scoreValueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	scoreValueLabel.TextSize = 18
	scoreValueLabel.TextXAlignment = Enum.TextXAlignment.Right
	scoreValueLabel.Text = "⭐ Score: 0"
	scoreValueLabel.Parent = matchHudFrame

	chaosValueLabel = Instance.new("TextLabel")
	chaosValueLabel.Size = UDim2.new(1, -28, 0, 22)
	chaosValueLabel.Position = UDim2.fromOffset(14, 40)
	chaosValueLabel.BackgroundTransparency = 1
	chaosValueLabel.Font = Enum.Font.GothamBold
	chaosValueLabel.TextColor3 = Color3.fromRGB(255, 130, 85)
	chaosValueLabel.TextSize = 13
	chaosValueLabel.Text = "🔥 Chaos Points: 0  |  🧑 NPCs Judged: 0 / 8"
	chaosValueLabel.Parent = matchHudFrame

	-- Noise Meter Bar & 3-Strike Indicator Row
	local noiseBarBg = Instance.new("Frame")
	noiseBarBg.Name = "NoiseBarBackground"
	noiseBarBg.Size = UDim2.new(0.56, 0, 0, 24)
	noiseBarBg.Position = UDim2.fromOffset(14, 74)
	noiseBarBg.BackgroundColor3 = Color3.fromRGB(32, 42, 62)
	noiseBarBg.ClipsDescendants = true
	noiseBarBg.Parent = matchHudFrame
	addCorner(noiseBarBg, 8)
	noiseBarStroke = addStroke(noiseBarBg, Color3.fromRGB(85, 110, 148), 1.5)

	noiseFillFrame = Instance.new("Frame")
	noiseFillFrame.Name = "NoiseFill"
	noiseFillFrame.Size = UDim2.fromScale(0, 1)
	noiseFillFrame.BackgroundColor3 = Color3.fromRGB(70, 215, 125)
	noiseFillFrame.BorderSizePixel = 0
	noiseFillFrame.Parent = noiseBarBg
	addCorner(noiseFillFrame, 8)

	noiseValueLabel = Instance.new("TextLabel")
	noiseValueLabel.Size = UDim2.fromScale(1, 1)
	noiseValueLabel.BackgroundTransparency = 1
	noiseValueLabel.Font = Enum.Font.GothamBold
	noiseValueLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	noiseValueLabel.TextSize = 13
	noiseValueLabel.Text = "🔊 NOISE: 0% (QUIET)"
	noiseValueLabel.ZIndex = 2
	noiseValueLabel.Parent = noiseBarBg

	noiseStrikesLabel = Instance.new("TextLabel")
	noiseStrikesLabel.Name = "NoiseStrikesLabel"
	noiseStrikesLabel.Size = UDim2.new(0.41, -18, 0, 26)
	noiseStrikesLabel.Position = UDim2.new(0.59, 4, 0, 73)
	noiseStrikesLabel.BackgroundColor3 = Color3.fromRGB(32, 40, 60)
	noiseStrikesLabel.Font = Enum.Font.FredokaOne
	noiseStrikesLabel.TextColor3 = Color3.fromRGB(230, 245, 255)
	noiseStrikesLabel.TextSize = 15
	noiseStrikesLabel.Text = "🔔 STRIKES: ⚪⚪⚪ (0/3)"
	noiseStrikesLabel.Parent = matchHudFrame
	addCorner(noiseStrikesLabel, 8)
	noiseStrikesStroke = addStroke(noiseStrikesLabel, Color3.fromRGB(245, 185, 70), 1.2)

	noiseCalloutLabel = Instance.new("TextLabel")
	noiseCalloutLabel.Name = "TutorialNoiseCallout"
	noiseCalloutLabel.Size = UDim2.new(1, -28, 0, 26)
	noiseCalloutLabel.Position = UDim2.fromOffset(14, 116)
	noiseCalloutLabel.BackgroundColor3 = Color3.fromRGB(255, 200, 55)
	noiseCalloutLabel.Font = Enum.Font.FredokaOne
	noiseCalloutLabel.TextColor3 = Color3.fromRGB(28, 22, 10)
	noiseCalloutLabel.TextSize = 14
	noiseCalloutLabel.Text = "⬆️ WATCH YOUR NOISE METER & 3 STRIKES! (Stand still to cool down)"
	noiseCalloutLabel.Visible = false
	noiseCalloutLabel.ZIndex = 5
	noiseCalloutLabel.Parent = matchHudFrame
	addCorner(noiseCalloutLabel, 8)
	addStroke(noiseCalloutLabel, Color3.fromRGB(255, 245, 190), 2)

	-- 2b. Top-Right "Back to Lobby" Button (visible during active matches)
	backToLobbyButton = Instance.new("TextButton")
	backToLobbyButton.Name = "BackToLobbyButton"
	backToLobbyButton.Size = UDim2.fromOffset(172, 46)
	backToLobbyButton.AnchorPoint = Vector2.new(1, 0)
	backToLobbyButton.Position = UDim2.new(1, -18, 0, 52)
	backToLobbyButton.BackgroundColor3 = Color3.fromRGB(185, 50, 62)
	backToLobbyButton.Font = Enum.Font.FredokaOne
	backToLobbyButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	backToLobbyButton.TextSize = 16
	backToLobbyButton.Text = "🏠 Back to Lobby"
	backToLobbyButton.Visible = false
	backToLobbyButton.Parent = screenGui
	addCorner(backToLobbyButton, 12)
	addStroke(backToLobbyButton, Color3.fromRGB(255, 210, 85), 2)

	backToLobbyButton.Activated:Connect(function()
		Network.FireServer("ReturnToLobby")
	end)

	-- 2c. Patrol Removal Bus Tickets Badge (shown during active match when player owns >= 1 ticket)
	busTicketsBadge = Instance.new("TextLabel")
	busTicketsBadge.Name = "BusTicketsBadge"
	busTicketsBadge.Size = UDim2.fromOffset(220, 36)
	busTicketsBadge.AnchorPoint = Vector2.new(1, 0)
	busTicketsBadge.Position = UDim2.new(1, -18, 0, 106)
	busTicketsBadge.BackgroundColor3 = Color3.fromRGB(28, 38, 62)
	busTicketsBadge.BackgroundTransparency = 0.08
	busTicketsBadge.Font = Enum.Font.FredokaOne
	busTicketsBadge.TextColor3 = Color3.fromRGB(255, 220, 85)
	busTicketsBadge.TextSize = 14
	busTicketsBadge.Text = "🚌 Bus Tickets: 0 [E on Patrol]"
	busTicketsBadge.Visible = false
	busTicketsBadge.Parent = screenGui
	addCorner(busTicketsBadge, 10)
	addStroke(busTicketsBadge, Color3.fromRGB(255, 195, 55), 2)

	-- 2d. Sleepy Dog Biscuits Badge (shown during active match when player owns >= 1 biscuit)
	dogBiscuitsBadge = Instance.new("TextLabel")
	dogBiscuitsBadge.Name = "DogBiscuitsBadge"
	dogBiscuitsBadge.Size = UDim2.fromOffset(220, 34)
	dogBiscuitsBadge.AnchorPoint = Vector2.new(1, 0)
	dogBiscuitsBadge.Position = UDim2.new(1, -18, 0, 148)
	dogBiscuitsBadge.BackgroundColor3 = Color3.fromRGB(28, 38, 62)
	dogBiscuitsBadge.BackgroundTransparency = 0.08
	dogBiscuitsBadge.Font = Enum.Font.FredokaOne
	dogBiscuitsBadge.TextColor3 = Color3.fromRGB(245, 185, 115)
	dogBiscuitsBadge.TextSize = 14
	dogBiscuitsBadge.Text = "🦴 Biscuits: 0 [E on Dog]"
	dogBiscuitsBadge.Visible = false
	dogBiscuitsBadge.Parent = screenGui
	addCorner(dogBiscuitsBadge, 10)
	addStroke(dogBiscuitsBadge, Color3.fromRGB(235, 165, 95), 2)

	-- 2e. Contextual In-Match Squad Boost Buttons (Robux DevProducts)
	noiseResetBoostBtn = Instance.new("TextButton")
	noiseResetBoostBtn.Name = "NoiseResetBoostBtn"
	noiseResetBoostBtn.Size = UDim2.fromOffset(220, 38)
	noiseResetBoostBtn.AnchorPoint = Vector2.new(1, 0)
	noiseResetBoostBtn.Position = UDim2.new(1, -18, 0, 190)
	noiseResetBoostBtn.BackgroundColor3 = Color3.fromRGB(32, 155, 105)
	noiseResetBoostBtn.Font = Enum.Font.FredokaOne
	noiseResetBoostBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	noiseResetBoostBtn.TextSize = 14
	noiseResetBoostBtn.Text = "🔇 Clear Noise • 49 R$"
	noiseResetBoostBtn.Visible = false
	noiseResetBoostBtn.Parent = screenGui
	addCorner(noiseResetBoostBtn, 10)
	addStroke(noiseResetBoostBtn, Color3.fromRGB(150, 255, 195), 2)
	noiseResetBoostBtn.Activated:Connect(function()
		Network.FireServer("MonetizationAction", "DevProduct", "SquadNoiseReset")
	end)

	timeFreezeBoostBtn = Instance.new("TextButton")
	timeFreezeBoostBtn.Name = "TimeFreezeBoostBtn"
	timeFreezeBoostBtn.Size = UDim2.fromOffset(220, 38)
	timeFreezeBoostBtn.AnchorPoint = Vector2.new(1, 0)
	timeFreezeBoostBtn.Position = UDim2.new(1, -18, 0, 234)
	timeFreezeBoostBtn.BackgroundColor3 = Color3.fromRGB(45, 130, 215)
	timeFreezeBoostBtn.Font = Enum.Font.FredokaOne
	timeFreezeBoostBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	timeFreezeBoostBtn.TextSize = 14
	timeFreezeBoostBtn.Text = "⏱️ +60s Magic Clock • 49 R$"
	timeFreezeBoostBtn.Visible = false
	timeFreezeBoostBtn.Parent = screenGui
	addCorner(timeFreezeBoostBtn, 10)
	addStroke(timeFreezeBoostBtn, Color3.fromRGB(165, 225, 255), 2)
	timeFreezeBoostBtn.Activated:Connect(function()
		Network.FireServer("MonetizationAction", "DevProduct", "SquadTimeFreeze")
	end)

	-- 2f. Active Skill Indicator for Hyper Sleigh Dash ([Q])
	sleighDashPill = Instance.new("TextLabel")
	sleighDashPill.Name = "SleighDashPill"
	sleighDashPill.Size = UDim2.fromOffset(186, 36)
	sleighDashPill.AnchorPoint = Vector2.new(1, 1)
	sleighDashPill.Position = UDim2.new(1, -18, 1, -20)
	sleighDashPill.BackgroundColor3 = Color3.fromRGB(22, 42, 68)
	sleighDashPill.BackgroundTransparency = 0.08
	sleighDashPill.Font = Enum.Font.FredokaOne
	sleighDashPill.TextColor3 = Color3.fromRGB(115, 240, 255)
	sleighDashPill.TextSize = 14
	sleighDashPill.Text = "⚡ [Q] Sleigh Dash Ready"
	sleighDashPill.Visible = false
	sleighDashPill.Parent = screenGui
	addCorner(sleighDashPill, 10)
	addStroke(sleighDashPill, Color3.fromRGB(85, 230, 255), 2)

	-- 3. Center-Top Reaction / Hazard Toast Banner
	toastLabel = Instance.new("TextLabel")
	toastLabel.Name = "ToastBanner"
	toastLabel.Size = UDim2.fromOffset(640, 44)
	toastLabel.AnchorPoint = Vector2.new(0.5, 0)
	toastLabel.Position = UDim2.new(0.5, 0, 0, 168)
	toastLabel.BackgroundColor3 = Color3.fromRGB(22, 30, 48)
	toastLabel.BackgroundTransparency = 0.08
	toastLabel.Font = Enum.Font.GothamBold
	toastLabel.TextColor3 = Color3.fromRGB(255, 235, 120)
	toastLabel.TextSize = 16
	toastLabel.Visible = false
	toastLabel.Parent = screenGui
	addCorner(toastLabel, 10)
	addStroke(toastLabel, Color3.fromRGB(255, 195, 70), 1.5)

	-- 4. End-of-Round Tally Screen Modal
	tallyModal = Instance.new("Frame")
	tallyModal.Name = "EndOfRoundTallyModal"
	tallyModal.Size = UDim2.fromOffset(540, 440)
	tallyModal.AnchorPoint = Vector2.new(0.5, 0.5)
	tallyModal.Position = UDim2.fromScale(0.5, 0.5)
	tallyModal.BackgroundColor3 = Color3.fromRGB(20, 28, 46)
	tallyModal.Visible = false
	tallyModal.Parent = screenGui
	addCorner(tallyModal, 18)
	tallyStroke = addStroke(tallyModal, Color3.fromRGB(255, 210, 75), 3)

	tallyHeader = Instance.new("TextLabel")
	tallyHeader.Size = UDim2.new(1, -24, 0, 44)
	tallyHeader.Position = UDim2.fromOffset(12, 12)
	tallyHeader.BackgroundTransparency = 1
	tallyHeader.Font = Enum.Font.FredokaOne
	tallyHeader.TextColor3 = Color3.fromRGB(255, 225, 95)
	tallyHeader.TextSize = 27
	tallyHeader.Text = "🎄 NEIGHBORHOOD ROUND COMPLETE! 🎄"
	tallyHeader.Parent = tallyModal

	tallyGradeLabel = Instance.new("TextLabel")
	tallyGradeLabel.Size = UDim2.new(1, -24, 0, 56)
	tallyGradeLabel.Position = UDim2.fromOffset(12, 58)
	tallyGradeLabel.BackgroundTransparency = 1
	tallyGradeLabel.Font = Enum.Font.FredokaOne
	tallyGradeLabel.TextColor3 = Color3.fromRGB(95, 255, 145)
	tallyGradeLabel.TextSize = 40
	tallyGradeLabel.Text = "GRADE: S"
	tallyGradeLabel.Parent = tallyModal

	tallyStatsLabel = Instance.new("TextLabel")
	tallyStatsLabel.Size = UDim2.new(1, -40, 0, 140)
	tallyStatsLabel.Position = UDim2.fromOffset(20, 118)
	tallyStatsLabel.BackgroundTransparency = 1
	tallyStatsLabel.Font = Enum.Font.GothamMedium
	tallyStatsLabel.TextColor3 = Color3.fromRGB(225, 240, 255)
	tallyStatsLabel.TextSize = 16
	tallyStatsLabel.TextYAlignment = Enum.TextYAlignment.Top
	tallyStatsLabel.Text = ""
	tallyStatsLabel.Parent = tallyModal

	tallyRewardsLabel = Instance.new("TextLabel")
	tallyRewardsLabel.Size = UDim2.new(1, -40, 0, 54)
	tallyRewardsLabel.Position = UDim2.fromOffset(20, 266)
	tallyRewardsLabel.BackgroundColor3 = Color3.fromRGB(32, 46, 72)
	tallyRewardsLabel.Font = Enum.Font.FredokaOne
	tallyRewardsLabel.TextColor3 = Color3.fromRGB(255, 220, 95)
	tallyRewardsLabel.TextSize = 22
	tallyRewardsLabel.Text = "+120 Candy Canes   |   +250 XP"
	tallyRewardsLabel.Parent = tallyModal
	addCorner(tallyRewardsLabel, 10)

	tallyUnlocksLabel = Instance.new("TextLabel")
	tallyUnlocksLabel.Size = UDim2.new(1, -40, 0, 36)
	tallyUnlocksLabel.Position = UDim2.fromOffset(20, 326)
	tallyUnlocksLabel.BackgroundTransparency = 1
	tallyUnlocksLabel.Font = Enum.Font.GothamBold
	tallyUnlocksLabel.TextColor3 = Color3.fromRGB(130, 255, 180)
	tallyUnlocksLabel.TextSize = 14
	tallyUnlocksLabel.Text = ""
	tallyUnlocksLabel.Parent = tallyModal

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(200, 40)
	closeBtn.AnchorPoint = Vector2.new(0.5, 1)
	closeBtn.Position = UDim2.new(0.5, 0, 1, -14)
	closeBtn.BackgroundColor3 = Color3.fromRGB(60, 195, 115)
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextSize = 18
	closeBtn.Text = "Back to North Pole Lobby"
	closeBtn.Parent = tallyModal
	addCorner(closeBtn, 10)

	closeBtn.Activated:Connect(function()
		tallyModal.Visible = false
		Network.FireServer("ReturnToLobby")
	end)
end

function UIController:UpdateProfileHUD(profile: Types.PlayerProfile)
	if not canesLabel then
		return
	end
	local isVIP = profile.OwnedGamePasses and profile.OwnedGamePasses.VIPNorthPolePass == true
	local vipTag = if isVIP then "👑 [VIP] " else ""
	canesLabel.Text = string.format("%s🍬 %d Canes", vipTag, profile.CandyCanes)
	levelLabel.Text = string.format("Lv. %d • %d XP", profile.Level, profile.XP)

	local perksList = profile.EquippedPerks or {}
	local perkSuffix = if #perksList > 0
		then "  |  ⚡ " .. table.concat(perksList, " + ")
		elseif profile.EquippedPerk and profile.EquippedPerk ~= "" then "  |  ⚡ " .. profile.EquippedPerk
		else ""
	titleBadgeLabel.Text = string.format("🎖️ %s  |  🧥 %s%s", profile.EquippedTitle, profile.EquippedSkin, perkSuffix)

	if sleighDashPill then
		local hasDash = false
		for _, p in ipairs(perksList) do
			if p == "HyperSleighDash" then
				hasDash = true
				break
			end
		end
		sleighDashPill.Visible = hasDash
	end
end

local function refreshConsumableBadges()
	if busTicketsBadge then
		local count = tonumber(LocalPlayer:GetAttribute("Consumable_PatrolBusPass")) or 0
		local isVIP = LocalPlayer:GetAttribute("IsVIP") == true
		if isVIP and count == 0 then
			busTicketsBadge.Text = "👑🚌 VIP Free Bus [E on Patrol]"
		else
			busTicketsBadge.Text = string.format("🚌 Bus Tickets: %d [E on Patrol]", count)
		end
		busTicketsBadge.Visible = (activeMatchId ~= nil) and (count > 0 or isVIP)
	end
	if dogBiscuitsBadge then
		local count = tonumber(LocalPlayer:GetAttribute("Consumable_DogBiscuit")) or 0
		dogBiscuitsBadge.Text = string.format("🦴 Biscuits: %d [E on Dog]", count)
		dogBiscuitsBadge.Visible = (activeMatchId ~= nil) and (count > 0)
	end
end

function UIController:UpdateMatchHUD(state: Types.MatchState, config: Types.MatchConfig)
	if state.Status == "IntroCutscene" then
		activeMatchId = state.MatchId
		matchHudFrame.Visible = false
		backToLobbyButton.Visible = false
		tallyModal.Visible = false
		pendingTally = nil
		self:SetNoiseHudHighlight(false)
		return
	end

	if state.Status == "Active" then
		activeMatchId = state.MatchId
		matchHudFrame.Visible = true
		backToLobbyButton.Visible = true
		refreshConsumableBadges()
		tallyModal.Visible = false
		pendingTally = nil

		local remaining = math.max(0, config.TimeLimitSeconds - state.ElapsedTime)
		housesProgressLabel.Text = string.format("🏠 Houses: %d / %d", state.CurrentHouse, state.TotalHouses)
		timerValueLabel.Text = string.format("⏱️ %s", formatClock(remaining))
		scoreValueLabel.Text = string.format("⭐ Score: %d", state.Score)
		chaosValueLabel.Text = string.format(
			"🔥 Chaos: %d  |  ✅ Nice Honored: %d  |  ☄️ Naughty Punished: %d  |  🧑 NPCs: %d/%d",
			state.ChaosPoints,
			state.NiceDeedsHonored,
			state.NaughtyPunishmentsDealt,
			state.ResolvedNPCs,
			state.TotalNPCs
		)

		-- Update Noise Meter Bar & 3-Strike Badges
		local maxNoise = math.max(1, state.MaxNoiseLevel or 100)
		local noisePct = math.clamp((state.NoiseLevel or 0) / maxNoise, 0, 1)
		local noiseInt = math.floor(noisePct * 100 + 0.5)
		local barColor = if noiseInt >= 75
			then Color3.fromRGB(235, 55, 55)
			elseif noiseInt >= 45 then Color3.fromRGB(245, 165, 45)
			else Color3.fromRGB(65, 205, 115)

		TweenService:Create(
			noiseFillFrame,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(noisePct, 1), BackgroundColor3 = barColor }
		):Play()

		local noiseStatus = if noiseInt >= 75
			then "DANGER!"
			elseif noiseInt >= 45 then "LOUD"
			else "QUIET"
		noiseValueLabel.Text = string.format("🔊 NOISE: %d%% (%s)", noiseInt, noiseStatus)

		local strikes = state.NoiseStrikes or 0
		local maxStrikes = state.MaxNoiseStrikes or 3
		local pips = {}
		for s = 1, maxStrikes do
			table.insert(pips, if s <= strikes then "🔴" else "⚪")
		end
		noiseStrikesLabel.Text = string.format(
			"%s STRIKES: %s (%d/%d)",
			if strikes >= 2 then "🚨" else "🔔",
			table.concat(pips, ""),
			strikes,
			maxStrikes
		)
		noiseStrikesLabel.TextColor3 = if strikes >= 2
			then Color3.fromRGB(255, 110, 110)
			elseif strikes == 1 then Color3.fromRGB(255, 215, 110)
			else Color3.fromRGB(230, 245, 255)

		-- Contextual In-Match Squad Boost buttons (non-intrusive)
		local isTutorial = config.IsTutorial == true
		noiseResetBoostBtn.Visible = (not isTutorial) and (strikes >= 1 or noiseInt >= 60)
		timeFreezeBoostBtn.Visible = (not isTutorial) and (remaining <= 60)
	else
		activeMatchId = nil
		matchHudFrame.Visible = false
		backToLobbyButton.Visible = false
		noiseResetBoostBtn.Visible = false
		timeFreezeBoostBtn.Visible = false
		refreshConsumableBadges()
		self:SetNoiseHudHighlight(false)
	end
end

function UIController:ShowEndOfRoundTally(
	state: Types.MatchState,
	reward: Types.RewardResult,
	config: Types.MatchConfig
)
	activeMatchId = nil
	matchHudFrame.Visible = false
	backToLobbyButton.Visible = false
	noiseResetBoostBtn.Visible = false
	timeFreezeBoostBtn.Visible = false
	refreshConsumableBadges()
	tallyModal.Visible = true

	local isFailed = (state.Status == "Failed")
	if isFailed then
		tallyHeader.Text = "🚨 MISSION FAILED — SQUAD BUSTED! 🚨"
		tallyHeader.TextColor3 = Color3.fromRGB(255, 95, 95)
		tallyStroke.Color = Color3.fromRGB(235, 55, 65)
	else
		tallyHeader.Text = "🎄 NEIGHBORHOOD ROUND COMPLETE! 🎄"
		tallyHeader.TextColor3 = Color3.fromRGB(255, 225, 95)
		tallyStroke.Color = Color3.fromRGB(255, 210, 75)
	end

	tallyGradeLabel.Text = string.format("FINAL GRADE: %s", reward.Grade)
	if reward.Grade == "F" then
		tallyGradeLabel.TextColor3 = Color3.fromRGB(255, 75, 80)
	elseif reward.Grade == "CHAOS" then
		tallyGradeLabel.TextColor3 = Color3.fromRGB(255, 105, 65)
	elseif reward.Grade == "S" or reward.Grade == "A" then
		tallyGradeLabel.TextColor3 = Color3.fromRGB(95, 255, 145)
	else
		tallyGradeLabel.TextColor3 = Color3.fromRGB(255, 225, 100)
	end

	local reasonLine = if isFailed and state.FailureReason
		then "⚠️ Reason: " .. state.FailureReason .. "\n"
		else ""

	tallyStatsLabel.Text = string.format(
		"%sHouses Cleared: %d / %d  (%s Difficulty)\n"
			.. "Noise Strikes: %d / %d   |   Nice Honored: %d   |   Naughty Punished: %d\n"
			.. "Chaotic / Wrong Judgments: %d   |   Total Chaos Points: %d\n"
			.. "Order Multiplier: %.2fx   |   Chaos Multiplier: %.2fx\n"
			.. "Time Taken: %s   |   Final Round Score: %d",
		reasonLine,
		state.CurrentHouse,
		state.TotalHouses,
		config.Difficulty,
		state.NoiseStrikes or 0,
		state.MaxNoiseStrikes or 3,
		state.NiceDeedsHonored,
		state.NaughtyPunishmentsDealt,
		state.WrongActionsCount,
		state.ChaosPoints,
		reward.OrderMultiplier,
		reward.ChaosMultiplier,
		formatClock(state.ElapsedTime),
		state.Score
	)

	tallyRewardsLabel.Text = string.format("🍬 +%d Candy Canes     |     ✨ +%d XP", reward.Coins, reward.XP)

	local unlocks: { string } = {}
	for _, t in ipairs(reward.UnlockedTitles) do
		table.insert(unlocks, "🎖️ New Title: " .. t)
	end
	for _, s in ipairs(reward.UnlockedSkins) do
		table.insert(unlocks, "🧥 New Skin: " .. s)
	end

	if #unlocks > 0 then
		tallyUnlocksLabel.Text = table.concat(unlocks, "  •  ")
	elseif isFailed then
		tallyUnlocksLabel.Text = "Returned to North Pole Lobby."
	else
		tallyUnlocksLabel.Text = "Returning squad to North Pole Lobby shortly..."
	end
end

function UIController:Init()
	self:BuildUI()

	Network.OnClientEvent("ProfileUpdated", function(profile: Types.PlayerProfile)
		self:UpdateProfileHUD(profile)
		refreshConsumableBadges()
	end)

	LocalPlayer:GetAttributeChangedSignal("Consumable_PatrolBusPass"):Connect(refreshConsumableBadges)
	LocalPlayer:GetAttributeChangedSignal("Consumable_DogBiscuit"):Connect(refreshConsumableBadges)
	LocalPlayer:GetAttributeChangedSignal("IsVIP"):Connect(refreshConsumableBadges)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState, config: Types.MatchConfig)
		self:UpdateMatchHUD(state, config)
	end)

	CutsceneController:SetOnOutroFinishedCallback(function(_matchId: string)
		if pendingTally then
			local data = pendingTally
			pendingTally = nil
			self:ShowEndOfRoundTally(data.State, data.Reward, data.Config)
		end
	end)

	Network.OnClientEvent(
		"MatchEnded",
		function(state: Types.MatchState, reward: Types.RewardResult, config: Types.MatchConfig)
			if CutsceneController:IsPlayingOutro() then
				activeMatchId = nil
				matchHudFrame.Visible = false
				backToLobbyButton.Visible = false
				noiseResetBoostBtn.Visible = false
				timeFreezeBoostBtn.Visible = false
				refreshConsumableBadges()
				self:SetNoiseHudHighlight(false)
				pendingTally = {
					State = state,
					Reward = reward,
					Config = config,
				}
			else
				pendingTally = nil
				self:ShowEndOfRoundTally(state, reward, config)
			end
		end
	)

	Network.OnClientEvent("HazardAlert", function(alertText: string)
		self:ShowToast(alertText, Color3.fromRGB(255, 110, 90))
	end)

	Network.OnClientEvent("NoiseAlert", function(payload: Types.NoiseAlertPayload)
		if payload.StrikeTriggered then
			if matchHudStroke then
				matchHudStroke.Color = Color3.fromRGB(255, 45, 55)
				task.delay(1.8, function()
					if matchHudStroke and matchHudStroke.Parent then
						matchHudStroke.Color = Color3.fromRGB(95, 215, 255)
					end
				end)
			end
			local strikeMsg = string.format(
				"🚨 NOISE STRIKE %d / %d!! %s",
				payload.NoiseStrikes,
				payload.MaxNoiseStrikes,
				payload.Reason
			)
			self:ShowToast(strikeMsg, Color3.fromRGB(255, 85, 85))
		elseif payload.NoiseDelta >= 20 then
			local spikeMsg = string.format(
				"🔊 LOUD NOISE (+%d%%)! %s (Meter: %d%%)",
				payload.NoiseDelta,
				payload.Reason,
				payload.NoiseLevel
			)
			self:ShowToast(spikeMsg, Color3.fromRGB(255, 195, 85))
		end
	end)

	Network.OnClientEvent("NPCReaction", function(payload: Types.ReactionPayload)
		local eval = payload.Evaluation
		local tag = if eval.MatchedReputation then "✅ ORDER" else "🔥 CHAOS"
		local msg = string.format(
			'%s! %s used %s on %s: "%s" (%+d Score, +%d Chaos)',
			tag,
			payload.ActorName,
			eval.ItemId,
			payload.NPCData.Name,
			eval.ReactionDialogue,
			eval.ScoreDelta,
			eval.ChaosDelta
		)
		local color = if eval.MatchedReputation
			then Color3.fromRGB(125, 255, 165)
			else Color3.fromRGB(255, 165, 95)
		self:ShowToast(msg, color)
	end)
end

function UIController:Start() end

return UIController
