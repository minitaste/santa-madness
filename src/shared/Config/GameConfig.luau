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
GameConfig.NPCSightRangeStuds = 48
GameConfig.NPCSightGraceSeconds = 1.5
GameConfig.ActionLockTimeoutSeconds = 15

GameConfig.Cutscenes = {
	IntroDurationSeconds = 6.5,
	OutroDurationSeconds = 6.0,
	OrderVictoryAccuracyThreshold = 0.65,
	EnableInTutorial = false,
}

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
		EnableRoamingParents = true,
		EnableGuardDogs = true,
		NoiseDecayPerSecond = 14,
		GuardDogHouseRatio = 0.5,
		GuardDogDetectionRadius = 7.0,
		RoamingParentCount = 1,
		Description = "4 unique multi-room houses (10 NPCs), 5:00 timer, clear reputations, fast noise cooldown, drowsy guard dogs & 1 street parent.",
	} :: Types.DifficultyDefinition,

	Normal = {
		Id = "Normal",
		DisplayName = "Normal (Jingle Jam)",
		HouseCountBonus = 2, -- 6 unique houses (16 NPCs)
		TimeLimitSeconds = 270,
		RewardMultiplier = 1.35,
		DisguiseChance = 0.2,
		EnableRoamingParents = true,
		EnableGuardDogs = true,
		NoiseDecayPerSecond = 11,
		GuardDogHouseRatio = 0.75,
		GuardDogDetectionRadius = 8.5,
		RoamingParentCount = 2,
		Description = "6 unique multi-room houses (16 NPCs), 4:30 timer, 20% disguised reputations, patrolling guard dogs & 2 roaming parents.",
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
		NoiseDecayPerSecond = 8,
		GuardDogHouseRatio = 1.0,
		GuardDogDetectionRadius = 10.0,
		RoamingParentCount = 3,
		Description = "8 unique multi-room houses (21 NPCs), 3:40 timer, 40% disguised reputations, alert guard dogs at every house & 3 roaming parents!",
	} :: Types.DifficultyDefinition,
}

GameConfig.DifficultyOrder = { "Easy", "Normal", "Hard" } :: { Types.Difficulty }

-- Movement & Sprint Tuning (Base walk is 30% slower than 16 = 11.2; Sprint is 30% faster than 16 = 20.8)
GameConfig.Movement = {
	BaseWalkSpeed = 11.2,
	SprintSpeedBonus = 9.6, -- 11.2 + 9.6 = 20.8
	MaxWalkSpeed = 28,
}

-- Noise & 3-Strike Stealth Constraints
GameConfig.Noise = {
	MaxNoiseLevel = 100,
	MaxNoiseStrikes = 3,
	StrikeGraceSeconds = 3.0,
	DoorToggleNoise = 8,
	DoorLockpickMissNoise = 18,
	ChimneyDropNoise = 16,
	ChimneyEscapeNoise = 10,
	IndoorRunningNoisePerSecond = 6,
	IndoorRunningSpeedThreshold = 18,
	WrongActionPenaltyNoise = 15,
	DogBarkNoise = 55,
	ParentSpottedNoise = 75,
	FailedRewardMultiplier = 0.25,
}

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
