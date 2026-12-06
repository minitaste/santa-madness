--!strict
--[[
	Network.spec.luau
	Tests the typed RemoteEvent registry (`Network.luau`):
	- Idempotent server folder/remote creation & reuse
	- Role boundary guards (client vs server assertions)
	- Disconnected player filtering in FireClients
	- Unknown remote name assertion
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local afterEach = ctx.afterEach
	local expect = ctx.expect

	beforeEach(function()
		TestAdapter.SetServerContext(true, true)
		Network._ResetForTests()
	end)

	afterEach(function()
		TestAdapter.SetServerContext(true, true)
		Network._ResetForTests()
	end)

	describe("Network Initialization & Registry", function()
		it("creates SantaSquadNetwork folder and all 30 RemoteEvents idempotently on server", function()
			Network.Init()
			local folder = ReplicatedStorage:FindFirstChild("SantaSquadNetwork")
			expect(folder).toBeDefined()
			expect(#(folder :: Instance):GetChildren()).toBe(#Network.REMOTE_NAMES)

			local firstPartyRemote = Network.GetRemote("PartyAction")
			expect(firstPartyRemote).toBeDefined()
			expect(firstPartyRemote:IsA("RemoteEvent")).toBe(true)

			-- Calling Init() a second time must be a no-op and preserve existing instances
			Network.Init()
			expect(Network.GetRemote("PartyAction")).toBe(firstPartyRemote)
		end)

		it("reuses pre-existing SantaSquadNetwork RemoteEvents if already present", function()
			local folder = Instance.new("Folder")
			folder.Name = "SantaSquadNetwork"
			folder.Parent = ReplicatedStorage

			local prebuilt = Instance.new("RemoteEvent")
			prebuilt.Name = "ShopAction"
			prebuilt.Parent = folder

			Network.Init()
			expect(Network.GetRemote("ShopAction")).toBe(prebuilt)
			expect(#folder:GetChildren()).toBe(#Network.REMOTE_NAMES)
		end)

		it("throws a clear error when requesting an unknown RemoteEvent name", function()
			expect(function()
				Network.GetRemote("TotallyFakeRemote" :: any)
			end).toThrow("Unknown RemoteEvent")
		end)
	end)

	describe("Network Role Guards & Disconnected Player Filtering", function()
		it("rejects client-only APIs on server and server-only APIs on client", function()
			Network.Init()

			-- Server context cannot call FireServer / OnClientEvent
			expect(function()
				Network.FireServer("ShopAction", "Sync")
			end).toThrow("client")
			expect(function()
				Network.OnClientEvent("ShopFeedback", function() end)
			end).toThrow("client")

			-- Switch to Client context via transport override
			Network._SetTransportOverrideForTests({
				IsServer = false,
				FireServer = function() end,
				OnClientEvent = function(): any
					return { Connected = true, Disconnect = function() end }
				end,
			})

			expect(function()
				Network.FireClient("ShopFeedback", {} :: any, true, "ok")
			end).toThrow("server")
			expect(function()
				Network.FireAllClients("PartyUpdated", {})
			end).toThrow("server")
			expect(function()
				Network.OnServerEvent("ShopAction", function() end)
			end).toThrow("server")
		end)

		it("delivers FireClients only to still-connected players (Parent ~= nil)", function()
			local deliveredTo: { Player } = {}
			Network._SetTransportOverrideForTests({
				IsServer = true,
				FireClient = function(_name, plr)
					table.insert(deliveredTo, plr)
				end,
			})
			Network.Init()

			local p1 = TestAdapter.CreatePlayer(101, "Alice")
			local p2 = TestAdapter.CreatePlayer(102, "Bob")
			local p3 = TestAdapter.CreatePlayer(103, "Charlie")
			TestAdapter.DisconnectPlayer(p2)

			Network.FireClients("HazardAlert", { p1, p2, p3 }, "Watch out!")
			expect(#deliveredTo).toBe(2)
			expect(deliveredTo[1]).toBe(p1)
			expect(deliveredTo[2]).toBe(p3)

			TestAdapter.DisconnectPlayer(p1)
			TestAdapter.DisconnectPlayer(p3)
		end)
	end)
end
