--!strict
--[[
	init.client.luau
	Client bootstrapper for "SANTA MADNESS".
	Initializes the Network registry and runs all Client Controllers in deterministic order.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))

local ControllersFolder = script:WaitForChild("Controllers")
local SoundController = require(ControllersFolder:WaitForChild("SoundController"))
local CutsceneController = require(ControllersFolder:WaitForChild("CutsceneController"))
local UIController = require(ControllersFolder:WaitForChild("UIController"))
local ShopController = require(ControllersFolder:WaitForChild("ShopController"))
local WardrobeController = require(ControllersFolder:WaitForChild("WardrobeController"))
local LobbyController = require(ControllersFolder:WaitForChild("LobbyController"))
local LobbyAmbientController = require(ControllersFolder:WaitForChild("LobbyAmbientController"))
local NPCAnimationController = require(ControllersFolder:WaitForChild("NPCAnimationController"))
local InteractionController = require(ControllersFolder:WaitForChild("InteractionController"))
local EmoteController = require(ControllersFolder:WaitForChild("EmoteController"))
local DoorMinigameController = require(ControllersFolder:WaitForChild("DoorMinigameController"))
local TutorialController = require(ControllersFolder:WaitForChild("TutorialController"))

local orderedControllers: { { Name: string, Module: any } } = {
	{ Name = "SoundController", Module = SoundController },
	{ Name = "CutsceneController", Module = CutsceneController },
	{ Name = "UIController", Module = UIController },
	{ Name = "ShopController", Module = ShopController },
	{ Name = "WardrobeController", Module = WardrobeController },
	{ Name = "LobbyController", Module = LobbyController },
	{ Name = "LobbyAmbientController", Module = LobbyAmbientController },
	{ Name = "NPCAnimationController", Module = NPCAnimationController },
	{ Name = "InteractionController", Module = InteractionController },
	{ Name = "EmoteController", Module = EmoteController },
	{ Name = "DoorMinigameController", Module = DoorMinigameController },
	{ Name = "TutorialController", Module = TutorialController },
}

-- 1. Connect to Network Remotes
Network.Init()

-- 2. Synchronous :Init() phase
for _, entry in ipairs(orderedControllers) do
	if type(entry.Module.Init) == "function" then
		entry.Module:Init()
	end
end

-- Keep Shop modal & GTA 3D Wardrobe mutually exclusive without circular requires
ShopController:SetOnBeforeOpenCallback(function()
	if WardrobeController:IsOpen() then
		WardrobeController:SetOpen(false)
	end
end)
ShopController:SetOnOpenWardrobeCallback(function()
	WardrobeController:SetOpen(true)
end)
WardrobeController:SetOnBeforeOpenCallback(function()
	ShopController:SetOpen(false)
end)

-- Wire mobile Hold-to-Sprint & clickable Sleigh Dash HUD buttons to InteractionController without circular requires
UIController:SetOnSprintHoldCallback(function(isSprinting: boolean)
	InteractionController:SetSprinting(isSprinting)
end)
UIController:SetOnSleighDashCallback(function(): boolean
	return InteractionController:TriggerHyperSleighDash()
end)

-- 3. Asynchronous :Start() phase
for _, entry in ipairs(orderedControllers) do
	if type(entry.Module.Start) == "function" then
		task.spawn(function()
			entry.Module:Start()
		end)
	end
end

print("[SantaSquad Client] All Controllers initialized and started.")
