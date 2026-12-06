--!strict
--[[
	MatchService.luau
	Manages the core Neighborhood round lifecycle:
	- Instancing the Neighborhood map & spawning seeded NPCs across all houses
	- Spawning difficulty hazards (Awake Roaming Parents & Barking Guard Dogs on Normal/Hard)
	- Simultaneous multi-house completion tracking & roof beacon updates
	- Round timer, win/timeout transitions, reward payout via ScoreService & DataService,
	  and returning the party to the Main Lobby.
]]

local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))
local HouseConfig = require(Shared:WaitForChild("Config"):WaitForChild("HouseConfig"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))
local BusRemovalRigBuilder = require(Shared:WaitForChild("Util"):WaitForChild("BusRemovalRigBuilder"))

local DataService = require(script.Parent.DataService)
local MonetizationService = require(script.Parent.MonetizationService)
local ScoreService = require(script.Parent.ScoreService)
local ShopService = require(script.Parent.ShopService)
local NPCService = require(script.Parent.NPCService)
local HouseService = require(script.Parent.HouseService)

type HouseProgress = {
	HouseInfo: Types.BuiltHouse,
	ArchetypeName: string,
	TotalNPCs: number,
	ResolvedNPCs: number,
	IsCompleted: boolean,
}

type PlayerContributionStats = {
	UserId: number,
	DisplayName: string,
	ResolvedCount: number,
	CorrectCount: number,
	ChaosGenerated: number,
}

type ActiveMatch = {
	MatchId: string,
	ArenaIndex: number,
	Players: { Player },
	Config: Types.MatchConfig,
	State: Types.MatchState,
	Neighborhood: WorldBuilder.BuiltNeighborhood,
	HousesById: { [string]: HouseProgress },
	PlayerStats: { [number]: PlayerContributionStats },
	HazardThreads: { thread },
	LastStrikeClock: number,
	IntroCutsceneThread: thread?,
	IntroSkippedBy: { [number]: boolean },
	OutroCleanupThread: thread?,
	TimeFreezeUsed: boolean,
	VIPFreeBusPassUsedBy: { [number]: boolean },
}

export type OnTutorialNPCResolvedCallback = (
	matchId: string,
	actor: Player,
	npcData: Types.NPCData,
	evaluation: Types.ActionEvaluation
) -> ()

export type OnTutorialLeaveCallback = (player: Player) -> ()
export type OnReturnPlayersToLobbyCallback = (players: { Player }) -> ()

local MatchService = {}
local activeMatches: { [string]: ActiveMatch } = {}
local playerToMatchId: { [number]: string } = {}
local lobbySpawnCFrame = CFrame.new(0, 6, 38)
local nextArenaIndex = 1
local freedArenaIndices: { number } = {}
local isServiceStarted = false
local onTutorialNPCResolvedCallback: OnTutorialNPCResolvedCallback? = nil
local onTutorialLeaveCallback: OnTutorialLeaveCallback? = nil
local onReturnPlayersToLobbyCallback: OnReturnPlayersToLobbyCallback? = nil

function MatchService:SetOnTutorialNPCResolvedCallback(callback: OnTutorialNPCResolvedCallback)
	onTutorialNPCResolvedCallback = callback
end

function MatchService:SetOnTutorialLeaveCallback(callback: OnTutorialLeaveCallback)
	onTutorialLeaveCallback = callback
end

function MatchService:SetOnReturnPlayersToLobbyCallback(callback: OnReturnPlayersToLobbyCallback)
	onReturnPlayersToLobbyCallback = callback
end

local function allocateArenaIndex(): number
	if #freedArenaIndices > 0 then
		return table.remove(freedArenaIndices) :: number
	end
	local idx = nextArenaIndex
	nextArenaIndex += 1
	return idx
end

local function cancelHazardThreads(match: ActiveMatch)
	local currentThread = coroutine.running()
	for _, thread in ipairs(match.HazardThreads) do
		if thread ~= currentThread then
			task.cancel(thread)
		end
	end
	table.clear(match.HazardThreads)
end

local function cleanupMatchArena(matchId: string, match: ActiveMatch)
	local currentThread = coroutine.running()
	if match.IntroCutsceneThread and match.IntroCutsceneThread ~= currentThread then
		task.cancel(match.IntroCutsceneThread)
	end
	match.IntroCutsceneThread = nil
	if match.OutroCleanupThread and match.OutroCleanupThread ~= currentThread then
		task.cancel(match.OutroCleanupThread)
	end
	match.OutroCleanupThread = nil

	cancelHazardThreads(match)
	for _, player in ipairs(match.Players) do
		if player and player.Parent then
			HouseService:ClearPlayerState(player)
		end
	end
	HouseService:CleanupMatch(matchId)
	NPCService:CleanupMatchNPCs(matchId)
	if match.Neighborhood.Model and match.Neighborhood.Model.Parent then
		match.Neighborhood.Model:Destroy()
	end
	activeMatches[matchId] = nil
	table.insert(freedArenaIndices, match.ArenaIndex)
end

local function getLevelDisplayName(levelId: string): string
	local levelDef = GameConfig.Levels[levelId]
	return if levelDef then levelDef.DisplayName else levelId
end

local function computeCutsceneOutcome(state: Types.MatchState, reward: Types.RewardResult): Types.CutsceneOutcome
	if state.Status == "Failed" then
		return "BustedFailed" :: Types.CutsceneOutcome
	end

	local correctCount = state.NiceDeedsHonored + state.NaughtyPunishmentsDealt
	local totalJudged = math.max(1, correctCount + state.WrongActionsCount)
	local accuracy = correctCount / totalJudged

	if reward.Grade == "CHAOS" or accuracy < GameConfig.Cutscenes.OrderVictoryAccuracyThreshold then
		return "ChaosEnding" :: Types.CutsceneOutcome
	end
	return "OrderVictory" :: Types.CutsceneOutcome
end

local function teleportPlayer(player: Player, targetCFrame: CFrame)
	local character = player.Character
	if not character then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if hrp then
		if humanoid then
			humanoid.Sit = false
		end
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.CFrame = targetCFrame
	end
end

local function emitBarkShockwave(originPos: Vector3, parent: Instance)
	local ring = Instance.new("Part")
	ring.Name = "DogBarkShockwave"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.25, 3, 3)
	ring.Color = Color3.fromRGB(255, 75, 55)
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.25
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CFrame = CFrame.new(originPos) * CFrame.Angles(0, 0, math.rad(90))
	ring.Parent = parent

	TweenService:Create(
		ring,
		TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.25, 18, 18), Transparency = 1 }
	):Play()
	Debris:AddItem(ring, 0.5)
end

local function isPositionInsideAnyHouse(match: ActiveMatch, worldPos: Vector3): boolean
	for _, house in ipairs(match.Neighborhood.Houses) do
		local houseModel = house.Model
		local def = HouseConfig.GetArchetype(house.ArchetypeId)
		if houseModel and houseModel.Parent and def then
			local originCF = house.HouseCFrame or houseModel:GetPivot()
			local localPos = originCF:PointToObjectSpace(worldPos)
			local halfW = (def.FootprintWidth * 0.5) - 0.75
			local halfD = (def.FootprintDepth * 0.5) - 0.75
			local minY = if def.HasBasement then -13.5 else 0.2
			local maxY = if def.HasSecondFloor then 27.2 else 13.2
			if
				math.abs(localPos.X) <= halfW
				and math.abs(localPos.Z) <= halfD
				and localPos.Y >= minY
				and localPos.Y <= maxY
			then
				return true
			end
		end
	end
	return false
end

local function createBonusObjective(seed: number, totalHouses: number): Types.BonusObjectiveState
	local rng = Random.new(seed + 419)
	local roll = rng:NextInteger(1, 4)
	if roll == 1 then
		local target = math.max(2, math.min(4, totalHouses - 1))
		return {
			Id = "ChimneySpecialist",
			Icon = "🧱",
			ShortText = string.format("%d Chimney Drops", target),
			Progress = 0,
			Target = target,
			RewardCandyCanes = 45,
			Completed = false,
		}
	elseif roll == 2 then
		return {
			Id = "ZeroStrikes",
			Icon = "🔔",
			ShortText = "Finish w/ 0 Strikes",
			Progress = 1,
			Target = 1,
			RewardCandyCanes = 55,
			Completed = false,
		}
	elseif roll == 3 then
		return {
			Id = "SpeedySleigh",
			Icon = "⚡",
			ShortText = "Clear w/ 50s+ Left",
			Progress = 0,
			Target = 50,
			RewardCandyCanes = 50,
			Completed = false,
		}
	else
		return {
			Id = "LoudParty",
			Icon = "🎷",
			ShortText = "2 Loud Actions",
			Progress = 0,
			Target = 2,
			RewardCandyCanes = 45,
			Completed = false,
		}
	end
end

local function computeSquadMVP(match: ActiveMatch): { Types.PlayerMatchContribution }
	local list: { PlayerContributionStats } = {}
	for _, stats in pairs(match.PlayerStats) do
		if stats.ResolvedCount > 0 or stats.ChaosGenerated > 0 then
			table.insert(list, stats)
		end
	end
	if #list == 0 then
		for _, plr in ipairs(match.Players) do
			table.insert(list, {
				UserId = plr.UserId,
				DisplayName = plr.DisplayName,
				ResolvedCount = 0,
				CorrectCount = 0,
				ChaosGenerated = 0,
			})
		end
	end
	table.sort(list, function(a, b)
		if a.ResolvedCount ~= b.ResolvedCount then
			return a.ResolvedCount > b.ResolvedCount
		end
		return a.CorrectCount > b.CorrectCount
	end)

	local topChaosUserId: number? = nil
	local maxChaos = 99
	for _, s in ipairs(list) do
		if s.ChaosGenerated > maxChaos then
			maxChaos = s.ChaosGenerated
			topChaosUserId = s.UserId
		end
	end

	local results: { Types.PlayerMatchContribution } = {}
	for idx, s in ipairs(list) do
		local badge = "🧝 Squad Elf"
		if idx == 1 and s.ResolvedCount > 0 then
			badge = "🏆 MVP Elf"
		elseif s.UserId == topChaosUserId then
			badge = "🔥 Chaos Gremlin"
		elseif s.ResolvedCount > 0 and s.CorrectCount == s.ResolvedCount then
			badge = "🎯 Sharp Judge"
		end
		table.insert(results, {
			UserId = s.UserId,
			DisplayName = s.DisplayName,
			ResolvedCount = s.ResolvedCount,
			CorrectCount = s.CorrectCount,
			ChaosGenerated = s.ChaosGenerated,
			AwardBadge = badge,
		})
	end
	return results
end

--[[
	Adds noise to an active match's Noise Meter (0-100).
	When NoiseLevel reaches 100, triggers a Noise Strike (up to 3), resets the meter,
	and fails the match immediately on the 3rd strike.
]]
function MatchService:AddNoise(matchId: string, actor: Player?, noiseDelta: number, reason: string)
	local match = activeMatches[matchId]
	if not match or match.State.Status ~= "Active" then
		return
	end
	if noiseDelta <= 0 then
		return
	end

	local now = os.clock()
	if (now - match.LastStrikeClock) < GameConfig.Noise.StrikeGraceSeconds then
		return
	end

	-- Silent Night Cloak (Robux Perk): cuts all noise generated by this player by 50%
	if actor and DataService:HasEquippedPerk(actor, "SilentNightCloak") then
		noiseDelta = math.max(1, math.floor(noiseDelta * 0.5))
	end

	local state = match.State
	state.NoiseLevel = math.clamp(state.NoiseLevel + noiseDelta, 0, state.MaxNoiseLevel)

	local strikeTriggered = false
	if state.NoiseLevel >= state.MaxNoiseLevel then
		strikeTriggered = true
		state.NoiseStrikes += 1
		state.NoiseLevel = 0
		match.LastStrikeClock = now
	end

	local alertPayload: Types.NoiseAlertPayload = {
		NoiseLevel = math.floor(state.NoiseLevel + 0.5),
		MaxNoiseLevel = state.MaxNoiseLevel,
		NoiseDelta = math.floor(noiseDelta + 0.5),
		NoiseStrikes = state.NoiseStrikes,
		MaxNoiseStrikes = state.MaxNoiseStrikes,
		StrikeTriggered = strikeTriggered,
		Reason = reason,
		ActorName = if actor then actor.DisplayName else nil,
	}

	if strikeTriggered or noiseDelta >= 12 then
		Network.FireClients("NoiseAlert", match.Players, alertPayload)
	end
	Network.FireClients("MatchStateUpdated", match.Players, state, match.Config)

	if strikeTriggered and state.NoiseStrikes >= state.MaxNoiseStrikes then
		if match.Config.IsTutorial then
			-- Tutorial safety net: demonstrate the full 3-strike warning without failing the mission
			state.NoiseStrikes = 0
			Network.FireClients("MatchStateUpdated", match.Players, state, match.Config)
		else
			state.FailureReason = string.format(
				"Woke up the neighborhood! (%d/%d Noise Strikes — %s)",
				state.NoiseStrikes,
				state.MaxNoiseStrikes,
				reason
			)
			local matchSvc: any = MatchService
			matchSvc:EndMatch(matchId, "Failed")
		end
	end
end

local function isPlayerMemberOfMatch(match: ActiveMatch, player: Player): boolean
	for _, member in ipairs(match.Players) do
		if member == player then
			return true
		end
	end
	return false
end

--[[
	Runs the 4-phase comedic 3D Bus + 3-Crew extraction animation to remove an Awake Parent patrol:
	1. Express Bus drives down the street and brakes beside the shocked parent
	2. Side door slides open and 3 crew members jog out to surround the parent
	3. Crew hoists the flailing parent and carries them into the bus, then boards
	4. Door closes and the bus accelerates away down the street before cleaning up
]]
local function playPatrolBusRemovalSequence(
	match: ActiveMatch,
	parentRig: Model,
	parentRoot: BasePart,
	leftHip: Weld?,
	rightHip: Weld?,
	leftShoulder: Weld?,
	rightShoulder: Weld?,
	statusLabel: TextLabel?
)
	local neighborhoodModel = match.Neighborhood.Model
	if not neighborhoodModel or not neighborhoodModel.Parent or not parentRig.Parent or not parentRoot.Parent then
		return
	end

	local baseOrigin = match.Neighborhood.BaseOrigin
	local roadSurfaceY = baseOrigin.Y + 0.3
	local crewY = roadSurfaceY + 3.05

	local parentPos = parentRoot.Position
	local doorSide = if parentPos.X <= baseOrigin.X then -1 else 1
	local busX = if doorSide == -1
		then math.clamp(parentPos.X + 9.6, baseOrigin.X - 6, baseOrigin.X + 11)
		else math.clamp(parentPos.X - 9.6, baseOrigin.X - 11, baseOrigin.X + 6)

	local bus = BusRemovalRigBuilder.BuildBusRig(neighborhoodModel, CFrame.new(busX, roadSurfaceY + 3.6, parentPos.Z + 115), doorSide)
	local busY = roadSurfaceY + bus.RootHeightAboveRoad

	-- Align the minivan's sliding side door directly opposite the patrol's Z position
	local stopZ = parentPos.Z - bus.DoorLocalZ
	local startZ = stopZ + 115
	local departZ = stopZ - 135
	bus.Root.CFrame = CFrame.new(busX, busY, startZ)
	local wheelSpin = 0

	if statusLabel and statusLabel.Parent then
		statusLabel.Text = "😱 WAIT—WHAT IS THAT VAN?!"
		statusLabel.BackgroundColor3 = Color3.fromRGB(235, 115, 30)
	end

	-- Turn the parent toward the bus and raise arms in surprise
	local faceBusTarget = Vector3.new(busX, parentPos.Y, parentPos.Z)
	if (faceBusTarget - parentPos).Magnitude > 0.1 then
		parentRoot.CFrame = CFrame.lookAt(parentPos, faceBusTarget)
	end
	if leftHip then
		leftHip.C0 = CFrame.new(-0.52, -2.05, 0)
	end
	if rightHip then
		rightHip.C0 = CFrame.new(0.52, -2.05, 0)
	end
	if leftShoulder then
		leftShoulder.C0 = CFrame.new(-1.5, 0.45, -0.25) * CFrame.Angles(math.rad(145), 0, math.rad(-18))
	end
	if rightShoulder then
		rightShoulder.C0 = CFrame.new(1.5, 0.45, -0.25) * CFrame.Angles(math.rad(145), 0, math.rad(18))
	end

	-- PHASE 1: Bus drives in and brakes beside the patrol (1.6s)
	local driveInDuration = 1.6
	local elapsed = 0
	local prevZ = startZ
	while elapsed < driveInDuration do
		if not bus.Root.Parent or not neighborhoodModel.Parent then
			return
		end
		local dt = task.wait(0.03)
		elapsed = math.min(driveInDuration, elapsed + dt)
		local alpha = elapsed / driveInDuration
		local eased = 1 - (1 - alpha) ^ 3
		local currentZ = startZ + (stopZ - startZ) * eased
		local deltaZ = prevZ - currentZ
		prevZ = currentZ

		-- Subtle brake nose-dip near the end of the stop
		local brakePitch = if alpha > 0.72 then -math.sin(((alpha - 0.72) / 0.28) * math.pi) * math.rad(2.2) else 0
		bus.Root.CFrame = CFrame.new(busX, busY, currentZ) * CFrame.Angles(brakePitch, 0, 0)

		wheelSpin -= deltaZ / bus.WheelRadius
		BusRemovalRigBuilder.SetBusWheelSpin(bus, wheelSpin)
	end
	bus.Root.CFrame = CFrame.new(busX, busY, stopZ)

	-- PHASE 2: Sliding door opens & 3 army crew members exit and surround the patrol (1.3s)
	local doorWorldZ = stopZ + bus.DoorLocalZ
	local doorWorldPos = Vector3.new(busX + bus.DoorLocalX, crewY, doorWorldZ)
	local doorStepPos = Vector3.new(busX + bus.DoorLocalX + doorSide * 1.9, crewY, doorWorldZ)

	local crewTargets = {
		Vector3.new(parentPos.X, crewY, parentPos.Z - 2.6),
		Vector3.new(parentPos.X, crewY, parentPos.Z + 2.6),
		Vector3.new(parentPos.X + doorSide * 2.3, crewY, parentPos.Z),
	}

	local doorOpenDuration = 0.35
	elapsed = 0
	while elapsed < doorOpenDuration do
		if not bus.Root.Parent then
			return
		end
		elapsed = math.min(doorOpenDuration, elapsed + task.wait(0.03))
		BusRemovalRigBuilder.SetBusDoorOpen(bus, elapsed / doorOpenDuration)
	end
	BusRemovalRigBuilder.SetBusDoorOpen(bus, 1)

	local crewList: { BusRemovalRigBuilder.BusCrewRig } = {}
	for idx = 1, 3 do
		local crew = BusRemovalRigBuilder.BuildCrewMemberRig(
			"BusCrew_" .. tostring(idx),
			idx,
			CFrame.lookAt(doorWorldPos, crewTargets[idx]),
			bus.Model
		)
		table.insert(crewList, crew)
	end

	local approachDuration = 1.05
	elapsed = 0
	while elapsed < approachDuration do
		if not bus.Root.Parent then
			return
		end
		local dt = task.wait(0.03)
		elapsed = math.min(approachDuration, elapsed + dt)

		for idx, crew in ipairs(crewList) do
			local delayOffset = (idx - 1) * 0.14
			local localAlpha = math.clamp((elapsed - delayOffset) / (approachDuration - 0.28), 0, 1)
			local pos: Vector3
			if localAlpha < 0.25 then
				pos = doorWorldPos:Lerp(doorStepPos, localAlpha / 0.25)
			else
				pos = doorStepPos:Lerp(crewTargets[idx], (localAlpha - 0.25) / 0.75)
			end
			local lookTarget = if localAlpha < 0.92 then crewTargets[idx] else Vector3.new(parentPos.X, crewY, parentPos.Z)
			if (lookTarget - pos).Magnitude > 0.1 then
				crew.Root.CFrame = CFrame.lookAt(pos, Vector3.new(lookTarget.X, pos.Y, lookTarget.Z))
			else
				crew.Root.CFrame = CFrame.new(pos)
			end
			BusRemovalRigBuilder.SetCrewPose(crew, elapsed * 13 + idx, false)
		end
	end

	-- PHASE 3: Crew lifts the flailing adult patrol and carries them into the bus (1.65s)
	if statusLabel and statusLabel.Parent then
		statusLabel.Text = "😵 PUT ME DOWN!!"
		statusLabel.BackgroundColor3 = Color3.fromRGB(220, 40, 55)
	end
	if crewList[1] and crewList[1].StatusLabel then
		(crewList[1].StatusLabel :: TextLabel).Text = "🚐 TARGET SECURED!"
	end

	local carryStartCenter = Vector3.new(parentPos.X, crewY, parentPos.Z)
	local carryOffsets = {
		Vector3.new(0, 0, -2.0),
		Vector3.new(0, 0, 2.0),
		Vector3.new(doorSide * 1.9, 0, 0),
	}

	local carryDuration = 1.4
	elapsed = 0
	while elapsed < carryDuration do
		if not bus.Root.Parent then
			return
		end
		local dt = task.wait(0.03)
		elapsed = math.min(carryDuration, elapsed + dt)
		local alpha = elapsed / carryDuration

		local liftAlpha = math.clamp(alpha / 0.18, 0, 1)
		local marchAlpha = math.clamp((alpha - 0.18) / 0.82, 0, 1)
		local center = carryStartCenter:Lerp(doorWorldPos, marchAlpha)

		for idx, crew in ipairs(crewList) do
			local pos = center + carryOffsets[idx] * (1 - marchAlpha * 0.45)
			local lookAtDoor = Vector3.new(doorWorldPos.X, pos.Y, doorWorldPos.Z)
			if (lookAtDoor - pos).Magnitude > 0.15 then
				crew.Root.CFrame = CFrame.lookAt(pos, lookAtDoor)
			else
				crew.Root.CFrame = CFrame.new(pos)
			end
			BusRemovalRigBuilder.SetCrewPose(crew, elapsed * 12 + idx, true)
		end

		if parentRig.Parent and parentRoot.Parent then
			local hoistHeight = 0.95 + liftAlpha * 2.15
			local wobble = math.sin(elapsed * 20) * math.rad(14)
			local tilt = math.rad(80 * liftAlpha)
			local carryCF = CFrame.new(center + Vector3.new(0, hoistHeight, 0))
				* CFrame.Angles(tilt, 0, wobble)
			parentRoot.CFrame = carryCF

			-- Comedic flailing legs & arms while being carried
			local flail = math.sin(elapsed * 24) * math.rad(42)
			if leftHip then
				leftHip.C0 = CFrame.new(-0.52, -2.05, 0) * CFrame.Angles(flail, 0, 0)
			end
			if rightHip then
				rightHip.C0 = CFrame.new(0.52, -2.05, 0) * CFrame.Angles(-flail, 0, 0)
			end
			if leftShoulder then
				leftShoulder.C0 = CFrame.new(-1.5, 0.35, 0) * CFrame.Angles(math.rad(135) + flail * 0.5, 0, 0)
			end
			if rightShoulder then
				rightShoulder.C0 = CFrame.new(1.5, 0.35, 0) * CFrame.Angles(math.rad(135) - flail * 0.5, 0, 0)
			end
		end
	end

	-- Adult patrol is now loaded inside the bus!
	if parentRig.Parent then
		parentRig:Destroy()
	end

	-- Crew members hop inside the minivan cabin
	local insideBusPos = Vector3.new(busX, crewY, doorWorldZ)
	local boardDuration = 0.32
	elapsed = 0
	while elapsed < boardDuration do
		if not bus.Root.Parent then
			return
		end
		elapsed = math.min(boardDuration, elapsed + task.wait(0.03))
		local alpha = elapsed / boardDuration
		for idx, crew in ipairs(crewList) do
			if crew.Root.Parent then
				local pos = doorWorldPos:Lerp(insideBusPos, alpha)
				crew.Root.CFrame = CFrame.new(pos)
				BusRemovalRigBuilder.SetCrewPose(crew, elapsed * 14 + idx, false)
			end
		end
	end
	for _, crew in ipairs(crewList) do
		if crew.Model.Parent then
			crew.Model:Destroy()
		end
	end

	-- PHASE 4: Door closes & Bus accelerates away down the street (1.9s)
	local doorCloseDuration = 0.3
	elapsed = 0
	while elapsed < doorCloseDuration do
		if not bus.Root.Parent then
			return
		end
		elapsed = math.min(doorCloseDuration, elapsed + task.wait(0.03))
		BusRemovalRigBuilder.SetBusDoorOpen(bus, 1 - (elapsed / doorCloseDuration))
	end
	BusRemovalRigBuilder.SetBusDoorOpen(bus, 0)

	if bus.ExhaustEmitter and bus.ExhaustEmitter.Parent then
		bus.ExhaustEmitter:Emit(22)
	end

	local driveOutDuration = 1.65
	elapsed = 0
	prevZ = stopZ
	while elapsed < driveOutDuration do
		if not bus.Root.Parent then
			return
		end
		local dt = task.wait(0.03)
		elapsed = math.min(driveOutDuration, elapsed + dt)
		local alpha = elapsed / driveOutDuration
		local eased = alpha ^ 2.35
		local currentZ = stopZ + (departZ - stopZ) * eased
		local deltaZ = prevZ - currentZ
		prevZ = currentZ

		bus.Root.CFrame = CFrame.new(busX, busY, currentZ)
		wheelSpin -= deltaZ / bus.WheelRadius
		BusRemovalRigBuilder.SetBusWheelSpin(bus, wheelSpin)
	end

	if bus.Model.Parent then
		bus.Model:Destroy()
	end
end

--[[
	Spawns difficulty-based neighborhood hazards:
	- Awake Roaming Parents (articulated 3D adults carrying a SpotLight flashlight)
	- Barking Guard Dogs (articulated 3D quadruped rigs with doghouses, walking gait & barking alerts)
]]
local function spawnDifficultyHazards(match: ActiveMatch)
	local diffDef = GameConfig.Difficulties[match.Config.Difficulty]
	if not diffDef then
		return
	end

	-- 1. Roaming Awake Parents (Articulated 3D rigs patrolling the street)
	if diffDef.EnableRoamingParents and diffDef.RoamingParentCount > 0 then
		local parentCount = math.min(diffDef.RoamingParentCount, math.max(1, math.ceil(match.Config.HouseCount / 2)))
		for i = 1, parentCount do
			local startPos = match.Neighborhood.SpawnCFrame.Position + Vector3.new(-11, 0, -i * 55)
			local endPos = match.Neighborhood.SpawnCFrame.Position + Vector3.new(11, 0, -i * 55 - 28)
			local initialCF = CFrame.lookAt(startPos, endPos)

			local parentRig = WorldBuilder.BuildRoamingParentRig(
				"RoamingParent_" .. tostring(i),
				initialCF,
				match.Neighborhood.Model
			)
			local parentRoot = parentRig.PrimaryPart :: BasePart
			local leftHip = parentRoot:FindFirstChild("LeftHipWeld") :: Weld?
			local rightHip = parentRoot:FindFirstChild("RightHipWeld") :: Weld?
			local leftShoulder = parentRoot:FindFirstChild("LeftShoulderWeld") :: Weld?
			local rightShoulder = parentRoot:FindFirstChild("RightShoulderWeld") :: Weld?
			local statusLabel = parentRig:FindFirstChild("StatusLabel", true) :: TextLabel?
			local removePrompt = parentRoot:FindFirstChild("PatrolRemovePrompt") :: ProximityPrompt?

			local isRemoving = false

			if removePrompt then
				removePrompt.Triggered:Connect(function(triggerPlayer: Player)
					if isRemoving or match.State.Status ~= "Active" then
						return
					end
					if not isPlayerMemberOfMatch(match, triggerPlayer) then
						return
					end
					if not parentRig.Parent or not parentRoot.Parent then
						return
					end

					-- Server-side proximity check
					local char = triggerPlayer.Character
					local plrRoot = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
					if not plrRoot or (plrRoot.Position - parentRoot.Position).Magnitude > 24 then
						return
					end

					-- VIP North Pole Commander gets 1 free Patrol Bus use per match; otherwise consume a Robux-purchased ticket
					local usedVIPFreePass = false
					if
						DataService:HasGamePass(triggerPlayer, "VIPNorthPolePass")
						and not match.VIPFreeBusPassUsedBy[triggerPlayer.UserId]
					then
						match.VIPFreeBusPassUsedBy[triggerPlayer.UserId] = true
						usedVIPFreePass = true
					elseif not DataService:ConsumeItem(triggerPlayer, "PatrolBusPass") then
						Network.FireClient(
							"HazardAlert",
							triggerPlayer,
							"🚌 You need a Patrol Removal Bus Ticket! Get a 5-Pack in the Shop (39 R$) or VIP Pass."
						)
						return
					end

					-- Lock patrol immediately before yielding so it cannot spot players or double-trigger
					isRemoving = true
					removePrompt.Enabled = false

					local busAlertMsg = if usedVIPFreePass
						then string.format("👑🚌 %s used their VIP Free Express Bus on an Awake Parent!", triggerPlayer.DisplayName)
						else string.format("🚌 %s called the Express Bus on an Awake Parent!", triggerPlayer.DisplayName)
					Network.FireClients("HazardAlert", match.Players, busAlertMsg)

					local removalThread = task.spawn(function()
						playPatrolBusRemovalSequence(
							match,
							parentRig,
							parentRoot,
							leftHip,
							rightHip,
							leftShoulder,
							rightShoulder,
							statusLabel
						)
					end)
					table.insert(match.HazardThreads, removalThread)
				end)
			end

			local thread = task.spawn(function()
				local t = i * 1.3
				local cooldowns: { [number]: number } = {}
				local alertUntil = 0
				local prevPos = startPos

				while not isRemoving and match.State.Status == "Active" and parentRig.Parent and parentRoot.Parent do
					t += 0.045
					local alpha = (math.sin(t) + 1) / 2
					local pos = startPos:Lerp(endPos, alpha)
					local moveDir = pos - prevPos
					prevPos = pos

					if moveDir.Magnitude > 0.01 then
						local lookTarget = Vector3.new(pos.X + moveDir.X, pos.Y, pos.Z + moveDir.Z)
						parentRoot.CFrame = CFrame.lookAt(pos, lookTarget)
					else
						parentRoot.CFrame = CFrame.new(pos)
					end

					-- Walking limb swing
					local stride = math.sin(t * 7) * math.rad(28)
					if leftHip then
						leftHip.C0 = CFrame.new(-0.52, -2.05, 0) * CFrame.Angles(stride, 0, 0)
					end
					if rightHip then
						rightHip.C0 = CFrame.new(0.52, -2.05, 0) * CFrame.Angles(-stride, 0, 0)
					end
					if leftShoulder then
						leftShoulder.C0 = CFrame.new(-1.5, 0.05, 0) * CFrame.Angles(-stride * 0.7, 0, 0)
					end

					local now = os.clock()
					if statusLabel and now > alertUntil then
						statusLabel.Text = "🔦 AWAKE PARENT (PATROLLING)"
						statusLabel.BackgroundColor3 = Color3.fromRGB(175, 34, 42)
					end

					-- Check proximity (10.5 studs) or forward flashlight cone (16 studs)
					local forward = parentRoot.CFrame.LookVector
					for _, plr in ipairs(match.Players) do
						local char = plr.Character
						local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
						if root and not HouseService:IsPlayerHidden(plr) then
							local toPlr = root.Position - pos
							local dist = toPlr.Magnitude
							local hasSilentCloak = DataService:HasEquippedPerk(plr, "SilentNightCloak")
							local inFlashlight = (not hasSilentCloak) and dist < 16 and toPlr.Unit:Dot(forward) > 0.72
							local bumpDist = if hasSilentCloak then 5.5 else 10.5
							if dist < bumpDist or inFlashlight then
								if not cooldowns[plr.UserId] or now - cooldowns[plr.UserId] > 4.5 then
									cooldowns[plr.UserId] = now
									alertUntil = now + 2.2
									if statusLabel then
										statusLabel.Text = "🚨 HEY! WHO'S THERE?!"
										statusLabel.BackgroundColor3 = Color3.fromRGB(235, 30, 35)
									end
									match.State.Score = math.max(0, match.State.Score - 35)
									match.State.ChaosPoints += 25
									Network.FireClient(
										"HazardAlert",
										plr,
										string.format(
											"🔦 Spotted by an Awake Parent! (+%d Noise, -35 Score)",
											GameConfig.Noise.ParentSpottedNoise
										)
									)
									local matchSvc: any = MatchService
									matchSvc:AddNoise(
										match.MatchId,
										plr,
										GameConfig.Noise.ParentSpottedNoise,
										"🔦 Awake Parent spotted " .. plr.DisplayName
									)
								end
							end
						end
					end

					task.wait(0.05)
				end
			end)
			table.insert(match.HazardThreads, thread)
		end
	end

	-- 2. Reworked 3D Barking Guard Dogs & Doghouses in Front Yards
	if diffDef.EnableGuardDogs and diffDef.GuardDogHouseRatio > 0 then
		local totalHouses = #match.Neighborhood.Houses
		local desiredDogs = math.max(1, math.floor(totalHouses * diffDef.GuardDogHouseRatio + 0.5))
		local detectionRadius = diffDef.GuardDogDetectionRadius

		for i, house in ipairs(match.Neighborhood.Houses) do
			-- Distribute dogs evenly across houses up to desiredDogs
			local shouldSpawn = (i <= desiredDogs)
			if desiredDogs < totalHouses then
				local step = math.max(1, math.floor(totalHouses / desiredDogs))
				shouldSpawn = ((i - 1) % step == 0) and (math.floor((i - 1) / step) < desiredDogs)
			end

			if shouldSpawn then
				-- Place festive 3D doghouse to the side of the front yard
				local doghouseCF = house.FrontDoorCFrame * CFrame.new(-10.5, -2.6, -9.5) * CFrame.Angles(0, math.rad(-25), 0)
				WorldBuilder.BuildDoghouse(doghouseCF, house.Model)

				-- Spawn articulated 3D Guard Dog patrolling across the front yard
				local baseOriginCF = house.FrontDoorCFrame * CFrame.new(0, -0.85, -7.5)
				local dogRig = WorldBuilder.BuildGuardDogRig(
					"BarkingGuardDog_" .. house.HouseId,
					i,
					baseOriginCF,
					detectionRadius,
					house.Model
				)
				local dogRoot = dogRig.PrimaryPart :: BasePart
				local head = dogRig:FindFirstChild("Head") :: BasePart?
				local jawWeld = if head then head:FindFirstChild("JawWeld") :: Weld? else nil
				local neckWeld = dogRoot:FindFirstChild("NeckWeld") :: Weld?
				local tailWeld = dogRoot:FindFirstChild("TailWeld") :: Weld?
				local flWeld = dogRoot:FindFirstChild("FrontLeftLegWeld") :: Weld?
				local frWeld = dogRoot:FindFirstChild("FrontRightLegWeld") :: Weld?
				local blWeld = dogRoot:FindFirstChild("BackLeftLegWeld") :: Weld?
				local brWeld = dogRoot:FindFirstChild("BackRightLegWeld") :: Weld?
				local detectionRing = dogRig:FindFirstChild("DetectionRing") :: BasePart?
				local leftEye = dogRig:FindFirstChild("LeftEye") :: BasePart?
				local rightEye = dogRig:FindFirstChild("RightEye") :: BasePart?
				local statusLabel = dogRig:FindFirstChild("StatusLabel", true) :: TextLabel?
				local breedName = tostring(dogRig:GetAttribute("BreedName") or "Guard")

				local leftPatrolPos = (baseOriginCF * CFrame.new(-8.5, 0, 0)).Position
				local rightPatrolPos = (baseOriginCF * CFrame.new(8.5, 0, 0)).Position
				local patrolAngularSpeed = if match.Config.Difficulty == "Hard"
					then 1.7
					elseif match.Config.Difficulty == "Normal" then 1.3
					else 0.96

				local isSleeping = false

				-- Interactive Sleepy Dog Biscuit prompt (puts Guard Dog to sleep for the round)
				local biscuitPrompt = Instance.new("ProximityPrompt")
				biscuitPrompt.Name = "DogBiscuitPrompt"
				biscuitPrompt.ActionText = "Toss Sleepy Biscuit"
				biscuitPrompt.ObjectText = "🦴 " .. breedName .. " Guard Dog"
				biscuitPrompt.KeyboardKeyCode = Enum.KeyCode.E
				biscuitPrompt.HoldDuration = 0.25
				biscuitPrompt.MaxActivationDistance = 14
				biscuitPrompt.RequiresLineOfSight = false
				biscuitPrompt.Parent = dogRoot

				biscuitPrompt.Triggered:Connect(function(triggerPlayer: Player)
					if isSleeping or match.State.Status ~= "Active" then
						return
					end
					if not isPlayerMemberOfMatch(match, triggerPlayer) then
						return
					end
					if not dogRig.Parent or not dogRoot.Parent then
						return
					end
					local char = triggerPlayer.Character
					local plrRoot = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
					if not plrRoot or (plrRoot.Position - dogRoot.Position).Magnitude > 18 then
						return
					end
					if not DataService:ConsumeItem(triggerPlayer, "DogBiscuit") then
						Network.FireClient(
							"HazardAlert",
							triggerPlayer,
							"🦴 You need a Sleepy Dog Biscuit! Buy one in the Shop (50 🍬 or 5-Pack for 39 R$)."
						)
						return
					end

					isSleeping = true
					biscuitPrompt.Enabled = false
					if statusLabel then
						statusLabel.Text = "💤 Zzz... Sleeping Dog"
						statusLabel.BackgroundColor3 = Color3.fromRGB(55, 115, 165)
					end
					if detectionRing then
						detectionRing.Transparency = 1
					end
					if leftEye and rightEye then
						leftEye.Color = Color3.fromRGB(45, 50, 62)
						leftEye.Material = Enum.Material.SmoothPlastic
						rightEye.Color = Color3.fromRGB(45, 50, 62)
						rightEye.Material = Enum.Material.SmoothPlastic
					end

					-- Curl-up sleeping pose: lower body onto snow, fold all 4 legs flat, droop head & emit snooze sparkles!
					local sleepTween = TweenInfo.new(0.42, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
					local _, curYaw, _ = dogRoot.CFrame:ToOrientation()
					local restCF = CFrame.new(dogRoot.Position.X, baseOriginCF.Position.Y - 0.65, dogRoot.Position.Z)
						* CFrame.Angles(0, curYaw, math.rad(10))
					TweenService:Create(dogRoot, sleepTween, { CFrame = restCF }):Play()
					if flWeld then
						TweenService:Create(flWeld, sleepTween, { C0 = CFrame.new(-0.62, -0.52, -1.05) * CFrame.Angles(math.rad(82), 0, math.rad(-14)) }):Play()
					end
					if frWeld then
						TweenService:Create(frWeld, sleepTween, { C0 = CFrame.new(0.62, -0.52, -1.05) * CFrame.Angles(math.rad(82), 0, math.rad(14)) }):Play()
					end
					if blWeld then
						TweenService:Create(blWeld, sleepTween, { C0 = CFrame.new(-0.62, -0.52, 0.95) * CFrame.Angles(math.rad(-82), 0, math.rad(-14)) }):Play()
					end
					if brWeld then
						TweenService:Create(brWeld, sleepTween, { C0 = CFrame.new(0.62, -0.52, 0.95) * CFrame.Angles(math.rad(-82), 0, math.rad(14)) }):Play()
					end
					if neckWeld then
						TweenService:Create(neckWeld, sleepTween, { C0 = CFrame.new(0, 0.42, -1.72) * CFrame.Angles(math.rad(-24), math.rad(12), 0) }):Play()
					end
					if jawWeld then
						TweenService:Create(jawWeld, sleepTween, { C0 = CFrame.new(0, -0.45, -0.85) }):Play()
					end
					if tailWeld then
						TweenService:Create(tailWeld, sleepTween, { C0 = CFrame.new(0, 0.15, 1.65) * CFrame.Angles(math.rad(-15), math.rad(25), 0) }):Play()
					end
					if head then
						local snooze = Instance.new("ParticleEmitter")
						snooze.Name = "DogSnoozeEmitter"
						snooze.Color = ColorSequence.new(Color3.fromRGB(145, 220, 255), Color3.fromRGB(255, 235, 155))
						snooze.LightEmission = 0.7
						snooze.Size = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 0.25),
							NumberSequenceKeypoint.new(0.7, 0.42),
							NumberSequenceKeypoint.new(1, 0),
						})
						snooze.Transparency = NumberSequence.new(0.15, 1)
						snooze.Lifetime = NumberRange.new(1.4, 2.1)
						snooze.Rate = 2.5
						snooze.Speed = NumberRange.new(1.4, 2.2)
						snooze.SpreadAngle = Vector2.new(18, 18)
						snooze.Parent = head
					end
					Network.FireClients(
						"HazardAlert",
						match.Players,
						string.format("🦴 %s tossed a Sleepy Biscuit! Guard Dog curled up asleep.", triggerPlayer.DisplayName)
					)
				end)

				local thread = task.spawn(function()
					local t = i * 0.9
					local gaitPhase = 0
					local cooldowns: { [number]: number } = {}
					local barkUntil = 0
					local barkTargetPos: Vector3? = nil
					local detectAccum = 0
					local wasBarking = false

					-- Compute initial smooth facing along patrol direction
					local initialAlpha = (math.sin(t) + 1) * 0.5
					local currentPos = leftPatrolPos:Lerp(rightPatrolPos, initialAlpha)
					local patrolAxis = (rightPatrolPos - leftPatrolPos)
					local patrolDir = if patrolAxis.Magnitude > 0.01 then patrolAxis.Unit else Vector3.new(1, 0, 0)
					local initSign = if math.cos(t) >= 0 then 1 else -1
					local currentRotCF = CFrame.lookAt(Vector3.zero, patrolDir * initSign)
					dogRoot.CFrame = CFrame.new(currentPos) * currentRotCF

					local function lerpWeldC0(weld: Weld?, targetC0: CFrame, alpha: number)
						if weld then
							weld.C0 = weld.C0:Lerp(targetC0, alpha)
						end
					end

					local function legC0(x: number, z: number, swingRad: number): CFrame
						-- Pivot from the hip/shoulder top rather than the leg midpoint
						return CFrame.new(x, -0.45, z) * CFrame.Angles(swingRad, 0, 0) * CFrame.new(0, -0.60, 0)
					end

					while not isSleeping and match.State.Status == "Active" and dogRig.Parent and dogRoot.Parent do
						local dt = math.min(RunService.Heartbeat:Wait(), 0.1)
						if isSleeping or match.State.Status ~= "Active" or not dogRig.Parent or not dogRoot.Parent then
							break
						end

						local now = os.clock()
						local isBarking = now < barkUntil
						local rotBlend = math.min(1, dt * 10)
						local weldBlend = math.min(1, dt * 14)

						if isBarking and barkTargetPos then
							-- Barking alert posture: smoothly turn to face intruder, hop & snap lower jaw
							local hopY = math.abs(math.sin(now * 16)) * 0.52
							local flatDir = Vector3.new(barkTargetPos.X - currentPos.X, 0, barkTargetPos.Z - currentPos.Z)
							if flatDir.Magnitude > 0.2 then
								local targetRot = CFrame.lookAt(Vector3.zero, flatDir.Unit)
								currentRotCF = currentRotCF:Lerp(targetRot, math.min(1, dt * 14))
							end
							dogRoot.CFrame = CFrame.new(currentPos.X, baseOriginCF.Position.Y + hopY, currentPos.Z) * currentRotCF

							local snap = (math.sin(now * 24) + 1) * 0.5
							lerpWeldC0(jawWeld, CFrame.new(0, -0.45 - snap * 0.14, -0.85) * CFrame.Angles(math.rad(-26 * snap), 0, 0), math.min(1, dt * 24))
							lerpWeldC0(neckWeld, CFrame.new(0, 0.92, -1.75) * CFrame.Angles(math.rad(14), 0, 0), weldBlend)
							lerpWeldC0(tailWeld, CFrame.new(0, 0.55, 1.75) * CFrame.Angles(math.rad(52), math.sin(now * 22) * math.rad(16), 0), weldBlend)
							lerpWeldC0(flWeld, legC0(-0.58, -0.98, math.rad(14)), weldBlend)
							lerpWeldC0(frWeld, legC0(0.58, -0.98, math.rad(14)), weldBlend)
							lerpWeldC0(blWeld, legC0(-0.58, 0.98, math.rad(-12)), weldBlend)
							lerpWeldC0(brWeld, legC0(0.58, 0.98, math.rad(-12)), weldBlend)

							if not wasBarking then
								wasBarking = true
								if detectionRing then
									detectionRing.Color = Color3.fromRGB(255, 45, 45)
									detectionRing.Transparency = 0.58
								end
								if leftEye and rightEye then
									leftEye.Color = Color3.fromRGB(255, 45, 45)
									leftEye.Material = Enum.Material.Neon
									rightEye.Color = Color3.fromRGB(255, 45, 45)
									rightEye.Material = Enum.Material.Neon
								end
							end
						else
							-- Smooth 60Hz front-yard patrol with speed-coupled quadruped trotting gait
							t += patrolAngularSpeed * dt
							local alpha = (math.sin(t) + 1) * 0.5
							local cosT = math.cos(t)
							local speedFactor = math.abs(cosT) -- 0 at turnaround ends, 1 at mid-stride
							gaitPhase += dt * (4.5 + 8.5 * speedFactor)

							currentPos = leftPatrolPos:Lerp(rightPatrolPos, alpha)
							local targetDir = if cosT >= 0 then patrolDir else -patrolDir
							local targetRot = CFrame.lookAt(Vector3.zero, targetDir)
							currentRotCF = currentRotCF:Lerp(targetRot, rotBlend)

							local trotBob = math.abs(math.sin(gaitPhase)) * 0.09 * speedFactor
							local bodyPitch = math.sin(gaitPhase * 2) * math.rad(2.5) * speedFactor
							dogRoot.CFrame = CFrame.new(currentPos.X, baseOriginCF.Position.Y + trotBob, currentPos.Z)
								* currentRotCF
								* CFrame.Angles(bodyPitch, 0, 0)

							-- Quadruped trotting leg cycle scaled by speedFactor + happy tail wag
							local legSwing = math.sin(gaitPhase) * math.rad(30) * speedFactor
							lerpWeldC0(flWeld, legC0(-0.58, -0.98, legSwing), weldBlend)
							lerpWeldC0(brWeld, legC0(0.58, 0.98, legSwing), weldBlend)
							lerpWeldC0(frWeld, legC0(0.58, -0.98, -legSwing), weldBlend)
							lerpWeldC0(blWeld, legC0(-0.58, 0.98, -legSwing), weldBlend)
							lerpWeldC0(jawWeld, CFrame.new(0, -0.45, -0.85), weldBlend)
							lerpWeldC0(
								neckWeld,
								CFrame.new(0, 0.85 + math.sin(gaitPhase) * 0.05 * speedFactor, -1.75)
									* CFrame.Angles(math.sin(gaitPhase) * math.rad(4) * speedFactor, 0, 0),
								weldBlend
							)
							lerpWeldC0(
								tailWeld,
								CFrame.new(0, 0.45, 1.75)
									* CFrame.Angles(math.rad(32), math.sin(now * 9.5) * math.rad(26), 0),
								weldBlend
							)

							if wasBarking then
								wasBarking = false
								if detectionRing then
									detectionRing.Color = Color3.fromRGB(255, 195, 65)
									detectionRing.Transparency = 0.82
								end
								if leftEye and rightEye then
									leftEye.Color = Color3.fromRGB(24, 24, 30)
									leftEye.Material = Enum.Material.SmoothPlastic
									rightEye.Color = Color3.fromRGB(24, 24, 30)
									rightEye.Material = Enum.Material.SmoothPlastic
								end
								if statusLabel then
									statusLabel.Text = "🐕 GUARD DOG (" .. breedName .. ")"
									statusLabel.BackgroundColor3 = Color3.fromRGB(130, 52, 24)
								end
							end
						end

						-- Check if any squad member steps into the dog's detection radius (throttled to ~10 Hz)
						detectAccum += dt
						if detectAccum >= 0.10 then
							detectAccum = 0
							for _, plr in ipairs(match.Players) do
								local char = plr.Character
								local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
								if root then
									local delta = root.Position - dogRoot.Position
									local horizDist = Vector3.new(delta.X, 0, delta.Z).Magnitude
									local effectiveRadius = detectionRadius
									local whispererLevel = DataService:GetPerkLevel(plr, "BiscuitWhisperer")
									if whispererLevel > 0 then
										local levelData = ShopConfig.GetPerkLevelData("BiscuitWhisperer", whispererLevel)
										local mult = if levelData and levelData.GuardDogRadiusMultiplier
											then levelData.GuardDogRadiusMultiplier
											else 0.80
										effectiveRadius = detectionRadius * mult
									end
									if horizDist < effectiveRadius and math.abs(delta.Y) < 7 then
										if not cooldowns[plr.UserId] or now - cooldowns[plr.UserId] > 4.0 then
											cooldowns[plr.UserId] = now
											barkUntil = now + 1.85
											barkTargetPos = root.Position

											if statusLabel then
												statusLabel.Text = "🚨 WOOF! BARKING ALERT!"
												statusLabel.BackgroundColor3 = Color3.fromRGB(220, 35, 35)
											end
											emitBarkShockwave(dogRoot.Position + Vector3.new(0, 0.4, 0), house.Model)

											match.State.ElapsedTime =
												math.min(match.Config.TimeLimitSeconds, match.State.ElapsedTime + 5)
											match.State.ChaosPoints += 30
											Network.FireClient(
												"HazardAlert",
												plr,
												string.format(
													"🐕 WOOF! Guard Dog barked! (+%d Noise, -5s Time)",
													GameConfig.Noise.DogBarkNoise
												)
											)
											local matchSvc: any = MatchService
											matchSvc:AddNoise(
												match.MatchId,
												plr,
												GameConfig.Noise.DogBarkNoise,
												"🐕 Guard Dog barked at " .. plr.DisplayName
											)
										end
									end
								end
							end
						end
					end
				end)
				table.insert(match.HazardThreads, thread)
			end
		end
	end
end

function MatchService:SetLobbySpawnCFrame(cframe: CFrame)
	lobbySpawnCFrame = cframe
end

function MatchService:IsPlayerInMatch(player: Player): boolean
	return playerToMatchId[player.UserId] ~= nil
end

function MatchService:GetPlayerMatchId(player: Player): string?
	return playerToMatchId[player.UserId]
end

function MatchService:GetMatchPlayers(matchId: string): { Player }
	local match = activeMatches[matchId]
	if not match then
		return {}
	end
	return match.Players
end

function MatchService:GetMatchNeighborhood(matchId: string): WorldBuilder.BuiltNeighborhood?
	local match = activeMatches[matchId]
	return if match then match.Neighborhood else nil
end

function MatchService:AbortTutorialMatch(matchId: string)
	local match = activeMatches[matchId]
	if not match then
		return
	end

	match.State.Status = "Completed"

	-- Notify clients so MatchHUD hides and Lobby QuickJoinBar reappears immediately
	Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)

	local returningPlayers: { Player } = {}
	for index, player in ipairs(match.Players) do
		if playerToMatchId[player.UserId] == matchId then
			HouseService:ClearPlayerState(player)
			playerToMatchId[player.UserId] = nil
		end
		if player and player.Parent then
			table.insert(returningPlayers, player)
			if not onReturnPlayersToLobbyCallback then
				local offset = Vector3.new((index - 2.5) * 4, 0, 0)
				teleportPlayer(player, lobbySpawnCFrame + offset)
			end
		end
	end
	table.clear(match.Players)

	cleanupMatchArena(matchId, match)

	if onReturnPlayersToLobbyCallback and #returningPlayers > 0 then
		onReturnPlayersToLobbyCallback(returningPlayers)
	end
end

--[[
	Removes a single player from their active or post-round match and teleports them back to the Lobby.
	If they are the last player in the match, cleans up the neighborhood arena immediately.
]]
function MatchService:ReturnPlayerToLobby(player: Player)
	local matchId = playerToMatchId[player.UserId]
	if not matchId then
		if onReturnPlayersToLobbyCallback then
			if player.Parent then
				onReturnPlayersToLobbyCallback({ player })
			end
			return
		end
		-- Fallback: if somehow stranded far from the Lobby without a match record, bring them back
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if hrp and (hrp.Position - lobbySpawnCFrame.Position).Magnitude > 220 then
			teleportPlayer(player, lobbySpawnCFrame)
		end
		return
	end

	local match = activeMatches[matchId]
	if not match then
		HouseService:ClearPlayerState(player)
		playerToMatchId[player.UserId] = nil
		if onReturnPlayersToLobbyCallback then
			if player.Parent then
				onReturnPlayersToLobbyCallback({ player })
			end
		else
			teleportPlayer(player, lobbySpawnCFrame)
		end
		return
	end

	if match.Config.IsTutorial and onTutorialLeaveCallback then
		onTutorialLeaveCallback(player)
		return
	end

	HouseService:ClearPlayerState(player)
	playerToMatchId[player.UserId] = nil
	for i, member in ipairs(match.Players) do
		if member == player then
			table.remove(match.Players, i)
			break
		end
	end

	if player.Parent then
		if
			match.State.Status == "Active"
			or match.State.Status == "Countdown"
			or match.State.Status == "IntroCutscene"
		then
			local returnedState = table.clone(match.State)
			returnedState.Status = "Completed"
			Network.FireClient("MatchStateUpdated", player, returnedState, match.Config)
		end
		if onReturnPlayersToLobbyCallback then
			onReturnPlayersToLobbyCallback({ player })
		else
			teleportPlayer(player, lobbySpawnCFrame)
		end
	end

	if #match.Players == 0 then
		if
			match.State.Status == "Active"
			or match.State.Status == "Countdown"
			or match.State.Status == "IntroCutscene"
		then
			match.State.Status = "Completed"
		end
		cleanupMatchArena(matchId, match)
	end
end

local function activateMatchGameplay(match: ActiveMatch)
	if activeMatches[match.MatchId] ~= match or match.State.Status ~= "IntroCutscene" then
		return
	end

	match.IntroCutsceneThread = nil
	match.State.Status = "Active"

	-- Ensure all squad members are cleanly positioned at the Neighborhood starting line
	for index, player in ipairs(match.Players) do
		if player and player.Parent then
			local spreadOffset = Vector3.new((index - 2.5) * 4.5, 0, 0)
			teleportPlayer(player, match.Neighborhood.SpawnCFrame + spreadOffset)
		end
	end

	-- Spawn difficulty hazards now that the intro flight has landed
	spawnDifficultyHazards(match)

	-- Broadcast Active state so HUD appears and gameplay begins
	Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
end

--[[
	Starts a new Neighborhood round for a 1-4 player party.
]]
function MatchService:StartMatch(players: { Player }, config: Types.MatchConfig): string
	local matchId = "Match_" .. string.sub(HttpService:GenerateGUID(false), 1, 8)
	local arenaIndex = allocateArenaIndex()

	local neighborhood = WorldBuilder.BuildNeighborhood(matchId, config, arenaIndex)
	HouseService:RegisterMatchHouses(matchId, neighborhood.Houses, neighborhood.Model)
	local spawnedNPCs = NPCService:SpawnMatchNPCs(matchId, neighborhood.Houses, config)

	local housesById: { [string]: HouseProgress } = {}
	for _, house in ipairs(neighborhood.Houses) do
		local houseNPCCount = 0
		for _, npc in ipairs(spawnedNPCs) do
			if npc.HouseId == house.HouseId then
				houseNPCCount += 1
			end
		end
		local fallbackCount = if house.SpawnSlots and #house.SpawnSlots > 0
			then #house.SpawnSlots
			else #house.SpawnCFrames
		housesById[house.HouseId] = {
			HouseInfo = house,
			ArchetypeName = house.ArchetypeName or "House",
			TotalNPCs = if houseNPCCount > 0 then houseNPCCount else math.max(1, fallbackCount),
			ResolvedNPCs = 0,
			IsCompleted = false,
		}
	end

	local playIntro = (not config.IsTutorial) or GameConfig.Cutscenes.EnableInTutorial
	local bonusObjective = if not config.IsTutorial
		then createBonusObjective(config.Seed, #neighborhood.Houses)
		else nil

	local playerStats: { [number]: PlayerContributionStats } = {}
	for _, plr in ipairs(players) do
		playerStats[plr.UserId] = {
			UserId = plr.UserId,
			DisplayName = plr.DisplayName,
			ResolvedCount = 0,
			CorrectCount = 0,
			ChaosGenerated = 0,
		}
	end

	local state: Types.MatchState = {
		MatchId = matchId,
		CurrentHouse = 0,
		TotalHouses = #neighborhood.Houses,
		ResolvedNPCs = 0,
		TotalNPCs = #spawnedNPCs,
		NiceDeedsHonored = 0,
		NaughtyPunishmentsDealt = 0,
		WrongActionsCount = 0,
		Score = 0,
		ChaosPoints = 0,
		ElapsedTime = 0,
		NoiseLevel = 0,
		MaxNoiseLevel = GameConfig.Noise.MaxNoiseLevel,
		NoiseStrikes = 0,
		MaxNoiseStrikes = GameConfig.Noise.MaxNoiseStrikes,
		ComboStreak = 0,
		MaxComboStreak = 0,
		KrampusFever = false,
		BonusObjective = bonusObjective,
		FailureReason = nil,
		Status = if playIntro then "IntroCutscene" else "Active",
	}

	local activeMatch: ActiveMatch = {
		MatchId = matchId,
		ArenaIndex = arenaIndex,
		Players = players,
		Config = config,
		State = state,
		Neighborhood = neighborhood,
		HousesById = housesById,
		PlayerStats = playerStats,
		HazardThreads = {},
		LastStrikeClock = 0,
		IntroCutsceneThread = nil,
		IntroSkippedBy = {},
		OutroCleanupThread = nil,
		TimeFreezeUsed = false,
		VIPFreeBusPassUsedBy = {},
	}

	activeMatches[matchId] = activeMatch

	-- Teleport all party members to the Neighborhood starting line
	for index, player in ipairs(players) do
		playerToMatchId[player.UserId] = matchId
		local spreadOffset = Vector3.new((index - 2.5) * 4.5, 0, 0)
		teleportPlayer(player, neighborhood.SpawnCFrame + spreadOffset)
	end

	-- Broadcast initial match state to squad members
	Network.FireClients("MatchStateUpdated", players, state, config)

	if playIntro then
		local introPayload: Types.CutscenePayload = {
			MatchId = matchId,
			CutsceneType = "Intro",
			Outcome = nil,
			DurationSeconds = GameConfig.Cutscenes.IntroDurationSeconds,
			BaseOrigin = neighborhood.BaseOrigin,
			SpawnCFrame = neighborhood.SpawnCFrame,
			MinZ = neighborhood.MinZ,
			MaxZ = neighborhood.MaxZ,
			LevelName = getLevelDisplayName(config.LevelId),
			Difficulty = config.Difficulty,
		}
		Network.FireClients("PlayCutscene", players, introPayload)

		activeMatch.IntroCutsceneThread = task.delay(GameConfig.Cutscenes.IntroDurationSeconds, function()
			activateMatchGameplay(activeMatch)
		end)
	else
		-- Spawn difficulty hazards immediately when intro cutscene is skipped (e.g. Tutorial)
		spawnDifficultyHazards(activeMatch)
	end

	return matchId
end

--[[
	Invoked by NPCService whenever a player judges an NPC with a Gift or Punishment.
]]
function MatchService:OnNPCResolved(
	matchId: string,
	actor: Player,
	npcData: Types.NPCData,
	evaluation: Types.ActionEvaluation
)
	local match = activeMatches[matchId]
	if not match or match.State.Status ~= "Active" then
		return
	end

	local state = match.State
	state.ResolvedNPCs += 1

	-- Per-player Co-op stats
	local pStat = match.PlayerStats[actor.UserId]
	if not pStat then
		pStat = {
			UserId = actor.UserId,
			DisplayName = actor.DisplayName,
			ResolvedCount = 0,
			CorrectCount = 0,
			ChaosGenerated = 0,
		}
		match.PlayerStats[actor.UserId] = pStat
	end
	pStat.ResolvedCount += 1
	pStat.ChaosGenerated += evaluation.ChaosDelta

	-- Combo Streak bonus on consecutive accurate judgments
	local effectiveScoreDelta = evaluation.ScoreDelta
	if evaluation.MatchedReputation then
		pStat.CorrectCount += 1
		local nextStreak = (state.ComboStreak or 0) + 1
		state.ComboStreak = nextStreak
		state.MaxComboStreak = math.max(state.MaxComboStreak or 0, nextStreak)
		if nextStreak >= 2 and effectiveScoreDelta > 0 then
			local streakMult = 1 + math.min(GameConfig.Combo.MaxStreakBonus, (nextStreak - 1) * GameConfig.Combo.ScoreBonusPerStreak)
			effectiveScoreDelta = math.floor(effectiveScoreDelta * streakMult)
		end
		if npcData.Reputation == "Good" then
			state.NiceDeedsHonored += 1
		else
			state.NaughtyPunishmentsDealt += 1
		end
	else
		state.ComboStreak = 0
		state.WrongActionsCount += 1
	end

	state.Score += effectiveScoreDelta
	state.ChaosPoints += evaluation.ChaosDelta

	-- Track LoudParty bonus objective
	local itemDefForBonus = ActionConfig.GetItem(evaluation.ActionCategory, evaluation.ItemId)
	if state.BonusObjective and state.BonusObjective.Id == "LoudParty" and not state.BonusObjective.Completed then
		if itemDefForBonus and itemDefForBonus.NoiseDelta >= 35 then
			state.BonusObjective.Progress = math.min(state.BonusObjective.Target, state.BonusObjective.Progress + 1)
			if state.BonusObjective.Progress >= state.BonusObjective.Target then
				state.BonusObjective.Completed = true
				Network.FireClients(
					"HazardAlert",
					match.Players,
					string.format("🎯 Bonus Goal Done! +%d 🍬 (%s)", state.BonusObjective.RewardCandyCanes, state.BonusObjective.ShortText)
				)
			end
		end
	end

	-- Trigger Krampus Fever (+1 Strike Shield) when committing to Holiday Chaos!
	if
		not match.Config.IsTutorial
		and not state.KrampusFever
		and state.ChaosPoints >= GameConfig.KrampusFever.RequiredChaosPoints
		and state.WrongActionsCount >= GameConfig.KrampusFever.RequiredWrongActions
	then
		state.KrampusFever = true
		state.MaxNoiseStrikes = GameConfig.KrampusFever.MaxStrikesWithFever
		Network.FireClients(
			"HazardAlert",
			match.Players,
			"🔥 KRAMPUS FEVER UNLEASHED! +1 Bonus Strike Shield (4 Max Bells)!"
		)
	end

	-- Update per-house progress
	local houseProg = match.HousesById[npcData.HouseId]
	if houseProg and not houseProg.IsCompleted then
		houseProg.ResolvedNPCs += 1
		local houseNumber = (houseProg.HouseInfo.Model:GetAttribute("HouseNumber") :: number?) or 0
		local upperName = string.upper(houseProg.ArchetypeName)
		if houseProg.ResolvedNPCs >= houseProg.TotalNPCs then
			houseProg.IsCompleted = true
			houseProg.HouseInfo.Model:SetAttribute("IsCleared", true)
			state.CurrentHouse += 1
			state.Score += GameConfig.Scoring.HouseClearedBonusScore

			-- Turn the house roof beacon bright emerald green!
			houseProg.HouseInfo.BeaconPart.Color = Color3.fromRGB(55, 235, 110)
			houseProg.HouseInfo.StatusLabel.Text =
				string.format("✅ #%d %s • CLEARED!", houseNumber, upperName)
			houseProg.HouseInfo.StatusLabel.TextColor3 = Color3.fromRGB(95, 255, 140)
		else
			houseProg.HouseInfo.StatusLabel.Text = string.format(
				"🏠 #%d %s • %d/%d",
				houseNumber,
				upperName,
				houseProg.ResolvedNPCs,
				houseProg.TotalNPCs
			)
		end
	end

	Network.FireClients("MatchStateUpdated", match.Players, state, match.Config)

	if match.Config.IsTutorial then
		if onTutorialNPCResolvedCallback then
			onTutorialNPCResolvedCallback(matchId, actor, npcData, evaluation)
		end
	elseif state.CurrentHouse >= state.TotalHouses or state.ResolvedNPCs >= state.TotalNPCs then
		-- Win condition: all houses on the street cleared!
		self:EndMatch(matchId, "Completed" :: Types.MatchStatus)
		return
	end

	-- Apply indoor action noise (loud gifts/punishments + extra clamor on wrong judgment)
	local itemDef = ActionConfig.GetItem(evaluation.ActionCategory, evaluation.ItemId)
	local actionNoise = if itemDef then itemDef.NoiseDelta else 15
	if not evaluation.MatchedReputation then
		actionNoise += GameConfig.Noise.WrongActionPenaltyNoise
	end
	local actionName = if itemDef then itemDef.DisplayName else tostring(evaluation.ItemId)
	self:AddNoise(
		matchId,
		actor,
		actionNoise,
		string.format("🔊 %s caused clamor (%s)", actor.DisplayName, actionName)
	)
end

--[[
	Ends an active round, calculates rewards & grades, persists player data, and returns the party to the Lobby.
]]
function MatchService:EndMatch(matchId: string, finalStatus: Types.MatchStatus)
	local match = activeMatches[matchId]
	if
		not match
		or (
			match.State.Status ~= "Active"
			and match.State.Status ~= "Countdown"
			and match.State.Status ~= "IntroCutscene"
		)
	then
		return
	end

	local currentThread = coroutine.running()
	if match.IntroCutsceneThread and match.IntroCutsceneThread ~= currentThread then
		task.cancel(match.IntroCutsceneThread)
	end
	match.IntroCutsceneThread = nil

	match.State.Status = finalStatus

	-- Cancel hazard patrol threads (never cancelling the current thread) & tear down house connections
	cancelHazardThreads(match)
	for _, player in ipairs(match.Players) do
		if player and player.Parent then
			HouseService:ClearPlayerState(player)
		end
	end
	HouseService:CleanupMatch(matchId)

	-- Evaluate end-of-round Bonus Objective (ZeroStrikes / SpeedySleigh)
	local bonusCoins = 0
	local bonusObj = match.State.BonusObjective
	if bonusObj and finalStatus ~= "Failed" then
		if bonusObj.Id == "ZeroStrikes" then
			bonusObj.Completed = (match.State.NoiseStrikes == 0 and match.State.CurrentHouse >= match.State.TotalHouses)
			bonusObj.Progress = if bonusObj.Completed then 1 else 0
		elseif bonusObj.Id == "SpeedySleigh" then
			local rem = math.max(0, match.Config.TimeLimitSeconds - match.State.ElapsedTime)
			bonusObj.Progress = math.min(bonusObj.Target, math.floor(rem))
			bonusObj.Completed = (rem >= bonusObj.Target and match.State.CurrentHouse >= match.State.TotalHouses)
		end
		if bonusObj.Completed then
			bonusCoins = bonusObj.RewardCandyCanes
		end
	end

	-- Compute base rewards & Squad MVP badges
	local baseReward = ScoreService:CalculateFinalRewards(match.State, match.Config)
	baseReward.Coins += bonusCoins
	local squadMVP = computeSquadMVP(match)
	local playOutro = (not match.Config.IsTutorial) or GameConfig.Cutscenes.EnableInTutorial

	if playOutro then
		local outcome: Types.CutsceneOutcome = computeCutsceneOutcome(match.State, baseReward)
		local outroPayload: Types.CutscenePayload = {
			MatchId = matchId,
			CutsceneType = "Outro",
			Outcome = outcome,
			DurationSeconds = GameConfig.Cutscenes.OutroDurationSeconds,
			BaseOrigin = match.Neighborhood.BaseOrigin,
			SpawnCFrame = match.Neighborhood.SpawnCFrame,
			MinZ = match.Neighborhood.MinZ,
			MaxZ = match.Neighborhood.MaxZ,
			LevelName = getLevelDisplayName(match.Config.LevelId),
			Difficulty = match.Config.Difficulty,
			CorrectCount = match.State.NiceDeedsHonored + match.State.NaughtyPunishmentsDealt,
			WrongCount = match.State.WrongActionsCount,
			TotalNPCs = match.State.TotalNPCs,
			Grade = baseReward.Grade,
			FailureReason = match.State.FailureReason,
		}
		-- Fire PlayCutscene before MatchEnded so clients hold the Tally Modal until the outro finishes
		Network.FireClients("PlayCutscene", match.Players, outroPayload)
	end

	for _, player in ipairs(match.Players) do
		if player and player.Parent and playerToMatchId[player.UserId] == matchId then
			local _, newTitles, newSkins, coinsEarned, xpEarned =
				DataService:ApplyRoundRewards(player, baseReward, match.State.ChaosPoints)
			task.spawn(function()
				if player.Parent then
					DataService:SaveProfile(player)
				end
			end)
			local playerReward: Types.RewardResult = {
				Coins = coinsEarned,
				XP = xpEarned,
				Grade = baseReward.Grade,
				ChaosMultiplier = baseReward.ChaosMultiplier,
				OrderMultiplier = baseReward.OrderMultiplier,
				UnlockedTitles = newTitles,
				UnlockedSkins = newSkins,
				BonusObjectiveCoins = if bonusCoins > 0 then bonusCoins else nil,
				SquadMVP = squadMVP,
			}
			Network.FireClient("MatchEnded", player, match.State, playerReward, match.Config)
		end
	end

	local function returnRemainingPlayersAndCleanup()
		if activeMatches[matchId] ~= match then
			return
		end
		match.OutroCleanupThread = nil
		local returningPlayers: { Player } = {}
		for index, player in ipairs(match.Players) do
			if playerToMatchId[player.UserId] == matchId then
				HouseService:ClearPlayerState(player)
				playerToMatchId[player.UserId] = nil
			end
			if player and player.Parent then
				table.insert(returningPlayers, player)
				if not onReturnPlayersToLobbyCallback then
					local offset = Vector3.new((index - 2.5) * 4, 0, 0)
					teleportPlayer(player, lobbySpawnCFrame + offset)
				end
			end
		end
		table.clear(match.Players)
		cleanupMatchArena(matchId, match)

		if onReturnPlayersToLobbyCallback and #returningPlayers > 0 then
			onReturnPlayersToLobbyCallback(returningPlayers)
		end
	end

	if playOutro then
		local returnDelay = if finalStatus == "Failed"
			then GameConfig.Cutscenes.OutroDurationSeconds + 2.5
			else GameConfig.Cutscenes.OutroDurationSeconds + GameConfig.PostRoundReturnDelaySeconds
		match.OutroCleanupThread = task.delay(returnDelay, returnRemainingPlayersAndCleanup)
	elseif finalStatus == "Failed" then
		returnRemainingPlayersAndCleanup()
	else
		match.OutroCleanupThread = task.delay(GameConfig.PostRoundReturnDelaySeconds, returnRemainingPlayersAndCleanup)
	end
end

function MatchService:CanUseSquadBoost(player: Player, rewardType: Types.DevProductRewardType): (boolean, string?)
	local matchId = playerToMatchId[player.UserId]
	if not matchId then
		return false, "You must be in an active Neighborhood match to use this boost!"
	end
	local match = activeMatches[matchId]
	if not match or match.State.Status ~= "Active" then
		return false, "This boost can only be used during active gameplay!"
	end
	if rewardType == "SquadNoiseReset" then
		if match.State.NoiseStrikes <= 0 and match.State.NoiseLevel < 25 then
			return false, "The neighborhood is already quiet! No noise reset needed."
		end
		return true, nil
	elseif rewardType == "SquadTimeFreeze" then
		if match.TimeFreezeUsed then
			return false, "Magic Clock (+60s) has already been used in this match!"
		end
		return true, nil
	end
	return false, "Unknown squad boost."
end

function MatchService:ApplySquadBoost(player: Player, rewardType: Types.DevProductRewardType, amount: number): boolean
	local allowed = self:CanUseSquadBoost(player, rewardType)
	if not allowed then
		return false
	end
	local matchId = playerToMatchId[player.UserId]
	if not matchId then
		return false
	end
	local match = activeMatches[matchId]
	if not match then
		return false
	end

	if rewardType == "SquadNoiseReset" then
		match.State.NoiseLevel = 0
		match.State.NoiseStrikes = math.max(0, match.State.NoiseStrikes - 1)
		match.LastStrikeClock = os.clock()
		Network.FireClients(
			"HazardAlert",
			match.Players,
			string.format("🔇 %s activated Silent Night Reset! Noise cleared & -1 Strike!", player.DisplayName)
		)
		Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
		return true
	elseif rewardType == "SquadTimeFreeze" then
		match.TimeFreezeUsed = true
		match.Config.TimeLimitSeconds += math.max(15, math.floor(amount))
		Network.FireClients(
			"HazardAlert",
			match.Players,
			string.format("⏱️ %s activated the Magic Clock! +%ds added to the timer!", player.DisplayName, math.floor(amount))
		)
		Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
		return true
	end
	return false
end

function MatchService:Init()
	NPCService:SetMatchLookupCallbacks(
		function(player: Player): string?
			return self:GetPlayerMatchId(player)
		end,
		function(matchId: string): { Player }
			return self:GetMatchPlayers(matchId)
		end
	)

	NPCService:SetOnNPCResolvedCallback(function(matchId, player, npcData, evaluation)
		self:OnNPCResolved(matchId, player, npcData, evaluation)
	end)

	HouseService:SetOnHouseNoiseCallback(function(matchId, player, noiseDelta, reason)
		self:AddNoise(matchId, player, noiseDelta, reason)
	end)

	HouseService:SetOnMatchPropCallback(function(matchId, player, propKind)
		local match = activeMatches[matchId]
		if not match or match.State.Status ~= "Active" then
			return
		end
		if propKind == "ChimneyDropped" then
			local bonus = match.State.BonusObjective
			if bonus and bonus.Id == "ChimneySpecialist" and not bonus.Completed then
				bonus.Progress = math.min(bonus.Target, bonus.Progress + 1)
				if bonus.Progress >= bonus.Target then
					bonus.Completed = true
					Network.FireClients(
						"HazardAlert",
						match.Players,
						string.format("🎯 Bonus Goal Done! +%d 🍬 (%s)", bonus.RewardCandyCanes, bonus.ShortText)
					)
				end
				Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
			end
		elseif propKind == "CookiesEaten" then
			match.State.NoiseLevel = math.max(0, match.State.NoiseLevel - 20)
			match.State.Score += 25
			ShopService:GrantTemporarySpeedBoost(player, 5.0)
			Network.FireClient(
				"HazardAlert",
				player,
				"🍪 Milk & Cookies Snack! (-20% Noise, +25 ⭐, +Speed 5s!)"
			)
			Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
		elseif propKind == "SnowmanHidden" then
			Network.FireClient(
				"HazardAlert",
				player,
				"⛄ Hidden in Snowman! Awake Parents can't see you for 5s!"
			)
		end
	end)

	MonetizationService:SetSquadBoostCallbacks(
		function(player: Player, rewardType: Types.DevProductRewardType)
			return self:CanUseSquadBoost(player, rewardType)
		end,
		function(player: Player, rewardType: Types.DevProductRewardType, amount: number)
			return self:ApplySquadBoost(player, rewardType, amount)
		end
	)

	Network.OnServerEvent("ReturnToLobby", function(player: Player)
		self:ReturnPlayerToLobby(player)
	end)

	Network.OnServerEvent("CutsceneSkip", function(player: Player, matchId: any)
		if type(matchId) ~= "string" then
			return
		end
		if playerToMatchId[player.UserId] ~= matchId then
			return
		end
		local match = activeMatches[matchId]
		if not match or match.State.Status ~= "IntroCutscene" then
			return
		end

		match.IntroSkippedBy[player.UserId] = true

		local allSkipped = true
		for _, member in ipairs(match.Players) do
			if member and member.Parent and not match.IntroSkippedBy[member.UserId] then
				allSkipped = false
				break
			end
		end

		if allSkipped then
			if match.IntroCutsceneThread then
				task.cancel(match.IntroCutsceneThread)
				match.IntroCutsceneThread = nil
			end
			activateMatchGameplay(match)
		end
	end)
end

function MatchService:Start()
	if isServiceStarted then
		return
	end
	isServiceStarted = true

	local function bindCharacterRespawn(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			local matchId = playerToMatchId[player.UserId]
			if not matchId then
				return
			end
			local match = activeMatches[matchId]
			if not match or (match.State.Status ~= "Active" and match.State.Status ~= "IntroCutscene") then
				return
			end
			local hrp = character:WaitForChild("HumanoidRootPart", 5)
			if not hrp or not player.Parent or playerToMatchId[player.UserId] ~= matchId then
				return
			end
			task.defer(function()
				if player.Parent and playerToMatchId[player.UserId] == matchId and activeMatches[matchId] == match then
					teleportPlayer(player, match.Neighborhood.SpawnCFrame)
				end
			end)
		end)
	end

	for _, existingPlayer in ipairs(Players:GetPlayers()) do
		bindCharacterRespawn(existingPlayer)
	end
	Players.PlayerAdded:Connect(bindCharacterRespawn)

	Players.PlayerRemoving:Connect(function(player: Player)
		local matchId = playerToMatchId[player.UserId]
		if not matchId then
			return
		end
		HouseService:ClearPlayerState(player)
		playerToMatchId[player.UserId] = nil
		local match = activeMatches[matchId]
		if not match then
			return
		end
		for i, member in ipairs(match.Players) do
			if member == player then
				table.remove(match.Players, i)
				break
			end
		end
		if #match.Players == 0 and not match.Config.IsTutorial then
			if
				match.State.Status == "Active"
				or match.State.Status == "Countdown"
				or match.State.Status == "IntroCutscene"
			then
				match.State.Status = "Completed"
			end
			cleanupMatchArena(matchId, match)
		elseif match.State.Status == "IntroCutscene" then
			local allSkipped = true
			for _, member in ipairs(match.Players) do
				if member and member.Parent and not match.IntroSkippedBy[member.UserId] then
					allSkipped = false
					break
				end
			end
			if allSkipped and #match.Players > 0 then
				if match.IntroCutsceneThread then
					task.cancel(match.IntroCutsceneThread)
					match.IntroCutsceneThread = nil
				end
				activateMatchGameplay(match)
			end
		end
	end)

	-- 1-second timer, indoor running noise, passive noise decay, and timeout tick
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < 1 then
			return
		end
		accumulator -= 1
		self:_StepOneSecondTick()
	end)
end

function MatchService:_StepOneSecondTick()
	for matchId, match in pairs(activeMatches) do
		if match.State.Status == "Active" then
			match.State.ElapsedTime += 1

			-- Out-of-bounds / void-fall recovery failsafe (12+ studs clear of basements at Y - 13)
			local origin = match.Neighborhood.BaseOrigin
			local minZ = match.Neighborhood.MinZ - 10
			local maxZ = match.Neighborhood.MaxZ + 10
			for _, plr in ipairs(match.Players) do
				local char = plr.Character
				local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
				if root then
					local pos = root.Position
					local outOfBounds = pos.Y < (origin.Y - 25)
						or math.abs(pos.X - origin.X) > 135
						or pos.Z < minZ
						or pos.Z > maxZ
					if outOfBounds then
						teleportPlayer(plr, match.Neighborhood.SpawnCFrame)
					end
				end
			end

			-- Check for indoor sprinting/jumping noise vs passive quiet decay
			local diffDef = GameConfig.Difficulties[match.Config.Difficulty] or GameConfig.Difficulties.Normal
			local noisyRunner: Player? = nil
			local runnerNoiseAmount = GameConfig.Noise.IndoorRunningNoisePerSecond
			for _, plr in ipairs(match.Players) do
				local hasSilentCloak = DataService:HasEquippedPerk(plr, "SilentNightCloak")
				local slippersLevel = DataService:GetPerkLevel(plr, "SoftSnowSlippers")
				local slippersData = if slippersLevel > 0
					then ShopConfig.GetPerkLevelData("SoftSnowSlippers", slippersLevel)
					else nil
				local hasQuietSteps = hasSilentCloak
					or (slippersData ~= nil and slippersData.IndoorFootstepSilent == true)
				if not hasQuietSteps then
					local char = plr.Character
					local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
					if root then
						local isSprinting = plr:GetAttribute("IsSprinting") == true
						local horizSpeed = Vector3.new(root.AssemblyLinearVelocity.X, 0, root.AssemblyLinearVelocity.Z).Magnitude
						if
							((isSprinting and horizSpeed >= 12) or horizSpeed >= GameConfig.Noise.IndoorRunningSpeedThreshold)
							and isPositionInsideAnyHouse(match, root.Position)
						then
							noisyRunner = plr
							local footMult = if slippersData and slippersData.IndoorFootstepNoiseMultiplier
								then slippersData.IndoorFootstepNoiseMultiplier
								else 1.0
							runnerNoiseAmount = math.max(1, math.floor(GameConfig.Noise.IndoorRunningNoisePerSecond * footMult))
							break
						end
					end
				end
			end

			if noisyRunner then
				self:AddNoise(
					matchId,
					noisyRunner,
					runnerNoiseAmount,
					"🏃 Heavy indoor footsteps by " .. noisyRunner.DisplayName
				)
			elseif match.State.NoiseLevel > 0 then
				match.State.NoiseLevel = math.max(0, match.State.NoiseLevel - diffDef.NoiseDecayPerSecond)
			end

			if match.State.Status == "Active" then
				Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)

				if not match.Config.IsTutorial and match.State.ElapsedTime >= match.Config.TimeLimitSeconds then
					if match.State.CurrentHouse < match.State.TotalHouses then
						match.State.FailureReason = "Time expired before all houses were cleared!"
						self:EndMatch(matchId, "Failed" :: Types.MatchStatus)
					else
						self:EndMatch(matchId, "Completed" :: Types.MatchStatus)
					end
				end
			end
		end
	end
end

MatchService._ComputeCutsceneOutcome = computeCutsceneOutcome

function MatchService:_GetActiveMatchForTests(matchId: string): any
	return activeMatches[matchId]
end

function MatchService:_ActivateMatchGameplayForTests(matchId: string)
	local match = activeMatches[matchId]
	if match then
		if match.IntroCutsceneThread then
			task.cancel(match.IntroCutsceneThread)
			match.IntroCutsceneThread = nil
		end
		activateMatchGameplay(match)
	end
end

function MatchService:_ResetForTests(resetCallbacks: boolean?)
	local matchIds: { string } = {}
	for matchId in pairs(activeMatches) do
		table.insert(matchIds, matchId)
	end
	for _, matchId in ipairs(matchIds) do
		local match = activeMatches[matchId]
		if match then
			cleanupMatchArena(matchId, match)
		end
	end
	table.clear(activeMatches)
	table.clear(playerToMatchId)
	table.clear(freedArenaIndices)
	nextArenaIndex = 1
	lobbySpawnCFrame = CFrame.new(0, 6, 38)
	if resetCallbacks then
		onTutorialNPCResolvedCallback = nil
		onTutorialLeaveCallback = nil
		onReturnPlayersToLobbyCallback = nil
	end
end

return MatchService
