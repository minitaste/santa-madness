--!strict
--[[
	ActionConfig.luau
	Definitions for the 4 Gifts and 5 Comedic Punishments available to players.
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
		AccentColor = Color3.fromRGB(65, 200, 95),
	} :: Types.ActionItemDefinition,

	NoisySaxophone = {
		Id = "NoisySaxophone",
		Category = "Gift",
		DisplayName = "Ultra-Loud Brass Saxophone",
		Icon = "🎷",
		Description = "Kids love it! Parents will never sleep again. Grants a spicy Chaos side-bonus.",
		BaseScoreBonus = 15,
		BaseChaosBonus = 35,
		AccentColor = Color3.fromRGB(245, 195, 50),
	} :: Types.ActionItemDefinition,

	CoalInDisguise = {
		Id = "CoalInDisguise",
		Category = "Gift",
		DisplayName = "PS5 Box (Coal in Disguise)",
		Icon = "🪨",
		Description = "Looks like a luxury console box, weighs 40 pounds of pure anthracite coal.",
		BaseScoreBonus = 10,
		BaseChaosBonus = 55,
		AccentColor = Color3.fromRGB(115, 125, 145),
	} :: Types.ActionItemDefinition,

	OversizedTeddy = {
		Id = "OversizedTeddy",
		Category = "Gift",
		DisplayName = "8-Foot Grizzly Plushie",
		Icon = "🧸",
		Description = "A colossal festive teddy bear that takes up 90% of the living room.",
		BaseScoreBonus = 35,
		BaseChaosBonus = 10,
		AccentColor = Color3.fromRGB(195, 125, 70),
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
		AccentColor = Color3.fromRGB(80, 80, 95),
	} :: Types.ActionItemDefinition,

	GiftMummyWrap = {
		Id = "GiftMummyWrap",
		Category = "Punishment",
		DisplayName = "Gift Mummy Wrapper",
		Icon = "🎀",
		Description = "Spins the target into a festive wrapping-paper cocoon topped with a giant red bow.",
		BaseScoreBonus = 25,
		BaseChaosBonus = 30,
		AccentColor = Color3.fromRGB(235, 65, 90),
	} :: Types.ActionItemDefinition,

	MiniBlizzard = {
		Id = "MiniBlizzard",
		Category = "Punishment",
		DisplayName = "Personal Blizzard Cloud",
		Icon = "🌨️",
		Description = "Summons a localized storm cloud directly over their head that dumps freezing snow.",
		BaseScoreBonus = 20,
		BaseChaosBonus = 25,
		AccentColor = Color3.fromRGB(110, 210, 255),
	} :: Types.ActionItemDefinition,

	EggnogSlip = {
		Id = "EggnogSlip",
		Category = "Punishment",
		DisplayName = "Eggnog & Banana Peel Slip",
		Icon = "🍌",
		Description = "Slips their boots on spilled spiced eggnog and a cartoon banana peel flip!",
		BaseScoreBonus = 15,
		BaseChaosBonus = 40,
		AccentColor = Color3.fromRGB(250, 220, 75),
	} :: Types.ActionItemDefinition,

	ExplosiveFruitcake = {
		Id = "ExplosiveFruitcake",
		Category = "Punishment",
		DisplayName = "Explosive Grandma Fruitcake",
		Icon = "🧨",
		Description = "A dense holiday fruitcake that detonates in a colorful confetti & shockwave blast!",
		BaseScoreBonus = 30,
		BaseChaosBonus = 60,
		AccentColor = Color3.fromRGB(255, 110, 45),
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
