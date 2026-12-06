--!strict
--[[
	Network.luau
	Lightweight, zero-dependency typed RemoteEvent registry for Client-Server communication.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "SantaSquadNetwork"

export type RemoteName =
	"PartyAction"
	| "PartyUpdated"
	| "MatchStateUpdated"
	| "MatchEnded"
	| "BeginNPCAction"
	| "CancelNPCAction"
	| "NPCActionStarted"
	| "ExecuteNPCAction"
	| "NPCReaction"
	| "ProfileUpdated"
	| "HazardAlert"
	| "NoiseAlert"
	| "ShopAction"
	| "ShopFeedback"
	| "TutorialAction"
	| "TutorialStateUpdated"
	| "ReturnToLobby"
	| "PlayCutscene"
	| "CutsceneSkip"
	| "MonetizationAction"
	| "MonetizationFeedback"
	| "TriggerPerkSkill"
	| "PlayEmote"
	| "StopEmote"
	| "EmoteStateChanged"
	| "SetSprinting"
	| "BeginDoorMinigame"
	| "DoorMinigameMiss"
	| "DoorMinigameComplete"
	| "LobbyFeedback"

export type TransportOverride = {
	IsServer: boolean?,
	FireServer: ((name: RemoteName, ...any) -> ())?,
	FireClient: ((name: RemoteName, player: Player, ...any) -> ())?,
	FireClients: ((name: RemoteName, players: { Player }, ...any) -> ())?,
	FireAllClients: ((name: RemoteName, ...any) -> ())?,
	OnServerEvent: ((name: RemoteName, callback: (player: Player, ...any) -> ()) -> RBXScriptConnection)?,
	OnClientEvent: ((name: RemoteName, callback: (...any) -> ()) -> RBXScriptConnection)?,
}

local REMOTE_NAMES: { RemoteName } = {
	"PartyAction",
	"PartyUpdated",
	"MatchStateUpdated",
	"MatchEnded",
	"BeginNPCAction",
	"CancelNPCAction",
	"NPCActionStarted",
	"ExecuteNPCAction",
	"NPCReaction",
	"ProfileUpdated",
	"HazardAlert",
	"NoiseAlert",
	"ShopAction",
	"ShopFeedback",
	"TutorialAction",
	"TutorialStateUpdated",
	"ReturnToLobby",
	"PlayCutscene",
	"CutsceneSkip",
	"MonetizationAction",
	"MonetizationFeedback",
	"TriggerPerkSkill",
	"PlayEmote",
	"StopEmote",
	"EmoteStateChanged",
	"SetSprinting",
	"BeginDoorMinigame",
	"DoorMinigameMiss",
	"DoorMinigameComplete",
	"LobbyFeedback",
}

local Network = {}
Network.REMOTE_NAMES = REMOTE_NAMES

local remotesCache: { [string]: RemoteEvent } = {}
local initialized = false
local transportOverride: TransportOverride? = nil

local function isServerContext(): boolean
	if transportOverride and transportOverride.IsServer ~= nil then
		return transportOverride.IsServer
	end
	return RunService:IsServer()
end

local function isClientContext(): boolean
	if transportOverride and transportOverride.IsServer ~= nil then
		return not transportOverride.IsServer
	end
	return RunService:IsClient()
end

function Network.Init()
	if initialized then
		return
	end
	initialized = true

	if isServerContext() then
		local existingFolder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		local folder: Folder
		if existingFolder and existingFolder:IsA("Folder") then
			folder = existingFolder
		else
			local newFolder = Instance.new("Folder")
			newFolder.Name = FOLDER_NAME
			newFolder.Parent = ReplicatedStorage
			folder = newFolder
		end

		for _, name in ipairs(REMOTE_NAMES) do
			local key = name :: string
			local existing = folder:FindFirstChild(key)
			if existing and existing:IsA("RemoteEvent") then
				remotesCache[key] = existing
			else
				local remote = Instance.new("RemoteEvent")
				remote.Name = key
				remote.Parent = folder
				remotesCache[key] = remote
			end
		end
	else
		local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, 15) :: Folder?
		assert(folder, "[Network] Failed to locate SantaSquadNetwork folder in ReplicatedStorage")

		for _, name in ipairs(REMOTE_NAMES) do
			local key = name :: string
			local remote = folder:WaitForChild(key, 10) :: RemoteEvent?
			assert(remote, string.format("[Network] Missing RemoteEvent '%s'", key))
			remotesCache[key] = remote
		end
	end
end

function Network.GetRemote(name: RemoteName): RemoteEvent
	if not initialized then
		Network.Init()
	end
	local remote = remotesCache[name :: string]
	assert(remote, string.format("[Network] Unknown RemoteEvent '%s'", tostring(name)))
	return remote
end

function Network.FireServer(name: RemoteName, ...: any)
	assert(isClientContext(), "[Network] FireServer can only be called from the client")
	local remote = Network.GetRemote(name)
	if transportOverride and transportOverride.FireServer then
		transportOverride.FireServer(name, ...)
		return
	end
	remote:FireServer(...)
end

function Network.FireClient(name: RemoteName, player: Player, ...: any)
	assert(isServerContext(), "[Network] FireClient can only be called from the server")
	local remote = Network.GetRemote(name)
	if transportOverride and transportOverride.FireClient then
		transportOverride.FireClient(name, player, ...)
		return
	end
	remote:FireClient(player, ...)
end

function Network.FireClients(name: RemoteName, players: { Player }, ...: any)
	assert(isServerContext(), "[Network] FireClients can only be called from the server")
	local remote = Network.GetRemote(name)
	if transportOverride and transportOverride.FireClients then
		transportOverride.FireClients(name, players, ...)
		return
	end
	if transportOverride and transportOverride.FireClient then
		for _, player in ipairs(players) do
			if player and player.Parent then
				transportOverride.FireClient(name, player, ...)
			end
		end
		return
	end
	for _, player in ipairs(players) do
		if player and player.Parent then
			remote:FireClient(player, ...)
		end
	end
end

function Network.FireAllClients(name: RemoteName, ...: any)
	assert(isServerContext(), "[Network] FireAllClients can only be called from the server")
	local remote = Network.GetRemote(name)
	if transportOverride and transportOverride.FireAllClients then
		transportOverride.FireAllClients(name, ...)
		return
	end
	remote:FireAllClients(...)
end

function Network.OnServerEvent(name: RemoteName, callback: (player: Player, ...any) -> ()): RBXScriptConnection
	assert(isServerContext(), "[Network] OnServerEvent can only be connected on the server")
	local remote = Network.GetRemote(name)
	if transportOverride and transportOverride.OnServerEvent then
		return transportOverride.OnServerEvent(name, callback)
	end
	return remote.OnServerEvent:Connect(callback)
end

function Network.OnClientEvent(name: RemoteName, callback: (...any) -> ()): RBXScriptConnection
	assert(isClientContext(), "[Network] OnClientEvent can only be connected on the client")
	local remote = Network.GetRemote(name)
	if transportOverride and transportOverride.OnClientEvent then
		return transportOverride.OnClientEvent(name, callback)
	end
	return remote.OnClientEvent:Connect(callback)
end

function Network._SetTransportOverrideForTests(override: TransportOverride?)
	transportOverride = override
end

function Network._ResetForTests()
	initialized = false
	transportOverride = nil
	table.clear(remotesCache)
	local existingFolder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existingFolder then
		existingFolder:Destroy()
	end
end

return Network
