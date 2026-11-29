--!strict
--[[
	LobbyAmbientController.luau
	Lightweight client-only ambient animation controller for the North Pole Lobby Hub:
	- Orbits the miniature LobbyToyTrain smoothly around the Grand Christmas Tree
	- Slowly rotates the Grand Tree's 3D NorthStarTopper
	- Gently shimmers and drifts the Northern Lights (Aurora Borealis) ribbons
	- Softly twinkles tagged Christmas tree & garland bulbs
	- Adds a subtle idle breathing bob to Quartermaster Barnaby's head & hat
	Automatically pauses whenever the player is inside an active match.
]]

local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local UIController = require(script.Parent.UIController)

type AuroraEntry = {
	Part: BasePart,
	BaseCFrame: CFrame,
	Phase: number,
}

type TwinkleEntry = {
	Part: BasePart,
	Phase: number,
}

type BobPartEntry = {
	Part: BasePart,
	BaseCFrame: CFrame,
}

local LobbyAmbientController = {}

local activeLobby: Model? = nil
local toyTrain: Model? = nil
local trainCenter: Vector3 = Vector3.zero
local trainRadius: number = 11.4
local trainAngle: number = 0

local northStar: Model? = nil
local starBasePivot: CFrame = CFrame.identity

local auroraRibbons: { AuroraEntry } = {}
local twinkleBulbs: { TwinkleEntry } = {}
local barnabyBobParts: { BobPartEntry } = {}

local elapsed: number = 0
local heartbeatConn: RBXScriptConnection? = nil

local function clearCache()
	activeLobby = nil
	toyTrain = nil
	northStar = nil
	table.clear(auroraRibbons)
	table.clear(twinkleBulbs)
	table.clear(barnabyBobParts)
end

local function scanLobby(lobby: Model)
	clearCache()
	activeLobby = lobby

	-- 1. Find Grand Tree animated sub-models
	local grandTree = lobby:FindFirstChild("GrandChristmasTree")
	if grandTree then
		local foundTrain = grandTree:FindFirstChild("LobbyToyTrain")
		if foundTrain and foundTrain:IsA("Model") then
			toyTrain = foundTrain
			local centerAttr = foundTrain:GetAttribute("OrbitCenter")
			local radiusAttr = foundTrain:GetAttribute("OrbitRadius")
			if typeof(centerAttr) == "Vector3" then
				trainCenter = centerAttr
			end
			if type(radiusAttr) == "number" then
				trainRadius = radiusAttr
			end
		end

		local foundStar = grandTree:FindFirstChild("NorthStarTopper")
		if foundStar and foundStar:IsA("Model") then
			northStar = foundStar
			starBasePivot = foundStar:GetPivot()
		end
	end

	-- 2. Collect Aurora Ribbons & Twinkle Bulbs
	for _, desc in ipairs(lobby:GetDescendants()) do
		if desc:IsA("BasePart") then
			if desc:GetAttribute("LobbyAurora") == true then
				local idxAttr = desc:GetAttribute("AuroraIndex")
				local idx = if type(idxAttr) == "number" then idxAttr else #auroraRibbons + 1
				table.insert(auroraRibbons, {
					Part = desc,
					BaseCFrame = desc.CFrame,
					Phase = idx * 0.85,
				})
			elseif desc:GetAttribute("LobbyTwinkle") == true then
				local phaseAttr = desc:GetAttribute("TwinklePhase")
				local phase = if type(phaseAttr) == "number" then phaseAttr else #twinkleBulbs * 0.5
				table.insert(twinkleBulbs, {
					Part = desc,
					Phase = phase,
				})
			end
		end
	end

	-- 3. Collect Quartermaster Barnaby head/hat parts for gentle idle bob (keep HumanoidRootPart stationary)
	local shop = lobby:FindFirstChild("NorthPoleCandyCaneShop")
	local barnaby = if shop then shop:FindFirstChild("QuartermasterBarnaby") else nil
	if barnaby then
		local bobNames = {
			Head = true,
			ElfEye = true,
			ElfEar = true,
			ElfHatBrim = true,
			ElfHat = true,
			ElfHatPom = true,
		}
		for _, child in ipairs(barnaby:GetChildren()) do
			if child:IsA("BasePart") and bobNames[child.Name] then
				table.insert(barnabyBobParts, {
					Part = child,
					BaseCFrame = child.CFrame,
				})
			end
		end
	end
end

local function stepAnimations(dt: number)
	if UIController:IsPlayerInActiveMatch() then
		return
	end

	local lobby = activeLobby
	if not lobby or not lobby.Parent then
		local found = Workspace:FindFirstChild("SantaSquadLobby")
		if found and found:IsA("Model") then
			scanLobby(found)
		end
		return
	end

	elapsed += dt

	-- 1. Orbit Miniature Toy Train smoothly around the Grand Tree
	if toyTrain and toyTrain.Parent then
		trainAngle += dt * 0.42
		local nextAngle = trainAngle + 0.08
		local pos = trainCenter + Vector3.new(math.cos(trainAngle) * trainRadius, 0.9, math.sin(trainAngle) * trainRadius)
		local lookPos = trainCenter + Vector3.new(math.cos(nextAngle) * trainRadius, 0.9, math.sin(nextAngle) * trainRadius)
		toyTrain:PivotTo(CFrame.lookAt(pos, lookPos))
	end

	-- 2. Slowly rotate North Star Topper
	if northStar and northStar.Parent then
		northStar:PivotTo(starBasePivot * CFrame.Angles(0, elapsed * 0.55, 0))
	end

	-- 3. Shimmer & gently drift Aurora Borealis ribbons
	for _, entry in ipairs(auroraRibbons) do
		if entry.Part.Parent then
			local wave = math.sin(elapsed * 0.55 + entry.Phase)
			entry.Part.CFrame = entry.BaseCFrame * CFrame.new(0, wave * 2.2, 0)
			entry.Part.Transparency = 0.72 + math.sin(elapsed * 0.8 + entry.Phase * 1.3) * 0.09
		end
	end

	-- 4. Soft twinkle pulse on tree & garland bulbs
	for _, entry in ipairs(twinkleBulbs) do
		if entry.Part.Parent then
			local pulse = 0.5 + 0.5 * math.sin(elapsed * 2.6 + entry.Phase)
			entry.Part.Transparency = 0.02 + pulse * 0.34
		end
	end

	-- 5. Subtle idle breathing bob on Quartermaster Barnaby
	if #barnabyBobParts > 0 then
		local bobY = math.sin(elapsed * 2.2) * 0.09
		for _, entry in ipairs(barnabyBobParts) do
			if entry.Part.Parent then
				entry.Part.CFrame = entry.BaseCFrame * CFrame.new(0, bobY, 0)
			end
		end
	end
end

function LobbyAmbientController:Init()
	Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "SantaSquadLobby" and child:IsA("Model") then
			-- Wait a short beat for replicated descendants to finish arriving
			task.delay(0.5, function()
				if child.Parent then
					scanLobby(child)
				end
			end)
		end
	end)
end

function LobbyAmbientController:Start()
	local existing = Workspace:FindFirstChild("SantaSquadLobby")
	if existing and existing:IsA("Model") then
		scanLobby(existing)
	end

	if heartbeatConn then
		heartbeatConn:Disconnect()
	end
	heartbeatConn = RunService.Heartbeat:Connect(stepAnimations)
end

return LobbyAmbientController
