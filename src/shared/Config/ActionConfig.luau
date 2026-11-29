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
		PromptType = "PressButton",
		PromptButtonText = "🎁 UNWRAP & PRESENT GIFT!",
		PromptSubText = "Hold out the Wonder Toy Box and pop the golden ribbon!",
		AnimationDuration = 1.45,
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
		PromptType = "TapRepeatedly",
		PromptButtonText = "🎷 PLAY JAZZ SOLO! (TAP)",
		PromptSubText = "Tap 3 times to blast an ear-splitting holiday jazz riff before gifting!",
		RequiredTaps = 3,
		AnimationDuration = 1.5,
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
		PromptType = "PressButton",
		PromptButtonText = "🎮 HAND OVER PS5!",
		PromptSubText = "Present the Next-Gen PS5 Console box for the ultimate Christmas reaction!",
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
		PromptType = "PressButton",
		PromptButtonText = "🧸 INFLATE GIANT PLUSHIE!",
		PromptSubText = "Pull the ripcord to inflate the 8-Foot Grizzly Plushie right in front of them!",
		AnimationDuration = 1.5,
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
		Description = "Blasts a soot-trailing coal boulder that knocks the naughty target off their feet!",
		BaseScoreBonus = 20,
		BaseChaosBonus = 25,
		NoiseDelta = 38,
		AccentColor = Color3.fromRGB(80, 80, 95),
		PromptType = "PressButton",
		PromptButtonText = "🎯 FIRE COAL CANNON!",
		PromptSubText = "Lock onto the target with your shoulder cannon and launch the coal boulder!",
		AnimationDuration = 1.45,
	} :: Types.ActionItemDefinition,

	GiftMummyWrap = {
		Id = "GiftMummyWrap",
		Category = "Punishment",
		DisplayName = "Gift Mummy Wrapper",
		Icon = "🎀",
		Description = "Spins the target into a festive wrapping-paper cocoon topped with a giant red bow.",
		BaseScoreBonus = 25,
		BaseChaosBonus = 30,
		NoiseDelta = 15,
		AccentColor = Color3.fromRGB(235, 65, 90),
		PromptType = "TapRepeatedly",
		PromptButtonText = "🎀 SPIN & WRAP! (TAP)",
		PromptSubText = "Tap 3 times to spin them into a tight wrapping-paper mummy cocoon!",
		RequiredTaps = 3,
		AnimationDuration = 1.5,
	} :: Types.ActionItemDefinition,

	MiniBlizzard = {
		Id = "MiniBlizzard",
		Category = "Punishment",
		DisplayName = "Personal Blizzard Cloud",
		Icon = "🌨️",
		Description = "Summons a localized storm cloud directly over their head that dumps freezing snow.",
		BaseScoreBonus = 20,
		BaseChaosBonus = 25,
		NoiseDelta = 25,
		AccentColor = Color3.fromRGB(110, 210, 255),
		PromptType = "PressButton",
		PromptButtonText = "🌨️ UNLEASH BLIZZARD!",
		PromptSubText = "Wave the Frost Rod to summon a freezing storm cloud and encase them in ice!",
		AnimationDuration = 1.45,
	} :: Types.ActionItemDefinition,

	EggnogSlip = {
		Id = "EggnogSlip",
		Category = "Punishment",
		DisplayName = "Eggnog & Banana Peel Slip",
		Icon = "🍌",
		Description = "Slips their boots on spilled spiced eggnog and a cartoon banana peel flip!",
		BaseScoreBonus = 15,
		BaseChaosBonus = 40,
		NoiseDelta = 22,
		AccentColor = Color3.fromRGB(250, 220, 75),
		PromptType = "PressButton",
		PromptButtonText = "🍌 TOSS BANANA TRAP!",
		PromptSubText = "Slide spiced eggnog and a slippery banana peel right under their boots!",
		AnimationDuration = 1.4,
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
		AnimationDuration = 1.65,
	} :: Types.ActionItemDefinition,
}

ActionConfig.PunishmentOrder = {
	"CoalLauncher",
	"GiftMummyWrap",
	"MiniBlizzard",
	"EggnogSlip",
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
