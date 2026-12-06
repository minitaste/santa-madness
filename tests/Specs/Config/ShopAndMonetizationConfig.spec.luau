--!strict
--[[
	ShopAndMonetizationConfig.spec.luau
	Validates cross-catalog referential integrity between ShopConfig and MonetizationConfig,
	perk upgrade level curves, Candy Pack shortfall recommendations, and UnlimitedAccessConfig safety.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))
local UnlimitedAccessConfig = require(
	ServerScriptService:WaitForChild("Server"):WaitForChild("Config"):WaitForChild("UnlimitedAccessConfig")
)

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local afterEach = ctx.afterEach
	local expect = ctx.expect

	afterEach(function()
		UnlimitedAccessConfig.Enabled = false
		UnlimitedAccessConfig.AllowGameCreator = true
		TestAdapter.SetPlaceInfo(0, 999001, Enum.CreatorType.User)
	end)

	describe("ShopConfig <-> MonetizationConfig Cross-Catalog Integrity", function()
		it("maintains 1-to-1 order parity across Skins, Perks, Toys, and Consumables", function()
			for _, skinId in ipairs(ShopConfig.SkinOrder) do
				local def = ShopConfig.GetItem("Skin", skinId)
				expect(def).toBeDefined()
				expect(def and def.Id).toBe(skinId)
				expect(def and def.OutfitStyle).toBeDefined()
			end
			for _, perkId in ipairs(ShopConfig.PerkOrder) do
				local def = ShopConfig.GetItem("Perk", perkId)
				expect(def).toBeDefined()
				expect(def and def.Id).toBe(perkId)
			end
			for _, toyId in ipairs(ShopConfig.ToyOrder) do
				local def = ShopConfig.GetItem("Toy", toyId)
				expect(def).toBeDefined()
				expect(def and def.Id).toBe(toyId)
			end
			for _, consId in ipairs(ShopConfig.ConsumableOrder) do
				local def = ShopConfig.GetItem("Consumable", consId)
				expect(def).toBeDefined()
				expect(def and def.Id).toBe(consId)
				expect(def and def.IsConsumable).toBe(true)
			end
		end)

		it("links every Robux Shop item to a valid GamePass or DevProduct and vice-versa", function()
			for _, skinDef in pairs(ShopConfig.Skins) do
				if skinDef.Currency == "Robux" then
					expect(skinDef.GamePassKey).toBeDefined()
					local gp = (MonetizationConfig.GamePasses :: any)[skinDef.GamePassKey :: string]
					expect(gp).toBeDefined()
					expect(gp.GrantsSkinId).toBe(skinDef.Id)
				else
					expect(skinDef.PriceCandyCanes).toBeGreaterThanOrEqual(0)
				end
			end

			for _, perkDef in pairs(ShopConfig.Perks) do
				if perkDef.Currency == "Robux" then
					expect(perkDef.GamePassKey).toBeDefined()
					local gp = (MonetizationConfig.GamePasses :: any)[perkDef.GamePassKey :: string]
					expect(gp).toBeDefined()
					expect(gp.GrantsPerkId).toBe(perkDef.Id)
				else
					expect(perkDef.PriceCandyCanes).toBeGreaterThan(0)
					expect(perkDef.Levels).toBeDefined()
				end
			end

			for _, consDef in pairs(ShopConfig.Consumables) do
				if consDef.Currency == "Robux" then
					expect(consDef.DevProductKey).toBeDefined()
					local dp = (MonetizationConfig.DevProducts :: any)[consDef.DevProductKey :: string]
					expect(dp).toBeDefined()
					expect(dp.RewardItemId).toBe(consDef.Id)
				end
			end

			for _, gp in pairs(MonetizationConfig.GamePasses) do
				if gp.GrantsSkinId then
					expect(ShopConfig.Skins[gp.GrantsSkinId]).toBeDefined()
				end
				if gp.GrantsPerkId then
					expect(ShopConfig.Perks[gp.GrantsPerkId]).toBeDefined()
				end
			end
		end)

		it("has zero duplicate non-zero AssetIds across GamePasses and DevProducts", function()
			local seenPasses: { [number]: string } = {}
			for key, gp in pairs(MonetizationConfig.GamePasses) do
				if gp.AssetId > 0 then
					expect(seenPasses[gp.AssetId]).toBeNil()
					seenPasses[gp.AssetId] = key
					local found = MonetizationConfig.GetGamePassById(gp.AssetId)
					expect(found and found.Key).toBe(gp.Key)
				end
			end
			expect(MonetizationConfig.GetGamePassById(0)).toBeNil()
			expect(MonetizationConfig.GetGamePassById(-5)).toBeNil()

			local seenProds: { [number]: string } = {}
			for key, dp in pairs(MonetizationConfig.DevProducts) do
				if dp.AssetId > 0 then
					expect(seenProds[dp.AssetId]).toBeNil()
					seenProds[dp.AssetId] = key
					local found = MonetizationConfig.GetDevProductById(dp.AssetId)
					expect(found and found.Key).toBe(dp.Key)
				end
			end
			expect(MonetizationConfig.GetDevProductById(0)).toBeNil()
		end)

		it("validates contiguous Lv.1..MaxLevel perk progression with strictly rising upgrade costs", function()
			for perkId, perkDef in pairs(ShopConfig.Perks) do
				if perkDef.Levels then
					local maxLv = perkDef.MaxLevel or #perkDef.Levels
					expect(#perkDef.Levels).toBe(maxLv)
					expect(perkDef.Levels[1].UpgradeCost).toBe(0)

					local prevCost = 0
					local prevReqLv = 1
					for lv = 1, maxLv do
						local entry = perkDef.Levels[lv]
						expect(entry.Level).toBe(lv)
						expect(entry.RequiredPlayerLevel).toBeGreaterThanOrEqual(prevReqLv)
						if lv >= 2 then
							expect(entry.UpgradeCost).toBeGreaterThan(prevCost)
						end
						prevCost = entry.UpgradeCost
						prevReqLv = entry.RequiredPlayerLevel

						expect(ShopConfig.GetPerkLevelData(perkId, lv)).toBe(entry)
					end

					-- Clamping checks on GetPerkLevelData
					expect(ShopConfig.GetPerkLevelData(perkId, 0)).toBe(perkDef.Levels[1])
					expect(ShopConfig.GetPerkLevelData(perkId, 99)).toBe(perkDef.Levels[maxLv])
				else
					expect(ShopConfig.GetPerkLevelData(perkId, 1)).toBeNil()
				end
			end
		end)

		it("sorts Candy Packs ascending and recommends the smallest pack covering any shortfall", function()
			local packs = MonetizationConfig.GetCandyPacks()
			expect(#packs).toBe(4)
			for i = 2, #packs do
				expect(packs[i].RewardAmount).toBeGreaterThan(packs[i - 1].RewardAmount)
			end

			local recSmall = MonetizationConfig.GetRecommendedCandyPack(120)
			expect(recSmall and recSmall.Key).toBe("CandyPack_Small")

			local recExact = MonetizationConfig.GetRecommendedCandyPack(500)
			expect(recExact and recExact.Key).toBe("CandyPack_Small")

			local recMid = MonetizationConfig.GetRecommendedCandyPack(501)
			expect(recMid and recMid.Key).toBe("CandyPack_Medium")

			local recLarge = MonetizationConfig.GetRecommendedCandyPack(3200)
			expect(recLarge and recLarge.Key).toBe("CandyPack_Large")

			local recOverflow = MonetizationConfig.GetRecommendedCandyPack(50000)
			expect(recOverflow and recOverflow.Key).toBe("CandyPack_Mega")
		end)
	end)

	describe("UnlimitedAccessConfig Whitelist Guards", function()
		it("defaults to Enabled = false and rejects everyone while disabled", function()
			expect(UnlimitedAccessConfig.Enabled).toBe(false)
			local whitelistedPlr = TestAdapter.CreatePlayer(3705755331, "WhitelistedDev")
			expect(UnlimitedAccessConfig.IsWhitelisted(whitelistedPlr)).toBe(false)
			TestAdapter.DisconnectPlayer(whitelistedPlr)
		end)

		it("grants access to whitelisted UserIds and game creators only when Enabled = true", function()
			UnlimitedAccessConfig.Enabled = true
			local whitelistedPlr = TestAdapter.CreatePlayer(3705755331, "WhitelistedDev")
			local regularPlr = TestAdapter.CreatePlayer(111222, "NormalPlayer")
			expect(UnlimitedAccessConfig.IsWhitelisted(whitelistedPlr)).toBe(true)
			expect(UnlimitedAccessConfig.IsWhitelisted(regularPlr)).toBe(false)

			if TestAdapter.IsHeadlessLune() then
				TestAdapter.SetPlaceInfo(12345, 777888, Enum.CreatorType.User)
				local creatorPlr = TestAdapter.CreatePlayer(777888, "PlaceOwner")
				expect(UnlimitedAccessConfig.IsWhitelisted(creatorPlr)).toBe(true)

				TestAdapter.SetPlaceInfo(12345, 777888, Enum.CreatorType.Group)
				expect(UnlimitedAccessConfig.IsWhitelisted(creatorPlr)).toBe(false)
				TestAdapter.DisconnectPlayer(creatorPlr)
			end

			TestAdapter.DisconnectPlayer(whitelistedPlr)
			TestAdapter.DisconnectPlayer(regularPlr)
		end)
	end)
end
