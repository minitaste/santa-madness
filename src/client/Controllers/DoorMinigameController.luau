--!strict
--[[
	DoorMinigameController.luau
	Client controller for the 3-Pin Front Door Lockpick Timing Minigame.
	Makes entering via locked Front Doors slower and riskier (noisy misses),
	encouraging players to climb exterior ladders and drop down chimneys instead.
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))

local LocalPlayer = Players.LocalPlayer
local LOCKPICK_SPACE_ACTION = "SantaSquadDoorLockpickSpace"
local TOUCH_SWEETSPOT_MULTIPLIER = 1.15
local TRACK_BASE_POS = UDim2.fromOffset(24, 88)
local PICK_DEBOUNCE_SECONDS = 0.08

type ActiveLockpick = {
	DoorId: string,
	PinCount: number,
	CurrentPin: number,
	BaseSpeed: number,
	SweetSpotWidth: number,
	BarValue: number,
	BarDirection: number,
	SavedWalkSpeed: number,
	SavedJumpPower: number,
	SavedJumpHeight: number,
	HeartbeatConn: RBXScriptConnection?,
	IsFinished: boolean,
}

local DoorMinigameController = {}

local screenGui: ScreenGui
local panelFrame: Frame
local headerLabel: TextLabel
local statusLabel: TextLabel
local tipLabel: TextLabel
local pinPips: { Frame } = {}
local trackFrame: Frame
local sweetZoneFrame: Frame
local needleFrame: Frame
local pickButton: UIComponents.TactileButton
local cancelButton: UIComponents.TactileButton

local activeSession: ActiveLockpick? = nil
local lastPickAttemptClock = 0

local function restoreMovement(savedSpeed: number, savedJumpPower: number, savedJumpHeight: number)
	local character = LocalPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		local baseAttr = LocalPlayer:GetAttribute("BaseWalkSpeed")
		local fallback = if type(baseAttr) == "number" then baseAttr else GameConfig.Movement.BaseWalkSpeed
		humanoid.WalkSpeed = if savedSpeed > 0 then savedSpeed else fallback
		humanoid.JumpPower = if savedJumpPower > 0 then savedJumpPower else 50
		humanoid.JumpHeight = if savedJumpHeight > 0 then savedJumpHeight else 7.2
	end
end

local function closeSession(notifyCancel: boolean)
	local session = activeSession
	if not session then
		return
	end
	activeSession = nil

	ContextActionService:UnbindAction(LOCKPICK_SPACE_ACTION)
	ProximityPromptService.Enabled = true

	if session.HeartbeatConn then
		session.HeartbeatConn:Disconnect()
		session.HeartbeatConn = nil
	end

	panelFrame.Visible = false
	trackFrame.Position = TRACK_BASE_POS
	restoreMovement(session.SavedWalkSpeed, session.SavedJumpPower, session.SavedJumpHeight)

	if notifyCancel and not session.IsFinished then
		Network.FireServer("DoorMinigameComplete", session.DoorId, false)
	end
end

local function getEffectiveSweetSpotWidth(session: ActiveLockpick): number
	local widthScale = math.max(0.14, session.SweetSpotWidth - (session.CurrentPin - 1) * 0.035)
	if ResponsiveUI.IsTouchMode() then
		widthScale = math.min(0.65, widthScale * TOUCH_SWEETSPOT_MULTIPLIER)
	end
	return widthScale
end

local function refreshPinUI(session: ActiveLockpick)
	headerLabel.Text = string.format("🔒 PICK FRONT DOOR LOCK  (Pin %d / %d)", session.CurrentPin, session.PinCount)

	for idx, pip in ipairs(pinPips) do
		pip.Visible = idx <= session.PinCount
		if idx < session.CurrentPin then
			pip.BackgroundColor3 = UITheme.Colors.NiceGreen
		elseif idx == session.CurrentPin then
			pip.BackgroundColor3 = UITheme.Colors.Gold
		else
			pip.BackgroundColor3 = UITheme.Colors.PanelDark
		end
	end

	-- Each successive pin gets slightly narrower and faster
	local widthScale = getEffectiveSweetSpotWidth(session)
	sweetZoneFrame.Size = UDim2.new(widthScale, 0, 1, 0)
	sweetZoneFrame.Position = UDim2.new(0.5 - widthScale * 0.5, 0, 0, 0)
end

local function attemptPickPin()
	local session = activeSession
	if not session or session.IsFinished then
		return
	end

	local now = os.clock()
	if (now - lastPickAttemptClock) < PICK_DEBOUNCE_SECONDS then
		return
	end
	lastPickAttemptClock = now

	local widthScale = getEffectiveSweetSpotWidth(session)
	local distFromCenter = math.abs(session.BarValue - 0.5)

	-- Button tactile pulse
	pickButton.Container.Size = UDim2.fromOffset(274, 48)
	TweenService:Create(
		pickButton.Container,
		TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(260, 44) }
	):Play()

	if distFromCenter <= widthScale * 0.5 then
		-- Pin unlocked!
		if session.CurrentPin >= session.PinCount then
			session.IsFinished = true
			SoundController:Play2D("LockpickUnlock")
			for _, pip in ipairs(pinPips) do
				pip.BackgroundColor3 = UITheme.Colors.NiceGreen
			end
			statusLabel.Text = "🔓 UNLOCKED! Swinging Front Door open..."
			statusLabel.TextColor3 = UITheme.Colors.NiceGreen
			Network.FireServer("DoorMinigameComplete", session.DoorId, true)
			task.delay(0.3, function()
				if activeSession == session then
					closeSession(false)
				end
			end)
		else
			SoundController:Play2D("LockpickPinSet", 1.0 + session.CurrentPin * 0.14)
			session.CurrentPin += 1
			session.BarValue = 0.05
			session.BarDirection = 1
			statusLabel.Text = "✅ CLICK! Pin set — keep going!"
			statusLabel.TextColor3 = UITheme.Colors.NiceGreen
			refreshPinUI(session)
		end
	else
		-- Missed pin -> loud metallic rattle + server noise penalty!
		SoundController:Play2D("LockpickMiss")
		statusLabel.Text = string.format("💥 CLANK! Missed pin (+%d Noise!)", GameConfig.Noise.DoorLockpickMissNoise)
		statusLabel.TextColor3 = UITheme.Colors.NaughtyRed
		Network.FireServer("DoorMinigameMiss", session.DoorId)

		-- Brief red shake feedback on the track (always anchored to TRACK_BASE_POS so rapid misses never drift)
		trackFrame.Position = TRACK_BASE_POS + UDim2.fromOffset(6, 0)
		TweenService:Create(
			trackFrame,
			TweenInfo.new(0.16, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
			{ Position = TRACK_BASE_POS }
		):Play()
	end
end

local function beginLockpick(payload: Types.DoorMinigamePayload)
	if activeSession then
		closeSession(true)
	end

	local character = LocalPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not humanoid or humanoid.Health <= 0 then
		Network.FireServer("DoorMinigameComplete", payload.DoorId, false)
		return
	end

	local baseAttr = LocalPlayer:GetAttribute("BaseWalkSpeed")
	local fallbackSpeed = if type(baseAttr) == "number" then baseAttr else GameConfig.Movement.BaseWalkSpeed
	local savedWalkSpeed = if humanoid.WalkSpeed > 0 then humanoid.WalkSpeed else fallbackSpeed
	local savedJumpPower = if humanoid.JumpPower > 0 then humanoid.JumpPower else 50
	local savedJumpHeight = if humanoid.JumpHeight > 0 then humanoid.JumpHeight else 7.2
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0

	local session: ActiveLockpick = {
		DoorId = payload.DoorId,
		PinCount = math.max(1, math.min(5, payload.PinCount)),
		CurrentPin = 1,
		BaseSpeed = payload.BaseSpeed,
		SweetSpotWidth = payload.SweetSpotWidth,
		BarValue = 0.05,
		BarDirection = 1,
		SavedWalkSpeed = savedWalkSpeed,
		SavedJumpPower = savedJumpPower,
		SavedJumpHeight = savedJumpHeight,
		HeartbeatConn = nil,
		IsFinished = false,
	}
	activeSession = session
	lastPickAttemptClock = os.clock()
	ProximityPromptService.Enabled = false
	trackFrame.Position = TRACK_BASE_POS

	-- Sink Space at high priority so pressing Space picks a pin without making the character jump
	ContextActionService:BindActionAtPriority(
		LOCKPICK_SPACE_ACTION,
		function(_actionName: string, inputState: Enum.UserInputState, _inputObject: InputObject)
			if inputState == Enum.UserInputState.Begin then
				attemptPickPin()
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		Enum.ContextActionPriority.High.Value + 50,
		Enum.KeyCode.Space
	)

	local hideHints = ResponsiveUI.HideKeyHints()
	pickButton:SetText(if hideHints then "🔓 PICK PIN" else "🔓 PICK PIN  [SPACE]")
	cancelButton:SetText(if hideHints then "Cancel" else "Cancel [TAB]")

	statusLabel.Text = "Stop the pick inside the green zone!"
	statusLabel.TextColor3 = UITheme.Colors.TextLight
	refreshPinUI(session)
	panelFrame.Visible = true

	session.HeartbeatConn = RunService.RenderStepped:Connect(function(dt: number)
		if activeSession ~= session or session.IsFinished then
			return
		end
		local char = LocalPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if not hum or hum.Health <= 0 then
			closeSession(true)
			return
		end

		local pinSpeed = session.BaseSpeed + (session.CurrentPin - 1) * 0.28
		session.BarValue += session.BarDirection * pinSpeed * dt
		if session.BarValue >= 1 then
			session.BarValue = 1
			session.BarDirection = -1
		elseif session.BarValue <= 0 then
			session.BarValue = 0
			session.BarDirection = 1
		end
		needleFrame.Position = UDim2.new(session.BarValue, -4, 0, -4)
	end)
end

local function buildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SantaSquadDoorMinigame"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 15
	screenGui.Parent = playerGui

	panelFrame = Instance.new("Frame")
	panelFrame.Name = "LockpickPanel"
	panelFrame.Size = UDim2.fromOffset(480, 206)
	panelFrame.AnchorPoint = Vector2.new(0.5, 1)
	panelFrame.Position = UDim2.new(0.5, 0, 1, -30)
	panelFrame.BackgroundColor3 = UITheme.Colors.PanelBg
	panelFrame.Visible = false
	panelFrame.Parent = screenGui
	UIComponents.ApplyCorner(panelFrame, 16)
	UIComponents.ApplyStroke(panelFrame, UITheme.Colors.Gold, 3)

	ResponsiveUI.BindScale(panelFrame, function()
		local fitScale = ResponsiveUI.GetModalScale(480, 220, 20, 28)
		local cap = if ResponsiveUI.IsCompactScreen() then 0.74 else 0.88
		return math.min(fitScale, cap)
	end)
	local function refreshPanelPos()
		if panelFrame.Parent then
			panelFrame.Position = if ResponsiveUI.IsCompactScreen()
				then UDim2.new(0.5, 0, 1, -12)
				else UDim2.new(0.5, 0, 1, -30)
		end
	end
	refreshPanelPos()
	ResponsiveUI.OnViewportChanged(refreshPanelPos)

	headerLabel = Instance.new("TextLabel")
	headerLabel.Size = UDim2.new(1, -24, 0, 28)
	headerLabel.Position = UDim2.fromOffset(12, 10)
	headerLabel.BackgroundTransparency = 1
	headerLabel.Font = UITheme.Fonts.Display
	headerLabel.TextColor3 = UITheme.Colors.GoldLight
	headerLabel.TextSize = 20
	headerLabel.Text = "🔒 PICK FRONT DOOR LOCK"
	headerLabel.Parent = panelFrame
	UIComponents.ApplyTextStroke(headerLabel, 1.5, UITheme.Colors.Outline)

	-- Pin progress pips
	local pipContainer = Instance.new("Frame")
	pipContainer.Name = "PinPips"
	pipContainer.Size = UDim2.fromOffset(150, 16)
	pipContainer.AnchorPoint = Vector2.new(0.5, 0)
	pipContainer.Position = UDim2.new(0.5, 0, 0, 40)
	pipContainer.BackgroundTransparency = 1
	pipContainer.Parent = panelFrame

	local pipLayout = Instance.new("UIListLayout")
	pipLayout.FillDirection = Enum.FillDirection.Horizontal
	pipLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	pipLayout.Padding = UDim.new(0, 10)
	pipLayout.Parent = pipContainer

	for i = 1, 5 do
		local pip = Instance.new("Frame")
		pip.Name = "PinPip_" .. tostring(i)
		pip.Size = UDim2.fromOffset(22, 12)
		pip.BackgroundColor3 = UITheme.Colors.PanelDark
		pip.Visible = i <= 3
		pip.Parent = pipContainer
		UIComponents.ApplyCorner(pip, 6)
		UIComponents.ApplyStroke(pip, UITheme.Colors.Outline, 1.5)
		table.insert(pinPips, pip)
	end

	statusLabel = Instance.new("TextLabel")
	statusLabel.Size = UDim2.new(1, -24, 0, 22)
	statusLabel.Position = UDim2.fromOffset(12, 60)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Font = UITheme.Fonts.Body
	statusLabel.TextColor3 = UITheme.Colors.TextLight
	statusLabel.TextSize = 14
	statusLabel.Text = "Stop the pick inside the green zone!"
	statusLabel.Parent = panelFrame

	-- Timing bar track (also tappable directly on mobile/PC for instant pin picks)
	trackFrame = Instance.new("Frame")
	trackFrame.Name = "LockpickTrack"
	trackFrame.Size = UDim2.new(1, -48, 0, 28)
	trackFrame.Position = TRACK_BASE_POS
	trackFrame.BackgroundColor3 = UITheme.Colors.PanelDark
	trackFrame.Active = true
	trackFrame.Parent = panelFrame
	UIComponents.ApplyCorner(trackFrame, 10)
	UIComponents.ApplyStroke(trackFrame, UITheme.Colors.Outline, 2)
	trackFrame.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			attemptPickPin()
		end
	end)

	sweetZoneFrame = Instance.new("Frame")
	sweetZoneFrame.Name = "SweetZone"
	sweetZoneFrame.Size = UDim2.new(0.24, 0, 1, 0)
	sweetZoneFrame.Position = UDim2.new(0.38, 0, 0, 0)
	sweetZoneFrame.BackgroundColor3 = UITheme.Colors.NiceGreen
	sweetZoneFrame.Parent = trackFrame
	UIComponents.ApplyCorner(sweetZoneFrame, 8)

	needleFrame = Instance.new("Frame")
	needleFrame.Name = "Needle"
	needleFrame.Size = UDim2.new(0, 8, 1, 8)
	needleFrame.Position = UDim2.new(0.05, -4, 0, -4)
	needleFrame.BackgroundColor3 = UITheme.Colors.TextLight
	needleFrame.ZIndex = 5
	needleFrame.Parent = trackFrame
	UIComponents.ApplyCorner(needleFrame, 4)
	UIComponents.ApplyStroke(needleFrame, UITheme.Colors.Outline, 2)

	-- Action buttons row
	pickButton = UIComponents.CreateButton({
		Name = "PickPinButton",
		Text = "🔓 PICK PIN  [SPACE]",
		Size = UDim2.fromOffset(260, 44),
		Position = UDim2.fromOffset(24, 126),
		Style = "Green",
		TextSize = 17,
		LipHeight = 4,
		Parent = panelFrame,
	})
	-- Fire on press-down (InputBegan) instead of release (Activated) so timing-bar picks have zero release lag
	pickButton.Button.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.Touch
			or input.UserInputType == Enum.UserInputType.MouseButton1
		then
			attemptPickPin()
		end
	end)

	cancelButton = UIComponents.CreateButton({
		Name = "CancelLockpickButton",
		Text = "Cancel [TAB]",
		Size = UDim2.fromOffset(156, 44),
		Position = UDim2.fromOffset(300, 126),
		Style = "Red",
		TextSize = 15,
		LipHeight = 4,
		Parent = panelFrame,
	})
	cancelButton.Button.Activated:Connect(function()
		closeSession(true)
	end)

	tipLabel = Instance.new("TextLabel")
	tipLabel.Size = UDim2.new(1, -24, 0, 20)
	tipLabel.Position = UDim2.fromOffset(12, 178)
	tipLabel.BackgroundTransparency = 1
	tipLabel.Font = UITheme.Fonts.Body
	tipLabel.TextColor3 = UITheme.Colors.GoldLight
	tipLabel.TextSize = 12
	tipLabel.Text = "💡 Tip: Climb the exterior ladder & drop down the chimney for faster entry!"
	tipLabel.Parent = panelFrame
end

function DoorMinigameController:Init()
	buildUI()

	Network.OnClientEvent("BeginDoorMinigame", function(payload: Types.DoorMinigamePayload)
		if type(payload) == "table" and type(payload.DoorId) == "string" then
			beginLockpick(payload)
		end
	end)

	Network.OnClientEvent("MatchEnded", function()
		closeSession(false)
	end)

	Network.OnClientEvent("ReturnToLobby", function()
		closeSession(false)
	end)

	Network.OnClientEvent("PlayCutscene", function()
		closeSession(true)
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, _gameProcessed: boolean)
		if not activeSession then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.Tab
			or input.KeyCode == Enum.KeyCode.Backspace
			or input.KeyCode == Enum.KeyCode.Escape
		then
			closeSession(true)
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.E then
			attemptPickPin()
		end
	end)
end

function DoorMinigameController:Start() end

return DoorMinigameController
