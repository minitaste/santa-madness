--!strict
--[[
	LobbyController.luau
	Manages the Client-side Party Matchmaking UI when a player steps onto a Sleigh Portal
	in the Main Lobby (or clicks Quick-Join Squad):
	- Displays 1-4 Party Members & Ready checkmarks
	- Allows Party Leader to select Level ("Suburban Snowdrift") & Difficulty (Easy / Normal / Hard)
	- Ready / Unready toggle, Leader Force-Launch button, and Leave Party button
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local UIController = require(script.Parent.UIController)

local LobbyController = {}
local partiesByStation: { [string]: Types.PartyState } = {}

local lobbyGui: ScreenGui
local quickJoinBar: Frame
local partyPanel: Frame
local stationHeaderLabel: TextLabel
local levelDetailLabel: TextLabel
local difficultyDetailLabel: TextLabel
local membersListLabel: TextLabel
local countdownBannerLabel: TextLabel
local diffButtonsFrame: Frame
local readyButton: TextButton
local launchNowButton: TextButton

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
end

local function getLocalParty(): Types.PartyState?
	local myId = LocalPlayer.UserId
	for _, party in pairs(partiesByStation) do
		for _, memberId in ipairs(party.Members) do
			if memberId == myId then
				return party
			end
		end
	end
	return nil
end

local function getPlayerDisplayName(userId: number): string
	local plr = Players:GetPlayerByUserId(userId)
	return if plr then plr.DisplayName else string.format("Elf #%d", userId)
end

function LobbyController:RefreshUI()
	if UIController:IsPlayerInActiveMatch() then
		partyPanel.Visible = false
		quickJoinBar.Visible = false
		return
	end

	local myParty = getLocalParty()
	if not myParty then
		partyPanel.Visible = false
		quickJoinBar.Visible = true
		return
	end

	quickJoinBar.Visible = false
	partyPanel.Visible = true

	local isLeader = (myParty.LeaderUserId == LocalPlayer.UserId)
	local isReady = (myParty.ReadyMembers[LocalPlayer.UserId] == true)
	local levelDef = GameConfig.Levels[myParty.LevelId] or GameConfig.Levels.SuburbanSnowdrift
	local diffDef = GameConfig.Difficulties[myParty.Difficulty] or GameConfig.Difficulties.Normal

	stationHeaderLabel.Text = string.format(
		"🛷 %s  (%d / %d SQUAD)",
		string.upper(myParty.StationId),
		#myParty.Members,
		GameConfig.MaxPartySize
	)
	levelDetailLabel.Text = string.format("🗺️ %s", levelDef.DisplayName)
	difficultyDetailLabel.Text = string.format("⚙️ %s — %s", diffDef.DisplayName, diffDef.Description)

	-- Render Member Slots
	local lines: { string } = {}
	for i = 1, GameConfig.MaxPartySize do
		local uid = myParty.Members[i]
		if uid then
			local leaderCrown = if uid == myParty.LeaderUserId then "👑 " else "🧝 "
			local readyStatus = if myParty.ReadyMembers[uid] then "✅ READY" else "⏳ NOT READY"
			table.insert(lines, string.format("%d. %s%s   —   %s", i, leaderCrown, getPlayerDisplayName(uid), readyStatus))
		else
			table.insert(lines, string.format("%d. [ Open Squad Slot — Step on Portal Pad ]", i))
		end
	end
	membersListLabel.Text = table.concat(lines, "\n")

	-- Countdown Banner
	if myParty.CountdownRemaining then
		countdownBannerLabel.Text = string.format("🚀 SLEIGH LAUNCHING IN %d SECONDS!", myParty.CountdownRemaining)
		countdownBannerLabel.TextColor3 = Color3.fromRGB(255, 225, 80)
	else
		countdownBannerLabel.Text = if isLeader
			then "👑 You are Party Leader! Choose Difficulty & Ready Up!"
			else "Waiting for squad members to Ready Up..."
		countdownBannerLabel.TextColor3 = Color3.fromRGB(175, 225, 255)
	end

	diffButtonsFrame.Visible = isLeader
	launchNowButton.Visible = isLeader

	readyButton.Text = if isReady then "✅ READY! (Click to Unready)" else "🎄 READY UP!"
	readyButton.BackgroundColor3 = if isReady
		then Color3.fromRGB(55, 175, 105)
		else Color3.fromRGB(220, 145, 40)
end

function LobbyController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	lobbyGui = Instance.new("ScreenGui")
	lobbyGui.Name = "SantaSquadLobbyUI"
	lobbyGui.ResetOnSpawn = false
	lobbyGui.Parent = playerGui

	-- Quick-Join Squad Bar at bottom when roaming the Lobby
	quickJoinBar = Instance.new("Frame")
	quickJoinBar.Name = "QuickJoinBar"
	quickJoinBar.Size = UDim2.fromOffset(596, 54)
	quickJoinBar.AnchorPoint = Vector2.new(0.5, 1)
	quickJoinBar.Position = UDim2.new(0.5, 0, 1, -22)
	quickJoinBar.BackgroundColor3 = Color3.fromRGB(22, 32, 52)
	quickJoinBar.BackgroundTransparency = 0.08
	quickJoinBar.Parent = lobbyGui
	addCorner(quickJoinBar, 12)
	addStroke(quickJoinBar, Color3.fromRGB(95, 210, 255), 2)

	local joinAlphaBtn = Instance.new("TextButton")
	joinAlphaBtn.Size = UDim2.new(0.34, -8, 0, 38)
	joinAlphaBtn.Position = UDim2.fromOffset(10, 8)
	joinAlphaBtn.BackgroundColor3 = Color3.fromRGB(45, 165, 105)
	joinAlphaBtn.Font = Enum.Font.FredokaOne
	joinAlphaBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	joinAlphaBtn.TextSize = 15
	joinAlphaBtn.Text = "🛷 Portal Alpha"
	joinAlphaBtn.Parent = quickJoinBar
	addCorner(joinAlphaBtn, 8)

	joinAlphaBtn.Activated:Connect(function()
		Network.FireServer("PartyAction", "Join", "Station_1")
	end)

	local joinBravoBtn = Instance.new("TextButton")
	joinBravoBtn.Size = UDim2.new(0.34, -8, 0, 38)
	joinBravoBtn.Position = UDim2.new(0.34, 6, 0, 8)
	joinBravoBtn.BackgroundColor3 = Color3.fromRGB(55, 135, 205)
	joinBravoBtn.Font = Enum.Font.FredokaOne
	joinBravoBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	joinBravoBtn.TextSize = 15
	joinBravoBtn.Text = "🛷 Portal Bravo"
	joinBravoBtn.Parent = quickJoinBar
	addCorner(joinBravoBtn, 8)

	joinBravoBtn.Activated:Connect(function()
		Network.FireServer("PartyAction", "Join", "Station_2")
	end)

	local replayTutorialBtn = Instance.new("TextButton")
	replayTutorialBtn.Size = UDim2.new(0.32, -14, 0, 38)
	replayTutorialBtn.Position = UDim2.new(0.68, 4, 0, 8)
	replayTutorialBtn.BackgroundColor3 = Color3.fromRGB(215, 145, 40)
	replayTutorialBtn.Font = Enum.Font.FredokaOne
	replayTutorialBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	replayTutorialBtn.TextSize = 15
	replayTutorialBtn.Text = "🎓 Replay Tutorial"
	replayTutorialBtn.Parent = quickJoinBar
	addCorner(replayTutorialBtn, 8)

	replayTutorialBtn.Activated:Connect(function()
		Network.FireServer("TutorialAction", "Replay")
	end)

	-- Active Party Matchmaking Control Panel
	partyPanel = Instance.new("Frame")
	partyPanel.Name = "PartyMatchmakingPanel"
	partyPanel.Size = UDim2.fromOffset(500, 338)
	partyPanel.AnchorPoint = Vector2.new(0.5, 1)
	partyPanel.Position = UDim2.new(0.5, 0, 1, -18)
	partyPanel.BackgroundColor3 = Color3.fromRGB(18, 26, 44)
	partyPanel.BackgroundTransparency = 0.06
	partyPanel.Visible = false
	partyPanel.Parent = lobbyGui
	addCorner(partyPanel, 16)
	addStroke(partyPanel, Color3.fromRGB(255, 210, 85), 2.5)

	stationHeaderLabel = Instance.new("TextLabel")
	stationHeaderLabel.Size = UDim2.new(1, -24, 0, 32)
	stationHeaderLabel.Position = UDim2.fromOffset(12, 10)
	stationHeaderLabel.BackgroundTransparency = 1
	stationHeaderLabel.Font = Enum.Font.FredokaOne
	stationHeaderLabel.TextColor3 = Color3.fromRGB(255, 225, 90)
	stationHeaderLabel.TextSize = 22
	stationHeaderLabel.Text = "🛷 SLEIGH PORTAL ALPHA (1/4 SQUAD)"
	stationHeaderLabel.Parent = partyPanel

	levelDetailLabel = Instance.new("TextLabel")
	levelDetailLabel.Size = UDim2.new(1, -24, 0, 22)
	levelDetailLabel.Position = UDim2.fromOffset(12, 42)
	levelDetailLabel.BackgroundTransparency = 1
	levelDetailLabel.Font = Enum.Font.GothamBold
	levelDetailLabel.TextColor3 = Color3.fromRGB(135, 225, 255)
	levelDetailLabel.TextSize = 15
	levelDetailLabel.Text = "🗺️ Level 1: Suburban Snowdrift"
	levelDetailLabel.Parent = partyPanel

	difficultyDetailLabel = Instance.new("TextLabel")
	difficultyDetailLabel.Size = UDim2.new(1, -24, 0, 42)
	difficultyDetailLabel.Position = UDim2.fromOffset(12, 64)
	difficultyDetailLabel.BackgroundTransparency = 1
	difficultyDetailLabel.Font = Enum.Font.Gotham
	difficultyDetailLabel.TextColor3 = Color3.fromRGB(215, 230, 250)
	difficultyDetailLabel.TextSize = 12
	difficultyDetailLabel.TextWrapped = true
	difficultyDetailLabel.Text = ""
	difficultyDetailLabel.Parent = partyPanel

	-- Leader Difficulty Selector Buttons
	diffButtonsFrame = Instance.new("Frame")
	diffButtonsFrame.Size = UDim2.new(1, -28, 0, 34)
	diffButtonsFrame.Position = UDim2.fromOffset(14, 110)
	diffButtonsFrame.BackgroundTransparency = 1
	diffButtonsFrame.Parent = partyPanel

	local difficultyColors: { [Types.Difficulty]: Color3 } = {
		Easy = Color3.fromRGB(55, 175, 100),
		Normal = Color3.fromRGB(65, 145, 220),
		Hard = Color3.fromRGB(215, 70, 75),
	}

	local baseHouseCount = GameConfig.Levels.SuburbanSnowdrift.BaseHouseCount
	for idx, diffId in ipairs(GameConfig.DifficultyOrder) do
		local diffDef = GameConfig.Difficulties[diffId]
		local houseCount = baseHouseCount + diffDef.HouseCountBonus
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.32, 0, 1, 0)
		btn.Position = UDim2.new((idx - 1) * 0.34, 0, 0, 0)
		btn.BackgroundColor3 = difficultyColors[diffId] or Color3.fromRGB(65, 145, 220)
		btn.Font = Enum.Font.FredokaOne
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 14
		btn.Text = string.format("%s (%d Houses)", diffId, houseCount)
		btn.Parent = diffButtonsFrame
		addCorner(btn, 8)

		btn.Activated:Connect(function()
			Network.FireServer("PartyAction", "SetConfig", "SuburbanSnowdrift", diffId)
		end)
	end

	-- Squad Roster Box
	membersListLabel = Instance.new("TextLabel")
	membersListLabel.Size = UDim2.new(1, -28, 0, 96)
	membersListLabel.Position = UDim2.fromOffset(14, 152)
	membersListLabel.BackgroundColor3 = Color3.fromRGB(26, 38, 62)
	membersListLabel.Font = Enum.Font.GothamBold
	membersListLabel.TextColor3 = Color3.fromRGB(240, 248, 255)
	membersListLabel.TextSize = 14
	membersListLabel.TextXAlignment = Enum.TextXAlignment.Left
	membersListLabel.Text = ""
	membersListLabel.Parent = partyPanel
	addCorner(membersListLabel, 10)

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 12)
	pad.Parent = membersListLabel

	countdownBannerLabel = Instance.new("TextLabel")
	countdownBannerLabel.Size = UDim2.new(1, -24, 0, 24)
	countdownBannerLabel.Position = UDim2.fromOffset(12, 254)
	countdownBannerLabel.BackgroundTransparency = 1
	countdownBannerLabel.Font = Enum.Font.FredokaOne
	countdownBannerLabel.TextColor3 = Color3.fromRGB(255, 225, 85)
	countdownBannerLabel.TextSize = 16
	countdownBannerLabel.Text = ""
	countdownBannerLabel.Parent = partyPanel

	-- Bottom Action Buttons: Ready, Instant Launch (Leader), Leave
	readyButton = Instance.new("TextButton")
	readyButton.Size = UDim2.new(0.44, 0, 0, 40)
	readyButton.Position = UDim2.fromOffset(14, 284)
	readyButton.BackgroundColor3 = Color3.fromRGB(55, 185, 110)
	readyButton.Font = Enum.Font.FredokaOne
	readyButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	readyButton.TextSize = 16
	readyButton.Text = "🎄 READY UP!"
	readyButton.Parent = partyPanel
	addCorner(readyButton, 10)

	readyButton.Activated:Connect(function()
		Network.FireServer("PartyAction", "ToggleReady")
	end)

	launchNowButton = Instance.new("TextButton")
	launchNowButton.Size = UDim2.new(0.28, 0, 0, 40)
	launchNowButton.Position = UDim2.new(0.46, 8, 0, 284)
	launchNowButton.BackgroundColor3 = Color3.fromRGB(235, 145, 35)
	launchNowButton.Font = Enum.Font.FredokaOne
	launchNowButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	launchNowButton.TextSize = 15
	launchNowButton.Text = "🚀 Launch Now"
	launchNowButton.Parent = partyPanel
	addCorner(launchNowButton, 10)

	launchNowButton.Activated:Connect(function()
		Network.FireServer("PartyAction", "ForceStart")
	end)

	local leaveButton = Instance.new("TextButton")
	leaveButton.Size = UDim2.new(0.22, -14, 0, 40)
	leaveButton.Position = UDim2.new(0.78, 0, 0, 284)
	leaveButton.BackgroundColor3 = Color3.fromRGB(185, 55, 65)
	leaveButton.Font = Enum.Font.FredokaOne
	leaveButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	leaveButton.TextSize = 15
	leaveButton.Text = "Leave"
	leaveButton.Parent = partyPanel
	addCorner(leaveButton, 10)

	leaveButton.Activated:Connect(function()
		Network.FireServer("PartyAction", "Leave")
	end)
end

function LobbyController:Init()
	self:BuildUI()

	Network.OnClientEvent("PartyUpdated", function(partyState: Types.PartyState)
		partiesByStation[partyState.StationId] = partyState
		self:RefreshUI()
	end)

	Network.OnClientEvent("MatchStateUpdated", function()
		self:RefreshUI()
	end)

	Network.OnClientEvent("MatchEnded", function()
		task.delay(1, function()
			self:RefreshUI()
		end)
	end)
end

function LobbyController:Start()
	Network.FireServer("PartyAction", "RequestSync")
end

return LobbyController
