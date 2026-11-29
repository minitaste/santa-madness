--!strict
--[[
	TutorialController.luau
	Client-side visuals and UI for the First-Time Player Interactive Tutorial:
	- Renders a floating 3D golden guidance arrow + billboard distance label above the current objective
	- Renders a glowing 3D Beam trail from the player's character to the objective target
	- Highlights the active target object (e.g., exterior Ladder, Chimney, Bedroom Door, or NPC)
	- Displays a compact right-side Tutorial Objective Card with Skip & Acknowledge buttons
	- Coordinates with UIController to spotlight the Noise Meter & 3-Strike HUD during the Noise step
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))

local UIController = require(script.Parent.UIController)

local TutorialController = {}

local tutorialGui: ScreenGui
local cardFrame: Frame
local stepBadgeLabel: TextLabel
local titleLabel: TextLabel
local descLabel: TextLabel
local hintLabel: TextLabel
local ackButton: TextButton
local skipButton: TextButton

local currentState: Types.TutorialStatePayload? = nil
local visualsFolder: Folder? = nil
local arrowModel: Model? = nil
local arrowDistanceLabel: TextLabel? = nil
local targetAnchorPart: Part? = nil
local targetAttachment: Attachment? = nil
local playerAttachment: Attachment? = nil
local guideBeam: Beam? = nil
local activeHighlight: Highlight? = nil
local renderConn: RBXScriptConnection? = nil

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

local function clearVisuals()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	if activeHighlight then
		activeHighlight:Destroy()
		activeHighlight = nil
	end
	if playerAttachment then
		playerAttachment:Destroy()
		playerAttachment = nil
	end
	if visualsFolder then
		visualsFolder:Destroy()
		visualsFolder = nil
	end
	arrowModel = nil
	arrowDistanceLabel = nil
	targetAnchorPart = nil
	targetAttachment = nil
	guideBeam = nil
end

local function getStepShortTag(stepId: Types.TutorialStepId?): string
	if stepId == "ClimbLadder" then
		return "CLIMB LADDER"
	elseif stepId == "DropChimney" then
		return "DROP CHIMNEY [E]"
	elseif stepId == "LearnNoise" then
		return "WATCH NOISE HUD"
	elseif stepId == "JudgeNiceNPC" then
		return "DELIVER GIFT [E]"
	elseif stepId == "OpenInteriorDoor" then
		return "OPEN DOOR [E]"
	elseif stepId == "JudgeNaughtyNPC" then
		return "PUNISH NAUGHTY [E]"
	end
	return "OBJECTIVE"
end

local function create3DArrowModel(parent: Instance): (Model, TextLabel)
	local model = Instance.new("Model")
	model.Name = "Tutorial3DArrow"

	local shaft = Instance.new("Part")
	shaft.Name = "Shaft"
	shaft.Size = Vector3.new(0.75, 2.4, 0.75)
	shaft.Color = Color3.fromRGB(255, 215, 55)
	shaft.Material = Enum.Material.Neon
	shaft.Anchored = true
	shaft.CanCollide = false
	shaft.CanQuery = false
	shaft.CanTouch = false
	shaft.Parent = model

	local leftWing = Instance.new("Part")
	leftWing.Name = "LeftWing"
	leftWing.Size = Vector3.new(0.75, 1.9, 0.75)
	leftWing.Color = Color3.fromRGB(255, 235, 95)
	leftWing.Material = Enum.Material.Neon
	leftWing.Anchored = true
	leftWing.CanCollide = false
	leftWing.CanQuery = false
	leftWing.CanTouch = false
	leftWing.Parent = model

	local rightWing = Instance.new("Part")
	rightWing.Name = "RightWing"
	rightWing.Size = Vector3.new(0.75, 1.9, 0.75)
	rightWing.Color = Color3.fromRGB(255, 235, 95)
	rightWing.Material = Enum.Material.Neon
	rightWing.Anchored = true
	rightWing.CanCollide = false
	rightWing.CanQuery = false
	rightWing.CanTouch = false
	rightWing.Parent = model

	-- Arrange into a crisp downward-pointing 3D arrow centered on shaft
	shaft.CFrame = CFrame.new(0, 1.2, 0)
	leftWing.CFrame = CFrame.new(-0.62, 0.15, 0) * CFrame.Angles(0, 0, math.rad(42))
	rightWing.CFrame = CFrame.new(0.62, 0.15, 0) * CFrame.Angles(0, 0, math.rad(-42))

	model.PrimaryPart = shaft

	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 220, 80)
	light.Brightness = 1.6
	light.Range = 14
	light.Parent = shaft

	local billboard = Instance.new("BillboardGui")
	billboard.Name = "WaypointTag"
	billboard.Size = UDim2.fromOffset(180, 34)
	billboard.StudsOffset = Vector3.new(0, 3.2, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 260
	billboard.Adornee = shaft
	billboard.Parent = shaft

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(22, 30, 48)
	label.BackgroundTransparency = 0.12
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Color3.fromRGB(255, 230, 90)
	label.TextSize = 14
	label.Text = "▼ OBJECTIVE"
	label.Parent = billboard
	addCorner(label, 8)
	addStroke(label, Color3.fromRGB(255, 210, 65), 2)

	model.Parent = parent
	return model, label
end

local function setupGuidanceVisuals(state: Types.TutorialStatePayload)
	clearVisuals()

	if not state.IsActive or not state.TargetPosition then
		return
	end

	local targetPos = state.TargetPosition
	local folder = Instance.new("Folder")
	folder.Name = "TutorialGuidanceVisuals"
	folder.Parent = Workspace
	visualsFolder = folder

	local arrow, distLabel = create3DArrowModel(folder)
	arrowModel = arrow
	arrowDistanceLabel = distLabel

	-- Invisible target anchor for the glowing guidance Beam
	local anchor = Instance.new("Part")
	anchor.Name = "TutorialBeamTarget"
	anchor.Size = Vector3.new(0.5, 0.5, 0.5)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.CFrame = CFrame.new(targetPos)
	anchor.Parent = folder
	targetAnchorPart = anchor

	local tAtt = Instance.new("Attachment")
	tAtt.Name = "TutorialTargetAttachment"
	tAtt.Parent = anchor
	targetAttachment = tAtt

	local beam = Instance.new("Beam")
	beam.Name = "TutorialPathBeam"
	beam.Attachment1 = tAtt
	beam.Width0 = 0.45
	beam.Width1 = 0.85
	beam.LightEmission = 1
	beam.FaceCamera = true
	beam.Segments = 16
	beam.CurveSize0 = 2.0
	beam.CurveSize1 = 2.0
	beam.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(95, 225, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 215, 65)),
	})
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.85, 0.1),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	beam.Parent = folder
	guideBeam = beam

	-- Optional golden highlight on the target instance (ladder, chimney, door, or NPC)
	if state.TargetInstance and state.TargetInstance.Parent then
		local hl = Instance.new("Highlight")
		hl.Name = "TutorialTargetHighlight"
		hl.Adornee = state.TargetInstance
		hl.FillColor = Color3.fromRGB(255, 215, 70)
		hl.FillTransparency = 0.72
		hl.OutlineColor = Color3.fromRGB(255, 240, 120)
		hl.OutlineTransparency = 0.1
		hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		hl.Parent = folder
		activeHighlight = hl
	end

	local shortTag = getStepShortTag(state.StepId)

	renderConn = RunService.RenderStepped:Connect(function()
		if not arrowModel or not arrowModel.Parent then
			return
		end

		-- Resolve live target position if TargetInstance is still present
		local livePos = targetPos
		if state.TargetInstance and state.TargetInstance.Parent then
			if state.TargetInstance:IsA("BasePart") then
				livePos = state.TargetInstance.Position + Vector3.new(0, 2.0, 0)
			elseif state.TargetInstance:IsA("Model") then
				local p = if state.TargetInstance.PrimaryPart
					then state.TargetInstance.PrimaryPart.Position
					else state.TargetInstance:GetPivot().Position
				livePos = p + Vector3.new(0, 3.0, 0)
			end
		end

		local now = os.clock()
		local bobY = math.sin(now * 4.2) * 0.65
		local spinAngle = (now * 1.8) % (math.pi * 2)
		local arrowCF = CFrame.new(livePos + Vector3.new(0, 3.4 + bobY, 0)) * CFrame.Angles(0, spinAngle, 0)
		arrowModel:PivotTo(arrowCF)

		if targetAnchorPart and targetAnchorPart.Parent then
			targetAnchorPart.CFrame = CFrame.new(livePos)
		end

		-- Attach Beam start to LocalPlayer's HumanoidRootPart
		local char = LocalPlayer.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if hrp and guideBeam then
			if not playerAttachment or playerAttachment.Parent ~= hrp then
				if playerAttachment then
					playerAttachment:Destroy()
				end
				local pAtt = Instance.new("Attachment")
				pAtt.Name = "TutorialPlayerBeamAttachment"
				pAtt.Position = Vector3.new(0, 0.5, 0)
				pAtt.Parent = hrp
				playerAttachment = pAtt
				guideBeam.Attachment0 = pAtt
			end

			local dist = math.floor((hrp.Position - livePos).Magnitude + 0.5)
			guideBeam.Enabled = dist > 5
			if arrowDistanceLabel then
				arrowDistanceLabel.Text = string.format("▼ %s (%dm)", shortTag, dist)
			end
		elseif arrowDistanceLabel then
			arrowDistanceLabel.Text = "▼ " .. shortTag
		end
	end)
end

function TutorialController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	tutorialGui = Instance.new("ScreenGui")
	tutorialGui.Name = "SantaSquadTutorialUI"
	tutorialGui.ResetOnSpawn = false
	tutorialGui.IgnoreGuiInset = true
	tutorialGui.DisplayOrder = 15
	tutorialGui.Parent = playerGui

	cardFrame = Instance.new("Frame")
	cardFrame.Name = "TutorialObjectiveCard"
	cardFrame.Size = UDim2.fromOffset(330, 236)
	cardFrame.AnchorPoint = Vector2.new(1, 0)
	cardFrame.Position = UDim2.new(1, -18, 0, 128)
	cardFrame.BackgroundColor3 = Color3.fromRGB(18, 26, 44)
	cardFrame.BackgroundTransparency = 0.06
	cardFrame.Visible = false
	cardFrame.Parent = tutorialGui
	addCorner(cardFrame, 14)
	addStroke(cardFrame, Color3.fromRGB(255, 210, 70), 2.5)

	stepBadgeLabel = Instance.new("TextLabel")
	stepBadgeLabel.Size = UDim2.new(1, -24, 0, 24)
	stepBadgeLabel.Position = UDim2.fromOffset(12, 10)
	stepBadgeLabel.BackgroundColor3 = Color3.fromRGB(36, 52, 82)
	stepBadgeLabel.Font = Enum.Font.GothamBold
	stepBadgeLabel.TextColor3 = Color3.fromRGB(255, 225, 95)
	stepBadgeLabel.TextSize = 12
	stepBadgeLabel.Text = "🎓 ELF TRAINING • STEP 1 / 6"
	stepBadgeLabel.Parent = cardFrame
	addCorner(stepBadgeLabel, 6)

	titleLabel = Instance.new("TextLabel")
	titleLabel.Size = UDim2.new(1, -24, 0, 26)
	titleLabel.Position = UDim2.fromOffset(12, 40)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.FredokaOne
	titleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	titleLabel.TextSize = 19
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Text = "🏠 Multiple Ways Inside!"
	titleLabel.Parent = cardFrame

	descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, -24, 0, 74)
	descLabel.Position = UDim2.fromOffset(12, 68)
	descLabel.BackgroundTransparency = 1
	descLabel.Font = Enum.Font.GothamMedium
	descLabel.TextColor3 = Color3.fromRGB(220, 235, 255)
	descLabel.TextSize = 13
	descLabel.TextWrapped = true
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.TextYAlignment = Enum.TextYAlignment.Top
	descLabel.Text = ""
	descLabel.Parent = cardFrame

	hintLabel = Instance.new("TextLabel")
	hintLabel.Size = UDim2.new(1, -24, 0, 34)
	hintLabel.Position = UDim2.fromOffset(12, 146)
	hintLabel.BackgroundColor3 = Color3.fromRGB(30, 44, 68)
	hintLabel.Font = Enum.Font.GothamBold
	hintLabel.TextColor3 = Color3.fromRGB(130, 240, 175)
	hintLabel.TextSize = 12
	hintLabel.TextWrapped = true
	hintLabel.Text = ""
	hintLabel.Parent = cardFrame
	addCorner(hintLabel, 8)

	ackButton = Instance.new("TextButton")
	ackButton.Size = UDim2.new(0.52, -16, 0, 36)
	ackButton.Position = UDim2.new(0, 12, 1, -46)
	ackButton.BackgroundColor3 = Color3.fromRGB(50, 180, 105)
	ackButton.Font = Enum.Font.FredokaOne
	ackButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	ackButton.TextSize = 15
	ackButton.Text = "✅ Got It! →"
	ackButton.Visible = false
	ackButton.Parent = cardFrame
	addCorner(ackButton, 8)

	ackButton.Activated:Connect(function()
		Network.FireServer("TutorialAction", "AcknowledgeStep")
	end)

	skipButton = Instance.new("TextButton")
	skipButton.Size = UDim2.new(0.46, -12, 0, 36)
	skipButton.Position = UDim2.new(0.54, 0, 1, -46)
	skipButton.BackgroundColor3 = Color3.fromRGB(155, 55, 65)
	skipButton.Font = Enum.Font.FredokaOne
	skipButton.TextColor3 = Color3.fromRGB(255, 255, 255)
	skipButton.TextSize = 14
	skipButton.Text = "Skip Tutorial ⏭️"
	skipButton.Parent = cardFrame
	addCorner(skipButton, 8)

	skipButton.Activated:Connect(function()
		Network.FireServer("TutorialAction", "Skip")
	end)
end

function TutorialController:ApplyState(state: Types.TutorialStatePayload)
	currentState = state

	if not state.IsActive then
		cardFrame.Visible = false
		clearVisuals()
		UIController:SetNoiseHudHighlight(false)
		return
	end

	cardFrame.Visible = true
	stepBadgeLabel.Text = string.format("🎓 ELF TRAINING • STEP %d / %d", state.StepIndex, state.TotalSteps)
	titleLabel.Text = state.Title
	descLabel.Text = state.Description

	if state.Hint and state.Hint ~= "" then
		hintLabel.Text = "💡 " .. state.Hint
		hintLabel.Visible = true
	else
		hintLabel.Visible = false
	end

	local isCompleted = (state.StepId == "Completed")
	ackButton.Visible = state.ShowAcknowledgeButton and not isCompleted
	skipButton.Visible = not isCompleted

	if ackButton.Visible then
		skipButton.Size = UDim2.new(0.46, -12, 0, 36)
		skipButton.Position = UDim2.new(0.54, 0, 1, -46)
	else
		skipButton.Size = UDim2.new(1, -24, 0, 36)
		skipButton.Position = UDim2.new(0, 12, 1, -46)
	end

	UIController:SetNoiseHudHighlight(state.HighlightNoiseHUD)
	setupGuidanceVisuals(state)
end

function TutorialController:Init()
	self:BuildUI()

	Network.OnClientEvent("TutorialStateUpdated", function(payload: Types.TutorialStatePayload)
		self:ApplyState(payload)
	end)
end

function TutorialController:Start()
	Network.FireServer("TutorialAction", "RequestSync")
end

return TutorialController
