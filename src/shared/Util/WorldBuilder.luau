--!strict
--[[
	WorldBuilder.luau
	Procedural 3D builder for the Main Lobby, Party Matchmaking Stations,
	Neighborhood Streets, Multi-Room Winter Houses, NPC Rigs, and Roaming Hazards.
	Ensures the game is 100% playable in Roblox Studio immediately without external assets.
]]

local Workspace = game:GetService("Workspace")
local Types = require(script.Parent.Parent.Types)

local WorldBuilder = {}

export type BuiltHouse = {
	HouseId: string,
	Model: Model,
	SpawnCFrames: { CFrame },
	BeaconPart: Part,
	StatusLabel: TextLabel,
	FrontDoorCFrame: CFrame,
}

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

local HOUSE_COLORS = {
	Color3.fromRGB(185, 65, 65),
	Color3.fromRGB(65, 130, 185),
	Color3.fromRGB(80, 155, 100),
	Color3.fromRGB(175, 135, 75),
	Color3.fromRGB(140, 95, 175),
	Color3.fromRGB(190, 95, 70),
	Color3.fromRGB(70, 155, 155),
	Color3.fromRGB(170, 75, 120),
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
	Builds an instanced Neighborhood street for a Match round.
]]
function WorldBuilder.BuildNeighborhood(matchId: string, config: Types.MatchConfig, arenaIndex: number): BuiltNeighborhood
	local model = Instance.new("Model")
	model.Name = "Neighborhood_" .. matchId

	-- Offset each active match arena so multiple parties can play simultaneously
	local baseOrigin = Vector3.new(arenaIndex * 450, 20, -500)
	local rows = math.ceil(config.HouseCount / 2)
	local streetLength = math.max(160, rows * 68 + 60)

	-- Snow Ground
	makePart({
		Name = "NeighborhoodGround",
		Size = Vector3.new(260, 4, streetLength + 40),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, -2, -streetLength / 2 + 30)),
		Color = Color3.fromRGB(240, 247, 255),
		Material = Enum.Material.Snow,
		Parent = model,
	})

	-- Asphalt Road Down the Center
	makePart({
		Name = "MainStreetRoad",
		Size = Vector3.new(34, 0.3, streetLength),
		CFrame = CFrame.new(baseOrigin + Vector3.new(0, 0.15, -streetLength / 2 + 30)),
		Color = Color3.fromRGB(55, 60, 70),
		Material = Enum.Material.Asphalt,
		Parent = model,
	})

	local builtHouses: { BuiltHouse } = {}

	for i = 1, config.HouseCount do
		local isLeft = (i % 2 == 1)
		local row = math.ceil(i / 2)
		local zPos = -(row - 1) * 65
		local xPos = if isLeft then -58 else 58
		local houseOrigin = baseOrigin + Vector3.new(xPos, 0, zPos)
		-- Face towards the street center (x = 0)
		local lookTarget = baseOrigin + Vector3.new(0, 0, zPos)
		local houseCFrame = CFrame.lookAt(houseOrigin, lookTarget)

		local houseId = string.format("House_%d", i)
		local houseModel = Instance.new("Model")
		houseModel.Name = houseId
		houseModel:SetAttribute("HouseId", houseId)
		houseModel:SetAttribute("HouseNumber", i)
		houseModel.Parent = model

		local wallColor = HOUSE_COLORS[((i - 1) % #HOUSE_COLORS) + 1]

		-- House Floor
		makePart({
			Name = "Floor",
			Size = Vector3.new(38, 1, 34),
			CFrame = houseCFrame * CFrame.new(0, 0.5, 0),
			Color = Color3.fromRGB(165, 125, 85),
			Material = Enum.Material.WoodPlanks,
			Parent = houseModel,
		})

		-- Front Path to Street
		makePart({
			Name = "Walkway",
			Size = Vector3.new(8, 0.25, 24),
			CFrame = houseCFrame * CFrame.new(0, 0.15, -29),
			Color = Color3.fromRGB(180, 185, 195),
			Material = Enum.Material.Cobblestone,
			Parent = houseModel,
		})

		-- Back Wall & Side Walls (Open wide front doorway so players can dash in easily)
		makePart({
			Name = "BackWall",
			Size = Vector3.new(38, 16, 1.5),
			CFrame = houseCFrame * CFrame.new(0, 8.5, 16.25),
			Color = wallColor,
			Material = Enum.Material.Brick,
			Parent = houseModel,
		})
		makePart({
			Name = "LeftWall",
			Size = Vector3.new(1.5, 16, 34),
			CFrame = houseCFrame * CFrame.new(-18.25, 8.5, 0),
			Color = wallColor,
			Material = Enum.Material.Brick,
			Parent = houseModel,
		})
		makePart({
			Name = "RightWall",
			Size = Vector3.new(1.5, 16, 34),
			CFrame = houseCFrame * CFrame.new(18.25, 8.5, 0),
			Color = wallColor,
			Material = Enum.Material.Brick,
			Parent = houseModel,
		})

		-- Front Wall Segments leaving a 14-stud wide open festive doorway
		makePart({
			Name = "FrontWallLeft",
			Size = Vector3.new(12, 16, 1.5),
			CFrame = houseCFrame * CFrame.new(-13, 8.5, -16.25),
			Color = wallColor,
			Material = Enum.Material.Brick,
			Parent = houseModel,
		})
		makePart({
			Name = "FrontWallRight",
			Size = Vector3.new(12, 16, 1.5),
			CFrame = houseCFrame * CFrame.new(13, 8.5, -16.25),
			Color = wallColor,
			Material = Enum.Material.Brick,
			Parent = houseModel,
		})

		-- High Roof & Chimney (High enough that camera never clips inside)
		makePart({
			Name = "Roof",
			Size = Vector3.new(42, 2, 38),
			CFrame = houseCFrame * CFrame.new(0, 17.5, 0),
			Color = Color3.fromRGB(235, 245, 255),
			Material = Enum.Material.Snow,
			Parent = houseModel,
		})
		makePart({
			Name = "Chimney",
			Size = Vector3.new(5, 7, 5),
			CFrame = houseCFrame * CFrame.new(10, 21, 8),
			Color = Color3.fromRGB(135, 50, 45),
			Material = Enum.Material.Brick,
			Parent = houseModel,
		})

		-- Interior Christmas Tree Decoration
		makePart({
			Name = "ChristmasTree",
			Size = Vector3.new(5, 11, 5),
			CFrame = houseCFrame * CFrame.new(0, 6, 11),
			Color = Color3.fromRGB(35, 135, 65),
			Material = Enum.Material.Grass,
			Parent = houseModel,
		})

		-- Warm Interior Light
		local lightHolder = makePart({
			Name = "CeilingLamp",
			Size = Vector3.new(3, 0.6, 3),
			CFrame = houseCFrame * CFrame.new(0, 16, 0),
			Color = Color3.fromRGB(255, 230, 160),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = houseModel,
		})
		local pointLight = Instance.new("PointLight")
		pointLight.Range = 36
		pointLight.Brightness = 2
		pointLight.Color = Color3.fromRGB(255, 235, 190)
		pointLight.Parent = lightHolder

		-- Roof Status Beacon & Address Sign
		local beacon = makePart({
			Name = "CompletionBeacon",
			Size = Vector3.new(4, 4, 4),
			CFrame = houseCFrame * CFrame.new(0, 22, -14),
			Color = Color3.fromRGB(255, 175, 50),
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			Parent = houseModel,
		})

		local signPart = makePart({
			Name = "HouseSign",
			Size = Vector3.new(16, 4.5, 1),
			CFrame = houseCFrame * CFrame.new(0, 14, -17.2),
			Color = Color3.fromRGB(25, 35, 50),
			Parent = houseModel,
		})

		local signGui = Instance.new("SurfaceGui")
		signGui.Face = Enum.NormalId.Front
		signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		signGui.PixelsPerStud = 30
		signGui.Parent = signPart

		local statusLbl = Instance.new("TextLabel")
		statusLbl.Size = UDim2.fromScale(1, 1)
		statusLbl.BackgroundTransparency = 1
		statusLbl.Text = string.format("🏠 HOUSE #%d • PENDING", i)
		statusLbl.TextColor3 = Color3.fromRGB(255, 220, 100)
		statusLbl.Font = Enum.Font.FredokaOne
		statusLbl.TextScaled = true
		statusLbl.Parent = signGui

		-- Two interior NPC spawn points facing the front door
		local spawn1 = (houseCFrame * CFrame.new(-9, 3, 4)) * CFrame.Angles(0, math.pi, 0)
		local spawn2 = (houseCFrame * CFrame.new(9, 3, 4)) * CFrame.Angles(0, math.pi, 0)
		local frontDoorCFrame = houseCFrame * CFrame.new(0, 3, -18)

		table.insert(builtHouses, {
			HouseId = houseId,
			Model = houseModel,
			SpawnCFrames = { spawn1, spawn2 },
			BeaconPart = beacon,
			StatusLabel = statusLbl,
			FrontDoorCFrame = frontDoorCFrame,
		})
	end

	model.Parent = Workspace

	return {
		Model = model,
		SpawnCFrame = CFrame.new(baseOrigin + Vector3.new(0, 4, 22)),
		Houses = builtHouses,
	}
end

--[[
	Constructs a custom blocky NPC character rig with ProximityPrompt and full attributes.
]]
function WorldBuilder.BuildNPCRig(npcData: Types.NPCData, spawnCFrame: CFrame, parent: Instance): Model
	local npcModel = Instance.new("Model")
	npcModel.Name = npcData.Name

	local isKid = (npcData.Type == "Kid")
	local scale = if isKid then 0.75 else 1.05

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
		Color = Color3.fromRGB(255, 215, 180),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	weldParts(hrp, head)

	-- Eyes / Smile Decal substitute using small face parts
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

	local leftLeg = makePart({
		Name = "LeftLeg",
		Size = Vector3.new(0.9 * scale, 1.8 * scale, 0.9 * scale),
		CFrame = spawnCFrame * CFrame.new(-0.5 * scale, -1.9 * scale, 0),
		Color = Color3.fromRGB(45, 55, 80),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	weldParts(hrp, leftLeg)

	local rightLeg = makePart({
		Name = "RightLeg",
		Size = Vector3.new(0.9 * scale, 1.8 * scale, 0.9 * scale),
		CFrame = spawnCFrame * CFrame.new(0.5 * scale, -1.9 * scale, 0),
		Color = Color3.fromRGB(45, 55, 80),
		Anchored = false,
		CanCollide = false,
		Parent = npcModel,
	})
	weldParts(hrp, rightLeg)

	local humanoid = Instance.new("Humanoid")
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = npcModel

	npcModel.PrimaryPart = hrp

	-- Sync all NPCData onto Attributes for instant Client controller inspection
	npcModel:SetAttribute("IsSantaSquadNPC", true)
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

	-- ProximityPrompt for Gift or Punishment selection
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "NPCActionPrompt"
	prompt.ObjectText = string.format("%s (%s)", npcData.Name, npcData.Type)
	prompt.ActionText = "Judge: Gift or Punish"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 16
	prompt.RequiresLineOfSight = false
	prompt.Parent = hrp

	npcModel.Parent = parent
	return npcModel
end

return WorldBuilder
