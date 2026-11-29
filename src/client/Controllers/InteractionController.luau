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

type TrackedNPC = {
	Model: Model,
	Billboard: BillboardGui,
	ContainerFrame: Frame,
	HeaderLabel: TextLabel,
	BioLabel: TextLabel,
	IsCurrentlyVisible: boolean,
	HasEverBeenSpotted: boolean,
	LastSeenClock: number,
	SpottedFlashUntil: number,
}

type ActiveInteractiveSession = {
	NPCModel: Model,
	NPCId: string,
	Category: Types.ActionCategory,
	ItemId: Types.ActionItemId,
	ItemDef: Types.ActionItemDefinition,
	CurrentTaps: number,
	RequiredTaps: number,
	IsExecutingPayoff: boolean,
	SavedWalkSpeed: number,
	SavedJumpPower: number,
	SavedAutoRotate: boolean,
	ClientHeldProp: Instance?,
}

local DISGUISE_MAX_FLOOR_DELTA_STUDS = 7
local MODAL_MAX_FLOOR_DELTA_STUDS = 8

local InteractionController = {}
local trackedNPCs: { [Model]: TrackedNPC } = {}
local selectedNPCModel: Model? = nil
local activeSession: ActiveInteractiveSession? = nil

local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.RespectCanCollide = true
lineOfSightParams.IgnoreWater = true

local modalGui: ScreenGui
local choiceModal: Frame
local targetTitleLabel: TextLabel
local targetBioLabel: TextLabel

-- Interactive Action Stage Overlay UI
local interactiveFrame: Frame
local interactiveHeaderLabel: TextLabel
local interactiveSubLabel: TextLabel
local interactiveProgressLabel: TextLabel
local interactiveActionBtn: TextButton
local interactiveCancelBtn: TextButton

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
	return stroke
end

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

	record.Billboard.Enabled = visible

	local hrp = model.PrimaryPart
	local prompt = if hrp then hrp:FindFirstChild("NPCActionPrompt") :: ProximityPrompt? else nil
	if prompt then
		local isResolved = model:GetAttribute("IsResolved") == true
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
	local npcRoot = npcModel.PrimaryPart
	local npcHead = npcModel:FindFirstChild("Head") :: BasePart?
	if not myRoot or not npcRoot then
		return false
	end

	local originPos = if myHead then myHead.Position else myRoot.Position + Vector3.new(0, 1.5, 0)
	local targetHeadPos = if npcHead then npcHead.Position else npcRoot.Position + Vector3.new(0, 1.5, 0)

	local dist = (originPos - npcRoot.Position).Magnitude
	if dist > GameConfig.NPCSightRangeStuds then
		return false
	end

	-- Exclude player characters and the target NPC itself so only house walls/partitions block sight
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local excludeList: { Instance } = { npcModel }
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(excludeList, plr.Character)
		end
	end
	rayParams.FilterDescendantsInstances = excludeList
	rayParams.IgnoreWater = true

	-- Raycast to NPC Head first, then fallback to HumanoidRootPart
	local headDir = targetHeadPos - originPos
	local headHit = Workspace:Raycast(originPos, headDir, rayParams)
	if not headHit then
		return true
	end

	local torsoDir = npcRoot.Position - originPos
	local torsoHit = Workspace:Raycast(originPos, torsoDir, rayParams)
	if not torsoHit then
		return true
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

	local npcName = tostring(model:GetAttribute("NPCName") or model.Name)
	local npcType = tostring(model:GetAttribute("NPCType") or "Kid")
	local reputation = tostring(model:GetAttribute("Reputation") or "Good")
	local repScore = tonumber(model:GetAttribute("ReputationScore")) or 50
	local personality = tostring(model:GetAttribute("Personality") or "Festive")
	local crimeOrDeed = tostring(model:GetAttribute("CrimeOrDeed") or "")
	local isResolved = model:GetAttribute("IsResolved") == true
	local isDisguised = model:GetAttribute("Disguised") == true
	local inActionBy = model:GetAttribute("InActionBy")
	local stagedItemId = model:GetAttribute("StagedItemId")

	-- Check if LocalPlayer is close enough, on the same floor, and has clear line of sight to see through a Disguise
	local revealDisguise = not isDisguised
	if isDisguised and not isResolved and LocalPlayer.Character then
		local character = LocalPlayer.Character
		local myRootInst = character:FindFirstChild("HumanoidRootPart")
		local npcRoot = model.PrimaryPart
		if myRootInst and myRootInst:IsA("BasePart") and npcRoot then
			local revealDist = GameConfig.DisguiseRevealDistanceStuds
			if LocalPlayer:GetAttribute("EquippedPerk") == "TruthGoggles" then
				revealDist *= 2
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
	local spottedPrefix = if now < record.SpottedFlashUntil then "❗ SPOTTED! • " else ""

	if isResolved then
		local reaction = tostring(model:GetAttribute("ReactionDialogue") or "Resolved!")
		local itemUsed = tostring(model:GetAttribute("ResolvedItemId") or "")
		local category = tostring(model:GetAttribute("ResolvedActionCategory") or "Gift")
		local itemDef = ActionConfig.GetItem(category :: Types.ActionCategory, itemUsed :: Types.ActionItemId)
		local displayItem = if itemDef then (itemDef.Icon .. " " .. itemDef.DisplayName) else itemUsed

		record.HeaderLabel.Text = string.format("✅ %s (%s) • %s", npcName, npcType, displayItem)
		record.HeaderLabel.BackgroundColor3 = if category == "Gift"
			then Color3.fromRGB(35, 145, 85)
			else Color3.fromRGB(165, 55, 65)
		record.BioLabel.Text = string.format('💬 "%s"', reaction)
		record.BioLabel.TextColor3 = Color3.fromRGB(255, 240, 150)
	elseif inActionBy ~= nil then
		record.HeaderLabel.Text = string.format("🎬 %s (%s) • ACTION IN PROGRESS!", npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(215, 130, 35)
		record.BioLabel.Text = string.format("Preparing %s...", tostring(stagedItemId or "Action"))
		record.BioLabel.TextColor3 = Color3.fromRGB(255, 235, 175)
	elseif not revealDisguise then
		record.HeaderLabel.Text = string.format("%s🎭 %s (%s) • [??? DISGUISED]", spottedPrefix, npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(115, 60, 175)
		record.BioLabel.Text = string.format(
			"🔍 Move closer (within %d studs) to inspect their Naughty/Nice file!",
			GameConfig.DisguiseRevealDistanceStuds
		)
		record.BioLabel.TextColor3 = Color3.fromRGB(225, 195, 255)
	elseif reputation == "Good" then
		record.HeaderLabel.Text = string.format("%s😇 NICE [%+d] • %s (%s)", spottedPrefix, repScore, npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(35, 155, 80)
		record.BioLabel.Text = string.format("Trait: %s\nGood Deed: %s", personality, crimeOrDeed)
		record.BioLabel.TextColor3 = Color3.fromRGB(215, 255, 225)
	else
		record.HeaderLabel.Text = string.format("%s😈 NAUGHTY [%d] • %s (%s)", spottedPrefix, repScore, npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(185, 40, 50)
		record.BioLabel.Text = string.format("Trait: %s\nCrime: %s", personality, crimeOrDeed)
		record.BioLabel.TextColor3 = Color3.fromRGB(255, 215, 215)
	end
end

--[[
	Attaches the overhead Naughty/Nice Reputation BillboardGui to an NPC Model.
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
	bGui.Size = UDim2.fromOffset(300, 102)
	bGui.StudsOffset = Vector3.new(0, 3.6, 0)
	bGui.MaxDistance = 42
	bGui.AlwaysOnTop = false
	bGui.Enabled = false
	bGui.Parent = npcModel

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = Color3.fromRGB(18, 24, 38)
	container.BackgroundTransparency = 0.08
	container.Parent = bGui
	addCorner(container, 10)
	addStroke(container, Color3.fromRGB(240, 215, 110), 1.5)

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.new(1, -8, 0, 28)
	header.Position = UDim2.fromOffset(4, 4)
	header.BackgroundColor3 = Color3.fromRGB(35, 155, 80)
	header.Font = Enum.Font.FredokaOne
	header.TextColor3 = Color3.fromRGB(255, 255, 255)
	header.TextSize = 14
	header.TextScaled = true
	header.Parent = container
	addCorner(header, 7)

	local bio = Instance.new("TextLabel")
	bio.Name = "Bio"
	bio.Size = UDim2.new(1, -14, 1, -38)
	bio.Position = UDim2.fromOffset(7, 34)
	bio.BackgroundTransparency = 1
	bio.Font = Enum.Font.GothamMedium
	bio.TextColor3 = Color3.fromRGB(235, 245, 255)
	bio.TextSize = 12
	bio.TextWrapped = true
	bio.TextScaled = true
	bio.TextYAlignment = Enum.TextYAlignment.Top
	bio.Parent = container

	local record: TrackedNPC = {
		Model = npcModel,
		Billboard = bGui,
		ContainerFrame = container,
		HeaderLabel = header,
		BioLabel = bio,
		IsCurrentlyVisible = false,
		HasEverBeenSpotted = false,
		LastSeenClock = 0,
		SpottedFlashUntil = 0,
	}
	trackedNPCs[npcModel] = record

	-- Conceal NPC initially until the player enters the house and sees them
	setNPCLocalVisibility(record, false)
	refreshNPCBillboard(record)

	npcModel.AttributeChanged:Connect(function()
		refreshNPCBillboard(record)
		if npcModel:GetAttribute("IsResolved") == true then
			record.IsCurrentlyVisible = true
			setNPCLocalVisibility(record, true)
			-- Expand billboard slightly on resolution so thankful/shock dialogue stands out clearly
			bGui.AlwaysOnTop = true
			TweenService:Create(
				bGui,
				TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Size = UDim2.fromOffset(340, 118), StudsOffset = Vector3.new(0, 4.1, 0) }
			):Play()
		end
	end)
end

--[[
	Spawns a client-side held prop in front of the player character during the locked interactive state.
]]
local function createClientHeldProp(
	character: Model,
	category: Types.ActionCategory,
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
		-- Handheld Red Detonator Remote with Plunger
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

	elseif itemId == "CoalInDisguise" then
		-- Held PS5 Box in Player's Hands
		local ps5 = Instance.new("Part")
		ps5.Name = "HeldPS5Box"
		ps5.Size = Vector3.new(2.4, 2.8, 1.1)
		ps5.Color = Color3.fromRGB(245, 248, 255)
		ps5.Material = Enum.Material.SmoothPlastic
		ps5.CFrame = myRoot.CFrame * CFrame.new(0, 0.7, -2.3)
		ps5.Anchored = true
		ps5.CanCollide = false
		ps5.Parent = propModel

		local blueBar = Instance.new("Part")
		blueBar.Name = "BlueBar"
		blueBar.Size = Vector3.new(2.45, 0.45, 1.15)
		blueBar.Color = Color3.fromRGB(35, 120, 255)
		blueBar.Material = Enum.Material.Neon
		blueBar.CFrame = ps5.CFrame * CFrame.new(0, 0.95, 0)
		blueBar.Anchored = true
		blueBar.CanCollide = false
		blueBar.Parent = propModel

	elseif itemId == "CoalLauncher" then
		-- Shoulder-Mounted Coal Cannon
		local barrel = Instance.new("Part")
		barrel.Name = "CoalCannonBarrel"
		barrel.Shape = Enum.PartType.Cylinder
		barrel.Size = Vector3.new(4.2, 1.4, 1.4)
		barrel.Color = Color3.fromRGB(45, 50, 60)
		barrel.Material = Enum.Material.Metal
		barrel.CFrame = (myRoot.CFrame * CFrame.new(1.3, 1.3, -1.6)) * CFrame.Angles(0, math.rad(90), 0)
		barrel.Anchored = true
		barrel.CanCollide = false
		barrel.Parent = propModel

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
	ensuring no interior house walls block the camera view.
]]
local function focusCameraOnInteraction(playerRoot: BasePart, npcRoot: BasePart)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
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

	local desiredCamPos = midPoint + (rightVec * 7.5) - (flatForward * 2.5) + Vector3.new(0, 3.8, 0)

	-- Raycast from midpoint to desiredCamPos so interior room dividers never block the locked camera
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { npcRoot.Parent :: Instance }
	if LocalPlayer.Character then
		table.insert(exclude, LocalPlayer.Character)
	end
	rayParams.FilterDescendantsInstances = exclude

	local dir = desiredCamPos - midPoint
	local hit = Workspace:Raycast(midPoint, dir, rayParams)
	if hit then
		-- Pull camera slightly inside the room wall
		desiredCamPos = midPoint + dir.Unit * math.max(3.5, hit.Distance - 1.0)
	end

	camera.CameraType = Enum.CameraType.Scriptable
	TweenService:Create(
		camera,
		TweenInfo.new(0.32, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
		{ CFrame = CFrame.lookAt(desiredCamPos, midPoint) }
	):Play()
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

	if session.ClientHeldProp and session.ClientHeldProp.Parent then
		session.ClientHeldProp:Destroy()
	end

	if sendCancelToServer and not session.IsExecutingPayoff then
		Network.FireServer("CancelNPCAction", session.NPCId)
	end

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

--[[
	Executes Stage 2 of the interactive sequence when the player completes the interactive prompt
	(e.g., presses "💥 BOOM!" or "🎮 HAND OVER PS5!").
]]
function InteractionController:OnInteractivePromptActivated()
	local session = activeSession
	if not session or session.IsExecutingPayoff then
		return
	end

	session.CurrentTaps += 1

	-- Pulse button animation on every press/tap
	interactiveActionBtn.Size = UDim2.fromOffset(390, 68)
	TweenService:Create(
		interactiveActionBtn,
		TweenInfo.new(0.14, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Size = UDim2.fromOffset(370, 62) }
	):Play()

	-- If this is a multi-tap interactive action (Saxophone solo or Mummy Wrap), check tap count
	if session.CurrentTaps < session.RequiredTaps then
		interactiveProgressLabel.Text = string.format(
			"⚡ KEEP TAPPING! (%d / %d) — Press [SPACE] or Click!",
			session.CurrentTaps,
			session.RequiredTaps
		)
		-- Jiggle held prop on each tap
		if session.ClientHeldProp then
			for _, part in ipairs(session.ClientHeldProp:GetDescendants()) do
				if part:IsA("BasePart") then
					TweenService:Create(
						part,
						TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true),
						{ CFrame = part.CFrame * CFrame.new(0, 0.45, 0) * CFrame.Angles(0, math.rad(20), 0) }
					):Play()
				end
			end
		end
		return
	end

	-- Interactive prompt satisfied! Transition to Locked Animation Payoff phase
	session.IsExecutingPayoff = true
	interactiveActionBtn.Visible = false
	interactiveCancelBtn.Visible = false

	-- Animate the player's held prop before server payoff (e.g., plunger slam or PS5 handover)
	if session.ClientHeldProp then
		local npcRoot = session.NPCModel.PrimaryPart
		for _, part in ipairs(session.ClientHeldProp:GetDescendants()) do
			if part:IsA("BasePart") then
				if session.ItemId == "ExplosiveFruitcake" and part.Name == "BoomButtonTop" then
					-- Slam the yellow BOOM plunger down!
					TweenService:Create(
						part,
						TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.In),
						{ CFrame = part.CFrame * CFrame.new(-0.45, 0, 0) }
					):Play()
				elseif session.Category == "Gift" and npcRoot then
					-- Smoothly hand the PS5 / Gift box forward toward the NPC
					TweenService:Create(
						part,
						TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
						{ CFrame = npcRoot.CFrame * CFrame.new(0, 0.8, -2.0) }
					):Play()
				end
			end
		end
	end

	if session.ItemId == "ExplosiveFruitcake" then
		interactiveHeaderLabel.Text = "💥 KA-BOOM!! FRUITCAKE DETONATED!"
		interactiveSubLabel.Text = "Direct hit! Watch them fly!"
	elseif session.ItemId == "CoalInDisguise" then
		interactiveHeaderLabel.Text = "🎮 PS5 DELIVERED! CHRISTMAS SAVED!"
		interactiveSubLabel.Text = '💬 "' .. tostring(session.ItemDef.CustomThankfulDialogue or "THANK YOU SANTA!!") .. '"'
	elseif session.Category == "Gift" then
		interactiveHeaderLabel.Text = string.format("%s %s DELIVERED!", session.ItemDef.Icon, session.ItemDef.DisplayName)
		interactiveSubLabel.Text = '💬 "' .. tostring(session.ItemDef.CustomThankfulDialogue or "HOORAY! Thank you Santa!") .. '"'
	else
		interactiveHeaderLabel.Text = string.format("%s %s UNLEASHED!", session.ItemDef.Icon, session.ItemDef.DisplayName)
		interactiveSubLabel.Text = "Naughty justice served!"
	end
	interactiveProgressLabel.Text = "🎬 Playing locked reaction animation..."

	-- Fire authoritative execution to NPCService
	Network.FireServer("ExecuteNPCAction", session.NPCId, session.Category, session.ItemId)

	-- Keep player and camera locked for the payoff animation duration, then unlock
	local duration = session.ItemDef.AnimationDuration or 1.5
	task.delay(duration, function()
		if activeSession == session then
			endInteractiveSession(false)
		end
	end)
end

--[[
	Enters Stage 1 of the Interactive Locked Action Sequence:
	Locks player movement, aligns player & camera with the NPC, spawns the staged props,
	and displays the interactive prompt button (e.g. "💥 BOOM!" or "🎮 HAND OVER PS5!").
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

	selectedNPCModel = nil
	choiceModal.Visible = false

	-- Save movement settings and lock player character in place facing the NPC
	local savedWalkSpeed = if humanoid.WalkSpeed > 0 then humanoid.WalkSpeed else 16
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
	local idealDist = 6.2
	local stagedPlayerPos = Vector3.new(npcPos.X, myRoot.Position.Y, npcPos.Z) + (flatDir * idealDist)
	myRoot.CFrame = CFrame.lookAt(stagedPlayerPos, Vector3.new(npcPos.X, myRoot.Position.Y, npcPos.Z))

	-- Spawn client held prop & focus camera
	local heldProp = createClientHeldProp(character, category, itemId, itemDef.AccentColor)
	focusCameraOnInteraction(myRoot, npcRoot)

	local requiredTaps = if itemDef.PromptType == "TapRepeatedly" then (itemDef.RequiredTaps or 3) else 1

	activeSession = {
		NPCModel = npcModel,
		NPCId = npcId,
		Category = category,
		ItemId = itemId,
		ItemDef = itemDef,
		CurrentTaps = 0,
		RequiredTaps = requiredTaps,
		IsExecutingPayoff = false,
		SavedWalkSpeed = savedWalkSpeed,
		SavedJumpPower = savedJumpPower,
		SavedAutoRotate = savedAutoRotate,
		ClientHeldProp = heldProp,
	}

	-- Populate & display Interactive Action HUD Overlay
	local npcName = tostring(npcModel:GetAttribute("NPCName") or npcModel.Name)
	interactiveHeaderLabel.Text = string.format("%s %s  ➔  %s", itemDef.Icon, string.upper(itemDef.DisplayName), npcName)
	interactiveHeaderLabel.TextColor3 = itemDef.AccentColor
	interactiveSubLabel.Text = itemDef.PromptSubText

	if requiredTaps > 1 then
		interactiveProgressLabel.Text = string.format("⚡ TAPS REQUIRED: 0 / %d  (Press [SPACE] or Click button!)", requiredTaps)
	else
		interactiveProgressLabel.Text = "⚡ Press [SPACE / E] or Click the button below to execute!"
	end

	interactiveActionBtn.Text = string.format("%s  [SPACE]", itemDef.PromptButtonText)
	interactiveActionBtn.BackgroundColor3 = itemDef.AccentColor
	interactiveActionBtn.Visible = true
	interactiveCancelBtn.Visible = true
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
	if activeSession ~= nil then
		return
	end
	if npcModel:GetAttribute("IsResolved") == true or npcModel:GetAttribute("InActionBy") ~= nil then
		return
	end

	selectedNPCModel = npcModel
	local npcName = tostring(npcModel:GetAttribute("NPCName") or npcModel.Name)
	local npcType = tostring(npcModel:GetAttribute("NPCType") or "Kid")
	local reputation = tostring(npcModel:GetAttribute("Reputation") or "Good")
	local crimeOrDeed = tostring(npcModel:GetAttribute("CrimeOrDeed") or "")

	local repBadge = if reputation == "Good" then "😇 NICE CITIZEN" else "😈 NAUGHTY TROUBLEMAKER"
	targetTitleLabel.Text = string.format("%s — %s (%s)", repBadge, npcName, npcType)
	targetTitleLabel.TextColor3 = if reputation == "Good"
		then Color3.fromRGB(110, 255, 155)
		else Color3.fromRGB(255, 110, 120)

	targetBioLabel.Text = string.format('📋 Record: "%s"  (Select an interactive Gift or Punishment below!)', crimeOrDeed)
	choiceModal.Visible = true
end

function InteractionController:BuildModalUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	modalGui = Instance.new("ScreenGui")
	modalGui.Name = "SantaSquadInteractionModal"
	modalGui.ResetOnSpawn = false
	modalGui.Parent = playerGui

	choiceModal = Instance.new("Frame")
	choiceModal.Name = "JudgmentModal"
	choiceModal.Size = UDim2.fromOffset(660, 410)
	choiceModal.AnchorPoint = Vector2.new(0.5, 0.5)
	choiceModal.Position = UDim2.fromScale(0.5, 0.52)
	choiceModal.BackgroundColor3 = Color3.fromRGB(18, 25, 42)
	choiceModal.BackgroundTransparency = 0.04
	choiceModal.Visible = false
	choiceModal.Parent = modalGui
	addCorner(choiceModal, 16)
	addStroke(choiceModal, Color3.fromRGB(255, 215, 85), 2.5)

	targetTitleLabel = Instance.new("TextLabel")
	targetTitleLabel.Size = UDim2.new(1, -24, 0, 32)
	targetTitleLabel.Position = UDim2.fromOffset(12, 10)
	targetTitleLabel.BackgroundTransparency = 1
	targetTitleLabel.Font = Enum.Font.FredokaOne
	targetTitleLabel.TextColor3 = Color3.fromRGB(255, 235, 110)
	targetTitleLabel.TextSize = 22
	targetTitleLabel.Text = "JUDGE CITIZEN"
	targetTitleLabel.Parent = choiceModal

	targetBioLabel = Instance.new("TextLabel")
	targetBioLabel.Size = UDim2.new(1, -32, 0, 36)
	targetBioLabel.Position = UDim2.fromOffset(16, 42)
	targetBioLabel.BackgroundTransparency = 1
	targetBioLabel.Font = Enum.Font.GothamMedium
	targetBioLabel.TextColor3 = Color3.fromRGB(220, 235, 255)
	targetBioLabel.TextSize = 14
	targetBioLabel.TextWrapped = true
	targetBioLabel.Text = ""
	targetBioLabel.Parent = choiceModal

	-- Left Column: DELIVER GIFT (Keys 1-4)
	local giftHeader = Instance.new("TextLabel")
	giftHeader.Size = UDim2.new(0.46, 0, 0, 26)
	giftHeader.Position = UDim2.fromOffset(18, 82)
	giftHeader.BackgroundTransparency = 1
	giftHeader.Font = Enum.Font.FredokaOne
	giftHeader.TextColor3 = Color3.fromRGB(95, 245, 145)
	giftHeader.TextSize = 18
	giftHeader.Text = "🎁 DELIVER A GIFT (Keys 1 - 4)"
	giftHeader.Parent = choiceModal

	for index, giftId in ipairs(ActionConfig.GiftOrder) do
		local def = ActionConfig.Gifts[giftId]
		local noiseIcon = if def.NoiseDelta >= 40 then "🚨" elseif def.NoiseDelta >= 20 then "🔊" else "🔉"
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.46, 0, 0, 54)
		btn.Position = UDim2.fromOffset(18, 114 + (index - 1) * 60)
		btn.BackgroundColor3 = Color3.fromRGB(32, 75, 55)
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 13
		btn.TextWrapped = true
		btn.Text = string.format(
			"[%d] %s %s  (%s +%d Noise)\n%s",
			index,
			def.Icon,
			def.DisplayName,
			noiseIcon,
			def.NoiseDelta,
			def.Description
		)
		btn.Parent = choiceModal
		addCorner(btn, 10)
		addStroke(btn, def.AccentColor, 1.5)

		btn.Activated:Connect(function()
			self:SubmitAction("Gift", giftId)
		end)
	end

	-- Right Column: UNLEASH PUNISHMENT (Keys 5-9)
	local punishHeader = Instance.new("TextLabel")
	punishHeader.Size = UDim2.new(0.46, 0, 0, 26)
	punishHeader.Position = UDim2.new(0.51, 0, 0, 82)
	punishHeader.BackgroundTransparency = 1
	punishHeader.Font = Enum.Font.FredokaOne
	punishHeader.TextColor3 = Color3.fromRGB(255, 105, 110)
	punishHeader.TextSize = 18
	punishHeader.Text = "☄️ FUNNY PUNISHMENTS (Keys 5 - 9)"
	punishHeader.Parent = choiceModal

	for index, punishId in ipairs(ActionConfig.PunishmentOrder) do
		local def = ActionConfig.Punishments[punishId]
		local keyNum = index + 4
		local noiseIcon = if def.NoiseDelta >= 40 then "🚨" elseif def.NoiseDelta >= 25 then "🔊" else "🔉"
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.46, 0, 0, 46)
		btn.Position = UDim2.new(0.51, 0, 0, 114 + (index - 1) * 50)
		btn.BackgroundColor3 = Color3.fromRGB(80, 32, 42)
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 13
		btn.TextWrapped = true
		btn.Text = string.format("[%d] %s %s  (%s +%d Noise)", keyNum, def.Icon, def.DisplayName, noiseIcon, def.NoiseDelta)
		btn.Parent = choiceModal
		addCorner(btn, 10)
		addStroke(btn, def.AccentColor, 1.5)

		btn.Activated:Connect(function()
			self:SubmitAction("Punishment", punishId)
		end)
	end

	local cancelBtn = Instance.new("TextButton")
	cancelBtn.Size = UDim2.fromOffset(160, 34)
	cancelBtn.AnchorPoint = Vector2.new(0.5, 1)
	cancelBtn.Position = UDim2.new(0.5, 0, 1, -10)
	cancelBtn.BackgroundColor3 = Color3.fromRGB(65, 75, 95)
	cancelBtn.Font = Enum.Font.FredokaOne
	cancelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	cancelBtn.TextSize = 15
	cancelBtn.Text = "Close [Tab / Esc]"
	cancelBtn.Parent = choiceModal
	addCorner(cancelBtn, 8)

	cancelBtn.Activated:Connect(function()
		selectedNPCModel = nil
		choiceModal.Visible = false
	end)

	-- Build Interactive Locked-Action Prompt Overlay (Bottom-Center)
	interactiveFrame = Instance.new("Frame")
	interactiveFrame.Name = "InteractiveActionPromptFrame"
	interactiveFrame.Size = UDim2.fromOffset(540, 195)
	interactiveFrame.AnchorPoint = Vector2.new(0.5, 1)
	interactiveFrame.Position = UDim2.new(0.5, 0, 1, -32)
	interactiveFrame.BackgroundColor3 = Color3.fromRGB(16, 22, 36)
	interactiveFrame.BackgroundTransparency = 0.05
	interactiveFrame.Visible = false
	interactiveFrame.Parent = modalGui
	addCorner(interactiveFrame, 16)
	addStroke(interactiveFrame, Color3.fromRGB(255, 215, 85), 3)

	interactiveHeaderLabel = Instance.new("TextLabel")
	interactiveHeaderLabel.Size = UDim2.new(1, -24, 0, 32)
	interactiveHeaderLabel.Position = UDim2.fromOffset(12, 10)
	interactiveHeaderLabel.BackgroundTransparency = 1
	interactiveHeaderLabel.Font = Enum.Font.FredokaOne
	interactiveHeaderLabel.TextColor3 = Color3.fromRGB(255, 225, 95)
	interactiveHeaderLabel.TextSize = 22
	interactiveHeaderLabel.Text = "INTERACTIVE ACTION"
	interactiveHeaderLabel.Parent = interactiveFrame

	interactiveSubLabel = Instance.new("TextLabel")
	interactiveSubLabel.Size = UDim2.new(1, -28, 0, 36)
	interactiveSubLabel.Position = UDim2.fromOffset(14, 42)
	interactiveSubLabel.BackgroundTransparency = 1
	interactiveSubLabel.Font = Enum.Font.GothamBold
	interactiveSubLabel.TextColor3 = Color3.fromRGB(230, 240, 255)
	interactiveSubLabel.TextSize = 15
	interactiveSubLabel.TextWrapped = true
	interactiveSubLabel.Text = ""
	interactiveSubLabel.Parent = interactiveFrame

	interactiveProgressLabel = Instance.new("TextLabel")
	interactiveProgressLabel.Size = UDim2.new(1, -24, 0, 22)
	interactiveProgressLabel.Position = UDim2.fromOffset(12, 80)
	interactiveProgressLabel.BackgroundTransparency = 1
	interactiveProgressLabel.Font = Enum.Font.GothamMedium
	interactiveProgressLabel.TextColor3 = Color3.fromRGB(255, 215, 110)
	interactiveProgressLabel.TextSize = 13
	interactiveProgressLabel.Text = ""
	interactiveProgressLabel.Parent = interactiveFrame

	interactiveActionBtn = Instance.new("TextButton")
	interactiveActionBtn.Name = "InteractiveTriggerButton"
	interactiveActionBtn.Size = UDim2.fromOffset(370, 62)
	interactiveActionBtn.AnchorPoint = Vector2.new(0.5, 0)
	interactiveActionBtn.Position = UDim2.new(0.42, 0, 0, 112)
	interactiveActionBtn.BackgroundColor3 = Color3.fromRGB(235, 55, 55)
	interactiveActionBtn.Font = Enum.Font.FredokaOne
	interactiveActionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	interactiveActionBtn.TextSize = 24
	interactiveActionBtn.Text = "💥 BOOM! [SPACE]"
	interactiveActionBtn.Parent = interactiveFrame
	addCorner(interactiveActionBtn, 12)
	addStroke(interactiveActionBtn, Color3.fromRGB(255, 255, 255), 2.5)

	interactiveActionBtn.Activated:Connect(function()
		self:OnInteractivePromptActivated()
	end)

	interactiveCancelBtn = Instance.new("TextButton")
	interactiveCancelBtn.Name = "InteractiveCancelButton"
	interactiveCancelBtn.Size = UDim2.fromOffset(88, 62)
	interactiveCancelBtn.AnchorPoint = Vector2.new(0.5, 0)
	interactiveCancelBtn.Position = UDim2.new(0.88, 0, 0, 112)
	interactiveCancelBtn.BackgroundColor3 = Color3.fromRGB(60, 70, 90)
	interactiveCancelBtn.Font = Enum.Font.GothamBold
	interactiveCancelBtn.TextColor3 = Color3.fromRGB(230, 235, 245)
	interactiveCancelBtn.TextSize = 14
	interactiveCancelBtn.Text = "Cancel\n[Tab]"
	interactiveCancelBtn.Parent = interactiveFrame
	addCorner(interactiveCancelBtn, 10)

	interactiveCancelBtn.Activated:Connect(function()
		endInteractiveSession(true)
	end)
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

	-- Keyboard hotkeys 1-4 (Gifts) & 5-9 (Punishments) while the modal is open,
	-- plus SPACE / RETURN / E to trigger the interactive action button during a locked sequence!
	local keyToGift: { [Enum.KeyCode]: Types.GiftId } = {
		[Enum.KeyCode.One] = "ClassicToyBox",
		[Enum.KeyCode.Two] = "NoisySaxophone",
		[Enum.KeyCode.Three] = "CoalInDisguise",
		[Enum.KeyCode.Four] = "OversizedTeddy",
	}
	local keyToPunish: { [Enum.KeyCode]: Types.PunishmentId } = {
		[Enum.KeyCode.Five] = "CoalLauncher",
		[Enum.KeyCode.Six] = "GiftMummyWrap",
		[Enum.KeyCode.Seven] = "MiniBlizzard",
		[Enum.KeyCode.Eight] = "EggnogSlip",
		[Enum.KeyCode.Nine] = "ExplosiveFruitcake",
	}

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		-- 1. Handle active interactive action prompt (BOOM button / PS5 handover / Sax solo taps)
		if activeSession ~= nil then
			if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace then
				if not activeSession.IsExecutingPayoff then
					endInteractiveSession(true)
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

		-- 2. Handle choice modal hotkeys (1-9)
		if not choiceModal.Visible then
			return
		end
		if input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace then
			selectedNPCModel = nil
			choiceModal.Visible = false
			return
		end
		if gameProcessed then
			return
		end

		local giftId = keyToGift[input.KeyCode]
		if giftId then
			self:SubmitAction("Gift", giftId)
			return
		end

		local punishId = keyToPunish[input.KeyCode]
		if punishId then
			self:SubmitAction("Punishment", punishId)
		end
	end)

	-- Update reaction dialogue in the active overlay when the server confirms resolution
	Network.OnClientEvent("NPCReaction", function(payload: Types.ReactionPayload)
		if activeSession and activeSession.NPCId == payload.NPCId then
			interactiveSubLabel.Text = string.format('💬 %s: "%s"', payload.NPCData.Name, payload.Evaluation.ReactionDialogue)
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
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.12 then
			return
		end
		accum = 0

		local now = os.clock()

		for model, record in pairs(trackedNPCs) do
			if not model.Parent then
				trackedNPCs[model] = nil
			else
				local isResolved = model:GetAttribute("IsResolved") == true
				local isMyActiveTarget = (activeSession ~= nil and activeSession.NPCModel == model)

				local shouldBeVisible = false
				if isResolved or isMyActiveTarget then
					shouldBeVisible = true
				else
					local hasLOS = checkPlayerLineOfSightToNPC(model)
					if hasLOS then
						record.LastSeenClock = now
						shouldBeVisible = true
						if not record.HasEverBeenSpotted then
							record.HasEverBeenSpotted = true
							record.SpottedFlashUntil = now + 1.4
						end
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
		if choiceModal.Visible and selectedNPCModel then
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
				selectedNPCModel = nil
				choiceModal.Visible = false
			end
		end
	end)
end

return InteractionController
