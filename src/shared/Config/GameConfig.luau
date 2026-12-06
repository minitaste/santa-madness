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

-- Multi-Place Reserved Server Configuration (automatically falls back to Combined single-server in Studio or when IDs are 0)
GameConfig.Places = {
	UseSeparateMatchServers = true,
	LobbyPlaceId = 0, -- Set to your published Lobby PlaceId
	MatchPlaceId = 0, -- Set to your published Match Sub-PlaceId
	MatchArrivalTimeoutSeconds = 12,
	TeleportRetryAttempts = 3,
}

GameConfig.Levels = {
	SuburbanSnowdrift = {
		Id = "SuburbanSnowdrift",
		DisplayName = "Lv.1: Suburban Snowdrift",
		ShortName = "Snowdrift",
		Description = "Classic snowy avenue with festive porches, chimneys, and yard snowmen.",
		BaseHouseCount = 4,
		NPCsPerHouse = 2,
		RewardMultiplier = 1.0,
		LayoutStyle = "Avenue",
		ThemeColor = Color3.fromRGB(95, 185, 255),
	} :: Types.LevelDefinition,

	FrostpineCulDeSac = {
		Id = "FrostpineCulDeSac",
		DisplayName = "Lv.2: Frostpine Ice Plaza",
		ShortName = "Ice Plaza",
		Description = "Slippery frozen skating boulevard with high-speed ice slides & central gazebo (+15% 🍬)!",
		BaseHouseCount = 4,
		NPCsPerHouse = 2,
		RewardMultiplier = 1.15,
		LayoutStyle = "CulDeSacIce",
		ThemeColor = Color3.fromRGB(85, 235, 225),
	} :: Types.LevelDefinition,

	KrampusHeights = {
		Id = "KrampusHeights",
		DisplayName = "Lv.3: Krampus Sky-Bridges",
		ShortName = "Sky-Bridges",
		Description = "Volcanic-slate estate avenue with rooftop candy-cane skybridges above patrols (+30% 🍬)!",
		BaseHouseCount = 4,
		NPCsPerHouse = 2,
		RewardMultiplier = 1.30,
		LayoutStyle = "TerraceSkybridge",
		ThemeColor = Color3.fromRGB(255, 110, 95),
	} :: Types.LevelDefinition,
}

GameConfig.LevelOrder = { "SuburbanSnowdrift", "FrostpineCulDeSac", "KrampusHeights" }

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
		RewardMultiplier = 1.2,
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
		RewardMultiplier = 1.4,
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

-- Combo Streak & Krampus Fever Tuning
GameConfig.Combo = {
	ScoreBonusPerStreak = 0.10,
	MaxStreakBonus = 0.50,
}

GameConfig.KrampusFever = {
	RequiredChaosPoints = 280,
	RequiredWrongActions = 3,
	MaxStrikesWithFever = 4,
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

	-- Conversion to Rewards (tuned for >=20 games to unlock all base content, >=40 games to max all perks)
	ScorePerCandyCane = 55,
	ScorePerXP = 40,
	BaseCompletionCandyCanes = 35,
	BaseCompletionXP = 40,
}

-- Milestone Titles
GameConfig.TitleMilestones = {
	{ Title = "Rookie Elf", RequiredXP = 0 },
	{ Title = "Chimney Specialist", RequiredXP = 600 },
	{ Title = "Naughty List Enforcer", RequiredXP = 2100 },
	{ Title = "Chief Elf Officer", RequiredXP = 4500 },
	{ Title = "Supreme Santa Commander", RequiredXP = 9100 },
}

GameConfig.ChaosTitles = {
	{ Title = "Krampus Apprentice", RequiredChaos = 600 },
	{ Title = "Fruitcake Demolitionist", RequiredChaos = 2000 },
	{ Title = "Lord of Holiday Anarchy", RequiredChaos = 4500 },
}

-- Triangular XP Curve: Lv1=0, Lv2=100, Lv3=300, Lv4=600, Lv5=1000, Lv10=4500, Lv14=9100
function GameConfig.GetXPForLevel(level: number): number
	local clamped = math.max(1, math.floor(level))
	return 50 * (clamped - 1) * clamped
end

function GameConfig.GetLevelForXP(xp: number): number
	local safeXP = math.max(0, xp)
	local level = math.max(1, math.floor((1 + math.sqrt(1 + (4 * safeXP) / 50)) / 2))
	while safeXP >= GameConfig.GetXPForLevel(level + 1) do
		level += 1
	end
	while level > 1 and safeXP < GameConfig.GetXPForLevel(level) do
		level -= 1
	end
	return level
end

function GameConfig.GetLevelProgress(xp: number): (number, number, number)
	local level = GameConfig.GetLevelForXP(xp)
	local currentFloor = GameConfig.GetXPForLevel(level)
	local nextFloor = GameConfig.GetXPForLevel(level + 1)
	local span = math.max(1, nextFloor - currentFloor)
	local intoLevel = math.clamp(xp - currentFloor, 0, span)
	return intoLevel / span, intoLevel, span
end

return GameConfig
