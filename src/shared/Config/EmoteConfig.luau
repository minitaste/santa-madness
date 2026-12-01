--!strict
--[[
	EmoteConfig.luau
	Pure data definitions for all free player emotions/emotes in "SANTA MADNESS".
	Every emote is 100% free for all players and works out-of-the-box via procedural
	R15/R6 Motor6D animations, overhead emotion bubbles, and festive particles.
]]

local Types = require(script.Parent.Parent:WaitForChild("Types"))

local EmoteConfig = {}

EmoteConfig.CooldownSeconds = 0.35

EmoteConfig.Emotes = {
	Wave = {
		Id = "Wave",
		DisplayName = "Wave",
		Icon = "👋",
		BubbleText = "Ho Ho Hi!",
		AccentColor = Color3.fromRGB(72, 224, 126),
		ParticleColor = Color3.fromRGB(150, 255, 190),
		DurationSeconds = 2.4,
		IsLooping = false,
		CancelOnMove = false,
		BodyMask = "UpperBody",
		BlendInSeconds = 0.20,
		BlendOutSeconds = 0.22,
		AnimationSpeed = 1.0,
		ParticleStyle = "Sparkle",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://507770239",
			R6 = "rbxassetid://128777973",
		},
	},
	SantaDance = {
		Id = "SantaDance",
		DisplayName = "Santa Dance",
		Icon = "💃",
		BubbleText = "Jingle Groove!",
		AccentColor = Color3.fromRGB(255, 196, 56),
		ParticleColor = Color3.fromRGB(255, 224, 110),
		DurationSeconds = 0,
		IsLooping = true,
		CancelOnMove = true,
		BodyMask = "FullBody",
		BlendInSeconds = 0.22,
		BlendOutSeconds = 0.22,
		AnimationSpeed = 1.0,
		ParticleStyle = "Notes",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://507771019",
			R6 = "rbxassetid://182435998",
		},
	},
	Laugh = {
		Id = "Laugh",
		DisplayName = "Laugh",
		Icon = "😂",
		BubbleText = "HO HO HO!",
		AccentColor = Color3.fromRGB(255, 146, 62),
		ParticleColor = Color3.fromRGB(255, 196, 120),
		DurationSeconds = 2.6,
		IsLooping = false,
		CancelOnMove = true,
		BodyMask = "FullBody",
		BlendInSeconds = 0.18,
		BlendOutSeconds = 0.22,
		AnimationSpeed = 1.0,
		ParticleStyle = "Burst",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://507770818",
			R6 = "rbxassetid://129423131",
		},
	},
	Cry = {
		Id = "Cry",
		DisplayName = "Cry",
		Icon = "😭",
		BubbleText = "On the Naughty List...",
		AccentColor = Color3.fromRGB(96, 188, 255),
		ParticleColor = Color3.fromRGB(130, 215, 255),
		DurationSeconds = 0,
		IsLooping = true,
		CancelOnMove = true,
		BodyMask = "FullBody",
		BlendInSeconds = 0.24,
		BlendOutSeconds = 0.24,
		AnimationSpeed = 0.85,
		ParticleStyle = "Tears",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://3360692915",
			R6 = "rbxassetid://178130996",
		},
		FallbackAnimationIds = {
			R15 = "rbxassetid://507768133",
			R6 = "rbxassetid://178130996",
		},
	},
	Clap = {
		Id = "Clap",
		DisplayName = "Clap",
		Icon = "👏",
		BubbleText = "Bravo!",
		AccentColor = Color3.fromRGB(255, 110, 165),
		ParticleColor = Color3.fromRGB(255, 170, 205),
		DurationSeconds = 2.5,
		IsLooping = false,
		CancelOnMove = false,
		BodyMask = "UpperBody",
		BlendInSeconds = 0.16,
		BlendOutSeconds = 0.20,
		AnimationSpeed = 1.0,
		ParticleStyle = "Sparkle",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://507770677",
			R6 = "rbxassetid://129423030",
		},
	},
	Flex = {
		Id = "Flex",
		DisplayName = "Flex",
		Icon = "💪",
		BubbleText = "North Pole Gains!",
		AccentColor = Color3.fromRGB(245, 78, 86),
		ParticleColor = Color3.fromRGB(255, 130, 120),
		DurationSeconds = 0,
		IsLooping = true,
		CancelOnMove = true,
		BodyMask = "FullBody",
		BlendInSeconds = 0.20,
		BlendOutSeconds = 0.22,
		AnimationSpeed = 1.0,
		ParticleStyle = "Burst",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://3360686498",
			R6 = "rbxassetid://182436935",
		},
		FallbackAnimationIds = {
			R15 = "rbxassetid://507777268",
			R6 = "rbxassetid://182436935",
		},
	},
	Salute = {
		Id = "Salute",
		DisplayName = "Salute",
		Icon = "🫡",
		BubbleText = "Reporting In!",
		AccentColor = Color3.fromRGB(168, 124, 255),
		ParticleColor = Color3.fromRGB(205, 175, 255),
		DurationSeconds = 2.4,
		IsLooping = false,
		CancelOnMove = true,
		BodyMask = "FullBody",
		BlendInSeconds = 0.16,
		BlendOutSeconds = 0.22,
		AnimationSpeed = 1.0,
		ParticleStyle = "Sparkle",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://3360689775",
			R6 = "rbxassetid://128853357",
		},
		FallbackAnimationIds = {
			R15 = "rbxassetid://507770453",
			R6 = "rbxassetid://128853357",
		},
	},
	SnowSpin = {
		Id = "SnowSpin",
		DisplayName = "Snow Spin",
		Icon = "❄️",
		BubbleText = "Let It Spin!",
		AccentColor = Color3.fromRGB(108, 228, 255),
		ParticleColor = Color3.fromRGB(210, 248, 255),
		DurationSeconds = 0,
		IsLooping = true,
		CancelOnMove = true,
		BodyMask = "FullBody",
		BlendInSeconds = 0.24,
		BlendOutSeconds = 0.25,
		AnimationSpeed = 1.2,
		ParticleStyle = "Snow",
		AnimationId = nil,
		AnimationIds = {
			R15 = "rbxassetid://507776043",
			R6 = "rbxassetid://182436842",
		},
	},
} :: { [Types.EmoteId]: Types.EmoteDefinition }

-- Clockwise radial wheel order starting at 12 o'clock (-90 degrees)
EmoteConfig.Order = {
	"Wave",
	"SantaDance",
	"Laugh",
	"Cry",
	"Clap",
	"Flex",
	"Salute",
	"SnowSpin",
} :: { Types.EmoteId }

function EmoteConfig.GetEmote(emoteId: string): Types.EmoteDefinition?
	return (EmoteConfig.Emotes :: { [string]: Types.EmoteDefinition })[emoteId]
end

return EmoteConfig
