--!strict
--[[
	ScoreService.spec.luau
	Exhaustive tests for ScoreService:EvaluateAction and ScoreService:CalculateFinalRewards
	across all 4 Naughty/Nice quadrants, MinigameQuality tiers, custom dialogues,
	and all 7 final round Grades (S, A, B, C, D, F, CHAOS).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local ScoreService = require(Services:WaitForChild("ScoreService"))

local Framework = TestService:WaitForChild("SantaMadnessTests"):WaitForChild("Framework")
local SpecRunner = require(Framework:WaitForChild("SpecRunner"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local expect = ctx.expect

	local function makeNPC(reputation: Types.ReputationType): Types.NPCData
		return {
			ID = "NPC_1",
			Name = "Test Resident",
			Type = "Kid",
			Reputation = reputation,
			ReputationScore = if reputation == "Good" then 85 else -85,
			Personality = "Cheerful",
			CrimeOrDeed = "Test deed",
			HouseId = "House_1",
			IsResolved = false,
		}
	end

	local function makeMatchState(overrides: { [string]: any }?): Types.MatchState
		local base: Types.MatchState = {
			MatchId = "Match_Test",
			CurrentHouse = 4,
			TotalHouses = 4,
			ResolvedNPCs = 10,
			TotalNPCs = 10,
			NiceDeedsHonored = 5,
			NaughtyPunishmentsDealt = 5,
			WrongActionsCount = 0,
			Score = 1800,
			ChaosPoints = 100,
			ElapsedTime = 180,
			NoiseLevel = 20,
			MaxNoiseLevel = 100,
			NoiseStrikes = 0,
			MaxNoiseStrikes = 3,
			FailureReason = nil,
			Status = "Completed",
		}
		if overrides then
			for k, v in pairs(overrides) do
				(base :: any)[k] = v
			end
		end
		return base
	end

	local function makeMatchConfig(difficulty: Types.Difficulty?, timeLimit: number?): Types.MatchConfig
		local diff: Types.Difficulty = difficulty or "Easy"
		return {
			LevelId = "SuburbanSnowdrift",
			Difficulty = diff,
			MaxPlayers = 4,
			HouseCount = 4,
			TimeLimitSeconds = timeLimit or 300,
			Seed = 42,
		}
	end

	describe("ScoreService:EvaluateAction", function()
		it("evaluates all 4 Reputation x ActionCategory quadrants accurately", function()
			local rng = Random.new(99)

			-- 1. Good + Gift -> Cheer, MatchedReputation = true, custom thankful dialogue
			local goodGift = ScoreService:EvaluateAction(makeNPC("Good"), "Gift", "CoalInDisguise", rng, "Normal")
			expect(goodGift.MatchedReputation).toBe(true)
			expect(goodGift.ReactionAnimationType).toBe("Cheer")
			expect(goodGift.ScoreDelta).toBe(
				GameConfig.Scoring.CorrectNiceGiftScore + ActionConfig.Gifts.CoalInDisguise.BaseScoreBonus
			)
			expect(goodGift.ChaosDelta).toBe(ActionConfig.Gifts.CoalInDisguise.BaseChaosBonus)
			expect(goodGift.ReactionDialogue).toBe(ActionConfig.Gifts.CoalInDisguise.CustomThankfulDialogue)

			-- 2. Bad + Punishment -> CartoonShock, MatchedReputation = true
			local badPunish = ScoreService:EvaluateAction(makeNPC("Bad"), "Punishment", "ExplosiveFruitcake", rng, "Normal")
			expect(badPunish.MatchedReputation).toBe(true)
			expect(badPunish.ReactionAnimationType).toBe("CartoonShock")
			expect(badPunish.ScoreDelta).toBe(
				GameConfig.Scoring.CorrectNaughtyPunishScore + ActionConfig.Punishments.ExplosiveFruitcake.BaseScoreBonus
			)
			expect(badPunish.ChaosDelta).toBe(
				ActionConfig.Punishments.ExplosiveFruitcake.BaseChaosBonus + GameConfig.Scoring.CorrectNaughtyPunishChaos
			)

			-- 3. Good + Punishment -> Cry, MatchedReputation = false, negative score + high chaos
			local goodPunish = ScoreService:EvaluateAction(makeNPC("Good"), "Punishment", "CakeFaceThrow", rng, "Normal")
			expect(goodPunish.MatchedReputation).toBe(false)
			expect(goodPunish.ReactionAnimationType).toBe("Cry")
			expect(goodPunish.ScoreDelta).toBe(GameConfig.Scoring.WrongPunishNiceKidScore)
			expect(goodPunish.ChaosDelta).toBe(
				ActionConfig.Punishments.CakeFaceThrow.BaseChaosBonus + GameConfig.Scoring.WrongPunishNiceKidChaos
			)

			-- 4. Bad + Gift -> EvilLaugh, MatchedReputation = false, NEVER uses thankful gift dialogue!
			local badGift = ScoreService:EvaluateAction(makeNPC("Bad"), "Gift", "CoalInDisguise", rng, "Normal")
			expect(badGift.MatchedReputation).toBe(false)
			expect(badGift.ReactionAnimationType).toBe("EvilLaugh")
			expect(badGift.ScoreDelta).toBe(GameConfig.Scoring.WrongGiftNaughtyNPCScore)
			expect(badGift.ReactionDialogue).neverToBe(ActionConfig.Gifts.CoalInDisguise.CustomThankfulDialogue)
		end)

		it("scales item score & chaos bonuses for Normal (1.0x), Great (1.15x), and Perfect (1.3x)", function()
			local normal = ScoreService:EvaluateAction(makeNPC("Bad"), "Punishment", "ExplosiveFruitcake", Random.new(1), "Normal")
			local great = ScoreService:EvaluateAction(makeNPC("Bad"), "Punishment", "ExplosiveFruitcake", Random.new(1), "Great")
			local perfect = ScoreService:EvaluateAction(makeNPC("Bad"), "Punishment", "ExplosiveFruitcake", Random.new(1), "Perfect")

			-- ExplosiveFruitcake: BaseScoreBonus = 30, BaseChaosBonus = 60
			expect(normal.ScoreDelta).toBe(150 + 30)
			expect(great.ScoreDelta).toBe(150 + math.floor(30 * 1.15))
			expect(perfect.ScoreDelta).toBe(150 + math.floor(30 * 1.3))

			expect(perfect.ChaosDelta).toBeGreaterThan(great.ChaosDelta)
			expect(great.ChaosDelta).toBeGreaterThan(normal.ChaosDelta)
		end)
	end)

	describe("ScoreService:CalculateFinalRewards", function()
		it("assigns Grade S for >=95% accuracy with all houses cleared and grants speed bonus", function()
			local fastState = makeMatchState({ ElapsedTime = 100 })
			local slowState = makeMatchState({ ElapsedTime = 300 })
			local cfg = makeMatchConfig("Easy", 300)

			local fastReward = ScoreService:CalculateFinalRewards(fastState, cfg)
			local slowReward = ScoreService:CalculateFinalRewards(slowState, cfg)

			expect(fastReward.Grade).toBe("S")
			expect(fastReward.OrderMultiplier).toBe(1.5)
			expect(fastReward.Coins).toBeGreaterThan(slowReward.Coins)
			expect(fastReward.XP).toBeGreaterThan(slowReward.XP)
		end)

		it("assigns Grade A for 80-94% accuracy only when all houses are cleared, downgrading to B otherwise", function()
			local allCleared = makeMatchState({
				NiceDeedsHonored = 4,
				NaughtyPunishmentsDealt = 4,
				WrongActionsCount = 2,
				CurrentHouse = 4,
				TotalHouses = 4,
			})
			expect(ScoreService:CalculateFinalRewards(allCleared, makeMatchConfig()).Grade).toBe("A")

			local missedHouse = makeMatchState({
				NiceDeedsHonored = 4,
				NaughtyPunishmentsDealt = 4,
				WrongActionsCount = 0,
				ResolvedNPCs = 8,
				CurrentHouse = 3,
				TotalHouses = 4,
			})
			expect(ScoreService:CalculateFinalRewards(missedHouse, makeMatchConfig()).Grade).toBe("B")
		end)

		it("assigns Grades B, C, D, and CHAOS at their exact thresholds", function()
			local gradeB = makeMatchState({
				NiceDeedsHonored = 3,
				NaughtyPunishmentsDealt = 3,
				WrongActionsCount = 4,
				ChaosPoints = 100,
			})
			expect(ScoreService:CalculateFinalRewards(gradeB, makeMatchConfig()).Grade).toBe("B")

			local gradeC = makeMatchState({
				NiceDeedsHonored = 2,
				NaughtyPunishmentsDealt = 2,
				WrongActionsCount = 6,
				ChaosPoints = 100,
			})
			expect(ScoreService:CalculateFinalRewards(gradeC, makeMatchConfig()).Grade).toBe("C")

			local gradeD = makeMatchState({
				ResolvedNPCs = 2,
				TotalNPCs = 10,
				NiceDeedsHonored = 2,
				NaughtyPunishmentsDealt = 0,
				WrongActionsCount = 0,
				ChaosPoints = 0,
				CurrentHouse = 1,
			})
			expect(ScoreService:CalculateFinalRewards(gradeD, makeMatchConfig()).Grade).toBe("D")

			local gradeChaos = makeMatchState({
				NiceDeedsHonored = 1,
				NaughtyPunishmentsDealt = 1,
				WrongActionsCount = 8,
				ChaosPoints = 650,
				Score = -200,
			})
			local chaosReward = ScoreService:CalculateFinalRewards(gradeChaos, makeMatchConfig())
			expect(chaosReward.Grade).toBe("CHAOS")
			expect(chaosReward.ChaosMultiplier).toBeGreaterThan(chaosReward.OrderMultiplier)
		end)

		it("assigns Grade F on Failed matches with 0.25x penalty and minimum consolation floors", function()
			local failedZero = makeMatchState({
				Status = "Failed",
				Score = 0,
				ChaosPoints = 0,
				NiceDeedsHonored = 0,
				NaughtyPunishmentsDealt = 0,
				ResolvedNPCs = 0,
				CurrentHouse = 0,
			})
			local res = ScoreService:CalculateFinalRewards(failedZero, makeMatchConfig("Easy", 300))
			expect(res.Grade).toBe("F")
			expect(res.Coins).toBeGreaterThanOrEqual(10)
			expect(res.XP).toBeGreaterThanOrEqual(20)
		end)

		it("scales rewards up across Easy -> Normal -> Hard difficulty multipliers", function()
			local st = makeMatchState()
			local easyR = ScoreService:CalculateFinalRewards(st, makeMatchConfig("Easy", 300))
			local normR = ScoreService:CalculateFinalRewards(st, makeMatchConfig("Normal", 300))
			local hardR = ScoreService:CalculateFinalRewards(st, makeMatchConfig("Hard", 300))

			expect(normR.Coins).toBeGreaterThan(easyR.Coins)
			expect(hardR.Coins).toBeGreaterThan(normR.Coins)
		end)
	end)
end
