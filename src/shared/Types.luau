--!strict
--[[
	Types.luau
	Core Luau data models and strict type definitions for "SANTA MADNESS".
]]

export type NPCType = "Kid" | "Adult"
export type ReputationType = "Good" | "Bad"
export type Difficulty = "Easy" | "Normal" | "Hard"
export type MatchStatus = "Waiting" | "Countdown" | "IntroCutscene" | "Active" | "Completed" | "Failed"
export type ActionCategory = "Gift" | "Punishment"
export type Grade = "S" | "A" | "B" | "C" | "D" | "F" | "CHAOS"
export type ReactionAnimationType = "Cheer" | "Cry" | "EvilLaugh" | "CartoonShock"
export type NPCFaceState = "Idle" | "Happy" | "Shocked" | "EvilGrin" | "Crying" | "Nervous" | "Excited"
export type InteractionPromptType = "PressButton" | "TimingBar" | "HoldCharge" | "MashFill" | "RhythmSequence"
export type MinigameQuality = "Normal" | "Great" | "Perfect"
export type CutsceneType = "Intro" | "Outro"
export type CutsceneOutcome = "OrderVictory" | "ChaosEnding" | "BustedFailed"
export type ServerRole = "Combined" | "Lobby" | "Match"

export type CutscenePayload = {
	MatchId: string,
	CutsceneType: CutsceneType,
	Outcome: CutsceneOutcome?,
	DurationSeconds: number,
	BaseOrigin: Vector3,
	SpawnCFrame: CFrame,
	MinZ: number,
	MaxZ: number,
	LevelName: string,
	Difficulty: Difficulty,
	CorrectCount: number?,
	WrongCount: number?,
	TotalNPCs: number?,
	Grade: Grade?,
	FailureReason: string?,
}

export type GiftId = "ClassicToyBox" | "NoisySaxophone" | "CoalInDisguise" | "OversizedTeddy"
export type PunishmentId = "CoalLauncher" | "GiftMummyWrap" | "CandyPunch" | "CakeFaceThrow" | "ExplosiveFruitcake"
export type ActionItemId = GiftId | PunishmentId

export type DoorMinigamePayload = {
	DoorId: string,
	DoorName: string,
	PinCount: number,
	BaseSpeed: number,
	SweetSpotWidth: number,
}

export type HouseArchetypeId =
	"CozyRanch"
	| "GingerbreadCottage"
	| "WorkshopGarage"
	| "SnowyColonial"
	| "AFrameCabin"
	| "VictorianManor"
	| "SplitLevelCellar"
	| "SuburbanFrostVilla"

export type HouseCategory = "SingleStory" | "TwoStory" | "Basement"
export type HouseFloorTag = "Basement" | "Ground" | "Upper"

export type NPCSpawnSlot = {
	CFrame: CFrame,
	RoomName: string,
	Floor: HouseFloorTag,
}

export type HouseArchetypeDefinition = {
	Id: HouseArchetypeId,
	DisplayName: string,
	Category: HouseCategory,
	FootprintWidth: number,
	FootprintDepth: number,
	HasSecondFloor: boolean,
	HasBasement: boolean,
	NPCCount: number,
	ExteriorColor: Color3,
	AccentColor: Color3,
}

export type BuiltHouse = {
	HouseId: string,
	ArchetypeId: HouseArchetypeId,
	ArchetypeName: string,
	HasBasement: boolean,
	Model: Model,
	SpawnCFrames: { CFrame },
	SpawnSlots: { NPCSpawnSlot },
	BeaconPart: BasePart,
	StatusLabel: TextLabel,
	FrontDoorCFrame: CFrame,
	DoorModels: { Model },
	ChimneyEntryPart: BasePart?,
	FireplaceLandingCFrame: CFrame?,
	FireplaceEscapePart: BasePart?,
	ChimneyExitCFrame: CFrame?,
	RoofLadderPart: BasePart?,
	HouseCFrame: CFrame?,
	CookiePlatePart: BasePart?,
}

export type NPCData = {
	ID: string,
	Name: string,
	Type: NPCType,
	Reputation: ReputationType,
	ReputationScore: number, -- Range: -100 (Ultra Naughty) to +100 (Angelic Nice)
	Personality: string,
	CrimeOrDeed: string,
	HouseId: string,
	IsResolved: boolean,
	Disguised: boolean?, -- When true on Hard/Normal difficulty, reputation is masked until close proximity
	RoomName: string?,
	Floor: HouseFloorTag?,
}

export type MatchConfig = {
	LevelId: string,
	Difficulty: Difficulty,
	MaxPlayers: number,
	HouseCount: number,
	TimeLimitSeconds: number,
	Seed: number,
	IsTutorial: boolean?,
	ForcedArchetypes: { HouseArchetypeId }?,
}

export type BonusObjectiveId = "ChimneySpecialist" | "ZeroStrikes" | "SpeedySleigh" | "LoudParty"

export type BonusObjectiveState = {
	Id: BonusObjectiveId,
	Icon: string,
	ShortText: string,
	Progress: number,
	Target: number,
	RewardCandyCanes: number,
	Completed: boolean,
}

export type PlayerMatchContribution = {
	UserId: number,
	DisplayName: string,
	ResolvedCount: number,
	CorrectCount: number,
	ChaosGenerated: number,
	AwardBadge: string,
}

export type MatchState = {
	MatchId: string,
	CurrentHouse: number, -- Number of houses completely cleared
	TotalHouses: number,
	ResolvedNPCs: number,
	TotalNPCs: number,
	NiceDeedsHonored: number,
	NaughtyPunishmentsDealt: number,
	WrongActionsCount: number,
	Score: number,
	ChaosPoints: number,
	ElapsedTime: number,
	NoiseLevel: number, -- 0 to 100
	MaxNoiseLevel: number, -- 100
	NoiseStrikes: number, -- 0 to 3 (or 4 in Krampus Fever)
	MaxNoiseStrikes: number, -- 3 (or 4 in Krampus Fever)
	ComboStreak: number?,
	MaxComboStreak: number?,
	KrampusFever: boolean?,
	BonusObjective: BonusObjectiveState?,
	FailureReason: string?,
	Status: MatchStatus,
}

export type NoiseAlertPayload = {
	NoiseLevel: number,
	MaxNoiseLevel: number,
	NoiseDelta: number,
	NoiseStrikes: number,
	MaxNoiseStrikes: number,
	StrikeTriggered: boolean,
	Reason: string,
	ActorName: string?,
}

export type RewardResult = {
	Coins: number, -- Candy Canes
	XP: number,
	Grade: Grade,
	ChaosMultiplier: number,
	OrderMultiplier: number,
	UnlockedTitles: { string },
	UnlockedSkins: { string },
	BonusObjectiveCoins: number?,
	SquadMVP: { PlayerMatchContribution }?,
}

export type ActionEvaluation = {
	MatchedReputation: boolean,
	ScoreDelta: number,
	ChaosDelta: number,
	ReactionDialogue: string,
	ReactionAnimationType: ReactionAnimationType,
	ActionCategory: ActionCategory,
	ItemId: ActionItemId,
}

export type MatchTeleportData = {
	MatchConfig: MatchConfig,
	ExpectedUserIds: { number },
	LobbyPlaceId: number,
}

export type ActionStartPayload = {
	MatchId: string,
	NPCId: string,
	HouseId: string,
	ActorUserId: number,
	ActorName: string,
	ActionCategory: ActionCategory,
	ItemId: ActionItemId,
}

export type ReactionPayload = {
	MatchId: string,
	NPCId: string,
	HouseId: string,
	ActorName: string,
	NPCData: NPCData,
	Evaluation: ActionEvaluation,
}

export type PartyState = {
	StationId: string,
	LeaderUserId: number?,
	Members: { number },
	ReadyMembers: { [number]: boolean },
	LevelId: string,
	Difficulty: Difficulty,
	FriendsOnly: boolean,
	CountdownRemaining: number?,
	IsLaunching: boolean,
}

export type PlayerProfile = {
	CandyCanes: number,
	XP: number,
	Level: number,
	RoundsPlayed: number,
	TotalChaosPoints: number,
	UnlockedTitles: { string },
	UnlockedSkins: { string },
	EquippedTitle: string,
	EquippedSkin: string,
	OwnedPerks: { string },
	PerkLevels: { [string]: number },
	EquippedPerk: string,
	EquippedPerks: { string },
	OwnedToys: { string },
	EquippedToy: string,
	Consumables: { [string]: number },
	OwnedGamePasses: { [string]: boolean },
	ProcessedReceipts: { string },
	HasCompletedTutorial: boolean,
}

export type TutorialStepId =
	"ClimbLadder"
	| "DropChimney"
	| "LearnNoise"
	| "JudgeNiceNPC"
	| "OpenInteriorDoor"
	| "JudgeNaughtyNPC"
	| "Completed"

export type TutorialStatePayload = {
	IsActive: boolean,
	StepIndex: number,
	TotalSteps: number,
	StepId: TutorialStepId?,
	Title: string,
	Description: string,
	Hint: string?,
	TargetPosition: Vector3?,
	TargetInstance: Instance?,
	HighlightNoiseHUD: boolean,
	ShowAcknowledgeButton: boolean,
}

export type CurrencyType = "CandyCanes" | "Robux"

export type GamePassKey =
	"SilentNightCloak"
	| "SantaXRaySpecs"
	| "HyperSleighDash"
	| "DualPerkHarness"
	| "VIPNorthPolePass"
	| "AuroraCrystalSkin"
	| "CandyCaneMonarchSkin"
	| "CyberSantaSkin"
	| "ShadowPhantomSkin"
	| "InfernoChimneySkin"

export type OutfitStyleId =
	"ClassicRedCoat"
	| "TacticalStealthElf"
	| "GingerbreadCommando"
	| "GoldenSleighCaptain"
	| "FrostbiteKrampus"
	| "AuroraCrystal"
	| "CandyCaneMonarch"
	| "CyberSanta2099"
	| "ShadowGrinchPhantom"
	| "InfernoChimneyDemon"
	| "CelestialStarlight"

export type DevProductKey =
	"CandyPack_Small"
	| "CandyPack_Medium"
	| "CandyPack_Large"
	| "CandyPack_Mega"
	| "BusPassPack_5"
	| "DogBiscuitPack_5"
	| "SquadNoiseReset"
	| "SquadTimeFreeze"

export type GamePassDefinition = {
	Key: GamePassKey,
	AssetId: number,
	DisplayName: string,
	Icon: string,
	Description: string,
	PriceRobux: number,
	AccentColor: Color3,
	BadgeText: string?,
	GrantsPerkId: string?,
	GrantsSkinId: string?,
}

export type DevProductRewardType = "CandyCanes" | "Consumable" | "SquadNoiseReset" | "SquadTimeFreeze"

export type DevProductDefinition = {
	Key: DevProductKey,
	AssetId: number,
	DisplayName: string,
	Icon: string,
	Description: string,
	PriceRobux: number,
	AccentColor: Color3,
	BadgeText: string?,
	RewardType: DevProductRewardType,
	RewardItemId: string?,
	RewardAmount: number,
	InMatchOnly: boolean?,
}

export type ShopCategory = "Skin" | "Perk" | "Toy" | "Consumable" | "RobuxStore"

export type PerkLevelDefinition = {
	Level: number,
	UpgradeCost: number,
	RequiredPlayerLevel: number,
	Summary: string,
	WalkSpeedBonus: number?,
	DisguiseRevealMultiplier: number?,
	CandyCaneMultiplier: number?,
	DoorChimneyNoiseMultiplier: number?,
	IndoorFootstepNoiseMultiplier: number?,
	IndoorFootstepSilent: boolean?,
	GuardDogRadiusMultiplier: number?,
}

export type ShopItemDefinition = {
	Id: string,
	Category: ShopCategory,
	DisplayName: string,
	Icon: string,
	Description: string,
	Currency: CurrencyType?,
	PriceCandyCanes: number,
	PriceRobux: number?,
	GamePassKey: GamePassKey?,
	DevProductKey: DevProductKey?,
	PackQuantity: number?,
	RequiredLevel: number,
	AccentColor: Color3,
	IsConsumable: boolean?,
	MaxLevel: number?,
	Levels: { PerkLevelDefinition }?,
	-- Skin 3D visual properties
	OutfitStyle: OutfitStyleId?,
	TorsoColor: Color3?,
	SecondaryColor: Color3?,
	TrimColor: Color3?,
	HatColor: Color3?,
	BootColor: Color3?,
	HasAura: boolean?,
	AuraColor: Color3?,
	IsPrismaticAura: boolean?,
	HasTrail: boolean?,
	TrailColor: Color3?,
	LightColor: Color3?,
	-- Perk modifiers
	WalkSpeedBonus: number?,
	DisguiseRevealMultiplier: number?,
	CandyCaneMultiplier: number?,
	NoiseReductionMultiplier: number?,
	IndoorFootstepSilent: boolean?,
	DoorChimneyNoiseMultiplier: number?,
	GuardDogRadiusMultiplier: number?,
	IgnoreParentFlashlight: boolean?,
	XRayDisguiseReveal: boolean?,
	MinigameSweetSpotBonus: number?,
	GrantsActiveDash: boolean?,
}

export type PracticeDummySlot = {
	SlotId: string,
	Name: string,
	Type: NPCType,
	Reputation: ReputationType,
	ReputationScore: number,
	Personality: string,
	CrimeOrDeed: string,
	CFrame: CFrame,
	Parent: Instance,
}

export type LevelLayoutStyle = "Avenue" | "CulDeSacIce" | "TerraceSkybridge"

export type LevelDefinition = {
	Id: string,
	DisplayName: string,
	ShortName: string?,
	Description: string,
	BaseHouseCount: number,
	NPCsPerHouse: number,
	RewardMultiplier: number?,
	LayoutStyle: LevelLayoutStyle?,
	ThemeColor: Color3,
}

export type DifficultyDefinition = {
	Id: Difficulty,
	DisplayName: string,
	HouseCountBonus: number,
	TimeLimitSeconds: number,
	RewardMultiplier: number,
	DisguiseChance: number,
	EnableRoamingParents: boolean,
	EnableGuardDogs: boolean,
	NoiseDecayPerSecond: number,
	GuardDogHouseRatio: number,
	GuardDogDetectionRadius: number,
	RoamingParentCount: number,
	Description: string,
}

export type ActionItemDefinition = {
	Id: ActionItemId,
	Category: ActionCategory,
	DisplayName: string,
	Icon: string,
	Description: string,
	BaseScoreBonus: number,
	BaseChaosBonus: number,
	NoiseDelta: number,
	AccentColor: Color3,
	PromptType: InteractionPromptType,
	PromptButtonText: string,
	PromptSubText: string,
	RequiredTaps: number?,
	MinigameSpeed: number?,
	SweetSpotWidth: number?,
	HoldTargetMin: number?,
	HoldTargetMax: number?,
	MashDecayPerSecond: number?,
	AnimationDuration: number,
	CustomThankfulDialogue: string?,
}

export type EmoteId =
	"Wave"
	| "SantaDance"
	| "Laugh"
	| "SixSeven"
	| "Clap"
	| "Flex"
	| "Salute"
	| "SnowSpin"

export type EmoteBodyMask = "FullBody" | "UpperBody"

export type EmoteParticleStyle = "Sparkle" | "Snow" | "Tears" | "Burst" | "Notes"

export type EmoteRigAnimationIds = {
	R15: string?,
	R6: string?,
}

export type EmoteDefinition = {
	Id: EmoteId,
	DisplayName: string,
	Icon: string,
	BubbleText: string,
	AccentColor: Color3,
	ParticleColor: Color3,
	DurationSeconds: number, -- 0 means looping until cancelled or moved
	IsLooping: boolean,
	CancelOnMove: boolean,
	BodyMask: EmoteBodyMask,
	BlendInSeconds: number,
	BlendOutSeconds: number,
	AnimationSpeed: number?,
	ParticleStyle: EmoteParticleStyle,
	AnimationId: string?, -- Legacy optional single AnimationId override
	AnimationIds: EmoteRigAnimationIds?, -- Rig-aware R15/R6 Roblox AnimationId overrides
	FallbackAnimationIds: EmoteRigAnimationIds?, -- Guaranteed built-in fallback AnimationIds if primary fails to load
}

export type EmoteStatePayload = {
	UserId: number,
	EmoteId: EmoteId?, -- nil means stopped
	Sequence: number,
}

return nil
