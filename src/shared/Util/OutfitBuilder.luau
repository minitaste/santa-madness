--!strict
--[[
	OutfitBuilder.luau
	Procedural 3D character outfit builder for "SANTA MADNESS":
	- Supports both R15 and R6 character rigs with dynamic limb-relative sizing
	- Uses generous outward clearance and articulated limb attachments so 3D outfits
	  never overlap or Z-fight with player avatar textures
	- Non-destructive: never hides or removes player hair, face, clothes, or accessories
	- Provides 11 distinct handcrafted outfit silhouettes (5 Candy Cane + 6 Robux/VIP)
]]

local Types = require(script.Parent.Parent.Types)

local OutfitBuilder = {}

type RigParts = {
	IsR15: boolean,
	Head: BasePart,
	UpperTorso: BasePart,
	LowerTorso: BasePart?,
	LeftUpperArm: BasePart?,
	LeftLowerArm: BasePart?,
	RightUpperArm: BasePart?,
	RightLowerArm: BasePart?,
	LeftLowerLeg: BasePart?,
	RightLowerLeg: BasePart?,
	LeftFoot: BasePart?,
	RightFoot: BasePart?,
}

-- Safe outward clearance so outfit panels sit cleanly outside player torso/limb textures
local TORSO_CLEARANCE_XZ = 0.24
local TORSO_CLEARANCE_Y = 0.10
local LIMB_CLEARANCE_XZ = 0.18
local DETAIL_STEP = 0.07

local function makePart(props: {
	Name: string,
	Size: Vector3,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	Shape: Enum.PartType?,
	Reflectance: number?,
	Parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	part.Reflectance = props.Reflectance or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function weldTo(root: BasePart, part: BasePart, offset: CFrame)
	part.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

local function addWeldedPart(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	props: {
		Name: string,
		Size: Vector3,
		Color: Color3,
		Material: Enum.Material?,
		Transparency: number?,
		Shape: Enum.PartType?,
		Reflectance: number?,
	}
): Part
	local part = makePart({
		Name = props.Name,
		Size = props.Size,
		Color = props.Color,
		Material = props.Material,
		Transparency = props.Transparency,
		Shape = props.Shape,
		Reflectance = props.Reflectance,
		Parent = folder,
	})
	weldTo(root, part, offset)
	return part
end

local function resolveRigParts(character: Model): RigParts?
	local head = character:FindFirstChild("Head") :: BasePart?
	local upperTorso = character:FindFirstChild("UpperTorso") :: BasePart?
	if head and upperTorso then
		return {
			IsR15 = true,
			Head = head,
			UpperTorso = upperTorso,
			LowerTorso = character:FindFirstChild("LowerTorso") :: BasePart?,
			LeftUpperArm = character:FindFirstChild("LeftUpperArm") :: BasePart?,
			LeftLowerArm = character:FindFirstChild("LeftLowerArm") :: BasePart?,
			RightUpperArm = character:FindFirstChild("RightUpperArm") :: BasePart?,
			RightLowerArm = character:FindFirstChild("RightLowerArm") :: BasePart?,
			LeftLowerLeg = character:FindFirstChild("LeftLowerLeg") :: BasePart?,
			RightLowerLeg = character:FindFirstChild("RightLowerLeg") :: BasePart?,
			LeftFoot = character:FindFirstChild("LeftFoot") :: BasePart?,
			RightFoot = character:FindFirstChild("RightFoot") :: BasePart?,
		}
	end

	local r6Torso = character:FindFirstChild("Torso") :: BasePart?
	if head and r6Torso then
		local leftArm = character:FindFirstChild("Left Arm") :: BasePart?
		local rightArm = character:FindFirstChild("Right Arm") :: BasePart?
		local leftLeg = character:FindFirstChild("Left Leg") :: BasePart?
		local rightLeg = character:FindFirstChild("Right Leg") :: BasePart?
		return {
			IsR15 = false,
			Head = head,
			UpperTorso = r6Torso,
			LowerTorso = nil,
			LeftUpperArm = leftArm,
			LeftLowerArm = leftArm,
			RightUpperArm = rightArm,
			RightLowerArm = rightArm,
			LeftLowerLeg = leftLeg,
			RightLowerLeg = rightLeg,
			LeftFoot = leftLeg,
			RightFoot = rightLeg,
		}
	end

	return nil
end

--[[
	Shared garment primitives (all dynamically sized to actual limb proportions).
]]
local function buildCoatShell(
	folder: Folder,
	rig: RigParts,
	coatColor: Color3,
	coatMaterial: Enum.Material,
	coatTransparency: number?
): (Part, Vector3)
	local tSize = rig.UpperTorso.Size
	local coatSize = Vector3.new(
		tSize.X + TORSO_CLEARANCE_XZ,
		tSize.Y + TORSO_CLEARANCE_Y,
		tSize.Z + TORSO_CLEARANCE_XZ
	)
	local coat = addWeldedPart(folder, rig.UpperTorso, CFrame.identity, {
		Name = "OutfitCoatShell",
		Size = coatSize,
		Color = coatColor,
		Material = coatMaterial,
		Transparency = coatTransparency,
	})

	-- Articulated lower waist coat skirt on R15 so LowerTorso never clips through UpperTorso
	if rig.IsR15 and rig.LowerTorso then
		local lSize = rig.LowerTorso.Size
		addWeldedPart(folder, rig.LowerTorso, CFrame.identity, {
			Name = "OutfitWaistSkirt",
			Size = Vector3.new(
				lSize.X + TORSO_CLEARANCE_XZ + 0.04,
				lSize.Y + 0.08,
				lSize.Z + TORSO_CLEARANCE_XZ + 0.04
			),
			Color = coatColor,
			Material = coatMaterial,
			Transparency = coatTransparency,
		})
	end

	return coat, coatSize
end

local function buildBeltAndBuckle(
	folder: Folder,
	rig: RigParts,
	beltColor: Color3,
	buckleColor: Color3,
	beltMaterial: Enum.Material?,
	buckleMaterial: Enum.Material?
)
	local target = if rig.IsR15 and rig.LowerTorso then rig.LowerTorso else rig.UpperTorso
	local baseSize = target.Size
	local beltY = if rig.IsR15 and rig.LowerTorso then 0.05 else -baseSize.Y * 0.28
	local beltSize = Vector3.new(baseSize.X + TORSO_CLEARANCE_XZ + 0.14, 0.34, baseSize.Z + TORSO_CLEARANCE_XZ + 0.14)

	addWeldedPart(folder, target, CFrame.new(0, beltY, 0), {
		Name = "OutfitBelt",
		Size = beltSize,
		Color = beltColor,
		Material = beltMaterial or Enum.Material.SmoothPlastic,
	})

	addWeldedPart(folder, target, CFrame.new(0, beltY, -(beltSize.Z * 0.5 + DETAIL_STEP * 0.5)), {
		Name = "OutfitBeltBuckle",
		Size = Vector3.new(0.56, 0.44, 0.12),
		Color = buckleColor,
		Material = buckleMaterial or Enum.Material.Metal,
	})
end

local function buildWristCuffs(
	folder: Folder,
	rig: RigParts,
	cuffColor: Color3,
	cuffMaterial: Enum.Material?,
	height: number?
)
	local cuffH = height or 0.32
	for _, arm in ipairs({ rig.LeftLowerArm, rig.RightLowerArm }) do
		if arm then
			local aSize = arm.Size
			local yOffset = if rig.IsR15 then -aSize.Y * 0.26 else -aSize.Y * 0.36
			addWeldedPart(folder, arm, CFrame.new(0, yOffset, 0), {
				Name = "OutfitWristCuff",
				Size = Vector3.new(aSize.X + LIMB_CLEARANCE_XZ + 0.06, cuffH, aSize.Z + LIMB_CLEARANCE_XZ + 0.06),
				Color = cuffColor,
				Material = cuffMaterial or Enum.Material.Fabric,
			})
		end
	end
end

local function buildArmSleeves(
	folder: Folder,
	rig: RigParts,
	sleeveColor: Color3,
	sleeveMaterial: Enum.Material?,
	transparency: number?
)
	for _, arm in ipairs({ rig.LeftUpperArm, rig.RightUpperArm }) do
		if arm then
			local aSize = arm.Size
			local h = if rig.IsR15 then aSize.Y + 0.06 else aSize.Y * 0.62
			local yOff = if rig.IsR15 then 0 else aSize.Y * 0.16
			addWeldedPart(folder, arm, CFrame.new(0, yOff, 0), {
				Name = "OutfitUpperSleeve",
				Size = Vector3.new(aSize.X + LIMB_CLEARANCE_XZ, h, aSize.Z + LIMB_CLEARANCE_XZ),
				Color = sleeveColor,
				Material = sleeveMaterial or Enum.Material.SmoothPlastic,
				Transparency = transparency,
			})
		end
	end
end

local function buildPauldrons(
	folder: Folder,
	rig: RigParts,
	primaryColor: Color3,
	trimColor: Color3,
	material: Enum.Material?,
	trimMaterial: Enum.Material?,
	transparency: number?
)
	local arms = {
		{ Part = rig.LeftUpperArm, Side = -1 },
		{ Part = rig.RightUpperArm, Side = 1 },
	}
	for _, entry in ipairs(arms) do
		local arm = entry.Part
		if arm then
			local aSize = arm.Size
			local topY = aSize.Y * 0.36
			local pSize = Vector3.new(aSize.X + 0.34, 0.42, aSize.Z + 0.34)
			addWeldedPart(
				folder,
				arm,
				CFrame.new(entry.Side * 0.06, topY, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(12)),
				{
					Name = "OutfitPauldron",
					Size = pSize,
					Color = primaryColor,
					Material = material or Enum.Material.Metal,
					Transparency = transparency,
				}
			)
			addWeldedPart(
				folder,
				arm,
				CFrame.new(entry.Side * 0.08, topY - 0.22, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(12)),
				{
					Name = "OutfitPauldronTrim",
					Size = Vector3.new(pSize.X + 0.08, 0.14, pSize.Z + 0.08),
					Color = trimColor,
					Material = trimMaterial or Enum.Material.SmoothPlastic,
				}
			)
		end
	end
end

local function buildBoots(
	folder: Folder,
	rig: RigParts,
	bootColor: Color3,
	trimColor: Color3,
	bootMaterial: Enum.Material?,
	trimMaterial: Enum.Material?
)
	local legs = {
		{ Lower = rig.LeftLowerLeg, Foot = rig.LeftFoot },
		{ Lower = rig.RightLowerLeg, Foot = rig.RightFoot },
	}
	for _, entry in ipairs(legs) do
		if rig.IsR15 then
			if entry.Foot then
				local fSize = entry.Foot.Size
				addWeldedPart(folder, entry.Foot, CFrame.new(0, 0.02, -0.05), {
					Name = "OutfitBootFoot",
					Size = Vector3.new(fSize.X + 0.18, fSize.Y + 0.12, fSize.Z + 0.28),
					Color = bootColor,
					Material = bootMaterial or Enum.Material.SmoothPlastic,
				})
			end
			if entry.Lower then
				local lSize = entry.Lower.Size
				addWeldedPart(folder, entry.Lower, CFrame.new(0, -lSize.Y * 0.14, 0), {
					Name = "OutfitBootShin",
					Size = Vector3.new(lSize.X + LIMB_CLEARANCE_XZ, lSize.Y * 0.65, lSize.Z + LIMB_CLEARANCE_XZ),
					Color = bootColor,
					Material = bootMaterial or Enum.Material.SmoothPlastic,
				})
				addWeldedPart(folder, entry.Lower, CFrame.new(0, lSize.Y * 0.22, 0), {
					Name = "OutfitBootCuff",
					Size = Vector3.new(lSize.X + LIMB_CLEARANCE_XZ + 0.10, 0.22, lSize.Z + LIMB_CLEARANCE_XZ + 0.10),
					Color = trimColor,
					Material = trimMaterial or Enum.Material.Fabric,
				})
			end
		else
			local leg = entry.Lower
			if leg then
				local lSize = leg.Size
				addWeldedPart(folder, leg, CFrame.new(0, -lSize.Y * 0.30, -0.04), {
					Name = "OutfitBootShin",
					Size = Vector3.new(lSize.X + LIMB_CLEARANCE_XZ, lSize.Y * 0.44, lSize.Z + LIMB_CLEARANCE_XZ + 0.12),
					Color = bootColor,
					Material = bootMaterial or Enum.Material.SmoothPlastic,
				})
				addWeldedPart(folder, leg, CFrame.new(0, -lSize.Y * 0.06, 0), {
					Name = "OutfitBootCuff",
					Size = Vector3.new(lSize.X + LIMB_CLEARANCE_XZ + 0.10, 0.22, lSize.Z + LIMB_CLEARANCE_XZ + 0.10),
					Color = trimColor,
					Material = trimMaterial or Enum.Material.Fabric,
				})
			end
		end
	end
end

local function buildSculptedSantaHat(
	folder: Folder,
	rig: RigParts,
	hatColor: Color3,
	trimColor: Color3,
	pomMaterial: Enum.Material?
)
	local hSize = rig.Head.Size
	local baseY = hSize.Y * 0.5 + 0.10
	local brimW = math.max(1.55, hSize.X + 0.38)
	local brimD = math.max(1.55, hSize.Z + 0.38)

	-- Soft fur brim
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY, 0), {
		Name = "SantaHatBrim",
		Size = Vector3.new(brimW, 0.32, brimD),
		Color = trimColor,
		Material = Enum.Material.Fabric,
	})

	-- Lower tilted crown
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY + 0.44, 0.06) * CFrame.Angles(math.rad(-10), 0, 0), {
		Name = "SantaHatCrownLower",
		Size = Vector3.new(brimW * 0.80, 0.68, brimD * 0.80),
		Color = hatColor,
		Material = Enum.Material.Fabric,
	})

	-- Upper drooping tip
	addWeldedPart(folder, rig.Head, CFrame.new(0.18, baseY + 0.92, 0.28) * CFrame.Angles(math.rad(-32), 0, math.rad(-16)), {
		Name = "SantaHatCrownTip",
		Size = Vector3.new(brimW * 0.48, 0.62, brimD * 0.48),
		Color = hatColor,
		Material = Enum.Material.Fabric,
	})

	-- Fluffy pom-pom
	addWeldedPart(folder, rig.Head, CFrame.new(0.42, baseY + 1.12, 0.54), {
		Name = "SantaHatPomPom",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.48, 0.48, 0.48),
		Color = trimColor,
		Material = pomMaterial or Enum.Material.Fabric,
	})
end

local function buildCape(
	folder: Folder,
	rig: RigParts,
	coatSize: Vector3,
	capeColor: Color3,
	trimColor: Color3,
	material: Enum.Material?,
	transparency: number?,
	trimMaterial: Enum.Material?
)
	local backZ = coatSize.Z * 0.5 + 0.14
	local capeW = coatSize.X * 0.92
	local capeH = coatSize.Y * 1.45

	-- Shoulder mantle clasp
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, coatSize.Y * 0.44, backZ * 0.55), {
		Name = "OutfitCapeCollar",
		Size = Vector3.new(coatSize.X + 0.16, 0.24, coatSize.Z * 0.6),
		Color = trimColor,
		Material = trimMaterial or Enum.Material.Metal,
	})

	-- Angled flowing cape panel
	addWeldedPart(
		folder,
		rig.UpperTorso,
		CFrame.new(0, -capeH * 0.26, backZ + 0.28) * CFrame.Angles(math.rad(14), 0, 0),
		{
			Name = "OutfitCapePanel",
			Size = Vector3.new(capeW, capeH, 0.12),
			Color = capeColor,
			Material = material or Enum.Material.Fabric,
			Transparency = transparency,
		}
	)

	-- Glowing or ornate bottom hem
	addWeldedPart(
		folder,
		rig.UpperTorso,
		CFrame.new(0, -capeH * 0.74, backZ + 0.48) * CFrame.Angles(math.rad(14), 0, 0),
		{
			Name = "OutfitCapeHem",
			Size = Vector3.new(capeW + 0.08, 0.22, 0.16),
			Color = trimColor,
			Material = trimMaterial or Enum.Material.Neon,
		}
	)
end

local function buildCrown(
	folder: Folder,
	rig: RigParts,
	bandColor: Color3,
	jewelColor: Color3,
	bandMaterial: Enum.Material?,
	jewelMaterial: Enum.Material?
)
	local hSize = rig.Head.Size
	local baseY = hSize.Y * 0.5 + 0.12
	local w = math.max(1.42, hSize.X + 0.22)
	local d = math.max(1.42, hSize.Z + 0.22)

	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY, 0), {
		Name = "OutfitCrownBand",
		Size = Vector3.new(w, 0.28, d),
		Color = bandColor,
		Material = bandMaterial or Enum.Material.Metal,
	})

	local spikeOffsets = {
		Vector3.new(0, baseY + 0.32, -d * 0.44),
		Vector3.new(-w * 0.38, baseY + 0.24, -d * 0.32),
		Vector3.new(w * 0.38, baseY + 0.24, -d * 0.32),
		Vector3.new(-w * 0.44, baseY + 0.22, d * 0.20),
		Vector3.new(w * 0.44, baseY + 0.22, d * 0.20),
		Vector3.new(0, baseY + 0.22, d * 0.44),
	}
	for idx, pos in ipairs(spikeOffsets) do
		local isCenter = (idx == 1)
		addWeldedPart(folder, rig.Head, CFrame.new(pos), {
			Name = "OutfitCrownSpike",
			Size = Vector3.new(if isCenter then 0.26 else 0.18, if isCenter then 0.48 else 0.32, 0.18),
			Color = if isCenter then jewelColor else bandColor,
			Material = if isCenter then (jewelMaterial or Enum.Material.Neon) else (bandMaterial or Enum.Material.Metal),
		})
	end
end

--[[
	11 Bespoke Outfit Style Builders
]]
local STYLE_BUILDERS: { [Types.OutfitStyleId]: (Folder, RigParts, Types.ShopItemDefinition) -> Part } = {}

STYLE_BUILDERS.ClassicRedCoat = function(folder, rig, skinDef)
	local red = skinDef.TorsoColor or Color3.fromRGB(198, 32, 44)
	local fur = skinDef.TrimColor or Color3.fromRGB(248, 250, 255)
	local dark = skinDef.SecondaryColor or Color3.fromRGB(32, 32, 38)
	local gold = Color3.fromRGB(255, 210, 70)

	local coat, coatSize = buildCoatShell(folder, rig, red, Enum.Material.Fabric)
	buildArmSleeves(folder, rig, red, Enum.Material.Fabric)
	buildWristCuffs(folder, rig, fur, Enum.Material.Fabric, 0.34)
	buildBoots(folder, rig, skinDef.BootColor or dark, fur, Enum.Material.SmoothPlastic, Enum.Material.Fabric)
	buildBeltAndBuckle(folder, rig, dark, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)

	-- Fluffy white fur collar & front placket
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, coatSize.Y * 0.46, 0), {
		Name = "SantaFurCollar",
		Size = Vector3.new(coatSize.X + 0.16, 0.28, coatSize.Z + 0.16),
		Color = fur,
		Material = Enum.Material.Fabric,
	})
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, 0, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.5)), {
		Name = "SantaFurPlacket",
		Size = Vector3.new(0.38, coatSize.Y * 0.94, 0.10),
		Color = fur,
		Material = Enum.Material.Fabric,
	})

	-- Three gleaming gold coat buttons
	for i = -1, 1 do
		addWeldedPart(
			folder,
			rig.UpperTorso,
			CFrame.new(0, i * 0.34 + 0.08, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.04)),
			{
				Name = "SantaCoatButton",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(0.18, 0.18, 0.18),
				Color = gold,
				Material = Enum.Material.Metal,
			}
		)
	end

	buildSculptedSantaHat(folder, rig, skinDef.HatColor or red, fur, Enum.Material.Fabric)
	return coat
end

STYLE_BUILDERS.TacticalStealthElf = function(folder, rig, skinDef)
	local pine = skinDef.TorsoColor or Color3.fromRGB(26, 78, 54)
	local charcoal = skinDef.SecondaryColor or Color3.fromRGB(22, 28, 32)
	local gold = skinDef.TrimColor or Color3.fromRGB(245, 200, 75)
	local nvgGreen = Color3.fromRGB(85, 255, 130)

	local coat, coatSize = buildCoatShell(folder, rig, pine, Enum.Material.Fabric)
	buildArmSleeves(folder, rig, pine, Enum.Material.Fabric)
	buildPauldrons(folder, rig, charcoal, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)
	buildWristCuffs(folder, rig, charcoal, Enum.Material.Metal, 0.40)
	buildBoots(folder, rig, charcoal, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)
	buildBeltAndBuckle(folder, rig, charcoal, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)

	-- Tactical chest harness straps & 3 utility pouches
	for _, xSide in ipairs({ -0.48, 0.48 }) do
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(xSide, 0.04, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.5)), {
			Name = "TacticalStrap",
			Size = Vector3.new(0.24, coatSize.Y * 0.94, 0.08),
			Color = charcoal,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	for i = -1, 1 do
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(i * 0.52, -0.22, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.06)), {
			Name = "UtilityPouch",
			Size = Vector3.new(0.40, 0.42, 0.22),
			Color = charcoal,
			Material = Enum.Material.SmoothPlastic,
		})
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(i * 0.52, -0.10, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.16)), {
			Name = "UtilityPouchClasp",
			Size = Vector3.new(0.16, 0.10, 0.06),
			Color = gold,
			Material = Enum.Material.Metal,
		})
	end

	-- Chimney-grapple backpack with antenna
	local packZ = coatSize.Z * 0.5 + 0.28
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, 0.04, packZ), {
		Name = "StealthBackpack",
		Size = Vector3.new(coatSize.X * 0.68, coatSize.Y * 0.78, 0.44),
		Color = charcoal,
		Material = Enum.Material.SmoothPlastic,
	})
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0.46, coatSize.Y * 0.55, packZ + 0.08), {
		Name = "StealthAntenna",
		Size = Vector3.new(0.08, 0.95, 0.08),
		Color = gold,
		Material = Enum.Material.Metal,
	})
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0.46, coatSize.Y * 0.55 + 0.48, packZ + 0.08), {
		Name = "StealthAntennaTip",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.16, 0.16, 0.16),
		Color = nvgGreen,
		Material = Enum.Material.Neon,
	})

	-- Pointed Stealth Elf Cap + Glowing NVG Goggles on forehead
	buildSculptedSantaHat(folder, rig, skinDef.HatColor or pine, gold, Enum.Material.Neon)
	local hSize = rig.Head.Size
	local visorZ = -(hSize.Z * 0.5 + 0.14)
	addWeldedPart(folder, rig.Head, CFrame.new(0, hSize.Y * 0.24, visorZ), {
		Name = "NVGBridge",
		Size = Vector3.new(0.95, 0.24, 0.16),
		Color = charcoal,
		Material = Enum.Material.Metal,
	})
	for _, xSide in ipairs({ -0.26, 0.26 }) do
		addWeldedPart(folder, rig.Head, CFrame.new(xSide, hSize.Y * 0.24, visorZ - 0.08), {
			Name = "NVGLens",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.28, 0.28, 0.18),
			Color = nvgGreen,
			Material = Enum.Material.Neon,
		})
	end

	return coat
end

STYLE_BUILDERS.GingerbreadCommando = function(folder, rig, skinDef)
	local cookie = skinDef.TorsoColor or Color3.fromRGB(168, 102, 52)
	local darkCookie = skinDef.SecondaryColor or Color3.fromRGB(130, 74, 34)
	local icing = skinDef.TrimColor or Color3.fromRGB(255, 245, 232)

	local coat, coatSize = buildCoatShell(folder, rig, cookie, Enum.Material.Sand)
	buildArmSleeves(folder, rig, cookie, Enum.Material.Sand)
	buildPauldrons(folder, rig, cookie, icing, Enum.Material.Sand, Enum.Material.SmoothPlastic)
	buildWristCuffs(folder, rig, icing, Enum.Material.SmoothPlastic, 0.30)
	buildBoots(folder, rig, skinDef.BootColor or darkCookie, icing, Enum.Material.Sand, Enum.Material.SmoothPlastic)
	buildBeltAndBuckle(folder, rig, icing, Color3.fromRGB(235, 50, 65), Enum.Material.SmoothPlastic, Enum.Material.SmoothPlastic)

	-- Royal icing collar piping
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, coatSize.Y * 0.46, 0), {
		Name = "IcingCollar",
		Size = Vector3.new(coatSize.X + 0.14, 0.20, coatSize.Z + 0.14),
		Color = icing,
		Material = Enum.Material.SmoothPlastic,
	})

	-- Diagonal candy-cane ammo bandolier across front
	addWeldedPart(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.02, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.6)) * CFrame.Angles(0, 0, math.rad(34)),
		{
			Name = "CandyBandolier",
			Size = Vector3.new(0.28, coatSize.Y * 1.12, 0.12),
			Color = Color3.fromRGB(235, 45, 62),
			Material = Enum.Material.SmoothPlastic,
		}
	)

	-- Colorful gumdrop buttons
	local gumdropColors = {
		Color3.fromRGB(240, 55, 72),
		Color3.fromRGB(65, 215, 105),
		Color3.fromRGB(255, 210, 65),
	}
	for idx, gColor in ipairs(gumdropColors) do
		local yOff = 0.42 - (idx - 1) * 0.38
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, yOff, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.08)), {
			Name = "GumdropButton",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.26, 0.26, 0.22),
			Color = gColor,
			Material = Enum.Material.SmoothPlastic,
		})
	end

	-- Gingerbread Commando Helmet + Peppermint Crest
	local hSize = rig.Head.Size
	local baseY = hSize.Y * 0.5 + 0.12
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY + 0.18, 0), {
		Name = "CookieHelmetDome",
		Size = Vector3.new(hSize.X + 0.38, 0.62, hSize.Z + 0.38),
		Color = skinDef.HatColor or cookie,
		Material = Enum.Material.Sand,
	})
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY - 0.06, 0), {
		Name = "CookieHelmetIcingRim",
		Size = Vector3.new(hSize.X + 0.46, 0.18, hSize.Z + 0.46),
		Color = icing,
		Material = Enum.Material.SmoothPlastic,
	})
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY + 0.56, 0), {
		Name = "PeppermintCrest",
		Size = Vector3.new(0.22, 0.36, hSize.Z + 0.18),
		Color = Color3.fromRGB(240, 48, 65),
		Material = Enum.Material.SmoothPlastic,
	})

	return coat
end

STYLE_BUILDERS.GoldenSleighCaptain = function(folder, rig, skinDef)
	local gold = skinDef.TorsoColor or Color3.fromRGB(228, 174, 42)
	local crimson = skinDef.SecondaryColor or Color3.fromRGB(175, 28, 42)
	local cream = skinDef.TrimColor or Color3.fromRGB(255, 248, 205)
	local navy = skinDef.HatColor or Color3.fromRGB(45, 52, 82)

	local coat, coatSize = buildCoatShell(folder, rig, gold, Enum.Material.Metal)
	buildArmSleeves(folder, rig, gold, Enum.Material.Metal)
	buildPauldrons(folder, rig, gold, cream, Enum.Material.Metal, Enum.Material.Neon)
	buildWristCuffs(folder, rig, crimson, Enum.Material.Fabric, 0.36)
	buildBoots(folder, rig, skinDef.BootColor or Color3.fromRGB(62, 42, 24), gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)
	buildBeltAndBuckle(folder, rig, crimson, cream, Enum.Material.Fabric, Enum.Material.Neon)

	-- Royal crimson diagonal sash
	addWeldedPart(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.02, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.5)) * CFrame.Angles(0, 0, math.rad(-32)),
		{
			Name = "CaptainSash",
			Size = Vector3.new(0.36, coatSize.Y * 1.14, 0.10),
			Color = crimson,
			Material = Enum.Material.Fabric,
		}
	)

	-- Glowing star medallion on chest
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0.42, 0.32, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.06)), {
		Name = "CaptainStarMedal",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.30, 0.30, 0.16),
		Color = cream,
		Material = Enum.Material.Neon,
	})

	-- Royal Crimson Half-Cape
	buildCape(folder, rig, coatSize, crimson, gold, Enum.Material.Fabric, 0, Enum.Material.Metal)

	-- Sculpted Captain's Peaked Cap with Gold Star
	local hSize = rig.Head.Size
	local baseY = hSize.Y * 0.5 + 0.10
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY, -(hSize.Z * 0.20)), {
		Name = "CaptainCapVisor",
		Size = Vector3.new(hSize.X + 0.32, 0.16, hSize.Z + 0.56),
		Color = Color3.fromRGB(24, 26, 36),
		Material = Enum.Material.SmoothPlastic,
	})
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY + 0.34, 0), {
		Name = "CaptainCapCrown",
		Size = Vector3.new(hSize.X + 0.42, 0.56, hSize.Z + 0.42),
		Color = navy,
		Material = Enum.Material.Fabric,
	})
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY + 0.16, 0), {
		Name = "CaptainCapGoldBand",
		Size = Vector3.new(hSize.X + 0.46, 0.16, hSize.Z + 0.46),
		Color = gold,
		Material = Enum.Material.Metal,
	})
	addWeldedPart(folder, rig.Head, CFrame.new(0, baseY + 0.42, -(hSize.Z * 0.5 + 0.24)), {
		Name = "CaptainCapStar",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.28, 0.28, 0.14),
		Color = cream,
		Material = Enum.Material.Neon,
	})

	return coat
end

STYLE_BUILDERS.FrostbiteKrampus = function(folder, rig, skinDef)
	local obsidian = skinDef.TorsoColor or Color3.fromRGB(36, 52, 82)
	local darkIron = skinDef.SecondaryColor or Color3.fromRGB(24, 30, 44)
	local ice = skinDef.TrimColor or Color3.fromRGB(125, 230, 255)

	local coat, coatSize = buildCoatShell(folder, rig, obsidian, Enum.Material.Metal)
	buildArmSleeves(folder, rig, darkIron, Enum.Material.Metal)
	buildPauldrons(folder, rig, darkIron, ice, Enum.Material.Metal, Enum.Material.Ice)
	buildWristCuffs(folder, rig, ice, Enum.Material.Ice, 0.42)
	buildBoots(folder, rig, darkIron, ice, Enum.Material.Metal, Enum.Material.Ice)
	buildBeltAndBuckle(folder, rig, darkIron, ice, Enum.Material.Metal, Enum.Material.Neon)

	-- Glowing frost rib-plates across chest
	for i = -1, 1 do
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, i * 0.34, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.6)), {
			Name = "FrostRibPlate",
			Size = Vector3.new(coatSize.X * 0.72, 0.14, 0.12),
			Color = ice,
			Material = Enum.Material.Neon,
		})
	end

	-- Jagged ice crystal spikes on shoulders
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			addWeldedPart(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.28, aSize.Y * 0.62, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(28)),
				{
					Name = "FrostShoulderCrystal",
					Size = Vector3.new(0.26, 0.75, 0.26),
					Color = ice,
					Material = Enum.Material.Ice,
					Transparency = 0.2,
				}
			)
		end
	end

	-- Twin curved Krampus Horns on head
	local hSize = rig.Head.Size
	local baseY = hSize.Y * 0.5 + 0.08
	for _, side in ipairs({ -1, 1 }) do
		addWeldedPart(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.44), baseY + 0.30, 0) * CFrame.Angles(math.rad(-14), 0, -side * math.rad(26)),
			{
				Name = "KrampusHornBase",
				Size = Vector3.new(0.28, 0.72, 0.28),
				Color = darkIron,
				Material = Enum.Material.Slate,
			}
		)
		addWeldedPart(
			folder,
			rig.Head,
			CFrame.new(side * (hSize.X * 0.62), baseY + 0.84, 0.16) * CFrame.Angles(math.rad(-32), 0, -side * math.rad(12)),
			{
				Name = "KrampusHornTip",
				Size = Vector3.new(0.18, 0.62, 0.18),
				Color = ice,
				Material = Enum.Material.Neon,
			}
		)
	end

	return coat
end

STYLE_BUILDERS.AuroraCrystal = function(folder, rig, skinDef)
	local teal = skinDef.TorsoColor or Color3.fromRGB(42, 178, 198)
	local violet = skinDef.SecondaryColor or Color3.fromRGB(92, 68, 195)
	local aurora = skinDef.TrimColor or Color3.fromRGB(205, 130, 255)
	local cyanGlow = Color3.fromRGB(115, 255, 225)

	local coat, coatSize = buildCoatShell(folder, rig, teal, Enum.Material.Ice, 0.18)
	buildArmSleeves(folder, rig, violet, Enum.Material.Ice, 0.22)
	buildPauldrons(folder, rig, teal, cyanGlow, Enum.Material.Glass, Enum.Material.Neon, 0.2)
	buildWristCuffs(folder, rig, cyanGlow, Enum.Material.Neon, 0.34)
	buildBoots(folder, rig, skinDef.BootColor or violet, cyanGlow, Enum.Material.Ice, Enum.Material.Neon)
	buildBeltAndBuckle(folder, rig, violet, cyanGlow, Enum.Material.Ice, Enum.Material.Neon)

	-- Glowing prismatic crystal chest core
	addWeldedPart(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.14, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.04)) * CFrame.Angles(0, 0, math.rad(45)),
		{
			Name = "AuroraCrystalCore",
			Size = Vector3.new(0.56, 0.56, 0.16),
			Color = cyanGlow,
			Material = Enum.Material.Neon,
		}
	)

	-- Floating crystalline shoulder shards
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			addWeldedPart(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.42, aSize.Y * 0.68, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(20)),
				{
					Name = "AuroraFloatingShard",
					Size = Vector3.new(0.24, 0.68, 0.24),
					Color = aurora,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	buildCape(folder, rig, coatSize, aurora, cyanGlow, Enum.Material.ForceField, 0.25, Enum.Material.Neon)
	buildCrown(folder, rig, cyanGlow, aurora, Enum.Material.Ice, Enum.Material.Neon)
	return coat
end

STYLE_BUILDERS.CandyCaneMonarch = function(folder, rig, skinDef)
	local candyRed = skinDef.TorsoColor or Color3.fromRGB(230, 42, 68)
	local sugarPink = skinDef.SecondaryColor or Color3.fromRGB(255, 145, 175)
	local white = skinDef.TrimColor or Color3.fromRGB(255, 250, 252)

	local coat, coatSize = buildCoatShell(folder, rig, candyRed, Enum.Material.SmoothPlastic)
	buildArmSleeves(folder, rig, white, Enum.Material.SmoothPlastic)
	buildPauldrons(folder, rig, white, candyRed, Enum.Material.SmoothPlastic, Enum.Material.Neon)
	buildWristCuffs(folder, rig, candyRed, Enum.Material.SmoothPlastic, 0.34)
	buildBoots(folder, rig, candyRed, white, Enum.Material.SmoothPlastic, Enum.Material.SmoothPlastic)
	buildBeltAndBuckle(folder, rig, white, candyRed, Enum.Material.SmoothPlastic, Enum.Material.Neon)

	-- Peppermint diagonal stripes across coat front
	for i = -1, 1 do
		addWeldedPart(
			folder,
			rig.UpperTorso,
			CFrame.new(i * 0.46, 0, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.5)) * CFrame.Angles(0, 0, math.rad(24)),
			{
				Name = "PeppermintStripe",
				Size = Vector3.new(0.22, coatSize.Y * 0.96, 0.08),
				Color = white,
				Material = Enum.Material.SmoothPlastic,
			}
		)
	end

	-- Giant circular Peppermint Wheel medallion on belt
	local beltTarget = if rig.IsR15 and rig.LowerTorso then rig.LowerTorso else rig.UpperTorso
	local beltY = if rig.IsR15 and rig.LowerTorso then 0.05 else -beltTarget.Size.Y * 0.28
	addWeldedPart(
		folder,
		beltTarget,
		CFrame.new(0, beltY, -(beltTarget.Size.Z * 0.5 + TORSO_CLEARANCE_XZ * 0.5 + 0.16)),
		{
			Name = "PeppermintWheelBuckle",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.62, 0.62, 0.20),
			Color = sugarPink,
			Material = Enum.Material.Neon,
		}
	)

	buildCape(folder, rig, coatSize, candyRed, white, Enum.Material.Fabric, 0, Enum.Material.Neon)
	buildCrown(folder, rig, white, candyRed, Enum.Material.SmoothPlastic, Enum.Material.Neon)
	return coat
end

STYLE_BUILDERS.CyberSanta2099 = function(folder, rig, skinDef)
	local carbon = skinDef.TorsoColor or Color3.fromRGB(30, 34, 42)
	local crimsonNeon = skinDef.SecondaryColor or Color3.fromRGB(235, 42, 64)
	local cyanNeon = skinDef.TrimColor or Color3.fromRGB(70, 235, 255)

	local coat, coatSize = buildCoatShell(folder, rig, carbon, Enum.Material.Metal)
	buildArmSleeves(folder, rig, carbon, Enum.Material.Metal)
	buildPauldrons(folder, rig, carbon, cyanNeon, Enum.Material.Metal, Enum.Material.Neon)
	buildWristCuffs(folder, rig, cyanNeon, Enum.Material.Neon, 0.38)
	buildBoots(folder, rig, carbon, cyanNeon, Enum.Material.Metal, Enum.Material.Neon)
	buildBeltAndBuckle(folder, rig, carbon, crimsonNeon, Enum.Material.Metal, Enum.Material.Neon)

	-- Glowing Cyan Arc-Reactor Chest Core + Crimson Cyber Framing
	addWeldedPart(folder, rig.UpperTorso, CFrame.new(0, 0.16, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.02)), {
		Name = "CyberReactorCore",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(0.48, 0.48, 0.16),
		Color = cyanNeon,
		Material = Enum.Material.Neon,
	})
	for _, xSide in ipairs({ -0.56, 0.56 }) do
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(xSide, 0.06, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.6)), {
			Name = "CyberChestTrim",
			Size = Vector3.new(0.14, coatSize.Y * 0.85, 0.10),
			Color = crimsonNeon,
			Material = Enum.Material.Neon,
		})
	end

	-- Twin Cyber Thruster Jetpack on back
	local packZ = coatSize.Z * 0.5 + 0.30
	for _, side in ipairs({ -0.44, 0.44 }) do
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(side, 0.06, packZ), {
			Name = "CyberThrusterPod",
			Size = Vector3.new(0.52, coatSize.Y * 0.86, 0.48),
			Color = carbon,
			Material = Enum.Material.Metal,
		})
		addWeldedPart(folder, rig.UpperTorso, CFrame.new(side, -coatSize.Y * 0.44, packZ), {
			Name = "CyberThrusterNozzle",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(0.36, 0.36, 0.36),
			Color = cyanNeon,
			Material = Enum.Material.Neon,
		})
	end

	-- Holographic Visor + Cyber Santa Crest
	local hSize = rig.Head.Size
	addWeldedPart(folder, rig.Head, CFrame.new(0, hSize.Y * 0.12, -(hSize.Z * 0.5 + 0.12)), {
		Name = "CyberHoloVisor",
		Size = Vector3.new(hSize.X + 0.20, 0.30, 0.12),
		Color = cyanNeon,
		Material = Enum.Material.Neon,
		Transparency = 0.25,
	})
	buildSculptedSantaHat(folder, rig, carbon, crimsonNeon, Enum.Material.Neon)
	return coat
end

STYLE_BUILDERS.ShadowGrinchPhantom = function(folder, rig, skinDef)
	local obsidian = skinDef.TorsoColor or Color3.fromRGB(22, 28, 26)
	local emerald = skinDef.SecondaryColor or Color3.fromRGB(34, 98, 52)
	local toxic = skinDef.TrimColor or Color3.fromRGB(95, 255, 120)

	local coat, coatSize = buildCoatShell(folder, rig, obsidian, Enum.Material.Fabric)
	buildArmSleeves(folder, rig, obsidian, Enum.Material.Fabric)
	buildPauldrons(folder, rig, obsidian, toxic, Enum.Material.Slate, Enum.Material.Neon)
	buildWristCuffs(folder, rig, toxic, Enum.Material.Neon, 0.32)
	buildBoots(folder, rig, obsidian, emerald, Enum.Material.Slate, Enum.Material.Neon)
	buildBeltAndBuckle(folder, rig, emerald, toxic, Enum.Material.Metal, Enum.Material.Neon)

	-- Spectral emerald rib-crest on chest
	for i = -1, 1 do
		addWeldedPart(
			folder,
			rig.UpperTorso,
			CFrame.new(0, i * 0.30 + 0.08, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.7)),
			{
				Name = "PhantomSpectralRib",
				Size = Vector3.new(coatSize.X * (0.72 - math.abs(i) * 0.14), 0.14, 0.10),
				Color = toxic,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Floating spectral shoulder rings
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			addWeldedPart(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.40, aSize.Y * 0.65, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(18)),
				{
					Name = "PhantomChainOrb",
					Shape = Enum.PartType.Ball,
					Size = Vector3.new(0.32, 0.32, 0.32),
					Color = toxic,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	buildCape(folder, rig, coatSize, obsidian, toxic, Enum.Material.Fabric, 0.15, Enum.Material.Neon)
	buildCrown(folder, rig, obsidian, toxic, Enum.Material.Slate, Enum.Material.Neon)
	return coat
end

STYLE_BUILDERS.InfernoChimneyDemon = function(folder, rig, skinDef)
	local sootIron = skinDef.TorsoColor or Color3.fromRGB(34, 26, 28)
	local magmaRed = skinDef.SecondaryColor or Color3.fromRGB(185, 48, 20)
	local ember = skinDef.TrimColor or Color3.fromRGB(255, 130, 35)

	local coat, coatSize = buildCoatShell(folder, rig, sootIron, Enum.Material.Basalt)
	buildArmSleeves(folder, rig, sootIron, Enum.Material.Basalt)
	buildPauldrons(folder, rig, sootIron, ember, Enum.Material.Basalt, Enum.Material.Neon)
	buildWristCuffs(folder, rig, ember, Enum.Material.Neon, 0.36)
	buildBoots(folder, rig, sootIron, ember, Enum.Material.Basalt, Enum.Material.Neon)
	buildBeltAndBuckle(folder, rig, sootIron, ember, Enum.Material.Metal, Enum.Material.Neon)

	-- Glowing molten magma cracks across chest
	for _, angle in ipairs({ -28, 28 }) do
		addWeldedPart(
			folder,
			rig.UpperTorso,
			CFrame.new(0, 0.08, -(coatSize.Z * 0.5 + DETAIL_STEP * 0.6)) * CFrame.Angles(0, 0, math.rad(angle)),
			{
				Name = "InfernoMagmaCrack",
				Size = Vector3.new(0.18, coatSize.Y * 0.96, 0.10),
				Color = ember,
				Material = Enum.Material.Neon,
			}
		)
	end

	-- Jagged flaming shoulder spikes
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			addWeldedPart(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.30, aSize.Y * 0.64, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(25)),
				{
					Name = "InfernoShoulderFlame",
					Size = Vector3.new(0.28, 0.72, 0.28),
					Color = ember,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	buildCape(folder, rig, coatSize, magmaRed, ember, Enum.Material.Fabric, 0, Enum.Material.Neon)
	buildCrown(folder, rig, sootIron, ember, Enum.Material.Basalt, Enum.Material.Neon)
	return coat
end

STYLE_BUILDERS.CelestialStarlight = function(folder, rig, skinDef)
	local nebula = skinDef.TorsoColor or Color3.fromRGB(26, 32, 74)
	local royalPurple = skinDef.SecondaryColor or Color3.fromRGB(64, 48, 135)
	local gold = skinDef.TrimColor or Color3.fromRGB(255, 215, 75)

	local coat, coatSize = buildCoatShell(folder, rig, nebula, Enum.Material.Fabric)
	buildArmSleeves(folder, rig, nebula, Enum.Material.Fabric)
	buildPauldrons(folder, rig, gold, Color3.fromRGB(255, 245, 180), Enum.Material.Metal, Enum.Material.Neon)
	buildWristCuffs(folder, rig, gold, Enum.Material.Metal, 0.36)
	buildBoots(folder, rig, skinDef.BootColor or nebula, gold, Enum.Material.SmoothPlastic, Enum.Material.Metal)
	buildBeltAndBuckle(folder, rig, royalPurple, gold, Enum.Material.Fabric, Enum.Material.Neon)

	-- Radiant gold constellation chest crest
	addWeldedPart(
		folder,
		rig.UpperTorso,
		CFrame.new(0, 0.14, -(coatSize.Z * 0.5 + DETAIL_STEP + 0.04)) * CFrame.Angles(0, 0, math.rad(45)),
		{
			Name = "CelestialStarCrest",
			Size = Vector3.new(0.54, 0.54, 0.14),
			Color = gold,
			Material = Enum.Material.Neon,
		}
	)

	-- Winged golden shoulder accents
	for _, entry in ipairs({ { Part = rig.LeftUpperArm, Side = -1 }, { Part = rig.RightUpperArm, Side = 1 } }) do
		if entry.Part then
			local aSize = entry.Part.Size
			addWeldedPart(
				folder,
				entry.Part,
				CFrame.new(entry.Side * 0.44, aSize.Y * 0.62, 0.14) * CFrame.Angles(math.rad(15), 0, -entry.Side * math.rad(34)),
				{
					Name = "CelestialWingAccent",
					Size = Vector3.new(0.16, 0.85, 0.42),
					Color = gold,
					Material = Enum.Material.Neon,
				}
			)
		end
	end

	buildCape(folder, rig, coatSize, nebula, gold, Enum.Material.Fabric, 0, Enum.Material.Neon)
	buildSculptedSantaHat(folder, rig, skinDef.HatColor or nebula, gold, Enum.Material.Neon)

	-- Floating Celestial Halo above the hat
	local hSize = rig.Head.Size
	local haloY = hSize.Y * 0.5 + 1.48
	local haloParts = {
		{ Pos = Vector3.new(0, haloY, -0.58), Size = Vector3.new(1.16, 0.12, 0.12) },
		{ Pos = Vector3.new(0, haloY, 0.58), Size = Vector3.new(1.16, 0.12, 0.12) },
		{ Pos = Vector3.new(-0.58, haloY, 0), Size = Vector3.new(0.12, 0.12, 1.16) },
		{ Pos = Vector3.new(0.58, haloY, 0), Size = Vector3.new(0.12, 0.12, 1.16) },
	}
	for _, hp in ipairs(haloParts) do
		addWeldedPart(folder, rig.Head, CFrame.new(hp.Pos), {
			Name = "CelestialHaloSegment",
			Size = hp.Size,
			Color = gold,
			Material = Enum.Material.Neon,
		})
	end

	return coat
end

--[[
	Adds optional high-tier Aura particles, movement Trail, and subtle PointLight VFX.
]]
local function attachOutfitVFX(coat: Part, rig: RigParts, skinDef: Types.ShopItemDefinition)
	if skinDef.HasAura then
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "SkinAuraEmitter"
		if skinDef.IsPrismaticAura then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, skinDef.AuraColor or Color3.fromRGB(115, 255, 225)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 220, 95)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(195, 130, 255)),
			})
			aura.LightEmission = 0.75
		else
			aura.Color = ColorSequence.new(skinDef.AuraColor or skinDef.AccentColor)
			aura.LightEmission = 0.5
		end
		aura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.42),
			NumberSequenceKeypoint.new(1, 0),
		})
		aura.Lifetime = NumberRange.new(0.9, 1.5)
		aura.Rate = 22
		aura.Speed = NumberRange.new(2, 4.5)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Parent = coat
	end

	if skinDef.HasTrail then
		local attTop = Instance.new("Attachment")
		attTop.Name = "OutfitTrailTop"
		attTop.Position = Vector3.new(0, rig.UpperTorso.Size.Y * 0.45, rig.UpperTorso.Size.Z * 0.5 + 0.15)
		attTop.Parent = coat

		local attBot = Instance.new("Attachment")
		attBot.Name = "OutfitTrailBottom"
		attBot.Position = Vector3.new(0, -rig.UpperTorso.Size.Y * 0.45, rig.UpperTorso.Size.Z * 0.5 + 0.15)
		attBot.Parent = coat

		local trail = Instance.new("Trail")
		trail.Name = "OutfitMotionTrail"
		trail.Attachment0 = attTop
		trail.Attachment1 = attBot
		trail.Lifetime = 0.45
		trail.MinLength = 0.2
		trail.LightEmission = 0.7
		trail.Color = ColorSequence.new(skinDef.TrailColor or skinDef.AccentColor)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = coat
	end

	if skinDef.LightColor then
		local light = Instance.new("PointLight")
		light.Name = "OutfitGlowLight"
		light.Color = skinDef.LightColor
		light.Brightness = 0.85
		light.Range = 9
		light.Parent = coat
	end
end

--[[
	Builds and attaches the full 3D outfit for skinDef onto character inside cosmeticsFolder.
	Does NOT hide or remove any player avatar textures, hair, face, or accessories.
]]
function OutfitBuilder.BuildOutfit(
	character: Model,
	cosmeticsFolder: Folder,
	skinDef: Types.ShopItemDefinition
): Part?
	local rig = resolveRigParts(character)
	if not rig then
		return nil
	end

	local styleId: Types.OutfitStyleId = skinDef.OutfitStyle or "ClassicRedCoat"
	local builder = STYLE_BUILDERS[styleId] or STYLE_BUILDERS.ClassicRedCoat
	local coat = builder(cosmeticsFolder, rig, skinDef)
	attachOutfitVFX(coat, rig, skinDef)
	return coat
end

return OutfitBuilder
