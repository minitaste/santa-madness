--!strict
--[[
	PremiumSkinBuilders.luau
	Bespoke 3D procedural outfit builders for the 6 Robux & VIP exclusive mythic skins:
	6. AuroraCrystal ("Aurora Crystal Armor")
	7. CandyCaneMonarch ("Candy Cane Monarch")
	8. CyberSanta2099 ("Cyber Santa 2099")
	9. ShadowGrinchPhantom ("Shadow Grinch Phantom")
	10. InfernoChimneyDemon ("Inferno Chimney Demon")
	11. CelestialStarlight ("Celestial Starlight Santa" - VIP Pass)
]]

local Types = require(script.Parent.Parent.Types)
local P = require(script.Parent.OutfitPrimitives)

type RigParts = P.RigParts

local PremiumSkinBuilders: { [string]: P.OutfitStyleBuilder } = {}

--============================================================================
-- 6. Aurora Crystal Armor
--============================================================================
PremiumSkinBuilders.AuroraCrystal = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local teal = skinDef.TorsoColor or Color3.fromRGB(42, 178, 198)
	local violet = skinDef.SecondaryColor or Color3.fromRGB(92, 68, 195)
	local auroraPink = skinDef.TrimColor or Color3.fromRGB(205, 130, 255)
	local cyanGlow = Color3.fromRGB(115, 255, 225)

	local coat, coatSize = P.BuildArmoredCuirass(folder, rig, {
		BaseColor = violet,
		BaseMaterial = Enum.Material.Ice,
		BaseTransparency = 0.14,
		PlateColor = teal,
		PlateMaterial = Enum.Material.Glass,
		PlateTransparency = 0.18,
		TrimColor = cyanGlow,
		TrimMaterial = Enum.Material.Neon,
	})

	P.BuildLayeredPauldrons(folder, rig, teal, cyanGlow, Enum.Material.Glass, Enum.Material.Neon, 0.18)

	-- Levitating Tri-Shard Prismatic Crystal Halos above each shoulder
	local shardPalette = { cyanGlow, auroraPink, Color3.fromRGB(120, 205, 255) }
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			for idx = 1, 3 do
				local zOff = (idx - 2) * 0.28
				local yOff = aSize.Y * (0.72 + (if idx == 2 then 0.14 else 0))
				local shardCF = CFrame.new(entry.Side * 0.44, yOff, zOff)
					* CFrame.Angles(math.rad((idx - 2) * 16), 0, -entry.Side * math.rad(24))
				P.AddWedge(folder, entry.Part, shardCF, Vector3.new(0.18, 0.56, 0.22), {
					Name = "AuroraFloatingShard_" .. tostring(idx),
					Color = shardPalette[idx],
					Material = Enum.Material.Neon,
				})
			end
		end
	end

	P.BuildFullSleeves(folder, rig, {
		UpperColor = violet,
		UpperMaterial = Enum.Material.Ice,
		LowerColor = teal,
		LowerMaterial = Enum.Material.Glass,
		CuffColor = cyanGlow,
		CuffMaterial = Enum.Material.Neon,
		GloveColor = violet,
		GloveMaterial = Enum.Material.Ice,
		Transparency = 0.15,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = violet,
		PantMaterial = Enum.Material.Ice,
		KneeColor = cyanGlow,
		KneeMaterial = Enum.Material.Neon,
		BootColor = skinDef.BootColor or teal,
		BootMaterial = Enum.Material.Ice,
		CuffColor = auroraPink,
		CuffMaterial = Enum.Material.Neon,
		BuckleColor = cyanGlow,
		Transparency = 0.12,
	})

	P.BuildOrnateBelt(folder, rig, violet, cyanGlow, Enum.Material.Ice, Enum.Material.Neon)

	-- Multi-Layered Prismatic Star-Crystal Core on Chest
	local frontZ = -(coatSize.Z * 0.5 + 0.09)
	P.AddBlock(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.14, frontZ) * CFrame.Angles(0, 0, math.rad(45)),
		Vector3.new(0.62, 0.62, 0.10),
		{
			Name = "AuroraOuterPrism",
			Color = auroraPink,
			Material = Enum.Material.Glass,
			Transparency = 0.15,
		}
	)
	P.AddBlock(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.14, frontZ - 0.04) * CFrame.Angles(0, 0, math.rad(45)),
		Vector3.new(0.38, 0.38, 0.12),
		{
			Name = "AuroraInnerCore",
			Color = cyanGlow,
			Material = Enum.Material.Neon,
		}
	)

	-- Sweeping Borealis Energy Ribbon Wings + ForceField Cape
	P.BuildDrapedCape(folder, rig, coatSize, auroraPink, cyanGlow, Enum.Material.ForceField, Enum.Material.Neon, 0.22)
	local wingBackZ = coatSize.Z * 0.5 + 0.18
	for _, side in ipairs({ -1, 1 }) do
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.92, 0.42, wingBackZ + 0.16)
				* CFrame.Angles(math.rad(12), -side * math.rad(22), -side * math.rad(34)),
			Vector3.new(1.35, 0.24, 0.08),
			{
				Name = "AuroraUpperWingRibbon",
				Color = cyanGlow,
				Material = Enum.Material.Neon,
				Transparency = 0.15,
			}
		)
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.78, 0.04, wingBackZ + 0.20)
				* CFrame.Angles(math.rad(14), -side * math.rad(18), -side * math.rad(16)),
			Vector3.new(1.10, 0.20, 0.08),
			{
				Name = "AuroraLowerWingRibbon",
				Color = auroraPink,
				Material = Enum.Material.Neon,
				Transparency = 0.2,
			}
		)
	end

	-- 7-Spire Faceted Borealis Crystal Diadem Crown
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.06
	local crownDiam = math.max(1.46, math.max(hSize.X, hSize.Z) + 0.24)
	P.AddCylinderY(folder, rig.Head, CFrame.new(0, baseY + 0.08, 0), 0.22, crownDiam, {
		Name = "AuroraCrownCirclet",
		Color = teal,
		Material = Enum.Material.Ice,
		Transparency = 0.12,
	})
	for idx = -3, 3 do
		local ang = math.rad(idx * 26)
		local radius = crownDiam * 0.48
		local spireH = 0.62 - math.abs(idx) * 0.09
		local sx = math.sin(ang) * radius
		local sz = -math.cos(ang) * radius
		P.AddWedge(
			folder,
			rig.Head,
			CFrame.new(sx, baseY + 0.18 + spireH * 0.5, sz) * CFrame.Angles(0, -ang, 0),
			Vector3.new(0.16, spireH, 0.16),
			{
				Name = "AuroraCrownSpire_" .. tostring(idx),
				Color = if idx % 2 == 0 then cyanGlow else auroraPink,
				Material = Enum.Material.Neon,
			}
		)
	end

	return coat
end

--============================================================================
-- 7. Candy Cane Monarch
--============================================================================
PremiumSkinBuilders.CandyCaneMonarch = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local candyRed = skinDef.TorsoColor or Color3.fromRGB(230, 42, 68)
	local sugarPink = skinDef.SecondaryColor or Color3.fromRGB(255, 145, 175)
	local snowWhite = skinDef.TrimColor or Color3.fromRGB(255, 250, 252)
	local gold = Color3.fromRGB(255, 215, 80)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = candyRed,
		CoatMaterial = Enum.Material.SmoothPlastic,
		VestColor = sugarPink,
		LapelColor = snowWhite,
		LapelMaterial = Enum.Material.SmoothPlastic,
		HemTrimColor = snowWhite,
		HemTrimMaterial = Enum.Material.Neon,
		SplitFrontSkirt = true,
	})

	-- Royal Ermine Collar + Sugar-Gem Studs
	P.BuildPlushCollar(folder, rig, coatSize, snowWhite, Enum.Material.Fabric)
	P.BuildLayeredPauldrons(folder, rig, snowWhite, candyRed, Enum.Material.SmoothPlastic, Enum.Material.Neon)

	P.BuildFullSleeves(folder, rig, {
		UpperColor = snowWhite,
		UpperMaterial = Enum.Material.SmoothPlastic,
		LowerColor = candyRed,
		LowerMaterial = Enum.Material.SmoothPlastic,
		CuffColor = sugarPink,
		CuffMaterial = Enum.Material.Neon,
		GloveColor = snowWhite,
		GloveMaterial = Enum.Material.Fabric,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = snowWhite,
		PantMaterial = Enum.Material.SmoothPlastic,
		KneeColor = sugarPink,
		KneeMaterial = Enum.Material.Neon,
		BootColor = skinDef.BootColor or candyRed,
		BootMaterial = Enum.Material.SmoothPlastic,
		CuffColor = snowWhite,
		CuffMaterial = Enum.Material.Fabric,
		BuckleColor = gold,
	})

	local beltTarget, beltY, beltSize =
		P.BuildOrnateBelt(folder, rig, snowWhite, candyRed, Enum.Material.SmoothPlastic, Enum.Material.Neon)

	-- Giant 3D Striped Peppermint Swirl Medallion on Royal Belt
	P.BuildPeppermintWheel(
		folder,
		beltTarget,
		CFrame.new(0, beltY, -(beltSize.Z * 0.5 + 0.08)),
		0.66,
		0.12,
		candyRed,
		snowWhite,
		true
	)

	-- Peppermint Ribbons + Heart-Jewel Royal Brooch on Chest
	local frontZ = -(coatSize.Z * 0.5 + 0.05)
	for _, side in ipairs({ -1, 1 }) do
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.46, 0.02, frontZ - 0.02) * CFrame.Angles(0, 0, side * math.rad(20)),
			Vector3.new(0.18, coatSize.Y * 0.90, 0.06),
			{
				Name = "MonarchPeppermintRibbon",
				Color = snowWhite,
				Material = Enum.Material.SmoothPlastic,
			}
		)
	end
	P.BuildPeppermintWheel(
		folder,
		rig.UpperTorso,
		CFrame.new(0, coatSize.Y * 0.22, frontZ - 0.06),
		0.42,
		0.08,
		candyRed,
		snowWhite,
		true
	)

	-- Royal Monarch Mantle Cape + Twin Crossed Candy-Cane Scepters on Back
	P.BuildDrapedCape(folder, rig, coatSize, candyRed, snowWhite, Enum.Material.Fabric, Enum.Material.Neon, 0)
	local backScepterZ = coatSize.Z * 0.5 + 0.24
	for _, side in ipairs({ -1, 1 }) do
		P.BuildCandyCane(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.14, 0.14, backScepterZ) * CFrame.Angles(0, if side == -1 then math.pi else 0, side * math.rad(28)),
			0.95,
			candyRed,
			snowWhite
		)
	end

	-- Grand Sugar-Crystal & Peppermint Sovereign Crown
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.06
	local crownDiam = math.max(1.48, math.max(hSize.X, hSize.Z) + 0.26)

	P.AddCylinderY(folder, rig.Head, CFrame.new(0, baseY + 0.12, 0), 0.26, crownDiam, {
		Name = "MonarchCrownBand",
		Color = snowWhite,
		Material = Enum.Material.SmoothPlastic,
	})
	P.AddCylinderY(folder, rig.Head, CFrame.new(0, baseY + 0.01, 0), 0.08, crownDiam + 0.08, {
		Name = "MonarchCrownGoldRim",
		Color = gold,
		Material = Enum.Material.Metal,
	})

	for i = 0, 5 do
		local ang = math.rad(i * 60)
		local r = crownDiam * 0.47
		local px = math.sin(ang) * r
		local pz = -math.cos(ang) * r
		local isFront = (i == 0)
		P.AddWedge(
			folder,
			rig.Head,
			CFrame.new(px, baseY + (if isFront then 0.46 else 0.38), pz) * CFrame.Angles(0, -ang, 0),
			Vector3.new(0.22, if isFront then 0.46 else 0.30, 0.16),
			{
				Name = "MonarchCrownPoint_" .. tostring(i),
				Color = if i % 2 == 0 then candyRed else sugarPink,
				Material = Enum.Material.Neon,
			}
		)
		P.AddBall(folder, rig.Head, CFrame.new(px, baseY + (if isFront then 0.72 else 0.56), pz), 0.14, {
			Name = "MonarchCrownSugarPearl",
			Color = snowWhite,
			Material = Enum.Material.Neon,
		})
	end
	P.BuildPeppermintWheel(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.24, -(crownDiam * 0.5 + 0.04)),
		0.36,
		0.08,
		candyRed,
		snowWhite,
		true
	)

	return coat
end

--============================================================================
-- 8. Cyber Santa 2099
--============================================================================
PremiumSkinBuilders.CyberSanta2099 = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local carbon = skinDef.TorsoColor or Color3.fromRGB(28, 32, 40)
	local darkSteel = Color3.fromRGB(44, 50, 62)
	local crimsonNeon = skinDef.SecondaryColor or Color3.fromRGB(240, 42, 68)
	local cyanNeon = skinDef.TrimColor or Color3.fromRGB(70, 235, 255)

	local coat, coatSize = P.BuildArmoredCuirass(folder, rig, {
		BaseColor = carbon,
		BaseMaterial = Enum.Material.Metal,
		PlateColor = darkSteel,
		PlateMaterial = Enum.Material.Metal,
		TrimColor = cyanNeon,
		TrimMaterial = Enum.Material.Neon,
	})

	P.BuildLayeredPauldrons(folder, rig, carbon, cyanNeon, Enum.Material.Metal, Enum.Material.Neon)

	-- Angled Crimson-Neon Mecha V-Fin Aerials on Pauldrons
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			P.AddWedge(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.34, aSize.Y * 0.62, 0.08)
					* CFrame.Angles(math.rad(-14), 0, -entry.Side * math.rad(34)),
				Vector3.new(0.14, 0.68, 0.36),
				{
					Name = "CyberShoulderFin",
					Color = crimsonNeon,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	P.BuildFullSleeves(folder, rig, {
		UpperColor = carbon,
		UpperMaterial = Enum.Material.Metal,
		LowerColor = darkSteel,
		LowerMaterial = Enum.Material.Metal,
		CuffColor = cyanNeon,
		CuffMaterial = Enum.Material.Neon,
		GloveColor = carbon,
		GloveMaterial = Enum.Material.Metal,
	})

	-- Translucent Cyan Holo-Blade / Data Projector on Right Forearm
	if rig.RightLowerArm then
		local ra = rig.RightLowerArm
		P.AddWedge(
			folder,
			ra,
			CFrame.new(ra.Size.X * 0.5 + 0.14, -0.04, -0.06) * CFrame.Angles(math.rad(180), 0, 0),
			Vector3.new(0.08, 0.72, 0.28),
			{
				Name = "CyberForearmHoloBlade",
				Color = cyanNeon,
				Material = Enum.Material.Neon,
				Transparency = 0.25,
			}
		)
	end

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = carbon,
		PantMaterial = Enum.Material.Metal,
		KneeColor = crimsonNeon,
		KneeMaterial = Enum.Material.Neon,
		BootColor = skinDef.BootColor or darkSteel,
		BootMaterial = Enum.Material.Metal,
		CuffColor = cyanNeon,
		CuffMaterial = Enum.Material.Neon,
		BuckleColor = crimsonNeon,
	})

	P.BuildOrnateBelt(folder, rig, carbon, crimsonNeon, Enum.Material.Metal, Enum.Material.Neon)

	-- Multi-Ringed Cyan Arc-Reactor Turbine Core + Crimson Tron Conduits on Chest
	local frontZ = -(coatSize.Z * 0.5 + 0.09)
	P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, 0.16, frontZ), 0.10, 0.58, {
		Name = "CyberReactorHousing",
		Color = carbon,
		Material = Enum.Material.Metal,
	})
	P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, 0.16, frontZ - 0.04), 0.08, 0.44, {
		Name = "CyberReactorOuterRing",
		Color = cyanNeon,
		Material = Enum.Material.Neon,
	})
	P.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(0, 0.16, frontZ - 0.07), 0.08, 0.22, {
		Name = "CyberReactorInnerHub",
		Color = Color3.fromRGB(225, 252, 255),
		Material = Enum.Material.Neon,
	})
	for _, side in ipairs({ -1, 1 }) do
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.52, 0.06, frontZ + 0.02) * CFrame.Angles(0, 0, side * math.rad(10)),
			Vector3.new(0.10, coatSize.Y * 0.82, 0.08),
			{
				Name = "CyberCrimsonConduit",
				Color = crimsonNeon,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Quad-Winged Cyber Sleigh Thruster Jetpack + Live Plasma Exhaust
	local packZ = coatSize.Z * 0.5 + 0.26
	P.AddBlock(folder, rig.UpperTorso, CFrame.new(0, 0.10, packZ - 0.08), Vector3.new(0.96, 0.88, 0.28), {
		Name = "CyberJetpackSpine",
		Color = darkSteel,
		Material = Enum.Material.Metal,
	})

	for _, side in ipairs({ -1, 1 }) do
		local podX = side * 0.46
		P.AddCylinderY(
			folder,
			rig.UpperTorso,
			CFrame.new(podX, 0.06, packZ + 0.06) * CFrame.Angles(math.rad(8), 0, -side * math.rad(6)),
			coatSize.Y * 0.88,
			0.48,
			{
				Name = "CyberThrusterPod",
				Color = carbon,
				Material = Enum.Material.Metal,
			}
		)
		local nozzle = P.AddCylinderY(
			folder,
			rig.UpperTorso,
			CFrame.new(podX * 1.06, -coatSize.Y * 0.42, packZ + 0.12) * CFrame.Angles(math.rad(8), 0, -side * math.rad(6)),
			0.18,
			0.38,
			{
				Name = "CyberThrusterPlasmaNozzle",
				Color = cyanNeon,
				Material = Enum.Material.Neon,
			}
		)

		-- Subtle live plasma thruster exhaust emitter
		local exhaust = Instance.new("ParticleEmitter")
		exhaust.Name = "CyberJetpackExhaust"
		exhaust.Color = ColorSequence.new(cyanNeon, crimsonNeon)
		exhaust.LightEmission = 0.95
		exhaust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(1, 0),
		})
		exhaust.Lifetime = NumberRange.new(0.18, 0.32)
		exhaust.Rate = 18
		exhaust.Speed = NumberRange.new(3.5, 6.0)
		exhaust.EmissionDirection = Enum.NormalId.Left -- local -X of Y-cylinder points downward!
		exhaust.Parent = nozzle

		-- Upper & Lower swept energy stabilizer wings
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 1.02, 0.36, packZ + 0.10) * CFrame.Angles(0, -side * math.rad(18), -side * math.rad(28)),
			Vector3.new(1.10, 0.18, 0.08),
			{
				Name = "CyberUpperStabilizerWing",
				Color = crimsonNeon,
				Material = Enum.Material.Neon,
			}
		)
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * 0.88, -0.16, packZ + 0.12) * CFrame.Angles(0, -side * math.rad(14), side * math.rad(18)),
			Vector3.new(0.84, 0.14, 0.08),
			{
				Name = "CyberLowerStabilizerWing",
				Color = cyanNeon,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Panoramic Holographic HUD Visor + Cyber Comms Pods + Cyber-Santa Cap
	local hSize = rig.HeadSize
	local visorZ = -(hSize.Z * 0.5 + 0.12)
	P.AddEllipsoid(
		folder,
		rig.Head,
		CFrame.new(0, rig.Head.Size.Y * 0.08, visorZ),
		Vector3.new(hSize.X + 0.26, 0.34, 0.22),
		{
			Name = "CyberHoloVisor",
			Color = cyanNeon,
			Material = Enum.Material.Neon,
			Transparency = 0.28,
		}
	)
	for _, side in ipairs({ -1, 1 }) do
		P.AddCylinderX(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.54), rig.Head.Size.Y * 0.08, 0),
			0.18,
			0.42,
			{
				Name = "CyberEarCommsPod",
				Color = carbon,
				Material = Enum.Material.Metal,
			}
		)
		P.AddCylinderX(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.58), rig.Head.Size.Y * 0.08, 0),
			0.14,
			0.24,
			{
				Name = "CyberEarCommsRing",
				Color = crimsonNeon,
				Material = Enum.Material.Neon,
			}
		)
	end

	P.BuildCurvedFestiveHat(folder, rig, carbon, crimsonNeon, Enum.Material.Neon, false)
	return coat
end

--============================================================================
-- 9. Shadow Grinch Phantom
--============================================================================
PremiumSkinBuilders.ShadowGrinchPhantom = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local obsidian = skinDef.TorsoColor or Color3.fromRGB(20, 26, 24)
	local darkSlate = Color3.fromRGB(32, 42, 38)
	local emerald = skinDef.SecondaryColor or Color3.fromRGB(34, 98, 52)
	local toxic = skinDef.TrimColor or Color3.fromRGB(95, 255, 120)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = obsidian,
		CoatMaterial = Enum.Material.Fabric,
		VestColor = emerald,
		LapelColor = darkSlate,
		LapelMaterial = Enum.Material.Slate,
		HemTrimColor = toxic,
		HemTrimMaterial = Enum.Material.Neon,
		SplitFrontSkirt = true,
	})

	P.BuildPlushCollar(folder, rig, coatSize, darkSlate, Enum.Material.Slate)
	P.BuildLayeredPauldrons(folder, rig, darkSlate, toxic, Enum.Material.Slate, Enum.Material.Neon)

	-- Floating Spectral Shackle Rings & Wisp Orbs above each shoulder
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			local orbCF = CFrame.new(entry.Side * 0.42, aSize.Y * 0.68, 0)
			P.AddBall(folder, entry.Part, orbCF, 0.28, {
				Name = "PhantomWispOrb",
				Color = toxic,
				Material = Enum.Material.Neon,
			})
			P.AddCylinderY(
				folder,
				entry.Part,
				orbCF * CFrame.Angles(math.rad(24), 0, -entry.Side * math.rad(28)),
				0.08,
				0.54,
				{
					Name = "PhantomShackleHalo",
					Color = darkSlate,
					Material = Enum.Material.Metal,
				}
			)
		end
	end

	P.BuildFullSleeves(folder, rig, {
		UpperColor = obsidian,
		UpperMaterial = Enum.Material.Fabric,
		LowerColor = darkSlate,
		LowerMaterial = Enum.Material.Slate,
		CuffColor = toxic,
		CuffMaterial = Enum.Material.Neon,
		GloveColor = obsidian,
		GloveMaterial = Enum.Material.Slate,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = obsidian,
		PantMaterial = Enum.Material.Fabric,
		KneeColor = toxic,
		KneeMaterial = Enum.Material.Neon,
		BootColor = skinDef.BootColor or darkSlate,
		BootMaterial = Enum.Material.Slate,
		CuffColor = emerald,
		CuffMaterial = Enum.Material.Neon,
		BuckleColor = toxic,
	})

	local beltTarget, beltY, beltSize =
		P.BuildOrnateBelt(folder, rig, darkSlate, toxic, Enum.Material.Metal, Enum.Material.Neon)

	-- Hanging Spectral Soul-Lantern at right hip
	local lanternCF = CFrame.new(beltSize.X * 0.52, beltY - 0.30, -0.08)
	P.AddCylinderY(folder, beltTarget, lanternCF * CFrame.new(0, 0.22, 0), 0.10, 0.34, {
		Name = "SoulLanternCap",
		Color = darkSlate,
		Material = Enum.Material.Metal,
	})
	P.AddCylinderY(folder, beltTarget, lanternCF, 0.34, 0.26, {
		Name = "SoulLanternFlameCore",
		Color = toxic,
		Material = Enum.Material.Neon,
		Transparency = 0.12,
	})
	P.AddCylinderY(folder, beltTarget, lanternCF * CFrame.new(0, -0.20, 0), 0.08, 0.32, {
		Name = "SoulLanternBase",
		Color = darkSlate,
		Material = Enum.Material.Metal,
	})

	-- Pulsing Spectral Void Heart + 6 Curved Toxic Rib-Bones on Chest
	local frontZ = -(coatSize.Z * 0.5 + 0.06)
	P.AddEllipsoid(folder, rig.UpperTorso, CFrame.new(0, 0.12, frontZ - 0.03), Vector3.new(0.32, 0.42, 0.14), {
		Name = "PhantomVoidHeart",
		Color = toxic,
		Material = Enum.Material.Neon,
	})
	for i = -1, 1 do
		for _, side in ipairs({ -1, 1 }) do
			P.AddBlock(
				folder,
				rig.UpperTorso,
				CFrame.new(side * 0.36, i * 0.28 + 0.08, frontZ - 0.02)
					* CFrame.Angles(0, side * math.rad(14), -side * math.rad(10)),
				Vector3.new(0.52, 0.10, 0.08),
				{
					Name = "PhantomSpectralRib",
					Color = toxic,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	-- 5-Strip Shredded Tattered Wraith Cloak on Back
	local backZ = coatSize.Z * 0.5 + 0.16
	for idx = -2, 2 do
		local stripLen = coatSize.Y * (1.62 - math.abs(idx) * 0.14)
		local xOff = idx * (coatSize.X * 0.22)
		local stripCF = CFrame.new(xOff, -stripLen * 0.26, backZ + 0.24)
			* CFrame.Angles(math.rad(15 + (idx % 2) * 3), math.rad(-idx * 6), math.rad(-idx * 5))
		P.AddBlock(folder, rig.UpperTorso, stripCF, Vector3.new(0.34, stripLen, 0.08), {
			Name = "PhantomTatteredStrip_" .. tostring(idx),
			Color = if idx % 2 == 0 then obsidian else emerald,
			Material = Enum.Material.Fabric,
			Transparency = 0.08,
		})
		P.AddWedge(
			folder,
			rig.UpperTorso,
			stripCF * CFrame.new(0, -stripLen * 0.5 - 0.16, 0) * CFrame.Angles(math.pi, 0, 0),
			Vector3.new(0.34, 0.34, 0.08),
			{
				Name = "PhantomTatteredTip_" .. tostring(idx),
				Color = toxic,
				Material = Enum.Material.Neon,
				Transparency = 0.18,
			}
		)
	end

	-- Jagged Obsidian & Toxic-Emerald Wraith Crown
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.04
	local crownDiam = math.max(1.48, math.max(hSize.X, hSize.Z) + 0.26)

	P.AddCylinderY(folder, rig.Head, CFrame.new(0, baseY + 0.10, 0), 0.24, crownDiam, {
		Name = "PhantomWraithBand",
		Color = darkSlate,
		Material = Enum.Material.Slate,
	})
	for idx = -2, 2 do
		local ang = math.rad(idx * 34)
		local r = crownDiam * 0.48
		local spireH = 0.68 - math.abs(idx) * 0.12
		P.AddWedge(
			folder,
			rig.Head,
			CFrame.new(math.sin(ang) * r, baseY + 0.18 + spireH * 0.5, -math.cos(ang) * r)
				* CFrame.Angles(math.rad(-8), -ang, 0),
			Vector3.new(0.18, spireH, 0.18),
			{
				Name = "PhantomCrownSpire_" .. tostring(idx),
				Color = if idx == 0 or math.abs(idx) == 2 then toxic else darkSlate,
				Material = if idx == 0 or math.abs(idx) == 2 then Enum.Material.Neon else Enum.Material.Slate,
			}
		)
	end

	return coat
end

--============================================================================
-- 10. Inferno Chimney Demon
--============================================================================
PremiumSkinBuilders.InfernoChimneyDemon = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local sootIron = skinDef.TorsoColor or Color3.fromRGB(34, 24, 26)
	local charredBrick = Color3.fromRGB(78, 32, 28)
	local magmaRed = skinDef.SecondaryColor or Color3.fromRGB(195, 48, 20)
	local ember = skinDef.TrimColor or Color3.fromRGB(255, 135, 35)
	local whiteHot = Color3.fromRGB(255, 225, 95)

	local coat, coatSize = P.BuildArmoredCuirass(folder, rig, {
		BaseColor = sootIron,
		BaseMaterial = Enum.Material.Basalt,
		PlateColor = charredBrick,
		PlateMaterial = Enum.Material.Basalt,
		TrimColor = ember,
		TrimMaterial = Enum.Material.Neon,
	})

	P.BuildLayeredPauldrons(folder, rig, sootIron, ember, Enum.Material.Basalt, Enum.Material.Neon)

	-- Jagged Molten Shoulder Spikes
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			P.AddWedge(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.32, aSize.Y * 0.66, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(26)),
				Vector3.new(0.24, 0.72, 0.26),
				{
					Name = "InfernoPauldronSpike",
					Color = ember,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	P.BuildFullSleeves(folder, rig, {
		UpperColor = sootIron,
		UpperMaterial = Enum.Material.Basalt,
		LowerColor = charredBrick,
		LowerMaterial = Enum.Material.Basalt,
		CuffColor = ember,
		CuffMaterial = Enum.Material.Neon,
		GloveColor = sootIron,
		GloveMaterial = Enum.Material.Basalt,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = sootIron,
		PantMaterial = Enum.Material.Basalt,
		KneeColor = ember,
		KneeMaterial = Enum.Material.Neon,
		BootColor = skinDef.BootColor or sootIron,
		BootMaterial = Enum.Material.Basalt,
		CuffColor = ember,
		CuffMaterial = Enum.Material.Neon,
		SoleColor = magmaRed,
		BuckleColor = ember,
	})

	P.BuildOrnateBelt(folder, rig, sootIron, ember, Enum.Material.Metal, Enum.Material.Neon)

	-- Blazing Fireplace Furnace Chest Grate + Branching Magma Fissures
	local frontZ = -(coatSize.Z * 0.5 + 0.08)
	P.AddBlock(folder, rig.UpperTorso, CFrame.new(0, 0.10, frontZ), Vector3.new(0.72, 0.66, 0.08), {
		Name = "FurnaceCoreChamber",
		Color = whiteHot,
		Material = Enum.Material.Neon,
	})
	for i = -1, 1 do
		P.AddCylinderY(folder, rig.UpperTorso, CFrame.new(i * 0.22, 0.10, frontZ - 0.05), 0.70, 0.09, {
			Name = "FurnaceIronGrateBar",
			Color = sootIron,
			Material = Enum.Material.Metal,
		})
	end
	for _, ang in ipairs({ -32, 32 }) do
		P.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(0, 0.06, frontZ + 0.02) * CFrame.Angles(0, 0, math.rad(ang)),
			Vector3.new(0.12, coatSize.Y * 0.96, 0.07),
			{
				Name = "InfernoMagmaVein",
				Color = ember,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Twin Smoking Chimney-Stack Furnace Vents on Back + Smoldering Mantle Cape
	P.BuildDrapedCape(folder, rig, coatSize, magmaRed, ember, Enum.Material.Fabric, Enum.Material.Neon, 0)
	local stackZ = coatSize.Z * 0.5 + 0.24
	for _, side in ipairs({ -1, 1 }) do
		local stackCF = CFrame.new(side * 0.54, coatSize.Y * 0.44, stackZ)
			* CFrame.Angles(math.rad(-14), 0, -side * math.rad(14))
		P.AddBlock(folder, rig.UpperTorso, stackCF, Vector3.new(0.42, 0.88, 0.42), {
			Name = "InfernoChimneyStack",
			Color = charredBrick,
			Material = Enum.Material.Brick,
		})
		P.AddBlock(folder, rig.UpperTorso, stackCF * CFrame.new(0, 0.42, 0), Vector3.new(0.50, 0.14, 0.50), {
			Name = "InfernoChimneyRim",
			Color = sootIron,
			Material = Enum.Material.Basalt,
		})
		local ventCore = P.AddBlock(folder, rig.UpperTorso, stackCF * CFrame.new(0, 0.47, 0), Vector3.new(0.34, 0.08, 0.34), {
			Name = "InfernoChimneyEmberMouth",
			Color = whiteHot,
			Material = Enum.Material.Neon,
		})

		local ventSmoke = Instance.new("ParticleEmitter")
		ventSmoke.Name = "ChimneyVentSparks"
		ventSmoke.Color = ColorSequence.new(whiteHot, magmaRed)
		ventSmoke.LightEmission = 0.85
		ventSmoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.18),
			NumberSequenceKeypoint.new(1, 0),
		})
		ventSmoke.Lifetime = NumberRange.new(0.5, 0.9)
		ventSmoke.Rate = 12
		ventSmoke.Speed = NumberRange.new(2.0, 3.8)
		ventSmoke.EmissionDirection = Enum.NormalId.Top
		ventSmoke.Parent = ventCore
	end

	-- Blazing Coal Crown + Swept Volcanic Demon Horns
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.04
	local crownDiam = math.max(1.48, math.max(hSize.X, hSize.Z) + 0.26)

	P.AddCylinderY(folder, rig.Head, CFrame.new(0, baseY + 0.10, 0), 0.24, crownDiam, {
		Name = "InfernoCoalCrown",
		Color = sootIron,
		Material = Enum.Material.Basalt,
	})
	P.AddWedge(folder, rig.Head, CFrame.new(0, baseY + 0.36, -(crownDiam * 0.48)), Vector3.new(0.24, 0.42, 0.18), {
		Name = "InfernoBrowFlameGem",
		Color = whiteHot,
		Material = Enum.Material.Neon,
	})

	for _, side in ipairs({ -1, 1 }) do
		P.AddCylinderY(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.46), baseY + 0.26, 0) * CFrame.Angles(math.rad(-14), 0, -side * math.rad(28)),
			0.54,
			0.30,
			{
				Name = "InfernoDemonHornBase",
				Color = sootIron,
				Material = Enum.Material.Basalt,
			}
		)
		P.AddWedge(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.68), baseY + 0.78, 0.14) * CFrame.Angles(math.rad(-22), 0, -side * math.rad(12)),
			Vector3.new(0.22, 0.68, 0.22),
			{
				Name = "InfernoDemonHornTip",
				Color = ember,
				Material = Enum.Material.Neon,
			}
		)
	end

	return coat
end

--============================================================================
-- 11. Celestial Starlight Santa (VIP Pass Exclusive)
--============================================================================
PremiumSkinBuilders.CelestialStarlight = function(folder: Folder, rig: RigParts, skinDef: Types.ShopItemDefinition): Part
	local nebula = skinDef.TorsoColor or Color3.fromRGB(24, 30, 74)
	local royalPurple = skinDef.SecondaryColor or Color3.fromRGB(68, 48, 142)
	local gold = skinDef.TrimColor or Color3.fromRGB(255, 215, 75)
	local starlight = Color3.fromRGB(255, 248, 200)

	local coat, coatSize = P.BuildTailoredCoat(folder, rig, {
		CoatColor = nebula,
		CoatMaterial = Enum.Material.Fabric,
		VestColor = royalPurple,
		LapelColor = gold,
		LapelMaterial = Enum.Material.Metal,
		HemTrimColor = gold,
		HemTrimMaterial = Enum.Material.Neon,
		SplitFrontSkirt = true,
	})

	P.BuildPlushCollar(folder, rig, coatSize, starlight, Enum.Material.Fabric)
	P.BuildLayeredPauldrons(folder, rig, gold, starlight, Enum.Material.Metal, Enum.Material.Neon)

	P.BuildFullSleeves(folder, rig, {
		UpperColor = nebula,
		UpperMaterial = Enum.Material.Fabric,
		LowerColor = royalPurple,
		LowerMaterial = Enum.Material.Fabric,
		CuffColor = gold,
		CuffMaterial = Enum.Material.Metal,
		GloveColor = starlight,
		GloveMaterial = Enum.Material.Fabric,
	})

	P.BuildLegwearAndBoots(folder, rig, {
		PantColor = nebula,
		PantMaterial = Enum.Material.Fabric,
		KneeColor = gold,
		KneeMaterial = Enum.Material.Metal,
		BootColor = skinDef.BootColor or royalPurple,
		BootMaterial = Enum.Material.SmoothPlastic,
		CuffColor = gold,
		CuffMaterial = Enum.Material.Neon,
		BuckleColor = starlight,
	})

	-- Winged Hermes-Style Golden Ankle Fins on Boots
	for _, leg in ipairs({ rig.LeftLowerLeg, rig.RightLowerLeg }) do
		if leg then
			local side = if leg == rig.LeftLowerLeg then -1 else 1
			P.AddWedge(
				folder,
				leg,
				CFrame.new(side * (leg.Size.X * 0.5 + 0.14), -0.10, 0.12)
					* CFrame.Angles(math.rad(-24), 0, -side * math.rad(24)),
				Vector3.new(0.08, 0.44, 0.28),
				{
					Name = "CelestialBootWingFin",
					Color = gold,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	P.BuildOrnateBelt(folder, rig, royalPurple, gold, Enum.Material.Fabric, Enum.Material.Neon)

	-- 8-Point Radiant Compass-Rose Starburst Crest on Chest
	local frontZ = -(coatSize.Z * 0.5 + 0.06)
	local starCenter = CFrame.new(0, 0.16, frontZ - 0.03)
	for _, ang in ipairs({ 0, 45 }) do
		P.AddBlock(folder, rig.UpperTorso, starCenter * CFrame.Angles(0, 0, math.rad(ang)), Vector3.new(0.56, 0.16, 0.08), {
			Name = "CelestialCompassStarArmH",
			Color = gold,
			Material = Enum.Material.Neon,
		})
		P.AddBlock(folder, rig.UpperTorso, starCenter * CFrame.Angles(0, 0, math.rad(ang)), Vector3.new(0.16, 0.56, 0.08), {
			Name = "CelestialCompassStarArmV",
			Color = gold,
			Material = Enum.Material.Neon,
		})
	end
	P.AddBall(folder, rig.UpperTorso, starCenter * CFrame.new(0, 0, -0.04), 0.22, {
		Name = "CelestialStarHeart",
		Color = starlight,
		Material = Enum.Material.Neon,
	})

	-- Majestic 6-Feather Sweeping Golden Seraph Wings + Starfield Royal Cape
	P.BuildDrapedCape(folder, rig, coatSize, nebula, gold, Enum.Material.Fabric, Enum.Material.Neon, 0)
	local wingZ = coatSize.Z * 0.5 + 0.18
	for _, side in ipairs({ -1, 1 }) do
		local feathers = {
			{ X = 0.96, Y = 0.62, Z = 0.10, Len = 1.48, W = 0.24, AngZ = 38, Col = starlight },
			{ X = 0.86, Y = 0.26, Z = 0.14, Len = 1.24, W = 0.22, AngZ = 18, Col = gold },
			{ X = 0.72, Y = -0.06, Z = 0.18, Len = 0.96, W = 0.20, AngZ = -2, Col = gold },
		}
		for idx, f in ipairs(feathers) do
			P.AddBlock(
				folder,
				rig.UpperTorso,
				CFrame.new(side * f.X, f.Y, wingZ + f.Z)
					* CFrame.Angles(math.rad(10), -side * math.rad(20), -side * math.rad(f.AngZ)),
				Vector3.new(f.Len, f.W, 0.09),
				{
					Name = "CelestialSeraphFeather_" .. tostring(idx),
					Color = f.Col,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	-- Midnight & Gold Sculpted Celestial Santa Hat
	P.BuildCurvedFestiveHat(folder, rig, skinDef.HatColor or nebula, gold, Enum.Material.Neon, false)

	-- 12-Segment Circular Golden Astrolabe Halo + 4 Orbiting Compass Stars
	local haloY = rig.Head.Size.Y * 0.5 + 1.38
	local haloRadius = 0.72
	local segCount = 12
	local segLen = (2 * math.pi * haloRadius) / segCount + 0.04
	for i = 0, segCount - 1 do
		local theta = (i / segCount) * math.pi * 2
		local hx = math.sin(theta) * haloRadius
		local hz = math.cos(theta) * haloRadius
		P.AddBlock(
			folder,
			rig.Head,
			CFrame.new(hx, haloY, hz) * CFrame.Angles(0, theta, 0),
			Vector3.new(segLen, 0.09, 0.09),
			{
				Name = "CelestialHaloArc_" .. tostring(i),
				Color = gold,
				Material = Enum.Material.Neon,
			}
		)
		if i % 3 == 0 then
			P.AddBlock(
				folder,
				rig.Head,
				CFrame.new(hx, haloY, hz) * CFrame.Angles(0, theta, math.rad(45)),
				Vector3.new(0.20, 0.20, 0.12),
				{
					Name = "CelestialHaloStarDiamond",
					Color = starlight,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	return coat
end

return PremiumSkinBuilders
