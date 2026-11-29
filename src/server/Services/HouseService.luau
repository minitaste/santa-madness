--!strict
--[[
	HouseService.luau
	Server-authoritative controller for interactive house features during active rounds:
	- Working hinged front and interior doors with smooth CFrame pivot tweening & anti-wedge collision
	- Rooftop Chimney Drop-In teleports to Living Room fireplaces with festive soot/sparkle bursts
	- Clean per-match teardown of connections, active tweens, and temporary CFrameValues
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local DataService = require(script.Parent.DataService)

local DOOR_MAX_DISTANCE = 14
local DOOR_DEBOUNCE_SECONDS = 0.4
local DOOR_DEFAULT_OPEN_ANGLE = 95
local DOOR_TWEEN_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local CHIMNEY_MAX_DISTANCE = 14
local CHIMNEY_COOLDOWN_SECONDS = 1.5
local CHIMNEY_BURST_LIFETIME = 2.0

type DoorRuntime = {
	Model: Model,
	Panel: BasePart,
	Prompt: ProximityPrompt,
	ClosedCFrame: CFrame,
	OpenAngle: number,
	LastToggleTime: number,
	CFrameValue: CFrameValue,
	ActiveTween: Tween?,
	CompletedConnection: RBXScriptConnection?,
}

type MatchHouseRuntime = {
	Connections: { RBXScriptConnection },
	Doors: { DoorRuntime },
	ChimneyCooldowns: { [number]: number },
}

export type OnHouseNoiseCallback = (
	matchId: string,
	player: Player,
	noiseDelta: number,
	reason: string
) -> ()

export type OnHouseActionCallback = (
	matchId: string,
	player: Player,
	actionKind: "DoorOpened" | "ChimneyDropped",
	targetName: string
) -> ()

local HouseService = {}
local matchRuntimes: { [string]: MatchHouseRuntime } = {}
local onHouseNoiseCallback: OnHouseNoiseCallback? = nil
local onHouseActionCallback: OnHouseActionCallback? = nil

function HouseService:SetOnHouseNoiseCallback(callback: OnHouseNoiseCallback)
	onHouseNoiseCallback = callback
end

function HouseService:SetOnHouseActionCallback(callback: OnHouseActionCallback)
	onHouseActionCallback = callback
end

local function getPlayerCharacterParts(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not hrp or not hrp:IsA("BasePart") then
		return nil, humanoid
	end
	return hrp, humanoid
end

local function emitChimneyLandingBurst(landingCFrame: CFrame)
	local effectPart = Instance.new("Part")
	effectPart.Name = "ChimneyDropBurst"
	effectPart.Size = Vector3.new(2, 2, 2)
	effectPart.Transparency = 1
	effectPart.Anchored = true
	effectPart.CanCollide = false
	effectPart.CanQuery = false
	effectPart.CanTouch = false
	effectPart.CFrame = landingCFrame
	effectPart.Parent = Workspace

	local soot = Instance.new("ParticleEmitter")
	soot.Name = "ChimneySoot"
	soot.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(50, 50, 56)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(115, 115, 125)),
	})
	soot.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.4),
		NumberSequenceKeypoint.new(1, 0),
	})
	soot.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	soot.Lifetime = NumberRange.new(0.45, 0.9)
	soot.Speed = NumberRange.new(5, 12)
	soot.SpreadAngle = Vector2.new(180, 180)
	soot.Rate = 0
	soot.Parent = effectPart
	soot:Emit(28)

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "FestiveSparkles"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 225, 95)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 95, 95)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 250, 215)),
	})
	sparkles.LightEmission = 0.8
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Lifetime = NumberRange.new(0.5, 1.1)
	sparkles.Speed = NumberRange.new(8, 16)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Rate = 0
	sparkles.Parent = effectPart
	sparkles:Emit(32)

	Debris:AddItem(effectPart, CHIMNEY_BURST_LIFETIME)
end

local function wireHouseDoor(matchId: string, runtime: MatchHouseRuntime, doorModel: Model)
	local promptInst = doorModel:FindFirstChild("DoorPrompt", true)
	local panelInst = doorModel:FindFirstChild("DoorPanel", true)
	if not promptInst or not promptInst:IsA("ProximityPrompt") then
		return
	end
	if not panelInst or not panelInst:IsA("BasePart") then
		return
	end

	local doorPrompt = promptInst :: ProximityPrompt
	local doorPanel = panelInst :: BasePart

	local openAngleAttr = doorModel:GetAttribute("OpenAngle")
	local openAngle = if type(openAngleAttr) == "number" then openAngleAttr else DOOR_DEFAULT_OPEN_ANGLE
	local closedCF = doorModel:GetPivot()

	local cfValue = Instance.new("CFrameValue")
	cfValue.Name = "DoorPivotValue"
	cfValue.Value = closedCF

	local changedConn = cfValue.Changed:Connect(function(newCF: CFrame)
		if doorModel.Parent then
			doorModel:PivotTo(newCF)
		end
	end)
	table.insert(runtime.Connections, changedConn)

	local doorRuntime: DoorRuntime = {
		Model = doorModel,
		Panel = doorPanel,
		Prompt = doorPrompt,
		ClosedCFrame = closedCF,
		OpenAngle = openAngle,
		LastToggleTime = 0,
		CFrameValue = cfValue,
		ActiveTween = nil,
		CompletedConnection = nil,
	}
	table.insert(runtime.Doors, doorRuntime)

	local triggeredConn = doorPrompt.Triggered:Connect(function(player: Player)
		if not doorModel.Parent or not doorPanel.Parent then
			return
		end

		local hrp = getPlayerCharacterParts(player)
		if not hrp then
			return
		end

		if (hrp.Position - doorPanel.Position).Magnitude > DOOR_MAX_DISTANCE then
			return
		end

		local now = os.clock()
		if now - doorRuntime.LastToggleTime < DOOR_DEBOUNCE_SECONDS then
			return
		end
		doorRuntime.LastToggleTime = now

		local currentlyOpen = doorModel:GetAttribute("IsOpen") == true
		local nextOpen = not currentlyOpen
		doorModel:SetAttribute("IsOpen", nextOpen)
		doorPrompt.ActionText = if nextOpen then "Close" else "Open"

		-- Always disable collision while swinging/open so players never get wedged
		doorPanel.CanCollide = false

		if doorRuntime.CompletedConnection then
			doorRuntime.CompletedConnection:Disconnect()
			doorRuntime.CompletedConnection = nil
		end
		if doorRuntime.ActiveTween then
			doorRuntime.ActiveTween:Cancel()
			doorRuntime.ActiveTween = nil
		end

		local targetCF = if nextOpen
			then doorRuntime.ClosedCFrame * CFrame.Angles(0, math.rad(doorRuntime.OpenAngle), 0)
			else doorRuntime.ClosedCFrame

		local tween = TweenService:Create(doorRuntime.CFrameValue, DOOR_TWEEN_INFO, { Value = targetCF })
		doorRuntime.ActiveTween = tween

		doorRuntime.CompletedConnection = tween.Completed:Connect(function(playbackState: Enum.PlaybackState)
			if doorRuntime.ActiveTween == tween then
				doorRuntime.ActiveTween = nil
			end
			if doorRuntime.CompletedConnection then
				doorRuntime.CompletedConnection:Disconnect()
				doorRuntime.CompletedConnection = nil
			end

			if
				not nextOpen
				and playbackState == Enum.PlaybackState.Completed
				and doorModel.Parent
				and doorPanel.Parent
				and doorModel:GetAttribute("IsOpen") ~= true
			then
				doorPanel.CanCollide = true
			end
		end)

		tween:Play()

		if onHouseNoiseCallback then
			local actionVerb = if nextOpen then "creaked open a door" else "slammed a door shut"
			local doorNoise = GameConfig.Noise.DoorToggleNoise
			if DataService:HasEquippedPerk(player, "SoftSnowSlippers") then
				doorNoise = math.max(1, math.floor(doorNoise * 0.5))
			end
			onHouseNoiseCallback(
				matchId,
				player,
				doorNoise,
				string.format("🚪 %s %s", player.DisplayName, actionVerb)
			)
		end

		if nextOpen and onHouseActionCallback then
			onHouseActionCallback(matchId, player, "DoorOpened", doorModel.Name)
		end
	end)
	table.insert(runtime.Connections, triggeredConn)
end

local function wireChimneyDrop(matchId: string, runtime: MatchHouseRuntime, house: Types.BuiltHouse)
	local chimneyEntryPart = house.ChimneyEntryPart
	local landingCFrame = house.FireplaceLandingCFrame
	if not chimneyEntryPart or not landingCFrame then
		return
	end

	local promptInst = chimneyEntryPart:FindFirstChild("ChimneyDropPrompt", true)
	if not promptInst or not promptInst:IsA("ProximityPrompt") then
		return
	end
	local chimneyPrompt = promptInst :: ProximityPrompt

	local triggeredConn = chimneyPrompt.Triggered:Connect(function(player: Player)
		if not chimneyEntryPart.Parent then
			return
		end

		local hrp, humanoid = getPlayerCharacterParts(player)
		if not hrp or not humanoid or humanoid.Health <= 0 then
			return
		end

		if (hrp.Position - chimneyEntryPart.Position).Magnitude > CHIMNEY_MAX_DISTANCE then
			return
		end

		local now = os.clock()
		local lastDrop = runtime.ChimneyCooldowns[player.UserId]
		if lastDrop and (now - lastDrop) < CHIMNEY_COOLDOWN_SECONDS then
			return
		end
		runtime.ChimneyCooldowns[player.UserId] = now

		humanoid.Sit = false
		hrp.CFrame = landingCFrame
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero

		emitChimneyLandingBurst(landingCFrame)

		if onHouseNoiseCallback then
			local chimneyNoise = GameConfig.Noise.ChimneyDropNoise
			if DataService:HasEquippedPerk(player, "SoftSnowSlippers") then
				chimneyNoise = math.max(1, math.floor(chimneyNoise * 0.5))
			end
			onHouseNoiseCallback(
				matchId,
				player,
				chimneyNoise,
				string.format("🧱 %s thudded down a chimney!", player.DisplayName)
			)
		end

		if onHouseActionCallback then
			onHouseActionCallback(matchId, player, "ChimneyDropped", chimneyEntryPart.Name)
		end
	end)
	table.insert(runtime.Connections, triggeredConn)
end

--[[
	Registers all interactive doors and chimneys for a match's houses.
]]
function HouseService:RegisterMatchHouses(matchId: string, houses: { Types.BuiltHouse })
	self:CleanupMatch(matchId)

	local runtime: MatchHouseRuntime = {
		Connections = {},
		Doors = {},
		ChimneyCooldowns = {},
	}
	matchRuntimes[matchId] = runtime

	for _, house in ipairs(houses) do
		if house.DoorModels then
			for _, doorModel in ipairs(house.DoorModels) do
				wireHouseDoor(matchId, runtime, doorModel)
			end
		end

		wireChimneyDrop(matchId, runtime, house)
	end
end

--[[
	Disconnects all house prompt/tween connections, cancels active tweens,
	destroys temporary CFrameValues, and clears runtime state for a match.
]]
function HouseService:CleanupMatch(matchId: string)
	local runtime = matchRuntimes[matchId]
	if not runtime then
		return
	end

	for _, conn in ipairs(runtime.Connections) do
		conn:Disconnect()
	end

	for _, doorRuntime in ipairs(runtime.Doors) do
		if doorRuntime.CompletedConnection then
			doorRuntime.CompletedConnection:Disconnect()
			doorRuntime.CompletedConnection = nil
		end
		if doorRuntime.ActiveTween then
			doorRuntime.ActiveTween:Cancel()
			doorRuntime.ActiveTween = nil
		end
		doorRuntime.CFrameValue:Destroy()
	end

	table.clear(runtime.ChimneyCooldowns)
	matchRuntimes[matchId] = nil
end

function HouseService:Init() end

function HouseService:Start() end

return HouseService
