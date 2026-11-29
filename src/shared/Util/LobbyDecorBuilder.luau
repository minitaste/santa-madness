--!strict
--[[
	LobbyDecorBuilder.luau
	Procedural 3D builder for North Pole Lobby village vignettes, upgraded candy-cane
	streetlamps, overhead evergreen garland canopies, wayfinding signposts,
	visible perimeter fencing, outer pine forest, multi-peak snow mountains,
	and shimmering Northern Lights (Aurora Borealis).
]]

local LobbyDecorBuilder = {}

local SNOW_COLOR = Color3.fromRGB(238, 246, 255)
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
-- Shared Festive Prop Builders
--============================================================================

function LobbyDecorBuilder.BuildGiftBox(parent: Instance, cf: CFrame, size: Vector3, styleIndex: number)
	local style = GIFT_WRAP_COLORS[((styleIndex - 1) % #GIFT_WRAP_COLORS) + 1]
	local model = Instance.new("Model")
	model.Name = "LobbyGiftBox"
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
		Size = Vector3.new(size.X + 0.12, size.Y + 0.12, size.Z * 0.2),
		CFrame = cf * CFrame.new(0, size.Y * 0.5, 0),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "RibbonZ",
		Size = Vector3.new(size.X * 0.2, size.Y + 0.14, size.Z + 0.12),
		CFrame = cf * CFrame.new(0, size.Y * 0.5, 0),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "BowTop",
		Size = Vector3.new(size.X * 0.42, 0.35, size.Z * 0.42),
		CFrame = cf * CFrame.new(0, size.Y + 0.18, 0) * CFrame.Angles(0, math.rad(45), 0),
		Color = style.Ribbon,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
end

function LobbyDecorBuilder.BuildGiantCandyCane(parent: Instance, cf: CFrame, height: number)
	local model = Instance.new("Model")
	model.Name = "LobbyCandyCane"
	model.Parent = parent

	local segments = 6
	local segH = height / segments
	for i = 1, segments do
		local isRed = (i % 2 == 1)
		makePart({
			Name = "Shaft_" .. tostring(i),
			Size = Vector3.new(1.05, segH, 1.05),
			CFrame = cf * CFrame.new(0, (i - 0.5) * segH, 0),
			Color = if isRed then Color3.fromRGB(215, 38, 48) else Color3.fromRGB(250, 250, 255),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end

	makePart({
		Name = "HookTop",
		Size = Vector3.new(2.7, 1.0, 1.0),
		CFrame = cf * CFrame.new(0.825, height + 0.5, 0),
		Color = Color3.fromRGB(215, 38, 48),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HookTip",
		Size = Vector3.new(1.0, 1.7, 1.0),
		CFrame = cf * CFrame.new(1.675, height - 0.85, 0),
		Color = Color3.fromRGB(250, 250, 255),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
end

function LobbyDecorBuilder.BuildPineTree(
	parent: Instance,
	position: Vector3,
	scale: number,
	withOrnaments: boolean,
	canCollide: boolean
)
	local tree = Instance.new("Model")
	tree.Name = "LobbyPineTree"
	tree.Parent = parent

	makePart({
		Name = "Trunk",
		Size = Vector3.new(2.0 * scale, 4.4 * scale, 2.0 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, 2.2 * scale, 0)),
		Color = Color3.fromRGB(102, 66, 40),
		Material = Enum.Material.Wood,
		CanCollide = canCollide,
		Parent = tree,
	})

	local tiers = {
		{ Y = 5.4, W = 9.2, H = 4.2, Color = Color3.fromRGB(28, 108, 58) },
		{ Y = 8.6, W = 7.2, H = 3.9, Color = Color3.fromRGB(35, 124, 66) },
		{ Y = 11.4, W = 5.1, H = 3.5, Color = Color3.fromRGB(44, 140, 76) },
		{ Y = 13.8, W = 2.9, H = 2.7, Color = SNOW_COLOR },
	}

	for idx, tier in ipairs(tiers) do
		makePart({
			Name = "FoliageTier_" .. tostring(idx),
			Size = Vector3.new(tier.W * scale, tier.H * scale, tier.W * scale),
			CFrame = CFrame.new(position + Vector3.new(0, tier.Y * scale, 0))
				* CFrame.Angles(0, math.rad(idx * 23), 0),
			Color = tier.Color,
			Material = if idx == 4 then Enum.Material.Snow else Enum.Material.Grass,
			CanCollide = canCollide,
			Parent = tree,
		})

		if withOrnaments and idx <= 3 then
			for b = 1, 3 do
				local angle = math.rad((b - 1) * 120 + idx * 42)
				local radius = tier.W * 0.51 * scale
				local bulb = makePart({
					Name = string.format("Ornament_%d_%d", idx, b),
					Size = Vector3.new(0.95 * scale, 0.95 * scale, 0.95 * scale),
					CFrame = CFrame.new(
						position
							+ Vector3.new(math.cos(angle) * radius, (tier.Y - 0.55) * scale, math.sin(angle) * radius)
					),
					Color = BAUBLE_COLORS[((idx + b) % #BAUBLE_COLORS) + 1],
					Material = Enum.Material.Neon,
					Shape = Enum.PartType.Ball,
					CanCollide = false,
					Parent = tree,
				})
				bulb:SetAttribute("LobbyTwinkle", true)
				bulb:SetAttribute("TwinklePhase", (idx * 1.1) + (b * 0.8))
			end
		end
	end
end

local function buildSnowman(parent: Instance, cf: CFrame, scale: number, scarfColor: Color3?)
	local model = Instance.new("Model")
	model.Name = "LobbySnowman"
	model.Parent = parent

	local sc = scale
	makePart({
		Name = "BaseBall",
		Size = Vector3.new(4.2, 4.2, 4.2) * sc,
		CFrame = cf * CFrame.new(0, 2.0 * sc, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	makePart({
		Name = "MidBall",
		Size = Vector3.new(3.1, 3.1, 3.1) * sc,
		CFrame = cf * CFrame.new(0, 4.8 * sc, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	makePart({
		Name = "HeadBall",
		Size = Vector3.new(2.2, 2.2, 2.2) * sc,
		CFrame = cf * CFrame.new(0, 7.0 * sc, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})

	-- Scarf
	makePart({
		Name = "Scarf",
		Size = Vector3.new(0.55 * sc, 2.4 * sc, 2.4 * sc),
		CFrame = cf * CFrame.new(0, 6.0 * sc, 0) * CFrame.Angles(0, 0, math.pi * 0.5),
		Color = scarfColor or Color3.fromRGB(205, 38, 48),
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})

	-- Stick arms
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = if side < 0 then "LeftArm" else "RightArm",
			Size = Vector3.new(2.2 * sc, 0.25 * sc, 0.25 * sc),
			CFrame = cf * CFrame.new(side * 2.1 * sc, 5.1 * sc, 0) * CFrame.Angles(0, 0, math.rad(side * 22)),
			Color = Color3.fromRGB(108, 68, 38),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Carrot nose
	makePart({
		Name = "CarrotNose",
		Size = Vector3.new(0.4 * sc, 0.4 * sc, 1.3 * sc),
		CFrame = cf * CFrame.new(0, 7.0 * sc, -1.35 * sc),
		Color = Color3.fromRGB(245, 130, 35),
		CanCollide = false,
		Parent = model,
	})

	-- Coal eyes & buttons
	for _, xOff in ipairs({ -0.42, 0.42 }) do
		makePart({
			Name = "CoalEye",
			Size = Vector3.new(0.28, 0.28, 0.28) * sc,
			CFrame = cf * CFrame.new(xOff * sc, 7.35 * sc, -0.98 * sc),
			Color = Color3.fromRGB(25, 25, 32),
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end
	for _, yOff in ipairs({ 4.3, 5.1 }) do
		makePart({
			Name = "CoalButton",
			Size = Vector3.new(0.32, 0.32, 0.32) * sc,
			CFrame = cf * CFrame.new(0, yOff * sc, -1.45 * sc),
			Color = Color3.fromRGB(25, 25, 32),
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Top Hat
	makePart({
		Name = "HatBrim",
		Size = Vector3.new(2.8 * sc, 0.3 * sc, 2.8 * sc),
		CFrame = cf * CFrame.new(0, 8.05 * sc, 0),
		Color = Color3.fromRGB(30, 34, 42),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HatCrown",
		Size = Vector3.new(1.8 * sc, 1.6 * sc, 1.8 * sc),
		CFrame = cf * CFrame.new(0, 8.95 * sc, 0),
		Color = Color3.fromRGB(30, 34, 42),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
end

function LobbyDecorBuilder.BuildWoodenBench(parent: Instance, cf: CFrame)
	local bench = Instance.new("Model")
	bench.Name = "WoodenParkBench"
	bench.Parent = parent

	-- Seat planks
	makePart({
		Name = "Seat",
		Size = Vector3.new(6.8, 0.45, 2.2),
		CFrame = cf * CFrame.new(0, 1.7, 0),
		Color = Color3.fromRGB(142, 92, 54),
		Material = Enum.Material.WoodPlanks,
		Parent = bench,
	})
	-- Backrest
	makePart({
		Name = "Backrest",
		Size = Vector3.new(6.8, 1.5, 0.35),
		CFrame = cf * CFrame.new(0, 2.95, 0.95) * CFrame.Angles(math.rad(-10), 0, 0),
		Color = Color3.fromRGB(132, 84, 48),
		Material = Enum.Material.WoodPlanks,
		Parent = bench,
	})
	-- Cast-iron legs
	for _, xSide in ipairs({ -2.7, 2.7 }) do
		makePart({
			Name = "Leg",
			Size = Vector3.new(0.45, 1.7, 2.0),
			CFrame = cf * CFrame.new(xSide, 0.85, 0),
			Color = Color3.fromRGB(45, 52, 66),
			Material = Enum.Material.Metal,
			Parent = bench,
		})
	end
end

--============================================================================
-- Section 1: Candy-Cane Streetlamps & Draped Garland Canopies
--============================================================================

local function buildCandyStreetLamp(parent: Instance, position: Vector3): Vector3
	local lamp = Instance.new("Model")
	lamp.Name = "NorthPoleStreetLamp"
	lamp.Parent = parent

	-- Iron pedestal base
	makePart({
		Name = "BaseLower",
		Size = Vector3.new(2.4, 0.9, 2.4),
		CFrame = CFrame.new(position + Vector3.new(0, 0.45, 0)),
		Color = Color3.fromRGB(42, 50, 66),
		Material = Enum.Material.Metal,
		Parent = lamp,
	})
	makePart({
		Name = "BaseUpper",
		Size = Vector3.new(1.7, 0.7, 1.7),
		CFrame = CFrame.new(position + Vector3.new(0, 1.25, 0)),
		Color = Color3.fromRGB(54, 64, 82),
		Material = Enum.Material.Metal,
		Parent = lamp,
	})

	-- Candy-cane striped pole (6 alternating segments)
	local poleBottom = 1.6
	local segCount = 6
	local segH = 1.7
	for i = 1, segCount do
		local isRed = (i % 2 == 1)
		makePart({
			Name = "PoleStripe_" .. tostring(i),
			Size = Vector3.new(0.85, segH, 0.85),
			CFrame = CFrame.new(position + Vector3.new(0, poleBottom + (i - 0.5) * segH, 0)),
			Color = if isRed then Color3.fromRGB(205, 38, 48) else Color3.fromRGB(246, 248, 255),
			Material = Enum.Material.SmoothPlastic,
			Parent = lamp,
		})
	end

	-- Iron collar & snow-capped lantern finial
	local topY = poleBottom + segCount * segH
	makePart({
		Name = "LanternCollar",
		Size = Vector3.new(1.6, 0.45, 1.6),
		CFrame = CFrame.new(position + Vector3.new(0, topY + 0.225, 0)),
		Color = Color3.fromRGB(42, 50, 66),
		Material = Enum.Material.Metal,
		Parent = lamp,
	})

	local lanternPos = position + Vector3.new(0, topY + 1.55, 0)
	local lantern = makePart({
		Name = "LanternGlobe",
		Size = Vector3.new(2.1, 2.1, 2.1),
		CFrame = CFrame.new(lanternPos),
		Color = Color3.fromRGB(255, 228, 148),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = lamp,
	})

	makePart({
		Name = "LanternRoof",
		Size = Vector3.new(2.4, 0.45, 2.4),
		CFrame = CFrame.new(lanternPos + Vector3.new(0, 1.25, 0)),
		Color = Color3.fromRGB(42, 50, 66),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = lamp,
	})
	makePart({
		Name = "LanternSnowCap",
		Size = Vector3.new(2.1, 0.35, 2.1),
		CFrame = CFrame.new(lanternPos + Vector3.new(0, 1.62, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = lamp,
	})

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 222, 155)
	light.Brightness = 0.95
	light.Range = 28
	light.Shadows = true
	light.Parent = lantern

	return lanternPos
end

local function buildGarlandCanopy(parent: Instance, startPos: Vector3, endPos: Vector3, phaseOffset: number)
	local garland = Instance.new("Model")
	garland.Name = "PlazaGarlandCanopy"
	garland.Parent = parent

	-- Draped evergreen catenary made of 5 gently sagging segments
	local segs = 5
	local sagDepth = 1.6
	local prevPt = startPos
	for i = 1, segs do
		local t = i / segs
		local sag = math.sin(t * math.pi) * sagDepth
		local nextPt = startPos:Lerp(endPos, t) - Vector3.new(0, sag, 0)
		local segMid = (prevPt + nextPt) * 0.5
		local segLen = (nextPt - prevPt).Magnitude

		makePart({
			Name = "GarlandSeg_" .. tostring(i),
			Size = Vector3.new(0.75, 0.75, segLen + 0.15),
			CFrame = CFrame.lookAt(segMid, nextPt),
			Color = Color3.fromRGB(30, 120, 62),
			Material = Enum.Material.Grass,
			CanCollide = false,
			Parent = garland,
		})

		if i < segs then
			local bulb = makePart({
				Name = "GarlandBulb_" .. tostring(i),
				Size = Vector3.new(0.85, 0.85, 0.85),
				CFrame = CFrame.new(nextPt - Vector3.new(0, 0.65, 0)),
				Color = BAUBLE_COLORS[((i + phaseOffset) % #BAUBLE_COLORS) + 1],
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = garland,
			})
			bulb:SetAttribute("LobbyTwinkle", true)
			bulb:SetAttribute("TwinklePhase", phaseOffset * 0.9 + i * 0.7)
		end

		prevPt = nextPt
	end
end

--============================================================================
-- Section 2: Village Vignettes (Skating Pond, Firepit Lounge, Signpost)
--============================================================================

local function buildFrozenSkatingPond(parent: Instance, center: Vector3)
	local pond = Instance.new("Model")
	pond.Name = "FrozenSkatingPond"
	pond.Parent = parent

	-- Layered oval ice slabs (non-overlapping in Y to prevent Z-fighting)
	makePart({
		Name = "IceSurfaceMain",
		Size = Vector3.new(30, 0.36, 22),
		CFrame = CFrame.new(center + Vector3.new(0, 0.18, 0)),
		Color = Color3.fromRGB(165, 222, 250),
		Material = Enum.Material.Ice,
		Parent = pond,
	})
	makePart({
		Name = "IceSurfaceCross",
		Size = Vector3.new(22, 0.32, 28),
		CFrame = CFrame.new(center + Vector3.new(0, 0.16, 0)),
		Color = Color3.fromRGB(172, 228, 252),
		Material = Enum.Material.Ice,
		Parent = pond,
	})

	-- Organic perimeter snowbanks framing the pond
	local bankCount = 10
	for i = 1, bankCount do
		local angle = (i / bankCount) * math.pi * 2
		local rx = 16.5 + (i % 2) * 1.4
		local rz = 14.5 + ((i + 1) % 2) * 1.4
		makePart({
			Name = "PondSnowbank_" .. tostring(i),
			Size = Vector3.new(7.5, 2.2 + (i % 3) * 0.5, 5.5),
			CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * rx, 0.75, math.sin(angle) * rz))
				* CFrame.Angles(0, -angle, 0),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Shape = Enum.PartType.Ball,
			Parent = pond,
		})
	end

	-- 4 warm string-light poles at the pond corners
	local poleOffsets = {
		Vector3.new(-15, 0, -11),
		Vector3.new(15, 0, -11),
		Vector3.new(15, 0, 11),
		Vector3.new(-15, 0, 11),
	}
	local poleTops: { Vector3 } = {}
	for idx, off in ipairs(poleOffsets) do
		local p = center + off
		makePart({
			Name = "PondLightPost_" .. tostring(idx),
			Size = Vector3.new(0.7, 9.5, 0.7),
			CFrame = CFrame.new(p + Vector3.new(0, 4.75, 0)),
			Color = Color3.fromRGB(110, 72, 44),
			Material = Enum.Material.Wood,
			Parent = pond,
		})
		local top = p + Vector3.new(0, 9.8, 0)
		local orb = makePart({
			Name = "PondPostOrb_" .. tostring(idx),
			Size = Vector3.new(1.2, 1.2, 1.2),
			CFrame = CFrame.new(top),
			Color = Color3.fromRGB(255, 226, 150),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = pond,
		})
		if idx == 1 or idx == 3 then
			local l = Instance.new("PointLight")
			l.Color = Color3.fromRGB(255, 220, 155)
			l.Brightness = 0.8
			l.Range = 24
			l.Shadows = false
			l.Parent = orb
		end
		table.insert(poleTops, top)
	end

	-- String garlands around the pond
	for i = 1, #poleTops do
		local nextIdx = (i % #poleTops) + 1
		buildGarlandCanopy(pond, poleTops[i], poleTops[nextIdx], i + 10)
	end

	-- Spectator benches & cheerful Snowman Family beside the ice
	LobbyDecorBuilder.BuildWoodenBench(pond, CFrame.lookAt(center + Vector3.new(19, 0, -3), center))
	LobbyDecorBuilder.BuildWoodenBench(pond, CFrame.lookAt(center + Vector3.new(19, 0, 5), center))
	buildSnowman(pond, CFrame.new(center + Vector3.new(-19, 0, 3)) * CFrame.Angles(0, math.rad(-65), 0), 1.0, Color3.fromRGB(205, 38, 48))
	buildSnowman(pond, CFrame.new(center + Vector3.new(-17.5, 0, 8.5)) * CFrame.Angles(0, math.rad(-45), 0), 0.65, Color3.fromRGB(48, 155, 220))
end

local function buildCozyFirepitLounge(parent: Instance, center: Vector3)
	local lounge = Instance.new("Model")
	lounge.Name = "CozyFirepitLounge"
	lounge.Parent = parent

	-- Circular cobblestone hearth pad
	makePart({
		Name = "HearthPad",
		Size = Vector3.new(26, 0.34, 26),
		CFrame = CFrame.new(center + Vector3.new(0, 0.17, 0)),
		Color = Color3.fromRGB(145, 152, 166),
		Material = Enum.Material.Cobblestone,
		Parent = lounge,
	})

	-- Stone firepit ring (8 cobble blocks in an octagon)
	for i = 1, 8 do
		local angle = (i / 8) * math.pi * 2
		makePart({
			Name = "FirepitStone_" .. tostring(i),
			Size = Vector3.new(2.8, 1.8, 1.4),
			CFrame = CFrame.new(center + Vector3.new(math.cos(angle) * 3.4, 1.05, math.sin(angle) * 3.4))
				* CFrame.Angles(0, -angle + math.pi * 0.5, 0),
			Color = Color3.fromRGB(108, 114, 128),
			Material = Enum.Material.Slate,
			Parent = lounge,
		})
	end

	-- Crossed firewood logs & glowing embers
	for _, rotY in ipairs({ 20, 80, 140 }) do
		makePart({
			Name = "FireLog",
			Size = Vector3.new(4.2, 0.8, 0.8),
			CFrame = CFrame.new(center + Vector3.new(0, 0.9, 0)) * CFrame.Angles(0, math.rad(rotY), math.rad(12)),
			Color = Color3.fromRGB(92, 54, 32),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = lounge,
		})
	end

	local emberCore = makePart({
		Name = "FireEmberCore",
		Size = Vector3.new(2.6, 0.9, 2.6),
		CFrame = CFrame.new(center + Vector3.new(0, 1.1, 0)),
		Color = Color3.fromRGB(255, 130, 35),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = lounge,
	})

	local fire = Instance.new("Fire")
	fire.Heat = 6
	fire.Size = 5
	fire.Color = Color3.fromRGB(255, 165, 55)
	fire.SecondaryColor = Color3.fromRGB(255, 85, 25)
	fire.Parent = emberCore

	local embers = Instance.new("ParticleEmitter")
	embers.Color = ColorSequence.new(Color3.fromRGB(255, 200, 85), Color3.fromRGB(255, 95, 30))
	embers.Size = NumberSequence.new(0.22, 0)
	embers.Lifetime = NumberRange.new(1.5, 2.8)
	embers.Rate = 12
	embers.Speed = NumberRange.new(2.5, 5.5)
	embers.SpreadAngle = Vector2.new(25, 25)
	embers.Parent = emberCore

	local fireLight = Instance.new("PointLight")
	fireLight.Color = Color3.fromRGB(255, 185, 105)
	fireLight.Brightness = 1.1
	fireLight.Range = 28
	fireLight.Shadows = true
	fireLight.Parent = emberCore

	-- 4 Wooden benches facing the firepit
	local benchAngles = { 45, 135, 225, 315 }
	for _, deg in ipairs(benchAngles) do
		local rad = math.rad(deg)
		local bPos = center + Vector3.new(math.cos(rad) * 9.5, 0.34, math.sin(rad) * 9.5)
		LobbyDecorBuilder.BuildWoodenBench(lounge, CFrame.lookAt(bPos, center + Vector3.new(0, 0.34, 0)))
	end

	-- Cozy tree-stump cocoa table with mugs
	local stumpPos = center + Vector3.new(-10.5, 0.34, 0)
	makePart({
		Name = "CocoaStumpTable",
		Size = Vector3.new(2.6, 2.6, 2.6),
		CFrame = CFrame.new(stumpPos + Vector3.new(0, 1.3, 0)) * CFrame.Angles(0, 0, math.pi * 0.5),
		Color = Color3.fromRGB(115, 74, 42),
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = lounge,
	})
	for _, mugOff in ipairs({ Vector3.new(-0.55, 2.95, -0.35), Vector3.new(0.5, 2.95, 0.4) }) do
		local mug = makePart({
			Name = "HotCocoaMugProp",
			Size = Vector3.new(0.65, 0.7, 0.65),
			CFrame = CFrame.new(stumpPos + mugOff),
			Color = Color3.fromRGB(205, 45, 55),
			CanCollide = false,
			Parent = lounge,
		})
		local steam = Instance.new("ParticleEmitter")
		steam.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255))
		steam.Size = NumberSequence.new(0.25, 0.6)
		steam.Transparency = NumberSequence.new(0.55, 1)
		steam.Lifetime = NumberRange.new(1.0, 1.6)
		steam.Rate = 4
		steam.Speed = NumberRange.new(1.0, 1.8)
		steam.Parent = mug
	end
end

local function buildDirectionalSignpost(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "NorthPoleSignpost"
	model.Parent = parent

	-- Snow-dusted stone base & striped North Pole post
	makePart({
		Name = "Base",
		Size = Vector3.new(2.2, 0.8, 2.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.4, 0)),
		Color = Color3.fromRGB(115, 122, 138),
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "Post",
		Size = Vector3.new(0.8, 10.5, 0.8),
		CFrame = CFrame.new(position + Vector3.new(0, 5.65, 0)),
		Color = Color3.fromRGB(120, 76, 46),
		Material = Enum.Material.Wood,
		Parent = model,
	})
	makePart({
		Name = "FinialOrb",
		Size = Vector3.new(1.4, 1.4, 1.4),
		CFrame = CFrame.new(position + Vector3.new(0, 11.4, 0)),
		Color = Color3.fromRGB(245, 195, 65),
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})

	local plaques = {
		{ Y = 9.4, RotY = 0, Text = "🛷 SLEIGH PORTALS ↑", Color = Color3.fromRGB(35, 95, 155) },
		{ Y = 7.7, RotY = -28, Text = "← 🍬 CANDY CANE SHOP", Color = Color3.fromRGB(175, 45, 55) },
		{ Y = 6.0, RotY = 28, Text = "🎯 PRACTICE YARD →", Color = Color3.fromRGB(40, 138, 82) },
	}

	for idx, pq in ipairs(plaques) do
		local board = makePart({
			Name = "SignPlaque_" .. tostring(idx),
			Size = Vector3.new(6.8, 1.35, 0.35),
			CFrame = CFrame.new(position + Vector3.new(0, pq.Y, 0)) * CFrame.Angles(0, math.rad(pq.RotY), 0),
			Color = pq.Color,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		for _, face in ipairs({ Enum.NormalId.Back, Enum.NormalId.Front }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 35
			gui.Parent = board

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 1)
			lbl.BackgroundTransparency = 1
			lbl.Text = pq.Text
			lbl.TextColor3 = Color3.fromRGB(255, 245, 220)
			lbl.Font = Enum.Font.FredokaOne
			lbl.TextScaled = true
			lbl.Parent = gui
		end
	end
end

--============================================================================
-- Section 3: Perimeter Timber Fence, Outer Pine Forest, Mountains & Aurora
--============================================================================

local function buildFenceRun(parent: Instance, startPos: Vector3, endPos: Vector3, prefix: string)
	local delta = endPos - startPos
	local length = delta.Magnitude
	local mid = (startPos + endPos) * 0.5
	local cf = CFrame.lookAt(mid, endPos)

	for _, railY in ipairs({ 1.25, 2.75 }) do
		makePart({
			Name = prefix .. "_Rail",
			Size = Vector3.new(0.55, 0.5, length),
			CFrame = cf * CFrame.new(0, railY, 0),
			Color = Color3.fromRGB(130, 84, 50),
			Material = Enum.Material.WoodPlanks,
			Parent = parent,
		})
	end

	local postCount = math.max(2, math.floor(length / 22) + 1)
	for i = 0, postCount - 1 do
		local alpha = i / (postCount - 1)
		local p = startPos:Lerp(endPos, alpha)
		makePart({
			Name = string.format("%s_Post_%d", prefix, i),
			Size = Vector3.new(1.05, 4.1, 1.05),
			CFrame = CFrame.new(p + Vector3.new(0, 2.05, 0)),
			Color = Color3.fromRGB(108, 68, 40),
			Material = Enum.Material.Wood,
			Parent = parent,
		})
		makePart({
			Name = string.format("%s_Cap_%d", prefix, i),
			Size = Vector3.new(1.25, 0.38, 1.25),
			CFrame = CFrame.new(p + Vector3.new(0, 4.24, 0)),
			Color = if i % 2 == 0 then SNOW_COLOR else Color3.fromRGB(255, 215, 95),
			Material = if i % 2 == 0 then Enum.Material.Snow else Enum.Material.Neon,
			CanCollide = false,
			Parent = parent,
		})
	end
end

local function buildHorizonVista(parent: Instance, origin: Vector3)
	local vista = Instance.new("Model")
	vista.Name = "LobbyHorizonVista"
	vista.Parent = parent

	local rng = Random.new(20261225)

	-- 1. Visible snow-capped timber perimeter fence around the playable village
	local fenceX = 126
	local fenceZ = 114
	local fenceModel = Instance.new("Model")
	fenceModel.Name = "VillagePerimeterFence"
	fenceModel.Parent = vista

	buildFenceRun(fenceModel, origin + Vector3.new(-fenceX, 0, -fenceZ), origin + Vector3.new(fenceX, 0, -fenceZ), "NorthFence")
	buildFenceRun(fenceModel, origin + Vector3.new(-fenceX, 0, fenceZ), origin + Vector3.new(fenceX, 0, fenceZ), "SouthFence")
	buildFenceRun(fenceModel, origin + Vector3.new(-fenceX, 0, -fenceZ), origin + Vector3.new(-fenceX, 0, fenceZ), "WestFence")
	buildFenceRun(fenceModel, origin + Vector3.new(fenceX, 0, -fenceZ), origin + Vector3.new(fenceX, 0, fenceZ), "EastFence")

	-- 2. Dense Outer Pine Forest Belt (between visible fence and mountain foothills)
	local forest = Instance.new("Model")
	forest.Name = "OuterPineForest"
	forest.Parent = vista

	for z = -124, 124, 24 do
		for _, side in ipairs({ -1, 1 }) do
			LobbyDecorBuilder.BuildPineTree(
				forest,
				origin + Vector3.new(side * rng:NextNumber(132, 146), 0, z + rng:NextNumber(-5, 5)),
				rng:NextNumber(1.2, 1.75),
				false,
				false
			)
		end
	end
	for x = -124, 124, 26 do
		LobbyDecorBuilder.BuildPineTree(
			forest,
			origin + Vector3.new(x + rng:NextNumber(-5, 5), 0, -rng:NextNumber(120, 134)),
			rng:NextNumber(1.25, 1.8),
			false,
			false
		)
		LobbyDecorBuilder.BuildPineTree(
			forest,
			origin + Vector3.new(x + rng:NextNumber(-5, 5), 0, rng:NextNumber(120, 134)),
			rng:NextNumber(1.15, 1.65),
			false,
			false
		)
	end

	-- 3. Multi-Peak Snow-Capped Horizon Mountains framing the village
	local mountainRing = Instance.new("Model")
	mountainRing.Name = "PerimeterMountains"
	mountainRing.Parent = vista

	local mountainOffsets = {
		Vector3.new(-148, 0, -138),
		Vector3.new(-92, 0, -148),
		Vector3.new(-32, 0, -152),
		Vector3.new(32, 0, -152),
		Vector3.new(92, 0, -148),
		Vector3.new(148, 0, -138),
		Vector3.new(-156, 0, -76),
		Vector3.new(-158, 0, -10),
		Vector3.new(-156, 0, 56),
		Vector3.new(-148, 0, 122),
		Vector3.new(156, 0, -76),
		Vector3.new(158, 0, -10),
		Vector3.new(156, 0, 56),
		Vector3.new(148, 0, 122),
		Vector3.new(-92, 0, 146),
		Vector3.new(-28, 0, 150),
		Vector3.new(28, 0, 150),
		Vector3.new(92, 0, 146),
	}
	for idx, mPos in ipairs(mountainOffsets) do
		local height = 44 + (idx % 4) * 14
		local width = 52 + (idx % 3) * 12
		local rotY = math.rad(idx * 37)

		makePart({
			Name = "MountainBase_" .. tostring(idx),
			Size = Vector3.new(width, height, width),
			CFrame = CFrame.new(origin + mPos + Vector3.new(0, height * 0.36, 0)) * CFrame.Angles(0, rotY, 0),
			Color = Color3.fromRGB(98, 120, 152),
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = mountainRing,
		})
		makePart({
			Name = "MountainMidRidge_" .. tostring(idx),
			Size = Vector3.new(width * 0.72, height * 0.55, width * 0.72),
			CFrame = CFrame.new(origin + mPos + Vector3.new(0, height * 0.66, 0)) * CFrame.Angles(0, rotY + 0.4, 0),
			Color = Color3.fromRGB(132, 156, 188),
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = mountainRing,
		})
		makePart({
			Name = "SnowPeak_" .. tostring(idx),
			Size = Vector3.new(width * 0.5, height * 0.36, width * 0.5),
			CFrame = CFrame.new(origin + mPos + Vector3.new(0, height * 0.94, 0)) * CFrame.Angles(0, rotY + 0.75, 0),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = mountainRing,
		})
	end

	-- 4. Shimmering Aurora Borealis Ribbons arching above the North Horizon
	local auroraColors = {
		Color3.fromRGB(65, 245, 185),
		Color3.fromRGB(85, 215, 255),
		Color3.fromRGB(155, 115, 255),
		Color3.fromRGB(75, 240, 210),
	}
	for i = 1, 7 do
		local xOff = (i - 4) * 44
		local yOff = 112 + (i % 3) * 11
		local zOff = -146 - (i % 2) * 14
		local ribbon = makePart({
			Name = "AuroraRibbon_" .. tostring(i),
			Size = Vector3.new(58, 17, 1.5),
			CFrame = CFrame.new(origin + Vector3.new(xOff, yOff, zOff))
				* CFrame.Angles(math.rad(14), math.rad((i - 4) * 10), math.rad(if i % 2 == 0 then 6 else -6)),
			Color = auroraColors[((i - 1) % #auroraColors) + 1],
			Material = Enum.Material.Neon,
			Transparency = 0.72,
			CanCollide = false,
			CastShadow = false,
			Parent = vista,
		})
		ribbon:SetAttribute("LobbyAurora", true)
		ribbon:SetAttribute("AuroraIndex", i)
	end
end

--============================================================================
-- Public Entry Point
--============================================================================

function LobbyDecorBuilder.BuildLobbyDecor(lobbyModel: Model, origin: Vector3)
	local decorContainer = Instance.new("Model")
	decorContainer.Name = "LobbyVillageDecor"
	decorContainer.Parent = lobbyModel

	-- 1. Upgraded Candy-Cane Streetlamps & Overhead Garland Canopies
	local nsLampPairs = {
		{ Left = Vector3.new(-15, 0.24, 42), Right = Vector3.new(15, 0.24, 42) },
		{ Left = Vector3.new(-15, 0.24, -10), Right = Vector3.new(15, 0.24, -10) },
	}
	for idx, pair in ipairs(nsLampPairs) do
		local leftLantern = buildCandyStreetLamp(decorContainer, origin + pair.Left)
		local rightLantern = buildCandyStreetLamp(decorContainer, origin + pair.Right)
		buildGarlandCanopy(decorContainer, leftLantern, rightLantern, idx)
	end

	local ewLampPairs = {
		{ North = Vector3.new(-46, 0.24, 4), South = Vector3.new(-46, 0.24, 24) },
		{ North = Vector3.new(46, 0.24, 4), South = Vector3.new(46, 0.24, 24) },
	}
	for idx, pair in ipairs(ewLampPairs) do
		local northLantern = buildCandyStreetLamp(decorContainer, origin + pair.North)
		local southLantern = buildCandyStreetLamp(decorContainer, origin + pair.South)
		buildGarlandCanopy(decorContainer, northLantern, southLantern, idx + 4)
	end

	-- 2. Interior Festive Ornamented Pine Trees framing the village wings
	local pineSpots = {
		{ Pos = Vector3.new(-68, 0, -56), Scale = 1.35 },
		{ Pos = Vector3.new(68, 0, -56), Scale = 1.35 },
		{ Pos = Vector3.new(-98, 0, -32), Scale = 1.45 },
		{ Pos = Vector3.new(98, 0, -32), Scale = 1.45 },
		{ Pos = Vector3.new(-102, 0, 48), Scale = 1.35 },
		{ Pos = Vector3.new(102, 0, 48), Scale = 1.35 },
		{ Pos = Vector3.new(-36, 0, 82), Scale = 1.25 },
		{ Pos = Vector3.new(36, 0, 82), Scale = 1.25 },
	}
	for _, ps in ipairs(pineSpots) do
		LobbyDecorBuilder.BuildPineTree(decorContainer, origin + ps.Pos, ps.Scale, true, true)
	end

	-- 3. SW & SE Village Vignettes
	buildFrozenSkatingPond(decorContainer, origin + Vector3.new(-66, 0, 64))
	buildCozyFirepitLounge(decorContainer, origin + Vector3.new(66, 0, 64))

	-- 4. Crossroads Directional Signpost & Flanking Accent Props
	buildDirectionalSignpost(decorContainer, origin + Vector3.new(16, 0.24, 34))

	-- Flanking candy canes & snowman near plaza corners (outside main walk paths)
	LobbyDecorBuilder.BuildGiantCandyCane(decorContainer, CFrame.new(origin + Vector3.new(-22, 0.24, 48)), 7.5)
	LobbyDecorBuilder.BuildGiantCandyCane(
		decorContainer,
		CFrame.new(origin + Vector3.new(22, 0.24, 48)) * CFrame.Angles(0, math.pi, 0),
		7.5
	)
	buildSnowman(
		decorContainer,
		CFrame.new(origin + Vector3.new(-26, 0.24, 34)) * CFrame.Angles(0, math.rad(35), 0),
		0.95,
		Color3.fromRGB(48, 165, 92)
	)

	-- 5. Horizon Vista (Timber Perimeter Fence, Outer Forest, Multi-Peak Mountains, Aurora)
	buildHorizonVista(decorContainer, origin)
end

return LobbyDecorBuilder
