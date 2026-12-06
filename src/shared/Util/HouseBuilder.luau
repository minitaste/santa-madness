--!strict
--[[
	HouseBuilder.luau
	Procedural 3D builder for all 8 handcrafted multi-room, multi-story, and basement
	festive house archetypes in "SANTA MADNESS".
]]

local Types = require(script.Parent.Parent.Types)
local HouseConfig = require(script.Parent.Parent.Config.HouseConfig)

local HouseBuilder = {}

-- Standardized local Y-levels (relative to houseCFrame at world Y = 20)
local BASEMENT_FLOOR_Y = -13.0
local GROUND_FLOOR_Y = 1.0
local UPPER_FLOOR_Y = 15.0
local STORY_HEIGHT = 13.0
local FLOOR_SLAB_THICKNESS = 1.0
local WALL_THICKNESS = 1.0

local WARM_LIGHT_COLOR = Color3.fromRGB(255, 236, 195)
local BASEMENT_LIGHT_COLOR = Color3.fromRGB(255, 195, 125)
local SNOW_COLOR = Color3.fromRGB(240, 247, 255)
local WOOD_FLOOR_COLOR = Color3.fromRGB(165, 122, 82)
local DARK_WOOD_COLOR = Color3.fromRGB(105, 72, 46)
local BASEMENT_FLOOR_COLOR = Color3.fromRGB(105, 112, 122)
local BASEMENT_WALL_COLOR = Color3.fromRGB(125, 132, 142)

type WallOpening = {
	Offset: number,
	Width: number,
	SillY: number?,
	TopY: number,
	Kind: "Door" | "Window" | "Arch",
	FrameColor: Color3?,
	IsRound: boolean?,
}

type BuildContext = {
	HouseCFrame: CFrame,
	Model: Model,
	Def: Types.HouseArchetypeDefinition,
	DoorModels: { Model },
	SpawnSlots: { Types.NPCSpawnSlot },
	ChimneyEntryPart: BasePart?,
	FireplaceLandingCFrame: CFrame?,
	FireplaceEscapePart: BasePart?,
	ChimneyExitCFrame: CFrame?,
	RoofLadderPart: BasePart?,
	CookiePlatePart: BasePart?,
}

--============================================================================
-- Low-Level Part & Geometry Helpers
--============================================================================

local function makePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Anchored: boolean?,
	CanCollide: boolean?,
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
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function makeWedge(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	CanCollide: boolean?,
	Transparency: number?,
	Parent: Instance?,
}): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = props.Name
	wedge.Size = props.Size
	wedge.CFrame = props.CFrame
	wedge.Color = props.Color
	wedge.Material = props.Material or Enum.Material.SmoothPlastic
	wedge.Anchored = true
	wedge.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	wedge.Transparency = props.Transparency or 0
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Parent = props.Parent
	return wedge
end

local function makeTruss(props: {
	Name: string,
	Height: number,
	CFrame: CFrame,
	Color: Color3,
	Parent: Instance?,
}): TrussPart
	local truss = Instance.new("TrussPart")
	truss.Name = props.Name
	truss.Size = Vector3.new(2, math.max(2, props.Height), 2)
	truss.CFrame = props.CFrame
	truss.Color = props.Color
	truss.Material = Enum.Material.WoodPlanks
	truss.Style = Enum.Style.AlternatingSupports
	truss.Anchored = true
	truss.CanCollide = true
	truss.Parent = props.Parent
	return truss
end

local function makeBeamBetween(
	p1: Vector3,
	p2: Vector3,
	thickness: Vector2,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	name: string,
	parent: Instance
): Part
	local delta = p2 - p1
	local length = delta.Magnitude
	local mid = (p1 + p2) * 0.5
	local cf = CFrame.lookAt(mid, p2)
	return makePart({
		Name = name,
		Size = Vector3.new(thickness.X, thickness.Y, length),
		CFrame = cf,
		Color = color,
		Material = material,
		CanCollide = canCollide,
		Parent = parent,
	})
end

--============================================================================
-- Reusable Architectural Primitives
--============================================================================

local function makeFloorSlab(
	ctx: BuildContext,
	xMin: number,
	xMax: number,
	zMin: number,
	zMax: number,
	floorTopY: number,
	color: Color3,
	material: Enum.Material,
	name: string
)
	local w = xMax - xMin
	local d = zMax - zMin
	if w <= 0.05 or d <= 0.05 then
		return
	end
	makePart({
		Name = name,
		Size = Vector3.new(w, FLOOR_SLAB_THICKNESS, d),
		CFrame = ctx.HouseCFrame * CFrame.new((xMin + xMax) * 0.5, floorTopY - FLOOR_SLAB_THICKNESS * 0.5, (zMin + zMax) * 0.5),
		Color = color,
		Material = material,
		Parent = ctx.Model,
	})
end

--[[
	Builds a floor slab from up to 4 non-overlapping rectangles leaving an exact cutout
	(e.g., 6 x 16 stairwell opening) with zero z-fighting.
]]
local function makeFloorWithCutout(
	ctx: BuildContext,
	xMin: number,
	xMax: number,
	zMin: number,
	zMax: number,
	cutXMin: number,
	cutXMax: number,
	cutZMin: number,
	cutZMax: number,
	floorTopY: number,
	color: Color3,
	material: Enum.Material,
	namePrefix: string
)
	local cxMin = math.clamp(cutXMin, xMin, xMax)
	local cxMax = math.clamp(cutXMax, xMin, xMax)
	local czMin = math.clamp(cutZMin, zMin, zMax)
	local czMax = math.clamp(cutZMax, zMin, zMax)

	-- Front band (zMin .. czMin)
	makeFloorSlab(ctx, xMin, xMax, zMin, czMin, floorTopY, color, material, namePrefix .. "_Front")
	-- Back band (czMax .. zMax)
	makeFloorSlab(ctx, xMin, xMax, czMax, zMax, floorTopY, color, material, namePrefix .. "_Back")
	-- Left band (xMin .. cxMin, between czMin and czMax)
	makeFloorSlab(ctx, xMin, cxMin, czMin, czMax, floorTopY, color, material, namePrefix .. "_Left")
	-- Right band (cxMax .. xMax, between czMin and czMax)
	makeFloorSlab(ctx, cxMax, xMax, czMin, czMax, floorTopY, color, material, namePrefix .. "_Right")
end

--[[
	Builds a segmented wall along either the X axis (constant Z) or Z axis (constant X),
	cleanly carving doorways, archways, and framed windows.
]]
local function makeWallWithOpening(
	ctx: BuildContext,
	axis: "X" | "Z",
	fixedCoord: number,
	spanMin: number,
	spanMax: number,
	baseY: number,
	height: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	openings: { WallOpening },
	namePrefix: string
)
	local sorted: { WallOpening } = table.clone(openings)
	table.sort(sorted, function(a, b)
		return a.Offset < b.Offset
	end)

	local function placeSegment(segStart: number, segEnd: number, yLow: number, yHigh: number, suffix: string)
		local segLen = segEnd - segStart
		local segH = yHigh - yLow
		if segLen <= 0.05 or segH <= 0.05 then
			return
		end
		local segCenter = (segStart + segEnd) * 0.5
		local yCenter = (yLow + yHigh) * 0.5
		local size: Vector3
		local pos: Vector3
		if axis == "X" then
			size = Vector3.new(segLen, segH, thickness)
			pos = Vector3.new(segCenter, yCenter, fixedCoord)
		else
			size = Vector3.new(thickness, segH, segLen)
			pos = Vector3.new(fixedCoord, yCenter, segCenter)
		end
		makePart({
			Name = namePrefix .. "_" .. suffix,
			Size = size,
			CFrame = ctx.HouseCFrame * CFrame.new(pos),
			Color = color,
			Material = material,
			Parent = ctx.Model,
		})
	end

	local cursor = spanMin
	for idx, op in ipairs(sorted) do
		local opStart = math.max(spanMin, op.Offset - op.Width * 0.5)
		local opEnd = math.min(spanMax, op.Offset + op.Width * 0.5)
		if opStart > cursor then
			placeSegment(cursor, opStart, baseY, baseY + height, "Seg" .. tostring(idx))
		end

		local sillY = op.SillY or 0
		if sillY > 0.05 then
			placeSegment(opStart, opEnd, baseY, baseY + sillY, "Sill" .. tostring(idx))
		end

		if op.TopY < height - 0.05 then
			placeSegment(opStart, opEnd, baseY + op.TopY, baseY + height, "Header" .. tostring(idx))
		end

		local frameColor = op.FrameColor or ctx.Def.AccentColor
		local opCenter = (opStart + opEnd) * 0.5
		local opW = opEnd - opStart
		local opH = op.TopY - sillY

		if op.Kind == "Window" then
			-- Translucent frosted window pane
			local glassSize = if axis == "X" then Vector3.new(opW, opH, 0.2) else Vector3.new(0.2, opH, opW)
			local glassPos = if axis == "X"
				then Vector3.new(opCenter, baseY + sillY + opH * 0.5, fixedCoord)
				else Vector3.new(fixedCoord, baseY + sillY + opH * 0.5, opCenter)
			makePart({
				Name = namePrefix .. "_Glass" .. tostring(idx),
				Size = glassSize,
				CFrame = ctx.HouseCFrame * CFrame.new(glassPos),
				Color = Color3.fromRGB(190, 225, 250),
				Material = Enum.Material.Glass,
				Transparency = 0.6,
				CanCollide = true,
				Parent = ctx.Model,
			})

			-- Window sill & header trim
			local trimThick = thickness + 0.3
			local sillSize = if axis == "X" then Vector3.new(opW + 0.6, 0.35, trimThick) else Vector3.new(trimThick, 0.35, opW + 0.6)
			local sillPos = if axis == "X"
				then Vector3.new(opCenter, baseY + sillY, fixedCoord)
				else Vector3.new(fixedCoord, baseY + sillY, opCenter)
			makePart({
				Name = namePrefix .. "_WinSill" .. tostring(idx),
				Size = sillSize,
				CFrame = ctx.HouseCFrame * CFrame.new(sillPos),
				Color = frameColor,
				CanCollide = false,
				Parent = ctx.Model,
			})

			local topPos = if axis == "X"
				then Vector3.new(opCenter, baseY + op.TopY, fixedCoord)
				else Vector3.new(fixedCoord, baseY + op.TopY, opCenter)
			makePart({
				Name = namePrefix .. "_WinTop" .. tostring(idx),
				Size = sillSize,
				CFrame = ctx.HouseCFrame * CFrame.new(topPos),
				Color = frameColor,
				CanCollide = false,
				Parent = ctx.Model,
			})

			-- Cross muntins (or decorative round ring accent for gingerbread windows)
			local vMullionSize = if axis == "X" then Vector3.new(0.22, opH, 0.32) else Vector3.new(0.32, opH, 0.22)
			makePart({
				Name = namePrefix .. "_WinMullionV" .. tostring(idx),
				Size = vMullionSize,
				CFrame = ctx.HouseCFrame * CFrame.new(glassPos),
				Color = frameColor,
				CanCollide = false,
				Parent = ctx.Model,
			})
			local hMullionSize = if axis == "X" then Vector3.new(opW, 0.22, 0.32) else Vector3.new(0.32, 0.22, opW)
			makePart({
				Name = namePrefix .. "_WinMullionH" .. tostring(idx),
				Size = hMullionSize,
				CFrame = ctx.HouseCFrame * CFrame.new(glassPos),
				Color = frameColor,
				CanCollide = false,
				Parent = ctx.Model,
			})

			if op.IsRound then
				local ringCF = ctx.HouseCFrame * CFrame.new(glassPos)
					* (if axis == "X" then CFrame.Angles(0, math.pi * 0.5, 0) else CFrame.new())
				makePart({
					Name = namePrefix .. "_RoundTrim" .. tostring(idx),
					Size = Vector3.new(thickness + 0.35, opH + 0.4, opW + 0.4),
					CFrame = ringCF,
					Color = frameColor,
					Shape = Enum.PartType.Cylinder,
					Transparency = 0.72,
					CanCollide = false,
					Parent = ctx.Model,
				})
			end
		elseif op.Kind == "Door" or op.Kind == "Arch" then
			-- Subtle decorative header trim
			local trimThick = thickness + 0.22
			local headerSize = if axis == "X" then Vector3.new(opW + 0.5, 0.35, trimThick) else Vector3.new(trimThick, 0.35, opW + 0.5)
			local headerPos = if axis == "X"
				then Vector3.new(opCenter, baseY + op.TopY + 0.15, fixedCoord)
				else Vector3.new(fixedCoord, baseY + op.TopY + 0.15, opCenter)
			makePart({
				Name = namePrefix .. "_DoorTrim" .. tostring(idx),
				Size = headerSize,
				CFrame = ctx.HouseCFrame * CFrame.new(headerPos),
				Color = frameColor,
				CanCollide = false,
				Parent = ctx.Model,
			})
		end

		cursor = math.max(cursor, opEnd)
	end

	if cursor < spanMax then
		placeSegment(cursor, spanMax, baseY, baseY + height, "SegEnd")
	end
end

--[[
	Builds an interactive hinged Door Model compatible with HouseService.
	DoorPanel extends along +X from HingePart when yawRad = 0; +OpenAngle swings toward -Z.
]]
local function makeDoor(
	ctx: BuildContext,
	hingeLocalPos: Vector3,
	yawRad: number,
	width: number,
	doorColor: Color3,
	doorName: string,
	openAngle: number?
): Model
	local doorModel = Instance.new("Model")
	doorModel.Name = doorName
	doorModel:SetAttribute("IsHouseDoor", true)
	doorModel:SetAttribute("IsOpen", false)
	doorModel:SetAttribute("OpenAngle", openAngle or 95)

	local hingeCF = ctx.HouseCFrame * CFrame.new(hingeLocalPos) * CFrame.Angles(0, yawRad, 0)

	local hingePart = makePart({
		Name = "HingePart",
		Size = Vector3.new(0.4, 9.5, 0.4),
		CFrame = hingeCF * CFrame.new(0, 4.75, 0),
		Color = doorColor,
		CanCollide = false,
		Transparency = 1,
		Parent = doorModel,
	})

	local doorPanel = makePart({
		Name = "DoorPanel",
		Size = Vector3.new(width, 9.5, 0.5),
		CFrame = hingeCF * CFrame.new(width * 0.5, 4.75, 0),
		Color = doorColor,
		Material = Enum.Material.WoodPlanks,
		CanCollide = true,
		Parent = doorModel,
	})

	-- Decorative door accent panel & brass handles on both sides
	makePart({
		Name = "DoorAccent",
		Size = Vector3.new(math.max(1, width - 1.4), 7.2, 0.62),
		CFrame = hingeCF * CFrame.new(width * 0.5, 4.8, 0),
		Color = doorColor:Lerp(Color3.fromRGB(255, 255, 255), 0.14),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = doorModel,
	})

	for _, sideZ in ipairs({ -0.4, 0.4 }) do
		makePart({
			Name = if sideZ < 0 then "HandleFront" else "HandleBack",
			Size = Vector3.new(0.35, 0.9, 0.3),
			CFrame = hingeCF * CFrame.new(width - 0.85, 4.3, sideZ),
			Color = Color3.fromRGB(240, 195, 75),
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = doorModel,
		})
	end

	local isFrontDoor = doorName == "FrontDoor"
	doorModel:SetAttribute("IsFrontDoor", isFrontDoor)
	doorModel:SetAttribute("IsUnlocked", not isFrontDoor)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	prompt.ActionText = if isFrontDoor then "Pick Lock" else "Open"
	prompt.ObjectText = if isFrontDoor then "Locked Front Door" else "Door"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = doorPanel

	doorModel.PrimaryPart = hingePart
	doorModel.WorldPivot = hingePart.CFrame
	doorModel.Parent = ctx.Model

	table.insert(ctx.DoorModels, doorModel)
	return doorModel
end

--[[
	Builds a 6-stud wide staircase (14 rise / 16 run) with decorative non-colliding treads,
	1 invisible colliding WedgePart for snag-free traversal, and 3.5-stud guardrails.
	In stair local space (yaw = 0): starts at (0, 0, 0) and ascends to (0, 14, +16).
]]
local function makeStaircase(
	ctx: BuildContext,
	startLocalPos: Vector3,
	yawRad: number,
	stepColor: Color3,
	railColor: Color3,
	namePrefix: string
)
	local width = 6.0
	local rise = 14.0
	local run = 16.0
	local stepCount = 14
	local stairCF = ctx.HouseCFrame * CFrame.new(startLocalPos) * CFrame.Angles(0, yawRad, 0)

	-- Invisible smooth ramp wedge (sloped from bottom -Z up to top +Z)
	makeWedge({
		Name = namePrefix .. "_RampCollider",
		Size = Vector3.new(width, rise, run),
		CFrame = stairCF * CFrame.new(0, rise * 0.5, run * 0.5),
		Color = stepColor,
		CanCollide = true,
		Transparency = 1,
		Parent = ctx.Model,
	})

	-- Decorative non-colliding treads
	local stepRise = rise / stepCount
	local stepRun = run / stepCount
	for i = 1, stepCount do
		local y = i * stepRise - 0.18
		local z = (i - 0.5) * stepRun
		makePart({
			Name = namePrefix .. "_Step" .. tostring(i),
			Size = Vector3.new(width - 0.1, 0.36, stepRun + 0.12),
			CFrame = stairCF * CFrame.new(0, y, z),
			Color = stepColor,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = ctx.Model,
		})
	end

	-- 3.5-stud tall guardrails along both sides
	local railHeight = 3.5
	for _, sideSign in ipairs({ -1, 1 }) do
		local sideX = sideSign * (width * 0.5 - 0.18)
		local pBottom = (stairCF * CFrame.new(sideX, railHeight, 0.25)).Position
		local pTop = (stairCF * CFrame.new(sideX, rise + railHeight, run - 0.25)).Position

		makeBeamBetween(
			pBottom,
			pTop,
			Vector2.new(0.28, 0.28),
			railColor,
			Enum.Material.WoodPlanks,
			true,
			namePrefix .. "_Handrail" .. tostring(sideSign),
			ctx.Model
		)

		for _, frac in ipairs({ 0.02, 0.5, 0.98 }) do
			local postY = frac * rise + railHeight * 0.5
			local postZ = frac * run
			makePart({
				Name = namePrefix .. "_Post",
				Size = Vector3.new(0.28, railHeight, 0.28),
				CFrame = stairCF * CFrame.new(sideX, postY, postZ),
				Color = railColor,
				Material = Enum.Material.WoodPlanks,
				CanCollide = true,
				Parent = ctx.Model,
			})
		end
	end
end

--[[
	Adds a 3.5-stud safety railing segment on an upper/ground floor along a stairwell or balcony edge.
]]
local function makeRailingSegment(
	ctx: BuildContext,
	localStart: Vector3,
	localEnd: Vector3,
	color: Color3,
	name: string
)
	local railH = 3.5
	local p1 = (ctx.HouseCFrame * CFrame.new(localStart)).Position
	local p2 = (ctx.HouseCFrame * CFrame.new(localEnd)).Position
	local top1 = p1 + Vector3.new(0, railH, 0)
	local top2 = p2 + Vector3.new(0, railH, 0)
	local mid1 = p1 + Vector3.new(0, railH * 0.5, 0)
	local mid2 = p2 + Vector3.new(0, railH * 0.5, 0)

	makeBeamBetween(top1, top2, Vector2.new(0.3, 0.3), color, Enum.Material.WoodPlanks, true, name .. "_Top", ctx.Model)
	makeBeamBetween(mid1, mid2, Vector2.new(0.22, 0.22), color, Enum.Material.WoodPlanks, true, name .. "_Mid", ctx.Model)

	local dist = (p2 - p1).Magnitude
	local posts = math.max(2, math.floor(dist / 4) + 1)
	for i = 0, posts - 1 do
		local alpha = i / (posts - 1)
		local pos = p1:Lerp(p2, alpha) + Vector3.new(0, railH * 0.5, 0)
		makePart({
			Name = name .. "_Post" .. tostring(i),
			Size = Vector3.new(0.28, railH, 0.28),
			CFrame = CFrame.new(pos),
			Color = color,
			Material = Enum.Material.WoodPlanks,
			CanCollide = true,
			Parent = ctx.Model,
		})
	end
end

--[[
	Places a non-colliding CeilingLamp + PointLight in a room, stairwell, or basement.
]]
local function makeRoomLight(ctx: BuildContext, localX: number, ceilingY: number, localZ: number, isBasement: boolean?, name: string?)
	local lightColor = if isBasement then BASEMENT_LIGHT_COLOR else WARM_LIGHT_COLOR
	local lamp = makePart({
		Name = name or "CeilingLamp",
		Size = Vector3.new(2.4, 0.35, 2.4),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, ceilingY - 0.22, localZ),
		Color = lightColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = ctx.Model,
	})
	local pointLight = Instance.new("PointLight")
	pointLight.Range = 24
	pointLight.Brightness = 1.0
	pointLight.Color = lightColor
	pointLight.Parent = lamp
end

--[[
	Builds a Living Room fireplace hearth + exterior brick chimney rising above roofPeakY
	with smoke ParticleEmitter and ChimneyDropPrompt.
	In hearthCF space: -Z faces into the Living Room, +Z faces outside the exterior wall.
]]
local function makeChimneyAndFireplace(
	ctx: BuildContext,
	hearthLocalPos: Vector3,
	facingYaw: number,
	roofPeakY: number,
	brickColor: Color3?
)
	local brick = brickColor or Color3.fromRGB(145, 58, 50)
	local hearthCF = ctx.HouseCFrame * CFrame.new(hearthLocalPos) * CFrame.Angles(0, facingYaw, 0)

	-- Hearth stone base
	makePart({
		Name = "FireplaceHearthBase",
		Size = Vector3.new(6.2, 0.5, 2.4),
		CFrame = hearthCF * CFrame.new(0, 0.25, -1.0),
		Color = Color3.fromRGB(115, 115, 122),
		Material = Enum.Material.Slate,
		Parent = ctx.Model,
	})

	-- Left & right brick piers
	for _, sideX in ipairs({ -2.2, 2.2 }) do
		makePart({
			Name = "FireplacePier",
			Size = Vector3.new(1.3, 4.8, 1.8),
			CFrame = hearthCF * CFrame.new(sideX, 2.6, -0.8),
			Color = brick,
			Material = Enum.Material.Brick,
			Parent = ctx.Model,
		})
	end

	-- Firebox back & glowing embers
	makePart({
		Name = "FireboxBack",
		Size = Vector3.new(3.4, 4.6, 0.5),
		CFrame = hearthCF * CFrame.new(0, 2.6, 0.0),
		Color = Color3.fromRGB(45, 42, 46),
		Material = Enum.Material.Slate,
		Parent = ctx.Model,
	})

	local embers = makePart({
		Name = "FireplaceEmbers",
		Size = Vector3.new(2.6, 0.65, 1.1),
		CFrame = hearthCF * CFrame.new(0, 0.82, -0.75),
		Color = Color3.fromRGB(255, 115, 35),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = ctx.Model,
	})
	local fireLight = Instance.new("PointLight")
	fireLight.Range = 12
	fireLight.Brightness = 0.8
	fireLight.Color = Color3.fromRGB(255, 145, 60)
	fireLight.Parent = embers

	-- Wooden mantel shelf & festive stockings
	makePart({
		Name = "FireplaceMantel",
		Size = Vector3.new(6.6, 0.65, 2.2),
		CFrame = hearthCF * CFrame.new(0, 5.2, -0.9),
		Color = DARK_WOOD_COLOR,
		Material = Enum.Material.WoodPlanks,
		Parent = ctx.Model,
	})
	for idx, sx in ipairs({ -1.8, 0, 1.8 }) do
		makePart({
			Name = "Stocking_" .. tostring(idx),
			Size = Vector3.new(0.65, 1.35, 0.28),
			CFrame = hearthCF * CFrame.new(sx, 4.2, -2.05),
			Color = if idx == 2 then Color3.fromRGB(45, 155, 75) else Color3.fromRGB(215, 45, 55),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = ctx.Model,
		})
	end

	-- Exterior chimney stack rising above roof peak
	local chimneyTopY = roofPeakY + 3.2
	local stackHeight = chimneyTopY
	makePart({
		Name = "ExteriorChimneyStack",
		Size = Vector3.new(4.2, stackHeight, 3.2),
		CFrame = hearthCF * CFrame.new(0, stackHeight * 0.5 - hearthLocalPos.Y, 2.0),
		Color = brick,
		Material = Enum.Material.Brick,
		Parent = ctx.Model,
	})

	-- Snow-dusted chimney rim & dark flue
	makePart({
		Name = "ChimneyRim",
		Size = Vector3.new(5.0, 0.7, 4.0),
		CFrame = hearthCF * CFrame.new(0, chimneyTopY - hearthLocalPos.Y + 0.35, 2.0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})

	local flue = makePart({
		Name = "ChimneyFlue",
		Size = Vector3.new(3.0, 0.4, 2.2),
		CFrame = hearthCF * CFrame.new(0, chimneyTopY - hearthLocalPos.Y + 0.55, 2.0),
		Color = Color3.fromRGB(28, 28, 32),
		Material = Enum.Material.Slate,
		CanCollide = false,
		Parent = ctx.Model,
	})

	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "ChimneySmoke"
	smoke.Color = ColorSequence.new(Color3.fromRGB(235, 240, 248))
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(1, 3.2),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	smoke.Lifetime = NumberRange.new(2.2, 3.6)
	smoke.Rate = 6
	smoke.Speed = NumberRange.new(3, 5.5)
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Parent = flue

	-- Top interactive ChimneyEntry trigger part
	local entryPart = makePart({
		Name = "ChimneyEntry",
		Size = Vector3.new(4.8, 2.2, 4.8),
		CFrame = hearthCF * CFrame.new(0, chimneyTopY - hearthLocalPos.Y + 1.4, 2.0),
		Color = brick,
		CanCollide = false,
		Transparency = 1,
		Parent = ctx.Model,
	})

	local dropPrompt = Instance.new("ProximityPrompt")
	dropPrompt.Name = "ChimneyDropPrompt"
	dropPrompt.ActionText = "Drop Down Chimney"
	dropPrompt.ObjectText = "Chimney"
	dropPrompt.KeyboardKeyCode = Enum.KeyCode.E
	dropPrompt.HoldDuration = 0
	dropPrompt.MaxActivationDistance = 10
	dropPrompt.RequiresLineOfSight = false
	dropPrompt.Parent = entryPart

	-- Interior FireplaceEscape trigger part so players can climb back up to the rooftop chimney
	local escapePart = makePart({
		Name = "FireplaceEscape",
		Size = Vector3.new(4.4, 3.8, 2.2),
		CFrame = hearthCF * CFrame.new(0, 2.6 - hearthLocalPos.Y, -1.6),
		Color = brick,
		CanCollide = false,
		Transparency = 1,
		Parent = ctx.Model,
	})

	local escapePrompt = Instance.new("ProximityPrompt")
	escapePrompt.Name = "FireplaceEscapePrompt"
	escapePrompt.ActionText = "Escape Up Chimney"
	escapePrompt.ObjectText = "Fireplace"
	escapePrompt.KeyboardKeyCode = Enum.KeyCode.E
	escapePrompt.HoldDuration = 0
	escapePrompt.MaxActivationDistance = 10
	escapePrompt.RequiresLineOfSight = false
	escapePrompt.Parent = escapePart

	-- Landing CFrame: 4 studs in front of hearth at local Y = 4.0, facing into the room
	local landingCF = hearthCF * CFrame.new(0, 4.0 - hearthLocalPos.Y, -4.0)
	-- Rooftop Exit CFrame: standing cleanly above the chimney rim facing back toward the roof
	local exitCF = hearthCF * CFrame.new(0, chimneyTopY - hearthLocalPos.Y + 3.8, 2.0)

	ctx.ChimneyEntryPart = entryPart
	ctx.FireplaceLandingCFrame = landingCF
	ctx.FireplaceEscapePart = escapePart
	ctx.ChimneyExitCFrame = exitCF
end

--[[
	Builds a standard pitched gable roof along the X or Z ridge, walkable by players.
]]
local function makeGableRoof(
	ctx: BuildContext,
	xMin: number,
	xMax: number,
	zMin: number,
	zMax: number,
	baseY: number,
	peakHeight: number,
	ridgeAxis: "X" | "Z",
	gableColor: Color3
)
	local overhang = 1.6
	local rxMin = xMin - overhang
	local rxMax = xMax + overhang
	local rzMin = zMin - overhang
	local rzMax = zMax + overhang
	local w = rxMax - rxMin
	local d = rzMax - rzMin
	local cx = (rxMin + rxMax) * 0.5
	local cz = (rzMin + rzMax) * 0.5

	-- Flat ceiling cap underneath roof so interior is cleanly sealed
	makePart({
		Name = "RoofCeilingCap",
		Size = Vector3.new(xMax - xMin, 0.6, zMax - zMin),
		CFrame = ctx.HouseCFrame * CFrame.new((xMin + xMax) * 0.5, baseY + 0.3, (zMin + zMax) * 0.5),
		Color = Color3.fromRGB(238, 234, 226),
		Material = Enum.Material.SmoothPlastic,
		Parent = ctx.Model,
	})

	if ridgeAxis == "X" then
		-- Two snow wedges sloping down toward -Z and +Z
		local halfD = d * 0.5
		makeWedge({
			Name = "RoofSlopeFront",
			Size = Vector3.new(w, peakHeight, halfD),
			CFrame = ctx.HouseCFrame * CFrame.new(cx, baseY + peakHeight * 0.5, cz - halfD * 0.5),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = ctx.Model,
		})
		makeWedge({
			Name = "RoofSlopeBack",
			Size = Vector3.new(w, peakHeight, halfD),
			CFrame = ctx.HouseCFrame * CFrame.new(cx, baseY + peakHeight * 0.5, cz + halfD * 0.5) * CFrame.Angles(0, math.pi, 0),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = ctx.Model,
		})
		-- Ridge cap trim
		makePart({
			Name = "RoofRidgeTrim",
			Size = Vector3.new(w + 0.3, 0.55, 0.8),
			CFrame = ctx.HouseCFrame * CFrame.new(cx, baseY + peakHeight, cz),
			Color = gableColor,
			CanCollide = false,
			Parent = ctx.Model,
		})
	else
		-- Ridge along Z; two snow wedges sloping down toward -X and +X (high +Z face points inward toward ridge)
		local halfW = w * 0.5
		makeWedge({
			Name = "RoofSlopeLeft",
			Size = Vector3.new(d, peakHeight, halfW),
			CFrame = ctx.HouseCFrame * CFrame.new(cx - halfW * 0.5, baseY + peakHeight * 0.5, cz) * CFrame.Angles(0, math.pi * 0.5, 0),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = ctx.Model,
		})
		makeWedge({
			Name = "RoofSlopeRight",
			Size = Vector3.new(d, peakHeight, halfW),
			CFrame = ctx.HouseCFrame * CFrame.new(cx + halfW * 0.5, baseY + peakHeight * 0.5, cz) * CFrame.Angles(0, -math.pi * 0.5, 0),
			Color = SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = ctx.Model,
		})
		makePart({
			Name = "RoofRidgeTrim",
			Size = Vector3.new(0.8, 0.55, d + 0.3),
			CFrame = ctx.HouseCFrame * CFrame.new(cx, baseY + peakHeight, cz),
			Color = gableColor,
			CanCollide = false,
			Parent = ctx.Model,
		})
	end
end

--[[
	Builds a climbable exterior TrussPart ladder from yBottom to yTop.
]]
local function makeRoofAccessLadder(
	ctx: BuildContext,
	localX: number,
	localZ: number,
	yBottom: number,
	yTop: number,
	color: Color3,
	name: string
)
	local height = yTop - yBottom
	local truss = makeTruss({
		Name = name,
		Height = height,
		CFrame = ctx.HouseCFrame * CFrame.new(localX, yBottom + height * 0.5, localZ),
		Color = color,
		Parent = ctx.Model,
	})
	if not ctx.RoofLadderPart then
		ctx.RoofLadderPart = truss
	end
end

--============================================================================
-- Lightweight Festive Interior & Exterior Props
--============================================================================

local function addChristmasTree(ctx: BuildContext, localX: number, floorY: number, localZ: number)
	makePart({
		Name = "TreeTrunk",
		Size = Vector3.new(1.2, 1.8, 1.2),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, floorY + 0.9, localZ),
		Color = DARK_WOOD_COLOR,
		Material = Enum.Material.Wood,
		Parent = ctx.Model,
	})
	for tier = 1, 3 do
		local sizeXZ = 4.6 - (tier - 1) * 1.15
		local y = floorY + 2.2 + (tier - 1) * 2.2
		makePart({
			Name = "TreeTier_" .. tostring(tier),
			Size = Vector3.new(sizeXZ, 2.4, sizeXZ),
			CFrame = ctx.HouseCFrame * CFrame.new(localX, y, localZ),
			Color = Color3.fromRGB(32, 128, 62),
			Material = Enum.Material.Grass,
			Parent = ctx.Model,
		})
	end
	makePart({
		Name = "TreeStar",
		Size = Vector3.new(1.0, 1.0, 1.0),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, floorY + 8.3, localZ) * CFrame.Angles(0, math.pi * 0.25, math.pi * 0.25),
		Color = Color3.fromRGB(255, 225, 75),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = ctx.Model,
	})
end

local function addRug(ctx: BuildContext, localX: number, floorY: number, localZ: number, w: number, d: number, color: Color3)
	makePart({
		Name = "FestiveRug",
		Size = Vector3.new(w, 0.14, d),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, floorY + 0.07, localZ),
		Color = color,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = ctx.Model,
	})
end

local function addCounter(ctx: BuildContext, localX: number, floorY: number, localZ: number, w: number, d: number)
	makePart({
		Name = "CounterBase",
		Size = Vector3.new(w, 3.0, d),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, floorY + 1.5, localZ),
		Color = Color3.fromRGB(228, 222, 212),
		Material = Enum.Material.WoodPlanks,
		Parent = ctx.Model,
	})
	local topPart = makePart({
		Name = "CounterTop",
		Size = Vector3.new(w + 0.2, 0.3, d + 0.2),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, floorY + 3.15, localZ),
		Color = Color3.fromRGB(95, 75, 65),
		Material = Enum.Material.Granite,
		Parent = ctx.Model,
	})

	-- Spawn 1 interactive Holiday Milk & Cookies Snack Plate per house
	if not ctx.CookiePlatePart then
		local plateCF = topPart.CFrame * CFrame.new(0, 0.22, 0)
		local plate = makePart({
			Name = "HolidayCookiePlate",
			Size = Vector3.new(0.14, 1.65, 1.65),
			CFrame = plateCF * CFrame.Angles(0, 0, math.pi * 0.5),
			Color = Color3.fromRGB(248, 250, 255),
			Material = Enum.Material.SmoothPlastic,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = ctx.Model,
		})
		for idx, cOff in ipairs({ Vector3.new(-0.32, 0.14, -0.22), Vector3.new(0.32, 0.14, -0.18), Vector3.new(0, 0.16, 0.28) }) do
			makePart({
				Name = "CookieDisc_" .. tostring(idx),
				Size = Vector3.new(0.14, 0.52, 0.52),
				CFrame = (plateCF * CFrame.new(cOff)) * CFrame.Angles(0, 0, math.pi * 0.5),
				Color = Color3.fromRGB(196, 134, 72),
				Material = Enum.Material.SmoothPlastic,
				Shape = Enum.PartType.Cylinder,
				CanCollide = false,
				Parent = plate,
			})
		end
		makePart({
			Name = "MilkGlass",
			Size = Vector3.new(0.85, 0.52, 0.52),
			CFrame = (plateCF * CFrame.new(0.95, 0.42, 0)) * CFrame.Angles(0, 0, math.pi * 0.5),
			Color = Color3.fromRGB(250, 252, 255),
			Material = Enum.Material.Neon,
			Transparency = 0.15,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = plate,
		})
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "CookieSnackPrompt"
		prompt.ObjectText = "🥛 Milk & Cookies"
		prompt.ActionText = "Eat (-20% Noise & +Speed)"
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0.15
		prompt.MaxActivationDistance = 11
		prompt.RequiresLineOfSight = false
		prompt.Parent = plate
		ctx.CookiePlatePart = plate
	end
end

local function addBed(ctx: BuildContext, localX: number, floorY: number, localZ: number, yawRad: number, blanketColor: Color3)
	local cf = ctx.HouseCFrame * CFrame.new(localX, floorY, localZ) * CFrame.Angles(0, yawRad, 0)
	makePart({
		Name = "BedFrame",
		Size = Vector3.new(4.8, 1.4, 6.8),
		CFrame = cf * CFrame.new(0, 0.7, 0),
		Color = DARK_WOOD_COLOR,
		Material = Enum.Material.WoodPlanks,
		Parent = ctx.Model,
	})
	makePart({
		Name = "BedBlanket",
		Size = Vector3.new(4.5, 0.7, 5.2),
		CFrame = cf * CFrame.new(0, 1.65, 0.6),
		Color = blanketColor,
		Material = Enum.Material.Fabric,
		Parent = ctx.Model,
	})
	makePart({
		Name = "BedPillow",
		Size = Vector3.new(3.8, 0.55, 1.2),
		CFrame = cf * CFrame.new(0, 1.65, -2.5),
		Color = Color3.fromRGB(245, 245, 250),
		Material = Enum.Material.Fabric,
		Parent = ctx.Model,
	})
end

local function addBookshelf(ctx: BuildContext, localX: number, floorY: number, localZ: number, w: number, d: number)
	makePart({
		Name = "Bookshelf",
		Size = Vector3.new(w, 7.5, d),
		CFrame = ctx.HouseCFrame * CFrame.new(localX, floorY + 3.75, localZ),
		Color = Color3.fromRGB(95, 62, 42),
		Material = Enum.Material.WoodPlanks,
		Parent = ctx.Model,
	})
end

local function addToyCrates(ctx: BuildContext, localX: number, floorY: number, localZ: number, count: number)
	local colors = {
		Color3.fromRGB(215, 55, 65),
		Color3.fromRGB(55, 165, 95),
		Color3.fromRGB(240, 195, 65),
		Color3.fromRGB(70, 145, 215),
	}
	for i = 1, count do
		local ox = ((i - 1) % 2) * 2.4
		local oy = math.floor((i - 1) / 2) * 2.1
		makePart({
			Name = "ToyCrate_" .. tostring(i),
			Size = Vector3.new(2.0, 2.0, 2.0),
			CFrame = ctx.HouseCFrame * CFrame.new(localX + ox, floorY + 1.0 + oy, localZ),
			Color = colors[((i - 1) % #colors) + 1],
			Material = Enum.Material.SmoothPlastic,
			Parent = ctx.Model,
		})
	end
end

local function addSpawnSlot(ctx: BuildContext, localX: number, localY: number, localZ: number, yawRad: number, roomName: string, floorTag: Types.HouseFloorTag)
	local cf = (ctx.HouseCFrame * CFrame.new(localX, localY, localZ)) * CFrame.Angles(0, yawRad, 0)
	table.insert(ctx.SpawnSlots, {
		CFrame = cf,
		RoomName = roomName,
		Floor = floorTag,
	})
end

--[[
	Builds the front cobblestone walkway, HouseSign (with StatusLabel + HouseNumber attribute),
	and CompletionBeacon at roofPeakY + 4.
]]
local function buildHouseSignAndBeacon(
	ctx: BuildContext,
	houseIndex: number,
	porchDepth: number,
	signY: number,
	roofPeakY: number
): (BasePart, TextLabel, CFrame)
	local def = ctx.Def
	local halfD = def.FootprintDepth * 0.5
	local porchFrontZ = -halfD - porchDepth

	-- Cobblestone walkway from porch edge to street curb (z = -28)
	local walkLen = math.max(4, 28 - math.abs(porchFrontZ))
	makePart({
		Name = "Walkway",
		Size = Vector3.new(7.5, 0.25, walkLen),
		CFrame = ctx.HouseCFrame * CFrame.new(0, 0.14, porchFrontZ - walkLen * 0.5),
		Color = Color3.fromRGB(178, 184, 194),
		Material = Enum.Material.Cobblestone,
		Parent = ctx.Model,
	})

	-- Address & Status Signboard on front facade
	local signPart = makePart({
		Name = "HouseSign",
		Size = Vector3.new(18, 3.8, 0.8),
		CFrame = ctx.HouseCFrame * CFrame.new(0, signY, -halfD - 0.9),
		Color = Color3.fromRGB(25, 36, 54),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = ctx.Model,
	})
	signPart:SetAttribute("HouseNumber", houseIndex)

	local signGui = Instance.new("SurfaceGui")
	signGui.Face = Enum.NormalId.Front
	signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	signGui.PixelsPerStud = 30
	signGui.Parent = signPart

	local statusLabel = Instance.new("TextLabel")
	statusLabel.Name = "StatusLabel"
	statusLabel.Size = UDim2.fromScale(1, 1)
	statusLabel.BackgroundTransparency = 1
	statusLabel.Text = string.format("🏠 #%d %s • 0/%d", houseIndex, string.upper(def.DisplayName), def.NPCCount)
	statusLabel.TextColor3 = Color3.fromRGB(255, 224, 110)
	statusLabel.Font = Enum.Font.FredokaOne
	statusLabel.TextScaled = true
	statusLabel:SetAttribute("HouseNumber", houseIndex)
	statusLabel.Parent = signGui

	-- Completion Beacon hovering above roof peak
	local beacon = makePart({
		Name = "CompletionBeacon",
		Size = Vector3.new(4, 4, 4),
		CFrame = ctx.HouseCFrame * CFrame.new(0, roofPeakY + 4, -halfD + 4),
		Color = Color3.fromRGB(255, 175, 50),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = ctx.Model,
	})

	local frontDoorCFrame = ctx.HouseCFrame * CFrame.new(0, 3.0, porchFrontZ - 2.5)
	return beacon, statusLabel, frontDoorCFrame
end

--[[
	Builds a standard basement shell (floor at Y = -13.0, inset exterior walls -13.0 -> 0.0)
	that fits flush inside the (W-1) x (D-1) yard cutout with zero z-fighting.
]]
local function buildBasementShell(ctx: BuildContext)
	local halfW = (ctx.Def.FootprintWidth - 1) * 0.5
	local halfD = (ctx.Def.FootprintDepth - 1) * 0.5
	local inset = WALL_THICKNESS * 0.5

	-- Basement floor slab (top at -13.0)
	makeFloorSlab(ctx, -halfW, halfW, -halfD, halfD, BASEMENT_FLOOR_Y, BASEMENT_FLOOR_COLOR, Enum.Material.Concrete, "BasementFloor")

	-- Basement exterior walls (-13.0 -> 0.0)
	makeWallWithOpening(ctx, "X", -halfD + inset, -halfW, halfW, BASEMENT_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, BASEMENT_WALL_COLOR, Enum.Material.Cobblestone, {}, "BasementFrontWall")
	makeWallWithOpening(ctx, "X", halfD - inset, -halfW, halfW, BASEMENT_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, BASEMENT_WALL_COLOR, Enum.Material.Cobblestone, {}, "BasementBackWall")
	makeWallWithOpening(ctx, "Z", -halfW + inset, -halfD, halfD, BASEMENT_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, BASEMENT_WALL_COLOR, Enum.Material.Cobblestone, {}, "BasementLeftWall")
	makeWallWithOpening(ctx, "Z", halfW - inset, -halfD, halfD, BASEMENT_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, BASEMENT_WALL_COLOR, Enum.Material.Cobblestone, {}, "BasementRightWall")
end

--============================================================================
-- 8 Handcrafted House Archetype Builders
--============================================================================

-- 1. CozyRanch (42x30, 1F: Living Room, Kitchen, Bedroom; 2 NPCs; 3 doors)
local function buildCozyRanch(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 42 x 30
	local hw, hd = w * 0.5, d * 0.5 -- 21, 15
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 5

	-- Ground floor + candy-cane front porch
	makeFloorSlab(ctx, -hw, hw, -hd, hd, GROUND_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "GroundFloor")
	makeFloorSlab(ctx, -hw + 2, hw - 2, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, Color3.fromRGB(145, 100, 68), Enum.Material.WoodPlanks, "FrontPorch")
	-- Porch step
	makePart({
		Name = "PorchStep",
		Size = Vector3.new(10, 0.45, 1.5),
		CFrame = ctx.HouseCFrame * CFrame.new(-8, 0.225, -hd - porchDepth - 0.75),
		Color = Color3.fromRGB(130, 90, 60),
		Material = Enum.Material.WoodPlanks,
		Parent = ctx.Model,
	})
	-- Candy-cane striped porch pillars
	for _, px in ipairs({ -18, -13, -3, 18 }) do
		for stripe = 0, 5 do
			makePart({
				Name = "CandyPillar",
				Size = Vector3.new(1.1, 2.0, 1.1),
				CFrame = ctx.HouseCFrame * CFrame.new(px, GROUND_FLOOR_Y + 1.0 + stripe * 2.0, -hd - porchDepth + 0.8),
				Color = if stripe % 2 == 0 then Color3.fromRGB(220, 45, 50) else Color3.fromRGB(248, 248, 252),
				Parent = ctx.Model,
			})
		end
	end
	makePart({
		Name = "PorchAwning",
		Size = Vector3.new(w - 2, 0.9, porchDepth + 1.4),
		CFrame = ctx.HouseCFrame * CFrame.new(0, 13.4, -hd - porchDepth * 0.5),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})

	-- Exterior walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 13, Width = 6, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 6, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
		{ Offset = 13, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 4.5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -7, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
		{ Offset = 7, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "RightWall")

	-- Interior partitions: Living Room (x in [-21, 5]), Kitchen (x in [5, 21], z < 0), Bedroom (x in [5, 21], z > 0)
	makeWallWithOpening(ctx, "Z", 5, -hd + 0.5, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(238, 230, 215), Enum.Material.SmoothPlastic, {
		{ Offset = -7.5, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = DARK_WOOD_COLOR },
		{ Offset = 7.5, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = DARK_WOOD_COLOR },
	}, "CenterPartition")
	makeWallWithOpening(ctx, "X", 0, 5, hw - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(238, 230, 215), Enum.Material.SmoothPlastic, {}, "RightDivider")

	-- 3 Working Doors
	makeDoor(ctx, Vector3.new(-11.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, Color3.fromRGB(45, 130, 75), "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(5, GROUND_FLOOR_Y, -10.5), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "KitchenDoor", 95)
	makeDoor(ctx, Vector3.new(5, GROUND_FLOOR_Y, 4.5), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "BedroomDoor", 95)

	-- Roof, Chimney & Side Firewood + Trellis Roof Access
	local roofPeakY = 20.0
	makeGableRoof(ctx, -hw, hw, -hd, hd, 14.0, roofPeakY - 14.0, "X", acc)
	makeChimneyAndFireplace(ctx, Vector3.new(-hw + 1.0, GROUND_FLOOR_Y, 1), -math.pi * 0.5, roofPeakY)

	-- Side firewood stack + trellis ladder on left wall
	makePart({
		Name = "FirewoodStack",
		Size = Vector3.new(3.2, 3.0, 6.0),
		CFrame = ctx.HouseCFrame * CFrame.new(-hw - 1.6, 1.5, -10),
		Color = Color3.fromRGB(115, 76, 46),
		Material = Enum.Material.Wood,
		Parent = ctx.Model,
	})
	makeRoofAccessLadder(ctx, -hw - 1.1, -5.5, 0, 15.5, acc, "SideTrellisLadder")

	-- Room Lights
	makeRoomLight(ctx, -8, 14.0, 0, false, "LivingRoomLight")
	makeRoomLight(ctx, 13, 14.0, -7.5, false, "KitchenLight")
	makeRoomLight(ctx, 13, 14.0, 7.5, false, "BedroomLight")

	-- Interior Decor
	addChristmasTree(ctx, -16, GROUND_FLOOR_Y, 11)
	addRug(ctx, -7, GROUND_FLOOR_Y, 1, 10, 8, Color3.fromRGB(185, 45, 50))
	addCounter(ctx, 18.8, GROUND_FLOOR_Y, -7.5, 2.4, 11)
	addBed(ctx, 17, GROUND_FLOOR_Y, 11.2, 0, Color3.fromRGB(195, 55, 60))

	-- 2 NPC Spawn Slots
	addSpawnSlot(ctx, -6, GROUND_FLOOR_Y + 3.0, 5, 0, "Living Room", "Ground")
	addSpawnSlot(ctx, 12, GROUND_FLOOR_Y + 3.0, 6.5, math.pi * 0.5, "Bedroom", "Ground")

	return porchDepth, 12.2, roofPeakY
end

-- 2. GingerbreadCottage (36x34, 1F: Parlor, Bakery Kitchen, Sunroom; 2 NPCs; 3 doors)
local function buildGingerbreadCottage(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 36 x 34
	local hw, hd = w * 0.5, d * 0.5 -- 18, 17
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 4

	makeFloorSlab(ctx, -hw, hw, -hd, hd, GROUND_FLOOR_Y, Color3.fromRGB(150, 105, 68), Enum.Material.WoodPlanks, "GroundFloor")
	makeFloorSlab(ctx, -14, 2, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, acc, Enum.Material.SmoothPlastic, "FrostingStoop")

	-- Frosting corner icicle trim
	for _, cx in ipairs({ -hw, hw }) do
		for _, cz in ipairs({ -hd, hd }) do
			makePart({
				Name = "FrostingCorner",
				Size = Vector3.new(1.4, STORY_HEIGHT, 1.4),
				CFrame = ctx.HouseCFrame * CFrame.new(cx, GROUND_FLOOR_Y + STORY_HEIGHT * 0.5, cz),
				Color = acc,
				CanCollide = false,
				Parent = ctx.Model,
			})
		end
	end

	-- Exterior walls with round gingerbread windows
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Brick, {
		{ Offset = -8, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 10, Width = 6, SillY = 3.2, TopY = 9.2, Kind = "Window", FrameColor = acc, IsRound = true },
	}, "FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Brick, {
		{ Offset = -8, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc, IsRound = true },
		{ Offset = 10, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc, IsRound = true },
	}, "BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Brick, {
		{ Offset = -8, Width = 4.5, SillY = 3.8, TopY = 8.3, Kind = "Window", FrameColor = acc, IsRound = true },
	}, "LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Brick, {
		{ Offset = -8, Width = 7, SillY = 3.0, TopY = 9.5, Kind = "Window", FrameColor = acc },
		{ Offset = 8, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc, IsRound = true },
	}, "RightWall")

	-- Interior partitions: Parlor (x in [-18, 2]), Sunroom (x in [2, 18], z < 0), Bakery Kitchen (x in [2, 18], z > 0)
	makeWallWithOpening(ctx, "Z", 2, -hd + 0.5, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(245, 228, 205), Enum.Material.SmoothPlastic, {
		{ Offset = -8, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 8, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "CenterPartition")
	makeWallWithOpening(ctx, "X", 0, 2, hw - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(245, 228, 205), Enum.Material.SmoothPlastic, {}, "RightDivider")

	-- 3 Working Doors
	makeDoor(ctx, Vector3.new(-11.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, Color3.fromRGB(195, 55, 65), "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(2, GROUND_FLOOR_Y, -11), -math.pi * 0.5, 6, Color3.fromRGB(165, 95, 55), "SunroomDoor", 95)
	makeDoor(ctx, Vector3.new(2, GROUND_FLOOR_Y, 5), -math.pi * 0.5, 6, Color3.fromRGB(165, 95, 55), "BakeryDoor", 95)

	-- Roof, Chimney & Snowdrift Ramp + Ladder Roof Access
	local roofPeakY = 21.0
	makeGableRoof(ctx, -hw, hw, -hd, hd, 14.0, roofPeakY - 14.0, "X", acc)
	makeChimneyAndFireplace(ctx, Vector3.new(-hw + 1.0, GROUND_FLOOR_Y, 2), -math.pi * 0.5, roofPeakY)

	-- Gumdrop ridge decorations
	local gumdropColors = {
		Color3.fromRGB(235, 55, 75),
		Color3.fromRGB(55, 195, 95),
		Color3.fromRGB(255, 205, 55),
		Color3.fromRGB(75, 165, 245),
	}
	for i = -3, 3 do
		makePart({
			Name = "Gumdrop_" .. tostring(i),
			Size = Vector3.new(1.6, 1.6, 1.6),
			CFrame = ctx.HouseCFrame * CFrame.new(i * 4.5, roofPeakY + 0.8, 0),
			Color = gumdropColors[(math.abs(i) % #gumdropColors) + 1],
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = ctx.Model,
		})
	end

	-- Snowdrift ramp + ladder on left side
	makeWedge({
		Name = "SnowdriftRamp",
		Size = Vector3.new(4.5, 5.0, 10.0),
		CFrame = ctx.HouseCFrame * CFrame.new(-hw - 2.3, 2.5, -10.5),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})
	makeRoofAccessLadder(ctx, -hw - 1.1, -4.5, 4.0, 15.5, acc, "SnowdriftLadder")

	-- Room Lights
	makeRoomLight(ctx, -8, 14.0, 0, false, "ParlorLight")
	makeRoomLight(ctx, 10, 14.0, -8.5, false, "SunroomLight")
	makeRoomLight(ctx, 10, 14.0, 8.5, false, "BakeryLight")

	-- Interior Decor
	addChristmasTree(ctx, -14, GROUND_FLOOR_Y, 13)
	addRug(ctx, -7, GROUND_FLOOR_Y, -3, 9, 8, Color3.fromRGB(215, 75, 85))
	addCounter(ctx, 15.8, GROUND_FLOOR_Y, 8.5, 2.4, 11)
	addToyCrates(ctx, 13, GROUND_FLOOR_Y, -13, 3)

	-- 2 NPC Spawn Slots
	addSpawnSlot(ctx, -6, GROUND_FLOOR_Y + 3.0, -3, 0, "Parlor", "Ground")
	addSpawnSlot(ctx, 9.5, GROUND_FLOOR_Y + 3.0, 8.5, math.pi * 0.5, "Bakery Kitchen", "Ground")

	return porchDepth, 12.2, roofPeakY
end

-- 3. WorkshopGarage (44x34, 1F: Living Room, Side Toy Workshop/Garage, Den; 2 NPCs; 3 doors)
local function buildWorkshopGarage(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 44 x 34
	local hw, hd = w * 0.5, d * 0.5 -- 22, 17
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 4

	-- Main house floor + garage concrete floor
	makeFloorSlab(ctx, -hw, 6, -hd, hd, GROUND_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "HouseFloor")
	makeFloorSlab(ctx, 6, hw, -hd, hd, GROUND_FLOOR_Y, Color3.fromRGB(130, 136, 145), Enum.Material.Concrete, "GarageFloor")
	makeFloorSlab(ctx, -14, -2, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, Color3.fromRGB(135, 100, 72), Enum.Material.WoodPlanks, "FrontStoop")

	-- Exterior walls (Garage bay is x in [6, 22])
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = -16, Width = 4.5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "FrontWall")
	-- Decorative paneled Garage Door facade on front of garage wing
	makePart({
		Name = "GarageDoorFacade",
		Size = Vector3.new(12, 9.5, 0.35),
		CFrame = ctx.HouseCFrame * CFrame.new(14, GROUND_FLOOR_Y + 4.75, -hd - 0.15),
		Color = Color3.fromRGB(235, 232, 222),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = ctx.Model,
	})
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 6, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
		{ Offset = 14, Width = 5, SillY = 4.0, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 8, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -7, Width = 5, SillY = 4.0, TopY = 8.5, Kind = "Window", FrameColor = acc },
		{ Offset = 8, Width = 5, SillY = 4.0, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "RightWall")

	-- Interior partitions: Living Room (x in [-22, 6], z in [-17, 2]), Den (x in [-22, 6], z in [2, 17]), Toy Workshop/Garage (x in [6, 22])
	makeWallWithOpening(ctx, "Z", 6, -hd + 0.5, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(228, 224, 214), Enum.Material.SmoothPlastic, {
		{ Offset = -7, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "GaragePartition")
	makeWallWithOpening(ctx, "X", 2, -hw + 0.5, 6, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(228, 224, 214), Enum.Material.SmoothPlastic, {
		{ Offset = -8, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = DARK_WOOD_COLOR },
	}, "DenPartition")

	-- 3 Working Doors
	makeDoor(ctx, Vector3.new(-11.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, Color3.fromRGB(185, 50, 55), "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(-11, GROUND_FLOOR_Y, 2), 0, 6, DARK_WOOD_COLOR, "DenDoor", 95)
	makeDoor(ctx, Vector3.new(6, GROUND_FLOOR_Y, -10), -math.pi * 0.5, 6, Color3.fromRGB(95, 110, 125), "WorkshopDoor", 95)

	-- Roof: main gable over house [-22..6], flat garage roof [6..22] + garage ladder -> main roof
	local roofPeakY = 20.0
	makeGableRoof(ctx, -hw, 6, -hd, hd, 14.0, roofPeakY - 14.0, "X", acc)
	makePart({
		Name = "GarageFlatRoof",
		Size = Vector3.new(17.5, 1.0, d + 2.4),
		CFrame = ctx.HouseCFrame * CFrame.new(14.5, 14.5, 0),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})
	makeChimneyAndFireplace(ctx, Vector3.new(-hw + 1.0, GROUND_FLOOR_Y, -7), -math.pi * 0.5, roofPeakY)
	makeRoofAccessLadder(ctx, hw + 1.1, 0, 0, 16.0, acc, "GarageRoofLadder")

	-- Room Lights
	makeRoomLight(ctx, -8, 14.0, -7.5, false, "LivingLight")
	makeRoomLight(ctx, -8, 14.0, 9.5, false, "DenLight")
	makeRoomLight(ctx, 14, 14.0, -5, false, "WorkshopFrontLight")
	makeRoomLight(ctx, 14, 14.0, 9, false, "WorkshopBackLight")

	-- Interior Decor
	addChristmasTree(ctx, 1.5, GROUND_FLOOR_Y, -13)
	addCounter(ctx, 19.5, GROUND_FLOOR_Y, 5, 2.8, 14) -- Toymaker Workbench
	addToyCrates(ctx, 12, GROUND_FLOOR_Y, 12, 4)
	addBookshelf(ctx, -18, GROUND_FLOOR_Y, 15.2, 6, 1.8)
	addRug(ctx, -8, GROUND_FLOOR_Y, 9.5, 10, 7, Color3.fromRGB(45, 125, 85))

	-- 2 NPC Spawn Slots
	addSpawnSlot(ctx, 13.5, GROUND_FLOOR_Y + 3.0, -3, 0, "Toy Workshop", "Ground")
	addSpawnSlot(ctx, -8, GROUND_FLOOR_Y + 3.0, 9.5, 0, "Den", "Ground")

	return porchDepth, 12.2, roofPeakY
end

-- 4. SnowyColonial (38x34, 1F: Foyer/Living, Dining/Kitchen; 2F: Master Bedroom, Kids' Bunkroom; 3 NPCs; 4 doors)
local function buildSnowyColonial(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 38 x 34
	local hw, hd = w * 0.5, d * 0.5 -- 19, 17
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 4

	-- 1F Floor + Front Portico + Rear Deck
	makeFloorSlab(ctx, -hw, hw, -hd, hd, GROUND_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "GroundFloor")
	makeFloorSlab(ctx, -10, 2, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, acc, Enum.Material.SmoothPlastic, "FrontPortico")
	makeFloorSlab(ctx, -10, 16, hd, hd + 6, GROUND_FLOOR_Y - 0.1, Color3.fromRGB(135, 98, 66), Enum.Material.WoodPlanks, "RearDeck")
	makeRailingSegment(ctx, Vector3.new(-10, GROUND_FLOOR_Y, hd + 5.8), Vector3.new(16, GROUND_FLOOR_Y, hd + 5.8), acc, "RearDeckRail")

	-- Portico pillars
	for _, px in ipairs({ -9.2, 1.2 }) do
		makePart({
			Name = "PorticoPillar",
			Size = Vector3.new(1.0, STORY_HEIGHT, 1.0),
			CFrame = ctx.HouseCFrame * CFrame.new(px, GROUND_FLOOR_Y + STORY_HEIGHT * 0.5, -hd - porchDepth + 0.6),
			Color = acc,
			Parent = ctx.Model,
		})
	end

	-- 1F Exterior walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -4, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = -13, Width = 4.5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
		{ Offset = 11.5, Width = 6, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "1F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 11.5, Width = 6, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "1F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 0, Width = 5, SillY = 4.5, TopY = 9.5, Kind = "Window", FrameColor = acc },
	}, "1F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -7, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
		{ Offset = 7, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "1F_RightWall")

	-- 1F Partition: Foyer/Living (x in [-19, 4]), Dining/Kitchen (x in [4, 19])
	makeWallWithOpening(ctx, "Z", 4, -hd + 0.5, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(238, 240, 244), Enum.Material.SmoothPlastic, {
		{ Offset = -6, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "1F_Divider")

	-- Staircase (1F -> 2F) along left wall: x in [-18, -12], z in [-8, 8]
	makeStaircase(ctx, Vector3.new(-15, GROUND_FLOOR_Y, -8), 0, DARK_WOOD_COLOR, acc, "ColonialStairs")

	-- 2F Floor with exact 6 x 16 stairwell cutout (x in [-18, -12], z in [-8, 8])
	makeFloorWithCutout(ctx, -hw, hw, -hd, hd, -18, -12, -8, 8, UPPER_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "UpperFloor")
	makeRailingSegment(ctx, Vector3.new(-12, UPPER_FLOOR_Y, -8), Vector3.new(-12, UPPER_FLOOR_Y, 8), acc, "StairwellRailSide")
	makeRailingSegment(ctx, Vector3.new(-18, UPPER_FLOOR_Y, -8), Vector3.new(-12, UPPER_FLOOR_Y, -8), acc, "StairwellRailFront")

	-- 2F Exterior walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -5, Width = 5.5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
		{ Offset = 10.5, Width = 5.5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "2F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 10.5, Width = 5.5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "2F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {}, "2F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -5, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
		{ Offset = 7, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "2F_RightWall")

	-- 2F Partitions: Master Bedroom (x in [2, 19]), Kids' Bunkroom (x in [-11, 2], z in [-17, 4])
	makeWallWithOpening(ctx, "Z", 2, -hd + 0.5, hd - 0.5, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(238, 240, 244), Enum.Material.SmoothPlastic, {
		{ Offset = 12, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "2F_MasterWall")
	makeWallWithOpening(ctx, "Z", -11, -hd + 0.5, 4, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(238, 240, 244), Enum.Material.SmoothPlastic, {}, "2F_BunkLeftWall")
	makeWallWithOpening(ctx, "X", 4, -11, 2, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(238, 240, 244), Enum.Material.SmoothPlastic, {
		{ Offset = -4.5, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "2F_BunkFrontWall")

	-- 4 Working Doors
	makeDoor(ctx, Vector3.new(-7.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, Color3.fromRGB(175, 45, 55), "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(4, GROUND_FLOOR_Y, -9), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "DiningDoor", 95)
	makeDoor(ctx, Vector3.new(2, UPPER_FLOOR_Y, 9), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "MasterBedroomDoor", 95)
	makeDoor(ctx, Vector3.new(-7.5, UPPER_FLOOR_Y, 4), 0, 6, DARK_WOOD_COLOR, "KidsBunkroomDoor", 95)

	-- Roof, Chimney & Rear Deck Exterior Ladder to Roof
	local roofPeakY = 34.0
	makeGableRoof(ctx, -hw, hw, -hd, hd, 28.0, roofPeakY - 28.0, "X", acc)
	makeChimneyAndFireplace(ctx, Vector3.new(-3, GROUND_FLOOR_Y, hd - 1.0), 0, roofPeakY)
	makeRoofAccessLadder(ctx, 11, hd + 1.1, GROUND_FLOOR_Y, 29.5, acc, "RearRoofLadder")

	-- Lights (every room + stairwell)
	makeRoomLight(ctx, -4, 14.0, -4, false, "FoyerLight")
	makeRoomLight(ctx, 11.5, 14.0, 0, false, "DiningKitchenLight")
	makeRoomLight(ctx, -15, 28.0, 0, false, "StairwellLight")
	makeRoomLight(ctx, -4.5, 28.0, -6, false, "BunkroomLight")
	makeRoomLight(ctx, 10.5, 28.0, 0, false, "MasterLight")

	-- Decor
	addChristmasTree(ctx, 0, GROUND_FLOOR_Y, -12)
	addCounter(ctx, 16.8, GROUND_FLOOR_Y, 8, 2.4, 12)
	addBed(ctx, 14.5, UPPER_FLOOR_Y, -12, 0, Color3.fromRGB(65, 110, 175))
	addBed(ctx, -7.5, UPPER_FLOOR_Y, -13, math.pi * 0.5, Color3.fromRGB(215, 65, 70))

	-- 3 NPC Spawn Slots
	addSpawnSlot(ctx, 11.5, GROUND_FLOOR_Y + 3.0, -4, 0, "Dining & Kitchen", "Ground")
	addSpawnSlot(ctx, 10.5, UPPER_FLOOR_Y + 3.0, -2, math.pi, "Master Bedroom", "Upper")
	addSpawnSlot(ctx, -4.5, UPPER_FLOOR_Y + 3.0, -6, math.pi, "Kids' Bunkroom", "Upper")

	return porchDepth, 15.2, roofPeakY
end

-- 5. AFrameCabin (36x38, 1F: Great Room, Hearth Kitchen; 2F: Open Loft Balcony, Back Bedroom; 3 NPCs; 3 doors)
local function buildAFrameCabin(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 36 x 38
	local hw, hd = w * 0.5, d * 0.5 -- 18, 19
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 5

	-- 1F Floor + Timber Front Deck
	makeFloorSlab(ctx, -hw, hw, -hd, hd, GROUND_FLOOR_Y, Color3.fromRGB(138, 95, 58), Enum.Material.WoodPlanks, "GroundFloor")
	makeFloorSlab(ctx, -hw + 2, hw - 2, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, DARK_WOOD_COLOR, Enum.Material.WoodPlanks, "CabinDeck")

	-- 1F Exterior Walls (Front features dramatic tall glass panels)
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {
		{ Offset = -4, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 8, Width = 8, SillY = 2.5, TopY = 11.5, Kind = "Window", FrameColor = acc },
	}, "1F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {
		{ Offset = -6, Width = 6, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "1F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {
		{ Offset = 11, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "1F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {
		{ Offset = 11, Width = 5, SillY = 3.5, TopY = 8.5, Kind = "Window", FrameColor = acc },
	}, "1F_RightWall")

	-- 1F Partition: Great Room (front, z in [-19, 4]), Hearth Kitchen (back, z in [4, 19])
	makeWallWithOpening(ctx, "X", 4, -hw + 0.5, 10, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(175, 125, 82), Enum.Material.WoodPlanks, {
		{ Offset = -4, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "1F_KitchenWall")

	-- Staircase (1F -> 2F) along right wall: x in [11, 17], z in [-8, 8]
	makeStaircase(ctx, Vector3.new(14, GROUND_FLOOR_Y, -8), 0, DARK_WOOD_COLOR, acc, "AFrameStairs")

	-- 2F Loft Floor: open double-height over front z in [-19, -6]; floor spans z in [-6, 19] with stairwell cutout at x in [11, 17], z in [-6, 8]
	makeFloorWithCutout(ctx, -hw, hw, -6, hd, 11, 17, -6, 8, UPPER_FLOOR_Y, Color3.fromRGB(152, 108, 68), Enum.Material.WoodPlanks, "LoftFloor")
	-- Loft balcony railing overlooking Great Room + stairwell railing
	makeRailingSegment(ctx, Vector3.new(-hw + 1, UPPER_FLOOR_Y, -5.8), Vector3.new(11, UPPER_FLOOR_Y, -5.8), acc, "LoftOverlookRail")
	makeRailingSegment(ctx, Vector3.new(11, UPPER_FLOOR_Y, -5.8), Vector3.new(11, UPPER_FLOOR_Y, 8), acc, "LoftStairRail")

	-- 2F Exterior Walls (Front is tall glass gable wall!)
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {
		{ Offset = 0, Width = 22, SillY = 1.0, TopY = 11.5, Kind = "Window", FrameColor = acc },
	}, "2F_GlassGableFront")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {
		{ Offset = -6, Width = 6, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "2F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {}, "2F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.Wood, {}, "2F_RightWall")

	-- 2F Back Bedroom partition: x in [-18, 4], z in [6, 19]
	makeWallWithOpening(ctx, "X", 6, -hw + 0.5, 4, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(175, 125, 82), Enum.Material.WoodPlanks, {}, "2F_BedFrontWall")
	makeWallWithOpening(ctx, "Z", 4, 6, hd - 0.5, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(175, 125, 82), Enum.Material.WoodPlanks, {
		{ Offset = 12.5, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "2F_BedSideWall")

	-- 3 Working Doors
	makeDoor(ctx, Vector3.new(-7.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, acc, "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(-7, GROUND_FLOOR_Y, 4), 0, 6, DARK_WOOD_COLOR, "KitchenDoor", 95)
	makeDoor(ctx, Vector3.new(4, UPPER_FLOOR_Y, 9.5), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "BackBedroomDoor", 95)

	-- Steep A-Frame Roof + Exterior Sloped Timber Flanks + Chimney + Left Roof Trellis Ladder
	local roofPeakY = 38.0
	makeGableRoof(ctx, -hw, hw, -hd, hd, 28.0, roofPeakY - 28.0, "Z", acc)
	-- Iconic A-frame decorative side timber buttresses
	for _, sideSign in ipairs({ -1, 1 }) do
		for _, bz in ipairs({ -hd + 1, 0, hd - 1 }) do
			local pBot = (ctx.HouseCFrame * CFrame.new(sideSign * (hw + 3.5), 0.5, bz)).Position
			local pTop = (ctx.HouseCFrame * CFrame.new(sideSign * (hw + 0.5), 28.5, bz)).Position
			makeBeamBetween(pBot, pTop, Vector2.new(0.85, 0.85), acc, Enum.Material.Wood, false, "AFrameBeam", ctx.Model)
		end
	end
	makeChimneyAndFireplace(ctx, Vector3.new(-hw + 1.0, GROUND_FLOOR_Y, -8), -math.pi * 0.5, roofPeakY)
	makeRoofAccessLadder(ctx, -hw - 1.2, 2, 0, 29.5, acc, "AFrameTrellisLadder")

	-- Lights
	makeRoomLight(ctx, -4, 14.0, -8, false, "GreatRoomLight")
	makeRoomLight(ctx, -5, 14.0, 11.5, false, "KitchenLight")
	makeRoomLight(ctx, 14, 28.0, 0, false, "StairwellLight")
	makeRoomLight(ctx, -4, 28.0, 0, false, "LoftBalconyLight")
	makeRoomLight(ctx, -7, 28.0, 12.5, false, "BackBedroomLight")

	-- Decor
	addChristmasTree(ctx, -12, GROUND_FLOOR_Y, -14)
	addCounter(ctx, -15.5, GROUND_FLOOR_Y, 12, 2.4, 10)
	addRug(ctx, -3, GROUND_FLOOR_Y, -7, 10, 8, Color3.fromRGB(185, 50, 50))
	addBed(ctx, -13, UPPER_FLOOR_Y, 14, math.pi * 0.5, Color3.fromRGB(205, 60, 60))

	-- 3 NPC Spawn Slots
	addSpawnSlot(ctx, -2, GROUND_FLOOR_Y + 3.0, -7, 0, "Great Room", "Ground")
	addSpawnSlot(ctx, -5, GROUND_FLOOR_Y + 3.0, 11.5, 0, "Hearth Kitchen", "Ground")
	addSpawnSlot(ctx, -6, UPPER_FLOOR_Y + 3.0, 0, 0, "Open Loft Balcony", "Upper")

	return porchDepth, 15.0, roofPeakY
end

-- 6. VictorianManor (42x36, 1F: Grand Parlor, Library; 2F: Study, Corner Tower Room; 3 NPCs; 4 doors)
local function buildVictorianManor(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 42 x 36
	local hw, hd = w * 0.5, d * 0.5 -- 21, 18
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 5

	-- 1F Floor + Wrap-Around Porch (front + left side)
	makeFloorSlab(ctx, -hw, hw, -hd, hd, GROUND_FLOOR_Y, Color3.fromRGB(130, 92, 62), Enum.Material.WoodPlanks, "GroundFloor")
	makeFloorSlab(ctx, -hw - 4, hw, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, DARK_WOOD_COLOR, Enum.Material.WoodPlanks, "WrapPorchFront")
	makeFloorSlab(ctx, -hw - 4, -hw, -hd, 6, GROUND_FLOOR_Y - 0.1, DARK_WOOD_COLOR, Enum.Material.WoodPlanks, "WrapPorchLeft")
	-- Porch roof & ornate gold pillars
	makePart({
		Name = "WrapPorchRoofFront",
		Size = Vector3.new(w + 5, 0.9, porchDepth + 1.2),
		CFrame = ctx.HouseCFrame * CFrame.new(-2, 14.0, -hd - porchDepth * 0.5),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})
	makePart({
		Name = "WrapPorchRoofLeft",
		Size = Vector3.new(4.8, 0.9, 25),
		CFrame = ctx.HouseCFrame * CFrame.new(-hw - 2.2, 14.0, -6),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})
	for _, px in ipairs({ -hw - 3.2, -12, 4, hw - 1 }) do
		makePart({
			Name = "VictorianPillar",
			Size = Vector3.new(0.9, STORY_HEIGHT, 0.9),
			CFrame = ctx.HouseCFrame * CFrame.new(px, GROUND_FLOOR_Y + STORY_HEIGHT * 0.5, -hd - porchDepth + 0.7),
			Color = acc,
			Parent = ctx.Model,
		})
	end

	-- 1F Exterior Walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -4, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 13.5, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 13, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -12, Width = 5, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 5, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
		{ Offset = 8, Width = 5, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_RightWall")

	-- 1F Partition: Grand Parlor (x in [-21, 5]), Library (x in [5, 21])
	makeWallWithOpening(ctx, "Z", 5, -hd + 0.5, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(235, 224, 238), Enum.Material.SmoothPlastic, {
		{ Offset = -6, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "1F_LibraryWall")

	-- Staircase (1F -> 2F): x in [-19, -13], z in [-8, 8]
	makeStaircase(ctx, Vector3.new(-16, GROUND_FLOOR_Y, -8), 0, DARK_WOOD_COLOR, acc, "VictorianStairs")

	-- 2F Floor with exact 6 x 16 cutout (x in [-19, -13], z in [-8, 8])
	makeFloorWithCutout(ctx, -hw, hw, -hd, hd, -19, -13, -8, 8, UPPER_FLOOR_Y, Color3.fromRGB(135, 96, 66), Enum.Material.WoodPlanks, "UpperFloor")
	makeRailingSegment(ctx, Vector3.new(-13, UPPER_FLOOR_Y, -8), Vector3.new(-13, UPPER_FLOOR_Y, 8), acc, "VictorianStairRailSide")
	makeRailingSegment(ctx, Vector3.new(-19, UPPER_FLOOR_Y, -8), Vector3.new(-13, UPPER_FLOOR_Y, -8), acc, "VictorianStairRailFront")

	-- 2F Exterior Walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -3, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
		{ Offset = 13.5, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "2F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 5, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "2F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {}, "2F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -8, Width = 5.5, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "2F_RightWall")

	-- 2F Partitions: Study (x in [-11, 6], z in [-18, 6]), Corner Tower Room (x in [6, 21], z in [-18, 6])
	makeWallWithOpening(ctx, "Z", -11, -hd + 0.5, 6, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(235, 224, 238), Enum.Material.SmoothPlastic, {}, "2F_StudyLeft")
	makeWallWithOpening(ctx, "Z", 6, -hd + 0.5, 6, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(235, 224, 238), Enum.Material.SmoothPlastic, {}, "2F_TowerDivider")
	makeWallWithOpening(ctx, "X", 6, -11, hw - 0.5, UPPER_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(235, 224, 238), Enum.Material.SmoothPlastic, {
		{ Offset = -3, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 13.5, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "2F_HallWall")

	-- 4 Working Doors
	makeDoor(ctx, Vector3.new(-7.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, Color3.fromRGB(95, 45, 115), "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(5, GROUND_FLOOR_Y, -9), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "LibraryDoor", 95)
	makeDoor(ctx, Vector3.new(-6, UPPER_FLOOR_Y, 6), 0, 6, DARK_WOOD_COLOR, "StudyDoor", 95)
	makeDoor(ctx, Vector3.new(10.5, UPPER_FLOOR_Y, 6), 0, 6, DARK_WOOD_COLOR, "TowerRoomDoor", 95)

	-- Victorian Gable Roof + Corner Turret Roof
	local roofPeakY = 38.0
	makeGableRoof(ctx, -hw, hw, -hd, hd, 28.0, 7.0, "X", acc)
	-- Pointed Turret Roof over front-right corner (x = 14.5, z = -12)
	makePart({
		Name = "TurretBase",
		Size = Vector3.new(11, 3.0, 11),
		CFrame = ctx.HouseCFrame * CFrame.new(15, 29.5, -12),
		Color = ext,
		Parent = ctx.Model,
	})
	for tier = 1, 4 do
		local sz = 11.8 - (tier - 1) * 2.4
		makePart({
			Name = "TurretCone_" .. tostring(tier),
			Size = Vector3.new(sz, 1.8, sz),
			CFrame = ctx.HouseCFrame * CFrame.new(15, 31.4 + (tier - 1) * 1.7, -12),
			Color = if tier % 2 == 0 then acc else SNOW_COLOR,
			Material = Enum.Material.Snow,
			Parent = ctx.Model,
		})
	end

	makeChimneyAndFireplace(ctx, Vector3.new(-3, GROUND_FLOOR_Y, hd - 1.0), 0, 35.0)

	-- Roof Access: porch column trellis -> porch roof -> upper ladder to main roof
	makeRoofAccessLadder(ctx, -hw - 3.6, -hd - porchDepth + 1.0, 0, 15.0, acc, "PorchTrellisLadder")
	makeRoofAccessLadder(ctx, -hw - 1.1, -6, 14.0, 29.5, acc, "UpperVictorianLadder")

	-- Lights
	makeRoomLight(ctx, -5, 14.0, 0, false, "ParlorLight")
	makeRoomLight(ctx, 13, 14.0, 0, false, "LibraryLight")
	makeRoomLight(ctx, -16, 28.0, 0, false, "StairwellLight")
	makeRoomLight(ctx, -3, 28.0, -6, false, "StudyLight")
	makeRoomLight(ctx, 13.5, 28.0, -6, false, "TowerRoomLight")
	makeRoomLight(ctx, 0, 28.0, 12, false, "UpperHallLight")

	-- Decor (keep bookshelves clear of 1F right-wall windows at z = -8 and z = +8)
	addChristmasTree(ctx, -12, GROUND_FLOOR_Y, -13)
	addCounter(ctx, -4, GROUND_FLOOR_Y, 15.2, 8, 2.2)
	addBookshelf(ctx, 19.3, GROUND_FLOOR_Y, 0, 1.8, 7)
	addBookshelf(ctx, 6.4, GROUND_FLOOR_Y, 7, 1.8, 9)
	addBookshelf(ctx, -9.2, UPPER_FLOOR_Y, -10, 1.8, 8)
	addRug(ctx, -3, UPPER_FLOOR_Y, -6, 8, 8, Color3.fromRGB(145, 60, 135))

	-- 3 NPC Spawn Slots
	addSpawnSlot(ctx, 12.5, GROUND_FLOOR_Y + 3.0, -4, 0, "Library", "Ground")
	addSpawnSlot(ctx, -3, UPPER_FLOOR_Y + 3.0, -6, math.pi, "Study", "Upper")
	addSpawnSlot(ctx, 13.5, UPPER_FLOOR_Y + 3.0, -6, math.pi, "Corner Tower Room", "Upper")

	return porchDepth, 16.0, roofPeakY
end

-- 7. SplitLevelCellar (38x34, 1F: Living Room, Kitchen; Basement: Rec Room, Furnace Cellar; 3 NPCs; 4 doors)
local function buildSplitLevelCellar(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 38 x 34
	local hw, hd = w * 0.5, d * 0.5 -- 19, 17
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 4

	-- Basement shell (-13.0 -> 0.0)
	buildBasementShell(ctx)

	-- Basement partition: Rec Room (x in [-18.5, 2]), Furnace Cellar (x in [2, 18.5])
	makeWallWithOpening(ctx, "Z", 2, -hd + 1.0, hd - 1.0, BASEMENT_FLOOR_Y, STORY_HEIGHT, 0.8, BASEMENT_WALL_COLOR, Enum.Material.Concrete, {
		{ Offset = -5, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "BasementPartition")

	-- Basement -> 1F Staircase along left wall: x in [-17, -11], z in [-8, 8]
	makeStaircase(ctx, Vector3.new(-14, BASEMENT_FLOOR_Y, -8), 0, DARK_WOOD_COLOR, acc, "CellarStairs")

	-- Ground floor slab with exact 6 x 16 stairwell cutout (x in [-17, -11], z in [-8, 8])
	makeFloorWithCutout(ctx, -hw, hw, -hd, hd, -17, -11, -8, 8, GROUND_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "GroundFloor")
	makeRailingSegment(ctx, Vector3.new(-11, GROUND_FLOOR_Y, -8), Vector3.new(-11, GROUND_FLOOR_Y, 8), acc, "CellarRailSide")
	makeRailingSegment(ctx, Vector3.new(-17, GROUND_FLOOR_Y, -8), Vector3.new(-11, GROUND_FLOOR_Y, -8), acc, "CellarRailFront")

	-- Front stoop + stone foundation trim band around exterior base
	makeFloorSlab(ctx, -10, 4, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, acc, Enum.Material.Cobblestone, "StoneStoop")
	makePart({
		Name = "StoneFoundationFront",
		Size = Vector3.new(w + 0.6, 2.2, 0.4),
		CFrame = ctx.HouseCFrame * CFrame.new(0, 1.1, -hd - 0.2),
		Color = acc,
		Material = Enum.Material.Cobblestone,
		CanCollide = false,
		Parent = ctx.Model,
	})

	-- 1F Exterior Walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -3, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = 11, Width = 6, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "1F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 11, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "1F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = 0, Width = 5, SillY = 4.0, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.WoodPlanks, {
		{ Offset = -7, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "1F_RightWall")

	-- 1F Partition: Living Room (x in [-19, 3]), Kitchen (x in [3, 19])
	makeWallWithOpening(ctx, "Z", 3, -hd + 0.5, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(230, 236, 240), Enum.Material.SmoothPlastic, {
		{ Offset = -6, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "1F_KitchenPartition")

	-- 4 Working Doors
	makeDoor(ctx, Vector3.new(-6.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, acc, "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(3, GROUND_FLOOR_Y, -9), -math.pi * 0.5, 6, DARK_WOOD_COLOR, "KitchenDoor", 95)
	makeDoor(ctx, Vector3.new(8, GROUND_FLOOR_Y, hd - 0.5), 0, 6, acc, "BackDoor", 95)
	makeDoor(ctx, Vector3.new(2, BASEMENT_FLOOR_Y, -8), -math.pi * 0.5, 6, Color3.fromRGB(95, 102, 112), "FurnaceCellarDoor", 95)

	-- Roof, Chimney & Side Shed + Ladder Roof Access
	local roofPeakY = 20.5
	makeGableRoof(ctx, -hw, hw, -hd, hd, 14.0, roofPeakY - 14.0, "X", acc)
	makeChimneyAndFireplace(ctx, Vector3.new(-3, GROUND_FLOOR_Y, hd - 1.0), 0, roofPeakY)

	-- Side Storage Shed on right exterior + 2-stage ladders to roof
	makePart({
		Name = "SideShedBody",
		Size = Vector3.new(6, 8, 12),
		CFrame = ctx.HouseCFrame * CFrame.new(hw + 3, 4.0, 2),
		Color = acc,
		Material = Enum.Material.WoodPlanks,
		Parent = ctx.Model,
	})
	makePart({
		Name = "SideShedRoof",
		Size = Vector3.new(6.8, 0.7, 12.8),
		CFrame = ctx.HouseCFrame * CFrame.new(hw + 3, 8.35, 2),
		Color = SNOW_COLOR,
		Material = Enum.Material.Snow,
		Parent = ctx.Model,
	})
	makeRoofAccessLadder(ctx, hw + 6.5, 2, 0, 9.0, DARK_WOOD_COLOR, "ShedLowerLadder")
	makeRoofAccessLadder(ctx, hw + 1.1, 2, 8.0, 15.5, DARK_WOOD_COLOR, "ShedUpperLadder")

	-- Lights (1F + stairwell + cozy amber basement)
	makeRoomLight(ctx, -4, 14.0, 0, false, "LivingLight")
	makeRoomLight(ctx, 11, 14.0, 0, false, "KitchenLight")
	makeRoomLight(ctx, -14, 14.0, 0, false, "StairwellLight")
	makeRoomLight(ctx, -5, 0.0, 4, true, "RecRoomLight")
	makeRoomLight(ctx, 10, 0.0, 2, true, "FurnaceCellarLight")

	-- Decor
	addChristmasTree(ctx, -13, GROUND_FLOOR_Y, -13)
	addCounter(ctx, 16.8, GROUND_FLOOR_Y, -6, 2.4, 10)
	-- Basement Furnace & glowing coals
	makePart({
		Name = "BasementFurnace",
		Size = Vector3.new(4.2, 6.5, 4.2),
		CFrame = ctx.HouseCFrame * CFrame.new(15.2, BASEMENT_FLOOR_Y + 3.25, -11),
		Color = Color3.fromRGB(68, 72, 80),
		Material = Enum.Material.Metal,
		Parent = ctx.Model,
	})
	makePart({
		Name = "FurnaceGlow",
		Size = Vector3.new(0.3, 1.8, 2.0),
		CFrame = ctx.HouseCFrame * CFrame.new(13.0, BASEMENT_FLOOR_Y + 2.5, -11),
		Color = Color3.fromRGB(255, 110, 30),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = ctx.Model,
	})
	addRug(ctx, -4, BASEMENT_FLOOR_Y, 5, 9, 8, Color3.fromRGB(65, 115, 145))

	-- 3 NPC Spawn Slots
	addSpawnSlot(ctx, 11, GROUND_FLOOR_Y + 3.0, -3, 0, "Kitchen", "Ground")
	addSpawnSlot(ctx, -4, BASEMENT_FLOOR_Y + 3.0, 5, 0, "Rec Room", "Basement")
	addSpawnSlot(ctx, 10, BASEMENT_FLOOR_Y + 3.0, 4, math.pi * 0.5, "Furnace Cellar", "Basement")

	return porchDepth, 12.2, roofPeakY
end

-- 8. SuburbanFrostVilla (40x34, 1F: Living Room, Kitchen; 2F: Upstairs Suite; Basement: Secret Toy Vault; 3 NPCs; 4 doors)
local function buildSuburbanFrostVilla(ctx: BuildContext): (number, number, number)
	local w, d = ctx.Def.FootprintWidth, ctx.Def.FootprintDepth -- 40 x 34
	local hw, hd = w * 0.5, d * 0.5 -- 20, 17
	local ext, acc = ctx.Def.ExteriorColor, ctx.Def.AccentColor
	local porchDepth = 5

	-- Basement shell (-13.0 -> 0.0)
	buildBasementShell(ctx)

	-- Basement Secret Toy Vault partition (x = 0)
	makeWallWithOpening(ctx, "Z", 0, -hd + 1.0, hd - 1.0, BASEMENT_FLOOR_Y, STORY_HEIGHT, 1.0, Color3.fromRGB(92, 98, 112), Enum.Material.Metal, {
		{ Offset = 0, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = Color3.fromRGB(235, 195, 75) },
	}, "ToyVaultWall")

	-- Basement -> 1F Staircase along left wall: x in [-18, -12], z in [-8, 8]
	makeStaircase(ctx, Vector3.new(-15, BASEMENT_FLOOR_Y, -8), 0, DARK_WOOD_COLOR, acc, "VillaBasementStairs")

	-- Ground floor slab with exact 6 x 16 cutout for basement stairs (x in [-18, -12], z in [-8, 8])
	makeFloorWithCutout(ctx, -hw, hw, -hd, hd, -18, -12, -8, 8, GROUND_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "GroundFloor")
	makeRailingSegment(ctx, Vector3.new(-12, GROUND_FLOOR_Y, -8), Vector3.new(-12, GROUND_FLOOR_Y, 8), acc, "BasementRailSide")
	makeRailingSegment(ctx, Vector3.new(-18, GROUND_FLOOR_Y, -8), Vector3.new(-12, GROUND_FLOOR_Y, -8), acc, "BasementRailFront")

	-- Front Grand Portico + Back Patio
	makeFloorSlab(ctx, -10, 4, -hd - porchDepth, -hd, GROUND_FLOOR_Y - 0.1, Color3.fromRGB(225, 222, 215), Enum.Material.Marble, "VillaPortico")
	makeFloorSlab(ctx, -12, 12, hd, hd + 6, GROUND_FLOOR_Y - 0.1, Color3.fromRGB(195, 192, 188), Enum.Material.Cobblestone, "BackPatio")
	for _, px in ipairs({ -9.2, 3.2 }) do
		makePart({
			Name = "VillaPillar",
			Size = Vector3.new(1.1, STORY_HEIGHT, 1.1),
			CFrame = ctx.HouseCFrame * CFrame.new(px, GROUND_FLOOR_Y + STORY_HEIGHT * 0.5, -hd - porchDepth + 0.8),
			Color = Color3.fromRGB(245, 242, 236),
			Parent = ctx.Model,
		})
	end

	-- 1F Exterior Walls
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = -3, Width = 7, TopY = 9.5, Kind = "Door", FrameColor = acc },
		{ Offset = -14, Width = 5, SillY = 3.5, TopY = 8.8, Kind = "Window", FrameColor = acc },
	}, "1F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = 0, Width = 8, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = 0, Width = 5, SillY = 4.0, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, GROUND_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = 0, Width = 5, SillY = 4.0, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "1F_RightWall")

	-- 1F Partition: Living Room (front, z in [-17, 2]), Kitchen (back, z in [2, 17], x in [-11, 11])
	makeWallWithOpening(ctx, "X", 2, -11, 11, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(242, 236, 224), Enum.Material.SmoothPlastic, {
		{ Offset = 0, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "1F_KitchenWall")
	makeWallWithOpening(ctx, "Z", -11, 2, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(242, 236, 224), Enum.Material.SmoothPlastic, {
		{ Offset = 12, Width = 6, TopY = 10.0, Kind = "Arch", FrameColor = acc },
	}, "1F_KitchenLeftWall")
	makeWallWithOpening(ctx, "Z", 11, 2, hd - 0.5, GROUND_FLOOR_Y, STORY_HEIGHT, 0.8, Color3.fromRGB(242, 236, 224), Enum.Material.SmoothPlastic, {
		{ Offset = 12, Width = 6, TopY = 10.0, Kind = "Arch", FrameColor = acc },
	}, "1F_KitchenRightWall")

	-- 1F -> 2F Staircase along right wall: x in [12, 18], z in [-8, 8]
	makeStaircase(ctx, Vector3.new(15, GROUND_FLOOR_Y, -8), 0, DARK_WOOD_COLOR, acc, "VillaUpperStairs")

	-- 2F Floor with exact 6 x 16 cutout for upper stairs (x in [12, 18], z in [-8, 8]) + 2F Back Balcony
	makeFloorWithCutout(ctx, -hw, hw, -hd, hd, 12, 18, -8, 8, UPPER_FLOOR_Y, WOOD_FLOOR_COLOR, Enum.Material.WoodPlanks, "UpperFloor")
	makeRailingSegment(ctx, Vector3.new(12, UPPER_FLOOR_Y, -8), Vector3.new(12, UPPER_FLOOR_Y, 8), acc, "UpperRailSide")
	makeRailingSegment(ctx, Vector3.new(12, UPPER_FLOOR_Y, -8), Vector3.new(18, UPPER_FLOOR_Y, -8), acc, "UpperRailFront")

	-- 2F Back Balcony (z in [17, 23], x in [-10, 10])
	makeFloorSlab(ctx, -10, 10, hd, hd + 6, UPPER_FLOOR_Y, DARK_WOOD_COLOR, Enum.Material.WoodPlanks, "UpperBalcony")
	makeRailingSegment(ctx, Vector3.new(-10, UPPER_FLOOR_Y, hd + 5.8), Vector3.new(-6, UPPER_FLOOR_Y, hd + 5.8), acc, "BalconyRailBackLeft")
	makeRailingSegment(ctx, Vector3.new(-3, UPPER_FLOOR_Y, hd + 5.8), Vector3.new(10, UPPER_FLOOR_Y, hd + 5.8), acc, "BalconyRailBackRight")
	makeRailingSegment(ctx, Vector3.new(-10, UPPER_FLOOR_Y, hd), Vector3.new(-10, UPPER_FLOOR_Y, hd + 5.8), acc, "BalconyRailLeft")
	makeRailingSegment(ctx, Vector3.new(10, UPPER_FLOOR_Y, hd), Vector3.new(10, UPPER_FLOOR_Y, hd + 5.8), acc, "BalconyRailRight")

	-- 2F Exterior Walls (Upstairs Suite spans [-20..11], open to landing at [11..20, 8..17])
	makeWallWithOpening(ctx, "X", -hd + 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = -8, Width = 7, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
		{ Offset = 5, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "2F_FrontWall")
	makeWallWithOpening(ctx, "X", hd - 0.5, -hw, hw, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = 0, Width = 6, TopY = 9.5, Kind = "Door", FrameColor = acc },
	}, "2F_BackWall")
	makeWallWithOpening(ctx, "Z", -hw + 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {
		{ Offset = 0, Width = 6, SillY = 3.2, TopY = 9.0, Kind = "Window", FrameColor = acc },
	}, "2F_LeftWall")
	makeWallWithOpening(ctx, "Z", hw - 0.5, -hd, hd, UPPER_FLOOR_Y, STORY_HEIGHT, WALL_THICKNESS, ext, Enum.Material.SmoothPlastic, {}, "2F_RightWall")

	-- 4 Working Doors: Front, Kitchen, 2F Balcony, Basement Secret Toy Vault
	makeDoor(ctx, Vector3.new(-6.5, GROUND_FLOOR_Y, -hd + 0.5), 0, 7, acc, "FrontDoor", 95)
	makeDoor(ctx, Vector3.new(-3, GROUND_FLOOR_Y, 2), 0, 6, DARK_WOOD_COLOR, "KitchenDoor", 95)
	makeDoor(ctx, Vector3.new(-3, UPPER_FLOOR_Y, hd - 0.5), 0, 6, acc, "BalconyDoor", 95)
	makeDoor(ctx, Vector3.new(0, BASEMENT_FLOOR_Y, -3), -math.pi * 0.5, 6, Color3.fromRGB(220, 175, 55), "ToyVaultDoor", 95)

	-- Roof, Chimney & Back Patio -> 2F Balcony -> Roof Ladders
	local roofPeakY = 35.0
	makeGableRoof(ctx, -hw, hw, -hd, hd, 28.0, roofPeakY - 28.0, "X", acc)
	makeChimneyAndFireplace(ctx, Vector3.new(14, GROUND_FLOOR_Y, -hd + 1.0), math.pi, roofPeakY)

	-- Back patio ladder -> 2F balcony -> main roof
	makeRoofAccessLadder(ctx, -4.5, hd + 6.5, GROUND_FLOOR_Y, 16.0, acc, "PatioToBalconyLadder")
	makeRoofAccessLadder(ctx, 7.5, hd + 1.1, UPPER_FLOOR_Y, 29.5, acc, "BalconyToRoofLadder")

	-- Lights (every room, both stairwells, and cozy amber basement)
	makeRoomLight(ctx, -2, 14.0, -7, false, "LivingLight")
	makeRoomLight(ctx, 0, 14.0, 9.5, false, "KitchenLight")
	makeRoomLight(ctx, -15, 14.0, 0, false, "LowerStairLight")
	makeRoomLight(ctx, 15, 28.0, 0, false, "UpperStairLight")
	makeRoomLight(ctx, -4, 28.0, -2, false, "SuiteLight")
	makeRoomLight(ctx, -9, 0.0, 2, true, "VaultAnteroomLight")
	makeRoomLight(ctx, 9, 0.0, 0, true, "SecretToyVaultLight")

	-- Decor
	addChristmasTree(ctx, -8, GROUND_FLOOR_Y, -13)
	addCounter(ctx, 0, GROUND_FLOOR_Y, 14.8, 12, 2.4)
	addBed(ctx, -14, UPPER_FLOOR_Y, -11, math.pi * 0.5, acc)
	addRug(ctx, -4, UPPER_FLOOR_Y, -4, 10, 8, Color3.fromRGB(190, 55, 65))
	-- Secret Toy Vault golden crates & glowing North Star display
	addToyCrates(ctx, 14.5, BASEMENT_FLOOR_Y, -10, 4)
	addToyCrates(ctx, 14.5, BASEMENT_FLOOR_Y, 8, 4)
	makePart({
		Name = "NorthStarVaultPedestal",
		Size = Vector3.new(2.5, 3.0, 2.5),
		CFrame = ctx.HouseCFrame * CFrame.new(15.5, BASEMENT_FLOOR_Y + 1.5, 0),
		Color = Color3.fromRGB(65, 72, 85),
		Material = Enum.Material.Marble,
		Parent = ctx.Model,
	})
	makePart({
		Name = "NorthStarRelic",
		Size = Vector3.new(1.8, 1.8, 1.8),
		CFrame = ctx.HouseCFrame * CFrame.new(15.5, BASEMENT_FLOOR_Y + 4.4, 0) * CFrame.Angles(math.pi * 0.25, math.pi * 0.25, 0),
		Color = Color3.fromRGB(255, 230, 95),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = ctx.Model,
	})

	-- 3 NPC Spawn Slots
	addSpawnSlot(ctx, -2, GROUND_FLOOR_Y + 3.0, -7, 0, "Living Room", "Ground")
	addSpawnSlot(ctx, -4, UPPER_FLOOR_Y + 3.0, -4, math.pi, "Upstairs Suite", "Upper")
	addSpawnSlot(ctx, 9, BASEMENT_FLOOR_Y + 3.0, 0, math.pi * 0.5, "Secret Toy Vault", "Basement")

	return porchDepth, 15.5, roofPeakY
end

local ARCHETYPE_BUILDERS: { [Types.HouseArchetypeId]: (BuildContext) -> (number, number, number) } = {
	CozyRanch = buildCozyRanch,
	GingerbreadCottage = buildGingerbreadCottage,
	WorkshopGarage = buildWorkshopGarage,
	SnowyColonial = buildSnowyColonial,
	AFrameCabin = buildAFrameCabin,
	VictorianManor = buildVictorianManor,
	SplitLevelCellar = buildSplitLevelCellar,
	SuburbanFrostVilla = buildSuburbanFrostVilla,
}

--============================================================================
-- Public API
--============================================================================

function HouseBuilder.BuildHouse(
	archetypeId: Types.HouseArchetypeId,
	houseIndex: number,
	houseCFrame: CFrame,
	parent: Instance
): Types.BuiltHouse
	local def = HouseConfig.GetArchetype(archetypeId)
	local houseId = string.format("House_%d", houseIndex)

	local houseModel = Instance.new("Model")
	houseModel.Name = houseId
	houseModel:SetAttribute("HouseId", houseId)
	houseModel:SetAttribute("HouseNumber", houseIndex)
	houseModel:SetAttribute("ArchetypeId", def.Id)
	houseModel:SetAttribute("ArchetypeName", def.DisplayName)
	houseModel:SetAttribute("HasBasement", def.HasBasement)
	houseModel.Parent = parent

	local ctx: BuildContext = {
		HouseCFrame = houseCFrame,
		Model = houseModel,
		Def = def,
		DoorModels = {},
		SpawnSlots = {},
		ChimneyEntryPart = nil,
		FireplaceLandingCFrame = nil,
		FireplaceEscapePart = nil,
		ChimneyExitCFrame = nil,
		RoofLadderPart = nil,
		CookiePlatePart = nil,
	}

	local builderFn = ARCHETYPE_BUILDERS[archetypeId]
	local porchDepth, signY, roofPeakY = builderFn(ctx)

	local beaconPart, statusLabel, frontDoorCFrame = buildHouseSignAndBeacon(ctx, houseIndex, porchDepth, signY, roofPeakY)

	local spawnCFrames: { CFrame } = {}
	for _, slot in ipairs(ctx.SpawnSlots) do
		table.insert(spawnCFrames, slot.CFrame)
	end

	return {
		HouseId = houseId,
		ArchetypeId = def.Id,
		ArchetypeName = def.DisplayName,
		HasBasement = def.HasBasement,
		Model = houseModel,
		SpawnCFrames = spawnCFrames,
		SpawnSlots = ctx.SpawnSlots,
		BeaconPart = beaconPart,
		StatusLabel = statusLabel,
		FrontDoorCFrame = frontDoorCFrame,
		DoorModels = ctx.DoorModels,
		ChimneyEntryPart = ctx.ChimneyEntryPart,
		FireplaceLandingCFrame = ctx.FireplaceLandingCFrame,
		FireplaceEscapePart = ctx.FireplaceEscapePart,
		ChimneyExitCFrame = ctx.ChimneyExitCFrame,
		RoofLadderPart = ctx.RoofLadderPart,
		HouseCFrame = houseCFrame,
		CookiePlatePart = ctx.CookiePlatePart,
	}
end

return HouseBuilder
