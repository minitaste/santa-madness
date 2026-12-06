--!strict
--[[
	WorldAndHouseBuilder.spec.luau
	Validates procedural 3D geometry & rig contracts across:
	- All 8 HouseArchetypeIds built via WorldBuilder.BuildNeighborhood / HouseBuilder
	- Basement plot skirt non-overlap vs non-basement yard slabs
	- WorldBuilder.BuildLobby (Sleigh Portals, Practice Yard slots, SantaTreasurePrompt)
	- NPCRigBuilder (Kid, Adult, Disguised rigs & face states)
	- OutfitBuilder across all 11 OutfitStyleIds on both R15 and R6 character rigs
	- BusRemovalRigBuilder and CutsceneRigBuilder
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local HouseConfig = require(Shared:WaitForChild("Config"):WaitForChild("HouseConfig"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local WorldBuilder = require(Shared:WaitForChild("Util"):WaitForChild("WorldBuilder"))
local NPCRigBuilder = require(Shared:WaitForChild("Util"):WaitForChild("NPCRigBuilder"))
local OutfitBuilder = require(Shared:WaitForChild("Util"):WaitForChild("OutfitBuilder"))
local BusRemovalRigBuilder = require(Shared:WaitForChild("Util"):WaitForChild("BusRemovalRigBuilder"))
local CutsceneRigBuilder = require(Shared:WaitForChild("Util"):WaitForChild("CutsceneRigBuilder"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local expect = ctx.expect

	local function isFiniteVec3(v: Vector3): boolean
		return v.X == v.X and v.Y == v.Y and v.Z == v.Z
			and math.abs(v.X) < 1e7 and math.abs(v.Y) < 1e7 and math.abs(v.Z) < 1e7
	end

	describe("WorldBuilder & HouseBuilder — All 8 Archetype Contracts", function()
		it("builds all 8 house archetypes with valid doors, chimneys, ladders, beacons, and NPC spawn slots", function()
			local cfg: Types.MatchConfig = {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Hard",
				MaxPlayers = 4,
				HouseCount = 8,
				TimeLimitSeconds = 220,
				Seed = 2026,
				ForcedArchetypes = HouseConfig.ArchetypeOrder,
			}

			local neighborhood = WorldBuilder.BuildNeighborhood("All8Archetypes", cfg, 1)
			expect(#neighborhood.Houses).toBe(8)
			expect(neighborhood.MinZ).toBeLessThan(neighborhood.MaxZ)

			for idx, house in ipairs(neighborhood.Houses) do
				local expectedId: any = HouseConfig.ArchetypeOrder[idx]
				local def = HouseConfig.GetArchetype(expectedId)

				expect(house.ArchetypeId).toBe(expectedId)
				expect(house.HasBasement).toBe(def.HasBasement)
				expect(house.Model).toBeDefined()
				expect(house.BeaconPart).toBeDefined()
				expect(house.StatusLabel).toBeDefined()
				expect(house.RoofLadderPart).toBeDefined()

				-- Chimney entry & fireplace escape contracts
				expect(house.ChimneyEntryPart).toBeDefined()
				expect((house.ChimneyEntryPart :: BasePart):FindFirstChild("ChimneyDropPrompt", true)).toBeDefined()
				expect(house.FireplaceLandingCFrame).toBeDefined()
				expect(house.FireplaceEscapePart).toBeDefined()
				expect((house.FireplaceEscapePart :: BasePart):FindFirstChild("FireplaceEscapePrompt", true)).toBeDefined()
				expect(house.ChimneyExitCFrame).toBeDefined()

				-- Door contracts: >=2 doors, exactly 1 locked FrontDoor with DoorPrompt & DoorPanel
				expect(#house.DoorModels).toBeGreaterThanOrEqual(2)
				local frontDoorCount = 0
				for _, doorModel in ipairs(house.DoorModels) do
					expect(doorModel:FindFirstChild("DoorPrompt", true)).toBeDefined()
					expect(doorModel:FindFirstChild("DoorPanel", true)).toBeDefined()
					if doorModel:GetAttribute("IsFrontDoor") == true then
						frontDoorCount += 1
					end
				end
				expect(frontDoorCount).toBe(1)

				-- SpawnSlots count & floor Y-band contracts
				expect(#house.SpawnSlots).toBe(def.NPCCount)
				for _, slot in ipairs(house.SpawnSlots) do
					expect(isFiniteVec3(slot.CFrame.Position)).toBe(true)
					expect(slot.RoomName ~= "").toBe(true)
					local relY = slot.CFrame.Position.Y - neighborhood.BaseOrigin.Y
					if slot.Floor == "Basement" then
						expect(def.HasBasement).toBe(true)
						expect(relY).toBeLessThan(-4)
					elseif slot.Floor == "Ground" then
						expect(relY).toBeGreaterThan(-2)
						expect(relY).toBeLessThan(12)
					elseif slot.Floor == "Upper" then
						expect(def.HasSecondFloor).toBe(true)
						expect(relY).toBeGreaterThan(10)
					end
				end

				-- Basement yard opening check vs solid yard slab
				if def.HasBasement then
					expect(neighborhood.Model:FindFirstChild(string.format("PlotYard_%d", idx))).toBeNil()
					expect(neighborhood.Model:FindFirstChild(string.format("PlotYard_%d_FrontSkirt", idx))).toBeDefined()
				else
					expect(neighborhood.Model:FindFirstChild(string.format("PlotYard_%d", idx))).toBeDefined()
				end

				-- Verify zero NaN CFrames or non-positive part dimensions across all parts in the house
				for _, desc in ipairs(house.Model:GetDescendants()) do
					if desc:IsA("BasePart") then
						expect(isFiniteVec3(desc.Position)).toBe(true)
						expect(desc.Size.X).toBeGreaterThan(0)
						expect(desc.Size.Y).toBeGreaterThan(0)
						expect(desc.Size.Z).toBeGreaterThan(0)
					end
				end
			end

			neighborhood.Model:Destroy()
		end)

		it("builds the North Pole Hub Lobby with Sleigh Portals, Practice Slots, and Parkour Treasure Chest", function()
			local lobbyModel, spawnCF, stations, practiceSlots = WorldBuilder.BuildLobby()
			expect(lobbyModel).toBeDefined()
			expect(isFiniteVec3(spawnCF.Position)).toBe(true)
			expect(#stations).toBeGreaterThanOrEqual(2)
			expect(#practiceSlots).toBeGreaterThanOrEqual(2)
			expect(lobbyModel:FindFirstChild("SantaTreasurePrompt", true)).toBeDefined()

			lobbyModel:Destroy()
		end)
	end)

	describe("Procedural Character Outfits & Articulated Rigs", function()
		it("builds all 11 OutfitStyleIds cleanly on both R15 and R6 character rigs", function()
			local r15Char = TestAdapter.BuildCharacterRig("OutfitTesterR15", "R15")
			local r6Char = TestAdapter.BuildCharacterRig("OutfitTesterR6", "R6")

			for _, skinId in ipairs(ShopConfig.SkinOrder) do
				local skinDef = ShopConfig.Skins[skinId]
				local r15Folder = Instance.new("Folder")
				r15Folder.Parent = r15Char
				local coat15 = OutfitBuilder.BuildOutfit(r15Char, r15Folder, skinDef)
				expect(coat15).toBeDefined()
				expect(#r15Folder:GetChildren()).toBeGreaterThan(0)
				r15Folder:Destroy()

				local r6Folder = Instance.new("Folder")
				r6Folder.Parent = r6Char
				local coat6 = OutfitBuilder.BuildOutfit(r6Char, r6Folder, skinDef)
				expect(coat6).toBeDefined()
				expect(#r6Folder:GetChildren()).toBeGreaterThan(0)
				r6Folder:Destroy()
			end

			r15Char:Destroy()
			r6Char:Destroy()
		end)

		it("builds articulated NPC, Guard Dog, Roaming Parent, Express Bus, and Sleigh Cutscene rigs", function()
			local root = Instance.new("Folder")
			local npcRig = NPCRigBuilder.BuildNPCRig({
				ID = "RigTest_1",
				Name = "Pippa Peppermint",
				Type = "Kid",
				Reputation = "Bad",
				ReputationScore = -70,
				Personality = "Cookie Hoarder",
				CrimeOrDeed = "Ate the gingerbread roof",
				HouseId = "H1",
				IsResolved = false,
				Disguised = true,
			}, CFrame.new(0, 5, 0), root)

			expect(npcRig.PrimaryPart).toBeDefined()
			expect(npcRig:GetAttribute("IsSantaSquadNPC")).toBe(true)
			expect(npcRig:GetAttribute("Disguised")).toBe(true)
			expect((npcRig.PrimaryPart :: BasePart):FindFirstChild("NPCActionPrompt")).toBeDefined()

			for _, state in ipairs({ "Idle", "Happy", "Shocked", "EvilGrin", "Crying", "Nervous", "Excited" }) do
				NPCRigBuilder.ApplyFaceState(npcRig, state :: Types.NPCFaceState)
			end
			NPCRigBuilder.SetEyeBlink(npcRig, true)
			NPCRigBuilder.SetEyeBlink(npcRig, false)

			local parentRig = WorldBuilder.BuildRoamingParentRig("ParentTest", CFrame.new(0, 5, 0), root)
			expect(parentRig.PrimaryPart).toBeDefined()
			expect((parentRig.PrimaryPart :: BasePart):FindFirstChild("PatrolRemovePrompt")).toBeDefined()

			local dogRig = WorldBuilder.BuildGuardDogRig("DogTest", 1, CFrame.new(0, 5, 0), 8.5, root)
			expect(dogRig.PrimaryPart).toBeDefined()

			local bus = BusRemovalRigBuilder.BuildBusRig(root, CFrame.new(0, 5, 0), 1)
			expect(bus.Root).toBeDefined()
			BusRemovalRigBuilder.SetBusDoorOpen(bus, 1)
			BusRemovalRigBuilder.SetBusWheelSpin(bus, 3.14)
			local crew = BusRemovalRigBuilder.BuildCrewMemberRig("Crew1", 1, CFrame.new(0, 5, 0), bus.Model)
			BusRemovalRigBuilder.SetCrewPose(crew, 1.0, true)

			local sleigh = CutsceneRigBuilder.BuildFlyingSleighRig(root, CFrame.new(0, 30, 0))
			expect(sleigh.SleighRoot).toBeDefined()
			CutsceneRigBuilder.UpdateFlightPose(sleigh, CFrame.new(0, 30, -10), 1.5, 8.0, 0.2)
			CutsceneRigBuilder.SpawnChaosDebris(CFrame.new(0, 30, 0), root)
			CutsceneRigBuilder.SpawnTouchdownSnowBurst(Vector3.new(0, 5, 0), root, true)

			root:Destroy()
		end)
	end)
end
