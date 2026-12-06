--!strict
--[[
	HouseAndEmoteConfig.spec.luau
	Validates all 8 HouseConfig archetypes, deterministic SelectArchetypes category balancing,
	and EmoteConfig radial wheel / playback invariants.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local HouseConfig = require(Shared:WaitForChild("Config"):WaitForChild("HouseConfig"))
local EmoteConfig = require(Shared:WaitForChild("Config"):WaitForChild("EmoteConfig"))

local Framework = TestService:WaitForChild("SantaMadnessTests"):WaitForChild("Framework")
local SpecRunner = require(Framework:WaitForChild("SpecRunner"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local expect = ctx.expect

	local function countCategories(ids: { Types.HouseArchetypeId }): { [string]: number }
		local counts: { [string]: number } = { SingleStory = 0, TwoStory = 0, Basement = 0 }
		for _, rawId in ipairs(ids) do
			local def = HouseConfig.GetArchetype(rawId :: any)
			counts[def.Category] = (counts[def.Category] or 0) + 1
		end
		return counts
	end

	local function countUnique(ids: { Types.HouseArchetypeId }): number
		local seen: { [string]: boolean } = {}
		local n = 0
		for _, id in ipairs(ids) do
			if not seen[id] then
				seen[id] = true
				n += 1
			end
		end
		return n
	end

	describe("HouseConfig Archetypes & Seeded Selection", function()
		it("defines 8 archetypes consistent with SingleStory, TwoStory, and Basement flags", function()
			expect(#HouseConfig.ArchetypeOrder).toBe(8)
			for _, rawId in ipairs(HouseConfig.ArchetypeOrder) do
				local id: any = rawId
				local def = HouseConfig.GetArchetype(id)
				expect(def).toBeDefined()
				expect(def.Id).toBe(id)
				expect(def.FootprintWidth).toBeGreaterThanOrEqual(30)
				expect(def.FootprintDepth).toBeGreaterThanOrEqual(28)
				expect(def.NPCCount).toBeGreaterThanOrEqual(2)

				if def.Category == "SingleStory" then
					expect(def.HasSecondFloor).toBe(false)
					expect(def.HasBasement).toBe(false)
				elseif def.Category == "TwoStory" then
					expect(def.HasSecondFloor).toBe(true)
					expect(def.HasBasement).toBe(false)
				elseif def.Category == "Basement" then
					expect(def.HasBasement).toBe(true)
				end
			end
		end)

		it("guarantees balanced category distributions for Easy (4), Normal (6), and Hard (8)", function()
			for seed = 1, 20 do
				local easy = HouseConfig.SelectArchetypes(4, seed * 97)
				expect(#easy).toBe(4)
				expect(countUnique(easy)).toBe(4)
				expect(countCategories(easy)).toEqual({ SingleStory = 2, TwoStory = 1, Basement = 1 })

				local normal = HouseConfig.SelectArchetypes(6, seed * 97)
				expect(#normal).toBe(6)
				expect(countUnique(normal)).toBe(6)
				expect(countCategories(normal)).toEqual({ SingleStory = 2, TwoStory = 2, Basement = 2 })

				local hard = HouseConfig.SelectArchetypes(8, seed * 97)
				expect(#hard).toBe(8)
				expect(countUnique(hard)).toBe(8)
				expect(countCategories(hard)).toEqual({ SingleStory = 3, TwoStory = 3, Basement = 2 })
			end
		end)

		it("is deterministic for identical seeds and handles arbitrary counts (0, 1, 12)", function()
			expect(#HouseConfig.SelectArchetypes(0, 42)).toBe(0)
			expect(#HouseConfig.SelectArchetypes(-3, 42)).toBe(0)
			expect(#HouseConfig.SelectArchetypes(1, 42)).toBe(1)

			local twelve = HouseConfig.SelectArchetypes(12, 555)
			expect(#twelve).toBe(12)

			local runA = HouseConfig.SelectArchetypes(6, 123456)
			local runB = HouseConfig.SelectArchetypes(6, 123456)
			expect(runA).toEqual(runB)
		end)
	end)

	describe("EmoteConfig Wheel & Timing Contracts", function()
		it("maps all 8 radial wheel slots 1-to-1 with valid looping or timed durations", function()
			expect(#EmoteConfig.Order).toBe(8)
			expect(EmoteConfig.CooldownSeconds).toBeGreaterThan(0)

			local seen: { [string]: boolean } = {}
			for _, rawId in ipairs(EmoteConfig.Order) do
				local id = rawId :: string
				seen[id] = true
				local def = EmoteConfig.GetEmote(id)
				expect(def).toBeDefined()
				local emote = def :: Types.EmoteDefinition
				expect(emote.Id).toBe(id)
				expect(emote.DisplayName ~= "").toBe(true)
				expect(emote.BubbleText ~= "").toBe(true)
				expect(emote.BlendInSeconds).toBeGreaterThan(0)
				expect(emote.BlendOutSeconds).toBeGreaterThan(0)

				if emote.IsLooping then
					expect(emote.DurationSeconds).toBe(0)
				else
					expect(emote.DurationSeconds).toBeGreaterThan(0)
				end
			end

			for k in pairs(EmoteConfig.Emotes) do
				expect(seen[k]).toBe(true)
			end
			expect(EmoteConfig.GetEmote("NonExistentEmote")).toBeNil()
		end)
	end)
end
