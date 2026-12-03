--!strict
--[[
	EmoteAnimator.luau
	Hybrid character animation engine for player emotions/emotes:
	- Plays rig-aware Roblox AnimationTracks (R15 / R6) when configured, with automatic
	  readiness verification and seamless fallback to procedural animation.
	- Drives smooth-blending procedural Motor6D.Transform animations with crossfade
	  blend-in and blend-out (no harsh snapping) across full R15 and R6 rigs.
]]

local AnimationClipProvider = game:GetService("AnimationClipProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

local EmoteAnimator = {}

-- Cached locally-registered KeyframeSequences for custom procedural emotes (e.g. SixSeven).
-- Keep references alive in retainedClips so Roblox's AnimationClipProvider cache never invalidates.
local registeredClipIds: { [string]: string } = {}
local retainedClips: { [string]: KeyframeSequence } = {}

type JointMap = {
	IsR15: boolean,
	Root: Motor6D?,
	Waist: Motor6D?,
	Neck: Motor6D?,
	RightShoulder: Motor6D?,
	LeftShoulder: Motor6D?,
	RightElbow: Motor6D?,
	LeftElbow: Motor6D?,
	RightWrist: Motor6D?,
	LeftWrist: Motor6D?,
	RightHip: Motor6D?,
	LeftHip: Motor6D?,
	RightKnee: Motor6D?,
	LeftKnee: Motor6D?,
	RightAnkle: Motor6D?,
	LeftAnkle: Motor6D?,
}

type PoseTable = {
	Root: CFrame?,
	Waist: CFrame?,
	Neck: CFrame?,
	RightShoulder: CFrame?,
	LeftShoulder: CFrame?,
	RightElbow: CFrame?,
	LeftElbow: CFrame?,
	RightWrist: CFrame?,
	LeftWrist: CFrame?,
	RightHip: CFrame?,
	LeftHip: CFrame?,
	RightKnee: CFrame?,
	LeftKnee: CFrame?,
	RightAnkle: CFrame?,
	LeftAnkle: CFrame?,
}

type PlaybackMode = "LocalTrack" | "ReplicatedTrack" | "Procedural"

type AnimatorSession = {
	UserId: number,
	Character: Model,
	Humanoid: Humanoid,
	EmoteDef: Types.EmoteDefinition,
	Joints: JointMap,
	Mode: PlaybackMode,
	AnimTrack: AnimationTrack?,
	VerifyThread: thread?,
	StartedAt: number,
	Weight: number,
	Stopping: boolean,
	StopClock: number,
	StopWeight: number,
	LastElapsed: number,
}

local activeSessions: { [number]: AnimatorSession } = {}
local fadingSessions: { AnimatorSession } = {}

--------------------------------------------------------------------------------
-- Math & Easing Helpers
--------------------------------------------------------------------------------

local function smoothstep(t: number): number
	local c = math.clamp(t, 0, 1)
	return c * c * (3 - 2 * c)
end

local function easeOutBack(t: number): number
	local c = math.clamp(t, 0, 1)
	local c1 = 1.70158
	local c3 = c1 + 1
	return 1 + c3 * ((c - 1) ^ 3) + c1 * ((c - 1) ^ 2)
end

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

local function collectJoints(character: Model, humanoid: Humanoid): JointMap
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
			RightWrist = findMotor(character, "RightHand", "RightWrist"),
			LeftWrist = findMotor(character, "LeftHand", "LeftWrist"),
			RightHip = findMotor(character, "RightUpperLeg", "RightHip"),
			LeftHip = findMotor(character, "LeftUpperLeg", "LeftHip"),
			RightKnee = findMotor(character, "RightLowerLeg", "RightKnee"),
			LeftKnee = findMotor(character, "LeftLowerLeg", "LeftKnee"),
			RightAnkle = findMotor(character, "RightFoot", "RightAnkle"),
			LeftAnkle = findMotor(character, "LeftFoot", "LeftAnkle"),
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
			RightWrist = nil,
			LeftWrist = nil,
			RightHip = findMotor(character, "Torso", "Right Hip"),
			LeftHip = findMotor(character, "Torso", "Left Hip"),
			RightKnee = nil,
			LeftKnee = nil,
			RightAnkle = nil,
			LeftAnkle = nil,
		}
	end
end

local function resolveAnimationId(emoteDef: Types.EmoteDefinition, isR15: boolean): string?
	if emoteDef.AnimationIds then
		local rigId = if isR15 then emoteDef.AnimationIds.R15 else emoteDef.AnimationIds.R6
		if rigId and rigId ~= "" then
			return rigId
		end
	end
	if emoteDef.AnimationId and emoteDef.AnimationId ~= "" then
		return emoteDef.AnimationId
	end
	return nil
end

local function resolveFallbackAnimationId(emoteDef: Types.EmoteDefinition, isR15: boolean): string?
	if emoteDef.FallbackAnimationIds then
		local rigId = if isR15 then emoteDef.FallbackAnimationIds.R15 else emoteDef.FallbackAnimationIds.R6
		if rigId and rigId ~= "" then
			return rigId
		end
	end
	return nil
end

local function loadAndPlayTrack(humanoid: Humanoid, animId: string, emoteDef: Types.EmoteDefinition): AnimationTrack?
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local ok, track = pcall(function()
		local anim = Instance.new("Animation")
		anim.AnimationId = animId
		local loaded = animator:LoadAnimation(anim)
		loaded.Priority = Enum.AnimationPriority.Action2
		loaded.Looped = emoteDef.IsLooping
		loaded:Play(emoteDef.BlendInSeconds, 1, emoteDef.AnimationSpeed or 1)
		anim:Destroy()
		return loaded
	end)
	if ok and track then
		return track
	end
	return nil
end

local function blendMotor(motor: Motor6D?, targetCF: CFrame?, weight: number)
	if not motor or not motor.Parent then
		return
	end
	if not targetCF or weight <= 0.001 then
		return
	end
	if weight >= 0.999 then
		motor.Transform = targetCF
	else
		motor.Transform = motor.Transform:Lerp(targetCF, weight)
	end
end

local function applyPose(joints: JointMap, pose: PoseTable, weight: number)
	blendMotor(joints.Root, pose.Root, weight)
	blendMotor(joints.Waist, pose.Waist, weight)
	blendMotor(joints.Neck, pose.Neck, weight)
	blendMotor(joints.RightShoulder, pose.RightShoulder, weight)
	blendMotor(joints.LeftShoulder, pose.LeftShoulder, weight)
	blendMotor(joints.RightElbow, pose.RightElbow, weight)
	blendMotor(joints.LeftElbow, pose.LeftElbow, weight)
	blendMotor(joints.RightWrist, pose.RightWrist, weight)
	blendMotor(joints.LeftWrist, pose.LeftWrist, weight)
	blendMotor(joints.RightHip, pose.RightHip, weight)
	blendMotor(joints.LeftHip, pose.LeftHip, weight)
	blendMotor(joints.RightKnee, pose.RightKnee, weight)
	blendMotor(joints.LeftKnee, pose.LeftKnee, weight)
	blendMotor(joints.RightAnkle, pose.RightAnkle, weight)
	blendMotor(joints.LeftAnkle, pose.LeftAnkle, weight)
end

--------------------------------------------------------------------------------
-- Procedural Multi-Keyframe Emote Choreography (R15 & R6)
--------------------------------------------------------------------------------

local function evaluatePose(emoteId: Types.EmoteId, isR15: boolean, elapsed: number): PoseTable
	local s = math.sin
	local c = math.cos
	local r = math.rad
	local pose: PoseTable = {}

	if emoteId == "Wave" then
		local lift = smoothstep(elapsed / 0.25)
		local waveSwing = s(elapsed * 9.5) * r(24) * lift
		local wristFlick = s(elapsed * 9.5 - 0.55) * r(18) * lift
		if isR15 then
			pose.Waist = CFrame.Angles(r(-4) * lift, r(-8) * lift, r(-6) * lift)
			pose.Neck = CFrame.Angles(r(5) * lift, r(6) * lift, r(-10) * lift + waveSwing * 0.2)
			pose.RightShoulder = CFrame.Angles(r(152) * lift, r(8) * lift, r(20) * lift + waveSwing)
			pose.RightElbow = CFrame.Angles(r(32) * lift + c(elapsed * 9.5) * r(8) * lift, 0, 0)
			pose.RightWrist = CFrame.Angles(0, 0, wristFlick)
			pose.LeftShoulder = CFrame.Angles(r(8) * lift, 0, r(-10) * lift)
			pose.LeftElbow = CFrame.Angles(r(18) * lift, 0, 0)
		else
			pose.RightShoulder = CFrame.Angles(0, 0, r(150) * lift + waveSwing)
			pose.Neck = CFrame.Angles(0, 0, r(-10) * lift + waveSwing * 0.2)
		end
	elseif emoteId == "SantaDance" then
		local beat = elapsed * 6.8
		local sway = s(beat)
		local doubleBeat = s(beat * 2)
		local bounce = (1 - math.abs(sway)) * 0.28
		local kneeDip = math.abs(sway) * r(24)
		if isR15 then
			pose.Root = CFrame.new(0, bounce - 0.14, 0) * CFrame.Angles(r(4), sway * r(22), sway * r(8))
			pose.Waist = CFrame.Angles(r(6) + doubleBeat * r(4), -sway * r(26), sway * r(12))
			pose.Neck = CFrame.Angles(doubleBeat * r(10), sway * r(14), -sway * r(10))
			pose.RightShoulder = CFrame.Angles(r(92) + sway * r(62), r(12), r(28) + sway * r(12))
			pose.LeftShoulder = CFrame.Angles(r(92) - sway * r(62), r(-12), r(-28) + sway * r(12))
			pose.RightElbow = CFrame.Angles(r(58) - sway * r(16), 0, 0)
			pose.LeftElbow = CFrame.Angles(r(58) + sway * r(16), 0, 0)
			pose.RightWrist = CFrame.Angles(0, 0, sway * r(20))
			pose.LeftWrist = CFrame.Angles(0, 0, sway * r(20))
			pose.RightHip = CFrame.Angles(sway * r(24) + kneeDip * 0.4, 0, r(8))
			pose.LeftHip = CFrame.Angles(-sway * r(24) + kneeDip * 0.4, 0, r(-8))
			pose.RightKnee = CFrame.Angles(-kneeDip - math.max(0, sway) * r(20), 0, 0)
			pose.LeftKnee = CFrame.Angles(-kneeDip - math.max(0, -sway) * r(20), 0, 0)
			pose.RightAnkle = CFrame.Angles(kneeDip * 0.5, 0, 0)
			pose.LeftAnkle = CFrame.Angles(kneeDip * 0.5, 0, 0)
		else
			pose.Root = CFrame.new(0, bounce - 0.1, 0) * CFrame.Angles(0, 0, sway * r(20))
			pose.Neck = CFrame.Angles(0, 0, -sway * r(12))
			pose.RightShoulder = CFrame.Angles(0, 0, r(90) + sway * r(55))
			pose.LeftShoulder = CFrame.Angles(0, 0, r(-90) + sway * r(55))
			pose.RightHip = CFrame.Angles(0, 0, sway * r(24))
			pose.LeftHip = CFrame.Angles(0, 0, sway * r(24))
		end
	elseif emoteId == "Laugh" then
		local chuckle = s(elapsed * 15.5)
		local laughWave = s(elapsed * 4.2)
		local lean = r(-14) + chuckle * r(5) + laughWave * r(4)
		if isR15 then
			pose.Root = CFrame.new(0, -0.06 + math.abs(chuckle) * 0.05, 0) * CFrame.Angles(r(-4), 0, laughWave * r(4))
			pose.Waist = CFrame.Angles(lean, laughWave * r(6), chuckle * r(3))
			pose.Neck = CFrame.Angles(r(-20) + chuckle * r(9), 0, laughWave * r(6))
			pose.RightShoulder = CFrame.Angles(r(44) + chuckle * r(6), r(-12), r(-20))
			pose.LeftShoulder = CFrame.Angles(r(44) + chuckle * r(6), r(12), r(20))
			pose.RightElbow = CFrame.Angles(r(82), 0, 0)
			pose.LeftElbow = CFrame.Angles(r(82), 0, 0)
			pose.RightWrist = CFrame.Angles(r(12), 0, r(-15))
			pose.LeftWrist = CFrame.Angles(r(12), 0, r(15))
			pose.RightHip = CFrame.Angles(r(10), 0, r(5))
			pose.LeftHip = CFrame.Angles(r(10), 0, r(-5))
			pose.RightKnee = CFrame.Angles(r(-14), 0, 0)
			pose.LeftKnee = CFrame.Angles(r(-14), 0, 0)
		else
			pose.Root = CFrame.Angles(lean, 0, laughWave * r(4))
			pose.Neck = CFrame.Angles(r(-16) + chuckle * r(7), 0, 0)
			pose.RightShoulder = CFrame.Angles(0, r(26), r(48) + chuckle * r(9))
			pose.LeftShoulder = CFrame.Angles(0, r(-26), r(-48) - chuckle * r(9))
		end
	elseif emoteId == "SixSeven" then
		-- Iconic "6-7" alternating palms-up scale gesture with rhythmic bounce & swagger
		local beat = elapsed * 8.5
		local alt = s(beat)
		local doubleBounce = math.abs(s(beat))
		local sway = s(beat * 0.5)
		if isR15 then
			pose.Root = CFrame.new(0, -0.08 + doubleBounce * 0.15, 0) * CFrame.Angles(r(4), sway * r(10), alt * r(5))
			pose.Waist = CFrame.Angles(r(6) - doubleBounce * r(4), -alt * r(12), alt * r(7))
			pose.Neck = CFrame.Angles(r(4) - doubleBounce * r(8), alt * r(12), -alt * r(11))
			-- Both arms held forward with elbows bent ~90°, pumping alternately up & down ("6... 7!")
			pose.RightShoulder = CFrame.Angles(r(35) + alt * r(38), r(-12), r(16) + alt * r(6))
			pose.LeftShoulder = CFrame.Angles(r(35) - alt * r(38), r(12), r(-16) + alt * r(6))
			pose.RightElbow = CFrame.Angles(r(82) - alt * r(18), 0, 0)
			pose.LeftElbow = CFrame.Angles(r(82) + alt * r(18), 0, 0)
			-- Palms turned open/upward
			pose.RightWrist = CFrame.Angles(r(-12), r(45), r(15))
			pose.LeftWrist = CFrame.Angles(r(-12), r(-45), r(-15))
			pose.RightHip = CFrame.Angles(r(12) + doubleBounce * r(6), r(6), r(6))
			pose.LeftHip = CFrame.Angles(r(12) + doubleBounce * r(6), r(-6), r(-6))
			pose.RightKnee = CFrame.Angles(r(-18) - doubleBounce * r(10), 0, 0)
			pose.LeftKnee = CFrame.Angles(r(-18) - doubleBounce * r(10), 0, 0)
			pose.RightAnkle = CFrame.Angles(r(8) + doubleBounce * r(4), 0, 0)
			pose.LeftAnkle = CFrame.Angles(r(8) + doubleBounce * r(4), 0, 0)
		else
			pose.Root = CFrame.new(0, -0.06 + doubleBounce * 0.12, 0) * CFrame.Angles(0, 0, alt * r(6))
			pose.Neck = CFrame.Angles(r(4) - doubleBounce * r(6), 0, -alt * r(10))
			pose.RightShoulder = CFrame.Angles(0, r(15), r(75) + alt * r(40))
			pose.LeftShoulder = CFrame.Angles(0, r(-15), r(-75) + alt * r(40))
			pose.RightHip = CFrame.Angles(0, 0, alt * r(8))
			pose.LeftHip = CFrame.Angles(0, 0, alt * r(8))
		end
	elseif emoteId == "Clap" then
		-- Sharp clap impact curve: hands meet crisply, then rebound
		local rawWave = math.abs(s(elapsed * 8.2))
		local openFactor = rawWave ^ 0.65
		local inward = r(28) * (1 - openFactor)
		local nod = (1 - openFactor) * r(7)
		if isR15 then
			pose.Waist = CFrame.Angles(r(4) - nod * 0.4, 0, 0)
			pose.Neck = CFrame.Angles(r(6) - nod, 0, 0)
			pose.RightShoulder = CFrame.Angles(r(66) + openFactor * r(6), r(-12) - inward, r(-10) - inward * 0.65)
			pose.LeftShoulder = CFrame.Angles(r(66) + openFactor * r(6), r(12) + inward, r(10) + inward * 0.65)
			pose.RightElbow = CFrame.Angles(r(68) - openFactor * r(10), 0, 0)
			pose.LeftElbow = CFrame.Angles(r(68) - openFactor * r(10), 0, 0)
			pose.RightWrist = CFrame.Angles(0, r(-18), r(-14))
			pose.LeftWrist = CFrame.Angles(0, r(18), r(14))
		else
			pose.Neck = CFrame.Angles(r(5) - nod, 0, 0)
			pose.RightShoulder = CFrame.Angles(0, r(26) + inward, r(72))
			pose.LeftShoulder = CFrame.Angles(0, r(-26) - inward, r(-72))
		end
	elseif emoteId == "Flex" then
		local entry = easeOutBack(elapsed / 0.30)
		local pulse = s(elapsed * 6.2) * r(9)
		local spotlight = s(elapsed * 2.4)
		if isR15 then
			pose.Root = CFrame.new(0, -0.10 * entry, 0) * CFrame.Angles(r(-4), spotlight * r(14), 0)
			pose.Waist = CFrame.Angles(r(-12) * entry, spotlight * r(10), -spotlight * r(6))
			pose.Neck = CFrame.Angles(r(-8) * entry, -spotlight * r(12), spotlight * r(6))
			pose.RightShoulder = CFrame.Angles(r(16) * entry, r(6), r(92) * entry + pulse)
			pose.LeftShoulder = CFrame.Angles(r(16) * entry, r(-6), r(-92) * entry - pulse)
			pose.RightElbow = CFrame.Angles(r(112) * entry + pulse, 0, r(8))
			pose.LeftElbow = CFrame.Angles(r(112) * entry + pulse, 0, r(-8))
			pose.RightWrist = CFrame.Angles(r(22), 0, 0)
			pose.LeftWrist = CFrame.Angles(r(22), 0, 0)
			pose.RightHip = CFrame.Angles(r(12) * entry, r(10), r(14) * entry)
			pose.LeftHip = CFrame.Angles(r(12) * entry, r(-10), r(-14) * entry)
			pose.RightKnee = CFrame.Angles(r(-20) * entry, 0, 0)
			pose.LeftKnee = CFrame.Angles(r(-20) * entry, 0, 0)
			pose.RightAnkle = CFrame.Angles(r(10) * entry, 0, r(-8) * entry)
			pose.LeftAnkle = CFrame.Angles(r(10) * entry, 0, r(8) * entry)
		else
			pose.Root = CFrame.Angles(r(-8) * entry, 0, spotlight * r(12))
			pose.RightShoulder = CFrame.Angles(0, 0, r(118) * entry + pulse)
			pose.LeftShoulder = CFrame.Angles(0, 0, r(-118) * entry - pulse)
			pose.RightHip = CFrame.Angles(0, 0, r(10) * entry)
			pose.LeftHip = CFrame.Angles(0, 0, r(-10) * entry)
		end
	elseif emoteId == "Salute" then
		local snap = easeOutBack(elapsed / 0.24)
		local breathe = s(elapsed * 3.2) * r(1.5)
		if isR15 then
			pose.Root = CFrame.new(0, 0.03 * snap, 0) * CFrame.Angles(r(-2) * snap, 0, 0)
			pose.Waist = CFrame.Angles(r(-5) * snap + breathe, 0, 0)
			pose.Neck = CFrame.Angles(r(-4) * snap, 0, 0)
			pose.RightShoulder = CFrame.Angles(r(126) * snap, r(-22) * snap, r(26) * snap)
			pose.RightElbow = CFrame.Angles(r(114) * snap, 0, 0)
			pose.RightWrist = CFrame.Angles(r(-12) * snap, r(28) * snap, r(-16) * snap)
			pose.LeftShoulder = CFrame.Angles(r(-4) * snap, 0, r(-6) * snap)
			pose.LeftElbow = CFrame.Angles(r(8) * snap, 0, 0)
			pose.RightHip = CFrame.Angles(0, 0, r(-2) * snap)
			pose.LeftHip = CFrame.Angles(0, 0, r(2) * snap)
			pose.RightKnee = CFrame.Angles(0, 0, 0)
			pose.LeftKnee = CFrame.Angles(0, 0, 0)
		else
			pose.RightShoulder = CFrame.Angles(0, r(26) * snap, r(136) * snap)
			pose.LeftShoulder = CFrame.Angles(0, 0, r(-5) * snap)
		end
	elseif emoteId == "SnowSpin" then
		local spinAngle = (elapsed * 6.2) % (math.pi * 2)
		local hover = 0.22 + (1 + c(elapsed * 6.5)) * 0.16
		local armFloat = s(elapsed * 4.5) * r(10)
		if isR15 then
			pose.Root = CFrame.new(0, hover, 0) * CFrame.Angles(r(5), spinAngle, 0)
			pose.Waist = CFrame.Angles(r(-8), 0, 0)
			pose.Neck = CFrame.Angles(r(-12), 0, s(elapsed * 3.5) * r(8))
			pose.RightShoulder = CFrame.Angles(r(12), 0, r(84) + armFloat)
			pose.LeftShoulder = CFrame.Angles(r(12), 0, r(-84) - armFloat)
			pose.RightElbow = CFrame.Angles(r(18), 0, 0)
			pose.LeftElbow = CFrame.Angles(r(18), 0, 0)
			pose.RightWrist = CFrame.Angles(r(-18), 0, r(22))
			pose.LeftWrist = CFrame.Angles(r(-18), 0, r(-22))
			pose.RightHip = CFrame.Angles(r(16), 0, r(8))
			pose.LeftHip = CFrame.Angles(r(-8), 0, r(-8))
			pose.RightKnee = CFrame.Angles(r(-28), 0, 0)
			pose.LeftKnee = CFrame.Angles(r(-14), 0, 0)
			pose.RightAnkle = CFrame.Angles(r(-24), 0, 0)
			pose.LeftAnkle = CFrame.Angles(r(-20), 0, 0)
		else
			pose.Root = CFrame.new(0, hover, 0) * CFrame.Angles(0, 0, spinAngle)
			pose.Neck = CFrame.Angles(r(-10), 0, 0)
			pose.RightShoulder = CFrame.Angles(0, 0, r(86) + armFloat)
			pose.LeftShoulder = CFrame.Angles(0, 0, r(-86) - armFloat)
			pose.RightHip = CFrame.Angles(r(12), 0, r(8))
			pose.LeftHip = CFrame.Angles(r(-10), 0, r(-8))
		end
	end

	return pose
end

--------------------------------------------------------------------------------
-- KeyframeSequence Generator for Native Animator Playback of Custom Emotes
--------------------------------------------------------------------------------

local function makePose(name: string, cf: CFrame?, parent: Instance): Pose
	local pose = Instance.new("Pose")
	pose.Name = name
	if cf then
		pose.CFrame = cf
		pose.Weight = 1
	else
		pose.CFrame = CFrame.identity
		pose.Weight = 0
	end
	pose.EasingStyle = Enum.PoseEasingStyle.Linear
	pose.EasingDirection = Enum.PoseEasingDirection.InOut
	pose.Parent = parent
	return pose
end

local function buildKeyframeFromPose(timeSec: number, isR15: boolean, p: PoseTable): Keyframe
	local kf = Instance.new("Keyframe")
	kf.Time = timeSec

	local hrp = makePose("HumanoidRootPart", nil, kf)
	if isR15 then
		local lowerTorso = makePose("LowerTorso", p.Root, hrp)
		local upperTorso = makePose("UpperTorso", p.Waist, lowerTorso)
		makePose("Head", p.Neck, upperTorso)

		local rUpperArm = makePose("RightUpperArm", p.RightShoulder, upperTorso)
		local rLowerArm = makePose("RightLowerArm", p.RightElbow, rUpperArm)
		makePose("RightHand", p.RightWrist, rLowerArm)

		local lUpperArm = makePose("LeftUpperArm", p.LeftShoulder, upperTorso)
		local lLowerArm = makePose("LeftLowerArm", p.LeftElbow, lUpperArm)
		makePose("LeftHand", p.LeftWrist, lLowerArm)

		local rUpperLeg = makePose("RightUpperLeg", p.RightHip, lowerTorso)
		local rLowerLeg = makePose("RightLowerLeg", p.RightKnee, rUpperLeg)
		makePose("RightFoot", p.RightAnkle, rLowerLeg)

		local lUpperLeg = makePose("LeftUpperLeg", p.LeftHip, lowerTorso)
		local lLowerLeg = makePose("LeftLowerLeg", p.LeftKnee, lUpperLeg)
		makePose("LeftFoot", p.LeftAnkle, lLowerLeg)
	else
		local torso = makePose("Torso", p.Root, hrp)
		makePose("Head", p.Neck, torso)
		makePose("Right Arm", p.RightShoulder, torso)
		makePose("Left Arm", p.LeftShoulder, torso)
		makePose("Right Leg", p.RightHip, torso)
		makePose("Left Leg", p.LeftHip, torso)
	end

	return kf
end

local function getOrRegisterProceduralClip(emoteId: Types.EmoteId, isR15: boolean): string?
	local cacheKey = emoteId .. "_" .. (if isR15 then "R15" else "R6")
	local existing = registeredClipIds[cacheKey]
	if existing then
		return existing
	end

	-- One full "6-7" cycle matches beat = elapsed * 8.5 -> 2 full beats = 4*pi / 8.5 ≈ 1.478s
	local cycleDuration = (math.pi * 4) / 8.5
	local sampleCount = 16

	local kfs = Instance.new("KeyframeSequence")
	kfs.Name = "Procedural_" .. cacheKey
	kfs.Loop = true
	kfs.Priority = Enum.AnimationPriority.Action2

	for i = 0, sampleCount do
		local t = (i / sampleCount) * cycleDuration
		local pose = evaluatePose(emoteId, isR15, t)
		local kf = buildKeyframeFromPose(t, isR15, pose)
		kf.Parent = kfs
	end

	local ok, contentId = pcall(function()
		return AnimationClipProvider:RegisterAnimationClip(kfs)
	end)
	if ok and type(contentId) == "string" and contentId ~= "" then
		retainedClips[cacheKey] = kfs
		registeredClipIds[cacheKey] = contentId
		return contentId
	end

	kfs:Destroy()
	return nil
end

--------------------------------------------------------------------------------
-- Public API
--------------------------------------------------------------------------------

function EmoteAnimator.Start(
	userId: number,
	character: Model,
	humanoid: Humanoid,
	emoteDef: Types.EmoteDefinition,
	isLocalPlayer: boolean
)
	-- Gracefully replace any existing active or fading session for this user
	EmoteAnimator.Stop(userId, true)
	for i = #fadingSessions, 1, -1 do
		if fadingSessions[i].UserId == userId then
			table.remove(fadingSessions, i)
		end
	end

	local joints = collectJoints(character, humanoid)
	local animId = resolveAnimationId(emoteDef, joints.IsR15)
	local mode: PlaybackMode = "Procedural"
	local animTrack: AnimationTrack? = nil
	local verifyThread: thread? = nil

	if animId then
		if isLocalPlayer then
			local track = loadAndPlayTrack(humanoid, animId, emoteDef)
			if track then
				animTrack = track
				mode = "LocalTrack"
			end
		else
			-- Roblox replicates AnimationTracks played by the owning player's Animator.
			-- Avoid double-playing on remote clients; fall back to procedural if none arrives.
			mode = "ReplicatedTrack"
		end
	else
		-- Custom procedural emote: register a native KeyframeSequence clip locally on each client
		-- so it plays directly through Roblox's Animator (Action2 priority, clean override of Idle).
		local localClipId = getOrRegisterProceduralClip(emoteDef.Id, joints.IsR15)
		if localClipId then
			local track = loadAndPlayTrack(humanoid, localClipId, emoteDef)
			if track then
				animTrack = track
				mode = "LocalTrack"
			end
		end
	end

	local session: AnimatorSession = {
		UserId = userId,
		Character = character,
		Humanoid = humanoid,
		EmoteDef = emoteDef,
		Joints = joints,
		Mode = mode,
		AnimTrack = animTrack,
		VerifyThread = nil,
		StartedAt = os.clock(),
		Weight = 0,
		Stopping = false,
		StopClock = 0,
		StopWeight = 0,
		LastElapsed = 0,
	}

	if mode == "LocalTrack" and animTrack then
		local fallbackId = resolveFallbackAnimationId(emoteDef, joints.IsR15)
		if fallbackId and fallbackId ~= animId then
			verifyThread = task.delay(1.0, function()
				if activeSessions[userId] ~= session or session.Stopping then
					return
				end
				if animTrack and animTrack.Length <= 0 then
					pcall(function()
						animTrack:Stop(0.08)
						animTrack:Destroy()
					end)
					session.AnimTrack = nil

					local fallbackTrack = loadAndPlayTrack(humanoid, fallbackId, emoteDef)
					if fallbackTrack then
						session.AnimTrack = fallbackTrack
						session.Mode = "LocalTrack"
						return
					end

					session.Mode = "Procedural"
				end
			end)
			session.VerifyThread = verifyThread
		end
	elseif mode == "ReplicatedTrack" then
		verifyThread = task.delay(0.45, function()
			if activeSessions[userId] ~= session or session.Stopping then
				return
			end
			local animator = humanoid:FindFirstChildOfClass("Animator")
			local hasReplicatedAction = false
			if animator then
				for _, playing in ipairs(animator:GetPlayingAnimationTracks()) do
					if playing.Priority == Enum.AnimationPriority.Action2 or playing.Priority == Enum.AnimationPriority.Action then
						hasReplicatedAction = true
						break
					end
				end
			end
			if not hasReplicatedAction then
				session.Mode = "Procedural"
			end
		end)
		session.VerifyThread = verifyThread
	end

	activeSessions[userId] = session
end

function EmoteAnimator.Stop(userId: number, immediate: boolean?)
	local session = activeSessions[userId]
	if not session then
		return
	end
	activeSessions[userId] = nil

	if session.VerifyThread then
		pcall(task.cancel, session.VerifyThread)
		session.VerifyThread = nil
	end

	if session.AnimTrack then
		local fadeOut = if immediate then 0.08 else session.EmoteDef.BlendOutSeconds
		local track = session.AnimTrack
		session.AnimTrack = nil
		pcall(function()
			track:Stop(fadeOut)
		end)
		task.delay(fadeOut + 0.1, function()
			pcall(function()
				track:Destroy()
			end)
		end)
	end

	if not immediate and session.Mode == "Procedural" and session.Weight > 0.02 and session.Character.Parent then
		session.Stopping = true
		session.StopClock = os.clock()
		session.StopWeight = session.Weight
		table.insert(fadingSessions, session)
	end
end

function EmoteAnimator.HasActiveOrFading(): boolean
	if next(activeSessions) ~= nil then
		return true
	end
	return #fadingSessions > 0
end

function EmoteAnimator.Step()
	local now = os.clock()

	-- 1. Step active sessions
	for userId, session in pairs(activeSessions) do
		if not session.Character.Parent or not session.Humanoid.Parent or session.Humanoid.Health <= 0 then
			EmoteAnimator.Stop(userId, true)
		elseif session.Mode == "Procedural" then
			local elapsed = now - session.StartedAt
			session.LastElapsed = elapsed
			local blendIn = math.max(0.01, session.EmoteDef.BlendInSeconds)
			local weight = smoothstep(elapsed / blendIn)
			session.Weight = weight
			local pose = evaluatePose(session.EmoteDef.Id, session.Joints.IsR15, elapsed)
			applyPose(session.Joints, pose, weight)
		end
	end

	-- 2. Step smooth blend-out sessions
	for i = #fadingSessions, 1, -1 do
		local session = fadingSessions[i]
		if not session.Character.Parent or not session.Humanoid.Parent or session.Humanoid.Health <= 0 then
			table.remove(fadingSessions, i)
		else
			local blendOut = math.max(0.01, session.EmoteDef.BlendOutSeconds)
			local t = (now - session.StopClock) / blendOut
			if t >= 1 then
				table.remove(fadingSessions, i)
			else
				local weight = session.StopWeight * (1 - smoothstep(t))
				local elapsed = now - session.StartedAt
				local pose = evaluatePose(session.EmoteDef.Id, session.Joints.IsR15, elapsed)
				applyPose(session.Joints, pose, weight)
			end
		end
	end
end

return EmoteAnimator
