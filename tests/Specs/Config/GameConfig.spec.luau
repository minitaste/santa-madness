--!strict
--[[
	GameConfig.spec.luau
	Validates triangular XP/Level formulas, progression milestones, difficulty scaling,
	movement speed bounds, and stealth noise constants.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local Framework = TestService:WaitForChild("SantaMadnessTests"):WaitForChild("Framework")
local SpecRunner = require(Framework:WaitForChild("SpecRunner"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local expect = ctx.expect

	describe("GameConfig XP & Level Curve", function()
		it("computes exact triangular XP thresholds documented in GameConfig", function()
			expect(GameConfig.GetXPForLevel(1)).toBe(0)
			expect(GameConfig.GetXPForLevel(2)).toBe(100)
			expect(GameConfig.GetXPForLevel(3)).toBe(300)
			expect(GameConfig.GetXPForLevel(4)).toBe(600)
			expect(GameConfig.GetXPForLevel(5)).toBe(1000)
			expect(GameConfig.GetXPForLevel(10)).toBe(4500)
			expect(GameConfig.GetXPForLevel(14)).toBe(9100)
		end)

		it("clamps invalid or non-positive levels and XP safely", function()
			expect(GameConfig.GetXPForLevel(0)).toBe(0)
			expect(GameConfig.GetXPForLevel(-10)).toBe(0)
			expect(GameConfig.GetLevelForXP(0)).toBe(1)
			expect(GameConfig.GetLevelForXP(-500)).toBe(1)
		end)

		it("satisfies exact inverse round-trip across levels 1..80 including +/-1 XP boundaries", function()
			for lv = 1, 80 do
				local floorXP = GameConfig.GetXPForLevel(lv)
				local nextXP = GameConfig.GetXPForLevel(lv + 1)
				expect(nextXP).toBeGreaterThan(floorXP)
				expect(GameConfig.GetLevelForXP(floorXP)).toBe(lv)
				expect(GameConfig.GetLevelForXP(floorXP + 1)).toBe(lv)
				expect(GameConfig.GetLevelForXP(nextXP - 1)).toBe(lv)
			end
		end)

		it("returns normalized [0, 1] progress ratios from GetLevelProgress", function()
			local r0, into0, span0 = GameConfig.GetLevelProgress(0)
			expect(r0).toBe(0)
			expect(into0).toBe(0)
			expect(span0).toBe(100)

			local rHalf, intoHalf, spanHalf = GameConfig.GetLevelProgress(50)
			expect(rHalf).toBeCloseTo(0.5, 1e-5)
			expect(intoHalf).toBe(50)
			expect(spanHalf).toBe(100)

			for xp = 0, 10000, 137 do
				local ratio, into, span = GameConfig.GetLevelProgress(xp)
				expect(ratio).toBeGreaterThanOrEqual(0)
				expect(ratio).toBeLessThanOrEqual(1)
				expect(into).toBeGreaterThanOrEqual(0)
				expect(into).toBeLessThanOrEqual(span)
				expect(span).toBeGreaterThan(0)
			end
		end)
	end)

	describe("GameConfig Levels, Difficulties, Movement & Milestones", function()
		it("maintains 1-to-1 parity between LevelOrder and Levels", function()
			expect(#GameConfig.LevelOrder).toBeGreaterThanOrEqual(1)
			for _, levelId in ipairs(GameConfig.LevelOrder) do
				local def = GameConfig.Levels[levelId]
				expect(def).toBeDefined()
				expect(def.Id).toBe(levelId)
				expect(def.BaseHouseCount).toBeGreaterThan(0)
				expect(def.NPCsPerHouse).toBeGreaterThan(0)
			end
		end)

		it("scales difficulty parameters monotonically from Easy -> Normal -> Hard", function()
			local easy = GameConfig.Difficulties.Easy
			local normal = GameConfig.Difficulties.Normal
			local hard = GameConfig.Difficulties.Hard

			expect(GameConfig.DifficultyOrder).toEqual({ "Easy", "Normal", "Hard" } :: { Types.Difficulty })

			expect(easy.HouseCountBonus).toBeLessThan(normal.HouseCountBonus)
			expect(normal.HouseCountBonus).toBeLessThan(hard.HouseCountBonus)

			expect(easy.TimeLimitSeconds).toBeGreaterThan(normal.TimeLimitSeconds)
			expect(normal.TimeLimitSeconds).toBeGreaterThan(hard.TimeLimitSeconds)

			expect(easy.RewardMultiplier).toBeLessThan(normal.RewardMultiplier)
			expect(normal.RewardMultiplier).toBeLessThan(hard.RewardMultiplier)

			expect(easy.DisguiseChance).toBeLessThanOrEqual(normal.DisguiseChance)
			expect(normal.DisguiseChance).toBeLessThan(hard.DisguiseChance)

			expect(easy.NoiseDecayPerSecond).toBeGreaterThan(normal.NoiseDecayPerSecond)
			expect(normal.NoiseDecayPerSecond).toBeGreaterThan(hard.NoiseDecayPerSecond)

			expect(easy.GuardDogDetectionRadius).toBeLessThan(normal.GuardDogDetectionRadius)
			expect(normal.GuardDogDetectionRadius).toBeLessThan(hard.GuardDogDetectionRadius)
		end)

		it("keeps movement speed and noise constants internally consistent", function()
			local mv = GameConfig.Movement
			expect(mv.BaseWalkSpeed).toBeGreaterThan(0)
			expect(mv.SprintSpeedBonus).toBeGreaterThan(0)
			expect(mv.BaseWalkSpeed + mv.SprintSpeedBonus).toBeLessThanOrEqual(mv.MaxWalkSpeed)

			local noise = GameConfig.Noise
			expect(noise.MaxNoiseLevel).toBe(100)
			expect(noise.MaxNoiseStrikes).toBe(3)
			expect(noise.FailedRewardMultiplier).toBeGreaterThan(0)
			expect(noise.FailedRewardMultiplier).toBeLessThan(1)
		end)

		it("orders XP and Chaos title milestones in strictly ascending order", function()
			local prevXP = -1
			for _, m in ipairs(GameConfig.TitleMilestones) do
				expect(m.Title ~= "").toBe(true)
				expect(m.RequiredXP).toBeGreaterThan(prevXP)
				prevXP = m.RequiredXP
			end

			local prevChaos = 0
			for _, m in ipairs(GameConfig.ChaosTitles) do
				expect(m.Title ~= "").toBe(true)
				expect(m.RequiredChaos).toBeGreaterThan(prevChaos)
				prevChaos = m.RequiredChaos
			end
		end)
	end)
end
