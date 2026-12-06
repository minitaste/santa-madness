--!strict
--[[
	TutorialService.luau
	Server-authoritative orchestrator for the First-Time Player Solo Tutorial Mission:
	- Auto-launches a private 1-house (CozyRanch) tutorial neighborhood when a player's
	  profile loads with HasCompletedTutorial == false.
	- Guides the player through 6 interactive steps using live game mechanics:
	  1. ClimbLadder (Multiple Ways In: Front Door + Guard Dog vs. Exterior Roof Ladder)
	  2. DropChimney (Rooftop Chimney Drop-In into the Living Room)
	  3. LearnNoise (Noise Meter & 3-Strike Stealth Logic spotlight)
	  4. JudgeNiceNPC (Line-of-Sight discovery + Delivering a Gift)
	  5. OpenInteriorDoor (Searching rooms & interior door noise)
	  6. JudgeNaughtyNPC (Unleashing a Punishment on a Naughty resident)
	- Supports Skip Tutorial at any time and Replay Tutorial from the Main Lobby.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))

local DataService = require(script.Parent.DataService)
local HouseService = require(script.Parent.HouseService)
local NPCService = require(script.Parent.NPCService)
local MatchService = require(script.Parent.MatchService)
local LobbyMatchmaker = require(script.Parent.LobbyMatchmaker)
local ServerTransferService = require(script.Parent.ServerTransferService)

local TOTAL_STEPS = 6

type TutorialSession = {
	Player: Player,
	MatchId: string,
	House: Types.BuiltHouse,
	BaseOriginY: number,
	NiceNPCId: string?,
	NiceNPCModel: Model?,
	NaughtyNPCId: string?,
	NaughtyNPCModel: Model?,
	BedroomDoorModel: Model?,
	StepId: Types.TutorialStepId,
	StepIndex: number,
	EnteredViaFrontDoor: boolean,
	BedroomDoorOpened: boolean,
	NiceResolved: boolean,
	NaughtyResolved: boolean,
	IsEnding: boolean,
	MonitorThread: thread?,
	LastPayload: Types.TutorialStatePayload?,
}

local TutorialService = {}
local activeSessions: { [number]: TutorialSession } = {}
local matchIdToUserId: { [string]: number } = {}
local autoStartAttempted: { [number]: boolean } = {}
local autoStartEnabled = true

local function getInstancePosition(inst: Instance?): Vector3?
	if not inst or not inst.Parent then
		return nil
	end
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		if inst.PrimaryPart then
			return inst.PrimaryPart.Position
		end
		return inst:GetPivot().Position
	end
	return nil
end

local function isPlayerInsideHouse(player: Player, house: Types.BuiltHouse): boolean
	local char = player.Character
	local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if not hrp or not house.Model or not house.Model.Parent then
		return false
	end
	local cf, size = house.Model:GetBoundingBox()
	local localPos = cf:PointToObjectSpace(hrp.Position)
	return math.abs(localPos.X) <= (size.X * 0.42)
		and math.abs(localPos.Z) <= (size.Z * 0.40)
		and hrp.Position.Y < (house.FrontDoorCFrame.Position.Y + 9)
end

local function sendInactiveState(player: Player)
	if not player.Parent then
		return
	end
	local payload: Types.TutorialStatePayload = {
		IsActive = false,
		StepIndex = 0,
		TotalSteps = TOTAL_STEPS,
		StepId = nil,
		Title = "",
		Description = "",
		Hint = nil,
		TargetPosition = nil,
		TargetInstance = nil,
		HighlightNoiseHUD = false,
		ShowAcknowledgeButton = false,
	}
	Network.FireClient("TutorialStateUpdated", player, payload)
end

local function buildStepPayload(session: TutorialSession, stepId: Types.TutorialStepId): Types.TutorialStatePayload
	local house = session.House

	if stepId == "ClimbLadder" then
		local ladderPos = getInstancePosition(house.RoofLadderPart)
		return {
			IsActive = true,
			StepIndex = 1,
			TotalSteps = TOTAL_STEPS,
			StepId = "ClimbLadder",
			Title = "🏠 Multiple Ways Inside!",
			Description = "Watch out — a Guard Dog patrols the Front Door! You can sneak through doors OR bypass hazards by climbing the exterior ladder to the roof.",
			Hint = "Follow the glowing arrow to the side ladder and climb up!",
			TargetPosition = if ladderPos then ladderPos + Vector3.new(0, 2, 0) else nil,
			TargetInstance = house.RoofLadderPart,
			HighlightNoiseHUD = false,
			ShowAcknowledgeButton = false,
		}
	elseif stepId == "DropChimney" then
		local chimneyPos = getInstancePosition(house.ChimneyEntryPart)
		return {
			IsActive = true,
			StepIndex = 2,
			TotalSteps = TOTAL_STEPS,
			StepId = "DropChimney",
			Title = "🧱 Rooftop Chimney Drop-In!",
			Description = "Nice climb! Walk over to the brick Chimney and press [E] to drop straight into the Living Room fireplace.",
			Hint = "Keep an eye on the Noise Meter at the top when you land!",
			TargetPosition = if chimneyPos then chimneyPos + Vector3.new(0, 1.5, 0) else nil,
			TargetInstance = house.ChimneyEntryPart,
			HighlightNoiseHUD = false,
			ShowAcknowledgeButton = false,
		}
	elseif stepId == "LearnNoise" then
		local introNote = if session.EnteredViaFrontDoor
			then "You entered through the Front Door! (Tip: You can also climb side ladders & drop down Chimneys to dodge Guard Dogs.) "
			else "Smooth chimney landing! Notice your Noise Meter jumped (+16%). "
		local npcPos = getInstancePosition(session.NiceNPCModel)
		return {
			IsActive = true,
			StepIndex = 3,
			TotalSteps = TOTAL_STEPS,
			StepId = "LearnNoise",
			Title = "🔊 Noise & 3-Strike Stealth Logic",
			Description = introNote
				.. "Normal walking is silent — only sprinting ([Shift]) or speed-walking indoors, opening doors, loud actions, and Guard Dogs raise Noise. Stand still to cool it down — 3 full Noise Strikes (3/3) wakes the neighborhood and fails the round!",
			Hint = "Pause to watch Noise drop, then click 'Got It!' to continue.",
			TargetPosition = if npcPos then npcPos + Vector3.new(0, 2.5, 0) else nil,
			TargetInstance = nil,
			HighlightNoiseHUD = true,
			ShowAcknowledgeButton = true,
		}
	elseif stepId == "JudgeNiceNPC" then
		local npcPos = getInstancePosition(session.NiceNPCModel)
		return {
			IsActive = true,
			StepIndex = 4,
			TotalSteps = TOTAL_STEPS,
			StepId = "JudgeNiceNPC",
			Title = "🎁 Spot & Judge a NICE Resident",
			Description = "Residents stay hidden until you have Line-of-Sight in their room. Walk up to Timmy Starlight, press [E], and deliver a Gift!",
			Hint = "Nice = Gift (+Score) • Wrong choice causes extra Noise & Chaos!",
			TargetPosition = if npcPos then npcPos + Vector3.new(0, 3.2, 0) else nil,
			TargetInstance = session.NiceNPCModel,
			HighlightNoiseHUD = false,
			ShowAcknowledgeButton = false,
		}
	elseif stepId == "OpenInteriorDoor" then
		local doorPos = getInstancePosition(session.BedroomDoorModel)
		return {
			IsActive = true,
			StepIndex = 5,
			TotalSteps = TOTAL_STEPS,
			StepId = "OpenInteriorDoor",
			Title = "🚪 Search Every Room!",
			Description = "One resident is still hiding in the Bedroom. Walk to the Bedroom Door and press [E] to swing it open.",
			Hint = "Careful: opening or closing doors adds +8% Noise!",
			TargetPosition = if doorPos then doorPos + Vector3.new(0, 2.5, 0) else nil,
			TargetInstance = session.BedroomDoorModel,
			HighlightNoiseHUD = false,
			ShowAcknowledgeButton = false,
		}
	elseif stepId == "JudgeNaughtyNPC" then
		local npcPos = getInstancePosition(session.NaughtyNPCModel)
		return {
			IsActive = true,
			StepIndex = 6,
			TotalSteps = TOTAL_STEPS,
			StepId = "JudgeNaughtyNPC",
			Title = "💥 Unleash a NAUGHTY Punishment!",
			Description = "Grinchy Greg is on the Naughty List! Press [E] and pick a Punishment to finish clearing this house.",
			Hint = "Bigger punishments are funnier — and louder on the Noise Meter!",
			TargetPosition = if npcPos then npcPos + Vector3.new(0, 3.2, 0) else nil,
			TargetInstance = session.NaughtyNPCModel,
			HighlightNoiseHUD = false,
			ShowAcknowledgeButton = false,
		}
	else
		return {
			IsActive = true,
			StepIndex = TOTAL_STEPS,
			TotalSteps = TOTAL_STEPS,
			StepId = "Completed",
			Title = "🎉 Training Complete, Santa Squad!",
			Description = "You've mastered roof entryways, stealth noise control, and Naughty-or-Nice judging. Returning to the North Pole Lobby...",
			Hint = "Step onto a Sleigh Portal Pad in the Lobby to start a real run!",
			TargetPosition = nil,
			TargetInstance = nil,
			HighlightNoiseHUD = false,
			ShowAcknowledgeButton = false,
		}
	end
end

local function setSessionStep(session: TutorialSession, stepId: Types.TutorialStepId)
	if session.IsEnding and stepId ~= "Completed" then
		return
	end
	session.StepId = stepId
	local payload = buildStepPayload(session, stepId)
	session.StepIndex = payload.StepIndex
	session.LastPayload = payload
	if session.Player.Parent then
		Network.FireClient("TutorialStateUpdated", session.Player, payload)
	end
end

local function cleanupSession(userId: number, abortMatch: boolean)
	local session = activeSessions[userId]
	if not session then
		return
	end

	activeSessions[userId] = nil
	matchIdToUserId[session.MatchId] = nil

	if session.MonitorThread then
		task.cancel(session.MonitorThread)
		session.MonitorThread = nil
	end

	if abortMatch then
		MatchService:AbortTutorialMatch(session.MatchId)
	end

	if session.Player.Parent then
		sendInactiveState(session.Player)
	end
end

local function completeTutorial(session: TutorialSession)
	if session.IsEnding then
		return
	end
	session.IsEnding = true

	local player = session.Player
	local bonusGranted = DataService:MarkTutorialCompleted(player, true)
	setSessionStep(session, "Completed")

	if bonusGranted and player.Parent then
		Network.FireClient(
			"HazardAlert",
			player,
			"🎓 Training Complete! Welcome Bonus: +50 Candy Canes!"
		)
	end

	local userId = player.UserId
	task.delay(2.8, function()
		local current = activeSessions[userId]
		if current == session then
			cleanupSession(userId, true)
		end
	end)
end

function TutorialService:SkipTutorial(player: Player)
	local userId = player.UserId
	local session = activeSessions[userId]
	if not session then
		return
	end

	session.IsEnding = true
	DataService:MarkTutorialCompleted(player, false)
	cleanupSession(userId, true)
end

function TutorialService:AcknowledgeCurrentStep(player: Player)
	local session = activeSessions[player.UserId]
	if not session or session.IsEnding then
		return
	end

	if session.StepId == "LearnNoise" then
		if session.NiceResolved then
			if session.NaughtyResolved then
				completeTutorial(session)
			elseif session.BedroomDoorOpened then
				setSessionStep(session, "JudgeNaughtyNPC")
			else
				setSessionStep(session, "OpenInteriorDoor")
			end
		else
			setSessionStep(session, "JudgeNiceNPC")
		end
	end
end

function TutorialService:StartTutorial(player: Player): boolean
	if not player or not player.Parent then
		return false
	end

	local userId = player.UserId
	if activeSessions[userId] or MatchService:IsPlayerInMatch(player) or ServerTransferService:IsPlayerTransferring(player) then
		return false
	end

	local tutorialConfig: Types.MatchConfig = {
		LevelId = "SuburbanSnowdrift",
		Difficulty = "Easy",
		MaxPlayers = 1,
		HouseCount = 1,
		TimeLimitSeconds = 900,
		Seed = 1225,
		IsTutorial = true,
		ForcedArchetypes = { "CozyRanch" } :: { Types.HouseArchetypeId },
	}

	local role = ServerTransferService:GetServerRole()
	if role ~= "Match" then
		-- Ensure player is not queued at a Lobby Sleigh Portal
		LobbyMatchmaker:LeaveStation(player)
	end

	-- On dedicated Lobby servers, launch solo tutorials in a private Reserved Match Server
	if role == "Lobby" then
		return ServerTransferService:LaunchParty({ player }, tutorialConfig)
	end

	-- Wait briefly for character & root part if player just joined
	local character = player.Character or player.CharacterAdded:Wait()
	if not player.Parent or activeSessions[userId] or MatchService:IsPlayerInMatch(player) then
		return false
	end
	local hrp = character:WaitForChild("HumanoidRootPart", 10)
	if not hrp or not player.Parent then
		return false
	end

	local matchId = MatchService:StartMatch({ player }, tutorialConfig)
	local neighborhood = MatchService:GetMatchNeighborhood(matchId)
	if not neighborhood or #neighborhood.Houses == 0 then
		MatchService:AbortTutorialMatch(matchId)
		return false
	end

	local house = neighborhood.Houses[1]
	local matchNPCs = NPCService:GetMatchNPCs(matchId)

	local niceNPCId: string? = nil
	local niceNPCModel: Model? = nil
	local naughtyNPCId: string? = nil
	local naughtyNPCModel: Model? = nil

	for _, entry in ipairs(matchNPCs) do
		if entry.Data.Reputation == "Good" and not niceNPCId then
			niceNPCId = entry.Data.ID
			niceNPCModel = entry.Model
		elseif entry.Data.Reputation == "Bad" and not naughtyNPCId then
			naughtyNPCId = entry.Data.ID
			naughtyNPCModel = entry.Model
		end
	end

	local bedroomDoorModel: Model? = nil
	for _, doorModel in ipairs(house.DoorModels) do
		if doorModel.Name == "BedroomDoor" then
			bedroomDoorModel = doorModel
			break
		end
	end

	local session: TutorialSession = {
		Player = player,
		MatchId = matchId,
		House = house,
		BaseOriginY = neighborhood.BaseOrigin.Y,
		NiceNPCId = niceNPCId,
		NiceNPCModel = niceNPCModel,
		NaughtyNPCId = naughtyNPCId,
		NaughtyNPCModel = naughtyNPCModel,
		BedroomDoorModel = bedroomDoorModel,
		StepId = "ClimbLadder",
		StepIndex = 1,
		EnteredViaFrontDoor = false,
		BedroomDoorOpened = false,
		NiceResolved = false,
		NaughtyResolved = false,
		IsEnding = false,
		MonitorThread = nil,
		LastPayload = nil,
	}

	activeSessions[userId] = session
	matchIdToUserId[matchId] = userId

	setSessionStep(session, "ClimbLadder")

	-- Spatial monitor thread for climbing onto the roof or entering rooms
	session.MonitorThread = task.spawn(function()
		while activeSessions[userId] == session and not session.IsEnding and player.Parent do
			local char = player.Character
			local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			if root then
				if session.StepId == "ClimbLadder" then
					if root.Position.Y >= (session.BaseOriginY + 12.0) then
						setSessionStep(session, "DropChimney")
					elseif isPlayerInsideHouse(player, session.House) then
						session.EnteredViaFrontDoor = true
						setSessionStep(session, "LearnNoise")
					end
				elseif session.StepId == "DropChimney" then
					if isPlayerInsideHouse(player, session.House) then
						setSessionStep(session, "LearnNoise")
					end
				elseif session.StepId == "OpenInteriorDoor" then
					local naughtyPos = getInstancePosition(session.NaughtyNPCModel)
					if naughtyPos and (root.Position - naughtyPos).Magnitude <= 14 then
						setSessionStep(session, "JudgeNaughtyNPC")
					end
				end
			end
			task.wait(0.25)
		end
	end)

	return true
end

function TutorialService:Init()
	-- Hook HouseService for chimney drops & bedroom door opens
	HouseService:SetOnHouseActionCallback(function(matchId, player, actionKind, targetName)
		local userId = matchIdToUserId[matchId]
		if not userId or userId ~= player.UserId then
			return
		end
		local session = activeSessions[userId]
		if not session or session.IsEnding then
			return
		end

		if actionKind == "ChimneyDropped" then
			if session.StepId == "ClimbLadder" or session.StepId == "DropChimney" then
				setSessionStep(session, "LearnNoise")
			end
		elseif actionKind == "DoorOpened" then
			if targetName == "BedroomDoor" then
				session.BedroomDoorOpened = true
				if session.StepId == "OpenInteriorDoor" then
					setSessionStep(session, "JudgeNaughtyNPC")
				end
			end
		end
	end)

	-- Hook MatchService for tutorial NPC resolutions & early lobby returns
	MatchService:SetOnTutorialLeaveCallback(function(player)
		self:SkipTutorial(player)
	end)

	MatchService:SetOnTutorialNPCResolvedCallback(function(matchId, actor, npcData, _evaluation)
		local userId = matchIdToUserId[matchId]
		if not userId or userId ~= actor.UserId then
			return
		end
		local session = activeSessions[userId]
		if not session or session.IsEnding then
			return
		end

		if npcData.ID == session.NiceNPCId then
			session.NiceResolved = true
		elseif npcData.ID == session.NaughtyNPCId then
			session.NaughtyResolved = true
		end

		if session.NiceResolved and session.NaughtyResolved then
			completeTutorial(session)
		elseif session.NiceResolved and not session.NaughtyResolved then
			if session.BedroomDoorOpened then
				setSessionStep(session, "JudgeNaughtyNPC")
			else
				setSessionStep(session, "OpenInteriorDoor")
			end
		elseif session.NaughtyResolved and not session.NiceResolved then
			setSessionStep(session, "JudgeNiceNPC")
		end
	end)

	ServerTransferService:SetOnTutorialMatchStartCallback(function(player: Player)
		self:StartTutorial(player)
	end)

	-- Auto-start tutorial when a first-time player's profile loads (only on Lobby / Combined servers)
	DataService:SetOnProfileLoadedCallback(function(player, profile)
		if not autoStartEnabled or ServerTransferService:GetServerRole() == "Match" then
			return
		end
		if profile.HasCompletedTutorial or autoStartAttempted[player.UserId] then
			return
		end
		autoStartAttempted[player.UserId] = true
		task.spawn(function()
			-- Brief settle delay so client UI/Controllers finish bootstrapping
			task.wait(0.8)
			if player.Parent and not profile.HasCompletedTutorial then
				self:StartTutorial(player)
			end
		end)
	end)

	-- Client tutorial actions (Skip, Replay, AcknowledgeStep, RequestSync)
	Network.OnServerEvent("TutorialAction", function(player: Player, action: any)
		if type(action) ~= "string" then
			return
		end

		if action == "Skip" then
			self:SkipTutorial(player)
		elseif action == "Replay" then
			self:StartTutorial(player)
		elseif action == "AcknowledgeStep" then
			self:AcknowledgeCurrentStep(player)
		elseif action == "RequestSync" then
			local session = activeSessions[player.UserId]
			if session and session.LastPayload then
				Network.FireClient("TutorialStateUpdated", player, session.LastPayload)
			else
				sendInactiveState(player)
			end
		end
	end)
end

function TutorialService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		autoStartAttempted[player.UserId] = nil
		if activeSessions[player.UserId] then
			cleanupSession(player.UserId, true)
		end
	end)
end

function TutorialService:_GetSessionForTests(userId: number): any
	return activeSessions[userId]
end

function TutorialService:_StepSpatialMonitorForTests(userId: number)
	local session = activeSessions[userId]
	if not session or session.IsEnding or not session.Player.Parent then
		return
	end
	local char = session.Player.Character
	local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if not root then
		return
	end
	if session.StepId == "ClimbLadder" then
		if root.Position.Y >= (session.BaseOriginY + 12.0) then
			setSessionStep(session, "DropChimney")
		elseif isPlayerInsideHouse(session.Player, session.House) then
			session.EnteredViaFrontDoor = true
			setSessionStep(session, "LearnNoise")
		end
	elseif session.StepId == "DropChimney" then
		if isPlayerInsideHouse(session.Player, session.House) then
			setSessionStep(session, "LearnNoise")
		end
	elseif session.StepId == "OpenInteriorDoor" then
		local naughtyPos = getInstancePosition(session.NaughtyNPCModel)
		if naughtyPos and (root.Position - naughtyPos).Magnitude <= 14 then
			setSessionStep(session, "JudgeNaughtyNPC")
		end
	end
end

function TutorialService:_SetAutoStartEnabledForTests(enabled: boolean)
	autoStartEnabled = enabled
end

function TutorialService:_ResetForTests()
	local userIds: { number } = {}
	for userId in pairs(activeSessions) do
		table.insert(userIds, userId)
	end
	for _, userId in ipairs(userIds) do
		cleanupSession(userId, true)
	end
	table.clear(activeSessions)
	table.clear(matchIdToUserId)
	table.clear(autoStartAttempted)
	autoStartEnabled = true
end

return TutorialService
