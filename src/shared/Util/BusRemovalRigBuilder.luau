--!strict
--[[
	BusRemovalRigBuilder.luau
	Procedural 3D builder and pose animator for the Patrol Removal Express Bus
	and its 3 articulated Bus Crew agents that haul away Awake Parent patrols.
]]

local BusRemovalRigBuilder = {}

export type WheelEntry = {
	Weld: Weld,
	BaseOffset: CFrame,
}

export type RemovalBusRig = {
	Model: Model,
	Root: BasePart,
	DoorSide: number, -- -1 (left / -X) or 1 (right / +X)
	DoorLocalZ: number,
	DoorLocalX: number,
	WheelRadius: number,
	RootHeightAboveRoad: number,
	DoorWeld: Weld,
	DoorClosedC0: CFrame,
	DoorOpenC0: CFrame,
	Wheels: { WheelEntry },
	ExhaustEmitter: ParticleEmitter,
}

export type BusCrewRig = {
	Model: Model,
	Root: BasePart,
	LeftShoulderWeld: Weld,
	RightShoulderWeld: Weld,
	LeftHipWeld: Weld,
	RightHipWeld: Weld,
	NeckWeld: Weld,
	StatusLabel: TextLabel?,
}

local function makePart(props: {
	Name: string,
	Size: Vector3,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	Shape: Enum.PartType?,
	Anchored: boolean?,
	Parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Anchored = if props.Anchored ~= nil then props.Anchored else false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = props.Parent
	return part
end

local function weldTo(part0: BasePart, part1: BasePart, c0: CFrame, name: string?): Weld
	local weld = Instance.new("Weld")
	weld.Name = name or (part1.Name .. "Weld")
	weld.Part0 = part0
	weld.Part1 = part1
	weld.C0 = c0
	weld.C1 = CFrame.identity
	weld.Parent = part0
	return weld
end

--[[
	Builds the procedural 3D Tactical Patrol Removal Minivan at `initialCF`.
	Forward is -Z. `doorSide` is -1 (left) or 1 (right) so the sliding side door faces the patrol.
]]
function BusRemovalRigBuilder.BuildBusRig(parent: Instance, initialCF: CFrame, doorSide: number): RemovalBusRig
	local side = if doorSide < 0 then -1 else 1

	local model = Instance.new("Model")
	model.Name = "PatrolRemovalMinivan"
	model.Parent = parent

	local vanOlive = Color3.fromRGB(72, 86, 62)
	local trimDark = Color3.fromRGB(34, 38, 36)
	local roofColor = Color3.fromRGB(60, 72, 52)
	local glassColor = Color3.fromRGB(30, 44, 58)
	local chromeColor = Color3.fromRGB(165, 172, 178)

	local wheelRadius = 1.25
	local rootHeightAboveRoad = 3.6
	local doorLocalZ = 0.2
	local doorLocalX = side * 3.85

	-- Main Minivan Cabin (PrimaryPart, Anchored so CFrame drives the whole van cleanly)
	local root = makePart({
		Name = "BusRoot",
		Size = Vector3.new(7.4, 4.4, 13.0),
		Color = vanOlive,
		Anchored = true,
		Parent = model,
	})
	root.CFrame = initialCF
	model.PrimaryPart = root

	-- Slightly rounded Roof Cap + Roof Rack Bars
	local roof = makePart({
		Name = "VanRoof",
		Size = Vector3.new(6.9, 0.45, 12.2),
		Color = roofColor,
		Parent = model,
	})
	weldTo(root, roof, CFrame.new(0, 2.42, 0.2))

	for _, zBar in ipairs({ -3.2, 3.2 }) do
		local rackBar = makePart({
			Name = "RoofRackBar",
			Size = Vector3.new(6.4, 0.22, 0.32),
			Color = trimDark,
			Material = Enum.Material.Metal,
			Parent = model,
		})
		weldTo(root, rackBar, CFrame.new(0, 2.82, zBar))
	end

	-- Front Minivan Hood / Engine Bay (sloped nose ahead of cabin)
	local hoodBase = makePart({
		Name = "VanHoodBase",
		Size = Vector3.new(7.0, 2.05, 3.5),
		Color = vanOlive,
		Parent = model,
	})
	weldTo(root, hoodBase, CFrame.new(0, -1.15, -8.15))

	local hoodSlope = makePart({
		Name = "VanHoodSlope",
		Size = Vector3.new(6.8, 0.42, 3.6),
		Color = vanOlive,
		Parent = model,
	})
	weldTo(root, hoodSlope, CFrame.new(0, 0.05, -8.2) * CFrame.Angles(math.rad(-10), 0, 0))

	-- Sloped Front Windshield
	local windshield = makePart({
		Name = "Windshield",
		Size = Vector3.new(6.5, 2.35, 0.22),
		Color = glassColor,
		Material = Enum.Material.Glass,
		Transparency = 0.22,
		Parent = model,
	})
	weldTo(root, windshield, CFrame.new(0, 1.05, -7.05) * CFrame.Angles(math.rad(28), 0, 0))

	-- Side Trim Molding & Wheel Arch Guards
	for _, xSign in ipairs({ -1, 1 }) do
		local trim = makePart({
			Name = "SideTrim",
			Size = Vector3.new(0.18, 0.45, 12.8),
			Color = trimDark,
			Parent = model,
		})
		weldTo(root, trim, CFrame.new(xSign * 3.74, -1.25, 0))

		-- Side-view Mirrors
		local mirrorArm = makePart({
			Name = "MirrorArm",
			Size = Vector3.new(0.65, 0.2, 0.2),
			Color = trimDark,
			Parent = model,
		})
		weldTo(root, mirrorArm, CFrame.new(xSign * 4.0, 0.15, -5.6))

		local mirrorHead = makePart({
			Name = "MirrorHead",
			Size = Vector3.new(0.28, 0.65, 0.55),
			Color = trimDark,
			Parent = model,
		})
		weldTo(root, mirrorHead, CFrame.new(xSign * 4.3, 0.22, -5.6))
	end

	-- Front & Rear Bumpers
	local frontBumper = makePart({
		Name = "FrontBumper",
		Size = Vector3.new(7.4, 0.85, 0.9),
		Color = trimDark,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	weldTo(root, frontBumper, CFrame.new(0, -1.95, -10.05))

	local rearBumper = makePart({
		Name = "RearBumper",
		Size = Vector3.new(7.6, 0.85, 0.85),
		Color = trimDark,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	weldTo(root, rearBumper, CFrame.new(0, -1.95, 6.8))

	-- Front Grille
	local grille = makePart({
		Name = "FrontGrille",
		Size = Vector3.new(3.8, 1.15, 0.22),
		Color = trimDark,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	weldTo(root, grille, CFrame.new(0, -1.05, -9.94))

	-- Rear Tailgate Window
	local rearWindow = makePart({
		Name = "RearWindow",
		Size = Vector3.new(5.8, 1.75, 0.22),
		Color = glassColor,
		Material = Enum.Material.Glass,
		Transparency = 0.22,
		Parent = model,
	})
	weldTo(root, rearWindow, CFrame.new(0, 0.9, 6.54))

	-- Side Windows: Front Cab, Middle (skip on active sliding-door side), and Rear Quarter
	local sideWindowSpecs = {
		{ Z = -4.2, Len = 3.2, IsDoorSlot = false },
		{ Z = 0.2, Len = 3.8, IsDoorSlot = true },
		{ Z = 4.3, Len = 3.0, IsDoorSlot = false },
	}
	for _, xSign in ipairs({ -1, 1 }) do
		for idx, ws in ipairs(sideWindowSpecs) do
			if not (xSign == side and ws.IsDoorSlot) then
				local win = makePart({
					Name = string.format("SideWindow_%d_%d", xSign, idx),
					Size = Vector3.new(0.2, 1.65, ws.Len),
					Color = glassColor,
					Material = Enum.Material.Glass,
					Transparency = 0.22,
					Parent = model,
				})
				weldTo(root, win, CFrame.new(xSign * 3.74, 0.85, ws.Z))
			end
		end
	end

	-- Recessed Dark Sliding Doorway Opening on the active curb side
	local doorwayBackdrop = makePart({
		Name = "DoorwayInterior",
		Size = Vector3.new(0.25, 3.85, 4.0),
		Color = Color3.fromRGB(14, 18, 22),
		Parent = model,
	})
	weldTo(root, doorwayBackdrop, CFrame.new(side * 3.66, -0.15, doorLocalZ))

	-- Animated Minivan Sliding Side Door
	local doorClosedC0 = CFrame.new(side * 3.82, -0.15, doorLocalZ)
	local doorOpenC0 = CFrame.new(side * 3.94, -0.15, doorLocalZ + 3.95)

	local doorPanel = makePart({
		Name = "SlidingVanDoor",
		Size = Vector3.new(0.2, 3.85, 4.0),
		Color = Color3.fromRGB(66, 80, 56),
		Parent = model,
	})
	local doorWeld = weldTo(root, doorPanel, doorClosedC0, "SlidingDoorWeld")

	local doorWindow = makePart({
		Name = "DoorWindow",
		Size = Vector3.new(0.24, 1.6, 3.3),
		Color = glassColor,
		Material = Enum.Material.Glass,
		Transparency = 0.2,
		Parent = model,
	})
	weldTo(doorPanel, doorWindow, CFrame.new(0, 0.95, 0))

	local doorHandle = makePart({
		Name = "DoorHandle",
		Size = Vector3.new(0.18, 0.2, 0.65),
		Color = trimDark,
		Parent = model,
	})
	weldTo(doorPanel, doorHandle, CFrame.new(side * 0.14, -0.15, -1.45))

	-- Glowing Headlights & Taillights
	for _, xOff in ipairs({ -2.55, 2.55 }) do
		local headlight = makePart({
			Name = "Headlight",
			Size = Vector3.new(1.05, 0.72, 0.25),
			Color = Color3.fromRGB(255, 246, 195),
			Material = Enum.Material.Neon,
			Parent = model,
		})
		weldTo(root, headlight, CFrame.new(xOff, -1.0, -9.96))

		if xOff < 0 then
			local beamLight = Instance.new("PointLight")
			beamLight.Color = Color3.fromRGB(255, 242, 185)
			beamLight.Brightness = 2.0
			beamLight.Range = 36
			beamLight.Shadows = false
			beamLight.Parent = headlight
		end

		local taillight = makePart({
			Name = "Taillight",
			Size = Vector3.new(0.95, 0.85, 0.24),
			Color = Color3.fromRGB(255, 48, 48),
			Material = Enum.Material.Neon,
			Parent = model,
		})
		weldTo(root, taillight, CFrame.new(xOff, -0.85, 6.56))
	end

	-- Roof Sign ("PATROL REMOVAL SQUAD")
	local signBox = makePart({
		Name = "RoofSign",
		Size = Vector3.new(4.8, 0.85, 0.75),
		Color = trimDark,
		Parent = model,
	})
	weldTo(root, signBox, CFrame.new(0, 3.05, -4.6))

	local signGui = Instance.new("SurfaceGui")
	signGui.Face = Enum.NormalId.Front
	signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	signGui.PixelsPerStud = 35
	signGui.Parent = signBox

	local signText = Instance.new("TextLabel")
	signText.Size = UDim2.fromScale(1, 1)
	signText.BackgroundTransparency = 1
	signText.Font = Enum.Font.FredokaOne
	signText.TextColor3 = Color3.fromRGB(255, 220, 75)
	signText.TextScaled = true
	signText.Text = "🚐 SQUAD VAN"
	signText.Parent = signGui

	-- 4 Articulated Minivan Wheels (radius 1.25; bottom aligns with road at rootHeightAboveRoad = 3.6)
	local wheelOffsets = {
		CFrame.new(-3.55, -2.35, -6.2),
		CFrame.new(3.55, -2.35, -6.2),
		CFrame.new(-3.55, -2.35, 3.8),
		CFrame.new(3.55, -2.35, 3.8),
	}
	local wheels: { WheelEntry } = {}
	for idx, wOffset in ipairs(wheelOffsets) do
		local tire = makePart({
			Name = "Wheel_" .. tostring(idx),
			Size = Vector3.new(0.95, wheelRadius * 2, wheelRadius * 2),
			Color = Color3.fromRGB(24, 26, 30),
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
		local wheelWeld = weldTo(root, tire, wOffset, "WheelWeld_" .. tostring(idx))

		local hubcap = makePart({
			Name = "Hubcap_" .. tostring(idx),
			Size = Vector3.new(1.02, 1.25, 1.25),
			Color = chromeColor,
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
		weldTo(tire, hubcap, CFrame.identity)

		local spoke = makePart({
			Name = "Spoke_" .. tostring(idx),
			Size = Vector3.new(1.06, 0.28, 1.15),
			Color = Color3.fromRGB(48, 52, 58),
			Parent = model,
		})
		weldTo(tire, spoke, CFrame.identity)

		table.insert(wheels, {
			Weld = wheelWeld,
			BaseOffset = wOffset,
		})
	end

	-- Rear Exhaust Pipe & Puff Emitter
	local exhaust = makePart({
		Name = "ExhaustPipe",
		Size = Vector3.new(0.45, 0.45, 0.95),
		Color = Color3.fromRGB(72, 78, 90),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	weldTo(root, exhaust, CFrame.new(-2.3, -2.05, 6.9))

	local exhaustEmitter = Instance.new("ParticleEmitter")
	exhaustEmitter.Name = "BusExhaust"
	exhaustEmitter.Color = ColorSequence.new(Color3.fromRGB(215, 222, 232))
	exhaustEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(1, 2.0),
	})
	exhaustEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	exhaustEmitter.Lifetime = NumberRange.new(0.5, 0.95)
	exhaustEmitter.Rate = 16
	exhaustEmitter.Speed = NumberRange.new(4, 8)
	exhaustEmitter.EmissionDirection = Enum.NormalId.Back
	exhaustEmitter.SpreadAngle = Vector2.new(25, 25)
	exhaustEmitter.Parent = exhaust

	return {
		Model = model,
		Root = root,
		DoorSide = side,
		DoorLocalZ = doorLocalZ,
		DoorLocalX = doorLocalX,
		WheelRadius = wheelRadius,
		RootHeightAboveRoad = rootHeightAboveRoad,
		DoorWeld = doorWeld,
		DoorClosedC0 = doorClosedC0,
		DoorOpenC0 = doorOpenC0,
		Wheels = wheels,
		ExhaustEmitter = exhaustEmitter,
	}
end

function BusRemovalRigBuilder.SetBusDoorOpen(bus: RemovalBusRig, openAlpha: number)
	if not bus.DoorWeld or not bus.DoorWeld.Parent then
		return
	end
	local clamped = math.clamp(openAlpha, 0, 1)
	bus.DoorWeld.C0 = bus.DoorClosedC0:Lerp(bus.DoorOpenC0, clamped)
end

function BusRemovalRigBuilder.SetBusWheelSpin(bus: RemovalBusRig, spinRadians: number)
	for _, entry in ipairs(bus.Wheels) do
		if entry.Weld and entry.Weld.Parent then
			entry.Weld.C0 = entry.BaseOffset * CFrame.Angles(spinRadians, 0, 0)
		end
	end
end

--[[
	Builds one articulated 3D Army Uniform crew member (olive drab camo fatigues, tactical vest & pouches,
	combat boots, sunglasses, and military helmet).
]]
function BusRemovalRigBuilder.BuildCrewMemberRig(
	name: string,
	index: number,
	spawnCF: CFrame,
	parent: Instance
): BusCrewRig
	local rig = Instance.new("Model")
	rig.Name = name
	rig.Parent = parent

	local skinTones = {
		Color3.fromRGB(252, 212, 178),
		Color3.fromRGB(224, 172, 134),
		Color3.fromRGB(168, 118, 86),
	}
	local skinColor = skinTones[((index - 1) % #skinTones) + 1]
	local fatigueOlive = Color3.fromRGB(82, 96, 62)
	local camoDark = Color3.fromRGB(48, 58, 38)
	local camoTan = Color3.fromRGB(132, 122, 86)
	local vestColor = Color3.fromRGB(56, 66, 44)
	local bootColor = Color3.fromRGB(24, 24, 26)

	local hrp = makePart({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2.0, 2.1, 1.1),
		Color = fatigueOlive,
		Material = Enum.Material.Fabric,
		Anchored = true,
		Parent = rig,
	})
	hrp.CFrame = spawnCF
	rig.PrimaryPart = hrp

	-- Tactical Army Vest + Chest Pouches + Utility Belt
	local tacticalVest = makePart({
		Name = "TacticalVest",
		Size = Vector3.new(2.14, 1.45, 1.24),
		Color = vestColor,
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	weldTo(hrp, tacticalVest, CFrame.new(0, 0.15, 0))

	for _, xPouch in ipairs({ -0.58, 0, 0.58 }) do
		local pouch = makePart({
			Name = "VestPouch",
			Size = Vector3.new(0.42, 0.52, 0.24),
			Color = camoTan,
			Material = Enum.Material.Fabric,
			Parent = rig,
		})
		weldTo(tacticalVest, pouch, CFrame.new(xPouch, -0.25, -0.68))
	end

	local belt = makePart({
		Name = "ArmyBelt",
		Size = Vector3.new(2.12, 0.32, 1.2),
		Color = camoDark,
		Parent = rig,
	})
	weldTo(hrp, belt, CFrame.new(0, -0.78, 0))

	local buckle = makePart({
		Name = "BeltBuckle",
		Size = Vector3.new(0.42, 0.34, 0.16),
		Color = Color3.fromRGB(195, 168, 72),
		Material = Enum.Material.Metal,
		Parent = rig,
	})
	weldTo(belt, buckle, CFrame.new(0, 0, -0.62))

	-- Head + Tactical Sunglasses + Military Combat Helmet
	local head = makePart({
		Name = "Head",
		Size = Vector3.new(1.75, 1.75, 1.75),
		Color = skinColor,
		Parent = rig,
	})
	local neckWeld = weldTo(hrp, head, CFrame.new(0, 1.98, 0), "NeckWeld")

	local sunglasses = makePart({
		Name = "Sunglasses",
		Size = Vector3.new(1.55, 0.4, 0.22),
		Color = Color3.fromRGB(16, 18, 22),
		Material = Enum.Material.Glass,
		Parent = rig,
	})
	weldTo(head, sunglasses, CFrame.new(0, 0.14, -0.88))

	local helmetDome = makePart({
		Name = "ArmyHelmetDome",
		Size = Vector3.new(2.02, 0.92, 2.08),
		Color = camoDark,
		Material = Enum.Material.SmoothPlastic,
		Parent = rig,
	})
	weldTo(head, helmetDome, CFrame.new(0, 0.78, 0.04))

	local helmetRim = makePart({
		Name = "ArmyHelmetRim",
		Size = Vector3.new(2.12, 0.24, 2.18),
		Color = fatigueOlive,
		Parent = rig,
	})
	weldTo(helmetDome, helmetRim, CFrame.new(0, -0.32, 0))

	local helmetBand = makePart({
		Name = "HelmetStrapBand",
		Size = Vector3.new(2.06, 0.22, 2.12),
		Color = camoTan,
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	weldTo(helmetDome, helmetBand, CFrame.new(0, -0.04, 0))

	-- Articulated Army Sleeves with Camo Shoulder Patches & Tactical Gloves
	local leftArm = makePart({
		Name = "LeftArm",
		Size = Vector3.new(0.8, 1.85, 0.8),
		Color = fatigueOlive,
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	local leftShoulder = weldTo(hrp, leftArm, CFrame.new(-1.42, 0.05, 0), "LeftShoulderWeld")

	local leftPatch = makePart({
		Name = "LeftCamoPatch",
		Size = Vector3.new(0.84, 0.48, 0.62),
		Color = camoDark,
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	weldTo(leftArm, leftPatch, CFrame.new(0, 0.42, 0))

	local leftGlove = makePart({
		Name = "LeftGlove",
		Size = Vector3.new(0.82, 0.42, 0.82),
		Color = bootColor,
		Parent = rig,
	})
	weldTo(leftArm, leftGlove, CFrame.new(0, -0.74, 0))

	local rightArm = makePart({
		Name = "RightArm",
		Size = Vector3.new(0.8, 1.85, 0.8),
		Color = fatigueOlive,
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	local rightShoulder = weldTo(hrp, rightArm, CFrame.new(1.42, 0.05, 0), "RightShoulderWeld")

	local rightPatch = makePart({
		Name = "RightCamoPatch",
		Size = Vector3.new(0.84, 0.48, 0.62),
		Color = camoTan,
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	weldTo(rightArm, rightPatch, CFrame.new(0, 0.35, 0))

	local rightGlove = makePart({
		Name = "RightGlove",
		Size = Vector3.new(0.82, 0.42, 0.82),
		Color = bootColor,
		Parent = rig,
	})
	weldTo(rightArm, rightGlove, CFrame.new(0, -0.74, 0))

	-- Articulated Camo Combat Pants + Knee Pads + Black Combat Boots
	local leftLeg = makePart({
		Name = "LeftLeg",
		Size = Vector3.new(0.88, 1.9, 0.88),
		Color = Color3.fromRGB(70, 82, 54),
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	local leftHip = weldTo(hrp, leftLeg, CFrame.new(-0.5, -1.98, 0), "LeftHipWeld")

	local leftKnee = makePart({
		Name = "LeftKneePad",
		Size = Vector3.new(0.62, 0.42, 0.2),
		Color = camoDark,
		Parent = rig,
	})
	weldTo(leftLeg, leftKnee, CFrame.new(0, 0.05, -0.44))

	local leftBoot = makePart({
		Name = "LeftBoot",
		Size = Vector3.new(0.92, 0.56, 1.02),
		Color = bootColor,
		Parent = rig,
	})
	weldTo(leftLeg, leftBoot, CFrame.new(0, -0.68, -0.06))

	local rightLeg = makePart({
		Name = "RightLeg",
		Size = Vector3.new(0.88, 1.9, 0.88),
		Color = Color3.fromRGB(70, 82, 54),
		Material = Enum.Material.Fabric,
		Parent = rig,
	})
	local rightHip = weldTo(hrp, rightLeg, CFrame.new(0.5, -1.98, 0), "RightHipWeld")

	local rightKnee = makePart({
		Name = "RightKneePad",
		Size = Vector3.new(0.62, 0.42, 0.2),
		Color = camoDark,
		Parent = rig,
	})
	weldTo(rightLeg, rightKnee, CFrame.new(0, 0.05, -0.44))

	local rightBoot = makePart({
		Name = "RightBoot",
		Size = Vector3.new(0.92, 0.56, 1.02),
		Color = bootColor,
		Parent = rig,
	})
	weldTo(rightLeg, rightBoot, CFrame.new(0, -0.68, -0.06))

	-- Give the lead squad member (index 1) a short comedic callout billboard
	local statusLabel: TextLabel? = nil
	if index == 1 then
		local bGui = Instance.new("BillboardGui")
		bGui.Name = "CrewCalloutBillboard"
		bGui.Adornee = head
		bGui.Size = UDim2.fromOffset(205, 38)
		bGui.StudsOffset = Vector3.new(0, 2.6, 0)
		bGui.MaxDistance = 75
		bGui.AlwaysOnTop = true
		bGui.Parent = rig

		local lbl = Instance.new("TextLabel")
		lbl.Name = "StatusLabel"
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundColor3 = Color3.fromRGB(48, 60, 40)
		lbl.BackgroundTransparency = 0.1
		lbl.TextColor3 = Color3.fromRGB(255, 228, 115)
		lbl.Font = Enum.Font.FredokaOne
		lbl.Text = "🪖 MOVE OUT! GET IN THE VAN!"
		lbl.TextScaled = true
		lbl.Parent = bGui

		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 8)
		corner.Parent = lbl

		statusLabel = lbl
	end

	return {
		Model = rig,
		Root = hrp,
		LeftShoulderWeld = leftShoulder,
		RightShoulderWeld = rightShoulder,
		LeftHipWeld = leftHip,
		RightHipWeld = rightHip,
		NeckWeld = neckWeld,
		StatusLabel = statusLabel,
	}
end

--[[
	Updates a Bus Crew member's walking stride and arm pose (normal swing vs. carrying/lifting).
]]
function BusRemovalRigBuilder.SetCrewPose(crew: BusCrewRig, walkPhase: number, isCarrying: boolean)
	if not crew.Root or not crew.Root.Parent then
		return
	end

	local stride = math.sin(walkPhase) * math.rad(32)
	crew.LeftHipWeld.C0 = CFrame.new(-0.5, -1.98, 0) * CFrame.Angles(stride, 0, 0)
	crew.RightHipWeld.C0 = CFrame.new(0.5, -1.98, 0) * CFrame.Angles(-stride, 0, 0)

	if isCarrying then
		-- Both arms raised forward/upward to hoist the adult patrol
		crew.LeftShoulderWeld.C0 = CFrame.new(-1.42, 0.55, -0.55) * CFrame.Angles(math.rad(130), 0, math.rad(10))
		crew.RightShoulderWeld.C0 = CFrame.new(1.42, 0.55, -0.55) * CFrame.Angles(math.rad(130), 0, math.rad(-10))
	else
		crew.LeftShoulderWeld.C0 = CFrame.new(-1.42, 0.05, 0) * CFrame.Angles(-stride * 0.85, 0, 0)
		crew.RightShoulderWeld.C0 = CFrame.new(1.42, 0.05, 0) * CFrame.Angles(stride * 0.85, 0, 0)
	end
end

return BusRemovalRigBuilder
