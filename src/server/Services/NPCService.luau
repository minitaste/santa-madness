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

	else
		local itemDef = ActionConfig.GetItem(category, itemId)
		local accent = if itemDef then itemDef.AccentColor else Color3.fromRGB(255, 215, 80)

		local stagedPart = Instance.new("Part")
		stagedPart.Name = "StagedPropPart"
		stagedPart.Size = Vector3.new(2.2, 2.2, 2.2)
		stagedPart.Color = accent
		stagedPart.Material = Enum.Material.Neon
		stagedPart.Transparency = 0.15
		stagedPart.CFrame = hrp.CFrame * CFrame.new(0, 0.6, -3.2)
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
	Spawns a 3D Gift prop in front of the NPC when a player completes the interactive Gift action.
]]
local function spawnGiftPropEffect(npcModel: Model, giftId: Types.GiftId)
	local hrp = npcModel.PrimaryPart
	if not hrp then
		return
	end

	local giftDef = ActionConfig.Gifts[giftId]
	local accent = if giftDef then giftDef.AccentColor else Color3.fromRGB(85, 215, 115)

	local prop = Instance.new("Part")
	prop.Name = "DeliveredGift_" .. giftId
	prop.Material = Enum.Material.SmoothPlastic
	prop.Color = accent
	prop.Anchored = true
	prop.CanCollide = false

	if giftId == "OversizedTeddy" then
		-- Start compact and inflate to 8-foot Grizzly Plushie!
		prop.Size = Vector3.new(1.5, 1.8, 1.5)
		prop.CFrame = hrp.CFrame * CFrame.new(0, 1.2, -3.4)
		prop.Parent = npcModel
		TweenService:Create(
			prop,
			TweenInfo.new(0.45, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
			{
				Size = Vector3.new(5.5, 6.8, 4.5),
				CFrame = hrp.CFrame * CFrame.new(0, 2.2, -3.6),
			}
		):Play()
	elseif giftId == "NoisySaxophone" then
		prop.Size = Vector3.new(1.8, 3.8, 1.4)
		prop.Material = Enum.Material.Metal
		prop.CFrame = hrp.CFrame * CFrame.new(0, 0.8, -2.6)
		prop.Parent = npcModel
	elseif giftId == "CoalInDisguise" then
		-- Next-Gen PS5 Console Box held proudly in front of the cheering NPC!
		prop.Size = Vector3.new(2.8, 3.2, 1.3)
		prop.Color = Color3.fromRGB(245, 248, 255)
		prop.CFrame = hrp.CFrame * CFrame.new(0, 0.8, -2.2)
		prop.Parent = npcModel

		local blueStripe = Instance.new("Part")
		blueStripe.Name = "PS5AccentStripe"
		blueStripe.Size = Vector3.new(2.85, 0.55, 1.35)
		blueStripe.Color = Color3.fromRGB(35, 120, 255)
		blueStripe.Material = Enum.Material.Neon
		blueStripe.CFrame = prop.CFrame * CFrame.new(0, 1.1, 0)
		blueStripe.Anchored = true
		blueStripe.CanCollide = false
		blueStripe.Parent = prop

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
		prop.Size = Vector3.new(3.0, 3.0, 3.0)
		prop.CFrame = hrp.CFrame * CFrame.new(0, 0.2, -2.8)
		prop.Parent = npcModel
	end

	-- Festive Gold Ribbon Overlay
	local ribbon = Instance.new("SelectionBox")
	ribbon.Color3 = Color3.fromRGB(255, 225, 85)
	ribbon.LineThickness = 0.08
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
	particles.Rate = 45
	particles.Speed = NumberRange.new(8, 15)
	particles.SpreadAngle = Vector2.new(180, 180)
	particles.Parent = prop

	task.delay(1.8, function()
		if particles.Parent then
			particles.Enabled = false
		end
	end)
end

--[[
	Executes comedic, cartoonish 3D physics & particle punishments on the target NPC rig.
]]
local function executePunishmentPhysics(npcModel: Model, punishmentId: Types.PunishmentId)
	local hrp = npcModel.PrimaryPart :: Part?
	local head = npcModel:FindFirstChild("Head") :: Part?
	if not hrp or not head then
		return
	end

	if punishmentId == "CoalLauncher" then
		-- 1. Lump of Coal Launcher: Fires a soot-trailing coal boulder that knocks the NPC backward
		local coal = Instance.new("Part")
		coal.Name = "CoalBoulder"
		coal.Shape = Enum.PartType.Ball
		coal.Size = Vector3.new(3.2, 3.2, 3.2)
		coal.Color = Color3.fromRGB(35, 35, 42)
		coal.Material = Enum.Material.Slate
		coal.CFrame = hrp.CFrame * CFrame.new(0, 2.5, -6.5)
		coal.Anchored = false
		coal.CanCollide = false
		coal.Parent = npcModel

		local soot = Instance.new("ParticleEmitter")
		soot.Color = ColorSequence.new(Color3.fromRGB(40, 40, 45))
		soot.Size = NumberSequence.new(1.5, 0)
		soot.Lifetime = NumberRange.new(0.5, 1.0)
		soot.Rate = 60
		soot.Speed = NumberRange.new(3, 8)
		soot.Parent = coal

		coal.AssemblyLinearVelocity = (hrp.Position - coal.Position).Unit * 60
		Debris:AddItem(coal, 3)

		task.delay(0.15, function()
			if hrp.Parent then
				hrp.Anchored = false
				hrp:ApplyImpulse(hrp.CFrame.LookVector * -160 + Vector3.new(0, 110, 0))
				hrp:ApplyAngularImpulse(Vector3.new(45, 20, 15))
				head.Color = Color3.fromRGB(55, 55, 62) -- Soot-covered face!
			end
		end)

	elseif punishmentId == "GiftMummyWrap" then
		-- 2. Gift Mummy Wrapper: Wraps the NPC in festive striped wrapping paper and a giant red bow
		local cocoon = Instance.new("Part")
		cocoon.Name = "GiftMummyCocoon"
		cocoon.Shape = Enum.PartType.Cylinder
		cocoon.Size = Vector3.new(5.2, 3.6, 3.6)
		cocoon.Color = Color3.fromRGB(225, 45, 70)
		cocoon.Material = Enum.Material.Fabric
		cocoon.CFrame = hrp.CFrame * CFrame.Angles(0, 0, math.rad(90))
		cocoon.Anchored = true
		cocoon.CanCollide = false
		cocoon.Parent = npcModel

		local bow = Instance.new("Part")
		bow.Name = "GiantGoldBow"
		bow.Size = Vector3.new(3.4, 1.5, 1.5)
		bow.Color = Color3.fromRGB(255, 215, 55)
		bow.Material = Enum.Material.Neon
		bow.CFrame = head.CFrame * CFrame.new(0, 1.6, 0)
		bow.Anchored = true
		bow.CanCollide = false
		bow.Parent = npcModel

		-- Spin the wrapped NPC like a cartoon top
		task.spawn(function()
			for _ = 1, 24 do
				if not hrp.Parent then
					break
				end
				hrp.CFrame *= CFrame.Angles(0, math.rad(30), 0)
				cocoon.CFrame = hrp.CFrame * CFrame.Angles(0, 0, math.rad(90))
				bow.CFrame = head.CFrame * CFrame.new(0, 1.6, 0)
				task.wait(0.04)
			end
		end)

	elseif punishmentId == "MiniBlizzard" then
		-- 3. Personal Blizzard Cloud: Spawns a localized storm cloud dumping snow and freezing the NPC
		local cloud = Instance.new("Part")
		cloud.Name = "BlizzardCloud"
		cloud.Size = Vector3.new(6, 2.2, 6)
		cloud.Color = Color3.fromRGB(175, 215, 245)
		cloud.Material = Enum.Material.SmoothPlastic
		cloud.CFrame = head.CFrame * CFrame.new(0, 4.5, 0)
		cloud.Anchored = true
		cloud.CanCollide = false
		cloud.Parent = npcModel

		local snow = Instance.new("ParticleEmitter")
		snow.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255))
		snow.Size = NumberSequence.new(0.45, 0.2)
		snow.Lifetime = NumberRange.new(0.8, 1.2)
		snow.Rate = 85
		snow.EmissionDirection = Enum.NormalId.Bottom
		snow.Speed = NumberRange.new(8, 14)
		snow.Parent = cloud

		-- Encase NPC in translucent ice block
		local iceBlock = Instance.new("Part")
		iceBlock.Name = "FrozenIceBlock"
		iceBlock.Size = Vector3.new(4.5, 6.5, 4.5)
		iceBlock.Color = Color3.fromRGB(135, 225, 255)
		iceBlock.Material = Enum.Material.Ice
		iceBlock.Transparency = 0.45
		iceBlock.CFrame = hrp.CFrame
		iceBlock.Anchored = true
		iceBlock.CanCollide = false
		iceBlock.Parent = npcModel

	elseif punishmentId == "EggnogSlip" then
		-- 4. Eggnog & Banana Peel Slip: Spawns spilled eggnog puddle + banana peel and flips the NPC feet-up
		local puddle = Instance.new("Part")
		puddle.Name = "EggnogPuddle"
		puddle.Shape = Enum.PartType.Cylinder
		puddle.Size = Vector3.new(0.25, 7, 7)
		puddle.Color = Color3.fromRGB(255, 240, 185)
		puddle.Material = Enum.Material.SmoothPlastic
		puddle.CFrame = (hrp.CFrame * CFrame.new(0, -2.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		puddle.Anchored = true
		puddle.CanCollide = false
		puddle.Parent = npcModel

		local peel = Instance.new("Part")
		peel.Name = "BananaPeel"
		peel.Size = Vector3.new(1.6, 0.5, 1.6)
		peel.Color = Color3.fromRGB(255, 225, 45)
		peel.CFrame = hrp.CFrame * CFrame.new(0, -2.2, -1)
		peel.Anchored = true
		peel.CanCollide = false
		peel.Parent = npcModel

		-- Cartoon backflip slip onto the floor
		TweenService:Create(
			hrp,
			TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ CFrame = (hrp.CFrame * CFrame.new(0, -0.8, 0)) * CFrame.Angles(math.rad(85), 0, math.rad(15)) }
		):Play()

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

			-- Alternate Kids and Adults with slight randomness
			local npcType: Types.NPCType = if (slotIndex + houseIndex) % 2 == 0 then "Kid" else "Adult"
			local isGood = rng:NextNumber() >= 0.48
			local reputation: Types.ReputationType = if isGood then "Good" else "Bad"
			local repScore = if isGood then rng:NextInteger(35, 100) else rng:NextInteger(-100, -35)

			local namePool = if npcType == "Kid" then NPCConfig.KidNames else NPCConfig.AdultNames
			local npcName = pickSeeded(namePool, rng)
			local personality = pickSeeded(NPCConfig.Personalities, rng)

			local bioPool = if isGood
				then (NPCConfig.NiceDeeds :: any)[npcType]
				else (NPCConfig.NaughtyCrimes :: any)[npcType]
			local crimeOrDeed = pickSeeded(bioPool, rng)

			local isDisguised = rng:NextNumber() < diffDef.DisguiseChance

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
	local evaluation = ScoreService:EvaluateAction(record.Data, category, itemId, record.RNG)
	record.Model:SetAttribute("ReactionDialogue", evaluation.ReactionDialogue)
	record.Model:SetAttribute("ReactionAnimationType", evaluation.ReactionAnimationType)

	-- Play articulated NPC reaction animation + 3D prop / physics / particle effect
	playNPCReactionAnimation(record.Model, evaluation.ReactionAnimationType, category, itemId)
	if category == "Gift" then
		spawnGiftPropEffect(record.Model, itemId :: Types.GiftId)
	else
		executePunishmentPhysics(record.Model, itemId :: Types.PunishmentId)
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

	Network.OnServerEvent("ExecuteNPCAction", function(player: Player, npcId: any, category: any, itemId: any)
		self:HandlePlayerAction(player, npcId, category, itemId)
	end)
end

function NPCService:Start() end

return NPCService
