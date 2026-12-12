--!strict
--[[
	EmoteController.luau
	Manages the free emotions system on the client:
	- Animated Squid Game-style circular radial emote wheel bound to [Q]
	  * Tap [Q] to toggle wheel open/closed (click a slice or press 1-8)
	  * Hold [Q] (>= 0.22s), aim cursor at a slice, release [Q] to trigger
	  * Animated bottom-right [Q] Emotes HUD pill with active pulse & duration bar
	- Hybrid R15 & R6 character animations delegated to EmoteAnimator
	- Animated overhead comic emotion BillboardGui + per-emote festive ParticleEmitter
	- Auto-cancels looping/full-body emotes smoothly when the local player walks or jumps
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local EmoteConfig = require(Shared:WaitForChild("Config"):WaitForChild("EmoteConfig"))

local ClientFolder = script.Parent.Parent
local UIFolder = ClientFolder:WaitForChild("UI")
local UtilFolder = ClientFolder:WaitForChild("Util")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))
local EmoteAnimator = require(UtilFolder:WaitForChild("EmoteAnimator"))
local CutsceneController = require(script.Parent:WaitForChild("CutsceneController"))
local InteractionController = require(script.Parent:WaitForChild("InteractionController"))

local EmoteController = {}

local HOLD_THRESHOLD_SECONDS = 0.22
local WHEEL_RADIUS_PX = 142
local CENTER_DEADZONE_PX = 50
local SLOT_COUNT = #EmoteConfig.Order
local BUBBLE_BASE_OFFSET = Vector3.new(0, 4.6, 0)

local TWEEN_BACKDROP_IN = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_BACKDROP_OUT = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local TWEEN_SLOT_POP_IN = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local TWEEN_ICON_WIGGLE = TweenInfo.new(0.42, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local TWEEN_HUB_PULSE = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local TWEEN_POINTER = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local TWEEN_HUD_PULSE = TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

type WheelSlotUI = {
	Index: number,
	EmoteDef: Types.EmoteDefinition,
	AngleDeg: number,
	RestOffsetX: number,
	RestOffsetY: number,
	Button: TextButton,
	Scale: UIScale,
	Stroke: UIStroke,
	IconLabel: TextLabel,
	IconScale: UIScale,
	NameLabel: TextLabel,
	IconWiggleTween: Tween?,
}

type ActiveEmoteVisual = {
	UserId: number,
	EmoteDef: Types.EmoteDefinition,
	Sequence: number,
	Character: Model,
	Humanoid: Humanoid,
	StartedAt: number,
	Billboard: BillboardGui?,
	BillboardScale: UIScale?,
	Particles: ParticleEmitter?,
}

local screenGui: ScreenGui
local wheelBackdrop: TextButton
local wheelContainer: Frame
local wheelScale: UIScale
local pointerPivot: Frame
local pointerDot: Frame
local centerHub: TextButton
local centerHubScale: UIScale
local centerHubStroke: UIStroke
local centerIconLabel: TextLabel
local centerTitleLabel: TextLabel
local centerSubLabel: TextLabel
local hudPillButton: TextButton
local hudPillScale: UIScale
local hudPillStroke: UIStroke
local hudPillLabel: TextLabel
local hudPillProgressFill: Frame
local hudPillPulseTween: Tween? = nil
local hudPillProgressTween: Tween? = nil

local wheelSlots: { WheelSlotUI } = {}
local isWheelOpen = false
local wheelAnimGen = 0
local isQHeld = false
local qHoldStartClock = 0
local hoveredSlotIndex: number? = nil

local activeVisuals: { [number]: ActiveEmoteVisual } = {}
local steppedConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil
local lastLocalStopRequestClock = 0

local NUMBER_KEY_TO_INDEX: { [Enum.KeyCode]: number } = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.Five] = 5,
	[Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7,
	[Enum.KeyCode.Eight] = 8,
}

--------------------------------------------------------------------------------
-- Overhead Emotion Bubble & Per-Emote Festive Particles
--------------------------------------------------------------------------------

local function createEmotionBillboard(head: BasePart, emoteDef: Types.EmoteDefinition): (BillboardGui, UIScale)
	local existing = head:FindFirstChild("SantaEmoteBubble")
	if existing then
		existing:Destroy()
	end

	local bGui = Instance.new("BillboardGui")
	bGui.Name = "SantaEmoteBubble"
	bGui.Adornee = head
	bGui.Size = UDim2.fromOffset(210, 56)
	bGui.StudsOffset = BUBBLE_BASE_OFFSET
	bGui.MaxDistance = 85
	bGui.AlwaysOnTop = false
	bGui.Parent = head

	local pill = Instance.new("Frame")
	pill.Name = "Pill"
	pill.Size = UDim2.fromScale(1, 1)
	pill.AnchorPoint = Vector2.new(0.5, 0.5)
	pill.Position = UDim2.fromScale(0.5, 0.5)
	pill.BackgroundColor3 = UITheme.Colors.PanelDark
	pill.BackgroundTransparency = 0.08
	pill.Parent = bGui
	UIComponents.ApplyCorner(pill, 16)
	UIComponents.ApplyStroke(pill, emoteDef.AccentColor, 2.8)
	UIComponents.ApplyGloss(pill, Color3.fromRGB(255, 255, 255))

	local scale = Instance.new("UIScale")
	scale.Scale = 0.45
	scale.Parent = pill
	TweenService:Create(scale, UITheme.Tweens.PopIn, { Scale = 1 }):Play()

	local iconLbl = Instance.new("TextLabel")
	iconLbl.Size = UDim2.fromOffset(42, 42)
	iconLbl.Position = UDim2.new(0, 8, 0.5, 0)
	iconLbl.AnchorPoint = Vector2.new(0, 0.5)
	iconLbl.BackgroundTransparency = 1
	iconLbl.Font = UITheme.Fonts.Display
	iconLbl.TextSize = 30
	iconLbl.Text = emoteDef.Icon
	iconLbl.Parent = pill

	local textLbl = Instance.new("TextLabel")
	textLbl.Size = UDim2.new(1, -58, 1, -8)
	textLbl.Position = UDim2.fromOffset(52, 4)
	textLbl.BackgroundTransparency = 1
	textLbl.Font = UITheme.Fonts.Display
	textLbl.TextColor3 = UITheme.Colors.TextLight
	textLbl.TextSize = 17
	textLbl.TextScaled = true
	textLbl.TextXAlignment = Enum.TextXAlignment.Left
	textLbl.Text = emoteDef.BubbleText
	textLbl.Parent = pill
	UIComponents.ApplyTextStroke(textLbl, 1.8, UITheme.Colors.Outline)

	return bGui, scale
end

local function createEmotionParticles(hrp: BasePart, emoteDef: Types.EmoteDefinition): ParticleEmitter
	local existing = hrp:FindFirstChild("SantaEmoteParticles")
	if existing then
		existing:Destroy()
	end

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "SantaEmoteParticles"
	emitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, emoteDef.ParticleColor),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
	})

	local style = emoteDef.ParticleStyle
	if style == "Tears" then
		emitter.LightEmission = 0.45
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.28),
			NumberSequenceKeypoint.new(0.7, 0.22),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(0.65, 1.05)
		emitter.Speed = NumberRange.new(2.0, 3.8)
		emitter.SpreadAngle = Vector2.new(55, 55)
		emitter.Acceleration = Vector3.new(0, -14, 0)
		emitter.Rate = 18
		emitter.Parent = hrp
		emitter:Emit(10)
	elseif style == "Snow" then
		emitter.LightEmission = 0.85
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.36),
			NumberSequenceKeypoint.new(0.6, 0.28),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(1.1, 1.85)
		emitter.Speed = NumberRange.new(1.8, 4.2)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, -1.6, 0)
		emitter.Drag = 2.4
		emitter.RotSpeed = NumberRange.new(-120, 120)
		emitter.Rate = 22
		emitter.Parent = hrp
		emitter:Emit(18)
	elseif style == "Notes" then
		emitter.LightEmission = 0.8
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42),
			NumberSequenceKeypoint.new(0.6, 0.30),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(0.8, 1.35)
		emitter.Speed = NumberRange.new(2.2, 4.5)
		emitter.SpreadAngle = Vector2.new(120, 120)
		emitter.Acceleration = Vector3.new(0, 4.2, 0)
		emitter.RotSpeed = NumberRange.new(-90, 90)
		emitter.Rate = 16
		emitter.Parent = hrp
		emitter:Emit(16)
	elseif style == "Burst" then
		emitter.LightEmission = 0.85
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.48),
			NumberSequenceKeypoint.new(0.55, 0.28),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(0.55, 0.95)
		emitter.Speed = NumberRange.new(4.2, 7.6)
		emitter.SpreadAngle = Vector2.new(160, 160)
		emitter.Drag = 3.0
		emitter.Rate = if emoteDef.IsLooping then 16 else 24
		emitter.Parent = hrp
		emitter:Emit(20)
	else
		-- Default "Sparkle"
		emitter.LightEmission = 0.8
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42),
			NumberSequenceKeypoint.new(0.65, 0.24),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(0.65, 1.15)
		emitter.Speed = NumberRange.new(2.5, 5.2)
		emitter.SpreadAngle = Vector2.new(140, 140)
		emitter.Acceleration = Vector3.new(0, 1.8, 0)
		emitter.Rate = if emoteDef.IsLooping then 14 else 22
		emitter.Parent = hrp
		emitter:Emit(14)
	end

	return emitter
end

--------------------------------------------------------------------------------
-- Active Emote Lifecycle & HUD Pill Feedback
--------------------------------------------------------------------------------

local function stopHudPillTweens()
	if hudPillPulseTween then
		hudPillPulseTween:Cancel()
		hudPillPulseTween = nil
	end
	if hudPillProgressTween then
		hudPillProgressTween:Cancel()
		hudPillProgressTween = nil
	end
end

local function refreshHudPillState()
	if not hudPillStroke or not hudPillLabel or not hudPillProgressFill then
		return
	end
	stopHudPillTweens()

	local localActive = activeVisuals[LocalPlayer.UserId]
	if localActive then
		local def = localActive.EmoteDef
		hudPillStroke.Color = def.AccentColor
		hudPillStroke.Thickness = 2.5
		hudPillLabel.Text = string.format("%s %s", def.Icon, def.DisplayName)
		hudPillLabel.TextColor3 = def.AccentColor

		local pulseTween = TweenService:Create(hudPillStroke, TWEEN_HUD_PULSE, { Thickness = 3.6 })
		hudPillPulseTween = pulseTween
		pulseTween:Play()

		hudPillProgressFill.BackgroundColor3 = def.AccentColor
		hudPillProgressFill.Visible = true
		hudPillProgressFill.Size = UDim2.fromScale(1, 1)

		if not def.IsLooping and def.DurationSeconds > 0 then
			local remaining = math.max(0.05, def.DurationSeconds - (os.clock() - localActive.StartedAt))
			local progTween = TweenService:Create(
				hudPillProgressFill,
				TweenInfo.new(remaining, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
				{ Size = UDim2.fromScale(0, 1) }
			)
			hudPillProgressTween = progTween
			progTween:Play()
		end
	else
		hudPillStroke.Color = UITheme.Colors.Gold
		hudPillStroke.Thickness = 2.5
		hudPillLabel.Text = "😄 Emotes"
		hudPillLabel.TextColor3 = UITheme.Colors.GoldLight
		hudPillProgressFill.Visible = false
		hudPillProgressFill.Size = UDim2.fromScale(0, 1)
	end
end

local function pulseHudPillKeyPress()
	if not hudPillScale then
		return
	end
	hudPillScale.Scale = 0.93
	TweenService:Create(hudPillScale, UITheme.Tweens.Quick, { Scale = 1 }):Play()
end

local function ensureSteppedLoop()
	if steppedConn then
		return
	end
	steppedConn = RunService.PreSimulation:Connect(function()
		local now = os.clock()
		local anyVisualActive = false

		for userId, visual in pairs(activeVisuals) do
			if not visual.Character.Parent or not visual.Humanoid.Parent or visual.Humanoid.Health <= 0 then
				EmoteController:StopVisualForUser(userId, true)
			else
				anyVisualActive = true
				local elapsed = now - visual.StartedAt

				-- Gentle float on overhead emotion bubble
				if visual.Billboard and visual.Billboard.Parent then
					local bob = math.sin(elapsed * 3.6) * 0.14
					visual.Billboard.StudsOffset = BUBBLE_BASE_OFFSET + Vector3.new(0, bob, 0)
				end

				-- Auto-cancel local player's emote on movement/jump when configured
				if userId == LocalPlayer.UserId and visual.EmoteDef.CancelOnMove then
					local moving = visual.Humanoid.MoveDirection.Magnitude > 0.1 or visual.Humanoid.Jump
					if moving and elapsed > 0.2 and (now - lastLocalStopRequestClock) > 0.25 then
						lastLocalStopRequestClock = now
						Network.FireServer("StopEmote")
					end
				end
			end
		end

		-- Step hybrid character animations (active + smooth blend-out sessions)
		EmoteAnimator.Step()

		if not anyVisualActive and not EmoteAnimator.HasActiveOrFading() and steppedConn then
			steppedConn:Disconnect()
			steppedConn = nil
		end
	end)
end

function EmoteController:StopVisualForUser(userId: number, immediate: boolean?)
	local visual = activeVisuals[userId]
	if not visual then
		EmoteAnimator.Stop(userId, immediate)
		return
	end
	activeVisuals[userId] = nil

	EmoteAnimator.Stop(userId, immediate)
	if EmoteAnimator.HasActiveOrFading() then
		ensureSteppedLoop()
	end

	if visual.Billboard and visual.Billboard.Parent then
		local bGui = visual.Billboard
		local bScale = visual.BillboardScale
		if not immediate and bScale and bScale.Parent then
			TweenService:Create(bScale, UITheme.Tweens.PopOut, { Scale = 0.2 }):Play()
			task.delay(0.15, function()
				if bGui and bGui.Parent then
					bGui:Destroy()
				end
			end)
		else
			bGui:Destroy()
		end
	end

	if visual.Particles and visual.Particles.Parent then
		visual.Particles.Enabled = false
		local emitter = visual.Particles
		task.delay(1.4, function()
			if emitter and emitter.Parent then
				emitter:Destroy()
			end
		end)
	end

	if userId == LocalPlayer.UserId then
		refreshHudPillState()
		if isWheelOpen then
			self:RefreshCenterHub()
		end
	end
end

function EmoteController:StartVisualForUser(userId: number, emoteId: Types.EmoteId, sequence: number)
	local emoteDef = EmoteConfig.GetEmote(emoteId)
	if not emoteDef then
		return
	end

	local targetPlayer = Players:GetPlayerByUserId(userId)
	if not targetPlayer then
		return
	end
	local character = targetPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local head = if character then character:FindFirstChild("Head") :: BasePart? else nil
	if not character or not humanoid or not hrp or humanoid.Health <= 0 then
		return
	end

	-- Clean up any existing emote on this player first
	self:StopVisualForUser(userId, true)

	local isLocal = userId == LocalPlayer.UserId
	EmoteAnimator.Start(userId, character, humanoid, emoteDef, isLocal)

	local billboard: BillboardGui? = nil
	local billboardScale: UIScale? = nil
	if head then
		billboard, billboardScale = createEmotionBillboard(head, emoteDef)
	end

	local visual: ActiveEmoteVisual = {
		UserId = userId,
		EmoteDef = emoteDef,
		Sequence = sequence,
		Character = character,
		Humanoid = humanoid,
		StartedAt = os.clock(),
		Billboard = billboard,
		BillboardScale = billboardScale,
		Particles = createEmotionParticles(hrp, emoteDef),
	}

	activeVisuals[userId] = visual
	ensureSteppedLoop()

	if isLocal then
		refreshHudPillState()
	end
end

--------------------------------------------------------------------------------
-- Radial Wheel UI & Animations (Squid Game-Style on Q)
--------------------------------------------------------------------------------

local function updateCenterHubPreview(slotIndex: number?)
	if not centerIconLabel or not centerTitleLabel or not centerSubLabel then
		return
	end

	if centerHubScale then
		centerHubScale.Scale = 0.94
		TweenService:Create(centerHubScale, TWEEN_HUB_PULSE, { Scale = 1 }):Play()
	end

	if slotIndex and wheelSlots[slotIndex] then
		local def = wheelSlots[slotIndex].EmoteDef
		centerIconLabel.Text = def.Icon
		centerTitleLabel.Text = def.DisplayName
		centerTitleLabel.TextColor3 = def.AccentColor
		centerSubLabel.Text = if isQHeld then "Release [Q]" else "Click or [" .. tostring(slotIndex) .. "]"
		centerHubStroke.Color = def.AccentColor
		return
	end

	local localActive = activeVisuals[LocalPlayer.UserId]
	local hideHints = ResponsiveUI.HideKeyHints()
	if localActive then
		centerIconLabel.Text = "X"
		centerIconLabel.TextColor3 = UITheme.Colors.NaughtyRed
		centerTitleLabel.Text = "STOP"
		centerTitleLabel.TextColor3 = UITheme.Colors.NaughtyRed
		centerSubLabel.Text = if hideHints then "Tap to cancel" else "Click to cancel"
		centerHubStroke.Color = UITheme.Colors.NaughtyRed
	else
		centerIconLabel.Text = "😄"
		centerTitleLabel.Text = "EMOTES"
		centerTitleLabel.TextColor3 = UITheme.Colors.GoldLight
		centerSubLabel.Text = if hideHints then "TAP EMOTE" else "FREE • [1-8]"
		centerHubStroke.Color = UITheme.Colors.Gold
	end
end

function EmoteController:RefreshCenterHub()
	updateCenterHubPreview(hoveredSlotIndex)
end

local function stopSlotIconWiggle(slot: WheelSlotUI)
	if slot.IconWiggleTween then
		slot.IconWiggleTween:Cancel()
		slot.IconWiggleTween = nil
	end
	TweenService:Create(slot.IconLabel, UITheme.Tweens.Quick, { Rotation = 0 }):Play()
	TweenService:Create(slot.IconScale, UITheme.Tweens.Quick, { Scale = 1 }):Play()
end

local function setHoveredSlot(newIndex: number?)
	if hoveredSlotIndex == newIndex then
		return
	end

	if hoveredSlotIndex and wheelSlots[hoveredSlotIndex] then
		local prev = wheelSlots[hoveredSlotIndex]
		TweenService:Create(prev.Scale, UITheme.Tweens.Quick, { Scale = 1 }):Play()
		prev.Button.BackgroundColor3 = UITheme.Colors.PanelBg
		prev.Stroke.Color = UITheme.Colors.Outline
		prev.Stroke.Thickness = 2.5
		stopSlotIconWiggle(prev)
	end

	hoveredSlotIndex = newIndex

	if newIndex and wheelSlots[newIndex] then
		local curr = wheelSlots[newIndex]
		TweenService:Create(curr.Scale, UITheme.Tweens.Quick, { Scale = 1.15 }):Play()
		curr.Button.BackgroundColor3 = UITheme.Colors.PanelBgLight
		curr.Stroke.Color = curr.EmoteDef.AccentColor
		curr.Stroke.Thickness = 3.5

		-- Animated icon bounce + gentle tilt wiggle
		TweenService:Create(curr.IconScale, UITheme.Tweens.PopIn, { Scale = 1.18 }):Play()
		curr.IconLabel.Rotation = -9
		local wiggleTween = TweenService:Create(curr.IconLabel, TWEEN_ICON_WIGGLE, { Rotation = 9 })
		curr.IconWiggleTween = wiggleTween
		wiggleTween:Play()

		-- Rotate glowing selection pointer toward the hovered slice
		if pointerPivot and pointerDot then
			pointerPivot.Visible = true
			pointerDot.BackgroundColor3 = curr.EmoteDef.AccentColor
			TweenService:Create(pointerPivot, TWEEN_POINTER, { Rotation = curr.AngleDeg }):Play()
		end
	else
		if pointerPivot then
			pointerPivot.Visible = false
		end
	end

	updateCenterHubPreview(newIndex)
end

local function computeWheelBaseScale(): number
	return ResponsiveUI.GetModalScale(424, 424, 24, 24)
end

local function updateRadialHoverFromPointer()
	if not isWheelOpen or not wheelContainer or ResponsiveUI.IsTouchMode() then
		return
	end

	local mouseLoc = UserInputService:GetMouseLocation()
	local insetTopLeft = GuiService:GetGuiInset()
	local pointer = Vector2.new(mouseLoc.X, mouseLoc.Y - insetTopLeft.Y)

	local absPos = wheelContainer.AbsolutePosition
	local absSize = wheelContainer.AbsoluteSize
	local center = absPos + (absSize * 0.5)
	local delta = pointer - center

	if delta.Magnitude < CENTER_DEADZONE_PX then
		setHoveredSlot(nil)
		return
	end

	-- Angle in radians where 0 is 12 o'clock (-Y) increasing clockwise
	local angle = math.atan2(delta.X, -delta.Y)
	if angle < 0 then
		angle += math.pi * 2
	end

	local sectorSize = (math.pi * 2) / SLOT_COUNT
	local idx = (math.floor((angle + sectorSize * 0.5) / sectorSize) % SLOT_COUNT) + 1
	setHoveredSlot(idx)
end

function EmoteController:OpenWheel()
	if isWheelOpen then
		return
	end
	if CutsceneController:IsPlaying() or InteractionController:IsBusy() then
		return
	end

	isWheelOpen = true
	wheelAnimGen += 1
	local myGen = wheelAnimGen
	hoveredSlotIndex = nil

	wheelBackdrop.Visible = true
	wheelBackdrop.BackgroundTransparency = 1
	TweenService:Create(wheelBackdrop, TWEEN_BACKDROP_IN, { BackgroundTransparency = 0.62 }):Play()

	local targetWheelScale = computeWheelBaseScale()
	wheelScale.Scale = targetWheelScale * 0.78
	TweenService:Create(wheelScale, UITheme.Tweens.PopIn, { Scale = targetWheelScale }):Play()

	if centerHubScale then
		centerHubScale.Scale = 0.68
		TweenService:Create(centerHubScale, UITheme.Tweens.PopIn, { Scale = 1 }):Play()
	end
	if pointerPivot then
		pointerPivot.Visible = false
	end

	-- Staggered radial pop-in for all 8 emotion slots
	for i, slot in ipairs(wheelSlots) do
		stopSlotIconWiggle(slot)
		slot.Button.BackgroundColor3 = UITheme.Colors.PanelBg
		slot.Stroke.Color = UITheme.Colors.Outline
		slot.Stroke.Thickness = 2.5
		slot.Scale.Scale = 0.55
		slot.Button.Position = UDim2.new(0.5, math.round(slot.RestOffsetX * 0.78), 0.5, math.round(slot.RestOffsetY * 0.78))

		task.delay((i - 1) * 0.015, function()
			if wheelAnimGen ~= myGen or not isWheelOpen then
				return
			end
			TweenService:Create(slot.Scale, TWEEN_SLOT_POP_IN, { Scale = 1 }):Play()
			TweenService:Create(slot.Button, TWEEN_SLOT_POP_IN, {
				Position = UDim2.new(0.5, slot.RestOffsetX, 0.5, slot.RestOffsetY),
			}):Play()
		end)
	end

	updateCenterHubPreview(nil)

	if not renderConn then
		renderConn = RunService.RenderStepped:Connect(function()
			if not isWheelOpen then
				return
			end
			if CutsceneController:IsPlaying() or InteractionController:IsBusy() then
				self:CloseWheel()
				return
			end
			updateRadialHoverFromPointer()
		end)
	end
end

function EmoteController:CloseWheel()
	if not isWheelOpen then
		return
	end
	isWheelOpen = false
	wheelAnimGen += 1
	local myGen = wheelAnimGen
	setHoveredSlot(nil)

	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end

	TweenService:Create(wheelBackdrop, TWEEN_BACKDROP_OUT, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(wheelScale, UITheme.Tweens.PopOut, { Scale = computeWheelBaseScale() * 0.82 }):Play()
	task.delay(0.15, function()
		if wheelAnimGen == myGen and not isWheelOpen and wheelBackdrop and wheelBackdrop.Parent then
			wheelBackdrop.Visible = false
		end
	end)
end

function EmoteController:TriggerEmoteByIndex(index: number)
	local slot = wheelSlots[index]
	if not slot then
		return
	end

	-- Tactile selection confirmation pop before closing
	slot.Stroke.Color = Color3.fromRGB(255, 255, 255)
	slot.Stroke.Thickness = 4
	TweenService:Create(slot.Scale, UITheme.Tweens.Press, { Scale = 1.24 }):Play()

	Network.FireServer("PlayEmote", slot.EmoteDef.Id)
	self:CloseWheel()
end

function EmoteController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SantaSquadEmotes"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 15
	screenGui.Parent = playerGui

	-- 1. Bottom-Right Always-Visible [Q] Emotes HUD Pill
	hudPillButton = Instance.new("TextButton")
	hudPillButton.Name = "EmotesHudPill"
	hudPillButton.Size = UDim2.fromOffset(162, 40)
	hudPillButton.AnchorPoint = Vector2.new(1, 1)
	hudPillButton.Position = UDim2.new(1, -18, 1, -20)
	hudPillButton.BackgroundColor3 = UITheme.Colors.PanelBg
	hudPillButton.AutoButtonColor = false
	hudPillButton.ClipsDescendants = true
	hudPillButton.Text = ""
	hudPillButton.Parent = screenGui
	UIComponents.ApplyCorner(hudPillButton, 12)
	hudPillStroke = UIComponents.ApplyStroke(hudPillButton, UITheme.Colors.Gold, 2.5)
	UIComponents.ApplyGloss(hudPillButton, Color3.fromRGB(255, 255, 255))
	UIComponents.CreateKeyCap(hudPillButton, "Q")

	hudPillScale = Instance.new("UIScale")
	hudPillScale.Scale = 1
	hudPillScale.Parent = hudPillButton

	hudPillLabel = Instance.new("TextLabel")
	hudPillLabel.Size = UDim2.new(1, -40, 1, -4)
	hudPillLabel.Position = UDim2.fromOffset(36, 0)
	hudPillLabel.BackgroundTransparency = 1
	hudPillLabel.Font = UITheme.Fonts.Display
	hudPillLabel.TextColor3 = UITheme.Colors.GoldLight
	hudPillLabel.TextSize = 15
	hudPillLabel.TextXAlignment = Enum.TextXAlignment.Left
	hudPillLabel.Text = "😄 Emotes"
	hudPillLabel.Parent = hudPillButton
	UIComponents.ApplyTextStroke(hudPillLabel, 1.5, UITheme.Colors.Outline)

	-- Bottom progress bar inside [Q] pill for active emote duration / looping glow
	local progressTrack = Instance.new("Frame")
	progressTrack.Name = "ProgressTrack"
	progressTrack.Size = UDim2.new(1, -12, 0, 4)
	progressTrack.AnchorPoint = Vector2.new(0.5, 1)
	progressTrack.Position = UDim2.new(0.5, 0, 1, -3)
	progressTrack.BackgroundColor3 = UITheme.Colors.PanelDark
	progressTrack.BackgroundTransparency = 0.4
	progressTrack.BorderSizePixel = 0
	progressTrack.Parent = hudPillButton
	UIComponents.ApplyCorner(progressTrack, 999)

	hudPillProgressFill = Instance.new("Frame")
	hudPillProgressFill.Name = "ProgressFill"
	hudPillProgressFill.Size = UDim2.fromScale(0, 1)
	hudPillProgressFill.BackgroundColor3 = UITheme.Colors.Gold
	hudPillProgressFill.BorderSizePixel = 0
	hudPillProgressFill.Visible = false
	hudPillProgressFill.Parent = progressTrack
	UIComponents.ApplyCorner(hudPillProgressFill, 999)

	hudPillButton.MouseEnter:Connect(function()
		TweenService:Create(hudPillScale, UITheme.Tweens.Quick, { Scale = 1.06 }):Play()
	end)
	hudPillButton.MouseLeave:Connect(function()
		TweenService:Create(hudPillScale, UITheme.Tweens.Quick, { Scale = 1 }):Play()
	end)
	hudPillButton.MouseButton1Down:Connect(function()
		TweenService:Create(hudPillScale, UITheme.Tweens.Press, { Scale = 0.94 }):Play()
	end)
	hudPillButton.MouseButton1Up:Connect(function()
		TweenService:Create(hudPillScale, UITheme.Tweens.Quick, { Scale = 1.06 }):Play()
	end)
	hudPillButton.Activated:Connect(function()
		if isWheelOpen then
			self:CloseWheel()
		else
			self:OpenWheel()
		end
	end)

	local function refreshEmotePillLayout()
		if not hudPillButton or not hudPillButton.Parent then
			return
		end
		if ResponsiveUI.IsTouchMode() then
			-- Move Emotes pill off Roblox's bottom-right mobile Jump button into the top-left utility slot
			hudPillButton.AnchorPoint = Vector2.new(0, 0)
			hudPillButton.Size = UDim2.fromOffset(114, 34)
			hudPillButton.Position = UDim2.fromOffset(10, ResponsiveUI.GetTopInset() + 2)
			hudPillLabel.Position = UDim2.fromOffset(8, 0)
			hudPillLabel.Size = UDim2.new(1, -16, 1, -4)
			hudPillLabel.TextXAlignment = Enum.TextXAlignment.Center
			hudPillLabel.TextSize = 14
		else
			hudPillButton.AnchorPoint = Vector2.new(1, 1)
			hudPillButton.Size = UDim2.fromOffset(162, 40)
			hudPillButton.Position = UDim2.new(1, -18, 1, -20)
			hudPillLabel.Position = UDim2.fromOffset(36, 0)
			hudPillLabel.Size = UDim2.new(1, -40, 1, -4)
			hudPillLabel.TextXAlignment = Enum.TextXAlignment.Left
			hudPillLabel.TextSize = 15
		end
		if isWheelOpen and wheelScale and wheelScale.Parent then
			wheelScale.Scale = computeWheelBaseScale()
		end
	end
	refreshEmotePillLayout()
	ResponsiveUI.OnViewportChanged(refreshEmotePillLayout)

	-- 2. Squid Game-Style Radial Emote Wheel Overlay
	wheelBackdrop = Instance.new("TextButton")
	wheelBackdrop.Name = "EmoteWheelBackdrop"
	wheelBackdrop.Size = UDim2.fromScale(1, 1)
	wheelBackdrop.BackgroundColor3 = UITheme.Colors.Backdrop
	wheelBackdrop.BackgroundTransparency = 1
	wheelBackdrop.BorderSizePixel = 0
	wheelBackdrop.AutoButtonColor = false
	wheelBackdrop.Text = ""
	wheelBackdrop.Visible = false
	wheelBackdrop.Parent = screenGui

	wheelBackdrop.Activated:Connect(function()
		self:CloseWheel()
	end)

	wheelContainer = Instance.new("Frame")
	wheelContainer.Name = "RadialWheel"
	wheelContainer.Size = UDim2.fromOffset(404, 404)
	wheelContainer.AnchorPoint = Vector2.new(0.5, 0.5)
	wheelContainer.Position = UDim2.fromScale(0.5, 0.5)
	wheelContainer.BackgroundColor3 = UITheme.Colors.PanelDark
	wheelContainer.BackgroundTransparency = 0.22
	wheelContainer.Parent = wheelBackdrop
	UIComponents.ApplyCorner(wheelContainer, 999)
	UIComponents.ApplyStroke(wheelContainer, UITheme.Colors.Gold, 3)

	wheelScale = Instance.new("UIScale")
	wheelScale.Scale = 1
	wheelScale.Parent = wheelContainer

	-- Decorative inner guide ring
	local innerRing = Instance.new("Frame")
	innerRing.Name = "InnerRing"
	innerRing.Size = UDim2.fromOffset(286, 286)
	innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRing.Position = UDim2.fromScale(0.5, 0.5)
	innerRing.BackgroundTransparency = 1
	innerRing.Parent = wheelContainer
	UIComponents.ApplyCorner(innerRing, 999)
	local ringStroke = UIComponents.ApplyStroke(innerRing, UITheme.Colors.TextMuted, 1.5)
	ringStroke.Transparency = 0.65

	-- Animated radial selection pointer orbiting the inner hub
	pointerPivot = Instance.new("Frame")
	pointerPivot.Name = "SelectionPointerPivot"
	pointerPivot.Size = UDim2.fromOffset(176, 176)
	pointerPivot.AnchorPoint = Vector2.new(0.5, 0.5)
	pointerPivot.Position = UDim2.fromScale(0.5, 0.5)
	pointerPivot.BackgroundTransparency = 1
	pointerPivot.Visible = false
	pointerPivot.ZIndex = 3
	pointerPivot.Parent = wheelContainer

	pointerDot = Instance.new("Frame")
	pointerDot.Name = "PointerDot"
	pointerDot.Size = UDim2.fromOffset(16, 16)
	pointerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	pointerDot.Position = UDim2.new(0.5, 0, 0, 2)
	pointerDot.BackgroundColor3 = UITheme.Colors.Gold
	pointerDot.BorderSizePixel = 0
	pointerDot.ZIndex = 4
	pointerDot.Parent = pointerPivot
	UIComponents.ApplyCorner(pointerDot, 999)
	UIComponents.ApplyStroke(pointerDot, Color3.fromRGB(255, 255, 255), 2)

	-- Center Hub (Preview / Stop Button)
	centerHub = Instance.new("TextButton")
	centerHub.Name = "CenterHub"
	centerHub.Size = UDim2.fromOffset(122, 122)
	centerHub.AnchorPoint = Vector2.new(0.5, 0.5)
	centerHub.Position = UDim2.fromScale(0.5, 0.5)
	centerHub.BackgroundColor3 = UITheme.Colors.PanelBg
	centerHub.AutoButtonColor = false
	centerHub.Text = ""
	centerHub.ZIndex = 4
	centerHub.Parent = wheelContainer
	UIComponents.ApplyCorner(centerHub, 999)
	centerHubStroke = UIComponents.ApplyStroke(centerHub, UITheme.Colors.Gold, 3)
	UIComponents.ApplyGloss(centerHub, Color3.fromRGB(255, 255, 255))

	centerHubScale = Instance.new("UIScale")
	centerHubScale.Scale = 1
	centerHubScale.Parent = centerHub

	centerIconLabel = Instance.new("TextLabel")
	centerIconLabel.Size = UDim2.new(1, -12, 0, 40)
	centerIconLabel.Position = UDim2.fromOffset(6, 16)
	centerIconLabel.BackgroundTransparency = 1
	centerIconLabel.Font = UITheme.Fonts.Display
	centerIconLabel.TextColor3 = UITheme.Colors.TextLight
	centerIconLabel.TextSize = 32
	centerIconLabel.Text = "😄"
	centerIconLabel.ZIndex = 5
	centerIconLabel.Parent = centerHub

	centerTitleLabel = Instance.new("TextLabel")
	centerTitleLabel.Size = UDim2.new(1, -14, 0, 22)
	centerTitleLabel.Position = UDim2.fromOffset(7, 58)
	centerTitleLabel.BackgroundTransparency = 1
	centerTitleLabel.Font = UITheme.Fonts.Display
	centerTitleLabel.TextColor3 = UITheme.Colors.GoldLight
	centerTitleLabel.TextSize = 15
	centerTitleLabel.TextScaled = true
	centerTitleLabel.Text = "EMOTES"
	centerTitleLabel.ZIndex = 5
	centerTitleLabel.Parent = centerHub
	UIComponents.ApplyTextStroke(centerTitleLabel, 1.6, UITheme.Colors.Outline)

	centerSubLabel = Instance.new("TextLabel")
	centerSubLabel.Size = UDim2.new(1, -14, 0, 18)
	centerSubLabel.Position = UDim2.fromOffset(7, 82)
	centerSubLabel.BackgroundTransparency = 1
	centerSubLabel.Font = UITheme.Fonts.Body
	centerSubLabel.TextColor3 = UITheme.Colors.TextMuted
	centerSubLabel.TextSize = 11
	centerSubLabel.Text = "FREE • [1-8]"
	centerSubLabel.ZIndex = 5
	centerSubLabel.Parent = centerHub

	centerHub.Activated:Connect(function()
		if activeVisuals[LocalPlayer.UserId] then
			Network.FireServer("StopEmote")
		end
		self:CloseWheel()
	end)

	-- 8 Radial Emote Slots positioned clockwise starting from 12 o'clock (-90°)
	for i, rawEmoteId in ipairs(EmoteConfig.Order) do
		local emoteId = rawEmoteId :: Types.EmoteId
		local emoteDef = (EmoteConfig.Emotes :: any)[emoteId] :: Types.EmoteDefinition
		local angleDeg = (i - 1) * (360 / SLOT_COUNT)
		local angleRad = -math.pi * 0.5 + math.rad(angleDeg)
		local offsetX = math.round(math.cos(angleRad) * WHEEL_RADIUS_PX)
		local offsetY = math.round(math.sin(angleRad) * WHEEL_RADIUS_PX)

		local slotBtn = Instance.new("TextButton")
		slotBtn.Name = "Slot_" .. emoteDef.Id
		slotBtn.Size = UDim2.fromOffset(88, 88)
		slotBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		slotBtn.Position = UDim2.new(0.5, offsetX, 0.5, offsetY)
		slotBtn.BackgroundColor3 = UITheme.Colors.PanelBg
		slotBtn.AutoButtonColor = false
		slotBtn.Text = ""
		slotBtn.ZIndex = 3
		slotBtn.Parent = wheelContainer
		UIComponents.ApplyCorner(slotBtn, 20)
		local slotStroke = UIComponents.ApplyStroke(slotBtn, UITheme.Colors.Outline, 2.5)
		UIComponents.ApplyGloss(slotBtn, Color3.fromRGB(255, 255, 255))

		local slotScale = Instance.new("UIScale")
		slotScale.Scale = 1
		slotScale.Parent = slotBtn

		UIComponents.CreateKeyCap(slotBtn, tostring(i), UDim2.fromOffset(6, 6), Vector2.new(0, 0))

		local iconLbl = Instance.new("TextLabel")
		iconLbl.Size = UDim2.fromOffset(48, 44)
		iconLbl.AnchorPoint = Vector2.new(0.5, 0.5)
		iconLbl.Position = UDim2.new(0.5, 0, 0, 36)
		iconLbl.BackgroundTransparency = 1
		iconLbl.Font = UITheme.Fonts.Display
		iconLbl.TextSize = 32
		iconLbl.Text = emoteDef.Icon
		iconLbl.ZIndex = 4
		iconLbl.Parent = slotBtn

		local iconScale = Instance.new("UIScale")
		iconScale.Scale = 1
		iconScale.Parent = iconLbl

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -10, 0, 20)
		nameLbl.Position = UDim2.new(0, 5, 1, -24)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = UITheme.Fonts.Display
		nameLbl.TextColor3 = UITheme.Colors.TextLight
		nameLbl.TextSize = 12
		nameLbl.TextScaled = true
		nameLbl.Text = emoteDef.DisplayName
		nameLbl.ZIndex = 4
		nameLbl.Parent = slotBtn
		UIComponents.ApplyTextStroke(nameLbl, 1.4, UITheme.Colors.Outline)

		local slotIndex = i
		slotBtn.MouseEnter:Connect(function()
			setHoveredSlot(slotIndex)
		end)
		slotBtn.Activated:Connect(function()
			self:TriggerEmoteByIndex(slotIndex)
		end)

		table.insert(wheelSlots, {
			Index = slotIndex,
			EmoteDef = emoteDef,
			AngleDeg = angleDeg,
			RestOffsetX = offsetX,
			RestOffsetY = offsetY,
			Button = slotBtn,
			Scale = slotScale,
			Stroke = slotStroke,
			IconLabel = iconLbl,
			IconScale = iconScale,
			NameLabel = nameLbl,
			IconWiggleTween = nil,
		})
	end
end

--------------------------------------------------------------------------------
-- Late-Joiner Attribute Sync & Lifecycle
--------------------------------------------------------------------------------

local function syncCharacterActiveEmote(player: Player, character: Model)
	local activeId = character:GetAttribute("ActiveEmoteId")
	local activeSeq = tonumber(character:GetAttribute("ActiveEmoteSeq")) or 0
	if type(activeId) == "string" and EmoteConfig.GetEmote(activeId) then
		EmoteController:StartVisualForUser(player.UserId, activeId :: Types.EmoteId, activeSeq)
	end
end

local function watchPlayerCharacters(player: Player)
	player.CharacterAdded:Connect(function(character: Model)
		task.defer(function()
			if character.Parent then
				syncCharacterActiveEmote(player, character)
			end
		end)
	end)
	player.CharacterRemoving:Connect(function()
		EmoteController:StopVisualForUser(player.UserId, true)
	end)
	if player.Character then
		syncCharacterActiveEmote(player, player.Character)
	end
end

function EmoteController:Init()
	self:BuildUI()

	Network.OnClientEvent("EmoteStateChanged", function(payload: Types.EmoteStatePayload)
		if type(payload) ~= "table" or type(payload.UserId) ~= "number" then
			return
		end
		if payload.EmoteId == nil then
			self:StopVisualForUser(payload.UserId, false)
		else
			self:StartVisualForUser(payload.UserId, payload.EmoteId, payload.Sequence or 0)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		self:StopVisualForUser(player.UserId, true)
	end)

	-- Hybrid [Q] Input: tap to toggle, or hold >= 0.22s & release over a slice
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.Q then
			if gameProcessed then
				return
			end
			if CutsceneController:IsPlaying() or InteractionController:IsBusy() then
				return
			end

			isQHeld = true
			qHoldStartClock = os.clock()
			pulseHudPillKeyPress()

			if isWheelOpen then
				self:CloseWheel()
			else
				self:OpenWheel()
			end
			return
		end

		if not isWheelOpen then
			return
		end

		if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace then
			self:CloseWheel()
			return
		end

		if not gameProcessed then
			local slotIdx = NUMBER_KEY_TO_INDEX[input.KeyCode]
			if slotIdx then
				self:TriggerEmoteByIndex(slotIdx)
			end
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode ~= Enum.KeyCode.Q then
			return
		end

		local heldDuration = os.clock() - qHoldStartClock
		isQHeld = false

		if isWheelOpen and heldDuration >= HOLD_THRESHOLD_SECONDS then
			local chosen = hoveredSlotIndex
			if chosen then
				self:TriggerEmoteByIndex(chosen)
			else
				self:CloseWheel()
			end
		elseif isWheelOpen then
			updateCenterHubPreview(hoveredSlotIndex)
		end
	end)
end

function EmoteController:Start()
	Players.PlayerAdded:Connect(watchPlayerCharacters)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(watchPlayerCharacters, player)
	end
end

return EmoteController
