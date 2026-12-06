--!strict
--[[
	ServerTransferService.luau
	Orchestrates multi-place Reserved Server scaling (Lobby Place <-> Match Place)
	while automatically falling back to Combined single-server mode in Roblox Studio
	or whenever GameConfig.Places IDs are unconfigured (0).

	Server Roles:
	- "Combined": Single-server mode (Lobby + local Neighborhood arenas in one place).
	- "Lobby": Dedicated 40+ player social hub; launches squads & solo tutorials into
	  private 1-4 player Reserved Match Servers via TeleportService.
	- "Match": Dedicated 1-4 player Reserved Server; boots a single Neighborhood match
	  from TeleportData, persists rewards on completion, and teleports players back to Lobby.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))

local DataService = require(script.Parent.DataService)
local MatchService = require(script.Parent.MatchService)

export type OnTutorialMatchStartCallback = (player: Player) -> ()

local ServerTransferService = {}

local cachedRole: Types.ServerRole? = nil
local transferringUserIds: { [number]: boolean } = {}
local onTutorialMatchStartCallback: OnTutorialMatchStartCallback? = nil

-- Match-server arrival state (used only when role == "Match")
local matchBootStarted = false
local matchTeleportData: Types.MatchTeleportData? = nil
local expectedUserIdSet: { [number]: boolean } = {}
local expectedCount = 0
local arrivalTimeoutThread: thread? = nil

function ServerTransferService:GetServerRole(): Types.ServerRole
	if cachedRole then
		return cachedRole
	end

	local places = GameConfig.Places
	local computedRole: Types.ServerRole
	if
		RunService:IsStudio()
		or not places
		or not places.UseSeparateMatchServers
		or places.LobbyPlaceId <= 0
		or places.MatchPlaceId <= 0
	then
		computedRole = "Combined"
	elseif game.PlaceId == places.MatchPlaceId then
		computedRole = "Match"
	else
		computedRole = "Lobby"
	end

	cachedRole = computedRole
	return computedRole
end

function ServerTransferService:SetOnTutorialMatchStartCallback(callback: OnTutorialMatchStartCallback)
	onTutorialMatchStartCallback = callback
end

function ServerTransferService:IsPlayerTransferring(player: Player): boolean
	return transferringUserIds[player.UserId] == true
end

local function saveProfilesBeforeTransfer(players: { Player })
	local remaining = 0
	for _, plr in ipairs(players) do
		if plr and plr.Parent then
			remaining += 1
			task.spawn(function()
				DataService:SaveProfile(plr)
				remaining -= 1
			end)
		end
	end

	local deadline = os.clock() + 4.0
	while remaining > 0 and os.clock() < deadline do
		task.wait(0.05)
	end
end

local function teleportWithRetry(
	placeId: number,
	players: { Player },
	options: TeleportOptions?
): (boolean, string?)
	local maxAttempts = math.max(1, GameConfig.Places.TeleportRetryAttempts or 3)
	local lastErr: string? = nil

	for attempt = 1, maxAttempts do
		local activePlayers: { Player } = {}
		for _, plr in ipairs(players) do
			if plr and plr.Parent then
				table.insert(activePlayers, plr)
			end
		end
		if #activePlayers == 0 then
			return false, "No players remaining to teleport"
		end

		local ok, err = pcall(function()
			if options then
				TeleportService:TeleportAsync(placeId, activePlayers, options)
			else
				TeleportService:TeleportAsync(placeId, activePlayers)
			end
		end)
		if ok then
			return true, nil
		end

		local errMsg = tostring(err)
		lastErr = errMsg
		warn(
			string.format(
				"[ServerTransferService] TeleportAsync attempt %d/%d to place %d failed: %s",
				attempt,
				maxAttempts,
				placeId,
				errMsg
			)
		)
		if attempt < maxAttempts then
			task.wait(attempt * 1.25)
		end
	end

	return false, lastErr
end

--[[
	Launches a 1-4 player party into a Neighborhood match.
	- In "Combined" mode: starts the match locally via MatchService:StartMatch.
	- In "Lobby" mode: saves profiles, reserves a private Match server, and teleports the squad.
]]
function ServerTransferService:LaunchParty(players: { Player }, config: Types.MatchConfig): boolean
	local validPlayers: { Player } = {}
	for _, plr in ipairs(players) do
		if plr and plr.Parent and not transferringUserIds[plr.UserId] then
			table.insert(validPlayers, plr)
		end
	end
	if #validPlayers == 0 then
		return false
	end

	local role = self:GetServerRole()
	if role == "Combined" then
		MatchService:StartMatch(validPlayers, config)
		return true
	end

	local matchPlaceId = GameConfig.Places.MatchPlaceId
	local lobbyPlaceId = if GameConfig.Places.LobbyPlaceId > 0 then GameConfig.Places.LobbyPlaceId else game.PlaceId

	local expectedIds: { number } = {}
	for _, plr in ipairs(validPlayers) do
		transferringUserIds[plr.UserId] = true
		table.insert(expectedIds, plr.UserId)
	end

	Network.FireClients("LobbyFeedback", validPlayers, "🛷 Launching Sleigh to Neighborhood...", "Success")

	task.spawn(function()
		saveProfilesBeforeTransfer(validPlayers)

		local reserveOk, accessCodeOrErr = pcall(function()
			return TeleportService:ReserveServer(matchPlaceId)
		end)
		if not reserveOk or type(accessCodeOrErr) ~= "string" then
			warn(
				string.format(
					"[ServerTransferService] ReserveServer(%d) failed: %s",
					matchPlaceId,
					tostring(accessCodeOrErr)
				)
			)
			for _, plr in ipairs(validPlayers) do
				transferringUserIds[plr.UserId] = nil
			end
			Network.FireClients(
				"LobbyFeedback",
				validPlayers,
				"⚠️ Could not launch sleigh right now. Please try again!",
				"Error"
			)
			return
		end

		local teleportData: Types.MatchTeleportData = {
			MatchConfig = config,
			ExpectedUserIds = expectedIds,
			LobbyPlaceId = lobbyPlaceId,
		}

		local options = Instance.new("TeleportOptions")
		options.ReservedServerAccessCode = accessCodeOrErr
		options:SetTeleportData(teleportData)

		local ok, err = teleportWithRetry(matchPlaceId, validPlayers, options)
		if not ok then
			warn(string.format("[ServerTransferService] Squad teleport failed: %s", tostring(err)))
			for _, plr in ipairs(validPlayers) do
				transferringUserIds[plr.UserId] = nil
			end
			Network.FireClients(
				"LobbyFeedback",
				validPlayers,
				"⚠️ Teleport failed. Please step onto the Sleigh Portal again!",
				"Error"
			)
		end
	end)

	return true
end

--[[
	Saves profiles and teleports players from a dedicated Match server back to the Lobby Place.
]]
function ServerTransferService:ReturnPlayersToLobby(players: { Player })
	local role = self:GetServerRole()
	if role ~= "Match" then
		return
	end

	local lobbyPlaceId = GameConfig.Places.LobbyPlaceId
	if matchTeleportData and matchTeleportData.LobbyPlaceId > 0 then
		lobbyPlaceId = matchTeleportData.LobbyPlaceId
	end
	if lobbyPlaceId <= 0 then
		warn("[ServerTransferService] Cannot return to Lobby: LobbyPlaceId is not configured.")
		return
	end

	local validPlayers: { Player } = {}
	for _, plr in ipairs(players) do
		if plr and plr.Parent and not transferringUserIds[plr.UserId] then
			transferringUserIds[plr.UserId] = true
			table.insert(validPlayers, plr)
		end
	end
	if #validPlayers == 0 then
		return
	end

	Network.FireClients("LobbyFeedback", validPlayers, "🎄 Returning sleigh to North Pole Lobby...", "Info")

	task.spawn(function()
		saveProfilesBeforeTransfer(validPlayers)

		local ok, err = teleportWithRetry(lobbyPlaceId, validPlayers, nil)
		if not ok then
			warn(string.format("[ServerTransferService] Return to Lobby failed: %s", tostring(err)))
			for _, plr in ipairs(validPlayers) do
				transferringUserIds[plr.UserId] = nil
			end
			Network.FireClients(
				"LobbyFeedback",
				validPlayers,
				"⚠️ Could not return to Lobby. Please click Back to Lobby again.",
				"Error"
			)
		end
	end)
end

local function createMatchStagingPad()
	if Workspace:FindFirstChild("MatchStagingPad") then
		return
	end
	local pad = Instance.new("SpawnLocation")
	pad.Name = "MatchStagingPad"
	pad.Size = Vector3.new(28, 2, 28)
	pad.Position = Vector3.new(0, 60, 0)
	pad.Anchored = true
	pad.CanCollide = true
	pad.Transparency = 1
	pad.Neutral = true
	pad.Duration = 0
	pad.Parent = Workspace
end

local function tryLaunchReservedMatch()
	if matchBootStarted or not matchTeleportData then
		return
	end
	matchBootStarted = true

	if arrivalTimeoutThread then
		local current = coroutine.running()
		if arrivalTimeoutThread ~= current then
			task.cancel(arrivalTimeoutThread)
		end
		arrivalTimeoutThread = nil
	end

	local data = matchTeleportData :: Types.MatchTeleportData
	local arrivedPlayers: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Parent then
			table.insert(arrivedPlayers, plr)
		end
	end
	if #arrivedPlayers == 0 then
		return
	end

	-- Wait briefly for each arrived player's character & HumanoidRootPart
	for _, plr in ipairs(arrivedPlayers) do
		local char = plr.Character or plr.CharacterAdded:Wait()
		if char and plr.Parent then
			char:WaitForChild("HumanoidRootPart", 8)
		end
	end

	local readyPlayers: { Player } = {}
	for _, plr in ipairs(arrivedPlayers) do
		if plr.Parent then
			table.insert(readyPlayers, plr)
		end
	end
	if #readyPlayers == 0 then
		return
	end

	if data.MatchConfig.IsTutorial and onTutorialMatchStartCallback then
		onTutorialMatchStartCallback(readyPlayers[1])
	else
		MatchService:StartMatch(readyPlayers, data.MatchConfig)
	end
end

local function handleMatchServerPlayerJoined(player: Player)
	if matchBootStarted then
		return
	end

	if not matchTeleportData then
		local ok, joinData = pcall(function()
			return player:GetJoinData()
		end)
		local rawTeleportData: any = if ok and type(joinData) == "table" then (joinData :: any).TeleportData else nil
		if type(rawTeleportData) == "table" and type(rawTeleportData.MatchConfig) == "table" then
			local parsed = rawTeleportData :: Types.MatchTeleportData
			matchTeleportData = parsed
			table.clear(expectedUserIdSet)
			expectedCount = 0
			if type(parsed.ExpectedUserIds) == "table" then
				for _, uid in ipairs(parsed.ExpectedUserIds) do
					if type(uid) == "number" and not expectedUserIdSet[uid] then
						expectedUserIdSet[uid] = true
						expectedCount += 1
					end
				end
			end
		else
			-- Direct join with no TeleportData: send player back to Lobby Place
			warn(string.format("[ServerTransferService] %s joined Match server without TeleportData; returning to Lobby.", player.Name))
			ServerTransferService:ReturnPlayersToLobby({ player })
			return
		end
	end

	-- Check if all expected squad members have arrived
	local arrivedExpected = 0
	for _, plr in ipairs(Players:GetPlayers()) do
		if expectedUserIdSet[plr.UserId] then
			arrivedExpected += 1
		end
	end

	if expectedCount <= 1 or arrivedExpected >= expectedCount then
		task.spawn(tryLaunchReservedMatch)
	elseif not arrivalTimeoutThread then
		local timeout = GameConfig.Places.MatchArrivalTimeoutSeconds or 12
		arrivalTimeoutThread = task.delay(timeout, function()
			arrivalTimeoutThread = nil
			tryLaunchReservedMatch()
		end)
	end
end

function ServerTransferService:Init()
	local role = self:GetServerRole()
	ReplicatedStorage:SetAttribute("ServerRole", role)

	if role == "Match" then
		WorldBuilder.ConfigureWinterEnvironment()
		createMatchStagingPad()
		MatchService:SetOnReturnPlayersToLobbyCallback(function(players: { Player })
			self:ReturnPlayersToLobby(players)
		end)
	end

	TeleportService.TeleportInitFailed:Connect(function(player: Player, teleportResult: Enum.TeleportResult, errorMessage: string)
		warn(
			string.format(
				"[ServerTransferService] TeleportInitFailed for %s (%s): %s",
				player.Name,
				tostring(teleportResult),
				errorMessage
			)
		)
		transferringUserIds[player.UserId] = nil
	end)
end

function ServerTransferService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		transferringUserIds[player.UserId] = nil
	end)

	local role = self:GetServerRole()
	print(string.format("[ServerTransferService] Running in '%s' server mode (PlaceId=%d)", role, game.PlaceId))

	if role == "Match" then
		for _, plr in ipairs(Players:GetPlayers()) do
			task.spawn(handleMatchServerPlayerJoined, plr)
		end
		Players.PlayerAdded:Connect(function(plr: Player)
			handleMatchServerPlayerJoined(plr)
		end)
	end
end

function ServerTransferService:_HandleMatchPlayerJoinedForTests(player: Player)
	handleMatchServerPlayerJoined(player)
end

function ServerTransferService:_ResetForTests(roleOverride: Types.ServerRole?, resetCallbacks: boolean?)
	if arrivalTimeoutThread then
		task.cancel(arrivalTimeoutThread)
		arrivalTimeoutThread = nil
	end
	cachedRole = roleOverride
	matchBootStarted = false
	matchTeleportData = nil
	table.clear(expectedUserIdSet)
	expectedCount = 0
	table.clear(transferringUserIds)
	if resetCallbacks then
		onTutorialMatchStartCallback = nil
	end
end

return ServerTransferService
