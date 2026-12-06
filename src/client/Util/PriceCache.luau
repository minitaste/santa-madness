--!strict
--[[
	PriceCache.luau
	Client-side cache of live, regionally-adjusted Robux prices fetched via
	MarketplaceService:GetProductInfo(). Must run on the client so Roblox returns
	the local player's Regional Pricing for each GamePass and Developer Product.
	Falls back to MonetizationConfig static PriceRobux when an item has AssetId == 0
	or while the live fetch is still in flight.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))

local PriceCache = {}

local gamePassPrices: { [string]: number } = {}
local devProductPrices: { [string]: number } = {}
local listeners: { () -> () } = {}
local fetchStarted = false
local notifyScheduled = false

local function notifyListeners()
	if notifyScheduled then
		return
	end
	notifyScheduled = true
	task.defer(function()
		notifyScheduled = false
		for _, callback in ipairs(listeners) do
			task.spawn(callback)
		end
	end)
end

function PriceCache.OnPricesUpdated(callback: () -> ())
	table.insert(listeners, callback)
end

function PriceCache.GetGamePassPrice(passKey: string?, fallback: number?): number
	if passKey then
		local live = gamePassPrices[passKey]
		if live then
			return live
		end
		local def = (MonetizationConfig.GamePasses :: any)[passKey]
		if def and type(def.PriceRobux) == "number" then
			return def.PriceRobux
		end
	end
	return fallback or 0
end

function PriceCache.GetDevProductPrice(prodKey: string?, fallback: number?): number
	if prodKey then
		local live = devProductPrices[prodKey]
		if live then
			return live
		end
		local def = (MonetizationConfig.DevProducts :: any)[prodKey]
		if def and type(def.PriceRobux) == "number" then
			return def.PriceRobux
		end
	end
	return fallback or 0
end

function PriceCache.StartFetch()
	if fetchStarted then
		return
	end
	fetchStarted = true

	-- Fetch all configured GamePasses
	for passKey, passDef in pairs(MonetizationConfig.GamePasses) do
		if passDef.AssetId and passDef.AssetId > 0 then
			local assetId = passDef.AssetId
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(assetId, Enum.InfoType.GamePass)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					gamePassPrices[passKey] = info.PriceInRobux
					notifyListeners()
				end
			end)
		end
	end

	-- Fetch all configured Developer Products
	for prodKey, prodDef in pairs(MonetizationConfig.DevProducts) do
		if prodDef.AssetId and prodDef.AssetId > 0 then
			local assetId = prodDef.AssetId
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfo(assetId, Enum.InfoType.Product)
				end)
				if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
					devProductPrices[prodKey] = info.PriceInRobux
					notifyListeners()
				end
			end)
		end
	end
end

function PriceCache._ResetForTests()
	table.clear(gamePassPrices)
	table.clear(devProductPrices)
	table.clear(listeners)
	fetchStarted = false
	notifyScheduled = false
end

return PriceCache
