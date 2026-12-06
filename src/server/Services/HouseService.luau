--!strict
--[[
	HouseService.luau
	Server-authoritative controller for interactive house features during active rounds:
	- Working hinged front and interior doors with smooth CFrame pivot tweening & anti-wedge collision
	- Rooftop Chimney Drop-In teleports to Living Room fireplaces with festive soot/sparkle bursts
	- Clean per-match teardown of connections, active tweens, and temporary CFrameValues
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local DataService = require(script.Parent.DataService)

local DOOR_MAX_DISTANCE = 14
local DOOR_DEBOUNCE_SECONDS = 0.4
local DOOR_DEFAULT_OPEN_ANGLE = 95
local DOOR_TWEEN_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local LOCKPICK_PIN_COUNT = 3
local LOCKPICK_BASE_SPEED = 1.15
local LOCKPICK_SWEET_SPOT = 0.24
local LOCKPICK_TIMEOUT_SECONDS = 25

local CHIMNEY_MAX_DISTANCE = 14
local CHIMNEY_COOLDOWN_SECONDS = 1.5
local CHIMNEY_BURST_LIFETIME = 2.0

type DoorRuntime = {
	DoorId: string,
	Model: Model,
	Panel: BasePart,
	Prompt: ProximityPrompt,
	ClosedCFrame: CFrame,
	OpenAngle: number,
	LastToggleTime: number,
	CFrameValue: CFrameValue,
	ActiveTween: Tween?,
	CompletedConnection: RBXScriptConnection?,
	ActiveLockpickerUserId: number?,
	LockpickStartedAt: number,
}

type MatchHouseRuntime = {
	Connections: { RBXScriptConnection },
	Doors: { DoorRuntime },
	DoorsById: { [string]: DoorRuntime },
	ChimneyCooldowns: { [number]: number },
}

type ActiveLockpickSession = {
	MatchId: string,
	DoorId: string,
	StartedAt: number,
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
	actionKind: "DoorOpened" | "ChimneyDropped" | "FireplaceEscaped",
	targetName: string
) -> ()

local HouseService = {}
local matchRuntimes: { [string]: MatchHouseRuntime } = {}
local activeLockpicksByUserId: { [number]: ActiveLockpickSession } = {}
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

local function emitLockRattleSparks(panel: BasePart)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "LockpickMissSparks"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 95), Color3.fromRGB(255, 95, 55))
	sparks.LightEmission = 0.9
	sparks.Size = NumberSequence.new(0.4, 0)
	sparks.Lifetime = NumberRange.new(0.2, 0.45)
	sparks.Speed = NumberRange.new(6, 14)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Rate = 0
	sparks.Parent = panel
	sparks:Emit(18)
	Debris:AddItem(sparks, 0.7)
end

local function toggleDoorState(matchId: string, doorRuntime: DoorRuntime, player: Player, forceOpen: boolean?)
	local doorModel = doorRuntime.Model
	local doorPanel = doorRuntime.Panel
	local doorPrompt = doorRuntime.Prompt
	if not doorModel.Parent or not doorPanel.Parent then
		return
	end

	local currentlyOpen = doorModel:GetAttribute("IsOpen") == true
	local nextOpen = if forceOpen ~= nil then forceOpen else not currentlyOpen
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
		local slippersLevel = DataService:GetPerkLevel(player, "SoftSnowSlippers")
		if slippersLevel > 0 then
			local levelData = ShopConfig.GetPerkLevelData("SoftSnowSlippers", slippersLevel)
			local mult = if levelData and levelData.DoorChimneyNoiseMultiplier
				then levelData.DoorChimneyNoiseMultiplier
				else 0.75
			doorNoise = math.max(1, math.floor(doorNoise * mult))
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
end

local function wireHouseDoor(
	matchId: string,
	houseId: string,
	doorIndex: number,
	runtime: MatchHouseRuntime,
	doorModel: Model
)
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
	local doorId = string.format("%s_%s_%d", matchId, houseId, doorIndex)
	doorModel:SetAttribute("DoorId", doorId)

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
		DoorId = doorId,
		Model = doorModel,
		Panel = doorPanel,
		Prompt = doorPrompt,
		ClosedCFrame = closedCF,
		OpenAngle = openAngle,
		LastToggleTime = 0,
		CFrameValue = cfValue,
		ActiveTween = nil,
		CompletedConnection = nil,
		ActiveLockpickerUserId = nil,
		LockpickStartedAt = 0,
	}
	table.insert(runtime.Doors, doorRuntime)
	runtime.DoorsById[doorId] = doorRuntime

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

		-- Locked Front Doors require the 3-pin lockpick minigame when approached from outside
		local isFrontDoor = doorModel:GetAttribute("IsFrontDoor") == true
		local isUnlocked = doorModel:GetAttribute("IsUnlocked") == true
		if isFrontDoor and not isUnlocked then
			local localPos = doorRuntime.ClosedCFrame:PointToObjectSpace(hrp.Position)
			local isOutside = localPos.Z < 0
			if not isOutside then
				-- Opening from inside unlatches the deadbolt immediately
				doorModel:SetAttribute("IsUnlocked", true)
				doorPrompt.ObjectText = "Front Door"
				toggleDoorState(matchId, doorRuntime, player, true)
				return
			end

			-- Prevent two players from simultaneously picking the same lock
			if
				doorRuntime.ActiveLockpickerUserId
				and doorRuntime.ActiveLockpickerUserId ~= player.UserId
				and (now - doorRuntime.LockpickStartedAt) < LOCKPICK_TIMEOUT_SECONDS
			then
				return
			end

			-- Clear any previous stale lockpick session owned by this player
			local prevSession = activeLockpicksByUserId[player.UserId]
			if prevSession then
				local prevMatch = matchRuntimes[prevSession.MatchId]
				local prevDoor = if prevMatch then prevMatch.DoorsById[prevSession.DoorId] else nil
				if prevDoor and prevDoor.ActiveLockpickerUserId == player.UserId then
					prevDoor.ActiveLockpickerUserId = nil
				end
			end

			doorRuntime.ActiveLockpickerUserId = player.UserId
			doorRuntime.LockpickStartedAt = now
			activeLockpicksByUserId[player.UserId] = {
				MatchId = matchId,
				DoorId = doorId,
				StartedAt = now,
			}

			local payload: Types.DoorMinigamePayload = {
				DoorId = doorId,
				DoorName = "Front Door",
				PinCount = LOCKPICK_PIN_COUNT,
				BaseSpeed = LOCKPICK_BASE_SPEED,
				SweetSpotWidth = LOCKPICK_SWEET_SPOT,
			}
			Network.FireClient("BeginDoorMinigame", player, payload)
			return
		end

		toggleDoorState(matchId, doorRuntime, player, nil)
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
			local slippersLevel = DataService:GetPerkLevel(player, "SoftSnowSlippers")
			if slippersLevel > 0 then
				local levelData = ShopConfig.GetPerkLevelData("SoftSnowSlippers", slippersLevel)
				local mult = if levelData and levelData.DoorChimneyNoiseMultiplier
					then levelData.DoorChimneyNoiseMultiplier
					else 0.75
				chimneyNoise = math.max(1, math.floor(chimneyNoise * mult))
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

local function wireFireplaceEscape(matchId: string, runtime: MatchHouseRuntime, house: Types.BuiltHouse)
	local escapePart = house.FireplaceEscapePart
	local exitCFrame = house.ChimneyExitCFrame
	if not escapePart or not exitCFrame then
		return
	end

	local promptInst = escapePart:FindFirstChild("FireplaceEscapePrompt", true)
	if not promptInst or not promptInst:IsA("ProximityPrompt") then
		return
	end
	local escapePrompt = promptInst :: ProximityPrompt

	local triggeredConn = escapePrompt.Triggered:Connect(function(player: Player)
		if not escapePart.Parent then
			return
		end

		local hrp, humanoid = getPlayerCharacterParts(player)
		if not hrp or not humanoid or humanoid.Health <= 0 then
			return
		end

		if (hrp.Position - escapePart.Position).Magnitude > CHIMNEY_MAX_DISTANCE then
			return
		end

		local now = os.clock()
		local lastUse = runtime.ChimneyCooldowns[player.UserId]
		if lastUse and (now - lastUse) < CHIMNEY_COOLDOWN_SECONDS then
			return
		end
		runtime.ChimneyCooldowns[player.UserId] = now

		emitChimneyLandingBurst(escapePart.CFrame)

		humanoid.Sit = false
		hrp.CFrame = exitCFrame
		hrp.AssemblyLinearVelocity = Vector3.new(0, 14, 0)
		hrp.AssemblyAngularVelocity = Vector3.zero

		emitChimneyLandingBurst(exitCFrame)

		if onHouseNoiseCallback then
			local escapeNoise = GameConfig.Noise.ChimneyEscapeNoise
			local slippersLevel = DataService:GetPerkLevel(player, "SoftSnowSlippers")
			if slippersLevel > 0 then
				local levelData = ShopConfig.GetPerkLevelData("SoftSnowSlippers", slippersLevel)
				local mult = if levelData and levelData.DoorChimneyNoiseMultiplier
					then levelData.DoorChimneyNoiseMultiplier
					else 0.75
				escapeNoise = math.max(1, math.floor(escapeNoise * mult))
			end
			onHouseNoiseCallback(
				matchId,
				player,
				escapeNoise,
				string.format("🔥 %s escaped up a fireplace chimney!", player.DisplayName)
			)
		end

		if onHouseActionCallback then
			onHouseActionCallback(matchId, player, "FireplaceEscaped", escapePart.Name)
		end
	end)
	table.insert(runtime.Connections, triggeredConn)
end

--[[
	Registers all interactive doors, chimneys, and fireplace escapes for a match's houses.
]]
function HouseService:RegisterMatchHouses(matchId: string, houses: { Types.BuiltHouse })
	self:CleanupMatch(matchId)

	local runtime: MatchHouseRuntime = {
		Connections = {},
		Doors = {},
		DoorsById = {},
		ChimneyCooldowns = {},
	}
	matchRuntimes[matchId] = runtime

	for _, house in ipairs(houses) do
		if house.DoorModels then
			for doorIndex, doorModel in ipairs(house.DoorModels) do
				wireHouseDoor(matchId, house.HouseId, doorIndex, runtime, doorModel)
			end
		end

		wireChimneyDrop(matchId, runtime, house)
		wireFireplaceEscape(matchId, runtime, house)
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

	for userId, session in pairs(activeLockpicksByUserId) do
		if session.MatchId == matchId then
			activeLockpicksByUserId[userId] = nil
		end
	end

	table.clear(runtime.ChimneyCooldowns)
	table.clear(runtime.DoorsById)
	matchRuntimes[matchId] = nil
end

function HouseService:Init()
	Network.OnServerEvent("DoorMinigameMiss", function(player: Player, doorId: any)
		if type(doorId) ~= "string" then
			return
		end
		local session = activeLockpicksByUserId[player.UserId]
		if not session or session.DoorId ~= doorId then
			return
		end
		local runtime = matchRuntimes[session.MatchId]
		local doorRuntime = if runtime then runtime.DoorsById[doorId] else nil
		if not doorRuntime or not doorRuntime.Panel.Parent then
			return
		end
		local hrp = getPlayerCharacterParts(player)
		if not hrp or (hrp.Position - doorRuntime.Panel.Position).Magnitude > (DOOR_MAX_DISTANCE + 4) then
			return
		end

		emitLockRattleSparks(doorRuntime.Panel)

		if onHouseNoiseCallback then
			local missNoise = GameConfig.Noise.DoorLockpickMissNoise
			local slippersLevel = DataService:GetPerkLevel(player, "SoftSnowSlippers")
			if slippersLevel > 0 then
				local levelData = ShopConfig.GetPerkLevelData("SoftSnowSlippers", slippersLevel)
				local mult = if levelData and levelData.DoorChimneyNoiseMultiplier
					then levelData.DoorChimneyNoiseMultiplier
					else 0.75
				missNoise = math.max(1, math.floor(missNoise * mult))
			end
			onHouseNoiseCallback(
				session.MatchId,
				player,
				missNoise,
				string.format("🔓 %s rattled a locked front door!", player.DisplayName)
			)
		end
	end)

	Network.OnServerEvent("DoorMinigameComplete", function(player: Player, doorId: any, completed: any)
		if type(doorId) ~= "string" or type(completed) ~= "boolean" then
			return
		end
		local session = activeLockpicksByUserId[player.UserId]
		if not session or session.DoorId ~= doorId then
			return
		end
		activeLockpicksByUserId[player.UserId] = nil

		local runtime = matchRuntimes[session.MatchId]
		local doorRuntime = if runtime then runtime.DoorsById[doorId] else nil
		if not doorRuntime then
			return
		end
		if doorRuntime.ActiveLockpickerUserId == player.UserId then
			doorRuntime.ActiveLockpickerUserId = nil
		end

		if not completed or not doorRuntime.Model.Parent or not doorRuntime.Panel.Parent then
			return
		end
		local hrp = getPlayerCharacterParts(player)
		if not hrp or (hrp.Position - doorRuntime.Panel.Position).Magnitude > (DOOR_MAX_DISTANCE + 4) then
			return
		end

		doorRuntime.Model:SetAttribute("IsUnlocked", true)
		doorRuntime.Prompt.ObjectText = "Front Door"
		toggleDoorState(session.MatchId, doorRuntime, player, true)
	end)
end

function HouseService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		local session = activeLockpicksByUserId[player.UserId]
		if session then
			local runtime = matchRuntimes[session.MatchId]
			local doorRuntime = if runtime then runtime.DoorsById[session.DoorId] else nil
			if doorRuntime and doorRuntime.ActiveLockpickerUserId == player.UserId then
				doorRuntime.ActiveLockpickerUserId = nil
			end
			activeLockpicksByUserId[player.UserId] = nil
		end
	end)
end

function HouseService:_GetMatchRuntimeForTests(matchId: string): any
	return matchRuntimes[matchId]
end

function HouseService:_GetActiveLockpickForTests(userId: number): any
	return activeLockpicksByUserId[userId]
end

function HouseService:_ResetForTests(resetCallbacks: boolean?)
	local matchIds: { string } = {}
	for matchId in pairs(matchRuntimes) do
		table.insert(matchIds, matchId)
	end
	for _, matchId in ipairs(matchIds) do
		self:CleanupMatch(matchId)
	end
	table.clear(activeLockpicksByUserId)
	if resetCallbacks then
		onHouseNoiseCallback = nil
		onHouseActionCallback = nil
	end
end

return HouseService
