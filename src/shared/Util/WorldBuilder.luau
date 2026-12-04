--!strict
--[[
	WorldBuilder.luau
	Procedural 3D builder for the Main Lobby, Party Matchmaking Stations,
	Neighborhood Streets, Multi-Room Winter Houses with Hiding Spots, Articulated NPC Rigs,
	and Roaming Hazards.
	Ensures the game is 100% playable in Roblox Studio immediately without external assets.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local Types = require(script.Parent.Parent.Types)
local HouseConfig = require(script.Parent.Parent.Config.HouseConfig)
local HouseBuilder = require(script.Parent.HouseBuilder)
local LobbyBuilder = require(script.Parent.LobbyBuilder)
local NeighborhoodDecorBuilder = require(script.Parent.NeighborhoodDecorBuilder)

local WorldBuilder = {}

export type BuiltHouse = Types.BuiltHouse

export type BuiltNeighborhood = {
	Model: Model,
	SpawnCFrame: CFrame,
	Houses: { BuiltHouse },
	BaseOrigin: Vector3,
	MinZ: number,
	MaxZ: number,
}

export type BuiltStation = LobbyBuilder.BuiltStation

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

local function weldParts(root: BasePart, part: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = root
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

--[[
	Configures production-ready winter twilight lighting, post-processing effects,
	and removes any default Studio Baseplate.
]]
local function configureWinterEnvironment()
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end

	Lighting.Ambient = Color3.fromRGB(48, 58, 84)
	Lighting.OutdoorAmbient = Color3.fromRGB(75, 92, 128)
	Lighting.Brightness = 1.5
	Lighting.ClockTime = 18.0
	Lighting.GeographicLatitude = 68

	local atmosphere = Lighting:FindFirstChild("NorthPoleAtmosphere") :: Atmosphere?
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "NorthPoleAtmosphere"
		atmosphere.Parent = Lighting
	end
	if atmosphere then
		atmosphere.Density = 0.25
		atmosphere.Offset = 0.1
		atmosphere.Color = Color3.fromRGB(165, 195, 235)
		atmosphere.Decay = Color3.fromRGB(95, 125, 175)
		atmosphere.Glare = 0.05
		atmosphere.Haze = 1.2
	end

	local bloom = Lighting:FindFirstChild("NorthPoleBloom") :: BloomEffect?
	if not bloom then
		bloom = Instance.new("BloomEffect")
		bloom.Name = "NorthPoleBloom"
		bloom.Parent = Lighting
	end
	if bloom then
		bloom.Intensity = 0.12
		bloom.Size = 12
		bloom.Threshold = 1.8
	end

	local cc = Lighting:FindFirstChild("NorthPoleColor") :: ColorCorrectionEffect?
	if not cc then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "NorthPoleColor"
		cc.Parent = Lighting
	end
	if cc then
		cc.Brightness = 0
		cc.Contrast = 0.04
		cc.Saturation = 0.12
		cc.TintColor = Color3.fromRGB(242, 247, 255)
	end
end

function WorldBuilder.ConfigureWinterEnvironment()
	configureWinterEnvironment()
end

--[[
	Builds the North Pole Dispatch Village Hub, Candy Cane Shop Cabin, Practice Yard,
	and 2 Interactive Party Matchmaking Portals via LobbyBuilder.
]]
function WorldBuilder.BuildLobby(): (Model, CFrame, { BuiltStation }, { Types.PracticeDummySlot })
	return LobbyBuilder.BuildLobby(configureWinterEnvironment)
end

--[[
	Builds a per-plot snow yard (100 x 4 x 65) in houseCFrame local space.
	If the house has a basement, constructs 4 non-overlapping perimeter skirt slabs
	framing the exact (FootprintWidth - 1) x (FootprintDepth - 1) opening.
]]
local function buildPlotYard(
	houseCFrame: CFrame,
	def: Types.HouseArchetypeDefinition?,
	plotIndex: number,
	parent: Instance
)
	local snowColor = Color3.fromRGB(240, 247, 255)
	local yardFrontZ = -28 -- Meets central road corridor edge (|X| = 30, house center at |X| = 58)
	local yardBackZ = 72 -- Outer yard edge (|X| = 130); total depth = 100
	local yardHalfW = 32.5 -- Total width along street = 65

	if not def or not def.HasBasement then
		makePart({
			Name = string.format("PlotYard_%d", plotIndex),
			Size = Vector3.new(yardHalfW * 2, 4, yardBackZ - yardFrontZ),
			CFrame = houseCFrame * CFrame.new(0, -2, (yardFrontZ + yardBackZ) * 0.5),
			Color = snowColor,
			Material = Enum.Material.Snow,
			Parent = parent,
		})
		return
	end

	local openW = def.FootprintWidth - 1
	local openD = def.FootprintDepth - 1
	local openHalfW = openW * 0.5
	local openHalfD = openD * 0.5

	-- Front skirt (between road corridor and basement front edge)
	local dFront = (-openHalfD) - yardFrontZ
	if dFront > 0.05 then
		makePart({
			Name = string.format("PlotYard_%d_FrontSkirt", plotIndex),
			Size = Vector3.new(yardHalfW * 2, 4, dFront),
			CFrame = houseCFrame * CFrame.new(0, -2, yardFrontZ + dFront * 0.5),
			Color = snowColor,
			Material = Enum.Material.Snow,
			Parent = parent,
		})
	end

	-- Back skirt (between basement back edge and outer yard edge)
	local dBack = yardBackZ - openHalfD
	if dBack > 0.05 then
		makePart({
			Name = string.format("PlotYard_%d_BackSkirt", plotIndex),
			Size = Vector3.new(yardHalfW * 2, 4, dBack),
			CFrame = houseCFrame * CFrame.new(0, -2, openHalfD + dBack * 0.5),
			Color = snowColor,
			Material = Enum.Material.Snow,
			Parent = parent,
		})
	end

	-- Left & right side skirts (framing exact openD length with zero overlap)
	local wSide = yardHalfW - openHalfW
	if wSide > 0.05 then
		makePart({
			Name = string.format("PlotYard_%d_LeftSkirt", plotIndex),
			Size = Vector3.new(wSide, 4, openD),
			CFrame = houseCFrame * CFrame.new(-yardHalfW + wSide * 0.5, -2, 0),
			Color = snowColor,
			Material = Enum.Material.Snow,
			Parent = parent,
		})
		makePart({
			Name = string.format("PlotYard_%d_RightSkirt", plotIndex),
			Size = Vector3.new(wSide, 4, openD),
			CFrame = houseCFrame * CFrame.new(yardHalfW - wSide * 0.5, -2, 0),
			Color = snowColor,
			Material = Enum.Material.Snow,
			Parent = parent,
		})
	end
end

--[[
	Builds an instanced Neighborhood street for a Match round.
	Each house features interior partition walls, room dividers, and 5 occluded hiding spots
	so players must enter and search the house to establish line-of-sight with NPCs.
]]
function WorldBuilder.BuildNeighborhood(matchId: string, config: Types.MatchConfig, arenaIndex: number): BuiltNeighborhood
	local model = Instance.new("Model")
	model.Name = "Neighborhood_" .. matchId

	-- Offset each active match arena so multiple parties can play simultaneously
	local baseOrigin = Vector3.new(arenaIndex * 450, 20, -500)
	local rows = math.max(1, math.ceil(config.HouseCount / 2))
	local rowSpacing = 65
	local southEdgeZ = rowSpacing * 0.5 -- +32.5
	local northEdgeZ = -((rows - 1) * rowSpacing) - rowSpacing * 0.5
	local corridorLength = southEdgeZ - northEdgeZ
	local corridorCenterZ = (southEdgeZ + northEdgeZ) * 0.5
	local endcapDepth = 30

	-- Central Road Corridor Snow Base (X in [-30, +30])
	makePart({
		Name = "RoadCorridorBase",
		Size = Vector3.new(60, 4, corridorLength),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, -2, corridorCenterZ)),
		Color = Color3.fromRGB(240, 247, 255),
		Material = Enum.Material.Snow,
		Parent = model,
	})

	-- South & North Snow Endcaps (full 260 width, edge-to-edge with zero overlap)
	makePart({
		Name = "NeighborhoodSouthEndcap",
		Size = Vector3.new(260, 4, endcapDepth),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, -2, southEdgeZ + endcapDepth * 0.5)),
		Color = Color3.fromRGB(240, 247, 255),
		Material = Enum.Material.Snow,
		Parent = model,
	})
	makePart({
		Name = "NeighborhoodNorthEndcap",
		Size = Vector3.new(260, 4, endcapDepth),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, -2, northEdgeZ - endcapDepth * 0.5)),
		Color = Color3.fromRGB(240, 247, 255),
		Material = Enum.Material.Snow,
		Parent = model,
	})

	-- Asphalt Road Down the Center (stops flush at NorthPlazaPad edge Z = northEdgeZ - 3 to prevent Z-fighting)
	local roadSouthZ = southEdgeZ + 10
	local roadNorthZ = northEdgeZ - 3
	local roadLength = roadSouthZ - roadNorthZ
	local roadCenterZ = (roadSouthZ + roadNorthZ) * 0.5
	makePart({
		Name = "MainStreetRoad",
		Size = Vector3.new(34, 0.3, roadLength),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, 0.15, roadCenterZ)),
		Color = Color3.fromRGB(55, 60, 70),
		Material = Enum.Material.Asphalt,
		Parent = model,
	})

	local selectedArchetypes = if config.ForcedArchetypes and #config.ForcedArchetypes > 0
		then config.ForcedArchetypes
		else HouseConfig.SelectArchetypes(config.HouseCount, config.Seed)
	local builtHouses: { BuiltHouse } = {}

	for i = 1, config.HouseCount do
		local isLeft = (i % 2 == 1)
		local row = math.ceil(i / 2)
		local zPos = -(row - 1) * rowSpacing
		local xPos = if isLeft then -58 else 58
		local houseOrigin = baseOrigin + Vector3.new(xPos, 0, zPos)
		-- Face towards the street center (x = 0)
		local lookTarget = baseOrigin + Vector3.new(0, 0, zPos)
		local houseCFrame = CFrame.lookAt(houseOrigin, lookTarget)

		local archetypeId = selectedArchetypes[i]
		local def = HouseConfig.GetArchetype(archetypeId)

		buildPlotYard(houseCFrame, def, i, model)

		local builtHouse = HouseBuilder.BuildHouse(archetypeId, i, houseCFrame, model)
		table.insert(builtHouses, builtHouse)
	end

	-- Fill trailing empty plot on right side if HouseCount is odd so ground stays seamless
	if config.HouseCount % 2 == 1 then
		local lastZ = -((rows - 1) * rowSpacing)
		local emptyOrigin = baseOrigin + Vector3.new(58, 0, lastZ)
		local emptyLook = baseOrigin + Vector3.new(0, 0, lastZ)
		buildPlotYard(CFrame.lookAt(emptyOrigin, emptyLook), nil, config.HouseCount + 1, model)
	end

	-- Build perimeter containment, winter mountain/forest/aurora vista, snowfall & Christmas decor
	NeighborhoodDecorBuilder.BuildNeighborhoodEnvironment({
		Parent = model,
		BaseOrigin = baseOrigin,
		Rows = rows,
		RowSpacing = rowSpacing,
		SouthEdgeZ = southEdgeZ,
		NorthEdgeZ = northEdgeZ,
		EndcapDepth = endcapDepth,
		HouseCount = config.HouseCount,
		Seed = config.Seed,
	})

	model.Parent = Workspace

	return {
		Model = model,
		SpawnCFrame = CFrame.new(baseOrigin + Vector3.new(0, 4, 22)),
		Houses = builtHouses,
		BaseOrigin = baseOrigin,
		MinZ = baseOrigin.Z + northEdgeZ - endcapDepth,
		MaxZ = baseOrigin.Z + southEdgeZ + endcapDepth,
	}
end

--[[
	Constructs an articulated blocky NPC character rig (with Head, LeftArm, RightArm, LeftLeg, RightLeg welds),
	Line-of-Sight ProximityPrompt, and full attributes.
]]
function WorldBuilder.BuildNPCRig(npcData: Types.NPCData, spawnCFrame: CFrame, parent: Instance): Model
	local npcModel = Instance.new("Model")
	npcModel.Name = npcData.Name

	local isKid = (npcData.Type == "Kid")
	local scale = if isKid then 0.75 else 1.05
	local skinColor = Color3.fromRGB(255, 215, 180)

	local torsoColor = if npcData.Reputation == "Good"
		then Color3.fromRGB(70, 160, 110)
		else Color3.fromRGB(165, 70, 85)

	if npcData.Disguised then
		torsoColor = Color3.fromRGB(120, 95, 175)
	end

	local hrp = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2 * scale, 2 * scale, 1 * scale),
		CFrame = spawnCFrame,
		Color = torsoColor,
		Anchored = true,
		CanCollide = true,
		Parent = npcModel,
	})

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.8 * scale, 1.8 * scale, 1.8 * scale),
		CFrame = spawnCFrame * CFrame.new(0, 1.9 * scale, 0),
		Color = skinColor,
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("NeckWeld", hrp, head, CFrame.new(0, 1.9 * scale, 0))

	-- Eyes
	local leftEye = makePart({
		Name = "LeftEye",
		Size = Vector3.new(0.25 * scale, 0.35 * scale, 0.1 * scale),
		CFrame = head.CFrame * CFrame.new(-0.4 * scale, 0.2 * scale, -0.9 * scale),
		Color = Color3.fromRGB(25, 25, 35),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	weldParts(head, leftEye)

	local rightEye = makePart({
		Name = "RightEye",
		Size = Vector3.new(0.25 * scale, 0.35 * scale, 0.1 * scale),
		CFrame = head.CFrame * CFrame.new(0.4 * scale, 0.2 * scale, -0.9 * scale),
		Color = Color3.fromRGB(25, 25, 35),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	weldParts(head, rightEye)

	-- Articulated Arms for cheering, holding PS5 / gifts, or flailing in shock
	local leftArm = makePart({
		Name = "LeftArm",
		Size = Vector3.new(0.85 * scale, 1.8 * scale, 0.85 * scale),
		CFrame = spawnCFrame * CFrame.new(-1.45 * scale, 0.1 * scale, 0),
		Color = skinColor,
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("LeftShoulderWeld", hrp, leftArm, CFrame.new(-1.45 * scale, 0.1 * scale, 0))

	local rightArm = makePart({
		Name = "RightArm",
		Size = Vector3.new(0.85 * scale, 1.8 * scale, 0.85 * scale),
		CFrame = spawnCFrame * CFrame.new(1.45 * scale, 0.1 * scale, 0),
		Color = skinColor,
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("RightShoulderWeld", hrp, rightArm, CFrame.new(1.45 * scale, 0.1 * scale, 0))

	local leftLeg = makePart({
		Name = "LeftLeg",
		Size = Vector3.new(0.9 * scale, 1.8 * scale, 0.9 * scale),
		CFrame = spawnCFrame * CFrame.new(-0.5 * scale, -1.9 * scale, 0),
		Color = Color3.fromRGB(45, 55, 80),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("LeftHipWeld", hrp, leftLeg, CFrame.new(-0.5 * scale, -1.9 * scale, 0))

	local rightLeg = makePart({
		Name = "RightLeg",
		Size = Vector3.new(0.9 * scale, 1.8 * scale, 0.9 * scale),
		CFrame = spawnCFrame * CFrame.new(0.5 * scale, -1.9 * scale, 0),
		Color = Color3.fromRGB(45, 55, 80),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	makeArticulatedWeld("RightHipWeld", hrp, rightLeg, CFrame.new(0.5 * scale, -1.9 * scale, 0))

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

	-- ProximityPrompt for Gift or Punishment selection (Requires line-of-sight!)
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
	return npcModel
end

local DOG_BREED_PALETTES = {
	{
		Name = "Shepherd",
		Primary = Color3.fromRGB(165, 112, 62),
		Secondary = Color3.fromRGB(58, 42, 32),
		Belly = Color3.fromRGB(218, 178, 130),
		Ear = Color3.fromRGB(48, 34, 26),
	},
	{
		Name = "Rottweiler",
		Primary = Color3.fromRGB(38, 36, 40),
		Secondary = Color3.fromRGB(168, 98, 48),
		Belly = Color3.fromRGB(152, 88, 42),
		Ear = Color3.fromRGB(32, 30, 34),
	},
	{
		Name = "Husky",
		Primary = Color3.fromRGB(142, 154, 170),
		Secondary = Color3.fromRGB(72, 82, 98),
		Belly = Color3.fromRGB(238, 244, 250),
		Ear = Color3.fromRGB(80, 90, 108),
	},
}

--[[
	Builds a festive snow-roofed 3D wooden doghouse with bone plaque and food bowl.
]]
function WorldBuilder.BuildDoghouse(doghouseCFrame: CFrame, parent: Instance): Model
	local house = Instance.new("Model")
	house.Name = "GuardDoghouse"

	local woodColor = Color3.fromRGB(150, 72, 46)
	local trimColor = Color3.fromRGB(235, 242, 250)

	-- Floor base
	makePart({
		Name = "DoghouseFloor",
		Size = Vector3.new(4.8, 0.5, 5.4),
		CFrame = doghouseCFrame * CFrame.new(0, 0.25, 0),
		Color = Color3.fromRGB(115, 76, 46),
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})

	-- Left, right, back walls
	makePart({
		Name = "LeftWall",
		Size = Vector3.new(0.45, 3.2, 5.0),
		CFrame = doghouseCFrame * CFrame.new(-2.1, 2.0, 0),
		Color = woodColor,
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})
	makePart({
		Name = "RightWall",
		Size = Vector3.new(0.45, 3.2, 5.0),
		CFrame = doghouseCFrame * CFrame.new(2.1, 2.0, 0),
		Color = woodColor,
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})
	makePart({
		Name = "BackWall",
		Size = Vector3.new(4.6, 3.2, 0.45),
		CFrame = doghouseCFrame * CFrame.new(0, 2.0, 2.3),
		Color = woodColor,
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})

	-- Front doorway framing
	makePart({
		Name = "FrontLeftPost",
		Size = Vector3.new(1.1, 3.2, 0.45),
		CFrame = doghouseCFrame * CFrame.new(-1.7, 2.0, -2.3),
		Color = woodColor,
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})
	makePart({
		Name = "FrontRightPost",
		Size = Vector3.new(1.1, 3.2, 0.45),
		CFrame = doghouseCFrame * CFrame.new(1.7, 2.0, -2.3),
		Color = woodColor,
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})
	makePart({
		Name = "FrontHeader",
		Size = Vector3.new(4.6, 0.8, 0.5),
		CFrame = doghouseCFrame * CFrame.new(0, 3.3, -2.3),
		Color = Color3.fromRGB(185, 42, 48),
		Material = Enum.Material.WoodPlanks,
		Parent = house,
	})

	-- Pitched Snow-Covered Roof panels
	makePart({
		Name = "LeftRoof",
		Size = Vector3.new(3.4, 0.45, 5.8),
		CFrame = doghouseCFrame * CFrame.new(-1.35, 4.35, 0) * CFrame.Angles(0, 0, math.rad(32)),
		Color = trimColor,
		Material = Enum.Material.Snow,
		Parent = house,
	})
	makePart({
		Name = "RightRoof",
		Size = Vector3.new(3.4, 0.45, 5.8),
		CFrame = doghouseCFrame * CFrame.new(1.35, 4.35, 0) * CFrame.Angles(0, 0, math.rad(-32)),
		Color = trimColor,
		Material = Enum.Material.Snow,
		Parent = house,
	})

	-- Festive Dog Bone Plaque above the entrance
	makePart({
		Name = "BonePlaque",
		Size = Vector3.new(1.6, 0.45, 0.25),
		CFrame = doghouseCFrame * CFrame.new(0, 3.4, -2.65),
		Color = Color3.fromRGB(248, 240, 215),
		Material = Enum.Material.SmoothPlastic,
		Parent = house,
	})

	-- Red Dog Bowl out front
	local bowl = makePart({
		Name = "DogBowl",
		Size = Vector3.new(0.55, 1.4, 1.4),
		CFrame = (doghouseCFrame * CFrame.new(2.6, 0.3, -2.4)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(205, 45, 52),
		Material = Enum.Material.SmoothPlastic,
		Shape = Enum.PartType.Cylinder,
		Parent = house,
	})
	makePart({
		Name = "DogKibble",
		Size = Vector3.new(0.2, 1.05, 1.05),
		CFrame = bowl.CFrame * CFrame.new(0.22, 0, 0),
		Color = Color3.fromRGB(98, 62, 34),
		Material = Enum.Material.Pebble,
		Shape = Enum.PartType.Cylinder,
		Parent = house,
	})

	house.Parent = parent
	return house
end

--[[
	Builds an articulated 3D quadruped Guard Dog rig with breed colors, collar & gold tag,
	snapping lower jaw, floppy/pointed ears, 4 animated legs, wagging tail, ground detection ring,
	and an overhead status BillboardGui.
]]
function WorldBuilder.BuildGuardDogRig(
	dogName: string,
	breedIndex: number,
	spawnCFrame: CFrame,
	detectionRadius: number,
	parent: Instance
): Model
	local palette = DOG_BREED_PALETTES[((breedIndex - 1) % #DOG_BREED_PALETTES) + 1]

	local dogModel = Instance.new("Model")
	dogModel.Name = dogName

	-- Primary Torso / Chest (Local -Z is forward)
	local body = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(1.6, 1.45, 2.9),
		CFrame = spawnCFrame,
		Color = palette.Primary,
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = false,
		Parent = dogModel,
	})

	local backSaddle = makePart({
		Name = "BackSaddle",
		Size = Vector3.new(1.66, 0.65, 1.85),
		CFrame = spawnCFrame * CFrame.new(0, 0.45, 0.1),
		Color = palette.Secondary,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	weldParts(body, backSaddle)

	local belly = makePart({
		Name = "Underbelly",
		Size = Vector3.new(1.35, 0.45, 2.4),
		CFrame = spawnCFrame * CFrame.new(0, -0.58, 0.05),
		Color = palette.Belly,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	weldParts(body, belly)

	-- Festive Red Collar + Gold Bell Tag
	local collar = makePart({
		Name = "Collar",
		Size = Vector3.new(1.62, 0.35, 0.42),
		CFrame = spawnCFrame * CFrame.new(0, 0.25, -1.35),
		Color = Color3.fromRGB(215, 38, 48),
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	weldParts(body, collar)

	local collarBell = makePart({
		Name = "CollarBell",
		Size = Vector3.new(0.42, 0.42, 0.42),
		CFrame = spawnCFrame * CFrame.new(0, -0.05, -1.62),
		Color = Color3.fromRGB(255, 215, 65),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	weldParts(body, collarBell)

	-- Articulated Head & Snout
	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.45, 1.32, 1.38),
		CFrame = spawnCFrame * CFrame.new(0, 0.85, -1.75),
		Color = palette.Primary,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	makeArticulatedWeld("NeckWeld", body, head, CFrame.new(0, 0.85, -1.75))

	local snout = makePart({
		Name = "Snout",
		Size = Vector3.new(0.86, 0.54, 0.95),
		CFrame = head.CFrame * CFrame.new(0, -0.1, -0.95),
		Color = palette.Belly,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	weldParts(head, snout)

	local nose = makePart({
		Name = "Nose",
		Size = Vector3.new(0.42, 0.3, 0.26),
		CFrame = head.CFrame * CFrame.new(0, 0.06, -1.46),
		Color = Color3.fromRGB(22, 22, 26),
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	weldParts(head, nose)

	-- Articulated Lower Jaw for barking animation
	local lowerJaw = makePart({
		Name = "LowerJaw",
		Size = Vector3.new(0.76, 0.26, 0.88),
		CFrame = head.CFrame * CFrame.new(0, -0.45, -0.85),
		Color = palette.Belly,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	makeArticulatedWeld("JawWeld", head, lowerJaw, CFrame.new(0, -0.45, -0.85))

	-- Expressive Eyes & Brows (turn glowing crimson when alerted!)
	for _, side in ipairs({ { Name = "Left", X = -0.38 }, { Name = "Right", X = 0.38 } }) do
		local eye = makePart({
			Name = side.Name .. "Eye",
			Size = Vector3.new(0.24, 0.26, 0.14),
			CFrame = head.CFrame * CFrame.new(side.X, 0.22, -0.68),
			Color = Color3.fromRGB(24, 24, 30),
			Material = Enum.Material.SmoothPlastic,
			Anchored = false,
			CanCollide = false,
			Parent = dogModel,
		})
		weldParts(head, eye)

		local brow = makePart({
			Name = side.Name .. "Brow",
			Size = Vector3.new(0.32, 0.12, 0.16),
			CFrame = head.CFrame * CFrame.new(side.X, 0.42, -0.68),
			Color = palette.Secondary,
			Anchored = false,
			CanCollide = false,
			Parent = dogModel,
		})
		weldParts(head, brow)

		local ear = makePart({
			Name = side.Name .. "Ear",
			Size = Vector3.new(0.36, 0.72, 0.32),
			CFrame = head.CFrame * CFrame.new(side.X * 1.65, 0.78, 0.05),
			Color = palette.Ear,
			Anchored = false,
			CanCollide = false,
			Parent = dogModel,
		})
		makeArticulatedWeld(
			side.Name .. "EarWeld",
			head,
			ear,
			CFrame.new(side.X * 1.65, 0.78, 0.05) * CFrame.Angles(0, 0, math.rad(side.X * -28))
		)
	end

	-- 4 Articulated Legs with Paws
	local legDefs = {
		{ Name = "FrontLeftLeg", Weld = "FrontLeftLegWeld", Offset = CFrame.new(-0.58, -1.05, -0.98) },
		{ Name = "FrontRightLeg", Weld = "FrontRightLegWeld", Offset = CFrame.new(0.58, -1.05, -0.98) },
		{ Name = "BackLeftLeg", Weld = "BackLeftLegWeld", Offset = CFrame.new(-0.58, -1.05, 0.98) },
		{ Name = "BackRightLeg", Weld = "BackRightLegWeld", Offset = CFrame.new(0.58, -1.05, 0.98) },
	}
	for _, ld in ipairs(legDefs) do
		local leg = makePart({
			Name = ld.Name,
			Size = Vector3.new(0.46, 1.35, 0.48),
			CFrame = spawnCFrame * ld.Offset,
			Color = palette.Primary,
			Anchored = false,
			CanCollide = false,
			Parent = dogModel,
		})
		makeArticulatedWeld(ld.Weld, body, leg, ld.Offset)

		local paw = makePart({
			Name = ld.Name .. "Paw",
			Size = Vector3.new(0.52, 0.26, 0.66),
			CFrame = leg.CFrame * CFrame.new(0, -0.62, -0.1),
			Color = palette.Belly,
			Anchored = false,
			CanCollide = false,
			Parent = dogModel,
		})
		weldParts(leg, paw)
	end

	-- Articulated Wagging Tail
	local tail = makePart({
		Name = "Tail",
		Size = Vector3.new(0.32, 0.32, 1.25),
		CFrame = spawnCFrame * CFrame.new(0, 0.45, 1.75) * CFrame.Angles(math.rad(35), 0, 0),
		Color = palette.Secondary,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	makeArticulatedWeld("TailWeld", body, tail, CFrame.new(0, 0.45, 1.75) * CFrame.Angles(math.rad(35), 0, 0))

	-- Translucent Ground Detection Ring so players can read the dog's awareness radius
	local ringDiameter = math.max(4, detectionRadius * 2)
	local detectionRing = makePart({
		Name = "DetectionRing",
		Size = Vector3.new(0.14, ringDiameter, ringDiameter),
		CFrame = (spawnCFrame * CFrame.new(0, -1.68, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 195, 65),
		Material = Enum.Material.Neon,
		Transparency = 0.82,
		Shape = Enum.PartType.Cylinder,
		Anchored = false,
		CanCollide = false,
		Parent = dogModel,
	})
	detectionRing.CanQuery = false
	detectionRing.CanTouch = false
	weldParts(body, detectionRing)

	-- Overhead Status BillboardGui
	local bGui = Instance.new("BillboardGui")
	bGui.Name = "DogStatusBillboard"
	bGui.Adornee = head
	bGui.Size = UDim2.fromOffset(190, 42)
	bGui.StudsOffset = Vector3.new(0, 2.4, 0)
	bGui.MaxDistance = 55
	bGui.AlwaysOnTop = true
	bGui.Parent = dogModel

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StatusLabel"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(130, 52, 24)
	lbl.BackgroundTransparency = 0.12
	lbl.TextColor3 = Color3.fromRGB(255, 232, 145)
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = "🐕 GUARD DOG (" .. palette.Name .. ")"
	lbl.TextScaled = true
	lbl.Parent = bGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = lbl

	dogModel.PrimaryPart = body
	dogModel:SetAttribute("BreedName", palette.Name)
	dogModel.Parent = parent
	return dogModel
end

--[[
	Builds an articulated 3D Roaming Awake Parent rig in a festive bathrobe carrying a 3D flashlight
	with an active SpotLight cone.
]]
function WorldBuilder.BuildRoamingParentRig(parentName: string, spawnCFrame: CFrame, parent: Instance): Model
	local rig = Instance.new("Model")
	rig.Name = parentName

	local skinColor = Color3.fromRGB(252, 212, 178)
	local robeColor = Color3.fromRGB(145, 38, 52)
	local trimColor = Color3.fromRGB(240, 244, 250)

	local hrp = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2.1, 2.2, 1.15),
		CFrame = spawnCFrame,
		Color = robeColor,
		Material = Enum.Material.Fabric,
		Anchored = true,
		CanCollide = false,
		Parent = rig,
	})

	local robeBelt = makePart({
		Name = "RobeBelt",
		Size = Vector3.new(2.18, 0.35, 1.22),
		CFrame = spawnCFrame * CFrame.new(0, -0.5, 0),
		Color = trimColor,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	weldParts(hrp, robeBelt)

	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.85, 1.85, 1.85),
		CFrame = spawnCFrame * CFrame.new(0, 2.05, 0),
		Color = skinColor,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	makeArticulatedWeld("NeckWeld", hrp, head, CFrame.new(0, 2.05, 0))

	local nightcap = makePart({
		Name = "Nightcap",
		Size = Vector3.new(1.95, 0.9, 1.95),
		CFrame = head.CFrame * CFrame.new(0, 0.95, 0.1),
		Color = Color3.fromRGB(52, 78, 138),
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	weldParts(head, nightcap)

	for _, xEye in ipairs({ -0.42, 0.42 }) do
		local eye = makePart({
			Name = "Eye",
			Size = Vector3.new(0.26, 0.28, 0.12),
			CFrame = head.CFrame * CFrame.new(xEye, 0.18, -0.92),
			Color = Color3.fromRGB(25, 25, 32),
			Anchored = false,
			CanCollide = false,
			Parent = rig,
		})
		weldParts(head, eye)
	end

	-- Articulated Arms (Right arm holds the Flashlight forward)
	local leftArm = makePart({
		Name = "LeftArm",
		Size = Vector3.new(0.85, 1.95, 0.85),
		CFrame = spawnCFrame * CFrame.new(-1.5, 0.05, 0),
		Color = robeColor,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	makeArticulatedWeld("LeftShoulderWeld", hrp, leftArm, CFrame.new(-1.5, 0.05, 0))

	local rightArm = makePart({
		Name = "RightArm",
		Size = Vector3.new(0.85, 1.95, 0.85),
		CFrame = spawnCFrame * CFrame.new(1.5, 0.25, -0.65) * CFrame.Angles(math.rad(75), 0, 0),
		Color = robeColor,
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	makeArticulatedWeld(
		"RightShoulderWeld",
		hrp,
		rightArm,
		CFrame.new(1.5, 0.25, -0.65) * CFrame.Angles(math.rad(75), 0, 0)
	)

	-- 3D Flashlight attached to Right Arm
	local flashlight = makePart({
		Name = "FlashlightBody",
		Size = Vector3.new(0.45, 0.45, 1.35),
		CFrame = rightArm.CFrame * CFrame.new(0, -1.05, -0.35) * CFrame.Angles(math.rad(-75), 0, 0),
		Color = Color3.fromRGB(45, 52, 65),
		Material = Enum.Material.Metal,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	weldParts(rightArm, flashlight)

	local lens = makePart({
		Name = "FlashlightLens",
		Size = Vector3.new(0.55, 0.55, 0.18),
		CFrame = flashlight.CFrame * CFrame.new(0, 0, -0.72),
		Color = Color3.fromRGB(255, 240, 155),
		Material = Enum.Material.Neon,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	weldParts(flashlight, lens)

	local spotLight = Instance.new("SpotLight")
	spotLight.Name = "PatrolBeam"
	spotLight.Color = Color3.fromRGB(255, 235, 165)
	spotLight.Brightness = 2.2
	spotLight.Range = 26
	spotLight.Angle = 55
	spotLight.Face = Enum.NormalId.Front
	spotLight.Parent = lens

	-- Articulated Legs
	local leftLeg = makePart({
		Name = "LeftLeg",
		Size = Vector3.new(0.92, 1.95, 0.92),
		CFrame = spawnCFrame * CFrame.new(-0.52, -2.05, 0),
		Color = Color3.fromRGB(55, 68, 98),
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	makeArticulatedWeld("LeftHipWeld", hrp, leftLeg, CFrame.new(-0.52, -2.05, 0))

	local rightLeg = makePart({
		Name = "RightLeg",
		Size = Vector3.new(0.92, 1.95, 0.92),
		CFrame = spawnCFrame * CFrame.new(0.52, -2.05, 0),
		Color = Color3.fromRGB(55, 68, 98),
		Material = Enum.Material.Fabric,
		Anchored = false,
		CanCollide = false,
		Parent = rig,
	})
	makeArticulatedWeld("RightHipWeld", hrp, rightLeg, CFrame.new(0.52, -2.05, 0))

	-- Overhead Patrol Billboard
	local bGui = Instance.new("BillboardGui")
	bGui.Name = "ParentStatusBillboard"
	bGui.Adornee = head
	bGui.Size = UDim2.fromOffset(205, 44)
	bGui.StudsOffset = Vector3.new(0, 2.7, 0)
	bGui.MaxDistance = 65
	bGui.AlwaysOnTop = true
	bGui.Parent = rig

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StatusLabel"
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(175, 34, 42)
	lbl.BackgroundTransparency = 0.1
	lbl.TextColor3 = Color3.fromRGB(255, 240, 155)
	lbl.Font = Enum.Font.FredokaOne
	lbl.Text = "🔦 AWAKE PARENT (PATROLLING)"
	lbl.TextScaled = true
	lbl.Parent = bGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = lbl

	-- ProximityPrompt for summoning the Patrol Removal Express Bus ([E])
	local removePrompt = Instance.new("ProximityPrompt")
	removePrompt.Name = "PatrolRemovePrompt"
	removePrompt.ObjectText = "Awake Parent Patrol"
	removePrompt.ActionText = "Call Removal Bus [🚌]"
	removePrompt.KeyboardKeyCode = Enum.KeyCode.E
	removePrompt.HoldDuration = 0
	removePrompt.MaxActivationDistance = 18
	removePrompt.RequiresLineOfSight = false
	removePrompt.Parent = hrp

	rig.PrimaryPart = hrp
	rig.Parent = parent
	return rig
end

return WorldBuilder
