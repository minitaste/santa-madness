--!strict
--[[
	WorldBuilder.luau
	Procedural 3D builder for the Main Lobby, Party Matchmaking Stations,
	Neighborhood Streets, Multi-Room Winter Houses with Hiding Spots, Articulated NPC Rigs,
	and Roaming Hazards.
	Ensures the game is 100% playable in Roblox Studio immediately without external assets.
]]

local Workspace = game:GetService("Workspace")
local Types = require(script.Parent.Parent.Types)
local HouseConfig = require(script.Parent.Parent.Config.HouseConfig)
local HouseBuilder = require(script.Parent.HouseBuilder)

local WorldBuilder = {}

export type BuiltHouse = Types.BuiltHouse

export type BuiltNeighborhood = {
	Model: Model,
	SpawnCFrame: CFrame,
	Houses: { BuiltHouse },
}

export type BuiltStation = {
	StationId: string,
	PadPart: Part,
	StatusLabel: TextLabel,
	SubStatusLabel: TextLabel,
}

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
	Builds the North Pole Dispatch Lobby and 2 Interactive Party Matchmaking Portals.
]]
function WorldBuilder.BuildLobby(): (Model, CFrame, { BuiltStation })
	local existing = Workspace:FindFirstChild("SantaSquadLobby")
	if existing then
		existing:Destroy()
	end

	local lobbyModel = Instance.new("Model")
	lobbyModel.Name = "SantaSquadLobby"
	lobbyModel.Parent = Workspace

	local origin = Vector3.new(0, 2, 0)

	-- Snowy Plaza Floor
	makePart({
		Name = "LobbyFloor",
		Size = Vector3.new(160, 4, 140),
		CFrame = CFrame.new(origin - Vector3.new(0, 2, 0)),
		Color = Color3.fromRGB(238, 245, 255),
		Material = Enum.Material.Snow,
		Parent = lobbyModel,
	})

	-- Festive Red & Gold Carpet Runner
	makePart({
		Name = "FestiveCarpet",
		Size = Vector3.new(28, 0.25, 95),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.1, -5)),
		Color = Color3.fromRGB(190, 35, 45),
		Material = Enum.Material.Fabric,
		Parent = lobbyModel,
	})

	-- SpawnLocation
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "LobbySpawn"
	spawnLoc.Size = Vector3.new(14, 1, 14)
	spawnLoc.CFrame = CFrame.new(origin + Vector3.new(0, 0.5, 38))
	spawnLoc.Anchored = true
	spawnLoc.Color = Color3.fromRGB(245, 205, 80)
	spawnLoc.Material = Enum.Material.Neon
	spawnLoc.TopSurface = Enum.SurfaceType.Smooth
	spawnLoc.Parent = lobbyModel

	-- Welcome Archway / Signboard
	local signBoard = makePart({
		Name = "WelcomeSign",
		Size = Vector3.new(44, 10, 2),
		CFrame = CFrame.new(origin + Vector3.new(0, 14, -48)),
		Color = Color3.fromRGB(30, 45, 70),
		Material = Enum.Material.WoodPlanks,
		Parent = lobbyModel,
	})

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Face = Enum.NormalId.Back
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 25
	surfaceGui.Parent = signBoard

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.fromScale(1, 0.6)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Text = "🎅 NAUGHTY OR NICE: SANTA SQUAD 🎄"
	titleLabel.TextColor3 = Color3.fromRGB(255, 235, 110)
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextScaled = true
	titleLabel.Parent = surfaceGui

	local subLabel = Instance.new("TextLabel")
	subLabel.Size = UDim2.fromScale(1, 0.35)
	subLabel.Position = UDim2.fromScale(0, 0.6)
	subLabel.BackgroundTransparency = 1
	subLabel.Text = "Step onto a Sleigh Portal below to form a 1-4 Player Squad!"
	subLabel.TextColor3 = Color3.fromRGB(220, 245, 255)
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextScaled = true
	subLabel.Parent = surfaceGui

	-- Build 2 Interactive Party Matchmaking Stations
	local stations: { BuiltStation } = {}
	local stationOffsets = {
		{ Id = "Station_1", Title = "SLEIGH PORTAL ALPHA", Offset = Vector3.new(-32, 0, -18) },
		{ Id = "Station_2", Title = "SLEIGH PORTAL BRAVO", Offset = Vector3.new(32, 0, -18) },
	}

	for _, info in ipairs(stationOffsets) do
		local stationModel = Instance.new("Model")
		stationModel.Name = info.Id
		stationModel.Parent = lobbyModel

		local center = origin + info.Offset

		-- Glowing Matchmaking Pad
		local pad = makePart({
			Name = "PartyPad",
			Size = Vector3.new(22, 1.2, 22),
			CFrame = CFrame.new(center + Vector3.new(0, 0.6, 0)),
			Color = Color3.fromRGB(55, 195, 115),
			Material = Enum.Material.Neon,
			Parent = stationModel,
		})
		pad:SetAttribute("StationId", info.Id)

		-- Portal Pillars
		makePart({
			Name = "LeftPillar",
			Size = Vector3.new(2.5, 15, 2.5),
			CFrame = CFrame.new(center + Vector3.new(-10, 7.5, -10)),
			Color = Color3.fromRGB(200, 40, 50),
			Material = Enum.Material.SmoothPlastic,
			Parent = stationModel,
		})
		makePart({
			Name = "RightPillar",
			Size = Vector3.new(2.5, 15, 2.5),
			CFrame = CFrame.new(center + Vector3.new(10, 7.5, -10)),
			Color = Color3.fromRGB(200, 40, 50),
			Material = Enum.Material.SmoothPlastic,
			Parent = stationModel,
		})

		local headerPart = makePart({
			Name = "StationBoard",
			Size = Vector3.new(24, 7, 1.5),
			CFrame = CFrame.new(center + Vector3.new(0, 14, -10)),
			Color = Color3.fromRGB(25, 35, 55),
			Parent = stationModel,
		})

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

	return lobbyModel, spawnLoc.CFrame + Vector3.new(0, 4, 0), stations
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

	-- Asphalt Road Down the Center
	makePart({
		Name = "MainStreetRoad",
		Size = Vector3.new(34, 0.3, corridorLength + 20),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, 0.15, corridorCenterZ)),
		Color = Color3.fromRGB(55, 60, 70),
		Material = Enum.Material.Asphalt,
		Parent = model,
	})

	local selectedArchetypes = HouseConfig.SelectArchetypes(config.HouseCount, config.Seed)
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

	model.Parent = Workspace

	return {
		Model = model,
		SpawnCFrame = CFrame.new(baseOrigin + Vector3.new(0, 4, 22)),
		Houses = builtHouses,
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
	prompt.RequiresLineOfSight = true
	prompt.Parent = hrp

	npcModel.Parent = parent
	return npcModel
end

return WorldBuilder
