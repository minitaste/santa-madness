--!strict
--[[
	FullRoundIntegration.spec.luau
	End-to-end multi-service integration tests exercising complete player journeys across
	LobbyMatchmaker -> MatchService -> HouseService -> NPCService -> ScoreService ->
	DataService -> ShopService:
	1. 2-Player Order S-Rank Co-op Victory + Post-Round Progression & Shop Upgrade
	2. Pure Holiday Anarchy (CHAOS Grade & ChaosEnding Cutscene)
	3. 3-Strike Stealth Failure (BustedFailed Cutscene & Consolation Payout)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local NPCService = require(Services:WaitForChild("NPCService"))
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
		mockStore = TestAdapter.CreateMockDataStore("IntegrationStore")
		spy = TestAdapter.BootCoreServices(mockStore)
	end)

	describe("End-to-End Multi-Service Co-op Journeys", function()
		it("completes a full 2-player Lobby -> S-Rank Order Victory -> Persistence -> Shop Upgrade cycle", function()
			local p1 = TestAdapter.CreatePlayer(9001, "SantaAlpha")
			local p2 = TestAdapter.CreatePlayer(9002, "SantaBravo")
			local prof1 = DataService:LoadProfile(p1)
			local prof2 = DataService:LoadProfile(p2)
			prof1.CandyCanes = 300 -- Enough to buy TurboElfBoots after round rewards

			-- 1. Squad joins Lobby Station_1, Leader selects Easy, both Ready -> 5s countdown launches match
			spy:FireFromClient(p1, "PartyAction", "Join", "Station_1")
			spy:FireFromClient(p2, "PartyAction", "Join", "Station_1")
			spy:FireFromClient(p1, "PartyAction", "SetConfig", "SuburbanSnowdrift", "Easy")
			spy:FireFromClient(p1, "PartyAction", "ToggleReady")
			spy:FireFromClient(p2, "PartyAction", "ToggleReady")

			TestAdapter.AdvanceTime(GameConfig.PartyCountdownSeconds + 0.5)
			local matchId = MatchService:GetPlayerMatchId(p1)
			expect(matchId).toBeDefined()
			expect(MatchService:GetPlayerMatchId(p2)).toBe(matchId)

			-- 2. Both players skip IntroCutscene -> match transitions to Active
			local mId = matchId :: string
			spy:FireFromClient(p1, "CutsceneSkip", mId)
			spy:FireFromClient(p2, "CutsceneSkip", mId)
			local activeMatch = MatchService:_GetActiveMatchForTests(mId)
			expect(activeMatch.State.Status).toBe("Active")

			-- 3. Squad splits up and resolves every NPC with 100% Naughty/Nice accuracy while letting noise cool down
			local allNPCs = NPCService:GetMatchNPCs(mId)
			expect(#allNPCs).toBeGreaterThanOrEqual(8)

			for idx, entry in ipairs(allNPCs) do
				local actor = if idx % 2 == 1 then p1 else p2
				local hrp = (actor.Character :: any).HumanoidRootPart :: BasePart
				local npcPos = (entry.Model.PrimaryPart :: BasePart).Position
				hrp.CFrame = CFrame.new(npcPos + Vector3.new(0, 0, 3))

				if entry.Data.Reputation == "Good" then
					spy:FireFromClient(actor, "BeginNPCAction", entry.Data.ID, "Gift", "ClassicToyBox")
					spy:FireFromClient(actor, "ExecuteNPCAction", entry.Data.ID, "Gift", "ClassicToyBox", "Perfect")
				else
					spy:FireFromClient(actor, "BeginNPCAction", entry.Data.ID, "Punishment", "GiftMummyWrap")
					spy:FireFromClient(actor, "ExecuteNPCAction", entry.Data.ID, "Punishment", "GiftMummyWrap", "Perfect")
				end

				-- Step 2 quiet seconds between judgments so Noise never triggers a strike
				if activeMatch.State.Status == "Active" then
					MatchService:_StepOneSecondTick()
					MatchService:_StepOneSecondTick()
				end
			end

			-- 4. Verify S-Rank OrderVictory completion & rewards applied to both players!
			expect(activeMatch.State.Status).toBe("Completed")
			local outroEv = spy:FindLast("PlayCutscene", p1)
			expect(outroEv).toBeDefined()
			expect(outroEv and outroEv.Args[1].CutsceneType).toBe("Outro")
			expect(outroEv and outroEv.Args[1].Outcome).toBe("OrderVictory")
			expect(outroEv and outroEv.Args[1].Grade).toBe("S")

			local endedP1 = spy:FindLast("MatchEnded", p1)
			local endedP2 = spy:FindLast("MatchEnded", p2)
			expect(endedP1 and endedP1.Args[2].Grade).toBe("S")
			expect(endedP2 and endedP2.Args[2].Grade).toBe("S")
			expect(prof1.RoundsPlayed).toBe(1)
			expect(prof2.RoundsPlayed).toBe(1)
			expect(prof1.CandyCanes).toBeGreaterThan(350)

			-- 5. Advance past Outro + PostRoundReturnDelay -> players returned to Lobby & zero leaked instances
			TestAdapter.AdvanceTime(GameConfig.Cutscenes.OutroDurationSeconds + GameConfig.PostRoundReturnDelaySeconds + 1)
			expect(MatchService:IsPlayerInMatch(p1)).toBe(false)
			expect(MatchService:IsPlayerInMatch(p2)).toBe(false)
			expect(MatchService:_GetActiveMatchForTests(mId)).toBeNil()
			expect(#NPCService:GetMatchNPCs(mId)).toBe(0)

			-- 6. Player 1 spends earned Candy Canes in Shop to buy & upgrade TurboElfBoots
			spy:FireFromClient(p1, "ShopAction", "BuyOrEquip", "Perk", "TurboElfBoots")
			expect(DataService:HasEquippedPerk(p1, "TurboElfBoots")).toBe(true)
			if prof1.Level >= 2 and prof1.CandyCanes >= 180 then
				spy:FireFromClient(p1, "ShopAction", "Upgrade", "Perk", "TurboElfBoots")
				expect(DataService:GetPerkLevel(p1, "TurboElfBoots")).toBe(2)
			end
		end)

		it("awards Grade CHAOS and ChaosEnding when squad intentionally commits pure holiday anarchy", function()
			local plr = TestAdapter.CreatePlayer(9003, "ChaosGremlin")
			local prof = DataService:LoadProfile(plr)
			-- Equip SilentNightCloak so wrong-action clamor doesn't fail the match before clearing the street
			prof.OwnedPerks = { "SilentNightCloak" }
			prof.EquippedPerks = { "SilentNightCloak" }

			local matchId = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 3,
				TimeLimitSeconds = 300,
				Seed = 404,
				ForcedArchetypes = { "CozyRanch", "GingerbreadCottage", "WorkshopGarage" } :: any,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)

			local hrp = (plr.Character :: any).HumanoidRootPart :: BasePart
			for _, entry in ipairs(NPCService:GetMatchNPCs(matchId)) do
				hrp.CFrame = CFrame.new((entry.Model.PrimaryPart :: BasePart).Position + Vector3.new(0, 0, 3))
				-- Deliberately do the OPPOSITE of every resident's reputation!
				if entry.Data.Reputation == "Good" then
					spy:FireFromClient(plr, "ExecuteNPCAction", entry.Data.ID, "Punishment", "CakeFaceThrow", "Perfect")
				else
					spy:FireFromClient(plr, "ExecuteNPCAction", entry.Data.ID, "Gift", "NoisySaxophone", "Perfect")
				end
				for _ = 1, 4 do
					MatchService:_StepOneSecondTick()
				end
			end

			local outroEv = spy:FindLast("PlayCutscene", plr)
			expect(outroEv and outroEv.Args[1].Outcome).toBe("ChaosEnding")
			expect(outroEv and outroEv.Args[1].Grade).toBe("CHAOS")
		end)

		it("triggers BustedFailed cutscene and Grade F consolation rewards on 3rd Noise Strike", function()
			local plr = TestAdapter.CreatePlayer(9004, "BoomFanatic")
			local prof = DataService:LoadProfile(plr)
			local startCanes = prof.CandyCanes

			local matchId = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 2,
				TimeLimitSeconds = 300,
				Seed = 505,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)

			for strike = 1, 3 do
				TestAdapter.AdvanceTime(GameConfig.Noise.StrikeGraceSeconds + 0.5)
				MatchService:AddNoise(matchId, plr, 100, "Mega fruitcake #" .. tostring(strike))
			end

			local outroEv = spy:FindLast("PlayCutscene", plr)
			expect(outroEv and outroEv.Args[1].Outcome).toBe("BustedFailed")
			expect(outroEv and outroEv.Args[1].Grade).toBe("F")
			expect(prof.CandyCanes).toBeGreaterThanOrEqual(startCanes + 10)
		end)
	end)
end
