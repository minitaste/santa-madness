--!strict
--[[
	MonetizationService.spec.luau
	Tests ProcessReceipt idempotency, duplicate PurchaseId safety, in-flight receipt guards,
	DataStore save failure rollback, GamePass join sync & live purchase auto-equip,
	InMatchOnly squad boost validation, and Studio mock purchase fallback.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local MonetizationService = require(Services:WaitForChild("MonetizationService"))
local MatchService = require(Services:WaitForChild("MatchService"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local expect = ctx.expect

	local spy: TestAdapter.NetworkSpyHandle
	local mockStore: any

	beforeEach(function()
		mockStore = TestAdapter.CreateMockDataStore("MonetizationStore")
		spy = TestAdapter.BootCoreServices(mockStore)
	end)

	describe("MonetizationService ProcessReceipt Idempotency & Fault Tolerance", function()
		it("grants Candy Pack & Consumable 5-Pack once and returns PurchaseGranted on duplicate replay", function()
			local plr = TestAdapter.CreatePlayer(4001, "Whale")
			local profile = DataService:LoadProfile(plr)
			expect(profile.CandyCanes).toBe(100)

			local smallPackId = MonetizationConfig.DevProducts.CandyPack_Small.AssetId
			local decision1 = MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "RECEIPT_CANDY_001",
				ProductId = smallPackId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 49,
			})
			expect(decision1).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			expect(profile.CandyCanes).toBe(600)

			-- Duplicate webhook/retry with identical PurchaseId must NOT double-grant!
			local decision2 = MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "RECEIPT_CANDY_001",
				ProductId = smallPackId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 49,
			})
			expect(decision2).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			expect(profile.CandyCanes).toBe(600)

			-- BusPassPack_5 grants 5 PatrolBusPass consumables
			local busPackId = MonetizationConfig.DevProducts.BusPassPack_5.AssetId
			local decision3 = MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "RECEIPT_BUS_001",
				ProductId = busPackId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 39,
			})
			expect(decision3).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			expect(DataService:GetConsumableCount(plr, "PatrolBusPass")).toBe(5)
		end)

		it("returns NotProcessedYet for offline players, unknown ProductIds, in-flight locks, or failed saves", function()
			local plr = TestAdapter.CreatePlayer(4002, "Buyer")
			DataService:LoadProfile(plr)
			local megaId = MonetizationConfig.DevProducts.CandyPack_Mega.AssetId

			-- Unknown ProductId
			expect(MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "REC_UNKNOWN",
				ProductId = 999999999,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 10,
			})).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)

			-- Offline player
			expect(MonetizationService:_ProcessReceiptForTests({
				PlayerId = 888888,
				PlaceIdWherePurchased = 0,
				PurchaseId = "REC_OFFLINE",
				ProductId = megaId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 649,
			})).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)

			-- Concurrent in-flight receipt lock
			MonetizationService:_SetReceiptInFlightForTests("REC_LOCKED", true)
			expect(MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "REC_LOCKED",
				ProductId = megaId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 649,
			})).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)
			MonetizationService:_SetReceiptInFlightForTests("REC_LOCKED", nil)

			-- DataStore write failure returns NotProcessedYet so Roblox retries later
			mockStore.FailWrites = true
			expect(MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "REC_SAVE_FAIL",
				ProductId = megaId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 649,
			})).toBe(Enum.ProductPurchaseDecision.NotProcessedYet)
		end)
	end)

	describe("MonetizationService GamePasses, Studio Mock Fallback & Squad Boosts", function()
		it("syncs owned GamePasses on join and equips skin/perk on live purchase completion", function()
			local mp = TestAdapter.GetMarketplaceMock()
			local plr = TestAdapter.CreatePlayer(4003, "VIPBuyer")
			local profile = DataService:LoadProfile(plr)

			if mp then
				mp.OwnedGamePasses[plr.UserId] = {
					[MonetizationConfig.GamePasses.SilentNightCloak.AssetId] = true,
				}
				MonetizationService:SyncPlayerGamePasses(plr)
				expect(DataService:HasGamePass(plr, "SilentNightCloak")).toBe(true)
				expect(DataService:HasEquippedPerk(plr, "SilentNightCloak")).toBe(true)
			end

			-- Live VIP purchase unlocks VIP, grants & equips Celestial Starlight Santa skin
			MonetizationService:_SimulateGamePassPurchaseFinishedForTests(
				plr,
				MonetizationConfig.GamePasses.VIPNorthPolePass.AssetId,
				true
			)
			expect(DataService:HasGamePass(plr, "VIPNorthPolePass")).toBe(true)
			expect(profile.EquippedSkin).toBe("Celestial Starlight Santa")

			-- Studio mock purchase for AssetId == 0 GamePass (SantaXRaySpecs)
			TestAdapter.SetServerContext(true, true)
			spy:FireFromClient(plr, "MonetizationAction", "GamePass", "SantaXRaySpecs")
			expect(DataService:HasGamePass(plr, "SantaXRaySpecs")).toBe(true)

			-- Non-Studio production server rejects AssetId == 0 GamePass cleanly
			local prodPlr = TestAdapter.CreatePlayer(4004, "LivePlayer")
			DataService:LoadProfile(prodPlr)
			TestAdapter.SetServerContext(true, false)
			spy:FireFromClient(prodPlr, "MonetizationAction", "GamePass", "HyperSleighDash")
			expect(DataService:HasGamePass(prodPlr, "HyperSleighDash")).toBe(false)
			local fb = spy:FindLast("MonetizationFeedback", prodPlr)
			expect(fb and fb.Args[1]).toBe(false)
		end)

		it("blocks InMatchOnly Squad Boosts in Lobby and applies them accurately during active matches", function()
			local plr = TestAdapter.CreatePlayer(4005, "SquadHero")
			DataService:LoadProfile(plr)

			-- Cannot buy SquadTimeFreeze while in Lobby
			spy:FireFromClient(plr, "MonetizationAction", "DevProduct", "SquadTimeFreeze")
			local lobbyFb = spy:FindLast("MonetizationFeedback", plr)
			expect(lobbyFb and lobbyFb.Args[1]).toBe(false)

			-- Start an active match
			local matchId = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 2,
				TimeLimitSeconds = 200,
				Seed = 77,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)

			-- SquadNoiseReset rejected when neighborhood is already quiet (0 strikes, <25 noise)
			spy:FireFromClient(plr, "MonetizationAction", "DevProduct", "SquadNoiseReset")
			local quietFb = spy:FindLast("MonetizationFeedback", plr)
			expect(quietFb and quietFb.Args[1]).toBe(false)

			-- Raise noise to 60 -> SquadNoiseReset receipt succeeds and clears noise to 0
			MatchService:AddNoise(matchId, plr, 60, "Test clamor")
			local resetDecision = MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "REC_NOISE_RESET_1",
				ProductId = MonetizationConfig.DevProducts.SquadNoiseReset.AssetId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 49,
			})
			expect(resetDecision).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			local activeMatch = MatchService:_GetActiveMatchForTests(matchId)
			expect(activeMatch.State.NoiseLevel).toBe(0)

			-- SquadTimeFreeze adds +60s once, then blocks a second use in the same match
			local freezeDecision = MonetizationService:_ProcessReceiptForTests({
				PlayerId = plr.UserId,
				PlaceIdWherePurchased = 0,
				PurchaseId = "REC_TIME_FREEZE_1",
				ProductId = MonetizationConfig.DevProducts.SquadTimeFreeze.AssetId,
				CurrencyType = Enum.CurrencyType.Robux,
				CurrencySpent = 49,
			})
			expect(freezeDecision).toBe(Enum.ProductPurchaseDecision.PurchaseGranted)
			expect(activeMatch.Config.TimeLimitSeconds).toBe(260)

			local allowedAgain = MatchService:CanUseSquadBoost(plr, "SquadTimeFreeze")
			expect(allowedAgain).toBe(false)
		end)
	end)
end
