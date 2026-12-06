--!strict
--[[
	NeighborhoodDecorBuilder.luau
	Procedural 3D builder for Neighborhood play-level map containment,
	scenic winter mountain/forest/aurora background vista, snowfall,
	street furniture, and festive Christmas decorations.
	All parts stay strictly within X in [-210, +210] relative to baseOrigin
	so simultaneous match arenas (spaced 450 studs apart) never overlap.
]]

local NeighborhoodDecorBuilder = {}

export type DecorParams = {
	Parent: Instance,
	BaseOrigin: Vector3,
	Rows: number,
	RowSpacing: number,
	SouthEdgeZ: number,
	NorthEdgeZ: number,
	EndcapDepth: number,
	HouseCount: number,
	Seed: number,
	LevelId: string?,
}

local SNOW_COLOR = Color3.fromRGB(240, 247, 255)
local BAUBLE_COLORS = {
	Color3.fromRGB(255, 70, 85),
	Color3.fromRGB(255, 215, 65),
	Color3.fromRGB(85, 225, 255),
	Color3.fromRGB(195, 95, 255),
}
local GIFT_WRAP_COLORS = {
	{ Box = Color3.fromRGB(215, 48, 58), Ribbon = Color3.fromRGB(255, 215, 70) },
	{ Box = Color3.fromRGB(48, 165, 92), Ribbon = Color3.fromRGB(245, 75, 85) },
	{ Box = Color3.fromRGB(62, 138, 225), Ribbon = Color3.fromRGB(245, 245, 255) },
	{ Box = Color3.fromRGB(165, 78, 215), Ribbon = Color3.fromRGB(255, 220, 95) },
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
-- Reusable Festive Prop Builders
--============================================================================

local function buildPineTree(
	parent: Instance,
	position: Vector3,
	scale: number,
	withOrnaments: boolean,
	foliageCanCollide: boolean
)
	local tree = Instance.new("Model")
	tree.Name = "NeighborhoodPineTree"
	tree.Parent = parent

	makePart({
		Name = "Trunk",
		Size = Vector3.new(2.0 * scale, 4.2 * scale, 2.0 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, 2.1 * scale, 0)),
		Color = Color3.fromRGB(102, 66, 40),
		Material = Enum.Material.Wood,
		CanCollide = foliageCanCollide,
		Parent = tree,
	})

	local tiers = {
		{ Y = 5.2, W = 8.8, H = 4.2, Color = Color3.fromRGB(30, 112, 60) },
		{ Y = 8.3, W = 6.8, H = 3.8, Color = Color3.fromRGB(36, 128, 68) },
		{ Y = 11.1, W = 4.8, H = 3.5, Color = Color3.fromRGB(44, 142, 76) },
		{ Y = 13.4, W = 2.8, H = 2.6, Color = Color3.fromRGB(235, 245, 255) },
	}

	for idx, tier in ipairs(tiers) do
		makePart({
			Name = "Tier_" .. tostring(idx),
			Size = Vector3.new(tier.W * scale, tier.H * scale, tier.W * scale),
			CFrame = CFrame.new(position + Vector3.new(0, tier.Y * scale, 0))
				* CFrame.Angles(0, math.rad(idx * 24), 0),
			Color = tier.Color,
			Material = if idx == 4 then Enum.Material.Snow else Enum.Material.Grass,
			CanCollide = foliageCanCollide,
			Parent = tree,
		})

		if withOrnaments and idx <= 3 then
			for b = 1, 3 do
				local angle = math.rad((b - 1) * 120 + idx * 40)
				local radius = tier.W * 0.51 * scale
				makePart({
					Name = string.format("Bauble_%d_%d", idx, b),
					Size = Vector3.new(0.95 * scale, 0.95 * scale, 0.95 * scale),
					CFrame = CFrame.new(
						position + Vector3.new(math.cos(angle) * radius, (tier.Y - 0.5) * scale, math.sin(angle) * radius)
					),
					Color = BAUBLE_COLORS[((idx + b) % #BAUBLE_COLORS) + 1],
					Material = Enum.Material.Neon,
					Shape = Enum.PartType.Ball,
					CanCollide = false,
					Parent = tree,
				})
			end
		end
	end
end

local function buildSnowman(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "FestiveSnowman"
	model.Parent = parent

	-- Bottom, middle, and head snowballs
	local baseBall = makePart({
		Name = "BaseBall",
		Size = Vector3.new(4.2, 4.2, 4.2),
		CFrame = cf * CFrame.new(0, 2.0, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	local hidePrompt = Instance.new("ProximityPrompt")
	hidePrompt.Name = "SnowmanHidePrompt"
	hidePrompt.ObjectText = "⛄ Festive Snowman"
	hidePrompt.ActionText = "Hide Inside (5s Stealth)"
	hidePrompt.KeyboardKeyCode = Enum.KeyCode.E
	hidePrompt.HoldDuration = 0.15
	hidePrompt.MaxActivationDistance = 12
	hidePrompt.RequiresLineOfSight = false
	hidePrompt.Parent = baseBall
	makePart({
		Name = "MidBall",
		Size = Vector3.new(3.1, 3.1, 3.1),
		CFrame = cf * CFrame.new(0, 4.8, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	makePart({
		Name = "HeadBall",
		Size = Vector3.new(2.2, 2.2, 2.2),
		CFrame = cf * CFrame.new(0, 7.0, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})

	-- Festive red scarf (Roblox cylinders align along X, so rotate 90° around Z)
	makePart({
		Name = "Scarf",
		Size = Vector3.new(0.55, 2.4, 2.4),
		CFrame = cf * CFrame.new(0, 6.0, 0) * CFrame.Angles(0, 0, math.pi * 0.5),
		Color = Color3.fromRGB(205, 38, 48),
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})

	-- Carrot nose
	makePart({
		Name = "CarrotNose",
		Size = Vector3.new(0.42, 0.42, 1.35),
		CFrame = cf * CFrame.new(0, 7.0, -1.4),
		Color = Color3.fromRGB(245, 130, 35),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})

	-- Coal eyes & buttons
	for _, xOff in ipairs({ -0.42, 0.42 }) do
		makePart({
			Name = "CoalEye",
			Size = Vector3.new(0.28, 0.28, 0.28),
			CFrame = cf * CFrame.new(xOff, 7.35, -1.0),
			Color = Color3.fromRGB(25, 25, 32),
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end
	for _, yOff in ipairs({ 4.3, 5.1 }) do
		makePart({
			Name = "CoalButton",
			Size = Vector3.new(0.32, 0.32, 0.32),
			CFrame = cf * CFrame.new(0, yOff, -1.48),
			Color = Color3.fromRGB(25, 25, 32),
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Top Hat
	makePart({
		Name = "HatBrim",
		Size = Vector3.new(2.8, 0.3, 2.8),
		CFrame = cf * CFrame.new(0, 8.05, 0),
		Color = Color3.fromRGB(30, 34, 42),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HatCrown",
		Size = Vector3.new(1.8, 1.6, 1.8),
		CFrame = cf * CFrame.new(0, 8.95, 0),
		Color = Color3.fromRGB(30, 34, 42),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
end

local function buildGiantCandyCane(parent: Instance, cf: CFrame, height: number)
	local model = Instance.new("Model")
	model.Name = "GiantCandyCane"
	model.Parent = parent

	local segments = 5
	local segH = height / segments
	for i = 1, segments do
		local isRed = (i % 2 == 1)
		makePart({
			Name = "Shaft_" .. tostring(i),
			Size = Vector3.new(1.1, segH, 1.1),
			CFrame = cf * CFrame.new(0, (i - 0.5) * segH, 0),
			Color = if isRed then Color3.fromRGB(215, 38, 48) else Color3.fromRGB(250, 250, 255),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	-- Hook top (flush atop Shaft_5 with zero coplanar overlap against HookTip)
	makePart({
		Name = "HookTop",
		Size = Vector3.new(2.75, 1.05, 1.05),
		CFrame = cf * CFrame.new(0.825, height + 0.525, 0),
		Color = Color3.fromRGB(215, 38, 48),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HookTip",
		Size = Vector3.new(1.05, 1.8, 1.05),
		CFrame = cf * CFrame.new(1.675, height - 0.9, 0),
		Color = Color3.fromRGB(250, 250, 255),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
end

local function buildGiftBox(parent: Instance, cf: CFrame, size: Vector3, styleIndex: number)
	local style = GIFT_WRAP_COLORS[((styleIndex - 1) % #GIFT_WRAP_COLORS) + 1]
	local model = Instance.new("Model")
	model.Name = "DecorativeGiftBox"
	model.Parent = parent

	makePart({
		Name = "Box",
		Size = size,
		CFrame = cf * CFrame.new(0, size.Y * 0.5, 0),
		Color = style.Box,
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	makePart({
		Name = "RibbonX",
		Size = Vector3.new(size.X + 0.14, size.Y + 0.14, size.Z * 0.22),
		CFrame = cf * CFrame.new(0, size.Y * 0.5, 0),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "RibbonZ",
		Size = Vector3.new(size.X * 0.22, size.Y + 0.14, size.Z + 0.14),
		CFrame = cf * CFrame.new(0, size.Y * 0.5, 0),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
end

local function buildStreetLamp(parent: Instance, position: Vector3): Vector3
	local lamp = Instance.new("Model")
	lamp.Name = "NeighborhoodStreetLamp"
	lamp.Parent = parent

	makePart({
		Name = "Base",
		Size = Vector3.new(2.0, 1.0, 2.0),
		CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)),
		Color = Color3.fromRGB(45, 55, 72),
		Material = Enum.Material.Metal,
		Parent = lamp,
	})
	makePart({
		Name = "Pole",
		Size = Vector3.new(0.8, 12.0, 0.8),
		CFrame = CFrame.new(position + Vector3.new(0, 7.0, 0)),
		Color = Color3.fromRGB(195, 40, 50),
		Material = Enum.Material.SmoothPlastic,
		Parent = lamp,
	})

	local lanternPos = position + Vector3.new(0, 13.6, 0)
	local lantern = makePart({
		Name = "LanternGlobe",
		Size = Vector3.new(2.0, 2.0, 2.0),
		CFrame = CFrame.new(lanternPos),
		Color = Color3.fromRGB(255, 230, 150),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = lamp,
	})

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 225, 160)
	light.Brightness = 0.9
	light.Range = 28
	light.Shadows = false
	light.Parent = lantern

	return lanternPos
end

local function buildStreetGarland(parent: Instance, leftPos: Vector3, rightPos: Vector3)
	local mid = (leftPos + rightPos) * 0.5
	local span = (rightPos - leftPos).Magnitude
	local garland = Instance.new("Model")
	garland.Name = "StreetGarlandArch"
	garland.Parent = parent

	makePart({
		Name = "EvergreenStrand",
		Size = Vector3.new(span, 0.85, 0.85),
		CFrame = CFrame.new(mid),
		Color = Color3.fromRGB(32, 122, 62),
		Material = Enum.Material.Grass,
		CanCollide = false,
		Parent = garland,
	})

	local bulbCount = 7
	for i = 1, bulbCount do
		local alpha = i / (bulbCount + 1)
		local p = leftPos:Lerp(rightPos, alpha) - Vector3.new(0, 0.85, 0)
		makePart({
			Name = "GarlandBulb_" .. tostring(i),
			Size = Vector3.new(0.95, 0.95, 0.95),
			CFrame = CFrame.new(p),
			Color = BAUBLE_COLORS[((i - 1) % #BAUBLE_COLORS) + 1],
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = garland,
		})
	end
end

local function buildMailbox(parent: Instance, cf: CFrame, boxColor: Color3)
	local model = Instance.new("Model")
	model.Name = "HouseMailbox"
	model.Parent = parent

	makePart({
		Name = "Post",
		Size = Vector3.new(0.55, 3.6, 0.55),
		CFrame = cf * CFrame.new(0, 1.8, 0),
		Color = Color3.fromRGB(115, 76, 46),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	makePart({
		Name = "Box",
		Size = Vector3.new(1.1, 1.0, 2.0),
		CFrame = cf * CFrame.new(0, 3.9, 0),
		Color = boxColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	makePart({
		Name = "SnowCap",
		Size = Vector3.new(1.2, 0.28, 2.1),
		CFrame = cf * CFrame.new(0, 4.5, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
end

local function buildGrandNeighborhoodTree(parent: Instance, position: Vector3)
	local tree = Instance.new("Model")
	tree.Name = "GrandNeighborhoodTree"
	tree.Parent = parent

	makePart({
		Name = "PlanterBase",
		Size = Vector3.new(12, 1.8, 12),
		CFrame = CFrame.new(position + Vector3.new(0, 0.9, 0)),
		Color = Color3.fromRGB(185, 50, 55),
		Material = Enum.Material.Brick,
		Parent = tree,
	})
	makePart({
		Name = "Trunk",
		Size = Vector3.new(3.4, 6.5, 3.4),
		CFrame = CFrame.new(position + Vector3.new(0, 4.2, 0)),
		Color = Color3.fromRGB(102, 64, 38),
		Material = Enum.Material.Wood,
		Parent = tree,
	})

	local tiers = {
		{ Y = 8.0, W = 14.5, H = 5.0 },
		{ Y = 12.2, W = 11.4, H = 4.6 },
		{ Y = 16.0, W = 8.4, H = 4.2 },
		{ Y = 19.3, W = 5.2, H = 3.6 },
	}
	for idx, tier in ipairs(tiers) do
		makePart({
			Name = "GrandTier_" .. tostring(idx),
			Size = Vector3.new(tier.W, tier.H, tier.W),
			CFrame = CFrame.new(position + Vector3.new(0, tier.Y, 0)) * CFrame.Angles(0, math.rad(idx * 25), 0),
			Color = Color3.fromRGB(34, 130, 68),
			Material = Enum.Material.Grass,
			Parent = tree,
		})
		for b = 1, 4 do
			local angle = math.rad((b - 1) * 90 + idx * 35)
			local radius = tier.W * 0.52
			makePart({
				Name = string.format("GrandBauble_%d_%d", idx, b),
				Size = Vector3.new(1.3, 1.3, 1.3),
				CFrame = CFrame.new(
					position + Vector3.new(math.cos(angle) * radius, tier.Y - 0.6, math.sin(angle) * radius)
				),
				Color = BAUBLE_COLORS[((idx + b) % #BAUBLE_COLORS) + 1],
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = tree,
			})
		end
	end

	local topStar = makePart({
		Name = "NorthStarTopper",
		Size = Vector3.new(3.2, 3.2, 1.2),
		CFrame = CFrame.new(position + Vector3.new(0, 22.8, 0)) * CFrame.Angles(0, 0, math.rad(45)),
		Color = Color3.fromRGB(255, 235, 95),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = tree,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 230, 145)
	light.Brightness = 1.2
	light.Range = 32
	light.Shadows = false
	light.Parent = topStar
end

local function buildParkedDeliverySleigh(parent: Instance, centerCF: CFrame)
	local sleigh = Instance.new("Model")
	sleigh.Name = "ParkedDeliverySleigh"
	sleigh.Parent = parent

	for _, xSide in ipairs({ -4.2, 4.2 }) do
		makePart({
			Name = "Runner",
			Size = Vector3.new(0.6, 0.6, 13),
			CFrame = centerCF * CFrame.new(xSide, 0.6, 0),
			Color = Color3.fromRGB(245, 195, 55),
			Material = Enum.Material.Metal,
			Parent = sleigh,
		})
	end
	makePart({
		Name = "SleighHull",
		Size = Vector3.new(8.5, 3.2, 10.5),
		CFrame = centerCF * CFrame.new(0, 2.6, 0),
		Color = Color3.fromRGB(195, 38, 48),
		Material = Enum.Material.SmoothPlastic,
		Parent = sleigh,
	})
	makePart({
		Name = "Backrest",
		Size = Vector3.new(8.7, 3.8, 1.4),
		CFrame = centerCF * CFrame.new(0, 4.8, 4.6),
		Color = Color3.fromRGB(245, 200, 65),
		Material = Enum.Material.Metal,
		Parent = sleigh,
	})
	makePart({
		Name = "GiftSack",
		Size = Vector3.new(5.5, 4.8, 4.5),
		CFrame = centerCF * CFrame.new(0, 5.2, 1.6),
		Color = Color3.fromRGB(165, 110, 65),
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Ball,
		Parent = sleigh,
	})

	local headlamp = makePart({
		Name = "SleighHeadlamp",
		Size = Vector3.new(1.6, 1.6, 0.8),
		CFrame = centerCF * CFrame.new(0, 3.2, -5.4),
		Color = Color3.fromRGB(255, 235, 160),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = sleigh,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 230, 155)
	light.Brightness = 1.0
	light.Range = 22
	light.Shadows = false
	light.Parent = headlamp
end

--============================================================================
-- Section 1: Map Containment (Visible Fence + 90-Stud Invisible Safety Walls)
--============================================================================

local function buildFenceRun(
	parent: Instance,
	startPos: Vector3,
	endPos: Vector3,
	namePrefix: string
)
	local delta = endPos - startPos
	local length = delta.Magnitude
	local mid = (startPos + endPos) * 0.5
	local cf = CFrame.lookAt(mid, endPos)

	-- Two horizontal timber rails
	for _, railY in ipairs({ 1.3, 2.8 }) do
		makePart({
			Name = namePrefix .. "_Rail",
			Size = Vector3.new(0.6, 0.55, length),
			CFrame = cf * CFrame.new(0, railY, 0),
			Color = Color3.fromRGB(132, 86, 52),
			Material = Enum.Material.WoodPlanks,
			Parent = parent,
		})
	end

	-- Snow-capped fence posts every ~20 studs
	local postCount = math.max(2, math.floor(length / 20) + 1)
	for i = 0, postCount - 1 do
		local alpha = i / (postCount - 1)
		local p = startPos:Lerp(endPos, alpha)
		makePart({
			Name = string.format("%s_Post_%d", namePrefix, i),
			Size = Vector3.new(1.1, 4.2, 1.1),
			CFrame = CFrame.new(p + Vector3.new(0, 2.1, 0)),
			Color = Color3.fromRGB(108, 70, 42),
			Material = Enum.Material.Wood,
			Parent = parent,
		})
		makePart({
			Name = string.format("%s_Cap_%d", namePrefix, i),
			Size = Vector3.new(1.3, 0.4, 1.3),
			CFrame = CFrame.new(p + Vector3.new(0, 4.35, 0)),
			Color = if i % 2 == 0 then SNOW_COLOR else Color3.fromRGB(255, 215, 95),
			Material = if i % 2 == 0 then Enum.Material.Snow else Enum.Material.Neon,
			CanCollide = false,
			Parent = parent,
		})
	end
end

local function buildPerimeterBoundaries(parent: Instance, params: DecorParams)
	local boundaries = Instance.new("Model")
	boundaries.Name = "PerimeterBoundaries"
	boundaries.Parent = parent

	local origin = params.BaseOrigin
	local fenceHalfX = 122
	local southGroundEdgeZ = params.SouthEdgeZ + params.EndcapDepth
	local northGroundEdgeZ = params.NorthEdgeZ - params.EndcapDepth
	local fenceSouthZ = southGroundEdgeZ - 4
	local fenceNorthZ = northGroundEdgeZ + 4
	local fenceLengthZ = fenceSouthZ - fenceNorthZ
	local fenceCenterZ = (fenceSouthZ + fenceNorthZ) * 0.5

	-- 1. Decorative visible wooden perimeter fences
	buildFenceRun(
		boundaries,
		origin + Vector3.new(-fenceHalfX, 0, fenceNorthZ),
		origin + Vector3.new(fenceHalfX, 0, fenceNorthZ),
		"NorthFence"
	)
	buildFenceRun(
		boundaries,
		origin + Vector3.new(-fenceHalfX, 0, fenceSouthZ),
		origin + Vector3.new(fenceHalfX, 0, fenceSouthZ),
		"SouthFence"
	)
	buildFenceRun(
		boundaries,
		origin + Vector3.new(-fenceHalfX, 0, fenceNorthZ),
		origin + Vector3.new(-fenceHalfX, 0, fenceSouthZ),
		"WestFence"
	)
	buildFenceRun(
		boundaries,
		origin + Vector3.new(fenceHalfX, 0, fenceNorthZ),
		origin + Vector3.new(fenceHalfX, 0, fenceSouthZ),
		"EastFence"
	)

	-- 2. Tall invisible safety walls (Y in [-20, +70] relative to baseOrigin)
	-- Prevents walking off the snow edge or jumping over from 2-story roofs.
	local wallHeight = 90
	local wallCenterY = 25
	local wallThickness = 4
	local wallSpecs = {
		{
			Name = "SafetyBoundary_North",
			Size = Vector3.new(fenceHalfX * 2 + wallThickness, wallHeight, wallThickness),
			Offset = Vector3.new(0, wallCenterY, fenceNorthZ - wallThickness * 0.5),
		},
		{
			Name = "SafetyBoundary_South",
			Size = Vector3.new(fenceHalfX * 2 + wallThickness, wallHeight, wallThickness),
			Offset = Vector3.new(0, wallCenterY, fenceSouthZ + wallThickness * 0.5),
		},
		{
			Name = "SafetyBoundary_West",
			Size = Vector3.new(wallThickness, wallHeight, fenceLengthZ + wallThickness),
			Offset = Vector3.new(-fenceHalfX - wallThickness * 0.5, wallCenterY, fenceCenterZ),
		},
		{
			Name = "SafetyBoundary_East",
			Size = Vector3.new(wallThickness, wallHeight, fenceLengthZ + wallThickness),
			Offset = Vector3.new(fenceHalfX + wallThickness * 0.5, wallCenterY, fenceCenterZ),
		},
	}

	for _, spec in ipairs(wallSpecs) do
		makePart({
			Name = spec.Name,
			Size = spec.Size,
			CFrame = CFrame.new(origin + spec.Offset),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanCollide = true,
			CastShadow = false,
			Parent = boundaries,
		})
	end
end

--============================================================================
-- Section 2: Background Vista (Aprons, Mountains, Forest, Aurora, Snowfall)
--============================================================================

local function buildBackgroundVista(parent: Instance, params: DecorParams, rng: Random)
	local vista = Instance.new("Model")
	vista.Name = "BackgroundVista"
	vista.Parent = parent

	local origin = params.BaseOrigin
	local southGroundEdgeZ = params.SouthEdgeZ + params.EndcapDepth
	local northGroundEdgeZ = params.NorthEdgeZ - params.EndcapDepth
	local playableLengthZ = southGroundEdgeZ - northGroundEdgeZ
	local playableCenterZ = (southGroundEdgeZ + northGroundEdgeZ) * 0.5

	-- Keep all outer geometry strictly inside |X| <= 210 (arenas are 450 studs apart)
	local outerHalfX = 205
	local sideApronW = outerHalfX - 130 -- 75 studs on each side
	local endApronD = 75

	-- 1. Non-overlapping outer snow aprons (zero collision with playable ground or basements)
	makePart({
		Name = "OuterSnowApron_West",
		Size = Vector3.new(sideApronW, 4, playableLengthZ),
		CFrame = CFrame.new(origin + Vector3.new(-(130 + sideApronW * 0.5), -2, playableCenterZ)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = vista,
	})
	makePart({
		Name = "OuterSnowApron_East",
		Size = Vector3.new(sideApronW, 4, playableLengthZ),
		CFrame = CFrame.new(origin + Vector3.new(130 + sideApronW * 0.5, -2, playableCenterZ)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = vista,
	})
	makePart({
		Name = "OuterSnowApron_North",
		Size = Vector3.new(outerHalfX * 2, 4, endApronD),
		CFrame = CFrame.new(origin + Vector3.new(0, -2, northGroundEdgeZ - endApronD * 0.5)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = vista,
	})
	makePart({
		Name = "OuterSnowApron_South",
		Size = Vector3.new(outerHalfX * 2, 4, endApronD),
		CFrame = CFrame.new(origin + Vector3.new(0, -2, southGroundEdgeZ + endApronD * 0.5)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = vista,
	})

	-- 2. Surrounding Snow-Capped Mountain Ring
	local mountainRing = Instance.new("Model")
	mountainRing.Name = "HorizonMountains"
	mountainRing.Parent = vista

	local mountainCount = 0
	local function addMountain(offset: Vector3)
		mountainCount += 1
		local height = rng:NextNumber(48, 88)
		local width = rng:NextNumber(46, 62)
		local rotY = math.rad(rng:NextNumber(0, 360))

		makePart({
			Name = "MountainBase_" .. tostring(mountainCount),
			Size = Vector3.new(width, height, width),
			CFrame = CFrame.new(origin + offset + Vector3.new(0, height * 0.38, 0)) * CFrame.Angles(0, rotY, 0),
			Color = Color3.fromRGB(108, 128, 158),
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = mountainRing,
		})
		makePart({
			Name = "MountainSnowCap_" .. tostring(mountainCount),
			Size = Vector3.new(width * 0.78, height * 0.46, width * 0.78),
			CFrame = CFrame.new(origin + offset + Vector3.new(0, height * 0.76, 0)) * CFrame.Angles(0, rotY, 0),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = mountainRing,
		})
	end

	-- West & East mountain ridges (max |X| + halfWidth <= 176 + 31 = 207 < 210)
	local zCursor = northGroundEdgeZ - 42
	while zCursor <= southGroundEdgeZ + 42 do
		addMountain(Vector3.new(-174 - rng:NextNumber(-4, 4), 0, zCursor + rng:NextNumber(-6, 6)))
		addMountain(Vector3.new(174 + rng:NextNumber(-4, 4), 0, zCursor + rng:NextNumber(-6, 6)))
		zCursor += 48
	end

	-- North & South mountain ridges
	local xCursor = -132
	while xCursor <= 132 do
		addMountain(Vector3.new(xCursor + rng:NextNumber(-5, 5), 0, northGroundEdgeZ - 46 - rng:NextNumber(-4, 6)))
		addMountain(Vector3.new(xCursor + rng:NextNumber(-5, 5), 0, southGroundEdgeZ + 46 + rng:NextNumber(-4, 6)))
		xCursor += 44
	end

	-- 3. Dense Outer Pine Forest Belt (between fence at +-122 and mountain foothills)
	local forestModel = Instance.new("Model")
	forestModel.Name = "OuterPineForest"
	forestModel.Parent = vista

	local fz = northGroundEdgeZ - 16
	while fz <= southGroundEdgeZ + 16 do
		for _, side in ipairs({ -1, 1 }) do
			local xPos = side * rng:NextNumber(130, 150)
			local scale = rng:NextNumber(1.15, 1.8)
			buildPineTree(forestModel, origin + Vector3.new(xPos, 0, fz + rng:NextNumber(-5, 5)), scale, false, false)
		end
		fz += 24
	end

	local fx = -120
	while fx <= 120 do
		buildPineTree(
			forestModel,
			origin + Vector3.new(fx + rng:NextNumber(-5, 5), 0, northGroundEdgeZ - rng:NextNumber(10, 24)),
			rng:NextNumber(1.2, 1.85),
			false,
			false
		)
		buildPineTree(
			forestModel,
			origin + Vector3.new(fx + rng:NextNumber(-5, 5), 0, southGroundEdgeZ + rng:NextNumber(10, 24)),
			rng:NextNumber(1.15, 1.7),
			false,
			false
		)
		fx += 26
	end

	-- 4. Northern Lights (Aurora Borealis) Ribbons above the North mountain ridge
	local auroraColors = if params.LevelId == "KrampusHeights"
		then {
			Color3.fromRGB(255, 78, 95),
			Color3.fromRGB(215, 95, 255),
			Color3.fromRGB(255, 185, 65),
		}
		else {
			Color3.fromRGB(65, 245, 185),
			Color3.fromRGB(85, 215, 255),
			Color3.fromRGB(160, 110, 255),
		}
	for i = 1, 6 do
		local xOff = (i - 3.5) * 46
		local yOff = 122 + (i % 3) * 10
		local zOff = northGroundEdgeZ - 48 - (i % 2) * 12
		makePart({
			Name = "AuroraRibbon_" .. tostring(i),
			Size = Vector3.new(58, 16, 1.5),
			CFrame = CFrame.new(origin + Vector3.new(xOff, yOff, zOff))
				* CFrame.Angles(math.rad(12), math.rad((i - 3.5) * 11), math.rad(if i % 2 == 0 then 6 else -6)),
			Color = auroraColors[((i - 1) % #auroraColors) + 1],
			Material = Enum.Material.Neon,
			Transparency = 0.74,
			CanCollide = false,
			CastShadow = false,
			Parent = vista,
		})
	end

	-- 5. Overhead Gentle Snowfall Emitter across the entire play area
	local snowCloud = makePart({
		Name = "NeighborhoodSnowfallEmitter",
		Size = Vector3.new(250, 1, playableLengthZ),
		CFrame = CFrame.new(origin + Vector3.new(0, 62, playableCenterZ)),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = vista,
	})
	local snowParticles = Instance.new("ParticleEmitter")
	snowParticles.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
	snowParticles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.7, 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
	snowParticles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.8, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	snowParticles.Lifetime = NumberRange.new(8, 12)
	snowParticles.Rate = 110
	snowParticles.Speed = NumberRange.new(6, 10)
	snowParticles.EmissionDirection = Enum.NormalId.Bottom
	snowParticles.SpreadAngle = Vector2.new(16, 16)
	snowParticles.Parent = snowCloud
end

--============================================================================
-- Section 3: Playable Street Furniture & Christmas Decorations
--============================================================================

local function buildStreetAndYardDecor(parent: Instance, params: DecorParams, rng: Random)
	local decor = Instance.new("Model")
	decor.Name = "ChristmasDecorations"
	decor.Parent = parent

	local origin = params.BaseOrigin
	local corridorLength = params.SouthEdgeZ - params.NorthEdgeZ
	local corridorCenterZ = (params.SouthEdgeZ + params.NorthEdgeZ) * 0.5

	-- 1. Raised Snowy Cobblestone Sidewalks along both edges of the asphalt road (X in [-17, +17])
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = if side < 0 then "WestSidewalk" else "EastSidewalk",
			Size = Vector3.new(5.5, 0.38, corridorLength + 20),
			CFrame = CFrame.new(origin + Vector3.new(side * 19.8, 0.19, corridorCenterZ)),
			Color = Color3.fromRGB(178, 188, 204),
			Material = Enum.Material.Cobblestone,
			Parent = decor,
		})
	end

	-- 2. Candy-Cane Streetlamps & Overhead Garland Arches at every plot divider
	-- Plot dividers (z = SouthEdgeZ - k * RowSpacing) are strictly between houses,
	-- never blocking front doors, porches, or guard dog patrols.
	for k = 0, params.Rows do
		local zPos = params.SouthEdgeZ - k * params.RowSpacing
		local leftLantern = buildStreetLamp(decor, origin + Vector3.new(-22.5, 0, zPos))
		local rightLantern = buildStreetLamp(decor, origin + Vector3.new(22.5, 0, zPos))
		buildStreetGarland(decor, leftLantern, rightLantern)
	end

	-- 3. North Endcap Cul-de-Sac Christmas Plaza (Z = NorthEdgeZ - 14)
	local northCenter = origin + Vector3.new(0, 0, params.NorthEdgeZ - 14)
	makePart({
		Name = "NorthPlazaPad",
		Size = Vector3.new(34, 0.34, 22),
		CFrame = CFrame.new(northCenter + Vector3.new(0, 0.17, 0)),
		Color = Color3.fromRGB(165, 174, 190),
		Material = Enum.Material.Cobblestone,
		Parent = decor,
	})
	buildGrandNeighborhoodTree(decor, northCenter)

	-- Stacked gift boxes around the grand tree
	local giftOffsets = {
		{ Pos = Vector3.new(-7.5, 0, 5.5), Size = Vector3.new(3.0, 2.8, 3.0), Rot = 18 },
		{ Pos = Vector3.new(-4.0, 0, 7.2), Size = Vector3.new(2.4, 2.2, 2.4), Rot = -12 },
		{ Pos = Vector3.new(6.8, 0, 6.0), Size = Vector3.new(3.2, 2.6, 2.8), Rot = -24 },
		{ Pos = Vector3.new(8.2, 0, -4.5), Size = Vector3.new(2.8, 3.2, 2.8), Rot = 30 },
	}
	for idx, g in ipairs(giftOffsets) do
		buildGiftBox(decor, CFrame.new(northCenter + g.Pos) * CFrame.Angles(0, math.rad(g.Rot), 0), g.Size, idx)
	end

	-- Cheerful snowman and flanking candy canes at the North Plaza
	buildSnowman(decor, CFrame.new(northCenter + Vector3.new(12.5, 0, 6.5)) * CFrame.Angles(0, math.rad(-25), 0))
	buildGiantCandyCane(decor, CFrame.new(northCenter + Vector3.new(-15.5, 0, 9.5)), 8.5)
	buildGiantCandyCane(
		decor,
		CFrame.new(northCenter + Vector3.new(15.5, 0, 9.5)) * CFrame.Angles(0, math.pi, 0),
		8.5
	)

	-- 4. South Endcap Parked Delivery Sleigh behind player spawn (Spawn is at Z = +22)
	local southCenter = origin + Vector3.new(0, 0, params.SouthEdgeZ + 14)
	buildParkedDeliverySleigh(decor, CFrame.new(southCenter))
	buildGiantCandyCane(decor, CFrame.new(southCenter + Vector3.new(-11, 0, -7)), 7.5)
	buildGiantCandyCane(decor, CFrame.new(southCenter + Vector3.new(11, 0, -7)) * CFrame.Angles(0, math.pi, 0), 7.5)
	buildSnowman(decor, CFrame.new(southCenter + Vector3.new(-16, 0, -2)) * CFrame.Angles(0, math.rad(20), 0))
	buildGiftBox(decor, CFrame.new(southCenter + Vector3.new(14, 0, -2)) * CFrame.Angles(0, math.rad(-15), 0), Vector3.new(3.0, 2.6, 3.0), 1)
	buildGiftBox(decor, CFrame.new(southCenter + Vector3.new(16.8, 0, 0.5)) * CFrame.Angles(0, math.rad(22), 0), Vector3.new(2.2, 2.0, 2.2), 2)

	-- 5. Between-House Side-Yard Christmas Props (on interior plot dividers)
	for k = 1, params.Rows - 1 do
		local dividerZ = params.SouthEdgeZ - k * params.RowSpacing
		for _, side in ipairs({ -1, 1 }) do
			-- Ornamented pine tree between houses
			buildPineTree(
				decor,
				origin + Vector3.new(side * 66, 0, dividerZ),
				rng:NextNumber(0.95, 1.25),
				true,
				true
			)

			-- Alternating Snowman or Candy Cane + Gift cluster near the front side yard
			local frontSidePos = origin + Vector3.new(side * 38, 0, dividerZ)
			if (k + (if side > 0 then 1 else 0)) % 2 == 0 then
				local faceAngle = if side < 0 then -math.pi * 0.5 else math.pi * 0.5
				buildSnowman(decor, CFrame.new(frontSidePos) * CFrame.Angles(0, faceAngle, 0))
			else
				buildGiantCandyCane(decor, CFrame.new(frontSidePos + Vector3.new(0, 0, -2.5)), 7.0)
				buildGiftBox(
					decor,
					CFrame.new(frontSidePos + Vector3.new(0, 0, 2.0)) * CFrame.Angles(0, math.rad(rng:NextNumber(-30, 30)), 0),
					Vector3.new(2.4, 2.2, 2.4),
					k + (if side > 0 then 2 else 0)
				)
			end
		end
	end

	-- 6. Backyard Pine Trees & Front Corner Mailboxes per House
	local mailboxColors = {
		Color3.fromRGB(195, 42, 52),
		Color3.fromRGB(48, 132, 82),
		Color3.fromRGB(52, 108, 185),
	}
	for i = 1, params.HouseCount do
		local isLeft = (i % 2 == 1)
		local side = if isLeft then -1 else 1
		local row = math.ceil(i / 2)
		local houseZ = -(row - 1) * params.RowSpacing

		-- Front corner mailbox safely offset from front door & guard dog patrol
		local mbPos = origin + Vector3.new(side * 24.5, 0, houseZ + 22)
		local mbRot = if isLeft then -math.pi * 0.5 else math.pi * 0.5
		buildMailbox(
			decor,
			CFrame.new(mbPos) * CFrame.Angles(0, mbRot, 0),
			mailboxColors[((i - 1) % #mailboxColors) + 1]
		)

		-- Extra tactical front-corner Snowman on odd rows so players always have stealth cover near patrols
		if row % 2 == 1 and isLeft then
			buildSnowman(decor, CFrame.new(origin + Vector3.new(-25.5, 0, houseZ - 20)) * CFrame.Angles(0, -math.pi * 0.5, 0))
		elseif row % 2 == 0 and not isLeft then
			buildSnowman(decor, CFrame.new(origin + Vector3.new(25.5, 0, houseZ - 20)) * CFrame.Angles(0, math.pi * 0.5, 0))
		end

		-- Backyard festive pine tree (safely behind any balcony/ladder, which ends at |X| <= 84)
		buildPineTree(
			decor,
			origin + Vector3.new(side * rng:NextNumber(98, 110), 0, houseZ + rng:NextNumber(-14, 14)),
			rng:NextNumber(1.05, 1.45),
			i % 2 == 0,
			true
		)
	end

	-- 7. Level-Specific Signature Landmarks & Traversal Mechanics
	if params.LevelId == "FrostpineCulDeSac" then
		-- Slippery Frozen Skating Boulevard down the street center for high-speed diagonal ice slides!
		local iceLength = math.max(40, corridorLength - 8)
		local iceStrip = makePart({
			Name = "FrostpineSkatingRink",
			Size = Vector3.new(19, 0.34, iceLength),
			CFrame = CFrame.new(origin + Vector3.new(0, 0.19, corridorCenterZ)),
			Color = Color3.fromRGB(168, 234, 255),
			Material = Enum.Material.Ice,
			Transparency = 0.08,
			Parent = decor,
		})
		iceStrip.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.022, 0.05, 100, 1)

		for _, side in ipairs({ -1, 1 }) do
			makePart({
				Name = "IceGlowCurb",
				Size = Vector3.new(0.45, 0.42, iceLength),
				CFrame = CFrame.new(origin + Vector3.new(side * 9.7, 0.22, corridorCenterZ)),
				Color = Color3.fromRGB(95, 240, 255),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = decor,
			})
		end

		-- Crystal Ice Archways spanning high above the skating boulevard (Y = 15.5, clear of all vehicles)
		for r = 1, params.Rows do
			local archZ = -(r - 1) * params.RowSpacing
			makePart({
				Name = "CrystalIceArch_" .. tostring(r),
				Size = Vector3.new(38, 1.1, 1.4),
				CFrame = CFrame.new(origin + Vector3.new(0, 15.5, archZ)),
				Color = Color3.fromRGB(125, 240, 255),
				Material = Enum.Material.Neon,
				Transparency = 0.32,
				CanCollide = false,
				Parent = decor,
			})
		end
	elseif params.LevelId == "KrampusHeights" then
		-- Glowing ember road stripes + Elevated Rooftop Candy-Cane Sky-Bridges (Y = 14.2) with sidewalk ladders!
		local dashZ = params.NorthEdgeZ + 8
		while dashZ <= params.SouthEdgeZ - 8 do
			makePart({
				Name = "EmberRoadDash",
				Size = Vector3.new(0.7, 0.33, 6.5),
				CFrame = CFrame.new(origin + Vector3.new(0, 0.18, dashZ)),
				Color = Color3.fromRGB(255, 115, 55),
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = decor,
			})
			dashZ += 16
		end

		for r = 1, params.Rows do
			local bridgeZ = -(r - 1) * params.RowSpacing + 18
			local bridgeModel = Instance.new("Model")
			bridgeModel.Name = "KrampusSkyBridge_" .. tostring(r)
			bridgeModel.Parent = decor

			-- Elevated wooden deck spanning X in [-36, +36] at Y = 14.2 (well above street patrols & Express Bus!)
			makePart({
				Name = "SkyBridgeDeck",
				Size = Vector3.new(72, 0.65, 5.2),
				CFrame = CFrame.new(origin + Vector3.new(0, 14.2, bridgeZ)),
				Color = Color3.fromRGB(112, 68, 44),
				Material = Enum.Material.WoodPlanks,
				Parent = bridgeModel,
			})

			-- Safety handrails along front & back of bridge deck
			for _, zSide in ipairs({ -2.45, 2.45 }) do
				makePart({
					Name = "SkyBridgeRail",
					Size = Vector3.new(72, 0.35, 0.35),
					CFrame = CFrame.new(origin + Vector3.new(0, 17.2, bridgeZ + zSide)),
					Color = Color3.fromRGB(215, 48, 58),
					Material = Enum.Material.SmoothPlastic,
					Parent = bridgeModel,
				})
				makePart({
					Name = "SkyBridgeGlowTrim",
					Size = Vector3.new(72, 0.2, 0.22),
					CFrame = CFrame.new(origin + Vector3.new(0, 14.6, bridgeZ + zSide)),
					Color = Color3.fromRGB(255, 175, 65),
					Material = Enum.Material.Neon,
					CanCollide = false,
					Parent = bridgeModel,
				})
			end

			-- Support pillars & climbable TrussPart ladders on both sidewalks (X = +-21.6)
			for _, side in ipairs({ -1, 1 }) do
				makePart({
					Name = "BridgeSupportPost",
					Size = Vector3.new(1.4, 14.2, 1.4),
					CFrame = CFrame.new(origin + Vector3.new(side * 22.8, 7.1, bridgeZ + 2.1)),
					Color = Color3.fromRGB(68, 46, 38),
					Material = Enum.Material.Wood,
					Parent = bridgeModel,
				})

				local ladder = Instance.new("TrussPart")
				ladder.Name = "SkyBridgeLadder"
				ladder.Size = Vector3.new(2, 15, 2)
				ladder.CFrame = CFrame.new(origin + Vector3.new(side * 22.8, 7.5, bridgeZ - 1.8))
				ladder.Color = Color3.fromRGB(225, 175, 65)
				ladder.Material = Enum.Material.WoodPlanks
				ladder.Style = Enum.Style.AlternatingSupports
				ladder.Anchored = true
				ladder.CanCollide = true
				ladder.Parent = bridgeModel
			end
		end
	end
end

--============================================================================
-- Public Entry Point
--============================================================================

function NeighborhoodDecorBuilder.BuildNeighborhoodEnvironment(params: DecorParams): Model
	local container = Instance.new("Model")
	container.Name = "NeighborhoodDecor"
	container.Parent = params.Parent

	local rng = Random.new(params.Seed + 7919)

	buildPerimeterBoundaries(container, params)
	buildBackgroundVista(container, params, rng)
	buildStreetAndYardDecor(container, params, rng)

	return container
end

return NeighborhoodDecorBuilder
