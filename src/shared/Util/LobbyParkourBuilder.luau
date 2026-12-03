--!strict
--[[
	LobbyParkourBuilder.luau
	Procedural 3D builder for the Grand Christmas Tree to Santa's Command Workshop
	rooftop parkour course and Santa's Secret Treasure Vault.
	- Start signpost & gift-box spiral climb up the Grand Christmas Tree
	- Elevated festive platform course along the central corridor (Gift Boxes,
	  Candy-Cane balance beam, Gold Star pads, Snow Clouds, Ice & Sleigh-Bell pads)
	- Rooftop entry bridge onto Santa's Command Workshop (east of WelcomeSign)
	- Ornate Santa's Rooftop Treasure Vault with glowing 3D Treasure Chest &
	  SantaTreasurePrompt (handled server-side by LobbyParkourService)
]]

local LobbyParkourBuilder = {}

local SNOW_COLOR = Color3.fromRGB(238, 246, 255)
local GOLD_COLOR = Color3.fromRGB(245, 198, 62)
local CRIMSON_COLOR = Color3.fromRGB(205, 38, 48)
local EVERGREEN_COLOR = Color3.fromRGB(32, 124, 64)
local ICE_COLOR = Color3.fromRGB(168, 224, 252)

local GIFT_STYLES = {
	{ Box = Color3.fromRGB(212, 46, 56), Ribbon = Color3.fromRGB(255, 218, 72) },
	{ Box = Color3.fromRGB(46, 162, 92), Ribbon = Color3.fromRGB(245, 72, 82) },
	{ Box = Color3.fromRGB(58, 134, 222), Ribbon = Color3.fromRGB(248, 248, 255) },
	{ Box = Color3.fromRGB(162, 74, 212), Ribbon = Color3.fromRGB(255, 222, 92) },
}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Anchored: boolean?,
	CanCollide: boolean?,
	CastShadow: boolean?,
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
	part.Anchored = if props.Anchored ~= nil then props.Anchored else true
	part.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	if props.CastShadow ~= nil then
		part.CastShadow = props.CastShadow
	end
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

--============================================================================
-- Platform Builders (topCenter is the exact walkable top-surface center)
--============================================================================

local function buildGiftPlatform(
	parent: Instance,
	name: string,
	topCenter: Vector3,
	size: Vector3,
	styleIndex: number
)
	local style = GIFT_STYLES[((styleIndex - 1) % #GIFT_STYLES) + 1]
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local centerPos = topCenter - Vector3.new(0, size.Y * 0.5, 0)

	makePart({
		Name = "Box",
		Size = size,
		CFrame = CFrame.new(centerPos),
		Color = style.Box,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "RibbonX",
		Size = Vector3.new(size.X + 0.14, size.Y + 0.1, math.max(0.55, size.Z * 0.18)),
		CFrame = CFrame.new(centerPos),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "RibbonZ",
		Size = Vector3.new(math.max(0.55, size.X * 0.18), size.Y + 0.12, size.Z + 0.14),
		CFrame = CFrame.new(centerPos),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	-- Subtle snow rim along underside for floating silhouette
	makePart({
		Name = "BaseTrim",
		Size = Vector3.new(size.X + 0.35, 0.25, size.Z + 0.35),
		CFrame = CFrame.new(topCenter - Vector3.new(0, size.Y + 0.125, 0)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
end

local function buildStarPad(parent: Instance, name: string, topCenter: Vector3, width: number, height: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local centerPos = topCenter - Vector3.new(0, height * 0.5, 0)

	-- Solid walkable base plate
	makePart({
		Name = "StarBase",
		Size = Vector3.new(width, height, width),
		CFrame = CFrame.new(centerPos),
		Color = Color3.fromRGB(48, 66, 108),
		Material = Enum.Material.Marble,
		Parent = model,
	})
	-- Decorative rotated gold star overlay (non-colliding so footing is flat; offset heights prevent Z-fighting)
	makePart({
		Name = "StarGoldA",
		Size = Vector3.new(width * 0.88, 0.14, width * 0.32),
		CFrame = CFrame.new(topCenter + Vector3.new(0, 0.04, 0)),
		Color = Color3.fromRGB(255, 224, 92),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "StarGoldB",
		Size = Vector3.new(width * 0.32, 0.12, width * 0.88),
		CFrame = CFrame.new(topCenter + Vector3.new(0, 0.055, 0)),
		Color = Color3.fromRGB(255, 224, 92),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "StarRim",
		Size = Vector3.new(width + 0.35, height * 0.55, width + 0.35),
		CFrame = CFrame.new(centerPos),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
end

local function buildSnowCloudPad(parent: Instance, name: string, topCenter: Vector3, width: number, height: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local centerPos = topCenter - Vector3.new(0, height * 0.5, 0)

	-- Flat walkable snow slab
	makePart({
		Name = "CloudTop",
		Size = Vector3.new(width, height, width),
		CFrame = CFrame.new(centerPos),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = model,
	})
	-- Fluffy non-colliding underside cloud puffs
	local puffOffsets = {
		Vector3.new(-width * 0.34, -height * 0.55, -width * 0.28),
		Vector3.new(width * 0.34, -height * 0.55, -width * 0.28),
		Vector3.new(-width * 0.28, -height * 0.6, width * 0.32),
		Vector3.new(width * 0.28, -height * 0.6, width * 0.32),
		Vector3.new(0, -height * 0.78, 0),
	}
	for idx, off in ipairs(puffOffsets) do
		makePart({
			Name = "CloudPuff_" .. tostring(idx),
			Size = Vector3.new(width * 0.52, height * 1.15, width * 0.52),
			CFrame = CFrame.new(centerPos + off),
			Color = Color3.fromRGB(224, 238, 255),
			Material = Enum.Material.Snow,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end
end

local function buildIcePad(parent: Instance, name: string, topCenter: Vector3, width: number, height: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local centerPos = topCenter - Vector3.new(0, height * 0.5, 0)

	makePart({
		Name = "IceBlock",
		Size = Vector3.new(width, height, width),
		CFrame = CFrame.new(centerPos),
		Color = ICE_COLOR,
		Material = Enum.Material.Ice,
		Transparency = 0.12,
		Parent = model,
	})
	makePart({
		Name = "FrostBorder",
		Size = Vector3.new(width + 0.3, 0.30, width + 0.3),
		CFrame = CFrame.new(topCenter - Vector3.new(0, 0.24, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	-- Hanging crystal icicles below
	for _, corner in ipairs({
		Vector3.new(-width * 0.36, -height - 0.7, -width * 0.36),
		Vector3.new(width * 0.36, -height - 0.9, -width * 0.36),
		Vector3.new(-width * 0.36, -height - 0.85, width * 0.36),
		Vector3.new(width * 0.36, -height - 0.65, width * 0.36),
	}) do
		makePart({
			Name = "CrystalIcicle",
			Size = Vector3.new(0.45, 1.5, 0.45),
			CFrame = CFrame.new(topCenter + corner),
			Color = Color3.fromRGB(190, 236, 255),
			Material = Enum.Material.Ice,
			Transparency = 0.25,
			CanCollide = false,
			Parent = model,
		})
	end
end

local function buildSleighBellPad(parent: Instance, name: string, topCenter: Vector3, width: number, height: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local centerPos = topCenter - Vector3.new(0, height * 0.5, 0)

	makePart({
		Name = "BellPlate",
		Size = Vector3.new(width, height, width),
		CFrame = CFrame.new(centerPos),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	makePart({
		Name = "VelvetCenter",
		Size = Vector3.new(width * 0.72, 0.12, width * 0.72),
		CFrame = CFrame.new(topCenter + Vector3.new(0, 0.02, 0)),
		Color = CRIMSON_COLOR,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	-- Decorative jingle bell dome hanging below
	local dome = makePart({
		Name = "BellDome",
		Size = Vector3.new(width * 0.55, width * 0.55, width * 0.55),
		CFrame = CFrame.new(topCenter - Vector3.new(0, height + width * 0.2, 0)),
		Color = Color3.fromRGB(255, 216, 78),
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	dome:SetAttribute("LobbyTwinkle", true)
	dome:SetAttribute("TwinklePhase", 1.2)
end

local function buildCandyCaneBeam(
	parent: Instance,
	name: string,
	topCenter: Vector3,
	width: number,
	height: number,
	length: number
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local segCount = 6
	local segLen = length / segCount
	local startZ = topCenter.Z + length * 0.5

	for i = 1, segCount do
		local isRed = (i % 2 == 1)
		local segZ = startZ - (i - 0.5) * segLen
		makePart({
			Name = "CandySeg_" .. tostring(i),
			Size = Vector3.new(width, height, segLen),
			CFrame = CFrame.new(topCenter.X, topCenter.Y - height * 0.5, segZ),
			Color = if isRed then CRIMSON_COLOR else Color3.fromRGB(248, 250, 255),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end
	-- Gold end-caps (slightly overlapping ends to avoid coplanar face Z-fighting)
	for _, zEnd in ipairs({ -length * 0.5 - 0.22, length * 0.5 + 0.22 }) do
		makePart({
			Name = "BeamCap",
			Size = Vector3.new(width + 0.25, height + 0.2, 0.5),
			CFrame = CFrame.new(topCenter.X, topCenter.Y - height * 0.5, topCenter.Z + zEnd),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
end

--============================================================================
-- Start Signpost at the Grand Christmas Tree
--============================================================================

local function buildStartSignpost(parent: Instance, basePos: Vector3)
	local signModel = Instance.new("Model")
	signModel.Name = "ParkourStartSignpost"
	signModel.Parent = parent

	-- Wooden post with snow cap
	makePart({
		Name = "SignPost",
		Size = Vector3.new(0.85, 7.6, 0.85),
		CFrame = CFrame.new(basePos + Vector3.new(0, 3.8, 0)),
		Color = Color3.fromRGB(108, 68, 40),
		Material = Enum.Material.Wood,
		Parent = signModel,
	})
	makePart({
		Name = "SignBase",
		Size = Vector3.new(1.8, 0.65, 1.8),
		CFrame = CFrame.new(basePos + Vector3.new(0, 0.325, 0)),
		Color = Color3.fromRGB(122, 130, 146),
		Material = Enum.Material.Cobblestone,
		Parent = signModel,
	})

	-- Gold-framed signboard angled slightly toward the plaza
	local signCF = CFrame.new(basePos + Vector3.new(0, 6.2, 0)) * CFrame.Angles(0, math.rad(-25), 0)
	makePart({
		Name = "SignFrame",
		Size = Vector3.new(7.4, 3.4, 0.55),
		CFrame = signCF,
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = signModel,
	})
	local board = makePart({
		Name = "SignBoard",
		Size = Vector3.new(6.8, 2.9, 0.68),
		CFrame = signCF,
		Color = Color3.fromRGB(28, 42, 68),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = signModel,
	})
	makePart({
		Name = "SignSnowCap",
		Size = Vector3.new(7.5, 0.45, 0.9),
		CFrame = signCF * CFrame.new(0, 1.85, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = signModel,
	})

	-- Render text on both front and back faces so players see it from either side
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 32
		gui.Parent = board

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(0.94, 0.9)
		lbl.Position = UDim2.fromScale(0.03, 0.05)
		lbl.BackgroundTransparency = 1
		lbl.Text = "🏔️ TREE PARKOUR\nClimb to Santa's Treasure!"
		lbl.TextColor3 = Color3.fromRGB(255, 232, 118)
		lbl.Font = Enum.Font.FredokaOne
		lbl.TextScaled = true
		lbl.Parent = gui
	end

	-- Warm beacon orb on top of the post
	local orb = makePart({
		Name = "SignBeaconOrb",
		Size = Vector3.new(1.15, 1.15, 1.15),
		CFrame = CFrame.new(basePos + Vector3.new(0, 8.6, 0)),
		Color = Color3.fromRGB(255, 224, 110),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = signModel,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 225, 130)
	light.Brightness = 0.9
	light.Range = 20
	light.Shadows = false
	light.Parent = orb
end

--============================================================================
-- Santa's Rooftop Treasure Vault & 3D Treasure Chest
--============================================================================

local function buildTreasureChest(parent: Instance, floorPos: Vector3)
	local chestModel = Instance.new("Model")
	chestModel.Name = "SantasTreasureChest"
	chestModel.Parent = parent

	-- Main hardwood chest body (hosts ProximityPrompt, Light, Sparkles, Billboard)
	local chestBody = makePart({
		Name = "ChestBody",
		Size = Vector3.new(4.4, 2.3, 2.9),
		CFrame = CFrame.new(floorPos + Vector3.new(0, 1.15, 0)),
		Color = Color3.fromRGB(122, 68, 34),
		Material = Enum.Material.WoodPlanks,
		Parent = chestModel,
	})
	chestModel.PrimaryPart = chestBody

	-- Gold corner bands & front lock clasp
	for _, xOff in ipairs({ -1.95, 0, 1.95 }) do
		makePart({
			Name = "GoldBand",
			Size = Vector3.new(0.38, 2.42, 3.04),
			CFrame = CFrame.new(floorPos + Vector3.new(xOff, 1.15, 0)),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = chestModel,
		})
	end
	makePart({
		Name = "ChestLockPlate",
		Size = Vector3.new(0.85, 0.95, 0.3),
		CFrame = CFrame.new(floorPos + Vector3.new(0, 1.75, 1.52)),
		Color = Color3.fromRGB(255, 222, 82),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = chestModel,
	})

	-- Glowing golden treasure mound brimming inside the chest
	local glowCore = makePart({
		Name = "TreasureGlowCore",
		Size = Vector3.new(3.8, 0.95, 2.3),
		CFrame = CFrame.new(floorPos + Vector3.new(0, 2.35, 0)),
		Color = Color3.fromRGB(255, 226, 85),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = chestModel,
	})

	-- Sparkling ruby & emerald gems nestled in the gold
	local gemSpecs = {
		{ Pos = Vector3.new(-1.1, 2.85, 0.35), Color = Color3.fromRGB(255, 65, 85) },
		{ Pos = Vector3.new(0.25, 2.95, -0.2), Color = Color3.fromRGB(72, 235, 145) },
		{ Pos = Vector3.new(1.15, 2.85, 0.25), Color = Color3.fromRGB(85, 215, 255) },
	}
	for idx, g in ipairs(gemSpecs) do
		makePart({
			Name = "TreasureGem_" .. tostring(idx),
			Size = Vector3.new(0.55, 0.55, 0.55),
			CFrame = CFrame.new(floorPos + g.Pos) * CFrame.Angles(math.rad(35), math.rad(idx * 42), math.rad(25)),
			Color = g.Color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = chestModel,
		})
	end

	-- Propped-open curved chest lid tilted back so players see the treasure inside
	local lidCF = CFrame.new(floorPos + Vector3.new(0, 3.0, -1.25)) * CFrame.Angles(math.rad(-42), 0, 0)
	makePart({
		Name = "ChestLid",
		Size = Vector3.new(4.5, 0.95, 2.95),
		CFrame = lidCF,
		Color = Color3.fromRGB(132, 74, 38),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = chestModel,
	})
	makePart({
		Name = "ChestLidTrim",
		Size = Vector3.new(4.65, 0.28, 3.1),
		CFrame = lidCF * CFrame.new(0, -0.35, 0),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = chestModel,
	})

	-- Warm golden glow light
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 226, 115)
	light.Brightness = 1.6
	light.Range = 30
	light.Shadows = false
	light.Parent = glowCore

	-- Golden sparkles ParticleEmitter (also emitted in a burst on claim by LobbyParkourService)
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "TreasureSparkles"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 165)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 210, 65)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 165, 45)),
	})
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.6, 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Lifetime = NumberRange.new(1.0, 1.8)
	sparkles.Rate = 16
	sparkles.Speed = NumberRange.new(2.5, 5.5)
	sparkles.SpreadAngle = Vector2.new(55, 55)
	sparkles.Parent = chestBody

	-- Overhead BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "TreasureBillboard"
	billboard.Size = UDim2.fromOffset(220, 68)
	billboard.StudsOffset = Vector3.new(0, 4.6, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 90
	billboard.Parent = chestBody

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(24, 34, 58)
	bg.BackgroundTransparency = 0.2
	bg.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD_COLOR
	stroke.Thickness = 2.5
	stroke.Parent = bg

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(0.94, 0.9)
	lbl.Position = UDim2.fromScale(0.03, 0.05)
	lbl.BackgroundTransparency = 1
	lbl.Text = "🏆 SANTA'S TREASURE\n[Press E to Claim!]"
	lbl.TextColor3 = Color3.fromRGB(255, 232, 112)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.Parent = bg

	-- Interactive ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SantaTreasurePrompt"
	prompt.ObjectText = "Santa's Treasure"
	prompt.ActionText = "Claim Treasure"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = chestBody
end

local function buildSantasTreasureVault(parent: Instance, vaultCenter: Vector3)
	local vault = Instance.new("Model")
	vault.Name = "SantasRooftopTreasureVault"
	vault.Parent = parent

	-- Gold-trimmed red velvet floor deck atop Santa's Workshop Ridge (Y = 36.8)
	makePart({
		Name = "VaultFloorBase",
		Size = Vector3.new(14.0, 0.55, 10.0),
		CFrame = CFrame.new(vaultCenter + Vector3.new(0, 0.275, 0)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = vault,
	})
	makePart({
		Name = "VaultCarpet",
		Size = Vector3.new(12.6, 0.14, 8.8),
		CFrame = CFrame.new(vaultCenter + Vector3.new(0, 0.62, 0)),
		Color = CRIMSON_COLOR,
		Material = Enum.Material.Fabric,
		Parent = vault,
	})

	local floorY = vaultCenter.Y + 0.69
	local wallHeight = 9.2

	-- Back & Side Festive Brick Walls (open South +Z face so treasure is visible from the lobby)
	makePart({
		Name = "VaultBackWall",
		Size = Vector3.new(11.8, wallHeight, 1.0),
		CFrame = CFrame.new(vaultCenter + Vector3.new(0, 0.55 + wallHeight * 0.5, -4.3)),
		Color = Color3.fromRGB(156, 44, 48),
		Material = Enum.Material.Brick,
		Parent = vault,
	})
	for _, xSide in ipairs({ -6.4, 6.4 }) do
		makePart({
			Name = "VaultSideWall",
			Size = Vector3.new(1.0, wallHeight, 9.2),
			CFrame = CFrame.new(vaultCenter + Vector3.new(xSide, 0.55 + wallHeight * 0.5, -0.2)),
			Color = Color3.fromRGB(156, 44, 48),
			Material = Enum.Material.Brick,
			Parent = vault,
		})
		-- Front gold entrance pillar + glowing lantern finial
		makePart({
			Name = "VaultFrontPillar",
			Size = Vector3.new(1.35, wallHeight + 0.4, 1.35),
			CFrame = CFrame.new(vaultCenter + Vector3.new(xSide, 0.55 + wallHeight * 0.5, 4.4)),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = vault,
		})
		local lamp = makePart({
			Name = "VaultEntryLamp",
			Size = Vector3.new(1.25, 1.25, 1.25),
			CFrame = CFrame.new(vaultCenter + Vector3.new(xSide, 0.55 + wallHeight + 0.9, 4.4)),
			Color = Color3.fromRGB(255, 232, 145),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = vault,
		})
		lamp:SetAttribute("LobbyTwinkle", true)
		lamp:SetAttribute("TwinklePhase", if xSide < 0 then 0.4 else 2.0)
	end

	-- Snow-Capped Canopy Roof & Golden Archway Header
	makePart({
		Name = "VaultRoofDeck",
		Size = Vector3.new(15.2, 1.2, 11.4),
		CFrame = CFrame.new(vaultCenter + Vector3.new(0, 0.55 + wallHeight + 0.6, 0)),
		Color = EVERGREEN_COLOR,
		Material = Enum.Material.WoodPlanks,
		Parent = vault,
	})
	makePart({
		Name = "VaultRoofSnow",
		Size = Vector3.new(15.6, 1.1, 11.8),
		CFrame = CFrame.new(vaultCenter + Vector3.new(0, 0.55 + wallHeight + 1.65, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = vault,
	})

	-- Front Overhead Banner ("SANTA'S TREASURE VAULT")
	local banner = makePart({
		Name = "VaultBanner",
		Size = Vector3.new(11.6, 2.2, 0.7),
		CFrame = CFrame.new(vaultCenter + Vector3.new(0, 0.55 + wallHeight + 0.55, 5.45)),
		Color = Color3.fromRGB(24, 36, 62),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = vault,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = banner

	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(0.96, 0.88)
	title.Position = UDim2.fromScale(0.02, 0.06)
	title.BackgroundTransparency = 1
	title.Text = "✨ SANTA'S TREASURE VAULT ✨"
	title.TextColor3 = Color3.fromRGB(255, 232, 110)
	title.Font = Enum.Font.FredokaOne
	title.TextScaled = true
	title.Parent = gui

	-- Decorative Coin Stacks & Wrapped Presents flanking the chest
	local coinPiles = {
		Vector3.new(-4.1, 0, -1.6),
		Vector3.new(-3.4, 0, 0.6),
		Vector3.new(4.1, 0, -1.4),
		Vector3.new(3.5, 0, 0.8),
	}
	for idx, off in ipairs(coinPiles) do
		local stackH = 0.7 + (idx % 2) * 0.45
		makePart({
			Name = "GoldCoinStack_" .. tostring(idx),
			Size = Vector3.new(stackH, 1.35, 1.35),
			CFrame = CFrame.new(Vector3.new(vaultCenter.X + off.X, floorY + stackH * 0.5, vaultCenter.Z + off.Z))
				* CFrame.Angles(0, 0, math.pi * 0.5),
			Color = Color3.fromRGB(255, 212, 65),
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = vault,
		})
	end

	-- Santa's Treasure Chest centered inside the vault
	buildTreasureChest(vault, Vector3.new(vaultCenter.X, floorY, vaultCenter.Z - 1.0))
end

--============================================================================
-- Public Entry Point
--============================================================================

function LobbyParkourBuilder.BuildParkourCourse(lobbyModel: Model, origin: Vector3)
	local course = Instance.new("Model")
	course.Name = "TreeToSantaParkour"
	course.Parent = lobbyModel

	-- 1. Start Signpost on the NW side of the Grand Christmas Tree
	buildStartSignpost(course, origin + Vector3.new(-12.5, 0.24, 11.5))

	-- 2. Spiral Ascent up the Grand Christmas Tree (centered at origin + (0, 0, 14))
	--    Every jump: vertical delta <= 3.0 studs, edge gap <= 3.5 studs
	buildGiftPlatform(course, "Parkour_01_StarterGiftA", origin + Vector3.new(-10.8, 2.6, 9.0), Vector3.new(3.6, 2.6, 3.6), 1)
	buildGiftPlatform(course, "Parkour_02_StarterGiftB", origin + Vector3.new(-11.2, 5.4, 13.8), Vector3.new(3.8, 2.2, 3.8), 2)
	buildGiftPlatform(course, "Parkour_03_StarterGiftC", origin + Vector3.new(-11.8, 8.4, 18.6), Vector3.new(4.2, 1.6, 4.2), 3)
	buildStarPad(course, "Parkour_04_LowerBranchStar", origin + Vector3.new(-9.5, 11.4, 23.0), 4.6, 1.2)
	buildGiftPlatform(course, "Parkour_05_SouthTreeGift", origin + Vector3.new(-3.5, 14.2, 24.4), Vector3.new(4.6, 1.4, 4.6), 4)
	buildSnowCloudPad(course, "Parkour_06_SEBranchCloud", origin + Vector3.new(3.5, 16.8, 23.2), 4.8, 1.2)
	buildSleighBellPad(course, "Parkour_07_EastTreeBell", origin + Vector3.new(8.8, 19.0, 18.6), 4.8, 1.2)
	buildGiftPlatform(course, "Parkour_08_NEBranchGift", origin + Vector3.new(9.4, 20.6, 11.4), Vector3.new(4.8, 1.4, 4.8), 1)
	buildStarPad(course, "Parkour_09_NorthLaunchDeck", origin + Vector3.new(4.2, 21.6, 4.4), 5.6, 1.4)

	-- 3. Elevated Parkour Path northward along the central corridor (X within [-11, +11], Y = 22.4..29.7)
	buildSnowCloudPad(course, "Parkour_10_CorridorCloud", origin + Vector3.new(0.0, 22.4, -3.4), 5.2, 1.2)
	buildGiftPlatform(course, "Parkour_11_CorridorGift", origin + Vector3.new(-6.2, 23.4, -10.2), Vector3.new(4.8, 1.8, 4.8), 2)
	buildCandyCaneBeam(course, "Parkour_12_CandyCaneBeam", origin + Vector3.new(-6.2, 24.4, -20.8), 3.0, 1.2, 11.0)
	buildStarPad(course, "Parkour_13_MidGoldStar", origin + Vector3.new(0.5, 25.4, -31.2), 5.2, 1.0)
	buildSleighBellPad(course, "Parkour_14_MidSleighBell", origin + Vector3.new(7.2, 26.6, -37.2), 5.0, 1.2)
	buildIcePad(course, "Parkour_15_FloatingIce", origin + Vector3.new(2.8, 27.6, -45.0), 5.0, 1.2)
	buildGiftPlatform(course, "Parkour_16_NorthCheckpointGift", origin + Vector3.new(9.4, 28.4, -52.2), Vector3.new(5.6, 1.6, 5.6), 3)

	-- 4. Eastward Approach around WelcomeSign (X = -28..+28) onto Santa's Command Workshop Roof
	buildStarPad(course, "Parkour_17_ApproachStar", origin + Vector3.new(17.2, 29.0, -57.6), 5.0, 1.0)
	buildSnowCloudPad(course, "Parkour_18_ApproachCloud", origin + Vector3.new(25.0, 29.5, -62.4), 5.2, 1.2)

	-- Snow-trimmed Entry Bridge onto WorkshopSnowRoofLower (top Y = 29.5, front Z = -68.6, X > 28)
	buildGiftPlatform(course, "Parkour_19_RoofEntryBridge", origin + Vector3.new(31.5, 29.7, -68.2), Vector3.new(6.0, 1.0, 5.6), 4)

	-- Roof Stair Steps ascending Lower Roof (Y=29.5) -> Mid Roof (Y=33.7) -> Ridge Roof (Y=36.8)
	buildGiftPlatform(course, "Parkour_20_RoofStepMid", origin + Vector3.new(31.0, 31.8, -71.8), Vector3.new(5.4, 2.3, 3.6), 1)
	makePart({
		Name = "Parkour_21_VaultFrontStep",
		Size = Vector3.new(7.2, 1.6, 3.0),
		CFrame = CFrame.new(origin + Vector3.new(21.0, 34.5, -75.6)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = course,
	})

	-- 5. Santa's Secret Rooftop Treasure Vault on WorkshopSnowRoofRidge (between Clock Tower & East Chimney)
	local wsCenter = origin + Vector3.new(0, 0, -82)
	buildSantasTreasureVault(course, wsCenter + Vector3.new(21, 36.8, -0.5))
end

return LobbyParkourBuilder
