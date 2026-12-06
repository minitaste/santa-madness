--!strict
--[[
	TestAdapter.luau
	Strictly typed bridge used by all `.spec.luau` suites so tests run identically in:
	1. Headless Lune CLI (backed by MockRoblox + VirtualClock)
	2. Roblox Studio TestService (backed by real Engine instances + lightweight player/network mocks)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))

export type SentNetworkEvent = {
	Kind: "Client" | "Clients" | "AllClients" | "Server",
	Remote: Network.RemoteName,
	Player: Player?,
	Players: { Player }?,
	Args: { any },
}

export type NetworkSpyHandle = {
	Events: { SentNetworkEvent },
	Clear: (self: NetworkSpyHandle) -> (),
	FindLast: (self: NetworkSpyHandle, remote: Network.RemoteName, targetPlayer: Player?) -> SentNetworkEvent?,
	Count: (self: NetworkSpyHandle, remote: Network.RemoteName, targetPlayer: Player?) -> number,
	FireFromClient: (self: NetworkSpyHandle, player: Player, remote: Network.RemoteName, ...any) -> (),
}

export type BackendHooks = {
	IsHeadlessLune: boolean,
	AdvanceTime: (seconds: number) -> (),
	FlushDeferred: () -> (),
	Now: () -> number,
	CreatePlayer: (userId: number, name: string?, displayName: string?, spawnChar: boolean?) -> Player,
	DisconnectPlayer: (player: Player) -> (),
	BuildCharacterRig: (name: string, rigType: "R15" | "R6"?, cframe: CFrame?) -> Model,
	CreateMockDataStore: (name: string?) -> any,
	SetServerContext: (isServer: boolean, isStudio: boolean) -> (),
	GetMarketplaceMock: () -> any,
	GetTeleportMock: () -> any,
	SetPlaceInfo: (placeId: number, creatorId: number?, creatorType: Enum.CreatorType?) -> (),
	FireProximityPrompt: (prompt: ProximityPrompt, player: Player) -> (),
	FirePartTouched: (part: BasePart, hitPart: BasePart) -> (),
	FireToolActivated: (tool: Tool) -> (),
}

local TestAdapter = {}
local activeBackend: BackendHooks? = nil
local serverHandlersByRemote: { [string]: { (player: Player, ...any) -> () } } = {}
local activeSpy: NetworkSpyHandle? = nil

-- Default Studio fallback backend when running inside real Roblox Studio
local studioClockOffset = 0
local studioCreatedInstances: { Instance } = {}

local function createStudioFallbackPlayer(
	userId: number,
	name: string?,
	displayName: string?,
	spawnChar: boolean?
): Player
	local resolvedName = name or ("StudioTestPlr_" .. tostring(userId))
	local folder = Instance.new("Folder")
	folder.Name = resolvedName
	table.insert(studioCreatedInstances, folder)

	local backpack = Instance.new("Folder")
	backpack.Name = "Backpack"
	backpack.Parent = folder

	local charModel: Model? = nil
	if spawnChar ~= false then
		local char = Instance.new("Model")
		char.Name = resolvedName
		local hrp = Instance.new("Part")
		hrp.Name = "HumanoidRootPart"
		hrp.Size = Vector3.new(2, 2, 1)
		hrp.Anchored = true
		hrp.CFrame = CFrame.new(0, 6, 38)
		hrp.Parent = char
		char.PrimaryPart = hrp

		local head = Instance.new("Part")
		head.Name = "Head"
		head.Size = Vector3.new(2, 1, 1)
		head.Anchored = true
		head.CFrame = CFrame.new(0, 7.5, 38)
		head.Parent = char

		for _, limbName in ipairs({
			"UpperTorso",
			"LowerTorso",
			"LeftUpperArm",
			"LeftLowerArm",
			"RightUpperArm",
			"RightLowerArm",
			"LeftUpperLeg",
			"LeftLowerLeg",
			"RightUpperLeg",
			"RightLowerLeg",
		}) do
			local limb = Instance.new("Part")
			limb.Name = limbName
			limb.Size = Vector3.new(1, 1, 1)
			limb.Anchored = true
			limb.CFrame = CFrame.new(0, 6, 38)
			limb.Parent = char
		end

		local hum = Instance.new("Humanoid")
		hum.Parent = char
		char.Parent = Workspace
		table.insert(studioCreatedInstances, char)
		charModel = char
	end

	local charAddedBindable = Instance.new("BindableEvent")
	local charRemovingBindable = Instance.new("BindableEvent")
	local appearanceBindable = Instance.new("BindableEvent")
	table.insert(studioCreatedInstances, charAddedBindable)
	table.insert(studioCreatedInstances, charRemovingBindable)
	table.insert(studioCreatedInstances, appearanceBindable)

	local friendsMap: { [number]: boolean } = {}
	local joinData: { [string]: any } = {}
	local parentVal: Instance? = Players

	local proxy: any = setmetatable({
		_friendsMap = friendsMap,
		_joinData = joinData,
	}, {
		__index = function(self, k: string): any
			if k == "UserId" then
				return userId
			elseif k == "Name" then
				return resolvedName
			elseif k == "DisplayName" then
				return displayName or resolvedName
			elseif k == "Character" then
				return charModel
			elseif k == "Parent" then
				return parentVal
			elseif k == "CharacterAdded" then
				return charAddedBindable.Event
			elseif k == "CharacterRemoving" then
				return charRemovingBindable.Event
			elseif k == "CharacterAppearanceLoaded" then
				return appearanceBindable.Event
			elseif k == "SetAttribute" then
				return function(_s: any, attr: string, val: any)
					folder:SetAttribute(attr, val)
				end
			elseif k == "GetAttribute" then
				return function(_s: any, attr: string): any
					return folder:GetAttribute(attr)
				end
			elseif k == "FindFirstChild" then
				return function(_s: any, childName: string, rec: boolean?): Instance?
					return folder:FindFirstChild(childName, rec)
				end
			elseif k == "FindFirstChildOfClass" then
				return function(_s: any, cls: string): Instance?
					if cls == "Backpack" then
						return backpack
					end
					return folder:FindFirstChildOfClass(cls)
				end
			elseif k == "IsFriendsWith" then
				return function(_s: any, otherId: number): boolean
					return self._friendsMap[otherId] == true
				end
			elseif k == "GetJoinData" then
				return function(_s: any): any
					return self._joinData
				end
			end
			return (folder :: any)[k]
		end,
		__newindex = function(_self, k: string, v: any)
			if k == "Character" then
				charModel = v
			elseif k == "Parent" then
				parentVal = v
			else
				(folder :: any)[k] = v
			end
		end,
	})

	return proxy :: Player
end

function TestAdapter.BindBackend(hooks: BackendHooks)
	activeBackend = hooks
end

function TestAdapter.IsHeadlessLune(): boolean
	return if activeBackend then activeBackend.IsHeadlessLune else false
end

function TestAdapter.Now(): number
	if activeBackend then
		return activeBackend.Now()
	end
	return os.clock() + studioClockOffset
end

function TestAdapter.AdvanceTime(seconds: number)
	if activeBackend then
		activeBackend.AdvanceTime(seconds)
	else
		studioClockOffset += seconds
		task.wait(math.min(0.05, math.max(0.01, seconds)))
	end
end

function TestAdapter.FlushDeferred()
	if activeBackend then
		activeBackend.FlushDeferred()
	else
		task.wait()
	end
end

function TestAdapter.CreatePlayer(
	userId: number,
	name: string?,
	displayName: string?,
	spawnChar: boolean?
): Player
	if activeBackend then
		return activeBackend.CreatePlayer(userId, name, displayName, spawnChar)
	end
	return createStudioFallbackPlayer(userId, name, displayName, spawnChar)
end

function TestAdapter.DisconnectPlayer(player: Player)
	if activeBackend then
		activeBackend.DisconnectPlayer(player)
	else
		(player :: any).Parent = nil
	end
end

function TestAdapter.BuildCharacterRig(name: string, rigType: "R15" | "R6"?, cframe: CFrame?): Model
	if activeBackend then
		return activeBackend.BuildCharacterRig(name, rigType, cframe)
	end
	local plr = createStudioFallbackPlayer(99999, name, name, true)
	local char = plr.Character :: Model
	if cframe and char.PrimaryPart then
		char:PivotTo(cframe)
	end
	return char
end

function TestAdapter.CreateMockDataStore(name: string?): any
	if activeBackend then
		return activeBackend.CreateMockDataStore(name)
	end
	local storage: { [string]: any } = {}
	local store: any = {
		Name = name or "StudioMockStore",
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

function TestAdapter.SetServerContext(isServer: boolean, isStudio: boolean)
	if activeBackend then
		activeBackend.SetServerContext(isServer, isStudio)
	end
end

function TestAdapter.GetMarketplaceMock(): any
	if activeBackend then
		return activeBackend.GetMarketplaceMock()
	end
	return nil
end

function TestAdapter.GetTeleportMock(): any
	if activeBackend then
		return activeBackend.GetTeleportMock()
	end
	return nil
end

function TestAdapter.SetPlaceInfo(placeId: number, creatorId: number?, creatorType: Enum.CreatorType?)
	if activeBackend then
		activeBackend.SetPlaceInfo(placeId, creatorId, creatorType)
	end
end

function TestAdapter.FireProximityPrompt(prompt: ProximityPrompt, player: Player)
	if activeBackend then
		activeBackend.FireProximityPrompt(prompt, player)
	end
end

function TestAdapter.FirePartTouched(part: BasePart, hitPart: BasePart)
	if activeBackend then
		activeBackend.FirePartTouched(part, hitPart)
	end
end

function TestAdapter.FireToolActivated(tool: Tool)
	if activeBackend then
		activeBackend.FireToolActivated(tool)
	end
end

function TestAdapter.InstallNetworkSpy(): NetworkSpyHandle
	local events: { SentNetworkEvent } = {}
	table.clear(serverHandlersByRemote)

	local spy: NetworkSpyHandle = {
		Events = events,
		Clear = function(self: NetworkSpyHandle)
			table.clear(self.Events)
		end,
		FindLast = function(self: NetworkSpyHandle, remote: Network.RemoteName, targetPlayer: Player?): SentNetworkEvent?
			for i = #self.Events, 1, -1 do
				local ev = self.Events[i]
				if ev.Remote == remote then
					if not targetPlayer then
						return ev
					end
					if ev.Player == targetPlayer then
						return ev
					end
					if ev.Players then
						for _, p in ipairs(ev.Players) do
							if p == targetPlayer then
								return ev
							end
						end
					end
				end
			end
			return nil
		end,
		Count = function(self: NetworkSpyHandle, remote: Network.RemoteName, targetPlayer: Player?): number
			local total = 0
			for _, ev in ipairs(self.Events) do
				if ev.Remote == remote then
					if not targetPlayer or ev.Player == targetPlayer then
						total += 1
					elseif ev.Players then
						for _, p in ipairs(ev.Players) do
							if p == targetPlayer then
								total += 1
								break
							end
						end
					end
				end
			end
			return total
		end,
		FireFromClient = function(_self: NetworkSpyHandle, player: Player, remote: Network.RemoteName, ...: any)
			local list = serverHandlersByRemote[remote :: string]
			if list then
				for _, cb in ipairs(table.clone(list)) do
					cb(player, ...)
				end
			end
		end,
	}

	Network._ResetForTests()
	Network._SetTransportOverrideForTests({
		IsServer = true,
		FireServer = function(name: Network.RemoteName, ...: any)
			table.insert(events, {
				Kind = "Server",
				Remote = name,
				Player = nil,
				Players = nil,
				Args = { ... },
			})
		end,
		FireClient = function(name: Network.RemoteName, player: Player, ...: any)
			table.insert(events, {
				Kind = "Client",
				Remote = name,
				Player = player,
				Players = nil,
				Args = { ... },
			})
		end,
		FireClients = function(name: Network.RemoteName, players: { Player }, ...: any)
			local delivered: { Player } = {}
			for _, p in ipairs(players) do
				if p and p.Parent then
					table.insert(delivered, p)
				end
			end
			table.insert(events, {
				Kind = "Clients",
				Remote = name,
				Player = nil,
				Players = delivered,
				Args = { ... },
			})
		end,
		FireAllClients = function(name: Network.RemoteName, ...: any)
			table.insert(events, {
				Kind = "AllClients",
				Remote = name,
				Player = nil,
				Players = nil,
				Args = { ... },
			})
		end,
		OnServerEvent = function(name: Network.RemoteName, callback: (player: Player, ...any) -> ()): RBXScriptConnection
			local key = name :: string
			local list = serverHandlersByRemote[key]
			if not list then
				list = {}
				serverHandlersByRemote[key] = list
			end
			table.insert(list, callback)
			local conn: any = {
				Connected = true,
				Disconnect = function(self: any)
					self.Connected = false
					local cur = serverHandlersByRemote[key]
					if cur then
						for idx, fn in ipairs(cur) do
							if fn == callback then
								table.remove(cur, idx)
								break
							end
						end
					end
				end,
			}
			return conn :: RBXScriptConnection
		end,
	})
	Network.Init()

	activeSpy = spy
	return spy
end

function TestAdapter.GetActiveSpy(): NetworkSpyHandle?
	return activeSpy
end

--[[
	Resets all game services, Workspace children, Players, and mock services to a clean slate.
]]
function TestAdapter.ResetAllState(): NetworkSpyHandle
	TestAdapter.SetServerContext(true, true)
	TestAdapter.SetPlaceInfo(0, 999001, Enum.CreatorType.User)

	local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
	local DataService = require(Services:WaitForChild("DataService")) :: any
	local ShopService = require(Services:WaitForChild("ShopService")) :: any
	local MonetizationService = require(Services:WaitForChild("MonetizationService")) :: any
	local NPCService = require(Services:WaitForChild("NPCService")) :: any
	local HouseService = require(Services:WaitForChild("HouseService")) :: any
	local MatchService = require(Services:WaitForChild("MatchService")) :: any
	local LobbyMatchmaker = require(Services:WaitForChild("LobbyMatchmaker")) :: any
	local LobbyParkourService = require(Services:WaitForChild("LobbyParkourService")) :: any
	local TutorialService = require(Services:WaitForChild("TutorialService")) :: any
	local EmoteService = require(Services:WaitForChild("EmoteService")) :: any
	local ServerTransferService = require(Services:WaitForChild("ServerTransferService")) :: any

	local UnlimitedAccessConfig = require(
		ServerScriptService:WaitForChild("Server"):WaitForChild("Config"):WaitForChild("UnlimitedAccessConfig")
	) :: any
	UnlimitedAccessConfig.Enabled = false

	TutorialService:_ResetForTests()
	LobbyMatchmaker:_ResetForTests()
	MatchService:_ResetForTests(true)
	HouseService:_ResetForTests(true)
	NPCService:_ResetForTests(true)
	ShopService:_ResetForTests()
	MonetizationService:_ResetForTests(true)
	EmoteService:_ResetForTests()
	LobbyParkourService:_ResetForTests()
	ServerTransferService:_ResetForTests(nil, true)
	DataService:_ResetForTests(nil, true, true)

	local ClientTestable = ReplicatedStorage:FindFirstChild("ClientTestable")
	if ClientTestable then
		local Util = ClientTestable:FindFirstChild("Util")
		local priceCacheInst = if Util then Util:FindFirstChild("PriceCache") else nil
		if priceCacheInst then
			local PriceCache = require(priceCacheInst) :: any
			PriceCache._ResetForTests()
		end
	end

	-- Clear mock players & temporary Workspace geometry
	if TestAdapter.IsHeadlessLune() then
		for _, plr in ipairs(Players:GetPlayers()) do
			TestAdapter.DisconnectPlayer(plr)
		end
		for _, child in ipairs(Workspace:GetChildren()) do
			if child.Name ~= "Camera" then
				child:Destroy()
			end
		end
		local mp = TestAdapter.GetMarketplaceMock()
		if mp then
			mp:_Reset()
		end
		local tp = TestAdapter.GetTeleportMock()
		if tp then
			tp:_Reset()
		end
	else
		for _, inst in ipairs(studioCreatedInstances) do
			if inst.Parent then
				inst:Destroy()
			end
		end
		table.clear(studioCreatedInstances)
	end

	local spy = TestAdapter.InstallNetworkSpy()
	return spy
end

--[[
	Boots and wires the core Server Services in deterministic init.server.luau order on top of the active NetworkSpy.
]]
function TestAdapter.BootCoreServices(customDataStore: any?): NetworkSpyHandle
	local spy = TestAdapter.ResetAllState()

	local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
	local DataService = require(Services:WaitForChild("DataService")) :: any
	local ShopService = require(Services:WaitForChild("ShopService")) :: any
	local MonetizationService = require(Services:WaitForChild("MonetizationService")) :: any
	local ScoreService = require(Services:WaitForChild("ScoreService")) :: any
	local NPCService = require(Services:WaitForChild("NPCService")) :: any
	local HouseService = require(Services:WaitForChild("HouseService")) :: any
	local MatchService = require(Services:WaitForChild("MatchService")) :: any
	local ServerTransferService = require(Services:WaitForChild("ServerTransferService")) :: any
	local LobbyMatchmaker = require(Services:WaitForChild("LobbyMatchmaker")) :: any
	local TutorialService = require(Services:WaitForChild("TutorialService")) :: any
	local EmoteService = require(Services:WaitForChild("EmoteService")) :: any

	if customDataStore then
		DataService:_ResetForTests(customDataStore, false, true)
	else
		DataService:_ResetForTests(TestAdapter.CreateMockDataStore("BootStore"), false, true)
	end

	ShopService:Init()
	MonetizationService:Init()
	ScoreService:Init()
	NPCService:Init()
	HouseService:Init()
	MatchService:Init()
	ServerTransferService:Init()
	-- Register lightweight Lobby stations rather than building 1,000+ decorative lobby parts on every unit test
	LobbyMatchmaker:_BindNetworkForTests()
	LobbyMatchmaker:_RegisterStationForTests("Station_1")
	LobbyMatchmaker:_RegisterStationForTests("Station_2")
	TutorialService:Init()
	TutorialService:_SetAutoStartEnabledForTests(false)
	EmoteService:Init()

	return spy
end

return TestAdapter
