--!strict
--[[
	LobbyController.luau
	Festive Roblox Lobby & Squad Matchmaking UI:
	- Left-Middle Tutorial Button
	- Visual 2x2 Squad Slot Chips with Ready pills
	- Compact Segmented Leader Difficulty Pills + Chunky Ready / Launch / Leave controls
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local ClientFolder = script.Parent.Parent
local UIFolder = ClientFolder:WaitForChild("UI")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))
local UIController = require(script.Parent.UIController)

type SlotChip = {
	Frame: Frame,
	NameLabel: TextLabel,
	StatusPill: TextLabel,
}

local LobbyController = {}
local partiesByStation: { [string]: Types.PartyState } = {}

local lobbyGui: ScreenGui
local tutorialTactile: UIComponents.TactileButton
local partyPanel: Frame
local stationHeaderLabel: TextLabel
local levelTagLabel: TextLabel
local slotChips: { SlotChip } = {}
local countdownBannerLabel: TextLabel
local levelButtonsFrame: Frame
local levelButtons: { [string]: UIComponents.TactileButton } = {}
local diffButtonsFrame: Frame
local diffButtons: { [Types.Difficulty]: UIComponents.TactileButton } = {}
local friendsOnlyTactile: UIComponents.TactileButton
local readyTactile: UIComponents.TactileButton
local launchTactile: UIComponents.TactileButton
local isLeaveConfirmOpen = false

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

local function isDedicatedMatchServer(): boolean
	return ReplicatedStorage:GetAttribute("ServerRole") == "Match"
end

function LobbyController:RefreshUI()
	if isDedicatedMatchServer() or UIController:IsPlayerInActiveMatch() then
		partyPanel.Visible = false
		tutorialTactile.Container.Visible = false
		if isLeaveConfirmOpen then
			isLeaveConfirmOpen = false
			UIController:CloseConfirmDialog(false)
		end
		return
	end

	local myParty = getLocalParty()
	if not myParty then
		partyPanel.Visible = false
		tutorialTactile.Container.Visible = true
		if isLeaveConfirmOpen then
			isLeaveConfirmOpen = false
			UIController:CloseConfirmDialog(false)
		end
		return
	end

	tutorialTactile.Container.Visible = false
	partyPanel.Visible = true

	local isLeader = (myParty.LeaderUserId == LocalPlayer.UserId)
	local isReady = (myParty.ReadyMembers[LocalPlayer.UserId] == true)
	local levelDef = GameConfig.Levels[myParty.LevelId] or GameConfig.Levels.SuburbanSnowdrift

	local stationDisplay = if myParty.StationId == "Station_1"
		then "PORTAL ALPHA"
		elseif myParty.StationId == "Station_2" then "PORTAL BRAVO"
		else string.upper(myParty.StationId)

	stationHeaderLabel.Text = string.format("🛷 %s  (%d/%d)", stationDisplay, #myParty.Members, GameConfig.MaxPartySize)
	local levelTag = string.format("🗺️ %s • %s", levelDef.DisplayName, myParty.Difficulty)
	if myParty.FriendsOnly then
		levelTag ..= " • 🔒 Friends Only"
	end
	levelTagLabel.Text = levelTag

	-- Update 2x2 Visual Squad Slot Chips
	for i = 1, GameConfig.MaxPartySize do
		local chip = slotChips[i]
		if chip then
			local uid = myParty.Members[i]
			if uid then
				local icon = if uid == myParty.LeaderUserId then "👑 " else "🧝 "
				local ready = (myParty.ReadyMembers[uid] == true)
				chip.Frame.BackgroundColor3 = UITheme.Colors.CardCream
				chip.NameLabel.Text = icon .. getPlayerDisplayName(uid)
				chip.NameLabel.TextColor3 = UITheme.Colors.TextDark
				chip.StatusPill.Visible = true
				chip.StatusPill.Text = if ready then "READY" else "WAIT"
				chip.StatusPill.BackgroundColor3 = if ready then UITheme.Colors.HeaderGreen else UITheme.Colors.GoldDark
			else
				chip.Frame.BackgroundColor3 = UITheme.Colors.PanelDark
				chip.NameLabel.Text = "Open Slot"
				chip.NameLabel.TextColor3 = UITheme.Colors.TextMuted
				chip.StatusPill.Visible = false
			end
		end
	end

	-- Highlight active level pill
	for lvlId, lBtn in pairs(levelButtons) do
		local isSelected = (lvlId == myParty.LevelId)
		lBtn.Stroke.Color = if isSelected then UITheme.Colors.Gold else UITheme.Colors.Outline
		lBtn.Stroke.Thickness = if isSelected then 3 else 2
	end

	-- Highlight active difficulty pill & sync house counts with selected level
	local selectedLevelBase = levelDef.BaseHouseCount
	for diffId, dBtn in pairs(diffButtons) do
		local isSelected = (diffId == myParty.Difficulty)
		dBtn.Stroke.Color = if isSelected then UITheme.Colors.Gold else UITheme.Colors.Outline
		dBtn.Stroke.Thickness = if isSelected then 3 else 2
		local diffDef = GameConfig.Difficulties[diffId]
		if diffDef then
			dBtn:SetText(string.format("%s • %d🏠", diffId, selectedLevelBase + diffDef.HouseCountBonus))
		end
	end

	-- Countdown / Status Strip
	if myParty.CountdownRemaining then
		countdownBannerLabel.Text = string.format("🚀 LAUNCHING IN %d...", myParty.CountdownRemaining)
		countdownBannerLabel.TextColor3 = UITheme.Colors.GoldLight
	else
		countdownBannerLabel.Text = if isLeader
			then "👑 Pick Difficulty & Ready Up!"
			else "Waiting for squad to Ready Up..."
		countdownBannerLabel.TextColor3 = UITheme.Colors.TextCream
	end

	levelButtonsFrame.Visible = isLeader
	diffButtonsFrame.Visible = isLeader
	friendsOnlyTactile.Container.Visible = isLeader
	friendsOnlyTactile:SetText(if myParty.FriendsOnly then "🔒 FRIENDS ONLY: ON" else "🌐 FRIENDS ONLY: OFF")
	friendsOnlyTactile:SetStyle(if myParty.FriendsOnly then "Green" else "Slate")
	launchTactile.Container.Visible = isLeader

	readyTactile:SetText(if isReady then "✅ READY!" else "🎄 READY UP")
	readyTactile:SetStyle(if isReady then "Green" else "Gold")
end

function LobbyController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	lobbyGui = Instance.new("ScreenGui")
	lobbyGui.Name = "SantaSquadLobbyUI"
	lobbyGui.ResetOnSpawn = false
	lobbyGui.IgnoreGuiInset = true
	lobbyGui.Parent = playerGui

	-- 1. Right-Middle Tutorial Button
	tutorialTactile = UIComponents.CreateButton({
		Name = "ReplayTutorialBtn",
		Text = "🎓 Tutorial",
		Size = UDim2.fromOffset(144, 46),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -18, 0.5, 0),
		Style = "Gold",
		TextSize = 16,
		LipHeight = 4,
		Parent = lobbyGui,
	})
	tutorialTactile.Button.Activated:Connect(function()
		Network.FireServer("TutorialAction", "Replay")
	end)

	ResponsiveUI.BindScale(tutorialTactile.Container, function()
		return ResponsiveUI.GetHudScale(0.70, 1.0)
	end)
	local function refreshTutorialBtnPos()
		if tutorialTactile and tutorialTactile.Container.Parent then
			tutorialTactile.Container.Position = if ResponsiveUI.IsCompactScreen()
				then UDim2.new(1, -10, 0.44, 0)
				else UDim2.new(1, -18, 0.5, 0)
		end
	end
	refreshTutorialBtnPos()
	ResponsiveUI.OnViewportChanged(refreshTutorialBtnPos)

	-- 2. Compact Festive Squad Matchmaking Panel
	partyPanel = Instance.new("Frame")
	partyPanel.Name = "PartyMatchmakingPanel"
	partyPanel.Size = UDim2.fromOffset(476, 374)
	partyPanel.AnchorPoint = Vector2.new(0.5, 1)
	partyPanel.Position = UDim2.new(0.5, 0, 1, -18)
	partyPanel.BackgroundColor3 = UITheme.Colors.PanelBg
	partyPanel.Visible = false
	partyPanel.Parent = lobbyGui
	UIComponents.ApplyCorner(partyPanel, 18)
	UIComponents.ApplyStroke(partyPanel, UITheme.Colors.Gold, 3.5)

	ResponsiveUI.BindScale(partyPanel, function()
		return ResponsiveUI.GetModalScale(476, 396, 20, 24)
	end)
	local function refreshPartyPanelPos()
		if not partyPanel or not partyPanel.Parent then
			return
		end
		if ResponsiveUI.IsCompactScreen() then
			partyPanel.AnchorPoint = Vector2.new(0.5, 0.5)
			partyPanel.Position = UDim2.fromScale(0.5, 0.53)
		else
			partyPanel.AnchorPoint = Vector2.new(0.5, 1)
			partyPanel.Position = UDim2.new(0.5, 0, 1, -18)
		end
	end
	refreshPartyPanelPos()
	ResponsiveUI.OnViewportChanged(refreshPartyPanelPos)

	-- Raised Crimson Header Ribbon
	local headerRibbon = Instance.new("Frame")
	headerRibbon.Size = UDim2.new(1, -28, 0, 42)
	headerRibbon.AnchorPoint = Vector2.new(0.5, 0)
	headerRibbon.Position = UDim2.new(0.5, 0, 0, -14)
	headerRibbon.BackgroundColor3 = UITheme.Colors.HeaderRed
	headerRibbon.ZIndex = 3
	headerRibbon.Parent = partyPanel
	UIComponents.ApplyCorner(headerRibbon, 12)
	UIComponents.ApplyStroke(headerRibbon, UITheme.Colors.Outline, 3)
	UIComponents.ApplyGloss(headerRibbon, Color3.fromRGB(255, 255, 255))

	stationHeaderLabel = Instance.new("TextLabel")
	stationHeaderLabel.Size = UDim2.fromScale(1, 1)
	stationHeaderLabel.BackgroundTransparency = 1
	stationHeaderLabel.Font = UITheme.Fonts.Display
	stationHeaderLabel.TextColor3 = UITheme.Colors.TextLight
	stationHeaderLabel.TextSize = 20
	stationHeaderLabel.Text = "🛷 PORTAL ALPHA (1/4)"
	stationHeaderLabel.ZIndex = 4
	stationHeaderLabel.Parent = headerRibbon
	UIComponents.ApplyTextStroke(stationHeaderLabel, 2, UITheme.Colors.Outline)

	levelTagLabel = Instance.new("TextLabel")
	levelTagLabel.Size = UDim2.new(1, -24, 0, 22)
	levelTagLabel.Position = UDim2.fromOffset(12, 32)
	levelTagLabel.BackgroundTransparency = 1
	levelTagLabel.Font = UITheme.Fonts.Display
	levelTagLabel.TextColor3 = UITheme.Colors.GoldLight
	levelTagLabel.TextSize = 14
	levelTagLabel.Text = "🗺️ Suburban Snowdrift • Normal"
	levelTagLabel.Parent = partyPanel
	UIComponents.ApplyTextStroke(levelTagLabel, 1.4, UITheme.Colors.Outline)

	-- Leader Map / Level Selector Pills
	levelButtonsFrame = Instance.new("Frame")
	levelButtonsFrame.Name = "LevelButtonsFrame"
	levelButtonsFrame.Size = UDim2.new(1, -28, 0, 34)
	levelButtonsFrame.Position = UDim2.fromOffset(14, 56)
	levelButtonsFrame.BackgroundTransparency = 1
	levelButtonsFrame.Parent = partyPanel

	local levelStyles: { UITheme.ButtonStyleName } = { "Pine", "Blue", "Gold" }
	table.clear(levelButtons)
	for idx, lvlId in ipairs(GameConfig.LevelOrder) do
		local lvlDef = GameConfig.Levels[lvlId]
		if lvlDef then
			local multPct = if lvlDef.RewardMultiplier and lvlDef.RewardMultiplier > 1.01
				then string.format(" +%d%%", math.floor((lvlDef.RewardMultiplier - 1) * 100 + 0.5))
				else ""
			local shortLabel = string.format("🗺️ %s%s", lvlDef.ShortName or lvlDef.Id, multPct)
			local lBtn = UIComponents.CreateButton({
				Name = "Level_" .. lvlId,
				Text = shortLabel,
				Size = UDim2.new(0.32, 0, 1, 0),
				Position = UDim2.new((idx - 1) * 0.34, 0, 0, 0),
				Style = levelStyles[idx] or "Pine",
				TextSize = 12,
				LipHeight = 3,
				Parent = levelButtonsFrame,
			})
			levelButtons[lvlId] = lBtn
			lBtn.Button.Activated:Connect(function()
				local myParty = getLocalParty()
				local curDiff = if myParty then myParty.Difficulty else "Normal"
				Network.FireServer("PartyAction", "SetConfig", lvlId, curDiff)
			end)
		end
	end

	-- Leader Difficulty Pills
	diffButtonsFrame = Instance.new("Frame")
	diffButtonsFrame.Size = UDim2.new(1, -28, 0, 36)
	diffButtonsFrame.Position = UDim2.fromOffset(14, 96)
	diffButtonsFrame.BackgroundTransparency = 1
	diffButtonsFrame.Parent = partyPanel

	local diffStyles: { [Types.Difficulty]: UITheme.ButtonStyleName } = {
		Easy = "Green",
		Normal = "Blue",
		Hard = "Red",
	}

	local baseHouseCount = GameConfig.Levels.SuburbanSnowdrift.BaseHouseCount
	table.clear(diffButtons)
	local diffStylesMap: any = diffStyles
	local diffBtnsMap: any = diffButtons
	for idx, rawDiffId in ipairs(GameConfig.DifficultyOrder) do
		local diffId = rawDiffId :: Types.Difficulty
		local diffDef = (GameConfig.Difficulties :: any)[diffId] :: Types.DifficultyDefinition
		local houseCount = baseHouseCount + diffDef.HouseCountBonus
		local dBtn = UIComponents.CreateButton({
			Name = "Diff_" .. diffId,
			Text = string.format("%s • %d🏠", diffId, houseCount),
			Size = UDim2.new(0.32, 0, 1, 0),
			Position = UDim2.new((idx - 1) * 0.34, 0, 0, 0),
			Style = diffStylesMap[diffId] or "Blue",
			TextSize = 14,
			LipHeight = 3,
			Parent = diffButtonsFrame,
		})
		diffBtnsMap[diffId] = dBtn
		dBtn.Button.Activated:Connect(function()
			local myParty = getLocalParty()
			local curLvl = if myParty then myParty.LevelId else "SuburbanSnowdrift"
			Network.FireServer("PartyAction", "SetConfig", curLvl, diffId)
		end)
	end

	-- Leader Friends Only Toggle
	friendsOnlyTactile = UIComponents.CreateButton({
		Name = "FriendsOnlyToggle",
		Text = "🌐 FRIENDS ONLY: OFF",
		Size = UDim2.new(1, -28, 0, 32),
		Position = UDim2.fromOffset(14, 138),
		Style = "Slate",
		TextSize = 14,
		LipHeight = 3,
		Parent = partyPanel,
	})
	friendsOnlyTactile.Button.Activated:Connect(function()
		local myParty = getLocalParty()
		if not myParty then
			return
		end
		Network.FireServer("PartyAction", "SetFriendsOnly", not myParty.FriendsOnly)
	end)

	-- 2x2 Visual Squad Slot Chips
	local slotsGrid = Instance.new("Frame")
	slotsGrid.Name = "SquadSlotsGrid"
	slotsGrid.Size = UDim2.new(1, -28, 0, 96)
	slotsGrid.Position = UDim2.fromOffset(14, 178)
	slotsGrid.BackgroundTransparency = 1
	slotsGrid.Parent = partyPanel

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -5, 0, 44)
	gridLayout.CellPadding = UDim2.fromOffset(10, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = slotsGrid

	table.clear(slotChips)
	for i = 1, GameConfig.MaxPartySize do
		local chipFrame = Instance.new("Frame")
		chipFrame.Name = "Slot_" .. tostring(i)
		chipFrame.LayoutOrder = i
		chipFrame.BackgroundColor3 = UITheme.Colors.PanelDark
		chipFrame.Parent = slotsGrid
		UIComponents.ApplyCorner(chipFrame, 10)
		UIComponents.ApplyStroke(chipFrame, UITheme.Colors.Outline, 2)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -68, 1, 0)
		nameLbl.Position = UDim2.fromOffset(10, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = UITheme.Fonts.Display
		nameLbl.TextColor3 = UITheme.Colors.TextMuted
		nameLbl.TextSize = 14
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Text = "Open Slot"
		nameLbl.Parent = chipFrame

		local statusPill = Instance.new("TextLabel")
		statusPill.Size = UDim2.fromOffset(52, 22)
		statusPill.AnchorPoint = Vector2.new(1, 0.5)
		statusPill.Position = UDim2.new(1, -8, 0.5, 0)
		statusPill.BackgroundColor3 = UITheme.Colors.HeaderGreen
		statusPill.Font = UITheme.Fonts.Display
		statusPill.TextColor3 = UITheme.Colors.TextLight
		statusPill.TextSize = 11
		statusPill.Text = "READY"
		statusPill.Visible = false
		statusPill.Parent = chipFrame
		UIComponents.ApplyCorner(statusPill, 7)
		UIComponents.ApplyStroke(statusPill, UITheme.Colors.Outline, 1.5)

		table.insert(slotChips, {
			Frame = chipFrame,
			NameLabel = nameLbl,
			StatusPill = statusPill,
		})
	end

	countdownBannerLabel = Instance.new("TextLabel")
	countdownBannerLabel.Size = UDim2.new(1, -24, 0, 24)
	countdownBannerLabel.Position = UDim2.fromOffset(12, 282)
	countdownBannerLabel.BackgroundTransparency = 1
	countdownBannerLabel.Font = UITheme.Fonts.Display
	countdownBannerLabel.TextColor3 = UITheme.Colors.GoldLight
	countdownBannerLabel.TextSize = 16
	countdownBannerLabel.Text = ""
	countdownBannerLabel.Parent = partyPanel
	UIComponents.ApplyTextStroke(countdownBannerLabel, 1.5, UITheme.Colors.Outline)

	-- Bottom Chunky Action Buttons
	readyTactile = UIComponents.CreateButton({
		Name = "ReadyButton",
		Text = "🎄 READY UP",
		Size = UDim2.new(0.42, 0, 0, 46),
		Position = UDim2.new(0, 14, 1, -56),
		Style = "Gold",
		TextSize = 16,
		LipHeight = 4,
		Parent = partyPanel,
	})
	readyTactile.Button.Activated:Connect(function()
		Network.FireServer("PartyAction", "ToggleReady")
	end)

	launchTactile = UIComponents.CreateButton({
		Name = "LaunchNowButton",
		Text = "🚀 LAUNCH",
		Size = UDim2.new(0.30, 0, 0, 46),
		Position = UDim2.new(0.44, 6, 1, -56),
		Style = "Green",
		TextSize = 15,
		LipHeight = 4,
		Parent = partyPanel,
	})
	launchTactile.Button.Activated:Connect(function()
		Network.FireServer("PartyAction", "ForceStart")
	end)

	local leaveTactile = UIComponents.CreateButton({
		Name = "LeavePartyButton",
		Text = "Leave",
		Size = UDim2.new(0.22, -14, 0, 46),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 1, -56),
		Style = "Red",
		TextSize = 15,
		LipHeight = 4,
		Parent = partyPanel,
	})
	leaveTactile.Button.Activated:Connect(function()
		local myParty = getLocalParty()
		local isLeader = myParty ~= nil and myParty.LeaderUserId == LocalPlayer.UserId
		local hasOtherMembers = myParty ~= nil and #myParty.Members > 1
		local detailText = if isLeader and hasOtherMembers
			then "👑 Squad leadership will pass to another member."
			else "You can rejoin any portal squad anytime."

		isLeaveConfirmOpen = true
		UIController:ShowConfirmDialog({
			Title = "🛷 LEAVE SQUAD?",
			Message = "Are you sure you want to leave your current portal squad?",
			DetailText = detailText,
			HeaderStyle = "Red",
			ConfirmText = "Leave Squad",
			CancelText = "Stay",
			ConfirmStyle = "Red",
			CancelStyle = "Slate",
			OnConfirm = function()
				isLeaveConfirmOpen = false
				Network.FireServer("PartyAction", "Leave")
			end,
			OnCancel = function()
				isLeaveConfirmOpen = false
			end,
		})
	end)
end

function LobbyController:Init()
	self:BuildUI()
	self:RefreshUI()

	ReplicatedStorage:GetAttributeChangedSignal("ServerRole"):Connect(function()
		self:RefreshUI()
	end)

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
	if isDedicatedMatchServer() then
		return
	end
	Network.FireServer("PartyAction", "RequestSync")
end

return LobbyController
