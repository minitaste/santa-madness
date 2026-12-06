--!strict
--[[
	OutfitBuilder.luau
	Procedural 3D character outfit orchestrator for "SANTA MADNESS":
	- Supports both R15 and R6 character rigs with dynamic limb-relative & head-normalized sizing
	- Uses sculpted ellipsoids, oriented cylinders, wedges, articulated limb garments, and
	  bespoke back/head silhouettes across all 11 handcrafted skins (5 Candy Cane + 6 Robux/VIP)
	- Non-destructive: never hides or removes player hair, face, clothes, or accessories
]]

local Types = require(script.Parent.Parent.Types)
local OutfitPrimitives = require(script.Parent.OutfitPrimitives)
local CandySkinBuilders = require(script.Parent.CandySkinBuilders)
local PremiumSkinBuilders = require(script.Parent.PremiumSkinBuilders)

local OutfitBuilder = {}

local STYLE_BUILDERS: { [string]: OutfitPrimitives.OutfitStyleBuilder } = {
	ClassicRedCoat = CandySkinBuilders.ClassicRedCoat,
	TacticalStealthElf = CandySkinBuilders.TacticalStealthElf,
	GingerbreadCommando = CandySkinBuilders.GingerbreadCommando,
	GoldenSleighCaptain = CandySkinBuilders.GoldenSleighCaptain,
	FrostbiteKrampus = CandySkinBuilders.FrostbiteKrampus,
	AuroraCrystal = PremiumSkinBuilders.AuroraCrystal,
	CandyCaneMonarch = PremiumSkinBuilders.CandyCaneMonarch,
	CyberSanta2099 = PremiumSkinBuilders.CyberSanta2099,
	ShadowGrinchPhantom = PremiumSkinBuilders.ShadowGrinchPhantom,
	InfernoChimneyDemon = PremiumSkinBuilders.InfernoChimneyDemon,
	CelestialStarlight = PremiumSkinBuilders.CelestialStarlight,
}

--[[
	Builds and attaches the full 3D outfit for skinDef onto character inside cosmeticsFolder.
	Does NOT hide or remove any player avatar textures, hair, face, or accessories.
]]
function OutfitBuilder.BuildOutfit(
	character: Model,
	cosmeticsFolder: Folder,
	skinDef: Types.ShopItemDefinition
): Part?
	local rig = OutfitPrimitives.ResolveRig(character)
	if not rig then
		return nil
	end

	local styleId: string = skinDef.OutfitStyle or "ClassicRedCoat"
	local builder: OutfitPrimitives.OutfitStyleBuilder = STYLE_BUILDERS[styleId] or CandySkinBuilders.ClassicRedCoat
	local coat = builder(cosmeticsFolder, rig, skinDef)
	OutfitPrimitives.AttachOutfitVFX(coat, rig, skinDef)
	return coat
end

return OutfitBuilder
