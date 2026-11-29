--!strict
--[[
	InteractionController.luau
	Handles client-side NPC inspection and Gift vs. Punishment decision execution:
	- Automatically attaches overhead Reputation BillboardGuis to all Neighborhood NPCs
	  (Green = NICE, Red = NAUGHTY, Purple = DISGUISED until close inspection)
	- Displays NPC Name, Type (Kid/Adult), Personality, and funny Crime or Good Deed bio
	- Hooks ProximityPrompt triggers (and keyboard shortcuts 1-9) to open the
	  "Deliver Gift vs. Unleash Punishment" choice modal and sends ExecuteNPCAction to NPCService.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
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
	HeaderLabel: TextLabel,
	BioLabel: TextLabel,
}

local DISGUISE_MAX_FLOOR_DELTA_STUDS = 7
local MODAL_MAX_FLOOR_DELTA_STUDS = 8

local InteractionController = {}
local trackedNPCs: { [Model]: TrackedNPC } = {}
local selectedNPCModel: Model? = nil

local lineOfSightParams = RaycastParams.new()
lineOfSightParams.FilterType = Enum.RaycastFilterType.Exclude
lineOfSightParams.RespectCanCollide = true
lineOfSightParams.IgnoreWater = true

local modalGui: ScreenGui
local choiceModal: Frame
local targetTitleLabel: TextLabel
local targetBioLabel: TextLabel

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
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
	Updates an NPC's overhead BillboardGui based on Reputation, Disguise distance/LOS, and Resolution status.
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

	-- Check if LocalPlayer is close enough, on the same floor, and has clear line of sight to see through a Disguise
	local revealDisguise = not isDisguised
	if isDisguised and not isResolved and LocalPlayer.Character then
		local character = LocalPlayer.Character
		local myRootInst = character:FindFirstChild("HumanoidRootPart")
		local npcRoot = model.PrimaryPart
		if myRootInst and myRootInst:IsA("BasePart") and npcRoot then
			local offset = myRootInst.Position - npcRoot.Position
			if
				offset.Magnitude <= GameConfig.DisguiseRevealDistanceStuds
				and math.abs(offset.Y) <= DISGUISE_MAX_FLOOR_DELTA_STUDS
				and hasClearLineOfSight(character, myRootInst, model, npcRoot)
			then
				revealDisguise = true
			end
		end
	end

	if isResolved then
		local reaction = tostring(model:GetAttribute("ReactionDialogue") or "Resolved!")
		local itemUsed = tostring(model:GetAttribute("ResolvedItemId") or "")
		record.HeaderLabel.Text = string.format("✅ %s (%s) • %s", npcName, npcType, itemUsed)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(45, 75, 110)
		record.BioLabel.Text = string.format('💬 "%s"', reaction)
		record.BioLabel.TextColor3 = Color3.fromRGB(255, 240, 150)
	elseif not revealDisguise then
		record.HeaderLabel.Text = string.format("🎭 %s (%s) • [??? DISGUISED]", npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(115, 60, 175)
		record.BioLabel.Text = string.format(
			"🔍 Move closer (within %d studs) to inspect their Naughty/Nice file!",
			GameConfig.DisguiseRevealDistanceStuds
		)
		record.BioLabel.TextColor3 = Color3.fromRGB(225, 195, 255)
	elseif reputation == "Good" then
		record.HeaderLabel.Text = string.format("😇 NICE [%+d] • %s (%s)", repScore, npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(35, 155, 80)
		record.BioLabel.Text = string.format("Trait: %s\nGood Deed: %s", personality, crimeOrDeed)
		record.BioLabel.TextColor3 = Color3.fromRGB(215, 255, 225)
	else
		record.HeaderLabel.Text = string.format("😈 NAUGHTY [%d] • %s (%s)", repScore, npcName, npcType)
		record.HeaderLabel.BackgroundColor3 = Color3.fromRGB(185, 40, 50)
		record.BioLabel.Text = string.format("Trait: %s\nCrime: %s", personality, crimeOrDeed)
		record.BioLabel.TextColor3 = Color3.fromRGB(255, 215, 215)
	end
end

--[[
	Attaches the overhead Naughty/Nice Reputation BillboardGui to an NPC Model.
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
	bGui.Size = UDim2.fromOffset(290, 96)
	bGui.StudsOffset = Vector3.new(0, 3.6, 0)
	bGui.MaxDistance = 42
	bGui.AlwaysOnTop = false
	bGui.Parent = npcModel

	local container = Instance.new("Frame")
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundColor3 = Color3.fromRGB(18, 24, 38)
	container.BackgroundTransparency = 0.1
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
		HeaderLabel = header,
		BioLabel = bio,
	}
	trackedNPCs[npcModel] = record
	refreshNPCBillboard(record)

	npcModel.AttributeChanged:Connect(function()
		refreshNPCBillboard(record)
	end)
end

function InteractionController:SubmitAction(category: Types.ActionCategory, itemId: Types.ActionItemId)
	local target = selectedNPCModel
	if not target then
		return
	end
	local npcId = target:GetAttribute("NPCId")
	if type(npcId) ~= "string" then
		return
	end

	selectedNPCModel = nil
	choiceModal.Visible = false
	Network.FireServer("ExecuteNPCAction", npcId, category, itemId)
end

function InteractionController:OpenChoiceModal(npcModel: Model)
	if npcModel:GetAttribute("IsResolved") == true then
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

	targetBioLabel.Text = string.format('📋 Record: "%s"  (Choose ANY Gift or Funny Punishment below!)', crimeOrDeed)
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
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.46, 0, 0, 54)
		btn.Position = UDim2.fromOffset(18, 114 + (index - 1) * 60)
		btn.BackgroundColor3 = Color3.fromRGB(32, 75, 55)
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 14
		btn.TextWrapped = true
		btn.Text = string.format("[%d] %s %s\n%s", index, def.Icon, def.DisplayName, def.Description)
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
		local btn = Instance.new("TextButton")
		btn.Size = UDim2.new(0.46, 0, 0, 46)
		btn.Position = UDim2.new(0.51, 0, 0, 114 + (index - 1) * 50)
		btn.BackgroundColor3 = Color3.fromRGB(80, 32, 42)
		btn.Font = Enum.Font.GothamBold
		btn.TextColor3 = Color3.fromRGB(255, 255, 255)
		btn.TextSize = 13
		btn.TextWrapped = true
		btn.Text = string.format("[%d] %s %s", keyNum, def.Icon, def.DisplayName)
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
end

function InteractionController:Init()
	self:BuildModalUI()

	-- Listen for ProximityPrompt activations on any Santa Squad NPC
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if player ~= LocalPlayer or prompt.Name ~= "NPCActionPrompt" then
			return
		end
		local npcModel = if prompt.Parent then prompt.Parent.Parent else nil
		if npcModel and npcModel:IsA("Model") and npcModel:GetAttribute("IsSantaSquadNPC") == true then
			self:OpenChoiceModal(npcModel)
		end
	end)

	-- Keyboard hotkeys 1-4 (Gifts) & 5-9 (Punishments) while the modal is open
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

	-- Periodic distance check to auto-reveal Disguised NPCs when player walks close
	local accum = 0
	RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.35 then
			return
		end
		accum = 0

		for model, record in pairs(trackedNPCs) do
			if not model.Parent then
				trackedNPCs[model] = nil
			else
				refreshNPCBillboard(record)
			end
		end

		-- Auto-close modal if player walks too far away or changes floors relative to the selected NPC
		if choiceModal.Visible and selectedNPCModel then
			local char = LocalPlayer.Character
			local myRootInst = if char then char:FindFirstChild("HumanoidRootPart") else nil
			local myRoot = if myRootInst and myRootInst:IsA("BasePart") then myRootInst else nil
			local npcRoot = if selectedNPCModel.Parent then selectedNPCModel.PrimaryPart else nil
			if not myRoot or not npcRoot then
				selectedNPCModel = nil
				choiceModal.Visible = false
			else
				local offset = myRoot.Position - npcRoot.Position
				if offset.Magnitude > GameConfig.InteractionRangeStuds or math.abs(offset.Y) > MODAL_MAX_FLOOR_DELTA_STUDS then
					selectedNPCModel = nil
					choiceModal.Visible = false
				end
			end
		end
	end)
end

return InteractionController
