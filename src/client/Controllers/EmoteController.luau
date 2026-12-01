--!strict
--[[
	EmoteController.luau
	Manages the free emotions system on the client:
	- Squid Game-style circular radial emote wheel bound to [Q]
	  * Tap [Q] to toggle wheel open/closed (click a slice or press 1-8)
	  * Hold [Q] (>= 0.22s), aim cursor at a slice, release [Q] to trigger
	  * Clickable bottom-right [Q] Emotes HUD pill for discoverability & mobile
	- Procedural R15 & R6 Motor6D.Transform character animations (with optional AnimationId override)
	- Overhead comic emotion BillboardGui (cleanly above SquadNameplate) + festive ParticleEmitter
	- Auto-cancels looping emotes when the local player walks or jumps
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
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local CutsceneController = require(script.Parent:WaitForChild("CutsceneController"))
local InteractionController = require(script.Parent:WaitForChild("InteractionController"))

local EmoteController = {}

local HOLD_THRESHOLD_SECONDS = 0.22
local WHEEL_RADIUS_PX = 142
local CENTER_DEADZONE_PX = 50
local SLOT_COUNT = #EmoteConfig.Order

type WheelSlotUI = {
	Index: number,
	EmoteDef: Types.EmoteDefinition,
	Button: TextButton,
	Scale: UIScale,
	Stroke: UIStroke,
	IconLabel: TextLabel,
	NameLabel: TextLabel,
}

type CharacterJoints = {
	IsR15: boolean,
	Root: Motor6D?,
	Waist: Motor6D?,
	Neck: Motor6D?,
	RightShoulder: Motor6D?,
	LeftShoulder: Motor6D?,
	RightElbow: Motor6D?,
	LeftElbow: Motor6D?,
	RightHip: Motor6D?,
	LeftHip: Motor6D?,
	RightKnee: Motor6D?,
	LeftKnee: Motor6D?,
}

type ActiveEmoteVisual = {
	UserId: number,
	EmoteDef: Types.EmoteDefinition,
	Sequence: number,
	Character: Model,
	Humanoid: Humanoid,
	Joints: CharacterJoints,
	StartedAt: number,
	AnimTrack: AnimationTrack?,
	Billboard: BillboardGui?,
	Particles: ParticleEmitter?,
}

local screenGui: ScreenGui
local wheelBackdrop: TextButton
local wheelContainer: Frame
local wheelScale: UIScale
local centerHub: TextButton
local centerHubStroke: UIStroke
local centerIconLabel: TextLabel
local centerTitleLabel: TextLabel
local centerSubLabel: TextLabel
local hudPillButton: TextButton
local hudPillStroke: UIStroke
local hudPillLabel: TextLabel

local wheelSlots: { WheelSlotUI } = {}
local isWheelOpen = false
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
-- Character Joint Discovery & Procedural R15 / R6 Pose Evaluation
--------------------------------------------------------------------------------

local function findMotor(character: Model, partName: string, motorName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	if not part then
		return nil
	end
	local motor = part:FindFirstChild(motorName)
	if motor and motor:IsA("Motor6D") then
		return motor
	end
	return nil
end

local function collectJoints(character: Model, humanoid: Humanoid): CharacterJoints
	local isR15 = humanoid.RigType == Enum.HumanoidRigType.R15
	if isR15 then
		return {
			IsR15 = true,
			Root = findMotor(character, "LowerTorso", "Root"),
			Waist = findMotor(character, "UpperTorso", "Waist"),
			Neck = findMotor(character, "Head", "Neck"),
			RightShoulder = findMotor(character, "RightUpperArm", "RightShoulder"),
			LeftShoulder = findMotor(character, "LeftUpperArm", "LeftShoulder"),
			RightElbow = findMotor(character, "RightLowerArm", "RightElbow"),
			LeftElbow = findMotor(character, "LeftLowerArm", "LeftElbow"),
			RightHip = findMotor(character, "RightUpperLeg", "RightHip"),
			LeftHip = findMotor(character, "LeftUpperLeg", "LeftHip"),
			RightKnee = findMotor(character, "RightLowerLeg", "RightKnee"),
			LeftKnee = findMotor(character, "LeftLowerLeg", "LeftKnee"),
		}
	else
		return {
			IsR15 = false,
			Root = findMotor(character, "HumanoidRootPart", "RootJoint"),
			Waist = nil,
			Neck = findMotor(character, "Torso", "Neck"),
			RightShoulder = findMotor(character, "Torso", "Right Shoulder"),
			LeftShoulder = findMotor(character, "Torso", "Left Shoulder"),
			RightElbow = nil,
			LeftElbow = nil,
			RightHip = findMotor(character, "Torso", "Right Hip"),
			LeftHip = findMotor(character, "Torso", "Left Hip"),
			RightKnee = nil,
			LeftKnee = nil,
		}
	end
end

local function setMotor(motor: Motor6D?, cf: CFrame)
	if motor and motor.Parent then
		motor.Transform = cf
	end
end

local function resetJoints(joints: CharacterJoints)
	setMotor(joints.Root, CFrame.identity)
	setMotor(joints.Waist, CFrame.identity)
	setMotor(joints.Neck, CFrame.identity)
	setMotor(joints.RightShoulder, CFrame.identity)
	setMotor(joints.LeftShoulder, CFrame.identity)
	setMotor(joints.RightElbow, CFrame.identity)
	setMotor(joints.LeftElbow, CFrame.identity)
	setMotor(joints.RightHip, CFrame.identity)
	setMotor(joints.LeftHip, CFrame.identity)
	setMotor(joints.RightKnee, CFrame.identity)
	setMotor(joints.LeftKnee, CFrame.identity)
end

local function applyProceduralPose(visual: ActiveEmoteVisual, elapsed: number)
	local j = visual.Joints
	local id = visual.EmoteDef.Id
	local s = math.sin
	local c = math.cos
	local r = math.rad

	if id == "Wave" then
		local waveSwing = s(elapsed * 9.5) * r(26)
		if j.IsR15 then
			setMotor(j.RightShoulder, CFrame.Angles(r(150), 0, r(18) + waveSwing))
			setMotor(j.RightElbow, CFrame.Angles(r(28), 0, 0))
			setMotor(j.Neck, CFrame.Angles(r(4), 0, r(-10) + waveSwing * 0.25))
		else
			setMotor(j.RightShoulder, CFrame.Angles(0, 0, r(148) + waveSwing))
			setMotor(j.Neck, CFrame.Angles(0, 0, r(-10) + waveSwing * 0.2))
		end
	elseif id == "SantaDance" then
		local beat = elapsed * 7.2
		local sway = s(beat)
		local bounce = math.abs(s(beat)) * 0.32
		if j.IsR15 then
			setMotor(j.Root, CFrame.new(0, bounce, 0) * CFrame.Angles(0, sway * r(18), sway * r(6)))
			setMotor(j.Waist, CFrame.Angles(r(6), -sway * r(20), sway * r(10)))
			setMotor(j.Neck, CFrame.Angles(s(beat * 2) * r(8), sway * r(12), -sway * r(8)))
			setMotor(j.RightShoulder, CFrame.Angles(r(85) + sway * r(55), 0, r(24)))
			setMotor(j.LeftShoulder, CFrame.Angles(r(85) - sway * r(55), 0, r(-24)))
			setMotor(j.RightElbow, CFrame.Angles(r(52), 0, 0))
			setMotor(j.LeftElbow, CFrame.Angles(r(52), 0, 0))
			setMotor(j.RightHip, CFrame.Angles(sway * r(22), 0, r(5)))
			setMotor(j.LeftHip, CFrame.Angles(-sway * r(22), 0, r(-5)))
			setMotor(j.RightKnee, CFrame.Angles(-math.max(0, sway) * r(28), 0, 0))
			setMotor(j.LeftKnee, CFrame.Angles(-math.max(0, -sway) * r(28), 0, 0))
		else
			setMotor(j.Root, CFrame.new(0, bounce, 0) * CFrame.Angles(0, 0, sway * r(18)))
			setMotor(j.RightShoulder, CFrame.Angles(0, 0, r(85) + sway * r(50)))
			setMotor(j.LeftShoulder, CFrame.Angles(0, 0, r(-85) + sway * r(50)))
			setMotor(j.RightHip, CFrame.Angles(0, 0, sway * r(22)))
			setMotor(j.LeftHip, CFrame.Angles(0, 0, sway * r(22)))
		end
	elseif id == "Laugh" then
		local shake = s(elapsed * 16)
		local lean = r(-14) + shake * r(6)
		if j.IsR15 then
			setMotor(j.Waist, CFrame.Angles(lean, 0, shake * r(4)))
			setMotor(j.Neck, CFrame.Angles(r(-18) + shake * r(8), 0, 0))
			setMotor(j.RightShoulder, CFrame.Angles(r(42), 0, r(-18)))
			setMotor(j.LeftShoulder, CFrame.Angles(r(42), 0, r(18)))
			setMotor(j.RightElbow, CFrame.Angles(r(75), 0, 0))
			setMotor(j.LeftElbow, CFrame.Angles(r(75), 0, 0))
		else
			setMotor(j.Root, CFrame.Angles(lean, 0, 0))
			setMotor(j.RightShoulder, CFrame.Angles(0, r(25), r(45) + shake * r(8)))
			setMotor(j.LeftShoulder, CFrame.Angles(0, r(-25), r(-45) - shake * r(8)))
		end
	elseif id == "Cry" then
		local sob = s(elapsed * 10)
		if j.IsR15 then
			setMotor(j.Waist, CFrame.Angles(r(16) + sob * r(4), 0, 0))
			setMotor(j.Neck, CFrame.Angles(r(26), sob * r(6), 0))
			setMotor(j.RightShoulder, CFrame.Angles(r(112) + sob * r(6), r(-18), r(-16)))
			setMotor(j.LeftShoulder, CFrame.Angles(r(112) - sob * r(6), r(18), r(16)))
			setMotor(j.RightElbow, CFrame.Angles(r(95), 0, 0))
			setMotor(j.LeftElbow, CFrame.Angles(r(95), 0, 0))
		else
			setMotor(j.Root, CFrame.Angles(r(14) + sob * r(4), 0, 0))
			setMotor(j.RightShoulder, CFrame.Angles(r(25), r(20), r(110) + sob * r(6)))
			setMotor(j.LeftShoulder, CFrame.Angles(r(25), r(-20), r(-110) - sob * r(6)))
		end
	elseif id == "Clap" then
		local clap = math.abs(s(elapsed * 8.5))
		local inward = r(26) * (1 - clap)
		if j.IsR15 then
			setMotor(j.RightShoulder, CFrame.Angles(r(68), r(-14) - inward, r(-12) - inward * 0.6))
			setMotor(j.LeftShoulder, CFrame.Angles(r(68), r(14) + inward, r(12) + inward * 0.6))
			setMotor(j.RightElbow, CFrame.Angles(r(62), 0, 0))
			setMotor(j.LeftElbow, CFrame.Angles(r(62), 0, 0))
			setMotor(j.Neck, CFrame.Angles(r(5) - clap * r(6), 0, 0))
		else
			setMotor(j.RightShoulder, CFrame.Angles(0, r(28) + inward, r(70)))
			setMotor(j.LeftShoulder, CFrame.Angles(0, r(-28) - inward, r(-70)))
		end
	elseif id == "Flex" then
		local pulse = s(elapsed * 6.5) * r(8)
		if j.IsR15 then
			setMotor(j.Waist, CFrame.Angles(r(-10), 0, 0))
			setMotor(j.Neck, CFrame.Angles(r(-6), 0, 0))
			setMotor(j.RightShoulder, CFrame.Angles(r(14), 0, r(88) + pulse))
			setMotor(j.LeftShoulder, CFrame.Angles(r(14), 0, r(-88) - pulse))
			setMotor(j.RightElbow, CFrame.Angles(r(105) + pulse, 0, 0))
			setMotor(j.LeftElbow, CFrame.Angles(r(105) + pulse, 0, 0))
		else
			setMotor(j.Root, CFrame.Angles(r(-8), 0, 0))
			setMotor(j.RightShoulder, CFrame.Angles(0, 0, r(115) + pulse))
			setMotor(j.LeftShoulder, CFrame.Angles(0, 0, r(-115) - pulse))
		end
	elseif id == "Salute" then
		if j.IsR15 then
			setMotor(j.Waist, CFrame.Angles(r(-4), 0, 0))
			setMotor(j.Neck, CFrame.Angles(r(-4), 0, 0))
			setMotor(j.RightShoulder, CFrame.Angles(r(122), r(-20), r(24)))
			setMotor(j.RightElbow, CFrame.Angles(r(108), 0, 0))
			setMotor(j.LeftShoulder, CFrame.Angles(0, 0, r(-6)))
		else
			setMotor(j.RightShoulder, CFrame.Angles(0, r(25), r(132)))
			setMotor(j.LeftShoulder, CFrame.Angles(0, 0, r(-5)))
		end
	elseif id == "SnowSpin" then
		local spinAngle = (elapsed * 6.5) % (math.pi * 2)
		local hover = (1 + c(elapsed * 8)) * 0.16
		if j.IsR15 then
			setMotor(j.Root, CFrame.new(0, hover, 0) * CFrame.Angles(0, spinAngle, 0))
			setMotor(j.RightShoulder, CFrame.Angles(0, 0, r(82)))
			setMotor(j.LeftShoulder, CFrame.Angles(0, 0, r(-82)))
			setMotor(j.RightElbow, CFrame.Angles(r(14), 0, 0))
			setMotor(j.LeftElbow, CFrame.Angles(r(14), 0, 0))
			setMotor(j.Neck, CFrame.Angles(r(-10), 0, 0))
		else
			setMotor(j.Root, CFrame.new(0, hover, 0) * CFrame.Angles(0, 0, spinAngle))
			setMotor(j.RightShoulder, CFrame.Angles(0, 0, r(85)))
			setMotor(j.LeftShoulder, CFrame.Angles(0, 0, r(-85)))
		end
	end
end

--------------------------------------------------------------------------------
-- Overhead Emotion Bubble & Festive Particles
--------------------------------------------------------------------------------

local function createEmotionBillboard(head: BasePart, emoteDef: Types.EmoteDefinition): BillboardGui
	local existing = head:FindFirstChild("SantaEmoteBubble")
	if existing then
		existing:Destroy()
	end

	local bGui = Instance.new("BillboardGui")
	bGui.Name = "SantaEmoteBubble"
	bGui.Adornee = head
	bGui.Size = UDim2.fromOffset(210, 56)
	bGui.StudsOffset = Vector3.new(0, 4.6, 0)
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

	return bGui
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
	emitter.LightEmission = 0.75
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.42),
		NumberSequenceKeypoint.new(0.65, 0.24),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.65, 1.15)
	emitter.Speed = NumberRange.new(2.5, 5.5)
	emitter.SpreadAngle = Vector2.new(140, 140)
	emitter.Rate = if emoteDef.IsLooping then 14 else 22
	emitter.Parent = hrp
	emitter:Emit(14)

	return emitter
end

--------------------------------------------------------------------------------
-- Active Emote Lifecycle Management
--------------------------------------------------------------------------------

local function refreshHudPillState()
	if not hudPillStroke or not hudPillLabel then
		return
	end
	local localActive = activeVisuals[LocalPlayer.UserId]
	if localActive then
		hudPillStroke.Color = localActive.EmoteDef.AccentColor
		hudPillLabel.Text = string.format("%s %s", localActive.EmoteDef.Icon, localActive.EmoteDef.DisplayName)
		hudPillLabel.TextColor3 = localActive.EmoteDef.AccentColor
	else
		hudPillStroke.Color = UITheme.Colors.Gold
		hudPillLabel.Text = "😄 Emotes"
		hudPillLabel.TextColor3 = UITheme.Colors.GoldLight
	end
end

local function ensureSteppedLoop()
	if steppedConn then
		return
	end
	steppedConn = RunService.Stepped:Connect(function()
		local now = os.clock()
		local anyActive = false

		for userId, visual in pairs(activeVisuals) do
			if not visual.Character.Parent or not visual.Humanoid.Parent or visual.Humanoid.Health <= 0 then
				EmoteController:StopVisualForUser(userId)
			else
				anyActive = true

				-- Auto-cancel local player's emote on movement/jump when configured
				if userId == LocalPlayer.UserId and visual.EmoteDef.CancelOnMove then
					local moving = visual.Humanoid.MoveDirection.Magnitude > 0.1 or visual.Humanoid.Jump
					if moving and (now - visual.StartedAt) > 0.2 and (now - lastLocalStopRequestClock) > 0.25 then
						lastLocalStopRequestClock = now
						Network.FireServer("StopEmote")
					end
				end

				-- Apply procedural Motor6D pose if no AnimationTrack is active
				if not visual.AnimTrack then
					applyProceduralPose(visual, now - visual.StartedAt)
				end
			end
		end

		if not anyActive and steppedConn then
			steppedConn:Disconnect()
			steppedConn = nil
		end
	end)
end

function EmoteController:StopVisualForUser(userId: number)
	local visual = activeVisuals[userId]
	if not visual then
		return
	end
	activeVisuals[userId] = nil

	if visual.AnimTrack then
		pcall(function()
			visual.AnimTrack:Stop(0.18)
			visual.AnimTrack:Destroy()
		end)
	end

	resetJoints(visual.Joints)

	if visual.Billboard and visual.Billboard.Parent then
		visual.Billboard:Destroy()
	end
	if visual.Particles and visual.Particles.Parent then
		visual.Particles.Enabled = false
		local emitter = visual.Particles
		task.delay(1.2, function()
			if emitter and emitter.Parent then
				emitter:Destroy()
			end
		end)
	end

	if userId == LocalPlayer.UserId then
		refreshHudPillState()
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
	self:StopVisualForUser(userId)

	-- Optional custom AnimationId support with seamless procedural fallback
	local animTrack: AnimationTrack? = nil
	if emoteDef.AnimationId and emoteDef.AnimationId ~= "" then
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			local ok, track = pcall(function()
				local anim = Instance.new("Animation")
				anim.AnimationId = emoteDef.AnimationId :: string
				local loaded = animator:LoadAnimation(anim)
				loaded.Priority = Enum.AnimationPriority.Action
				loaded.Looped = emoteDef.IsLooping
				loaded:Play(0.15)
				anim:Destroy()
				return loaded
			end)
			if ok and track then
				animTrack = track
			end
		end
	end

	local visual: ActiveEmoteVisual = {
		UserId = userId,
		EmoteDef = emoteDef,
		Sequence = sequence,
		Character = character,
		Humanoid = humanoid,
		Joints = collectJoints(character, humanoid),
		StartedAt = os.clock(),
		AnimTrack = animTrack,
		Billboard = if head then createEmotionBillboard(head, emoteDef) else nil,
		Particles = createEmotionParticles(hrp, emoteDef),
	}

	activeVisuals[userId] = visual
	ensureSteppedLoop()

	if userId == LocalPlayer.UserId then
		refreshHudPillState()
	end
end

--------------------------------------------------------------------------------
-- Radial Wheel UI & Interaction (Squid Game-Style on Q)
--------------------------------------------------------------------------------

local function updateCenterHubPreview(slotIndex: number?)
	if not centerIconLabel or not centerTitleLabel or not centerSubLabel then
		return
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
	if localActive then
		centerIconLabel.Text = "✕"
		centerTitleLabel.Text = "STOP"
		centerTitleLabel.TextColor3 = UITheme.Colors.NaughtyRed
		centerSubLabel.Text = "Click to cancel"
		centerHubStroke.Color = UITheme.Colors.NaughtyRed
	else
		centerIconLabel.Text = "😄"
		centerTitleLabel.Text = "EMOTES"
		centerTitleLabel.TextColor3 = UITheme.Colors.GoldLight
		centerSubLabel.Text = "FREE • [1-8]"
		centerHubStroke.Color = UITheme.Colors.Gold
	end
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
	end

	hoveredSlotIndex = newIndex

	if newIndex and wheelSlots[newIndex] then
		local curr = wheelSlots[newIndex]
		TweenService:Create(curr.Scale, UITheme.Tweens.Quick, { Scale = 1.14 }):Play()
		curr.Button.BackgroundColor3 = UITheme.Colors.PanelBgLight
		curr.Stroke.Color = curr.EmoteDef.AccentColor
		curr.Stroke.Thickness = 3.5
	end

	updateCenterHubPreview(newIndex)
end

local function updateRadialHoverFromPointer()
	if not isWheelOpen or not wheelContainer then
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
	hoveredSlotIndex = nil
	wheelBackdrop.Visible = true
	wheelScale.Scale = 0.78
	TweenService:Create(wheelScale, UITheme.Tweens.PopIn, { Scale = 1 }):Play()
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
	setHoveredSlot(nil)

	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end

	TweenService:Create(wheelScale, UITheme.Tweens.PopOut, { Scale = 0.84 }):Play()
	task.delay(0.14, function()
		if not isWheelOpen and wheelBackdrop and wheelBackdrop.Parent then
			wheelBackdrop.Visible = false
		end
	end)
end

function EmoteController:TriggerEmoteByIndex(index: number)
	local slot = wheelSlots[index]
	if not slot then
		return
	end
	self:CloseWheel()
	Network.FireServer("PlayEmote", slot.EmoteDef.Id)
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
	hudPillButton.Size = UDim2.fromOffset(156, 38)
	hudPillButton.AnchorPoint = Vector2.new(1, 1)
	hudPillButton.Position = UDim2.new(1, -18, 1, -20)
	hudPillButton.BackgroundColor3 = UITheme.Colors.PanelBg
	hudPillButton.AutoButtonColor = false
	hudPillButton.Text = ""
	hudPillButton.Parent = screenGui
	UIComponents.ApplyCorner(hudPillButton, 12)
	hudPillStroke = UIComponents.ApplyStroke(hudPillButton, UITheme.Colors.Gold, 2.5)
	UIComponents.ApplyGloss(hudPillButton, Color3.fromRGB(255, 255, 255))
	UIComponents.CreateKeyCap(hudPillButton, "Q")

	hudPillLabel = Instance.new("TextLabel")
	hudPillLabel.Size = UDim2.new(1, -38, 1, 0)
	hudPillLabel.Position = UDim2.fromOffset(34, 0)
	hudPillLabel.BackgroundTransparency = 1
	hudPillLabel.Font = UITheme.Fonts.Display
	hudPillLabel.TextColor3 = UITheme.Colors.GoldLight
	hudPillLabel.TextSize = 15
	hudPillLabel.TextXAlignment = Enum.TextXAlignment.Left
	hudPillLabel.Text = "😄 Emotes"
	hudPillLabel.Parent = hudPillButton
	UIComponents.ApplyTextStroke(hudPillLabel, 1.5, UITheme.Colors.Outline)

	hudPillButton.Activated:Connect(function()
		if isWheelOpen then
			self:CloseWheel()
		else
			self:OpenWheel()
		end
	end)

	-- 2. Squid Game-Style Radial Emote Wheel Overlay
	wheelBackdrop = Instance.new("TextButton")
	wheelBackdrop.Name = "EmoteWheelBackdrop"
	wheelBackdrop.Size = UDim2.fromScale(1, 1)
	wheelBackdrop.BackgroundColor3 = UITheme.Colors.Backdrop
	wheelBackdrop.BackgroundTransparency = 0.62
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

	centerIconLabel = Instance.new("TextLabel")
	centerIconLabel.Size = UDim2.new(1, -12, 0, 40)
	centerIconLabel.Position = UDim2.fromOffset(6, 16)
	centerIconLabel.BackgroundTransparency = 1
	centerIconLabel.Font = UITheme.Fonts.Display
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
	for i, emoteId in ipairs(EmoteConfig.Order) do
		local emoteDef = EmoteConfig.Emotes[emoteId]
		local angleRad = -math.pi * 0.5 + ((i - 1) * ((math.pi * 2) / SLOT_COUNT))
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
		iconLbl.Size = UDim2.new(1, -8, 0, 42)
		iconLbl.Position = UDim2.fromOffset(4, 14)
		iconLbl.BackgroundTransparency = 1
		iconLbl.Font = UITheme.Fonts.Display
		iconLbl.TextSize = 32
		iconLbl.Text = emoteDef.Icon
		iconLbl.ZIndex = 4
		iconLbl.Parent = slotBtn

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
			Button = slotBtn,
			Scale = slotScale,
			Stroke = slotStroke,
			IconLabel = iconLbl,
			NameLabel = nameLbl,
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
		EmoteController:StopVisualForUser(player.UserId)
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
			self:StopVisualForUser(payload.UserId)
		else
			self:StartVisualForUser(payload.UserId, payload.EmoteId, payload.Sequence or 0)
		end
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		self:StopVisualForUser(player.UserId)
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
