--!strict
--[[
	GameConfig.luau
	Central configuration for Levels, Difficulty Modifiers, Scoring, Grades, and Progression Unlocks.
]]

local Types = require(script.Parent.Parent.Types)

local GameConfig = {}

GameConfig.MaxPartySize = 4
GameConfig.PartyCountdownSeconds = 5
GameConfig.PartialReadyCountdownSeconds = 12
GameConfig.PostRoundReturnDelaySeconds = 10
GameConfig.InteractionRangeStuds = 22
GameConfig.DisguiseRevealDistanceStuds = 14
GameConfig.NPCSightRangeStuds = 28
GameConfig.NPCSightGraceSeconds = 1.5
GameConfig.ActionLockTimeoutSeconds = 10

GameConfig.Levels = {
	SuburbanSnowdrift = {
		Id = "SuburbanSnowdrift",
		DisplayName = "Level 1: Suburban Snowdrift",
		Description = "A festive cul-de-sac packed with chaos, chimneys, and questionable holiday cheer.",
		BaseHouseCount = 4,
		NPCsPerHouse = 2,
		ThemeColor = Color3.fromRGB(95, 185, 255),
	} :: Types.LevelDefinition,
}

GameConfig.LevelOrder = { "SuburbanSnowdrift" }

GameConfig.Difficulties = {
	Easy = {
		Id = "Easy",
		DisplayName = "Easy (Silent Night)",
		HouseCountBonus = 0, -- 4 unique houses (10 NPCs)
		TimeLimitSeconds = 300,
		RewardMultiplier = 1.0,
		DisguiseChance = 0.0,
		EnableRoamingParents = false,
		EnableGuardDogs = false,
		Description = "4 unique multi-room houses (10 NPCs, 2–3 per house), 5:00 timer, clear reputations, and sound-asleep hazards.",
	} :: Types.DifficultyDefinition,

	Normal = {
		Id = "Normal",
		DisplayName = "Normal (Jingle Jam)",
		HouseCountBonus = 2, -- 6 unique houses (16 NPCs)
		TimeLimitSeconds = 270,
		RewardMultiplier = 1.35,
		DisguiseChance = 0.2,
		EnableRoamingParents = true,
		EnableGuardDogs = false,
		Description = "6 unique multi-room houses (16 NPCs, 2–3 per house), 4:30 timer, 20% disguised reputations, and awake roaming parents.",
	} :: Types.DifficultyDefinition,

	Hard = {
		Id = "Hard",
		DisplayName = "Hard (Blizzard Blitz)",
		HouseCountBonus = 4, -- 8 unique houses (21 NPCs)
		TimeLimitSeconds = 220,
		RewardMultiplier = 1.85,
		DisguiseChance = 0.4,
		EnableRoamingParents = true,
		EnableGuardDogs = true,
		Description = "8 unique multi-room houses (21 NPCs, 2–3 per house), 3:40 timer, 40% disguised reputations, roaming parents & barking guard dogs!",
	} :: Types.DifficultyDefinition,
}

GameConfig.DifficultyOrder = { "Easy", "Normal", "Hard" } :: { Types.Difficulty }

-- Scoring & Multipliers
GameConfig.Scoring = {
	CorrectNiceGiftScore = 150,
	CorrectNaughtyPunishScore = 150,
	CorrectNaughtyPunishChaos = 20,

	WrongPunishNiceKidScore = -50,
	WrongPunishNiceKidChaos = 110,

	WrongGiftNaughtyNPCScore = -25,
	WrongGiftNaughtyNPCChaos = 85,

	HouseClearedBonusScore = 100,
	SpeedBonusPerSecondRemaining = 3,

	-- Conversion to Rewards
	ScorePerCandyCane = 12,
	ScorePerXP = 4,
	BaseCompletionCandyCanes = 50,
	BaseCompletionXP = 120,
}

-- Milestone Titles & Skins
GameConfig.TitleMilestones = {
	{ Title = "Rookie Elf", RequiredXP = 0 },
	{ Title = "Chimney Specialist", RequiredXP = 300 },
	{ Title = "Naughty List Enforcer", RequiredXP = 800 },
	{ Title = "Chief Elf Officer", RequiredXP = 1600 },
	{ Title = "Supreme Santa Commander", RequiredXP = 3000 },
}

GameConfig.ChaosTitles = {
	{ Title = "Krampus Apprentice", RequiredChaos = 300 },
	{ Title = "Fruitcake Demolitionist", RequiredChaos = 900 },
	{ Title = "Lord of Holiday Anarchy", RequiredChaos = 2000 },
}

GameConfig.SkinMilestones = {
	{ Skin = "Classic Red Coat", RequiredLevel = 1 },
	{ Skin = "Tactical Stealth Elf", RequiredLevel = 2 },
	{ Skin = "Gingerbread Commando", RequiredLevel = 4 },
	{ Skin = "Golden Sleigh Captain", RequiredLevel = 6 },
	{ Skin = "Frostbite Krampus Armor", RequiredLevel = 8 },
}

function GameConfig.GetLevelForXP(xp: number): number
	return math.max(1, math.floor(math.sqrt(math.max(0, xp) / 100)) + 1)
end

return GameConfig
