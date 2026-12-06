--!strict
--[[
	CandySkinBuilders.luau
	Bespoke 3D procedural outfit builders for the 5 Candy Cane earnable skins:
	1. ClassicRedCoat ("Classic Red Coat")
	2. TacticalStealthElf ("Tactical Stealth Elf")
	3. GingerbreadCommando ("Gingerbread Commando")
	4. GoldenSleighCaptain ("Golden Sleigh Captain")
	5. FrostbiteKrampus ("Frostbite Krampus Armor")
]]

local Types = require(script.Parent.Parent.Types)
local P = require(script.Parent.OutfitPrimitives)

type RigParts = P.RigParts

local CandySkinBuilders: { [string]: P.OutfitStyleBuilder } = {}

--============================================================================
-- 1. Classic Red Coat
--============================================================================
CandySkinBuilders.ClassicRedCoat = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local red = skinDef.TorsoColor or Color3.fromRGB(198, 32, 44)
	local fur = skinDef.TrimColor or Color3.fromRGB(248, 250, 255)
	local darkLeather = skinDef.SecondaryColor or Color3.fromRGB(32, 32, 38)
	local bootLeather = skinDef.BootColor or Color3.fromRGB(36, 30, 30)
	local gold = Color3.fromRGB(255, 210, 70)
	local hollyGreen = Color3.fromRGB(34, 148, 72)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = red,
		CoatMaterial = Enum.Material.Fabric,
		VestColor = Color3.fromRGB(28, 96, 54),
		LapelColor = fur,
		LapelMaterial = Enum.Material.Fabric,
		HemTrimColor = fur,
		HemTrimMaterial = Enum.Material.Fabric,
		SplitFrontSkirt = true,
	})

	P.BuildPlushCollar(folder, rig, coatSize, fur, Enum.Material.Fabric)

	P.BuildFullSleeves(folder, rig, {
		UpperColor = red,
		UpperMaterial = Enum.Material.Fabric,
		LowerColor = red,
		LowerMaterial = Enum.Material.Fabric,
		CuffColor = fur,
		CuffMaterial = Enum.Material.Fabric,
		GloveColor = darkLeather,
		GloveMaterial = Enum.Material.SmoothPlastic,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = Color3.fromRGB(168, 26, 38),
		PantMaterial = Enum.Material.Fabric,
		BootColor = bootLeather,
		BootMaterial = Enum.Material.SmoothPlastic,
		CuffColor = fur,
		CuffMaterial = Enum.Material.Fabric,
		BuckleColor = gold,
	})

	local beltTarget, beltY, beltSize =
		P.BuildOrnateBelt(folder, rig, darkLeather, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)

	-- Center plush shearling fur placket + 3 sculpted golden sleigh-bell buttons
	local frontZ = -(coatSize.Z * 0.5 + 0.05)
	P.AddEllipsoid(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0, frontZ),
		Vector3.new(0.36, coatSize.Y * 0.94, 0.14),
		{
			Name = "SantaFurPlacket",
			Color = fur,
			Material = Enum.Material.Fabric,
		}
	)

	for i = -1, 1 do
		local by = i * 0.34 + 0.08
		P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, by, frontZ - 0.05), 0.06, 0.24, {
			Name = "SantaButtonBezel",
			Color = gold,
			Material = Enum.Material.Metal,
		})
		P.AddBall(folder, rig.UpperTorso, CFrame.new(0, by, frontZ - 0.09), 0.17, {
			Name = "SantaSleighBellButton",
			Color = gold,
			Material = Enum.Material.Metal,
			Reflectance = 0.2,
		})
	end

	-- Festive Holly & Crimson Berries Lapel Brooch on left chest
	local broochCF = CFrame.new(-coatSize.X * 0.30, coatSize.Y * 0.24, frontZ - 0.05)
	for _, ang in ipairs({ -32, 32 }) do
		P.AddEllipsoid(
			folder,
			rig.UpperTorso,
			broochCF * CFrame.Angles(0, 0, math.rad(ang)) * CFrame.new(0, 0.07, 0),
			Vector3.new(0.13, 0.24, 0.06),
			{
				Name = "SantaHollyLeaf",
				Color = hollyGreen,
				Material = Enum.Material.SmoothPlastic,
			}
		)
	end
	for i = -1, 1 do
		P.AddBall(folder, rig.UpperTorso, broochCF * CFrame.new(i * 0.05, -0.02, -0.04), 0.09, {
			Name = "SantaHollyBerry",
			Color = Color3.fromRGB(240, 36, 48),
			Material = Enum.Material.Neon,
		})
	end

	-- Hanging brass sleigh bell & mini Toy Delivery Satchel on back-right hip
	P.AddBall(
		folder,
		beltTarget,
		CFrame.new(-beltSize.X * 0.48, beltY - 0.14, -beltSize.Z * 0.25),
		0.22,
		{
			Name = "HipJingleBell",
			Color = gold,
			Material = Enum.Material.Metal,
			Reflectance = 0.25,
		}
	)

	local sackCF = CFrame.new(beltSize.X * 0.42, beltY - 0.24, beltSize.Z * 0.36)
		* CFrame.Angles(math.rad(10), math.rad(-18), math.rad(-10))
	P.AddEllipsoid(folder, beltTarget, sackCF, Vector3.new(0.68, 0.78, 0.62), {
		Name = "MiniToySack",
		Color = Color3.fromRGB(148, 96, 56),
		Material = Enum.Material.Fabric,
	})
	P.AddCylinderY(folder, beltTarget, sackCF * CFrame.new(0, 0.32, 0), 0.12, 0.42, {
		Name = "ToySackGoldCord",
		Color = gold,
		Material = Enum.Material.Metal,
	})
	P.AddBlock(folder, beltTarget, sackCF * CFrame.new(-0.06, 0.48, 0) * CFrame.Angles(0, math.rad(20), math.rad(12)), Vector3.new(0.28, 0.26, 0.28), {
		Name = "PeekingEmeraldGift",
		Color = hollyGreen,
		Material = Enum.Material.SmoothPlastic,
	})
	P.BuildCandyCane(
		folder,
		beltTarget,
		sackCF * CFrame.new(0.12, 0.56, 0.06) * CFrame.Angles(0, 0, math.rad(-18)),
		0.55,
		red,
		fur
	)

	P.BuildCurvedFestiveHat(folder, rig, skinDef.HatColor or red, fur, Enum.Material.Fabric, true)
	return coat
end

--============================================================================
-- 2. Tactical Stealth Elf
--============================================================================
CandySkinBuilders.TacticalStealthElf = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local pine = skinDef.TorsoColor or Color3.fromRGB(26, 78, 54)
	local carbon = skinDef.SecondaryColor or Color3.fromRGB(22, 28, 32)
	local gold = skinDef.TrimColor or Color3.fromRGB(245, 200, 75)
	local nvgGreen = Color3.fromRGB(85, 255, 130)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = pine,
		CoatMaterial = Enum.Material.Fabric,
		HemTrimColor = carbon,
		HemTrimMaterial = Enum.Material.SmoothPlastic,
		SplitFrontSkirt = false,
	})

	P.BuildLayeredPauldrons(folder, rig, carbon, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)

	P.BuildFullSleeves(folder, rig, {
		UpperColor = pine,
		UpperMaterial = Enum.Material.Fabric,
		LowerColor = carbon,
		LowerMaterial = Enum.Material.Metal,
		CuffColor = gold,
		CuffMaterial = Enum.Material.Metal,
		GloveColor = carbon,
		GloveMaterial = Enum.Material.SmoothPlastic,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = Color3.fromRGB(20, 56, 40),
		PantMaterial = Enum.Material.Fabric,
		KneeColor = carbon,
		KneeMaterial = Enum.Material.Metal,
		BootColor = skinDef.BootColor or carbon,
		BootMaterial = Enum.Material.SmoothPlastic,
		CuffColor = gold,
		CuffMaterial = Enum.Material.Metal,
		BuckleColor = gold,
	})

	local beltTarget, beltY, beltSize =
		P.BuildOrnateBelt(folder, rig, carbon, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)

	--Glowing tactical chem-light cylinders on left hip
	for i = 0, 1 do
		P.AddCylinderY(
			folder,
			beltTarget,
			CFrame.new(-beltSize.X * 0.50, beltY - 0.14, -0.14 + i * 0.22) * CFrame.Angles(0, 0, math.rad(14)),
			0.38,
			0.10,
			{
				Name = "StealthChemLight",
				Color = nvgGreen,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Glowing Forearm Wrist-Radar Pad on left lower arm
	if rig.LeftLowerArm then
		local la = rig.LeftLowerArm
		local radarZ = -(la.Size.Z * 0.5 + P.LIMB_CLEARANCE_XZ * 0.5 + 0.05)
		P.AddBlock(folder, la, CFrame.new(0, 0.02, radarZ), Vector3.new(0.42, 0.48, 0.10), {
			Name = "StealthWristPad",
			Color = carbon,
			Material = Enum.Material.Metal,
		})
		P.AddBlock(folder, la, CFrame.new(0, 0.02, radarZ - 0.04), Vector3.new(0.30, 0.34, 0.04), {
			Name = "StealthWristRadarScreen",
			Color = nvgGreen,
			Material = Enum.Material.Neon,
		})
	end

	-- Ballistic MOLLE chest rig + X-webbing + 3 sculpted mag pouches + PTT shoulder mic
	local frontZ = -(coatSize.Z * 0.5 + 0.05)
	P.AddBlock(folder, rig.UpperTorso, CFrame.new(0, 0.06, frontZ), Vector3.new(coatSize.X * 0.78, coatSize.Y * 0.72, 0.08), {
		Name = "BallisticPlateCarrier",
		Color = carbon,
		Material = Enum.Material.SmoothPlastic,
	})
	for _, xSide in ipairs({ -0.46, 0.46 }) do
		P.AddBlock(folder, rig.UpperTorso, CFrame.new(xSide, 0.06, frontZ - 0.02), Vector3.new(0.20, coatSize.Y * 0.92, 0.06), {
			Name = "StealthHarnessStrap",
			Color = carbon,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	P.AddBlock(folder, rig.UpperTorso, CFrame.new(-0.46, 0.36, frontZ - 0.08), Vector3.new(0.22, 0.30, 0.12), {
		Name = "StealthShoulderRadio",
		Color = carbon,
		Material = Enum.Material.Metal,
	})
	P.AddBall(folder, rig.UpperTorso, CFrame.new(-0.46, 0.46, frontZ - 0.13), 0.08, {
		Name = "RadioStatusLED",
		Color = nvgGreen,
		Material = Enum.Material.Neon,
	})

	for i = -1, 1 do
		local px = i * 0.48
		P.AddBlock(folder, rig.UpperTorso, CFrame.new(px, -0.24, frontZ - 0.11), Vector3.new(0.38, 0.44, 0.20), {
			Name = "UtilityPouchBody",
			Color = carbon,
			Material = Enum.Material.SmoothPlastic,
		})
		P.AddBlock(folder, rig.UpperTorso, CFrame.new(px, -0.06, frontZ - 0.13), Vector3.new(0.40, 0.14, 0.22), {
			Name = "UtilityPouchFlap",
			Color = pine,
			Material = Enum.Material.Fabric,
		})
		P.AddBlock(folder, rig.UpperTorso, CFrame.new(px, -0.14, frontZ - 0.22), Vector3.new(0.14, 0.12, 0.05), {
			Name = "UtilityPouchClasp",
			Color = gold,
			Material = Enum.Material.Metal,
		})
	end

	-- Chimney-Grapple Recon Backpack with Coiled Rope Spool, Grapnel Hook & Antenna
	local packZ = coatSize.Z * 0.5 + 0.26
	P.AddBlock(folder, rig.UpperTorso, CFrame.new(0, 0.06, packZ), Vector3.new(coatSize.X * 0.68, coatSize.Y * 0.78, 0.42), {
		Name = "StealthReconPack",
		Color = carbon,
		Material = Enum.Material.SmoothPlastic,
	})
	P.AddBlock(folder, rig.UpperTorso, CFrame.new(0, 0.08, packZ + 0.22), Vector3.new(coatSize.X * 0.50, coatSize.Y * 0.52, 0.12), {
		Name = "StealthPackOuterPocket",
		Color = pine,
		Material = Enum.Material.Fabric,
	})
	-- Horizontal rope spool + grappling claws on top of pack
	P.AddCylinderX(folder, rig.UpperTorso, CFrame.new(0, coatSize.Y * 0.46, packZ + 0.04), 0.86, 0.28, {
		Name = "GrappleRopeSpool",
		Color = Color3.fromRGB(168, 138, 92),
		Material = Enum.Material.Fabric,
	})
	for _, hAng in ipairs({ -35, 35 }) do
		P.AddWedge(
			folder,
			rig.UpperTorso,
			CFrame.new(0, coatSize.Y * 0.62, packZ + 0.08) * CFrame.Angles(math.rad(hAng), 0, 0),
			Vector3.new(0.12, 0.28, 0.28),
			{
				Name = "GrappleHookProng",
				Color = gold,
				Material = Enum.Material.Metal,
			}
		)
	end
	-- Comms whip antenna with glowing NVG beacon
	P.AddCylinderY(folder, rig.UpperTorso, CFrame.new(0.50, coatSize.Y * 0.58, packZ + 0.06), 0.96, 0.07, {
		Name = "StealthWhipAntenna",
		Color = gold,
		Material = Enum.Material.Metal,
	})
	P.AddBall(folder, rig.UpperTorso, CFrame.new(0.50, coatSize.Y * 0.58 + 0.50, packZ + 0.06), 0.15, {
		Name = "StealthAntennaBeacon",
		Color = nvgGreen,
		Material = Enum.Material.Neon,
	})

	-- Swept Stealth Elf Hood + Pointed Elf Ear Guards + Quad-Tube Panoramic NVGs
	P.BuildCurvedFestiveHat(folder, rig, skinDef.HatColor or pine, carbon, Enum.Material.Neon, false)

	local hSize = rig.HeadSize
	for _, side in ipairs({ -1, 1 }) do
		P.AddWedge(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.56), 0.06, 0.06)
				* CFrame.Angles(math.rad(14), side * math.rad(72), side * math.rad(22)),
			Vector3.new(0.14, 0.26, 0.54),
			{
				Name = "StealthElfEarGuard",
				Color = pine,
				Material = Enum.Material.Fabric,
			}
		)
	end

	local browY = rig.Head.Size.Y * 0.28
	local visorZ = -(hSize.Z * 0.5 + 0.14)
	P.AddBlock(folder, rig.Head, CFrame.new(0, browY, visorZ), Vector3.new(1.16, 0.22, 0.16), {
		Name = "QuadNVGMountBar",
		Color = carbon,
		Material = Enum.Material.Metal,
	})
	for _, xOff in ipairs({ -0.42, -0.16, 0.16, 0.42 }) do
		local yaw = -xOff * 18
		local tubeCF = CFrame.new(xOff, browY - 0.02, visorZ - 0.14) * CFrame.Angles(0, math.rad(yaw), 0)
		P.AddCylinderZ(folder, rig.Head, tubeCF, 0.28, 0.22, {
			Name = "QuadNVGBarrel",
			Color = carbon,
			Material = Enum.Material.Metal,
		})
		P.AddCylinderZ(folder, rig.Head, tubeCF * CFrame.new(0, 0, -0.14), 0.04, 0.18, {
			Name = "QuadNVGOptic",
			Color = nvgGreen,
			Material = Enum.Material.Neon,
		})
	end

	return coat
end

--============================================================================
-- 3. Gingerbread Commando
--============================================================================
CandySkinBuilders.GingerbreadCommando = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local cookie = skinDef.TorsoColor or Color3.fromRGB(168, 102, 52)
	local darkCocoa = skinDef.SecondaryColor or Color3.fromRGB(122, 68, 30)
	local icing = skinDef.TrimColor or Color3.fromRGB(255, 246, 236)
	local candyRed = Color3.fromRGB(238, 46, 64)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = cookie,
		CoatMaterial = Enum.Material.Sand,
		VestColor = darkCocoa,
		LapelColor = icing,
		LapelMaterial = Enum.Material.SmoothPlastic,
		HemTrimColor = icing,
		HemTrimMaterial = Enum.Material.SmoothPlastic,
		SplitFrontSkirt = true,
	})

	P.BuildPlushCollar(folder, rig, coatSize, icing, Enum.Material.SmoothPlastic)
	P.BuildLayeredPauldrons(folder, rig, cookie, icing, Enum.Material.Sand, Enum.Material.SmoothPlastic)

	P.BuildFullSleeves(folder, rig, {
		UpperColor = cookie,
		UpperMaterial = Enum.Material.Sand,
		LowerColor = cookie,
		LowerMaterial = Enum.Material.Sand,
		CuffColor = icing,
		CuffMaterial = Enum.Material.SmoothPlastic,
		GloveColor = darkCocoa,
		GloveMaterial = Enum.Material.Sand,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = cookie,
		PantMaterial = Enum.Material.Sand,
		KneeColor = icing,
		KneeMaterial = Enum.Material.SmoothPlastic,
		BootColor = skinDef.BootColor or darkCocoa,
		BootMaterial = Enum.Material.Sand,
		CuffColor = icing,
		CuffMaterial = Enum.Material.SmoothPlastic,
		BuckleColor = candyRed,
	})

	P.BuildOrnateBelt(folder, rig, icing, candyRed, Enum.Material.SmoothPlastic, Enum.Material.SmoothPlastic)

	local frontZ = -(coatSize.Z * 0.5 + 0.06)

	-- Festive Crimson Candy Bow-Tie at throat
	local bowY = coatSize.Y * 0.36
	P.AddBall(folder, rig.UpperTorso, CFrame.new(0, bowY, frontZ - 0.05), 0.16, {
		Name = "CandyBowKnot",
		Color = icing,
		Material = Enum.Material.SmoothPlastic,
	})
	for _, side in ipairs({ -1, 1 }) do
		P.AddWedge(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.18, bowY, frontZ - 0.04) * CFrame.Angles(0, side * math.rad(90), math.rad(90)),
			Vector3.new(0.10, 0.24, 0.22),
			{
				Name = "CandyBowWing",
				Color = candyRed,
				Material = Enum.Material.SmoothPlastic,
			}
		)
	end

	-- 3 Sugar-Frosted Gumdrop Buttons on Royal-Icing Rosettes
	local gumdropColors = {
		Color3.fromRGB(242, 52, 70),
		Color3.fromRGB(62, 218, 102),
		Color3.fromRGB(255, 210, 58),
	}
	for idx, gColor in ipairs(gumdropColors) do
		local gy = 0.14 - (idx - 1) * 0.30
		P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, gy, frontZ - 0.03), 0.05, 0.28, {
			Name = "IcingButtonRosette",
			Color = icing,
			Material = Enum.Material.SmoothPlastic,
		})
		P.AddEllipsoid(folder, rig.UpperTorso, CFrame.new(0, gy, frontZ - 0.09), Vector3.new(0.22, 0.22, 0.16), {
			Name = "GumdropButton",
			Color = gColor,
			Material = Enum.Material.SmoothPlastic,
			Reflectance = 0.12,
		})
	end

	-- Striped Peppermint Ammo Bandolier + 3 Mini Candy Charges
	local bandCF = CFrame.new(0, 0.04, frontZ - 0.05) * CFrame.Angles(0, 0, math.rad(34))
	P.AddBlock(folder, rig.UpperTorso, bandCF, Vector3.new(0.26, coatSize.Y * 1.10, 0.08), {
		Name = "CandyBandolierStrap",
		Color = candyRed,
		Material = Enum.Material.SmoothPlastic,
	})
	for i = -1, 1 do
		P.AddCylinderX(
			folder,
			rig.UpperTorso,
			bandCF * CFrame.new(0, i * 0.42, -0.07),
			0.34,
			0.14,
			{
				Name = "PeppermintAmmoCharge",
				Color = icing,
				Material = Enum.Material.SmoothPlastic,
			}
		)
		P.AddCylinderX(
			folder,
			rig.UpperTorso,
			bandCF * CFrame.new(0, i * 0.42, -0.07),
			0.14,
			0.16,
			{
				Name = "PeppermintAmmoBand",
				Color = candyRed,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Back Gear: Frosted Waffle Biscuit Shield + Giant Striped Candy Cane
	local shieldZ = coatSize.Z * 0.5 + 0.16
	P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, 0.04, shieldZ), 0.16, coatSize.X * 0.78, {
		Name = "WaffleShieldRim",
		Color = icing,
		Material = Enum.Material.SmoothPlastic,
	})
	P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, 0.04, shieldZ + 0.04), 0.14, coatSize.X * 0.68, {
		Name = "WaffleShieldCore",
		Color = cookie,
		Material = Enum.Material.Sand,
	})
	P.BuildPeppermintWheel(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.04, shieldZ + 0.12),
		0.62,
		0.08,
		candyRed,
		icing,
		false
	)
	P.BuildCandyCane(
		folder,
		rig.UpperTorso,
		CFrame.new(0.10, 0.16, shieldZ + 0.22) * CFrame.Angles(0, 0, math.rad(-32)),
		1.15,
		candyRed,
		icing
	)

	-- Sculpted Cookie Commando Helmet + Scalloped Icing Rim + Peppermint Mohawk Crest
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.04
	local helmDiam = math.max(1.56, math.max(hSize.X, hSize.Z) + 0.34)

	P.AddEllipsoid(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.18, 0),
		Vector3.new(helmDiam, 0.84, helmDiam),
		{
			Name = "CookieHelmetDome",
			Color = skinDef.HatColor or cookie,
			Material = Enum.Material.Sand,
		}
	)
	P.AddEllipsoid(
		folder,
		rig.Head,
		CFrame.new(0, baseY - 0.04, 0),
		Vector3.new(helmDiam + 0.16, 0.24, helmDiam + 0.16),
		{
			Name = "CookieHelmetIcingRim",
			Color = icing,
			Material = Enum.Material.SmoothPlastic,
		}
	)
	-- Striped Peppermint Crest Ridge + Front Swirl Emblem
	for i = -2, 2 do
		P.AddBlock(
			folder,
			rig.Head,
			CFrame.new(0, baseY + 0.58 - math.abs(i) * 0.04, i * 0.22),
			Vector3.new(0.20, 0.28, 0.20),
			{
				Name = "HelmetPeppermintCrestSeg",
				Color = if i % 2 == 0 then candyRed else icing,
				Material = Enum.Material.SmoothPlastic,
			}
		)
	end
	P.BuildPeppermintWheel(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.22, -(helmDiam * 0.5 + 0.03)),
		0.42,
		0.08,
		candyRed,
		icing,
		false
	)

	return coat
end

--============================================================================
-- 4. Golden Sleigh Captain
--============================================================================
CandySkinBuilders.GoldenSleighCaptain = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local gold = skinDef.TorsoColor or Color3.fromRGB(228, 174, 42)
	local crimson = skinDef.SecondaryColor or Color3.fromRGB(175, 28, 42)
	local cream = skinDef.TrimColor or Color3.fromRGB(255, 248, 205)
	local navy = skinDef.HatColor or Color3.fromRGB(36, 46, 78)
	local bootMahogany = skinDef.BootColor or Color3.fromRGB(62, 40, 24)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = gold,
		CoatMaterial = Enum.Material.Metal,
		VestColor = crimson,
		LapelColor = crimson,
		LapelMaterial = Enum.Material.Fabric,
		HemTrimColor = cream,
		HemTrimMaterial = Enum.Material.Neon,
		SplitFrontSkirt = true,
	})

	-- High braided Admiral standing collar
	P.BuildPlushCollar(folder, rig, coatSize, navy, Enum.Material.Fabric)

	-- Gilded Epaulettes with Hanging Golden Bullion Fringe
	P.BuildLayeredPauldrons(folder, rig, gold, cream, Enum.Material.Metal, Enum.Material.Neon)
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			for f = -2, 2 do
				P.AddCylinderY(
					folder,
					entry.Part,
					CFrame.new(entry.Side * (aSize.X * 0.5 + 0.22), aSize.Y * 0.14, f * 0.18),
					0.28,
					0.08,
					{
						Name = "EpauletteGoldFringe",
						Color = cream,
						Material = Enum.Material.Neon,
					}
				)
			end
		end
	end

	P.BuildFullSleeves(folder, rig, {
		UpperColor = gold,
		UpperMaterial = Enum.Material.Metal,
		LowerColor = navy,
		LowerMaterial = Enum.Material.Fabric,
		CuffColor = crimson,
		CuffMaterial = Enum.Material.Fabric,
		GloveColor = Color3.fromRGB(248, 248, 252),
		GloveMaterial = Enum.Material.Fabric,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = navy,
		PantMaterial = Enum.Material.Fabric,
		KneeColor = gold,
		KneeMaterial = Enum.Material.Metal,
		BootColor = bootMahogany,
		BootMaterial = Enum.Material.SmoothPlastic,
		CuffColor = gold,
		CuffMaterial = Enum.Material.Metal,
		BuckleColor = cream,
	})

	local beltTarget, beltY, beltSize =
		P.BuildOrnateBelt(folder, rig, crimson, cream, Enum.Material.Fabric, Enum.Material.Neon)

	-- Ceremonial Gilded Sleigh Sabre Hilt at left hip
	local hiltCF = CFrame.new(-beltSize.X * 0.52, beltY - 0.14, -0.06) * CFrame.Angles(math.rad(28), 0, math.rad(10))
	P.AddCylinderY(folder, beltTarget, hiltCF, 0.52, 0.11, {
		Name = "SabreGrip",
		Color = crimson,
		Material = Enum.Material.Fabric,
	})
	P.AddBlock(folder, beltTarget, hiltCF * CFrame.new(0, 0.18, 0), Vector3.new(0.14, 0.08, 0.48), {
		Name = "SabreCrossguard",
		Color = gold,
		Material = Enum.Material.Metal,
	})
	P.AddBall(folder, beltTarget, hiltCF * CFrame.new(0, 0.30, 0), 0.16, {
		Name = "SabrePommelStar",
		Color = cream,
		Material = Enum.Material.Neon,
	})

	-- Hussar Chest Frogging Cords + Royal Crimson Sash + 8-Point North Star Medal
	local frontZ = -(coatSize.Z * 0.5 + 0.05)
	for i = -1, 1 do
		P.AddBlock(folder, rig.UpperTorso, CFrame.new(0, i * 0.28 + 0.06, frontZ - 0.02), Vector3.new(coatSize.X * 0.62, 0.07, 0.06), {
			Name = "AdmiralHussarCord",
			Color = cream,
			Material = Enum.Material.Neon,
		})
	end

	P.AddBlock(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.02, frontZ - 0.04) * CFrame.Angles(0, 0, math.rad(-32)),
		Vector3.new(0.34, coatSize.Y * 1.12, 0.07),
		{
			Name = "CaptainRoyalSash",
			Color = crimson,
			Material = Enum.Material.Fabric,
		}
	)

	local medalCF = CFrame.new(coatSize.X * 0.26, coatSize.Y * 0.24, frontZ - 0.08)
	for _, ang in ipairs({ 0, 45 }) do
		P.AddBlock(folder, rig.UpperTorso, medalCF * CFrame.Angles(0, 0, math.rad(ang)), Vector3.new(0.28, 0.28, 0.06), {
			Name = "CaptainNorthStarRay",
			Color = cream,
			Material = Enum.Material.Neon,
		})
	end
	P.AddCylinderZ(folder, rig.UpperTorso, medalCF * CFrame.new(0, 0, -0.03), 0.06, 0.16, {
		Name = "CaptainMedalCenter",
		Color = crimson,
		Material = Enum.Material.Neon,
	})

	-- Pleated 3-Panel Royal Crimson & Gold Half-Cape
	P.BuildDrapedCape(folder, rig, coatSize, crimson, gold, Enum.Material.Fabric, Enum.Material.Metal, 0)

	-- Sculpted Naval Sleigh Admiral Peaked Officer Cap with Winged Star Cockade
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.04
	local capDiam = math.max(1.52, math.max(hSize.X, hSize.Z) + 0.30)

	-- Glossy curved visor
	P.AddEllipsoid(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.02, -(capDiam * 0.34)) * CFrame.Angles(math.rad(12), 0, 0),
		Vector3.new(capDiam * 0.92, 0.14, 0.72),
		{
			Name = "AdmiralCapVisor",
			Color = Color3.fromRGB(20, 22, 32),
			Material = Enum.Material.SmoothPlastic,
			Reflectance = 0.15,
		}
	)
	-- Gold band + flared navy officer crown
	P.AddCylinderY(folder, rig.Head, CFrame.new(0, baseY + 0.14, 0), 0.22, capDiam, {
		Name = "AdmiralCapGoldBand",
		Color = gold,
		Material = Enum.Material.Metal,
	})
	P.AddCylinderY(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.40, -0.04) * CFrame.Angles(math.rad(7), 0, 0),
		0.36,
		capDiam + 0.22,
		{
			Name = "AdmiralCapFlaredCrown",
			Color = navy,
			Material = Enum.Material.Fabric,
		}
	)
	P.AddCylinderY(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.58, -0.05) * CFrame.Angles(math.rad(7), 0, 0),
		0.08,
		capDiam + 0.26,
		{
			Name = "AdmiralCapCrownPiping",
			Color = gold,
			Material = Enum.Material.Metal,
		}
	)
	-- Front Winged Star Cockade
	local cockadeCF = CFrame.new(0, baseY + 0.36, -(capDiam * 0.5 + 0.12))
	for _, ang in ipairs({ 0, 45 }) do
		P.AddBlock(folder, rig.Head, cockadeCF * CFrame.Angles(0, 0, math.rad(ang)), Vector3.new(0.28, 0.28, 0.08), {
			Name = "CapCockadeStar",
			Color = cream,
			Material = Enum.Material.Neon,
		})
	end

	return coat
end

--============================================================================
-- 5. Frostbite Krampus Armor
--============================================================================
CandySkinBuilders.FrostbiteKrampus = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local obsidian = skinDef.TorsoColor or Color3.fromRGB(36, 52, 82)
	local darkIron = skinDef.SecondaryColor or Color3.fromRGB(22, 28, 42)
	local ice = skinDef.TrimColor or Color3.fromRGB(125, 230, 255)
	local deepIce = Color3.fromRGB(68, 175, 235)

	local coat, coatSize = P.BuildArmoredCuirass(folder, rig, {
		BaseColor = darkIron,
		BaseMaterial = Enum.Material.Slate,
		PlateColor = obsidian,
		PlateMaterial = Enum.Material.Metal,
		TrimColor = ice,
		TrimMaterial = Enum.Material.Neon,
	})

	P.BuildLayeredPauldrons(folder, rig, darkIron, ice, Enum.Material.Metal, Enum.Material.Ice)

	-- Tri-Spire Glacial Ice Crystal Clusters erupting from each pauldron
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			local spikes = {
				{ Off = Vector3.new(entry.Side * 0.30, aSize.Y * 0.68, 0), RotZ = -entry.Side * 26, RotX = 0, H = 0.86, W = 0.26 },
				{ Off = Vector3.new(entry.Side * 0.22, aSize.Y * 0.56, -0.22), RotZ = -entry.Side * 34, RotX = 18, H = 0.62, W = 0.20 },
				{ Off = Vector3.new(entry.Side * 0.22, aSize.Y * 0.56, 0.22), RotZ = -entry.Side * 34, RotX = -18, H = 0.62, W = 0.20 },
			}
			for idx, sp in ipairs(spikes) do
				P.AddWedge(
					folder,
					entry.Part,
					CFrame.new(sp.Off) * CFrame.Angles(math.rad(sp.RotX), 0, math.rad(sp.RotZ)),
					Vector3.new(sp.W, sp.H, sp.W),
					{
						Name = "KrampusGlacialSpike_" .. tostring(idx),
						Color = if idx == 1 then ice else deepIce,
						Material = if idx == 1 then Enum.Material.Neon else Enum.Material.Ice,
						Transparency = if idx == 1 then 0.08 else 0.18,
					}
				)
			end
		end
	end

	P.BuildFullSleeves(folder, rig, {
		UpperColor = obsidian,
		UpperMaterial = Enum.Material.Metal,
		LowerColor = darkIron,
		LowerMaterial = Enum.Material.Metal,
		CuffColor = ice,
		CuffMaterial = Enum.Material.Ice,
		GloveColor = darkIron,
		GloveMaterial = Enum.Material.Slate,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = obsidian,
		PantMaterial = Enum.Material.Metal,
		KneeColor = ice,
		KneeMaterial = Enum.Material.Neon,
		BootColor = skinDef.BootColor or darkIron,
		BootMaterial = Enum.Material.Metal,
		CuffColor = ice,
		CuffMaterial = Enum.Material.Ice,
		BuckleColor = ice,
	})

	P.BuildOrnateBelt(folder, rig, darkIron, ice, Enum.Material.Metal, Enum.Material.Neon)

	-- Glowing Sub-Zero Frost Heart Core + Curved Runic Rib-Cage + Crossed Chains
	local frontZ = -(coatSize.Z * 0.5 + 0.08)
	P.AddBlock(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.14, frontZ - 0.02) * CFrame.Angles(0, 0, math.rad(45)),
		Vector3.new(0.46, 0.46, 0.12),
		{
			Name = "KrampusFrostHeartCore",
			Color = ice,
			Material = Enum.Material.Neon,
		}
	)
	for i = -1, 1 do
		for _, side in ipairs({ -1, 1 }) do
			P.AddBlock(
				folder,
				rig.UpperTorso,
				CFrame.new(side * 0.38, i * 0.28 + 0.08, frontZ - 0.03) * CFrame.Angles(0, side * math.rad(14), side * math.rad(8)),
				Vector3.new(0.56, 0.11, 0.09),
				{
					Name = "KrampusFrostRib",
					Color = if i == 0 then ice else deepIce,
					Material = Enum.Material.Neon,
				}
			)
		end
	end
	for _, ang in ipairs({ -36, 36 }) do
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(0, 0.02, frontZ - 0.05) * CFrame.Angles(0, 0, math.rad(ang)),
			Vector3.new(0.14, coatSize.Y * 1.06, 0.07),
			{
				Name = "KrampusTorsoChain",
				Color = Color3.fromRGB(145, 168, 195),
				Material = Enum.Material.Metal,
			}
		)
	end

	-- Jagged Glacial Dorsal Spines & Chained Krampus Ring on Back
	local backZ = coatSize.Z * 0.5 + 0.14
	P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, 0.08, backZ + 0.06), 0.12, 0.92, {
		Name = "KrampusBackShackleRing",
		Color = darkIron,
		Material = Enum.Material.Metal,
	})
	for i = -1, 1 do
		P.AddWedge(
			folder,
			rig.UpperTorso,
			CFrame.new(0, i * 0.42 + 0.08, backZ + 0.22) * CFrame.Angles(math.rad(-20), math.pi, 0),
			Vector3.new(0.20, 0.48, 0.34),
			{
				Name = "KrampusDorsalIceSpine",
				Color = ice,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Frostbite Brow Diadem + 4-Segment Swept Spiral Krampus Horns
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.02
	local browZ = -(hSize.Z * 0.5 + 0.08)

	P.AddBlock(folder, rig.Head, CFrame.new(0, baseY - 0.08, browZ), Vector3.new(hSize.X * 0.92, 0.18, 0.14), {
		Name = "KrampusBrowCrown",
		Color = darkIron,
		Material = Enum.Material.Metal,
	})
	P.AddWedge(folder, rig.Head, CFrame.new(0, baseY + 0.12, browZ - 0.02), Vector3.new(0.22, 0.36, 0.14), {
		Name = "KrampusCenterIceGem",
		Color = ice,
		Material = Enum.Material.Neon,
	})

	for _, side in ipairs({ -1, 1 }) do
		local hornSegments = {
			{ Pos = Vector3.new(side * (hSize.X * 0.44), baseY + 0.16, 0.02), Rot = Vector3.new(-16, 0, -side * 34), D = 0.34, H = 0.46, Col = darkIron, Mat = Enum.Material.Slate },
			{ Pos = Vector3.new(side * (hSize.X * 0.68), baseY + 0.48, 0.14), Rot = Vector3.new(-34, side * 12, -side * 22), D = 0.28, H = 0.48, Col = obsidian, Mat = Enum.Material.Slate },
			{ Pos = Vector3.new(side * (hSize.X * 0.78), baseY + 0.84, 0.34), Rot = Vector3.new(-18, side * 20, side * 8), D = 0.22, H = 0.46, Col = deepIce, Mat = Enum.Material.Ice },
		}
		for idx, seg in ipairs(hornSegments) do
			P.AddCylinderY(
				folder,
				rig.Head,
				CFrame.new(seg.Pos) * CFrame.Angles(math.rad(seg.Rot.X), math.rad(seg.Rot.Y), math.rad(seg.Rot.Z)),
				seg.H,
				seg.D,
				{
					Name = "KrampusHornSeg_" .. tostring(idx),
					Color = seg.Col,
					Material = seg.Mat,
				}
			)
		end
		P.AddWedge(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.72), baseY + 1.20, 0.42)
				* CFrame.Angles(math.rad(8), side * math.rad(16), side * math.rad(20)),
			Vector3.new(0.18, 0.48, 0.18),
			{
				Name = "KrampusHornFrostTip",
				Color = ice,
				Material = Enum.Material.Neon,
			}
		)
	end

	return coat
end

return CandySkinBuilders
