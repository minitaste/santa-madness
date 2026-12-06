--!strict
--[[
	NPCService.luau
	Spawns NPCs per house across randomized room hiding spots, manages the two-stage
	interactive action lock (BeginNPCAction -> ExecuteNPCAction / CancelNPCAction),
	evaluates Gift/Punishment outcomes via ScoreService, and executes server-side 3D props,
	articulated limb animations, physics, and particle effects.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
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

export type GetPlayerMatchIdCallback = (player: Player) -> string?
export type GetMatchPlayersCallback = (matchId: string) -> { Player }

local NPCService = {}
local activeNPCs: { [string]: ActiveNPCRecord } = {}
local matchNPCIds: { [string]: { string } } = {}
local practiceSlotsById: { [string]: Types.PracticeDummySlot } = {}
local onResolvedCallback: OnNPCResolvedCallback? = nil
local getPlayerMatchIdCallback: GetPlayerMatchIdCallback? = nil
local getMatchPlayersCallback: GetMatchPlayersCallback? = nil

function NPCService:SetMatchLookupCallbacks(
	getPlayerMatchId: GetPlayerMatchIdCallback,
	getMatchPlayers: GetMatchPlayersCallback
)
	getPlayerMatchIdCallback = getPlayerMatchId
	getMatchPlayersCallback = getMatchPlayers
end

local function isPlayerAllowedForNPC(player: Player, matchId: string): boolean
	if not getPlayerMatchIdCallback then
		return true
	end
	local playerMatchId = getPlayerMatchIdCallback(player)
	if matchId == "LOBBY_PRACTICE" then
		return playerMatchId == nil
	end
	return playerMatchId == matchId
end

local function getLobbyPlayers(): { Player }
	local lobbyPlayers: { Player } = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if not getPlayerMatchIdCallback or getPlayerMatchIdCallback(plr) == nil then
			table.insert(lobbyPlayers, plr)
		end
	end
	return lobbyPlayers
end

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
		record.Model:SetAttribute("StagedCategory", nil)
		record.Model:SetAttribute("StagedItemId", nil)
		if not record.Data.IsResolved then
			record.Model:SetAttribute("FaceState", "Idle")
			local hrp = record.Model.PrimaryPart
			local scale = tonumber(record.Model:GetAttribute("RigScale")) or 1
			if hrp then
				local leftShoulder = hrp:FindFirstChild("LeftShoulderWeld") :: Weld?
				local rightShoulder = hrp:FindFirstChild("RightShoulderWeld") :: Weld?
				local leftHip = hrp:FindFirstChild("LeftHipWeld") :: Weld?
				local rightHip = hrp:FindFirstChild("RightHipWeld") :: Weld?
				local neck = hrp:FindFirstChild("NeckWeld") :: Weld?
				if leftShoulder then
					TweenService:Create(
						leftShoulder,
						TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(-1.45 * scale, 0.1 * scale, 0) }
					):Play()
				end
				if rightShoulder then
					TweenService:Create(
						rightShoulder,
						TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(1.45 * scale, 0.1 * scale, 0) }
					):Play()
				end
				if leftHip then
					TweenService:Create(
						leftHip,
						TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(-0.5 * scale, -1.9 * scale, 0) }
					):Play()
				end
				if rightHip then
					TweenService:Create(
						rightHip,
						TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(0.5 * scale, -1.9 * scale, 0) }
					):Play()
				end
				if neck then
					TweenService:Create(
						neck,
						TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(0, 1.9 * scale, 0) }
					):Play()
				end
			end
		end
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
		-- Detailed Holiday Fruitcake Bomb (loaf + icing + candied fruit studs + strapped dynamite + hazard ring)
		local cake = Instance.new("Part")
		cake.Name = "ArmedFruitcake"
		cake.Size = Vector3.new(2.5, 1.45, 2.5)
		cake.Color = Color3.fromRGB(132, 62, 34)
		cake.Material = Enum.Material.SmoothPlastic
		cake.CFrame = hrp.CFrame * CFrame.new(0, -1.2, -2.8)
		cake.Anchored = true
		cake.CanCollide = false
		cake.Parent = container

		local icing = Instance.new("Part")
		icing.Name = "FruitcakeIcing"
		icing.Size = Vector3.new(2.6, 0.35, 2.6)
		icing.Color = Color3.fromRGB(252, 246, 238)
		icing.Material = Enum.Material.SmoothPlastic
		icing.CFrame = cake.CFrame * CFrame.new(0, 0.72, 0)
		icing.Anchored = true
		icing.CanCollide = false
		icing.Parent = container

		-- Candied fruit studs on top of the icing
		local studConfigs = {
			{ Offset = Vector3.new(-0.7, 0.96, -0.6), Color = Color3.fromRGB(235, 45, 55) },
			{ Offset = Vector3.new(0.7, 0.96, -0.55), Color = Color3.fromRGB(55, 210, 95) },
			{ Offset = Vector3.new(-0.6, 0.96, 0.65), Color = Color3.fromRGB(255, 200, 45) },
			{ Offset = Vector3.new(0.65, 0.96, 0.6), Color = Color3.fromRGB(235, 45, 55) },
		}
		for idx, studCfg in ipairs(studConfigs) do
			local stud = Instance.new("Part")
			stud.Name = "CandiedFruit_" .. tostring(idx)
			stud.Shape = Enum.PartType.Ball
			stud.Size = Vector3.new(0.45, 0.35, 0.45)
			stud.Color = studCfg.Color
			stud.Material = Enum.Material.Neon
			stud.CFrame = cake.CFrame * CFrame.new(studCfg.Offset)
			stud.Anchored = true
			stud.CanCollide = false
			stud.Parent = container
		end

		-- Strapped red dynamite sticks around the fruitcake
		for idx, dx in ipairs({ -0.65, 0, 0.65 }) do
			local stick = Instance.new("Part")
			stick.Name = "DynamiteStick_" .. tostring(idx)
			stick.Shape = Enum.PartType.Cylinder
			stick.Size = Vector3.new(1.55, 0.42, 0.42)
			stick.Color = Color3.fromRGB(225, 38, 42)
			stick.Material = Enum.Material.SmoothPlastic
			stick.CFrame = (cake.CFrame * CFrame.new(dx, 0, -1.35)) * CFrame.Angles(0, 0, math.rad(90))
			stick.Anchored = true
			stick.CanCollide = false
			stick.Parent = container
		end

		-- Pulsing red ticking beacon + sizzling sparks
		local beacon = Instance.new("Part")
		beacon.Name = "TickingBeacon"
		beacon.Shape = Enum.PartType.Ball
		beacon.Size = Vector3.new(0.85, 0.85, 0.85)
		beacon.Color = Color3.fromRGB(255, 35, 35)
		beacon.Material = Enum.Material.Neon
		beacon.CFrame = cake.CFrame * CFrame.new(0, 1.15, 0)
		beacon.Anchored = true
		beacon.CanCollide = false
		beacon.Parent = container

		local beaconLight = Instance.new("PointLight")
		beaconLight.Color = Color3.fromRGB(255, 65, 40)
		beaconLight.Range = 14
		beaconLight.Brightness = 2.4
		beaconLight.Parent = beacon

		TweenService:Create(
			beacon,
			TweenInfo.new(0.28, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(1.15, 1.15, 1.15) }
		):Play()

		local sparks = Instance.new("ParticleEmitter")
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 235, 85), Color3.fromRGB(255, 55, 25))
		sparks.LightEmission = 0.9
		sparks.Size = NumberSequence.new(0.42, 0)
		sparks.Lifetime = NumberRange.new(0.25, 0.55)
		sparks.Rate = 65
		sparks.Speed = NumberRange.new(7, 14)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Parent = beacon

		-- Floating "ARMED!" warning badge above the bomb
		local warnGui = Instance.new("BillboardGui")
		warnGui.Name = "BombWarningBadge"
		warnGui.Size = UDim2.fromOffset(120, 32)
		warnGui.StudsOffset = Vector3.new(0, 1.7, 0)
		warnGui.AlwaysOnTop = true
		warnGui.Parent = beacon

		local warnLabel = Instance.new("TextLabel")
		warnLabel.Size = UDim2.fromScale(1, 1)
		warnLabel.BackgroundColor3 = Color3.fromRGB(215, 35, 40)
		warnLabel.TextColor3 = Color3.fromRGB(255, 240, 140)
		warnLabel.Font = Enum.Font.FredokaOne
		warnLabel.TextScaled = true
		warnLabel.Text = "⚠️ ARMED! ⚠️"
		warnLabel.Parent = warnGui
		local warnCorner = Instance.new("UICorner")
		warnCorner.CornerRadius = UDim.new(0, 8)
		warnCorner.Parent = warnLabel

		-- Glowing red hazard blast-radius ring on the floor
		local hazardRing = Instance.new("Part")
		hazardRing.Name = "BlastHazardRing"
		hazardRing.Shape = Enum.PartType.Cylinder
		hazardRing.Size = Vector3.new(0.14, 7.2, 7.2)
		hazardRing.Color = Color3.fromRGB(255, 70, 45)
		hazardRing.Material = Enum.Material.Neon
		hazardRing.Transparency = 0.55
		hazardRing.CFrame = (cake.CFrame * CFrame.new(0, -0.72, 0)) * CFrame.Angles(0, 0, math.rad(90))
		hazardRing.Anchored = true
		hazardRing.CanCollide = false
		hazardRing.Parent = container
		TweenService:Create(
			hazardRing,
			TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.25, Size = Vector3.new(0.14, 8.2, 8.2) }
		):Play()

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

		-- Visible fuse cord connecting the Detonator Box straight to the Armed Fruitcake
		local fuseCord = Instance.new("Part")
		fuseCord.Name = "DetonatorFuseCord"
		fuseCord.Shape = Enum.PartType.Cylinder
		fuseCord.Size = Vector3.new(2.8, 0.16, 0.16)
		fuseCord.Color = Color3.fromRGB(255, 195, 55)
		fuseCord.Material = Enum.Material.Neon
		fuseCord.CFrame = (hrp.CFrame * CFrame.new(0, -1.75, -4.1)) * CFrame.Angles(0, math.rad(90), 0)
		fuseCord.Anchored = true
		fuseCord.CanCollide = false
		fuseCord.Parent = container

	elseif itemId == "CoalInDisguise" then
		-- Glowing PlayStation-blue reveal spotlight ring on the floor (player holds the PS5 console box)
		local revealRing = Instance.new("Part")
		revealRing.Name = "PS5StageHalo"
		revealRing.Shape = Enum.PartType.Cylinder
		revealRing.Size = Vector3.new(0.16, 4.4, 4.4)
		revealRing.Color = Color3.fromRGB(45, 130, 255)
		revealRing.Material = Enum.Material.Neon
		revealRing.Transparency = 0.35
		revealRing.CFrame = (hrp.CFrame * CFrame.new(0, -2.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
		revealRing.Anchored = true
		revealRing.CanCollide = false
		revealRing.Parent = container
		TweenService:Create(
			revealRing,
			TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(0.16, 5.1, 5.1), Transparency = 0.15 }
		):Play()

	elseif itemId == "NoisySaxophone" then
		-- Glowing golden jazz spotlight ring on the floor (player holds the brass saxophone)
		local jazzRing = Instance.new("Part")
		jazzRing.Name = "JazzStageHalo"
		jazzRing.Shape = Enum.PartType.Cylinder
		jazzRing.Size = Vector3.new(0.16, 4.4, 4.4)
		jazzRing.Color = Color3.fromRGB(255, 205, 55)
		jazzRing.Material = Enum.Material.Neon
		jazzRing.Transparency = 0.35
		jazzRing.CFrame = (hrp.CFrame * CFrame.new(0, -2.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
		jazzRing.Anchored = true
		jazzRing.CanCollide = false
		jazzRing.Parent = container
		TweenService:Create(
			jazzRing,
			TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(0.16, 5.0, 5.0), Transparency = 0.15 }
		):Play()

	elseif itemId == "ClassicToyBox" then
		-- Glowing festive green floor halo under the NPC while player prepares the Toy Box
		local toyRing = Instance.new("Part")
		toyRing.Name = "ToyBoxStageHalo"
		toyRing.Shape = Enum.PartType.Cylinder
		toyRing.Size = Vector3.new(0.16, 4.4, 4.4)
		toyRing.Color = Color3.fromRGB(55, 195, 95)
		toyRing.Material = Enum.Material.Neon
		toyRing.Transparency = 0.35
		toyRing.CFrame = (hrp.CFrame * CFrame.new(0, -2.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
		toyRing.Anchored = true
		toyRing.CanCollide = false
		toyRing.Parent = container
		TweenService:Create(
			toyRing,
			TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(0.16, 5.0, 5.0), Transparency = 0.15 }
		):Play()

	elseif itemId == "OversizedTeddy" then
		-- Glowing warm amber floor halo under the NPC while player inflates the Teddy Plushie
		local teddyRing = Instance.new("Part")
		teddyRing.Name = "TeddyStageHalo"
		teddyRing.Shape = Enum.PartType.Cylinder
		teddyRing.Size = Vector3.new(0.16, 4.4, 4.4)
		teddyRing.Color = Color3.fromRGB(225, 155, 80)
		teddyRing.Material = Enum.Material.Neon
		teddyRing.Transparency = 0.35
		teddyRing.CFrame = (hrp.CFrame * CFrame.new(0, -2.55, 0)) * CFrame.Angles(0, 0, math.rad(90))
		teddyRing.Anchored = true
		teddyRing.CanCollide = false
		teddyRing.Parent = container
		TweenService:Create(
			teddyRing,
			TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(0.16, 5.1, 5.1), Transparency = 0.15 }
		):Play()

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

	elseif itemId == "CakeFaceThrow" then
		-- Frosted pink bullseye reticle floating right in front of the NPC's face
		local headPart = npcModel:FindFirstChild("Head") :: BasePart?
		local targetCF = if headPart then headPart.CFrame * CFrame.new(0, 0, -1.6) else hrp.CFrame * CFrame.new(0, 1.7, -1.8)
		local reticle = Instance.new("Part")
		reticle.Name = "CakeFaceReticle"
		reticle.Shape = Enum.PartType.Cylinder
		reticle.Size = Vector3.new(0.16, 2.5, 2.5)
		reticle.Color = Color3.fromRGB(255, 145, 195)
		reticle.Material = Enum.Material.Neon
		reticle.Transparency = 0.35
		reticle.CFrame = targetCF * CFrame.Angles(0, math.rad(90), 0)
		reticle.Anchored = true
		reticle.CanCollide = false
		reticle.Parent = container
		TweenService:Create(
			reticle,
			TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Size = Vector3.new(0.16, 2.9, 2.9), Transparency = 0.15 }
		):Play()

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
	local faceState: Types.NPCFaceState = if animType == "Cheer" or (category == "Gift" and itemId == "CoalInDisguise")
		then "Happy"
		elseif animType == "CartoonShock" then "Shocked"
		elseif animType == "Cry" then "Crying"
		elseif animType == "EvilLaugh" then "EvilGrin"
		else "Idle"
	npcModel:SetAttribute("FaceState", faceState)

	local hrp = npcModel.PrimaryPart :: Part?
	if not hrp then
		return
	end

	local scale = tonumber(npcModel:GetAttribute("RigScale")) or 1
	local leftShoulder = hrp:FindFirstChild("LeftShoulderWeld") :: Weld?
	local rightShoulder = hrp:FindFirstChild("RightShoulderWeld") :: Weld?
	local leftHip = hrp:FindFirstChild("LeftHipWeld") :: Weld?
	local rightHip = hrp:FindFirstChild("RightHipWeld") :: Weld?
	local neck = hrp:FindFirstChild("NeckWeld") :: Weld?

	if animType == "Cheer" or (category == "Gift" and itemId == "CoalInDisguise") then
		-- Raise both arms high in joy and kick heels while jumping repeatedly!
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
			for jumpIdx = 1, 4 do
				if not hrp.Parent or not hrp.Anchored then
					break
				end
				local sign = if jumpIdx % 2 == 0 then 1 else -1
				if leftHip and rightHip then
					TweenService:Create(
						leftHip,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(-0.55 * scale, -1.75 * scale, 0) * CFrame.Angles(math.rad(22 * sign), 0, math.rad(-10)) }
					):Play()
					TweenService:Create(
						rightHip,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(0.55 * scale, -1.75 * scale, 0) * CFrame.Angles(math.rad(-22 * sign), 0, math.rad(10)) }
					):Play()
				end
				local upTween = TweenService:Create(
					hrp,
					TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ CFrame = baseCF * CFrame.new(0, 1.65, 0) * CFrame.Angles(0, math.rad(8 * sign), 0) }
				)
				upTween:Play()
				task.wait(0.16)
				if not hrp.Parent or not hrp.Anchored then
					break
				end
				if leftHip and rightHip then
					TweenService:Create(
						leftHip,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(-0.5 * scale, -1.9 * scale, 0) }
					):Play()
					TweenService:Create(
						rightHip,
						TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ C0 = CFrame.new(0.5 * scale, -1.9 * scale, 0) }
					):Play()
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
		-- Flail arms & splay legs wide in cartoon shock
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
		if leftHip and rightHip then
			TweenService:Create(
				leftHip,
				TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-0.62 * scale, -1.82 * scale, -0.15 * scale) * CFrame.Angles(math.rad(25), 0, math.rad(-18)) }
			):Play()
			TweenService:Create(
				rightHip,
				TweenInfo.new(0.15, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(0.62 * scale, -1.82 * scale, 0.15 * scale) * CFrame.Angles(math.rad(-20), 0, math.rad(18)) }
			):Play()
		end

	elseif animType == "Cry" then
		-- Cover face, droop head & buckle knees in sadness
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
		if leftHip and rightHip then
			TweenService:Create(
				leftHip,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-0.48 * scale, -1.85 * scale, -0.12 * scale) * CFrame.Angles(math.rad(14), 0, math.rad(8)) }
			):Play()
			TweenService:Create(
				rightHip,
				TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(0.48 * scale, -1.85 * scale, -0.12 * scale) * CFrame.Angles(math.rad(14), 0, math.rad(-8)) }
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
		if leftHip and rightHip then
			TweenService:Create(
				leftHip,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-0.62 * scale, -1.9 * scale, 0) * CFrame.Angles(0, 0, math.rad(-10)) }
			):Play()
			TweenService:Create(
				rightHip,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(0.62 * scale, -1.9 * scale, 0) * CFrame.Angles(0, 0, math.rad(10)) }
			):Play()
		end
	end
end

--[[
	Helper to spawn orbiting dizzy stars above an NPC's head for comedic punishments.
]]
local function spawnDizzyStars(head: BasePart, _parent: Instance)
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

		task.delay(0.20, function()
			if not prop.Parent then
				return
			end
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
		end)
	end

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
local function launchNPCIntoFlight(
	npcModel: Model,
	hrp: Part,
	linearVelocity: Vector3,
	angularVelocity: Vector3,
	actorPlayer: Player?
)
	local humanoid = npcModel:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.PlatformStand = true
		pcall(function()
			humanoid:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Running, false)
			humanoid:SetStateEnabled(Enum.HumanoidStateType.RunningNoPhysics, false)
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
		end)
	end

	-- Lift slightly off the floor and add comedic bounce so ground friction never snags the launch
	hrp.CFrame = hrp.CFrame + Vector3.new(0, 0.4, 0)
	hrp.CustomPhysicalProperties = PhysicalProperties.new(0.7, 0.25, 0.55, 1, 1)

	-- Replicate launch vectors so the owning client applies the impulse smoothly at 60+ FPS
	local ownerUserId = if actorPlayer and actorPlayer.Parent then actorPlayer.UserId else 0
	npcModel:SetAttribute("LaunchOwnerUserId", ownerUserId)
	npcModel:SetAttribute("LaunchLinearVelocity", linearVelocity)
	npcModel:SetAttribute("LaunchAngularVelocity", angularVelocity)
	npcModel:SetAttribute("LaunchNonce", os.clock())

	hrp.Anchored = false
	if actorPlayer and actorPlayer.Parent then
		pcall(function()
			hrp:SetNetworkOwner(actorPlayer)
		end)
	else
		pcall(function()
			hrp:SetNetworkOwner(nil)
		end)
	end

	hrp.AssemblyLinearVelocity = linearVelocity
	hrp.AssemblyAngularVelocity = angularVelocity
end

--[[
	Executes comedic, cartoonish 3D physics & particle punishments on the target NPC rig.
]]
local function executePunishmentPhysics(
	npcModel: Model,
	punishmentId: Types.PunishmentId,
	quality: Types.MinigameQuality,
	actorPlayer: Player?
)
	local hrp = npcModel.PrimaryPart :: Part?
	local head = npcModel:FindFirstChild("Head") :: Part?
	if not hrp or not head then
		return
	end

	local powerMult = if quality == "Perfect" then 1.3 elseif quality == "Great" then 1.15 else 1.0

	if punishmentId == "CoalLauncher" then
		-- 1. Lump of Coal Cannon: Fast anchored coal boulder tween -> instant soot impact & smooth ragdoll launch!
		local launchStartCF = hrp.CFrame * CFrame.new(0, 1.4, -6.4)
		local impactCF = hrp.CFrame * CFrame.new(0, 0.8, -0.4)

		local coal = Instance.new("Part")
		coal.Name = "CoalBoulder"
		coal.Shape = Enum.PartType.Ball
		coal.Size = Vector3.new(3.0, 3.0, 3.0)
		coal.Color = Color3.fromRGB(32, 32, 38)
		coal.Material = Enum.Material.Slate
		coal.CFrame = launchStartCF
		coal.Anchored = true
		coal.CanCollide = false
		coal.Parent = npcModel

		local soot = Instance.new("ParticleEmitter")
		soot.Color = ColorSequence.new(Color3.fromRGB(45, 45, 50), Color3.fromRGB(255, 120, 45))
		soot.Size = NumberSequence.new(1.5, 0)
		soot.Lifetime = NumberRange.new(0.35, 0.7)
		soot.Rate = 95
		soot.Speed = NumberRange.new(4, 10)
		soot.Parent = coal

		TweenService:Create(
			coal,
			TweenInfo.new(0.05, Enum.EasingStyle.Linear),
			{ CFrame = impactCF }
		):Play()

		task.delay(0.05, function()
			if coal.Parent then
				soot.Enabled = false
				coal.Transparency = 1
				Debris:AddItem(coal, 0.75)
			end
			if hrp.Parent and head.Parent then
				-- Impact soot burst + fiery shockwave ring
				local impactPuff = Instance.new("ParticleEmitter")
				impactPuff.Color = ColorSequence.new(Color3.fromRGB(40, 40, 46), Color3.fromRGB(255, 120, 45))
				impactPuff.Size = NumberSequence.new(2.0, 0)
				impactPuff.Lifetime = NumberRange.new(0.45, 0.9)
				impactPuff.Speed = NumberRange.new(16, 32)
				impactPuff.SpreadAngle = Vector2.new(180, 180)
				impactPuff.Rate = 0
				impactPuff.Parent = hrp
				impactPuff:Emit(60)
				Debris:AddItem(impactPuff, 1.4)

				local shock = Instance.new("Part")
				shock.Name = "CoalImpactRing"
				shock.Shape = Enum.PartType.Ball
				shock.Size = Vector3.new(2.2, 2.2, 2.2)
				shock.Color = Color3.fromRGB(255, 130, 50)
				shock.Material = Enum.Material.Neon
				shock.Transparency = 0.25
				shock.CFrame = impactCF
				shock.Anchored = true
				shock.CanCollide = false
				shock.Parent = npcModel
				TweenService:Create(
					shock,
					TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = Vector3.new(11, 11, 11), Transparency = 1 }
				):Play()
				Debris:AddItem(shock, 0.32)

				local knockDir = (-hrp.CFrame.LookVector).Unit
				head.Color = Color3.fromRGB(48, 48, 55) -- Soot-covered face!
				launchNPCIntoFlight(
					npcModel,
					hrp,
					knockDir * (95 * powerMult) + Vector3.new(0, 52 * powerMult, 0),
					Vector3.new(20, 14, 18),
					actorPlayer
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
		fist.Size = Vector3.new(3.2, 3.2, 3.2)
		fist.Color = Color3.fromRGB(235, 38, 62)
		fist.Material = Enum.Material.SmoothPlastic
		fist.CFrame = startCF
		fist.Anchored = true
		fist.CanCollide = false
		fist.Parent = gloveModel

		local thumb = Instance.new("Part")
		thumb.Name = "PeppermintThumb"
		thumb.Shape = Enum.PartType.Ball
		thumb.Size = Vector3.new(1.35, 1.35, 1.35)
		thumb.Color = Color3.fromRGB(220, 32, 54)
		thumb.Material = Enum.Material.SmoothPlastic
		thumb.CFrame = startCF * CFrame.new(-1.35, 0.35, -0.3)
		thumb.Anchored = true
		thumb.CanCollide = false
		thumb.Parent = gloveModel

		local stripe = Instance.new("Part")
		stripe.Name = "CandyStripe"
		stripe.Shape = Enum.PartType.Cylinder
		stripe.Size = Vector3.new(0.65, 2.5, 2.5)
		stripe.Color = Color3.fromRGB(252, 252, 255)
		stripe.Material = Enum.Material.SmoothPlastic
		stripe.CFrame = (startCF * CFrame.new(0, 0, -1.3)) * CFrame.Angles(0, math.rad(90), 0)
		stripe.Anchored = true
		stripe.CanCollide = false
		stripe.Parent = gloveModel

		local cuff = Instance.new("Part")
		cuff.Name = "GoldWristCuff"
		cuff.Shape = Enum.PartType.Cylinder
		cuff.Size = Vector3.new(1.0, 2.15, 2.15)
		cuff.Color = Color3.fromRGB(255, 212, 60)
		cuff.Material = Enum.Material.Metal
		cuff.CFrame = (startCF * CFrame.new(0, 0, -2.0)) * CFrame.Angles(0, math.rad(90), 0)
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
		TweenService:Create(
			thumb,
			TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ CFrame = impactCF * CFrame.new(-1.35, 0.35, -0.3) }
		):Play()
		TweenService:Create(
			stripe,
			TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ CFrame = (impactCF * CFrame.new(0, 0, -1.3)) * CFrame.Angles(0, math.rad(90), 0) }
		):Play()
		TweenService:Create(
			cuff,
			TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{ CFrame = (impactCF * CFrame.new(0, 0, -2.0)) * CFrame.Angles(0, math.rad(90), 0) }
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
				Vector3.new(24, 16, 20),
				actorPlayer
			)
		end)

		Debris:AddItem(gloveModel, 0.85)

	elseif punishmentId == "CakeFaceThrow" then
		-- 4. Whipped Cream Cake Toss: 3D frosted cake flies straight into the NPC's face -> frosting splat + sprinkles + stagger!
		local launchCF = head.CFrame * CFrame.new(0, -0.2, -6.2)
		local impactCF = head.CFrame * CFrame.new(0, 0, -0.75)

		local flyingCake = Instance.new("Model")
		flyingCake.Name = "FlyingWhippedCake"

		local tin = Instance.new("Part")
		tin.Name = "CakeTin"
		tin.Shape = Enum.PartType.Cylinder
		tin.Size = Vector3.new(0.22, 2.2, 2.2)
		tin.Color = Color3.fromRGB(215, 222, 232)
		tin.Material = Enum.Material.Metal
		tin.CFrame = launchCF * CFrame.Angles(0, 0, math.rad(90))
		tin.Anchored = true
		tin.CanCollide = false
		tin.Parent = flyingCake

		local sponge = Instance.new("Part")
		sponge.Name = "CakeSponge"
		sponge.Shape = Enum.PartType.Cylinder
		sponge.Size = Vector3.new(0.75, 1.9, 1.9)
		sponge.Color = Color3.fromRGB(252, 226, 175)
		sponge.Material = Enum.Material.SmoothPlastic
		sponge.CFrame = (launchCF * CFrame.new(0, 0.45, 0)) * CFrame.Angles(0, 0, math.rad(90))
		sponge.Anchored = true
		sponge.CanCollide = false
		sponge.Parent = flyingCake

		local frosting = Instance.new("Part")
		frosting.Name = "CakeFrosting"
		frosting.Shape = Enum.PartType.Cylinder
		frosting.Size = Vector3.new(0.45, 2.05, 2.05)
		frosting.Color = Color3.fromRGB(255, 245, 250)
		frosting.Material = Enum.Material.SmoothPlastic
		frosting.CFrame = (launchCF * CFrame.new(0, 0.95, 0)) * CFrame.Angles(0, 0, math.rad(90))
		frosting.Anchored = true
		frosting.CanCollide = false
		frosting.Parent = flyingCake

		local cherry = Instance.new("Part")
		cherry.Name = "CakeCherry"
		cherry.Shape = Enum.PartType.Ball
		cherry.Size = Vector3.new(0.42, 0.42, 0.42)
		cherry.Color = Color3.fromRGB(235, 35, 55)
		cherry.Material = Enum.Material.SmoothPlastic
		cherry.CFrame = launchCF * CFrame.new(0, 1.32, 0)
		cherry.Anchored = true
		cherry.CanCollide = false
		cherry.Parent = flyingCake

		flyingCake.PrimaryPart = sponge
		flyingCake.Parent = npcModel

		local flyTweenInfo = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(tin, flyTweenInfo, { CFrame = impactCF * CFrame.Angles(0, math.rad(90), 0) }):Play()
		TweenService:Create(sponge, flyTweenInfo, { CFrame = impactCF * CFrame.Angles(0, math.rad(90), 0) }):Play()
		TweenService:Create(frosting, flyTweenInfo, { CFrame = impactCF * CFrame.Angles(0, math.rad(90), 0) }):Play()
		TweenService:Create(cherry, flyTweenInfo, { CFrame = impactCF }):Play()

		task.delay(0.18, function()
			if flyingCake.Parent then
				flyingCake:Destroy()
			end
			if not hrp.Parent or not head.Parent or not npcModel.Parent then
				return
			end

			-- 3D Frosting Splat welded onto the NPC's face
			local splat = Instance.new("Part")
			splat.Name = "CakeFaceSplat"
			splat.Shape = Enum.PartType.Cylinder
			splat.Size = Vector3.new(0.32, 2.35, 2.35)
			splat.Color = Color3.fromRGB(255, 245, 250)
			splat.Material = Enum.Material.SmoothPlastic
			splat.CFrame = (head.CFrame * CFrame.new(0, 0, -0.62)) * CFrame.Angles(0, math.rad(90), 0)
			splat.Anchored = false
			splat.CanCollide = false
			splat.Massless = true
			splat.Parent = npcModel
			local splatWeld = Instance.new("WeldConstraint")
			splatWeld.Part0 = head
			splatWeld.Part1 = splat
			splatWeld.Parent = splat

			-- Pink icing rim & squished cherry on the nose
			local dripOffsets = {
				Vector3.new(-0.55, -0.55, -0.72),
				Vector3.new(0.5, -0.62, -0.72),
				Vector3.new(0.68, 0.35, -0.70),
				Vector3.new(-0.62, 0.42, -0.70),
			}
			for idx, offset in ipairs(dripOffsets) do
				local drip = Instance.new("Part")
				drip.Name = "FrostingDrip_" .. tostring(idx)
				drip.Shape = Enum.PartType.Ball
				drip.Size = Vector3.new(0.55, 0.65, 0.35)
				drip.Color = if idx % 2 == 0 then Color3.fromRGB(255, 165, 205) else Color3.fromRGB(255, 248, 252)
				drip.Material = Enum.Material.SmoothPlastic
				drip.CFrame = head.CFrame * CFrame.new(offset)
				drip.Anchored = false
				drip.CanCollide = false
				drip.Massless = true
				drip.Parent = npcModel
				local dripWeld = Instance.new("WeldConstraint")
				dripWeld.Part0 = head
				dripWeld.Part1 = drip
				dripWeld.Parent = drip
			end

			local noseCherry = Instance.new("Part")
			noseCherry.Name = "SquishedCherry"
			noseCherry.Shape = Enum.PartType.Ball
			noseCherry.Size = Vector3.new(0.42, 0.42, 0.35)
			noseCherry.Color = Color3.fromRGB(235, 35, 55)
			noseCherry.Material = Enum.Material.SmoothPlastic
			noseCherry.CFrame = head.CFrame * CFrame.new(0, 0.05, -0.82)
			noseCherry.Anchored = false
			noseCherry.CanCollide = false
			noseCherry.Massless = true
			noseCherry.Parent = npcModel
			local cherryWeld = Instance.new("WeldConstraint")
			cherryWeld.Part0 = head
			cherryWeld.Part1 = noseCherry
			cherryWeld.Parent = noseCherry

			-- Whipped cream & rainbow sprinkles burst!
			local creamBurst = Instance.new("ParticleEmitter")
			creamBurst.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 252)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 155, 205)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 235, 255)),
			})
			creamBurst.Size = NumberSequence.new(0.7, 0)
			creamBurst.Lifetime = NumberRange.new(0.45, 0.95)
			creamBurst.Speed = NumberRange.new(10, 24)
			creamBurst.SpreadAngle = Vector2.new(160, 160)
			creamBurst.Rate = 0
			creamBurst.Parent = head
			creamBurst:Emit(math.floor(60 * powerMult))
			Debris:AddItem(creamBurst, 1.3)

			spawnDizzyStars(head, npcModel)

			-- Comedic backward stagger & flat-on-back flop
			local baseCF = hrp.CFrame
			local staggerCF = (baseCF * CFrame.new(0, 0.85 * powerMult, 1.6 * powerMult)) * CFrame.Angles(math.rad(38), 0, math.rad(10))
			local flopCF = (baseCF * CFrame.new(0, -1.15, 2.4 * powerMult)) * CFrame.Angles(math.rad(88), 0, math.rad(16))

			TweenService:Create(
				hrp,
				TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = staggerCF }
			):Play()

			task.delay(0.22, function()
				if hrp.Parent then
					TweenService:Create(
						hrp,
						TweenInfo.new(0.26, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
						{ CFrame = flopCF }
					):Play()
				end
			end)
		end)

	elseif punishmentId == "ExplosiveFruitcake" then
		-- 5. Upgraded Explosive Grandma Fruitcake: Fuse zip + bulging incandescent fruitcake -> mega cartoon mushroom-cloud detonation!
		local blastOrigin = (hrp.CFrame * CFrame.new(0, -0.9, -2.8)).Position
		local floorOrigin = (hrp.CFrame * CFrame.new(0, -2.5, -2.8)).Position
		local detonatorOrigin = (hrp.CFrame * CFrame.new(0, -1.75, -5.4)).Position

		-- Phase 1 (0.00s -> 0.26s): Glowing fuse spark zips into a bulging, overheating Fruitcake Bomb!
		local fuseSpark = Instance.new("Part")
		fuseSpark.Name = "FuseZipSpark"
		fuseSpark.Shape = Enum.PartType.Ball
		fuseSpark.Size = Vector3.new(0.75, 0.75, 0.75)
		fuseSpark.Color = Color3.fromRGB(255, 240, 110)
		fuseSpark.Material = Enum.Material.Neon
		fuseSpark.CFrame = CFrame.new(detonatorOrigin)
		fuseSpark.Anchored = true
		fuseSpark.CanCollide = false
		fuseSpark.Parent = npcModel
		TweenService:Create(
			fuseSpark,
			TweenInfo.new(0.12, Enum.EasingStyle.Linear),
			{ CFrame = CFrame.new(blastOrigin) }
		):Play()
		Debris:AddItem(fuseSpark, 0.14)

		local swellCake = Instance.new("Part")
		swellCake.Name = "OverheatingFruitcake"
		swellCake.Size = Vector3.new(2.5, 1.45, 2.5)
		swellCake.Color = Color3.fromRGB(165, 72, 34)
		swellCake.Material = Enum.Material.Neon
		swellCake.CFrame = CFrame.new(blastOrigin)
		swellCake.Anchored = true
		swellCake.CanCollide = false
		swellCake.Parent = npcModel

		local swellSparks = Instance.new("ParticleEmitter")
		swellSparks.Color = ColorSequence.new(Color3.fromRGB(255, 245, 120), Color3.fromRGB(255, 65, 25))
		swellSparks.LightEmission = 1
		swellSparks.Size = NumberSequence.new(0.65, 0)
		swellSparks.Lifetime = NumberRange.new(0.18, 0.35)
		swellSparks.Rate = 130
		swellSparks.Speed = NumberRange.new(12, 24)
		swellSparks.SpreadAngle = Vector2.new(180, 180)
		swellSparks.Parent = swellCake

		TweenService:Create(
			swellCake,
			TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.In),
			{
				Size = Vector3.new(4.1, 2.8, 4.1),
				Color = Color3.fromRGB(255, 250, 210),
			}
		):Play()

		task.delay(0.26, function()
			if swellCake.Parent then
				swellCake:Destroy()
			end
			if not hrp.Parent or not head.Parent or not npcModel.Parent then
				return
			end

			-- Blinding PointLight flash that briefly lights up the entire room
			local flashAnchor = Instance.new("Part")
			flashAnchor.Name = "BlastFlashAnchor"
			flashAnchor.Size = Vector3.new(1, 1, 1)
			flashAnchor.Transparency = 1
			flashAnchor.Anchored = true
			flashAnchor.CanCollide = false
			flashAnchor.CFrame = CFrame.new(blastOrigin)
			flashAnchor.Parent = npcModel

			local blastLight = Instance.new("PointLight")
			blastLight.Color = Color3.fromRGB(255, 200, 95)
			blastLight.Range = 42
			blastLight.Brightness = 8
			blastLight.Parent = flashAnchor
			TweenService:Create(
				blastLight,
				TweenInfo.new(0.48, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Brightness = 0, Range = 6 }
			):Play()
			Debris:AddItem(flashAnchor, 0.55)

			-- Comic "💥 KA-BOOM!!" 3D BillboardGui pop-up
			local boomAnchor = Instance.new("Part")
			boomAnchor.Name = "ComicBoomAnchor"
			boomAnchor.Size = Vector3.new(0.5, 0.5, 0.5)
			boomAnchor.Transparency = 1
			boomAnchor.Anchored = true
			boomAnchor.CanCollide = false
			boomAnchor.CFrame = CFrame.new(blastOrigin + Vector3.new(0, 4.2, 0))
			boomAnchor.Parent = npcModel

			local boomGui = Instance.new("BillboardGui")
			boomGui.Size = UDim2.fromOffset(230, 105)
			boomGui.AlwaysOnTop = true
			boomGui.Parent = boomAnchor

			local boomLabel = Instance.new("TextLabel")
			boomLabel.Size = UDim2.fromScale(1, 1)
			boomLabel.BackgroundTransparency = 1
			boomLabel.Font = Enum.Font.FredokaOne
			boomLabel.Text = "💥 KA-BOOM!!"
			boomLabel.TextColor3 = Color3.fromRGB(255, 240, 80)
			boomLabel.TextStrokeColor3 = Color3.fromRGB(205, 30, 25)
			boomLabel.TextStrokeTransparency = 0
			boomLabel.TextScaled = true
			boomLabel.Parent = boomGui
			TweenService:Create(
				boomAnchor,
				TweenInfo.new(0.85, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = CFrame.new(blastOrigin + Vector3.new(0, 8.2, 0)) }
			):Play()
			Debris:AddItem(boomAnchor, 1.15)

			-- Triple-layer expanding fireball (white-hot core + fiery orange sphere + crimson thermal shell)
			local fireballLayers = {
				{ Name = "BoomCoreFlash", Start = 3.0, End = 16, Color = Color3.fromRGB(255, 252, 220), Dur = 0.24, Trans = 0.02 },
				{ Name = "BoomShockwave", Start = 2.5, End = 24, Color = Color3.fromRGB(255, 125, 35), Dur = 0.42, Trans = 0.18 },
				{ Name = "BoomThermalShell", Start = 3.0, End = 28, Color = Color3.fromRGB(235, 50, 35), Dur = 0.52, Trans = 0.35 },
			}
			for _, layer in ipairs(fireballLayers) do
				local sphere = Instance.new("Part")
				sphere.Name = layer.Name
				sphere.Shape = Enum.PartType.Ball
				sphere.Size = Vector3.new(layer.Start, layer.Start, layer.Start)
				sphere.Color = layer.Color
				sphere.Material = Enum.Material.Neon
				sphere.Transparency = layer.Trans
				sphere.CFrame = CFrame.new(blastOrigin)
				sphere.Anchored = true
				sphere.CanCollide = false
				sphere.Parent = npcModel
				TweenService:Create(
					sphere,
					TweenInfo.new(layer.Dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = Vector3.new(layer.End, layer.End, layer.End), Transparency = 1 }
				):Play()
				Debris:AddItem(sphere, layer.Dur + 0.06)
			end

			-- Double horizontal ground-hugging shockwave rings (gold inner + crimson outer)
			local ringSpecs = {
				{ Name = "BoomGroundRingInner", Color = Color3.fromRGB(255, 210, 65), EndDiam = 28, Dur = 0.45, Height = 0.35 },
				{ Name = "BoomGroundRingOuter", Color = Color3.fromRGB(255, 75, 40), EndDiam = 32, Dur = 0.58, Height = 0.28 },
			}
			for _, spec in ipairs(ringSpecs) do
				local ring = Instance.new("Part")
				ring.Name = spec.Name
				ring.Shape = Enum.PartType.Cylinder
				ring.Size = Vector3.new(spec.Height, 3, 3)
				ring.Color = spec.Color
				ring.Material = Enum.Material.Neon
				ring.Transparency = 0.12
				ring.CFrame = CFrame.new(floorOrigin + Vector3.new(0, 0.22, 0)) * CFrame.Angles(0, 0, math.rad(90))
				ring.Anchored = true
				ring.CanCollide = false
				ring.Parent = npcModel
				TweenService:Create(
					ring,
					TweenInfo.new(spec.Dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = Vector3.new(spec.Height, spec.EndDiam, spec.EndDiam), Transparency = 1 }
				):Play()
				Debris:AddItem(ring, spec.Dur + 0.06)
			end

			-- Charred scorch crater + cooling glowing ember core left on the floor
			local scorch = Instance.new("Part")
			scorch.Name = "BlastScorchMark"
			scorch.Shape = Enum.PartType.Cylinder
			scorch.Size = Vector3.new(0.12, 1.5, 1.5)
			scorch.Color = Color3.fromRGB(22, 20, 22)
			scorch.Material = Enum.Material.Slate
			scorch.Transparency = 0.12
			scorch.CFrame = CFrame.new(floorOrigin) * CFrame.Angles(0, 0, math.rad(90))
			scorch.Anchored = true
			scorch.CanCollide = false
			scorch.Parent = npcModel
			TweenService:Create(
				scorch,
				TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = Vector3.new(0.12, 10.5, 10.5) }
			):Play()

			local emberGlow = Instance.new("Part")
			emberGlow.Name = "BlastEmberCore"
			emberGlow.Shape = Enum.PartType.Cylinder
			emberGlow.Size = Vector3.new(0.15, 5.2, 5.2)
			emberGlow.Color = Color3.fromRGB(255, 95, 30)
			emberGlow.Material = Enum.Material.Neon
			emberGlow.Transparency = 0.25
			emberGlow.CFrame = CFrame.new(floorOrigin + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
			emberGlow.Anchored = true
			emberGlow.CanCollide = false
			emberGlow.Parent = npcModel
			TweenService:Create(
				emberGlow,
				TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Transparency = 1, Size = Vector3.new(0.15, 6.4, 6.4) }
			):Play()
			Debris:AddItem(emberGlow, 1.6)

			-- True 2-part Cartoon Mushroom Cloud (rising smoke stem + 5-puff billowing cap)
			local stem = Instance.new("Part")
			stem.Name = "MushroomCloudStem"
			stem.Shape = Enum.PartType.Cylinder
			stem.Size = Vector3.new(2.5, 2.4, 2.4)
			stem.Color = Color3.fromRGB(72, 64, 68)
			stem.Material = Enum.Material.SmoothPlastic
			stem.Transparency = 0.22
			stem.CFrame = CFrame.new(floorOrigin + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, 0, math.rad(90))
			stem.Anchored = true
			stem.CanCollide = false
			stem.Parent = npcModel
			TweenService:Create(
				stem,
				TweenInfo.new(1.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Size = Vector3.new(9.5, 4.2, 4.2),
					CFrame = CFrame.new(floorOrigin + Vector3.new(0, 5.0, 0)) * CFrame.Angles(0, 0, math.rad(90)),
					Transparency = 1,
				}
			):Play()
			Debris:AddItem(stem, 1.35)

			local capPuffs = {
				{ Offset = Vector3.new(0, 2.2, 0), EndOffset = Vector3.new(0, 10.6, 0), EndSize = Vector3.new(10.5, 7.2, 10.5), Color = Color3.fromRGB(76, 68, 72) },
				{ Offset = Vector3.new(1.2, 1.8, 0), EndOffset = Vector3.new(4.2, 9.5, 0), EndSize = Vector3.new(7.5, 5.8, 7.5), Color = Color3.fromRGB(95, 74, 68) },
				{ Offset = Vector3.new(-1.2, 1.8, 0), EndOffset = Vector3.new(-4.2, 9.5, 0), EndSize = Vector3.new(7.5, 5.8, 7.5), Color = Color3.fromRGB(85, 72, 72) },
				{ Offset = Vector3.new(0, 1.8, 1.2), EndOffset = Vector3.new(0, 9.5, 4.2), EndSize = Vector3.new(7.5, 5.8, 7.5), Color = Color3.fromRGB(92, 72, 68) },
				{ Offset = Vector3.new(0, 1.8, -1.2), EndOffset = Vector3.new(0, 9.5, -4.2), EndSize = Vector3.new(7.5, 5.8, 7.5), Color = Color3.fromRGB(82, 70, 74) },
			}
			for idx, puffCfg in ipairs(capPuffs) do
				local puff = Instance.new("Part")
				puff.Name = "MushroomCapPuff_" .. tostring(idx)
				puff.Shape = Enum.PartType.Ball
				puff.Size = Vector3.new(2.8, 2.4, 2.8)
				puff.Color = puffCfg.Color
				puff.Material = Enum.Material.SmoothPlastic
				puff.Transparency = 0.2
				puff.CFrame = CFrame.new(blastOrigin + puffCfg.Offset)
				puff.Anchored = true
				puff.CanCollide = false
				puff.Parent = npcModel
				TweenService:Create(
					puff,
					TweenInfo.new(1.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						Size = puffCfg.EndSize,
						CFrame = CFrame.new(blastOrigin + puffCfg.EndOffset),
						Transparency = 1,
					}
				):Play()
				Debris:AddItem(puff, 1.4)
			end

			-- Heavy holiday confetti + fiery ember particle burst
			local confetti = Instance.new("ParticleEmitter")
			confetti.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 65, 85)),
				ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 205, 55)),
				ColorSequenceKeypoint.new(0.7, Color3.fromRGB(85, 245, 130)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 115, 45)),
			})
			confetti.LightEmission = 0.5
			confetti.Size = NumberSequence.new(1.3, 0)
			confetti.Lifetime = NumberRange.new(1.0, 2.0)
			confetti.Speed = NumberRange.new(30, 58)
			confetti.SpreadAngle = Vector2.new(180, 180)
			confetti.Rate = 0
			confetti.Parent = hrp
			confetti:Emit(160)
			Debris:AddItem(confetti, 2.3)

			-- 16 tumbling candied fruit, frosting & cake shrapnel chunks flying outward with gravity
			local shrapnelColors = {
				Color3.fromRGB(235, 45, 55),
				Color3.fromRGB(55, 215, 95),
				Color3.fromRGB(255, 210, 50),
				Color3.fromRGB(132, 62, 34),
				Color3.fromRGB(252, 245, 238),
			}
			for i = 1, 16 do
				local chunk = Instance.new("Part")
				chunk.Name = "FruitcakeShrapnel_" .. tostring(i)
				chunk.Shape = if i % 3 == 0 then Enum.PartType.Ball else Enum.PartType.Block
				chunk.Size = Vector3.new(0.6, 0.55, 0.6)
				chunk.Color = shrapnelColors[((i - 1) % #shrapnelColors) + 1]
				chunk.Material = Enum.Material.SmoothPlastic
				chunk.CFrame = CFrame.new(blastOrigin + Vector3.new(0, 0.6, 0))
				chunk.Anchored = false
				chunk.CanCollide = false
				chunk.Parent = npcModel
				local angle = (i / 16) * math.pi * 2
				local horizSpeed = 24 + (i % 4) * 7
				chunk.AssemblyLinearVelocity = Vector3.new(math.cos(angle) * horizSpeed, 26 + (i % 4) * 8, math.sin(angle) * horizSpeed)
				chunk.AssemblyAngularVelocity = Vector3.new(18, 24, 20)
				Debris:AddItem(chunk, 1.65)
			end

			-- Non-destructive visual explosion flash
			local explosion = Instance.new("Explosion")
			explosion.BlastRadius = 0
			explosion.BlastPressure = 0
			explosion.DestroyJointRadiusPercent = 0
			explosion.Position = blastOrigin
			explosion.Parent = npcModel

			-- Soot-charred head & limbs + rising cartoon smoke plume + dizzy stars!
			head.Color = Color3.fromRGB(44, 40, 42)
			hrp.Color = Color3.fromRGB(48, 44, 46)
			for _, limbName in ipairs({ "LeftArm", "RightArm" }) do
				local limb = npcModel:FindFirstChild(limbName)
				if limb and limb:IsA("BasePart") then
					limb.Color = Color3.fromRGB(54, 50, 52)
				end
			end

			local headSmoke = Instance.new("ParticleEmitter")
			headSmoke.Name = "CharredHeadSmoke"
			headSmoke.Color = ColorSequence.new(Color3.fromRGB(50, 48, 52), Color3.fromRGB(145, 145, 152))
			headSmoke.Size = NumberSequence.new(0.85, 2.1)
			headSmoke.Transparency = NumberSequence.new(0.2, 1)
			headSmoke.Lifetime = NumberRange.new(0.75, 1.4)
			headSmoke.Speed = NumberRange.new(3, 6.5)
			headSmoke.SpreadAngle = Vector2.new(25, 25)
			headSmoke.Rate = 26
			headSmoke.Parent = head
			Debris:AddItem(headSmoke, 3.8)

			spawnDizzyStars(head, npcModel)

			-- Dramatic high-arc explosive ragdoll flight (smooth client-owned physics)!
			local launchDir = (-hrp.CFrame.LookVector).Unit
			launchNPCIntoFlight(
				npcModel,
				hrp,
				launchDir * 98 + Vector3.new(0, 78, 0),
				Vector3.new(30, 24, 28),
				actorPlayer
			)
		end)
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
	local _levelDef = GameConfig.Levels[config.LevelId] or GameConfig.Levels.SuburbanSnowdrift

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

	if not isPlayerAllowedForNPC(player, record.MatchId) then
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
	record.Model:SetAttribute("StagedCategory", category)
	record.Model:SetAttribute("StagedItemId", itemId)
	local anticipationFace: Types.NPCFaceState = if itemId == "ExplosiveFruitcake"
		then "Shocked"
		elseif category == "Gift" then "Excited"
		elseif record.Data.Reputation == "Bad" then "Nervous"
		else "Shocked"
	record.Model:SetAttribute("FaceState", anticipationFace)
	record.StagedProp = spawnStagedActionProp(record.Model, category, itemId)

	-- Play nervous panic pose when the Explosive Fruitcake is armed right at the NPC's feet!
	if itemId == "ExplosiveFruitcake" then
		local scale = tonumber(record.Model:GetAttribute("RigScale")) or 1
		local leftShoulder = npcRoot:FindFirstChild("LeftShoulderWeld") :: Weld?
		local rightShoulder = npcRoot:FindFirstChild("RightShoulderWeld") :: Weld?
		local neck = npcRoot:FindFirstChild("NeckWeld") :: Weld?
		if leftShoulder and rightShoulder then
			TweenService:Create(
				leftShoulder,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(-1.55 * scale, 0.72 * scale, -0.25 * scale) * CFrame.Angles(math.rad(135), 0, math.rad(-25)) }
			):Play()
			TweenService:Create(
				rightShoulder,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(1.55 * scale, 0.72 * scale, -0.25 * scale) * CFrame.Angles(math.rad(135), 0, math.rad(25)) }
			):Play()
		end
		if neck then
			TweenService:Create(
				neck,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ C0 = CFrame.new(0, 1.88 * scale, 0) * CFrame.Angles(math.rad(-22), 0, 0) }
			):Play()
		end
	end

	local startPayload: Types.ActionStartPayload = {
		MatchId = record.MatchId,
		NPCId = record.Data.ID,
		HouseId = record.Data.HouseId,
		ActorUserId = player.UserId,
		ActorName = player.DisplayName,
		ActionCategory = category,
		ItemId = itemId,
	}
	if record.MatchId == "LOBBY_PRACTICE" then
		Network.FireClients("NPCActionStarted", getLobbyPlayers(), startPayload)
	elseif getMatchPlayersCallback then
		Network.FireClients("NPCActionStarted", getMatchPlayersCallback(record.MatchId), startPayload)
	else
		Network.FireClient("NPCActionStarted", player, startPayload)
	end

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

	if not isPlayerAllowedForNPC(player, record.MatchId) then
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
		executePunishmentPhysics(record.Model, itemId :: Types.PunishmentId, quality, player)
	end

	-- Broadcast comedic reaction strictly to the relevant match squad (or practicing actor)
	local reactionPayload: Types.ReactionPayload = {
		MatchId = record.MatchId,
		NPCId = record.Data.ID,
		HouseId = record.Data.HouseId,
		ActorName = player.DisplayName,
		NPCData = record.Data,
		Evaluation = evaluation,
	}
	if record.MatchId ~= "LOBBY_PRACTICE" and getMatchPlayersCallback then
		Network.FireClients("NPCReaction", getMatchPlayersCallback(record.MatchId), reactionPayload)
	else
		Network.FireClient("NPCReaction", player, reactionPayload)
	end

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

function NPCService:_GetRecordForTests(npcId: string): ActiveNPCRecord?
	return activeNPCs[npcId]
end

function NPCService:_ResetForTests(resetCallbacks: boolean?)
	for _, rec in pairs(activeNPCs) do
		clearStagedState(rec)
		if rec.Model and rec.Model.Parent then
			rec.Model:Destroy()
		end
	end
	table.clear(activeNPCs)
	table.clear(matchNPCIds)
	table.clear(practiceSlotsById)
	if resetCallbacks then
		onResolvedCallback = nil
		getPlayerMatchIdCallback = nil
		getMatchPlayersCallback = nil
	end
end

return NPCService
