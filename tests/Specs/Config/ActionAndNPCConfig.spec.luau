--!strict
--[[
	ActionAndNPCConfig.spec.luau
	Validates all Gift & Punishment definitions, minigame prompt bounds,
	and NPCConfig biographical / reaction / ambient chatter completeness.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))
local NPCConfig = require(Shared:WaitForChild("Config"):WaitForChild("NPCConfig"))

local Framework = TestService:WaitForChild("SantaMadnessTests"):WaitForChild("Framework")
local SpecRunner = require(Framework:WaitForChild("SpecRunner"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local expect = ctx.expect

	local function validateActionItem(def: Types.ActionItemDefinition, expectedCategory: Types.ActionCategory)
		expect(def.Category).toBe(expectedCategory)
		expect(def.DisplayName ~= "").toBe(true)
		expect(def.Icon ~= "").toBe(true)
		expect(def.Description ~= "").toBe(true)
		expect(def.AnimationDuration).toBeGreaterThan(0)
		expect(def.NoiseDelta).toBeGreaterThanOrEqual(0)
		expect(def.PromptButtonText ~= "").toBe(true)
		expect(def.PromptSubText ~= "").toBe(true)

		if def.PromptType == "TimingBar" then
			expect(def.MinigameSpeed).toBeDefined()
			expect(def.MinigameSpeed :: number).toBeGreaterThan(0)
			expect(def.SweetSpotWidth).toBeDefined()
			expect(def.SweetSpotWidth :: number).toBeGreaterThan(0)
			expect(def.SweetSpotWidth :: number).toBeLessThan(1)
		elseif def.PromptType == "HoldCharge" then
			expect(def.MinigameSpeed).toBeDefined()
			expect(def.HoldTargetMin).toBeDefined()
			expect(def.HoldTargetMax).toBeDefined()
			expect(def.HoldTargetMin :: number).toBeGreaterThan(0)
			expect(def.HoldTargetMax :: number).toBeGreaterThan(def.HoldTargetMin :: number)
			expect(def.HoldTargetMax :: number).toBeLessThanOrEqual(1)
		elseif def.PromptType == "MashFill" then
			expect(def.RequiredTaps).toBeDefined()
			expect(def.RequiredTaps :: number).toBeGreaterThanOrEqual(1)
			expect(def.MashDecayPerSecond).toBeDefined()
			expect(def.MashDecayPerSecond :: number).toBeGreaterThanOrEqual(0)
		elseif def.PromptType == "RhythmSequence" then
			expect(def.RequiredTaps).toBeDefined()
			expect(def.RequiredTaps :: number).toBeGreaterThanOrEqual(1)
		end
	end

	describe("ActionConfig Gifts & Punishments", function()
		it("maintains exact parity between GiftOrder and Gifts with valid minigame fields", function()
			expect(#ActionConfig.GiftOrder).toBe(4)
			local seen: { [string]: boolean } = {}
			for _, rawId in ipairs(ActionConfig.GiftOrder) do
				local id: any = rawId
				seen[id] = true
				local def = ActionConfig.GetItem("Gift", id)
				expect(def).toBeDefined()
				expect((def :: Types.ActionItemDefinition).Id).toBe(id)
				validateActionItem(def :: Types.ActionItemDefinition, "Gift")
			end
			for k in pairs(ActionConfig.Gifts) do
				expect(seen[k]).toBe(true)
			end
		end)

		it("maintains exact parity between PunishmentOrder and Punishments with valid minigame fields", function()
			expect(#ActionConfig.PunishmentOrder).toBe(5)
			local seen: { [string]: boolean } = {}
			for _, rawId in ipairs(ActionConfig.PunishmentOrder) do
				local id: any = rawId
				seen[id] = true
				local def = ActionConfig.GetItem("Punishment", id)
				expect(def).toBeDefined()
				expect((def :: Types.ActionItemDefinition).Id).toBe(id)
				validateActionItem(def :: Types.ActionItemDefinition, "Punishment")
			end
			for k in pairs(ActionConfig.Punishments) do
				expect(seen[k]).toBe(true)
			end
		end)

		it("rejects mismatched category/item lookups in ActionConfig.GetItem", function()
			expect(ActionConfig.GetItem("Gift", "ExplosiveFruitcake")).toBeNil()
			expect(ActionConfig.GetItem("Punishment", "ClassicToyBox")).toBeNil()
			expect(ActionConfig.GetItem("Invalid" :: any, "ClassicToyBox")).toBeNil()
		end)
	end)

	describe("NPCConfig Pools & Dialogue Matrices", function()
		it("provides non-empty Kid and Adult name, deed, and crime pools", function()
			expect(#NPCConfig.KidNames).toBeGreaterThanOrEqual(5)
			expect(#NPCConfig.AdultNames).toBeGreaterThanOrEqual(5)
			expect(#NPCConfig.NiceDeeds.Kid).toBeGreaterThanOrEqual(3)
			expect(#NPCConfig.NiceDeeds.Adult).toBeGreaterThanOrEqual(3)
			expect(#NPCConfig.NaughtyCrimes.Kid).toBeGreaterThanOrEqual(3)
			expect(#NPCConfig.NaughtyCrimes.Adult).toBeGreaterThanOrEqual(3)
		end)

		it("covers all 4 Reputation x ActionCategory reaction dialogue quadrants", function()
			for _, key in ipairs({ "Good_Gift", "Good_Punishment", "Bad_Punishment", "Bad_Gift" }) do
				local pool = (NPCConfig.ReactionDialogues :: any)[key]
				expect(type(pool)).toBe("table")
				expect(#pool).toBeGreaterThanOrEqual(2)
				for _, line in ipairs(pool) do
					expect(type(line)).toBe("string")
					expect(line ~= "").toBe(true)
				end
			end
		end)

		it("maps every Personality to non-empty AmbientChatterByPersonality lines", function()
			expect(#NPCConfig.Personalities).toBeGreaterThanOrEqual(5)
			for _, personality in ipairs(NPCConfig.Personalities) do
				local lines = NPCConfig.AmbientChatterByPersonality[personality]
				expect(lines).toBeDefined()
				expect(#lines).toBeGreaterThanOrEqual(2)
			end
			expect(#NPCConfig.SleepyChatter).toBeGreaterThanOrEqual(2)
			expect(#NPCConfig.GenericAmbientChatter).toBeGreaterThanOrEqual(2)
		end)
	end)
end
