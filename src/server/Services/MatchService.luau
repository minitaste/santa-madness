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

local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))

local DataService = require(script.Parent.DataService)
local ScoreService = require(script.Parent.ScoreService)
local NPCService = require(script.Parent.NPCService)
local HouseService = require(script.Parent.HouseService)

type HouseProgress = {
	HouseInfo: Types.BuiltHouse,
	ArchetypeName: string,
	TotalNPCs: number,
	ResolvedNPCs: number,
	IsCompleted: boolean,
}

type ActiveMatch = {
	MatchId: string,
	ArenaIndex: number,
	Players: { Player },
	Config: Types.MatchConfig,
	State: Types.MatchState,
	Neighborhood: WorldBuilder.BuiltNeighborhood,
	HousesById: { [string]: HouseProgress },
	HazardThreads: { thread },
}

local MatchService = {}
local activeMatches: { [string]: ActiveMatch } = {}
local playerToMatchId: { [number]: string } = {}
local lobbySpawnCFrame = CFrame.new(0, 6, 38)
local nextArenaIndex = 1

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
		hrp.CFrame = targetCFrame
	end
end

--[[
	Spawns difficulty-based neighborhood hazards:
	- Normal & Hard: Awake Roaming Parents patrolling the street
	- Hard: Barking Guard Dogs near front yards that alert and deduct 5s/score if touched
]]
local function spawnDifficultyHazards(match: ActiveMatch)
	local diffDef = GameConfig.Difficulties[match.Config.Difficulty]
	if not diffDef then
		return
	end

	-- 1. Roaming Awake Parents (Patrol the main street on Normal & Hard)
	if diffDef.EnableRoamingParents then
		for i = 1, math.min(3, math.ceil(match.Config.HouseCount / 2)) do
			local parentRig = Instance.new("Part")
			parentRig.Name = "RoamingParent_" .. tostring(i)
			parentRig.Size = Vector3.new(3.2, 5.8, 2.2)
			parentRig.Color = Color3.fromRGB(220, 90, 45)
			parentRig.Material = Enum.Material.Neon
			parentRig.Anchored = true
			parentRig.CanCollide = false

			local startPos = match.Neighborhood.SpawnCFrame.Position + Vector3.new(-10, 0, -i * 55)
			local endPos = match.Neighborhood.SpawnCFrame.Position + Vector3.new(10, 0, -i * 55 - 30)
			parentRig.CFrame = CFrame.new(startPos)
			parentRig.Parent = match.Neighborhood.Model

			local bGui = Instance.new("BillboardGui")
			bGui.Size = UDim2.fromOffset(180, 45)
			bGui.StudsOffset = Vector3.new(0, 4.2, 0)
			bGui.AlwaysOnTop = true
			bGui.Parent = parentRig

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundColor3 = Color3.fromRGB(180, 30, 35)
			lbl.TextColor3 = Color3.fromRGB(255, 240, 150)
			lbl.Font = Enum.Font.FredokaOne
			lbl.Text = "🔦 AWAKE PARENT (PATROLLING)"
			lbl.TextScaled = true
			lbl.Parent = bGui

			local thread = task.spawn(function()
				local t = i * 1.3
				local cooldowns: { [number]: number } = {}
				while match.State.Status == "Active" and parentRig.Parent do
					t += 0.05
					local alpha = (math.sin(t) + 1) / 2
					local pos = startPos:Lerp(endPos, alpha)
					parentRig.CFrame = CFrame.new(pos)

					-- Check if any squad member gets spotted within 10 studs
					local now = os.clock()
					for _, plr in ipairs(match.Players) do
						local char = plr.Character
						local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
						if root and (root.Position - pos).Magnitude < 10 then
							if not cooldowns[plr.UserId] or now - cooldowns[plr.UserId] > 4 then
								cooldowns[plr.UserId] = now
								match.State.Score = math.max(0, match.State.Score - 35)
								match.State.ChaosPoints += 25
								Network.FireClient(
									"HazardAlert",
									plr,
									"🔦 Spotted by an Awake Parent! (-35 Score, +25 Chaos)"
								)
								Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
							end
						end
					end

					task.wait(0.05)
				end
			end)
			table.insert(match.HazardThreads, thread)
		end
	end

	-- 2. Barking Guard Dogs (Front yard patrols on Hard difficulty)
	if diffDef.EnableGuardDogs then
		for i, house in ipairs(match.Neighborhood.Houses) do
			if i % 2 == 0 then
				local dogPart = Instance.new("Part")
				dogPart.Name = "BarkingGuardDog_" .. house.HouseId
				dogPart.Size = Vector3.new(2.6, 2.4, 4.2)
				dogPart.Color = Color3.fromRGB(130, 80, 45)
				dogPart.Material = Enum.Material.SmoothPlastic
				dogPart.Anchored = true
				dogPart.CanCollide = false
				dogPart.CFrame = house.FrontDoorCFrame * CFrame.new(0, -1, -6)
				dogPart.Parent = house.Model

				local bGui = Instance.new("BillboardGui")
				bGui.Size = UDim2.fromOffset(170, 40)
				bGui.StudsOffset = Vector3.new(0, 3, 0)
				bGui.AlwaysOnTop = true
				bGui.Parent = dogPart

				local lbl = Instance.new("TextLabel")
				lbl.Size = UDim2.fromScale(1, 1)
				lbl.BackgroundColor3 = Color3.fromRGB(140, 45, 20)
				lbl.TextColor3 = Color3.fromRGB(255, 225, 130)
				lbl.Font = Enum.Font.FredokaOne
				lbl.Text = "🐕 BARKING GUARD DOG!"
				lbl.TextScaled = true
				lbl.Parent = bGui

				local originCF = dogPart.CFrame
				local thread = task.spawn(function()
					local t = i * 0.8
					local cooldowns: { [number]: number } = {}
					while match.State.Status == "Active" and dogPart.Parent do
						t += 0.08
						local offsetX = math.sin(t) * 8
						dogPart.CFrame = originCF * CFrame.new(offsetX, 0, 0)

						local now = os.clock()
						for _, plr in ipairs(match.Players) do
							local char = plr.Character
							local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
							if root and (root.Position - dogPart.Position).Magnitude < 8.5 then
								if not cooldowns[plr.UserId] or now - cooldowns[plr.UserId] > 4 then
									cooldowns[plr.UserId] = now
									match.State.ElapsedTime =
										math.min(match.Config.TimeLimitSeconds, match.State.ElapsedTime + 5)
									match.State.ChaosPoints += 30
									Network.FireClient(
										"HazardAlert",
										plr,
										"🐕 Woof! Barking Guard Dog woke the block! (-5s Time, +30 Chaos)"
									)
									Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)
								end
							end
						end

						task.wait(0.05)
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

--[[
	Starts a new Neighborhood round for a 1-4 player party.
]]
function MatchService:StartMatch(players: { Player }, config: Types.MatchConfig): string
	local matchId = "Match_" .. string.sub(HttpService:GenerateGUID(false), 1, 8)
	local arenaIndex = nextArenaIndex
	nextArenaIndex += 1

	local neighborhood = WorldBuilder.BuildNeighborhood(matchId, config, arenaIndex)
	HouseService:RegisterMatchHouses(matchId, neighborhood.Houses)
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
		Status = "Active",
	}

	local activeMatch: ActiveMatch = {
		MatchId = matchId,
		ArenaIndex = arenaIndex,
		Players = players,
		Config = config,
		State = state,
		Neighborhood = neighborhood,
		HousesById = housesById,
		HazardThreads = {},
	}

	activeMatches[matchId] = activeMatch

	-- Teleport all party members to the Neighborhood starting line
	for index, player in ipairs(players) do
		playerToMatchId[player.UserId] = matchId
		local spreadOffset = Vector3.new((index - 2.5) * 4.5, 0, 0)
		teleportPlayer(player, neighborhood.SpawnCFrame + spreadOffset)
	end

	-- Spawn difficulty hazards if Normal or Hard
	spawnDifficultyHazards(activeMatch)

	-- Broadcast initial match state to squad members
	Network.FireClients("MatchStateUpdated", players, state, config)

	return matchId
end

--[[
	Invoked by NPCService whenever a player judges an NPC with a Gift or Punishment.
]]
function MatchService:OnNPCResolved(
	matchId: string,
	_actor: Player,
	npcData: Types.NPCData,
	evaluation: Types.ActionEvaluation
)
	local match = activeMatches[matchId]
	if not match or match.State.Status ~= "Active" then
		return
	end

	local state = match.State
	state.ResolvedNPCs += 1
	state.Score += evaluation.ScoreDelta
	state.ChaosPoints += evaluation.ChaosDelta

	if evaluation.MatchedReputation then
		if npcData.Reputation == "Good" then
			state.NiceDeedsHonored += 1
		else
			state.NaughtyPunishmentsDealt += 1
		end
	else
		state.WrongActionsCount += 1
	end

	-- Update per-house progress
	local houseProg = match.HousesById[npcData.HouseId]
	if houseProg and not houseProg.IsCompleted then
		houseProg.ResolvedNPCs += 1
		local houseNumber = (houseProg.HouseInfo.Model:GetAttribute("HouseNumber") :: number?) or 0
		local upperName = string.upper(houseProg.ArchetypeName)
		if houseProg.ResolvedNPCs >= houseProg.TotalNPCs then
			houseProg.IsCompleted = true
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

	-- Win condition: all houses on the street cleared!
	if state.CurrentHouse >= state.TotalHouses or state.ResolvedNPCs >= state.TotalNPCs then
		self:EndMatch(matchId, "Completed")
	end
end

--[[
	Ends an active round, calculates rewards & grades, persists player data, and returns the party to the Lobby.
]]
function MatchService:EndMatch(matchId: string, finalStatus: Types.MatchStatus)
	local match = activeMatches[matchId]
	if not match or (match.State.Status ~= "Active" and match.State.Status ~= "Countdown") then
		return
	end

	match.State.Status = finalStatus

	-- Cancel hazard patrol threads & tear down interactive house connections
	for _, thread in ipairs(match.HazardThreads) do
		task.cancel(thread)
	end
	HouseService:CleanupMatch(matchId)

	-- Compute base rewards for the squad
	local baseReward = ScoreService:CalculateFinalRewards(match.State, match.Config)

	for _, player in ipairs(match.Players) do
		if player and player.Parent then
			local _, newTitles, newSkins = DataService:ApplyRoundRewards(player, baseReward, match.State.ChaosPoints)
			local playerReward: Types.RewardResult = {
				Coins = baseReward.Coins,
				XP = baseReward.XP,
				Grade = baseReward.Grade,
				ChaosMultiplier = baseReward.ChaosMultiplier,
				OrderMultiplier = baseReward.OrderMultiplier,
				UnlockedTitles = newTitles,
				UnlockedSkins = newSkins,
			}
			Network.FireClient("MatchEnded", player, match.State, playerReward, match.Config)
		end
	end

	-- Schedule return to Main Lobby & arena cleanup
	task.delay(GameConfig.PostRoundReturnDelaySeconds, function()
		for index, player in ipairs(match.Players) do
			playerToMatchId[player.UserId] = nil
			if player and player.Parent then
				local offset = Vector3.new((index - 2.5) * 4, 0, 0)
				teleportPlayer(player, lobbySpawnCFrame + offset)
			end
		end

		NPCService:CleanupMatchNPCs(matchId)
		if match.Neighborhood.Model and match.Neighborhood.Model.Parent then
			match.Neighborhood.Model:Destroy()
		end
		activeMatches[matchId] = nil
	end)
end

function MatchService:Init()
	NPCService:SetOnNPCResolvedCallback(function(matchId, player, npcData, evaluation)
		self:OnNPCResolved(matchId, player, npcData, evaluation)
	end)
end

function MatchService:Start()
	-- 1-second timer tick for all active neighborhood rounds
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < 1 then
			return
		end
		accumulator -= 1

		for matchId, match in pairs(activeMatches) do
			if match.State.Status == "Active" then
				match.State.ElapsedTime += 1
				Network.FireClients("MatchStateUpdated", match.Players, match.State, match.Config)

				if match.State.ElapsedTime >= match.Config.TimeLimitSeconds then
					self:EndMatch(matchId, "Completed")
				end
			end
		end
	end)
end

return MatchService
