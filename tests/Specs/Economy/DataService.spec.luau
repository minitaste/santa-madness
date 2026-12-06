--!strict
--[[
	DataService.spec.luau
	Tests persistent player profiles, schema reconciliation/migration, corrupted data resilience,
	loadout sanitization, VIP + PeppermintMagnet reward stacking, receipt FIFO cap,
	UnlimitedAccessConfig overlay isolation, debounced saves, and DataStore error fallback.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = ServerScriptService:WaitForChild("Server")
local DataService = require(ServerRoot:WaitForChild("Services"):WaitForChild("DataService"))
local UnlimitedAccessConfig = require(ServerRoot:WaitForChild("Config"):WaitForChild("UnlimitedAccessConfig"))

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
		spy = TestAdapter.ResetAllState()
		mockStore = TestAdapter.CreateMockDataStore("ProfileTestStore")
		DataService:_ResetForTests(mockStore, false, true)
	end)

	describe("DataService Schema Reconciliation & Loadout Sanitization", function()
		it("reconciles nil, non-table, and corrupted raw DataStore payloads safely", function()
			local fromNil = DataService._ReconcileProfile(nil)
			expect(fromNil.CandyCanes).toBe(100)
			expect(fromNil.Level).toBe(1)
			expect(fromNil.HasCompletedTutorial).toBe(false)
			expect(fromNil.EquippedSkin).toBe("Classic Red Coat")

			local fromGarbage = DataService._ReconcileProfile({
				CandyCanes = "lots",
				XP = false,
				RoundsPlayed = 4, -- Veteran player missing HasCompletedTutorial -> should migrate to true!
				EquippedPerk = "TurboElfBoots", -- Legacy single-slot field -> migrates to EquippedPerks[1]
				OwnedPerks = { "TurboElfBoots", "", 123 :: any },
				PerkLevels = { TurboElfBoots = 999, FakePerk = 3 },
				Consumables = { DogBiscuit = 3.9, NegativeItem = -5, BadVal = "abc" },
				OwnedGamePasses = { VIPNorthPolePass = true, Spoofed = "yes" },
			})

			expect(fromGarbage.CandyCanes).toBe(100)
			expect(fromGarbage.RoundsPlayed).toBe(4)
			expect(fromGarbage.HasCompletedTutorial).toBe(true)
			expect(fromGarbage.EquippedPerks).toEqual({ "TurboElfBoots" })
			expect(fromGarbage.EquippedPerk).toBe("TurboElfBoots")
			expect(fromGarbage.PerkLevels.TurboElfBoots).toBe(5) -- Clamped to MaxLevel = 5
			expect(fromGarbage.PerkLevels.FakePerk).toBeNil()
			expect(fromGarbage.Consumables.DogBiscuit).toBe(3)
			expect(fromGarbage.Consumables.NegativeItem).toBeNil()
			expect(fromGarbage.OwnedGamePasses.VIPNorthPolePass).toBe(true)
			expect(fromGarbage.OwnedGamePasses.Spoofed).toBeNil()
		end)

		it("sanitizes invalid skins, toys, titles, and truncates perks to 1 slot without DualPerkHarness", function()
			local profile = DataService._CreateDefaultProfile()
			profile.EquippedSkin = "NonExistentSkin"
			profile.EquippedToy = "SnowballLauncher" -- Not owned
			profile.EquippedTitle = "Unowned Title"
			profile.OwnedPerks = { "TurboElfBoots", "TruthGoggles" }
			profile.EquippedPerks = { "TurboElfBoots", "TruthGoggles" }

			DataService._SanitizeEquippedLoadout(profile)
			expect(profile.EquippedSkin).toBe("Classic Red Coat")
			expect(profile.EquippedToy).toBe("")
			expect(profile.EquippedTitle).toBe("Rookie Elf")
			expect(#profile.EquippedPerks).toBe(1)
			expect(profile.EquippedPerks[1]).toBe("TurboElfBoots")

			-- With DualPerkHarness, 2 unique owned perks are retained (and duplicates deduplicated)
			profile.OwnedGamePasses.DualPerkHarness = true
			profile.EquippedPerks = { "TurboElfBoots", "TurboElfBoots", "TruthGoggles" }
			DataService._SanitizeEquippedLoadout(profile)
			expect(profile.EquippedPerks).toEqual({ "TurboElfBoots", "TruthGoggles" })
		end)
	end)

	describe("DataService Persistence, Rewards, Receipts & Unlimited Overlay", function()
		it("loads, syncs leaderstats/attributes, debounces ScheduleSave, and persists via SaveProfile", function()
			local plr = TestAdapter.CreatePlayer(2001, "Noelle")
			local profile = DataService:LoadProfile(plr)
			expect(profile.CandyCanes).toBe(100)
			expect(plr:GetAttribute("EquippedSkin")).toBe("Classic Red Coat")
			expect(spy:Count("ProfileUpdated", plr)).toBe(1)

			DataService:GrantCandyCanes(plr, 250)
			DataService:ScheduleSave(plr, 1.5)
			DataService:ScheduleSave(plr, 1.5) -- Supersedes first timer
			expect(mockStore.SetCount).toBe(0)

			TestAdapter.AdvanceTime(1.6)
			expect(mockStore.SetCount).toBe(1)
			expect(mockStore.Storage["Player_2001"].CandyCanes).toBe(350)
		end)

		it("falls back to in-memory profiles automatically if DataStore GetAsync fails", function()
			mockStore.FailReads = true
			local plr = TestAdapter.CreatePlayer(2002, "Frosty")
			local profile = DataService:LoadProfile(plr)
			expect(profile.CandyCanes).toBe(100)
			expect(DataService:SaveProfile(plr)).toBe(true)
		end)

		it("stacks VIP (2x Candy, 1.5x XP) with PeppermintMagnet perk and unlocks XP & Chaos titles", function()
			local plr = TestAdapter.CreatePlayer(2003, "Commander")
			local profile = DataService:LoadProfile(plr)
			profile.OwnedGamePasses.VIPNorthPolePass = true
			profile.OwnedPerks = { "PeppermintMagnet" }
			profile.EquippedPerks = { "PeppermintMagnet" }
			profile.PerkLevels.PeppermintMagnet = 5 -- +35% Candy Canes (1.35x)

			local baseReward: Types.RewardResult = {
				Coins = 100,
				XP = 400,
				Grade = "S",
				ChaosMultiplier = 1.0,
				OrderMultiplier = 1.5,
				UnlockedTitles = {},
				UnlockedSkins = {},
			}

			local updated, newTitles, _, coinsEarned, xpEarned = DataService:ApplyRoundRewards(plr, baseReward, 650)
			-- VIP: 100 * 2.0 = 200; PeppermintMagnet Lv5: floor(200 * 1.35) = 270
			expect(coinsEarned).toBe(270)
			-- VIP XP: 400 * 1.5 = 600 -> Lv4 ("Chimney Specialist" at 600 XP)
			expect(xpEarned).toBe(600)
			expect(updated.Level).toBe(4)
			expect(newTitles).toContain("Chimney Specialist")
			expect(newTitles).toContain("Krampus Apprentice") -- 650 >= 600 Chaos
		end)

		it("grants +50 Candy Canes welcome bonus only on first tutorial completion and caps receipts at 50", function()
			local plr = TestAdapter.CreatePlayer(2004, "Rookie")
			local profile = DataService:LoadProfile(plr)

			expect(DataService:MarkTutorialCompleted(plr, true)).toBe(true)
			expect(profile.CandyCanes).toBe(150)
			expect(profile.HasCompletedTutorial).toBe(true)

			-- Second completion (e.g. Replay) must not grant bonus again
			expect(DataService:MarkTutorialCompleted(plr, true)).toBe(false)
			expect(profile.CandyCanes).toBe(150)

			for i = 1, 55 do
				DataService:MarkReceiptProcessed(plr, "Receipt_" .. tostring(i))
			end
			expect(#profile.ProcessedReceipts).toBe(50)
			expect(DataService:HasProcessedReceipt(plr, "Receipt_1")).toBe(false)
			expect(DataService:HasProcessedReceipt(plr, "Receipt_6")).toBe(true)
			expect(DataService:HasProcessedReceipt(plr, "Receipt_55")).toBe(true)
		end)

		it("isolates UnlimitedAccessConfig overlay in memory while saving clean baseProfile to DataStore", function()
			mockStore.Storage["Player_3705755331"] = {
				CandyCanes = 240,
				XP = 300,
				Level = 3,
				RoundsPlayed = 2,
				UnlockedSkins = { "Classic Red Coat" },
				EquippedSkin = "Classic Red Coat",
			}
			UnlimitedAccessConfig.Enabled = true

			local whitelistedPlr = TestAdapter.CreatePlayer(3705755331, "mertvec9")
			local liveProfile = DataService:LoadProfile(whitelistedPlr)
			expect(liveProfile.CandyCanes).toBe(999999)
			expect(liveProfile.OwnedGamePasses.VIPNorthPolePass).toBe(true)
			expect(DataService:ConsumeItem(whitelistedPlr, "DogBiscuit")).toBe(true)

			-- Equip a Robux skin during session and save
			liveProfile.EquippedSkin = "Cyber Santa 2099"
			expect(DataService:SaveProfile(whitelistedPlr)).toBe(true)

			-- Persisted DataStore record keeps original 240 Candy Canes (not 999999) while remembering equipped loadout!
			local saved = mockStore.Storage["Player_3705755331"]
			expect(saved.CandyCanes).toBe(240)
			expect(saved.EquippedSkin).toBe("Cyber Santa 2099")
		end)
	end)
end
