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
		Description = "Tailored crimson velvet Santa tailcoat with shearling collar, holly brooch, golden sleigh-bell buttons, mini toy satchel & curved Santa cap.",
		Currency = "CandyCanes",
		PriceCandyCanes = 0,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(220, 45, 55),
		OutfitStyle = "ClassicRedCoat",
		TorsoColor = Color3.fromRGB(198, 32, 44),
		SecondaryColor = Color3.fromRGB(32, 32, 38),
		TrimColor = Color3.fromRGB(248, 250, 255),
		HatColor = Color3.fromRGB(205, 34, 46),
		BootColor = Color3.fromRGB(36, 30, 30),
		HasAura = false,
	} :: Types.ShopItemDefinition,

	["Tactical Stealth Elf"] = {
		Id = "Tactical Stealth Elf",
		Category = "Skin",
		DisplayName = "Tactical Stealth Elf",
		Icon = "🥷",
		Description = "Midnight-pine spec-ops rig with MOLLE pouches, glowing forearm wrist-radar, rope-spool grapple pack & quad-tube panoramic NVG elf hood.",
		Currency = "CandyCanes",
		PriceCandyCanes = 300,
		RequiredLevel = 2,
		AccentColor = Color3.fromRGB(55, 195, 115),
		OutfitStyle = "TacticalStealthElf",
		TorsoColor = Color3.fromRGB(26, 78, 54),
		SecondaryColor = Color3.fromRGB(22, 28, 32),
		TrimColor = Color3.fromRGB(245, 200, 75),
		HatColor = Color3.fromRGB(24, 68, 48),
		BootColor = Color3.fromRGB(24, 28, 30),
		HasAura = false,
	} :: Types.ShopItemDefinition,

	["Gingerbread Commando"] = {
		Id = "Gingerbread Commando",
		Category = "Skin",
		DisplayName = "Gingerbread Commando",
		Icon = "🍪",
		Description = "Oven-baked spiced cookie armor with candy bow-tie, frosted gumdrop buttons, waffle biscuit shield, crossed candy cane & peppermint helmet.",
		Currency = "CandyCanes",
		PriceCandyCanes = 550,
		RequiredLevel = 4,
		AccentColor = Color3.fromRGB(210, 130, 65),
		OutfitStyle = "GingerbreadCommando",
		TorsoColor = Color3.fromRGB(168, 102, 52),
		SecondaryColor = Color3.fromRGB(130, 74, 34),
		TrimColor = Color3.fromRGB(255, 245, 232),
		HatColor = Color3.fromRGB(178, 108, 56),
		BootColor = Color3.fromRGB(112, 64, 32),
		HasAura = false,
	} :: Types.ShopItemDefinition,

	["Golden Sleigh Captain"] = {
		Id = "Golden Sleigh Captain",
		Category = "Skin",
		DisplayName = "Golden Sleigh Captain",
		Icon = "👑",
		Description = "Gilded naval admiral tailcoat with hussar cords, fringed bullion epaulettes, ceremonial sabre, pleated crimson cape & starlight aura!",
		Currency = "CandyCanes",
		PriceCandyCanes = 850,
		RequiredLevel = 7,
		AccentColor = Color3.fromRGB(255, 215, 65),
		OutfitStyle = "GoldenSleighCaptain",
		TorsoColor = Color3.fromRGB(228, 174, 42),
		SecondaryColor = Color3.fromRGB(175, 28, 42),
		TrimColor = Color3.fromRGB(255, 248, 205),
		HatColor = Color3.fromRGB(45, 52, 82),
		BootColor = Color3.fromRGB(62, 42, 24),
		HasAura = true,
		AuraColor = Color3.fromRGB(255, 225, 95),
		LightColor = Color3.fromRGB(255, 215, 110),
	} :: Types.ShopItemDefinition,

	["Frostbite Krampus Armor"] = {
		Id = "Frostbite Krampus Armor",
		Category = "Skin",
		DisplayName = "Frostbite Krampus Armor",
		Icon = "❄️",
		Description = "Glacial obsidian-iron dreadnought plate with frost-heart core, tri-spire ice pauldrons, spiral Krampus horns & sub-zero blizzard aura!",
		Currency = "CandyCanes",
		PriceCandyCanes = 1200,
		RequiredLevel = 10,
		AccentColor = Color3.fromRGB(95, 215, 255),
		OutfitStyle = "FrostbiteKrampus",
		TorsoColor = Color3.fromRGB(36, 52, 82),
		SecondaryColor = Color3.fromRGB(24, 30, 44),
		TrimColor = Color3.fromRGB(125, 230, 255),
		HatColor = Color3.fromRGB(30, 38, 56),
		BootColor = Color3.fromRGB(28, 36, 54),
		HasAura = true,
		AuraColor = Color3.fromRGB(120, 225, 255),
		LightColor = Color3.fromRGB(95, 210, 255),
	} :: Types.ShopItemDefinition,

	["Aurora Crystal Armor"] = {
		Id = "Aurora Crystal Armor",
		Category = "Skin",
		DisplayName = "Aurora Crystal Armor",
		Icon = "🌌",
		Description = "ROBUX EXCLUSIVE: Faceted Borealis crystal cuirass with levitating prism halos, sweeping aurora energy wings, 7-spire diadem & prismatic trail!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 149,
		GamePassKey = "AuroraCrystalSkin",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(115, 255, 220),
		OutfitStyle = "AuroraCrystal",
		TorsoColor = Color3.fromRGB(42, 178, 198),
		SecondaryColor = Color3.fromRGB(92, 68, 195),
		TrimColor = Color3.fromRGB(205, 130, 255),
		HatColor = Color3.fromRGB(95, 220, 255),
		BootColor = Color3.fromRGB(58, 92, 185),
		HasAura = true,
		AuraColor = Color3.fromRGB(125, 255, 225),
		IsPrismaticAura = true,
		HasTrail = true,
		TrailColor = Color3.fromRGB(125, 255, 230),
		LightColor = Color3.fromRGB(130, 240, 255),
	} :: Types.ShopItemDefinition,

	["Candy Cane Monarch"] = {
		Id = "Candy Cane Monarch",
		Category = "Skin",
		DisplayName = "Candy Cane Monarch",
		Icon = "🍬",
		Description = "ROBUX EXCLUSIVE: Peppermint royal doublet with ermine collar, crossed candy-cane scepters, 3D swirl buckle, sovereign crown & sparkle trail!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 179,
		GamePassKey = "CandyCaneMonarchSkin",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 95, 130),
		OutfitStyle = "CandyCaneMonarch",
		TorsoColor = Color3.fromRGB(230, 42, 68),
		SecondaryColor = Color3.fromRGB(255, 145, 175),
		TrimColor = Color3.fromRGB(255, 250, 252),
		HatColor = Color3.fromRGB(255, 72, 108),
		BootColor = Color3.fromRGB(215, 38, 62),
		HasAura = true,
		AuraColor = Color3.fromRGB(255, 165, 195),
		HasTrail = true,
		TrailColor = Color3.fromRGB(255, 120, 155),
		LightColor = Color3.fromRGB(255, 155, 185),
	} :: Types.ShopItemDefinition,

	["Cyber Santa 2099"] = {
		Id = "Cyber Santa 2099",
		Category = "Skin",
		DisplayName = "Cyber Santa 2099",
		Icon = "🤖",
		Description = "ROBUX EXCLUSIVE: Matte-carbon mecha exosuit with arc-reactor core, forearm holo-blade, quad-wing plasma thruster jetpack & HUD visor!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 199,
		GamePassKey = "CyberSantaSkin",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(70, 235, 255),
		OutfitStyle = "CyberSanta2099",
		TorsoColor = Color3.fromRGB(30, 34, 42),
		SecondaryColor = Color3.fromRGB(235, 42, 64),
		TrimColor = Color3.fromRGB(70, 235, 255),
		HatColor = Color3.fromRGB(24, 28, 36),
		BootColor = Color3.fromRGB(28, 32, 40),
		HasAura = true,
		AuraColor = Color3.fromRGB(70, 235, 255),
		HasTrail = true,
		TrailColor = Color3.fromRGB(70, 235, 255),
		LightColor = Color3.fromRGB(80, 225, 255),
	} :: Types.ShopItemDefinition,

	["Shadow Grinch Phantom"] = {
		Id = "Shadow Grinch Phantom",
		Category = "Skin",
		DisplayName = "Shadow Grinch Phantom",
		Icon = "👻",
		Description = "ROBUX EXCLUSIVE: Obsidian wraith shroud with toxic-emerald ribcage, orbiting shackle wisps, hip soul-lantern & tattered phantom cloak!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 249,
		GamePassKey = "ShadowPhantomSkin",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(85, 255, 125),
		OutfitStyle = "ShadowGrinchPhantom",
		TorsoColor = Color3.fromRGB(22, 28, 26),
		SecondaryColor = Color3.fromRGB(34, 98, 52),
		TrimColor = Color3.fromRGB(95, 255, 120),
		HatColor = Color3.fromRGB(18, 24, 22),
		BootColor = Color3.fromRGB(20, 26, 24),
		HasAura = true,
		AuraColor = Color3.fromRGB(85, 255, 120),
		HasTrail = true,
		TrailColor = Color3.fromRGB(75, 235, 110),
		LightColor = Color3.fromRGB(85, 255, 125),
	} :: Types.ShopItemDefinition,

	["Inferno Chimney Demon"] = {
		Id = "Inferno Chimney Demon",
		Category = "Skin",
		DisplayName = "Inferno Chimney Demon",
		Icon = "🔥",
		Description = "ROBUX EXCLUSIVE: Volcanic basalt plate with blazing furnace chest grate, twin smoking chimney stacks, swept demon horns & magma aura!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 299,
		GamePassKey = "InfernoChimneySkin",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 115, 40),
		OutfitStyle = "InfernoChimneyDemon",
		TorsoColor = Color3.fromRGB(34, 26, 28),
		SecondaryColor = Color3.fromRGB(185, 48, 20),
		TrimColor = Color3.fromRGB(255, 130, 35),
		HatColor = Color3.fromRGB(38, 24, 24),
		BootColor = Color3.fromRGB(32, 22, 22),
		HasAura = true,
		AuraColor = Color3.fromRGB(255, 115, 35),
		HasTrail = true,
		TrailColor = Color3.fromRGB(255, 95, 25),
		LightColor = Color3.fromRGB(255, 125, 45),
	} :: Types.ShopItemDefinition,

	["Celestial Starlight Santa"] = {
		Id = "Celestial Starlight Santa",
		Category = "Skin",
		DisplayName = "Celestial Starlight Santa",
		Icon = "🌟",
		Description = "VIP PASS EXCLUSIVE: Midnight-nebula astral regalia with 6-feather golden seraph wings, starburst crest, circular astrolabe halo & comet trail!",
		Currency = "Robux",
		PriceCandyCanes = 0,
		PriceRobux = 399,
		GamePassKey = "VIPNorthPolePass",
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(255, 225, 95),
		OutfitStyle = "CelestialStarlight",
		TorsoColor = Color3.fromRGB(26, 32, 74),
		SecondaryColor = Color3.fromRGB(64, 48, 135),
		TrimColor = Color3.fromRGB(255, 215, 75),
		HatColor = Color3.fromRGB(34, 42, 96),
		BootColor = Color3.fromRGB(24, 28, 62),
		HasAura = true,
		AuraColor = Color3.fromRGB(255, 230, 115),
		IsPrismaticAura = true,
		HasTrail = true,
		TrailColor = Color3.fromRGB(255, 220, 95),
		LightColor = Color3.fromRGB(255, 225, 125),
	} :: Types.ShopItemDefinition,
}

ShopConfig.SkinOrder = {
	"Classic Red Coat",
	"Tactical Stealth Elf",
	"Gingerbread Commando",
	"Golden Sleigh Captain",
	"Frostbite Krampus Armor",
	"Aurora Crystal Armor",
	"Candy Cane Monarch",
	"Cyber Santa 2099",
	"Shadow Grinch Phantom",
	"Inferno Chimney Demon",
	"Celestial Starlight Santa",
}

ShopConfig.Perks = {
	-- Candy Cane Earnable Perks (Upgradeable Lv.1 -> Lv.5)
	TurboElfBoots = {
		Id = "TurboElfBoots",
		Category = "Perk",
		DisplayName = "Turbo Elf Sprint Boots",
		Icon = "🥾",
		Description = "Boosts your movement WalkSpeed in the Hub and Neighborhood rounds! Upgrade up to Lv.5 (+6 WalkSpeed).",
		Currency = "CandyCanes",
		PriceCandyCanes = 250,
		RequiredLevel = 1,
		AccentColor = Color3.fromRGB(80, 225, 135),
		WalkSpeedBonus = 2,
		MaxLevel = 5,
		Levels = {
			{ Level = 1, UpgradeCost = 0, RequiredPlayerLevel = 1, Summary = "+2 WalkSpeed (18/s)", WalkSpeedBonus = 2 },
			{ Level = 2, UpgradeCost = 180, RequiredPlayerLevel = 2, Summary = "+3 WalkSpeed (19/s)", WalkSpeedBonus = 3 },
			{ Level = 3, UpgradeCost = 280, RequiredPlayerLevel = 5, Summary = "+4 WalkSpeed (20/s)", WalkSpeedBonus = 4 },
			{ Level = 4, UpgradeCost = 400, RequiredPlayerLevel = 10, Summary = "+5 WalkSpeed (21/s)", WalkSpeedBonus = 5 },
			{ Level = 5, UpgradeCost = 560, RequiredPlayerLevel = 14, Summary = "+6 WalkSpeed (22/s)", WalkSpeedBonus = 6 },
		},
	} :: Types.ShopItemDefinition,

	TruthGoggles = {
		Id = "TruthGoggles",
		Category = "Perk",
		DisplayName = "Naughty-or-Nice Truth Goggles",
		Icon = "🥽",
		Description = "Extends inspection range to see through Disguised NPCs on Normal & Hard! Upgrade up to Lv.5 (3.0x range).",
		Currency = "CandyCanes",
		PriceCandyCanes = 350,
		RequiredLevel = 3,
		AccentColor = Color3.fromRGB(185, 115, 255),
		DisguiseRevealMultiplier = 1.4,
		MaxLevel = 5,
		Levels = {
			{ Level = 1, UpgradeCost = 0, RequiredPlayerLevel = 3, Summary = "1.4x Disguise Reveal Range", DisguiseRevealMultiplier = 1.4 },
			{ Level = 2, UpgradeCost = 200, RequiredPlayerLevel = 4, Summary = "1.7x Disguise Reveal Range", DisguiseRevealMultiplier = 1.7 },
			{ Level = 3, UpgradeCost = 320, RequiredPlayerLevel = 7, Summary = "2.0x Disguise Reveal Range", DisguiseRevealMultiplier = 2.0 },
			{ Level = 4, UpgradeCost = 460, RequiredPlayerLevel = 10, Summary = "2.5x Disguise Reveal Range", DisguiseRevealMultiplier = 2.5 },
			{ Level = 5, UpgradeCost = 640, RequiredPlayerLevel = 14, Summary = "3.0x Disguise Reveal Range", DisguiseRevealMultiplier = 3.0 },
		},
	} :: Types.ShopItemDefinition,

	SoftSnowSlippers = {
		Id = "SoftSnowSlippers",
		Category = "Perk",
		DisplayName = "Soft Snow Slippers",
		Icon = "🧦",
		Description = "Muffles indoor footsteps, doors & chimney drops! Upgrade to Lv.4+ for silent footsteps & up to -85% entry noise.",
		Currency = "CandyCanes",
		PriceCandyCanes = 450,
		RequiredLevel = 5,
		AccentColor = Color3.fromRGB(145, 225, 255),
		IndoorFootstepSilent = false,
		DoorChimneyNoiseMultiplier = 0.75,
		MaxLevel = 5,
		Levels = {
			{ Level = 1, UpgradeCost = 0, RequiredPlayerLevel = 5, Summary = "-25% Door/Chimney, -40% Footsteps", DoorChimneyNoiseMultiplier = 0.75, IndoorFootstepNoiseMultiplier = 0.60, IndoorFootstepSilent = false },
			{ Level = 2, UpgradeCost = 220, RequiredPlayerLevel = 6, Summary = "-40% Door/Chimney, -60% Footsteps", DoorChimneyNoiseMultiplier = 0.60, IndoorFootstepNoiseMultiplier = 0.40, IndoorFootstepSilent = false },
			{ Level = 3, UpgradeCost = 350, RequiredPlayerLevel = 8, Summary = "-55% Door/Chimney, -80% Footsteps", DoorChimneyNoiseMultiplier = 0.45, IndoorFootstepNoiseMultiplier = 0.20, IndoorFootstepSilent = false },
			{ Level = 4, UpgradeCost = 500, RequiredPlayerLevel = 10, Summary = "-70% Door/Chimney, Silent Footsteps", DoorChimneyNoiseMultiplier = 0.30, IndoorFootstepNoiseMultiplier = 0, IndoorFootstepSilent = true },
			{ Level = 5, UpgradeCost = 700, RequiredPlayerLevel = 14, Summary = "-85% Door/Chimney, Silent Footsteps", DoorChimneyNoiseMultiplier = 0.15, IndoorFootstepNoiseMultiplier = 0, IndoorFootstepSilent = true },
		},
	} :: Types.ShopItemDefinition,

	PeppermintMagnet = {
		Id = "PeppermintMagnet",
		Category = "Perk",
		DisplayName = "Golden Peppermint Charm",
		Icon = "🍬",
		Description = "Grants bonus Candy Canes at the end of every round! Upgrade up to Lv.5 (+35% Candy Canes, stacks with VIP).",
		Currency = "CandyCanes",
		PriceCandyCanes = 550,
		RequiredLevel = 6,
		AccentColor = Color3.fromRGB(255, 115, 145),
		CandyCaneMultiplier = 1.10,
		MaxLevel = 5,
		Levels = {
			{ Level = 1, UpgradeCost = 0, RequiredPlayerLevel = 6, Summary = "+10% Round Candy Canes", CandyCaneMultiplier = 1.10 },
			{ Level = 2, UpgradeCost = 240, RequiredPlayerLevel = 7, Summary = "+15% Round Candy Canes", CandyCaneMultiplier = 1.15 },
			{ Level = 3, UpgradeCost = 380, RequiredPlayerLevel = 9, Summary = "+20% Round Candy Canes", CandyCaneMultiplier = 1.20 },
			{ Level = 4, UpgradeCost = 550, RequiredPlayerLevel = 10, Summary = "+25% Round Candy Canes", CandyCaneMultiplier = 1.25 },
			{ Level = 5, UpgradeCost = 780, RequiredPlayerLevel = 14, Summary = "+35% Round Candy Canes", CandyCaneMultiplier = 1.35 },
		},
	} :: Types.ShopItemDefinition,

	BiscuitWhisperer = {
		Id = "BiscuitWhisperer",
		Category = "Perk",
		DisplayName = "Biscuit Whisperer",
		Icon = "🦴",
		Description = "Shrinks Barking Guard Dog detection radius so you can slip past front yards! Upgrade up to Lv.5 (-65% radius).",
		Currency = "CandyCanes",
		PriceCandyCanes = 650,
		RequiredLevel = 8,
		AccentColor = Color3.fromRGB(235, 175, 95),
		GuardDogRadiusMultiplier = 0.80,
		MaxLevel = 5,
		Levels = {
			{ Level = 1, UpgradeCost = 0, RequiredPlayerLevel = 8, Summary = "-20% Guard Dog Radius", GuardDogRadiusMultiplier = 0.80 },
			{ Level = 2, UpgradeCost = 260, RequiredPlayerLevel = 9, Summary = "-30% Guard Dog Radius", GuardDogRadiusMultiplier = 0.70 },
			{ Level = 3, UpgradeCost = 420, RequiredPlayerLevel = 10, Summary = "-40% Guard Dog Radius", GuardDogRadiusMultiplier = 0.60 },
			{ Level = 4, UpgradeCost = 600, RequiredPlayerLevel = 11, Summary = "-50% Guard Dog Radius", GuardDogRadiusMultiplier = 0.50 },
			{ Level = 5, UpgradeCost = 850, RequiredPlayerLevel = 14, Summary = "-65% Guard Dog Radius", GuardDogRadiusMultiplier = 0.35 },
		},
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
		Description = "ROBUX EXCLUSIVE: Permanent +6 WalkSpeed (22 studs/s) PLUS active [F] Sleigh Blink Dash with frosty trail (6s cooldown)!",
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
		PriceCandyCanes = 150,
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
		PriceCandyCanes = 250,
		RequiredLevel = 2,
		AccentColor = Color3.fromRGB(215, 140, 85),
	} :: Types.ShopItemDefinition,

	SleighBellSparkler = {
		Id = "SleighBellSparkler",
		Category = "Toy",
		DisplayName = "Golden Sleigh Bell Sparkler",
		Icon = "✨",
		Description = "Wave a dazzling holiday wand that showers golden fireworks and festive sparkles around you!",
		Currency = "CandyCanes",
		PriceCandyCanes = 350,
		RequiredLevel = 4,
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

function ShopConfig.GetPerkLevelData(perkId: string, level: number): Types.PerkLevelDefinition?
	local perkDef = ShopConfig.Perks[perkId]
	if not perkDef or not perkDef.Levels or #perkDef.Levels == 0 then
		return nil
	end
	local clamped = math.clamp(math.floor(level), 1, #perkDef.Levels)
	return perkDef.Levels[clamped]
end

return ShopConfig
