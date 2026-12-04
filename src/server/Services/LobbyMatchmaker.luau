--!strict
--[[
	LobbyMatchmaker.luau
	Manages the Main Lobby hub, 1-4 player interactive party stations,
	Party Leader Level & Difficulty selection, ready checks, and match countdowns.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))

local MatchService = require(script.Parent.MatchService)
local NPCService = require(script.Parent.NPCService)
local ServerTransferService = require(script.Parent.ServerTransferService)

type StationRecord = {
	Built: WorldBuilder.BuiltStation,
	Party: Types.PartyState,
	CountdownThread: thread?,
	TouchDebounce: { [number]: number },
}

local LobbyMatchmaker = {}
local stationsById: { [string]: StationRecord } = {}
local playerStationMap: { [number]: string } = {}

local function getReadyCount(party: Types.PartyState): number
	local count = 0
	for _, userId in ipairs(party.Members) do
		if party.ReadyMembers[userId] then
			count += 1
		end
	end
	return count
end

local function updateStationVisuals(record: StationRecord)
	local party = record.Party
	local memberCount = #party.Members
	local readyCount = getReadyCount(party)

	local levelDef = GameConfig.Levels[party.LevelId] or GameConfig.Levels.SuburbanSnowdrift
	local diffDef = GameConfig.Difficulties[party.Difficulty] or GameConfig.Difficulties.Normal

	if party.CountdownRemaining then
		record.Built.StatusLabel.Text = string.format(
			"🚀 LAUNCHING IN %ds (%d/%d READY)",
			party.CountdownRemaining,
			readyCount,
			memberCount
		)
		record.Built.StatusLabel.TextColor3 = Color3.fromRGB(255, 225, 75)
		record.Built.PadPart.Color = Color3.fromRGB(245, 185, 45)
	elseif memberCount > 0 then
		record.Built.StatusLabel.Text =
			string.format("🎅 %d / %d SQUAD • %d READY", memberCount, GameConfig.MaxPartySize, readyCount)
		record.Built.StatusLabel.TextColor3 = Color3.fromRGB(110, 255, 165)
		record.Built.PadPart.Color = Color3.fromRGB(60, 210, 130)
	else
		record.Built.StatusLabel.Text = "0 / 4 Players | Step on Pad to Join!"
		record.Built.StatusLabel.TextColor3 = Color3.fromRGB(190, 235, 255)
		record.Built.PadPart.Color = Color3.fromRGB(55, 175, 215)
	end

	record.Built.SubStatusLabel.Text = string.format("%s • %s", levelDef.DisplayName, diffDef.DisplayName)
end

local function broadcastPartyState(record: StationRecord)
	updateStationVisuals(record)
	Network.FireAllClients("PartyUpdated", record.Party)
end

local function cancelCountdown(record: StationRecord)
	if record.CountdownThread then
		task.cancel(record.CountdownThread)
		record.CountdownThread = nil
	end
	record.Party.CountdownRemaining = nil
end

local function evaluatePartyCountdown(record: StationRecord)
	local party = record.Party
	if party.IsLaunching then
		return
	end

	local memberCount = #party.Members
	local readyCount = getReadyCount(party)

	if memberCount == 0 or readyCount == 0 then
		cancelCountdown(record)
		broadcastPartyState(record)
		return
	end

	local allReady = (readyCount == memberCount)
	local targetDuration = if allReady
		then GameConfig.PartyCountdownSeconds
		else GameConfig.PartialReadyCountdownSeconds

	-- If countdown already running and we just transitioned to allReady, shorten it
	if party.CountdownRemaining and allReady and party.CountdownRemaining > GameConfig.PartyCountdownSeconds then
		party.CountdownRemaining = GameConfig.PartyCountdownSeconds
		broadcastPartyState(record)
		return
	end

	if record.CountdownThread then
		return
	end

	party.CountdownRemaining = targetDuration
	broadcastPartyState(record)

	record.CountdownThread = task.spawn(function()
		while party.CountdownRemaining and party.CountdownRemaining > 0 do
			task.wait(1)
			if #party.Members == 0 or getReadyCount(party) == 0 then
				party.CountdownRemaining = nil
				record.CountdownThread = nil
				broadcastPartyState(record)
				return
			end
			party.CountdownRemaining = (party.CountdownRemaining :: number) - 1
			broadcastPartyState(record)
		end

		record.CountdownThread = nil
		LobbyMatchmaker:LaunchParty(record)
	end)
end

function LobbyMatchmaker:LaunchParty(record: StationRecord)
	local party = record.Party
	if party.IsLaunching or #party.Members == 0 then
		return
	end
	party.IsLaunching = true
	party.CountdownRemaining = nil

	local partyPlayers: { Player } = {}
	for _, userId in ipairs(party.Members) do
		local plr = Players:GetPlayerByUserId(userId)
		if plr and not MatchService:IsPlayerInMatch(plr) then
			table.insert(partyPlayers, plr)
		end
		playerStationMap[userId] = nil
	end

	-- Build MatchConfig from Leader selections
	local levelDef = GameConfig.Levels[party.LevelId] or GameConfig.Levels.SuburbanSnowdrift
	local diffDef = GameConfig.Difficulties[party.Difficulty] or GameConfig.Difficulties.Normal

	local matchConfig: Types.MatchConfig = {
		LevelId = levelDef.Id,
		Difficulty = diffDef.Id,
		MaxPlayers = GameConfig.MaxPartySize,
		HouseCount = levelDef.BaseHouseCount + diffDef.HouseCountBonus,
		TimeLimitSeconds = diffDef.TimeLimitSeconds,
		Seed = math.floor(os.clock() * 1000) + math.random(1, 99999),
	}

	-- Reset station party state for the next squad in the lobby
	party.LeaderUserId = nil
	party.Members = {}
	party.ReadyMembers = {}
	party.CountdownRemaining = nil
	party.IsLaunching = false
	broadcastPartyState(record)

	if #partyPlayers > 0 then
		ServerTransferService:LaunchParty(partyPlayers, matchConfig)
	end
end

function LobbyMatchmaker:JoinStation(player: Player, stationId: string)
	if MatchService:IsPlayerInMatch(player) or ServerTransferService:IsPlayerTransferring(player) then
		return
	end

	local record = stationsById[stationId]
	if not record or record.Party.IsLaunching then
		return
	end

	local currentStationId = playerStationMap[player.UserId]
	if currentStationId == stationId then
		return
	elseif currentStationId then
		self:LeaveStation(player)
	end

	local party = record.Party
	if #party.Members >= GameConfig.MaxPartySize then
		return
	end

	table.insert(party.Members, player.UserId)
	party.ReadyMembers[player.UserId] = false
	playerStationMap[player.UserId] = stationId

	if not party.LeaderUserId then
		party.LeaderUserId = player.UserId
	end

	evaluatePartyCountdown(record)
	broadcastPartyState(record)
end

function LobbyMatchmaker:LeaveStation(player: Player)
	local stationId = playerStationMap[player.UserId]
	if not stationId then
		return
	end

	playerStationMap[player.UserId] = nil
	local record = stationsById[stationId]
	if not record then
		return
	end

	local party = record.Party
	for i, userId in ipairs(party.Members) do
		if userId == player.UserId then
			table.remove(party.Members, i)
			break
		end
	end
	party.ReadyMembers[player.UserId] = nil

	if party.LeaderUserId == player.UserId then
		party.LeaderUserId = party.Members[1]
	end

	evaluatePartyCountdown(record)
	broadcastPartyState(record)
end

function LobbyMatchmaker:SetConfig(player: Player, levelId: string, difficulty: Types.Difficulty)
	local stationId = playerStationMap[player.UserId]
	if not stationId then
		return
	end

	local record = stationsById[stationId]
	if not record or record.Party.LeaderUserId ~= player.UserId then
		return
	end

	if GameConfig.Levels[levelId] then
		record.Party.LevelId = levelId
	end
	if GameConfig.Difficulties[difficulty] then
		record.Party.Difficulty = difficulty
	end

	broadcastPartyState(record)
end

function LobbyMatchmaker:ToggleReady(player: Player)
	local stationId = playerStationMap[player.UserId]
	if not stationId then
		return
	end

	local record = stationsById[stationId]
	if not record then
		return
	end

	local current = record.Party.ReadyMembers[player.UserId] == true
	record.Party.ReadyMembers[player.UserId] = not current

	evaluatePartyCountdown(record)
	broadcastPartyState(record)
end

function LobbyMatchmaker:Init()
	if ServerTransferService:GetServerRole() == "Match" then
		return
	end
	local _, spawnCF, builtStations, practiceSlots = WorldBuilder.BuildLobby()
	MatchService:SetLobbySpawnCFrame(spawnCF)
	NPCService:SpawnPracticeYardNPCs(practiceSlots)

	for _, built in ipairs(builtStations) do
		local initialParty: Types.PartyState = {
			StationId = built.StationId,
			LeaderUserId = nil,
			Members = {},
			ReadyMembers = {},
			LevelId = "SuburbanSnowdrift",
			Difficulty = "Normal",
			CountdownRemaining = nil,
			IsLaunching = false,
		}

		local record: StationRecord = {
			Built = built,
			Party = initialParty,
			CountdownThread = nil,
			TouchDebounce = {},
		}
		stationsById[built.StationId] = record
		updateStationVisuals(record)

		-- Step onto physical Sleigh Portal Pad to join party
		built.PadPart.Touched:Connect(function(hit: BasePart)
			local character = hit.Parent
			if not character then
				return
			end
			local player = Players:GetPlayerFromCharacter(character)
			if not player then
				return
			end

			local now = os.clock()
			if record.TouchDebounce[player.UserId] and now - record.TouchDebounce[player.UserId] < 1.5 then
				return
			end
			record.TouchDebounce[player.UserId] = now

			self:JoinStation(player, built.StationId)
		end)
	end

	Network.OnServerEvent("PartyAction", function(player: Player, action: any, arg1: any, arg2: any)
		if type(action) ~= "string" then
			return
		end

		if action == "Join" and type(arg1) == "string" then
			self:JoinStation(player, arg1)
		elseif action == "Leave" then
			self:LeaveStation(player)
		elseif action == "SetConfig" and type(arg1) == "string" and type(arg2) == "string" then
			self:SetConfig(player, arg1, arg2 :: Types.Difficulty)
		elseif action == "ToggleReady" then
			self:ToggleReady(player)
		elseif action == "ForceStart" then
			local stId = playerStationMap[player.UserId]
			local rec = if stId then stationsById[stId] else nil
			if rec and rec.Party.LeaderUserId == player.UserId then
				cancelCountdown(rec)
				self:LaunchParty(rec)
			end
		elseif action == "RequestSync" then
			for _, rec in pairs(stationsById) do
				Network.FireClient("PartyUpdated", player, rec.Party)
			end
		end
	end)
end

function LobbyMatchmaker:Start()
	if ServerTransferService:GetServerRole() == "Match" then
		return
	end
	Players.PlayerAdded:Connect(function(player: Player)
		task.defer(function()
			for _, rec in pairs(stationsById) do
				Network.FireClient("PartyUpdated", player, rec.Party)
			end
		end)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		self:LeaveStation(player)
	end)
end

return LobbyMatchmaker
