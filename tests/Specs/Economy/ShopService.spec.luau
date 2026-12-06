--!strict
--[[
	ShopService.spec.luau
	Tests zero-trust Shop actions (BuyOrEquip, Upgrade, Unequip, Sync), Robux-only item rejection,
	1-slot vs DualPerkHarness 2-slot perk management, WalkSpeed perk/sprint/sugar-rush stacking,
	movement-lock WalkSpeed=0 preservation, HyperSleighDash cooldown, and 3D cosmetic/toy provisioning.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local ShopService = require(Services:WaitForChild("ShopService"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local expect = ctx.expect

	local spy: TestAdapter.NetworkSpyHandle

	beforeEach(function()
		spy = TestAdapter.BootCoreServices()
	end)

	describe("ShopService Zero-Trust Purchases, Upgrades & Loadout Slots", function()
		it("rejects malformed args, Robux-exclusive items, under-leveled players, and insufficient Candy Canes", function()
			local plr = TestAdapter.CreatePlayer(3001, "Shopper")
			local profile = DataService:LoadProfile(plr)
			expect(profile.CandyCanes).toBe(100)

			-- Malformed args
			spy:Clear()
			spy:FireFromClient(plr, "ShopAction", 123, nil, true)
			expect(#spy.Events).toBe(0)

			-- Robux-exclusive Skin & Consumable cannot be bought via Candy Cane ShopAction
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Skin", "Cyber Santa 2099")
			local fbRobux = spy:FindLast("ShopFeedback", plr)
			expect(fbRobux and fbRobux.Args[1]).toBe(false)
			expect(profile.EquippedSkin).toBe("Classic Red Coat")

			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Consumable", "PatrolBusPass")
			local fbBus = spy:FindLast("ShopFeedback", plr)
			expect(fbBus and fbBus.Args[1]).toBe(false)

			-- Level-gated skin ("Tactical Stealth Elf" requires Level 2)
			profile.CandyCanes = 5000
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Skin", "Tactical Stealth Elf")
			local fbLv = spy:FindLast("ShopFeedback", plr)
			expect(fbLv and fbLv.Args[1]).toBe(false)

			-- Insufficient Candy Canes ("TurboElfBoots" costs 250 at Level 1)
			profile.CandyCanes = 120
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Perk", "TurboElfBoots")
			local fbCoins = spy:FindLast("ShopFeedback", plr)
			expect(fbCoins and fbCoins.Args[1]).toBe(false)
			expect(#profile.OwnedPerks).toBe(0)
		end)

		it("buys, upgrades Lv.1 -> Lv.5, rotates 1-slot vs 2-slot perks, unequips, and stacks consumables", function()
			local plr = TestAdapter.CreatePlayer(3002, "GearMaster")
			local profile = DataService:LoadProfile(plr)
			profile.CandyCanes = 10000
			profile.XP = 12000
			profile.Level = 15

			-- Buy TurboElfBoots (250 🍬) -> Lv.1
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Perk", "TurboElfBoots")
			expect(profile.CandyCanes).toBe(9750)
			expect(profile.EquippedPerks).toEqual({ "TurboElfBoots" })
			expect(profile.PerkLevels.TurboElfBoots).toBe(1)

			-- Upgrade TurboElfBoots all the way to Lv.5 (costs: 180 + 280 + 400 + 560 = 1420)
			for expectedLv = 2, 5 do
				spy:FireFromClient(plr, "ShopAction", "Upgrade", "Perk", "TurboElfBoots")
				expect(profile.PerkLevels.TurboElfBoots).toBe(expectedLv)
			end
			expect(profile.CandyCanes).toBe(9750 - 1420)

			-- Upgrading past MaxLevel (5) is rejected without deducting currency
			local balanceBeforeMax = profile.CandyCanes
			spy:FireFromClient(plr, "ShopAction", "Upgrade", "Perk", "TurboElfBoots")
			expect(profile.CandyCanes).toBe(balanceBeforeMax)
			local maxFb = spy:FindLast("ShopFeedback", plr)
			expect(maxFb and maxFb.Args[1]).toBe(false)

			-- Without DualPerkHarness, buying TruthGoggles replaces the single active perk slot
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Perk", "TruthGoggles")
			expect(profile.EquippedPerks).toEqual({ "TruthGoggles" })

			-- Grant DualPerkHarness and equip TurboElfBoots alongside TruthGoggles
			profile.OwnedGamePasses.DualPerkHarness = true
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Perk", "TurboElfBoots")
			expect(profile.EquippedPerks).toEqual({ "TruthGoggles", "TurboElfBoots" })

			-- Unequip TruthGoggles -> leaves TurboElfBoots in slot 1
			spy:FireFromClient(plr, "ShopAction", "Unequip", "Perk", "TruthGoggles")
			expect(profile.EquippedPerks).toEqual({ "TurboElfBoots" })
			expect(profile.EquippedPerk).toBe("TurboElfBoots")

			-- Stackable DogBiscuit consumables (50 🍬 each)
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Consumable", "DogBiscuit")
			spy:FireFromClient(plr, "ShopAction", "BuyOrEquip", "Consumable", "DogBiscuit")
			expect(DataService:GetConsumableCount(plr, "DogBiscuit")).toBe(2)
		end)
	end)

	describe("ShopService WalkSpeed, Sprinting, Toys & Active Perk Skills", function()
		it("computes stacked WalkSpeed capped at MaxWalkSpeed and never overrides WalkSpeed == 0 locks", function()
			local plr = TestAdapter.CreatePlayer(3003, "Sprinter")
			local profile = DataService:LoadProfile(plr)
			local char = plr.Character :: Model
			local humanoid = char:FindFirstChildOfClass("Humanoid") :: Humanoid

			ShopService:ApplyLoadoutToCharacter(plr, char)
			expect(humanoid.WalkSpeed).toBeCloseTo(GameConfig.Movement.BaseWalkSpeed, 1e-3)

			-- Equip TurboElfBoots Lv.5 (+6) + HyperSleighDash (+6) = 11.2 + 12 = 23.2
			profile.OwnedGamePasses.DualPerkHarness = true
			profile.OwnedPerks = { "TurboElfBoots", "HyperSleighDash" }
			profile.EquippedPerks = { "TurboElfBoots", "HyperSleighDash" }
			profile.PerkLevels.TurboElfBoots = 5
			ShopService:ApplyLoadoutToCharacter(plr, char)
			expect(humanoid.WalkSpeed).toBeCloseTo(23.2, 1e-3)

			-- Sprinting (+9.6) clamps cleanly at MaxWalkSpeed (28)
			spy:FireFromClient(plr, "SetSprinting", true)
			expect(humanoid.WalkSpeed).toBe(GameConfig.Movement.MaxWalkSpeed)
			expect(plr:GetAttribute("IsSprinting")).toBe(true)

			-- If a cutscene or minigame locks humanoid.WalkSpeed = 0, SetSprinting must NOT unlock movement!
			humanoid.WalkSpeed = 0
			spy:FireFromClient(plr, "SetSprinting", false)
			expect(humanoid.WalkSpeed).toBe(0)
		end)

		it("provisions Hub Toys (HotCocoaMug Sugar Rush) and enforces HyperSleighDash 6s cooldown", function()
			local plr = TestAdapter.CreatePlayer(3004, "Dasher")
			local profile = DataService:LoadProfile(plr)
			local char = plr.Character :: Model
			local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart
			local humanoid = char:FindFirstChildOfClass("Humanoid") :: Humanoid

			-- Without HyperSleighDash equipped, TriggerPerkSkill is ignored
			spy:FireFromClient(plr, "TriggerPerkSkill", "HyperSleighDash")
			expect(hrp:FindFirstChild("HyperDashVelocity")).toBeNil()

			-- Equip HyperSleighDash & HotCocoaMug
			profile.OwnedPerks = { "HyperSleighDash" }
			profile.EquippedPerks = { "HyperSleighDash" }
			profile.OwnedToys = { "HotCocoaMug" }
			profile.EquippedToy = "HotCocoaMug"
			ShopService:ApplyLoadoutToCharacter(plr, char)

			-- Trigger HyperSleighDash -> attaches LinearVelocity, then blocks spam within 6s cooldown
			spy:FireFromClient(plr, "TriggerPerkSkill", "HyperSleighDash")
			expect(hrp:FindFirstChild("HyperDashVelocity")).toBeDefined()

			TestAdapter.AdvanceTime(1.0) -- Debris cleans up LinearVelocity after 0.22s, cooldown still active
			expect(hrp:FindFirstChild("HyperDashVelocity")).toBeNil()
			spy:FireFromClient(plr, "TriggerPerkSkill", "HyperSleighDash")
			expect(hrp:FindFirstChild("HyperDashVelocity")).toBeNil()

			TestAdapter.AdvanceTime(5.2) -- Past 6.0s cooldown -> dash succeeds again!
			spy:FireFromClient(plr, "TriggerPerkSkill", "HyperSleighDash")
			expect(hrp:FindFirstChild("HyperDashVelocity")).toBeDefined()

			-- Activate HotCocoaMug tool -> +6 Sugar Rush for 6s, then reverts automatically
			local backpack = plr:FindFirstChildOfClass("Backpack")
			local tool = if backpack then backpack:FindFirstChildOfClass("Tool") else nil
			expect(tool).toBeDefined()
			if tool and TestAdapter.IsHeadlessLune() then
				local speedBeforeCocoa = humanoid.WalkSpeed
				TestAdapter.FireToolActivated(tool)
				expect(humanoid.WalkSpeed).toBeGreaterThan(speedBeforeCocoa)
				TestAdapter.AdvanceTime(6.2)
				expect(humanoid.WalkSpeed).toBeCloseTo(speedBeforeCocoa, 1e-3)
			end
		end)
	end)
end
