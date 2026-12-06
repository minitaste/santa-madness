--!strict
--[[
	MonetizationService.luau
	Server-authoritative MarketplaceService handler for GamePasses and Developer Products:
	- Syncs owned GamePasses via UserOwnsGamePassAsync on player join
	- Handles live GamePass purchases via PromptGamePassPurchaseFinished
	- Implements idempotent MarketplaceService.ProcessReceipt for Developer Products
	- Provides safe Studio Mock Purchase fallback when AssetId == 0 in Roblox Studio
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))

local DataService = require(script.Parent.DataService)
local ShopService = require(script.Parent.ShopService)

export type CanUseSquadBoostCallback = (player: Player, rewardType: Types.DevProductRewardType) -> (boolean, string?)
export type ApplySquadBoostCallback = (player: Player, rewardType: Types.DevProductRewardType, amount: number) -> boolean

local MonetizationService = {}
local inFlightReceipts: { [string]: boolean } = {}
local canUseSquadBoostCallback: CanUseSquadBoostCallback? = nil
local applySquadBoostCallback: ApplySquadBoostCallback? = nil

function MonetizationService:SetSquadBoostCallbacks(
	canUseCallback: CanUseSquadBoostCallback,
	applyCallback: ApplySquadBoostCallback
)
	canUseSquadBoostCallback = canUseCallback
	applySquadBoostCallback = applyCallback
end

local function hasEntry(list: { string }, value: string): boolean
	for _, entry in ipairs(list) do
		if entry == value then
			return true
		end
	end
	return false
end

local function grantGamePassToPlayer(player: Player, passDef: Types.GamePassDefinition, isSilentSync: boolean)
	local profile = DataService:GetProfile(player)
	local alreadyOwned = profile.OwnedGamePasses[passDef.Key] == true
	profile.OwnedGamePasses[passDef.Key] = true

	-- Grant associated Robux-only Perk if any
	if passDef.GrantsPerkId and not hasEntry(profile.OwnedPerks, passDef.GrantsPerkId) then
		table.insert(profile.OwnedPerks, passDef.GrantsPerkId)
		-- Auto-equip if player has an open perk slot
		local maxSlots = DataService:GetMaxPerkSlots(player)
		if #profile.EquippedPerks < maxSlots and not hasEntry(profile.EquippedPerks, passDef.GrantsPerkId) then
			table.insert(profile.EquippedPerks, passDef.GrantsPerkId)
		end
	end

	-- Grant associated Robux-only Skin if any
	if passDef.GrantsSkinId and not hasEntry(profile.UnlockedSkins, passDef.GrantsSkinId) then
		table.insert(profile.UnlockedSkins, passDef.GrantsSkinId)
		if not isSilentSync then
			profile.EquippedSkin = passDef.GrantsSkinId
		end
	end

	DataService:SyncProfile(player)
	ShopService:ApplyLoadoutToPlayer(player)

	if not isSilentSync then
		task.spawn(function()
			DataService:SaveProfile(player)
		end)
		if not alreadyOwned then
			Network.FireClient(
				"MonetizationFeedback",
				player,
				true,
				string.format("💎 Unlocked %s %s!", passDef.Icon, passDef.DisplayName)
			)
		end
	end
end

local function grantDevProductToPlayer(player: Player, prodDef: Types.DevProductDefinition): boolean
	if prodDef.RewardType == "CandyCanes" then
		DataService:GrantCandyCanes(player, prodDef.RewardAmount)
		Network.FireClient(
			"MonetizationFeedback",
			player,
			true,
			string.format("🍬 Received +%d Candy Canes!", prodDef.RewardAmount)
		)
		return true
	elseif prodDef.RewardType == "Consumable" then
		local itemId = prodDef.RewardItemId
		if not itemId then
			return false
		end
		DataService:GrantConsumable(player, itemId, prodDef.RewardAmount)
		Network.FireClient(
			"MonetizationFeedback",
			player,
			true,
			string.format("%s Received +%d %s!", prodDef.Icon, prodDef.RewardAmount, prodDef.DisplayName)
		)
		return true
	elseif prodDef.RewardType == "SquadNoiseReset" or prodDef.RewardType == "SquadTimeFreeze" then
		if not applySquadBoostCallback then
			return false
		end
		local applied = applySquadBoostCallback(player, prodDef.RewardType, prodDef.RewardAmount)
		if applied then
			Network.FireClient(
				"MonetizationFeedback",
				player,
				true,
				string.format("%s Activated %s for your squad!", prodDef.Icon, prodDef.DisplayName)
			)
		end
		return applied
	end
	return false
end

function MonetizationService:SyncPlayerGamePasses(player: Player)
	if not player or not player.Parent then
		return
	end
	-- Ensure profile is loaded first
	DataService:GetProfile(player)

	for _, passKey in ipairs(MonetizationConfig.GamePassOrder) do
		local passDef = MonetizationConfig.GamePasses[passKey]
		if passDef and passDef.AssetId > 0 then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, passDef.AssetId)
			end)
			if ok and owns and player.Parent then
				grantGamePassToPlayer(player, passDef, true)
			end
		end
	end
end

function MonetizationService:HandleMonetizationAction(player: Player, kind: any, key: any)
	if type(kind) ~= "string" or type(key) ~= "string" then
		return
	end

	local isUnlimited = DataService:IsUnlimitedPlayer(player)

	if kind == "GamePass" then
		local passDef = (MonetizationConfig.GamePasses :: any)[key] :: Types.GamePassDefinition?
		if not passDef then
			return
		end

		if DataService:HasGamePass(player, passDef.Key) then
			Network.FireClient("MonetizationFeedback", player, true, string.format("You already own %s!", passDef.DisplayName))
			return
		end

		if isUnlimited then
			grantGamePassToPlayer(player, passDef, false)
		elseif passDef.AssetId > 0 then
			pcall(function()
				MarketplaceService:PromptGamePassPurchase(player, passDef.AssetId)
			end)
		elseif RunService:IsStudio() and MonetizationConfig.AllowStudioMockPurchases then
			grantGamePassToPlayer(player, passDef, false)
			Network.FireClient(
				"MonetizationFeedback",
				player,
				true,
				string.format("[Studio Mock] Unlocked %s %s (%d R$)!", passDef.Icon, passDef.DisplayName, passDef.PriceRobux)
			)
		else
			Network.FireClient(
				"MonetizationFeedback",
				player,
				false,
				"This GamePass is not configured with a live Roblox AssetId yet."
			)
		end
	elseif kind == "DevProduct" then
		local prodDef = (MonetizationConfig.DevProducts :: any)[key] :: Types.DevProductDefinition?
		if not prodDef then
			return
		end

		if prodDef.InMatchOnly and canUseSquadBoostCallback then
			local allowed, reason = canUseSquadBoostCallback(player, prodDef.RewardType)
			if not allowed then
				Network.FireClient(
					"MonetizationFeedback",
					player,
					false,
					reason or "Cannot use this squad boost right now."
				)
				return
			end
		end

		if isUnlimited then
			local granted = grantDevProductToPlayer(player, prodDef)
			if not granted then
				Network.FireClient("MonetizationFeedback", player, false, "Could not apply boost right now.")
			end
		elseif prodDef.AssetId > 0 then
			pcall(function()
				MarketplaceService:PromptProductPurchase(player, prodDef.AssetId)
			end)
		elseif RunService:IsStudio() and MonetizationConfig.AllowStudioMockPurchases then
			local granted = grantDevProductToPlayer(player, prodDef)
			if granted then
				task.spawn(function()
					DataService:SaveProfile(player)
				end)
			else
				Network.FireClient("MonetizationFeedback", player, false, "Could not apply boost right now.")
			end
		else
			Network.FireClient(
				"MonetizationFeedback",
				player,
				false,
				"This Developer Product is not configured with a live Roblox ProductId yet."
			)
		end
	end
end

local function handleGamePassPurchaseFinished(player: Player, gamePassId: number, wasPurchased: boolean)
	if not wasPurchased or not player or not player.Parent then
		return
	end
	local passDef = MonetizationConfig.GetGamePassById(gamePassId)
	if passDef then
		grantGamePassToPlayer(player, passDef, false)
	end
end

local function processReceiptHandler(receiptInfo: {
	PlayerId: number,
	PlaceIdWherePurchased: number,
	PurchaseId: string,
	ProductId: number,
	CurrencyType: Enum.CurrencyType,
	CurrencySpent: number,
}): Enum.ProductPurchaseDecision
	local purchaseId = tostring(receiptInfo.PurchaseId)
	if inFlightReceipts[purchaseId] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player or not player.Parent then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local prodDef = MonetizationConfig.GetDevProductById(receiptInfo.ProductId)
	if not prodDef then
		warn(string.format("[MonetizationService] Unknown ProductId %d in ProcessReceipt", receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Idempotency check
	if DataService:HasProcessedReceipt(player, purchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	inFlightReceipts[purchaseId] = true
	local ok, granted = pcall(function()
		return grantDevProductToPlayer(player, prodDef)
	end)
	if not ok or not granted then
		inFlightReceipts[purchaseId] = nil
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	DataService:MarkReceiptProcessed(player, purchaseId)
	local saved = DataService:SaveProfile(player)
	inFlightReceipts[purchaseId] = nil

	if not saved then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService:Init()
	Network.OnServerEvent("MonetizationAction", function(player: Player, kind: any, key: any)
		self:HandleMonetizationAction(player, kind, key)
	end)

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(handleGamePassPurchaseFinished)
	MarketplaceService.ProcessReceipt = processReceiptHandler
end

function MonetizationService:Start()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			self:SyncPlayerGamePasses(player)
		end)
	end

	Players.PlayerAdded:Connect(function(player: Player)
		task.spawn(function()
			self:SyncPlayerGamePasses(player)
		end)
	end)
end

function MonetizationService:_ProcessReceiptForTests(receiptInfo: any): Enum.ProductPurchaseDecision
	return processReceiptHandler(receiptInfo)
end

function MonetizationService:_SimulateGamePassPurchaseFinishedForTests(
	player: Player,
	gamePassId: number,
	wasPurchased: boolean
)
	handleGamePassPurchaseFinished(player, gamePassId, wasPurchased)
end

function MonetizationService:_SetReceiptInFlightForTests(purchaseId: string, isInFlight: boolean?)
	if isInFlight ~= nil then
		inFlightReceipts[purchaseId] = isInFlight
	else
		inFlightReceipts[purchaseId] = nil :: any
	end
end

function MonetizationService:_ResetForTests(resetCallbacks: boolean?)
	table.clear(inFlightReceipts)
	if resetCallbacks then
		canUseSquadBoostCallback = nil
		applySquadBoostCallback = nil
	end
end

return MonetizationService
