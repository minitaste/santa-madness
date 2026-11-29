--!strict
--[[
	ShopConfig.luau
	Catalog of North Pole Shop items across Candy Cane & Robux-Exclusive tiers:
	1. Skins & 3D Outfit Cosmetics (Candy Skins + Robux-Exclusive Aura Skins)
	2. In-Match Gear / Skills & Perks (5 Candy-earnable Perks + 3 Robux-Only Perks)
	3. Hub Fun Items / Toys (Snowball Launcher, Steaming Hot Cocoa, Sleigh Bell Sparkler)
	4. Match Consumables (Robux-Only Patrol Bus Tickets + Candy/Robux Sleepy Dog Biscuits)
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
		Currency = "CandyCanes",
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
		Currency = "CandyCanes",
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
		Currency = "CandyCanes",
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
		Currency = "CandyCanes",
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
		Currency = "CandyCanes",
		PriceCandyCanes = 950,
		RequiredLevel = 4,
		AccentColor = Color3.fromRGB(95, 215, 255),
		TorsoColor = Color3.fromRGB(38, 58, 92),
		TrimColor = Color3.fromRGB(130, 230, 255),
		HatColor = Color3.fromRGB(48, 75, 120),
		HasAura = true,
		AuraColor = Color3.fromRGB(120, 225, 255),
	} :: Types.ShopItemDefinition,

	["Aurora Crystal Armor"] = {
		Id = "Aurora Crystal Armor",
		Category = "Skin",
		DisplayName = "Aurora Crystal Armor",
		Icon = "🌌",
		Description = "ROBUX EXCLUSIVE: Prismatic northern-lights crystal coat with a swirling rainbow snowflake aura!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 149,
		GamePassKey = "AuroraCrystalSkin",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(115, 255, 220),
		TorsoColor = Color3.fromRGB(45, 195, 210),
		TrimColor = Color3.fromRGB(205, 130, 255),
		HatColor = Color3.fromRGB(85, 115, 245),
		HasAura = true,
		AuraColor = Color3.fromRGB(125, 255, 225),
		IsPrismaticAura = true,
	} :: Types.ShopItemDefinition,

	["Celestial Starlight Santa"] = {
		Id = "Celestial Starlight Santa",
		Category = "Skin",
		DisplayName = "Celestial Starlight Santa",
		Icon = "🌟",
		Description = "VIP PASS EXCLUSIVE: Royal midnight-gold celestial Santa armor with radiant golden comet trails!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 399,
		GamePassKey = "VIPNorthPolePass",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 225, 95),
		TorsoColor = Color3.fromRGB(28, 35, 78),
		TrimColor = Color3.fromRGB(255, 215, 75),
		HatColor = Color3.fromRGB(42, 52, 115),
		HasAura = true,
		AuraColor = Color3.fromRGB(255, 230, 115),
		IsPrismaticAura = true,
	} :: Types.ShopItemDefinition,
}

ShopConfig.SkinOrder = {
	"Classic Red Coat",
	"Tactical Stealth Elf",
	"Gingerbread Commando",
	"Golden Sleigh Captain",
	"Frostbite Krampus Armor",
	"Aurora Crystal Armor",
	"Celestial Starlight Santa",
}

ShopConfig.Perks = {
	-- Candy Cane Earnable Perks
	TurboElfBoots = {
		Id = "TurboElfBoots",
		Category = "Perk",
		DisplayName = "Turbo Elf Sprint Boots",
		Icon = "🥾",
		Description = "Boosts your movement WalkSpeed by +25% (20 studs/s) in both the North Pole Hub and Neighborhood rounds!",
		Currency = "CandyCanes",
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
		Description = "Doubles your inspection range (28 studs) to see right through Disguised NPCs on Normal & Hard!",
		Currency = "CandyCanes",
		PriceCandyCanes = 350,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(185, 115, 255),
		DisguiseRevealMultiplier = 2.0,
	} :: Types.ShopItemDefinition,

	SoftSnowSlippers = {
		Id = "SoftSnowSlippers",
		Category = "Perk",
		DisplayName = "Soft Snow Slippers",
		Icon = "🧦",
		Description = "Eliminates indoor running & jumping footstep noise AND cuts door & chimney entry noise by 50%!",
		Currency = "CandyCanes",
		PriceCandyCanes = 400,
		RequiredLevel = 2,
		AccentColor = Color3.fromRGB(145, 225, 255),
		IndoorFootstepSilent = true,
		DoorChimneyNoiseMultiplier = 0.5,
	} :: Types.ShopItemDefinition,

	PeppermintMagnet = {
		Id = "PeppermintMagnet",
		Category = "Perk",
		DisplayName = "Golden Peppermint Charm",
		Icon = "🍬",
		Description = "Grants +25% bonus Candy Canes at the end of every completed Neighborhood delivery round! (Stacks with VIP)",
		Currency = "CandyCanes",
		PriceCandyCanes = 500,
		RequiredLevel = 2,
		AccentColor = Color3.fromRGB(255, 115, 145),
		CandyCaneMultiplier = 1.25,
	} :: Types.ShopItemDefinition,

	BiscuitWhisperer = {
		Id = "BiscuitWhisperer",
		Category = "Perk",
		DisplayName = "Biscuit Whisperer",
		Icon = "🦴",
		Description = "Cuts Barking Guard Dog detection radius in half (-50%) so you can slip right past front yards!",
		Currency = "CandyCanes",
		PriceCandyCanes = 550,
		RequiredLevel = 3,
		AccentColor = Color3.fromRGB(235, 175, 95),
		GuardDogRadiusMultiplier = 0.5,
	} :: Types.ShopItemDefinition,

	-- Robux-Only Premium Skills & Perks
	SilentNightCloak = {
		Id = "SilentNightCloak",
		Category = "Perk",
		DisplayName = "Silent Night Cloak",
		Icon = "🧥",
		Description = "ROBUX EXCLUSIVE: Cuts ALL noise you generate by 50% (actions, doors, footsteps) & Awake Parent flashlights ignore you!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 199,
		GamePassKey = "SilentNightCloak",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(150, 130, 255),
		NoiseReductionMultiplier = 0.5,
		IndoorFootstepSilent = true,
		IgnoreParentFlashlight = true,
	} :: Types.ShopItemDefinition,

	SantaXRaySpecs = {
		Id = "SantaXRaySpecs",
		Category = "Perk",
		DisplayName = "Santa's X-Ray Specs",
		Icon = "🕶️",
		Description = "ROBUX EXCLUSIVE: Permanently reveals ALL Disguised NPCs through walls at any range + widens minigame sweet spots by +35%!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 249,
		GamePassKey = "SantaXRaySpecs",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(220, 115, 255),
		XRayDisguiseReveal = true,
		MinigameSweetSpotBonus = 0.35,
	} :: Types.ShopItemDefinition,

	HyperSleighDash = {
		Id = "HyperSleighDash",
		Category = "Perk",
		DisplayName = "Hyper Sleigh Dash",
		Icon = "⚡",
		Description = "ROBUX EXCLUSIVE: Permanent +6 WalkSpeed (22 studs/s) PLUS active [Q] Sleigh Blink Dash with frosty trail (6s cooldown)!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 299,
		GamePassKey = "HyperSleighDash",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(75, 235, 255),
		WalkSpeedBonus = 6,
		GrantsActiveDash = true,
	} :: Types.ShopItemDefinition,
}

ShopConfig.PerkOrder = {
	"TurboElfBoots",
	"TruthGoggles",
	"SoftSnowSlippers",
	"PeppermintMagnet",
	"BiscuitWhisperer",
	"SilentNightCloak",
	"SantaXRaySpecs",
	"HyperSleighDash",
}

ShopConfig.Toys = {
	SnowballLauncher = {
		Id = "SnowballLauncher",
		Category = "Toy",
		DisplayName = "Festive Snowball Blaster",
		Icon = "⛄",
		Description = "Equip in the Hub and click to launch physics snowballs that burst into frosty particles!",
		Currency = "CandyCanes",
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
		Currency = "CandyCanes",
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
		Currency = "CandyCanes",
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
	DogBiscuit = {
		Id = "DogBiscuit",
		Category = "Consumable",
		DisplayName = "Sleepy Dog Biscuit",
		Icon = "🦴",
		Description = "Approach any Barking Guard Dog and press [E] to toss a sleepy treat and put it to sleep for the rest of the round! (1 use)",
		Currency = "CandyCanes",
		PriceCandyCanes = 50,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(235, 165, 95),
		IsConsumable = true,
	} :: Types.ShopItemDefinition,

	PatrolBusPass = {
		Id = "PatrolBusPass",
		Category = "Consumable",
		DisplayName = "Patrol Removal Bus Ticket (5-Pack)",
		Icon = "🚌",
		Description = "ROBUX ONLY: Grants 5 Express Bus Tickets! Press [E] near any Awake Parent patrol to summon the bus crew to haul them away.",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 39,
		DevProductKey = "BusPassPack_5",
		PackQuantity = 5,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 195, 55),
		IsConsumable = true,
	} :: Types.ShopItemDefinition,
}

ShopConfig.ConsumableOrder = {
	"DogBiscuit",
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
