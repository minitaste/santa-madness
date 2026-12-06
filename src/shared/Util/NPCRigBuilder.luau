--!strict
--[[
	NPCRigBuilder.luau
	Procedural builder for cozy, expressive holiday NPC character rigs with
	deterministic appearance variety (skin tones, holiday sweaters/pajamas/cardigans,
	hairstyles, winter hats/earmuffs, glasses, rosy cheeks, held props) and
	dynamic expressive face controls (ApplyFaceState, SetEyeBlink).
]]

local Types = require(script.Parent.Parent.Types)

local NPCRigBuilder = {}

type OutfitStyle = "UglySweater" | "HolidayPajamas" | "CardiganScarf"
type HairStyle = "Curly" | "Spiky" | "Bob" | "SidePart"
type HeadwearStyle = "None" | "Beanie" | "SantaNightcap" | "Earmuffs"
type HeldPropType = "CocoaMug" | "CookiePlate" | "CandyCane" | "TeddyPlushie" | "Snowball" | "Slingshot"

type OutfitPalette = {
	Name: string,
	Primary: Color3,
	Secondary: Color3,
	Trim: Color3,
	Pants: Color3,
	Footwear: Color3,
	KidFriendly: boolean,
}

local SKIN_TONES: { Color3 } = {
	Color3.fromRGB(255, 224, 196), -- Fair Peach
	Color3.fromRGB(244, 204, 168), -- Warm Ivory
	Color3.fromRGB(224, 174, 132), -- Golden Tan
	Color3.fromRGB(194, 138, 96), -- Caramel Honey
	Color3.fromRGB(148, 96, 64), -- Rich Chestnut
	Color3.fromRGB(102, 66, 46), -- Deep Espresso
}

local OUTFIT_PALETTES: { OutfitPalette } = {
	{
		Name = "CozyCrimson",
		Primary = Color3.fromRGB(182, 48, 56),
		Secondary = Color3.fromRGB(46, 118, 76),
		Trim = Color3.fromRGB(244, 236, 224),
		Pants = Color3.fromRGB(48, 58, 82),
		Footwear = Color3.fromRGB(108, 66, 42),
		KidFriendly = true,
	},
	{
		Name = "Evergreen",
		Primary = Color3.fromRGB(44, 114, 74),
		Secondary = Color3.fromRGB(188, 54, 60),
		Trim = Color3.fromRGB(242, 235, 218),
		Pants = Color3.fromRGB(58, 60, 68),
		Footwear = Color3.fromRGB(78, 52, 38),
		KidFriendly = true,
	},
	{
		Name = "FrostyNavy",
		Primary = Color3.fromRGB(54, 78, 124),
		Secondary = Color3.fromRGB(132, 182, 222),
		Trim = Color3.fromRGB(240, 245, 252),
		Pants = Color3.fromRGB(64, 72, 88),
		Footwear = Color3.fromRGB(96, 64, 46),
		KidFriendly = true,
	},
	{
		Name = "CranberryPlaid",
		Primary = Color3.fromRGB(142, 42, 64),
		Secondary = Color3.fromRGB(218, 172, 78),
		Trim = Color3.fromRGB(242, 234, 222),
		Pants = Color3.fromRGB(42, 66, 58),
		Footwear = Color3.fromRGB(74, 46, 36),
		KidFriendly = false,
	},
	{
		Name = "GingerbreadCocoa",
		Primary = Color3.fromRGB(154, 96, 58),
		Secondary = Color3.fromRGB(184, 52, 58),
		Trim = Color3.fromRGB(248, 240, 226),
		Pants = Color3.fromRGB(56, 66, 86),
		Footwear = Color3.fromRGB(122, 74, 46),
		KidFriendly = true,
	},
	{
		Name = "SnowyCream",
		Primary = Color3.fromRGB(232, 224, 208),
		Secondary = Color3.fromRGB(178, 50, 58),
		Trim = Color3.fromRGB(52, 116, 80),
		Pants = Color3.fromRGB(74, 56, 74),
		Footwear = Color3.fromRGB(136, 48, 58),
		KidFriendly = true,
	},
	{
		Name = "PlumVelvet",
		Primary = Color3.fromRGB(108, 60, 116),
		Secondary = Color3.fromRGB(224, 190, 112),
		Trim = Color3.fromRGB(242, 236, 244),
		Pants = Color3.fromRGB(50, 54, 68),
		Footwear = Color3.fromRGB(62, 54, 62),
		KidFriendly = false,
	},
	{
		Name = "PeppermintTeal",
		Primary = Color3.fromRGB(52, 140, 146),
		Secondary = Color3.fromRGB(204, 62, 70),
		Trim = Color3.fromRGB(244, 248, 250),
		Pants = Color3.fromRGB(44, 64, 88),
		Footwear = Color3.fromRGB(134, 88, 56),
		KidFriendly = true,
	},
}

local HAIR_COLORS_BASE: { Color3 } = {
	Color3.fromRGB(92, 58, 36), -- Warm Brown
	Color3.fromRGB(122, 68, 42), -- Chestnut
	Color3.fromRGB(224, 186, 102), -- Golden Blonde
	Color3.fromRGB(32, 30, 36), -- Jet Black
	Color3.fromRGB(168, 76, 38), -- Auburn / Ginger
}
local SILVER_WHITE_HAIR = Color3.fromRGB(218, 224, 232)

local HAIR_STYLES: { HairStyle } = { "Curly", "Spiky", "Bob", "SidePart" }

local function hashSeed(input: string): number
	local hash = 5381
	for i = 1, #input do
		hash = (hash * 33 + string.byte(input, i)) % 2147483647
	end
	if hash == 0 then
		hash = 1337
	end
	return hash
end

local function pickRandom<T>(list: { T }, rng: Random): T
	return list[rng:NextInteger(1, #list)]
end

local function darkenColor(c: Color3, factor: number): Color3
	return Color3.new(
		math.clamp(c.R * factor, 0, 1),
		math.clamp(c.G * factor, 0, 1),
		math.clamp(c.B * factor, 0, 1)
	)
end

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Anchored: boolean?,
	CanCollide: boolean?,
	Massless: boolean?,
	Transparency: number?,
	Shape: Enum.PartType?,
	Parent: Instance?,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Anchored = if props.Anchored ~= nil then props.Anchored else false
	part.CanCollide = if props.CanCollide ~= nil then props.CanCollide else false
	part.Massless = if props.Massless ~= nil then props.Massless else true
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function weldTo(parentPart: BasePart, childPart: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = parentPart
	weld.Part1 = childPart
	weld.Parent = parentPart
end

local function makeArticulatedWeld(name: string, part0: BasePart, part1: BasePart, c0: CFrame): Weld
	local weld = Instance.new("Weld")
	weld.Name = name
	weld.Part0 = part0
	weld.Part1 = part1
	weld.C0 = c0
	weld.C1 = CFrame.identity
	weld.Parent = part0
	return weld
end

local function makeDecorPart(
	parentLimb: BasePart,
	container: Instance,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?
): Part
	local part = makePart({
		Name = name,
		Size = size,
		CFrame = parentLimb.CFrame * offset,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
		Anchored = false,
		CanCollide = false,
		Massless = true,
		Transparency = transparency or 0,
		Shape = shape,
		Parent = container,
	})
	weldTo(parentLimb, part)
	return part
end

local function choosePalette(isKid: boolean, rng: Random): OutfitPalette
	if isKid and rng:NextNumber() < 0.78 then
		local kidPalettes: { OutfitPalette } = {}
		for _, p in ipairs(OUTFIT_PALETTES) do
			if p.KidFriendly then
				table.insert(kidPalettes, p)
			end
		end
		return pickRandom(kidPalettes, rng)
	end
	return pickRandom(OUTFIT_PALETTES, rng)
end

local function chooseOutfitStyle(isKid: boolean, rng: Random): OutfitStyle
	local roll = rng:NextNumber()
	if isKid then
		if roll < 0.45 then
			return "HolidayPajamas"
		elseif roll < 0.80 then
			return "UglySweater"
		else
			return "CardiganScarf"
		end
	else
		if roll < 0.42 then
			return "UglySweater"
		elseif roll < 0.78 then
			return "CardiganScarf"
		else
			return "HolidayPajamas"
		end
	end
end

local function chooseHeadwear(isKid: boolean, rng: Random): HeadwearStyle
	local roll = rng:NextNumber()
	if isKid then
		if roll < 0.28 then
			return "None"
		elseif roll < 0.58 then
			return "Beanie"
		elseif roll < 0.82 then
			return "SantaNightcap"
		else
			return "Earmuffs"
		end
	else
		if roll < 0.34 then
			return "None"
		elseif roll < 0.64 then
			return "Beanie"
		elseif roll < 0.84 then
			return "SantaNightcap"
		else
			return "Earmuffs"
		end
	end
end

local function chooseHeldProp(npcData: Types.NPCData, isKid: boolean, rng: Random): HeldPropType
	local isOpenlyNaughty = (npcData.Reputation == "Bad") and not (npcData.Disguised == true)
	local roll = rng:NextNumber()
	if isOpenlyNaughty then
		if roll < 0.32 then
			return "Slingshot"
		elseif roll < 0.62 then
			return "Snowball"
		elseif roll < 0.78 then
			return "CandyCane"
		elseif roll < 0.90 then
			return "CocoaMug"
		else
			return "CookiePlate"
		end
	elseif isKid then
		if roll < 0.32 then
			return "TeddyPlushie"
		elseif roll < 0.54 then
			return "CandyCane"
		elseif roll < 0.72 then
			return "Snowball"
		elseif roll < 0.88 then
			return "CookiePlate"
		else
			return "CocoaMug"
		end
	else
		if roll < 0.38 then
			return "CocoaMug"
		elseif roll < 0.68 then
			return "CookiePlate"
		elseif roll < 0.86 then
			return "CandyCane"
		else
			return "Snowball"
		end
	end
end

--[[
	Builds torso outfit details (UglySweater, HolidayPajamas, or CardiganScarf) welded to HumanoidRootPart.
]]
local function buildTorsoOutfit(
	hrp: Part,
	style: OutfitStyle,
	palette: OutfitPalette,
	scale: number,
	rng: Random
)
	local outfitFolder = Instance.new("Folder")
	outfitFolder.Name = "OutfitDetails"
	outfitFolder.Parent = hrp

	local s = scale

	if style == "UglySweater" then
		-- Ribbed bottom hem trim
		makeDecorPart(
			hrp,
			outfitFolder,
			"SweaterHem",
			Vector3.new(2.06 * s, 0.24 * s, 1.06 * s),
			CFrame.new(0, -0.88 * s, 0),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- Upper & lower horizontal festive stripes
		makeDecorPart(
			hrp,
			outfitFolder,
			"SweaterStripeTop",
			Vector3.new(2.05 * s, 0.24 * s, 1.05 * s),
			CFrame.new(0, 0.62 * s, 0),
			palette.Secondary,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"SweaterStripeMid",
			Vector3.new(2.06 * s, 0.14 * s, 1.06 * s),
			CFrame.new(0, 0.42 * s, 0),
			palette.Trim,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"SweaterStripeLow",
			Vector3.new(2.05 * s, 0.20 * s, 1.05 * s),
			CFrame.new(0, -0.58 * s, 0),
			palette.Secondary,
			Enum.Material.Fabric
		)
		-- Ribbed collar ring
		makeDecorPart(
			hrp,
			outfitFolder,
			"SweaterCollar",
			Vector3.new(1.18 * s, 0.22 * s, 0.96 * s),
			CFrame.new(0, 0.98 * s, 0),
			palette.Trim,
			Enum.Material.Fabric
		)

		-- Center chest festive patch/emblem
		local emblemRoll = rng:NextInteger(1, 3)
		if emblemRoll == 1 then
			-- Mini Christmas Tree emblem
			local treeGreen = Color3.fromRGB(48, 152, 76)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemTreeBase",
				Vector3.new(0.68 * s, 0.18 * s, 0.08 * s),
				CFrame.new(0, -0.24 * s, -0.53 * s),
				treeGreen,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemTreeMid",
				Vector3.new(0.48 * s, 0.18 * s, 0.08 * s),
				CFrame.new(0, -0.06 * s, -0.53 * s),
				treeGreen,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemTreeTop",
				Vector3.new(0.26 * s, 0.16 * s, 0.08 * s),
				CFrame.new(0, 0.10 * s, -0.53 * s),
				treeGreen,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemTreeStar",
				Vector3.new(0.16 * s, 0.16 * s, 0.10 * s),
				CFrame.new(0, 0.24 * s, -0.54 * s) * CFrame.Angles(0, 0, math.rad(45)),
				Color3.fromRGB(246, 206, 82),
				Enum.Material.SmoothPlastic
			)
		elseif emblemRoll == 2 then
			-- Festive Diamond Patch
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemDiamondOuter",
				Vector3.new(0.56 * s, 0.56 * s, 0.08 * s),
				CFrame.new(0, -0.08 * s, -0.53 * s) * CFrame.Angles(0, 0, math.rad(45)),
				palette.Trim,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemDiamondInner",
				Vector3.new(0.32 * s, 0.32 * s, 0.10 * s),
				CFrame.new(0, -0.08 * s, -0.54 * s) * CFrame.Angles(0, 0, math.rad(45)),
				palette.Secondary,
				Enum.Material.Fabric
			)
		else
			-- Cozy Snowflake Cross Emblem
			local snowWhite = Color3.fromRGB(246, 250, 255)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemSnowV",
				Vector3.new(0.14 * s, 0.62 * s, 0.08 * s),
				CFrame.new(0, -0.08 * s, -0.53 * s),
				snowWhite,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemSnowH",
				Vector3.new(0.62 * s, 0.14 * s, 0.08 * s),
				CFrame.new(0, -0.08 * s, -0.53 * s),
				snowWhite,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemSnowD1",
				Vector3.new(0.12 * s, 0.50 * s, 0.08 * s),
				CFrame.new(0, -0.08 * s, -0.53 * s) * CFrame.Angles(0, 0, math.rad(45)),
				snowWhite,
				Enum.Material.Fabric
			)
			makeDecorPart(
				hrp,
				outfitFolder,
				"EmblemSnowD2",
				Vector3.new(0.12 * s, 0.50 * s, 0.08 * s),
				CFrame.new(0, -0.08 * s, -0.53 * s) * CFrame.Angles(0, 0, math.rad(-45)),
				snowWhite,
				Enum.Material.Fabric
			)
		end

	elseif style == "HolidayPajamas" then
		-- Center button-down placket
		makeDecorPart(
			hrp,
			outfitFolder,
			"PajamaPlacket",
			Vector3.new(0.28 * s, 1.88 * s, 0.08 * s),
			CFrame.new(0, -0.04 * s, -0.52 * s),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- 3 decorative pajama buttons
		local buttonColor = darkenColor(palette.Secondary, 0.9)
		for idx, yPos in ipairs({ 0.42, -0.02, -0.46 }) do
			makeDecorPart(
				hrp,
				outfitFolder,
				"PajamaButton_" .. tostring(idx),
				Vector3.new(0.16 * s, 0.16 * s, 0.10 * s),
				CFrame.new(0, yPos * s, -0.56 * s),
				buttonColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
		-- Collar lapels
		makeDecorPart(
			hrp,
			outfitFolder,
			"CollarLapelLeft",
			Vector3.new(0.46 * s, 0.24 * s, 0.12 * s),
			CFrame.new(-0.34 * s, 0.84 * s, -0.52 * s) * CFrame.Angles(0, 0, math.rad(-18)),
			palette.Trim,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"CollarLapelRight",
			Vector3.new(0.46 * s, 0.24 * s, 0.12 * s),
			CFrame.new(0.34 * s, 0.84 * s, -0.52 * s) * CFrame.Angles(0, 0, math.rad(18)),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- Chest pocket + piping trim
		makeDecorPart(
			hrp,
			outfitFolder,
			"PajamaPocket",
			Vector3.new(0.46 * s, 0.42 * s, 0.08 * s),
			CFrame.new(-0.56 * s, 0.22 * s, -0.52 * s),
			palette.Secondary,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"PajamaPocketTrim",
			Vector3.new(0.48 * s, 0.08 * s, 0.09 * s),
			CFrame.new(-0.56 * s, 0.41 * s, -0.53 * s),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- Bottom hem piping
		makeDecorPart(
			hrp,
			outfitFolder,
			"PajamaHemPiping",
			Vector3.new(2.04 * s, 0.14 * s, 1.04 * s),
			CFrame.new(0, -0.92 * s, 0),
			palette.Trim,
			Enum.Material.Fabric
		)

	else
		-- CardiganScarf: inner shirt strip + layered cardigan front panels + cozy wrapped scarf
		makeDecorPart(
			hrp,
			outfitFolder,
			"InnerShirtStrip",
			Vector3.new(0.68 * s, 1.94 * s, 0.08 * s),
			CFrame.new(0, 0, -0.51 * s),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- Left and right layered cardigan front panels
		makeDecorPart(
			hrp,
			outfitFolder,
			"CardiganPanelLeft",
			Vector3.new(0.72 * s, 1.98 * s, 0.12 * s),
			CFrame.new(-0.66 * s, 0, -0.53 * s),
			darkenColor(palette.Primary, 0.92),
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"CardiganPanelRight",
			Vector3.new(0.72 * s, 1.98 * s, 0.12 * s),
			CFrame.new(0.66 * s, 0, -0.53 * s),
			darkenColor(palette.Primary, 0.92),
			Enum.Material.Fabric
		)
		-- Cardigan pockets
		makeDecorPart(
			hrp,
			outfitFolder,
			"CardiganPocketLeft",
			Vector3.new(0.42 * s, 0.36 * s, 0.08 * s),
			CFrame.new(-0.64 * s, -0.46 * s, -0.58 * s),
			palette.Primary,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"CardiganPocketRight",
			Vector3.new(0.42 * s, 0.36 * s, 0.08 * s),
			CFrame.new(0.64 * s, -0.46 * s, -0.58 * s),
			palette.Primary,
			Enum.Material.Fabric
		)
		-- Wrapped knit scarf collar around the neck
		makeDecorPart(
			hrp,
			outfitFolder,
			"ScarfCollar",
			Vector3.new(1.56 * s, 0.38 * s, 1.24 * s),
			CFrame.new(0, 0.96 * s, -0.02 * s),
			palette.Secondary,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"ScarfCollarStripe",
			Vector3.new(1.58 * s, 0.10 * s, 1.26 * s),
			CFrame.new(0, 0.96 * s, -0.02 * s),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- Draped front scarf tail
		makeDecorPart(
			hrp,
			outfitFolder,
			"ScarfTail",
			Vector3.new(0.44 * s, 1.06 * s, 0.16 * s),
			CFrame.new(0.32 * s, 0.32 * s, -0.64 * s) * CFrame.Angles(0, 0, math.rad(-6)),
			palette.Secondary,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"ScarfTailStripe",
			Vector3.new(0.45 * s, 0.12 * s, 0.17 * s),
			CFrame.new(0.36 * s, -0.06 * s, -0.64 * s) * CFrame.Angles(0, 0, math.rad(-6)),
			palette.Trim,
			Enum.Material.Fabric
		)
		makeDecorPart(
			hrp,
			outfitFolder,
			"ScarfTailFringe",
			Vector3.new(0.44 * s, 0.12 * s, 0.14 * s),
			CFrame.new(0.38 * s, -0.24 * s, -0.64 * s) * CFrame.Angles(0, 0, math.rad(-6)),
			palette.Trim,
			Enum.Material.Fabric
		)
	end
end

--[[
	Builds sleeve cuffs and rounded skin-toned hand nubs on LeftArm and RightArm.
]]
local function buildArmDetails(
	arm: Part,
	style: OutfitStyle,
	palette: OutfitPalette,
	skinColor: Color3,
	scale: number
)
	local s = scale
	local cuffColor = if style == "HolidayPajamas" then palette.Trim else palette.Trim
	makeDecorPart(
		arm,
		arm,
		"SleeveCuff",
		Vector3.new(0.92 * s, 0.24 * s, 0.92 * s),
		CFrame.new(0, -0.66 * s, 0),
		cuffColor,
		Enum.Material.Fabric
	)
	if style == "HolidayPajamas" then
		makeDecorPart(
			arm,
			arm,
			"SleeveStripe",
			Vector3.new(0.90 * s, 0.10 * s, 0.90 * s),
			CFrame.new(0, -0.46 * s, 0),
			palette.Secondary,
			Enum.Material.Fabric
		)
	end
	makeDecorPart(
		arm,
		arm,
		"HandNub",
		Vector3.new(0.68 * s, 0.56 * s, 0.68 * s),
		CFrame.new(0, -0.96 * s, 0),
		skinColor,
		Enum.Material.SmoothPlastic,
		Enum.PartType.Ball
	)
end

--[[
	Builds cozy slippers or winter boots on LeftLeg and RightLeg.
]]
local function buildFootwear(
	leg: Part,
	useSlippers: boolean,
	palette: OutfitPalette,
	scale: number
)
	local s = scale
	if useSlippers then
		-- Cozy fuzzy holiday slippers
		makeDecorPart(
			leg,
			leg,
			"SlipperBody",
			Vector3.new(0.98 * s, 0.42 * s, 1.24 * s),
			CFrame.new(0, -0.78 * s, -0.14 * s),
			palette.Footwear,
			Enum.Material.Fabric
		)
		makeDecorPart(
			leg,
			leg,
			"SlipperFuzzCuff",
			Vector3.new(1.04 * s, 0.22 * s, 1.04 * s),
			CFrame.new(0, -0.52 * s, 0),
			Color3.fromRGB(246, 246, 250),
			Enum.Material.Fabric
		)
	else
		-- Sturdy winter boots with dark sole and fur trim cuff
		makeDecorPart(
			leg,
			leg,
			"BootSole",
			Vector3.new(1.02 * s, 0.16 * s, 1.28 * s),
			CFrame.new(0, -0.90 * s, -0.12 * s),
			Color3.fromRGB(36, 36, 42),
			Enum.Material.SmoothPlastic
		)
		makeDecorPart(
			leg,
			leg,
			"BootUpper",
			Vector3.new(0.98 * s, 0.46 * s, 1.20 * s),
			CFrame.new(0, -0.62 * s, -0.09 * s),
			palette.Footwear,
			Enum.Material.Leather
		)
		makeDecorPart(
			leg,
			leg,
			"BootFurCuff",
			Vector3.new(1.06 * s, 0.24 * s, 1.06 * s),
			CFrame.new(0, -0.34 * s, 0),
			Color3.fromRGB(242, 238, 230),
			Enum.Material.Fabric
		)
	end
end

--[[
	Builds sculpted hair geometry welded to Head.
]]
local function buildHair(
	head: Part,
	hairStyle: HairStyle,
	hairColor: Color3,
	hasHat: boolean
)
	local hairFolder = Instance.new("Folder")
	hairFolder.Name = "HairParts"
	hairFolder.Parent = head

	local headSize = head.Size.X
	local h = headSize * 0.5
	local u = headSize / 1.8

	if hairStyle == "Curly" then
		-- Back & side curly hair puffs (always visible even under hats)
		local sidePuffs = {
			Vector3.new(-0.88 * u, 0.24 * u, 0.12 * u),
			Vector3.new(0.88 * u, 0.24 * u, 0.12 * u),
			Vector3.new(-0.84 * u, -0.16 * u, 0.34 * u),
			Vector3.new(0.84 * u, -0.16 * u, 0.34 * u),
			Vector3.new(-0.48 * u, 0.12 * u, 0.88 * u),
			Vector3.new(0, 0.18 * u, 0.90 * u),
			Vector3.new(0.48 * u, 0.12 * u, 0.88 * u),
			Vector3.new(-0.42 * u, -0.26 * u, 0.84 * u),
			Vector3.new(0.42 * u, -0.26 * u, 0.84 * u),
		}
		for idx, offset in ipairs(sidePuffs) do
			makeDecorPart(
				head,
				hairFolder,
				"CurlyPuffSide_" .. tostring(idx),
				Vector3.new(0.56 * u, 0.56 * u, 0.56 * u),
				CFrame.new(offset),
				hairColor,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
		if not hasHat then
			local topPuffs = {
				Vector3.new(-0.56 * u, h + 0.12 * u, -0.34 * u),
				Vector3.new(0, h + 0.18 * u, -0.40 * u),
				Vector3.new(0.56 * u, h + 0.12 * u, -0.34 * u),
				Vector3.new(-0.62 * u, h + 0.14 * u, 0.24 * u),
				Vector3.new(0, h + 0.22 * u, 0.18 * u),
				Vector3.new(0.62 * u, h + 0.14 * u, 0.24 * u),
				Vector3.new(-0.34 * u, h + 0.08 * u, 0.66 * u),
				Vector3.new(0.34 * u, h + 0.08 * u, 0.66 * u),
			}
			for idx, offset in ipairs(topPuffs) do
				makeDecorPart(
					head,
					hairFolder,
					"CurlyPuffTop_" .. tostring(idx),
					Vector3.new(0.64 * u, 0.58 * u, 0.64 * u),
					CFrame.new(offset),
					hairColor,
					Enum.Material.SmoothPlastic,
					Enum.PartType.Ball
				)
			end
		end

	elseif hairStyle == "Spiky" then
		-- Back/side base hair
		makeDecorPart(
			head,
			hairFolder,
			"HairBack",
			Vector3.new(headSize + 0.12 * u, 1.30 * u, 0.34 * u),
			CFrame.new(0, 0.22 * u, h + 0.06 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"HairSideLeft",
			Vector3.new(0.20 * u, 0.90 * u, 1.25 * u),
			CFrame.new(-(h + 0.04 * u), 0.32 * u, 0.24 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"HairSideRight",
			Vector3.new(0.20 * u, 0.90 * u, 1.25 * u),
			CFrame.new(h + 0.04 * u, 0.32 * u, 0.24 * u),
			hairColor
		)
		if not hasHat then
			makeDecorPart(
				head,
				hairFolder,
				"HairCrown",
				Vector3.new(headSize + 0.14 * u, 0.34 * u, headSize + 0.14 * u),
				CFrame.new(0, h + 0.08 * u, 0.04 * u),
				hairColor
			)
			local spikes = {
				{ Pos = Vector3.new(-0.46 * u, h + 0.34 * u, -0.36 * u), Rot = CFrame.Angles(math.rad(-18), 0, math.rad(16)) },
				{ Pos = Vector3.new(0.02 * u, h + 0.42 * u, -0.44 * u), Rot = CFrame.Angles(math.rad(-22), 0, math.rad(-4)) },
				{ Pos = Vector3.new(0.48 * u, h + 0.32 * u, -0.30 * u), Rot = CFrame.Angles(math.rad(-16), 0, math.rad(-18)) },
				{ Pos = Vector3.new(-0.24 * u, h + 0.38 * u, 0.22 * u), Rot = CFrame.Angles(math.rad(14), 0, math.rad(12)) },
				{ Pos = Vector3.new(0.32 * u, h + 0.36 * u, 0.26 * u), Rot = CFrame.Angles(math.rad(16), 0, math.rad(-14)) },
			}
			for idx, sp in ipairs(spikes) do
				makeDecorPart(
					head,
					hairFolder,
					"HairSpike_" .. tostring(idx),
					Vector3.new(0.32 * u, 0.56 * u, 0.32 * u),
					CFrame.new(sp.Pos) * sp.Rot,
					hairColor
				)
			end
		end

	elseif hairStyle == "Bob" then
		-- Side framing locks + back hair + bangs
		makeDecorPart(
			head,
			hairFolder,
			"BobBack",
			Vector3.new(headSize + 0.22 * u, 1.72 * u, 0.36 * u),
			CFrame.new(0, -0.02 * u, h + 0.08 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"BobLeft",
			Vector3.new(0.28 * u, 1.56 * u, 1.38 * u),
			CFrame.new(-(h + 0.08 * u), -0.02 * u, 0.24 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"BobRight",
			Vector3.new(0.28 * u, 1.56 * u, 1.38 * u),
			CFrame.new(h + 0.08 * u, -0.02 * u, 0.24 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"BobBangs",
			Vector3.new(1.66 * u, 0.30 * u, 0.22 * u),
			CFrame.new(0, h - 0.14 * u, -(h + 0.04 * u)),
			hairColor
		)
		if not hasHat then
			makeDecorPart(
				head,
				hairFolder,
				"BobCrown",
				Vector3.new(headSize + 0.20 * u, 0.36 * u, headSize + 0.20 * u),
				CFrame.new(0, h + 0.10 * u, 0.06 * u),
				hairColor
			)
		end

	else
		-- SidePart: sculpted crown + side sweep
		makeDecorPart(
			head,
			hairFolder,
			"SidePartBack",
			Vector3.new(headSize + 0.12 * u, 1.24 * u, 0.32 * u),
			CFrame.new(0, 0.24 * u, h + 0.06 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"SidePartLeft",
			Vector3.new(0.20 * u, 0.96 * u, 1.30 * u),
			CFrame.new(-(h + 0.04 * u), 0.30 * u, 0.22 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"SidePartRight",
			Vector3.new(0.20 * u, 0.96 * u, 1.30 * u),
			CFrame.new(h + 0.04 * u, 0.30 * u, 0.22 * u),
			hairColor
		)
		makeDecorPart(
			head,
			hairFolder,
			"SidePartSweep",
			Vector3.new(1.26 * u, 0.28 * u, 0.26 * u),
			CFrame.new(-0.18 * u, h - 0.08 * u, -(h + 0.05 * u)) * CFrame.Angles(0, 0, math.rad(10)),
			hairColor
		)
		if not hasHat then
			makeDecorPart(
				head,
				hairFolder,
				"SidePartCrown",
				Vector3.new(headSize + 0.16 * u, 0.36 * u, headSize + 0.16 * u),
				CFrame.new(0, h + 0.10 * u, 0.02 * u),
				hairColor
			)
		end
	end
end

--[[
	Builds winter headwear (Beanie, SantaNightcap, or Earmuffs) welded to Head.
]]
local function buildHeadwear(
	head: Part,
	headwear: HeadwearStyle,
	palette: OutfitPalette
)
	if headwear == "None" then
		return
	end

	local hatFolder = Instance.new("Folder")
	hatFolder.Name = "Headwear"
	hatFolder.Parent = head

	local headSize = head.Size.X
	local h = headSize * 0.5
	local u = headSize / 1.8

	if headwear == "Beanie" then
		-- Ribbed knit cuff wrapping forehead/crown
		makeDecorPart(
			head,
			hatFolder,
			"BeanieCuff",
			Vector3.new(headSize + 0.24 * u, 0.42 * u, headSize + 0.24 * u),
			CFrame.new(0, h - 0.04 * u, 0),
			palette.Trim,
			Enum.Material.Fabric
		)
		-- Main beanie dome
		makeDecorPart(
			head,
			hatFolder,
			"BeanieDome",
			Vector3.new(headSize + 0.08 * u, 0.62 * u, headSize + 0.08 * u),
			CFrame.new(0, h + 0.38 * u, 0.04 * u),
			palette.Secondary,
			Enum.Material.Fabric
		)
		makeDecorPart(
			head,
			hatFolder,
			"BeanieTopStripe",
			Vector3.new(headSize * 0.82, 0.22 * u, headSize * 0.82),
			CFrame.new(0, h + 0.72 * u, 0.06 * u),
			palette.Primary,
			Enum.Material.Fabric
		)
		-- Fluffy pom-pom
		makeDecorPart(
			head,
			hatFolder,
			"BeaniePomPom",
			Vector3.new(0.46 * u, 0.46 * u, 0.46 * u),
			CFrame.new(0, h + 0.98 * u, 0.08 * u),
			palette.Trim,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)

	elseif headwear == "SantaNightcap" then
		local capRed = Color3.fromRGB(196, 42, 50)
		local fluffWhite = Color3.fromRGB(246, 248, 252)
		-- Fuzzy white brim
		makeDecorPart(
			head,
			hatFolder,
			"NightcapBrim",
			Vector3.new(headSize + 0.28 * u, 0.36 * u, headSize + 0.28 * u),
			CFrame.new(0, h - 0.02 * u, 0),
			fluffWhite,
			Enum.Material.Fabric
		)
		-- Red cap base
		makeDecorPart(
			head,
			hatFolder,
			"NightcapBase",
			Vector3.new(headSize * 0.94, 0.56 * u, headSize * 0.94),
			CFrame.new(0, h + 0.36 * u, 0.04 * u),
			capRed,
			Enum.Material.Fabric
		)
		-- Drooping tail segments leaning off to the side
		makeDecorPart(
			head,
			hatFolder,
			"NightcapMid",
			Vector3.new(1.06 * u, 0.58 * u, 1.06 * u),
			CFrame.new(0.28 * u, h + 0.76 * u, 0.14 * u) * CFrame.Angles(0, 0, math.rad(-26)),
			capRed,
			Enum.Material.Fabric
		)
		makeDecorPart(
			head,
			hatFolder,
			"NightcapTip",
			Vector3.new(0.58 * u, 0.62 * u, 0.58 * u),
			CFrame.new(0.76 * u, h + 0.68 * u, 0.24 * u) * CFrame.Angles(0, 0, math.rad(-68)),
			capRed,
			Enum.Material.Fabric
		)
		makeDecorPart(
			head,
			hatFolder,
			"NightcapPom",
			Vector3.new(0.42 * u, 0.42 * u, 0.42 * u),
			CFrame.new(1.08 * u, h + 0.52 * u, 0.28 * u),
			fluffWhite,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)

	elseif headwear == "Earmuffs" then
		-- Arched headband across top of head
		makeDecorPart(
			head,
			hatFolder,
			"EarmuffBandTop",
			Vector3.new(headSize + 0.24 * u, 0.14 * u, 0.24 * u),
			CFrame.new(0, h + 0.24 * u, 0),
			palette.Primary,
			Enum.Material.SmoothPlastic
		)
		makeDecorPart(
			head,
			hatFolder,
			"EarmuffBandLeft",
			Vector3.new(0.14 * u, h + 0.28 * u, 0.22 * u),
			CFrame.new(-(h + 0.12 * u), h * 0.5 + 0.12 * u, 0),
			palette.Primary,
			Enum.Material.SmoothPlastic
		)
		makeDecorPart(
			head,
			hatFolder,
			"EarmuffBandRight",
			Vector3.new(0.14 * u, h + 0.28 * u, 0.22 * u),
			CFrame.new(h + 0.12 * u, h * 0.5 + 0.12 * u, 0),
			palette.Primary,
			Enum.Material.SmoothPlastic
		)
		-- Two fluffy ear pads
		makeDecorPart(
			head,
			hatFolder,
			"EarmuffPadLeft",
			Vector3.new(0.32 * u, 0.62 * u, 0.62 * u),
			CFrame.new(-(h + 0.14 * u), 0.04 * u, 0),
			palette.Secondary,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		makeDecorPart(
			head,
			hatFolder,
			"EarmuffPadRight",
			Vector3.new(0.32 * u, 0.62 * u, 0.62 * u),
			CFrame.new(h + 0.14 * u, 0.04 * u, 0),
			palette.Secondary,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
	end
end

--[[
	Builds optional Glasses and RosyCheeks accessories welded to Head.
]]
local function buildFaceAccessories(
	head: Part,
	hasGlasses: boolean,
	hasRosyCheeks: boolean,
	rng: Random
)
	if not hasGlasses and not hasRosyCheeks then
		return
	end

	local accFolder = Instance.new("Folder")
	accFolder.Name = "FaceAccessories"
	accFolder.Parent = head

	local headSize = head.Size.X
	local h = headSize * 0.5
	local u = headSize / 1.8

	if hasGlasses then
		local frameColors = {
			Color3.fromRGB(36, 36, 44),
			Color3.fromRGB(168, 128, 62),
			Color3.fromRGB(116, 62, 42),
		}
		local frameColor = pickRandom(frameColors, rng)
		local zFront = -(h + 0.11 * u)
		local eyeY = 0.14 * u

		-- Left & Right lenses + top/bottom rims
		for _, side in ipairs({ { Name = "Left", X = -0.38 * u }, { Name = "Right", X = 0.38 * u } }) do
			makeDecorPart(
				head,
				accFolder,
				"GlassesLens" .. side.Name,
				Vector3.new(0.46 * u, 0.36 * u, 0.04 * u),
				CFrame.new(side.X, eyeY, zFront),
				Color3.fromRGB(215, 238, 255),
				Enum.Material.Glass,
				nil,
				0.65
			)
			makeDecorPart(
				head,
				accFolder,
				"GlassesRimTop" .. side.Name,
				Vector3.new(0.52 * u, 0.06 * u, 0.07 * u),
				CFrame.new(side.X, eyeY + 0.20 * u, zFront),
				frameColor
			)
			makeDecorPart(
				head,
				accFolder,
				"GlassesRimBottom" .. side.Name,
				Vector3.new(0.52 * u, 0.06 * u, 0.07 * u),
				CFrame.new(side.X, eyeY - 0.20 * u, zFront),
				frameColor
			)
			makeDecorPart(
				head,
				accFolder,
				"GlassesRimOuter" .. side.Name,
				Vector3.new(0.06 * u, 0.44 * u, 0.07 * u),
				CFrame.new(side.X + (if side.X < 0 then -0.24 * u else 0.24 * u), eyeY, zFront),
				frameColor
			)
		end
		-- Nose bridge
		makeDecorPart(
			head,
			accFolder,
			"GlassesBridge",
			Vector3.new(0.32 * u, 0.06 * u, 0.07 * u),
			CFrame.new(0, eyeY + 0.06 * u, zFront),
			frameColor
		)
	end

	if hasRosyCheeks then
		local blushColor = Color3.fromRGB(242, 146, 152)
		makeDecorPart(
			head,
			accFolder,
			"RosyCheekLeft",
			Vector3.new(0.28 * u, 0.16 * u, 0.06 * u),
			CFrame.new(-0.56 * u, -0.14 * u, -(h + 0.02 * u)),
			blushColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			0.38
		)
		makeDecorPart(
			head,
			accFolder,
			"RosyCheekRight",
			Vector3.new(0.28 * u, 0.16 * u, 0.06 * u),
			CFrame.new(0.56 * u, -0.14 * u, -(h + 0.02 * u)),
			blushColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball,
			0.38
		)
	end
end

--[[
	Builds expressive dynamic face parts inside Head.FaceParts with named Welds on Head.
]]
local function buildDynamicFace(head: Part, hairColor: Color3)
	local faceFolder = Instance.new("Folder")
	faceFolder.Name = "FaceParts"
	faceFolder.Parent = head

	local headSize = head.Size.X
	local h = headSize * 0.5
	local u = headSize / 1.8

	-- Keep brows readable even for very light hair
	local browColor = if (hairColor.R + hairColor.G + hairColor.B) > 2.2
		then darkenColor(hairColor, 0.65)
		else darkenColor(hairColor, 0.85)

	local eyeColor = Color3.fromRGB(24, 24, 34)
	local shineColor = Color3.fromRGB(255, 255, 255)

	-- Eyes + Eye Shines
	local leftEyeOffset = CFrame.new(-0.38 * u, 0.14 * u, -(h + 0.03 * u))
	local leftEye = makePart({
		Name = "LeftEye",
		Size = Vector3.new(0.24 * u, 0.32 * u, 0.08 * u),
		CFrame = head.CFrame * leftEyeOffset,
		Color = eyeColor,
		Parent = faceFolder,
	})
	makeArticulatedWeld("LeftEyeWeld", head, leftEye, leftEyeOffset)

	local leftShine = makePart({
		Name = "LeftEyeShine",
		Size = Vector3.new(0.08 * u, 0.08 * u, 0.04 * u),
		CFrame = leftEye.CFrame * CFrame.new(-0.05 * u, 0.07 * u, -0.04 * u),
		Color = shineColor,
		Parent = faceFolder,
	})
	weldTo(leftEye, leftShine)

	local rightEyeOffset = CFrame.new(0.38 * u, 0.14 * u, -(h + 0.03 * u))
	local rightEye = makePart({
		Name = "RightEye",
		Size = Vector3.new(0.24 * u, 0.32 * u, 0.08 * u),
		CFrame = head.CFrame * rightEyeOffset,
		Color = eyeColor,
		Parent = faceFolder,
	})
	makeArticulatedWeld("RightEyeWeld", head, rightEye, rightEyeOffset)

	local rightShine = makePart({
		Name = "RightEyeShine",
		Size = Vector3.new(0.08 * u, 0.08 * u, 0.04 * u),
		CFrame = rightEye.CFrame * CFrame.new(-0.05 * u, 0.07 * u, -0.04 * u),
		Color = shineColor,
		Parent = faceFolder,
	})
	weldTo(rightEye, rightShine)

	-- Eyebrows
	local leftBrowOffset = CFrame.new(-0.38 * u, 0.42 * u, -(h + 0.05 * u))
	local leftBrow = makePart({
		Name = "LeftBrow",
		Size = Vector3.new(0.36 * u, 0.09 * u, 0.08 * u),
		CFrame = head.CFrame * leftBrowOffset,
		Color = browColor,
		Parent = faceFolder,
	})
	makeArticulatedWeld("LeftBrowWeld", head, leftBrow, leftBrowOffset)

	local rightBrowOffset = CFrame.new(0.38 * u, 0.42 * u, -(h + 0.05 * u))
	local rightBrow = makePart({
		Name = "RightBrow",
		Size = Vector3.new(0.36 * u, 0.09 * u, 0.08 * u),
		CFrame = head.CFrame * rightBrowOffset,
		Color = browColor,
		Parent = faceFolder,
	})
	makeArticulatedWeld("RightBrowWeld", head, rightBrow, rightBrowOffset)

	-- Mouth
	local mouthOffset = CFrame.new(0, -0.34 * u, -(h + 0.04 * u))
	local mouth = makePart({
		Name = "Mouth",
		Size = Vector3.new(0.34 * u, 0.09 * u, 0.08 * u),
		CFrame = head.CFrame * mouthOffset,
		Color = Color3.fromRGB(165, 78, 82),
		Parent = faceFolder,
	})
	makeArticulatedWeld("MouthWeld", head, mouth, mouthOffset)

	-- SweatDrop (hidden by default; visible in Nervous / Shocked)
	local sweatOffset = CFrame.new(0.64 * u, 0.48 * u, -(h + 0.05 * u))
	local sweatDrop = makePart({
		Name = "SweatDrop",
		Size = Vector3.new(0.14 * u, 0.24 * u, 0.10 * u),
		CFrame = head.CFrame * sweatOffset,
		Color = Color3.fromRGB(110, 215, 255),
		Material = Enum.Material.Glass,
		Shape = Enum.PartType.Ball,
		Transparency = 1,
		Parent = faceFolder,
	})
	makeArticulatedWeld("SweatDropWeld", head, sweatDrop, sweatOffset)

	-- Tears (hidden by default; visible in Crying)
	local tearLeftOffset = CFrame.new(-0.38 * u, -0.14 * u, -(h + 0.05 * u))
	local tearLeft = makePart({
		Name = "TearLeft",
		Size = Vector3.new(0.13 * u, 0.34 * u, 0.07 * u),
		CFrame = head.CFrame * tearLeftOffset,
		Color = Color3.fromRGB(125, 210, 255),
		Material = Enum.Material.Glass,
		Transparency = 1,
		Parent = faceFolder,
	})
	makeArticulatedWeld("TearLeftWeld", head, tearLeft, tearLeftOffset)

	local tearRightOffset = CFrame.new(0.38 * u, -0.14 * u, -(h + 0.05 * u))
	local tearRight = makePart({
		Name = "TearRight",
		Size = Vector3.new(0.13 * u, 0.34 * u, 0.07 * u),
		CFrame = head.CFrame * tearRightOffset,
		Color = Color3.fromRGB(125, 210, 255),
		Material = Enum.Material.Glass,
		Transparency = 1,
		Parent = faceFolder,
	})
	makeArticulatedWeld("TearRightWeld", head, tearRight, tearRightOffset)
end

--[[
	Builds a festive held prop welded cleanly to the RightArm hand area.
]]
local function buildHeldProp(
	rightArm: Part,
	propType: HeldPropType,
	palette: OutfitPalette,
	scale: number
)
	local propFolder = Instance.new("Folder")
	propFolder.Name = "HeldProp"
	propFolder.Parent = rightArm

	local s = scale
	-- Hand center is near (0, -0.96 * s, 0) in RightArm local space
	local handOrigin = CFrame.new(0, -0.96 * s, -0.44 * s)

	if propType == "CocoaMug" then
		local mugColor = if palette.Name == "CozyCrimson"
			then Color3.fromRGB(48, 128, 78)
			else Color3.fromRGB(194, 48, 56)
		-- Upright mug cylinder (Cylinder axis is X, so rotate 90 deg around Z)
		makeDecorPart(
			rightArm,
			propFolder,
			"CocoaMugBody",
			Vector3.new(0.56 * s, 0.52 * s, 0.52 * s),
			handOrigin * CFrame.Angles(0, 0, math.rad(90)),
			mugColor,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		-- Mug handle
		makeDecorPart(
			rightArm,
			propFolder,
			"CocoaMugHandle",
			Vector3.new(0.10 * s, 0.30 * s, 0.22 * s),
			handOrigin * CFrame.new(0, 0, 0.30 * s),
			Color3.fromRGB(244, 240, 232)
		)
		-- Hot cocoa top
		makeDecorPart(
			rightArm,
			propFolder,
			"CocoaLiquid",
			Vector3.new(0.08 * s, 0.44 * s, 0.44 * s),
			handOrigin * CFrame.new(0, 0.25 * s, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(86, 48, 28),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		-- Floating marshmallow
		makeDecorPart(
			rightArm,
			propFolder,
			"Marshmallow",
			Vector3.new(0.16 * s, 0.14 * s, 0.16 * s),
			handOrigin * CFrame.new(0.06 * s, 0.32 * s, -0.05 * s),
			Color3.fromRGB(252, 248, 242)
		)

	elseif propType == "CookiePlate" then
		local plateCF = CFrame.new(0, -0.92 * s, -0.62 * s)
		-- White ceramic plate
		makeDecorPart(
			rightArm,
			propFolder,
			"Plate",
			Vector3.new(0.10 * s, 1.02 * s, 1.02 * s),
			plateCF * CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(246, 246, 250),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		-- 3 Chocolate-chip cookies
		local cookieOffsets = {
			Vector3.new(-0.20 * s, 0.08 * s, -0.14 * s),
			Vector3.new(0.22 * s, 0.08 * s, -0.10 * s),
			Vector3.new(0.02 * s, 0.14 * s, 0.16 * s),
		}
		for idx, offset in ipairs(cookieOffsets) do
			makeDecorPart(
				rightArm,
				propFolder,
				"Cookie_" .. tostring(idx),
				Vector3.new(0.08 * s, 0.34 * s, 0.34 * s),
				plateCF * CFrame.new(offset) * CFrame.Angles(0, 0, math.rad(90)),
				Color3.fromRGB(198, 146, 86),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
			makeDecorPart(
				rightArm,
				propFolder,
				"CookieChip_" .. tostring(idx),
				Vector3.new(0.07 * s, 0.06 * s, 0.07 * s),
				plateCF * CFrame.new(offset + Vector3.new(0.05 * s, 0.05 * s, -0.04 * s)),
				Color3.fromRGB(58, 36, 24)
			)
		end

	elseif propType == "CandyCane" then
		local caneCF = CFrame.new(0, -0.96 * s, -0.34 * s) * CFrame.Angles(math.rad(-24), 0, 0)
		local red = Color3.fromRGB(216, 44, 52)
		local white = Color3.fromRGB(248, 248, 252)
		for i = 0, 4 do
			local segColor = if (i % 2 == 0) then red else white
			makeDecorPart(
				rightArm,
				propFolder,
				"CandyStem_" .. tostring(i),
				Vector3.new(0.16 * s, 0.24 * s, 0.16 * s),
				caneCF * CFrame.new(0, (-0.18 + i * 0.24) * s, 0),
				segColor
			)
		end
		-- Curved top hook
		makeDecorPart(
			rightArm,
			propFolder,
			"CandyHookTop",
			Vector3.new(0.16 * s, 0.16 * s, 0.32 * s),
			caneCF * CFrame.new(0, 0.96 * s, -0.14 * s),
			white
		)
		makeDecorPart(
			rightArm,
			propFolder,
			"CandyHookTip",
			Vector3.new(0.16 * s, 0.24 * s, 0.16 * s),
			caneCF * CFrame.new(0, 0.80 * s, -0.28 * s),
			red
		)

	elseif propType == "TeddyPlushie" then
		local bearCF = CFrame.new(0, -0.94 * s, -0.52 * s) * CFrame.Angles(math.rad(10), math.rad(12), 0)
		local fur = Color3.fromRGB(148, 96, 56)
		local snoutColor = Color3.fromRGB(204, 158, 114)
		-- Body
		makeDecorPart(
			rightArm,
			propFolder,
			"TeddyBody",
			Vector3.new(0.52 * s, 0.56 * s, 0.44 * s),
			bearCF,
			fur,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		-- Head
		makeDecorPart(
			rightArm,
			propFolder,
			"TeddyHead",
			Vector3.new(0.48 * s, 0.46 * s, 0.46 * s),
			bearCF * CFrame.new(0, 0.44 * s, 0),
			fur,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		-- Ears
		makeDecorPart(
			rightArm,
			propFolder,
			"TeddyEarL",
			Vector3.new(0.18 * s, 0.18 * s, 0.14 * s),
			bearCF * CFrame.new(-0.18 * s, 0.64 * s, 0),
			fur,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		makeDecorPart(
			rightArm,
			propFolder,
			"TeddyEarR",
			Vector3.new(0.18 * s, 0.18 * s, 0.14 * s),
			bearCF * CFrame.new(0.18 * s, 0.64 * s, 0),
			fur,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		-- Snout & festive red ribbon
		makeDecorPart(
			rightArm,
			propFolder,
			"TeddySnout",
			Vector3.new(0.18 * s, 0.14 * s, 0.14 * s),
			bearCF * CFrame.new(0, 0.40 * s, -0.22 * s),
			snoutColor,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		makeDecorPart(
			rightArm,
			propFolder,
			"TeddyBow",
			Vector3.new(0.30 * s, 0.10 * s, 0.10 * s),
			bearCF * CFrame.new(0, 0.22 * s, -0.22 * s),
			Color3.fromRGB(204, 42, 50),
			Enum.Material.Fabric
		)

	elseif propType == "Snowball" then
		makeDecorPart(
			rightArm,
			propFolder,
			"HeldSnowball",
			Vector3.new(0.56 * s, 0.56 * s, 0.56 * s),
			CFrame.new(0, -0.96 * s, -0.44 * s),
			Color3.fromRGB(240, 248, 255),
			Enum.Material.Snow,
			Enum.PartType.Ball
		)

	else
		-- Slingshot: wooden Y-fork + elastic red band
		local slingCF = CFrame.new(0, -0.96 * s, -0.36 * s) * CFrame.Angles(math.rad(-20), 0, 0)
		local wood = Color3.fromRGB(128, 82, 46)
		makeDecorPart(
			rightArm,
			propFolder,
			"SlingshotHandle",
			Vector3.new(0.14 * s, 0.46 * s, 0.14 * s),
			slingCF * CFrame.new(0, 0.08 * s, 0),
			wood,
			Enum.Material.Wood
		)
		makeDecorPart(
			rightArm,
			propFolder,
			"SlingshotForkLeft",
			Vector3.new(0.12 * s, 0.44 * s, 0.12 * s),
			slingCF * CFrame.new(-0.18 * s, 0.46 * s, 0) * CFrame.Angles(0, 0, math.rad(28)),
			wood,
			Enum.Material.Wood
		)
		makeDecorPart(
			rightArm,
			propFolder,
			"SlingshotForkRight",
			Vector3.new(0.12 * s, 0.44 * s, 0.12 * s),
			slingCF * CFrame.new(0.18 * s, 0.46 * s, 0) * CFrame.Angles(0, 0, math.rad(-28)),
			wood,
			Enum.Material.Wood
		)
		makeDecorPart(
			rightArm,
			propFolder,
			"SlingshotBand",
			Vector3.new(0.56 * s, 0.06 * s, 0.08 * s),
			slingCF * CFrame.new(0, 0.62 * s, 0.04 * s),
			Color3.fromRGB(214, 52, 58)
		)
	end
end

local function getEyeHeightForState(state: Types.NPCFaceState, u: number): (number, number)
	if state == "Shocked" then
		return 0.28 * u, 0.40 * u
	elseif state == "Excited" then
		return 0.28 * u, 0.38 * u
	elseif state == "Happy" then
		return 0.25 * u, 0.34 * u
	elseif state == "Crying" then
		return 0.24 * u, 0.24 * u
	elseif state == "Nervous" then
		return 0.25 * u, 0.34 * u
	else
		-- Idle, EvilGrin
		return 0.24 * u, 0.32 * u
	end
end

--[[
	Updates the NPC's facial expression (brows, eyes, mouth, sweat drop, tears) in-place.
]]
function NPCRigBuilder.ApplyFaceState(npcModel: Model, state: Types.NPCFaceState)
	if not npcModel or not npcModel.Parent then
		return
	end

	local headInst = npcModel:FindFirstChild("Head")
	if not headInst or not headInst:IsA("BasePart") then
		return
	end
	local head = headInst :: BasePart
	local faceFolder = head:FindFirstChild("FaceParts")
	if not faceFolder then
		return
	end

	local headSize = head.Size.X
	local h = headSize * 0.5
	local u = headSize / 1.8

	local leftEye = faceFolder:FindFirstChild("LeftEye") :: BasePart?
	local rightEye = faceFolder:FindFirstChild("RightEye") :: BasePart?
	local mouth = faceFolder:FindFirstChild("Mouth") :: BasePart?
	local sweatDrop = faceFolder:FindFirstChild("SweatDrop") :: BasePart?
	local tearLeft = faceFolder:FindFirstChild("TearLeft") :: BasePart?
	local tearRight = faceFolder:FindFirstChild("TearRight") :: BasePart?

	local leftBrowWeld = head:FindFirstChild("LeftBrowWeld") :: Weld?
	local rightBrowWeld = head:FindFirstChild("RightBrowWeld") :: Weld?
	local mouthWeld = head:FindFirstChild("MouthWeld") :: Weld?

	local isBlinking = npcModel:GetAttribute("IsEyeBlinking") == true
	local eyeW, eyeH = getEyeHeightForState(state, u)
	if not isBlinking then
		if leftEye then
			leftEye.Size = Vector3.new(eyeW, eyeH, 0.08 * u)
		end
		if rightEye then
			rightEye.Size = Vector3.new(eyeW, eyeH, 0.08 * u)
		end
	end

	local browY = 0.42 * u
	local leftBrowDeg = 0
	local rightBrowDeg = 0
	local mouthSize = Vector3.new(0.34 * u, 0.09 * u, 0.08 * u)
	local mouthColor = Color3.fromRGB(165, 78, 82)
	local mouthY = -0.34 * u
	local mouthDeg = 0
	local sweatAlpha = 1
	local tearAlpha = 1

	if state == "Idle" then
		browY = 0.42 * u
		leftBrowDeg = 0
		rightBrowDeg = 0
		mouthSize = Vector3.new(0.34 * u, 0.09 * u, 0.08 * u)
		mouthColor = Color3.fromRGB(165, 78, 82)
		mouthY = -0.34 * u

	elseif state == "Happy" then
		browY = 0.48 * u
		leftBrowDeg = 8
		rightBrowDeg = -8
		mouthSize = Vector3.new(0.54 * u, 0.18 * u, 0.08 * u)
		mouthColor = Color3.fromRGB(232, 108, 118)
		mouthY = -0.33 * u

	elseif state == "Excited" then
		browY = 0.54 * u
		leftBrowDeg = 12
		rightBrowDeg = -12
		mouthSize = Vector3.new(0.46 * u, 0.34 * u, 0.09 * u)
		mouthColor = Color3.fromRGB(215, 72, 92)
		mouthY = -0.34 * u

	elseif state == "Shocked" then
		browY = 0.56 * u
		leftBrowDeg = 14
		rightBrowDeg = -14
		mouthSize = Vector3.new(0.34 * u, 0.44 * u, 0.09 * u)
		mouthColor = Color3.fromRGB(48, 28, 36)
		mouthY = -0.36 * u
		sweatAlpha = 0.15

	elseif state == "EvilGrin" then
		browY = 0.41 * u
		-- Inner ends angled down toward center for mischievous V-brows
		leftBrowDeg = -22
		rightBrowDeg = 22
		mouthSize = Vector3.new(0.60 * u, 0.16 * u, 0.08 * u)
		mouthColor = Color3.fromRGB(246, 246, 250)
		mouthY = -0.33 * u
		mouthDeg = 6

	elseif state == "Crying" then
		browY = 0.45 * u
		-- Inner ends angled up for sad worried brows
		leftBrowDeg = 20
		rightBrowDeg = -20
		mouthSize = Vector3.new(0.38 * u, 0.22 * u, 0.08 * u)
		mouthColor = Color3.fromRGB(72, 38, 48)
		mouthY = -0.38 * u
		tearAlpha = 0.20

	elseif state == "Nervous" then
		browY = 0.47 * u
		leftBrowDeg = 14
		rightBrowDeg = -14
		mouthSize = Vector3.new(0.28 * u, 0.11 * u, 0.08 * u)
		mouthColor = Color3.fromRGB(115, 68, 72)
		mouthY = -0.35 * u
		mouthDeg = -8
		sweatAlpha = 0.15
	end

	if leftBrowWeld then
		leftBrowWeld.C0 = CFrame.new(-0.38 * u, browY, -(h + 0.05 * u)) * CFrame.Angles(0, 0, math.rad(leftBrowDeg))
	end
	if rightBrowWeld then
		rightBrowWeld.C0 = CFrame.new(0.38 * u, browY, -(h + 0.05 * u)) * CFrame.Angles(0, 0, math.rad(rightBrowDeg))
	end
	if mouth then
		mouth.Size = mouthSize
		mouth.Color = mouthColor
	end
	if mouthWeld then
		mouthWeld.C0 = CFrame.new(0, mouthY, -(h + 0.04 * u)) * CFrame.Angles(0, 0, math.rad(mouthDeg))
	end
	if sweatDrop then
		sweatDrop.Transparency = sweatAlpha
	end
	if tearLeft then
		tearLeft.Transparency = tearAlpha
	end
	if tearRight then
		tearRight.Transparency = tearAlpha
	end

	if npcModel:GetAttribute("FaceState") ~= state then
		npcModel:SetAttribute("FaceState", state)
	end
end

--[[
	Smoothly toggles eye blinking without fighting ApplyFaceState.
]]
function NPCRigBuilder.SetEyeBlink(npcModel: Model, isBlinking: boolean)
	if not npcModel or not npcModel.Parent then
		return
	end

	local headInst = npcModel:FindFirstChild("Head")
	if not headInst or not headInst:IsA("BasePart") then
		return
	end
	local head = headInst :: BasePart
	local faceFolder = head:FindFirstChild("FaceParts")
	if not faceFolder then
		return
	end

	npcModel:SetAttribute("IsEyeBlinking", isBlinking)

	local u = head.Size.X / 1.8
	local leftEye = faceFolder:FindFirstChild("LeftEye") :: BasePart?
	local rightEye = faceFolder:FindFirstChild("RightEye") :: BasePart?
	local leftShine = faceFolder:FindFirstChild("LeftEyeShine") :: BasePart?
	local rightShine = faceFolder:FindFirstChild("RightEyeShine") :: BasePart?

	if isBlinking then
		local blinkSize = Vector3.new(0.26 * u, 0.06 * u, 0.08 * u)
		if leftEye then
			leftEye.Size = blinkSize
		end
		if rightEye then
			rightEye.Size = blinkSize
		end
		if leftShine then
			leftShine.Transparency = 1
		end
		if rightShine then
			rightShine.Transparency = 1
		end
	else
		local currentState = (npcModel:GetAttribute("FaceState") or "Idle") :: any
		local eyeW, eyeH = getEyeHeightForState(currentState, u)
		local openSize = Vector3.new(eyeW, eyeH, 0.08 * u)
		if leftEye then
			leftEye.Size = openSize
		end
		if rightEye then
			rightEye.Size = openSize
		end
		if leftShine then
			leftShine.Transparency = 0
		end
		if rightShine then
			rightShine.Transparency = 0
		end
	end
end

--[[
	Constructs a cozy, expressive, articulated holiday NPC rig with full compatibility
	for NPCService, InteractionController, and client-side animation controllers.
]]
function NPCRigBuilder.BuildNPCRig(npcData: Types.NPCData, spawnCFrame: CFrame, parent: Instance): Model
	local npcModel = Instance.new("Model")
	npcModel.Name = npcData.Name

	local seed = hashSeed(npcData.ID .. "|" .. npcData.Name)
	local rng = Random.new(seed)

	local isKid = (npcData.Type == "Kid")
	local scale = if isKid then 0.78 else 1.06
	local headSize = if isKid then 1.92 * scale else 1.75 * scale

	local skinColor = pickRandom(SKIN_TONES, rng)
	local palette = choosePalette(isKid, rng)
	local outfitStyle: OutfitStyle = chooseOutfitStyle(isKid, rng) :: any
	local hairStyle: HairStyle = pickRandom(HAIR_STYLES, rng) :: any
	local headwear: HeadwearStyle = chooseHeadwear(isKid, rng) :: any

	local hairColor = if (not isKid and rng:NextNumber() < 0.18)
		then SILVER_WHITE_HAIR
		else pickRandom(HAIR_COLORS_BASE, rng)

	local hasGlasses = rng:NextNumber() < 0.35
	local hasRosyCheeks = if isKid
		then rng:NextNumber() < 0.75
		else (npcData.Reputation == "Good" and rng:NextNumber() < 0.35)
	local useSlippers = (outfitStyle == "HolidayPajamas") or (isKid and rng:NextNumber() < 0.55)
	local heldProp: HeldPropType = chooseHeldProp(npcData, isKid, rng) :: any

	-- Core Articulated Rig Parts (preserving exact names, anchors, collisions, and weld C0s)
	local hrp = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2 * scale, 2 * scale, 1 * scale),
		CFrame = spawnCFrame,
		Color = palette.Primary,
		Material = Enum.Material.Fabric,
		Anchored = true,
		CanCollide = true,
		Massless = false,
		Parent = npcModel,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(headSize, headSize, headSize),
		CFrame = spawnCFrame * CFrame.new(0, 1.9 * scale, 0),
		Color = skinColor,
		Material = Enum.Material.SmoothPlastic,
		Anchored = false,
		CanCollide = false,
		Massless = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("NeckWeld", hrp, head, CFrame.new(0, 1.9 * scale, 0))

	local leftArm = makePart({
		Name = "LeftArm",
		Size = Vector3.new(0.85 * scale, 1.8 * scale, 0.85 * scale),
		CFrame = spawnCFrame * CFrame.new(-1.45 * scale, 0.1 * scale, 0),
		Color = palette.Primary,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Massless = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("LeftShoulderWeld", hrp, leftArm, CFrame.new(-1.45 * scale, 0.1 * scale, 0))

	local rightArm = makePart({
		Name = "RightArm",
		Size = Vector3.new(0.85 * scale, 1.8 * scale, 0.85 * scale),
		CFrame = spawnCFrame * CFrame.new(1.45 * scale, 0.1 * scale, 0),
		Color = palette.Primary,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Massless = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("RightShoulderWeld", hrp, rightArm, CFrame.new(1.45 * scale, 0.1 * scale, 0))

	local leftLeg = makePart({
		Name = "LeftLeg",
		Size = Vector3.new(0.9 * scale, 1.8 * scale, 0.9 * scale),
		CFrame = spawnCFrame * CFrame.new(-0.5 * scale, -1.9 * scale, 0),
		Color = palette.Pants,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Massless = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("LeftHipWeld", hrp, leftLeg, CFrame.new(-0.5 * scale, -1.9 * scale, 0))

	local rightLeg = makePart({
		Name = "RightLeg",
		Size = Vector3.new(0.9 * scale, 1.8 * scale, 0.9 * scale),
		CFrame = spawnCFrame * CFrame.new(0.5 * scale, -1.9 * scale, 0),
		Color = palette.Pants,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Massless = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("RightHipWeld", hrp, rightLeg, CFrame.new(0.5 * scale, -1.9 * scale, 0))

	-- Layered Cozy Holiday Details (all Massless = true, CanCollide = false, Anchored = false)
	buildTorsoOutfit(hrp, outfitStyle, palette, scale, rng)
	buildArmDetails(leftArm, outfitStyle, palette, skinColor, scale)
	buildArmDetails(rightArm, outfitStyle, palette, skinColor, scale)
	buildFootwear(leftLeg, useSlippers, palette, scale)
	buildFootwear(rightLeg, useSlippers, palette, scale)
	buildHair(head, hairStyle, hairColor, headwear == "Beanie" or headwear == "SantaNightcap")
	buildHeadwear(head, headwear, palette)
	buildFaceAccessories(head, hasGlasses, hasRosyCheeks, rng)
	buildDynamicFace(head, hairColor)
	buildHeldProp(rightArm, heldProp, palette, scale)

	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = npcModel

	npcModel.PrimaryPart = hrp

	-- Sync all NPCData onto Attributes for instant Client controller inspection
	npcModel:SetAttribute("IsSantaSquadNPC", true)
	npcModel:SetAttribute("RigScale", scale)
	npcModel:SetAttribute("NPCId", npcData.ID)
	npcModel:SetAttribute("NPCName", npcData.Name)
	npcModel:SetAttribute("NPCType", npcData.Type)
	npcModel:SetAttribute("Reputation", npcData.Reputation)
	npcModel:SetAttribute("ReputationScore", npcData.ReputationScore)
	npcModel:SetAttribute("Personality", npcData.Personality)
	npcModel:SetAttribute("CrimeOrDeed", npcData.CrimeOrDeed)
	npcModel:SetAttribute("HouseId", npcData.HouseId)
	npcModel:SetAttribute("IsResolved", npcData.IsResolved)
	npcModel:SetAttribute("Disguised", npcData.Disguised == true)
	if npcData.RoomName then
		npcModel:SetAttribute("RoomName", npcData.RoomName)
	end
	if npcData.Floor then
		npcModel:SetAttribute("Floor", npcData.Floor)
	end
	npcModel:SetAttribute("FaceState", "Idle")
	npcModel:SetAttribute("NPCLookSeed", seed)

	-- ProximityPrompt for Gift or Punishment selection
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "NPCActionPrompt"
	prompt.ObjectText = string.format("%s (%s)", npcData.Name, npcData.Type)
	prompt.ActionText = "Judge: Gift or Punish"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13
	prompt.RequiresLineOfSight = false
	prompt.Parent = hrp

	npcModel.Parent = parent
	NPCRigBuilder.ApplyFaceState(npcModel, "Idle")

	return npcModel
end

return NPCRigBuilder
