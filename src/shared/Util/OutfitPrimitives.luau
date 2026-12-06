--!strict
--[[
	OutfitPrimitives.luau
	Sculpted 3D geometry primitives, R15/R6 rig resolution, articulated garment/armor
	sub-assemblies, and bespoke theme-aware VFX helpers for OutfitBuilder.luau.
	- Every part created is Massless, non-collidable, non-queryable, and welded cleanly
	- Uses SpecialMesh spheres for true non-uniform ellipsoids, oriented Cylinders for
	  discs/collars/thrusters, and WedgeParts for lapels/facets/horns/wings
]]

local Types = require(script.Parent.Parent.Types)

local OutfitPrimitives = {}

export type RigParts = {
	IsR15: boolean,
	Head: BasePart,
	HeadSize: Vector3,
	UpperTorso: BasePart,
	LowerTorso: BasePart?,
	LeftUpperArm: BasePart?,
	LeftLowerArm: BasePart?,
	LeftHand: BasePart?,
	RightUpperArm: BasePart?,
	RightLowerArm: BasePart?,
	RightHand: BasePart?,
	LeftUpperLeg: BasePart?,
	LeftLowerLeg: BasePart?,
	LeftFoot: BasePart?,
	RightUpperLeg: BasePart?,
	RightLowerLeg: BasePart?,
	RightFoot: BasePart?,
}

export type PartStyle = {
	Name: string,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	Reflectance: number?,
}

export type OutfitStyleBuilder = (Folder, RigParts, Types.ShopItemDefinition) -> Part

-- Safe outward clearances so 3D garments never Z-fight with avatar shirts/pants
OutfitPrimitives.TORSO_CLEARANCE_XZ = 0.24
OutfitPrimitives.TORSO_CLEARANCE_Y = 0.10
OutfitPrimitives.LIMB_CLEARANCE_XZ = 0.18
OutfitPrimitives.DETAIL_STEP = 0.06

local TORSO_CLEARANCE_XZ = OutfitPrimitives.TORSO_CLEARANCE_XZ
local TORSO_CLEARANCE_Y = OutfitPrimitives.TORSO_CLEARANCE_Y
local LIMB_CLEARANCE_XZ = OutfitPrimitives.LIMB_CLEARANCE_XZ

--[[
	Computes the true visual bounding box of a character's Head.
	Classic Roblox R6/R15 heads often use a (2, 1, 1) BasePart with a 1.25x Head SpecialMesh,
	which would otherwise stretch hats/crowns/visors sideways if raw Head.Size.X were used.
]]
local function getVisualHeadSize(head: BasePart): Vector3
	local raw = head.Size
	local specialMesh = head:FindFirstChildOfClass("SpecialMesh")
	if specialMesh and specialMesh.MeshType == Enum.MeshType.Head then
		local sx = 1.25 * specialMesh.Scale.X
		local sy = 1.25 * specialMesh.Scale.Y
		local sz = 1.25 * specialMesh.Scale.Z
		return Vector3.new(math.clamp(sx, 1.0, 2.2), math.clamp(sy, 1.0, 2.2), math.clamp(sz, 1.0, 2.2))
	end
	local vx = if raw.X > raw.Z * 1.38 then raw.Z * 1.22 else raw.X
	local vy = math.max(raw.Y, 1.12)
	local vz = math.max(raw.Z, 1.12)
	return Vector3.new(vx, vy, vz)
end

function OutfitPrimitives.ResolveRig(character: Model): RigParts?
	local head = character:FindFirstChild("Head") :: BasePart?
	local upperTorso = character:FindFirstChild("UpperTorso") :: BasePart?
	if head and upperTorso then
		return {
			IsR15 = true,
			Head = head,
			HeadSize = getVisualHeadSize(head),
			UpperTorso = upperTorso,
			LowerTorso = character:FindFirstChild("LowerTorso") :: BasePart?,
			LeftUpperArm = character:FindFirstChild("LeftUpperArm") :: BasePart?,
			LeftLowerArm = character:FindFirstChild("LeftLowerArm") :: BasePart?,
			LeftHand = character:FindFirstChild("LeftHand") :: BasePart?,
			RightUpperArm = character:FindFirstChild("RightUpperArm") :: BasePart?,
			RightLowerArm = character:FindFirstChild("RightLowerArm") :: BasePart?,
			RightHand = character:FindFirstChild("RightHand") :: BasePart?,
			LeftUpperLeg = character:FindFirstChild("LeftUpperLeg") :: BasePart?,
			LeftLowerLeg = character:FindFirstChild("LeftLowerLeg") :: BasePart?,
			LeftFoot = character:FindFirstChild("LeftFoot") :: BasePart?,
			RightUpperLeg = character:FindFirstChild("RightUpperLeg") :: BasePart?,
			RightLowerLeg = character:FindFirstChild("RightLowerLeg") :: BasePart?,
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
			HeadSize = getVisualHeadSize(head),
			UpperTorso = r6Torso,
			LowerTorso = nil,
			LeftUpperArm = leftArm,
			LeftLowerArm = leftArm,
			LeftHand = leftArm,
			RightUpperArm = rightArm,
			RightLowerArm = rightArm,
			RightHand = rightArm,
			LeftUpperLeg = leftLeg,
			LeftLowerLeg = leftLeg,
			LeftFoot = leftLeg,
			RightUpperLeg = rightLeg,
			RightLowerLeg = rightLeg,
			RightFoot = rightLeg,
		}
	end

	return nil
end

local function configureCosmeticPart(part: BasePart, size: Vector3, style: PartStyle, parent: Instance)
	part.Name = style.Name
	part.Size = size
	part.Color = style.Color
	part.Material = style.Material or Enum.Material.SmoothPlastic
	part.Transparency = style.Transparency or 0
	part.Reflectance = style.Reflectance or 0
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	if part:IsA("Part") then
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
	end
	part.Parent = parent
end

local function weldTo(root: BasePart, part: BasePart, offset: CFrame)
	part.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

function OutfitPrimitives.AddBlock(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	size: Vector3,
	style: PartStyle
): Part
	local part = Instance.new("Part")
	configureCosmeticPart(part, size, style, folder)
	weldTo(root, part, offset)
	return part
end

function OutfitPrimitives.AddBall(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	diameter: number,
	style: PartStyle
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	configureCosmeticPart(part, Vector3.new(diameter, diameter, diameter), style, folder)
	weldTo(root, part, offset)
	return part
end

--[[
	Creates a smooth 3D ellipsoid that honors non-uniform X/Y/Z dimensions via SpecialMesh.
]]
function OutfitPrimitives.AddEllipsoid(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	size: Vector3,
	style: PartStyle
): Part
	local part = Instance.new("Part")
	configureCosmeticPart(part, size, style, folder)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	weldTo(root, part, offset)
	return part
end

--[[
	Cylinder with its axis along local X (circular caps facing -X and +X).
]]
function OutfitPrimitives.AddCylinderX(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	lengthX: number,
	diameter: number,
	style: PartStyle
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	configureCosmeticPart(part, Vector3.new(lengthX, diameter, diameter), style, folder)
	weldTo(root, part, offset)
	return part
end

--[[
	Cylinder with its axis along local Y (circular caps facing UP +Y and DOWN -Y).
]]
function OutfitPrimitives.AddCylinderY(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	heightY: number,
	diameter: number,
	style: PartStyle
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	configureCosmeticPart(part, Vector3.new(heightY, diameter, diameter), style, folder)
	weldTo(root, part, offset * CFrame.Angles(0, 0, math.rad(90)))
	return part
end

--[[
	Cylinder disc with its axis along local Z (circular faces pointing FRONT -Z and BACK +Z).
]]
function OutfitPrimitives.AddCylinderZ(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	depthZ: number,
	diameter: number,
	style: PartStyle
): Part
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Cylinder
	configureCosmeticPart(part, Vector3.new(depthZ, diameter, diameter), style, folder)
	weldTo(root, part, offset * CFrame.Angles(0, math.rad(90), 0))
	return part
end

function OutfitPrimitives.AddWedge(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	size: Vector3,
	style: PartStyle
): WedgePart
	local wedge = Instance.new("WedgePart")
	configureCosmeticPart(wedge, size, style, folder)
	weldTo(root, wedge, offset)
	return wedge
end

--============================================================================
-- High-Craft Tailored Garment & Armor Assemblies
--============================================================================

export type TailoredCoatConfig = {
	CoatColor: Color3,
	CoatMaterial: Enum.Material?,
	CoatTransparency: number?,
	VestColor: Color3?,
	LapelColor: Color3?,
	LapelMaterial: Enum.Material?,
	HemTrimColor: Color3?,
	HemTrimMaterial: Enum.Material?,
	SplitFrontSkirt: boolean?,
}

--[[
	Builds a tailored multi-panel coat with optional inner vest, angled front lapels,
	articulated flared hip coat-tails, and bottom hem trim.
]]
function OutfitPrimitives.BuildTailoredCoat(
	folder: Folder,
	rig: RigParts,
	cfg: TailoredCoatConfig
): (Part, Vector3)
	local tSize = rig.UpperTorso.Size
	local coatMat = cfg.CoatMaterial or Enum.Material.Fabric
	local coatH = if rig.IsR15 then tSize.Y + TORSO_CLEARANCE_Y else tSize.Y * 0.68
	local coatY = if rig.IsR15 then 0 else tSize.Y * 0.16
	local coatSize = Vector3.new(
		tSize.X + TORSO_CLEARANCE_XZ,
		coatH,
		tSize.Z + TORSO_CLEARANCE_XZ
	)

	local coat = OutfitPrimitives.AddBlock(folder, rig.UpperTorso, CFrame.new(0, coatY, 0), coatSize, {
		Name = "OutfitCoatShell",
		Color = cfg.CoatColor,
		Material = coatMat,
		Transparency = cfg.CoatTransparency,
	})

	local frontZ = -(coatSize.Z * 0.5 + 0.025)

	-- Inner waistcoat / vest peek
	if cfg.VestColor then
		OutfitPrimitives.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(0, coatY + 0.04, frontZ),
			Vector3.new(coatSize.X * 0.44, coatSize.Y * 0.88, 0.05),
			{
				Name = "OutfitInnerVest",
				Color = cfg.VestColor,
				Material = Enum.Material.Fabric,
				Transparency = cfg.CoatTransparency,
			}
		)
	end

	-- Angled tailored front lapels
	if cfg.LapelColor then
		local lapelMat = cfg.LapelMaterial or coatMat
		for _, side in ipairs({ -1, 1 }) do
			OutfitPrimitives.AddBlock(
				folder,
				rig.UpperTorso,
				CFrame.new(side * (coatSize.X * 0.19), coatY + coatSize.Y * 0.16, frontZ - 0.03)
					* CFrame.Angles(0, 0, side * math.rad(16)),
				Vector3.new(0.24, coatSize.Y * 0.62, 0.06),
				{
					Name = "OutfitCoatLapel",
					Color = cfg.LapelColor,
					Material = lapelMat,
					Transparency = cfg.CoatTransparency,
				}
			)
		end
	end

	-- Articulated lower waist & flared coat-tails
	local skirtRoot = if rig.IsR15 and rig.LowerTorso then rig.LowerTorso else rig.UpperTorso
	local baseW = skirtRoot.Size.X + TORSO_CLEARANCE_XZ + 0.06
	local baseD = skirtRoot.Size.Z + TORSO_CLEARANCE_XZ + 0.06
	local skirtY = if rig.IsR15 and rig.LowerTorso then -0.10 else -tSize.Y * 0.34
	local skirtH = if rig.IsR15 and rig.LowerTorso then math.max(0.68, skirtRoot.Size.Y + 0.28) else 0.72

	if cfg.SplitFrontSkirt ~= false then
		-- Back tailcoat panel
		OutfitPrimitives.AddBlock(
			folder,
			skirtRoot,
			CFrame.new(0, skirtY, baseD * 0.24) * CFrame.Angles(math.rad(5), 0, 0),
			Vector3.new(baseW, skirtH, baseD * 0.54),
			{
				Name = "OutfitCoatTailBack",
				Color = cfg.CoatColor,
				Material = coatMat,
				Transparency = cfg.CoatTransparency,
			}
		)
		-- Flared left & right hip panels leaving a V-opening in front
		for _, side in ipairs({ -1, 1 }) do
			OutfitPrimitives.AddBlock(
				folder,
				skirtRoot,
				CFrame.new(side * (baseW * 0.31), skirtY, -baseD * 0.04) * CFrame.Angles(0, 0, -side * math.rad(5)),
				Vector3.new(baseW * 0.40, skirtH, baseD * 0.96),
				{
					Name = "OutfitCoatTailSide",
					Color = cfg.CoatColor,
					Material = coatMat,
					Transparency = cfg.CoatTransparency,
				}
			)
			if cfg.HemTrimColor then
				OutfitPrimitives.AddBlock(
					folder,
					skirtRoot,
					CFrame.new(side * (baseW * 0.32), skirtY - skirtH * 0.46, -baseD * 0.04)
						* CFrame.Angles(0, 0, -side * math.rad(5)),
					Vector3.new(baseW * 0.42, 0.16, baseD * 1.00),
					{
						Name = "OutfitCoatHemSide",
						Color = cfg.HemTrimColor,
						Material = cfg.HemTrimMaterial or Enum.Material.Fabric,
					}
				)
			end
		end
		if cfg.HemTrimColor then
			OutfitPrimitives.AddBlock(
				folder,
				skirtRoot,
				CFrame.new(0, skirtY - skirtH * 0.46, baseD * 0.26) * CFrame.Angles(math.rad(5), 0, 0),
				Vector3.new(baseW + 0.06, 0.16, baseD * 0.56),
				{
					Name = "OutfitCoatHemBack",
					Color = cfg.HemTrimColor,
					Material = cfg.HemTrimMaterial or Enum.Material.Fabric,
				}
			)
		end
	else
		OutfitPrimitives.AddBlock(folder, skirtRoot, CFrame.new(0, skirtY, 0), Vector3.new(baseW, skirtH, baseD), {
			Name = "OutfitWaistSkirt",
			Color = cfg.CoatColor,
			Material = coatMat,
			Transparency = cfg.CoatTransparency,
		})
		if cfg.HemTrimColor then
			OutfitPrimitives.AddBlock(
				folder,
				skirtRoot,
				CFrame.new(0, skirtY - skirtH * 0.46, 0),
				Vector3.new(baseW + 0.08, 0.16, baseD + 0.08),
				{
					Name = "OutfitCoatHem",
					Color = cfg.HemTrimColor,
					Material = cfg.HemTrimMaterial or Enum.Material.Fabric,
				}
			)
		end
	end

	return coat, coatSize
end

export type ArmoredCuirassConfig = {
	BaseColor: Color3,
	BaseMaterial: Enum.Material?,
	BaseTransparency: number?,
	PlateColor: Color3,
	PlateMaterial: Enum.Material?,
	PlateTransparency: number?,
	TrimColor: Color3,
	TrimMaterial: Enum.Material?,
}

--[[
	Builds a segmented heavy armor breastplate with angled pectoral plates, dorsal spine
	segments, and articulated hip tassets.
]]
function OutfitPrimitives.BuildArmoredCuirass(
	folder: Folder,
	rig: RigParts,
	cfg: ArmoredCuirassConfig
): (Part, Vector3)
	local tSize = rig.UpperTorso.Size
	local baseMat = cfg.BaseMaterial or Enum.Material.Metal
	local plateMat = cfg.PlateMaterial or baseMat
	local trimMat = cfg.TrimMaterial or Enum.Material.Neon
	local coatH = if rig.IsR15 then tSize.Y + TORSO_CLEARANCE_Y else tSize.Y * 0.68
	local coatY = if rig.IsR15 then 0 else tSize.Y * 0.16
	local coatSize = Vector3.new(
		tSize.X + TORSO_CLEARANCE_XZ,
		coatH,
		tSize.Z + TORSO_CLEARANCE_XZ
	)

	local core = OutfitPrimitives.AddBlock(folder, rig.UpperTorso, CFrame.new(0, coatY, 0), coatSize, {
		Name = "OutfitCoatShell",
		Color = cfg.BaseColor,
		Material = baseMat,
		Transparency = cfg.BaseTransparency,
	})

	local frontZ = -(coatSize.Z * 0.5 + 0.05)
	local backZ = coatSize.Z * 0.5 + 0.05

	-- Sculpted angled left & right pectoral armor plates
	for _, side in ipairs({ -1, 1 }) do
		OutfitPrimitives.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(side * (coatSize.X * 0.22), coatY + coatSize.Y * 0.15, frontZ)
				* CFrame.Angles(math.rad(-6), side * math.rad(10), -side * math.rad(6)),
			Vector3.new(coatSize.X * 0.44, coatSize.Y * 0.48, 0.12),
			{
				Name = "CuirassPectoralPlate",
				Color = cfg.PlateColor,
				Material = plateMat,
				Transparency = cfg.PlateTransparency,
			}
		)
	end

	-- Abdominal segmented lames
	for i = 0, 1 do
		OutfitPrimitives.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(0, coatY - coatSize.Y * (0.20 + i * 0.16), frontZ + 0.01),
			Vector3.new(coatSize.X * (0.78 - i * 0.08), 0.18, 0.10),
			{
				Name = "CuirassAbPlate",
				Color = cfg.PlateColor,
				Material = plateMat,
				Transparency = cfg.PlateTransparency,
			}
		)
	end

	-- Dorsal spine armor column on back
	for i = -1, 1 do
		OutfitPrimitives.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(0, coatY + i * 0.34, backZ),
			Vector3.new(0.38, 0.26, 0.12),
			{
				Name = "CuirassSpineNode",
				Color = cfg.TrimColor,
				Material = trimMat,
			}
		)
	end

	-- Armored waist skirt + angled hip tassets
	local tassetRoot = if rig.IsR15 and rig.LowerTorso then rig.LowerTorso else rig.UpperTorso
	local wSize = tassetRoot.Size
	local waistY = if rig.IsR15 and rig.LowerTorso then 0 else -tSize.Y * 0.32
	OutfitPrimitives.AddBlock(
		folder,
		tassetRoot,
		CFrame.new(0, waistY, 0),
		Vector3.new(wSize.X + TORSO_CLEARANCE_XZ + 0.04, 0.44, wSize.Z + TORSO_CLEARANCE_XZ + 0.04),
		{
			Name = "CuirassWaistGuard",
			Color = cfg.BaseColor,
			Material = baseMat,
			Transparency = cfg.BaseTransparency,
		}
	)

	local tassetX = (wSize.X + TORSO_CLEARANCE_XZ) * 0.5 + 0.06
	for _, side in ipairs({ -1, 1 }) do
		OutfitPrimitives.AddBlock(
			folder,
			tassetRoot,
			CFrame.new(side * tassetX, waistY - 0.26, 0) * CFrame.Angles(0, 0, -side * math.rad(14)),
			Vector3.new(0.14, 0.64, wSize.Z + 0.16),
			{
				Name = "CuirassHipTasset",
				Color = cfg.PlateColor,
				Material = plateMat,
				Transparency = cfg.PlateTransparency,
			}
		)
		OutfitPrimitives.AddBlock(
			folder,
			tassetRoot,
			CFrame.new(side * (tassetX + 0.05), waistY - 0.54, 0) * CFrame.Angles(0, 0, -side * math.rad(14)),
			Vector3.new(0.16, 0.12, wSize.Z + 0.20),
			{
				Name = "CuirassHipTassetTrim",
				Color = cfg.TrimColor,
				Material = trimMat,
			}
		)
	end

	return core, coatSize
end

export type SleeveConfig = {
	UpperColor: Color3,
	UpperMaterial: Enum.Material?,
	LowerColor: Color3?,
	LowerMaterial: Enum.Material?,
	CuffColor: Color3,
	CuffMaterial: Enum.Material?,
	GloveColor: Color3?,
	GloveMaterial: Enum.Material?,
	Transparency: number?,
}

--[[
	Builds articulated upper sleeves, forearm sleeves/bracers, sculpted cuffs, and optional gloves.
]]
function OutfitPrimitives.BuildFullSleeves(folder: Folder, rig: RigParts, cfg: SleeveConfig)
	local upperMat = cfg.UpperMaterial or Enum.Material.Fabric
	local lowerColor = cfg.LowerColor or cfg.UpperColor
	local lowerMat = cfg.LowerMaterial or upperMat
	local cuffMat = cfg.CuffMaterial or Enum.Material.Fabric

	local sides = {
		{ Upper = rig.LeftUpperArm, Lower = rig.LeftLowerArm, Hand = rig.LeftHand, Side = -1 },
		{ Upper = rig.RightUpperArm, Lower = rig.RightLowerArm, Hand = rig.RightHand, Side = 1 },
	}

	for _, s in ipairs(sides) do
		if rig.IsR15 then
			if s.Upper then
				local uSize = s.Upper.Size
				OutfitPrimitives.AddBlock(
					folder,
					s.Upper,
					CFrame.identity,
					Vector3.new(uSize.X + LIMB_CLEARANCE_XZ, uSize.Y + 0.04, uSize.Z + LIMB_CLEARANCE_XZ),
					{
						Name = "OutfitUpperSleeve",
						Color = cfg.UpperColor,
						Material = upperMat,
						Transparency = cfg.Transparency,
					}
				)
			end
			if s.Lower then
				local lSize = s.Lower.Size
				OutfitPrimitives.AddBlock(
					folder,
					s.Lower,
					CFrame.new(0, 0.04, 0),
					Vector3.new(lSize.X + LIMB_CLEARANCE_XZ, lSize.Y * 0.86, lSize.Z + LIMB_CLEARANCE_XZ),
					{
						Name = "OutfitLowerSleeve",
						Color = lowerColor,
						Material = lowerMat,
						Transparency = cfg.Transparency,
					}
				)
				OutfitPrimitives.AddEllipsoid(
					folder,
					s.Lower,
					CFrame.new(0, -lSize.Y * 0.34, 0),
					Vector3.new(lSize.X + LIMB_CLEARANCE_XZ + 0.16, 0.34, lSize.Z + LIMB_CLEARANCE_XZ + 0.16),
					{
						Name = "OutfitWristCuff",
						Color = cfg.CuffColor,
						Material = cuffMat,
					}
				)
			end
			if cfg.GloveColor and s.Hand then
				local hSize = s.Hand.Size
				OutfitPrimitives.AddEllipsoid(
					folder,
					s.Hand,
					CFrame.new(0, -0.02, 0),
					Vector3.new(hSize.X + 0.14, hSize.Y + 0.12, hSize.Z + 0.14),
					{
						Name = "OutfitGlove",
						Color = cfg.GloveColor,
						Material = cfg.GloveMaterial or Enum.Material.SmoothPlastic,
					}
				)
			end
		elseif s.Upper then
			-- R6 single-part arm
			local aSize = s.Upper.Size
			OutfitPrimitives.AddBlock(
				folder,
				s.Upper,
				CFrame.new(0, aSize.Y * 0.24, 0),
				Vector3.new(aSize.X + LIMB_CLEARANCE_XZ, aSize.Y * 0.48, aSize.Z + LIMB_CLEARANCE_XZ),
				{
					Name = "OutfitUpperSleeve",
					Color = cfg.UpperColor,
					Material = upperMat,
					Transparency = cfg.Transparency,
				}
			)
			OutfitPrimitives.AddBlock(
				folder,
				s.Upper,
				CFrame.new(0, -aSize.Y * 0.14, 0),
				Vector3.new(aSize.X + LIMB_CLEARANCE_XZ, aSize.Y * 0.34, aSize.Z + LIMB_CLEARANCE_XZ),
				{
					Name = "OutfitLowerSleeve",
					Color = lowerColor,
					Material = lowerMat,
					Transparency = cfg.Transparency,
				}
			)
			OutfitPrimitives.AddEllipsoid(
				folder,
				s.Upper,
				CFrame.new(0, -aSize.Y * 0.32, 0),
				Vector3.new(aSize.X + LIMB_CLEARANCE_XZ + 0.16, 0.32, aSize.Z + LIMB_CLEARANCE_XZ + 0.16),
				{
					Name = "OutfitWristCuff",
					Color = cfg.CuffColor,
					Material = cuffMat,
				}
			)
			if cfg.GloveColor then
				OutfitPrimitives.AddEllipsoid(
					folder,
					s.Upper,
					CFrame.new(0, -aSize.Y * 0.44, 0),
					Vector3.new(aSize.X + 0.14, 0.34, aSize.Z + 0.14),
					{
						Name = "OutfitGlove",
						Color = cfg.GloveColor,
						Material = cfg.GloveMaterial or Enum.Material.SmoothPlastic,
					}
				)
			end
		end
	end
end

--[[
	Builds curved two-tier shoulder pauldrons with rim trim and central shoulder stud.
]]
function OutfitPrimitives.BuildLayeredPauldrons(
	folder: Folder,
	rig: RigParts,
	primaryColor: Color3,
	trimColor: Color3,
	primaryMat: Enum.Material?,
	trimMat: Enum.Material?,
	transparency: number?
)
	local pMat = primaryMat or Enum.Material.Metal
	local tMat = trimMat or Enum.Material.Metal
	local arms = {
		{ Part = rig.LeftUpperArm, Side = -1 },
		{ Part = rig.RightUpperArm, Side = 1 },
	}
	for _, entry in ipairs(arms) do
		local arm = entry.Part
		if arm then
			local aSize = arm.Size
			local topY = aSize.Y * 0.38
			local domeSize = Vector3.new(aSize.X + 0.42, 0.48, aSize.Z + 0.42)
			local tilt = CFrame.new(entry.Side * 0.08, topY, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(14))

			OutfitPrimitives.AddEllipsoid(folder, arm, tilt, domeSize, {
				Name = "OutfitPauldronDome",
				Color = primaryColor,
				Material = pMat,
				Transparency = transparency,
			})
			OutfitPrimitives.AddBlock(
				folder,
				arm,
				CFrame.new(entry.Side * 0.11, topY - 0.18, 0) * CFrame.Angles(0, 0, -entry.Side * math.rad(16)),
				Vector3.new(domeSize.X + 0.04, 0.13, domeSize.Z + 0.04),
				{
					Name = "OutfitPauldronRim",
					Color = trimColor,
					Material = tMat,
				}
			)
			OutfitPrimitives.AddBall(
				folder,
				arm,
				CFrame.new(entry.Side * (domeSize.X * 0.44), topY + 0.02, 0),
				0.20,
				{
					Name = "OutfitPauldronBoss",
					Color = trimColor,
					Material = tMat,
				}
			)
		end
	end
end

export type LegwearConfig = {
	PantColor: Color3?,
	PantMaterial: Enum.Material?,
	KneeColor: Color3?,
	KneeMaterial: Enum.Material?,
	BootColor: Color3,
	BootMaterial: Enum.Material?,
	CuffColor: Color3,
	CuffMaterial: Enum.Material?,
	SoleColor: Color3?,
	BuckleColor: Color3?,
	Transparency: number?,
}

--[[
	Builds tailored upper-leg trousers/cuisses, optional knee-guards, sculpted shin boots,
	plush/armored boot cuffs, rounded toe caps, heels, and ankle buckles.
]]
function OutfitPrimitives.BuildLegwearAndBoots(folder: Folder, rig: RigParts, cfg: LegwearConfig)
	local bootMat = cfg.BootMaterial or Enum.Material.SmoothPlastic
	local cuffMat = cfg.CuffMaterial or Enum.Material.Fabric
	local soleColor = cfg.SoleColor or Color3.fromRGB(20, 20, 24)

	local legs = {
		{ Upper = rig.LeftUpperLeg, Lower = rig.LeftLowerLeg, Foot = rig.LeftFoot },
		{ Upper = rig.RightUpperLeg, Lower = rig.RightLowerLeg, Foot = rig.RightFoot },
	}

	for _, leg in ipairs(legs) do
		if rig.IsR15 then
			if cfg.PantColor and leg.Upper then
				local uSize = leg.Upper.Size
				OutfitPrimitives.AddBlock(
					folder,
					leg.Upper,
					CFrame.identity,
					Vector3.new(uSize.X + LIMB_CLEARANCE_XZ, uSize.Y + 0.04, uSize.Z + LIMB_CLEARANCE_XZ),
					{
						Name = "OutfitUpperLegTrouser",
						Color = cfg.PantColor,
						Material = cfg.PantMaterial or Enum.Material.Fabric,
						Transparency = cfg.Transparency,
					}
				)
			end

			if leg.Lower then
				local lSize = leg.Lower.Size
				if cfg.KneeColor then
					OutfitPrimitives.AddEllipsoid(
						folder,
						leg.Lower,
						CFrame.new(0, lSize.Y * 0.38, -(lSize.Z * 0.5 + 0.10)),
						Vector3.new(lSize.X * 0.78, 0.36, 0.22),
						{
							Name = "OutfitKneeGuard",
							Color = cfg.KneeColor,
							Material = cfg.KneeMaterial or Enum.Material.Metal,
						}
					)
				end

				OutfitPrimitives.AddBlock(
					folder,
					leg.Lower,
					CFrame.new(0, -lSize.Y * 0.10, 0),
					Vector3.new(lSize.X + LIMB_CLEARANCE_XZ, lSize.Y * 0.74, lSize.Z + LIMB_CLEARANCE_XZ),
					{
						Name = "OutfitBootShin",
						Color = cfg.BootColor,
						Material = bootMat,
						Transparency = cfg.Transparency,
					}
				)

				OutfitPrimitives.AddEllipsoid(
					folder,
					leg.Lower,
					CFrame.new(0, lSize.Y * 0.25, 0),
					Vector3.new(lSize.X + LIMB_CLEARANCE_XZ + 0.16, 0.28, lSize.Z + LIMB_CLEARANCE_XZ + 0.16),
					{
						Name = "OutfitBootCuff",
						Color = cfg.CuffColor,
						Material = cuffMat,
					}
				)

				if cfg.BuckleColor then
					OutfitPrimitives.AddBlock(
						folder,
						leg.Lower,
						CFrame.new(0, -lSize.Y * 0.28, -(lSize.Z * 0.5 + LIMB_CLEARANCE_XZ * 0.5 + 0.04)),
						Vector3.new(0.32, 0.18, 0.08),
						{
							Name = "OutfitBootBuckle",
							Color = cfg.BuckleColor,
							Material = Enum.Material.Metal,
						}
					)
				end
			end

			if leg.Foot then
				local fSize = leg.Foot.Size
				local bootW = fSize.X + 0.18
				OutfitPrimitives.AddBlock(
					folder,
					leg.Foot,
					CFrame.new(0, 0.02, -0.04),
					Vector3.new(bootW, fSize.Y + 0.12, fSize.Z + 0.22),
					{
						Name = "OutfitBootVamp",
						Color = cfg.BootColor,
						Material = bootMat,
					}
				)
				-- Sculpted rounded toe cap
				OutfitPrimitives.AddEllipsoid(
					folder,
					leg.Foot,
					CFrame.new(0, -0.02, -(fSize.Z * 0.5 + 0.12)),
					Vector3.new(bootW * 0.96, fSize.Y + 0.08, 0.42),
					{
						Name = "OutfitBootToe",
						Color = cfg.BootColor,
						Material = bootMat,
					}
				)
				-- Lugged boot sole
				OutfitPrimitives.AddBlock(
					folder,
					leg.Foot,
					CFrame.new(0, -(fSize.Y * 0.5 + 0.04), -0.06),
					Vector3.new(bootW + 0.04, 0.10, fSize.Z + 0.34),
					{
						Name = "OutfitBootSole",
						Color = soleColor,
						Material = Enum.Material.SmoothPlastic,
					}
				)
			end
		elseif leg.Lower then
			-- R6 single-part leg
			local lSize = leg.Lower.Size
			if cfg.PantColor then
				OutfitPrimitives.AddBlock(
					folder,
					leg.Lower,
					CFrame.new(0, lSize.Y * 0.26, 0),
					Vector3.new(lSize.X + LIMB_CLEARANCE_XZ, lSize.Y * 0.46, lSize.Z + LIMB_CLEARANCE_XZ),
					{
						Name = "OutfitUpperLegTrouser",
						Color = cfg.PantColor,
						Material = cfg.PantMaterial or Enum.Material.Fabric,
						Transparency = cfg.Transparency,
					}
				)
			end
			OutfitPrimitives.AddBlock(
				folder,
				leg.Lower,
				CFrame.new(0, -lSize.Y * 0.26, -0.03),
				Vector3.new(lSize.X + LIMB_CLEARANCE_XZ, lSize.Y * 0.48, lSize.Z + LIMB_CLEARANCE_XZ + 0.10),
				{
					Name = "OutfitBootShin",
					Color = cfg.BootColor,
					Material = bootMat,
					Transparency = cfg.Transparency,
				}
			)
			OutfitPrimitives.AddEllipsoid(
				folder,
				leg.Lower,
				CFrame.new(0, -0.01, 0),
				Vector3.new(lSize.X + LIMB_CLEARANCE_XZ + 0.16, 0.26, lSize.Z + LIMB_CLEARANCE_XZ + 0.16),
				{
					Name = "OutfitBootCuff",
					Color = cfg.CuffColor,
					Material = cuffMat,
				}
			)
			OutfitPrimitives.AddEllipsoid(
				folder,
				leg.Lower,
				CFrame.new(0, -lSize.Y * 0.42, -(lSize.Z * 0.5 + 0.14)),
				Vector3.new(lSize.X + 0.14, 0.30, 0.42),
				{
					Name = "OutfitBootToe",
					Color = cfg.BootColor,
					Material = bootMat,
				}
			)
		end
	end
end

--[[
	Builds a detailed belt with keeper loops and a true 4-bar hollow metallic buckle + center prong.
]]
function OutfitPrimitives.BuildOrnateBelt(
	folder: Folder,
	rig: RigParts,
	beltColor: Color3,
	buckleColor: Color3,
	beltMaterial: Enum.Material?,
	buckleMaterial: Enum.Material?
): (BasePart, number, Vector3)
	local target = if rig.IsR15 and rig.LowerTorso then rig.LowerTorso else rig.UpperTorso
	local baseSize = target.Size
	local beltY = if rig.IsR15 and rig.LowerTorso then 0.06 else -baseSize.Y * 0.26
	local beltSize = Vector3.new(baseSize.X + TORSO_CLEARANCE_XZ + 0.16, 0.34, baseSize.Z + TORSO_CLEARANCE_XZ + 0.16)
	local bMat = beltMaterial or Enum.Material.SmoothPlastic
	local kMat = buckleMaterial or Enum.Material.Metal

	OutfitPrimitives.AddBlock(folder, target, CFrame.new(0, beltY, 0), beltSize, {
		Name = "OutfitBelt",
		Color = beltColor,
		Material = bMat,
	})

	local fZ = -(beltSize.Z * 0.5 + 0.04)

	-- Belt keeper loops flanking buckle
	for _, xSide in ipairs({ -0.46, 0.46 }) do
		OutfitPrimitives.AddBlock(folder, target, CFrame.new(xSide, beltY, fZ), Vector3.new(0.10, 0.40, 0.08), {
			Name = "OutfitBeltKeeper",
			Color = beltColor,
			Material = bMat,
		})
	end

	-- Hollow 4-bar buckle frame + metallic prong
	local bw, bh, bt = 0.62, 0.48, 0.10
	OutfitPrimitives.AddBlock(folder, target, CFrame.new(0, beltY + bh * 0.38, fZ - 0.02), Vector3.new(bw, 0.10, bt), {
		Name = "BuckleFrameTop",
		Color = buckleColor,
		Material = kMat,
	})
	OutfitPrimitives.AddBlock(folder, target, CFrame.new(0, beltY - bh * 0.38, fZ - 0.02), Vector3.new(bw, 0.10, bt), {
		Name = "BuckleFrameBottom",
		Color = buckleColor,
		Material = kMat,
	})
	for _, sx in ipairs({ -1, 1 }) do
		OutfitPrimitives.AddBlock(
			folder,
			target,
			CFrame.new(sx * (bw * 0.42), beltY, fZ - 0.02),
			Vector3.new(0.10, bh, bt),
			{
				Name = "BuckleFrameSide",
				Color = buckleColor,
				Material = kMat,
			}
		)
	end
	OutfitPrimitives.AddBlock(folder, target, CFrame.new(0.04, beltY, fZ - 0.04), Vector3.new(0.24, 0.07, 0.08), {
		Name = "BuckleProng",
		Color = buckleColor,
		Material = kMat,
	})

	return target, beltY, beltSize
end

--[[
	Builds a plush U-shaped shawl collar around the sides and back of the neck, leaving the
	front chin/face unobstructed.
]]
function OutfitPrimitives.BuildPlushCollar(
	folder: Folder,
	rig: RigParts,
	coatSize: Vector3,
	collarColor: Color3,
	material: Enum.Material?
)
	local cMat = material or Enum.Material.Fabric
	local topY = coatSize.Y * 0.48
	-- Back pillow roll
	OutfitPrimitives.AddEllipsoid(
		folder,
		rig.UpperTorso,
		CFrame.new(0, topY + 0.06, coatSize.Z * 0.34),
		Vector3.new(coatSize.X * 0.86, 0.36, 0.46),
		{
			Name = "CollarBackRoll",
			Color = collarColor,
			Material = cMat,
		}
	)
	-- Left & right wrap-around shawl rolls
	for _, side in ipairs({ -1, 1 }) do
		OutfitPrimitives.AddEllipsoid(
			folder,
			rig.UpperTorso,
			CFrame.new(side * (coatSize.X * 0.36), topY + 0.02, -0.02) * CFrame.Angles(math.rad(10), side * math.rad(12), 0),
			Vector3.new(0.42, 0.34, coatSize.Z * 0.96),
			{
				Name = "CollarSideRoll",
				Color = collarColor,
				Material = cMat,
			}
		)
	end
end

--[[
	Builds a multi-panel pleated cape with front shoulder clasps and ornate bottom hem.
]]
function OutfitPrimitives.BuildDrapedCape(
	folder: Folder,
	rig: RigParts,
	coatSize: Vector3,
	capeColor: Color3,
	trimColor: Color3,
	capeMat: Enum.Material?,
	trimMat: Enum.Material?,
	transparency: number?
)
	local cMat = capeMat or Enum.Material.Fabric
	local tMat = trimMat or Enum.Material.Metal
	local topY = coatSize.Y * 0.44
	local frontZ = -(coatSize.Z * 0.5 + 0.05)
	local backZ = coatSize.Z * 0.5 + 0.12
	local capeH = coatSize.Y * 1.58

	-- Front collarbone brooches + shoulder bridge straps
	for _, side in ipairs({ -1, 1 }) do
		local xPos = side * (coatSize.X * 0.34)
		OutfitPrimitives.AddCylinderZ(folder, rig.UpperTorso, CFrame.new(xPos, topY - 0.08, frontZ), 0.12, 0.30, {
			Name = "CapeFrontBrooch",
			Color = trimColor,
			Material = tMat,
		})
		OutfitPrimitives.AddBlock(
			folder,
			rig.UpperTorso,
			CFrame.new(xPos, topY + 0.04, 0),
			Vector3.new(0.28, 0.14, coatSize.Z + 0.16),
			{
				Name = "CapeShoulderStrap",
				Color = capeColor,
				Material = cMat,
				Transparency = transparency,
			}
		)
	end

	-- Center pleated back drape
	local centerW = coatSize.X * 0.66
	OutfitPrimitives.AddBlock(
		folder,
		rig.UpperTorso,
		CFrame.new(0, -capeH * 0.24, backZ + 0.28) * CFrame.Angles(math.rad(13), 0, 0),
		Vector3.new(centerW, capeH, 0.10),
		{
			Name = "CapeCenterPanel",
			Color = capeColor,
			Material = cMat,
			Transparency = transparency,
		}
	)
	OutfitPrimitives.AddBlock(
		folder,
		rig.UpperTorso,
		CFrame.new(0, -capeH * 0.72, backZ + 0.46) * CFrame.Angles(math.rad(13), 0, 0),
		Vector3.new(centerW + 0.06, 0.18, 0.14),
		{
			Name = "CapeCenterHem",
			Color = trimColor,
			Material = tMat,
		}
	)

	-- Angled outer pleated cape wings
	for _, side in ipairs({ -1, 1 }) do
		local wingCF = CFrame.new(side * (coatSize.X * 0.38), -capeH * 0.23, backZ + 0.22)
			* CFrame.Angles(math.rad(13), side * math.rad(14), -side * math.rad(7))
		OutfitPrimitives.AddBlock(folder, rig.UpperTorso, wingCF, Vector3.new(coatSize.X * 0.38, capeH * 0.98, 0.09), {
			Name = "CapeSideWing",
			Color = capeColor,
			Material = cMat,
			Transparency = transparency,
		})
		local hemCF = CFrame.new(side * (coatSize.X * 0.43), -capeH * 0.70, backZ + 0.39)
			* CFrame.Angles(math.rad(13), side * math.rad(14), -side * math.rad(7))
		OutfitPrimitives.AddBlock(folder, rig.UpperTorso, hemCF, Vector3.new(coatSize.X * 0.40, 0.18, 0.13), {
			Name = "CapeSideHem",
			Color = trimColor,
			Material = tMat,
		})
	end
end

--[[
	Builds an organic 4-segment curved plush Santa/Elf hat with cylindrical shearling brim,
	natural side-back droop, fluffy pom-pom, and optional festive holly sprig.
]]
function OutfitPrimitives.BuildCurvedFestiveHat(
	folder: Folder,
	rig: RigParts,
	hatColor: Color3,
	trimColor: Color3,
	pomMaterial: Enum.Material?,
	includeHolly: boolean?
)
	local hSize = rig.HeadSize
	local baseY = rig.Head.Size.Y * 0.5 + 0.06
	local brimDiam = math.max(1.58, math.max(hSize.X, hSize.Z) + 0.34)

	-- Plush rounded fur brim
	OutfitPrimitives.AddEllipsoid(
		folder,
		rig.Head,
		CFrame.new(0, baseY + 0.06, 0),
		Vector3.new(brimDiam, 0.42, brimDiam),
		{
			Name = "FestiveHatBrim",
			Color = trimColor,
			Material = Enum.Material.Fabric,
		}
	)

	-- 4-stage tapered curved cone drooping backward & right
	local stages = {
		{ Pos = Vector3.new(0, baseY + 0.38, 0.04), Rot = Vector3.new(-10, 0, -5), Size = Vector3.new(brimDiam * 0.80, 0.52, brimDiam * 0.80) },
		{ Pos = Vector3.new(0.10, baseY + 0.72, 0.16), Rot = Vector3.new(-26, 0, -14), Size = Vector3.new(brimDiam * 0.62, 0.50, brimDiam * 0.62) },
		{ Pos = Vector3.new(0.26, baseY + 0.96, 0.36), Rot = Vector3.new(-48, 0, -26), Size = Vector3.new(brimDiam * 0.44, 0.48, brimDiam * 0.44) },
		{ Pos = Vector3.new(0.44, baseY + 1.02, 0.60), Rot = Vector3.new(-74, 0, -36), Size = Vector3.new(brimDiam * 0.28, 0.42, brimDiam * 0.28) },
	}
	for idx, st in ipairs(stages) do
		OutfitPrimitives.AddEllipsoid(
			folder,
			rig.Head,
			CFrame.new(st.Pos) * CFrame.Angles(math.rad(st.Rot.X), math.rad(st.Rot.Y), math.rad(st.Rot.Z)),
			st.Size,
			{
				Name = "FestiveHatStage_" .. tostring(idx),
				Color = hatColor,
				Material = Enum.Material.Fabric,
			}
		)
	end

	-- Fluffy pom-pom dangling from tip
	OutfitPrimitives.AddBall(folder, rig.Head, CFrame.new(0.58, baseY + 0.94, 0.82), 0.46, {
		Name = "FestiveHatPomPom",
		Color = trimColor,
		Material = pomMaterial or Enum.Material.Fabric,
	})

	if includeHolly then
		local hollyOrigin = CFrame.new(-brimDiam * 0.36, baseY + 0.12, -brimDiam * 0.34)
		for _, leafAng in ipairs({ -28, 28 }) do
			OutfitPrimitives.AddEllipsoid(
				folder,
				rig.Head,
				hollyOrigin * CFrame.Angles(0, math.rad(leafAng), math.rad(leafAng * 0.6)) * CFrame.new(0, 0.08, 0),
				Vector3.new(0.16, 0.28, 0.08),
				{
					Name = "HatHollyLeaf",
					Color = Color3.fromRGB(36, 158, 72),
					Material = Enum.Material.SmoothPlastic,
				}
			)
		end
		for i = -1, 1 do
			OutfitPrimitives.AddBall(
				folder,
				rig.Head,
				hollyOrigin * CFrame.new(i * 0.07, -0.02 + math.abs(i) * 0.04, -0.06),
				0.11,
				{
					Name = "HatHollyBerry",
					Color = Color3.fromRGB(235, 36, 48),
					Material = Enum.Material.Neon,
				}
			)
		end
	end
end

--[[
	Builds a 3D red-and-white striped Peppermint Candy Wheel disc facing -Z/+Z.
]]
function OutfitPrimitives.BuildPeppermintWheel(
	folder: Folder,
	root: BasePart,
	offset: CFrame,
	diameter: number,
	thickness: number,
	stripeColor: Color3,
	whiteColor: Color3,
	glowStripe: boolean?
)
	OutfitPrimitives.AddCylinderZ(folder, root, offset, thickness, diameter, {
		Name = "PeppermintDiscBase",
		Color = whiteColor,
		Material = Enum.Material.SmoothPlastic,
	})
	local sMat = if glowStripe then Enum.Material.Neon else Enum.Material.SmoothPlastic
	for i = 0, 3 do
		OutfitPrimitives.AddBlock(
			folder,
			root,
			offset * CFrame.Angles(0, 0, math.rad(i * 45)),
			Vector3.new(diameter * 0.94, diameter * 0.18, thickness + 0.03),
			{
				Name = "PeppermintRadialStripe",
				Color = stripeColor,
				Material = sMat,
			}
		)
	end
	OutfitPrimitives.AddCylinderZ(folder, root, offset, thickness + 0.05, diameter * 0.28, {
		Name = "PeppermintSwirlCenter",
		Color = whiteColor,
		Material = Enum.Material.SmoothPlastic,
	})
end

--[[
	Builds a 3D striped Candy Cane prop (vertical shaft + curved J-hook top).
]]
function OutfitPrimitives.BuildCandyCane(
	folder: Folder,
	root: BasePart,
	baseCF: CFrame,
	scale: number,
	redColor: Color3,
	whiteColor: Color3
)
	local r = 0.13 * scale
	local segH = 0.22 * scale
	for i = 0, 5 do
		local c = if i % 2 == 0 then whiteColor else redColor
		OutfitPrimitives.AddCylinderY(folder, root, baseCF * CFrame.new(0, (i - 2.5) * segH, 0), segH + 0.01, r, {
			Name = "CandyCaneShaftSeg",
			Color = c,
			Material = Enum.Material.SmoothPlastic,
		})
	end
	-- Hook arch at top
	local hookTopY = 3.0 * segH
	local hookRadius = 0.20 * scale
	local hookAngles = { 30, 90, 150 }
	for idx, ang in ipairs(hookAngles) do
		local rad = math.rad(ang)
		local hx = hookRadius - math.cos(rad) * hookRadius
		local hy = hookTopY + math.sin(rad) * hookRadius
		OutfitPrimitives.AddCylinderY(
			folder,
			root,
			baseCF * CFrame.new(hx, hy, 0) * CFrame.Angles(0, 0, -rad),
			0.18 * scale,
			r,
			{
				Name = "CandyCaneHookSeg",
				Color = if idx % 2 == 1 then redColor else whiteColor,
				Material = Enum.Material.SmoothPlastic,
			}
		)
	end
end

--============================================================================
-- Bespoke Theme-Aware Skin VFX Engine
--============================================================================

function OutfitPrimitives.AttachOutfitVFX(coat: Part, rig: RigParts, skinDef: Types.ShopItemDefinition)
	local style: Types.OutfitStyleId = skinDef.OutfitStyle or "ClassicRedCoat"

	if skinDef.HasAura then
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "SkinAuraEmitter"

		if style == "FrostbiteKrampus" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(220, 248, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(115, 225, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(45, 130, 215)),
			})
			aura.LightEmission = 0.65
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.18),
				NumberSequenceKeypoint.new(0.4, 0.44),
				NumberSequenceKeypoint.new(1, 0),
			})
			aura.Acceleration = Vector3.new(0, -3.5, 0)
			aura.RotSpeed = NumberRange.new(-120, 120)
			aura.Rate = 28
			aura.Lifetime = NumberRange.new(1.0, 1.6)
			aura.Speed = NumberRange.new(2.2, 4.8)
		elseif style == "InfernoChimneyDemon" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 110)),
				ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 115, 30)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(95, 24, 18)),
			})
			aura.LightEmission = 0.85
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.36),
				NumberSequenceKeypoint.new(0.5, 0.24),
				NumberSequenceKeypoint.new(1, 0),
			})
			aura.Acceleration = Vector3.new(0, 7.5, 0)
			aura.Rate = 30
			aura.Lifetime = NumberRange.new(0.8, 1.4)
			aura.Speed = NumberRange.new(1.8, 3.8)
		elseif style == "ShadowGrinchPhantom" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(115, 255, 140)),
				ColorSequenceKeypoint.new(0.55, Color3.fromRGB(36, 145, 68)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 22, 20)),
			})
			aura.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.25),
				NumberSequenceKeypoint.new(0.6, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			})
			aura.LightEmission = 0.55
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.30),
				NumberSequenceKeypoint.new(0.6, 0.58),
				NumberSequenceKeypoint.new(1, 0),
			})
			aura.Acceleration = Vector3.new(0, 3.2, 0)
			aura.Rate = 26
			aura.Lifetime = NumberRange.new(1.0, 1.7)
			aura.Speed = NumberRange.new(1.2, 3.0)
		elseif style == "CyberSanta2099" then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(95, 245, 255)),
				ColorSequenceKeypoint.new(0.6, Color3.fromRGB(45, 195, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 48, 78)),
			})
			aura.LightEmission = 0.9
			aura.Squash = NumberSequence.new(0.6)
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.26),
				NumberSequenceKeypoint.new(1, 0),
			})
			aura.Acceleration = Vector3.new(0, 4.0, 0)
			aura.Rate = 24
			aura.Lifetime = NumberRange.new(0.6, 1.1)
			aura.Speed = NumberRange.new(2.5, 5.0)
		elseif skinDef.IsPrismaticAura then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, skinDef.AuraColor or Color3.fromRGB(115, 255, 225)),
				ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 225, 105)),
				ColorSequenceKeypoint.new(0.7, Color3.fromRGB(130, 215, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 130, 255)),
			})
			aura.LightEmission = 0.85
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.14),
				NumberSequenceKeypoint.new(0.35, 0.42),
				NumberSequenceKeypoint.new(1, 0),
			})
			aura.Acceleration = Vector3.new(0, 2.4, 0)
			aura.Rate = 28
			aura.Lifetime = NumberRange.new(1.0, 1.6)
			aura.Speed = NumberRange.new(1.8, 3.8)
		else
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 252, 245)),
				ColorSequenceKeypoint.new(0.4, skinDef.AuraColor or skinDef.AccentColor),
				ColorSequenceKeypoint.new(1, skinDef.AccentColor),
			})
			aura.LightEmission = 0.7
			aura.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.16),
				NumberSequenceKeypoint.new(0.4, 0.38),
				NumberSequenceKeypoint.new(1, 0),
			})
			aura.Acceleration = Vector3.new(0, 2.0, 0)
			aura.Rate = 22
			aura.Lifetime = NumberRange.new(0.9, 1.5)
			aura.Speed = NumberRange.new(1.8, 3.8)
		end

		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Parent = coat
	end

	if skinDef.HasTrail then
		local halfH = rig.UpperTorso.Size.Y * 0.46
		local backZ = rig.UpperTorso.Size.Z * 0.5 + 0.18

		local attTop = Instance.new("Attachment")
		attTop.Name = "OutfitTrailTop"
		attTop.Position = Vector3.new(0, halfH, backZ)
		attTop.Parent = coat

		local attBot = Instance.new("Attachment")
		attBot.Name = "OutfitTrailBottom"
		attBot.Position = Vector3.new(0, -halfH, backZ)
		attBot.Parent = coat

		local trail = Instance.new("Trail")
		trail.Name = "OutfitMotionTrail"
		trail.Attachment0 = attTop
		trail.Attachment1 = attBot
		trail.Lifetime = 0.52
		trail.MinLength = 0.15
		trail.FaceCamera = false
		trail.LightEmission = 0.78
		if skinDef.IsPrismaticAura then
			trail.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, skinDef.TrailColor or Color3.fromRGB(125, 255, 230)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 225, 110)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 130, 255)),
			})
		else
			local primary = skinDef.TrailColor or skinDef.AccentColor
			trail.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, primary),
				ColorSequenceKeypoint.new(1, skinDef.SecondaryColor or primary),
			})
		end
		trail.WidthScale = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.0),
			NumberSequenceKeypoint.new(0.65, 0.65),
			NumberSequenceKeypoint.new(1, 0.0),
		})
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.22),
			NumberSequenceKeypoint.new(0.6, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Parent = coat
	end

	if skinDef.LightColor then
		local light = Instance.new("PointLight")
		light.Name = "OutfitGlowLight"
		light.Color = skinDef.LightColor
		light.Brightness = 0.95
		light.Range = 10
		light.Shadows = false
		light.Parent = coat
	end
end

return OutfitPrimitives
