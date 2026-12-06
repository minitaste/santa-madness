--!strict
--[[
	HouseConfig.luau
	Definitions for the 8 handcrafted festive house archetypes and deterministic
	per-match archetype selection across SingleStory, TwoStory, and Basement categories.
]]

local Types = require(script.Parent.Parent.Types)

local HouseConfig = {}

HouseConfig.Archetypes = {
	CozyRanch = {
		Id = "CozyRanch",
		DisplayName = "Candy Cane Ranch",
		Category = "SingleStory",
		FootprintWidth = 42,
		FootprintDepth = 30,
		HasSecondFloor = false,
		HasBasement = false,
		NPCCount = 2,
		ExteriorColor = Color3.fromRGB(220, 95, 95),
		AccentColor = Color3.fromRGB(245, 245, 245),
	},

	GingerbreadCottage = {
		Id = "GingerbreadCottage",
		DisplayName = "Gingerbread Cottage",
		Category = "SingleStory",
		FootprintWidth = 36,
		FootprintDepth = 34,
		HasSecondFloor = false,
		HasBasement = false,
		NPCCount = 2,
		ExteriorColor = Color3.fromRGB(165, 105, 65),
		AccentColor = Color3.fromRGB(255, 235, 210),
	},

	WorkshopGarage = {
		Id = "WorkshopGarage",
		DisplayName = "Toymaker's Garage",
		Category = "SingleStory",
		FootprintWidth = 44,
		FootprintDepth = 34,
		HasSecondFloor = false,
		HasBasement = false,
		NPCCount = 2,
		ExteriorColor = Color3.fromRGB(70, 140, 105),
		AccentColor = Color3.fromRGB(225, 175, 65),
	},

	SnowyColonial = {
		Id = "SnowyColonial",
		DisplayName = "Snowy Colonial",
		Category = "TwoStory",
		FootprintWidth = 38,
		FootprintDepth = 34,
		HasSecondFloor = true,
		HasBasement = false,
		NPCCount = 3,
		ExteriorColor = Color3.fromRGB(95, 135, 185),
		AccentColor = Color3.fromRGB(235, 242, 250),
	},

	AFrameCabin = {
		Id = "AFrameCabin",
		DisplayName = "Alpine A-Frame",
		Category = "TwoStory",
		FootprintWidth = 36,
		FootprintDepth = 38,
		HasSecondFloor = true,
		HasBasement = false,
		NPCCount = 3,
		ExteriorColor = Color3.fromRGB(145, 95, 60),
		AccentColor = Color3.fromRGB(215, 70, 65),
	},

	VictorianManor = {
		Id = "VictorianManor",
		DisplayName = "Tinsel Victorian",
		Category = "TwoStory",
		FootprintWidth = 42,
		FootprintDepth = 36,
		HasSecondFloor = true,
		HasBasement = false,
		NPCCount = 3,
		ExteriorColor = Color3.fromRGB(130, 95, 165),
		AccentColor = Color3.fromRGB(245, 215, 110),
	},

	SplitLevelCellar = {
		Id = "SplitLevelCellar",
		DisplayName = "Frostbite Cellar",
		Category = "Basement",
		FootprintWidth = 38,
		FootprintDepth = 34,
		HasSecondFloor = false,
		HasBasement = true,
		NPCCount = 3,
		ExteriorColor = Color3.fromRGB(110, 155, 170),
		AccentColor = Color3.fromRGB(75, 95, 115),
	},

	SuburbanFrostVilla = {
		Id = "SuburbanFrostVilla",
		DisplayName = "North Star Villa",
		Category = "Basement",
		FootprintWidth = 40,
		FootprintDepth = 34,
		HasSecondFloor = true,
		HasBasement = true,
		NPCCount = 3,
		ExteriorColor = Color3.fromRGB(215, 195, 160),
		AccentColor = Color3.fromRGB(190, 55, 65),
	},
} :: { [Types.HouseArchetypeId]: Types.HouseArchetypeDefinition }

HouseConfig.ArchetypeOrder = {
	"CozyRanch",
	"GingerbreadCottage",
	"WorkshopGarage",
	"SnowyColonial",
	"AFrameCabin",
	"VictorianManor",
	"SplitLevelCellar",
	"SuburbanFrostVilla",
} :: { Types.HouseArchetypeId }

local function shuffleInPlace<T>(list: { T }, rng: Random)
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function appendSlice(dest: { Types.HouseArchetypeId }, source: { Types.HouseArchetypeId }, count: number)
	local limit = math.min(count, #source)
	for i = 1, limit do
		table.insert(dest, source[i])
	end
end

function HouseConfig.GetArchetype(archetypeId: Types.HouseArchetypeId): Types.HouseArchetypeDefinition
	return HouseConfig.Archetypes[archetypeId]
end

function HouseConfig.SelectArchetypes(count: number, seed: number): { Types.HouseArchetypeId }
	if count <= 0 then
		return {}
	end

	local rng = Random.new(seed)

	local singleStory: { Types.HouseArchetypeId } = {}
	local twoStory: { Types.HouseArchetypeId } = {}
	local basement: { Types.HouseArchetypeId } = {}

	for _, rawId in ipairs(HouseConfig.ArchetypeOrder) do
		local id = rawId :: Types.HouseArchetypeId
		local def = (HouseConfig.Archetypes :: any)[id] :: Types.HouseArchetypeDefinition
		if def.Category == "SingleStory" then
			table.insert(singleStory, id)
		elseif def.Category == "TwoStory" then
			table.insert(twoStory, id)
		else
			table.insert(basement, id)
		end
	end

	shuffleInPlace(singleStory, rng)
	shuffleInPlace(twoStory, rng)
	shuffleInPlace(basement, rng)

	local selected: { Types.HouseArchetypeId } = {}

	if count == 4 then
		appendSlice(selected, singleStory, 2)
		appendSlice(selected, twoStory, 1)
		appendSlice(selected, basement, 1)
	elseif count == 6 then
		appendSlice(selected, singleStory, 2)
		appendSlice(selected, twoStory, 2)
		appendSlice(selected, basement, 2)
	elseif count == 8 then
		appendSlice(selected, singleStory, #singleStory)
		appendSlice(selected, twoStory, #twoStory)
		appendSlice(selected, basement, #basement)
	else
		local pool: { Types.HouseArchetypeId } = table.clone(HouseConfig.ArchetypeOrder)
		shuffleInPlace(pool, rng)

		local remaining = count
		while remaining > 0 do
			local take = math.min(remaining, #pool)
			appendSlice(selected, pool, take)
			remaining -= take
			if remaining > 0 then
				shuffleInPlace(pool, rng)
			end
		end
	end

	shuffleInPlace(selected, rng)
	return selected
end

return HouseConfig
