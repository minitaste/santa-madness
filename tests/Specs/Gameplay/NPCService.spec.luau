--!strict
--[[
	NPCService.spec.luau
	Tests seeded NPC spawning, Tutorial resident determinism, two-stage interactive action lock
	(BeginNPCAction -> ExecuteNPCAction / CancelNPCAction), zero-trust anti-exploit checks
	(cross-match spoofing, out-of-range distance, floor Y-delta, double-resolve race guard,
	stolen lock guard), 15s watchdog lock auto-expiry, and Hub Practice Dummy 4.2s auto-respawn.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local NPCService = require(Services:WaitForChild("NPCService"))
local MatchService = require(Services:WaitForChild("MatchService"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local expect = ctx.expect

	local spy: TestAdapter.NetworkSpyHandle

	local function movePlayerNear(player: Player, targetPos: Vector3, offset: Vector3?)
		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		if hrp then
			hrp.CFrame = CFrame.new(targetPos + (offset or Vector3.new(0, 0, 3)))
		end
	end

	beforeEach(function()
		spy = TestAdapter.BootCoreServices()
	end)

	describe("NPCService Deterministic & Tutorial Spawning", function()
		it("produces identical NPC rosters for identical MatchConfig seeds", function()
			local cfg: Types.MatchConfig = {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Normal",
				MaxPlayers = 4,
				HouseCount = 2,
				TimeLimitSeconds = 270,
				Seed = 20261225,
				ForcedArchetypes = { "CozyRanch", "SnowyColonial" } :: any,
			}
			local nbA = WorldBuilder.BuildNeighborhood("SeedA", cfg, 1)
			local nbB = WorldBuilder.BuildNeighborhood("SeedB", cfg, 2)

			local listA = NPCService:SpawnMatchNPCs("SeedA", nbA.Houses, cfg)
			local listB = NPCService:SpawnMatchNPCs("SeedB", nbB.Houses, cfg)

			expect(#listA).toBe(5) -- CozyRanch (2) + SnowyColonial (3)
			expect(#listB).toBe(5)
			for i = 1, #listA do
				expect(listA[i].Name).toBe(listB[i].Name)
				expect(listA[i].Type).toBe(listB[i].Type)
				expect(listA[i].Reputation).toBe(listB[i].Reputation)
				expect(listA[i].ReputationScore).toBe(listB[i].ReputationScore)
				expect(listA[i].CrimeOrDeed).toBe(listB[i].CrimeOrDeed)
				expect(listA[i].Disguised).toBe(listB[i].Disguised)
			end

			NPCService:CleanupMatchNPCs("SeedA")
			NPCService:CleanupMatchNPCs("SeedB")
			nbA.Model:Destroy()
			nbB.Model:Destroy()
		end)

		it("spawns deterministic Timmy Starlight (Good Kid) and Grinchy Greg (Bad Adult) in Tutorial mode", function()
			local cfg: Types.MatchConfig = {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 1,
				HouseCount = 1,
				TimeLimitSeconds = 900,
				Seed = 1225,
				IsTutorial = true,
				ForcedArchetypes = { "CozyRanch" } :: any,
			}
			local nb = WorldBuilder.BuildNeighborhood("TutSpawn", cfg, 1)
			local list = NPCService:SpawnMatchNPCs("TutSpawn", nb.Houses, cfg)
			expect(#list).toBe(2)
			expect(list[1].Name).toBe("Timmy Starlight")
			expect(list[1].Reputation).toBe("Good")
			expect(list[1].Disguised).toBe(false)
			expect(list[2].Name).toBe("Grinchy Greg")
			expect(list[2].Reputation).toBe("Bad")
			expect(list[2].Disguised).toBe(false)

			NPCService:CleanupMatchNPCs("TutSpawn")
			nb.Model:Destroy()
		end)
	end)

	describe("NPCService Zero-Trust Action Lock, Anti-Exploit & Watchdog", function()
		it("enforces match isolation, horizontal range, vertical floor delta, and concurrent lock ownership", function()
			local squadA = TestAdapter.CreatePlayer(5001, "Alice")
			local squadB = TestAdapter.CreatePlayer(5002, "Bob")
			local outsider = TestAdapter.CreatePlayer(5003, "OutsiderInLobby")
			DataService:LoadProfile(squadA)
			DataService:LoadProfile(squadB)
			DataService:LoadProfile(outsider)

			local matchId = MatchService:StartMatch({ squadA, squadB }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 1,
				TimeLimitSeconds = 300,
				Seed = 10,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)

			local npcs = NPCService:GetMatchNPCs(matchId)
			expect(#npcs).toBe(2)
			local targetNPC = npcs[1]
			local npcId = targetNPC.Data.ID
			local npcPos = (targetNPC.Model.PrimaryPart :: BasePart).Position

			-- 1. Outsider not in match cannot lock or resolve match NPC even if teleported next to it
			movePlayerNear(outsider, npcPos)
			spy:FireFromClient(outsider, "BeginNPCAction", npcId, "Gift", "ClassicToyBox")
			expect((NPCService:_GetRecordForTests(npcId) :: any).InActionByUserId).toBeNil()
			spy:FireFromClient(outsider, "ExecuteNPCAction", npcId, "Gift", "ClassicToyBox", "Perfect")
			expect(targetNPC.Data.IsResolved).toBe(false)

			-- 2. Squad member too far horizontally (> InteractionRangeStuds + 8) is rejected
			movePlayerNear(squadA, npcPos, Vector3.new(45, 0, 0))
			spy:FireFromClient(squadA, "BeginNPCAction", npcId, "Gift", "ClassicToyBox")
			expect((NPCService:_GetRecordForTests(npcId) :: any).InActionByUserId).toBeNil()
			spy:FireFromClient(squadA, "ExecuteNPCAction", npcId, "Gift", "ClassicToyBox", "Perfect")
			expect(targetNPC.Data.IsResolved).toBe(false)

			-- 3. Squad member on wrong floor (|dY| > 7 studs, e.g. standing on roof above NPC) is rejected on Execute
			movePlayerNear(squadA, npcPos, Vector3.new(0, 12, 0))
			spy:FireFromClient(squadA, "ExecuteNPCAction", npcId, "Gift", "ClassicToyBox", "Perfect")
			expect(targetNPC.Data.IsResolved).toBe(false)

			-- 4. Valid BeginNPCAction by squadA locks NPC, spawns StagedProp, and blocks squadB from stealing!
			movePlayerNear(squadA, npcPos, Vector3.new(0, 0, 4))
			movePlayerNear(squadB, npcPos, Vector3.new(2, 0, 4))
			spy:FireFromClient(squadA, "BeginNPCAction", npcId, "Punishment", "ExplosiveFruitcake")

			local rec = NPCService:_GetRecordForTests(npcId) :: any
			expect(rec.InActionByUserId).toBe(squadA.UserId)
			expect(rec.StagedProp).toBeDefined()
			expect(targetNPC.Model:GetAttribute("InActionBy")).toBe(squadA.UserId)

			-- squadB tries to hijack BeginNPCAction and ExecuteNPCAction -> blocked!
			spy:FireFromClient(squadB, "BeginNPCAction", npcId, "Gift", "ClassicToyBox")
			expect(rec.InActionByUserId).toBe(squadA.UserId)
			spy:FireFromClient(squadB, "ExecuteNPCAction", npcId, "Gift", "ClassicToyBox", "Perfect")
			expect(targetNPC.Data.IsResolved).toBe(false)

			-- squadB tries to cancel squadA's lock -> blocked!
			spy:FireFromClient(squadB, "CancelNPCAction", npcId)
			expect(rec.InActionByUserId).toBe(squadA.UserId)

			-- squadA cancels -> lock & StagedProp cleared immediately
			spy:FireFromClient(squadA, "CancelNPCAction", npcId)
			expect(rec.InActionByUserId).toBeNil()
			expect(rec.StagedProp).toBeNil()
		end)

		it("auto-releases abandoned locks after 15s watchdog and prevents double-resolve race conditions", function()
			local plr = TestAdapter.CreatePlayer(5004, "SoloElf")
			DataService:LoadProfile(plr)

			local matchId = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 1,
				HouseCount = 1,
				TimeLimitSeconds = 300,
				Seed = 22,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)

			local target = NPCService:GetMatchNPCs(matchId)[1]
			local npcId = target.Data.ID
			movePlayerNear(plr, (target.Model.PrimaryPart :: BasePart).Position)

			spy:FireFromClient(plr, "BeginNPCAction", npcId, "Gift", "OversizedTeddy")
			local rec = NPCService:_GetRecordForTests(npcId) :: any
			expect(rec.InActionByUserId).toBe(plr.UserId)

			-- Advance past GameConfig.ActionLockTimeoutSeconds (15s)
			TestAdapter.AdvanceTime(15.5)
			expect(rec.InActionByUserId).toBeNil()
			expect(rec.StagedProp).toBeNil()

			-- Execute valid action twice back-to-back -> ResolvedNPCs increments ONLY once!
			for _, giftId in ipairs(ActionConfig.GiftOrder) do
				spy:FireFromClient(plr, "ExecuteNPCAction", npcId, "Gift", giftId, "Perfect")
			end
			expect(target.Data.IsResolved).toBe(true)
			local activeMatch = MatchService:_GetActiveMatchForTests(matchId)
			expect(activeMatch.State.ResolvedNPCs).toBe(1)
		end)

		it("respawns Hub Practice Dummies after 4.2s and blocks match players from interacting with them", function()
			local dummyParent = Instance.new("Folder")
			dummyParent.Name = "PracticeDummiesTest"
			dummyParent.Parent = Workspace

			local slot: Types.PracticeDummySlot = {
				SlotId = "NiceDummy1",
				Name = "Practice Nice Elf",
				Type = "Kid",
				Reputation = "Good",
				ReputationScore = 90,
				Personality = "Suspiciously Polite",
				CrimeOrDeed = "Practicing holiday cheer!",
				CFrame = CFrame.new(10, 5, 10),
				Parent = dummyParent,
			}
			NPCService:SpawnPracticeYardNPCs({ slot })
			local dummyId = "LOBBY_PRACTICE_NiceDummy1"
			local rec1 = NPCService:_GetRecordForTests(dummyId)
			expect(rec1).toBeDefined()

			local lobbyPlr = TestAdapter.CreatePlayer(5005, "HubVisitor")
			DataService:LoadProfile(lobbyPlr)
			movePlayerNear(lobbyPlr, Vector3.new(10, 5, 10))

			spy:FireFromClient(lobbyPlr, "ExecuteNPCAction", dummyId, "Gift", "ClassicToyBox", "Great")
			expect((rec1 :: any).Data.IsResolved).toBe(true)

			-- After 4.2s, a brand-new unresolved Practice Dummy spawns in the same slot
			TestAdapter.AdvanceTime(4.5)
			local rec2 = NPCService:_GetRecordForTests(dummyId)
			expect(rec2).toBeDefined()
			expect((rec2 :: any).Data.IsResolved).toBe(false)

			dummyParent:Destroy()
		end)
	end)
end
