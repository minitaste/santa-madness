--!strict
--[[
	run_tests.luau
	Headless Lune CLI test runner for SANTA MADNESS.
	Constructs the Rojo DataModel in MockRoblox, binds custom Luau module loading
	with VirtualClock + MockRoblox globals, discovers all `tests/Specs/**/*.spec.luau`
	modules, and reports results with exit code 0 (pass) or 1 (fail).
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local stdio = require("@lune/stdio")

local MockRoblox = require("../tests/Harness/MockRoblox")

local env = MockRoblox.CreateEnvironment()
local InstanceShim = env.Globals.Instance

-- Module registry mapping MockInstance ModuleScript -> filesystem path & cached export
local modulePathByInstance: { [any]: string } = {}
local loadedModules: { [any]: any } = {}
local loadingInProgress: { [any]: boolean } = {}

local function mountDirectoryIntoTree(fsDir: string, parentInstance: any)
	if not fs.isDir(fsDir) then
		return
	end
	local entries = fs.readDir(fsDir)
	table.sort(entries)

	for _, entry in ipairs(entries) do
		local fullPath = fsDir .. "/" .. entry
		if fs.isDir(fullPath) then
			local initModulePath = fullPath .. "/init.luau"
			if fs.isFile(initModulePath) then
				local modInst = InstanceShim.new("ModuleScript", parentInstance)
				modInst.Name = entry
				modulePathByInstance[modInst] = initModulePath
				mountDirectoryIntoTree(fullPath, modInst)
			else
				local folder = InstanceShim.new("Folder", parentInstance)
				folder.Name = entry
				mountDirectoryIntoTree(fullPath, folder)
			end
		elseif string.sub(entry, -5) == ".luau" then
			-- Skip .server.luau and .client.luau auto-runners when mounting library folders
			if string.sub(entry, -12) ~= ".server.luau" and string.sub(entry, -12) ~= ".client.luau" then
				local modName = string.sub(entry, 1, -6)
				local modInst = InstanceShim.new("ModuleScript", parentInstance)
				modInst.Name = modName
				modulePathByInstance[modInst] = fullPath
			end
		end
	end
end

-- Build exact Rojo tree matching test.project.json
local ReplicatedStorage = env.Game:GetService("ReplicatedStorage")
local sharedFolder = InstanceShim.new("Folder", ReplicatedStorage)
sharedFolder.Name = "Shared"
mountDirectoryIntoTree("src/shared", sharedFolder)

local clientTestable = InstanceShim.new("Folder", ReplicatedStorage)
clientTestable.Name = "ClientTestable"
local clientUIFolder = InstanceShim.new("Folder", clientTestable)
clientUIFolder.Name = "UI"
mountDirectoryIntoTree("src/client/UI", clientUIFolder)
local clientUtilFolder = InstanceShim.new("Folder", clientTestable)
clientUtilFolder.Name = "Util"
mountDirectoryIntoTree("src/client/Util", clientUtilFolder)

local ServerScriptService = env.Game:GetService("ServerScriptService")
local serverRoot = InstanceShim.new("Folder", ServerScriptService)
serverRoot.Name = "Server"
local serverConfigFolder = InstanceShim.new("Folder", serverRoot)
serverConfigFolder.Name = "Config"
mountDirectoryIntoTree("src/server/Config", serverConfigFolder)
local serverServicesFolder = InstanceShim.new("Folder", serverRoot)
serverServicesFolder.Name = "Services"
mountDirectoryIntoTree("src/server/Services", serverServicesFolder)

local TestService = env.Game:GetService("TestService")
local testsRoot = InstanceShim.new("Folder", TestService)
testsRoot.Name = "SantaMadnessTests"
local frameworkFolder = InstanceShim.new("Folder", testsRoot)
frameworkFolder.Name = "Framework"
mountDirectoryIntoTree("tests/Framework", frameworkFolder)
local helpersFolder = InstanceShim.new("Folder", testsRoot)
helpersFolder.Name = "Helpers"
mountDirectoryIntoTree("tests/Helpers", helpersFolder)
local specsFolder = InstanceShim.new("Folder", testsRoot)
specsFolder.Name = "Specs"
mountDirectoryIntoTree("tests/Specs", specsFolder)

local NIL_SENTINEL = newproxy(false)

local function requireRobloxModule(target: any): any
	if type(target) ~= "table" or not target._isMockInstance then
		error(string.format("[require] Expected ModuleScript Instance, got %s (%s)", typeof(target), tostring(target)), 2)
	end
	local fsPath = modulePathByInstance[target]
	if not fsPath then
		error(string.format("[require] Instance '%s' (%s) is not a registered ModuleScript", tostring(target), target.ClassName), 2)
	end

	local cached = loadedModules[target]
	if cached ~= nil then
		if cached == NIL_SENTINEL then
			return nil
		end
		return cached
	end

	if loadingInProgress[target] then
		error(string.format("[require] Circular dependency detected while loading '%s'", fsPath), 2)
	end
	loadingInProgress[target] = true

	local source = fs.readFile(fsPath)
	local bytecode = luau.compile(source, {
		optimizationLevel = 1,
		debugLevel = 2,
	})

	local fenv: { [string]: any } = {
		script = target,
		require = requireRobloxModule,
	}
	for k, v in pairs(env.Globals) do
		fenv[k] = v
	end

	local chunk = luau.load(bytecode, {
		debugName = "@" .. fsPath,
		environment = fenv,
		injectGlobals = true,
	})

	local result = chunk()
	loadingInProgress[target] = nil
	loadedModules[target] = if result == nil then NIL_SENTINEL else result
	return result
end

-- Bind Lune MockRoblox backend into TestAdapter
local TestAdapter = requireRobloxModule(helpersFolder:FindFirstChild("TestAdapter"))
TestAdapter.BindBackend({
	IsHeadlessLune = true,
	AdvanceTime = function(seconds: number)
		env.Clock:Advance(seconds)
	end,
	FlushDeferred = function()
		env.Clock:FlushDeferred()
	end,
	Now = function(): number
		return env.Clock:Now()
	end,
	CreatePlayer = function(userId: number, name: string?, displayName: string?, spawnChar: boolean?)
		return env.CreateMockPlayer(userId, name, displayName, spawnChar)
	end,
	DisconnectPlayer = function(player: any)
		env.DisconnectMockPlayer(player)
	end,
	BuildCharacterRig = function(name: string, rigType: "R15" | "R6"?, cframe: any?)
		return env.BuildCharacterRig(name, rigType, cframe)
	end,
	CreateMockDataStore = function(name: string?)
		return env.Services.DataStoreService.CreateMockStore(name)
	end,
	SetServerContext = function(isServer: boolean, isStudio: boolean)
		env.Services.RunService._SetContext(isServer, isStudio)
	end,
	GetMarketplaceMock = function()
		return env.Services.MarketplaceService
	end,
	GetTeleportMock = function()
		return env.Services.TeleportService
	end,
	SetPlaceInfo = function(placeId: number, creatorId: number?, creatorType: any?)
		env.Game.PlaceId = placeId
		if creatorId ~= nil then
			env.Game.CreatorId = creatorId
		end
		if creatorType ~= nil then
			env.Game.CreatorType = creatorType
		end
	end,
	FireProximityPrompt = function(prompt: any, player: any)
		if prompt and prompt.Enabled then
			prompt.Triggered:Fire(player)
			env.Services.ProximityPromptService.PromptTriggered:Fire(prompt, player)
		end
	end,
	FirePartTouched = function(part: any, hitPart: any)
		if part and part.Touched then
			part.Touched:Fire(hitPart)
		end
	end,
	FireToolActivated = function(tool: any)
		if tool and tool.Activated then
			tool.Activated:Fire()
		end
	end,
})

-- Discover all `.spec` ModuleScripts under TestService.SantaMadnessTests.Specs
local specModules: { { Name: string, Register: any } } = {}
local function collectSpecs(folder: any, prefix: string)
	for _, child in ipairs(folder:GetChildren()) do
		if child.ClassName == "Folder" then
			local nextPrefix = if prefix ~= "" then (prefix .. "/" .. child.Name) else child.Name
			collectSpecs(child, nextPrefix)
		elseif child.ClassName == "ModuleScript" and string.sub(child.Name, -5) == ".spec" then
			local displayName = if prefix ~= "" then (prefix .. "/" .. child.Name) else child.Name
			local registerFn = requireRobloxModule(child)
			table.insert(specModules, {
				Name = displayName,
				Register = registerFn,
			})
		end
	end
end

collectSpecs(specsFolder, "")

local filterArg: string? = nil
for _, arg in ipairs(process.args) do
	if arg ~= "--" and arg ~= "" then
		filterArg = arg
		break
	end
end

local SpecRunner = requireRobloxModule(frameworkFolder:FindFirstChild("SpecRunner"))

print(string.format("🎅 Running SANTA MADNESS Headless Suite (%d spec files)...", #specModules))
local wallStart = os.clock()
local summary = SpecRunner.RunModules(specModules, filterArg, function(line: string)
	print(line)
end)
local wallElapsed = os.clock() - wallStart

print("")
print(
	string.format(
		"Summary: %d passed, %d failed, %d skipped (%.3fs)",
		summary.Passed,
		summary.Failed,
		summary.Skipped,
		wallElapsed
	)
)

if summary.Failed > 0 then
	stdio.ewrite("\n❌ FAILURES:\n")
	for _, fail in ipairs(summary.Failures) do
		stdio.ewrite(string.format("\n● %s\n%s\n", fail.FullName, fail.ErrorMessage))
	end
	process.exit(1)
end

print("✅ All tests passed!")
