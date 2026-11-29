--!strict
--[[
	CutsceneController.luau
	Plays cinematic Level Start (flying Santa sleigh & reindeer arrival) and
	Level End (branching OrderVictory / ChaosEnding / BustedFailed) cutscenes.
	Manages Scriptable camera, movement lock, letterbox UI, Skip input, and cleanup.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local CutsceneRigBuilder = require(Shared:WaitForChild("Util"):WaitForChild("CutsceneRigBuilder"))

local CutsceneController = {}

type ActiveCutsceneState = {
	Payload: Types.CutscenePayload,
	Rig: CutsceneRigBuilder.FlyingSleighRig,
	StartTime: number,
	HasSpawnedLandingBurst: boolean,
	LastDebrisTime: number,
	SkippedLocally: boolean,
}

local screenGui: ScreenGui
local topLetterbox: Frame
local bottomLetterbox: Frame
local bannerFrame: Frame
local bannerStroke: UIStroke
local bannerTitle: TextLabel
local bannerSubtitle: TextLabel
local skipButton: TextButton
local alarmVignette: Frame

local activeCutscene: ActiveCutsceneState? = nil
local renderConn: RBXScriptConnection? = nil
local inputConn: RBXScriptConnection? = nil
local savedWalkSpeed: number? = nil
local savedJumpPower: number? = nil
local savedAutoRotate: boolean? = nil
local localColorCorrection: ColorCorrectionEffect? = nil

local onCutsceneStartCallback: ((cutsceneType: Types.CutsceneType) -> ())? = nil
local onOutroFinishedCallback: ((matchId: string) -> ())? = nil

function CutsceneController:SetOnCutsceneStartCallback(callback: (cutsceneType: Types.CutsceneType) -> ())
	onCutsceneStartCallback = callback
end

function CutsceneController:SetOnOutroFinishedCallback(callback: (matchId: string) -> ())
	onOutroFinishedCallback = callback
end

function CutsceneController:IsPlaying(): boolean
	return activeCutscene ~= nil
end

function CutsceneController:IsPlayingOutro(): boolean
	return activeCutscene ~= nil and activeCutscene.Payload.CutsceneType == "Outro"
end

local function evalCubicBezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local u = 1 - t
	return (u * u * u) * p0 + (3 * u * u * t) * p1 + (3 * u * t * t) * p2 + (t * t * t) * p3
end

local function evalCubicBezierTangent(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local u = 1 - t
	return (3 * u * u) * (p1 - p0) + (6 * u * t) * (p2 - p1) + (3 * t * t) * (p3 - p2)
end

local function smoothstep(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

local function lockLocalCharacter()
	local character = LocalPlayer.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if savedWalkSpeed == nil then
			savedWalkSpeed = humanoid.WalkSpeed
		end
		if savedJumpPower == nil then
			savedJumpPower = humanoid.JumpPower
		end
		if savedAutoRotate == nil then
			savedAutoRotate = humanoid.AutoRotate
		end
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.AutoRotate = false
	end
end

local function unlockLocalCharacter()
	local character = LocalPlayer.Character
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = savedWalkSpeed or 16
			humanoid.JumpPower = savedJumpPower or 50
			humanoid.AutoRotate = if savedAutoRotate ~= nil then savedAutoRotate else true
		end
	end
	savedWalkSpeed = nil
	savedJumpPower = nil
	savedAutoRotate = nil
end

local function cleanupColorCorrection()
	if localColorCorrection and localColorCorrection.Parent then
		localColorCorrection:Destroy()
	end
	localColorCorrection = nil
end

local function showOverlayUI(title: string, subtitle: string, accentColor: Color3, showAlarm: boolean)
	if not screenGui then
		return
	end
	screenGui.Enabled = true
	bannerTitle.Text = title
	bannerSubtitle.Text = subtitle
	bannerTitle.TextColor3 = accentColor
	bannerStroke.Color = accentColor
	skipButton.Text = "SKIP [SPACE] ⏭️"
	skipButton.BackgroundColor3 = Color3.fromRGB(32, 42, 66)
	alarmVignette.Visible = showAlarm
	alarmVignette.BackgroundTransparency = 0.85

	topLetterbox.Position = UDim2.new(0, 0, 0, -90)
	bottomLetterbox.Position = UDim2.new(0, 0, 1, 0)
	bannerFrame.Position = UDim2.new(0.5, 0, 1, 40)

	TweenService:Create(
		topLetterbox,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0, 0, 0, 0) }
	):Play()
	TweenService:Create(
		bottomLetterbox,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0, 0, 1, -86) }
	):Play()
	TweenService:Create(
		bannerFrame,
		TweenInfo.new(0.55, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Position = UDim2.new(0.5, 0, 1, -168) }
	):Play()
end

local function hideOverlayUI()
	if not screenGui then
		return
	end
	screenGui.Enabled = false
	alarmVignette.Visible = false
end

function CutsceneController:StopCutscene(notifyOutroFinished: boolean?)
	local previous = activeCutscene
	activeCutscene = nil

	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end

	if previous and previous.Rig and previous.Rig.Model and previous.Rig.Model.Parent then
		previous.Rig.Model:Destroy()
	end

	cleanupColorCorrection()
	hideOverlayUI()
	unlockLocalCharacter()

	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
	end

	if
		notifyOutroFinished
		and previous
		and previous.Payload.CutsceneType == "Outro"
		and onOutroFinishedCallback
	then
		onOutroFinishedCallback(previous.Payload.MatchId)
	end
end

local function handleSkipRequest()
	local current = activeCutscene
	if not current then
		return
	end

	if current.Payload.CutsceneType == "Intro" then
		if not current.SkippedLocally then
			current.SkippedLocally = true
			skipButton.Text = "⏳ WAITING FOR SQUAD..."
			skipButton.BackgroundColor3 = Color3.fromRGB(58, 72, 98)
			Network.FireServer("CutsceneSkip", current.Payload.MatchId)
		end
	else
		-- Outro skip jumps straight to the End-of-Round Tally Modal
		CutsceneController:StopCutscene(true)
	end
end

local function buildBannerCopy(payload: Types.CutscenePayload): (string, string, Color3, boolean)
	if payload.CutsceneType == "Intro" then
		return "🛷 SANTA SQUAD INCOMING! 🦌",
			string.format("%s  •  %s Difficulty  •  Deliver Gifts & Justice!", payload.LevelName, payload.Difficulty),
			Color3.fromRGB(255, 225, 110),
			false
	end

	local outcome = payload.Outcome or "OrderVictory"
	if outcome == "OrderVictory" then
		return "🎄 CHRISTMAS SAVED! NICE LIST HONORED! 🎄",
			string.format(
				"Gifts to the Good & Justice to the Naughty! (%d/%d Accurate • Grade %s)",
				payload.CorrectCount or 0,
				payload.TotalNPCs or 0,
				tostring(payload.Grade or "A")
			),
			Color3.fromRGB(115, 255, 155),
			false
	elseif outcome == "ChaosEnding" then
		return "🔥 HOLIDAY ANARCHY! SANTA'S ON THE NAUGHTY LIST! 🔥",
			string.format(
				"Wrong Gifts & Wrong Punishments! (%d Chaotic Acts • Grade %s)",
				payload.WrongCount or 0,
				tostring(payload.Grade or "CHAOS")
			),
			Color3.fromRGB(255, 130, 70),
			false
	else
		return "🚨 COVER BLOWN! EMERGENCY SLEIGH EVAC! 🚨",
			payload.FailureReason or "The neighborhood woke up — retreat to the North Pole!",
			Color3.fromRGB(255, 85, 90),
			true
	end
end

function CutsceneController:PlayCutscene(payload: Types.CutscenePayload)
	-- Clean up any previous cutscene cleanly without firing stale outro callbacks
	if activeCutscene then
		self:StopCutscene(false)
	end

	if onCutsceneStartCallback then
		onCutsceneStartCallback(payload.CutsceneType)
	end

	local camera = Workspace.CurrentCamera
	if not camera then
		if payload.CutsceneType == "Outro" and onOutroFinishedCallback then
			onOutroFinishedCallback(payload.MatchId)
		end
		return
	end

	lockLocalCharacter()

	local baseOrigin = payload.BaseOrigin
	local spawnPos = payload.SpawnCFrame.Position
	local minZ = payload.MinZ
	local maxZ = payload.MaxZ
	local midZ = (minZ + maxZ) * 0.5
	local duration = math.max(1.5, payload.DurationSeconds)

	-- Define Bezier flight paths based on CutsceneType & Outcome
	local p0: Vector3
	local p1: Vector3
	local p2: Vector3
	local p3: Vector3

	local isIntro = (payload.CutsceneType == "Intro")
	local outcome: Types.CutsceneOutcome = payload.Outcome or "OrderVictory"
	local chaosFactor = 0
	local gallopSpeed = 10.5

	if isIntro then
		-- Swoop down from the high northern aurora sky along Main Street and touch down at Spawn
		p0 = Vector3.new(baseOrigin.X - 38, baseOrigin.Y + 84, minZ - 45)
		p1 = Vector3.new(baseOrigin.X + 20, baseOrigin.Y + 42, midZ - 10)
		p2 = Vector3.new(baseOrigin.X - 8, baseOrigin.Y + 14, spawnPos.Z - 38)
		p3 = Vector3.new(spawnPos.X, baseOrigin.Y + 3.4, spawnPos.Z + 8)
		gallopSpeed = 11.5
	elseif outcome == "OrderVictory" then
		-- Heroic smooth ascent from the street up into the starry northern aurora sky
		p0 = Vector3.new(spawnPos.X, baseOrigin.Y + 3.6, spawnPos.Z + 10)
		p1 = Vector3.new(baseOrigin.X + 10, baseOrigin.Y + 20, spawnPos.Z - 35)
		p2 = Vector3.new(baseOrigin.X - 12, baseOrigin.Y + 52, midZ - 25)
		p3 = Vector3.new(baseOrigin.X, baseOrigin.Y + 96, minZ - 70)
		gallopSpeed = 11.0
	elseif outcome == "ChaosEnding" then
		-- Comedic erratic zig-zag takeoff struggling to stay airborne
		p0 = Vector3.new(spawnPos.X, baseOrigin.Y + 3.6, spawnPos.Z + 10)
		p1 = Vector3.new(baseOrigin.X - 28, baseOrigin.Y + 16, spawnPos.Z - 28)
		p2 = Vector3.new(baseOrigin.X + 32, baseOrigin.Y + 26, midZ - 15)
		p3 = Vector3.new(baseOrigin.X - 18, baseOrigin.Y + 62, minZ - 60)
		chaosFactor = 1.0
		gallopSpeed = 16.5
	else
		-- BustedFailed: urgent low-altitude emergency getaway banking away from the street
		p0 = Vector3.new(spawnPos.X, baseOrigin.Y + 3.8, spawnPos.Z + 8)
		p1 = Vector3.new(baseOrigin.X + 24, baseOrigin.Y + 13, spawnPos.Z - 24)
		p2 = Vector3.new(baseOrigin.X + 42, baseOrigin.Y + 28, midZ - 20)
		p3 = Vector3.new(baseOrigin.X + 68, baseOrigin.Y + 68, minZ - 55)
		chaosFactor = 0.75
		gallopSpeed = 18.0
	end

	local initialTangent = evalCubicBezierTangent(p0, p1, p2, p3, 0.01)
	local initialCF = CFrame.lookAt(p0, p0 + initialTangent)
	local rig = CutsceneRigBuilder.BuildFlyingSleighRig(Workspace, initialCF)

	-- Customize rig VFX per outcome
	if not isIntro and outcome == "OrderVictory" then
		rig.SparkleEmitter.Rate = 85
		rig.SparkleEmitter.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 95)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(115, 255, 165)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
		})
		CutsceneRigBuilder.SpawnTouchdownSnowBurst(p0, Workspace, true)
	elseif not isIntro and outcome == "ChaosEnding" then
		rig.SparkleEmitter.Enabled = false
		rig.SmokeEmitter.Enabled = true
		rig.Trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 95, 40)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(50, 45, 45)),
		})
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "CutsceneChaosTint"
		cc.TintColor = Color3.fromRGB(255, 224, 205)
		cc.Contrast = 0.08
		cc.Parent = Lighting
		localColorCorrection = cc
	elseif not isIntro and outcome == "BustedFailed" then
		rig.SparkleEmitter.Enabled = false
		rig.SmokeEmitter.Enabled = true
		rig.Trail.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 45, 55)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 30, 35)),
		})
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "CutsceneAlarmTint"
		cc.TintColor = Color3.fromRGB(255, 200, 205)
		cc.Contrast = 0.1
		cc.Parent = Lighting
		localColorCorrection = cc
	end

	local title, subtitle, accentColor, showAlarm = buildBannerCopy(payload)
	showOverlayUI(title, subtitle, accentColor, showAlarm)

	camera.CameraType = Enum.CameraType.Scriptable

	local state: ActiveCutsceneState = {
		Payload = payload,
		Rig = rig,
		StartTime = os.clock(),
		HasSpawnedLandingBurst = false,
		LastDebrisTime = 0,
		SkippedLocally = false,
	}
	activeCutscene = state

	renderConn = RunService.RenderStepped:Connect(function()
		local current = activeCutscene
		if not current then
			return
		end

		local elapsed = os.clock() - current.StartTime
		local rawAlpha = math.clamp(elapsed / duration, 0, 1)
		local alpha = if isIntro then smoothstep(rawAlpha) else math.pow(rawAlpha, 0.92)

		local pos = evalCubicBezier(p0, p1, p2, p3, alpha)
		local tangent = evalCubicBezierTangent(p0, p1, p2, p3, alpha)
		local dir = if tangent.Magnitude > 0.01 then tangent.Unit else Vector3.new(0, 0, -1)

		-- Banking & comedic wobble
		local bankRoll = 0
		local wobblePitch = 0
		if isIntro then
			-- Graceful banking curve as Santa swoops down the street
			bankRoll = math.sin(alpha * math.pi * 2) * math.rad(16) * (1 - alpha)
		elseif outcome == "OrderVictory" then
			bankRoll = math.sin(alpha * math.pi * 1.5) * math.rad(10)
		elseif outcome == "ChaosEnding" then
			bankRoll = math.sin(elapsed * 7.5) * math.rad(34)
			wobblePitch = math.cos(elapsed * 6.2) * math.rad(14)
			pos += Vector3.new(math.sin(elapsed * 6.5) * 3.2, math.cos(elapsed * 8.0) * 1.6, 0)
		else
			-- BustedFailed frantic weaving
			bankRoll = math.rad(-22) + math.sin(elapsed * 12) * math.rad(14)
		end

		local sleighCF = CFrame.lookAt(pos, pos + dir) * CFrame.Angles(wobblePitch, 0, bankRoll)
		CutsceneRigBuilder.UpdateFlightPose(current.Rig, sleighCF, elapsed, gallopSpeed, chaosFactor)

		-- Spawn snow burst on Intro touchdown
		if isIntro and rawAlpha >= 0.92 and not current.HasSpawnedLandingBurst then
			current.HasSpawnedLandingBurst = true
			CutsceneRigBuilder.SpawnTouchdownSnowBurst(p3, Workspace, false)
		end

		-- Spawn tumbling coal/presents during ChaosEnding
		if not isIntro and outcome == "ChaosEnding" and (elapsed - current.LastDebrisTime) >= 0.22 then
			current.LastDebrisTime = elapsed
			CutsceneRigBuilder.SpawnChaosDebris(sleighCF, Workspace)
		end

		-- Flashing alarm vignette on BustedFailed
		if not isIntro and outcome == "BustedFailed" and alarmVignette then
			local pulse = (math.sin(elapsed * 14) + 1) * 0.5
			alarmVignette.BackgroundTransparency = 0.72 + pulse * 0.22
		end

		-- Dynamic cinematic camera framing
		local camPos: Vector3
		local lookTarget: Vector3

		if isIntro then
			-- Orbit smoothly from hero front-quarter view to sweeping side/chase view into spawn
			local camSideOffset = 22 * (1 - alpha * 0.75)
			local camHeightOffset = 10 * (1 - alpha * 0.35)
			local camForwardOffset = -26 * (1 - alpha * 1.45) -- transitions from ahead of reindeer to behind sleigh
			camPos = (sleighCF * CFrame.new(camSideOffset, camHeightOffset, camForwardOffset)).Position
			lookTarget = (sleighCF * CFrame.new(0, 1.5, -10 * (1 - alpha * 0.5))).Position
		elseif outcome == "OrderVictory" then
			-- Rising triumphant hero shot framing the sleigh & reindeer against the aurora sky
			local orbitAngle = -0.55 + alpha * 0.85
			local radius = 32 + alpha * 10
			camPos = pos + Vector3.new(math.sin(orbitAngle) * radius, 8 - alpha * 4, math.cos(orbitAngle) * radius)
			lookTarget = (sleighCF * CFrame.new(0, 1.5, -8)).Position
		else
			-- Chaos / BustedFailed: dramatic chase camera with comedic/urgent shake
			local shakeMag = if outcome == "ChaosEnding" then 0.55 else 0.75
			local shake = Vector3.new(
				(math.random() - 0.5) * 2 * shakeMag,
				(math.random() - 0.5) * 2 * shakeMag,
				0
			)
			camPos = (sleighCF * CFrame.new(16 * (1 - alpha * 0.4), 7, 26)).Position + shake
			lookTarget = (sleighCF * CFrame.new(0, 1, -6)).Position
		end

		camera.CFrame = CFrame.lookAt(camPos, lookTarget)

		-- Finish automatically when duration completes
		if rawAlpha >= 1 then
			self:StopCutscene(true)
		end
	end)
end

function CutsceneController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	screenGui = Instance.new("ScreenGui")
	screenGui.Name = "SantaSquadCutsceneOverlay"
	screenGui.ResetOnSpawn = false
	screenGui.IgnoreGuiInset = true
	screenGui.DisplayOrder = 40
	screenGui.Enabled = false
	screenGui.Parent = playerGui

	alarmVignette = Instance.new("Frame")
	alarmVignette.Name = "AlarmVignette"
	alarmVignette.Size = UDim2.fromScale(1, 1)
	alarmVignette.BackgroundColor3 = Color3.fromRGB(235, 30, 40)
	alarmVignette.BackgroundTransparency = 0.85
	alarmVignette.BorderSizePixel = 0
	alarmVignette.Visible = false
	alarmVignette.Parent = screenGui

	topLetterbox = Instance.new("Frame")
	topLetterbox.Name = "TopLetterbox"
	topLetterbox.Size = UDim2.new(1, 0, 0, 86)
	topLetterbox.Position = UDim2.new(0, 0, 0, 0)
	topLetterbox.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
	topLetterbox.BorderSizePixel = 0
	topLetterbox.Parent = screenGui

	bottomLetterbox = Instance.new("Frame")
	bottomLetterbox.Name = "BottomLetterbox"
	bottomLetterbox.Size = UDim2.new(1, 0, 0, 86)
	bottomLetterbox.Position = UDim2.new(0, 0, 1, -86)
	bottomLetterbox.BackgroundColor3 = Color3.fromRGB(8, 10, 16)
	bottomLetterbox.BorderSizePixel = 0
	bottomLetterbox.Parent = screenGui

	bannerFrame = Instance.new("Frame")
	bannerFrame.Name = "CutsceneBanner"
	bannerFrame.Size = UDim2.fromOffset(660, 74)
	bannerFrame.AnchorPoint = Vector2.new(0.5, 0)
	bannerFrame.Position = UDim2.new(0.5, 0, 1, -168)
	bannerFrame.BackgroundColor3 = Color3.fromRGB(16, 22, 36)
	bannerFrame.BackgroundTransparency = 0.14
	bannerFrame.Parent = screenGui

	local bannerCorner = Instance.new("UICorner")
	bannerCorner.CornerRadius = UDim.new(0, 14)
	bannerCorner.Parent = bannerFrame

	bannerStroke = Instance.new("UIStroke")
	bannerStroke.Color = Color3.fromRGB(255, 225, 110)
	bannerStroke.Thickness = 2.5
	bannerStroke.Parent = bannerFrame

	bannerTitle = Instance.new("TextLabel")
	bannerTitle.Size = UDim2.new(1, -24, 0, 36)
	bannerTitle.Position = UDim2.fromOffset(12, 6)
	bannerTitle.BackgroundTransparency = 1
	bannerTitle.Font = Enum.Font.FredokaOne
	bannerTitle.TextColor3 = Color3.fromRGB(255, 225, 110)
	bannerTitle.TextSize = 24
	bannerTitle.Text = "🛷 SANTA SQUAD INCOMING! 🦌"
	bannerTitle.Parent = bannerFrame

	bannerSubtitle = Instance.new("TextLabel")
	bannerSubtitle.Size = UDim2.new(1, -24, 0, 24)
	bannerSubtitle.Position = UDim2.fromOffset(12, 43)
	bannerSubtitle.BackgroundTransparency = 1
	bannerSubtitle.Font = Enum.Font.GothamMedium
	bannerSubtitle.TextColor3 = Color3.fromRGB(228, 238, 255)
	bannerSubtitle.TextSize = 14
	bannerSubtitle.Text = ""
	bannerSubtitle.Parent = bannerFrame

	skipButton = Instance.new("TextButton")
	skipButton.Name = "SkipCutsceneButton"
	skipButton.Size = UDim2.fromOffset(180, 42)
	skipButton.AnchorPoint = Vector2.new(1, 0.5)
	skipButton.Position = UDim2.new(1, -24, 0.5, 0)
	skipButton.BackgroundColor3 = Color3.fromRGB(32, 42, 66)
	skipButton.Font = Enum.Font.FredokaOne
	skipButton.TextColor3 = Color3.fromRGB(255, 240, 180)
	skipButton.TextSize = 16
	skipButton.Text = "SKIP [SPACE] ⏭️"
	skipButton.AutoButtonColor = true
	skipButton.Parent = bottomLetterbox

	local skipCorner = Instance.new("UICorner")
	skipCorner.CornerRadius = UDim.new(0, 10)
	skipCorner.Parent = skipButton

	local skipStroke = Instance.new("UIStroke")
	skipStroke.Color = Color3.fromRGB(245, 200, 80)
	skipStroke.Thickness = 2
	skipStroke.Parent = skipButton

	skipButton.MouseButton1Click:Connect(function()
		handleSkipRequest()
	end)
end

function CutsceneController:Init()
	self:BuildUI()

	Network.OnClientEvent("PlayCutscene", function(payload: Types.CutscenePayload)
		self:PlayCutscene(payload)
	end)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState, _config: Types.MatchConfig)
		-- If an Intro cutscene is running and the server advances to Active (or ends the match), stop cleanly
		if activeCutscene and activeCutscene.Payload.CutsceneType == "Intro" then
			if state.Status ~= "IntroCutscene" then
				self:StopCutscene(false)
			end
		end
	end)

	inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed or not activeCutscene then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.Return then
			handleSkipRequest()
		end
	end)
end

function CutsceneController:Start()
	-- Ensure character movement lock is re-applied if character respawns mid-cutscene
	LocalPlayer.CharacterAdded:Connect(function()
		if activeCutscene then
			task.defer(lockLocalCharacter)
		end
	end)
end

return CutsceneController
