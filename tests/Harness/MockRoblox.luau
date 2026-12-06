--!strict
--[[
	MockRoblox.luau
	Scriptable headless Roblox DataModel, Instance hierarchy, Signals, Random, TweenInfo,
	and authoritative service mocks (Players, DataStoreService, MarketplaceService,
	TeleportService, TweenService, RunService, Debris, ProximityPromptService, etc.)
	powered by @lune/roblox math/enum primitives and VirtualClock.
]]

local roblox = require("@lune/roblox")
local VirtualClock = require("./VirtualClock")

local Vector3 = roblox.Vector3
local Vector2 = roblox.Vector2
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local UDim = roblox.UDim
local UDim2 = roblox.UDim2
local ColorSequence = roblox.ColorSequence
local ColorSequenceKeypoint = roblox.ColorSequenceKeypoint
local NumberSequence = roblox.NumberSequence
local NumberSequenceKeypoint = roblox.NumberSequenceKeypoint
local NumberRange = roblox.NumberRange
local Enum = roblox.Enum

local MockRoblox = {}

--------------------------------------------------------------------------------
-- Signal Implementation
--------------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal

function Signal.new(clock: VirtualClock.VirtualClockInstance?)
	return setmetatable({
		_listeners = {} :: { { Connected: boolean, Callback: (...any) -> () } },
		_clock = clock,
	}, Signal)
end

function Signal:Connect(callback: (...any) -> ())
	local entry = {
		Connected = true,
		Callback = callback,
	}
	table.insert(self._listeners, entry)

	local conn = {
		Connected = true,
	}
	function conn:Disconnect()
		if not entry.Connected then
			return
		end
		entry.Connected = false
		conn.Connected = false
	end
	return conn
end

function Signal:Once(callback: (...any) -> ())
	local conn: any
	conn = self:Connect(function(...: any)
		if conn then
			conn:Disconnect()
		end
		callback(...)
	end)
	return conn
end

function Signal:Fire(...: any)
	local snapshot = table.clone(self._listeners)
	-- Prune disconnected listeners opportunistically
	local clean: { any } = {}
	for _, entry in ipairs(self._listeners) do
		if entry.Connected then
			table.insert(clean, entry)
		end
	end
	self._listeners = clean

	for _, entry in ipairs(snapshot) do
		if entry.Connected then
			entry.Callback(...)
		end
	end
end

function Signal:Wait(): ...any
	local running = coroutine.running()
	assert(running, "[Signal:Wait] Must be called inside a coroutine")
	local resumed = false
	local results: { any } = {}
	local resultCount = 0
	self:Once(function(...: any)
		if not resumed then
			resumed = true
			results = table.pack(...)
			resultCount = select("#", ...)
			if coroutine.status(running) == "suspended" then
				local ok, err = coroutine.resume(running)
				if not ok then
					error(tostring(err), 0)
				end
			end
		end
	end)
	if not resumed then
		coroutine.yield()
	end
	return table.unpack(results, 1, resultCount)
end

MockRoblox.Signal = Signal

--------------------------------------------------------------------------------
-- Deterministic Random & TweenInfo Shims
--------------------------------------------------------------------------------
local MockRandom = {}
MockRandom.__index = MockRandom

local function createRandom(seed: number?)
	local s = if seed ~= nil then math.floor(math.abs(seed)) else 123456789
	-- Mix seed bits so small adjacent seeds diverge cleanly
	local state = bit32.bxor((s * 1664525 + 1013904223) % 4294967296, 0x9E3779B9)
	if state == 0 then
		state = 0xCAFEBABE
	end
	local obj = setmetatable({ _state = state }, MockRandom)
	-- Warmup steps
	for _ = 1, 4 do
		obj:_step()
	end
	return obj
end

function MockRandom:_step(): number
	local x = self._state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	if x == 0 then
		x = 1
	end
	self._state = x
	return x
end

function MockRandom:NextNumber(min: number?, max: number?): number
	local u = self:_step() / 4294967296
	if min ~= nil and max ~= nil then
		return min + u * (max - min)
	end
	return u
end

function MockRandom:NextInteger(min: number, max: number): number
	local lo = math.floor(min)
	local hi = math.floor(max)
	if hi <= lo then
		return lo
	end
	local span = (hi - lo) + 1
	local u = self:_step() / 4294967296
	return math.min(hi, lo + math.floor(u * span))
end

function MockRandom:Clone()
	return setmetatable({ _state = self._state }, MockRandom)
end

local TweenInfoShim = {
	new = function(
		time: number?,
		easingStyle: any?,
		easingDirection: any?,
		repeatCount: number?,
		reverses: boolean?,
		delayTime: number?
	)
		return {
			Time = if time ~= nil then time else 1.0,
			EasingStyle = easingStyle or Enum.EasingStyle.Quad,
			EasingDirection = easingDirection or Enum.EasingDirection.Out,
			RepeatCount = repeatCount or 0,
			Reverses = reverses == true,
			DelayTime = delayTime or 0,
		}
	end,
}

--------------------------------------------------------------------------------
-- Instance Hierarchy & Class Inheritance
--------------------------------------------------------------------------------
local BASE_PARTS: { [string]: boolean } = {
	BasePart = true,
	Part = true,
	WedgePart = true,
	CornerWedgePart = true,
	TrussPart = true,
	SpawnLocation = true,
	MeshPart = true,
	Seat = true,
	VehicleSeat = true,
}

local GUI_OBJECTS: { [string]: boolean } = {
	GuiObject = true,
	Frame = true,
	ScrollingFrame = true,
	TextLabel = true,
	TextButton = true,
	ImageLabel = true,
	ImageButton = true,
	ViewportFrame = true,
	CanvasGroup = true,
	TextBox = true,
}

local LAYER_COLLECTORS: { [string]: boolean } = {
	LayerCollector = true,
	ScreenGui = true,
	BillboardGui = true,
	SurfaceGui = true,
}

local VALUE_BASES: { [string]: boolean } = {
	ValueBase = true,
	CFrameValue = true,
	IntValue = true,
	NumberValue = true,
	StringValue = true,
	BoolValue = true,
	ObjectValue = true,
}

local LIGHTS: { [string]: boolean } = {
	Light = true,
	PointLight = true,
	SpotLight = true,
	SurfaceLight = true,
}

local JOINTS: { [string]: boolean } = {
	JointInstance = true,
	Weld = true,
	Motor6D = true,
	Snap = true,
}

local function checkIsA(actualClass: string, targetClass: string): boolean
	if actualClass == targetClass or targetClass == "Instance" then
		return true
	end
	if BASE_PARTS[actualClass] then
		return targetClass == "BasePart" or targetClass == "PVInstance"
	end
	if actualClass == "Model" or actualClass == "Tool" or actualClass == "Workspace" then
		return targetClass == "PVInstance" or (actualClass == "Workspace" and targetClass == "Model")
	end
	if GUI_OBJECTS[actualClass] then
		return targetClass == "GuiObject" or targetClass == "GuiBase2d"
	end
	if LAYER_COLLECTORS[actualClass] then
		return targetClass == "LayerCollector" or targetClass == "GuiBase2d"
	end
	if VALUE_BASES[actualClass] then
		return targetClass == "ValueBase"
	end
	if LIGHTS[actualClass] then
		return targetClass == "Light"
	end
	if JOINTS[actualClass] then
		return targetClass == "JointInstance"
	end
	return false
end

local InstanceMethods = {}

local function createInstance(className: string, clock: VirtualClock.VirtualClockInstance?): any
	local props: { [string]: any } = {
		Name = className,
		ClassName = className,
		Archivable = true,
	}

	local children: { any } = {}
	local attributes: { [string]: any } = {}
	local propSignals: { [string]: any } = {}
	local attrSignals: { [string]: any } = {}
	local parentRef: any = nil

	-- Class-specific defaults & signals
	if BASE_PARTS[className] then
		props.Size = Vector3.new(4, 1.2, 2)
		props.CFrame = CFrame.identity
		props.Color = Color3.fromRGB(163, 162, 165)
		props.Material = Enum.Material.Plastic
		props.Transparency = 0
		props.LocalTransparencyModifier = 0
		props.Reflectance = 0
		props.Anchored = false
		props.CanCollide = true
		props.CanQuery = true
		props.CanTouch = true
		props.Massless = false
		props.CastShadow = true
		props.Shape = Enum.PartType.Block
		props.TopSurface = Enum.SurfaceType.Smooth
		props.BottomSurface = Enum.SurfaceType.Smooth
		props.AssemblyLinearVelocity = Vector3.zero
		props.AssemblyAngularVelocity = Vector3.zero
		props.Touched = Signal.new(clock)
		props.TouchEnded = Signal.new(clock)
	elseif className == "Model" or className == "Workspace" then
		props.PrimaryPart = nil
		props._pivotCFrame = CFrame.identity
	elseif className == "Humanoid" then
		props.Health = 100
		props.MaxHealth = 100
		props.WalkSpeed = 16
		props.JumpPower = 50
		props.JumpHeight = 7.2
		props.HipHeight = 2
		props.AutoRotate = true
		props.Sit = false
		props.PlatformStand = false
		props.RigType = Enum.HumanoidRigType.R15
		props.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Viewer
		props.Died = Signal.new(clock)
	elseif className == "ProximityPrompt" then
		props.ActionText = "Interact"
		props.ObjectText = ""
		props.KeyboardKeyCode = Enum.KeyCode.E
		props.GamepadKeyCode = Enum.KeyCode.ButtonX
		props.HoldDuration = 0
		props.MaxActivationDistance = 10
		props.RequiresLineOfSight = true
		props.Enabled = true
		props.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		props.Style = Enum.ProximityPromptStyle.Default
		props.Triggered = Signal.new(clock)
		props.PromptShown = Signal.new(clock)
		props.PromptHidden = Signal.new(clock)
	elseif className == "Tool" then
		props.ToolTip = ""
		props.RequiresHandle = true
		props.CanBeDropped = true
		props.Enabled = true
		props.Grip = CFrame.identity
		props.Activated = Signal.new(clock)
		props.Equipped = Signal.new(clock)
		props.Unequipped = Signal.new(clock)
	elseif className == "RemoteEvent" then
		local onServer = Signal.new(clock)
		local onClient = Signal.new(clock)
		props.OnServerEvent = onServer
		props.OnClientEvent = onClient
	elseif VALUE_BASES[className] then
		if className == "CFrameValue" then
			props.Value = CFrame.identity
		elseif className == "IntValue" or className == "NumberValue" then
			props.Value = 0
		elseif className == "StringValue" then
			props.Value = ""
		elseif className == "BoolValue" then
			props.Value = false
		end
		props.Changed = Signal.new(clock)
	elseif GUI_OBJECTS[className] then
		props.Size = UDim2.fromOffset(100, 100)
		props.Position = UDim2.fromOffset(0, 0)
		props.AnchorPoint = Vector2.new(0, 0)
		props.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		props.BackgroundTransparency = 0
		props.BorderSizePixel = 1
		props.Visible = true
		props.Active = true
		props.ZIndex = 1
		props.LayoutOrder = 0
		props.Rotation = 0
		props.ClipsDescendants = false
		if className == "TextLabel" or className == "TextButton" or className == "TextBox" then
			props.Text = ""
			props.TextColor3 = Color3.fromRGB(0, 0, 0)
			props.TextSize = 14
			props.TextScaled = false
			props.TextWrapped = false
			props.TextTransparency = 0
			props.TextStrokeTransparency = 1
			props.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			props.Font = Enum.Font.SourceSans
		end
		if className == "TextButton" or className == "ImageButton" then
			props.AutoButtonColor = true
			props.Activated = Signal.new(clock)
			props.MouseButton1Click = Signal.new(clock)
			props.MouseButton1Down = Signal.new(clock)
			props.MouseButton1Up = Signal.new(clock)
		end
		props.MouseEnter = Signal.new(clock)
		props.MouseLeave = Signal.new(clock)
	elseif LAYER_COLLECTORS[className] then
		props.Enabled = true
		props.ResetOnSpawn = true
		if className == "BillboardGui" then
			props.Size = UDim2.fromOffset(100, 50)
			props.StudsOffset = Vector3.zero
			props.MaxDistance = 100
			props.AlwaysOnTop = false
			props.Adornee = nil
		end
	elseif className == "UIScale" then
		props.Scale = 1
	elseif className == "UIStroke" then
		props.Color = Color3.fromRGB(0, 0, 0)
		props.Thickness = 1
		props.Transparency = 0
		props.Enabled = true
	elseif className == "UICorner" then
		props.CornerRadius = UDim.new(0, 8)
	elseif JOINTS[className] then
		props.Part0 = nil
		props.Part1 = nil
		props.C0 = CFrame.identity
		props.C1 = CFrame.identity
		props.Transform = CFrame.identity
		props.Enabled = true
	elseif className == "WeldConstraint" then
		props.Part0 = nil
		props.Part1 = nil
		props.Enabled = true
	elseif className == "ParticleEmitter" then
		props.Enabled = true
		props.Rate = 20
		props.EmittedCount = 0
	elseif className == "Camera" then
		props.CFrame = CFrame.identity
		props.Focus = CFrame.identity
		props.FieldOfView = 70
		props.ViewportSize = Vector2.new(1280, 720)
		props.CameraType = Enum.CameraType.Custom
	elseif className == "TeleportOptions" then
		props.ReservedServerAccessCode = ""
		props.ShouldReserveServer = false
		props._teleportData = nil
	end

	local childAddedSig = Signal.new(clock)
	local childRemovedSig = Signal.new(clock)
	local ancestryChangedSig = Signal.new(clock)
	local attributeChangedSig = Signal.new(clock)
	local destroyingSig = Signal.new(clock)

	props.ChildAdded = childAddedSig
	props.ChildRemoved = childRemovedSig
	props.AncestryChanged = ancestryChangedSig
	props.AttributeChanged = attributeChangedSig
	props.Destroying = destroyingSig

	local inst: any = {
		_isMockInstance = true,
		_props = props,
		_children = children,
		_attributes = attributes,
		_propSignals = propSignals,
		_attrSignals = attrSignals,
		_getParent = function()
			return parentRef
		end,
		_setParentInternal = function(newParent: any)
			parentRef = newParent
		end,
		_clock = clock,
	}

	setmetatable(inst, {
		__index = function(self, key: string): any
			if key == "Parent" then
				return parentRef
			end
			if key == "Position" and BASE_PARTS[className] then
				return props.CFrame.Position
			end
			local method = (InstanceMethods :: any)[key]
			if method ~= nil then
				return method
			end
			local val = props[key]
			if val ~= nil then
				return val
			end
			-- Fallback child lookup by name (standard Roblox DataModel indexing)
			for _, child in ipairs(children) do
				if child._props.Name == key then
					return child
				end
			end
			return nil
		end,

		__newindex = function(self, key: string, value: any)
			if key == "Parent" then
				if parentRef == value then
					return
				end
				local oldParent = parentRef
				if oldParent then
					local oldList = oldParent._children
					for i, c in ipairs(oldList) do
						if c == self then
							table.remove(oldList, i)
							break
						end
					end
				end
				parentRef = value
				if value then
					table.insert(value._children, self)
				end
				if oldParent then
					oldParent._props.ChildRemoved:Fire(self)
				end
				if value then
					value._props.ChildAdded:Fire(self)
				end
				ancestryChangedSig:Fire(self, value)
				local pSig = propSignals["Parent"]
				if pSig then
					pSig:Fire()
				end
				return
			end

			if key == "Position" and BASE_PARTS[className] then
				local oldCF = props.CFrame
				local rotOnly = oldCF - oldCF.Position
				local newCF = CFrame.new(value) * rotOnly
				props.CFrame = newCF
				local cfSig = propSignals["CFrame"]
				if cfSig then
					cfSig:Fire()
				end
				local posSig = propSignals["Position"]
				if posSig then
					posSig:Fire()
				end
				return
			end

			local oldVal = props[key]
			props[key] = value
			if oldVal ~= value then
				if key == "Value" and props.Changed then
					props.Changed:Fire(value)
				end
				local sig = propSignals[key]
				if sig then
					sig:Fire()
				end
			end
		end,

		__tostring = function()
			return props.Name or className
		end,
	})

	return inst
end

function InstanceMethods:IsA(targetClass: string): boolean
	return checkIsA(self._props.ClassName, targetClass)
end

function InstanceMethods:GetChildren(): { any }
	return table.clone(self._children)
end

function InstanceMethods:GetDescendants(): { any }
	local out: { any } = {}
	local function walk(node: any)
		for _, child in ipairs(node._children) do
			table.insert(out, child)
			walk(child)
		end
	end
	walk(self)
	return out
end

function InstanceMethods:FindFirstChild(name: string, recursive: boolean?): any
	for _, child in ipairs(self._children) do
		if child._props.Name == name then
			return child
		end
	end
	if recursive then
		for _, child in ipairs(self._children) do
			local found = child:FindFirstChild(name, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function InstanceMethods:FindFirstChildOfClass(targetClass: string): any
	for _, child in ipairs(self._children) do
		if child._props.ClassName == targetClass then
			return child
		end
	end
	return nil
end

function InstanceMethods:FindFirstChildWhichIsA(targetClass: string, recursive: boolean?): any
	for _, child in ipairs(self._children) do
		if child:IsA(targetClass) then
			return child
		end
	end
	if recursive then
		for _, child in ipairs(self._children) do
			local found = child:FindFirstChildWhichIsA(targetClass, true)
			if found then
				return found
			end
		end
	end
	return nil
end

function InstanceMethods:WaitForChild(name: string, _timeout: number?): any
	return self:FindFirstChild(name, false)
end

function InstanceMethods:IsDescendantOf(ancestor: any): boolean
	local curr = self.Parent
	while curr ~= nil do
		if curr == ancestor then
			return true
		end
		curr = curr.Parent
	end
	return false
end

function InstanceMethods:ClearAllChildren()
	local copy = table.clone(self._children)
	for _, child in ipairs(copy) do
		child:Destroy()
	end
end

function InstanceMethods:Destroy()
	self._props.Destroying:Fire()
	local copy = table.clone(self._children)
	for _, child in ipairs(copy) do
		child:Destroy()
	end
	self.Parent = nil
end

function InstanceMethods:Clone(): any
	local copy = createInstance(self._props.ClassName, self._clock)
	for k, v in pairs(self._props) do
		if type(v) ~= "table" or getmetatable(v) ~= Signal then
			copy._props[k] = v
		end
	end
	for k, v in pairs(self._attributes) do
		copy._attributes[k] = v
	end
	for _, child in ipairs(self._children) do
		local c = child:Clone()
		c.Parent = copy
	end
	return copy
end

function InstanceMethods:SetAttribute(name: string, value: any)
	local prev = self._attributes[name]
	self._attributes[name] = value
	if prev ~= value then
		self._props.AttributeChanged:Fire(name)
		local sig = self._attrSignals[name]
		if sig then
			sig:Fire()
		end
	end
end

function InstanceMethods:GetAttribute(name: string): any
	return self._attributes[name]
end

function InstanceMethods:GetAttributes(): { [string]: any }
	return table.clone(self._attributes)
end

function InstanceMethods:GetAttributeChangedSignal(name: string): any
	local sig = self._attrSignals[name]
	if not sig then
		sig = Signal.new(self._clock)
		self._attrSignals[name] = sig
	end
	return sig
end

function InstanceMethods:GetPropertyChangedSignal(name: string): any
	local sig = self._propSignals[name]
	if not sig then
		sig = Signal.new(self._clock)
		self._propSignals[name] = sig
	end
	return sig
end

-- Model geometry methods
function InstanceMethods:GetPivot(): any
	local pp = self._props.PrimaryPart
	if pp and BASE_PARTS[pp._props.ClassName] then
		return pp._props.CFrame
	end
	if self._props._pivotCFrame then
		return self._props._pivotCFrame
	end
	for _, desc in ipairs(self:GetDescendants()) do
		if BASE_PARTS[desc._props.ClassName] then
			return desc._props.CFrame
		end
	end
	return CFrame.identity
end

function InstanceMethods:PivotTo(targetCF: any)
	local oldPivot = self:GetPivot()
	local delta = targetCF * oldPivot:Inverse()
	self._props._pivotCFrame = targetCF
	for _, desc in ipairs(self:GetDescendants()) do
		if BASE_PARTS[desc._props.ClassName] then
			desc.CFrame = delta * desc.CFrame
		end
	end
end

function InstanceMethods:GetBoundingBox(): (any, any)
	local pivot = self:GetPivot()
	local minX, minY, minZ = math.huge, math.huge, math.huge
	local maxX, maxY, maxZ = -math.huge, -math.huge, -math.huge
	local foundPart = false

	for _, desc in ipairs(self:GetDescendants()) do
		if BASE_PARTS[desc._props.ClassName] then
			foundPart = true
			local cf = desc._props.CFrame
			local half = desc._props.Size * 0.5
			for sx = -1, 1, 2 do
				for sy = -1, 1, 2 do
					for sz = -1, 1, 2 do
						local worldCorner = cf:PointToWorldSpace(Vector3.new(half.X * sx, half.Y * sy, half.Z * sz))
						local localCorner = pivot:PointToObjectSpace(worldCorner)
						if localCorner.X < minX then minX = localCorner.X end
						if localCorner.Y < minY then minY = localCorner.Y end
						if localCorner.Z < minZ then minZ = localCorner.Z end
						if localCorner.X > maxX then maxX = localCorner.X end
						if localCorner.Y > maxY then maxY = localCorner.Y end
						if localCorner.Z > maxZ then maxZ = localCorner.Z end
					end
				end
			end
		end
	end

	if not foundPart then
		return pivot, Vector3.zero
	end

	local localCenter = Vector3.new((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
	local worldCenter = pivot:PointToWorldSpace(localCenter)
	local rotOnly = pivot - pivot.Position
	local boxCF = CFrame.new(worldCenter) * rotOnly
	local boxSize = Vector3.new(maxX - minX, maxY - minY, maxZ - minZ)
	return boxCF, boxSize
end

-- RemoteEvent methods
function InstanceMethods:FireServer(...: any)
	-- In headless tests without a LocalPlayer override, pass nil or overridden client player
	if self._props._mockClientPlayer then
		self._props.OnServerEvent:Fire(self._props._mockClientPlayer, ...)
	end
end

function InstanceMethods:FireClient(_player: any, ...: any)
	self._props.OnClientEvent:Fire(...)
end

function InstanceMethods:FireAllClients(...: any)
	self._props.OnClientEvent:Fire(...)
end

-- ParticleEmitter / Physics / TeleportOptions / Workspace helpers
function InstanceMethods:Emit(count: number?)
	self._props.EmittedCount = (self._props.EmittedCount or 0) + (count or 1)
end

function InstanceMethods:SetNetworkOwner(_owner: any?)
	self._props.NetworkOwner = _owner
end

function InstanceMethods:SetTeleportData(data: any)
	self._props._teleportData = data
end

function InstanceMethods:GetTeleportData(): any
	return self._props._teleportData
end

function InstanceMethods:GetServerTimeNow(): number
	if self._clock then
		return self._clock:Now()
	end
	return os.clock()
end

-- Player methods
function InstanceMethods:IsFriendsWith(otherUserId: number): boolean
	if self._props._failFriendsCheck then
		error("Simulated IsFriendsWith error")
	end
	if self._props._friendsYieldSeconds and self._props._friendsYieldSeconds > 0 and self._clock then
		local taskLib = self._clock:CreateTaskLibrary()
		taskLib.wait(self._props._friendsYieldSeconds)
	end
	local map = self._props._friendsMap
	return map ~= nil and map[otherUserId] == true
end

function InstanceMethods:GetJoinData(): any
	if self._props._failJoinData then
		error("Simulated GetJoinData error")
	end
	return self._props._joinData or {}
end

--------------------------------------------------------------------------------
-- Full Mock World / Environment Factory
--------------------------------------------------------------------------------
function MockRoblox.CreateEnvironment()
	local clock = VirtualClock.new(100.0)
	local taskLib = clock:CreateTaskLibrary()

	local InstanceShim = {
		new = function(className: string, parent: any?): any
			local inst = createInstance(className, clock)
			if parent ~= nil then
				inst.Parent = parent
			end
			return inst
		end,
	}

	-- Services
	local workspace = createInstance("Workspace", clock)
	workspace.Name = "Workspace"
	local camera = createInstance("Camera", clock)
	camera.Name = "Camera"
	camera.Parent = workspace
	workspace.CurrentCamera = camera

	local replicatedStorage = createInstance("Folder", clock)
	replicatedStorage.Name = "ReplicatedStorage"

	local serverScriptService = createInstance("Folder", clock)
	serverScriptService.Name = "ServerScriptService"

	local starterPlayer = createInstance("Folder", clock)
	starterPlayer.Name = "StarterPlayer"

	local lighting = createInstance("Folder", clock)
	lighting.Name = "Lighting"
	lighting.Ambient = Color3.fromRGB(48, 58, 84)
	lighting.OutdoorAmbient = Color3.fromRGB(75, 92, 128)
	lighting.Brightness = 1.5
	lighting.ClockTime = 17.8
	lighting.GeographicLatitude = 68

	local soundService = createInstance("Folder", clock)
	soundService.Name = "SoundService"

	local testService = createInstance("Folder", clock)
	testService.Name = "TestService"

	-- RunService
	local isServerFlag = true
	local isStudioFlag = true
	local heartbeatSig = Signal.new(clock)
	local renderSteppedSig = Signal.new(clock)
	local steppedSig = Signal.new(clock)

	clock:OnStep(function(dt: number)
		heartbeatSig:Fire(dt)
	end)

	local runService: any = {
		Heartbeat = heartbeatSig,
		RenderStepped = renderSteppedSig,
		Stepped = steppedSig,
		IsServer = function(_self: any): boolean
			return isServerFlag
		end,
		IsClient = function(_self: any): boolean
			return not isServerFlag
		end,
		IsStudio = function(_self: any): boolean
			return isStudioFlag
		end,
		_SetContext = function(isServer: boolean, isStudio: boolean)
			isServerFlag = isServer
			isStudioFlag = isStudio
		end,
	}

	-- Players Service
	local playersFolder = createInstance("Folder", clock)
	playersFolder.Name = "Players"
	local playerAddedSig = Signal.new(clock)
	local playerRemovingSig = Signal.new(clock)
	playersFolder._props.PlayerAdded = playerAddedSig
	playersFolder._props.PlayerRemoving = playerRemovingSig
	playersFolder._props.LocalPlayer = nil

	function playersFolder:GetPlayers(): { any }
		local list: { any } = {}
		for _, child in ipairs(self._children) do
			if child._props.ClassName == "Player" then
				table.insert(list, child)
			end
		end
		return list
	end

	function playersFolder:GetPlayerByUserId(userId: number): any?
		for _, plr in ipairs(self:GetPlayers()) do
			if plr.UserId == userId then
				return plr
			end
		end
		return nil
	end

	function playersFolder:GetPlayerFromCharacter(character: any): any?
		for _, plr in ipairs(self:GetPlayers()) do
			if plr.Character == character then
				return plr
			end
		end
		return nil
	end

	local function buildCharacterRig(name: string, rigType: "R15" | "R6"?, cframe: any?): any
		local spawnCF = cframe or CFrame.new(0, 6, 38)
		local char = createInstance("Model", clock)
		char.Name = name

		local hrp = createInstance("Part", clock)
		hrp.Name = "HumanoidRootPart"
		hrp.Size = Vector3.new(2, 2, 1)
		hrp.CFrame = spawnCF
		hrp.Parent = char
		char.PrimaryPart = hrp

		local head = createInstance("Part", clock)
		head.Name = "Head"
		head.Size = Vector3.new(2, 1, 1)
		head.CFrame = spawnCF * CFrame.new(0, 1.5, 0)
		head.Parent = char

		if rigType == "R6" then
			for _, partName in ipairs({ "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" }) do
				local limb = createInstance("Part", clock)
				limb.Name = partName
				limb.Size = if partName == "Torso" then Vector3.new(2, 2, 1) else Vector3.new(1, 2, 1)
				limb.CFrame = spawnCF
				limb.Parent = char
			end
		else
			for _, partName in ipairs({
				"UpperTorso",
				"LowerTorso",
				"LeftUpperArm",
				"LeftLowerArm",
				"LeftHand",
				"RightUpperArm",
				"RightLowerArm",
				"RightHand",
				"LeftUpperLeg",
				"LeftLowerLeg",
				"LeftFoot",
				"RightUpperLeg",
				"RightLowerLeg",
				"RightFoot",
			}) do
				local limb = createInstance("Part", clock)
				limb.Name = partName
				limb.Size = Vector3.new(1, 1, 1)
				limb.CFrame = spawnCF
				limb.Parent = char
			end
		end

		local humanoid = createInstance("Humanoid", clock)
		humanoid.RigType = if rigType == "R6" then Enum.HumanoidRigType.R6 else Enum.HumanoidRigType.R15
		humanoid.Parent = char

		char.Parent = workspace
		return char
	end

	local function createMockPlayer(userId: number, name: string?, displayName: string?, spawnChar: boolean?): any
		local plr = createInstance("Player", clock)
		local resolvedName = name or ("Player_" .. tostring(userId))
		plr.Name = resolvedName
		plr.DisplayName = displayName or resolvedName
		plr.UserId = userId
		plr.CharacterAdded = Signal.new(clock)
		plr.CharacterRemoving = Signal.new(clock)
		plr.CharacterAppearanceLoaded = Signal.new(clock)
		plr._props._friendsMap = {}
		plr._props._joinData = {}

		local backpack = createInstance("Backpack", clock)
		backpack.Name = "Backpack"
		backpack.Parent = plr

		local playerGui = createInstance("Folder", clock)
		playerGui.Name = "PlayerGui"
		playerGui.Parent = plr

		plr.Parent = playersFolder

		if spawnChar ~= false then
			local char = buildCharacterRig(resolvedName, "R15", CFrame.new(0, 6, 38))
			plr.Character = char
		end

		playerAddedSig:Fire(plr)
		return plr
	end

	local function disconnectMockPlayer(plr: any)
		if not plr or not plr.Parent then
			return
		end
		playerRemovingSig:Fire(plr)
		if plr.Character then
			plr.CharacterRemoving:Fire(plr.Character)
			plr.Character:Destroy()
			plr.Character = nil
		end
		plr.Parent = nil
	end

	-- DataStoreService Mock
	local dataStoresByName: { [string]: any } = {}
	local dataStoreService: any = {
		FailGetDataStore = false,
		_stores = dataStoresByName,
	}

	function dataStoreService.CreateMockStore(storeName: string?)
		local storage: { [string]: any } = {}
		local store: any = {
			Name = storeName or "MockStore",
			Storage = storage,
			FailReads = false,
			FailWrites = false,
			GetCount = 0,
			SetCount = 0,
		}
		function store:GetAsync(key: string): any
			self.GetCount += 1
			if self.FailReads then
				error("Simulated DataStore GetAsync failure")
			end
			return self.Storage[key]
		end
		function store:SetAsync(key: string, value: any)
			self.SetCount += 1
			if self.FailWrites then
				error("Simulated DataStore SetAsync failure")
			end
			self.Storage[key] = value
		end
		return store
	end

	function dataStoreService:GetDataStore(name: string): any
		if self.FailGetDataStore then
			error("Studio API access disabled (Simulated)")
		end
		if not dataStoresByName[name] then
			dataStoresByName[name] = dataStoreService.CreateMockStore(name)
		end
		return dataStoresByName[name]
	end

	-- MarketplaceService Mock
	local marketplaceService: any = {
		PromptGamePassPurchaseFinished = Signal.new(clock),
		ProcessReceipt = nil,
		OwnedGamePasses = {} :: { [number]: { [number]: boolean } },
		LiveGamePassPrices = {} :: { [number]: number },
		LiveProductPrices = {} :: { [number]: number },
		FailGetProductInfo = false,
		FailOwnsCheck = false,
		PromptedGamePasses = {} :: { { UserId: number, AssetId: number } },
		PromptedProducts = {} :: { { UserId: number, ProductId: number } },
	}

	function marketplaceService:UserOwnsGamePassAsync(userId: number, gamePassId: number): boolean
		if self.FailOwnsCheck then
			error("Simulated UserOwnsGamePassAsync failure")
		end
		local userMap = self.OwnedGamePasses[userId]
		return userMap ~= nil and userMap[gamePassId] == true
	end

	function marketplaceService:PromptGamePassPurchase(player: any, gamePassId: number)
		table.insert(self.PromptedGamePasses, { UserId = player.UserId, AssetId = gamePassId })
	end

	function marketplaceService:PromptProductPurchase(player: any, productId: number)
		table.insert(self.PromptedProducts, { UserId = player.UserId, ProductId = productId })
	end

	function marketplaceService:GetProductInfo(assetId: number, infoType: any): any
		if self.FailGetProductInfo then
			error("Simulated GetProductInfo failure")
		end
		if infoType == Enum.InfoType.GamePass then
			local price = self.LiveGamePassPrices[assetId]
			if price ~= nil then
				return { PriceInRobux = price }
			end
		elseif infoType == Enum.InfoType.Product then
			local price = self.LiveProductPrices[assetId]
			if price ~= nil then
				return { PriceInRobux = price }
			end
		end
		return {}
	end

	function marketplaceService:_Reset()
		table.clear(self.OwnedGamePasses)
		table.clear(self.LiveGamePassPrices)
		table.clear(self.LiveProductPrices)
		table.clear(self.PromptedGamePasses)
		table.clear(self.PromptedProducts)
		self.FailGetProductInfo = false
		self.FailOwnsCheck = false
	end

	-- TeleportService Mock
	local nextReserveCounter = 1
	local teleportService: any = {
		TeleportInitFailed = Signal.new(clock),
		FailReserveServer = false,
		FailTeleportRemainingAttempts = 0,
		ReservedCalls = {} :: { { PlaceId: number, Code: string } },
		TeleportCalls = {} :: { { PlaceId: number, UserIds: { number }, AccessCode: string?, TeleportData: any } },
	}

	function teleportService:ReserveServer(placeId: number): string
		if self.FailReserveServer then
			error("Simulated ReserveServer failure")
		end
		local code = string.format("RESERVED_CODE_%d_%d", placeId, nextReserveCounter)
		nextReserveCounter += 1
		table.insert(self.ReservedCalls, { PlaceId = placeId, Code = code })
		return code
	end

	function teleportService:TeleportAsync(placeId: number, players: { any }, options: any?)
		if self.FailTeleportRemainingAttempts > 0 then
			self.FailTeleportRemainingAttempts -= 1
			error("Simulated TeleportAsync transient error")
		end
		local uids: { number } = {}
		for _, p in ipairs(players) do
			table.insert(uids, p.UserId)
		end
		table.insert(self.TeleportCalls, {
			PlaceId = placeId,
			UserIds = uids,
			AccessCode = if options then options.ReservedServerAccessCode else nil,
			TeleportData = if options then options:GetTeleportData() else nil,
		})
	end

	function teleportService:_Reset()
		self.FailReserveServer = false
		self.FailTeleportRemainingAttempts = 0
		table.clear(self.ReservedCalls)
		table.clear(self.TeleportCalls)
	end

	-- TweenService Mock
	local tweenService: any = {}
	function tweenService:Create(instance: any, tweenInfo: any, goal: { [string]: any }): any
		local completedSig = Signal.new(clock)
		local tweenThread: thread? = nil
		local tweenObj: any = {
			Instance = instance,
			TweenInfo = tweenInfo,
			PlaybackState = Enum.PlaybackState.Begin,
			Completed = completedSig,
		}

		function tweenObj:Play()
			if tweenThread then
				taskLib.cancel(tweenThread)
				tweenThread = nil
			end
			self.PlaybackState = Enum.PlaybackState.Playing
			local repeatCount = if tweenInfo and type(tweenInfo.RepeatCount) == "number" then tweenInfo.RepeatCount else 0
			if repeatCount < 0 then
				-- Infinite visual loop: apply target snapshot without firing Completed
				for k, v in pairs(goal) do
					instance[k] = v
				end
				return
			end
			local duration = if tweenInfo and type(tweenInfo.Time) == "number" then math.max(0.001, tweenInfo.Time) else 0.001
			tweenThread = taskLib.delay(duration, function()
				tweenThread = nil
				if self.PlaybackState ~= Enum.PlaybackState.Playing then
					return
				end
				for k, v in pairs(goal) do
					instance[k] = v
				end
				self.PlaybackState = Enum.PlaybackState.Completed
				completedSig:Fire(Enum.PlaybackState.Completed)
			end)
		end

		function tweenObj:Cancel()
			if tweenThread then
				taskLib.cancel(tweenThread)
				tweenThread = nil
			end
			if self.PlaybackState == Enum.PlaybackState.Playing then
				self.PlaybackState = Enum.PlaybackState.Cancelled
				completedSig:Fire(Enum.PlaybackState.Cancelled)
			end
		end

		function tweenObj:Pause()
			if tweenThread then
				taskLib.cancel(tweenThread)
				tweenThread = nil
			end
			self.PlaybackState = Enum.PlaybackState.Paused
		end

		return tweenObj
	end

	-- Debris, HttpService, ProximityPromptService, GuiService, UserInputService, AnimationClipProvider
	local debrisService: any = {}
	function debrisService:AddItem(item: any?, lifetime: number?)
		if not item then
			return
		end
		local delaySec = if lifetime ~= nil then math.max(0, lifetime) else 10
		if delaySec == 0 then
			item:Destroy()
		else
			taskLib.delay(delaySec, function()
				if item and item._props then
					item:Destroy()
				end
			end)
		end
	end

	local guidCounter = 0
	local httpService: any = {}
	function httpService:GenerateGUID(wrapInCurlyBraces: boolean?): string
		guidCounter += 1
		local raw = string.format("%08x-1225-4000-8000-%012x", guidCounter, guidCounter * 7919)
		return if wrapInCurlyBraces ~= false then ("{" .. raw .. "}") else raw
	end

	local proximityPromptService: any = {
		PromptTriggered = Signal.new(clock),
	}

	local guiService: any = {
		_topInset = Vector2.new(0, 36),
		GetGuiInset = function(self: any): (any, any)
			return self._topInset, Vector2.zero
		end,
	}

	local userInputService: any = {
		TouchEnabled = false,
		KeyboardEnabled = true,
		GamepadEnabled = false,
		InputBegan = Signal.new(clock),
		InputEnded = Signal.new(clock),
		InputChanged = Signal.new(clock),
	}

	local animationClipProvider: any = {
		RegisterKeyframeSequence = function(_self: any, _seq: any): string
			guidCounter += 1
			return "rbxassetid://" .. tostring(900000 + guidCounter)
		end,
	}

	local servicesMap: { [string]: any } = {
		Workspace = workspace,
		ReplicatedStorage = replicatedStorage,
		ServerScriptService = serverScriptService,
		StarterPlayer = starterPlayer,
		Lighting = lighting,
		SoundService = soundService,
		TestService = testService,
		RunService = runService,
		Players = playersFolder,
		DataStoreService = dataStoreService,
		MarketplaceService = marketplaceService,
		TeleportService = teleportService,
		TweenService = tweenService,
		Debris = debrisService,
		HttpService = httpService,
		ProximityPromptService = proximityPromptService,
		GuiService = guiService,
		UserInputService = userInputService,
		AnimationClipProvider = animationClipProvider,
	}

	local bindToCloseCallbacks: { () -> () } = {}
	local gameObject: any = {
		PlaceId = 0,
		JobId = "StudioLocalJob",
		CreatorId = 999001,
		CreatorType = Enum.CreatorType.User,
		Workspace = workspace,
		Players = playersFolder,
		ReplicatedStorage = replicatedStorage,
		ServerScriptService = serverScriptService,
		GetService = function(_self: any, serviceName: string): any
			local svc = servicesMap[serviceName]
			if not svc then
				svc = createInstance("Folder", clock)
				svc.Name = serviceName
				servicesMap[serviceName] = svc
			end
			return svc
		end,
		BindToClose = function(_self: any, cb: () -> ())
			table.insert(bindToCloseCallbacks, cb)
		end,
		_RunBindToClose = function()
			for _, cb in ipairs(bindToCloseCallbacks) do
				cb()
			end
		end,
	}

	local osShim = setmetatable({
		clock = function(): number
			return clock:Now()
		end,
	}, { __index = os })

	local typeofShim = function(v: any): string
		if type(v) == "table" and v._isMockInstance then
			return "Instance"
		end
		return typeof(v)
	end

	local globals: { [string]: any } = {
		game = gameObject,
		workspace = workspace,
		Instance = InstanceShim,
		Vector3 = Vector3,
		Vector2 = Vector2,
		CFrame = CFrame,
		Color3 = Color3,
		UDim = UDim,
		UDim2 = UDim2,
		ColorSequence = ColorSequence,
		ColorSequenceKeypoint = ColorSequenceKeypoint,
		NumberSequence = NumberSequence,
		NumberSequenceKeypoint = NumberSequenceKeypoint,
		NumberRange = NumberRange,
		BrickColor = roblox.BrickColor,
		Rect = roblox.Rect,
		Region3 = roblox.Region3,
		Ray = roblox.Ray,
		Font = roblox.Font,
		PhysicalProperties = roblox.PhysicalProperties,
		Enum = Enum,
		Random = { new = createRandom },
		TweenInfo = TweenInfoShim,
		task = taskLib,
		os = osShim,
		typeof = typeofShim,
		warn = function(...: any)
			-- Silenced by default during tests to keep output crisp; toggleable via env.EnableWarn
		end,
	}

	return {
		Clock = clock,
		Task = taskLib,
		Game = gameObject,
		Services = servicesMap,
		Globals = globals,
		CreateMockPlayer = createMockPlayer,
		DisconnectMockPlayer = disconnectMockPlayer,
		BuildCharacterRig = buildCharacterRig,
	}
end

return MockRoblox
