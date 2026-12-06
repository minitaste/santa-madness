--!strict
--[[
	UIController.luau
	Manages the festive Roblox HUD:
	- Compact Top-Left Profile Pills (Candy Canes, Level/XP, VIP tag)
	- Top-Center Match HUD (Houses, Timer, Score, Noise Meter, 3 Strike Pips)
	- Top-Right Leave Button, Consumable Badges, Contextual Boosts, & Bottom-Right Dash Pill
	- Animated Toast Notifications and the End-of-Round Tally Modal
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))

local ClientFolder = script.Parent.Parent
local UIFolder = ClientFolder:WaitForChild("UI")
local UtilFolder = ClientFolder:WaitForChild("Util")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))
local ScreenTransition = require(UIFolder:WaitForChild("ScreenTransition"))
local PriceCache = require(UtilFolder:WaitForChild("PriceCache"))
local CutsceneController = require(script.Parent:WaitForChild("CutsceneController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local Workspace = game:GetService("Workspace")

export type NotEnoughCandiesOptions = {
	ItemIcon: string,
	ItemName: string,
	ActionVerb: string?,
	RequiredCandies: number,
	CurrentCandies: number,
}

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
local xpBarFill: Frame
local vipPill: Frame
local muteTactileBtn: UIComponents.TactileButton

local matchHudFrame: Frame
local matchHudStroke: UIStroke
local housesLabel: TextLabel
local npcsLabel: TextLabel
local timerLabel: TextLabel
local scoreLabel: TextLabel
local noiseBar: UIComponents.ProgressBarHandle
local strikesContainer: Frame
local strikesStroke: UIStroke
local strikePips: { Frame } = {}
local noiseCalloutLabel: TextLabel
local noiseHighlightThread: thread? = nil
local matchSubStrip: Frame
local bonusGoalPill: UIComponents.PillHandle
local streakFeverPill: UIComponents.PillHandle

local backToLobbyBtn: UIComponents.TactileButton
local rightMatchStack: Frame
local busTicketsPill: UIComponents.PillHandle
local dogBiscuitsPill: UIComponents.PillHandle
local noiseResetBoostBtn: UIComponents.TactileButton
local timeFreezeBoostBtn: UIComponents.TactileButton
local sleighDashPill: TextButton
local sleighDashCooldownFill: Frame
local mobileSprintBtn: TextButton
local mobileSprintStroke: UIStroke
local mobileSprintLabel: TextLabel
local activeSprintInput: InputObject? = nil
local onSprintHoldCallback: ((isSprinting: boolean) -> ())? = nil
local onSleighDashCallback: (() -> boolean)? = nil

function UIController:SetOnSprintHoldCallback(callback: (isSprinting: boolean) -> ())
	onSprintHoldCallback = callback
end

function UIController:SetOnSleighDashCallback(callback: () -> boolean)
	onSleighDashCallback = callback
end

local toastFrame: Frame
local toastLabel: TextLabel
local toastScale: UIScale
local toastStroke: UIStroke
local toastSeq = 0

local tallyModal: UIComponents.ModalHandle
local tallyGradeBadge: Frame
local tallyGradeScale: UIScale
local tallyGradeValue: TextLabel
local tallyReasonLabel: TextLabel
local tallyStatValues: { [string]: TextLabel } = {}
local tallyTileScales: { UIScale } = {}
local tallyRewardsLabel: TextLabel
local tallyRewardScale: UIScale
local tallyUnlocksLabel: TextLabel
local tallyUnlocksScale: UIScale
local tallyMvpLabel: TextLabel
local tallyAnimSeq = 0

local confirmGui: ScreenGui
local confirmDialog: UIComponents.ConfirmDialogHandle
local candyTopUpDialog: UIComponents.CandyTopUpDialogHandle
local activeTopUpOpts: NotEnoughCandiesOptions? = nil

local activeMatchId: string? = nil
local isReturningToLobby = false

local function formatClock(seconds: number): string
	local clamped = math.max(0, math.floor(seconds))
	local mins = math.floor(clamped / 60)
	local secs = clamped % 60
	return string.format("%02d:%02d", mins, secs)
end

function UIController:ShowConfirmDialog(opts: UIComponents.ConfirmShowOptions)
	if not confirmDialog then
		return
	end
	confirmDialog:Open(opts)
end

function UIController:CloseConfirmDialog(triggerCancel: boolean?)
	if confirmDialog and confirmDialog:IsOpen() then
		confirmDialog:Close(triggerCancel)
	end
end

function UIController:CloseNotEnoughCandiesPrompt(triggerCancel: boolean?)
	activeTopUpOpts = nil
	if candyTopUpDialog and candyTopUpDialog:IsOpen() then
		candyTopUpDialog:Close(triggerCancel)
	end
end

function UIController:ShowNotEnoughCandiesPrompt(opts: NotEnoughCandiesOptions)
	if not candyTopUpDialog then
		return
	end
	self:CloseConfirmDialog(false)

	local shortfall = math.max(1, opts.RequiredCandies - opts.CurrentCandies)
	local candyPacks = MonetizationConfig.GetCandyPacks()
	if #candyPacks == 0 then
		self:ShowToast(
			string.format("🍬 Need %d Candy Canes for %s!", opts.RequiredCandies, opts.ItemName),
			UITheme.Colors.NaughtyRed
		)
		return
	end

	local recommendedPack = MonetizationConfig.GetRecommendedCandyPack(shortfall)
	local packOptions: { UIComponents.CandyTopUpPackOption } = {}
	for _, pack in ipairs(candyPacks) do
		local shortName = string.gsub(pack.DisplayName, "%s*%b()$", "")
		table.insert(packOptions, {
			Key = pack.Key :: any,
			Icon = pack.Icon,
			DisplayName = shortName,
			CandyAmount = pack.RewardAmount,
			PriceRobux = PriceCache.GetDevProductPrice(pack.Key, pack.PriceRobux),
			BadgeText = pack.BadgeText,
			AccentColor = pack.AccentColor,
			IsRecommended = (recommendedPack ~= nil and recommendedPack.Key == pack.Key),
		})
	end

	activeTopUpOpts = {
		ItemIcon = opts.ItemIcon,
		ItemName = opts.ItemName,
		ActionVerb = opts.ActionVerb,
		RequiredCandies = opts.RequiredCandies,
		CurrentCandies = opts.CurrentCandies,
	}

	candyTopUpDialog:Open({
		ItemIcon = opts.ItemIcon,
		ItemName = opts.ItemName,
		ActionVerb = opts.ActionVerb,
		RequiredCandies = opts.RequiredCandies,
		CurrentCandies = opts.CurrentCandies,
		Packs = packOptions,
		OnSelectPack = function(packKey: string)
			Network.FireServer("MonetizationAction", "DevProduct", packKey)
		end,
		OnCancel = function()
			activeTopUpOpts = nil
		end,
	})
end

local function requestReturnToLobbyWithTransition()
	if isReturningToLobby then
		return
	end
	isReturningToLobby = true

	UIController:CloseConfirmDialog(false)
	UIController:CloseNotEnoughCandiesPrompt(false)
	if tallyModal and tallyModal:IsOpen() then
		tallyModal:Close()
	end

	ScreenTransition.CrossFade({
		Color = Color3.fromRGB(12, 22, 30),
		FadeInDuration = 0.24,
		HoldDuration = 0.28,
		FadeOutDuration = 0.36,
		Subtitle = "🛷 Returning to North Pole Lobby...",
		OnCovered = function()
			Network.FireServer("ReturnToLobby")
		end,
	})

	task.delay(0.9, function()
		isReturningToLobby = false
	end)
end

function UIController:ShowToast(message: string, color: Color3?)
	if not toastFrame or not toastLabel then
		return
	end
	toastSeq += 1
	local mySeq = toastSeq

	local accent = color or UITheme.Colors.Gold
	toastLabel.Text = message
	toastLabel.TextColor3 = accent
	toastStroke.Color = accent
	toastFrame.Visible = true
	toastScale.Scale = 0.85
	TweenService:Create(toastScale, UITheme.Tweens.PopIn, { Scale = 1 }):Play()

	task.delay(3.6, function()
		if toastSeq == mySeq and toastFrame and toastFrame.Parent then
			local outTween = TweenService:Create(toastScale, UITheme.Tweens.PopOut, { Scale = 0.88 })
			outTween:Play()
			task.delay(0.14, function()
				if toastSeq == mySeq and toastFrame and toastFrame.Parent then
					toastFrame.Visible = false
				end
			end)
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
		if noiseBar then
			noiseBar.Stroke.Color = UITheme.Colors.Outline
			noiseBar.Stroke.Thickness = 2.5
		end
		if strikesStroke then
			strikesStroke.Color = UITheme.Colors.Outline
			strikesStroke.Thickness = 2.5
		end
		return
	end

	noiseHighlightThread = task.spawn(function()
		local bright = true
		while noiseCalloutLabel and noiseCalloutLabel.Visible do
			local c = if bright then UITheme.Colors.Gold else UITheme.Colors.WarnAmber
			local t = if bright then 3.5 else 2.2
			if noiseBar then
				noiseBar.Stroke.Color = c
				noiseBar.Stroke.Thickness = t
			end
			if strikesStroke then
				strikesStroke.Color = c
				strikesStroke.Thickness = t
			end
			bright = not bright
			task.wait(0.35)
		end
	end)
end

local function createTallyStatTile(parent: Instance, key: string, titleText: string, layoutOrder: number)
	local tile = Instance.new("Frame")
	tile.Name = "Stat_" .. key
	tile.BackgroundColor3 = UITheme.Colors.CardCream
	tile.LayoutOrder = layoutOrder
	tile.Parent = parent
	UIComponents.ApplyCorner(tile, 12)
	UIComponents.ApplyStroke(tile, UITheme.Colors.Outline, 2.5)

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -12, 0, 18)
	title.Position = UDim2.fromOffset(6, 6)
	title.BackgroundTransparency = 1
	title.Font = UITheme.Fonts.Body
	title.TextColor3 = UITheme.Colors.TextMutedDark
	title.TextSize = 11
	title.Text = titleText
	title.Parent = tile

	local value = Instance.new("TextLabel")
	value.Size = UDim2.new(1, -12, 0, 32)
	value.Position = UDim2.fromOffset(6, 24)
	value.BackgroundTransparency = 1
	value.Font = UITheme.Fonts.Display
	value.TextColor3 = UITheme.Colors.TextDark
	value.TextSize = 22
	value.Text = "—"
	value.Parent = tile

	local tileScale = Instance.new("UIScale")
	tileScale.Scale = 1
	tileScale.Parent = tile
	table.insert(tallyTileScales, tileScale)

	tallyStatValues[key] = value
end

function UIController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SantaSquadMainHUD"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.Parent = playerGui

	-- 1. Top-Right Compact Profile Pills (Candy Canes + Level/XP + Mute Toggle + optional VIP)
	local profileRow = Instance.new("Frame")
	profileRow.Name = "ProfilePills"
	profileRow.Size = UDim2.fromOffset(308, 46)
	profileRow.AnchorPoint = Vector2.new(1, 0)
	profileRow.Position = UDim2.new(1, -18, 0, 52)
	profileRow.BackgroundTransparency = 1
	profileRow.Parent = screenGui

	local canesPill = UIComponents.CreatePill({
		Name = "CanesPill",
		Text = "🍬 100",
		Size = UDim2.fromOffset(132, 44),
		Position = UDim2.fromOffset(0, 0),
		BgColor = UITheme.Colors.PanelBg,
		StrokeColor = UITheme.Colors.Gold,
		TextColor = Color3.fromRGB(255, 130, 145),
		TextSize = 19,
		CornerRadius = 12,
		Parent = profileRow,
	})
	canesLabel = canesPill.Label

	local levelPillFrame = Instance.new("Frame")
	levelPillFrame.Name = "LevelPill"
	levelPillFrame.Size = UDim2.fromOffset(118, 44)
	levelPillFrame.Position = UDim2.fromOffset(140, 0)
	levelPillFrame.BackgroundColor3 = UITheme.Colors.PanelBg
	levelPillFrame.Parent = profileRow
	UIComponents.ApplyCorner(levelPillFrame, 12)
	UIComponents.ApplyStroke(levelPillFrame, UITheme.Colors.Outline, 2.5)
	UIComponents.ApplyGloss(levelPillFrame, Color3.fromRGB(255, 255, 255))

	levelLabel = Instance.new("TextLabel")
	levelLabel.Size = UDim2.new(1, -12, 0, 26)
	levelLabel.Position = UDim2.fromOffset(6, 2)
	levelLabel.BackgroundTransparency = 1
	levelLabel.Font = UITheme.Fonts.Display
	levelLabel.TextColor3 = UITheme.Colors.IceCyan
	levelLabel.TextSize = 17
	levelLabel.Text = "⭐ Lv. 1"
	levelLabel.Parent = levelPillFrame
	UIComponents.ApplyTextStroke(levelLabel, 1.5, UITheme.Colors.Outline)

	local xpTrack = Instance.new("Frame")
	xpTrack.Size = UDim2.new(1, -18, 0, 7)
	xpTrack.Position = UDim2.new(0, 9, 1, -12)
	xpTrack.BackgroundColor3 = UITheme.Colors.PanelDark
	xpTrack.ClipsDescendants = true
	xpTrack.Parent = levelPillFrame
	UIComponents.ApplyCorner(xpTrack, 4)

	xpBarFill = Instance.new("Frame")
	xpBarFill.Size = UDim2.fromScale(0, 1)
	xpBarFill.BackgroundColor3 = UITheme.Colors.Gold
	xpBarFill.BorderSizePixel = 0
	xpBarFill.Parent = xpTrack
	UIComponents.ApplyCorner(xpBarFill, 4)

	vipPill = Instance.new("Frame")
	vipPill.Name = "VIPBadge"
	vipPill.Size = UDim2.fromOffset(60, 22)
	vipPill.Position = UDim2.fromOffset(4, -12)
	vipPill.BackgroundColor3 = UITheme.Colors.Gold
	vipPill.Visible = false
	vipPill.ZIndex = 4
	vipPill.Parent = canesPill.Frame
	UIComponents.ApplyCorner(vipPill, 8)
	UIComponents.ApplyStroke(vipPill, UITheme.Colors.Outline, 2)

	local vipText = Instance.new("TextLabel")
	vipText.Size = UDim2.fromScale(1, 1)
	vipText.BackgroundTransparency = 1
	vipText.Font = UITheme.Fonts.Display
	vipText.TextColor3 = UITheme.Colors.TextDark
	vipText.TextSize = 12
	vipText.Text = "👑 VIP"
	vipText.ZIndex = 5
	vipText.Parent = vipPill

	muteTactileBtn = UIComponents.CreateButton({
		Name = "AudioMuteBtn",
		Text = "🔊",
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.fromOffset(264, 0),
		Style = "Slate",
		TextSize = 19,
		CornerRadius = 12,
		LipHeight = 3,
		Parent = profileRow,
	})
	muteTactileBtn.Button.Activated:Connect(function()
		local muted = SoundController:ToggleMuted()
		muteTactileBtn:SetText(if muted then "🔇" else "🔊")
		muteTactileBtn:SetStyle(if muted then "Red" else "Slate")
	end)
	SoundController:OnMuteChanged(function(muted: boolean)
		if muteTactileBtn then
			muteTactileBtn:SetText(if muted then "🔇" else "🔊")
			muteTactileBtn:SetStyle(if muted then "Red" else "Slate")
		end
	end)

	-- 2. Top-Center Compact Festive Match HUD
	matchHudFrame = Instance.new("Frame")
	matchHudFrame.Name = "MatchHUD"
	matchHudFrame.Size = UDim2.fromOffset(420, 74)
	matchHudFrame.AnchorPoint = Vector2.new(0.5, 0)
	matchHudFrame.Position = UDim2.new(0.5, 0, 0, 8)
	matchHudFrame.BackgroundColor3 = UITheme.Colors.PanelBg
	matchHudFrame.Visible = false
	matchHudFrame.Parent = screenGui
	UIComponents.ApplyCorner(matchHudFrame, 14)
	matchHudStroke = UIComponents.ApplyStroke(matchHudFrame, UITheme.Colors.Gold, 2.5)

	-- Top Row: Houses + NPCs | Center Timer | Score
	local leftStats = Instance.new("Frame")
	leftStats.Size = UDim2.fromOffset(138, 28)
	leftStats.Position = UDim2.fromOffset(8, 7)
	leftStats.BackgroundColor3 = UITheme.Colors.PanelDark
	leftStats.Parent = matchHudFrame
	UIComponents.ApplyCorner(leftStats, 8)
	UIComponents.ApplyStroke(leftStats, UITheme.Colors.Outline, 2)

	housesLabel = Instance.new("TextLabel")
	housesLabel.Size = UDim2.new(0.52, 0, 1, 0)
	housesLabel.Position = UDim2.fromOffset(5, 0)
	housesLabel.BackgroundTransparency = 1
	housesLabel.Font = UITheme.Fonts.Display
	housesLabel.TextColor3 = UITheme.Colors.NiceGreen
	housesLabel.TextSize = 14
	housesLabel.TextXAlignment = Enum.TextXAlignment.Left
	housesLabel.Text = "🏠 0/4"
	housesLabel.Parent = leftStats
	UIComponents.ApplyTextStroke(housesLabel, 1.4, UITheme.Colors.Outline)

	npcsLabel = Instance.new("TextLabel")
	npcsLabel.Size = UDim2.new(0.48, -5, 1, 0)
	npcsLabel.Position = UDim2.new(0.52, 0, 0, 0)
	npcsLabel.BackgroundTransparency = 1
	npcsLabel.Font = UITheme.Fonts.Display
	npcsLabel.TextColor3 = UITheme.Colors.TextCream
	npcsLabel.TextSize = 13
	npcsLabel.TextXAlignment = Enum.TextXAlignment.Right
	npcsLabel.Text = "🧑 0/8"
	npcsLabel.Parent = leftStats
	UIComponents.ApplyTextStroke(npcsLabel, 1.4, UITheme.Colors.Outline)

	-- Raised Center Timer Emblem
	local timerBadge = Instance.new("Frame")
	timerBadge.Name = "TimerBadge"
	timerBadge.Size = UDim2.fromOffset(108, 32)
	timerBadge.AnchorPoint = Vector2.new(0.5, 0)
	timerBadge.Position = UDim2.new(0.5, 0, 0, 4)
	timerBadge.BackgroundColor3 = UITheme.Colors.HeaderRed
	timerBadge.Parent = matchHudFrame
	UIComponents.ApplyCorner(timerBadge, 10)
	UIComponents.ApplyStroke(timerBadge, UITheme.Colors.Outline, 2.2)
	UIComponents.ApplyGloss(timerBadge, Color3.fromRGB(255, 255, 255))

	timerLabel = Instance.new("TextLabel")
	timerLabel.Size = UDim2.fromScale(1, 1)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = UITheme.Fonts.Display
	timerLabel.TextColor3 = UITheme.Colors.GoldLight
	timerLabel.TextSize = 20
	timerLabel.Text = "04:00"
	timerLabel.Parent = timerBadge
	UIComponents.ApplyTextStroke(timerLabel, 1.8, UITheme.Colors.Outline)

	local scorePill = UIComponents.CreatePill({
		Name = "ScorePill",
		Text = "⭐ 0",
		Size = UDim2.fromOffset(138, 28),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 7),
		BgColor = UITheme.Colors.PanelDark,
		StrokeColor = UITheme.Colors.Outline,
		TextColor = UITheme.Colors.Gold,
		TextSize = 15,
		CornerRadius = 8,
		Parent = matchHudFrame,
	})
	scoreLabel = scorePill.Label

	-- Bottom Row: Noise Progress Bar + 3 Visual Strike Bell Pips
	noiseBar = UIComponents.CreateProgressBar({
		Name = "NoiseBar",
		Size = UDim2.fromOffset(274, 22),
		Position = UDim2.fromOffset(8, 44),
		FillColor = UITheme.Colors.NiceGreen,
		BgColor = UITheme.Colors.PanelDark,
		Text = "🔊 0% QUIET",
		TextSize = 12,
		Parent = matchHudFrame,
	})

	strikesContainer = Instance.new("Frame")
	strikesContainer.Name = "StrikesPips"
	strikesContainer.Size = UDim2.fromOffset(122, 22)
	strikesContainer.AnchorPoint = Vector2.new(1, 0)
	strikesContainer.Position = UDim2.new(1, -8, 0, 44)
	strikesContainer.BackgroundColor3 = UITheme.Colors.PanelDark
	strikesContainer.Parent = matchHudFrame
	UIComponents.ApplyCorner(strikesContainer, 8)
	strikesStroke = UIComponents.ApplyStroke(strikesContainer, UITheme.Colors.Outline, 2.2)

	local bellIcon = Instance.new("TextLabel")
	bellIcon.Size = UDim2.fromOffset(22, 22)
	bellIcon.Position = UDim2.fromOffset(4, 0)
	bellIcon.BackgroundTransparency = 1
	bellIcon.Font = UITheme.Fonts.Display
	bellIcon.TextSize = 13
	bellIcon.Text = "🔔"
	bellIcon.Parent = strikesContainer

	table.clear(strikePips)
	for s = 1, 4 do
		local pip = Instance.new("Frame")
		pip.Name = "StrikePip_" .. tostring(s)
		pip.Size = UDim2.fromOffset(19, 14)
		pip.Position = UDim2.fromOffset(28 + (s - 1) * 23, 4)
		pip.BackgroundColor3 = Color3.fromRGB(48, 68, 60)
		pip.Visible = (s <= 3)
		pip.Parent = strikesContainer
		UIComponents.ApplyCorner(pip, 7)
		UIComponents.ApplyStroke(pip, UITheme.Colors.Outline, 1.6)
		table.insert(strikePips, pip)
	end

	-- Compact Sub-Strip below MatchHUD: Bonus Goal Pill + Combo Streak / Krampus Fever Pill
	matchSubStrip = Instance.new("Frame")
	matchSubStrip.Name = "MatchSubStrip"
	matchSubStrip.Size = UDim2.fromOffset(420, 24)
	matchSubStrip.Position = UDim2.fromOffset(0, 78)
	matchSubStrip.BackgroundTransparency = 1
	matchSubStrip.Parent = matchHudFrame

	bonusGoalPill = UIComponents.CreatePill({
		Name = "BonusGoalPill",
		Text = "🎯 Bonus Goal",
		Size = UDim2.fromOffset(234, 22),
		Position = UDim2.fromOffset(0, 0),
		BgColor = UITheme.Colors.PanelDark,
		StrokeColor = UITheme.Colors.Gold,
		TextColor = UITheme.Colors.TextCream,
		TextSize = 11,
		CornerRadius = 8,
		Parent = matchSubStrip,
	})
	bonusGoalPill.Frame.Visible = false

	streakFeverPill = UIComponents.CreatePill({
		Name = "StreakFeverPill",
		Text = "🔥 x2 STREAK",
		Size = UDim2.fromOffset(178, 22),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 0),
		BgColor = UITheme.Colors.PanelDark,
		StrokeColor = UITheme.Colors.WarnAmber,
		TextColor = UITheme.Colors.GoldLight,
		TextSize = 11,
		CornerRadius = 8,
		Parent = matchSubStrip,
	})
	streakFeverPill.Frame.Visible = false

	-- Tutorial Noise Callout Banner
	noiseCalloutLabel = Instance.new("TextLabel")
	noiseCalloutLabel.Name = "TutorialNoiseCallout"
	noiseCalloutLabel.Size = UDim2.new(1, -16, 0, 24)
	noiseCalloutLabel.Position = UDim2.fromOffset(8, 78)
	noiseCalloutLabel.BackgroundColor3 = UITheme.Colors.Gold
	noiseCalloutLabel.Font = UITheme.Fonts.Display
	noiseCalloutLabel.TextColor3 = UITheme.Colors.TextDark
	noiseCalloutLabel.TextSize = 14
	noiseCalloutLabel.Text = "⬆️ WATCH NOISE & 3 STRIKES! Stand still to cool down"
	noiseCalloutLabel.Visible = false
	noiseCalloutLabel.ZIndex = 5
	noiseCalloutLabel.Parent = matchHudFrame
	UIComponents.ApplyCorner(noiseCalloutLabel, 10)
	UIComponents.ApplyStroke(noiseCalloutLabel, UITheme.Colors.Outline, 2.5)

	-- 2b. Top-Right Action Stack (Lobby beside Profile Pills, Consumables, Contextual Boosts)
	backToLobbyBtn = UIComponents.CreateButton({
		Name = "BackToLobbyButton",
		Text = "🏠 Lobby",
		Size = UDim2.fromOffset(132, 44),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -284, 0, 52),
		Style = "Red",
		TextSize = 16,
		Parent = screenGui,
	})
	backToLobbyBtn.Container.Visible = false
	backToLobbyBtn.Button.Activated:Connect(function()
		self:ShowConfirmDialog({
			Title = "🏠 LEAVE TO LOBBY?",
			Message = "Are you sure you want to leave this match and return to the North Pole Lobby?",
			DetailText = "⚠️ Current round progress will be forfeited.",
			HeaderStyle = "Red",
			ConfirmText = "Leave Match",
			CancelText = "Stay",
			ConfirmStyle = "Red",
			CancelStyle = "Slate",
			OnConfirm = function()
				requestReturnToLobbyWithTransition()
			end,
		})
	end)

	rightMatchStack = Instance.new("Frame")
	rightMatchStack.Name = "RightMatchStack"
	rightMatchStack.Size = UDim2.fromOffset(180, 220)
	rightMatchStack.AnchorPoint = Vector2.new(1, 0)
	rightMatchStack.Position = UDim2.new(1, -18, 0, 104)
	rightMatchStack.BackgroundTransparency = 1
	rightMatchStack.Parent = screenGui

	local rightStackLayout = Instance.new("UIListLayout")
	rightStackLayout.FillDirection = Enum.FillDirection.Vertical
	rightStackLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightStackLayout.Padding = UDim.new(0, 6)
	rightStackLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightStackLayout.Parent = rightMatchStack

	busTicketsPill = UIComponents.CreatePill({
		Name = "BusTicketsBadge",
		Text = "🚌 0 [E]",
		Size = UDim2.fromOffset(162, 34),
		BgColor = UITheme.Colors.PanelBg,
		StrokeColor = UITheme.Colors.Gold,
		TextColor = UITheme.Colors.GoldLight,
		TextSize = 14,
		CornerRadius = 10,
		LayoutOrder = 1,
		Parent = rightMatchStack,
	})
	busTicketsPill.Frame.Visible = false

	dogBiscuitsPill = UIComponents.CreatePill({
		Name = "DogBiscuitsBadge",
		Text = "🦴 0 [E]",
		Size = UDim2.fromOffset(162, 34),
		BgColor = UITheme.Colors.PanelBg,
		StrokeColor = Color3.fromRGB(235, 165, 95),
		TextColor = Color3.fromRGB(255, 215, 155),
		TextSize = 14,
		CornerRadius = 10,
		LayoutOrder = 2,
		Parent = rightMatchStack,
	})
	dogBiscuitsPill.Frame.Visible = false

	noiseResetBoostBtn = UIComponents.CreateButton({
		Name = "NoiseResetBoostBtn",
		Text = string.format("🔇 Clear • %d R$", PriceCache.GetDevProductPrice("SquadNoiseReset", 49)),
		Size = UDim2.fromOffset(172, 40),
		Style = "Green",
		TextSize = 14,
		LayoutOrder = 3,
		Parent = rightMatchStack,
	})
	noiseResetBoostBtn.Container.Visible = false
	noiseResetBoostBtn.Button.Activated:Connect(function()
		local prodDef = MonetizationConfig.DevProducts.SquadNoiseReset
		local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
		local livePrice = PriceCache.GetDevProductPrice("SquadNoiseReset", if prodDef then prodDef.PriceRobux else 49)
		local priceText = if isUnlimited
			then "✨ FREE (Unlimited Access)"
			else string.format("💎 Cost: %d R$", livePrice)
		self:ShowConfirmDialog({
			Title = "🔇 ACTIVATE SQUAD BOOST?",
			Message = if prodDef
				then prodDef.Description
				else "Instantly clears the Noise Meter to 0% and removes 1 Noise Strike for your squad!",
			DetailText = priceText .. "  •  Applies to your entire squad!",
			HeaderStyle = "Gold",
			ConfirmText = "Buy & Activate",
			CancelText = "Cancel",
			ConfirmStyle = "Green",
			CancelStyle = "Slate",
			OnConfirm = function()
				Network.FireServer("MonetizationAction", "DevProduct", "SquadNoiseReset")
			end,
		})
	end)

	timeFreezeBoostBtn = UIComponents.CreateButton({
		Name = "TimeFreezeBoostBtn",
		Text = string.format("⏱️ +60s • %d R$", PriceCache.GetDevProductPrice("SquadTimeFreeze", 49)),
		Size = UDim2.fromOffset(172, 40),
		Style = "Blue",
		TextSize = 14,
		LayoutOrder = 4,
		Parent = rightMatchStack,
	})
	timeFreezeBoostBtn.Container.Visible = false
	timeFreezeBoostBtn.Button.Activated:Connect(function()
		local prodDef = MonetizationConfig.DevProducts.SquadTimeFreeze
		local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
		local livePrice = PriceCache.GetDevProductPrice("SquadTimeFreeze", if prodDef then prodDef.PriceRobux else 49)
		local priceText = if isUnlimited
			then "✨ FREE (Unlimited Access)"
			else string.format("💎 Cost: %d R$", livePrice)
		self:ShowConfirmDialog({
			Title = "⏱️ ACTIVATE MAGIC CLOCK?",
			Message = if prodDef
				then prodDef.Description
				else "Adds +60 seconds to the round timer for your entire squad! (1 per match)",
			DetailText = priceText .. "  •  Applies to your entire squad!",
			HeaderStyle = "Gold",
			ConfirmText = "Buy & Activate",
			CancelText = "Cancel",
			ConfirmStyle = "Blue",
			CancelStyle = "Slate",
			OnConfirm = function()
				Network.FireServer("MonetizationAction", "DevProduct", "SquadTimeFreeze")
			end,
		})
	end)

	-- 2f. Clickable Sleigh Dash Skill Button (works on both desktop tap/click and mobile touch)
	sleighDashPill = Instance.new("TextButton")
	sleighDashPill.Name = "SleighDashPill"
	sleighDashPill.Size = UDim2.fromOffset(156, 40)
	sleighDashPill.AnchorPoint = Vector2.new(1, 1)
	sleighDashPill.Position = UDim2.new(1, -18, 1, -66)
	sleighDashPill.BackgroundColor3 = UITheme.Colors.PanelBg
	sleighDashPill.AutoButtonColor = false
	sleighDashPill.ClipsDescendants = true
	sleighDashPill.Text = ""
	sleighDashPill.Visible = false
	sleighDashPill.Parent = screenGui
	UIComponents.ApplyCorner(sleighDashPill, 12)
	UIComponents.ApplyStroke(sleighDashPill, UITheme.Colors.IceCyan, 2.5)
	UIComponents.ApplyGloss(sleighDashPill, Color3.fromRGB(255, 255, 255))
	UIComponents.CreateKeyCap(sleighDashPill, "F")

	sleighDashCooldownFill = Instance.new("Frame")
	sleighDashCooldownFill.Name = "CooldownFill"
	sleighDashCooldownFill.Size = UDim2.fromScale(0, 1)
	sleighDashCooldownFill.BackgroundColor3 = Color3.fromRGB(16, 46, 62)
	sleighDashCooldownFill.BackgroundTransparency = 0.35
	sleighDashCooldownFill.BorderSizePixel = 0
	sleighDashCooldownFill.ZIndex = 2
	sleighDashCooldownFill.Parent = sleighDashPill

	local dashLabel = Instance.new("TextLabel")
	dashLabel.Size = UDim2.new(1, -16, 1, 0)
	dashLabel.Position = UDim2.fromOffset(8, 0)
	dashLabel.BackgroundTransparency = 1
	dashLabel.Font = UITheme.Fonts.Display
	dashLabel.TextColor3 = UITheme.Colors.IceCyan
	dashLabel.TextSize = 15
	dashLabel.TextXAlignment = Enum.TextXAlignment.Center
	dashLabel.Text = "⚡ Sleigh Dash"
	dashLabel.ZIndex = 3
	dashLabel.Parent = sleighDashPill
	UIComponents.ApplyTextStroke(dashLabel, 1.5, UITheme.Colors.Outline)

	sleighDashPill.Activated:Connect(function()
		if onSleighDashCallback and onSleighDashCallback() then
			sleighDashCooldownFill.Size = UDim2.fromScale(1, 1)
			TweenService:Create(
				sleighDashCooldownFill,
				TweenInfo.new(6.0, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
				{ Size = UDim2.fromScale(0, 1) }
			):Play()
		end
	end)

	-- 2g. Touch-Only Hold-to-Sprint Button (positioned ergonomically left of Roblox's mobile Jump button)
	mobileSprintBtn = Instance.new("TextButton")
	mobileSprintBtn.Name = "MobileSprintButton"
	mobileSprintBtn.Size = UDim2.fromOffset(106, 48)
	mobileSprintBtn.AnchorPoint = Vector2.new(1, 1)
	mobileSprintBtn.Position = UDim2.new(1, -126, 1, -22)
	mobileSprintBtn.BackgroundColor3 = UITheme.Colors.PanelBg
	mobileSprintBtn.AutoButtonColor = false
	mobileSprintBtn.Text = ""
	mobileSprintBtn.Visible = ResponsiveUI.IsTouchMode()
	mobileSprintBtn.ZIndex = 5
	mobileSprintBtn.Parent = screenGui
	UIComponents.ApplyCorner(mobileSprintBtn, 16)
	mobileSprintStroke = UIComponents.ApplyStroke(mobileSprintBtn, UITheme.Colors.Gold, 2.5)
	UIComponents.ApplyGloss(mobileSprintBtn, Color3.fromRGB(255, 255, 255))

	mobileSprintLabel = Instance.new("TextLabel")
	mobileSprintLabel.Size = UDim2.fromScale(1, 1)
	mobileSprintLabel.BackgroundTransparency = 1
	mobileSprintLabel.Font = UITheme.Fonts.Display
	mobileSprintLabel.TextColor3 = UITheme.Colors.GoldLight
	mobileSprintLabel.TextSize = 16
	mobileSprintLabel.Text = "🏃 RUN"
	mobileSprintLabel.ZIndex = 6
	mobileSprintLabel.Parent = mobileSprintBtn
	UIComponents.ApplyTextStroke(mobileSprintLabel, 1.6, UITheme.Colors.Outline)

	local function setSprintVisual(active: boolean)
		if active then
			mobileSprintBtn.BackgroundColor3 = UITheme.Colors.HeaderGreen
			mobileSprintStroke.Color = UITheme.Colors.NiceGreen
			mobileSprintLabel.TextColor3 = UITheme.Colors.TextLight
			mobileSprintLabel.Text = "⚡ SPRINT"
		else
			mobileSprintBtn.BackgroundColor3 = UITheme.Colors.PanelBg
			mobileSprintStroke.Color = UITheme.Colors.Gold
			mobileSprintLabel.TextColor3 = UITheme.Colors.GoldLight
			mobileSprintLabel.Text = "🏃 RUN"
		end
	end

	mobileSprintBtn.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			activeSprintInput = input
			setSprintVisual(true)
			if onSprintHoldCallback then
				onSprintHoldCallback(true)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if activeSprintInput ~= nil and input == activeSprintInput then
			activeSprintInput = nil
			setSprintVisual(false)
			if onSprintHoldCallback then
				onSprintHoldCallback(false)
			end
		end
	end)

	-- 3. Floating Compact Toast Pill
	toastFrame = Instance.new("Frame")
	toastFrame.Name = "ToastBanner"
	toastFrame.AutomaticSize = Enum.AutomaticSize.X
	toastFrame.Size = UDim2.fromOffset(0, 40)
	toastFrame.AnchorPoint = Vector2.new(0.5, 0)
	toastFrame.Position = UDim2.new(0.5, 0, 0, 152)
	toastFrame.BackgroundColor3 = UITheme.Colors.PanelBg
	toastFrame.Visible = false
	toastFrame.ZIndex = 12
	toastFrame.Parent = screenGui
	UIComponents.ApplyCorner(toastFrame, 14)
	toastStroke = UIComponents.ApplyStroke(toastFrame, UITheme.Colors.Gold, 2.5)
	UIComponents.ApplyGloss(toastFrame, Color3.fromRGB(255, 255, 255))

	local toastPad = Instance.new("UIPadding")
	toastPad.PaddingLeft = UDim.new(0, 18)
	toastPad.PaddingRight = UDim.new(0, 18)
	toastPad.Parent = toastFrame

	local toastSizeConstraint = Instance.new("UISizeConstraint")
	toastSizeConstraint.MaxSize = Vector2.new(560, 46)
	toastSizeConstraint.Parent = toastFrame

	toastScale = Instance.new("UIScale")
	toastScale.Parent = toastFrame

	toastLabel = Instance.new("TextLabel")
	toastLabel.AutomaticSize = Enum.AutomaticSize.X
	toastLabel.Size = UDim2.new(0, 0, 1, 0)
	toastLabel.BackgroundTransparency = 1
	toastLabel.Font = UITheme.Fonts.Display
	toastLabel.TextColor3 = UITheme.Colors.GoldLight
	toastLabel.TextSize = 16
	toastLabel.Text = ""
	toastLabel.ZIndex = 13
	toastLabel.Parent = toastFrame
	UIComponents.ApplyTextStroke(toastLabel, 1.5, UITheme.Colors.Outline)

	-- 4. End-of-Round Tally Modal (Festive Victory / Busted Card)
	tallyModal = UIComponents.CreateModal({
		Name = "EndOfRoundTallyModal",
		Title = "🎄 ROUND COMPLETE!",
		Size = UDim2.fromOffset(470, 444),
		HeaderStyle = "Green",
		ShowBackdrop = true,
		ShowCloseButton = false,
		Parent = screenGui,
	})

	-- Big Grade Badge
	tallyGradeBadge = Instance.new("Frame")
	tallyGradeBadge.Name = "GradeBadge"
	tallyGradeBadge.Size = UDim2.fromOffset(170, 62)
	tallyGradeBadge.AnchorPoint = Vector2.new(0.5, 0)
	tallyGradeBadge.Position = UDim2.new(0.5, 0, 0, 4)
	tallyGradeBadge.BackgroundColor3 = UITheme.Colors.PanelDark
	tallyGradeBadge.Parent = tallyModal.Content
	UIComponents.ApplyCorner(tallyGradeBadge, 16)
	UIComponents.ApplyStroke(tallyGradeBadge, UITheme.Colors.Gold, 3)

	tallyGradeScale = Instance.new("UIScale")
	tallyGradeScale.Scale = 1
	tallyGradeScale.Parent = tallyGradeBadge

	tallyGradeValue = Instance.new("TextLabel")
	tallyGradeValue.Size = UDim2.fromScale(1, 1)
	tallyGradeValue.BackgroundTransparency = 1
	tallyGradeValue.Font = UITheme.Fonts.Display
	tallyGradeValue.TextColor3 = UITheme.Colors.NiceGreen
	tallyGradeValue.TextSize = 36
	tallyGradeValue.Text = "GRADE S"
	tallyGradeValue.Parent = tallyGradeBadge
	UIComponents.ApplyTextStroke(tallyGradeValue, 2.2, UITheme.Colors.Outline)

	tallyReasonLabel = Instance.new("TextLabel")
	tallyReasonLabel.Size = UDim2.new(1, -16, 0, 20)
	tallyReasonLabel.Position = UDim2.fromOffset(8, 70)
	tallyReasonLabel.BackgroundTransparency = 1
	tallyReasonLabel.Font = UITheme.Fonts.Body
	tallyReasonLabel.TextColor3 = UITheme.Colors.NaughtyRed
	tallyReasonLabel.TextSize = 12
	tallyReasonLabel.Text = ""
	tallyReasonLabel.Visible = false
	tallyReasonLabel.Parent = tallyModal.Content

	-- 2x2 Cream Stat Tiles Grid
	local statsGridFrame = Instance.new("Frame")
	statsGridFrame.Name = "StatsGrid"
	statsGridFrame.Size = UDim2.new(1, -8, 0, 136)
	statsGridFrame.Position = UDim2.fromOffset(4, 94)
	statsGridFrame.BackgroundTransparency = 1
	statsGridFrame.Parent = tallyModal.Content

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -6, 0, 62)
	gridLayout.CellPadding = UDim2.fromOffset(10, 10)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = statsGridFrame

	createTallyStatTile(statsGridFrame, "Houses", "🏠 HOUSES", 1)
	createTallyStatTile(statsGridFrame, "Score", "⭐ SCORE", 2)
	createTallyStatTile(statsGridFrame, "Judgments", "✅ NICE / 😈 NAUGHTY", 3)
	createTallyStatTile(statsGridFrame, "Time", "⏱️ TIME / 🔔 STRIKES", 4)

	-- Reward Strip
	local rewardStrip = Instance.new("Frame")
	rewardStrip.Size = UDim2.new(1, -8, 0, 48)
	rewardStrip.Position = UDim2.fromOffset(4, 240)
	rewardStrip.BackgroundColor3 = UITheme.Colors.PanelDark
	rewardStrip.Parent = tallyModal.Content
	UIComponents.ApplyCorner(rewardStrip, 12)
	UIComponents.ApplyStroke(rewardStrip, UITheme.Colors.Gold, 2.5)

	tallyRewardScale = Instance.new("UIScale")
	tallyRewardScale.Scale = 1
	tallyRewardScale.Parent = rewardStrip

	tallyRewardsLabel = Instance.new("TextLabel")
	tallyRewardsLabel.Size = UDim2.fromScale(1, 1)
	tallyRewardsLabel.BackgroundTransparency = 1
	tallyRewardsLabel.Font = UITheme.Fonts.Display
	tallyRewardsLabel.TextColor3 = UITheme.Colors.GoldLight
	tallyRewardsLabel.TextSize = 21
	tallyRewardsLabel.Text = "🍬 +120   •   ✨ +250 XP"
	tallyRewardsLabel.Parent = rewardStrip
	UIComponents.ApplyTextStroke(tallyRewardsLabel, 1.8, UITheme.Colors.Outline)

	tallyUnlocksLabel = Instance.new("TextLabel")
	tallyUnlocksLabel.Size = UDim2.new(1, -16, 0, 22)
	tallyUnlocksLabel.Position = UDim2.fromOffset(8, 294)
	tallyUnlocksLabel.BackgroundTransparency = 1
	tallyUnlocksLabel.Font = UITheme.Fonts.Body
	tallyUnlocksLabel.TextColor3 = UITheme.Colors.NiceGreen
	tallyUnlocksLabel.TextSize = 13
	tallyUnlocksLabel.Text = ""
	tallyUnlocksLabel.Parent = tallyModal.Content

	tallyUnlocksScale = Instance.new("UIScale")
	tallyUnlocksScale.Scale = 1
	tallyUnlocksScale.Parent = tallyUnlocksLabel

	tallyMvpLabel = Instance.new("TextLabel")
	tallyMvpLabel.Name = "SquadMvpStrip"
	tallyMvpLabel.Size = UDim2.new(1, -16, 0, 24)
	tallyMvpLabel.Position = UDim2.fromOffset(8, 318)
	tallyMvpLabel.BackgroundTransparency = 1
	tallyMvpLabel.Font = UITheme.Fonts.Display
	tallyMvpLabel.TextColor3 = UITheme.Colors.IceCyan
	tallyMvpLabel.TextSize = 12
	tallyMvpLabel.TextTruncate = Enum.TextTruncate.AtEnd
	tallyMvpLabel.Text = ""
	tallyMvpLabel.Parent = tallyModal.Content
	UIComponents.ApplyTextStroke(tallyMvpLabel, 1.3, UITheme.Colors.Outline)

	local lobbyBtn = UIComponents.CreateButton({
		Name = "BackToLobbyTallyBtn",
		Text = "🎄 Back to Lobby",
		Size = UDim2.fromOffset(220, 46),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Style = "Green",
		TextSize = 18,
		Parent = tallyModal.Content,
	})
	lobbyBtn.Button.Activated:Connect(function()
		requestReturnToLobbyWithTransition()
	end)

	-- 5. Shared High-Priority Confirm Action Modal (DisplayOrder 50, above HUD/Shop/Cutscene/Curtain)
	confirmGui = Instance.new("ScreenGui")
	confirmGui.Name = "SantaSquadConfirmUI"
	confirmGui.ResetOnSpawn = false
	confirmGui.IgnoreGuiInset = true
	confirmGui.DisplayOrder = 50
	confirmGui.Parent = playerGui

	confirmDialog = UIComponents.CreateConfirmDialog(confirmGui)
	candyTopUpDialog = UIComponents.CreateCandyTopUpDialog(confirmGui)

	-- 6. Responsive HUD scaling & mobile layout pass
	local profileScale = Instance.new("UIScale")
	profileScale.Parent = profileRow

	local matchHudScale = Instance.new("UIScale")
	matchHudScale.Parent = matchHudFrame

	local lobbyBtnScale = Instance.new("UIScale")
	lobbyBtnScale.Parent = backToLobbyBtn.Container

	local rightStackScale = Instance.new("UIScale")
	rightStackScale.Parent = rightMatchStack

	local dashScale = Instance.new("UIScale")
	dashScale.Parent = sleighDashPill

	local function applyResponsiveHudLayout()
		if not screenGui or not screenGui.Parent then
			return
		end
		local vp = ResponsiveUI.GetViewportSize()
		local compact = ResponsiveUI.IsCompactScreen()
		local touch = ResponsiveUI.IsTouchMode()
		local hudScale = ResponsiveUI.GetHudScale(0.64, 1.0)

		if compact then
			local pScale = math.clamp(hudScale, 0.62, 0.76)
			profileScale.Scale = pScale
			profileRow.Position = UDim2.new(1, -6, 0, 6)

			-- Smaller MatchHUD tucked right near the top, clear of left TopBar & right ProfilePills
			local maxCenterW = math.max(220, vp.X - math.ceil(308 * pScale) * 2 - 20)
			local mScale = math.clamp(math.min(maxCenterW / 420, hudScale * 0.88), 0.56, 0.74)
			matchHudScale.Scale = mScale
			matchHudFrame.Position = UDim2.new(0.5, 0, 0, 6)

			-- Stack BackToLobbyButton tightly beneath ProfilePills at top-right
			lobbyBtnScale.Scale = pScale
			backToLobbyBtn.Container.Position = UDim2.new(1, -6, 0, 6 + math.ceil(46 * pScale) + 4)

			rightStackScale.Scale = pScale
			rightMatchStack.Position = UDim2.new(1, -6, 0, 6 + math.ceil(92 * pScale) + 8)

			toastFrame.Position = UDim2.new(0.5, 0, 0, 6 + math.ceil(102 * mScale) + 6)
		else
			profileScale.Scale = hudScale
			profileRow.Position = UDim2.new(1, -10, 0, 8)

			matchHudScale.Scale = hudScale * 0.92
			matchHudFrame.Position = UDim2.new(0.5, 0, 0, 8)

			lobbyBtnScale.Scale = hudScale
			backToLobbyBtn.Container.Position = UDim2.new(1, -(10 + math.round(316 * hudScale)), 0, 8)

			rightStackScale.Scale = hudScale
			rightMatchStack.Position = UDim2.new(1, -10, 0, 8 + math.ceil(48 * hudScale) + 6)

			toastFrame.Position = UDim2.new(0.5, 0, 0, 8 + math.ceil(102 * hudScale * 0.92) + 8)
		end

		mobileSprintBtn.Visible = touch and not CutsceneController:IsPlaying()
		if touch then
			dashScale.Scale = 0.85
			sleighDashPill.Position = UDim2.new(1, -126, 1, -78)
			dashLabel.Position = UDim2.fromOffset(8, 0)
			dashLabel.Size = UDim2.new(1, -16, 1, 0)
			dashLabel.TextXAlignment = Enum.TextXAlignment.Center
		else
			dashScale.Scale = hudScale
			sleighDashPill.Position = UDim2.new(1, -18, 1, -66)
			dashLabel.Position = UDim2.fromOffset(34, 0)
			dashLabel.Size = UDim2.new(1, -38, 1, 0)
			dashLabel.TextXAlignment = Enum.TextXAlignment.Left
		end
	end

	applyResponsiveHudLayout()
	ResponsiveUI.OnViewportChanged(applyResponsiveHudLayout)
end

function UIController:UpdateProfileHUD(profile: Types.PlayerProfile)
	if not canesLabel then
		return
	end
	local isVIP = profile.OwnedGamePasses and profile.OwnedGamePasses.VIPNorthPolePass == true
	canesLabel.Text = string.format("🍬 %d", profile.CandyCanes)
	vipPill.Visible = isVIP
	levelLabel.Text = string.format("⭐ Lv. %d", profile.Level)

	local xpPct = GameConfig.GetLevelProgress(profile.XP)
	TweenService:Create(xpBarFill, UITheme.Tweens.Quick, { Size = UDim2.fromScale(xpPct, 1) }):Play()

	if sleighDashPill then
		local perksList = profile.EquippedPerks or {}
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
	local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
	local keySuffix = if ResponsiveUI.HideKeyHints() then "" else " [E]"
	if busTicketsPill then
		local count = tonumber(LocalPlayer:GetAttribute("Consumable_PatrolBusPass")) or 0
		local isVIP = LocalPlayer:GetAttribute("IsVIP") == true
		if isUnlimited then
			busTicketsPill.Label.Text = "🚌 ∞ Bus" .. keySuffix
		elseif isVIP and count == 0 then
			busTicketsPill.Label.Text = "👑🚌 VIP Bus" .. keySuffix
		else
			busTicketsPill.Label.Text = string.format("🚌 %d Bus%s", count, keySuffix)
		end
		busTicketsPill.Frame.Visible = (activeMatchId ~= nil) and (isUnlimited or count > 0 or isVIP)
	end
	if dogBiscuitsPill then
		local count = tonumber(LocalPlayer:GetAttribute("Consumable_DogBiscuit")) or 0
		if isUnlimited then
			dogBiscuitsPill.Label.Text = "🦴 ∞ Biscuit" .. keySuffix
		else
			dogBiscuitsPill.Label.Text = string.format("🦴 %d Biscuit%s", count, keySuffix)
		end
		dogBiscuitsPill.Frame.Visible = (activeMatchId ~= nil) and (isUnlimited or count > 0)
	end
end

function UIController:UpdateMatchHUD(state: Types.MatchState, config: Types.MatchConfig)
	if state.Status == "IntroCutscene" then
		activeMatchId = state.MatchId
		matchHudFrame.Visible = false
		backToLobbyBtn.Container.Visible = false
		self:CloseNotEnoughCandiesPrompt(false)
		tallyModal:Close()
		pendingTally = nil
		self:SetNoiseHudHighlight(false)
		return
	end

	if state.Status == "Active" then
		activeMatchId = state.MatchId
		self:CloseNotEnoughCandiesPrompt(false)
		matchHudFrame.Visible = true
		backToLobbyBtn.Container.Visible = true
		refreshConsumableBadges()
		tallyModal:Close()
		pendingTally = nil

		local remaining = math.max(0, config.TimeLimitSeconds - state.ElapsedTime)
		housesLabel.Text = string.format("🏠 %d/%d", state.CurrentHouse, state.TotalHouses)
		npcsLabel.Text = string.format("🧑 %d/%d", state.ResolvedNPCs, state.TotalNPCs)
		timerLabel.Text = formatClock(remaining)
		timerLabel.TextColor3 = if remaining <= 30 then Color3.fromRGB(255, 110, 110) else UITheme.Colors.GoldLight
		scoreLabel.Text = string.format("⭐ %d", state.Score)

		-- Update Noise Meter
		local maxNoise = math.max(1, state.MaxNoiseLevel or 100)
		local noisePct = math.clamp((state.NoiseLevel or 0) / maxNoise, 0, 1)
		local noiseInt = math.floor(noisePct * 100 + 0.5)
		local barColor = if noiseInt >= 75
			then UITheme.Colors.NaughtyRed
			elseif noiseInt >= 45 then UITheme.Colors.WarnAmber
			else UITheme.Colors.NiceGreen

		TweenService:Create(
			noiseBar.Fill,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(noisePct, 1), BackgroundColor3 = barColor }
		):Play()

		local noiseTag = if noiseInt >= 75 then "DANGER!" elseif noiseInt >= 45 then "LOUD" else "QUIET"
		noiseBar.Label.Text = string.format("🔊 %d%% %s", noiseInt, noiseTag)

		-- Update 3-4 Strike Pips (4th pip unlocks as a gold shield during Krampus Fever)
		local strikes = state.NoiseStrikes or 0
		local maxStrikes = state.MaxNoiseStrikes or 3
		for idx, pip in ipairs(strikePips) do
			pip.Visible = (idx <= maxStrikes)
			if idx <= strikes then
				pip.BackgroundColor3 = UITheme.Colors.NaughtyRed
			elseif idx == 4 and state.KrampusFever then
				pip.BackgroundColor3 = UITheme.Colors.Gold
			else
				pip.BackgroundColor3 = Color3.fromRGB(48, 68, 60)
			end
		end

		-- Update MatchHUD border & Streak / Krampus Fever pill
		local isTutorial = config.IsTutorial == true
		local streak = state.ComboStreak or 0
		if state.KrampusFever then
			matchHudStroke.Color = UITheme.Colors.WarnAmber
			streakFeverPill.Frame.Visible = true
			streakFeverPill.Stroke.Color = UITheme.Colors.NaughtyRed
			streakFeverPill.Label.TextColor3 = UITheme.Colors.WarnAmber
			streakFeverPill.Label.Text = "🔥 KRAMPUS FEVER (4🔔)"
		elseif streak >= 2 then
			matchHudStroke.Color = UITheme.Colors.Gold
			local bonusPct = math.min(50, (streak - 1) * 10)
			streakFeverPill.Frame.Visible = true
			streakFeverPill.Stroke.Color = UITheme.Colors.NiceGreen
			streakFeverPill.Label.TextColor3 = UITheme.Colors.NiceGreen
			streakFeverPill.Label.Text = string.format("⚡ x%d STREAK (+%d%%)", streak, bonusPct)
		else
			matchHudStroke.Color = UITheme.Colors.Gold
			streakFeverPill.Frame.Visible = false
		end

		-- Update Bonus Objective Pill
		local bonus = state.BonusObjective
		if bonus and not isTutorial then
			bonusGoalPill.Frame.Visible = true
			if bonus.Completed then
				bonusGoalPill.Stroke.Color = UITheme.Colors.NiceGreen
				bonusGoalPill.Label.TextColor3 = UITheme.Colors.NiceGreen
				bonusGoalPill.Label.Text = string.format("✅ %s (+%d🍬)", bonus.ShortText, bonus.RewardCandyCanes)
			elseif bonus.Id == "ChimneySpecialist" or bonus.Id == "LoudParty" then
				bonusGoalPill.Stroke.Color = UITheme.Colors.Gold
				bonusGoalPill.Label.TextColor3 = UITheme.Colors.TextCream
				bonusGoalPill.Label.Text = string.format(
					"%s %d/%d %s (+%d🍬)",
					bonus.Icon,
					bonus.Progress,
					bonus.Target,
					bonus.ShortText,
					bonus.RewardCandyCanes
				)
			else
				bonusGoalPill.Stroke.Color = UITheme.Colors.Gold
				bonusGoalPill.Label.TextColor3 = UITheme.Colors.TextCream
				bonusGoalPill.Label.Text = string.format("%s %s (+%d🍬)", bonus.Icon, bonus.ShortText, bonus.RewardCandyCanes)
			end
		else
			bonusGoalPill.Frame.Visible = false
		end

		-- Uncleared House Waypoint Beacons when <= 2 houses remain or <= 45s left
		local housesLeft = math.max(0, state.TotalHouses - state.CurrentHouse)
		local showWaypoints = (not isTutorial) and housesLeft > 0 and (housesLeft <= 2 or remaining <= 45)
		local neighborhoodModel = Workspace:FindFirstChild("Neighborhood_" .. state.MatchId)
		if neighborhoodModel then
			for _, child in ipairs(neighborhoodModel:GetChildren()) do
				if child:IsA("Model") and child:GetAttribute("HouseNumber") ~= nil then
					local beacon = child:FindFirstChild("CompletionBeacon")
					if beacon and beacon:IsA("BasePart") then
						local isCleared = child:GetAttribute("IsCleared") == true
						local wp = beacon:FindFirstChild("UnclearedWaypoint") :: BillboardGui?
						if showWaypoints and not isCleared then
							if not wp then
								local newWp = Instance.new("BillboardGui")
								newWp.Name = "UnclearedWaypoint"
								newWp.Adornee = beacon
								newWp.Size = UDim2.fromOffset(124, 32)
								newWp.StudsOffset = Vector3.new(0, 4.5, 0)
								newWp.AlwaysOnTop = true
								newWp.MaxDistance = 420
								newWp.Parent = beacon

								local tag = Instance.new("TextLabel")
								tag.Size = UDim2.fromScale(1, 1)
								tag.BackgroundColor3 = UITheme.Colors.HeaderRed
								tag.Font = UITheme.Fonts.Display
								tag.TextColor3 = UITheme.Colors.GoldLight
								tag.TextSize = 14
								tag.Text = string.format("🏠 HOUSE #%d!", tonumber(child:GetAttribute("HouseNumber")) or 1)
								tag.Parent = newWp
								UIComponents.ApplyCorner(tag, 8)
								UIComponents.ApplyStroke(tag, UITheme.Colors.Gold, 2)
								wp = newWp
							end
							(wp :: BillboardGui).Enabled = true
						elseif wp then
							wp.Enabled = false
						end
					end
				end
			end
		end

		-- Contextual In-Match Squad Boost buttons
		noiseResetBoostBtn.Container.Visible = (not isTutorial) and (strikes >= 1 or noiseInt >= 60)
		timeFreezeBoostBtn.Container.Visible = (not isTutorial) and (remaining <= 60)
	else
		activeMatchId = nil
		matchHudFrame.Visible = false
		backToLobbyBtn.Container.Visible = false
		noiseResetBoostBtn.Container.Visible = false
		timeFreezeBoostBtn.Container.Visible = false
		refreshConsumableBadges()
		self:SetNoiseHudHighlight(false)
	end
end

function UIController:ShowEndOfRoundTally(
	state: Types.MatchState,
	reward: Types.RewardResult,
	config: Types.MatchConfig
)
	self:CloseConfirmDialog(false)
	activeMatchId = nil
	matchHudFrame.Visible = false
	backToLobbyBtn.Container.Visible = false
	noiseResetBoostBtn.Container.Visible = false
	timeFreezeBoostBtn.Container.Visible = false
	refreshConsumableBadges()

	local isFailed = (state.Status == "Failed")
	if isFailed then
		tallyModal:SetHeaderStyle("Red")
		tallyModal.HeaderTitle.Text = "🚨 SQUAD BUSTED!"
	else
		tallyModal:SetHeaderStyle("Green")
		tallyModal.HeaderTitle.Text = "🎄 ROUND COMPLETE!"
	end

	tallyGradeValue.Text = if reward.Grade == "CHAOS" then "🔥 CHAOS" else string.format("GRADE %s", reward.Grade)
	if reward.Grade == "F" then
		tallyGradeValue.TextColor3 = UITheme.Colors.NaughtyRed
	elseif reward.Grade == "CHAOS" then
		tallyGradeValue.TextColor3 = UITheme.Colors.WarnAmber
	elseif reward.Grade == "S" or reward.Grade == "A" then
		tallyGradeValue.TextColor3 = UITheme.Colors.NiceGreen
	else
		tallyGradeValue.TextColor3 = UITheme.Colors.GoldLight
	end

	if isFailed and state.FailureReason and state.FailureReason ~= "" then
		tallyReasonLabel.Text = "⚠️ " .. state.FailureReason
		tallyReasonLabel.TextColor3 = UITheme.Colors.NaughtyRed
		tallyReasonLabel.Visible = true
	else
		tallyReasonLabel.Text = string.format("%s Difficulty", config.Difficulty)
		tallyReasonLabel.TextColor3 = UITheme.Colors.TextMuted
		tallyReasonLabel.Visible = true
	end

	tallyStatValues.Houses.Text = string.format("%d / %d", state.CurrentHouse, state.TotalHouses)
	tallyStatValues.Score.Text = tostring(state.Score)
	tallyStatValues.Judgments.Text = string.format("%d / %d", state.NiceDeedsHonored, state.NaughtyPunishmentsDealt)
	tallyStatValues.Time.Text = string.format(
		"%s • %d/%d",
		formatClock(state.ElapsedTime),
		state.NoiseStrikes or 0,
		state.MaxNoiseStrikes or 3
	)

	local bonusSuffix = if reward.BonusObjectiveCoins and reward.BonusObjectiveCoins > 0
		then string.format("  (🎯+%d)", reward.BonusObjectiveCoins)
		else ""
	tallyRewardsLabel.Text = string.format("🍬 +%d Canes%s   •   ✨ +%d XP", reward.Coins, bonusSuffix, reward.XP)

	if tallyMvpLabel then
		if reward.SquadMVP and #reward.SquadMVP > 0 then
			local mvpChunks: { string } = {}
			for i = 1, math.min(3, #reward.SquadMVP) do
				local entry = reward.SquadMVP[i]
				table.insert(mvpChunks, string.format("%s %s (%d)", entry.AwardBadge, entry.DisplayName, entry.ResolvedCount))
			end
			tallyMvpLabel.Text = table.concat(mvpChunks, "  •  ")
		else
			tallyMvpLabel.Text = ""
		end
	end

	local unlocks: { string } = {}
	for _, t in ipairs(reward.UnlockedTitles) do
		table.insert(unlocks, "🎖️ " .. t)
	end
	for _, s in ipairs(reward.UnlockedSkins) do
		table.insert(unlocks, "🧥 " .. s)
	end
	tallyUnlocksLabel.Text = if #unlocks > 0 then "UNLOCKED: " .. table.concat(unlocks, " • ") else ""

	-- Staggered celebratory reveal for Grade Badge, 4 Stat Tiles, Reward Strip & Unlocks
	tallyAnimSeq += 1
	local mySeq = tallyAnimSeq

	if tallyGradeScale then
		tallyGradeScale.Scale = 0.01
	end
	for _, tileScale in ipairs(tallyTileScales) do
		tileScale.Scale = 0.72
	end
	if tallyRewardScale then
		tallyRewardScale.Scale = 0.75
	end
	if tallyUnlocksScale then
		tallyUnlocksScale.Scale = if #unlocks > 0 then 0.75 else 1
	end

	tallyModal:Open()

	task.delay(0.06, function()
		if tallyAnimSeq ~= mySeq or not tallyGradeScale or not tallyGradeScale.Parent then
			return
		end
		TweenService:Create(tallyGradeScale, UITheme.Tweens.TallyPop, { Scale = 1 }):Play()
	end)

	for idx, tileScale in ipairs(tallyTileScales) do
		task.delay(0.16 + (idx - 1) * 0.07, function()
			if tallyAnimSeq ~= mySeq or not tileScale.Parent then
				return
			end
			TweenService:Create(tileScale, UITheme.Tweens.TallyPop, { Scale = 1 }):Play()
		end)
	end

	task.delay(0.46, function()
		if tallyAnimSeq ~= mySeq then
			return
		end
		if tallyRewardScale and tallyRewardScale.Parent then
			TweenService:Create(tallyRewardScale, UITheme.Tweens.TallyPop, { Scale = 1 }):Play()
		end
		if #unlocks > 0 and tallyUnlocksScale and tallyUnlocksScale.Parent then
			TweenService:Create(tallyUnlocksScale, UITheme.Tweens.TallyPop, { Scale = 1 }):Play()
		end
	end)
end

function UIController:Init()
	self:BuildUI()

	Network.OnClientEvent("ProfileUpdated", function(profile: Types.PlayerProfile)
		self:UpdateProfileHUD(profile)
		refreshConsumableBadges()
		if candyTopUpDialog and candyTopUpDialog:IsOpen() and activeTopUpOpts then
			if profile.CandyCanes >= activeTopUpOpts.RequiredCandies then
				local itemLabel = string.format("%s %s", activeTopUpOpts.ItemIcon, activeTopUpOpts.ItemName)
				self:CloseNotEnoughCandiesPrompt(false)
				self:ShowToast(
					string.format("🍬 Enough Candy Canes for %s! Click again to purchase.", itemLabel),
					UITheme.Colors.NiceGreen
				)
			elseif profile.CandyCanes ~= activeTopUpOpts.CurrentCandies then
				local updatedOpts: NotEnoughCandiesOptions = {
					ItemIcon = activeTopUpOpts.ItemIcon,
					ItemName = activeTopUpOpts.ItemName,
					ActionVerb = activeTopUpOpts.ActionVerb,
					RequiredCandies = activeTopUpOpts.RequiredCandies,
					CurrentCandies = profile.CandyCanes,
				}
				self:ShowNotEnoughCandiesPrompt(updatedOpts)
			end
		end
	end)

	LocalPlayer:GetAttributeChangedSignal("Consumable_PatrolBusPass"):Connect(refreshConsumableBadges)
	LocalPlayer:GetAttributeChangedSignal("Consumable_DogBiscuit"):Connect(refreshConsumableBadges)
	LocalPlayer:GetAttributeChangedSignal("IsVIP"):Connect(refreshConsumableBadges)
	LocalPlayer:GetAttributeChangedSignal("HasUnlimitedItems"):Connect(refreshConsumableBadges)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState, config: Types.MatchConfig)
		self:UpdateMatchHUD(state, config)
	end)

	CutsceneController:SetOnCutsceneStartCallback(function(_cutsceneType: Types.CutsceneType)
		self:CloseConfirmDialog(false)
		self:CloseNotEnoughCandiesPrompt(false)
		if activeSprintInput ~= nil then
			activeSprintInput = nil
			if onSprintHoldCallback then
				onSprintHoldCallback(false)
			end
		end
	end)

	CutsceneController:SetOnOutroFinishedCallback(function(_matchId: string)
		if pendingTally then
			local data = pendingTally
			pendingTally = nil
			self:ShowEndOfRoundTally(data.State, data.Reward, data.Config)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			if candyTopUpDialog and candyTopUpDialog:IsOpen() then
				self:CloseNotEnoughCandiesPrompt(true)
			elseif confirmDialog and confirmDialog:IsOpen() then
				self:CloseConfirmDialog(true)
			end
		end
	end)

	Network.OnClientEvent(
		"MatchEnded",
		function(state: Types.MatchState, reward: Types.RewardResult, config: Types.MatchConfig)
			self:CloseConfirmDialog(false)
			self:CloseNotEnoughCandiesPrompt(false)
			if CutsceneController:IsPlayingOutro() then
				activeMatchId = nil
				matchHudFrame.Visible = false
				backToLobbyBtn.Container.Visible = false
				noiseResetBoostBtn.Container.Visible = false
				timeFreezeBoostBtn.Container.Visible = false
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
		self:ShowToast(alertText, UITheme.Colors.NaughtyRed)
	end)

	Network.OnClientEvent("NoiseAlert", function(payload: Types.NoiseAlertPayload)
		if payload.StrikeTriggered then
			if matchHudStroke then
				matchHudStroke.Color = UITheme.Colors.NaughtyRed
				task.delay(1.6, function()
					if matchHudStroke and matchHudStroke.Parent then
						matchHudStroke.Color = UITheme.Colors.Gold
					end
				end)
			end
			self:ShowToast(
				string.format("🚨 STRIKE %d/%d! %s", payload.NoiseStrikes, payload.MaxNoiseStrikes, payload.Reason),
				UITheme.Colors.NaughtyRed
			)
		elseif payload.NoiseDelta >= 20 then
			self:ShowToast(
				string.format("🔊 +%d%% Noise! (%s)", payload.NoiseDelta, payload.Reason),
				UITheme.Colors.WarnAmber
			)
		end
	end)

	Network.OnClientEvent("NPCReaction", function(payload: Types.ReactionPayload)
		if payload.MatchId == "LOBBY_PRACTICE" then
			if activeMatchId ~= nil then
				return
			end
		elseif payload.MatchId ~= activeMatchId then
			return
		end

		local eval = payload.Evaluation
		local tag = if eval.MatchedReputation then "✅ NICE JOB" else "🔥 CHAOS"
		local msg = string.format("%s! %s (%+d ⭐)", tag, payload.NPCData.Name, eval.ScoreDelta)
		local color = if eval.MatchedReputation then UITheme.Colors.NiceGreen else UITheme.Colors.WarnAmber
		self:ShowToast(msg, color)
	end)

	Network.OnClientEvent("LobbyFeedback", function(message: string, style: string?)
		if type(message) ~= "string" or message == "" then
			return
		end
		local color = UITheme.Colors.Gold
		if style == "Success" then
			color = UITheme.Colors.NiceGreen
		elseif style == "Error" then
			color = UITheme.Colors.NaughtyRed
		elseif style == "Warn" then
			color = UITheme.Colors.WarnAmber
		end
		self:ShowToast(message, color)
	end)
	PriceCache.OnPricesUpdated(function()
		if noiseResetBoostBtn and noiseResetBoostBtn.Button.Parent then
			noiseResetBoostBtn.Button.Text =
				string.format("🔇 Clear • %d R$", PriceCache.GetDevProductPrice("SquadNoiseReset", 49))
		end
		if timeFreezeBoostBtn and timeFreezeBoostBtn.Button.Parent then
			timeFreezeBoostBtn.Button.Text =
				string.format("⏱️ +60s • %d R$", PriceCache.GetDevProductPrice("SquadTimeFreeze", 49))
		end
		if candyTopUpDialog and candyTopUpDialog:IsOpen() then
			candyTopUpDialog:RefreshPrices(function(packKey: string): number
				local def = (MonetizationConfig.DevProducts :: any)[packKey]
				return PriceCache.GetDevProductPrice(packKey, if def then def.PriceRobux else 0)
			end)
		end
	end)
end

function UIController:Start()
	PriceCache.StartFetch()
end

return UIController
