--!strict
--[[
	NPCService.luau
	Spawns NPCs per house across randomized room hiding spots, manages the two-stage
	interactive action lock (BeginNPCAction -> ExecuteNPCAction / CancelNPCAction),
	evaluates Gift/Punishment outcomes via ScoreService, and executes server-side 3D props,
	articulated limb animations, physics, and particle effects.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local NPCConfig = require(Shared:WaitForChild("Config"):WaitForChild("NPCConfig"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))

local ScoreService = require(script.Parent.ScoreService)

export type ActiveNPCRecord = {
	MatchId: string,
	Data: Types.NPCData,
	Model: Model,
	RNG: Random,
	InActionByUserId: number?,
	StagedCategory: Types.ActionCategory?,
	StagedItemId: Types.ActionItemId?,
	StagedProp: Instance?,
	ActionTimeoutThread: thread?,
}

export type OnNPCResolvedCallback = (
	matchId: string,
	player: Player,
	npcData: Types.NPCData,
	evaluation: Types.ActionEvaluation
) -> ()

local NPCService = {}
local activeNPCs: { [string]: ActiveNPCRecord } = {}
local matchNPCIds: { [string]: { string } } = {}
local practiceSlotsById: { [string]: Types.PracticeDummySlot } = {}
local onResolvedCallback: OnNPCResolvedCallback? = nil

local function pickSeeded<T>(list: { T }, rng: Random): T
	return list[rng:NextInteger(1, #list)]
end

local function clearStagedState(record: ActiveNPCRecord)
	if record.ActionTimeoutThread then
		task.cancel(record.ActionTimeoutThread)
		record.ActionTimeoutThread = nil
	end
	if record.StagedProp and record.StagedProp.Parent then
		record.StagedProp:Destroy()
	end
	record.StagedProp = nil
	record.InActionByUserId = nil
	record.StagedCategory = nil
	record.StagedItemId = nil
	if record.Model and record.Model.Parent then
		record.Model:SetAttribute("InActionBy", nil)
		record.Model:SetAttribute("StagedItemId", nil)
	end
end

--[[
	Spawns the pre-execution staged 3D prop during the interactive prompt phase
	(e.g., ticking Explosive Fruitcake + Detonator box, or held PS5 Console Box).
]]
local function spawnStagedActionProp(
	npcModel: Model,
	category: Types.ActionCategory,
	itemId: Types.ActionItemId
): Instance?
	local hrp = npcModel.PrimaryPart
	if not hrp then
		return nil
	end

	local container = Instance.new("Model")
	container.Name = "StagedActionProp_" .. tostring(itemId)

	if itemId == "ExplosiveFruitcake" then
		-- Glowing ticking fruitcake placed on the floor in front of the NPC with fuse sparks
		local cake = Instance.new("Part")
		cake.Name = "ArmedFruitcake"
		cake.Size = Vector3.new(2.4, 1.4, 2.4)
		cake.Color = Color3.fromRGB(155, 75, 40)
		cake.Material = Enum.Material.SmoothPlastic
		cake.CFrame = hrp.CFrame * CFrame.new(0, -1.2, -2.8)
		cake.Anchored = true
		cake.CanCollide = false
		cake.Parent = container

		local beacon = Instance.new("Part")
		beacon.Name = "TickingBeacon"
		beacon.Shape = Enum.PartType.Ball
		beacon.Size = Vector3.new(0.75, 0.75, 0.75)
		beacon.Color = Color3.fromRGB(255, 40, 40)
		beacon.Material = Enum.Material.Neon
		beacon.CFrame = cake.CFrame * CFrame.new(0, 0.9, 0)
		beacon.Anchored = true
		beacon.CanCollide = false
		beacon.Parent = container

		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 70), Color3.fromRGB(255, 60, 30))
		sparks.Size = NumberSequence.new(0.35, 0)
		sparks.Lifetime = NumberRange.new(0.25, 0.5)
		sparks.Rate = 45
		sparks.Speed = NumberRange.new(5, 11)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Parent = beacon

		-- Red Detonator Plunger Box staged toward the player
		local detonator = Instance.new("Part")
		detonator.Name = "DetonatorBox"
		detonator.Size = Vector3.new(1.5, 1.8, 1.2)
		detonator.Color = Color3.fromRGB(210, 35, 40)
		detonator.Material = Enum.Material.SmoothPlastic
		detonator.CFrame = hrp.CFrame * CFrame.new(0, -0.5, -5.4)
		detonator.Anchored = true
		detonator.CanCollide = false
		detonator.Parent = container

		local plunger = Instance.new("Part")
		plunger.Name = "PlungerHandle"
		plunger.Size = Vector3.new(1.1, 0.35, 0.4)
		plunger.Color = Color3.fromRGB(255, 215, 65)
		plunger.Material = Enum.Material.Metal
		plunger.CFrame = detonator.CFrame * CFrame.new(0, 1.35, 0)
		plunger.Anchored = true
		plunger.CanCollide = false
		plunger.Parent = container

	elseif itemId == "CoalInDisguise" then
		-- Next-Gen PS5 Console Box held out in front of the NPC
		local ps5Box = Instance.new("Part")
		ps5Box.Name = "StagedPS5Box"
		ps5Box.Size = Vector3.new(2.8, 3.2, 1.3)
		ps5Box.Color = Color3.fromRGB(242, 246, 255)
		ps5Box.Material = Enum.Material.SmoothPlastic
		ps5Box.CFrame = hrp.CFrame * CFrame.new(0, 0.6, -3.2)
		ps5Box.Anchored = true
		ps5Box.CanCollide = false
		ps5Box.Parent = container

		local blueTrim = Instance.new("Part")
		blueTrim.Name = "PS5BlueAccent"
		blueTrim.Size = Vector3.new(2.85, 0.55, 1.35)
		blueTrim.Color = Color3.fromRGB(35, 115, 255)
		blueTrim.Material = Enum.Material.Neon
		blueTrim.CFrame = ps5Box.CFrame * CFrame.new(0, 1.1, 0)
		blueTrim.Anchored = true
		blueTrim.CanCollide = false
		blueTrim.Parent = container

	elseif itemId == "ClassicToyBox" then
		-- Open festive gift box with peeking mini star toy
		local box = Instance.new("Part")
		box.Name = "StagedToyBox"
		box.Size = Vector3.new(2.6, 2.0, 2.6)
		box.Color = Color3.fromRGB(55, 185, 90)
		box.Material = Enum.Material.SmoothPlastic
		box.CFrame = hrp.CFrame * CFrame.new(0, -1.0, -3.0)
		box.Anchored = true
		box.CanCollide = false
		box.Parent = container

		local starToy = Instance.new("Part")
		starToy.Name = "PeekingToy"
		starToy.Shape = Enum.PartType.Ball
		starToy.Size = Vector3.new(1.1, 1.1, 1.1)
		starToy.Color = Color3.fromRGB(255, 215, 65)
		starToy.Material = Enum.Material.SmoothPlastic
		starToy.CFrame = box.CFrame * CFrame.new(0, 1.25, 0)
		starToy.Anchored = true
		starToy.CanCollide = false
		starToy.Parent = container

	elseif itemId == "OversizedTeddy" then
		-- Compact teddy plushie ready to inflate
		local miniBear = Instance.new("Part")
		miniBear.Name = "StagedMiniTeddy"
		miniBear.Shape = Enum.PartType.Ball
		miniBear.Size = Vector3.new(1.8, 2.0, 1.6)
		miniBear.Color = Color3.fromRGB(185, 118, 65)
		miniBear.Material = Enum.Material.Fabric
		miniBear.CFrame = hrp.CFrame * CFrame.new(0, -1.0, -3.2)
		miniBear.Anchored = true
		miniBear.CanCollide = false
		miniBear.Parent = container

	elseif itemId == "CandyPunch" then
		-- Red-and-white peppermint KO floor reticle in front of the NPC
		local ring = Instance.new("Part")
		ring.Name = "CandyPunchTarget"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.2, 4.2, 4.2)
		ring.Color = Color3.fromRGB(245, 55, 85)
		ring.Material = Enum.Material.Neon
		ring.Transparency = 0.25
		ring.CFrame = (hrp.CFrame * CFrame.new(0, -2.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Anchored = true
		ring.CanCollide = false
		ring.Parent = container

	elseif itemId == "GiftMummyWrap" then
		-- Festive wrapping ribbon ring ready at the NPC's boots
		local ring = Instance.new("Part")
		ring.Name = "StagedRibbonRing"
		ring.Shape = Enum.PartType.Cylinder
		ring.Size = Vector3.new(0.45, 3.8, 3.8)
		ring.Color = Color3.fromRGB(235, 55, 85)
		ring.Material = Enum.Material.Fabric
		ring.CFrame = (hrp.CFrame * CFrame.new(0, -2.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		ring.Anchored = true
		ring.CanCollide = false
		ring.Parent = container

	elseif itemId == "EggnogSlip" then
		-- Spiced eggnog mug + banana peel staged near feet
		local mug = Instance.new("Part")
		mug.Name = "StagedEggnogMug"
		mug.Shape = Enum.PartType.Cylinder
		mug.Size = Vector3.new(1.2, 1.0, 1.0)
		mug.Color = Color3.fromRGB(250, 238, 195)
		mug.Material = Enum.Material.SmoothPlastic
		mug.CFrame = (hrp.CFrame * CFrame.new(0.9, -1.9, -3.0)) * CFrame.Angles(0, 0, math.rad(90))
		mug.Anchored = true
		mug.CanCollide = false
		mug.Parent = container

		local peel = Instance.new("Part")
		peel.Name = "StagedBananaPeel"
		peel.Size = Vector3.new(1.5, 0.45, 1.5)
		peel.Color = Color3.fromRGB(255, 225, 45)
		peel.Material = Enum.Material.SmoothPlastic
		peel.CFrame = hrp.CFrame * CFrame.new(-0.7, -2.2, -3.0)
		peel.Anchored = true
		peel.CanCollide = false
		peel.Parent = container

	elseif itemId == "CoalLauncher" then
		-- Aim lock reticle under the naughty NPC
		local reticle = Instance.new("Part")
		reticle.Name = "CoalTargetReticle"
		reticle.Shape = Enum.PartType.Cylinder
		reticle.Size = Vector3.new(0.18, 4.4, 4.4)
		reticle.Color = Color3.fromRGB(255, 95, 45)
		reticle.Material = Enum.Material.Neon
		reticle.Transparency = 0.35
		reticle.CFrame = (hrp.CFrame * CFrame.new(0, -2.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
		reticle.Anchored = true
		reticle.CanCollide = false
		reticle.Parent = container

	else
		local itemDef = ActionConfig.GetItem(category, itemId)
		local accent = if itemDef then itemDef.AccentColor else Color3.fromRGB(255, 215, 80)

		local stagedPart = Instance.new("Part")
		stagedPart.Name = "StagedPropPart"
		stagedPart.Size = Vector3.new(2.0, 2.0, 2.0)
		stagedPart.Color = accent
		stagedPart.Material = Enum.Material.SmoothPlastic
		stagedPart.Transparency = 0.1
		stagedPart.CFrame = hrp.CFrame * CFrame.new(0, 0.4, -3.2)
		stagedPart.Anchored = true
		stagedPart.CanCollide = false
		stagedPart.Parent = container
	end

	container.Parent = npcModel
	return container
end

--[[
	Plays procedural articulated limb & jump animations on the NPC rig for the locked reaction sequence.
]]
local function playNPCReactionAnimation(
	npcModel: Model,
	animType: Types.ReactionAnimationType,
	category: Types.ActionCategory,
	itemId: Types.ActionItemId
)
	local hrp = npcModel.PrimaryPart :: Part?
	if not hrp then
		return
	end

	local scale = tonumber(npcModel:GetAttribute("RigScale")) or 1
	local leftShoulder = hrp:FindFirstChild("LeftShoulderWeld") :: Weld?
	local rightShoulder = hrp:FindFirstChild("RightShoulderWeld") :: Weld?
	local neck = hrp:FindFirstChild("NeckWeld") :: Weld?

	if animType == "Cheer" or (category == "Gift" and itemId == "CoalInDisguise") then
		-- Raise both arms high in joy and jump repeatedly!
		if leftShoulder and rightShoulder then
			TweenService:Create(
				leftShoulder,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-1.45 * scale, 0.85 * scale, -0.35 * scale) * CFrame.Angles(math.rad(155), 0, math.rad(-15)) }
			):Play()
			TweenService:Create(
				rightShoulder,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(1.45 * scale, 0.85 * scale, -0.35 * scale) * CFrame.Angles(math.rad(155), 0, math.rad(15)) }
			):Play()
		end
		if neck then
			TweenService:Create(
				neck,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(0, 1.95 * scale, 0) * CFrame.Angles(math.rad(12), 0, 0) }
			):Play()
		end

		local baseCF = hrp.CFrame
		task.spawn(function()
			for _ = 1, 4 do
				if not hrp.Parent or not hrp.Anchored then
					break
				end
				local upTween = TweenService:Create(
					hrp,
					TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ CFrame = baseCF * CFrame.new(0, 1.65, 0) * CFrame.Angles(0, math.rad(8), 0) }
				)
				upTween:Play()
				task.wait(0.16)
				if not hrp.Parent or not hrp.Anchored then
					break
				end
				local downTween = TweenService:Create(
					hrp,
					TweenInfo.new(0.16, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
					{ CFrame = baseCF }
				)
				downTween:Play()
				task.wait(0.18)
			end
		end)

	elseif animType == "CartoonShock" then
		-- Flail arms wide in shock
		if leftShoulder and rightShoulder then
			TweenService:Create(
				leftShoulder,
				TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-1.6 * scale, 0.7 * scale, 0) * CFrame.Angles(math.rad(120), 0, math.rad(-45)) }
			):Play()
			TweenService:Create(
				rightShoulder,
				TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(1.6 * scale, 0.7 * scale, 0) * CFrame.Angles(math.rad(120), 0, math.rad(45)) }
			):Play()
		end

	elseif animType == "Cry" then
		-- Cover face / droop head in sadness
		if leftShoulder and rightShoulder then
			TweenService:Create(
				leftShoulder,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-1.1 * scale, 0.65 * scale, -0.55 * scale) * CFrame.Angles(math.rad(110), 0, math.rad(25)) }
			):Play()
			TweenService:Create(
				rightShoulder,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(1.1 * scale, 0.65 * scale, -0.55 * scale) * CFrame.Angles(math.rad(110), 0, math.rad(-25)) }
			):Play()
		end
		if neck then
			TweenService:Create(
				neck,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(0, 1.85 * scale, 0) * CFrame.Angles(math.rad(-22), 0, 0) }
			):Play()
		end

	elseif animType == "EvilLaugh" then
		if leftShoulder and rightShoulder then
			TweenService:Create(
				leftShoulder,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-1.45 * scale, 0.4 * scale, -0.4 * scale) * CFrame.Angles(math.rad(75), 0, 0) }
			):Play()
			TweenService:Create(
				rightShoulder,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(1.45 * scale, 0.4 * scale, -0.4 * scale) * CFrame.Angles(math.rad(75), 0, 0) }
			):Play()
		end
	end
end

--[[
	Helper to spawn orbiting dizzy stars above an NPC's head for comedic punishments.
]]
local function spawnDizzyStars(head: BasePart, parent: Instance)
	local stars = Instance.new("ParticleEmitter")
	stars.Name = "DizzyStars"
	stars.Color = ColorSequence.new(Color3.fromRGB(255, 235, 80), Color3.fromRGB(255, 165, 55))
	stars.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.8, 0.4),
		NumberSequenceKeypoint.new(1, 0),
	})
	stars.Lifetime = NumberRange.new(0.7, 1.1)
	stars.Rate = 18
	stars.Speed = NumberRange.new(2, 5)
	stars.SpreadAngle = Vector2.new(180, 60)
	stars.Parent = head
	Debris:AddItem(stars, 3.0)
end

--[[
	Spawns a 3D Gift prop in front of the NPC when a player completes the interactive Gift action.
]]
local function spawnGiftPropEffect(npcModel: Model, giftId: Types.GiftId, quality: Types.MinigameQuality)
	local hrp = npcModel.PrimaryPart
	if not hrp then
		return
	end

	local giftDef = ActionConfig.Gifts[giftId]
	local accent = if giftDef then giftDef.AccentColor else Color3.fromRGB(85, 215, 115)
	local particleRate = if quality == "Perfect" then 70 elseif quality == "Great" then 55 else 42

	local prop = Instance.new("Part")
	prop.Name = "DeliveredGift_" .. giftId
	prop.Material = Enum.Material.SmoothPlastic
	prop.Color = accent
	prop.Anchored = true
	prop.CanCollide = false

	if giftId == "OversizedTeddy" then
		-- Multi-part sculpted 8-foot Grizzly Plushie that inflates elastically!
		local scaleTarget = if quality == "Perfect" then 1.15 else 1.0
		local baseCF = hrp.CFrame * CFrame.new(0, 1.6, -3.6)

		prop.Name = "OversizedTeddyBody"
		prop.Shape = Enum.PartType.Ball
		prop.Color = Color3.fromRGB(185, 115, 62)
		prop.Material = Enum.Material.Fabric
		prop.Size = Vector3.new(1.2, 1.4, 1.1)
		prop.CFrame = baseCF * CFrame.new(0, -1.0, 0)
		prop.Parent = npcModel

		local partsToInflate: { { Part: Part, TargetSize: Vector3, Offset: Vector3 } } = {
			{ Part = prop, TargetSize = Vector3.new(4.4, 5.0, 3.8) * scaleTarget, Offset = Vector3.new(0, 0.3, 0) },
		}

		local function addBearPart(name: string, shape: Enum.PartType, color: Color3, material: Enum.Material, targetSize: Vector3, offset: Vector3)
			local p = Instance.new("Part")
			p.Name = name
			p.Shape = shape
			p.Color = color
			p.Material = material
			p.Size = targetSize * 0.25
			p.CFrame = baseCF * CFrame.new(offset * 0.25)
			p.Anchored = true
			p.CanCollide = false
			p.Parent = npcModel
			table.insert(partsToInflate, { Part = p, TargetSize = targetSize * scaleTarget, Offset = offset * scaleTarget })
		end

		-- Belly patch, Head, Snout, Ears, Paws, and Festive Red Bow Tie
		addBearPart("TeddyBelly", Enum.PartType.Ball, Color3.fromRGB(232, 185, 130), Enum.Material.Fabric, Vector3.new(2.9, 3.2, 1.2), Vector3.new(0, 0.1, -1.55))
		addBearPart("TeddyHead", Enum.PartType.Ball, Color3.fromRGB(185, 115, 62), Enum.Material.Fabric, Vector3.new(3.1, 2.9, 2.9), Vector3.new(0, 3.4, 0))
		addBearPart("TeddySnout", Enum.PartType.Ball, Color3.fromRGB(235, 195, 145), Enum.Material.Fabric, Vector3.new(1.4, 1.0, 1.0), Vector3.new(0, 3.15, -1.3))
		addBearPart("TeddyNose", Enum.PartType.Ball, Color3.fromRGB(45, 32, 28), Enum.Material.SmoothPlastic, Vector3.new(0.55, 0.42, 0.42), Vector3.new(0, 3.35, -1.75))
		addBearPart("TeddyEarL", Enum.PartType.Ball, Color3.fromRGB(165, 98, 52), Enum.Material.Fabric, Vector3.new(1.1, 1.1, 0.7), Vector3.new(-1.25, 4.55, 0))
		addBearPart("TeddyEarR", Enum.PartType.Ball, Color3.fromRGB(165, 98, 52), Enum.Material.Fabric, Vector3.new(1.1, 1.1, 0.7), Vector3.new(1.25, 4.55, 0))
		addBearPart("TeddyArmL", Enum.PartType.Ball, Color3.fromRGB(175, 108, 58), Enum.Material.Fabric, Vector3.new(1.4, 2.2, 1.4), Vector3.new(-2.3, 1.0, -0.3))
		addBearPart("TeddyArmR", Enum.PartType.Ball, Color3.fromRGB(175, 108, 58), Enum.Material.Fabric, Vector3.new(1.4, 2.2, 1.4), Vector3.new(2.3, 1.0, -0.3))
		addBearPart("TeddyBowTie", Enum.PartType.Block, Color3.fromRGB(225, 45, 65), Enum.Material.SmoothPlastic, Vector3.new(1.8, 0.65, 0.55), Vector3.new(0, 2.15, -1.35))

		for _, entry in ipairs(partsToInflate) do
			TweenService:Create(
				entry.Part,
				TweenInfo.new(0.52, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
				{
					Size = entry.TargetSize,
					CFrame = baseCF * CFrame.new(entry.Offset),
				}
			):Play()
		end

	elseif giftId == "NoisySaxophone" then
		-- Multi-part curved golden brass saxophone + expanding soundwave rings
		local saxBaseCF = hrp.CFrame * CFrame.new(0, 0.7, -2.6)
		prop.Size = Vector3.new(0.55, 2.6, 0.55)
		prop.Color = Color3.fromRGB(245, 198, 55)
		prop.Material = Enum.Material.Metal
		prop.CFrame = saxBaseCF * CFrame.Angles(0, 0, math.rad(-14))
		prop.Parent = npcModel

		local curve = Instance.new("Part")
		curve.Name = "SaxCurve"
		curve.Size = Vector3.new(1.2, 0.55, 0.55)
		curve.Color = Color3.fromRGB(245, 198, 55)
		curve.Material = Enum.Material.Metal
		curve.CFrame = saxBaseCF * CFrame.new(0.45, -1.15, 0)
		curve.Anchored = true
		curve.CanCollide = false
		curve.Parent = prop

		local bell = Instance.new("Part")
		bell.Name = "SaxBell"
		bell.Shape = Enum.PartType.Cylinder
		bell.Size = Vector3.new(1.0, 1.45, 1.45)
		bell.Color = Color3.fromRGB(255, 215, 75)
		bell.Material = Enum.Material.Metal
		bell.CFrame = (saxBaseCF * CFrame.new(1.0, -0.55, 0)) * CFrame.Angles(0, 0, math.rad(72))
		bell.Anchored = true
		bell.CanCollide = false
		bell.Parent = prop

		-- Expanding brass soundwave rings
		task.spawn(function()
			for wave = 1, 3 do
				if not prop.Parent then
					break
				end
				local ring = Instance.new("Part")
				ring.Name = "JazzSoundwave"
				ring.Shape = Enum.PartType.Ball
				ring.Size = Vector3.new(1.2, 1.2, 1.2)
				ring.Color = if wave % 2 == 0 then Color3.fromRGB(255, 215, 65) else Color3.fromRGB(95, 225, 255)
				ring.Material = Enum.Material.Neon
				ring.Transparency = 0.35
				ring.CFrame = bell.CFrame
				ring.Anchored = true
				ring.CanCollide = false
				ring.Parent = npcModel
				TweenService:Create(
					ring,
					TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = Vector3.new(8.5, 8.5, 8.5), Transparency = 1 }
				):Play()
				Debris:AddItem(ring, 0.45)
				task.wait(0.18)
			end
		end)

	elseif giftId == "CoalInDisguise" then
		-- Next-Gen PS5 Console Box rising dramatically with glowing blue spotlight halo!
		local startCF = hrp.CFrame * CFrame.new(0, -0.4, -2.4)
		local targetCF = hrp.CFrame * CFrame.new(0, 1.0, -2.2)
		prop.Size = Vector3.new(2.8, 3.2, 1.3)
		prop.Color = Color3.fromRGB(245, 248, 255)
		prop.CFrame = startCF
		prop.Parent = npcModel

		local blueStripe = Instance.new("Part")
		blueStripe.Name = "PS5AccentStripe"
		blueStripe.Size = Vector3.new(2.85, 0.55, 1.35)
		blueStripe.Color = Color3.fromRGB(35, 120, 255)
		blueStripe.Material = Enum.Material.Neon
		blueStripe.CFrame = startCF * CFrame.new(0, 1.1, 0)
		blueStripe.Anchored = true
		blueStripe.CanCollide = false
		blueStripe.Parent = prop

		TweenService:Create(
			prop,
			TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ CFrame = targetCF }
		):Play()
		TweenService:Create(
			blueStripe,
			TweenInfo.new(0.42, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ CFrame = targetCF * CFrame.new(0, 1.1, 0) }
		):Play()

		local halo = Instance.new("Part")
		halo.Name = "PS5RevealHalo"
		halo.Shape = Enum.PartType.Cylinder
		halo.Size = Vector3.new(0.2, 2.0, 2.0)
		halo.Color = Color3.fromRGB(55, 145, 255)
		halo.Material = Enum.Material.Neon
		halo.Transparency = 0.25
		halo.CFrame = (hrp.CFrame * CFrame.new(0, -2.4, -2.2)) * CFrame.Angles(0, 0, math.rad(90))
		halo.Anchored = true
		halo.CanCollide = false
		halo.Parent = npcModel
		TweenService:Create(
			halo,
			TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.2, 10.5, 10.5), Transparency = 1 }
		):Play()
		Debris:AddItem(halo, 0.55)

		local ps5Gui = Instance.new("SurfaceGui")
		ps5Gui.Face = Enum.NormalId.Front
		ps5Gui.Parent = prop
		local ps5Label = Instance.new("TextLabel")
		ps5Label.Size = UDim2.fromScale(1, 0.5)
		ps5Label.Position = UDim2.fromScale(0, 0.35)
		ps5Label.BackgroundTransparency = 1
		ps5Label.Font = Enum.Font.FredokaOne
		ps5Label.Text = "🎮 PS5"
		ps5Label.TextColor3 = Color3.fromRGB(25, 65, 175)
		ps5Label.TextScaled = true
		ps5Label.Parent = ps5Gui

	else
		-- ClassicToyBox: Snapping festive lid, 3D crossed gold ribbons, and sculpted bow pop!
		local boxCF = hrp.CFrame * CFrame.new(0, -0.4, -2.8)
		prop.Size = Vector3.new(2.8, 2.4, 2.8)
		prop.Color = Color3.fromRGB(48, 185, 88)
		prop.CFrame = boxCF
		prop.Parent = npcModel

		local lid = Instance.new("Part")
		lid.Name = "ToyBoxLid"
		lid.Size = Vector3.new(3.05, 0.55, 3.05)
		lid.Color = Color3.fromRGB(220, 48, 62)
		lid.Material = Enum.Material.SmoothPlastic
		lid.CFrame = boxCF * CFrame.new(0, 2.4, 0)
		lid.Anchored = true
		lid.CanCollide = false
		lid.Parent = prop
		TweenService:Create(
			lid,
			TweenInfo.new(0.24, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
			{ CFrame = boxCF * CFrame.new(0, 1.35, 0) }
		):Play()

		for _, rotY in ipairs({ 0, 90 }) do
			local strap = Instance.new("Part")
			strap.Name = "GoldRibbonStrap"
			strap.Size = Vector3.new(3.12, 2.75, 0.45)
			strap.Color = Color3.fromRGB(255, 212, 58)
			strap.Material = Enum.Material.SmoothPlastic
			strap.CFrame = boxCF * CFrame.Angles(0, math.rad(rotY), 0)
			strap.Anchored = true
			strap.CanCollide = false
			strap.Parent = prop
		end

		for _, side in ipairs({ -1, 1 }) do
			local bowLoop = Instance.new("Part")
			bowLoop.Name = "GoldBowLoop"
			bowLoop.Size = Vector3.new(0.2, 0.2, 0.2)
			bowLoop.Color = Color3.fromRGB(255, 220, 70)
			bowLoop.Material = Enum.Material.SmoothPlastic
			bowLoop.CFrame = (boxCF * CFrame.new(side * 0.65, 1.9, 0)) * CFrame.Angles(0, 0, math.rad(side * -22))
			bowLoop.Anchored = true
			bowLoop.CanCollide = false
			bowLoop.Parent = prop
			TweenService:Create(
				bowLoop,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = Vector3.new(1.25, 0.75, 0.65) }
			):Play()
		end
	end

	-- Festive Gold Ribbon Overlay
	local ribbon = Instance.new("SelectionBox")
	ribbon.Color3 = Color3.fromRGB(255, 225, 85)
	ribbon.LineThickness = 0.06
	ribbon.Adornee = prop
	ribbon.Parent = prop

	-- Sparkle Emitter
	local particles = Instance.new("ParticleEmitter")
	particles.Color = ColorSequence.new(accent, Color3.fromRGB(255, 245, 150))
	particles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 0),
	})
	particles.Lifetime = NumberRange.new(0.8, 1.4)
	particles.Rate = particleRate
	particles.Speed = NumberRange.new(8, 16)
	particles.SpreadAngle = Vector2.new(180, 180)
	particles.Parent = prop

	task.delay(1.8, function()
		if particles.Parent then
			particles.Enabled = false
		end
	end)
end

--[[
	Unanchors an NPC rig, disables Humanoid upright stabilization, and launches it into
	comedic ragdoll-like flight with deterministic AssemblyLinearVelocity & spin.
]]
local function launchNPCIntoFlight(npcModel: Model, hrp: Part, linearVelocity: Vector3, angularVelocity: Vector3)
	local humanoid = npcModel:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = true
		pcall(function()
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end)
	end

	hrp.Anchored = false
	pcall(function()
		hrp:SetNetworkOwner(nil)
	end)

	-- Apply velocity immediately and reinforce on the next physics step so the transition
	-- from Anchored=true to Anchored=false never swallows the launch!
	hrp.AssemblyLinearVelocity = linearVelocity
	hrp.AssemblyAngularVelocity = angularVelocity
	task.defer(function()
		if hrp.Parent and not hrp.Anchored then
			hrp.AssemblyLinearVelocity = linearVelocity
			hrp.AssemblyAngularVelocity = angularVelocity
		end
	end)
end

--[[
	Executes comedic, cartoonish 3D physics & particle punishments on the target NPC rig.
]]
local function executePunishmentPhysics(
	npcModel: Model,
	punishmentId: Types.PunishmentId,
	quality: Types.MinigameQuality
)
	local hrp = npcModel.PrimaryPart :: Part?
	local head = npcModel:FindFirstChild("Head") :: Part?
	if not hrp or not head then
		return
	end

	local powerMult = if quality == "Perfect" then 1.3 elseif quality == "Great" then 1.15 else 1.0

	if punishmentId == "CoalLauncher" then
		-- 1. Lump of Coal Cannon: High-velocity soot-trailing coal boulder + heavy mass-scaled launch!
		local coal = Instance.new("Part")
		coal.Name = "CoalBoulder"
		coal.Shape = Enum.PartType.Ball
		coal.Size = Vector3.new(3.4, 3.4, 3.4)
		coal.Color = Color3.fromRGB(32, 32, 38)
		coal.Material = Enum.Material.Slate
		coal.CFrame = hrp.CFrame * CFrame.new(0, 1.8, -7.2)
		coal.Anchored = false
		coal.CanCollide = false
		coal.Parent = npcModel

		local soot = Instance.new("ParticleEmitter")
		soot.Color = ColorSequence.new(Color3.fromRGB(45, 45, 50), Color3.fromRGB(255, 120, 45))
		soot.Size = NumberSequence.new(1.6, 0)
		soot.Lifetime = NumberRange.new(0.45, 0.85)
		soot.Rate = 85
		soot.Speed = NumberRange.new(4, 10)
		soot.Parent = coal

		local shotDir = (hrp.Position - coal.Position).Unit
		coal.AssemblyLinearVelocity = shotDir * 115
		Debris:AddItem(coal, 2.5)

		task.delay(0.08, function()
			if hrp.Parent and head.Parent then
				-- Impact soot burst + shockwave ring
				local impactPuff = Instance.new("ParticleEmitter")
				impactPuff.Color = ColorSequence.new(Color3.fromRGB(40, 40, 46), Color3.fromRGB(190, 95, 45))
				impactPuff.Size = NumberSequence.new(2.0, 0)
				impactPuff.Lifetime = NumberRange.new(0.5, 1.0)
				impactPuff.Speed = NumberRange.new(14, 28)
				impactPuff.SpreadAngle = Vector2.new(180, 180)
				impactPuff.Rate = 0
				impactPuff.Parent = hrp
				impactPuff:Emit(55)
				Debris:AddItem(impactPuff, 1.5)

				local knockDir = (-hrp.CFrame.LookVector).Unit
				head.Color = Color3.fromRGB(48, 48, 55) -- Soot-covered face!
				launchNPCIntoFlight(
					npcModel,
					hrp,
					knockDir * (95 * powerMult) + Vector3.new(0, 52 * powerMult, 0),
					Vector3.new(20, 14, 18)
				)
			end
		end)

	elseif punishmentId == "GiftMummyWrap" then
		-- 2. Gift Mummy Wrapper: Multi-band striped wrapping cocoon, sculpted 3D bow, wind rings & cartoon spin-topple!
		local wrapModel = Instance.new("Model")
		wrapModel.Name = "GiftMummyCocoonModel"
		wrapModel.Parent = npcModel

		local bandColors = {
			Color3.fromRGB(225, 42, 65),
			Color3.fromRGB(245, 245, 250),
			Color3.fromRGB(42, 175, 85),
		}
		local bandEntries: { { Part: Part, YOffset: number } } = {}
		for i = 1, 6 do
			local yOff = -2.1 + (i - 1) * 0.82
			local band = Instance.new("Part")
			band.Name = "WrapBand_" .. tostring(i)
			band.Shape = Enum.PartType.Cylinder
			band.Size = Vector3.new(0.86, 0.6, 0.6)
			band.Color = bandColors[((i - 1) % #bandColors) + 1]
			band.Material = Enum.Material.Fabric
			band.CFrame = (hrp.CFrame * CFrame.new(0, yOff, 0)) * CFrame.Angles(0, 0, math.rad(90))
			band.Anchored = true
			band.CanCollide = false
			band.Parent = wrapModel

			local targetDiameter = if i == 1 or i == 6 then 3.2 else 3.7
			TweenService:Create(
				band,
				TweenInfo.new(0.22 + i * 0.04, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = Vector3.new(0.86, targetDiameter, targetDiameter) }
			):Play()
			table.insert(bandEntries, { Part = band, YOffset = yOff })
		end

		-- Sculpted 3D Ribbon Bow on top of the head (center knot + 2 loops + 2 trailing tails)
		local bowOffsets: { { Part: Part, Offset: CFrame } } = {}
		local function addBowPiece(name: string, size: Vector3, offset: CFrame, color: Color3)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = Vector3.new(0.2, 0.2, 0.2)
			p.Color = color
			p.Material = Enum.Material.SmoothPlastic
			p.CFrame = head.CFrame * offset
			p.Anchored = true
			p.CanCollide = false
			p.Parent = wrapModel
			TweenService:Create(
				p,
				TweenInfo.new(0.38, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
				{ Size = size }
			):Play()
			table.insert(bowOffsets, { Part = p, Offset = offset })
		end

		local goldColor = Color3.fromRGB(255, 212, 55)
		local bowRed = Color3.fromRGB(235, 45, 70)
		addBowPiece("BowKnot", Vector3.new(0.9, 0.85, 0.9), CFrame.new(0, 1.45, 0), goldColor)
		addBowPiece("BowLoopL", Vector3.new(1.5, 0.95, 0.75), CFrame.new(-1.05, 1.75, 0) * CFrame.Angles(0, 0, math.rad(25)), bowRed)
		addBowPiece("BowLoopR", Vector3.new(1.5, 0.95, 0.75), CFrame.new(1.05, 1.75, 0) * CFrame.Angles(0, 0, math.rad(-25)), bowRed)
		addBowPiece("BowTailL", Vector3.new(0.55, 1.2, 0.22), CFrame.new(-0.55, 0.95, -0.55) * CFrame.Angles(math.rad(-15), 0, math.rad(-20)), goldColor)
		addBowPiece("BowTailR", Vector3.new(0.55, 1.2, 0.22), CFrame.new(0.55, 0.95, -0.55) * CFrame.Angles(math.rad(-15), 0, math.rad(20)), goldColor)

		-- Swirling wind ring effect
		local windRing = Instance.new("Part")
		windRing.Name = "SpinWindRing"
		windRing.Shape = Enum.PartType.Cylinder
		windRing.Size = Vector3.new(0.3, 4.5, 4.5)
		windRing.Color = Color3.fromRGB(235, 248, 255)
		windRing.Material = Enum.Material.SmoothPlastic
		windRing.Transparency = 0.55
		windRing.CFrame = hrp.CFrame * CFrame.Angles(0, 0, math.rad(90))
		windRing.Anchored = true
		windRing.CanCollide = false
		windRing.Parent = wrapModel
		TweenService:Create(
			windRing,
			TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.3, 9.0, 9.0), Transparency = 1 }
		):Play()

		spawnDizzyStars(head, npcModel)

		-- Accelerating cartoon tornado spin followed by comedic side topple!
		task.spawn(function()
			local steps = 28
			for step = 1, steps do
				if not hrp.Parent or not head.Parent then
					break
				end
				local spinDeg = if step < 18 then 34 else 22
				local hopY = math.sin((step / steps) * math.pi * 4) * 0.12
				hrp.CFrame = (hrp.CFrame * CFrame.new(0, hopY, 0)) * CFrame.Angles(0, math.rad(spinDeg), 0)
				for _, b in ipairs(bandEntries) do
					if b.Part.Parent then
						b.Part.CFrame = (hrp.CFrame * CFrame.new(0, b.YOffset, 0)) * CFrame.Angles(0, 0, math.rad(90))
					end
				end
				for _, bp in ipairs(bowOffsets) do
					if bp.Part.Parent then
						bp.Part.CFrame = head.CFrame * bp.Offset
					end
				end
				task.wait(0.032)
			end

			if hrp.Parent and head.Parent then
				local toppleCF = (hrp.CFrame * CFrame.new(0, -1.0, 0)) * CFrame.Angles(0, 0, math.rad(78))
				TweenService:Create(
					hrp,
					TweenInfo.new(0.32, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
					{ CFrame = toppleCF }
				):Play()
				for _, b in ipairs(bandEntries) do
					if b.Part.Parent then
						TweenService:Create(
							b.Part,
							TweenInfo.new(0.32, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
							{ CFrame = (toppleCF * CFrame.new(0, b.YOffset, 0)) * CFrame.Angles(0, 0, math.rad(90)) }
						):Play()
					end
				end
				for _, bp in ipairs(bowOffsets) do
					if bp.Part.Parent then
						TweenService:Create(
							bp.Part,
							TweenInfo.new(0.32, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
							{ CFrame = toppleCF * CFrame.new(0, 2.2, 0) * bp.Offset }
						):Play()
					end
				end
			end
		end)

	elseif punishmentId == "CandyPunch" then
		-- 3. Candy Cane Power Punch: Giant peppermint boxing glove rockets into the NPC with POW! impact + uppercut KO!
		local gloveModel = Instance.new("Model")
		gloveModel.Name = "CandyPunchGlove"
		gloveModel.Parent = npcModel

		local startCF = hrp.CFrame * CFrame.new(0, 0.5, -7.0)
		local impactCF = hrp.CFrame * CFrame.new(0, 0.9, -1.0)

		local fist = Instance.new("Part")
		fist.Name = "PeppermintFist"
		fist.Shape = Enum.PartType.Ball
		fist.Size = Vector3.new(3.2, 2.8, 3.5)
		fist.Color = Color3.fromRGB(235, 38, 62)
		fist.Material = Enum.Material.SmoothPlastic
		fist.CFrame = startCF
		fist.Anchored = true
		fist.CanCollide = false
		fist.Parent = gloveModel

		local stripe = Instance.new("Part")
		stripe.Name = "CandyStripe"
		stripe.Size = Vector3.new(3.3, 0.85, 2.5)
		stripe.Color = Color3.fromRGB(252, 252, 255)
		stripe.Material = Enum.Material.SmoothPlastic
		stripe.CFrame = startCF
		stripe.Anchored = true
		stripe.CanCollide = false
		stripe.Parent = gloveModel

		local cuff = Instance.new("Part")
		cuff.Name = "GoldWristCuff"
		cuff.Shape = Enum.PartType.Cylinder
		cuff.Size = Vector3.new(1.1, 2.2, 2.2)
		cuff.Color = Color3.fromRGB(255, 212, 60)
		cuff.Material = Enum.Material.Metal
		cuff.CFrame = (startCF * CFrame.new(0, 0, -1.8)) * CFrame.Angles(0, math.rad(90), 0)
		cuff.Anchored = true
		cuff.CanCollide = false
		cuff.Parent = gloveModel

		local sugarTrail = Instance.new("ParticleEmitter")
		sugarTrail.Color = ColorSequence.new(Color3.fromRGB(255, 65, 95), Color3.fromRGB(255, 255, 255))
		sugarTrail.Size = NumberSequence.new(0.85, 0)
		sugarTrail.Lifetime = NumberRange.new(0.25, 0.45)
		sugarTrail.Rate = 95
		sugarTrail.Speed = NumberRange.new(6, 14)
		sugarTrail.Parent = fist

		-- Rocket the giant candy glove forward!
		TweenService:Create(fist, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In), { CFrame = impactCF }):Play()
		TweenService:Create(stripe, TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In), { CFrame = impactCF }):Play()
		TweenService:Create(
			cuff,
			TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ CFrame = (impactCF * CFrame.new(0, 0, -1.8)) * CFrame.Angles(0, math.rad(90), 0) }
		):Play()

		task.delay(0.14, function()
			if not hrp.Parent or not head.Parent then
				return
			end

			-- Comic "POW!" BillboardGui burst
			local powAnchor = Instance.new("Part")
			powAnchor.Name = "ComicPowAnchor"
			powAnchor.Size = Vector3.new(0.5, 0.5, 0.5)
			powAnchor.Transparency = 1
			powAnchor.Anchored = true
			powAnchor.CanCollide = false
			powAnchor.CFrame = impactCF * CFrame.new(0, 1.4, 0)
			powAnchor.Parent = npcModel

			local powGui = Instance.new("BillboardGui")
			powGui.Size = UDim2.fromOffset(190, 95)
			powGui.AlwaysOnTop = true
			powGui.Parent = powAnchor

			local powLabel = Instance.new("TextLabel")
			powLabel.Size = UDim2.fromScale(1, 1)
			powLabel.BackgroundTransparency = 1
			powLabel.Font = Enum.Font.FredokaOne
			powLabel.Text = if quality == "Perfect" then "💥 MEGA POW!!" else "🥊 POW!!"
			powLabel.TextColor3 = Color3.fromRGB(255, 235, 70)
			powLabel.TextStrokeColor3 = Color3.fromRGB(215, 30, 55)
			powLabel.TextStrokeTransparency = 0
			powLabel.TextScaled = true
			powLabel.Parent = powGui
			Debris:AddItem(powAnchor, 1.1)

			-- Expanding Peppermint Shockwave Ring
			local shock = Instance.new("Part")
			shock.Name = "CandyPunchShockwave"
			shock.Shape = Enum.PartType.Ball
			shock.Size = Vector3.new(2, 2, 2)
			shock.Color = Color3.fromRGB(255, 90, 125)
			shock.Material = Enum.Material.Neon
			shock.Transparency = 0.25
			shock.CFrame = impactCF
			shock.Anchored = true
			shock.CanCollide = false
			shock.Parent = npcModel
			TweenService:Create(
				shock,
				TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Size = Vector3.new(12, 12, 12), Transparency = 1 }
			):Play()
			Debris:AddItem(shock, 0.36)

			-- Candy Shard Explosion
			local shards = Instance.new("ParticleEmitter")
			shards.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 45, 75)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 215, 70)),
			})
			shards.Size = NumberSequence.new(0.9, 0)
			shards.Lifetime = NumberRange.new(0.6, 1.2)
			shards.Speed = NumberRange.new(18, 38)
			shards.SpreadAngle = Vector2.new(180, 180)
			shards.Rate = 0
			shards.Parent = hrp
			shards:Emit(80)
			Debris:AddItem(shards, 1.5)

			spawnDizzyStars(head, npcModel)

			-- Dramatic haymaker uppercut flight!
			local knockDir = (-hrp.CFrame.LookVector).Unit
			launchNPCIntoFlight(
				npcModel,
				hrp,
				knockDir * (82 * powerMult) + Vector3.new(0, 62 * powerMult, 0),
				Vector3.new(24, 16, 20)
			)
		end)

		Debris:AddItem(gloveModel, 0.85)

	elseif punishmentId == "EggnogSlip" then
		-- 4. Eggnog & Banana Peel Slip: Sliding peel + eggnog splash + airborne windmill flip + dizzy stars!
		local puddle = Instance.new("Part")
		puddle.Name = "EggnogPuddle"
		puddle.Shape = Enum.PartType.Cylinder
		puddle.Size = Vector3.new(0.25, 1.5, 1.5)
		puddle.Color = Color3.fromRGB(255, 240, 185)
		puddle.Material = Enum.Material.SmoothPlastic
		puddle.CFrame = (hrp.CFrame * CFrame.new(0, -2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		puddle.Anchored = true
		puddle.CanCollide = false
		puddle.Parent = npcModel
		TweenService:Create(
			puddle,
			TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.25, 7.6, 7.6) }
		):Play()

		local splash = Instance.new("ParticleEmitter")
		splash.Color = ColorSequence.new(Color3.fromRGB(255, 244, 200), Color3.fromRGB(255, 225, 95))
		splash.Size = NumberSequence.new(0.65, 0)
		splash.Lifetime = NumberRange.new(0.4, 0.8)
		splash.Speed = NumberRange.new(10, 22)
		splash.SpreadAngle = Vector2.new(140, 60)
		splash.Rate = 0
		splash.Parent = puddle
		splash:Emit(45)
		Debris:AddItem(splash, 1.2)

		local peel = Instance.new("Part")
		peel.Name = "BananaPeel"
		peel.Size = Vector3.new(1.6, 0.5, 1.6)
		peel.Color = Color3.fromRGB(255, 225, 45)
		peel.CFrame = hrp.CFrame * CFrame.new(0, -2.2, -4.5)
		peel.Anchored = true
		peel.CanCollide = false
		peel.Parent = npcModel
		TweenService:Create(
			peel,
			TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = hrp.CFrame * CFrame.new(0, -2.2, -0.4) }
		):Play()

		spawnDizzyStars(head, npcModel)

		-- 2-phase cartoon slip: pop airborne with backward spin, then slam flat onto back!
		local baseCF = hrp.CFrame
		local airPeakCF = (baseCF * CFrame.new(0, 2.3 * powerMult, 0.6)) * CFrame.Angles(math.rad(115), 0, math.rad(14))
		local floorSlamCF = (baseCF * CFrame.new(0, -1.1, 1.2)) * CFrame.Angles(math.rad(88), 0, math.rad(18))

		TweenService:Create(
			hrp,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = airPeakCF }
		):Play()

		task.delay(0.24, function()
			if hrp.Parent then
				TweenService:Create(
					hrp,
					TweenInfo.new(0.24, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
					{ CFrame = floorSlamCF }
				):Play()
			end
		end)

	elseif punishmentId == "ExplosiveFruitcake" then
		-- 5. Explosive Grandma Fruitcake: Immediate detonation when the player presses the BOOM button!
		local blastOrigin = (hrp.CFrame * CFrame.new(0, -0.5, -2.5)).Position

		local confetti = Instance.new("ParticleEmitter")
		confetti.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 65, 85)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(85, 245, 130)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 225, 65)),
		})
		confetti.Size = NumberSequence.new(1.1, 0)
		confetti.Lifetime = NumberRange.new(1.0, 1.8)
		confetti.Speed = NumberRange.new(26, 48)
		confetti.SpreadAngle = Vector2.new(180, 180)
		confetti.Rate = 0
		confetti.Parent = hrp
		confetti:Emit(110)

		-- Expanding Neon Shockwave Sphere
		local shockwave = Instance.new("Part")
		shockwave.Name = "BoomShockwave"
		shockwave.Shape = Enum.PartType.Ball
		shockwave.Size = Vector3.new(2, 2, 2)
		shockwave.Color = Color3.fromRGB(255, 140, 45)
		shockwave.Material = Enum.Material.Neon
		shockwave.Transparency = 0.2
		shockwave.CFrame = CFrame.new(blastOrigin)
		shockwave.Anchored = true
		shockwave.CanCollide = false
		shockwave.Parent = npcModel
		TweenService:Create(
			shockwave,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(16, 16, 16), Transparency = 1 }
		):Play()
		Debris:AddItem(shockwave, 0.4)

		-- Non-destructive visual explosion flash
		local explosion = Instance.new("Explosion")
		explosion.BlastRadius = 0
		explosion.BlastPressure = 0
		explosion.DestroyJointRadiusPercent = 0
		explosion.Position = blastOrigin
		explosion.Parent = npcModel

		head.Color = Color3.fromRGB(60, 55, 55)
		hrp.Anchored = false
		hrp:ApplyImpulse(hrp.CFrame.LookVector * -190 + Vector3.new(0, 225, 0))
		hrp:ApplyAngularImpulse(Vector3.new(85, 55, 65))
	end
end

--[[
	Registers the callback invoked whenever an NPC is judged by a player.
]]
function NPCService:SetOnNPCResolvedCallback(callback: OnNPCResolvedCallback)
	onResolvedCallback = callback
end

--[[
	Spawns or respawns a single Practice Yard Dummy NPC in the North Pole Hub.
]]
local function spawnPracticeDummy(slot: Types.PracticeDummySlot)
	local npcId = "LOBBY_PRACTICE_" .. slot.SlotId
	local existing = activeNPCs[npcId]
	if existing then
		clearStagedState(existing)
		if existing.Model and existing.Model.Parent then
			existing.Model:Destroy()
		end
	end

	local npcData: Types.NPCData = {
		ID = npcId,
		Name = slot.Name,
		Type = slot.Type,
		Reputation = slot.Reputation,
		ReputationScore = slot.ReputationScore,
		Personality = slot.Personality,
		CrimeOrDeed = slot.CrimeOrDeed,
		HouseId = "PracticeYard",
		IsResolved = false,
		Disguised = false,
	}

	local rig = WorldBuilder.BuildNPCRig(npcData, slot.CFrame, slot.Parent)
	activeNPCs[npcId] = {
		MatchId = "LOBBY_PRACTICE",
		Data = npcData,
		Model = rig,
		RNG = Random.new(),
		InActionByUserId = nil,
		StagedCategory = nil,
		StagedItemId = nil,
		StagedProp = nil,
		ActionTimeoutThread = nil,
	}
end

--[[
	Spawns the interactive Nice & Naughty Training Dummies in the Hub Practice Yard.
]]
function NPCService:SpawnPracticeYardNPCs(slots: { Types.PracticeDummySlot })
	for _, slot in ipairs(slots) do
		practiceSlotsById[slot.SlotId] = slot
		spawnPracticeDummy(slot)
	end
end

--[[
	Spawns all NPCs for a Match across randomized interior hiding spots using a deterministic seed.
]]
function NPCService:SpawnMatchNPCs(
	matchId: string,
	houses: { Types.BuiltHouse },
	config: Types.MatchConfig
): { Types.NPCData }
	local rng = Random.new(config.Seed)
	local diffDef = GameConfig.Difficulties[config.Difficulty] or GameConfig.Difficulties.Normal
	local levelDef = GameConfig.Levels[config.LevelId] or GameConfig.Levels.SuburbanSnowdrift
	local npcsPerHouse = if levelDef then levelDef.NPCsPerHouse else 2

	local spawnedList: { Types.NPCData } = {}
	matchNPCIds[matchId] = {}

	local npcCounter = 0

	for houseIndex, house in ipairs(houses) do
		local spawnSlots: { Types.NPCSpawnSlot } = {}
		if house.SpawnSlots and #house.SpawnSlots > 0 then
			spawnSlots = house.SpawnSlots
		else
			for _, cf in ipairs(house.SpawnCFrames) do
				table.insert(spawnSlots, {
					CFrame = cf,
					RoomName = "Main Room",
					Floor = "Ground",
				})
			end
		end

		for slotIndex, slot in ipairs(spawnSlots) do
			local spawnCF = slot.CFrame
			npcCounter += 1
			local npcId = string.format("%s_NPC_%d", matchId, npcCounter)

			local npcType: Types.NPCType
			local isGood: boolean
			local reputation: Types.ReputationType
			local repScore: number
			local npcName: string
			local personality: string
			local crimeOrDeed: string
			local isDisguised: boolean

			if config.IsTutorial then
				-- Deterministic tutorial residents: Slot 1 = Nice Kid in Living Room, Slot 2 = Naughty Adult in Bedroom
				if slotIndex == 1 then
					npcType = "Kid"
					isGood = true
					reputation = "Good"
					repScore = 95
					npcName = "Timmy Starlight"
					personality = "Cheerful"
					crimeOrDeed = "Helped shovel Grandma's snowy driveway!"
					isDisguised = false
				else
					npcType = "Adult"
					isGood = false
					reputation = "Bad"
					repScore = -90
					npcName = "Grinchy Greg"
					personality = "Mischievous"
					crimeOrDeed = "Stole all the neighbor's inflatable snowmen!"
					isDisguised = false
				end
			else
				-- Alternate Kids and Adults with slight randomness
				npcType = if (slotIndex + houseIndex) % 2 == 0 then "Kid" else "Adult"
				isGood = rng:NextNumber() >= 0.48
				reputation = if isGood then "Good" else "Bad"
				repScore = if isGood then rng:NextInteger(35, 100) else rng:NextInteger(-100, -35)

				local namePool = if npcType == "Kid" then NPCConfig.KidNames else NPCConfig.AdultNames
				npcName = pickSeeded(namePool, rng)
				personality = pickSeeded(NPCConfig.Personalities, rng)

				local bioPool = if isGood
					then (NPCConfig.NiceDeeds :: any)[npcType]
					else (NPCConfig.NaughtyCrimes :: any)[npcType]
				crimeOrDeed = pickSeeded(bioPool, rng)

				isDisguised = rng:NextNumber() < diffDef.DisguiseChance
			end

			local npcData: Types.NPCData = {
				ID = npcId,
				Name = npcName,
				Type = npcType,
				Reputation = reputation,
				ReputationScore = repScore,
				Personality = personality,
				CrimeOrDeed = crimeOrDeed,
				HouseId = house.HouseId,
				IsResolved = false,
				Disguised = isDisguised,
				RoomName = slot.RoomName,
				Floor = slot.Floor,
			}

			local rig = WorldBuilder.BuildNPCRig(npcData, spawnCF, house.Model)

			activeNPCs[npcId] = {
				MatchId = matchId,
				Data = npcData,
				Model = rig,
				RNG = rng,
				InActionByUserId = nil,
				StagedCategory = nil,
				StagedItemId = nil,
				StagedProp = nil,
				ActionTimeoutThread = nil,
			}
			table.insert(matchNPCIds[matchId], npcId)
			table.insert(spawnedList, npcData)
		end
	end

	return spawnedList
end

function NPCService:GetMatchNPCs(matchId: string): { { Data: Types.NPCData, Model: Model } }
	local results: { { Data: Types.NPCData, Model: Model } } = {}
	local ids = matchNPCIds[matchId]
	if not ids then
		return results
	end
	for _, npcId in ipairs(ids) do
		local record = activeNPCs[npcId]
		if record and record.Model and record.Model.Parent then
			table.insert(results, {
				Data = record.Data,
				Model = record.Model,
			})
		end
	end
	return results
end

--[[
	Stage 1 of Interactive Action: Locks the NPC for the interacting player, rotates the NPC
	toward the player, spawns the staged 3D prop (e.g., armed Explosive Fruitcake + Detonator, or PS5 Box),
	and starts a watchdog timer.
]]
function NPCService:HandleBeginAction(
	player: Player,
	npcId: string,
	category: Types.ActionCategory,
	itemId: Types.ActionItemId
)
	if type(npcId) ~= "string" or (category ~= "Gift" and category ~= "Punishment") or type(itemId) ~= "string" then
		return
	end

	local record = activeNPCs[npcId]
	if not record or record.Data.IsResolved then
		return
	end

	if record.InActionByUserId ~= nil and record.InActionByUserId ~= player.UserId then
		return
	end

	local itemDef = ActionConfig.GetItem(category, itemId)
	if not itemDef then
		return
	end

	local character = player.Character
	local playerRoot = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local npcRoot = record.Model.PrimaryPart
	if not playerRoot or not npcRoot then
		return
	end

	local distance = (playerRoot.Position - npcRoot.Position).Magnitude
	if distance > GameConfig.InteractionRangeStuds + 6 then
		return
	end

	clearStagedState(record)

	-- Rotate NPC horizontally to face the player during the interactive sequence
	local npcPos = npcRoot.Position
	local lookAtPos = Vector3.new(playerRoot.Position.X, npcPos.Y, playerRoot.Position.Z)
	if (lookAtPos - npcPos).Magnitude > 0.5 then
		npcRoot.CFrame = CFrame.lookAt(npcPos, lookAtPos)
	end

	record.InActionByUserId = player.UserId
	record.StagedCategory = category
	record.StagedItemId = itemId
	record.Model:SetAttribute("InActionBy", player.UserId)
	record.Model:SetAttribute("StagedItemId", itemId)
	record.StagedProp = spawnStagedActionProp(record.Model, category, itemId)

	local startPayload: Types.ActionStartPayload = {
		NPCId = record.Data.ID,
		HouseId = record.Data.HouseId,
		ActorUserId = player.UserId,
		ActorName = player.DisplayName,
		ActionCategory = category,
		ItemId = itemId,
	}
	Network.FireAllClients("NPCActionStarted", startPayload)

	record.ActionTimeoutThread = task.delay(GameConfig.ActionLockTimeoutSeconds, function()
		if not record.Data.IsResolved and record.InActionByUserId == player.UserId then
			clearStagedState(record)
		end
	end)
end

--[[
	Releases an interactive lock if the player cancels before pressing the interactive trigger.
]]
function NPCService:HandleCancelAction(player: Player, npcId: string)
	if type(npcId) ~= "string" then
		return
	end
	local record = activeNPCs[npcId]
	if not record or record.Data.IsResolved then
		return
	end
	if record.InActionByUserId == player.UserId then
		clearStagedState(record)
	end
end

--[[
	Stage 2 of Interactive Action: Triggered when the player completes the interactive prompt
	(e.g., presses the BOOM button or hands over the PS5 Console).
]]
function NPCService:HandlePlayerAction(
	player: Player,
	npcId: string,
	category: Types.ActionCategory,
	itemId: Types.ActionItemId,
	rawQuality: any
)
	if type(npcId) ~= "string" or (category ~= "Gift" and category ~= "Punishment") or type(itemId) ~= "string" then
		return
	end

	local quality: Types.MinigameQuality = if rawQuality == "Perfect" or rawQuality == "Great"
		then rawQuality
		else "Normal"

	local record = activeNPCs[npcId]
	if not record or record.Data.IsResolved then
		return
	end

	if record.InActionByUserId ~= nil and record.InActionByUserId ~= player.UserId then
		return
	end

	local itemDef = ActionConfig.GetItem(category, itemId)
	if not itemDef then
		return
	end

	-- Validate player proximity to NPC rig
	local character = player.Character
	local playerRoot = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local npcRoot = record.Model.PrimaryPart
	if not playerRoot or not npcRoot then
		return
	end

	local distance = (playerRoot.Position - npcRoot.Position).Magnitude
	local verticalDelta = math.abs(playerRoot.Position.Y - npcRoot.Position.Y)
	if distance > GameConfig.InteractionRangeStuds + 8 or verticalDelta > 7 then
		return
	end

	-- Clear any staged prop & watchdog timer and mark NPC resolved immediately
	clearStagedState(record)
	record.Data.IsResolved = true
	record.Data.Disguised = false
	record.Model:SetAttribute("IsResolved", true)
	record.Model:SetAttribute("Disguised", false)
	record.Model:SetAttribute("ResolvedBy", player.DisplayName)
	record.Model:SetAttribute("ResolvedActionCategory", category)
	record.Model:SetAttribute("ResolvedItemId", itemId)

	-- Disable ProximityPrompt
	local prompt = npcRoot:FindFirstChild("NPCActionPrompt") :: ProximityPrompt?
	if prompt then
		prompt.Enabled = false
	end

	-- Evaluate judgment via ScoreService
	local evaluation = ScoreService:EvaluateAction(record.Data, category, itemId, record.RNG, quality)
	record.Model:SetAttribute("ReactionDialogue", evaluation.ReactionDialogue)
	record.Model:SetAttribute("ReactionAnimationType", evaluation.ReactionAnimationType)

	-- Play articulated NPC reaction animation + 3D prop / physics / particle effect
	playNPCReactionAnimation(record.Model, evaluation.ReactionAnimationType, category, itemId)
	if category == "Gift" then
		spawnGiftPropEffect(record.Model, itemId :: Types.GiftId, quality)
	else
		executePunishmentPhysics(record.Model, itemId :: Types.PunishmentId, quality)
	end

	-- Broadcast comedic reaction to all clients
	local reactionPayload: Types.ReactionPayload = {
		NPCId = record.Data.ID,
		HouseId = record.Data.HouseId,
		ActorName = player.DisplayName,
		NPCData = record.Data,
		Evaluation = evaluation,
	}
	Network.FireAllClients("NPCReaction", reactionPayload)

	-- If this is a Hub Practice Dummy, automatically respawn it after 4.2 seconds
	if record.MatchId == "LOBBY_PRACTICE" then
		local slotId = string.gsub(record.Data.ID, "^LOBBY_PRACTICE_", "")
		local slot = practiceSlotsById[slotId]
		if slot then
			task.delay(4.2, function()
				if slot.Parent and slot.Parent.Parent then
					spawnPracticeDummy(slot)
				end
			end)
		end
		return
	end

	-- Notify MatchService
	if onResolvedCallback then
		onResolvedCallback(record.MatchId, player, record.Data, evaluation)
	end
end

--[[
	Cleans up all NPC records belonging to a completed match.
]]
function NPCService:CleanupMatchNPCs(matchId: string)
	local ids = matchNPCIds[matchId]
	if not ids then
		return
	end

	for _, id in ipairs(ids) do
		local rec = activeNPCs[id]
		if rec then
			clearStagedState(rec)
		end
		activeNPCs[id] = nil
	end
	matchNPCIds[matchId] = nil
end

function NPCService:Init()
	Network.OnServerEvent("BeginNPCAction", function(player: Player, npcId: any, category: any, itemId: any)
		self:HandleBeginAction(player, npcId, category, itemId)
	end)

	Network.OnServerEvent("CancelNPCAction", function(player: Player, npcId: any)
		self:HandleCancelAction(player, npcId)
	end)

	Network.OnServerEvent("ExecuteNPCAction", function(player: Player, npcId: any, category: any, itemId: any, quality: any)
		self:HandlePlayerAction(player, npcId, category, itemId, quality)
	end)
end

function NPCService:Start() end

return NPCService
