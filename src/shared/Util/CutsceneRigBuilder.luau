--!strict
--[[
	CutsceneRigBuilder.luau
	Procedural 3D builder and animator for the flying Santa Sleigh, articulated Reindeer team,
	and outcome-specific VFX (stardust trails, celebratory confetti, chaos smoke/debris)
	used during Level Start and Level End cutscenes.
]]

local Debris = game:GetService("Debris")

local CutsceneRigBuilder = {}

export type ReindeerEntry = {
	Root: BasePart,
	BaseOffset: CFrame,
	PhaseOffset: number,
	FrontLeftWeld: Weld,
	FrontRightWeld: Weld,
	BackLeftWeld: Weld,
	BackRightWeld: Weld,
	NeckWeld: Weld,
	TailWeld: Weld,
}

export type FlyingSleighRig = {
	Model: Model,
	SleighRoot: BasePart,
	Reindeer: { ReindeerEntry },
	SparkleEmitter: ParticleEmitter,
	SmokeEmitter: ParticleEmitter,
	Trail: Trail,
	HeadlampLight: PointLight,
	SantaHatPart: BasePart?,
	SantaRootWeld: Weld?,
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
	part.CastShadow = false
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

local function buildSantaDriver(sleighRoot: BasePart, parent: Instance): (BasePart, Weld)
	-- Festive Santa figure seated at the front of the sleigh holding the reins
	local torso = makePart({
		Name = "SantaTorso",
		Size = Vector3.new(2.2, 2.5, 1.4),
		Color = Color3.fromRGB(210, 30, 42),
		Parent = parent,
	})
	local torsoWeld = weldTo(sleighRoot, torso, CFrame.new(0, 2.2, -1.6), "SantaTorsoWeld")

	local belt = makePart({
		Name = "SantaBelt",
		Size = Vector3.new(2.3, 0.45, 1.5),
		Color = Color3.fromRGB(28, 28, 34),
		Parent = parent,
	})
	weldTo(torso, belt, CFrame.new(0, -0.45, 0))

	local buckle = makePart({
		Name = "SantaBuckle",
		Size = Vector3.new(0.65, 0.52, 0.18),
		Color = Color3.fromRGB(255, 210, 65),
		Material = Enum.Material.Metal,
		Parent = parent,
	})
	weldTo(belt, buckle, CFrame.new(0, 0, -0.78))

	local trim = makePart({
		Name = "SantaCoatTrim",
		Size = Vector3.new(0.45, 2.4, 1.48),
		Color = Color3.fromRGB(245, 248, 255),
		Parent = parent,
	})
	weldTo(torso, trim, CFrame.new(0, 0, -0.02))

	local head = makePart({
		Name = "SantaHead",
		Size = Vector3.new(1.5, 1.5, 1.5),
		Color = Color3.fromRGB(255, 214, 180),
		Shape = Enum.PartType.Ball,
		Parent = parent,
	})
	weldTo(torso, head, CFrame.new(0, 1.95, 0))

	local beard = makePart({
		Name = "SantaBeard",
		Size = Vector3.new(1.55, 1.25, 0.85),
		Color = Color3.fromRGB(250, 252, 255),
		Shape = Enum.PartType.Ball,
		Parent = parent,
	})
	weldTo(head, beard, CFrame.new(0, -0.45, -0.58))

	local hatBrim = makePart({
		Name = "SantaHatBrim",
		Size = Vector3.new(1.75, 0.35, 1.75),
		Color = Color3.fromRGB(250, 252, 255),
		Parent = parent,
	})
	weldTo(head, hatBrim, CFrame.new(0, 0.65, 0))

	local hatCone = makePart({
		Name = "SantaHatCone",
		Size = Vector3.new(1.3, 1.3, 1.3),
		Color = Color3.fromRGB(215, 28, 40),
		Parent = parent,
	})
	weldTo(hatBrim, hatCone, CFrame.new(0, 0.65, 0.18) * CFrame.Angles(math.rad(-18), 0, 0))

	local pom = makePart({
		Name = "SantaHatPom",
		Size = Vector3.new(0.55, 0.55, 0.55),
		Color = Color3.fromRGB(255, 255, 255),
		Shape = Enum.PartType.Ball,
		Parent = parent,
	})
	weldTo(hatCone, pom, CFrame.new(0, 0.65, 0.45))

	-- Arms reaching forward to hold the reins
	for _, xSide in ipairs({ -1.35, 1.35 }) do
		local arm = makePart({
			Name = if xSide < 0 then "SantaLeftArm" else "SantaRightArm",
			Size = Vector3.new(0.65, 1.9, 0.65),
			Color = Color3.fromRGB(210, 30, 42),
			Parent = parent,
		})
		weldTo(
			torso,
			arm,
			CFrame.new(xSide, 0.45, -0.65) * CFrame.Angles(math.rad(68), 0, math.rad(if xSide < 0 then 12 else -12))
		)

		local mitten = makePart({
			Name = "SantaMitten",
			Size = Vector3.new(0.65, 0.65, 0.65),
			Color = Color3.fromRGB(35, 135, 65),
			Shape = Enum.PartType.Ball,
			Parent = parent,
		})
		weldTo(arm, mitten, CFrame.new(0, -1.0, 0))
	end

	return hatCone, torsoWeld
end

local function buildSingleReindeer(
	parent: Instance,
	index: number,
	isLead: boolean,
	baseOffset: CFrame,
	sleighRoot: BasePart
): ReindeerEntry
	local coatColor = if isLead
		then Color3.fromRGB(152, 96, 54)
		elseif index % 2 == 0 then Color3.fromRGB(132, 82, 46)
		else Color3.fromRGB(165, 108, 62)

	local body = makePart({
		Name = "ReindeerBody_" .. tostring(index),
		Size = Vector3.new(1.6, 1.5, 3.4),
		Color = coatColor,
		Anchored = true,
		Parent = parent,
	})
	body.CFrame = sleighRoot.CFrame * baseOffset

	-- Festive red harness collar with golden bell
	local collar = makePart({
		Name = "HarnessCollar",
		Size = Vector3.new(1.72, 1.62, 0.45),
		Color = Color3.fromRGB(205, 32, 42),
		Parent = parent,
	})
	weldTo(body, collar, CFrame.new(0, 0.05, -1.15))

	local bell = makePart({
		Name = "JingleBell",
		Size = Vector3.new(0.45, 0.45, 0.45),
		Color = Color3.fromRGB(255, 215, 70),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		Parent = parent,
	})
	weldTo(collar, bell, CFrame.new(0, -0.85, -0.15))

	-- Neck & Head
	local neck = makePart({
		Name = "ReindeerNeck",
		Size = Vector3.new(0.95, 1.65, 0.95),
		Color = coatColor,
		Parent = parent,
	})
	local neckWeld = weldTo(body, neck, CFrame.new(0, 1.05, -1.45) * CFrame.Angles(math.rad(-22), 0, 0), "NeckWeld")

	local head = makePart({
		Name = "ReindeerHead",
		Size = Vector3.new(1.05, 1.0, 1.75),
		Color = coatColor,
		Parent = parent,
	})
	weldTo(neck, head, CFrame.new(0, 0.78, -0.55) * CFrame.Angles(math.rad(22), 0, 0))

	-- Nose (Glowing Rudolph red nose on lead reindeer!)
	local nose = makePart({
		Name = "ReindeerNose",
		Size = Vector3.new(0.42, 0.42, 0.42),
		Color = if isLead then Color3.fromRGB(255, 35, 35) else Color3.fromRGB(45, 32, 26),
		Material = if isLead then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		Shape = Enum.PartType.Ball,
		Parent = parent,
	})
	weldTo(head, nose, CFrame.new(0, 0.05, -0.92))

	if isLead then
		local rudolphLight = Instance.new("PointLight")
		rudolphLight.Color = Color3.fromRGB(255, 65, 65)
		rudolphLight.Brightness = 2.2
		rudolphLight.Range = 18
		rudolphLight.Shadows = false
		rudolphLight.Parent = nose
	end

	-- Eyes
	for _, xSide in ipairs({ -0.45, 0.45 }) do
		local eye = makePart({
			Name = "ReindeerEye",
			Size = Vector3.new(0.2, 0.22, 0.2),
			Color = Color3.fromRGB(20, 20, 24),
			Parent = parent,
		})
		weldTo(head, eye, CFrame.new(xSide, 0.22, -0.35))
	end

	-- Antlers
	for _, xSide in ipairs({ -0.45, 0.45 }) do
		local mainAntler = makePart({
			Name = "AntlerMain",
			Size = Vector3.new(0.18, 1.45, 0.18),
			Color = Color3.fromRGB(220, 195, 155),
			Parent = parent,
		})
		weldTo(
			head,
			mainAntler,
			CFrame.new(xSide, 0.95, 0.2) * CFrame.Angles(math.rad(-15), 0, math.rad(if xSide < 0 then 28 else -28))
		)

		local tine = makePart({
			Name = "AntlerTine",
			Size = Vector3.new(0.14, 0.7, 0.14),
			Color = Color3.fromRGB(220, 195, 155),
			Parent = parent,
		})
		weldTo(
			mainAntler,
			tine,
			CFrame.new(if xSide < 0 then -0.18 else 0.18, 0.15, -0.22) * CFrame.Angles(math.rad(38), 0, 0)
		)
	end

	-- White Tail
	local tail = makePart({
		Name = "ReindeerTail",
		Size = Vector3.new(0.48, 0.65, 0.48),
		Color = Color3.fromRGB(245, 240, 232),
		Parent = parent,
	})
	local tailWeld = weldTo(body, tail, CFrame.new(0, 0.35, 1.75) * CFrame.Angles(math.rad(35), 0, 0), "TailWeld")

	-- Articulated Legs for galloping animation
	local function makeLeg(name: string, offset: CFrame): Weld
		local leg = makePart({
			Name = name,
			Size = Vector3.new(0.42, 1.85, 0.42),
			Color = coatColor,
			Parent = parent,
		})
		local hoof = makePart({
			Name = name .. "Hoof",
			Size = Vector3.new(0.46, 0.35, 0.5),
			Color = Color3.fromRGB(38, 30, 26),
			Parent = parent,
		})
		weldTo(leg, hoof, CFrame.new(0, -0.95, -0.04))
		return weldTo(body, leg, offset, name .. "Weld")
	end

	local flWeld = makeLeg("FrontLeftLeg", CFrame.new(-0.55, -1.15, -1.15))
	local frWeld = makeLeg("FrontRightLeg", CFrame.new(0.55, -1.15, -1.15))
	local blWeld = makeLeg("BackLeftLeg", CFrame.new(-0.55, -1.15, 1.15))
	local brWeld = makeLeg("BackRightLeg", CFrame.new(0.55, -1.15, 1.15))

	-- Glowing gold harness rein connecting reindeer collar to sleigh front
	local att0 = Instance.new("Attachment")
	att0.Position = Vector3.new(0, 0.15, 0.25)
	att0.Parent = collar

	local att1 = Instance.new("Attachment")
	att1.Position = Vector3.new(if baseOffset.Position.X < 0 then -2.4 else 2.4, 1.4, -4.6)
	att1.Parent = sleighRoot

	local rein = Instance.new("Beam")
	rein.Name = "GoldRein_" .. tostring(index)
	rein.Attachment0 = att0
	rein.Attachment1 = att1
	rein.Color = ColorSequence.new(Color3.fromRGB(255, 215, 95))
	rein.Width0 = 0.14
	rein.Width1 = 0.14
	rein.FaceCamera = true
	rein.LightEmission = 0.45
	rein.Parent = collar

	return {
		Root = body,
		BaseOffset = baseOffset,
		PhaseOffset = index * 0.65,
		FrontLeftWeld = flWeld,
		FrontRightWeld = frWeld,
		BackLeftWeld = blWeld,
		BackRightWeld = brWeld,
		NeckWeld = neckWeld,
		TailWeld = tailWeld,
	}
end

--[[
	Builds the complete flying Santa Sleigh & 6-Reindeer team rig at `initialCF`.
]]
function CutsceneRigBuilder.BuildFlyingSleighRig(parent: Instance, initialCF: CFrame): FlyingSleighRig
	local model = Instance.new("Model")
	model.Name = "CutsceneFlyingSleighRig"
	model.Parent = parent

	-- Anchored primary sleigh hull
	local sleighRoot = makePart({
		Name = "SleighRoot",
		Size = Vector3.new(7.4, 2.8, 9.6),
		Color = Color3.fromRGB(198, 32, 44),
		Anchored = true,
		Parent = model,
	})
	sleighRoot.CFrame = initialCF
	model.PrimaryPart = sleighRoot

	-- Gold side trim rails
	for _, xSide in ipairs({ -3.8, 3.8 }) do
		local rail = makePart({
			Name = "GoldTrimRail",
			Size = Vector3.new(0.32, 0.65, 9.8),
			Color = Color3.fromRGB(248, 204, 68),
			Material = Enum.Material.Metal,
			Parent = model,
		})
		weldTo(sleighRoot, rail, CFrame.new(xSide, 1.25, 0))

		-- Curved golden sleigh runners
		local runner = makePart({
			Name = "SleighRunner",
			Size = Vector3.new(0.48, 0.48, 12.6),
			Color = Color3.fromRGB(248, 204, 68),
			Material = Enum.Material.Metal,
			Parent = model,
		})
		weldTo(sleighRoot, runner, CFrame.new(xSide * 0.92, -2.05, -0.35))

		local runnerCurl = makePart({
			Name = "RunnerCurl",
			Size = Vector3.new(0.48, 1.85, 0.48),
			Color = Color3.fromRGB(248, 204, 68),
			Material = Enum.Material.Metal,
			Parent = model,
		})
		weldTo(sleighRoot, runnerCurl, CFrame.new(xSide * 0.92, -1.35, -6.55) * CFrame.Angles(math.rad(-26), 0, 0))

		for _, zStrut in ipairs({ -3.2, 2.8 }) do
			local strut = makePart({
				Name = "RunnerStrut",
				Size = Vector3.new(0.35, 1.35, 0.35),
				Color = Color3.fromRGB(220, 175, 52),
				Material = Enum.Material.Metal,
				Parent = model,
			})
			weldTo(sleighRoot, strut, CFrame.new(xSide * 0.92, -1.45, zStrut))
		end
	end

	-- Sleigh curved backrest & front dashboard
	local backrest = makePart({
		Name = "SleighBackrest",
		Size = Vector3.new(7.6, 3.4, 1.1),
		Color = Color3.fromRGB(248, 204, 68),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	weldTo(sleighRoot, backrest, CFrame.new(0, 2.2, 4.45) * CFrame.Angles(math.rad(14), 0, 0))

	local dashboard = makePart({
		Name = "SleighDashboard",
		Size = Vector3.new(7.4, 2.0, 0.9),
		Color = Color3.fromRGB(180, 26, 36),
		Parent = model,
	})
	weldTo(sleighRoot, dashboard, CFrame.new(0, 1.45, -4.6) * CFrame.Angles(math.rad(-18), 0, 0))

	-- Overflowing Gift Sack + colorful presents in the back
	local giftSack = makePart({
		Name = "GiftSack",
		Size = Vector3.new(5.2, 4.4, 4.2),
		Color = Color3.fromRGB(165, 110, 62),
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	weldTo(sleighRoot, giftSack, CFrame.new(0, 2.55, 2.05))

	local giftSpecs = {
		{ Offset = CFrame.new(-1.5, 4.1, 1.8) * CFrame.Angles(0, math.rad(18), math.rad(-12)), Color = Color3.fromRGB(65, 195, 110) },
		{ Offset = CFrame.new(1.4, 4.2, 2.3) * CFrame.Angles(math.rad(10), math.rad(-25), 0), Color = Color3.fromRGB(80, 170, 255) },
		{ Offset = CFrame.new(0.1, 4.5, 1.2) * CFrame.Angles(math.rad(-8), math.rad(12), math.rad(8)), Color = Color3.fromRGB(255, 210, 75) },
	}
	for idx, spec in ipairs(giftSpecs) do
		local gift = makePart({
			Name = "SleighGift_" .. tostring(idx),
			Size = Vector3.new(1.5, 1.4, 1.5),
			Color = spec.Color,
			Parent = model,
		})
		weldTo(sleighRoot, gift, spec.Offset)
	end

	-- Glowing golden sleigh headlamp
	local headlamp = makePart({
		Name = "SleighHeadlamp",
		Size = Vector3.new(1.45, 1.45, 0.7),
		Color = Color3.fromRGB(255, 240, 175),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	weldTo(sleighRoot, headlamp, CFrame.new(0, 0.9, -5.05))

	local headlampLight = Instance.new("PointLight")
	headlampLight.Color = Color3.fromRGB(255, 232, 165)
	headlampLight.Brightness = 1.8
	headlampLight.Range = 36
	headlampLight.Shadows = false
	headlampLight.Parent = headlamp

	-- Santa Driver seated in the sleigh
	local santaHat, santaWeld = buildSantaDriver(sleighRoot, model)

	-- Magical Stardust Sparkle Emitter behind the sleigh
	local sparkleEmitter = Instance.new("ParticleEmitter")
	sparkleEmitter.Name = "StardustSparkles"
	sparkleEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 160)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(165, 235, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
	})
	sparkleEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.6, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkleEmitter.LightEmission = 0.85
	sparkleEmitter.Lifetime = NumberRange.new(0.8, 1.6)
	sparkleEmitter.Rate = 48
	sparkleEmitter.Speed = NumberRange.new(4, 10)
	sparkleEmitter.SpreadAngle = Vector2.new(35, 35)
	sparkleEmitter.Parent = sleighRoot

	-- Comic Chaos Smoke Emitter (disabled by default, enabled on Chaos/Busted endings)
	local smokeEmitter = Instance.new("ParticleEmitter")
	smokeEmitter.Name = "ChaosSmoke"
	smokeEmitter.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(65, 55, 55)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 120, 45)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 40, 46)),
	})
	smokeEmitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.5),
		NumberSequenceKeypoint.new(0.6, 4.2),
		NumberSequenceKeypoint.new(1, 6.0),
	})
	smokeEmitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	smokeEmitter.Lifetime = NumberRange.new(0.9, 1.8)
	smokeEmitter.Rate = 32
	smokeEmitter.Speed = NumberRange.new(6, 14)
	smokeEmitter.SpreadAngle = Vector2.new(45, 45)
	smokeEmitter.Enabled = false
	smokeEmitter.Parent = sleighRoot

	-- Glowing Ribbon Trail behind the runners
	local trailAtt0 = Instance.new("Attachment")
	trailAtt0.Position = Vector3.new(-3.2, -1.8, 5.2)
	trailAtt0.Parent = sleighRoot

	local trailAtt1 = Instance.new("Attachment")
	trailAtt1.Position = Vector3.new(3.2, -1.8, 5.2)
	trailAtt1.Parent = sleighRoot

	local trail = Instance.new("Trail")
	trail.Name = "MagicSleighTrail"
	trail.Attachment0 = trailAtt0
	trail.Attachment1 = trailAtt1
	trail.Lifetime = 1.4
	trail.LightEmission = 0.7
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 225, 110)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(135, 225, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.Parent = sleighRoot

	-- 6 Articulated Reindeer hitched in 3 pairs in front of the sleigh (-Z is forward)
	local reindeerSpecs = {
		{ X = -2.4, Y = 0.2, Z = -12.0, IsLead = false },
		{ X = 2.4, Y = 0.2, Z = -12.0, IsLead = false },
		{ X = -2.5, Y = 0.5, Z = -19.5, IsLead = false },
		{ X = 2.5, Y = 0.5, Z = -19.5, IsLead = false },
		{ X = -2.2, Y = 0.8, Z = -27.0, IsLead = true }, -- Lead pair (Rudolph on left!)
		{ X = 2.2, Y = 0.8, Z = -27.0, IsLead = false },
	}

	local reindeerList: { ReindeerEntry } = {}
	for idx, spec in ipairs(reindeerSpecs) do
		local offset = CFrame.new(spec.X, spec.Y, spec.Z)
		local entry = buildSingleReindeer(model, idx, spec.IsLead, offset, sleighRoot)
		table.insert(reindeerList, entry)
	end

	return {
		Model = model,
		SleighRoot = sleighRoot,
		Reindeer = reindeerList,
		SparkleEmitter = sparkleEmitter,
		SmokeEmitter = smokeEmitter,
		Trail = trail,
		HeadlampLight = headlampLight,
		SantaHatPart = santaHat,
		SantaRootWeld = santaWeld,
	}
end

--[[
	Positions the sleigh at `sleighCF` and animates all reindeer with galloping legs & gentle flight bobbing.
	`chaosFactor` (0 = smooth heroic flight, 1 = erratic panicked weaving).
]]
function CutsceneRigBuilder.UpdateFlightPose(
	rig: FlyingSleighRig,
	sleighCF: CFrame,
	elapsed: number,
	gallopSpeed: number,
	chaosFactor: number
)
	if not rig.SleighRoot or not rig.SleighRoot.Parent then
		return
	end

	rig.SleighRoot.CFrame = sleighCF

	-- Subtle driver bobbing / panic lean
	if rig.SantaRootWeld then
		local leanZ = if chaosFactor > 0.1
			then math.sin(elapsed * 11) * math.rad(16) * chaosFactor
			else math.sin(elapsed * 3.5) * math.rad(4)
		local bobY = math.sin(elapsed * 6) * 0.12
		rig.SantaRootWeld.C0 = CFrame.new(0, 2.2 + bobY, -1.6) * CFrame.Angles(0, 0, leanZ)
	end

	for idx, deer in ipairs(rig.Reindeer) do
		if deer.Root and deer.Root.Parent then
			local phase = elapsed * gallopSpeed + deer.PhaseOffset
			local bobY = math.sin(phase) * (0.55 + chaosFactor * 0.45)
			local weaveX = if chaosFactor > 0.05
				then math.sin(elapsed * 7.5 + idx * 1.4) * 1.45 * chaosFactor
				else 0
			local pitch = math.cos(phase) * math.rad(10 + chaosFactor * 12)
			local roll = if chaosFactor > 0.05
				then math.sin(elapsed * 9 + idx) * math.rad(18) * chaosFactor
				else math.sin(phase * 0.5) * math.rad(4)

			deer.Root.CFrame = sleighCF
				* deer.BaseOffset
				* CFrame.new(weaveX, bobY, 0)
				* CFrame.Angles(pitch, 0, roll)

			local frontSwing = math.sin(phase) * math.rad(42)
			local backSwing = math.sin(phase + math.pi * 0.85) * math.rad(42)

			deer.FrontLeftWeld.C0 = CFrame.new(-0.55, -1.15, -1.15) * CFrame.Angles(frontSwing, 0, 0)
			deer.FrontRightWeld.C0 = CFrame.new(0.55, -1.15, -1.15) * CFrame.Angles(frontSwing * 0.88 + 0.15, 0, 0)
			deer.BackLeftWeld.C0 = CFrame.new(-0.55, -1.15, 1.15) * CFrame.Angles(backSwing, 0, 0)
			deer.BackRightWeld.C0 = CFrame.new(0.55, -1.15, 1.15) * CFrame.Angles(backSwing * 0.88 - 0.15, 0, 0)
			deer.NeckWeld.C0 = CFrame.new(0, 1.05, -1.45) * CFrame.Angles(math.rad(-22) - pitch * 0.5, 0, 0)
			deer.TailWeld.C0 = CFrame.new(0, 0.35, 1.75) * CFrame.Angles(math.rad(35 + math.sin(phase * 2) * 14), 0, 0)
		end
	end
end

--[[
	Spawns a brief burst of falling coal chunks / tumbling presents behind the sleigh during Chaos endings.
]]
function CutsceneRigBuilder.SpawnChaosDebris(originCF: CFrame, parent: Instance)
	local isCoal = math.random() < 0.55
	local piece = Instance.new("Part")
	piece.Name = if isCoal then "FallingChaosCoal" else "FallingChaosGift"
	piece.Size = if isCoal then Vector3.new(1.1, 0.9, 1.1) else Vector3.new(1.4, 1.3, 1.4)
	piece.Color = if isCoal
		then Color3.fromRGB(36, 36, 42)
		else Color3.fromHSV(math.random(), 0.75, 0.95)
	piece.Material = if isCoal then Enum.Material.Slate else Enum.Material.SmoothPlastic
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.Anchored = false
	piece.CFrame = originCF * CFrame.new(math.random(-2, 2), 1.5, 4.5)
	piece.AssemblyLinearVelocity = Vector3.new(math.random(-14, 14), math.random(4, 12), math.random(-14, 14))
	piece.AssemblyAngularVelocity = Vector3.new(math.random(-8, 8), math.random(-8, 8), math.random(-8, 8))
	piece.Parent = parent
	Debris:AddItem(piece, 2.2)
end

--[[
	Spawns a golden snow/confetti burst at a touchdown or heroic takeoff location.
]]
function CutsceneRigBuilder.SpawnTouchdownSnowBurst(position: Vector3, parent: Instance, golden: boolean)
	local anchor = makePart({
		Name = "CutsceneSnowBurstAnchor",
		Size = Vector3.new(1, 1, 1),
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		Anchored = true,
		Parent = parent,
	})
	anchor.CFrame = CFrame.new(position)

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = if golden
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 230, 95)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(115, 255, 165)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
		})
		else ColorSequence.new(Color3.fromRGB(235, 248, 255))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.8, 1.5)
	emitter.Speed = NumberRange.new(12, 26)
	emitter.SpreadAngle = Vector2.new(75, 75)
	emitter.LightEmission = if golden then 0.7 else 0.2
	emitter.Parent = anchor
	emitter:Emit(if golden then 55 else 40)

	Debris:AddItem(anchor, 2.0)
end

return CutsceneRigBuilder
