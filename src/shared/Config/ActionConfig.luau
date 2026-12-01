--!strict
--[[
	ActionConfig.luau
	Definitions for the 4 Gifts and 5 Comedic Punishments available to players,
	including interactive prompt mechanics and locked animation durations.
]]

local Types = require(script.Parent.Parent.Types)

local ActionConfig = {}

ActionConfig.Gifts = {
	ClassicToyBox = {
		Id = "ClassicToyBox",
		Category = "Gift",
		DisplayName = "Classic Wonder Toy Box",
		Icon = "🎁",
		Description = "A gleaming ribbon-wrapped present overflowing with wholesome holiday cheer.",
		BaseScoreBonus = 25,
		BaseChaosBonus = 0,
		NoiseDelta = 10,
		AccentColor = Color3.fromRGB(65, 200, 95),
		PromptType = "TimingBar",
		PromptButtonText = "🎀 TIE GOLDEN BOW!",
		PromptSubText = "Stop the needle in the gold zone to snap the lid shut with a sparkling bow!",
		MinigameSpeed = 1.15,
		SweetSpotWidth = 0.28,
		AnimationDuration = 1.5,
		CustomThankfulDialogue = "HOORAY!! A Wonder Toy Box! Thank you so much, Santa Squad!",
	} :: Types.ActionItemDefinition,

	NoisySaxophone = {
		Id = "NoisySaxophone",
		Category = "Gift",
		DisplayName = "Ultra-Loud Brass Saxophone",
		Icon = "🎷",
		Description = "Kids love it! Parents will never sleep again. Grants a spicy Chaos side-bonus.",
		BaseScoreBonus = 15,
		BaseChaosBonus = 35,
		NoiseDelta = 45,
		AccentColor = Color3.fromRGB(245, 195, 50),
		PromptType = "RhythmSequence",
		PromptButtonText = "🎷 PLAY JAZZ SOLO!",
		PromptSubText = "Hit the 3 highlighted jazz notes ([A] / [S] / [D] or Click) to blast a brass riff!",
		RequiredTaps = 3,
		AnimationDuration = 1.55,
		CustomThankfulDialogue = "SO LOUD AND SHINY! I'm practicing my sax solo at 3 AM! Thank you!!",
	} :: Types.ActionItemDefinition,

	CoalInDisguise = {
		Id = "CoalInDisguise",
		Category = "Gift",
		DisplayName = "Next-Gen PS5 Console",
		Icon = "🎮",
		Description = "A brand-new PS5 console box! Guarantees ecstatic jumps of joy and endless gratitude.",
		BaseScoreBonus = 40,
		BaseChaosBonus = 15,
		NoiseDelta = 15,
		AccentColor = Color3.fromRGB(65, 145, 255),
		PromptType = "TimingBar",
		PromptButtonText = "🎮 EPIC PS5 REVEAL!",
		PromptSubText = "Hit the PlayStation blue zone for the ultimate Christmas unboxing reveal!",
		MinigameSpeed = 1.25,
		SweetSpotWidth = 0.26,
		AnimationDuration = 1.65,
		CustomThankfulDialogue = "OMG A PS5?! NO WAY!! BEST CHRISTMAS EVER! THANK YOU, SANTA SQUAD!!",
	} :: Types.ActionItemDefinition,

	OversizedTeddy = {
		Id = "OversizedTeddy",
		Category = "Gift",
		DisplayName = "8-Foot Grizzly Plushie",
		Icon = "🧸",
		Description = "A colossal festive teddy bear that inflates to take up 90% of the living room.",
		BaseScoreBonus = 35,
		BaseChaosBonus = 10,
		NoiseDelta = 20,
		AccentColor = Color3.fromRGB(195, 125, 70),
		PromptType = "HoldCharge",
		PromptButtonText = "🧸 HOLD TO INFLATE!",
		PromptSubText = "Hold [SPACE] or Button to pump up the plushie into the MEGA FLUFFY zone, then release!",
		MinigameSpeed = 0.72,
		HoldTargetMin = 0.65,
		HoldTargetMax = 0.90,
		AnimationDuration = 1.55,
		CustomThankfulDialogue = "IT'S HUGE AND SO FLUFFY!! Thank you for the giant bear hug, Santa!!",
	} :: Types.ActionItemDefinition,
}

ActionConfig.GiftOrder = {
	"ClassicToyBox",
	"NoisySaxophone",
	"CoalInDisguise",
	"OversizedTeddy",
} :: { Types.GiftId }

ActionConfig.Punishments = {
	CoalLauncher = {
		Id = "CoalLauncher",
		Category = "Punishment",
		DisplayName = "Lump of Coal Cannon",
		Icon = "☄️",
		Description = "Blasts a soot-trailing coal boulder that launches the naughty target across the room!",
		BaseScoreBonus = 20,
		BaseChaosBonus = 25,
		NoiseDelta = 38,
		AccentColor = Color3.fromRGB(80, 80, 95),
		PromptType = "TimingBar",
		PromptButtonText = "🎯 FIRE COAL CANNON!",
		PromptSubText = "Stop the needle in the red-hot zone to overcharge your shoulder cannon!",
		MinigameSpeed = 0.78,
		SweetSpotWidth = 0.34,
		AnimationDuration = 1.6,
	} :: Types.ActionItemDefinition,

	GiftMummyWrap = {
		Id = "GiftMummyWrap",
		Category = "Punishment",
		DisplayName = "Gift Mummy Wrapper",
		Icon = "🎀",
		Description = "Spins the target into a festive striped wrapping-paper cocoon topped with a giant bow.",
		BaseScoreBonus = 25,
		BaseChaosBonus = 30,
		NoiseDelta = 15,
		AccentColor = Color3.fromRGB(235, 65, 90),
		PromptType = "MashFill",
		PromptButtonText = "🎀 SPIN-WRAP! (MASH)",
		PromptSubText = "Rapidly tap [SPACE] or Click to tornado-wrap them into a festive mummy!",
		RequiredTaps = 6,
		MashDecayPerSecond = 0.14,
		AnimationDuration = 1.65,
	} :: Types.ActionItemDefinition,

	CandyPunch = {
		Id = "CandyPunch",
		Category = "Punishment",
		DisplayName = "Candy Cane Power Punch",
		Icon = "🥊",
		Description = "Winds up a giant peppermint-striped boxing glove for a sugar-blasting KO uppercut!",
		BaseScoreBonus = 25,
		BaseChaosBonus = 35,
		NoiseDelta = 32,
		AccentColor = Color3.fromRGB(245, 65, 95),
		PromptType = "HoldCharge",
		PromptButtonText = "🥊 HOLD TO WIND UP!",
		PromptSubText = "Hold [SPACE] or Button to charge the Candy Glove into the KO zone, then release!",
		MinigameSpeed = 0.78,
		HoldTargetMin = 0.68,
		HoldTargetMax = 0.90,
		AnimationDuration = 1.6,
	} :: Types.ActionItemDefinition,

	CakeFaceThrow = {
		Id = "CakeFaceThrow",
		Category = "Punishment",
		DisplayName = "Whipped Cream Cake Toss",
		Icon = "🎂",
		Description = "Hurls a towering frosted holiday cake splat right into the naughty target's face!",
		BaseScoreBonus = 20,
		BaseChaosBonus = 40,
		NoiseDelta = 20,
		AccentColor = Color3.fromRGB(255, 165, 205),
		PromptType = "TimingBar",
		PromptButtonText = "🎂 THROW CAKE!",
		PromptSubText = "Stop the needle in the frosting zone to nail a bullseye cake-in-the-face!",
		MinigameSpeed = 1.25,
		SweetSpotWidth = 0.28,
		AnimationDuration = 1.55,
	} :: Types.ActionItemDefinition,

	ExplosiveFruitcake = {
		Id = "ExplosiveFruitcake",
		Category = "Punishment",
		DisplayName = "Explosive Grandma Fruitcake",
		Icon = "🧨",
		Description = "Place the ticking holiday fruitcake, pull out the detonator, and press BOOM!",
		BaseScoreBonus = 30,
		BaseChaosBonus = 60,
		NoiseDelta = 60,
		AccentColor = Color3.fromRGB(255, 85, 45),
		PromptType = "PressButton",
		PromptButtonText = "💥 BOOM!",
		PromptSubText = "Explosive Fruitcake armed! Press the red BOOM button on your detonator!",
		AnimationDuration = 1.95,
	} :: Types.ActionItemDefinition,
}

ActionConfig.PunishmentOrder = {
	"CoalLauncher",
	"GiftMummyWrap",
	"CandyPunch",
	"CakeFaceThrow",
	"ExplosiveFruitcake",
} :: { Types.PunishmentId }

function ActionConfig.GetItem(category: Types.ActionCategory, itemId: Types.ActionItemId): Types.ActionItemDefinition?
	if category == "Gift" then
		return (ActionConfig.Gifts :: any)[itemId]
	elseif category == "Punishment" then
		return (ActionConfig.Punishments :: any)[itemId]
	end
	return nil
end

return ActionConfig
