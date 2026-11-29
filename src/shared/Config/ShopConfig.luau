--!strict
--[[
	ShopConfig.luau
	Catalog of North Pole Candy Cane Shop items across 3 categories:
	1. Skins & 3D Outfit Cosmetics (3D Coat, Festive Hat, and Particle Auras)
	2. In-Match Gear / Passive Perks (Turbo Elf Boots, Truth Goggles, Peppermint Magnet)
	3. Hub Fun Items / Toys (Snowball Launcher, Steaming Hot Cocoa, Sleigh Bell Sparkler)
]]

local Types = require(script.Parent.Parent.Types)

local ShopConfig = {}

ShopConfig.Skins = {
	["Classic Red Coat"] = {
		Id = "Classic Red Coat",
		Category = "Skin",
		DisplayName = "Classic Red Coat",
		Icon = "🎅",
		Description = "Standard-issue North Pole crimson velvet coat with white fur trim and Santa cap.",
		PriceCandyCanes = 0,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(220, 45, 55),
		TorsoColor = Color3.fromRGB(200, 35, 45),
		TrimColor = Color3.fromRGB(245, 248, 255),
		HatColor = Color3.fromRGB(210, 35, 45),
		HasAura = false,
	} :: Types.ShopItemDefinition,

	["Tactical Stealth Elf"] = {
		Id = "Tactical Stealth Elf",
		Category = "Skin",
		DisplayName = "Tactical Stealth Elf",
		Icon = "🥷",
		Description = "Midnight pine stealth jacket with gold reconnaissance trim for quiet chimney entries.",
		PriceCandyCanes = 150,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(55, 195, 115),
		TorsoColor = Color3.fromRGB(28, 85, 58),
		TrimColor = Color3.fromRGB(245, 200, 75),
		HatColor = Color3.fromRGB(32, 105, 70),
		HasAura = false,
	} :: Types.ShopItemDefinition,

	["Gingerbread Commando"] = {
		Id = "Gingerbread Commando",
		Category = "Skin",
		DisplayName = "Gingerbread Commando",
		Icon = "🍪",
		Description = "Oven-baked spiced cookie armor plating reinforced with royal sugar icing.",
		PriceCandyCanes = 300,
		RequiredLevel = 2,
		AccentColor = Color3.fromRGB(210, 130, 65),
		TorsoColor = Color3.fromRGB(165, 98, 48),
		TrimColor = Color3.fromRGB(255, 240, 220),
		HatColor = Color3.fromRGB(185, 110, 55),
		HasAura = false,
	} :: Types.ShopItemDefinition,

	["Golden Sleigh Captain"] = {
		Id = "Golden Sleigh Captain",
		Category = "Skin",
		DisplayName = "Golden Sleigh Captain",
		Icon = "👑",
		Description = "Radiant royal gold flight tunic surrounded by a shimmering starlight particle aura!",
		PriceCandyCanes = 600,
		RequiredLevel = 3,
		AccentColor = Color3.fromRGB(255, 215, 65),
		TorsoColor = Color3.fromRGB(235, 180, 40),
		TrimColor = Color3.fromRGB(255, 250, 210),
		HatColor = Color3.fromRGB(245, 195, 45),
		HasAura = true,
		AuraColor = Color3.fromRGB(255, 225, 95),
	} :: Types.ShopItemDefinition,

	["Frostbite Krampus Armor"] = {
		Id = "Frostbite Krampus Armor",
		Category = "Skin",
		DisplayName = "Frostbite Krampus Armor",
		Icon = "❄️",
		Description = "Glacial obsidian-ice plate armor wreathed in a swirling sub-zero blizzard aura!",
		PriceCandyCanes = 950,
		RequiredLevel = 4,
		AccentColor = Color3.fromRGB(95, 215, 255),
		TorsoColor = Color3.fromRGB(38, 58, 92),
		TrimColor = Color3.fromRGB(130, 230, 255),
		HatColor = Color3.fromRGB(48, 75, 120),
		HasAura = true,
		AuraColor = Color3.fromRGB(120, 225, 255),
	} :: Types.ShopItemDefinition,
}

ShopConfig.SkinOrder = {
	"Classic Red Coat",
	"Tactical Stealth Elf",
	"Gingerbread Commando",
	"Golden Sleigh Captain",
	"Frostbite Krampus Armor",
}

ShopConfig.Perks = {
	TurboElfBoots = {
		Id = "TurboElfBoots",
		Category = "Perk",
		DisplayName = "Turbo Elf Sprint Boots",
		Icon = "🥾",
		Description = "Boosts your movement WalkSpeed by +25% in both the North Pole Hub and Neighborhood rounds!",
		PriceCandyCanes = 200,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(80, 225, 135),
		WalkSpeedBonus = 4,
	} :: Types.ShopItemDefinition,

	TruthGoggles = {
		Id = "TruthGoggles",
		Category = "Perk",
		DisplayName = "Naughty-or-Nice Truth Goggles",
		Icon = "🥽",
		Description = "Doubles your inspection range (24 studs) to see right through Disguised NPCs on Normal & Hard!",
		PriceCandyCanes = 350,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(185, 115, 255),
		DisguiseRevealMultiplier = 2.0,
	} :: Types.ShopItemDefinition,

	PeppermintMagnet = {
		Id = "PeppermintMagnet",
		Category = "Perk",
		DisplayName = "Golden Peppermint Charm",
		Icon = "🍬",
		Description = "Grants +25% bonus Candy Canes at the end of every completed Neighborhood delivery round!",
		PriceCandyCanes = 500,
		RequiredLevel = 2,
		AccentColor = Color3.fromRGB(255, 115, 145),
		CandyCaneMultiplier = 1.25,
	} :: Types.ShopItemDefinition,
}

ShopConfig.PerkOrder = {
	"TurboElfBoots",
	"TruthGoggles",
	"PeppermintMagnet",
}

ShopConfig.Toys = {
	SnowballLauncher = {
		Id = "SnowballLauncher",
		Category = "Toy",
		DisplayName = "Festive Snowball Blaster",
		Icon = "⛄",
		Description = "Equip in the Hub and click to launch physics snowballs that burst into frosty particles!",
		PriceCandyCanes = 120,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(125, 220, 255),
	} :: Types.ShopItemDefinition,

	HotCocoaMug = {
		Id = "HotCocoaMug",
		Category = "Toy",
		DisplayName = "Steaming Marshmallow Cocoa",
		Icon = "☕",
		Description = "Take a warm sip in the Hub for a 6-second Peppermint Sugar Rush speed & jump boost!",
		PriceCandyCanes = 180,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(215, 140, 85),
	} :: Types.ShopItemDefinition,

	SleighBellSparkler = {
		Id = "SleighBellSparkler",
		Category = "Toy",
		DisplayName = "Golden Sleigh Bell Sparkler",
		Icon = "✨",
		Description = "Wave a dazzling holiday wand that showers golden fireworks and festive sparkles around you!",
		PriceCandyCanes = 260,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 215, 75),
	} :: Types.ShopItemDefinition,
}

ShopConfig.ToyOrder = {
	"SnowballLauncher",
	"HotCocoaMug",
	"SleighBellSparkler",
}

ShopConfig.Consumables = {
	PatrolBusPass = {
		Id = "PatrolBusPass",
		Category = "Consumable",
		DisplayName = "Patrol Removal Bus Ticket",
		Icon = "🚌",
		Description = "Approach any Awake Parent patrol and press [E] to summon the Express Bus crew to haul them away! (1 use per ticket)",
		PriceCandyCanes = 1,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 195, 55),
		IsConsumable = true,
	} :: Types.ShopItemDefinition,
}

ShopConfig.ConsumableOrder = {
	"PatrolBusPass",
}

function ShopConfig.GetItem(category: Types.ShopCategory, itemId: string): Types.ShopItemDefinition?
	if category == "Skin" then
		return ShopConfig.Skins[itemId]
	elseif category == "Perk" then
		return ShopConfig.Perks[itemId]
	elseif category == "Toy" then
		return ShopConfig.Toys[itemId]
	elseif category == "Consumable" then
		return ShopConfig.Consumables[itemId]
	end
	return nil
end

return ShopConfig
