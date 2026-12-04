--!strict
--[[
	init.server.luau
	Server bootstrapper for "SANTA MADNESS".
	Initializes the Network registry and runs all Services in deterministic lifecycle order.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))

local ServicesFolder = script:WaitForChild("Services")
local DataService = require(ServicesFolder:WaitForChild("DataService"))
local ShopService = require(ServicesFolder:WaitForChild("ShopService"))
local MonetizationService = require(ServicesFolder:WaitForChild("MonetizationService"))
local ScoreService = require(ServicesFolder:WaitForChild("ScoreService"))
local NPCService = require(ServicesFolder:WaitForChild("NPCService"))
local HouseService = require(ServicesFolder:WaitForChild("HouseService"))
local MatchService = require(ServicesFolder:WaitForChild("MatchService"))
local ServerTransferService = require(ServicesFolder:WaitForChild("ServerTransferService"))
local LobbyMatchmaker = require(ServicesFolder:WaitForChild("LobbyMatchmaker"))
local LobbyParkourService = require(ServicesFolder:WaitForChild("LobbyParkourService"))
local TutorialService = require(ServicesFolder:WaitForChild("TutorialService"))
local EmoteService = require(ServicesFolder:WaitForChild("EmoteService"))

local serverRole = ServerTransferService:GetServerRole()

local orderedServices: { { Name: string, Module: any } } = {
	{ Name = "DataService", Module = DataService },
	{ Name = "ShopService", Module = ShopService },
	{ Name = "MonetizationService", Module = MonetizationService },
	{ Name = "ScoreService", Module = ScoreService },
	{ Name = "NPCService", Module = NPCService },
	{ Name = "HouseService", Module = HouseService },
	{ Name = "MatchService", Module = MatchService },
	{ Name = "ServerTransferService", Module = ServerTransferService },
}
if serverRole ~= "Match" then
	table.insert(orderedServices, { Name = "LobbyMatchmaker", Module = LobbyMatchmaker })
	table.insert(orderedServices, { Name = "LobbyParkourService", Module = LobbyParkourService })
end
table.insert(orderedServices, { Name = "TutorialService", Module = TutorialService })
table.insert(orderedServices, { Name = "EmoteService", Module = EmoteService })

-- 1. Initialize Network Remotes
Network.Init()

-- 2. Synchronous :Init() phase
for _, entry in ipairs(orderedServices) do
	if type(entry.Module.Init) == "function" then
		entry.Module:Init()
	end
end

-- 3. Asynchronous :Start() phase
for _, entry in ipairs(orderedServices) do
	if type(entry.Module.Start) == "function" then
		task.spawn(function()
			entry.Module:Start()
		end)
	end
end

print("[SantaSquad Server] All Services initialized and started.")
