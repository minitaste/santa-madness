--!strict
--[[
	SoundConfig.luau
	Pure data catalog of Studio-safe built-in Roblox engine sounds (rbxasset://sounds/...)
	with tuned pitch, volume, and DSP effect presets so every UI click, lockpick,
	chimney drop, hazard alert, and comedic gift/punishment plays reliably with zero
	external asset permission errors.
]]

export type SoundGroupKind = "UI" | "SFX" | "Ambience"

export type SoundCueDefinition = {
	SoundId: string,
	Volume: number,
	PlaybackSpeed: number,
	Group: SoundGroupKind,
	RollOffMaxDistance: number?,
	RollOffMinDistance: number?,
	EchoWetLevel: number?,
}

local SoundConfig = {}

SoundConfig.Cues = {
	-- Tactile UI Cues
	UIHover = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.08,
		PlaybackSpeed = 1.65,
		Group = "UI",
	} :: SoundCueDefinition,

	UIClick = {
		SoundId = "rbxasset://sounds/clickfast.wav",
		Volume = 0.32,
		PlaybackSpeed = 1.15,
		Group = "UI",
	} :: SoundCueDefinition,

	ModalOpen = {
		SoundId = "rbxasset://sounds/swoosh.wav",
		Volume = 0.24,
		PlaybackSpeed = 1.35,
		Group = "UI",
	} :: SoundCueDefinition,

	ModalClose = {
		SoundId = "rbxasset://sounds/swoosh.wav",
		Volume = 0.18,
		PlaybackSpeed = 0.92,
		Group = "UI",
	} :: SoundCueDefinition,

	PurchaseSuccess = {
		SoundId = "rbxasset://sounds/victory.wav",
		Volume = 0.36,
		PlaybackSpeed = 1.25,
		Group = "UI",
	} :: SoundCueDefinition,

	ToastWarn = {
		SoundId = "rbxasset://sounds/uuhhh.mp3",
		Volume = 0.28,
		PlaybackSpeed = 1.25,
		Group = "UI",
	} :: SoundCueDefinition,

	-- Lockpick & House Entry Cues
	LockpickPinSet = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.36,
		PlaybackSpeed = 1.25,
		Group = "SFX",
	} :: SoundCueDefinition,

	LockpickUnlock = {
		SoundId = "rbxasset://sounds/switch.wav",
		Volume = 0.45,
		PlaybackSpeed = 1.18,
		Group = "SFX",
	} :: SoundCueDefinition,

	LockpickMiss = {
		SoundId = "rbxasset://sounds/metal.ogg",
		Volume = 0.52,
		PlaybackSpeed = 0.88,
		Group = "SFX",
	} :: SoundCueDefinition,

	DoorCreak = {
		SoundId = "rbxasset://sounds/wood.ogg",
		Volume = 0.38,
		PlaybackSpeed = 0.85,
		Group = "SFX",
		RollOffMaxDistance = 45,
		RollOffMinDistance = 8,
	} :: SoundCueDefinition,

	ChimneyWhoosh = {
		SoundId = "rbxasset://sounds/swoosh.wav",
		Volume = 0.48,
		PlaybackSpeed = 0.78,
		Group = "SFX",
	} :: SoundCueDefinition,

	CookieCrunch = {
		SoundId = "rbxasset://sounds/snap.mp3",
		Volume = 0.42,
		PlaybackSpeed = 1.32,
		Group = "SFX",
	} :: SoundCueDefinition,

	SnowmanHide = {
		SoundId = "rbxasset://sounds/fabric.ogg",
		Volume = 0.45,
		PlaybackSpeed = 1.15,
		Group = "SFX",
	} :: SoundCueDefinition,

	-- Gifts & Punishments
	GiftDeliver = {
		SoundId = "rbxasset://sounds/electronicpingshort.wav",
		Volume = 0.42,
		PlaybackSpeed = 1.08,
		Group = "SFX",
		EchoWetLevel = 0.25,
	} :: SoundCueDefinition,

	JazzNote = {
		SoundId = "rbxasset://sounds/bass.mp3",
		Volume = 0.48,
		PlaybackSpeed = 1.45,
		Group = "SFX",
	} :: SoundCueDefinition,

	CoalBlast = {
		SoundId = "rbxasset://sounds/Rocket shot.wav",
		Volume = 0.55,
		PlaybackSpeed = 1.05,
		Group = "SFX",
	} :: SoundCueDefinition,

	CandyPunchKO = {
		SoundId = "rbxasset://sounds/collide.wav",
		Volume = 0.58,
		PlaybackSpeed = 1.12,
		Group = "SFX",
	} :: SoundCueDefinition,

	CakeSplat = {
		SoundId = "rbxasset://sounds/splat.wav",
		Volume = 0.56,
		PlaybackSpeed = 1.05,
		Group = "SFX",
	} :: SoundCueDefinition,

	MummySpin = {
		SoundId = "rbxasset://sounds/swoosh.wav",
		Volume = 0.36,
		PlaybackSpeed = 1.55,
		Group = "SFX",
	} :: SoundCueDefinition,

	FruitcakeBoom = {
		SoundId = "rbxasset://sounds/collide.wav",
		Volume = 0.72,
		PlaybackSpeed = 0.62,
		Group = "SFX",
		EchoWetLevel = 0.35,
	} :: SoundCueDefinition,

	-- Stealth, Hazards & Round Transitions
	StrikeAlarm = {
		SoundId = "rbxasset://sounds/ceramic.ogg",
		Volume = 0.65,
		PlaybackSpeed = 0.72,
		Group = "SFX",
		EchoWetLevel = 0.3,
	} :: SoundCueDefinition,

	HazardAlert = {
		SoundId = "rbxasset://sounds/action_jump.mp3",
		Volume = 0.48,
		PlaybackSpeed = 0.85,
		Group = "SFX",
	} :: SoundCueDefinition,

	KrampusFever = {
		SoundId = "rbxasset://sounds/HalloweenGhost.mp3",
		Volume = 0.52,
		PlaybackSpeed = 1.15,
		Group = "SFX",
	} :: SoundCueDefinition,

	RoundVictory = {
		SoundId = "rbxasset://sounds/victory.wav",
		Volume = 0.58,
		PlaybackSpeed = 1.0,
		Group = "SFX",
	} :: SoundCueDefinition,

	RoundFailed = {
		SoundId = "rbxasset://sounds/uuhhh.mp3",
		Volume = 0.55,
		PlaybackSpeed = 0.78,
		Group = "SFX",
	} :: SoundCueDefinition,

	SleighWhoosh = {
		SoundId = "rbxasset://sounds/swoosh.wav",
		Volume = 0.44,
		PlaybackSpeed = 0.68,
		Group = "SFX",
	} :: SoundCueDefinition,
}

export type SoundCueName =
	"UIHover"
	| "UIClick"
	| "ModalOpen"
	| "ModalClose"
	| "PurchaseSuccess"
	| "ToastWarn"
	| "LockpickPinSet"
	| "LockpickUnlock"
	| "LockpickMiss"
	| "DoorCreak"
	| "ChimneyWhoosh"
	| "CookieCrunch"
	| "SnowmanHide"
	| "GiftDeliver"
	| "JazzNote"
	| "CoalBlast"
	| "CandyPunchKO"
	| "CakeSplat"
	| "MummySpin"
	| "FruitcakeBoom"
	| "StrikeAlarm"
	| "HazardAlert"
	| "KrampusFever"
	| "RoundVictory"
	| "RoundFailed"
	| "SleighWhoosh"

function SoundConfig.GetCue(cueName: SoundCueName): SoundCueDefinition?
	return (SoundConfig.Cues :: { [string]: SoundCueDefinition })[cueName]
end

return SoundConfig
