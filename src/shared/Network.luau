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
local remotesCache: { [RemoteName]: RemoteEvent } = {}
local initialized = false

function Network.Init()
	if initialized then
		return
	end
	initialized = true

	if RunService:IsServer() then
		local folder = ReplicatedStorage:FindFirstChild(FOLDER_NAME) :: Folder?
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = FOLDER_NAME
			folder.Parent = ReplicatedStorage
		end

		for _, name in ipairs(REMOTE_NAMES) do
			local existing = (folder :: Folder):FindFirstChild(name) :: RemoteEvent?
			if not existing then
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = folder
				remotesCache[name] = remote
			else
				remotesCache[name] = existing
			end
		end
	else
		local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME, 15) :: Folder?
		assert(folder, "[Network] Failed to locate SantaSquadNetwork folder in ReplicatedStorage")

		for _, name in ipairs(REMOTE_NAMES) do
			local remote = folder:WaitForChild(name, 10) :: RemoteEvent?
			assert(remote, string.format("[Network] Missing RemoteEvent '%s'", name))
			remotesCache[name] = remote
		end
	end
end

function Network.GetRemote(name: RemoteName): RemoteEvent
	if not initialized then
		Network.Init()
	end
	local remote = remotesCache[name]
	assert(remote, string.format("[Network] Unknown RemoteEvent '%s'", tostring(name)))
	return remote
end

function Network.FireServer(name: RemoteName, ...: any)
	assert(RunService:IsClient(), "[Network] FireServer can only be called from the client")
	Network.GetRemote(name):FireServer(...)
end

function Network.FireClient(name: RemoteName, player: Player, ...: any)
	assert(RunService:IsServer(), "[Network] FireClient can only be called from the server")
	Network.GetRemote(name):FireClient(player, ...)
end

function Network.FireClients(name: RemoteName, players: { Player }, ...: any)
	assert(RunService:IsServer(), "[Network] FireClients can only be called from the server")
	local remote = Network.GetRemote(name)
	for _, player in ipairs(players) do
		if player and player.Parent then
			remote:FireClient(player, ...)
		end
	end
end

function Network.FireAllClients(name: RemoteName, ...: any)
	assert(RunService:IsServer(), "[Network] FireAllClients can only be called from the server")
	Network.GetRemote(name):FireAllClients(...)
end

function Network.OnServerEvent(name: RemoteName, callback: (player: Player, ...any) -> ()): RBXScriptConnection
	assert(RunService:IsServer(), "[Network] OnServerEvent can only be connected on the server")
	return Network.GetRemote(name).OnServerEvent:Connect(callback)
end

function Network.OnClientEvent(name: RemoteName, callback: (...any) -> ()): RBXScriptConnection
	assert(RunService:IsClient(), "[Network] OnClientEvent can only be connected on the client")
	return Network.GetRemote(name).OnClientEvent:Connect(callback)
end

return Network
