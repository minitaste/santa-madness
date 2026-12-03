--!strict
--[[
	LobbyBuilder.luau
	Procedural 3D builder for the North Pole Dispatch Village Hub:
	- Glacial & Snowy Island Foundation + Arrival Compass Medallion & Welcome Arch
	- Layered Cobblestone Plaza & Gold-Trimmed Festive Carpets
	- Grand Christmas Tree Centerpiece with Gift Piles, Benches, & Circular Toy Train
	- Santa's Command Workshop (Gable Snow Roof, Clock Tower, Smoking Chimneys, Framed Windows)
	- 2 Interactive Sleigh Matchmaking Portals with Detailed Sleighs & Hitched Reindeer
	- West Wing: Candy Cane Shop Cabin & Upgraded Quartermaster Barnaby
	- East Wing: Split-Rail Practice & Training Yard with Entry Arch & Target Props
]]

local Workspace = game:GetService("Workspace")
local Types = require(script.Parent.Parent.Types)
local LobbyDecorBuilder = require(script.Parent.LobbyDecorBuilder)
local LobbyParkourBuilder = require(script.Parent.LobbyParkourBuilder)

local LobbyBuilder = {}

export type BuiltStation = {
	StationId: string,
	PadPart: Part,
	StatusLabel: TextLabel,
	SubStatusLabel: TextLabel,
}

local SNOW_COLOR = Color3.fromRGB(238, 246, 255)
local GOLD_COLOR = Color3.fromRGB(245, 198, 62)
local BAUBLE_COLORS = {
	Color3.fromRGB(255, 70, 85),
	Color3.fromRGB(255, 215, 65),
	Color3.fromRGB(85, 225, 255),
	Color3.fromRGB(195, 95, 255),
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
-- Helper Builders for Architectural Details
--============================================================================

local function buildCandyStripedPillar(parent: Instance, basePos: Vector3, height: number, width: number, namePrefix: string)
	local segCount = math.max(4, math.floor(height / 1.8))
	local segH = height / segCount
	for i = 1, segCount do
		local isRed = (i % 2 == 1)
		makePart({
			Name = string.format("%s_Seg_%d", namePrefix, i),
			Size = Vector3.new(width, segH, width),
			CFrame = CFrame.new(basePos + Vector3.new(0, (i - 0.5) * segH, 0)),
			Color = if isRed then Color3.fromRGB(205, 38, 48) else Color3.fromRGB(248, 250, 255),
			Material = Enum.Material.SmoothPlastic,
			Parent = parent,
		})
	end
	-- Gold finial cap
	makePart({
		Name = namePrefix .. "_Cap",
		Size = Vector3.new(width * 1.25, 0.55, width * 1.25),
		CFrame = CFrame.new(basePos + Vector3.new(0, height + 0.275, 0)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = parent,
	})
end

local function buildRestingReindeer(parent: Instance, cf: CFrame, isRudolph: boolean)
	local deer = Instance.new("Model")
	deer.Name = if isRudolph then "RudolphReindeer" else "HitchedReindeer"
	deer.Parent = parent

	local furColor = Color3.fromRGB(132, 86, 52)
	local darkBrown = Color3.fromRGB(82, 52, 32)
	local antlerColor = Color3.fromRGB(198, 174, 140)

	-- Body
	makePart({
		Name = "Body",
		Size = Vector3.new(1.8, 1.7, 3.6),
		CFrame = cf * CFrame.new(0, 2.4, 0),
		Color = furColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = deer,
	})
	-- Festive harness strap
	makePart({
		Name = "Harness",
		Size = Vector3.new(1.9, 1.8, 0.55),
		CFrame = cf * CFrame.new(0, 2.42, -0.4),
		Color = Color3.fromRGB(198, 36, 46),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = deer,
	})
	-- Legs
	for _, xOff in ipairs({ -0.6, 0.6 }) do
		for _, zOff in ipairs({ -1.25, 1.25 }) do
			makePart({
				Name = "Leg",
				Size = Vector3.new(0.45, 1.75, 0.45),
				CFrame = cf * CFrame.new(xOff, 0.875, zOff),
				Color = darkBrown,
				Parent = deer,
			})
		end
	end
	-- Neck & Head
	makePart({
		Name = "Neck",
		Size = Vector3.new(0.95, 1.8, 0.95),
		CFrame = cf * CFrame.new(0, 3.55, -1.55) * CFrame.Angles(math.rad(-20), 0, 0),
		Color = furColor,
		Parent = deer,
	})
	makePart({
		Name = "Head",
		Size = Vector3.new(1.1, 1.05, 1.75),
		CFrame = cf * CFrame.new(0, 4.45, -2.1),
		Color = furColor,
		Parent = deer,
	})
	-- Nose (glowing red for Rudolph)
	makePart({
		Name = "Nose",
		Size = Vector3.new(0.42, 0.42, 0.42),
		CFrame = cf * CFrame.new(0, 4.4, -3.05),
		Color = if isRudolph then Color3.fromRGB(255, 55, 65) else Color3.fromRGB(32, 26, 24),
		Material = if isRudolph then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = deer,
	})
	-- Antlers
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = "AntlerMain",
			Size = Vector3.new(0.22, 1.5, 0.22),
			CFrame = cf * CFrame.new(side * 0.45, 5.45, -1.75) * CFrame.Angles(math.rad(12), 0, math.rad(-side * 24)),
			Color = antlerColor,
			CanCollide = false,
			Parent = deer,
		})
		makePart({
			Name = "AntlerTine",
			Size = Vector3.new(0.18, 0.75, 0.18),
			CFrame = cf * CFrame.new(side * 0.72, 5.85, -1.95) * CFrame.Angles(math.rad(-25), 0, math.rad(-side * 12)),
			Color = antlerColor,
			CanCollide = false,
			Parent = deer,
		})
	end
end

local function buildDockedSleigh(parent: Instance, centerCF: CFrame, accentColor: Color3)
	local sleigh = Instance.new("Model")
	sleigh.Name = "DockedSantaSleigh"
	sleigh.Parent = parent

	-- Gold Sleigh Runners + Curved Front Tips
	for _, xSide in ipairs({ -4.2, 4.2 }) do
		makePart({
			Name = "Runner",
			Size = Vector3.new(0.55, 0.55, 13.5),
			CFrame = centerCF * CFrame.new(xSide, 0.55, 0),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = sleigh,
		})
		makePart({
			Name = "RunnerFrontCurl",
			Size = Vector3.new(0.55, 2.2, 0.55),
			CFrame = centerCF * CFrame.new(xSide, 1.4, -7.1) * CFrame.Angles(math.rad(-35), 0, 0),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = sleigh,
		})
		-- Vertical runner struts
		for _, zStrut in ipairs({ -3.6, 3.6 }) do
			makePart({
				Name = "RunnerStrut",
				Size = Vector3.new(0.45, 1.4, 0.45),
				CFrame = centerCF * CFrame.new(xSide, 1.35, zStrut),
				Color = GOLD_COLOR,
				Material = Enum.Material.Metal,
				Parent = sleigh,
			})
		end
	end

	-- Sleigh Body Chassis + Gold Side Trim Rails
	makePart({
		Name = "SleighHull",
		Size = Vector3.new(8.4, 3.0, 10.6),
		CFrame = centerCF * CFrame.new(0, 2.8, 0),
		Color = accentColor,
		Material = Enum.Material.SmoothPlastic,
		Parent = sleigh,
	})
	for _, xSide in ipairs({ -4.35, 4.35 }) do
		makePart({
			Name = "GoldSideTrim",
			Size = Vector3.new(0.3, 0.45, 10.8),
			CFrame = centerCF * CFrame.new(xSide, 4.15, 0),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = sleigh,
		})
	end

	-- Plush Velvet Seat Bench & Gold Backrest
	makePart({
		Name = "SeatCushion",
		Size = Vector3.new(7.4, 0.9, 2.8),
		CFrame = centerCF * CFrame.new(0, 4.55, -1.8),
		Color = Color3.fromRGB(115, 24, 34),
		Material = Enum.Material.Fabric,
		Parent = sleigh,
	})
	makePart({
		Name = "Backrest",
		Size = Vector3.new(8.7, 3.8, 1.3),
		CFrame = centerCF * CFrame.new(0, 5.0, 4.8),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = sleigh,
	})

	-- Glowing Brass Front Headlamp
	local headlamp = makePart({
		Name = "SleighHeadlamp",
		Size = Vector3.new(1.5, 1.5, 0.7),
		CFrame = centerCF * CFrame.new(0, 3.4, -5.5),
		Color = Color3.fromRGB(255, 232, 155),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = sleigh,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 226, 155)
	light.Brightness = 0.85
	light.Range = 20
	light.Shadows = false
	light.Parent = headlamp

	-- Overflowing Toy Sack + Protruding Wrapped Presents
	makePart({
		Name = "GiftSack",
		Size = Vector3.new(5.4, 4.6, 4.4),
		CFrame = centerCF * CFrame.new(0, 5.4, 1.8),
		Color = Color3.fromRGB(162, 108, 64),
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Ball,
		Parent = sleigh,
	})
	LobbyDecorBuilder.BuildGiftBox(sleigh, centerCF * CFrame.new(-2.4, 4.3, 1.6) * CFrame.Angles(0, math.rad(18), 0), Vector3.new(1.9, 1.8, 1.9), 1)
	LobbyDecorBuilder.BuildGiftBox(sleigh, centerCF * CFrame.new(2.3, 4.3, 2.2) * CFrame.Angles(0, math.rad(-22), 0), Vector3.new(2.0, 1.6, 1.8), 2)

	-- Two Stylized Resting Reindeer hitched neatly beside the sleigh
	buildRestingReindeer(sleigh, centerCF * CFrame.new(-6.8, 0, -2.5) * CFrame.Angles(0, math.rad(165), 0), true)
	buildRestingReindeer(sleigh, centerCF * CFrame.new(6.8, 0, -2.5) * CFrame.Angles(0, math.rad(-165), 0), false)
end

--============================================================================
-- Section 1: South Arrival Arch & Compass Medallion
--============================================================================

local function buildArrivalPlaza(lobbyModel: Model, origin: Vector3): SpawnLocation
	local arrival = Instance.new("Model")
	arrival.Name = "NorthPoleArrivalPlaza"
	arrival.Parent = lobbyModel

	local spawnCenter = origin + Vector3.new(0, 0, 58)

	-- Stepped stone & gold medallion ring around SpawnLocation
	makePart({
		Name = "MedallionOuterRing",
		Size = Vector3.new(20, 0.36, 20),
		CFrame = CFrame.new(spawnCenter + Vector3.new(0, 0.18, 0)),
		Color = Color3.fromRGB(132, 142, 160),
		Material = Enum.Material.Cobblestone,
		Parent = arrival,
	})
	makePart({
		Name = "MedallionGoldBorder",
		Size = Vector3.new(17.4, 0.44, 17.4),
		CFrame = CFrame.new(spawnCenter + Vector3.new(0, 0.22, 0)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = arrival,
	})

	-- Tasteful stone-and-gold SpawnLocation (replaces blinding yellow neon block)
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "LobbySpawn"
	spawnLoc.Size = Vector3.new(15.6, 0.5, 15.6)
	spawnLoc.CFrame = CFrame.new(spawnCenter + Vector3.new(0, 0.25, 0))
	spawnLoc.Anchored = true
	spawnLoc.Color = Color3.fromRGB(42, 62, 92)
	spawnLoc.Material = Enum.Material.Marble
	spawnLoc.TopSurface = Enum.SurfaceType.Smooth
	spawnLoc.Parent = lobbyModel

	-- Decorative compass star inlay flush atop spawn medallion
	makePart({
		Name = "CompassStarA",
		Size = Vector3.new(11, 0.08, 2.2),
		CFrame = CFrame.new(spawnCenter + Vector3.new(0, 0.54, 0)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = arrival,
	})
	makePart({
		Name = "CompassStarB",
		Size = Vector3.new(2.2, 0.08, 11),
		CFrame = CFrame.new(spawnCenter + Vector3.new(0, 0.54, 0)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = arrival,
	})

	-- Candy-Cane & Evergreen Welcome Archway framing the view toward the Grand Tree
	local archZ = 48.5
	for _, xSide in ipairs({ -12.5, 12.5 }) do
		buildCandyStripedPillar(arrival, origin + Vector3.new(xSide, 0.24, archZ), 13.0, 2.2, "ArrivalArchPillar")
	end

	-- Evergreen lintel beam across top of the Arrival Arch
	makePart({
		Name = "ArrivalArchBeam",
		Size = Vector3.new(27.5, 2.4, 2.6),
		CFrame = CFrame.new(origin + Vector3.new(0, 14.5, archZ)),
		Color = Color3.fromRGB(30, 118, 62),
		Material = Enum.Material.Grass,
		Parent = arrival,
	})
	makePart({
		Name = "ArrivalArchSnowCap",
		Size = Vector3.new(28.0, 0.75, 2.9),
		CFrame = CFrame.new(origin + Vector3.new(0, 16.05, archZ)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = arrival,
	})

	-- Twinkling bulbs along the underside of the Arrival Arch
	for i = -5, 5 do
		local bulb = makePart({
			Name = "ArchBulb_" .. tostring(i),
			Size = Vector3.new(0.85, 0.85, 0.85),
			CFrame = CFrame.new(origin + Vector3.new(i * 2.1, 13.0, archZ)),
			Color = BAUBLE_COLORS[(math.abs(i) % #BAUBLE_COLORS) + 1],
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = arrival,
		})
		bulb:SetAttribute("LobbyTwinkle", true)
		bulb:SetAttribute("TwinklePhase", i * 0.65)
	end

	-- Framed Banner Plaque on the Arrival Arch
	local banner = makePart({
		Name = "ArrivalArchBanner",
		Size = Vector3.new(17.5, 3.0, 0.8),
		CFrame = CFrame.new(origin + Vector3.new(0, 14.7, archZ + 1.45)),
		Color = Color3.fromRGB(26, 38, 64),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = arrival,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 30
	gui.Parent = banner

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = "✨ NORTH POLE DISPATCH HUB ✨"
	lbl.TextColor3 = Color3.fromRGB(255, 232, 115)
	lbl.Font = Enum.Font.FredokaOne
	lbl.TextScaled = true
	lbl.Parent = gui

	return spawnLoc
end

--============================================================================
-- Section 2: Grand Christmas Tree Centerpiece & Miniature Toy Train
--============================================================================

local function buildGrandChristmasTree(lobbyModel: Model, treeOrigin: Vector3)
	local centerTree = Instance.new("Model")
	centerTree.Name = "GrandChristmasTree"
	centerTree.Parent = lobbyModel

	-- Stepped Brick & Snow-Capped Planter Base
	makePart({
		Name = "PlanterOuterStep",
		Size = Vector3.new(19, 1.1, 19),
		CFrame = CFrame.new(treeOrigin + Vector3.new(0, 0.55, 0)),
		Color = Color3.fromRGB(132, 140, 156),
		Material = Enum.Material.Cobblestone,
		Parent = centerTree,
	})
	makePart({
		Name = "PlanterBase",
		Size = Vector3.new(15.5, 2.2, 15.5),
		CFrame = CFrame.new(treeOrigin + Vector3.new(0, 2.2, 0)),
		Color = Color3.fromRGB(178, 48, 54),
		Material = Enum.Material.Brick,
		Parent = centerTree,
	})
	makePart({
		Name = "PlanterSnowRim",
		Size = Vector3.new(16.4, 0.55, 16.4),
		CFrame = CFrame.new(treeOrigin + Vector3.new(0, 3.55, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = centerTree,
	})

	-- Tree Trunk
	makePart({
		Name = "TreeTrunk",
		Size = Vector3.new(4.6, 8.5, 4.6),
		CFrame = CFrame.new(treeOrigin + Vector3.new(0, 6.2, 0)),
		Color = Color3.fromRGB(102, 62, 36),
		Material = Enum.Material.Wood,
		Parent = centerTree,
	})

	-- 6 Rich Foliage Tiers with Snow-Dusted Accents & 8 Twinkling Baubles Each
	local grandTiers = {
		{ Y = 10.0, W = 19.5, H = 5.6, Color = Color3.fromRGB(28, 114, 58) },
		{ Y = 14.4, W = 16.2, H = 5.2, Color = Color3.fromRGB(32, 124, 64) },
		{ Y = 18.4, W = 13.0, H = 4.8, Color = Color3.fromRGB(36, 134, 70) },
		{ Y = 22.0, W = 9.8, H = 4.4, Color = Color3.fromRGB(40, 142, 75) },
		{ Y = 25.2, W = 6.8, H = 3.8, Color = Color3.fromRGB(46, 150, 82) },
		{ Y = 28.0, W = 4.0, H = 3.2, Color = SNOW_COLOR },
	}
	for idx, gt in ipairs(grandTiers) do
		makePart({
			Name = "GrandFoliage_" .. tostring(idx),
			Size = Vector3.new(gt.W, gt.H, gt.W),
			CFrame = CFrame.new(treeOrigin + Vector3.new(0, gt.Y, 0)) * CFrame.Angles(0, math.rad(idx * 24), 0),
			Color = gt.Color,
			Material = if idx == #grandTiers then Enum.Material.Snow else Enum.Material.Grass,
			Parent = centerTree,
		})

		-- Subtle gold garland rim & 8 glowing ornaments on tiers 1..5
		if idx < #grandTiers then
			local ornamentCount = 8
			for b = 1, ornamentCount do
				local angle = math.rad((b - 1) * (360 / ornamentCount) + idx * 24)
				local radius = gt.W * 0.52
				local bulb = makePart({
					Name = string.format("Ornament_%d_%d", idx, b),
					Size = Vector3.new(1.35, 1.35, 1.35),
					CFrame = CFrame.new(
						treeOrigin + Vector3.new(math.cos(angle) * radius, gt.Y - 0.95, math.sin(angle) * radius)
					),
					Color = BAUBLE_COLORS[((idx + b) % #BAUBLE_COLORS) + 1],
					Material = Enum.Material.Neon,
					Shape = Enum.PartType.Ball,
					CanCollide = false,
					Parent = centerTree,
				})
				bulb:SetAttribute("LobbyTwinkle", true)
				bulb:SetAttribute("TwinklePhase", idx * 0.8 + b * 0.55)
			end
		end
	end

	-- Multi-Layered 3D North Star Topper (rotated by LobbyAmbientController)
	local starModel = Instance.new("Model")
	starModel.Name = "NorthStarTopper"
	starModel.Parent = centerTree

	local starPos = treeOrigin + Vector3.new(0, 31.6, 0)
	local starCore = makePart({
		Name = "StarCore",
		Size = Vector3.new(3.8, 3.8, 1.2),
		CFrame = CFrame.new(starPos) * CFrame.Angles(0, 0, math.rad(45)),
		Color = Color3.fromRGB(255, 235, 95),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = starModel,
	})
	makePart({
		Name = "StarCross",
		Size = Vector3.new(1.2, 3.8, 3.8),
		CFrame = CFrame.new(starPos) * CFrame.Angles(math.rad(45), 0, 0),
		Color = Color3.fromRGB(255, 235, 95),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = starModel,
	})
	starModel.PrimaryPart = starCore

	local starLight = Instance.new("PointLight")
	starLight.Color = Color3.fromRGB(255, 230, 145)
	starLight.Brightness = 1.1
	starLight.Range = 34
	starLight.Parent = starCore

	local starSparkles = Instance.new("ParticleEmitter")
	starSparkles.Color = ColorSequence.new(Color3.fromRGB(255, 245, 165))
	starSparkles.Size = NumberSequence.new(0.45, 0)
	starSparkles.Lifetime = NumberRange.new(1.2, 2.0)
	starSparkles.Rate = 10
	starSparkles.Speed = NumberRange.new(1.5, 3.5)
	starSparkles.SpreadAngle = Vector2.new(180, 180)
	starSparkles.Parent = starCore

	-- Abundant Gift Piles nestled around the planter base
	local giftSpots = {
		{ Pos = Vector3.new(-8.6, 1.1, 6.2), Size = Vector3.new(2.8, 2.4, 2.8), Rot = 16 },
		{ Pos = Vector3.new(-6.0, 1.1, 8.4), Size = Vector3.new(2.2, 2.0, 2.2), Rot = -18 },
		{ Pos = Vector3.new(7.8, 1.1, 6.8), Size = Vector3.new(3.0, 2.6, 2.6), Rot = -24 },
		{ Pos = Vector3.new(8.2, 1.1, -6.4), Size = Vector3.new(2.6, 2.8, 2.6), Rot = 28 },
		{ Pos = Vector3.new(-7.6, 1.1, -7.2), Size = Vector3.new(2.8, 2.2, 2.4), Rot = -12 },
	}
	for idx, g in ipairs(giftSpots) do
		LobbyDecorBuilder.BuildGiftBox(
			centerTree,
			CFrame.new(treeOrigin + g.Pos) * CFrame.Angles(0, math.rad(g.Rot), 0),
			g.Size,
			idx
		)
	end

	-- 4 Wooden Benches facing outward at the diagonal corners of the tree plaza
	for _, deg in ipairs({ 45, 135, 225, 315 }) do
		local rad = math.rad(deg)
		local bPos = treeOrigin + Vector3.new(math.cos(rad) * 16.5, 0.24, math.sin(rad) * 16.5)
		local lookTarget = treeOrigin + Vector3.new(math.cos(rad) * 26, 0.24, math.sin(rad) * 26)
		LobbyDecorBuilder.BuildWoodenBench(centerTree, CFrame.lookAt(bPos, lookTarget))
	end

	-- Circular Miniature Toy Train Track & Animated Toy Train orbiting the Grand Tree
	local orbitRadius = 11.4
	local trackSegs = 24
	for i = 1, trackSegs do
		local a1 = (i / trackSegs) * math.pi * 2
		local a2 = ((i + 1) / trackSegs) * math.pi * 2
		local p1 = treeOrigin + Vector3.new(math.cos(a1) * orbitRadius, 0.42, math.sin(a1) * orbitRadius)
		local p2 = treeOrigin + Vector3.new(math.cos(a2) * orbitRadius, 0.42, math.sin(a2) * orbitRadius)
		makePart({
			Name = "TrainTrackSeg_" .. tostring(i),
			Size = Vector3.new(1.3, 0.14, (p2 - p1).Magnitude + 0.12),
			CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2),
			Color = Color3.fromRGB(72, 78, 92),
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = centerTree,
		})
	end

	local trainModel = Instance.new("Model")
	trainModel.Name = "LobbyToyTrain"
	trainModel:SetAttribute("OrbitCenter", treeOrigin + Vector3.new(0, 0.5, 0))
	trainModel:SetAttribute("OrbitRadius", orbitRadius)
	trainModel.Parent = centerTree

	local trainStartCF = CFrame.new(treeOrigin + Vector3.new(orbitRadius, 0.5, 0))
	local locoBody = makePart({
		Name = "LocomotiveBody",
		Size = Vector3.new(1.6, 1.4, 3.0),
		CFrame = trainStartCF * CFrame.new(0, 0.9, 0),
		Color = Color3.fromRGB(205, 38, 48),
		CanCollide = false,
		Parent = trainModel,
	})
	makePart({
		Name = "LocomotiveCab",
		Size = Vector3.new(1.75, 1.9, 1.3),
		CFrame = trainStartCF * CFrame.new(0, 1.35, 0.9),
		Color = Color3.fromRGB(35, 128, 68),
		CanCollide = false,
		Parent = trainModel,
	})
	local chimney = makePart({
		Name = "LocomotiveChimney",
		Size = Vector3.new(0.55, 1.1, 0.55),
		CFrame = trainStartCF * CFrame.new(0, 1.9, -0.9),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = trainModel,
	})
	local puff = Instance.new("ParticleEmitter")
	puff.Color = ColorSequence.new(Color3.fromRGB(245, 248, 255))
	puff.Size = NumberSequence.new(0.3, 0.9)
	puff.Transparency = NumberSequence.new(0.35, 1)
	puff.Lifetime = NumberRange.new(0.8, 1.4)
	puff.Rate = 6
	puff.Speed = NumberRange.new(2, 3.5)
	puff.Parent = chimney

	-- Gift Wagon behind Locomotive
	makePart({
		Name = "GiftCarBed",
		Size = Vector3.new(1.5, 0.65, 2.4),
		CFrame = trainStartCF * CFrame.new(0, 0.55, 3.2),
		Color = Color3.fromRGB(48, 118, 195),
		CanCollide = false,
		Parent = trainModel,
	})
	makePart({
		Name = "GiftCarCargo",
		Size = Vector3.new(1.2, 1.1, 1.2),
		CFrame = trainStartCF * CFrame.new(0, 1.35, 3.2),
		Color = GOLD_COLOR,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = trainModel,
	})
	trainModel.PrimaryPart = locoBody
end

--============================================================================
-- Section 3: Santa's Command Workshop (North End)
--============================================================================

local function buildSantasCommandWorkshop(lobbyModel: Model, origin: Vector3)
	local workshopModel = Instance.new("Model")
	workshopModel.Name = "SantasCommandWorkshop"
	workshopModel.Parent = lobbyModel

	local wsCenter = origin + Vector3.new(0, 0, -82)

	-- Stone Foundation Plinth
	makePart({
		Name = "WorkshopPlinth",
		Size = Vector3.new(108, 2.4, 24),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 1.2, 0)),
		Color = Color3.fromRGB(112, 120, 136),
		Material = Enum.Material.Cobblestone,
		Parent = workshopModel,
	})

	-- Main Red Brick Wall & Corner Timber Pilasters
	makePart({
		Name = "WorkshopMainWall",
		Size = Vector3.new(104, 23, 20),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 13.9, 0)),
		Color = Color3.fromRGB(158, 46, 48),
		Material = Enum.Material.Brick,
		Parent = workshopModel,
	})
	for _, px in ipairs({ -52, -26, 26, 52 }) do
		makePart({
			Name = "TimberPilaster",
			Size = Vector3.new(2.6, 23.4, 21.2),
			CFrame = CFrame.new(wsCenter + Vector3.new(px, 13.9, 0)),
			Color = Color3.fromRGB(98, 62, 38),
			Material = Enum.Material.Wood,
			Parent = workshopModel,
		})
	end

	-- Pitched Gable Snow Roof (layered sloped roof slabs + snow overhang)
	makePart({
		Name = "RoofEavesTrim",
		Size = Vector3.new(112, 1.8, 26),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 26.2, 0)),
		Color = Color3.fromRGB(94, 58, 36),
		Material = Enum.Material.WoodPlanks,
		Parent = workshopModel,
	})
	makePart({
		Name = "WorkshopSnowRoofLower",
		Size = Vector3.new(113, 2.6, 26.8),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 28.2, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = workshopModel,
	})
	makePart({
		Name = "WorkshopSnowRoofMid",
		Size = Vector3.new(102, 4.2, 18.5),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 31.6, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = workshopModel,
	})
	makePart({
		Name = "WorkshopSnowRoofRidge",
		Size = Vector3.new(96, 3.2, 10.5),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 35.2, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = workshopModel,
	})

	-- Translucent Icicles hanging along the front eaves
	for x = -50, 50, 6 do
		local icicleH = 1.6 + (math.abs(x) % 3) * 0.65
		makePart({
			Name = "RoofIcicle",
			Size = Vector3.new(0.42, icicleH, 0.42),
			CFrame = CFrame.new(wsCenter + Vector3.new(x, 25.3 - icicleH * 0.5, 13.1)),
			Color = Color3.fromRGB(185, 232, 255),
			Material = Enum.Material.Ice,
			Transparency = 0.25,
			CanCollide = false,
			Parent = workshopModel,
		})
	end

	-- Central Clock Tower rising above the Workshop
	makePart({
		Name = "ClockTowerBody",
		Size = Vector3.new(16, 16, 14),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 44.0, -1)),
		Color = Color3.fromRGB(145, 42, 46),
		Material = Enum.Material.Brick,
		Parent = workshopModel,
	})
	makePart({
		Name = "ClockTowerRoof",
		Size = Vector3.new(18, 4.0, 16),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 53.8, -1)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = workshopModel,
	})
	makePart({
		Name = "ClockTowerSpire",
		Size = Vector3.new(2.2, 8.0, 2.2),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 59.5, -1)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = workshopModel,
	})
	-- Glowing Clock Face & Hands
	local clockFace = makePart({
		Name = "ClockFace",
		Size = Vector3.new(0.8, 9.2, 9.2),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 45.0, 6.2)) * CFrame.Angles(0, math.pi * 0.5, 0),
		Color = Color3.fromRGB(255, 240, 190),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = workshopModel,
	})
	makePart({
		Name = "ClockHandHour",
		Size = Vector3.new(0.55, 3.0, 0.35),
		CFrame = CFrame.new(wsCenter + Vector3.new(-0.9, 45.8, 6.75)) * CFrame.Angles(0, 0, math.rad(35)),
		Color = Color3.fromRGB(25, 30, 42),
		CanCollide = false,
		Parent = workshopModel,
	})
	makePart({
		Name = "ClockHandMinute",
		Size = Vector3.new(0.45, 4.0, 0.35),
		CFrame = CFrame.new(wsCenter + Vector3.new(0.15, 46.5, 6.8)),
		Color = Color3.fromRGB(25, 30, 42),
		CanCollide = false,
		Parent = workshopModel,
	})
	local clockLight = Instance.new("PointLight")
	clockLight.Color = Color3.fromRGB(255, 232, 165)
	clockLight.Brightness = 0.8
	clockLight.Range = 26
	clockLight.Parent = clockFace

	-- Twin Brick Chimneys with Gentle Rising Smoke
	for _, cx in ipairs({ -36, 36 }) do
		makePart({
			Name = "WorkshopChimney",
			Size = Vector3.new(7.5, 16, 7.5),
			CFrame = CFrame.new(wsCenter + Vector3.new(cx, 37.5, -2)),
			Color = Color3.fromRGB(132, 52, 48),
			Material = Enum.Material.Brick,
			Parent = workshopModel,
		})
		local rim = makePart({
			Name = "ChimneyRim",
			Size = Vector3.new(8.6, 1.4, 8.6),
			CFrame = CFrame.new(wsCenter + Vector3.new(cx, 46.0, -2)),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = workshopModel,
		})
		local smoke = Instance.new("ParticleEmitter")
		smoke.Color = ColorSequence.new(Color3.fromRGB(235, 242, 255))
		smoke.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.8),
			NumberSequenceKeypoint.new(0.6, 4.5),
			NumberSequenceKeypoint.new(1, 7.0),
		})
		smoke.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		})
		smoke.Lifetime = NumberRange.new(4.5, 6.5)
		smoke.Rate = 5
		smoke.Speed = NumberRange.new(3.5, 5.5)
		smoke.SpreadAngle = Vector2.new(14, 14)
		smoke.Parent = rim
	end

	-- Framed Multi-Pane Glowing Windows with Green Shutters & Snow Sills
	for _, wx in ipairs({ -39, -19, 19, 39 }) do
		local winCenter = wsCenter + Vector3.new(wx, 14.2, 10.15)
		-- Outer wood frame
		makePart({
			Name = "WindowFrame",
			Size = Vector3.new(9.6, 11.4, 0.7),
			CFrame = CFrame.new(winCenter),
			Color = Color3.fromRGB(92, 58, 36),
			Material = Enum.Material.Wood,
			Parent = workshopModel,
		})
		-- Warm glowing glass
		makePart({
			Name = "GlowingWindow",
			Size = Vector3.new(8.2, 10.0, 0.8),
			CFrame = CFrame.new(winCenter + Vector3.new(0, 0, 0.15)),
			Color = Color3.fromRGB(255, 224, 138),
			Material = Enum.Material.Neon,
			Parent = workshopModel,
		})
		-- Mullion crossbars
		makePart({
			Name = "WindowMullionV",
			Size = Vector3.new(0.45, 10.2, 0.35),
			CFrame = CFrame.new(winCenter + Vector3.new(0, 0, 0.62)),
			Color = Color3.fromRGB(82, 50, 32),
			CanCollide = false,
			Parent = workshopModel,
		})
		makePart({
			Name = "WindowMullionH",
			Size = Vector3.new(8.4, 0.45, 0.35),
			CFrame = CFrame.new(winCenter + Vector3.new(0, 0, 0.62)),
			Color = Color3.fromRGB(82, 50, 32),
			CanCollide = false,
			Parent = workshopModel,
		})
		-- Festive green shutters on left & right
		for _, side in ipairs({ -1, 1 }) do
			makePart({
				Name = "WindowShutter",
				Size = Vector3.new(2.2, 10.6, 0.55),
				CFrame = CFrame.new(winCenter + Vector3.new(side * 5.9, 0, 0.25)),
				Color = Color3.fromRGB(34, 116, 64),
				Material = Enum.Material.WoodPlanks,
				Parent = workshopModel,
			})
		end
		-- Snow-dusted sill
		makePart({
			Name = "WindowSill",
			Size = Vector3.new(11.0, 0.9, 1.8),
			CFrame = CFrame.new(winCenter + Vector3.new(0, -5.8, 0.75)),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = workshopModel,
		})
	end

	-- Grand Arched Double Doors & Stone Steps at Workshop Center
	makePart({
		Name = "WorkshopDoorSteps",
		Size = Vector3.new(16, 1.4, 4.5),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 0.7, 13.0)),
		Color = Color3.fromRGB(132, 140, 155),
		Material = Enum.Material.Cobblestone,
		Parent = workshopModel,
	})
	makePart({
		Name = "WorkshopDoorFrame",
		Size = Vector3.new(13.2, 15.2, 1.6),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 9.8, 10.3)),
		Color = Color3.fromRGB(86, 52, 32),
		Material = Enum.Material.Wood,
		Parent = workshopModel,
	})
	makePart({
		Name = "WorkshopDoubleDoor",
		Size = Vector3.new(11.2, 13.8, 1.2),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 9.2, 10.7)),
		Color = Color3.fromRGB(118, 68, 40),
		Material = Enum.Material.WoodPlanks,
		Parent = workshopModel,
	})
	-- Festive Evergreen Wreath on the Doors
	makePart({
		Name = "DoorWreath",
		Size = Vector3.new(0.7, 4.2, 4.2),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 11.8, 11.5)) * CFrame.Angles(0, math.pi * 0.5, 0),
		Color = Color3.fromRGB(32, 126, 64),
		Material = Enum.Material.Grass,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = workshopModel,
	})
	makePart({
		Name = "DoorWreathBow",
		Size = Vector3.new(1.5, 1.0, 0.5),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 9.8, 11.85)),
		Color = Color3.fromRGB(215, 38, 48),
		CanCollide = false,
		Parent = workshopModel,
	})

	-- Framed Welcome Signboard mounted cleanly above the Workshop eaves
	makePart({
		Name = "WelcomeSignFrame",
		Size = Vector3.new(56, 12.6, 1.8),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 33.2, 10.6)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = workshopModel,
	})
	local signBoard = makePart({
		Name = "WelcomeSign",
		Size = Vector3.new(54, 10.8, 2.1),
		CFrame = CFrame.new(wsCenter + Vector3.new(0, 33.2, 10.7)),
		Color = Color3.fromRGB(25, 38, 62),
		Material = Enum.Material.WoodPlanks,
		Parent = workshopModel,
	})

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Face = Enum.NormalId.Back
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 25
	surfaceGui.Parent = signBoard

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.fromScale(1, 0.6)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "🎅 SANTA MADNESS 🎄"
	titleLabel.TextColor3 = Color3.fromRGB(255, 235, 110)
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.Parent = surfaceGui

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.fromScale(1, 0.35)
	subLabel.Position = UDim2.fromScale(0, 0.6)
	subLabel.BackgroundTransparency = 1
	subLabel.Text = "Visit the Candy Cane Shop • Practice in the Training Yard • Board a Sleigh Portal!"
	subLabel.TextColor3 = Color3.fromRGB(220, 245, 255)
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextScaled = true
	subLabel.Parent = surfaceGui
end

--============================================================================
-- Section 4: West Wing — Candy Cane Shop Cabin & Upgraded Barnaby
--============================================================================

local function buildCandyCaneShop(lobbyModel: Model, origin: Vector3)
	local shopModel = Instance.new("Model")
	shopModel.Name = "NorthPoleCandyCaneShop"
	shopModel.Parent = lobbyModel

	local shopCenter = origin + Vector3.new(-74, 0, 14)
	local shopCF = CFrame.lookAt(shopCenter, origin + Vector3.new(0, 0, 14))

	-- Raised Wood Deck + Front Entry Step
	makePart({
		Name = "ShopDeck",
		Size = Vector3.new(36, 1.2, 26),
		CFrame = shopCF * CFrame.new(0, 0.6, 0),
		Color = Color3.fromRGB(145, 95, 58),
		Material = Enum.Material.WoodPlanks,
		Parent = shopModel,
	})
	makePart({
		Name = "ShopFrontStep",
		Size = Vector3.new(18, 0.6, 2.4),
		CFrame = shopCF * CFrame.new(0, 0.3, -14.2),
		Color = Color3.fromRGB(130, 84, 50),
		Material = Enum.Material.WoodPlanks,
		Parent = shopModel,
	})

	-- Back Wall & Half-Height Timber Side Walls
	makePart({
		Name = "ShopBackWall",
		Size = Vector3.new(34, 14.4, 2),
		CFrame = shopCF * CFrame.new(0, 8.4, 11.2),
		Color = Color3.fromRGB(172, 48, 52),
		Material = Enum.Material.WoodPlanks,
		Parent = shopModel,
	})
	for _, xSide in ipairs({ -16.2, 16.2 }) do
		makePart({
			Name = "ShopSideHalfWall",
			Size = Vector3.new(1.6, 5.2, 22),
			CFrame = shopCF * CFrame.new(xSide, 3.8, 0.2),
			Color = Color3.fromRGB(165, 48, 52),
			Material = Enum.Material.WoodPlanks,
			Parent = shopModel,
		})
	end

	-- 4 Sturdy Timber Corner Columns supporting the roof (no floating roof!)
	local postOffsets = {
		Vector3.new(-16.2, 8.4, -11.2),
		Vector3.new(16.2, 8.4, -11.2),
		Vector3.new(-16.2, 8.4, 11.2),
		Vector3.new(16.2, 8.4, 11.2),
	}
	for idx, po in ipairs(postOffsets) do
		makePart({
			Name = "ShopCornerPost_" .. tostring(idx),
			Size = Vector3.new(2.0, 14.4, 2.0),
			CFrame = shopCF * CFrame.new(po),
			Color = Color3.fromRGB(102, 64, 38),
			Material = Enum.Material.Wood,
			Parent = shopModel,
		})
	end

	-- Pitched Snow-Capped Cabin Roof
	makePart({
		Name = "ShopRoofBase",
		Size = Vector3.new(38.5, 2.0, 28.5),
		CFrame = shopCF * CFrame.new(0, 16.6, 0),
		Color = Color3.fromRGB(98, 60, 36),
		Material = Enum.Material.WoodPlanks,
		Parent = shopModel,
	})
	makePart({
		Name = "ShopRoofSnow",
		Size = Vector3.new(39.4, 2.4, 29.4),
		CFrame = shopCF * CFrame.new(0, 18.6, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = shopModel,
	})
	makePart({
		Name = "ShopRoofPeak",
		Size = Vector3.new(34.0, 2.8, 18.0),
		CFrame = shopCF * CFrame.new(0, 21.0, 1.5),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = shopModel,
	})

	-- Festive Red & White Striped Storefront Awning + Hanging Warm Fairy Lights
	local stripeCount = 9
	local stripeW = 32 / stripeCount
	for i = 1, stripeCount do
		local xOff = -16 + (i - 0.5) * stripeW
		local isRed = (i % 2 == 1)
		makePart({
			Name = "ShopAwningStripe_" .. tostring(i),
			Size = Vector3.new(stripeW, 0.55, 5.4),
			CFrame = shopCF * CFrame.new(xOff, 14.2, -13.6) * CFrame.Angles(math.rad(-22), 0, 0),
			Color = if isRed then Color3.fromRGB(208, 38, 48) else Color3.fromRGB(248, 250, 255),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = shopModel,
		})
		if i % 2 == 1 then
			local bulb = makePart({
				Name = "ShopFairyBulb_" .. tostring(i),
				Size = Vector3.new(0.7, 0.7, 0.7),
				CFrame = shopCF * CFrame.new(xOff, 12.8, -15.8),
				Color = Color3.fromRGB(255, 228, 148),
				Material = Enum.Material.Neon,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = shopModel,
			})
			if i == 5 then
				local l = Instance.new("PointLight")
				l.Color = Color3.fromRGB(255, 222, 150)
				l.Brightness = 0.95
				l.Range = 26
				l.Shadows = false
				l.Parent = bulb
			end
		end
	end

	-- Counter with Trim & Display Props (Candy Jars, Cocoa Urn, Back Shelves)
	makePart({
		Name = "ShopCounter",
		Size = Vector3.new(26, 4.0, 3.6),
		CFrame = shopCF * CFrame.new(0, 3.2, -3.5),
		Color = Color3.fromRGB(118, 74, 44),
		Material = Enum.Material.Wood,
		Parent = shopModel,
	})
	makePart({
		Name = "ShopCounterTop",
		Size = Vector3.new(26.8, 0.45, 4.2),
		CFrame = shopCF * CFrame.new(0, 5.4, -3.5),
		Color = Color3.fromRGB(235, 225, 205),
		Material = Enum.Material.Marble,
		Parent = shopModel,
	})

	-- Back wall display shelves with colorful gift boxes
	for _, shelfY in ipairs({ 6.0, 10.0 }) do
		makePart({
			Name = "DisplayShelf",
			Size = Vector3.new(26, 0.5, 2.4),
			CFrame = shopCF * CFrame.new(0, shelfY, 9.2),
			Color = Color3.fromRGB(110, 68, 40),
			Material = Enum.Material.Wood,
			Parent = shopModel,
		})
	end
	LobbyDecorBuilder.BuildGiftBox(shopModel, shopCF * CFrame.new(-8.5, 6.25, 9.2), Vector3.new(2.0, 1.8, 1.8), 1)
	LobbyDecorBuilder.BuildGiftBox(shopModel, shopCF * CFrame.new(-4.5, 6.25, 9.2), Vector3.new(1.8, 2.2, 1.8), 2)
	LobbyDecorBuilder.BuildGiftBox(shopModel, shopCF * CFrame.new(5.5, 6.25, 9.2), Vector3.new(2.2, 1.9, 1.8), 3)
	LobbyDecorBuilder.BuildGiftBox(shopModel, shopCF * CFrame.new(9.2, 6.25, 9.2), Vector3.new(1.8, 1.6, 1.8), 4)
	LobbyDecorBuilder.BuildGiftBox(shopModel, shopCF * CFrame.new(-7.0, 10.25, 9.2), Vector3.new(1.9, 1.7, 1.7), 3)
	LobbyDecorBuilder.BuildGiftBox(shopModel, shopCF * CFrame.new(7.5, 10.25, 9.2), Vector3.new(2.0, 1.8, 1.7), 1)

	-- Counter props: Candy Jar & Golden Cocoa Urn
	makePart({
		Name = "CandyJar",
		Size = Vector3.new(1.4, 1.8, 1.4),
		CFrame = shopCF * CFrame.new(-9.5, 6.5, -3.5),
		Color = Color3.fromRGB(255, 95, 115),
		Material = Enum.Material.Glass,
		Transparency = 0.25,
		CanCollide = false,
		Parent = shopModel,
	})
	makePart({
		Name = "CocoaUrn",
		Size = Vector3.new(1.6, 2.1, 1.6),
		CFrame = shopCF * CFrame.new(9.5, 6.65, -3.5),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = shopModel,
	})

	-- Framed Shop Signboard (preserving Face = Front so it faces the Plaza!)
	local shopSign = makePart({
		Name = "ShopSignBoard",
		Size = Vector3.new(30, 5.5, 1.4),
		CFrame = shopCF * CFrame.new(0, 21.8, -12.8),
		Color = Color3.fromRGB(28, 38, 64),
		Material = Enum.Material.WoodPlanks,
		Parent = shopModel,
	})
	local shopSignGui = Instance.new("SurfaceGui")
	shopSignGui.Face = Enum.NormalId.Front
	shopSignGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	shopSignGui.PixelsPerStud = 30
	shopSignGui.Parent = shopSign

	local shopTitleLbl = Instance.new("TextLabel")
	shopTitleLbl.Size = UDim2.fromScale(1, 0.6)
	shopTitleLbl.BackgroundTransparency = 1
	shopTitleLbl.Text = "🍬 CANDY CANE SHOP & OUTFITTER 🧥"
	shopTitleLbl.TextColor3 = Color3.fromRGB(255, 225, 85)
	shopTitleLbl.Font = Enum.Font.FredokaOne
	shopTitleLbl.TextScaled = true
	shopTitleLbl.Parent = shopSignGui

	local shopSubLbl = Instance.new("TextLabel")
	shopSubLbl.Size = UDim2.fromScale(1, 0.35)
	shopSubLbl.Position = UDim2.fromScale(0, 0.62)
	shopSubLbl.BackgroundTransparency = 1
	shopSubLbl.Text = "3D Skins • Match Perks • Hub Fun Toys (Press E or B)"
	shopSubLbl.TextColor3 = Color3.fromRGB(155, 240, 255)
	shopSubLbl.Font = Enum.Font.GothamBold
	shopSubLbl.TextScaled = true
	shopSubLbl.Parent = shopSignGui

	-- Upgraded Quartermaster Barnaby Elf NPC (preserving HumanoidRootPart, ShopOpenPrompt, Head, ShopKeeperBillboard)
	local keeperCF = (shopCF * CFrame.new(0, 4.0, 1.5)) * CFrame.Angles(0, math.pi, 0)
	local keeperRig = Instance.new("Model")
	keeperRig.Name = "QuartermasterBarnaby"
	keeperRig.Parent = shopModel

	local keeperRoot = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2.2, 2.4, 1.2),
		CFrame = keeperCF,
		Color = Color3.fromRGB(36, 148, 78),
		Parent = keeperRig,
	})
	-- Festive red apron & gold belt buckle
	makePart({
		Name = "ElfApron",
		Size = Vector3.new(1.8, 1.9, 0.18),
		CFrame = keeperCF * CFrame.new(0, -0.15, 0.66),
		Color = Color3.fromRGB(205, 42, 52),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = keeperRig,
	})
	makePart({
		Name = "ElfBeltBuckle",
		Size = Vector3.new(0.65, 0.45, 0.22),
		CFrame = keeperCF * CFrame.new(0, -0.35, 0.72),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = keeperRig,
	})
	-- Arms
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = if side < 0 then "LeftArm" else "RightArm",
			Size = Vector3.new(0.75, 2.0, 0.75),
			CFrame = keeperCF * CFrame.new(side * 1.48, -0.1, 0.25) * CFrame.Angles(math.rad(-22), 0, math.rad(side * 8)),
			Color = Color3.fromRGB(36, 148, 78),
			CanCollide = false,
			Parent = keeperRig,
		})
	end

	local keeperHead = makePart({
		Name = "Head",
		Size = Vector3.new(1.75, 1.75, 1.75),
		CFrame = keeperCF * CFrame.new(0, 2.1, 0),
		Color = Color3.fromRGB(255, 215, 180),
		Shape = Enum.PartType.Ball,
		Parent = keeperRig,
	})
	-- Friendly eyes & pointed elf ears
	for _, side in ipairs({ -1, 1 }) do
		makePart({
			Name = "ElfEye",
			Size = Vector3.new(0.24, 0.24, 0.24),
			CFrame = keeperCF * CFrame.new(side * 0.36, 2.25, 0.8),
			Color = Color3.fromRGB(28, 32, 42),
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = keeperRig,
		})
		makePart({
			Name = "ElfEar",
			Size = Vector3.new(0.65, 0.32, 0.28),
			CFrame = keeperCF * CFrame.new(side * 1.0, 2.15, 0) * CFrame.Angles(0, 0, math.rad(side * 22)),
			Color = Color3.fromRGB(255, 210, 175),
			CanCollide = false,
			Parent = keeperRig,
		})
	end
	-- Pointed Elf Hat with white trim & pom-pom
	makePart({
		Name = "ElfHatBrim",
		Size = Vector3.new(2.1, 0.4, 2.1),
		CFrame = keeperCF * CFrame.new(0, 2.95, 0),
		Color = Color3.fromRGB(248, 250, 255),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = keeperRig,
	})
	makePart({
		Name = "ElfHat",
		Size = Vector3.new(1.5, 1.5, 1.5),
		CFrame = keeperCF * CFrame.new(0, 3.7, -0.15) * CFrame.Angles(math.rad(-16), 0, 0),
		Color = Color3.fromRGB(215, 45, 55),
		CanCollide = false,
		Parent = keeperRig,
	})
	makePart({
		Name = "ElfHatPom",
		Size = Vector3.new(0.55, 0.55, 0.55),
		CFrame = keeperCF * CFrame.new(0, 4.5, -0.45),
		Color = Color3.fromRGB(255, 255, 255),
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = keeperRig,
	})
	keeperRig.PrimaryPart = keeperRoot

	local shopPrompt = Instance.new("ProximityPrompt")
	shopPrompt.Name = "ShopOpenPrompt"
	shopPrompt.ObjectText = "Quartermaster Barnaby"
	shopPrompt.ActionText = "Open Candy Cane Shop"
	shopPrompt.KeyboardKeyCode = Enum.KeyCode.E
	shopPrompt.HoldDuration = 0
	shopPrompt.MaxActivationDistance = 18
	shopPrompt.RequiresLineOfSight = false
	shopPrompt.Parent = keeperRoot

	local keeperBillboard = Instance.new("BillboardGui")
	keeperBillboard.Name = "ShopKeeperBillboard"
	keeperBillboard.Adornee = keeperHead
	keeperBillboard.Size = UDim2.fromOffset(220, 50)
	keeperBillboard.StudsOffset = Vector3.new(0, 3.6, 0)
	keeperBillboard.MaxDistance = 45
	keeperBillboard.AlwaysOnTop = false
	keeperBillboard.Parent = keeperRig

	local keeperTag = Instance.new("TextLabel")
	keeperTag.Size = UDim2.fromScale(1, 1)
	keeperTag.BackgroundColor3 = Color3.fromRGB(24, 34, 56)
	keeperTag.BackgroundTransparency = 0.1
	keeperTag.TextColor3 = Color3.fromRGB(255, 225, 90)
	keeperTag.Font = Enum.Font.FredokaOne
	keeperTag.Text = "🛒 CANDY CANE SHOP\n[Press E to Browse]"
	keeperTag.TextScaled = true
	keeperTag.Parent = keeperBillboard
end

--============================================================================
-- Section 4B: West Wing Annex — GTA-Style 3D Wardrobe & Fitting Mirror Booth
--============================================================================

local function buildWardrobeBooth(lobbyModel: Model, origin: Vector3)
	local boothModel = Instance.new("Model")
	boothModel.Name = "NorthPoleWardrobeBooth"
	boothModel.Parent = lobbyModel

	local shopCenter = origin + Vector3.new(-74, 0, 14)
	local shopCF = CFrame.lookAt(shopCenter, origin + Vector3.new(0, 0, 14))
	local boothCF = shopCF * CFrame.new(26, 0, -1) * CFrame.Angles(0, math.rad(14), 0)

	-- Wood Stage Base
	makePart({
		Name = "WardrobeBaseDeck",
		Size = Vector3.new(14, 0.8, 12),
		CFrame = boothCF * CFrame.new(0, 0.4, 0),
		Color = Color3.fromRGB(132, 82, 48),
		Material = Enum.Material.WoodPlanks,
		Parent = boothModel,
	})

	-- Circular Gold-Trimmed Red Velvet Fitting Pedestal
	makePart({
		Name = "WardrobePedestalTrim",
		Size = Vector3.new(0.45, 9.2, 9.2),
		CFrame = boothCF * CFrame.new(0, 0.95, -0.6) * CFrame.Angles(0, 0, math.rad(90)),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		Parent = boothModel,
	})
	makePart({
		Name = "WardrobePedestalCarpet",
		Size = Vector3.new(0.5, 8.4, 8.4),
		CFrame = boothCF * CFrame.new(0, 1.0, -0.6) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(184, 30, 46),
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Cylinder,
		Parent = boothModel,
	})

	-- Reference point for players standing on the fitting pedestal (facing -Z toward plaza)
	local standPoint = makePart({
		Name = "WardrobeStandPoint",
		Size = Vector3.new(2, 0.2, 2),
		CFrame = boothCF * CFrame.new(0, 1.35, -0.6),
		Color = GOLD_COLOR,
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = boothModel,
	})

	-- Gilded Full-Length Dressing Mirror Backdrop
	local mirrorFrame = makePart({
		Name = "WardrobeMirrorFrame",
		Size = Vector3.new(8.2, 10.6, 0.85),
		CFrame = boothCF * CFrame.new(0, 6.2, 4.4),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = boothModel,
	})
	makePart({
		Name = "WardrobeMirrorGlass",
		Size = Vector3.new(7.0, 9.4, 0.25),
		CFrame = boothCF * CFrame.new(0, 6.2, 3.92),
		Color = Color3.fromRGB(178, 224, 248),
		Material = Enum.Material.Glass,
		Transparency = 0.18,
		CanCollide = false,
		Parent = boothModel,
	})

	-- Candy-Striped Framing Pillars & Canopy Beam
	buildCandyStripedPillar(boothModel, (boothCF * CFrame.new(-5.8, 0.8, 4.0)).Position, 11.2, 1.15, "WardrobePillarL")
	buildCandyStripedPillar(boothModel, (boothCF * CFrame.new(5.8, 0.8, 4.0)).Position, 11.2, 1.15, "WardrobePillarR")

	makePart({
		Name = "WardrobeCanopy",
		Size = Vector3.new(14.6, 1.2, 6.6),
		CFrame = boothCF * CFrame.new(0, 12.6, 1.8),
		Color = Color3.fromRGB(185, 36, 48),
		Material = Enum.Material.WoodPlanks,
		Parent = boothModel,
	})
	makePart({
		Name = "WardrobeCanopySnow",
		Size = Vector3.new(15.2, 0.9, 7.2),
		CFrame = boothCF * CFrame.new(0, 13.55, 1.8),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = boothModel,
	})

	-- Studio Overhead Spotlight Bar
	local spotBar = makePart({
		Name = "WardrobeStudioLight",
		Size = Vector3.new(5.6, 0.45, 0.7),
		CFrame = boothCF * CFrame.new(0, 11.85, -0.6),
		Color = Color3.fromRGB(255, 244, 210),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = boothModel,
	})
	local studioLight = Instance.new("PointLight")
	studioLight.Color = Color3.fromRGB(255, 242, 215)
	studioLight.Brightness = 1.65
	studioLight.Range = 22
	studioLight.Shadows = false
	studioLight.Parent = spotBar

	-- Festive Coat Rack Prop on the left side of the deck
	makePart({
		Name = "CoatRackPole",
		Size = Vector3.new(0.45, 6.4, 0.45),
		CFrame = boothCF * CFrame.new(-5.4, 4.0, -1.6),
		Color = Color3.fromRGB(108, 66, 38),
		Material = Enum.Material.Wood,
		Parent = boothModel,
	})
	makePart({
		Name = "CoatRackBar",
		Size = Vector3.new(0.35, 0.35, 3.2),
		CFrame = boothCF * CFrame.new(-5.4, 6.4, -1.6),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = boothModel,
	})
	local coatColors = {
		Color3.fromRGB(205, 36, 48),
		Color3.fromRGB(40, 148, 86),
		Color3.fromRGB(80, 195, 255),
	}
	for idx, cColor in ipairs(coatColors) do
		makePart({
			Name = "HangingCoat_" .. tostring(idx),
			Size = Vector3.new(0.75, 2.6, 0.65),
			CFrame = boothCF * CFrame.new(-5.4, 4.85, -2.6 + (idx - 1) * 1.0),
			Color = cColor,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = boothModel,
		})
	end

	-- Signboard facing the Plaza
	local signBoard = makePart({
		Name = "WardrobeSignBoard",
		Size = Vector3.new(13.2, 2.8, 0.7),
		CFrame = boothCF * CFrame.new(0, 14.8, -1.3),
		Color = Color3.fromRGB(22, 32, 54),
		Material = Enum.Material.WoodPlanks,
		Parent = boothModel,
	})
	local signGui = Instance.new("SurfaceGui")
	signGui.Face = Enum.NormalId.Front
	signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	signGui.PixelsPerStud = 30
	signGui.Parent = signBoard

	local signTitle = Instance.new("TextLabel")
	signTitle.Size = UDim2.fromScale(1, 0.62)
	signTitle.BackgroundTransparency = 1
	signTitle.Text = "🧥 3D SKIN WARDROBE"
	signTitle.TextColor3 = Color3.fromRGB(255, 224, 88)
	signTitle.Font = Enum.Font.FredokaOne
	signTitle.TextScaled = true
	signTitle.Parent = signGui

	local signSub = Instance.new("TextLabel")
	signSub.Size = UDim2.fromScale(1, 0.36)
	signSub.Position = UDim2.fromScale(0, 0.62)
	signSub.BackgroundTransparency = 1
	signSub.Text = "Try On & Rotate Every Skin Live! [E or C]"
	signSub.TextColor3 = Color3.fromRGB(155, 240, 255)
	signSub.Font = Enum.Font.GothamBold
	signSub.TextScaled = true
	signSub.Parent = signGui

	-- Interactive ProximityPrompt
	local wardrobePrompt = Instance.new("ProximityPrompt")
	wardrobePrompt.Name = "WardrobeOpenPrompt"
	wardrobePrompt.ObjectText = "North Pole Wardrobe"
	wardrobePrompt.ActionText = "Try On Skins"
	wardrobePrompt.KeyboardKeyCode = Enum.KeyCode.E
	wardrobePrompt.HoldDuration = 0
	wardrobePrompt.MaxActivationDistance = 14
	wardrobePrompt.RequiresLineOfSight = false
	wardrobePrompt.Parent = standPoint

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "WardrobeBillboard"
	billboard.Adornee = mirrorFrame
	billboard.Size = UDim2.fromOffset(220, 48)
	billboard.StudsOffset = Vector3.new(0, 6.2, 0)
	billboard.MaxDistance = 48
	billboard.AlwaysOnTop = false
	billboard.Parent = boothModel

	local tag = Instance.new("TextLabel")
	tag.Size = UDim2.fromScale(1, 1)
	tag.BackgroundColor3 = Color3.fromRGB(20, 30, 50)
	tag.BackgroundTransparency = 0.1
	tag.TextColor3 = Color3.fromRGB(130, 236, 255)
	tag.Font = Enum.Font.FredokaOne
	tag.Text = "🧥 3D WARDROBE\n[Press E or C to Try On]"
	tag.TextScaled = true
	tag.Parent = billboard
end

--============================================================================
-- Section 5: East Wing — Split-Rail Practice & Training Yard
--============================================================================

local function buildPracticeTrainingYard(lobbyModel: Model, origin: Vector3): { Types.PracticeDummySlot }
	local practiceModel = Instance.new("Model")
	practiceModel.Name = "PracticeTrainingYard"
	practiceModel.Parent = lobbyModel

	local yardCenter = origin + Vector3.new(74, 0, 14)
	local yardCF = CFrame.lookAt(yardCenter, origin + Vector3.new(0, 0, 14))

	makePart({
		Name = "PracticeFloor",
		Size = Vector3.new(38, 0.6, 30),
		CFrame = yardCF * CFrame.new(0, 0.3, 0),
		Color = Color3.fromRGB(152, 164, 182),
		Material = Enum.Material.Cobblestone,
		Parent = practiceModel,
	})

	-- True Split-Rail Timber Corral Fences with Snow-Capped Posts
	local function addYardFenceSegment(localA: Vector3, localB: Vector3, prefix: string)
		local len = (localB - localA).Magnitude
		local mid = (localA + localB) * 0.5
		local segCF = CFrame.lookAt(yardCF:PointToWorldSpace(mid), yardCF:PointToWorldSpace(localB))
		for _, railY in ipairs({ 1.7, 3.1 }) do
			makePart({
				Name = prefix .. "_Rail",
				Size = Vector3.new(0.55, 0.5, len),
				CFrame = segCF * CFrame.new(0, railY, 0),
				Color = Color3.fromRGB(130, 85, 50),
				Material = Enum.Material.WoodPlanks,
				Parent = practiceModel,
			})
		end
		local posts = math.max(2, math.floor(len / 9.5) + 1)
		for i = 0, posts - 1 do
			local p = yardCF:PointToWorldSpace(localA:Lerp(localB, i / (posts - 1)))
			makePart({
				Name = string.format("%s_Post_%d", prefix, i),
				Size = Vector3.new(1.0, 4.0, 1.0),
				CFrame = CFrame.new(p + Vector3.new(0, 2.0, 0)),
				Color = Color3.fromRGB(108, 68, 40),
				Material = Enum.Material.Wood,
				Parent = practiceModel,
			})
			makePart({
				Name = string.format("%s_SnowCap_%d", prefix, i),
				Size = Vector3.new(1.2, 0.35, 1.2),
				CFrame = CFrame.new(p + Vector3.new(0, 4.18, 0)),
				Color = SNOW_COLOR,
				Material = Enum.Material.Snow,
				CanCollide = false,
				Parent = practiceModel,
			})
		end
	end

	addYardFenceSegment(Vector3.new(-18.4, 0.6, 14.4), Vector3.new(18.4, 0.6, 14.4), "BackFence")
	addYardFenceSegment(Vector3.new(-18.4, 0.6, -14.4), Vector3.new(-18.4, 0.6, 14.4), "LeftFence")
	addYardFenceSegment(Vector3.new(18.4, 0.6, -14.4), Vector3.new(18.4, 0.6, 14.4), "RightFence")

	-- Wooden Training Yard Front Entry Archway
	for _, xSide in ipairs({ -10.5, 10.5 }) do
		makePart({
			Name = "YardArchPost",
			Size = Vector3.new(1.5, 11.2, 1.5),
			CFrame = yardCF * CFrame.new(xSide, 6.2, -14.4),
			Color = Color3.fromRGB(108, 68, 40),
			Material = Enum.Material.Wood,
			Parent = practiceModel,
		})
	end
	makePart({
		Name = "YardArchBeam",
		Size = Vector3.new(23.5, 1.6, 1.8),
		CFrame = yardCF * CFrame.new(0, 12.2, -14.4),
		Color = Color3.fromRGB(34, 124, 66),
		Material = Enum.Material.Grass,
		Parent = practiceModel,
	})
	makePart({
		Name = "YardArchSnowCap",
		Size = Vector3.new(24.0, 0.55, 2.0),
		CFrame = yardCF * CFrame.new(0, 13.25, -14.4),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = practiceModel,
	})

	-- Decorative Bullseye Target Boards & Prop Crate along back fence
	for _, tx in ipairs({ -14.0, 14.0 }) do
		local tCF = yardCF * CFrame.new(tx, 3.8, 12.6)
		makePart({
			Name = "TargetOuter",
			Size = Vector3.new(0.45, 3.6, 3.6),
			CFrame = tCF * CFrame.Angles(0, math.pi * 0.5, 0),
			Color = Color3.fromRGB(215, 42, 52),
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = practiceModel,
		})
		makePart({
			Name = "TargetMid",
			Size = Vector3.new(0.55, 2.3, 2.3),
			CFrame = tCF * CFrame.Angles(0, math.pi * 0.5, 0),
			Color = Color3.fromRGB(248, 250, 255),
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = practiceModel,
		})
		makePart({
			Name = "TargetBullseye",
			Size = Vector3.new(0.65, 1.0, 1.0),
			CFrame = tCF * CFrame.Angles(0, math.pi * 0.5, 0),
			Color = Color3.fromRGB(215, 42, 52),
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = practiceModel,
		})
	end

	-- Signposts supporting PracticeYardSign cleanly above BackFence
	for _, postX in ipairs({ -12, 12 }) do
		makePart({
			Name = "PracticeSignPost",
			Size = Vector3.new(1.1, 6.2, 1.1),
			CFrame = yardCF * CFrame.new(postX, 7.2, 14.4),
			Color = Color3.fromRGB(115, 74, 44),
			Material = Enum.Material.Wood,
			Parent = practiceModel,
		})
	end

	local yardSign = makePart({
		Name = "PracticeYardSign",
		Size = Vector3.new(32, 6, 1.4),
		CFrame = yardCF * CFrame.new(0, 13.0, 14.4),
		Color = Color3.fromRGB(25, 38, 60),
		Material = Enum.Material.WoodPlanks,
		Parent = practiceModel,
	})
	local yardGui = Instance.new("SurfaceGui")
	yardGui.Face = Enum.NormalId.Front
	yardGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	yardGui.PixelsPerStud = 30
	yardGui.Parent = yardSign

	local yardTitle = Instance.new("TextLabel")
	yardTitle.Size = UDim2.fromScale(1, 0.58)
	yardTitle.BackgroundTransparency = 1
	yardTitle.Text = "🎯 ELF TRAINING & PRACTICE YARD"
	yardTitle.TextColor3 = Color3.fromRGB(120, 255, 165)
	yardTitle.Font = Enum.Font.FredokaOne
	yardTitle.TextScaled = true
	yardTitle.Parent = yardGui

	local yardSub = Instance.new("TextLabel")
	yardSub.Size = UDim2.fromScale(1, 0.36)
	yardSub.Position = UDim2.fromScale(0, 0.6)
	yardSub.BackgroundTransparency = 1
	yardSub.Text = "Press [E] on the Nice & Naughty Dummies below to test Gifts & Punishments!"
	yardSub.TextColor3 = Color3.fromRGB(220, 240, 255)
	yardSub.Font = Enum.Font.GothamBold
	yardSub.TextScaled = true
	yardSub.Parent = yardGui

	-- Framed Nice & Naughty Dummy Pedestals (preserving exact spawn CFrames)
	local nicePedestalCF = yardCF * CFrame.new(-9, 0.8, 3)
	local naughtyPedestalCF = yardCF * CFrame.new(9, 0.8, 3)

	makePart({
		Name = "NicePedestalFrame",
		Size = Vector3.new(8.2, 0.65, 8.2),
		CFrame = nicePedestalCF * CFrame.new(0, -0.06, 0),
		Color = GOLD_COLOR,
		Material = Enum.Material.Metal,
		Parent = practiceModel,
	})
	makePart({
		Name = "NiceDummyPedestal",
		Size = Vector3.new(7, 0.8, 7),
		CFrame = nicePedestalCF,
		Color = Color3.fromRGB(45, 175, 95),
		Material = Enum.Material.Neon,
		Parent = practiceModel,
	})

	makePart({
		Name = "NaughtyPedestalFrame",
		Size = Vector3.new(8.2, 0.65, 8.2),
		CFrame = naughtyPedestalCF * CFrame.new(0, -0.06, 0),
		Color = Color3.fromRGB(68, 74, 88),
		Material = Enum.Material.Metal,
		Parent = practiceModel,
	})
	makePart({
		Name = "NaughtyDummyPedestal",
		Size = Vector3.new(7, 0.8, 7),
		CFrame = naughtyPedestalCF,
		Color = Color3.fromRGB(215, 55, 65),
		Material = Enum.Material.Neon,
		Parent = practiceModel,
	})

	local practiceSlots: { Types.PracticeDummySlot } = {
		{
			SlotId = "Practice_Nice_1",
			Name = "Training Timmy (Nice Dummy)",
			Type = "Kid",
			Reputation = "Good",
			ReputationScore = 95,
			Personality = "Practice Target",
			CrimeOrDeed = "Shared hot cocoa with the whole squad! (Test Gifts 1-4 here!)",
			CFrame = nicePedestalCF * CFrame.new(0, 3.2, 0),
			Parent = practiceModel,
		},
		{
			SlotId = "Practice_Naughty_1",
			Name = "Robbie Rotten-Eggnog (Naughty Dummy)",
			Type = "Adult",
			Reputation = "Bad",
			ReputationScore = -95,
			Personality = "Practice Target",
			CrimeOrDeed = "Hid coal in Rudolph's feed bucket! (Test Punishments 5-9 here!)",
			CFrame = naughtyPedestalCF * CFrame.new(0, 3.5, 0),
			Parent = practiceModel,
		},
	}

	return practiceSlots
end

--============================================================================
-- Public Entry Point
--============================================================================

function LobbyBuilder.BuildLobby(configureEnvironmentFn: (() -> ())?): (Model, CFrame, { BuiltStation }, { Types.PracticeDummySlot })
	if configureEnvironmentFn then
		configureEnvironmentFn()
	end

	local existing = Workspace:FindFirstChild("SantaSquadLobby")
	if existing then
		existing:Destroy()
	end

	local lobbyModel = Instance.new("Model")
	lobbyModel.Name = "SantaSquadLobby"
	lobbyModel.Parent = Workspace

	local origin = Vector3.new(0, 2, 0)

	-- 1. Multi-Layered Glacial & Snowy Island Foundation
	makePart({
		Name = "GlacialBedrock",
		Size = Vector3.new(360, 28, 340),
		CFrame = CFrame.new(origin - Vector3.new(0, 17, 0)),
		Color = Color3.fromRGB(85, 110, 145),
		Material = Enum.Material.Slate,
		Parent = lobbyModel,
	})
	makePart({
		Name = "IceShelfLayer",
		Size = Vector3.new(348, 6, 328),
		CFrame = CFrame.new(origin - Vector3.new(0, 4, 0)),
		Color = Color3.fromRGB(155, 215, 245),
		Material = Enum.Material.Ice,
		Parent = lobbyModel,
	})
	makePart({
		Name = "LobbySnowGround",
		Size = Vector3.new(336, 4, 316),
		CFrame = CFrame.new(origin - Vector3.new(0, 2, 0)),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = lobbyModel,
	})

	-- Invisible Safety Perimeter Walls
	local wallConfigs = {
		{ Size = Vector3.new(336, 48, 2), Offset = Vector3.new(0, 24, -155) },
		{ Size = Vector3.new(336, 48, 2), Offset = Vector3.new(0, 24, 155) },
		{ Size = Vector3.new(2, 48, 316), Offset = Vector3.new(-165, 24, 0) },
		{ Size = Vector3.new(2, 48, 316), Offset = Vector3.new(165, 24, 0) },
	}
	for idx, wc in ipairs(wallConfigs) do
		makePart({
			Name = "SafetyBoundary_" .. tostring(idx),
			Size = wc.Size,
			CFrame = CFrame.new(origin + wc.Offset),
			Color = Color3.fromRGB(255, 255, 255),
			Transparency = 1,
			CanCollide = true,
			CastShadow = false,
			Parent = lobbyModel,
		})
	end

	-- Overhead Gentle Snowfall Emitter across the Village Hub
	local snowCloud = makePart({
		Name = "HubSnowfallEmitter",
		Size = Vector3.new(260, 1, 240),
		CFrame = CFrame.new(origin + Vector3.new(0, 56, 0)),
		Color = Color3.fromRGB(255, 255, 255),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = lobbyModel,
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
	snowParticles.Lifetime = NumberRange.new(7, 10)
	snowParticles.Rate = 95
	snowParticles.Speed = NumberRange.new(6, 10)
	snowParticles.EmissionDirection = Enum.NormalId.Bottom
	snowParticles.SpreadAngle = Vector2.new(15, 15)
	snowParticles.Parent = snowCloud

	-- 2. Cobblestone Town Square & Gold-Trimmed Festive Carpets (non-overlapping Y layers)
	makePart({
		Name = "CentralCobbleSquare",
		Size = Vector3.new(96, 0.24, 96),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.12, 10)),
		Color = Color3.fromRGB(145, 152, 168),
		Material = Enum.Material.Cobblestone,
		Parent = lobbyModel,
	})

	-- East-West Cross Carpet + Gold Border Trim (Y top = 0.32 & 0.28)
	makePart({
		Name = "CrossCarpetEastWest",
		Size = Vector3.new(148, 0.32, 14),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.16, 14)),
		Color = Color3.fromRGB(175, 35, 45),
		Material = Enum.Material.Fabric,
		Parent = lobbyModel,
	})
	for _, zTrim in ipairs({ 6.4, 21.6 }) do
		makePart({
			Name = "CrossCarpetGoldTrim",
			Size = Vector3.new(148, 0.28, 1.2),
			CFrame = CFrame.new(origin + Vector3.new(0, 0.14, zTrim)),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = lobbyModel,
		})
	end

	-- North-South Main Festive Carpet + Gold Border Trim (Y top = 0.38 & 0.34)
	makePart({
		Name = "FestiveCarpet",
		Size = Vector3.new(22, 0.38, 108),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.19, 12)),
		Color = Color3.fromRGB(190, 35, 45),
		Material = Enum.Material.Fabric,
		Parent = lobbyModel,
	})
	for _, xTrim in ipairs({ -11.6, 11.6 }) do
		makePart({
			Name = "FestiveCarpetGoldTrim",
			Size = Vector3.new(1.2, 0.34, 108),
			CFrame = CFrame.new(origin + Vector3.new(xTrim, 0.17, 12)),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = lobbyModel,
		})
	end

	-- 3. South Arrival Plaza & Compass Medallion
	local spawnLoc = buildArrivalPlaza(lobbyModel, origin)

	-- 4. Grand Christmas Tree Centerpiece & Miniature Toy Train
	buildGrandChristmasTree(lobbyModel, origin + Vector3.new(0, 0, 14))

	-- 5. Santa's Command Workshop (North End)
	buildSantasCommandWorkshop(lobbyModel, origin)

	-- 6. Interactive Party Matchmaking Stations with Upgraded Portals, Sleighs & Reindeer
	local stations: { BuiltStation } = {}
	local stationOffsets = {
		{
			Id = "Station_1",
			Title = "SLEIGH PORTAL ALPHA",
			Offset = Vector3.new(-34, 0, -28),
			SleighColor = Color3.fromRGB(195, 38, 48),
		},
		{
			Id = "Station_2",
			Title = "SLEIGH PORTAL BRAVO",
			Offset = Vector3.new(34, 0, -28),
			SleighColor = Color3.fromRGB(45, 125, 195),
		},
	}

	for _, info in ipairs(stationOffsets) do
		local stationModel = Instance.new("Model")
		stationModel.Name = info.Id
		stationModel.Parent = lobbyModel

		local center = origin + info.Offset

		-- Gold Platform Frame
		makePart({
			Name = "PadFrame",
			Size = Vector3.new(25.4, 0.85, 25.4),
			CFrame = CFrame.new(center + Vector3.new(0, 0.425, 0)),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = stationModel,
		})

		-- Glowing Matchmaking Pad (managed dynamically by LobbyMatchmaker)
		local pad = makePart({
			Name = "PartyPad",
			Size = Vector3.new(22, 1.2, 22),
			CFrame = CFrame.new(center + Vector3.new(0, 0.6, 0)),
			Color = Color3.fromRGB(55, 195, 115),
			Material = Enum.Material.Neon,
			Parent = stationModel,
		})
		pad:SetAttribute("StationId", info.Id)

		-- 4 Corner Beacon Lanterns around the Pad Frame
		for _, cx in ipairs({ -11.6, 11.6 }) do
			for _, cz in ipairs({ -11.6, 11.6 }) do
				makePart({
					Name = "PadCornerBollard",
					Size = Vector3.new(1.2, 2.2, 1.2),
					CFrame = CFrame.new(center + Vector3.new(cx, 1.95, cz)),
					Color = Color3.fromRGB(42, 52, 70),
					Material = Enum.Material.Metal,
					Parent = stationModel,
				})
				makePart({
					Name = "PadCornerLamp",
					Size = Vector3.new(1.0, 1.0, 1.0),
					CFrame = CFrame.new(center + Vector3.new(cx, 3.35, cz)),
					Color = Color3.fromRGB(255, 230, 148),
					Material = Enum.Material.Neon,
					Shape = Enum.PartType.Ball,
					CanCollide = false,
					Parent = stationModel,
				})
			end
		end

		-- Candy-Cane Striped Portal Pillars + Evergreen Garland Header Trim
		buildCandyStripedPillar(stationModel, center + Vector3.new(-10.5, 1.2, -10.5), 11.6, 2.4, "LeftPillar")
		buildCandyStripedPillar(stationModel, center + Vector3.new(10.5, 1.2, -10.5), 11.6, 2.4, "RightPillar")

		makePart({
			Name = "PortalGarlandBar",
			Size = Vector3.new(26.2, 1.4, 2.2),
			CFrame = CFrame.new(center + Vector3.new(0, 21.1, -10.5)),
			Color = Color3.fromRGB(32, 122, 64),
			Material = Enum.Material.Grass,
			CanCollide = false,
			Parent = stationModel,
		})
		makePart({
			Name = "PortalBoardFrame",
			Size = Vector3.new(26.2, 8.3, 1.4),
			CFrame = CFrame.new(center + Vector3.new(0, 16.95, -10.5)),
			Color = GOLD_COLOR,
			Material = Enum.Material.Metal,
			Parent = stationModel,
		})

		local headerPart = makePart({
			Name = "StationBoard",
			Size = Vector3.new(25, 7.5, 1.7),
			CFrame = CFrame.new(center + Vector3.new(0, 16.95, -10.5)),
			Color = Color3.fromRGB(25, 35, 55),
			Material = Enum.Material.WoodPlanks,
			Parent = stationModel,
		})

		-- Upgraded Docked 3D Santa Sleigh + Hitched Reindeer behind the Portal
		buildDockedSleigh(stationModel, CFrame.new(center + Vector3.new(0, 0, -22)), info.SleighColor)

		local boardGui = Instance.new("SurfaceGui")
		boardGui.Face = Enum.NormalId.Back
		boardGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		boardGui.PixelsPerStud = 30
		boardGui.Parent = headerPart

		local stTitle = Instance.new("TextLabel")
		stTitle.Size = UDim2.fromScale(1, 0.35)
		stTitle.BackgroundTransparency = 1
		stTitle.Text = info.Title
		stTitle.TextColor3 = Color3.fromRGB(255, 215, 75)
		stTitle.Font = Enum.Font.FredokaOne
		stTitle.TextScaled = true
		stTitle.Parent = boardGui

		local stStatus = Instance.new("TextLabel")
		stStatus.Name = "StatusLabel"
		stStatus.Size = UDim2.fromScale(1, 0.35)
		stStatus.Position = UDim2.fromScale(0, 0.35)
		stStatus.BackgroundTransparency = 1
		stStatus.Text = "0 / 4 Players | Waiting for Squad"
		stStatus.TextColor3 = Color3.fromRGB(120, 255, 160)
		stStatus.Font = Enum.Font.GothamBold
		stStatus.TextScaled = true
		stStatus.Parent = boardGui

		local stSub = Instance.new("TextLabel")
		stSub.Name = "SubStatusLabel"
		stSub.Size = UDim2.fromScale(1, 0.28)
		stSub.Position = UDim2.fromScale(0, 0.7)
		stSub.BackgroundTransparency = 1
		stSub.Text = "Level 1: Suburban Snowdrift • Normal"
		stSub.TextColor3 = Color3.fromRGB(200, 225, 255)
		stSub.Font = Enum.Font.Gotham
		stSub.TextScaled = true
		stSub.Parent = boardGui

		table.insert(stations, {
			StationId = info.Id,
			PadPart = pad,
			StatusLabel = stStatus,
			SubStatusLabel = stSub,
		})
	end

	-- 7. West Wing: Candy Cane Shop Cabin & Upgraded Quartermaster Barnaby + 3D Wardrobe Booth
	buildCandyCaneShop(lobbyModel, origin)
	buildWardrobeBooth(lobbyModel, origin)

	-- 8. East Wing: Split-Rail Practice & Training Yard
	local practiceSlots = buildPracticeTrainingYard(lobbyModel, origin)

	-- 9. Village Vignettes, Streetlamps, Garlands, Perimeter Fence, Forest, Mountains & Aurora
	LobbyDecorBuilder.BuildLobbyDecor(lobbyModel, origin)

	-- 10. Grand Tree to Santa's Command Workshop Rooftop Parkour & Secret Treasure Vault
	LobbyParkourBuilder.BuildParkourCourse(lobbyModel, origin)

	return lobbyModel, spawnLoc.CFrame + Vector3.new(0, 4, 0), stations, practiceSlots
end

return LobbyBuilder
