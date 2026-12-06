--!strict
--[[
	NPCAnimationController.luau
	Client-side procedural idle life, periodic eye blinking, player head-tracking,
	and live staged anticipation animations for all Santa Squad NPCs.
	All joint animations compose exclusively on Weld.C1 so they never fight
	server-side Weld.C0 tweens in NPCService.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local NPCRigBuilder = require(Shared:WaitForChild("Util"):WaitForChild("NPCRigBuilder"))

local ANIMATION_RANGE_STUDS = 75
local HEAD_TRACK_RANGE_STUDS = 22
local HEAD_YAW_MAX_RAD = math.rad(35)
local HEAD_PITCH_MAX_RAD = math.rad(14)

local BLINK_MIN_INTERVAL = 2.6
local BLINK_MAX_INTERVAL = 5.5
local BLINK_DURATION = 0.12

local VALID_FACE_STATES: { [string]: Types.NPCFaceState } = {
	Idle = "Idle",
	Happy = "Happy",
	Shocked = "Shocked",
	EvilGrin = "EvilGrin",
	Crying = "Crying",
	Nervous = "Nervous",
	Excited = "Excited",
}

type TrackedNPCAnim = {
	Model: Model,
	RootPart: BasePart,
	Head: BasePart,
	NeckWeld: Weld?,
	LeftShoulderWeld: Weld?,
	RightShoulderWeld: Weld?,
	LeftHipWeld: Weld?,
	RightHipWeld: Weld?,
	Scale: number,
	Phase: number,
	NextBlinkTime: number,
	BlinkEndTime: number,
	IsBlinking: boolean,
	CurrentHeadYaw: number,
	CurrentHeadPitch: number,
	CurrentFaceState: Types.NPCFaceState,
	AttrConns: { RBXScriptConnection },
}

local NPCAnimationController = {}
local trackedNPCs: { [Model]: TrackedNPCAnim } = {}
local pendingTrack: { [Model]: boolean } = {}
local isStarted = false

local function randRange(minVal: number, maxVal: number): number
	return minVal + math.random() * (maxVal - minVal)
end

local function applyFaceState(npcModel: Model, state: Types.NPCFaceState)
	local builder = NPCRigBuilder :: any
	if type(builder) == "table" and type(builder.ApplyFaceState) == "function" then
		builder.ApplyFaceState(npcModel, state)
	end
end

local function setEyeBlink(npcModel: Model, isBlinking: boolean)
	local builder = NPCRigBuilder :: any
	if type(builder) == "table" and type(builder.SetEyeBlink) == "function" then
		builder.SetEyeBlink(npcModel, isBlinking)
	end
end

local function readFaceStateAttribute(npcModel: Model, fallback: Types.NPCFaceState): Types.NPCFaceState
	local raw = npcModel:GetAttribute("FaceState")
	if type(raw) == "string" then
		local valid = VALID_FACE_STATES[raw]
		if valid then
			return valid :: Types.NPCFaceState
		end
	end
	return fallback
end

local function computeEffectiveFaceState(npcModel: Model): Types.NPCFaceState
	local isResolved = npcModel:GetAttribute("IsResolved") == true
	if isResolved then
		return readFaceStateAttribute(npcModel, "Idle")
	end

	local inActionBy = npcModel:GetAttribute("InActionBy")
	if inActionBy ~= nil then
		local stagedCategory = npcModel:GetAttribute("StagedCategory")
		local fallback: Types.NPCFaceState = if stagedCategory == "Gift"
			then "Excited"
			elseif stagedCategory == "Punishment" then "Nervous"
			else "Idle"
		return readFaceStateAttribute(npcModel, fallback)
	end

	local promptFocused = npcModel:GetAttribute("PromptFocused") == true
	if promptFocused then
		local disguised = npcModel:GetAttribute("Disguised") == true
		if disguised then
			return "Idle"
		end
		local reputation = npcModel:GetAttribute("Reputation")
		if reputation == "Bad" then
			return "Nervous"
		end
		return "Excited"
	end

	return "Idle"
end

local function refreshFaceState(record: TrackedNPCAnim, force: boolean?)
	local newState: Types.NPCFaceState = computeEffectiveFaceState(record.Model) :: any
	if force or newState ~= record.CurrentFaceState then
		record.CurrentFaceState = newState
		applyFaceState(record.Model, newState)
		if (newState == "Crying" or newState == "Shocked") and record.IsBlinking then
			record.IsBlinking = false
			setEyeBlink(record.Model, false)
		end
	end
end

local function untrackNPC(npcModel: Model)
	pendingTrack[npcModel] = nil
	local record = trackedNPCs[npcModel]
	if not record then
		return
	end
	trackedNPCs[npcModel] = nil

	for _, conn in ipairs(record.AttrConns) do
		conn:Disconnect()
	end
	table.clear(record.AttrConns)
end

local function trackNPC(npcModel: Model)
	if trackedNPCs[npcModel] or pendingTrack[npcModel] then
		return
	end
	pendingTrack[npcModel] = true

	local rootInst = npcModel.PrimaryPart or npcModel:WaitForChild("HumanoidRootPart", 5)
	local headInst = npcModel:WaitForChild("Head", 5)
	pendingTrack[npcModel] = nil

	if not npcModel.Parent or trackedNPCs[npcModel] then
		return
	end
	if not rootInst or not rootInst:IsA("BasePart") or not headInst or not headInst:IsA("BasePart") then
		return
	end

	local neckWeldInst = rootInst:FindFirstChild("NeckWeld")
	local leftShoulderInst = rootInst:FindFirstChild("LeftShoulderWeld")
	local rightShoulderInst = rootInst:FindFirstChild("RightShoulderWeld")
	local leftHipInst = rootInst:FindFirstChild("LeftHipWeld")
	local rightHipInst = rootInst:FindFirstChild("RightHipWeld")

	local scaleAttr = npcModel:GetAttribute("RigScale")
	local scale = if type(scaleAttr) == "number" and scaleAttr > 0 then scaleAttr else 1.0
	local now = os.clock()

	local record: TrackedNPCAnim = {
		Model = npcModel,
		RootPart = rootInst,
		Head = headInst,
		NeckWeld = if neckWeldInst and neckWeldInst:IsA("Weld") then neckWeldInst else nil,
		LeftShoulderWeld = if leftShoulderInst and leftShoulderInst:IsA("Weld") then leftShoulderInst else nil,
		RightShoulderWeld = if rightShoulderInst and rightShoulderInst:IsA("Weld") then rightShoulderInst else nil,
		LeftHipWeld = if leftHipInst and leftHipInst:IsA("Weld") then leftHipInst else nil,
		RightHipWeld = if rightHipInst and rightHipInst:IsA("Weld") then rightHipInst else nil,
		Scale = scale,
		Phase = randRange(0, math.pi * 2),
		NextBlinkTime = now + randRange(BLINK_MIN_INTERVAL, BLINK_MAX_INTERVAL),
		BlinkEndTime = 0,
		IsBlinking = false,
		CurrentHeadYaw = 0,
		CurrentHeadPitch = 0,
		CurrentFaceState = "Idle",
		AttrConns = {},
	}
	trackedNPCs[npcModel] = record

	local watchedAttrs = {
		"IsResolved",
		"InActionBy",
		"FaceState",
		"PromptFocused",
		"Disguised",
		"Reputation",
		"StagedCategory",
	}

	for _, attrName in ipairs(watchedAttrs) do
		local conn = npcModel:GetAttributeChangedSignal(attrName):Connect(function()
			if not trackedNPCs[npcModel] or not npcModel.Parent then
				return
			end
			refreshFaceState(record, false)
		end)
		table.insert(record.AttrConns, conn)
	end

	-- Apply initial face state immediately
	refreshFaceState(record, true)
end

local function findNearestPlayerHeadTarget(npcPos: Vector3): Vector3?
	local closestPos: Vector3? = nil
	local closestDistSq = HEAD_TRACK_RANGE_STUDS * HEAD_TRACK_RANGE_STUDS

	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		if char then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local delta = hrp.Position - npcPos
				local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
				if distSq <= closestDistSq then
					closestDistSq = distSq
					local head = char:FindFirstChild("Head")
					if head and head:IsA("BasePart") then
						closestPos = head.Position
					else
						closestPos = hrp.Position + Vector3.new(0, 1.5, 0)
					end
				end
			end
		end
	end

	return closestPos
end

local function updateHeadTracking(record: TrackedNPCAnim, dt: number)
	local targetYaw = 0
	local targetPitch = 0

	local targetWorldPos = findNearestPlayerHeadTarget(record.RootPart.Position)
	if targetWorldPos then
		local localTarget = record.RootPart.CFrame:PointToObjectSpace(targetWorldPos)
		-- Only track players in front or to the sides so NPCs do not snap-twist their necks backward
		if localTarget.Z < 0.75 then
			local rawYaw = math.atan2(-localTarget.X, math.max(0.2, -localTarget.Z))
			local flatDist = math.sqrt(localTarget.X * localTarget.X + localTarget.Z * localTarget.Z)
			local headLocalY = localTarget.Y - (1.9 * record.Scale)
			local rawPitch = math.atan2(headLocalY, math.max(0.5, flatDist))

			targetYaw = math.clamp(rawYaw, -HEAD_YAW_MAX_RAD, HEAD_YAW_MAX_RAD)
			targetPitch = math.clamp(rawPitch, -HEAD_PITCH_MAX_RAD, HEAD_PITCH_MAX_RAD)
		end
	end

	local alpha = math.min(1, dt * 7.5)
	record.CurrentHeadYaw += (targetYaw - record.CurrentHeadYaw) * alpha
	record.CurrentHeadPitch += (targetPitch - record.CurrentHeadPitch) * alpha
end

local function updateBlinking(record: TrackedNPCAnim, now: number)
	local faceState = record.CurrentFaceState
	if faceState == "Crying" or faceState == "Shocked" then
		if record.IsBlinking then
			record.IsBlinking = false
			setEyeBlink(record.Model, false)
		end
		return
	end

	if record.IsBlinking then
		if now >= record.BlinkEndTime then
			record.IsBlinking = false
			setEyeBlink(record.Model, false)
			record.NextBlinkTime = now + randRange(BLINK_MIN_INTERVAL, BLINK_MAX_INTERVAL)
		end
	elseif now >= record.NextBlinkTime then
		record.IsBlinking = true
		record.BlinkEndTime = now + BLINK_DURATION
		setEyeBlink(record.Model, true)
	end
end

local function stepNPC(record: TrackedNPCAnim, now: number, dt: number, localRootPos: Vector3?)
	local model = record.Model
	if not model.Parent or not record.RootPart.Parent then
		untrackNPC(model)
		return
	end

	if not localRootPos then
		return
	end

	local distToLocal = (record.RootPart.Position - localRootPos).Magnitude
	if distToLocal > ANIMATION_RANGE_STUDS then
		return
	end

	-- Re-acquire welds if replicated late
	if not record.NeckWeld then
		local w = record.RootPart:FindFirstChild("NeckWeld")
		if w and w:IsA("Weld") then
			record.NeckWeld = w
		end
	end
	if not record.LeftShoulderWeld then
		local w = record.RootPart:FindFirstChild("LeftShoulderWeld")
		if w and w:IsA("Weld") then
			record.LeftShoulderWeld = w
		end
	end
	if not record.RightShoulderWeld then
		local w = record.RootPart:FindFirstChild("RightShoulderWeld")
		if w and w:IsA("Weld") then
			record.RightShoulderWeld = w
		end
	end
	if not record.LeftHipWeld then
		local w = record.RootPart:FindFirstChild("LeftHipWeld")
		if w and w:IsA("Weld") then
			record.LeftHipWeld = w
		end
	end
	if not record.RightHipWeld then
		local w = record.RootPart:FindFirstChild("RightHipWeld")
		if w and w:IsA("Weld") then
			record.RightHipWeld = w
		end
	end

	local isResolved = model:GetAttribute("IsResolved") == true
	if isResolved or not record.RootPart.Anchored then
		local resetAlpha = math.min(1, dt * 10)
		record.CurrentHeadYaw *= (1 - resetAlpha)
		record.CurrentHeadPitch *= (1 - resetAlpha)
		if record.NeckWeld then
			record.NeckWeld.C1 = record.NeckWeld.C1:Lerp(CFrame.identity, resetAlpha)
		end
		if record.LeftShoulderWeld then
			record.LeftShoulderWeld.C1 = record.LeftShoulderWeld.C1:Lerp(CFrame.identity, resetAlpha)
		end
		if record.RightShoulderWeld then
			record.RightShoulderWeld.C1 = record.RightShoulderWeld.C1:Lerp(CFrame.identity, resetAlpha)
		end
		if record.LeftHipWeld then
			record.LeftHipWeld.C1 = record.LeftHipWeld.C1:Lerp(CFrame.identity, resetAlpha)
		end
		if record.RightHipWeld then
			record.RightHipWeld.C1 = record.RightHipWeld.C1:Lerp(CFrame.identity, resetAlpha)
		end
		updateBlinking(record, now)
		return
	end

	local inActionBy = model:GetAttribute("InActionBy")
	local promptFocused = model:GetAttribute("PromptFocused") == true
	local disguised = model:GetAttribute("Disguised") == true
	local reputation = tostring(model:GetAttribute("Reputation") or "Good")
	local stagedCategory = model:GetAttribute("StagedCategory")

	updateBlinking(record, now)
	updateHeadTracking(record, dt)

	local scale = record.Scale
	local phase = record.Phase
	local lookC1 = (CFrame.Angles(0, record.CurrentHeadYaw, 0) * CFrame.Angles(record.CurrentHeadPitch, 0, 0)):Inverse()

	if promptFocused or inActionBy ~= nil then
		local isExcited = (stagedCategory == "Gift")
			or (promptFocused and inActionBy == nil and reputation == "Good" and not disguised)
		local isNervous = (stagedCategory == "Punishment")
			or (promptFocused and inActionBy == nil and reputation == "Bad" and not disguised)
		local isDisguisedAnticipation = promptFocused and disguised and inActionBy == nil

		if isExcited then
			-- Energetic happy bounce on head & shoulders
			local bounce = math.abs(math.sin(now * 9.5 + phase))
			local armWave = math.sin(now * 11.0 + phase)
			local headTarget = lookC1
				* CFrame.new(0, -bounce * 0.14 * scale, 0)
				* CFrame.Angles(-bounce * math.rad(7), 0, math.sin(now * 9.5 + phase) * math.rad(5))
			local leftArmTarget = CFrame.new(0, -bounce * 0.1 * scale, 0)
				* CFrame.Angles(math.rad(-22) + armWave * math.rad(16), 0, math.rad(-14) - bounce * math.rad(10))
			local rightArmTarget = CFrame.new(0, -bounce * 0.1 * scale, 0)
				* CFrame.Angles(math.rad(-22) - armWave * math.rad(16), 0, math.rad(14) + bounce * math.rad(10))

			local blend = math.min(1, dt * 16)
			if record.NeckWeld then
				record.NeckWeld.C1 = record.NeckWeld.C1:Lerp(headTarget, blend)
			end
			if record.LeftShoulderWeld then
				record.LeftShoulderWeld.C1 = record.LeftShoulderWeld.C1:Lerp(leftArmTarget, blend)
			end
			if record.RightShoulderWeld then
				record.RightShoulderWeld.C1 = record.RightShoulderWeld.C1:Lerp(rightArmTarget, blend)
			end
			-- Happy alternating tip-toe foot march when excited!
			local stepMarch = math.sin(now * 11.0 + phase)
			local leftLegTarget = CFrame.new(0, -math.max(0, stepMarch) * 0.14 * scale, 0)
				* CFrame.Angles(stepMarch * math.rad(14), 0, 0)
			local rightLegTarget = CFrame.new(0, -math.max(0, -stepMarch) * 0.14 * scale, 0)
				* CFrame.Angles(-stepMarch * math.rad(14), 0, 0)
			if record.LeftHipWeld then
				record.LeftHipWeld.C1 = record.LeftHipWeld.C1:Lerp(leftLegTarget, blend)
			end
			if record.RightHipWeld then
				record.RightHipWeld.C1 = record.RightHipWeld.C1:Lerp(rightLegTarget, blend)
			end
		elseif isNervous then
			-- Rapid nervous shiver, leaning slightly back, shoulders hunched up & knees knocking
			local shiverX = math.sin(now * 36 + phase) * 0.04 * scale
			local shiverRot = math.sin(now * 36 + phase) * math.rad(2.5)
			local headTarget = lookC1
				* CFrame.new(shiverX, 0.04 * scale, -0.14)
				* CFrame.Angles(math.rad(-6), 0, shiverRot)
			local leftArmTarget = CFrame.new(shiverX * 0.7, -0.16 * scale, -0.1)
				* CFrame.Angles(math.rad(-28), 0, math.rad(12))
			local rightArmTarget = CFrame.new(shiverX * 0.7, -0.16 * scale, -0.1)
				* CFrame.Angles(math.rad(-28), 0, math.rad(-12))
			local kneeKnock = math.sin(now * 32 + phase) * math.rad(6)
			local leftLegTarget = CFrame.Angles(math.rad(6), 0, math.rad(-5) + kneeKnock)
			local rightLegTarget = CFrame.Angles(math.rad(6), 0, math.rad(5) - kneeKnock)

			local blend = math.min(1, dt * 20)
			if record.NeckWeld then
				record.NeckWeld.C1 = record.NeckWeld.C1:Lerp(headTarget, blend)
			end
			if record.LeftShoulderWeld then
				record.LeftShoulderWeld.C1 = record.LeftShoulderWeld.C1:Lerp(leftArmTarget, blend)
			end
			if record.RightShoulderWeld then
				record.RightShoulderWeld.C1 = record.RightShoulderWeld.C1:Lerp(rightArmTarget, blend)
			end
			if record.LeftHipWeld then
				record.LeftHipWeld.C1 = record.LeftHipWeld.C1:Lerp(leftLegTarget, blend)
			end
			if record.RightHipWeld then
				record.RightHipWeld.C1 = record.RightHipWeld.C1:Lerp(rightLegTarget, blend)
			end
		elseif isDisguisedAnticipation then
			-- Exaggerated innocent head-tilt while watching the player
			local tilt = math.sin(now * 2.2 + phase) * math.rad(12)
			local sway = math.sin(now * 2.2 + phase) * math.rad(6)
			local headTarget = lookC1 * CFrame.Angles(0, 0, tilt)
			local leftArmTarget = CFrame.Angles(sway, 0, math.rad(-4))
			local rightArmTarget = CFrame.Angles(-sway, 0, math.rad(4))

			local blend = math.min(1, dt * 10)
			if record.NeckWeld then
				record.NeckWeld.C1 = record.NeckWeld.C1:Lerp(headTarget, blend)
			end
			if record.LeftShoulderWeld then
				record.LeftShoulderWeld.C1 = record.LeftShoulderWeld.C1:Lerp(leftArmTarget, blend)
			end
			if record.RightShoulderWeld then
				record.RightShoulderWeld.C1 = record.RightShoulderWeld.C1:Lerp(rightArmTarget, blend)
			end
			if record.LeftHipWeld then
				record.LeftHipWeld.C1 = record.LeftHipWeld.C1:Lerp(CFrame.identity, blend)
			end
			if record.RightHipWeld then
				record.RightHipWeld.C1 = record.RightHipWeld.C1:Lerp(CFrame.identity, blend)
			end
		end

		return
	end

	-- Idle Animation (unresolved, not in action, not prompt-focused)
	local personality = tostring(model:GetAttribute("Personality") or "")
	local breathSpeed = 2.2
	local breathAmp = 0.035
	local armAmp = math.rad(5.5)
	local headTiltAmp = math.rad(2.5)

	if personality == "Over-Caffeinated" then
		breathSpeed = 6.5
		breathAmp = 0.06
		armAmp = math.rad(10)
		headTiltAmp = math.rad(4.5)
	elseif personality == "Sleepwalking Philosopher" then
		breathSpeed = 1.1
		breathAmp = 0.045
		armAmp = math.rad(7.5)
		headTiltAmp = math.rad(6.5)
	end

	local breath = math.sin(now * breathSpeed + phase)
	local sway = math.sin(now * (breathSpeed * 0.72) + phase + 0.8)

	local headTarget = lookC1
		* CFrame.new(0, -breath * breathAmp * scale, 0)
		* CFrame.Angles(-breath * math.rad(2.2), 0, sway * headTiltAmp)
	local leftArmTarget = CFrame.new(0, -breath * (breathAmp * 0.5) * scale, 0)
		* CFrame.Angles(sway * armAmp, 0, math.rad(-2.5) - breath * math.rad(2))
	local rightArmTarget = CFrame.new(0, -breath * (breathAmp * 0.5) * scale, 0)
		* CFrame.Angles(-sway * armAmp, 0, math.rad(2.5) + breath * math.rad(2))

	local blend = math.min(1, dt * 10)
	if record.NeckWeld then
		record.NeckWeld.C1 = record.NeckWeld.C1:Lerp(headTarget, blend)
	end
	if record.LeftShoulderWeld then
		record.LeftShoulderWeld.C1 = record.LeftShoulderWeld.C1:Lerp(leftArmTarget, blend)
	end
	if record.RightShoulderWeld then
		record.RightShoulderWeld.C1 = record.RightShoulderWeld.C1:Lerp(rightArmTarget, blend)
	end

	-- Personality-coupled subtle lower-body foot tap / weight shift
	local footTapAmp = if personality == "Over-Caffeinated"
		then math.rad(11)
		elseif personality == "Competitive Caroler" or personality == "Dramatic Opera Singer" then math.rad(6)
		else math.rad(2.2)
	local tapWave = math.max(0, math.sin(now * (breathSpeed * 1.6) + phase))
	local leftHipIdle = CFrame.Angles(sway * math.rad(2), 0, 0)
	local rightHipIdle = CFrame.Angles(-tapWave * footTapAmp, 0, 0)
	if record.LeftHipWeld then
		record.LeftHipWeld.C1 = record.LeftHipWeld.C1:Lerp(leftHipIdle, blend)
	end
	if record.RightHipWeld then
		record.RightHipWeld.C1 = record.RightHipWeld.C1:Lerp(rightHipIdle, blend)
	end
end

function NPCAnimationController:Init()
	-- Synchronous setup hook; runtime tracking begins in :Start()
end

function NPCAnimationController:Start()
	if isStarted then
		return
	end
	isStarted = true

	-- Initial scan for existing NPC rigs
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Model") and desc:GetAttribute("IsSantaSquadNPC") == true then
			task.spawn(trackNPC, desc)
		end
	end

	-- Track newly spawned or streamed-in NPC rigs
	Workspace.DescendantAdded:Connect(function(desc: Instance)
		if desc:IsA("Model") then
			task.defer(function()
				if desc.Parent and desc:GetAttribute("IsSantaSquadNPC") == true then
					task.spawn(trackNPC, desc)
				end
			end)
		end
	end)

	-- Clean up connections and speech bubbles when NPCs are removed
	Workspace.DescendantRemoving:Connect(function(desc: Instance)
		if desc:IsA("Model") and trackedNPCs[desc] then
			untrackNPC(desc)
		end
	end)

	RunService.RenderStepped:Connect(function(dt: number)
		local character = LocalPlayer.Character
		local localRootInst = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local localRootPos: Vector3? = if localRootInst and localRootInst:IsA("BasePart")
			then localRootInst.Position
			else nil

		local now = os.clock()
		local clampedDt = math.min(dt, 0.1)

		for _, record in pairs(trackedNPCs) do
			stepNPC(record, now, clampedDt, localRootPos)
		end
	end)
end

return NPCAnimationController
