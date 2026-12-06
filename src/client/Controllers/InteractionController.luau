--!strict
--[[
	InteractionController.luau
	Handles client-side Line-of-Sight (LOS) NPC discovery inside houses, Reputation inspection,
	and Interactive Locked-Animation Gift & Punishment sequences:
	- Conceals NPCs (LocalTransparencyModifier = 1, hidden BillboardGui & disabled ProximityPrompt)
	  until the player searches the house rooms and establishes direct unobstructed line-of-sight.
	- Hooks ProximityPrompt triggers to open the "Deliver Gift vs. Unleash Punishment" choice modal.
	- Locks player movement, frames the camera, spawns held props (e.g., Detonator Plunger or PS5 Box),
	  and prompts an interactive action (e.g., pressing the red "💥 BOOM!" button or "🎮 HAND OVER PS5!").
	- Plays a locked reaction animation & floating thankful/shock dialogue sequence before unlocking.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local CutsceneController = require(script.Parent:WaitForChild("CutsceneController"))
local SoundController = require(script.Parent:WaitForChild("SoundController"))
local UIController = require(script.Parent:WaitForChild("UIController"))

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))

type TrackedNPC = {
	Model: Model,
	Billboard: BillboardGui,
	ContainerFrame: Frame,
	HeaderLabel: TextLabel,
	IsCurrentlyVisible: boolean,
	HasEverBeenSpotted: boolean,
	LastSeenClock: number,
	SpottedFlashUntil: number,
	HasScheduledResolveHide: boolean,
	BillboardHiddenAfterResolve: boolean,
}

type ActiveInteractiveSession = {
	NPCModel: Model,
	NPCId: string,
	Category: Types.ActionCategory,
	ItemId: Types.ActionItemId,
	ItemDef: Types.ActionItemDefinition,
	PromptType: Types.InteractionPromptType,
	CurrentTaps: number,
	RequiredTaps: number,
	IsExecutingPayoff: boolean,
	SavedWalkSpeed: number,
	SavedJumpPower: number,
	SavedAutoRotate: boolean,
	ClientHeldProp: Instance?,
	-- Minigame runtime state
	StartedAt: number,
	BarValue: number,
	BarDirection: number,
	IsHolding: boolean,
	HoldHasStarted: boolean,
	RhythmNotes: { number },
	RhythmIndex: number,
	RhythmMistakes: number,
	MinigameConn: RBXScriptConnection?,
	PoseConn: RBXScriptConnection?,
	PayoffStartedAt: number,
	NotePulseUntil: number,
	BaseCamCFrame: CFrame?,
}

local DISGUISE_MAX_FLOOR_DELTA_STUDS = 7
local MODAL_MAX_FLOOR_DELTA_STUDS = 8
local TOUCH_SWEETSPOT_MULTIPLIER = 1.15
local HYPER_DASH_COOLDOWN_SECONDS = 6.0

local InteractionController = {}
local trackedNPCs: { [Model]: TrackedNPC } = {}
local selectedNPCModel: Model? = nil
local activeSession: ActiveInteractiveSession? = nil
local isSprintingState = false
local lastHyperDashClock = 0
local modalGui: ScreenGui
local choiceModal: UIComponents.ModalHandle

function InteractionController:SetSprinting(enabled: boolean)
	if isSprintingState == enabled then
		return
	end
	isSprintingState = enabled
	Network.FireServer("SetSprinting", enabled)
end

function InteractionController:IsSprinting(): boolean
	return isSprintingState
end

function InteractionController:TriggerHyperSleighDash(): boolean
	if activeSession ~= nil or (choiceModal and choiceModal:IsOpen()) or CutsceneController:IsPlaying() then
		return false
	end
	local equippedCsv = tostring(LocalPlayer:GetAttribute("EquippedPerks") or "")
	if not string.find(equippedCsv, "HyperSleighDash", 1, true) then
		return false
	end
	local now = os.clock()
	if (now - lastHyperDashClock) < HYPER_DASH_COOLDOWN_SECONDS then
		return false
	end
	lastHyperDashClock = now
	Network.FireServer("TriggerPerkSkill", "HyperSleighDash")
	UIController:ShowToast("⚡ Hyper Sleigh Blink Dash!", Color3.fromRGB(95, 240, 255))
	return true
end

local function setPromptFocusedNPC(npcModel: Model?)
	if selectedNPCModel and selectedNPCModel ~= npcModel and selectedNPCModel.Parent then
		selectedNPCModel:SetAttribute("PromptFocused", nil)
	end
	selectedNPCModel = npcModel
	if npcModel and npcModel.Parent then
		npcModel:SetAttribute("PromptFocused", true)
	end
end

local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.RespectCanCollide = true
lineOfSightParams.IgnoreWater = true

-- Interactive Action Stage Overlay UI
local interactiveFrame: Frame
local interactiveHeaderLabel: TextLabel
local interactiveSubLabel: TextLabel
local interactiveProgressLabel: TextLabel
local interactiveActionTactile: UIComponents.TactileButton
local interactiveActionBtn: TextButton
local interactiveCancelTactile: UIComponents.TactileButton
local interactiveCancelBtn: TextButton

-- Minigame Overlay Widgets
local minigameTrack: Frame
local minigameGreatZone: Frame
local minigamePerfectZone: Frame
local minigameFillBar: Frame
local minigameNeedle: Frame
local rhythmContainer: Frame
local rhythmPads: { TextButton } = {}

local function hasClearLineOfSight(character: Model, playerRoot: BasePart, npcModel: Model, npcRoot: BasePart): boolean
	local playerHeadInst = character:FindFirstChild("Head")
	local npcHeadInst = npcModel:FindFirstChild("Head")
	local origin = if playerHeadInst and playerHeadInst:IsA("BasePart")
		then playerHeadInst.Position
		else playerRoot.Position + Vector3.new(0, 1.5, 0)
	local targetPos = if npcHeadInst and npcHeadInst:IsA("BasePart")
		then npcHeadInst.Position
		else npcRoot.Position + Vector3.new(0, 1.5, 0)

	local direction = targetPos - origin
	if direction.Magnitude < 0.05 then
		return true
	end

	lineOfSightParams.FilterDescendantsInstances = { character, npcModel }
	local result = Workspace:Raycast(origin, direction, lineOfSightParams)
	return result == nil or result.Instance:IsDescendantOf(npcModel)
end

--[[
	Applies local visibility (LocalTransparencyModifier, BillboardGui, and ProximityPrompt)
	so NPCs remain hidden inside house rooms until the player has direct line-of-sight.
]]
local function setNPCLocalVisibility(record: TrackedNPC, visible: boolean)
	local model = record.Model
	if not model.Parent then
		return
	end

	local targetAlpha = if visible then 0 else 1
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.LocalTransparencyModifier = targetAlpha
		elseif desc:IsA("ParticleEmitter") or desc:IsA("SelectionBox") or desc:IsA("SurfaceGui") then
			(desc :: any).Enabled = visible
		end
	end

	local isResolved = model:GetAttribute("IsResolved") == true
	record.Billboard.Enabled = visible and not (isResolved and record.BillboardHiddenAfterResolve)

	local hrp = model.PrimaryPart
	local prompt = if hrp then hrp:FindFirstChild("NPCActionPrompt") :: ProximityPrompt? else nil
	if prompt then
		local inActionBy = model:GetAttribute("InActionBy")
		prompt.Enabled = visible and (not isResolved) and (inActionBy == nil) and (activeSession == nil)
	end
end

--[[
	Checks whether LocalPlayer has direct, unobstructed line-of-sight to an NPC inside a house.
]]
local function checkPlayerLineOfSightToNPC(npcModel: Model): boolean
	local character = LocalPlayer.Character
	if not character then
		return false
	end

	local myRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local myHead = character:FindFirstChild("Head") :: BasePart?
	local npcRootInst = npcModel.PrimaryPart or npcModel:FindFirstChild("HumanoidRootPart")
	local npcRoot = if npcRootInst and npcRootInst:IsA("BasePart") then npcRootInst else nil
	local npcHeadInst = npcModel:FindFirstChild("Head")
	local npcHead = if npcHeadInst and npcHeadInst:IsA("BasePart") then npcHeadInst else nil
	if not myRoot or not npcRoot then
		return false
	end

	local originHead = if myHead then myHead.Position else myRoot.Position + Vector3.new(0, 1.5, 0)
	local targetHeadPos = if npcHead then npcHead.Position else npcRoot.Position + Vector3.new(0, 1.5, 0)

	local dist = (originHead - npcRoot.Position).Magnitude
	if dist > GameConfig.NPCSightRangeStuds then
		return false
	end

	-- Exclude player characters and the target NPC itself, and ignore non-collidable decor/open doors
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList: { Instance } = { npcModel }
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excludeList, plr.Character)
		end
	end
	rayParams.FilterDescendantsInstances = excludeList
	rayParams.RespectCanCollide = true
	rayParams.IgnoreWater = true

	local targetPoints = {
		targetHeadPos,
		npcRoot.Position,
		targetHeadPos + Vector3.new(0, 0.9, 0),
	}

	for _, targetPos in ipairs(targetPoints) do
		if not Workspace:Raycast(originHead, targetPos - originHead, rayParams) then
			return true
		end
	end

	local originTorso = myRoot.Position
	for _, targetPos in ipairs(targetPoints) do
		if not Workspace:Raycast(originTorso, targetPos - originTorso, rayParams) then
			return true
		end
	end

	return false
end

--[[
	Updates an NPC's overhead BillboardGui based on Reputation, Disguise distance/LOS,
	Spotted alert, and Interactive / Resolution status.
]]
local function refreshNPCBillboard(record: TrackedNPC)
	local model = record.Model
	if not model.Parent then
		return
	end

	local reputation = tostring(model:GetAttribute("Reputation") or "Good")
	local isResolved = model:GetAttribute("IsResolved") == true
	local isDisguised = model:GetAttribute("Disguised") == true
	local inActionBy = model:GetAttribute("InActionBy")

	local function hasEquippedPerk(perkId: string): boolean
		local csv = tostring(LocalPlayer:GetAttribute("EquippedPerks") or "")
		for token in string.gmatch(csv, "[^,]+") do
			if token == perkId then
				return true
			end
		end
		return LocalPlayer:GetAttribute("EquippedPerk") == perkId
	end

	-- Check if LocalPlayer is close enough, on the same floor, and has clear line of sight to see through a Disguise
	local revealDisguise = not isDisguised
	if isDisguised and not isResolved and hasEquippedPerk("SantaXRaySpecs") then
		-- Santa's X-Ray Specs (Robux Perk): reveals all disguised NPCs through walls at any distance
		revealDisguise = true
	elseif isDisguised and not isResolved and LocalPlayer.Character then
		local character = LocalPlayer.Character
		local myRootInst = character:FindFirstChild("HumanoidRootPart")
		local npcRoot = model.PrimaryPart
		if myRootInst and myRootInst:IsA("BasePart") and npcRoot then
			local revealDist = GameConfig.DisguiseRevealDistanceStuds
			if hasEquippedPerk("TruthGoggles") then
				local gogglesLv = tonumber(LocalPlayer:GetAttribute("PerkLevel_TruthGoggles")) or 1
				local levelData = ShopConfig.GetPerkLevelData("TruthGoggles", math.max(1, gogglesLv))
				local mult = if levelData and levelData.DisguiseRevealMultiplier
					then levelData.DisguiseRevealMultiplier
					else 1.4
				revealDist *= mult
			end
			local offset = myRootInst.Position - npcRoot.Position
			if
				offset.Magnitude <= revealDist
				and math.abs(offset.Y) <= DISGUISE_MAX_FLOOR_DELTA_STUDS
				and hasClearLineOfSight(character, myRootInst, model, npcRoot)
			then
				revealDisguise = true
			end
		end
	end

	local now = os.clock()
	local spottedPrefix = if now < record.SpottedFlashUntil then "❗ " else ""

	if isResolved then
		local itemUsed = tostring(model:GetAttribute("ResolvedItemId") or "")
		local category = tostring(model:GetAttribute("ResolvedActionCategory") or "Gift")
		local itemDef = ActionConfig.GetItem(category :: Types.ActionCategory, itemUsed :: Types.ActionItemId)
		local displayItem = if itemDef then itemDef.Icon else "✅"

		record.HeaderLabel.Text = string.format("%s DONE", displayItem)
		record.HeaderLabel.BackgroundColor3 = if category == "Gift"
			then UITheme.Colors.HeaderGreen
			else UITheme.Colors.HeaderRed
	elseif inActionBy ~= nil then
		record.HeaderLabel.Text = "🎬 IN ACTION"
		record.HeaderLabel.BackgroundColor3 = UITheme.Colors.GoldDark
	elseif not revealDisguise then
		record.HeaderLabel.Text = string.format("%s🎭 ???", spottedPrefix)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(132, 74, 198)
	elseif reputation == "Good" then
		record.HeaderLabel.Text = string.format("%s😇 GOOD", spottedPrefix)
		record.HeaderLabel.BackgroundColor3 = UITheme.Colors.HeaderGreen
	else
		record.HeaderLabel.Text = string.format("%s😈 BAD", spottedPrefix)
		record.HeaderLabel.BackgroundColor3 = UITheme.Colors.HeaderRed
	end
end

--[[
	Attaches the overhead Good/Bad Reputation BillboardGui to an NPC Model.
	Starts concealed until the player searches the house and gains line-of-sight!
]]
local function attachNPCBillboard(npcModel: Model)
	if trackedNPCs[npcModel] then
		return
	end

	local head = npcModel:WaitForChild("Head", 5) :: BasePart?
	if not head then
		return
	end

	local bGui = Instance.new("BillboardGui")
	bGui.Name = "ReputationBillboard"
	bGui.Adornee = head
	bGui.Size = UDim2.fromOffset(148, 36)
	bGui.StudsOffset = Vector3.new(0, 3.2, 0)
	bGui.MaxDistance = 42
	bGui.AlwaysOnTop = false
	bGui.Enabled = false
	bGui.Parent = npcModel

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = UITheme.Colors.CardCream
	container.Parent = bGui
	UIComponents.ApplyCorner(container, 10)
	UIComponents.ApplyStroke(container, UITheme.Colors.Outline, 2.5)

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.new(1, -6, 1, -6)
	header.Position = UDim2.fromOffset(3, 3)
	header.BackgroundColor3 = UITheme.Colors.HeaderGreen
	header.Font = UITheme.Fonts.Display
	header.TextColor3 = UITheme.Colors.TextLight
	header.TextSize = 16
	header.TextScaled = true
	header.Parent = container
	UIComponents.ApplyCorner(header, 7)
	UIComponents.ApplyStroke(header, UITheme.Colors.Outline, 1.8)
	UIComponents.ApplyTextStroke(header, 1.4, UITheme.Colors.Outline)

	local record: TrackedNPC = {
		Model = npcModel,
		Billboard = bGui,
		ContainerFrame = container,
		HeaderLabel = header,
		IsCurrentlyVisible = false,
		HasEverBeenSpotted = false,
		LastSeenClock = 0,
		SpottedFlashUntil = 0,
		HasScheduledResolveHide = false,
		BillboardHiddenAfterResolve = false,
	}
	trackedNPCs[npcModel] = record

	-- Conceal NPC initially until the player enters the house and sees them
	setNPCLocalVisibility(record, false)
	refreshNPCBillboard(record)

	local appliedLaunchNonce = 0
	local function applyClientOwnedLaunchIfReady()
		local nonce = npcModel:GetAttribute("LaunchNonce")
		if type(nonce) ~= "number" or nonce == appliedLaunchNonce then
			return
		end
		if npcModel:GetAttribute("LaunchOwnerUserId") ~= LocalPlayer.UserId then
			return
		end
		local hrp = npcModel.PrimaryPart
		if not hrp or not hrp:IsA("BasePart") then
			return
		end
		local linVel = npcModel:GetAttribute("LaunchLinearVelocity")
		local angVel = npcModel:GetAttribute("LaunchAngularVelocity")
		if typeof(linVel) ~= "Vector3" or typeof(angVel) ~= "Vector3" then
			return
		end

		local function fireImpulse()
			if not hrp.Parent or hrp.Anchored then
				return
			end
			appliedLaunchNonce = nonce
			local hum = npcModel:FindFirstChildOfClass("Humanoid")
			if hum then
				hum.PlatformStand = true
				pcall(function()
					hum:SetStateEnabled(Enum.HumanoidStateType.GettingUp, false)
					hum:SetStateEnabled(Enum.HumanoidStateType.Running, false)
					hum:SetStateEnabled(Enum.HumanoidStateType.RunningNoPhysics, false)
					hum:ChangeState(Enum.HumanoidStateType.Physics)
				end)
			end
			hrp.AssemblyLinearVelocity = linVel
			hrp.AssemblyAngularVelocity = angVel
		end

		if not hrp.Anchored then
			fireImpulse()
		else
			local conn: RBXScriptConnection? = nil
			conn = hrp:GetPropertyChangedSignal("Anchored"):Connect(function()
				if not hrp.Anchored then
					if conn then
						conn:Disconnect()
						conn = nil
					end
					fireImpulse()
				end
			end)
			task.delay(1.0, function()
				if conn then
					conn:Disconnect()
					conn = nil
				end
			end)
		end
	end

	npcModel.AttributeChanged:Connect(function(attrName: string)
		if attrName == "LaunchNonce" then
			applyClientOwnedLaunchIfReady()
			return
		end
		refreshNPCBillboard(record)
		if npcModel:GetAttribute("IsResolved") == true then
			record.IsCurrentlyVisible = true
			if not record.HasScheduledResolveHide then
				record.HasScheduledResolveHide = true
				-- Hide status badge shortly after resolution
				bGui.AlwaysOnTop = false
				task.delay(1.4, function()
					if record.Model.Parent then
						record.BillboardHiddenAfterResolve = true
						record.Billboard.Enabled = false
					end
				end)
			end
			setNPCLocalVisibility(record, true)
		end
	end)
end

--[[
	Spawns a client-side held prop in front of the player character during the locked interactive state.
]]
local function createClientHeldProp(
	character: Model,
	_category: Types.ActionCategory,
	itemId: Types.ActionItemId,
	accentColor: Color3
): Instance?
	local myRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not myRoot then
		return nil
	end

	local propModel = Instance.new("Model")
	propModel.Name = "ClientHeldActionProp"

	if itemId == "ExplosiveFruitcake" then
		-- Handheld Red Detonator Remote with Plunger + Antenna + Blinking Red LED
		local box = Instance.new("Part")
		box.Name = "HandheldDetonator"
		box.Size = Vector3.new(1.3, 1.5, 0.9)
		box.Color = Color3.fromRGB(215, 35, 45)
		box.Material = Enum.Material.SmoothPlastic
		box.CFrame = myRoot.CFrame * CFrame.new(0, 0.4, -2.1)
		box.Anchored = true
		box.CanCollide = false
		box.Parent = propModel

		local buttonTop = Instance.new("Part")
		buttonTop.Name = "BoomButtonTop"
		buttonTop.Shape = Enum.PartType.Cylinder
		buttonTop.Size = Vector3.new(0.5, 0.9, 0.9)
		buttonTop.Color = Color3.fromRGB(255, 215, 55)
		buttonTop.Material = Enum.Material.Neon
		buttonTop.CFrame = (box.CFrame * CFrame.new(0, 0.95, 0)) * CFrame.Angles(0, 0, math.rad(90))
		buttonTop.Anchored = true
		buttonTop.CanCollide = false
		buttonTop.Parent = propModel

		local antenna = Instance.new("Part")
		antenna.Name = "DetonatorAntenna"
		antenna.Shape = Enum.PartType.Cylinder
		antenna.Size = Vector3.new(1.1, 0.14, 0.14)
		antenna.Color = Color3.fromRGB(190, 196, 208)
		antenna.Material = Enum.Material.Metal
		antenna.CFrame = (box.CFrame * CFrame.new(0.45, 1.25, 0)) * CFrame.Angles(0, 0, math.rad(90))
		antenna.Anchored = true
		antenna.CanCollide = false
		antenna.Parent = propModel

		local led = Instance.new("Part")
		led.Name = "DetonatorLED"
		led.Shape = Enum.PartType.Ball
		led.Size = Vector3.new(0.28, 0.28, 0.28)
		led.Color = Color3.fromRGB(255, 45, 45)
		led.Material = Enum.Material.Neon
		led.CFrame = box.CFrame * CFrame.new(0.45, 1.85, 0)
		led.Anchored = true
		led.CanCollide = false
		led.Parent = propModel
		TweenService:Create(
			led,
			TweenInfo.new(0.25, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.65 }
		):Play()

	elseif itemId == "CakeFaceThrow" then
		-- Towering Frosted Holiday Cake on a Pie Tin held ready to throw!
		local cakeCF = myRoot.CFrame * CFrame.new(0.35, 0.75, -2.1)
		local tin = Instance.new("Part")
		tin.Name = "HeldCakeTin"
		tin.Shape = Enum.PartType.Cylinder
		tin.Size = Vector3.new(0.22, 2.1, 2.1)
		tin.Color = Color3.fromRGB(215, 222, 232)
		tin.Material = Enum.Material.Metal
		tin.CFrame = cakeCF * CFrame.Angles(0, 0, math.rad(90))
		tin.Anchored = true
		tin.CanCollide = false
		tin.Parent = propModel

		local sponge = Instance.new("Part")
		sponge.Name = "HeldCakeSponge"
		sponge.Shape = Enum.PartType.Cylinder
		sponge.Size = Vector3.new(0.75, 1.85, 1.85)
		sponge.Color = Color3.fromRGB(252, 226, 175)
		sponge.Material = Enum.Material.SmoothPlastic
		sponge.CFrame = (cakeCF * CFrame.new(0, 0.45, 0)) * CFrame.Angles(0, 0, math.rad(90))
		sponge.Anchored = true
		sponge.CanCollide = false
		sponge.Parent = propModel

		local frosting = Instance.new("Part")
		frosting.Name = "HeldCakeFrosting"
		frosting.Shape = Enum.PartType.Cylinder
		frosting.Size = Vector3.new(0.42, 2.0, 2.0)
		frosting.Color = Color3.fromRGB(255, 244, 250)
		frosting.Material = Enum.Material.SmoothPlastic
		frosting.CFrame = (cakeCF * CFrame.new(0, 0.92, 0)) * CFrame.Angles(0, 0, math.rad(90))
		frosting.Anchored = true
		frosting.CanCollide = false
		frosting.Parent = propModel

		local cherry = Instance.new("Part")
		cherry.Name = "HeldCakeCherry"
		cherry.Shape = Enum.PartType.Ball
		cherry.Size = Vector3.new(0.4, 0.4, 0.4)
		cherry.Color = Color3.fromRGB(235, 35, 55)
		cherry.Material = Enum.Material.SmoothPlastic
		cherry.CFrame = cakeCF * CFrame.new(0, 1.28, 0)
		cherry.Anchored = true
		cherry.CanCollide = false
		cherry.Parent = propModel

	elseif itemId == "CoalInDisguise" then
		-- Sleek sculpted PS5 Console Box in Player's Hands (dark core + white fins + neon blue light + PS5 label)
		local ps5CF = myRoot.CFrame * CFrame.new(0, 0.7, -2.3)
		local core = Instance.new("Part")
		core.Name = "HeldPS5Core"
		core.Size = Vector3.new(2.1, 2.75, 0.85)
		core.Color = Color3.fromRGB(24, 28, 38)
		core.Material = Enum.Material.SmoothPlastic
		core.CFrame = ps5CF
		core.Anchored = true
		core.CanCollide = false
		core.Parent = propModel

		for idx, dx in ipairs({ -1.08, 1.08 }) do
			local plate = Instance.new("Part")
			plate.Name = "HeldPS5Plate_" .. tostring(idx)
			plate.Size = Vector3.new(0.22, 2.95, 1.05)
			plate.Color = Color3.fromRGB(244, 247, 255)
			plate.Material = Enum.Material.SmoothPlastic
			plate.CFrame = ps5CF * CFrame.new(dx, 0.04, 0)
			plate.Anchored = true
			plate.CanCollide = false
			plate.Parent = propModel
		end

		for idx, dx in ipairs({ -0.92, 0.92 }) do
			local glowStrip = Instance.new("Part")
			glowStrip.Name = "HeldPS5Glow_" .. tostring(idx)
			glowStrip.Size = Vector3.new(0.12, 2.4, 0.94)
			glowStrip.Color = Color3.fromRGB(35, 130, 255)
			glowStrip.Material = Enum.Material.Neon
			glowStrip.CFrame = ps5CF * CFrame.new(dx, 0.05, 0)
			glowStrip.Anchored = true
			glowStrip.CanCollide = false
			glowStrip.Parent = propModel
		end

		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.Parent = core
			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(1, 0.45)
			lbl.Position = UDim2.fromScale(0, 0.28)
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.FredokaOne
			lbl.Text = "🎮 PS5"
			lbl.TextColor3 = Color3.fromRGB(115, 190, 255)
			lbl.TextScaled = true
			lbl.Parent = gui
		end

	elseif itemId == "CoalLauncher" then
		-- Detailed Shoulder-Mounted Coal Cannon (iron barrel + gold muzzle ring + wood stock)
		local barrel = Instance.new("Part")
		barrel.Name = "CoalCannonBarrel"
		barrel.Shape = Enum.PartType.Cylinder
		barrel.Size = Vector3.new(4.4, 1.35, 1.35)
		barrel.Color = Color3.fromRGB(42, 46, 56)
		barrel.Material = Enum.Material.Metal
		barrel.CFrame = (myRoot.CFrame * CFrame.new(1.35, 1.25, -1.6)) * CFrame.Angles(0, math.rad(90), 0)
		barrel.Anchored = true
		barrel.CanCollide = false
		barrel.Parent = propModel

		local muzzleRing = Instance.new("Part")
		muzzleRing.Name = "CoalCannonMuzzle"
		muzzleRing.Shape = Enum.PartType.Cylinder
		muzzleRing.Size = Vector3.new(0.45, 1.55, 1.55)
		muzzleRing.Color = Color3.fromRGB(240, 185, 55)
		muzzleRing.Material = Enum.Material.Metal
		muzzleRing.CFrame = (myRoot.CFrame * CFrame.new(1.35, 1.25, -3.7)) * CFrame.Angles(0, math.rad(90), 0)
		muzzleRing.Anchored = true
		muzzleRing.CanCollide = false
		muzzleRing.Parent = propModel

	elseif itemId == "CandyPunch" then
		-- Giant Peppermint-Striped Boxing Glove pulled back in wind-up stance (all rounded shapes, no square slab!)
		local gloveCF = myRoot.CFrame * CFrame.new(1.5, 0.5, -1.2)
		local fist = Instance.new("Part")
		fist.Name = "HeldCandyFist"
		fist.Shape = Enum.PartType.Ball
		fist.Size = Vector3.new(2.2, 2.2, 2.2)
		fist.Color = Color3.fromRGB(235, 38, 62)
		fist.Material = Enum.Material.SmoothPlastic
		fist.CFrame = gloveCF
		fist.Anchored = true
		fist.CanCollide = false
		fist.Parent = propModel

		local thumb = Instance.new("Part")
		thumb.Name = "HeldCandyThumb"
		thumb.Shape = Enum.PartType.Ball
		thumb.Size = Vector3.new(0.95, 0.95, 0.95)
		thumb.Color = Color3.fromRGB(220, 32, 54)
		thumb.Material = Enum.Material.SmoothPlastic
		thumb.CFrame = gloveCF * CFrame.new(-0.95, 0.25, -0.2)
		thumb.Anchored = true
		thumb.CanCollide = false
		thumb.Parent = propModel

		local stripe = Instance.new("Part")
		stripe.Name = "HeldCandyStripe"
		stripe.Shape = Enum.PartType.Cylinder
		stripe.Size = Vector3.new(0.48, 1.85, 1.85)
		stripe.Color = Color3.fromRGB(252, 252, 255)
		stripe.Material = Enum.Material.SmoothPlastic
		stripe.CFrame = (gloveCF * CFrame.new(0, 0, 0.95)) * CFrame.Angles(0, math.rad(90), 0)
		stripe.Anchored = true
		stripe.CanCollide = false
		stripe.Parent = propModel

		local cuff = Instance.new("Part")
		cuff.Name = "HeldCandyCuff"
		cuff.Shape = Enum.PartType.Cylinder
		cuff.Size = Vector3.new(0.75, 1.55, 1.55)
		cuff.Color = Color3.fromRGB(255, 212, 60)
		cuff.Material = Enum.Material.Metal
		cuff.CFrame = (gloveCF * CFrame.new(0, 0, 1.45)) * CFrame.Angles(0, math.rad(90), 0)
		cuff.Anchored = true
		cuff.CanCollide = false
		cuff.Parent = propModel

	elseif itemId == "GiftMummyWrap" then
		-- Festive Wrapping-Paper Spool held out toward the target
		local spool = Instance.new("Part")
		spool.Name = "WrappingSpool"
		spool.Shape = Enum.PartType.Cylinder
		spool.Size = Vector3.new(2.6, 1.15, 1.15)
		spool.Color = Color3.fromRGB(230, 48, 72)
		spool.Material = Enum.Material.Fabric
		spool.CFrame = myRoot.CFrame * CFrame.new(0, 0.7, -2.2)
		spool.Anchored = true
		spool.CanCollide = false
		spool.Parent = propModel

	elseif itemId == "NoisySaxophone" then
		-- Curved Golden Brass Saxophone built from smooth cylinders & sphere bend (zero blocky cubes)
		local saxCF = myRoot.CFrame * CFrame.new(0.4, 0.7, -2.0)
		local tube = Instance.new("Part")
		tube.Name = "HeldSaxTube"
		tube.Shape = Enum.PartType.Cylinder
		tube.Size = Vector3.new(2.1, 0.42, 0.42)
		tube.Color = Color3.fromRGB(245, 198, 55)
		tube.Material = Enum.Material.Metal
		tube.CFrame = (saxCF * CFrame.Angles(0, 0, math.rad(75)))
		tube.Anchored = true
		tube.CanCollide = false
		tube.Parent = propModel

		local bend = Instance.new("Part")
		bend.Name = "HeldSaxBend"
		bend.Shape = Enum.PartType.Ball
		bend.Size = Vector3.new(0.65, 0.65, 0.65)
		bend.Color = Color3.fromRGB(245, 198, 55)
		bend.Material = Enum.Material.Metal
		bend.CFrame = saxCF * CFrame.new(0.32, -0.95, 0)
		bend.Anchored = true
		bend.CanCollide = false
		bend.Parent = propModel

		local bell = Instance.new("Part")
		bell.Name = "HeldSaxBell"
		bell.Shape = Enum.PartType.Cylinder
		bell.Size = Vector3.new(0.95, 1.15, 1.15)
		bell.Color = Color3.fromRGB(255, 215, 75)
		bell.Material = Enum.Material.Metal
		bell.CFrame = (saxCF * CFrame.new(0.75, -0.5, 0)) * CFrame.Angles(0, 0, math.rad(70))
		bell.Anchored = true
		bell.CanCollide = false
		bell.Parent = propModel

	elseif itemId == "ClassicToyBox" then
		-- Festive ribbon-wrapped gift box held in player's hands
		local boxCF = myRoot.CFrame * CFrame.new(0, 0.55, -2.2)
		local box = Instance.new("Part")
		box.Name = "HeldToyBox"
		box.Size = Vector3.new(1.9, 1.65, 1.9)
		box.Color = Color3.fromRGB(48, 185, 88)
		box.Material = Enum.Material.SmoothPlastic
		box.CFrame = boxCF
		box.Anchored = true
		box.CanCollide = false
		box.Parent = propModel

		for _, rotY in ipairs({ 0, 90 }) do
			local ribbon = Instance.new("Part")
			ribbon.Name = "HeldToyRibbon"
			ribbon.Size = Vector3.new(1.96, 1.72, 0.34)
			ribbon.Color = Color3.fromRGB(255, 215, 60)
			ribbon.Material = Enum.Material.SmoothPlastic
			ribbon.CFrame = boxCF * CFrame.Angles(0, math.rad(rotY), 0)
			ribbon.Anchored = true
			ribbon.CanCollide = false
			ribbon.Parent = propModel
		end

	elseif itemId == "OversizedTeddy" then
		-- Compact Teddy Plushie that scales up live during HoldCharge!
		local bear = Instance.new("Part")
		bear.Name = "HeldInflatingTeddy"
		bear.Shape = Enum.PartType.Ball
		bear.Size = Vector3.new(1.5, 1.7, 1.4)
		bear.Color = Color3.fromRGB(185, 115, 62)
		bear.Material = Enum.Material.Fabric
		bear.CFrame = myRoot.CFrame * CFrame.new(0, 0.6, -2.3)
		bear.Anchored = true
		bear.CanCollide = false
		bear.Parent = propModel

	else
		local heldPart = Instance.new("Part")
		heldPart.Name = "HeldItemPart"
		heldPart.Size = Vector3.new(1.8, 1.8, 1.8)
		heldPart.Color = accentColor
		heldPart.Material = Enum.Material.SmoothPlastic
		heldPart.CFrame = myRoot.CFrame * CFrame.new(0, 0.6, -2.2)
		heldPart.Anchored = true
		heldPart.CanCollide = false
		heldPart.Parent = propModel
	end

	propModel.Parent = Workspace
	return propModel
end

--[[
	Frames the player's camera onto the interaction stage between the player and NPC,
	using custom action angles where needed (e.g., over-the-left-shoulder for CoalLauncher)
	and ensuring no interior house walls block the camera view.
]]
local function focusCameraOnInteraction(playerRoot: BasePart, npcRoot: BasePart, itemId: Types.ActionItemId): CFrame?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end

	local pPos = playerRoot.Position
	local nPos = npcRoot.Position
	local midPoint = (pPos + nPos) * 0.5 + Vector3.new(0, 1.1, 0)
	local forward = (nPos - pPos)
	local flatForward = Vector3.new(forward.X, 0, forward.Z)
	if flatForward.Magnitude < 0.1 then
		flatForward = Vector3.new(0, 0, -1)
	else
		flatForward = flatForward.Unit
	end
	local rightVec = flatForward:Cross(Vector3.new(0, 1, 0)).Unit

	local lookTarget = midPoint
	local desiredCamPos = midPoint + (rightVec * 7.5) - (flatForward * 2.5) + Vector3.new(0, 3.8, 0)

	if itemId == "CoalLauncher" then
		-- Over-the-left-shoulder wide 3/4 view so the right-shoulder cannon never blocks the shot
		-- and the NPC launch trajectory is clearly visible!
		lookTarget = nPos + (flatForward * 2.2) + Vector3.new(0, 1.5, 0)
		desiredCamPos = pPos - (rightVec * 4.8) - (flatForward * 6.0) + Vector3.new(0, 3.4, 0)
	elseif itemId == "CandyPunch" then
		-- Dynamic 3/4 angle showcasing the right-hand peppermint glove wind-up and uppercut KO
		lookTarget = midPoint + Vector3.new(0, 0.3, 0)
		desiredCamPos = midPoint + (rightVec * 6.2) - (flatForward * 4.2) + Vector3.new(0, 2.6, 0)
	elseif itemId == "ExplosiveFruitcake" then
		-- Wide cinematic 3/4 angle showcasing the detonator, fuse cord, armed fruitcake, mushroom cloud & ragdoll flight!
		lookTarget = midPoint + Vector3.new(0, 1.4, 0)
		desiredCamPos = midPoint + (rightVec * 9.2) - (flatForward * 4.8) + Vector3.new(0, 4.4, 0)
	end

	-- Raycast from lookTarget to desiredCamPos so interior room dividers never block the locked camera
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { npcRoot.Parent :: Instance }
	if LocalPlayer.Character then
		table.insert(exclude, LocalPlayer.Character)
	end
	rayParams.FilterDescendantsInstances = exclude

	local dir = desiredCamPos - lookTarget
	local hit = Workspace:Raycast(lookTarget, dir, rayParams)
	if hit then
		desiredCamPos = lookTarget + dir.Unit * math.max(3.8, hit.Distance - 1.0)
	end

	local targetCF = CFrame.lookAt(desiredCamPos, lookTarget)
	camera.CameraType = Enum.CameraType.Scriptable
	TweenService:Create(
		camera,
		TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ CFrame = targetCF }
	):Play()
	return targetCF
end

--[[
	Triggers a brief procedural camera impact shake for heavy punishments (CoalLauncher, CandyPunch).
]]
local function playCameraImpactShake(baseCF: CFrame?, intensity: number)
	local camera = Workspace.CurrentCamera
	if not camera or not baseCF then
		return
	end
	task.spawn(function()
		for i = 1, 6 do
			if not activeSession or camera.CameraType ~= Enum.CameraType.Scriptable then
				break
			end
			local decay = (7 - i) / 6
			local rx = (math.random() - 0.5) * intensity * decay
			local ry = (math.random() - 0.5) * intensity * decay
			camera.CFrame = baseCF * CFrame.new(rx, ry, 0)
			task.wait(0.03)
		end
		if activeSession and camera.CameraType == Enum.CameraType.Scriptable then
			camera.CFrame = baseCF
		end
	end)
end

local function findCharMotor(character: Model, partName: string, motorName: string): Motor6D?
	local part = character:FindFirstChild(partName)
	if not part then
		return nil
	end
	local motor = part:FindFirstChild(motorName)
	return if motor and motor:IsA("Motor6D") then motor else nil
end

local function resetPlayerActionPose(character: Model?)
	if not character then
		return
	end
	local r15Motors = {
		findCharMotor(character, "UpperTorso", "Waist"),
		findCharMotor(character, "RightUpperArm", "RightShoulder"),
		findCharMotor(character, "LeftUpperArm", "LeftShoulder"),
		findCharMotor(character, "RightLowerArm", "RightElbow"),
		findCharMotor(character, "LeftLowerArm", "LeftElbow"),
	}
	for _, m in ipairs(r15Motors) do
		if m then
			m.Transform = CFrame.identity
		end
	end
	local r6Motors = {
		findCharMotor(character, "Torso", "Right Shoulder"),
		findCharMotor(character, "Torso", "Left Shoulder"),
	}
	for _, m in ipairs(r6Motors) do
		if m then
			m.Transform = CFrame.identity
		end
	end
end

local function stepPlayerActionPose(session: ActiveInteractiveSession, character: Model, humanoid: Humanoid)
	local r = math.rad
	local now = os.clock()
	local elapsed = now - session.StartedAt
	local lift = math.clamp(elapsed / 0.2, 0, 1)
	local idleBob = math.sin(elapsed * 4.5) * r(3)
	local isR15 = (humanoid.RigType == Enum.HumanoidRigType.R15)
	local itemId = session.ItemId
	local payoffT = if session.IsExecutingPayoff then math.max(0, now - session.PayoffStartedAt) else 0

	local waistCF = CFrame.identity
	local rShoulderCF = CFrame.identity
	local lShoulderCF = CFrame.identity
	local rElbowCF = CFrame.identity
	local lElbowCF = CFrame.identity

	if isR15 then
		if itemId == "CandyPunch" then
			if session.IsExecutingPayoff then
				local punch = math.clamp(payoffT / 0.14, 0, 1)
				waistCF = CFrame.Angles(r(8) * punch, r(32) * punch, 0)
				rShoulderCF = CFrame.Angles(r(98) * punch + r(-35) * (1 - punch), 0, r(8))
				rElbowCF = CFrame.Angles(r(12) * (1 - punch), 0, 0)
				lShoulderCF = CFrame.Angles(r(35), 0, r(-18))
				lElbowCF = CFrame.Angles(r(65), 0, 0)
			else
				local charge = session.BarValue
				waistCF = CFrame.Angles(r(-4), r(-28 - charge * 18) * lift, 0)
				rShoulderCF = CFrame.Angles(r(32 - charge * 55) * lift, 0, r(22) * lift)
				rElbowCF = CFrame.Angles(r(75 + charge * 25) * lift, 0, 0)
				lShoulderCF = CFrame.Angles(r(68) * lift, 0, r(-12) * lift)
				lElbowCF = CFrame.Angles(r(58) * lift, 0, 0)
			end
		elseif itemId == "CoalLauncher" then
			local kick = if session.IsExecutingPayoff then math.sin(math.clamp(payoffT / 0.22, 0, 1) * math.pi) else 0
			waistCF = CFrame.Angles(r(-8 * kick), r(-10) * lift, 0)
			rShoulderCF = CFrame.Angles((r(96) + r(22) * kick) * lift, r(-10) * lift, r(12) * lift)
			rElbowCF = CFrame.Angles(r(48) * lift, 0, 0)
			lShoulderCF = CFrame.Angles((r(82) + r(14) * kick) * lift, r(26) * lift, r(18) * lift)
			lElbowCF = CFrame.Angles(r(42) * lift, 0, 0)
		elseif itemId == "CakeFaceThrow" then
			if session.IsExecutingPayoff then
				local toss = math.clamp(payoffT / 0.18, 0, 1)
				waistCF = CFrame.Angles(r(10) * toss, r(24) * toss, 0)
				rShoulderCF = CFrame.Angles(r(105) * toss + r(55) * (1 - toss), 0, 0)
				rElbowCF = CFrame.Angles(r(18) * (1 - toss), 0, 0)
				lShoulderCF = CFrame.Angles(r(40), 0, r(-15))
			else
				waistCF = CFrame.Angles(0, r(-18) * lift, 0)
				rShoulderCF = CFrame.Angles(r(78) * lift + idleBob, r(-12) * lift, r(16) * lift)
				rElbowCF = CFrame.Angles(r(62) * lift, 0, 0)
				lShoulderCF = CFrame.Angles(r(58) * lift, r(12) * lift, r(-10) * lift)
				lElbowCF = CFrame.Angles(r(44) * lift, 0, 0)
			end
		elseif itemId == "ExplosiveFruitcake" then
			if session.IsExecutingPayoff then
				local slam = math.clamp(payoffT / 0.14, 0, 1)
				waistCF = CFrame.Angles(r(16) * slam, 0, 0)
				rShoulderCF = CFrame.Angles((r(115) - r(52) * slam), r(-12), r(-14))
				lShoulderCF = CFrame.Angles((r(115) - r(52) * slam), r(12), r(14))
				rElbowCF = CFrame.Angles(r(35 + 25 * slam), 0, 0)
				lElbowCF = CFrame.Angles(r(35 + 25 * slam), 0, 0)
			else
				rShoulderCF = CFrame.Angles(r(108) * lift + idleBob, r(-14) * lift, r(-12) * lift)
				lShoulderCF = CFrame.Angles(r(108) * lift + idleBob, r(14) * lift, r(12) * lift)
				rElbowCF = CFrame.Angles(r(38) * lift, 0, 0)
				lElbowCF = CFrame.Angles(r(38) * lift, 0, 0)
			end
		elseif itemId == "NoisySaxophone" then
			local noteKick = if now < session.NotePulseUntil then math.sin((session.NotePulseUntil - now) * 22) * r(14) else 0
			waistCF = CFrame.Angles(r(-6) * lift - noteKick * 0.5, math.sin(elapsed * 5) * r(6), 0)
			rShoulderCF = CFrame.Angles(r(76) * lift + noteKick, r(-18) * lift, r(-16) * lift)
			lShoulderCF = CFrame.Angles(r(82) * lift + noteKick, r(18) * lift, r(16) * lift)
			rElbowCF = CFrame.Angles(r(68) * lift, 0, 0)
			lElbowCF = CFrame.Angles(r(64) * lift, 0, 0)
		else
			-- Cradling Gift Box / PS5 / Teddy / Wrapping Spool & extending forward on payoff
			local extend = if session.IsExecutingPayoff then math.clamp(payoffT / 0.2, 0, 1) else 0
			waistCF = CFrame.Angles(r(6 * extend), 0, 0)
			rShoulderCF = CFrame.Angles((r(68 + 24 * extend)) * lift + idleBob, r(-14) * lift, r(-14) * lift)
			lShoulderCF = CFrame.Angles((r(68 + 24 * extend)) * lift + idleBob, r(14) * lift, r(14) * lift)
			rElbowCF = CFrame.Angles(r(58 - 32 * extend) * lift, 0, 0)
			lElbowCF = CFrame.Angles(r(58 - 32 * extend) * lift, 0, 0)
		end

		local waist = findCharMotor(character, "UpperTorso", "Waist")
		local rs = findCharMotor(character, "RightUpperArm", "RightShoulder")
		local ls = findCharMotor(character, "LeftUpperArm", "LeftShoulder")
		local re = findCharMotor(character, "RightLowerArm", "RightElbow")
		local le = findCharMotor(character, "LeftLowerArm", "LeftElbow")
		if waist then
			waist.Transform = waistCF
		end
		if rs then
			rs.Transform = rShoulderCF
		end
		if ls then
			ls.Transform = lShoulderCF
		end
		if re then
			re.Transform = rElbowCF
		end
		if le then
			le.Transform = lElbowCF
		end
	else
		-- R6 Upper-Body Action Poses
		local rs = findCharMotor(character, "Torso", "Right Shoulder")
		local ls = findCharMotor(character, "Torso", "Left Shoulder")
		local extend = if session.IsExecutingPayoff then math.clamp(payoffT / 0.18, 0, 1) else 0
		if itemId == "CandyPunch" then
			local armZ = if session.IsExecutingPayoff then r(98) else r(35 - session.BarValue * 55)
			if rs then
				rs.Transform = CFrame.Angles(0, 0, armZ * lift)
			end
			if ls then
				ls.Transform = CFrame.Angles(0, 0, r(-65) * lift)
			end
		else
			if rs then
				rs.Transform = CFrame.Angles(0, 0, r(78 + 20 * extend) * lift + idleBob)
			end
			if ls then
				ls.Transform = CFrame.Angles(0, 0, r(-(78 + 20 * extend)) * lift - idleBob)
			end
		end
	end
end

--[[
	Restores player movement and camera after an interactive action completes or is canceled.
]]
local function endInteractiveSession(sendCancelToServer: boolean)
	local session = activeSession
	if not session then
		return
	end
	activeSession = nil
	interactiveFrame.Visible = false
	minigameTrack.Visible = false
	rhythmContainer.Visible = false

	if session.MinigameConn then
		session.MinigameConn:Disconnect()
		session.MinigameConn = nil
	end
	if session.PoseConn then
		session.PoseConn:Disconnect()
		session.PoseConn = nil
	end
	resetPlayerActionPose(LocalPlayer.Character)

	if session.IsExecutingPayoff then
		local tracked = trackedNPCs[session.NPCModel]
		if tracked then
			tracked.BillboardHiddenAfterResolve = true
			tracked.Billboard.Enabled = false
		end
	end

	if session.ClientHeldProp and session.ClientHeldProp.Parent then
		session.ClientHeldProp:Destroy()
	end

	if sendCancelToServer and not session.IsExecutingPayoff then
		Network.FireServer("CancelNPCAction", session.NPCId)
	end

	if not CutsceneController:IsPlaying() then
		local character = LocalPlayer.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			humanoid.WalkSpeed = session.SavedWalkSpeed
			humanoid.JumpPower = session.SavedJumpPower
			humanoid.AutoRotate = session.SavedAutoRotate
		end

		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
		end
	end
end

local RHYTHM_PAD_LABELS = { "[A] 🎵 DO", "[S] 🎶 RE", "[D] 🎷 MI" }
local RHYTHM_PAD_TOUCH_LABELS = { "🎵 DO", "🎶 RE", "🎷 MI" }
local RHYTHM_PAD_COLORS = {
	Color3.fromRGB(65, 165, 255),
	Color3.fromRGB(245, 185, 45),
	Color3.fromRGB(235, 75, 115),
}

local function updateRhythmPadVisuals(session: ActiveInteractiveSession)
	local targetPad = session.RhythmNotes[session.RhythmIndex]
	for idx, pad in ipairs(rhythmPads) do
		local isTarget = (idx == targetPad)
		pad.BackgroundColor3 = if isTarget then RHYTHM_PAD_COLORS[idx] else Color3.fromRGB(40, 48, 68)
		pad.TextColor3 = if isTarget then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(165, 175, 195)
		local stroke = pad:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Thickness = if isTarget then 3.5 else 1.5
			stroke.Color = if isTarget then Color3.fromRGB(255, 240, 120) else Color3.fromRGB(95, 105, 130)
		end
	end
end

--[[
	Completes Stage 2 of the interactive sequence after a button press or minigame finishes,
	playing held-prop payoff animations, camera shake, and firing ExecuteNPCAction with quality.
]]
function InteractionController:CompleteInteractivePayoff(quality: Types.MinigameQuality)
	local session = activeSession
	if not session or session.IsExecutingPayoff then
		return
	end

	session.IsExecutingPayoff = true
	session.PayoffStartedAt = os.clock()
	SoundController:PlayActionPayoff(session.ItemId, quality)
	if session.MinigameConn then
		session.MinigameConn:Disconnect()
		session.MinigameConn = nil
	end

	interactiveActionTactile.Container.Visible = false
	interactiveCancelTactile.Container.Visible = false
	minigameTrack.Visible = false
	rhythmContainer.Visible = false

	-- Animate the player's held prop before server payoff
	if session.ClientHeldProp then
		local heldProp = session.ClientHeldProp
		local npcRoot = session.NPCModel.PrimaryPart
		local giftMoveDelta: Vector3? = nil
		if session.Category == "Gift" and npcRoot and heldProp:IsA("Model") then
			local targetPos = (npcRoot.CFrame * CFrame.new(0, 0.8, -2.2)).Position
			local currentPivot = heldProp:GetBoundingBox()
			giftMoveDelta = targetPos - currentPivot.Position
		end
		for _, part in ipairs(heldProp:GetDescendants()) do
			if part:IsA("BasePart") then
				if session.ItemId == "ExplosiveFruitcake" and part.Name == "BoomButtonTop" then
					-- Untouched: Slam the yellow BOOM plunger down!
					TweenService:Create(
						part,
						TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.In),
						{ CFrame = part.CFrame * CFrame.new(-0.45, 0, 0) }
					):Play()
				elseif session.ItemId == "CoalLauncher" then
					-- Recoil kickback on shoulder cannon barrel & muzzle ring
					TweenService:Create(
						part,
						TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true),
						{ CFrame = part.CFrame * CFrame.new(-1.1, 0.25, 0) }
					):Play()
				elseif session.ItemId == "CandyPunch" and npcRoot then
					-- Rocket the held peppermint glove forward toward the NPC!
					TweenService:Create(
						part,
						TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.In),
						{ CFrame = npcRoot.CFrame * CFrame.new(0, 0.8, -1.2) }
					):Play()
				elseif session.ItemId == "CakeFaceThrow" and npcRoot then
					-- Hurl the frosted cake straight toward the NPC's face!
					local npcHead = session.NPCModel:FindFirstChild("Head") :: BasePart?
					local targetCF = if npcHead then npcHead.CFrame * CFrame.new(0, 0, -0.7) else npcRoot.CFrame * CFrame.new(0, 1.6, -0.8)
					TweenService:Create(
						part,
						TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{ CFrame = targetCF, Transparency = 1 }
					):Play()
				elseif session.Category == "Gift" and npcRoot then
					-- Smoothly hand the held Gift forward toward the NPC and fade it out as the server payoff prop appears
					local targetCF = if giftMoveDelta
						then CFrame.new(giftMoveDelta) * part.CFrame
						else npcRoot.CFrame * CFrame.new(0, 0.8, -2.2)
					TweenService:Create(
						part,
						TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ CFrame = targetCF, Transparency = 1 }
					):Play()
				end
			end
		end
		if session.Category == "Gift" then
			task.delay(0.22, function()
				if heldProp.Parent then
					heldProp:Destroy()
				end
			end)
		end
	end

	-- Camera impact shake & blast flash on heavy punishments
	if session.ItemId == "ExplosiveFruitcake" then
		task.delay(0.26, function()
			if activeSession == session then
				playCameraImpactShake(session.BaseCamCFrame, 1.65)
				local flash = modalGui:FindFirstChild("BlastFlashOverlay") :: Frame?
				if flash then
					flash.Visible = true
					flash.BackgroundTransparency = 0.12
					local flashTween = TweenService:Create(
						flash,
						TweenInfo.new(0.42, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ BackgroundTransparency = 1 }
					)
					flashTween:Play()
					flashTween.Completed:Connect(function()
						if flash.Parent and flash.BackgroundTransparency >= 0.99 then
							flash.Visible = false
						end
					end)
				end
			end
		end)
	elseif session.ItemId == "CakeFaceThrow" then
		task.delay(0.18, function()
			if activeSession == session then
				playCameraImpactShake(session.BaseCamCFrame, if quality == "Perfect" then 0.65 else 0.42)
			end
		end)
	elseif session.ItemId == "CoalLauncher" then
		-- Spawn instant local muzzle flash so cannon feedback has zero latency
		if session.ClientHeldProp then
			local muzzle = session.ClientHeldProp:FindFirstChild("CoalCannonMuzzle")
			if muzzle and muzzle:IsA("BasePart") then
				local flash = Instance.new("Part")
				flash.Name = "LocalMuzzleFlash"
				flash.Shape = Enum.PartType.Ball
				flash.Size = Vector3.new(1.4, 1.4, 1.4)
				flash.Color = Color3.fromRGB(255, 195, 75)
				flash.Material = Enum.Material.Neon
				flash.Transparency = 0.1
				flash.CFrame = muzzle.CFrame
				flash.Anchored = true
				flash.CanCollide = false
				flash.Parent = Workspace
				TweenService:Create(
					flash,
					TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ Size = Vector3.new(3.6, 3.6, 3.6), Transparency = 1 }
				):Play()
				task.delay(0.16, function()
					if flash.Parent then
						flash:Destroy()
					end
				end)
			end
		end
		task.delay(0.06, function()
			if activeSession == session then
				playCameraImpactShake(session.BaseCamCFrame, if quality == "Perfect" then 0.85 else 0.55)
			end
		end)
	elseif session.ItemId == "CandyPunch" then
		task.delay(0.12, function()
			if activeSession == session then
				playCameraImpactShake(session.BaseCamCFrame, if quality == "Perfect" then 0.95 else 0.6)
			end
		end)
	end

	local qualityBadge = ""
	if session.PromptType ~= "PressButton" then
		if quality == "Perfect" then
			qualityBadge = "  🌟 PERFECT! (+30%)"
		elseif quality == "Great" then
			qualityBadge = "  ✨ GREAT! (+15%)"
		end
	end

	if session.ItemId == "ExplosiveFruitcake" then
		interactiveHeaderLabel.Text = "💥 KA-BOOM!! FRUITCAKE DETONATED!"
		interactiveSubLabel.Text = "MEGA BLAST! Watch them fly!"
	elseif session.ItemId == "CakeFaceThrow" then
		interactiveHeaderLabel.Text = "🎂 SPLAT!! CAKE IN THE FACE!" .. qualityBadge
		interactiveSubLabel.Text = "Direct frosting bullseye! Delicious justice!"
	elseif session.ItemId == "CandyPunch" then
		interactiveHeaderLabel.Text = "🥊 CANDY CANE KO!!" .. qualityBadge
		interactiveSubLabel.Text = "Peppermint haymaker connected! Watch them fly!"
	elseif session.ItemId == "CoalLauncher" then
		interactiveHeaderLabel.Text = "☄️ COAL CANNON BLAST!!" .. qualityBadge
		interactiveSubLabel.Text = "Direct hit! Launched across the room!"
	elseif session.ItemId == "CoalInDisguise" then
		interactiveHeaderLabel.Text = "🎮 PS5 DELIVERED! CHRISTMAS SAVED!" .. qualityBadge
		interactiveSubLabel.Text = '💬 "' .. tostring(session.ItemDef.CustomThankfulDialogue or "THANK YOU SANTA!!") .. '"'
	elseif session.Category == "Gift" then
		interactiveHeaderLabel.Text = string.format("%s %s DELIVERED!%s", session.ItemDef.Icon, session.ItemDef.DisplayName, qualityBadge)
		interactiveSubLabel.Text = '💬 "' .. tostring(session.ItemDef.CustomThankfulDialogue or "HOORAY! Thank you Santa!") .. '"'
	else
		interactiveHeaderLabel.Text = string.format("%s %s UNLEASHED!%s", session.ItemDef.Icon, session.ItemDef.DisplayName, qualityBadge)
		interactiveSubLabel.Text = "Naughty justice served!"
	end
	interactiveProgressLabel.Text = "🎬 Playing locked reaction animation..."

	-- Fire authoritative execution to NPCService
	Network.FireServer("ExecuteNPCAction", session.NPCId, session.Category, session.ItemId, quality)

	-- Keep player and camera locked for the payoff animation duration, then unlock
	local duration = session.ItemDef.AnimationDuration or 1.5
	task.delay(duration, function()
		if activeSession == session then
			endInteractiveSession(false)
		end
	end)
end

--[[
	Handles press/tap inputs during Stage 1 (PressButton, TimingBar, MashFill, or HoldCharge start).
]]
function InteractionController:OnInteractivePromptActivated()
	local session = activeSession
	if not session or session.IsExecutingPayoff then
		return
	end

	-- Pulse button animation on press
	interactiveActionTactile.Container.Size = UDim2.fromOffset(374, 54)
	TweenService:Create(
		interactiveActionTactile.Container,
		TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(360, 50) }
	):Play()

	if session.PromptType == "PressButton" then
		-- Untouched flow for ExplosiveFruitcake
		self:CompleteInteractivePayoff("Normal")
		return
	end

	if session.PromptType == "TimingBar" then
		local distFromCenter = math.abs(session.BarValue - 0.5)
		local baseSweetW = session.ItemDef.SweetSpotWidth or 0.26
		local equippedCsv = tostring(LocalPlayer:GetAttribute("EquippedPerks") or "")
		if string.find(equippedCsv, "SantaXRaySpecs", 1, true) then
			baseSweetW = math.min(0.65, baseSweetW * 1.35)
		end
		if ResponsiveUI.IsTouchMode() then
			baseSweetW = math.min(0.72, baseSweetW * TOUCH_SWEETSPOT_MULTIPLIER)
		end
		local sweetHalf = baseSweetW * 0.5
		local quality: Types.MinigameQuality = if distFromCenter <= (sweetHalf * 0.42)
			then "Perfect"
			elseif distFromCenter <= sweetHalf then "Great"
			else "Normal"
		self:CompleteInteractivePayoff(quality)
		return
	end

	if session.PromptType == "HoldCharge" then
		session.IsHolding = true
		session.HoldHasStarted = true
		interactiveProgressLabel.Text = "🔥 CHARGING... RELEASE IN THE HIGHLIGHTED ZONE!"
		return
	end

	if session.PromptType == "MashFill" then
		SoundController:Play2D("MummySpin", 0.95 + session.BarValue * 0.45, 0.55)
		session.CurrentTaps += 1
		local stepGain = 1 / math.max(4, session.RequiredTaps)
		session.BarValue = math.clamp(session.BarValue + stepGain, 0, 1)

		-- Spin held wrapping spool faster on each mash tap!
		if session.ClientHeldProp then
			for _, part in ipairs(session.ClientHeldProp:GetDescendants()) do
				if part:IsA("BasePart") then
					TweenService:Create(
						part,
						TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ CFrame = part.CFrame * CFrame.Angles(0, math.rad(75), 0) }
					):Play()
				end
			end
		end

		if session.BarValue >= 0.99 then
			local elapsed = os.clock() - session.StartedAt
			local quality: Types.MinigameQuality = if elapsed <= 1.85
				then "Perfect"
				elseif elapsed <= 3.0 then "Great"
				else "Normal"
			self:CompleteInteractivePayoff(quality)
		else
			interactiveProgressLabel.Text = if ResponsiveUI.HideKeyHints()
				then string.format("🎀 KEEP TAPPING! %d%%", math.floor(session.BarValue * 100))
				else string.format(
					"🎀 KEEP MASHING! %d%% — Tap [SPACE] or Click!",
					math.floor(session.BarValue * 100)
				)
		end
	end
end

--[[
	Handles key/button release for HoldCharge minigames (OversizedTeddy & CandyPunch).
]]
function InteractionController:OnHoldReleased()
	local session = activeSession
	if not session or session.IsExecutingPayoff or session.PromptType ~= "HoldCharge" then
		return
	end
	if not session.HoldHasStarted or not session.IsHolding then
		return
	end
	session.IsHolding = false

	local targetMin = session.ItemDef.HoldTargetMin or 0.66
	local targetMax = session.ItemDef.HoldTargetMax or 0.90
	local targetCenter = (targetMin + targetMax) * 0.5
	local halfBand = (targetMax - targetMin) * 0.5
	local equippedCsv = tostring(LocalPlayer:GetAttribute("EquippedPerks") or "")
	if string.find(equippedCsv, "SantaXRaySpecs", 1, true) then
		halfBand = math.min(0.32, halfBand * 1.35)
	end
	if ResponsiveUI.IsTouchMode() then
		halfBand = math.min(0.36, halfBand * TOUCH_SWEETSPOT_MULTIPLIER)
	end
	targetMin = math.max(0.05, targetCenter - halfBand)
	targetMax = math.min(0.98, targetCenter + halfBand)

	local quality: Types.MinigameQuality = if math.abs(session.BarValue - targetCenter) <= (halfBand * 0.45)
		then "Perfect"
		elseif session.BarValue >= targetMin and session.BarValue <= targetMax then "Great"
		else "Normal"

	self:CompleteInteractivePayoff(quality)
end

--[[
	Handles hitting one of the 3 jazz note pads (1=A, 2=S, 3=D) in RhythmSequence.
]]
function InteractionController:OnRhythmPadHit(padIndex: number)
	local session = activeSession
	if not session or session.IsExecutingPayoff or session.PromptType ~= "RhythmSequence" then
		return
	end

	local expected = session.RhythmNotes[session.RhythmIndex]
	if padIndex == expected then
		SoundController:Play2D("JazzNote", 0.95 + padIndex * 0.18)
		session.NotePulseUntil = os.clock() + 0.22
		session.RhythmIndex += 1
		-- Jiggle held saxophone on each note hit!
		if session.ClientHeldProp then
			for _, part in ipairs(session.ClientHeldProp:GetDescendants()) do
				if part:IsA("BasePart") then
					TweenService:Create(
						part,
						TweenInfo.new(0.1, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, true),
						{ CFrame = part.CFrame * CFrame.new(0, 0.35, -0.25) * CFrame.Angles(0, 0, math.rad(10)) }
					):Play()
				end
			end
		end

		if session.RhythmIndex > #session.RhythmNotes then
			local elapsed = os.clock() - session.StartedAt
			local quality: Types.MinigameQuality = if session.RhythmMistakes == 0 and elapsed <= 2.4
				then "Perfect"
				elseif session.RhythmMistakes <= 1 then "Great"
				else "Normal"
			self:CompleteInteractivePayoff(quality)
		else
			updateRhythmPadVisuals(session)
			interactiveProgressLabel.Text = string.format(
				"🎷 NICE NOTE! (%d / %d) — Hit the next highlighted pad!",
				session.RhythmIndex - 1,
				#session.RhythmNotes
			)
		end
	else
		SoundController:Play2D("ToastWarn", 1.35, 0.65)
		session.RhythmMistakes += 1
		interactiveProgressLabel.Text = "🎵 Oops! Hit the glowing highlighted note pad!"
	end
end

--[[
	Enters Stage 1 of the Interactive Locked Action Sequence:
	Locks player movement, aligns player & camera with the NPC, spawns the staged props,
	and displays the interactive prompt / minigame overlay.
]]
function InteractionController:BeginInteractiveAction(
	npcModel: Model,
	category: Types.ActionCategory,
	itemId: Types.ActionItemId
)
	local npcId = npcModel:GetAttribute("NPCId")
	if type(npcId) ~= "string" or npcModel:GetAttribute("IsResolved") == true then
		return
	end

	local itemDef = ActionConfig.GetItem(category, itemId)
	if not itemDef then
		return
	end

	local character = LocalPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local myRoot = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local npcRoot = npcModel.PrimaryPart
	if not character or not humanoid or not myRoot or not npcRoot then
		return
	end

	-- Clean up any existing session
	if activeSession then
		endInteractiveSession(true)
	end

	setPromptFocusedNPC(nil)
	choiceModal:Close()

	-- Save movement settings and lock player character in place facing the NPC
	local savedWalkSpeed = if humanoid.WalkSpeed > 0 then humanoid.WalkSpeed else GameConfig.Movement.BaseWalkSpeed
	local savedJumpPower = if humanoid.JumpPower > 0 then humanoid.JumpPower else 50
	local savedAutoRotate = humanoid.AutoRotate

	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.AutoRotate = false

	-- Position & orient player to face the NPC cleanly
	local npcPos = npcRoot.Position
	local toPlayer = myRoot.Position - npcPos
	local flatDir = Vector3.new(toPlayer.X, 0, toPlayer.Z)
	if flatDir.Magnitude < 0.5 then
		flatDir = npcRoot.CFrame.LookVector
	else
		flatDir = flatDir.Unit
	end
	local idealDist = if itemId == "CoalLauncher" then 7.2 else 6.2
	local stagedPlayerPos = Vector3.new(npcPos.X, myRoot.Position.Y, npcPos.Z) + (flatDir * idealDist)
	myRoot.CFrame = CFrame.lookAt(stagedPlayerPos, Vector3.new(npcPos.X, myRoot.Position.Y, npcPos.Z))

	-- Spawn client held prop & focus camera
	local heldProp = createClientHeldProp(character, category, itemId, itemDef.AccentColor)
	local baseCamCF = focusCameraOnInteraction(myRoot, npcRoot, itemId)

	local promptType = itemDef.PromptType
	local requiredTaps = itemDef.RequiredTaps or 5
	local rhythmNotes = { math.random(1, 3), math.random(1, 3), math.random(1, 3) }
	if rhythmNotes[2] == rhythmNotes[1] then
		rhythmNotes[2] = (rhythmNotes[2] % 3) + 1
	end
	if rhythmNotes[3] == rhythmNotes[2] then
		rhythmNotes[3] = (rhythmNotes[3] % 3) + 1
	end

	local session: ActiveInteractiveSession = {
		NPCModel = npcModel,
		NPCId = npcId,
		Category = category :: Types.ActionCategory,
		ItemId = itemId :: Types.ActionItemId,
		ItemDef = itemDef,
		PromptType = promptType :: Types.InteractionPromptType,
		CurrentTaps = 0,
		RequiredTaps = requiredTaps,
		IsExecutingPayoff = false,
		SavedWalkSpeed = savedWalkSpeed,
		SavedJumpPower = savedJumpPower,
		SavedAutoRotate = savedAutoRotate,
		ClientHeldProp = heldProp,
		StartedAt = os.clock(),
		BarValue = if promptType == "TimingBar" then 0.05 else 0,
		BarDirection = 1,
		IsHolding = false,
		HoldHasStarted = false,
		RhythmNotes = rhythmNotes,
		RhythmIndex = 1,
		RhythmMistakes = 0,
		MinigameConn = nil,
		PoseConn = nil,
		PayoffStartedAt = 0,
		NotePulseUntil = 0,
		BaseCamCFrame = baseCamCF,
	}
	activeSession = session

	session.PoseConn = RunService.PreSimulation:Connect(function()
		if activeSession ~= session then
			return
		end
		local char = LocalPlayer.Character
		local hum = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if char and hum and hum.Health > 0 then
			stepPlayerActionPose(session, char, hum)
		end
	end)

	-- Populate & display Interactive Action HUD Overlay
	local npcName = tostring(npcModel:GetAttribute("NPCName") or npcModel.Name)
	interactiveHeaderLabel.Text = string.format("%s %s  ➔  %s", itemDef.Icon, string.upper(itemDef.DisplayName), npcName)
	interactiveHeaderLabel.TextColor3 = itemDef.AccentColor
	interactiveSubLabel.Text = itemDef.PromptSubText

	minigameTrack.Visible = false
	rhythmContainer.Visible = false
	interactiveActionTactile.Container.Visible = true
	interactiveCancelTactile.Container.Visible = true

	local hideHints = ResponsiveUI.HideKeyHints()
	interactiveCancelTactile:SetText(if hideHints then "✕" else "✕ Tab")

	for idx, pad in ipairs(rhythmPads) do
		pad.Text = if hideHints then RHYTHM_PAD_TOUCH_LABELS[idx] else RHYTHM_PAD_LABELS[idx]
	end

	if promptType == "PressButton" then
		interactiveFrame.Size = UDim2.fromOffset(500, 166)
		interactiveActionTactile.Container.Position = UDim2.new(0, 16, 1, -64)
		interactiveActionTactile.Container.Size = UDim2.fromOffset(374, 52)
		interactiveCancelTactile.Container.Position = UDim2.new(1, -16, 1, -64)
		interactiveCancelTactile.Container.Size = UDim2.fromOffset(82, 52)
		interactiveProgressLabel.Text = if hideHints then "Tap the button!" else "Press [SPACE] or Click!"
		interactiveActionTactile:SetText(
			if hideHints then itemDef.PromptButtonText else string.format("%s  [SPACE]", itemDef.PromptButtonText)
		)
	elseif promptType == "RhythmSequence" then
		interactiveFrame.Size = UDim2.fromOffset(536, 196)
		interactiveActionTactile.Container.Visible = false
		rhythmContainer.Visible = true
		interactiveCancelTactile.Container.Position = UDim2.new(1, -16, 1, -68)
		interactiveCancelTactile.Container.Size = UDim2.fromOffset(78, 56)
		interactiveProgressLabel.Text = if hideHints
			then "Tap the glowing note pad!"
			else "Hit glowing note: [A] [S] [D]!"
		updateRhythmPadVisuals(session)
	else
		-- TimingBar / HoldCharge / MashFill layout with live minigame track
		interactiveFrame.Size = UDim2.fromOffset(520, 206)
		minigameTrack.Visible = true
		interactiveActionTactile.Container.Position = UDim2.new(0, 16, 1, -62)
		interactiveActionTactile.Container.Size = UDim2.fromOffset(394, 50)
		interactiveCancelTactile.Container.Position = UDim2.new(1, -16, 1, -62)
		interactiveCancelTactile.Container.Size = UDim2.fromOffset(82, 50)

		local hasXRayBonus = string.find(tostring(LocalPlayer:GetAttribute("EquippedPerks") or ""), "SantaXRaySpecs", 1, true) ~= nil
		local isTouch = ResponsiveUI.IsTouchMode()
		if promptType == "TimingBar" then
			local sweetW = itemDef.SweetSpotWidth or 0.26
			if hasXRayBonus then
				sweetW = math.min(0.65, sweetW * 1.35)
			end
			if isTouch then
				sweetW = math.min(0.72, sweetW * TOUCH_SWEETSPOT_MULTIPLIER)
			end
			minigameGreatZone.Visible = true
			minigameGreatZone.Position = UDim2.fromScale(0.5 - sweetW * 0.5, 0)
			minigameGreatZone.Size = UDim2.fromScale(sweetW, 1)
			minigamePerfectZone.Visible = true
			minigamePerfectZone.Position = UDim2.fromScale(0.5 - sweetW * 0.21, 0)
			minigamePerfectZone.Size = UDim2.fromScale(sweetW * 0.42, 1)
			minigameFillBar.Visible = false
			minigameNeedle.Visible = true
			minigameNeedle.Position = UDim2.fromScale(session.BarValue, 0.5)
			interactiveProgressLabel.Text = if hideHints
				then "🎯 TAP when the needle hits the gold center!"
				else "🎯 Press [SPACE] or Click when the needle hits the gold center!"
			interactiveActionBtn.Text = if hideHints
				then itemDef.PromptButtonText
				else string.format("%s  [SPACE]", itemDef.PromptButtonText)
		elseif promptType == "HoldCharge" then
			local tMin = itemDef.HoldTargetMin or 0.66
			local tMax = itemDef.HoldTargetMax or 0.90
			local tMid = (tMin + tMax) * 0.5
			local tW = tMax - tMin
			if hasXRayBonus then
				tW = math.min(0.64, tW * 1.35)
			end
			if isTouch then
				tW = math.min(0.72, tW * TOUCH_SWEETSPOT_MULTIPLIER)
			end
			tMin = math.max(0.05, tMid - tW * 0.5)
			tMax = math.min(0.98, tMid + tW * 0.5)
			tW = tMax - tMin
			minigameGreatZone.Visible = true
			minigameGreatZone.Position = UDim2.fromScale(tMin, 0)
			minigameGreatZone.Size = UDim2.fromScale(tW, 1)
			minigamePerfectZone.Visible = true
			minigamePerfectZone.Position = UDim2.fromScale(tMid - tW * 0.22, 0)
			minigamePerfectZone.Size = UDim2.fromScale(tW * 0.44, 1)
			minigameFillBar.Visible = true
			minigameFillBar.Size = UDim2.fromScale(0, 1)
			minigameFillBar.BackgroundColor3 = itemDef.AccentColor
			minigameNeedle.Visible = false
			interactiveProgressLabel.Text = if hideHints
				then "🔥 HOLD button to charge, RELEASE in the zone!"
				else "🔥 HOLD [SPACE] or Hold Button to charge, then RELEASE in the zone!"
			interactiveActionBtn.Text = if hideHints
				then string.format("%s  (HOLD)", itemDef.PromptButtonText)
				else string.format("%s  [HOLD SPACE]", itemDef.PromptButtonText)
		elseif promptType == "MashFill" then
			minigameGreatZone.Visible = false
			minigamePerfectZone.Visible = false
			minigameFillBar.Visible = true
			minigameFillBar.Size = UDim2.fromScale(0, 1)
			minigameFillBar.BackgroundColor3 = itemDef.AccentColor
			minigameNeedle.Visible = false
			interactiveProgressLabel.Text = if hideHints
				then "🎀 RAPIDLY TAP to fill the wrap gauge to 100%!"
				else "🎀 RAPIDLY TAP [SPACE] or Click to fill the wrap gauge to 100%!"
			interactiveActionBtn.Text = if hideHints
				then string.format("%s  (TAP!)", itemDef.PromptButtonText)
				else string.format("%s  [TAP SPACE]", itemDef.PromptButtonText)
		end

		-- Drive real-time minigame animation & live 3D prop feedback via RenderStepped
		local baseHeldPositions: { [BasePart]: CFrame } = {}
		local baseHeldSizes: { [BasePart]: Vector3 } = {}
		if heldProp then
			for _, d in ipairs(heldProp:GetDescendants()) do
				if d:IsA("BasePart") then
					baseHeldPositions[d] = d.CFrame
					baseHeldSizes[d] = d.Size
				end
			end
		end

		session.MinigameConn = RunService.RenderStepped:Connect(function(dt: number)
			if activeSession ~= session or session.IsExecutingPayoff then
				return
			end

			if session.PromptType == "TimingBar" then
				local speed = session.ItemDef.MinigameSpeed or 1.25
				session.BarValue += session.BarDirection * speed * dt
				if session.BarValue >= 1 then
					session.BarValue = 1
					session.BarDirection = -1
				elseif session.BarValue <= 0 then
					session.BarValue = 0
					session.BarDirection = 1
				end
				minigameNeedle.Position = UDim2.fromScale(session.BarValue, 0.5)
			elseif session.PromptType == "HoldCharge" then
				if session.IsHolding then
					local speed = session.ItemDef.MinigameSpeed or 0.75
					session.BarValue += session.BarDirection * speed * dt
					if session.BarValue >= 1 then
						session.BarValue = 1
						session.BarDirection = -1
					elseif session.BarValue <= 0.1 then
						session.BarValue = 0.1
						session.BarDirection = 1
					end
					minigameFillBar.Size = UDim2.fromScale(session.BarValue, 1)

					-- Live 3D prop wind-up / inflation feedback while holding!
					for part, baseCF in pairs(baseHeldPositions) do
						if part.Parent then
							if session.ItemId == "OversizedTeddy" then
								local baseSz = baseHeldSizes[part]
								local s = 1 + session.BarValue * 1.15
								part.Size = baseSz * s
							elseif session.ItemId == "CandyPunch" then
								local jitter = (math.random() - 0.5) * 0.16 * session.BarValue
								local pullWorld = (-myRoot.CFrame.LookVector) * (session.BarValue * 1.35)
									+ Vector3.new(jitter, jitter, 0)
								part.CFrame = CFrame.new(pullWorld) * baseCF
							end
						end
					end
				end
			elseif session.PromptType == "MashFill" then
				local decay = session.ItemDef.MashDecayPerSecond or 0.14
				session.BarValue = math.max(0, session.BarValue - decay * dt)
				minigameFillBar.Size = UDim2.fromScale(session.BarValue, 1)
			end
		end)
	end

	local darkerAccent = Color3.new(
		itemDef.AccentColor.R * 0.65,
		itemDef.AccentColor.G * 0.65,
		itemDef.AccentColor.B * 0.65
	)
	interactiveActionTactile:SetCustomColors(itemDef.AccentColor, darkerAccent, UITheme.Colors.TextLight)
	interactiveFrame.Visible = true

	-- Notify server to reserve NPC and spawn 3D staged prop (e.g., armed ticking fruitcake)
	Network.FireServer("BeginNPCAction", npcId, category, itemId)
end

function InteractionController:SubmitAction(category: Types.ActionCategory, itemId: Types.ActionItemId)
	local target = selectedNPCModel
	if not target then
		return
	end
	self:BeginInteractiveAction(target, category, itemId)
end

function InteractionController:OpenChoiceModal(npcModel: Model)
	if activeSession ~= nil or CutsceneController:IsPlaying() then
		return
	end
	if npcModel:GetAttribute("IsResolved") == true or npcModel:GetAttribute("InActionBy") ~= nil then
		return
	end

	setPromptFocusedNPC(npcModel)
	local npcName = tostring(npcModel:GetAttribute("NPCName") or npcModel.Name)
	local reputation = tostring(npcModel:GetAttribute("Reputation") or "Good")
	local isDisguised = npcModel:GetAttribute("Disguised") == true
	local tracked = trackedNPCs[npcModel]
	local stillMasked = isDisguised and tracked ~= nil and string.find(tracked.HeaderLabel.Text, "???", 1, true) ~= nil

	if stillMasked then
		choiceModal:SetHeaderStyle("Gold")
		choiceModal.HeaderTitle.Text = string.format("🎭 ??? • %s", npcName)
	else
		local isGood = (reputation == "Good")
		choiceModal:SetHeaderStyle(if isGood then "Green" else "Red")
		choiceModal.HeaderTitle.Text = if isGood
			then string.format("😇 GOOD • %s", npcName)
			else string.format("😈 BAD • %s", npcName)
	end

	choiceModal:Open()
end

function InteractionController:BuildModalUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	modalGui = Instance.new("ScreenGui")
	modalGui.Name = "SantaSquadInteractionModal"
	modalGui.ResetOnSpawn = false
	modalGui.IgnoreGuiInset = true
	modalGui.Parent = playerGui

	choiceModal = UIComponents.CreateModal({
		Name = "JudgmentModal",
		Title = "JUDGE CITIZEN",
		Size = UDim2.fromOffset(490, 296),
		Position = UDim2.fromScale(0.5, 0.52),
		HeaderStyle = "Green",
		ShowBackdrop = true,
		ShowCloseButton = true,
		CloseOnBackdropClick = true,
		Parent = modalGui,
	})

	if choiceModal.CloseButton then
		choiceModal.CloseButton.Activated:Connect(function()
			setPromptFocusedNPC(nil)
			choiceModal:Close()
		end)
	end
	choiceModal.Backdrop.Activated:Connect(function()
		setPromptFocusedNPC(nil)
	end)

	-- Left Column: DELIVER GIFT
	local giftHeader = Instance.new("TextLabel")
	giftHeader.Size = UDim2.new(0.48, 0, 0, 22)
	giftHeader.Position = UDim2.fromOffset(6, 2)
	giftHeader.BackgroundTransparency = 1
	giftHeader.Font = UITheme.Fonts.Display
	giftHeader.TextColor3 = UITheme.Colors.NiceGreen
	giftHeader.TextSize = 16
	giftHeader.TextXAlignment = Enum.TextXAlignment.Left
	giftHeader.Text = "🎁 GIFTS"
	giftHeader.Parent = choiceModal.Content
	UIComponents.ApplyTextStroke(giftHeader, 1.5, UITheme.Colors.Outline)

	for index, giftId in ipairs(ActionConfig.GiftOrder) do
		local def = ActionConfig.Gifts[giftId]
		local btn = UIComponents.CreateButton({
			Name = "Gift_" .. giftId,
			Text = string.format("%s %s", def.Icon, def.DisplayName),
			Size = UDim2.new(0.48, 0, 0, 38),
			Position = UDim2.fromOffset(4, 26 + (index - 1) * 44),
			Style = "Green",
			TextSize = 14,
			LipHeight = 3,
			Parent = choiceModal.Content,
		})
		btn.Button.TextXAlignment = Enum.TextXAlignment.Left
		btn.Button.TextTruncate = Enum.TextTruncate.AtEnd
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 96)
		pad.Parent = btn.Button

		local statTag = Instance.new("TextLabel")
		statTag.Size = UDim2.fromOffset(42, 20)
		statTag.AnchorPoint = Vector2.new(1, 0.5)
		statTag.Position = UDim2.new(1, 42, 0.5, 0)
		statTag.BackgroundColor3 = UITheme.Colors.PanelBg
		statTag.Font = UITheme.Fonts.Display
		statTag.TextColor3 = if def.BaseChaosBonus >= 25 then UITheme.Colors.WarnAmber else UITheme.Colors.GoldLight
		statTag.TextSize = 10
		statTag.Text = if def.BaseChaosBonus >= 25
			then string.format("🔥+%d", def.BaseChaosBonus)
			else string.format("⭐+%d", def.BaseScoreBonus)
		statTag.ZIndex = btn.Button.ZIndex + 2
		statTag.Parent = btn.Button
		UIComponents.ApplyCorner(statTag, 6)
		UIComponents.ApplyStroke(statTag, UITheme.Colors.Outline, 1.5)

		local noiseTag = Instance.new("TextLabel")
		noiseTag.Size = UDim2.fromOffset(46, 20)
		noiseTag.AnchorPoint = Vector2.new(1, 0.5)
		noiseTag.Position = UDim2.new(1, 90, 0.5, 0)
		noiseTag.BackgroundColor3 = if def.NoiseDelta >= 35
			then UITheme.Colors.HeaderRed
			elseif def.NoiseDelta >= 20 then UITheme.Colors.GoldDark
			else UITheme.Colors.PanelDark
		noiseTag.Font = UITheme.Fonts.Display
		noiseTag.TextColor3 = UITheme.Colors.TextLight
		noiseTag.TextSize = 10
		noiseTag.Text = string.format("🔊+%d", def.NoiseDelta)
		noiseTag.ZIndex = btn.Button.ZIndex + 2
		noiseTag.Parent = btn.Button
		UIComponents.ApplyCorner(noiseTag, 6)
		UIComponents.ApplyStroke(noiseTag, UITheme.Colors.Outline, 1.5)

		btn.Button.Activated:Connect(function()
			self:SubmitAction("Gift", giftId)
		end)
	end

	-- Right Column: PUNISHMENTS
	local punishHeader = Instance.new("TextLabel")
	punishHeader.Size = UDim2.new(0.48, 0, 0, 22)
	punishHeader.Position = UDim2.new(0.51, 2, 0, 2)
	punishHeader.BackgroundTransparency = 1
	punishHeader.Font = UITheme.Fonts.Display
	punishHeader.TextColor3 = UITheme.Colors.NaughtyRed
	punishHeader.TextSize = 16
	punishHeader.TextXAlignment = Enum.TextXAlignment.Left
	punishHeader.Text = "☄️ PUNISH"
	punishHeader.Parent = choiceModal.Content
	UIComponents.ApplyTextStroke(punishHeader, 1.5, UITheme.Colors.Outline)

	for index, punishId in ipairs(ActionConfig.PunishmentOrder) do
		local def = ActionConfig.Punishments[punishId]
		local btn = UIComponents.CreateButton({
			Name = "Punish_" .. punishId,
			Text = string.format("%s %s", def.Icon, def.DisplayName),
			Size = UDim2.new(0.48, 0, 0, 36),
			Position = UDim2.new(0.51, 0, 0, 26 + (index - 1) * 41),
			Style = "Red",
			TextSize = 14,
			LipHeight = 3,
			Parent = choiceModal.Content,
		})
		btn.Button.TextXAlignment = Enum.TextXAlignment.Left
		btn.Button.TextTruncate = Enum.TextTruncate.AtEnd
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 96)
		pad.Parent = btn.Button

		local statTag = Instance.new("TextLabel")
		statTag.Size = UDim2.fromOffset(42, 20)
		statTag.AnchorPoint = Vector2.new(1, 0.5)
		statTag.Position = UDim2.new(1, 42, 0.5, 0)
		statTag.BackgroundColor3 = UITheme.Colors.PanelBg
		statTag.Font = UITheme.Fonts.Display
		statTag.TextColor3 = UITheme.Colors.WarnAmber
		statTag.TextSize = 10
		statTag.Text = string.format("🔥+%d", def.BaseChaosBonus)
		statTag.ZIndex = btn.Button.ZIndex + 2
		statTag.Parent = btn.Button
		UIComponents.ApplyCorner(statTag, 6)
		UIComponents.ApplyStroke(statTag, UITheme.Colors.Outline, 1.5)

		local noiseTag = Instance.new("TextLabel")
		noiseTag.Size = UDim2.fromOffset(46, 20)
		noiseTag.AnchorPoint = Vector2.new(1, 0.5)
		noiseTag.Position = UDim2.new(1, 90, 0.5, 0)
		noiseTag.BackgroundColor3 = if def.NoiseDelta >= 40
			then UITheme.Colors.Outline
			elseif def.NoiseDelta >= 25 then UITheme.Colors.GoldDark
			else UITheme.Colors.PanelDark
		noiseTag.Font = UITheme.Fonts.Display
		noiseTag.TextColor3 = UITheme.Colors.GoldLight
		noiseTag.TextSize = 10
		noiseTag.Text = string.format("🔊+%d", def.NoiseDelta)
		noiseTag.ZIndex = btn.Button.ZIndex + 2
		noiseTag.Parent = btn.Button
		UIComponents.ApplyCorner(noiseTag, 6)
		UIComponents.ApplyStroke(noiseTag, UITheme.Colors.Outline, 1.5)

		btn.Button.Activated:Connect(function()
			self:SubmitAction("Punishment", punishId)
		end)
	end

	-- Full-screen white-orange flash overlay for Explosive Fruitcake detonation juice
	local blastFlashOverlay = Instance.new("Frame")
	blastFlashOverlay.Name = "BlastFlashOverlay"
	blastFlashOverlay.Size = UDim2.fromScale(1, 1)
	blastFlashOverlay.BackgroundColor3 = Color3.fromRGB(255, 225, 165)
	blastFlashOverlay.BackgroundTransparency = 1
	blastFlashOverlay.BorderSizePixel = 0
	blastFlashOverlay.Visible = false
	blastFlashOverlay.ZIndex = 90
	blastFlashOverlay.Parent = modalGui

	-- Build Interactive Locked-Action Arcade Overlay (Bottom-Center)
	interactiveFrame = Instance.new("Frame")
	interactiveFrame.Name = "InteractiveActionPromptFrame"
	interactiveFrame.Size = UDim2.fromOffset(500, 166)
	interactiveFrame.AnchorPoint = Vector2.new(0.5, 1)
	interactiveFrame.Position = UDim2.new(0.5, 0, 1, -24)
	interactiveFrame.BackgroundColor3 = UITheme.Colors.PanelBg
	interactiveFrame.Visible = false
	interactiveFrame.Parent = modalGui
	UIComponents.ApplyCorner(interactiveFrame, 16)
	UIComponents.ApplyStroke(interactiveFrame, UITheme.Colors.Gold, 3)

	ResponsiveUI.BindScale(interactiveFrame, function()
		local fitScale = ResponsiveUI.GetModalScale(536, 220, 20, 28)
		local cap = if ResponsiveUI.IsCompactScreen() then 0.72 else 0.88
		return math.min(fitScale, cap)
	end)
	local function refreshInteractivePosition()
		if interactiveFrame.Parent then
			interactiveFrame.Position = if ResponsiveUI.IsCompactScreen()
				then UDim2.new(0.5, 0, 1, -10)
				else UDim2.new(0.5, 0, 1, -24)
		end
	end
	refreshInteractivePosition()
	ResponsiveUI.OnViewportChanged(refreshInteractivePosition)

	interactiveHeaderLabel = Instance.new("TextLabel")
	interactiveHeaderLabel.Size = UDim2.new(1, -28, 0, 28)
	interactiveHeaderLabel.Position = UDim2.fromOffset(14, 10)
	interactiveHeaderLabel.BackgroundTransparency = 1
	interactiveHeaderLabel.Font = UITheme.Fonts.Display
	interactiveHeaderLabel.TextColor3 = UITheme.Colors.GoldLight
	interactiveHeaderLabel.TextSize = 21
	interactiveHeaderLabel.Text = "INTERACTIVE ACTION"
	interactiveHeaderLabel.Parent = interactiveFrame
	UIComponents.ApplyTextStroke(interactiveHeaderLabel, 1.8, UITheme.Colors.Outline)

	interactiveSubLabel = Instance.new("TextLabel")
	interactiveSubLabel.Size = UDim2.new(1, -28, 0, 24)
	interactiveSubLabel.Position = UDim2.fromOffset(14, 38)
	interactiveSubLabel.BackgroundTransparency = 1
	interactiveSubLabel.Font = UITheme.Fonts.Body
	interactiveSubLabel.TextColor3 = UITheme.Colors.TextCream
	interactiveSubLabel.TextSize = 13
	interactiveSubLabel.TextTruncate = Enum.TextTruncate.AtEnd
	interactiveSubLabel.Text = ""
	interactiveSubLabel.Parent = interactiveFrame

	interactiveProgressLabel = Instance.new("TextLabel")
	interactiveProgressLabel.Size = UDim2.new(1, -28, 0, 20)
	interactiveProgressLabel.Position = UDim2.fromOffset(14, 64)
	interactiveProgressLabel.BackgroundTransparency = 1
	interactiveProgressLabel.Font = UITheme.Fonts.Display
	interactiveProgressLabel.TextColor3 = UITheme.Colors.Gold
	interactiveProgressLabel.TextSize = 14
	interactiveProgressLabel.Text = ""
	interactiveProgressLabel.Parent = interactiveFrame
	UIComponents.ApplyTextStroke(interactiveProgressLabel, 1.4, UITheme.Colors.Outline)

	-- Minigame Track (TimingBar / HoldCharge / MashFill)
	minigameTrack = Instance.new("Frame")
	minigameTrack.Name = "MinigameTrack"
	minigameTrack.Size = UDim2.new(1, -32, 0, 32)
	minigameTrack.Position = UDim2.fromOffset(16, 94)
	minigameTrack.BackgroundColor3 = UITheme.Colors.PanelDark
	minigameTrack.ClipsDescendants = true
	minigameTrack.Visible = false
	minigameTrack.Parent = interactiveFrame
	UIComponents.ApplyCorner(minigameTrack, 10)
	UIComponents.ApplyStroke(minigameTrack, UITheme.Colors.Outline, 2.5)

	minigameGreatZone = Instance.new("Frame")
	minigameGreatZone.Name = "GreatZone"
	minigameGreatZone.BackgroundColor3 = UITheme.Colors.NiceGreen
	minigameGreatZone.BackgroundTransparency = 0.2
	minigameGreatZone.BorderSizePixel = 0
	minigameGreatZone.ZIndex = 2
	minigameGreatZone.Parent = minigameTrack

	minigamePerfectZone = Instance.new("Frame")
	minigamePerfectZone.Name = "PerfectZone"
	minigamePerfectZone.BackgroundColor3 = UITheme.Colors.Gold
	minigamePerfectZone.BackgroundTransparency = 0.05
	minigamePerfectZone.BorderSizePixel = 0
	minigamePerfectZone.ZIndex = 3
	minigamePerfectZone.Parent = minigameTrack

	minigameFillBar = Instance.new("Frame")
	minigameFillBar.Name = "FillBar"
	minigameFillBar.Size = UDim2.fromScale(0, 1)
	minigameFillBar.BackgroundColor3 = UITheme.Colors.HeaderRed
	minigameFillBar.BackgroundTransparency = 0.18
	minigameFillBar.BorderSizePixel = 0
	minigameFillBar.ZIndex = 4
	minigameFillBar.Visible = false
	minigameFillBar.Parent = minigameTrack
	UIComponents.ApplyCorner(minigameFillBar, 8)

	minigameNeedle = Instance.new("Frame")
	minigameNeedle.Name = "TimingNeedle"
	minigameNeedle.Size = UDim2.new(0, 10, 1, 4)
	minigameNeedle.AnchorPoint = Vector2.new(0.5, 0.5)
	minigameNeedle.Position = UDim2.fromScale(0.5, 0.5)
	minigameNeedle.BackgroundColor3 = UITheme.Colors.TextLight
	minigameNeedle.BorderSizePixel = 0
	minigameNeedle.ZIndex = 5
	minigameNeedle.Visible = false
	minigameNeedle.Parent = minigameTrack
	UIComponents.ApplyCorner(minigameNeedle, 4)
	UIComponents.ApplyStroke(minigameNeedle, UITheme.Colors.Outline, 2)

	-- Rhythm Sequence Note Pads (NoisySaxophone)
	rhythmContainer = Instance.new("Frame")
	rhythmContainer.Name = "RhythmNoteContainer"
	rhythmContainer.Size = UDim2.fromOffset(412, 62)
	rhythmContainer.Position = UDim2.new(0, 16, 1, -72)
	rhythmContainer.BackgroundTransparency = 1
	rhythmContainer.Visible = false
	rhythmContainer.Parent = interactiveFrame

	table.clear(rhythmPads)
	for i = 1, 3 do
		local pad = Instance.new("TextButton")
		pad.Name = "RhythmPad_" .. tostring(i)
		pad.Size = UDim2.fromOffset(128, 56)
		pad.Position = UDim2.fromOffset((i - 1) * 140, 2)
		pad.BackgroundColor3 = UITheme.Colors.PanelDark
		pad.Font = UITheme.Fonts.Display
		pad.TextColor3 = UITheme.Colors.TextLight
		pad.TextSize = 19
		pad.Text = RHYTHM_PAD_LABELS[i]
		pad.Parent = rhythmContainer
		UIComponents.ApplyCorner(pad, 12)
		UIComponents.ApplyStroke(pad, UITheme.Colors.Outline, 2.5)
		UIComponents.ApplyTextStroke(pad, 1.5, UITheme.Colors.Outline)

		pad.Activated:Connect(function()
			self:OnRhythmPadHit(i)
		end)
		table.insert(rhythmPads, pad)
	end

	interactiveActionTactile = UIComponents.CreateButton({
		Name = "InteractiveTriggerButton",
		Text = "💥 BOOM! [SPACE]",
		Size = UDim2.fromOffset(374, 52),
		Position = UDim2.new(0, 16, 1, -64),
		Style = "Red",
		TextSize = 21,
		LipHeight = 5,
		Parent = interactiveFrame,
	})
	interactiveActionBtn = interactiveActionTactile.Button

	interactiveActionBtn.InputBegan:Connect(function(input: InputObject)
		if
			activeSession
			and activeSession.PromptType == "HoldCharge"
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			self:OnInteractivePromptActivated()
		end
	end)

	interactiveActionBtn.Activated:Connect(function()
		if activeSession and activeSession.PromptType ~= "HoldCharge" then
			self:OnInteractivePromptActivated()
		end
	end)

	interactiveCancelTactile = UIComponents.CreateButton({
		Name = "InteractiveCancelButton",
		Text = "✕ Tab",
		Size = UDim2.fromOffset(82, 52),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 1, -64),
		Style = "Slate",
		TextSize = 15,
		LipHeight = 5,
		Parent = interactiveFrame,
	})
	interactiveCancelBtn = interactiveCancelTactile.Button

	interactiveCancelBtn.Activated:Connect(function()
		endInteractiveSession(true)
	end)
end

function InteractionController:IsBusy(): boolean
	return activeSession ~= nil or (choiceModal ~= nil and choiceModal:IsOpen())
end

function InteractionController:Init()
	self:BuildModalUI()

	-- Listen for ProximityPrompt activations on any discovered Santa Squad NPC
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if player ~= LocalPlayer or prompt.Name ~= "NPCActionPrompt" then
			return
		end
		local npcModel = if prompt.Parent then prompt.Parent.Parent else nil
		if npcModel and npcModel:IsA("Model") and npcModel:GetAttribute("IsSantaSquadNPC") == true then
			local tracked = trackedNPCs[npcModel]
			if tracked and not tracked.IsCurrentlyVisible then
				return
			end
			self:OpenChoiceModal(npcModel)
		end
	end)

	-- Handle Shift sprint toggle, active [F] Hyper Sleigh Dash, and interactive action inputs
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		-- 0a. Hold LeftShift / RightShift to Sprint (running indoors increases noise)
		if
			not gameProcessed
			and (input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift)
		then
			self:SetSprinting(true)
			return
		end

		-- 0b. Active [F] Hyper Sleigh Dash (Robux-Exclusive Perk)
		if not gameProcessed and input.KeyCode == Enum.KeyCode.F then
			self:TriggerHyperSleighDash()
		end

		-- 1. Handle active interactive action prompt / minigame
		if activeSession ~= nil then
			if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace then
				if not activeSession.IsExecutingPayoff then
					endInteractiveSession(true)
				end
				return
			end

			if activeSession.PromptType == "RhythmSequence" then
				if input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.Left then
					self:OnRhythmPadHit(1)
				elseif input.KeyCode == Enum.KeyCode.S or input.KeyCode == Enum.KeyCode.Down then
					self:OnRhythmPadHit(2)
				elseif input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.Right then
					self:OnRhythmPadHit(3)
				end
				return
			end

			if
				input.KeyCode == Enum.KeyCode.Space
				or input.KeyCode == Enum.KeyCode.Return
				or input.KeyCode == Enum.KeyCode.E
			then
				self:OnInteractivePromptActivated()
				return
			end
			return
		end

		-- 2. Close choice modal with Tab / Backspace
		if choiceModal:IsOpen() and (input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace) then
			setPromptFocusedNPC(nil)
			choiceModal:Close()
		end
	end)

	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			self:SetSprinting(false)
		end

		if activeSession and activeSession.PromptType == "HoldCharge" then
			if
				input.KeyCode == Enum.KeyCode.Space
				or input.KeyCode == Enum.KeyCode.Return
				or input.KeyCode == Enum.KeyCode.E
				or input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				self:OnHoldReleased()
			end
		end
	end)

	-- Update reaction dialogue in the active overlay when the server confirms resolution
	Network.OnClientEvent("NPCReaction", function(payload: Types.ReactionPayload)
		if activeSession and activeSession.NPCId == payload.NPCId then
			interactiveSubLabel.Text = string.format('💬 %s: "%s"', payload.NPCData.Name, payload.Evaluation.ReactionDialogue)
		end
	end)

	-- Yield camera & close modals immediately whenever a cutscene begins
	CutsceneController:SetOnCutsceneStartCallback(function(_cutsceneType: Types.CutsceneType)
		setPromptFocusedNPC(nil)
		choiceModal:Close()
		if activeSession then
			endInteractiveSession(false)
		end
	end)

	-- Clean up any open modal or locked camera/movement session when a match ends or player returns to lobby
	Network.OnClientEvent("MatchEnded", function()
		setPromptFocusedNPC(nil)
		choiceModal:Close()
		if activeSession then
			endInteractiveSession(false)
		end
	end)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState)
		if state.Status ~= "Active" then
			setPromptFocusedNPC(nil)
			choiceModal:Close()
			if activeSession then
				endInteractiveSession(false)
			end
		end
	end)
end

function InteractionController:Start()
	-- Discover existing and newly spawned NPC rigs in Workspace
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("Model") and desc:GetAttribute("IsSantaSquadNPC") == true then
			attachNPCBillboard(desc)
		end
	end

	Workspace.DescendantAdded:Connect(function(desc: Instance)
		if desc:IsA("Model") then
			task.defer(function()
				if desc:GetAttribute("IsSantaSquadNPC") == true then
					attachNPCBillboard(desc)
				end
			end)
		end
	end)

	-- Fast Line-of-Sight (LOS) & Disguise inspection heartbeat loop
	local accum = 0
	local rescanAccum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		rescanAccum += dt
		if accum < 0.12 then
			return
		end
		accum = 0

		-- Periodically pick up any NPC models that streamed in after initial spawn
		if rescanAccum >= 1.5 then
			rescanAccum = 0
			for _, desc in ipairs(Workspace:GetDescendants()) do
				if desc:IsA("Model") and desc:GetAttribute("IsSantaSquadNPC") == true and not trackedNPCs[desc] then
					task.spawn(attachNPCBillboard, desc)
				end
			end
		end

		local now = os.clock()

		for model, record in pairs(trackedNPCs) do
			if not model.Parent then
				trackedNPCs[model] = nil
			else
				local isResolved = model:GetAttribute("IsResolved") == true
				local isMyActiveTarget = (activeSession ~= nil and activeSession.NPCModel == model)

				local shouldBeVisible = false
				if isResolved or isMyActiveTarget or record.HasEverBeenSpotted then
					shouldBeVisible = true
				else
					local hasLOS = checkPlayerLineOfSightToNPC(model)
					if hasLOS then
						record.LastSeenClock = now
						shouldBeVisible = true
						record.HasEverBeenSpotted = true
						record.SpottedFlashUntil = now + 1.4
					elseif record.IsCurrentlyVisible and (now - record.LastSeenClock) <= GameConfig.NPCSightGraceSeconds then
						shouldBeVisible = true
					end
				end

				if shouldBeVisible ~= record.IsCurrentlyVisible then
					record.IsCurrentlyVisible = shouldBeVisible
					setNPCLocalVisibility(record, shouldBeVisible)
				else
					-- Keep ProximityPrompt enabled state synced with activeSession/resolution
					setNPCLocalVisibility(record, shouldBeVisible)
				end

				if shouldBeVisible then
					refreshNPCBillboard(record)
				end
			end
		end

		-- Safety check: clean up activeSession if the target NPC was destroyed (e.g. round ended)
		if activeSession and not activeSession.NPCModel.Parent then
			endInteractiveSession(false)
		end

		-- Auto-close choice modal if player walks too far away, changes floors, or loses sight of the selected NPC
		if choiceModal:IsOpen() and selectedNPCModel then
			local char = LocalPlayer.Character
			local myRootInst = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local myRoot = if myRootInst and myRootInst:IsA("BasePart") then myRootInst else nil
			local npcRoot = if selectedNPCModel.Parent then selectedNPCModel.PrimaryPart else nil
			local tracked = trackedNPCs[selectedNPCModel]
			if
				not myRoot
				or not npcRoot
				or (myRoot.Position - npcRoot.Position).Magnitude > GameConfig.InteractionRangeStuds
				or math.abs(myRoot.Position.Y - npcRoot.Position.Y) > MODAL_MAX_FLOOR_DELTA_STUDS
				or (tracked and not tracked.IsCurrentlyVisible)
			then
				setPromptFocusedNPC(nil)
				choiceModal:Close()
			end
		end
	end)
end

return InteractionController
