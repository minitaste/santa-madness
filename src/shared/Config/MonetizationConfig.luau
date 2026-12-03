--!strict
--[[
	MonetizationConfig.luau
	Central catalog of Roblox GamePasses and Developer Products for "SANTA MADNESS".
	Replace AssetId = 0 placeholders with live Creator Dashboard IDs before publishing.
	When AssetId == 0 in Roblox Studio and AllowStudioMockPurchases is true, MonetizationService
	simulates purchases safely so every Robux perk, pass, and boost is playable out-of-the-box.
]]

local Types = require(script.Parent.Parent.Types)

local MonetizationConfig = {}

-- Enables local purchase simulation in Roblox Studio when AssetId == 0
MonetizationConfig.AllowStudioMockPurchases = true

MonetizationConfig.GamePasses = {
	VIPNorthPolePass = {
		Key = "VIPNorthPolePass",
		AssetId = 2108796160,
		DisplayName = "VIP North Pole Commander",
		Icon = "👑",
		Description = "Permanent 2x Candy Canes, 1.5x XP, golden [VIP] tag, Celestial Starlight Santa skin, & 1 FREE Patrol Bus use every match!",
		PriceRobux = 399,
		AccentColor = Color3.fromRGB(255, 215, 65),
		BadgeText = "BEST VALUE",
		GrantsSkinId = "Celestial Starlight Santa",
	} :: Types.GamePassDefinition,

	DualPerkHarness = {
		Key = "DualPerkHarness",
		AssetId = 2108286309,
		DisplayName = "Dual Perk Harness (2nd Slot)",
		Icon = "🎒",
		Description = "Unlocks a 2nd active Perk slot! Combine any two Candy or Robux Perks simultaneously.",
		PriceRobux = 149,
		AccentColor = Color3.fromRGB(115, 225, 255),
		BadgeText = "POPULAR",
	} :: Types.GamePassDefinition,

	SilentNightCloak = {
		Key = "SilentNightCloak",
		AssetId = 2108004365,
		DisplayName = "Silent Night Cloak (Perk)",
		Icon = "🧥",
		Description = "Robux-Exclusive Stealth Perk: Cuts ALL noise you make by 50% AND Awake Parent flashlights ignore you!",
		PriceRobux = 199,
		AccentColor = Color3.fromRGB(145, 130, 255),
		BadgeText = "ROBUX PERK",
		GrantsPerkId = "SilentNightCloak",
	} :: Types.GamePassDefinition,

	SantaXRaySpecs = {
		Key = "SantaXRaySpecs",
		AssetId = 0, -- Replace with live GamePass ID
		DisplayName = "Santa's X-Ray Specs (Perk)",
		Icon = "🕶️",
		Description = "Robux-Exclusive Detective Perk: Reveals ALL Disguised NPCs through walls & widens minigame sweet spots by +35%!",
		PriceRobux = 249,
		AccentColor = Color3.fromRGB(215, 115, 255),
		BadgeText = "ROBUX PERK",
		GrantsPerkId = "SantaXRaySpecs",
	} :: Types.GamePassDefinition,

	HyperSleighDash = {
		Key = "HyperSleighDash",
		AssetId = 0, -- Replace with live GamePass ID
		DisplayName = "Hyper Sleigh Dash (Perk)",
		Icon = "⚡",
		Description = "Robux-Exclusive Mobility Skill: Permanent +6 WalkSpeed PLUS active [F] Sleigh Blink Dash (6s cooldown)!",
		PriceRobux = 299,
		AccentColor = Color3.fromRGB(75, 235, 255),
		BadgeText = "ACTIVE SKILL",
		GrantsPerkId = "HyperSleighDash",
	} :: Types.GamePassDefinition,

	AuroraCrystalSkin = {
		Key = "AuroraCrystalSkin",
		AssetId = 2108664242,
		DisplayName = "Aurora Crystal Armor (Skin)",
		Icon = "🌌",
		Description = "Robux-Exclusive prismatic neon-aurora 3D armor wreathed in a shimmering rainbow snowflake aura!",
		PriceRobux = 149,
		AccentColor = Color3.fromRGB(120, 255, 225),
		BadgeText = "EXCLUSIVE SKIN",
		GrantsSkinId = "Aurora Crystal Armor",
	} :: Types.GamePassDefinition,

	CandyCaneMonarchSkin = {
		Key = "CandyCaneMonarchSkin",
		AssetId = 2109401361,
		DisplayName = "Candy Cane Monarch (Skin)",
		Icon = "🍬",
		Description = "Robux-Exclusive peppermint-swirl royal regalia with sugar-glazed shoulder mantles, candy crown & sparkle aura!",
		PriceRobux = 179,
		AccentColor = Color3.fromRGB(255, 95, 130),
		BadgeText = "ROBUX SKIN",
		GrantsSkinId = "Candy Cane Monarch",
	} :: Types.GamePassDefinition,

	CyberSantaSkin = {
		Key = "CyberSantaSkin",
		AssetId = 0, -- Replace with live GamePass ID
		DisplayName = "Cyber Santa 2099 (Skin)",
		Icon = "🤖",
		Description = "Robux-Exclusive matte-carbon & crimson-neon cyber exosuit with thruster jetpack, holo-visor & digital spark trail!",
		PriceRobux = 199,
		AccentColor = Color3.fromRGB(70, 235, 255),
		BadgeText = "ROBUX SKIN",
		GrantsSkinId = "Cyber Santa 2099",
	} :: Types.GamePassDefinition,

	ShadowPhantomSkin = {
		Key = "ShadowPhantomSkin",
		AssetId = 2109599270,
		DisplayName = "Shadow Grinch Phantom (Skin)",
		Icon = "👻",
		Description = "Robux-Exclusive obsidian & toxic-emerald phantom cloak with floating spectral chains & eerie smoke trail!",
		PriceRobux = 249,
		AccentColor = Color3.fromRGB(85, 255, 125),
		BadgeText = "LIMITED STYLE",
		GrantsSkinId = "Shadow Grinch Phantom",
	} :: Types.GamePassDefinition,

	InfernoChimneySkin = {
		Key = "InfernoChimneySkin",
		AssetId = 0, -- Replace with live GamePass ID
		DisplayName = "Inferno Chimney Demon (Skin)",
		Icon = "🔥",
		Description = "Robux-Exclusive molten-coal forged iron armor with glowing magma cracks, ember cape & rising flame aura!",
		PriceRobux = 299,
		AccentColor = Color3.fromRGB(255, 115, 40),
		BadgeText = "MYTHIC SKIN",
		GrantsSkinId = "Inferno Chimney Demon",
	} :: Types.GamePassDefinition,
}

MonetizationConfig.GamePassOrder = {
	"VIPNorthPolePass",
	"DualPerkHarness",
	"SilentNightCloak",
	"SantaXRaySpecs",
	"HyperSleighDash",
	"AuroraCrystalSkin",
	"CandyCaneMonarchSkin",
	"CyberSantaSkin",
	"ShadowPhantomSkin",
	"InfernoChimneySkin",
} :: { Types.GamePassKey }

MonetizationConfig.DevProducts = {
	BusPassPack_5 = {
		Key = "BusPassPack_5",
		AssetId = 3739244030,
		DisplayName = "Patrol Bus Tickets (5-Pack)",
		Icon = "🚌",
		Description = "5 Express Bus Tickets! Press [E] on any Awake Parent patrol to summon the bus crew and haul them away.",
		PriceRobux = 39,
		AccentColor = Color3.fromRGB(255, 195, 55),
		BadgeText = "ROBUX ONLY",
		RewardType = "Consumable",
		RewardItemId = "PatrolBusPass",
		RewardAmount = 5,
	} :: Types.DevProductDefinition,

	DogBiscuitPack_5 = {
		Key = "DogBiscuitPack_5",
		AssetId = 3739244199,
		DisplayName = "Sleepy Dog Biscuits (5-Pack)",
		Icon = "🦴",
		Description = "5 Sleepy Dog Biscuits! Toss to any Barking Guard Dog [E] to put it to sleep for the rest of the round.",
		PriceRobux = 39,
		AccentColor = Color3.fromRGB(235, 165, 95),
		BadgeText = "5-PACK",
		RewardType = "Consumable",
		RewardItemId = "DogBiscuit",
		RewardAmount = 5,
	} :: Types.DevProductDefinition,

	CandyPack_Small = {
		Key = "CandyPack_Small",
		AssetId = 3739244282,
		DisplayName = "Pocket of Candies (+500 🍬)",
		Icon = "🍬",
		Description = "Instantly adds 500 Candy Canes to your North Pole balance.",
		PriceRobux = 49,
		AccentColor = Color3.fromRGB(255, 115, 145),
		RewardType = "CandyCanes",
		RewardAmount = 500,
	} :: Types.DevProductDefinition,

	CandyPack_Medium = {
		Key = "CandyPack_Medium",
		AssetId = 3739244418,
		DisplayName = "Sack of Candies (+1,500 🍬)",
		Icon = "🍭",
		Description = "Instantly adds 1,500 Candy Canes (+20% bonus value) to your North Pole balance.",
		PriceRobux = 129,
		AccentColor = Color3.fromRGB(255, 130, 175),
		BadgeText = "+20% BONUS",
		RewardType = "CandyCanes",
		RewardAmount = 1500,
	} :: Types.DevProductDefinition,

	CandyPack_Large = {
		Key = "CandyPack_Large",
		AssetId = 3739244571,
		DisplayName = "Sleighload of Candies (+4,000 🍬)",
		Icon = "🎁",
		Description = "Instantly adds 4,000 Candy Canes (+60% bonus value) to your North Pole balance.",
		PriceRobux = 299,
		AccentColor = Color3.fromRGB(255, 185, 85),
		BadgeText = "+60% BONUS",
		RewardType = "CandyCanes",
		RewardAmount = 4000,
	} :: Types.DevProductDefinition,

	CandyPack_Mega = {
		Key = "CandyPack_Mega",
		AssetId = 3739244712,
		DisplayName = "North Pole Vault (+10,000 🍬)",
		Icon = "🏔️",
		Description = "Instantly adds 10,000 Candy Canes (+100% bonus value) to your North Pole balance!",
		PriceRobux = 649,
		AccentColor = Color3.fromRGB(255, 220, 75),
		BadgeText = "+100% MEGA",
		RewardType = "CandyCanes",
		RewardAmount = 10000,
	} :: Types.DevProductDefinition,

	SquadNoiseReset = {
		Key = "SquadNoiseReset",
		AssetId = 3739244842,
		DisplayName = "Silent Night Reset",
		Icon = "🔇",
		Description = "In-Match Squad Boost: Instantly clears the Noise Meter to 0% and removes 1 Noise Strike!",
		PriceRobux = 49,
		AccentColor = Color3.fromRGB(95, 235, 175),
		BadgeText = "SQUAD SAVE",
		RewardType = "SquadNoiseReset",
		RewardAmount = 1,
		InMatchOnly = true,
	} :: Types.DevProductDefinition,

	SquadTimeFreeze = {
		Key = "SquadTimeFreeze",
		AssetId = 3739244919,
		DisplayName = "+60s Magic Clock",
		Icon = "⏱️",
		Description = "In-Match Squad Boost: Adds +60 seconds to the round timer for your entire squad! (1 per match)",
		PriceRobux = 49,
		AccentColor = Color3.fromRGB(115, 200, 255),
		BadgeText = "SQUAD BOOST",
		RewardType = "SquadTimeFreeze",
		RewardAmount = 60,
		InMatchOnly = true,
	} :: Types.DevProductDefinition,
}

MonetizationConfig.DevProductOrder = {
	"BusPassPack_5",
	"DogBiscuitPack_5",
	"CandyPack_Small",
	"CandyPack_Medium",
	"CandyPack_Large",
	"CandyPack_Mega",
} :: { Types.DevProductKey }

function MonetizationConfig.GetGamePassById(assetId: number): Types.GamePassDefinition?
	if assetId <= 0 then
		return nil
	end
	for _, def in pairs(MonetizationConfig.GamePasses) do
		if def.AssetId == assetId then
			return def
		end
	end
	return nil
end

function MonetizationConfig.GetDevProductById(productId: number): Types.DevProductDefinition?
	if productId <= 0 then
		return nil
	end
	for _, def in pairs(MonetizationConfig.DevProducts) do
		if def.AssetId == productId then
			return def
		end
	end
	return nil
end

function MonetizationConfig.GetCandyPacks(): { Types.DevProductDefinition }
	local packs: { Types.DevProductDefinition } = {}
	for _, prodKey in ipairs(MonetizationConfig.DevProductOrder) do
		local def = MonetizationConfig.DevProducts[prodKey]
		if def and def.RewardType == "CandyCanes" then
			table.insert(packs, def)
		end
	end
	table.sort(packs, function(a: Types.DevProductDefinition, b: Types.DevProductDefinition): boolean
		return a.RewardAmount < b.RewardAmount
	end)
	return packs
end

function MonetizationConfig.GetRecommendedCandyPack(shortfall: number): Types.DevProductDefinition?
	local packs = MonetizationConfig.GetCandyPacks()
	if #packs == 0 then
		return nil
	end
	for _, pack in ipairs(packs) do
		if pack.RewardAmount >= shortfall then
			return pack
		end
	end
	return packs[#packs]
end

return MonetizationConfig
