--!strict
--[[
	HouseService.spec.luau
	Tests interactive house mechanics:
	- Interior door swing toggling & anti-wedge CanCollide restoration
	- Locked Front Door: outside approach triggers 3-pin lockpick minigame vs inside approach unlatches immediately
	- Concurrent lockpicker guard, 25s stale lock timeout, miss noise + SoftSnowSlippers reduction
	- Rooftop Chimney Drop-In & Fireplace Escape teleports + 1.5s cooldown + noise
	- Clean match teardown in CleanupMatch
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local HouseBuilder = require(Shared:WaitForChild("Util"):WaitForChild("HouseBuilder"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local HouseService = require(Services:WaitForChild("HouseService"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local expect = ctx.expect

	local spy: TestAdapter.NetworkSpyHandle

	beforeEach(function()
		spy = TestAdapter.BootCoreServices()
	end)

	describe("HouseService Doors, Lockpicking, Chimneys & Teardown", function()
		it("requires 3-pin lockpick from outside Front Door, scales miss noise with Slippers, and unlocks from inside", function()
			if not TestAdapter.IsHeadlessLune() then
				return
			end

			local container = Instance.new("Model")
			container.Parent = Workspace
			local houseA = HouseBuilder.BuildHouse("CozyRanch", 1, CFrame.new(0, 20, 0), container)
			local houseB = HouseBuilder.BuildHouse("GingerbreadCottage", 2, CFrame.new(80, 20, 0), container)

			local noiseEvents: { number } = {}
			HouseService:SetOnHouseNoiseCallback(function(_matchId, _plr, delta, _reason)
				table.insert(noiseEvents, delta)
			end)
			HouseService:RegisterMatchHouses("HouseTestMatch", { houseA, houseB })

			local p1 = TestAdapter.CreatePlayer(6001, "Lockpicker")
			local p2 = TestAdapter.CreatePlayer(6002, "SecondElf")
			local profile1 = DataService:LoadProfile(p1)
			DataService:LoadProfile(p2)

			-- Locate FrontDoor on houseA
			local frontDoor: Model? = nil
			local bedroomDoor: Model? = nil
			for _, d in ipairs(houseA.DoorModels) do
				if d:GetAttribute("IsFrontDoor") == true then
					frontDoor = d
				else
					bedroomDoor = d
				end
			end
			expect(frontDoor).toBeDefined()
			expect(bedroomDoor).toBeDefined()

			local fdModel = frontDoor :: Model
			local fdPrompt = fdModel:FindFirstChild("DoorPrompt", true) :: ProximityPrompt
			local fdPanel = fdModel:FindFirstChild("DoorPanel", true) :: BasePart
			local doorId = tostring(fdModel:GetAttribute("DoorId"))

			-- Place p1 & p2 OUTSIDE Front Door (local Z < 0 relative to ClosedCFrame)
			local outsidePos = fdModel:GetPivot():PointToWorldSpace(Vector3.new(0, 0, -4))
			;(p1.Character :: any).HumanoidRootPart.CFrame = CFrame.new(outsidePos)
			;(p2.Character :: any).HumanoidRootPart.CFrame = CFrame.new(outsidePos)

			-- Triggering from outside fires BeginDoorMinigame instead of opening immediately
			TestAdapter.FireProximityPrompt(fdPrompt, p1)
			expect(fdModel:GetAttribute("IsOpen") == true).toBe(false)
			local beginEv = spy:FindLast("BeginDoorMinigame", p1)
			expect(beginEv).toBeDefined()
			expect(beginEv and beginEv.Args[1].DoorId).toBe(doorId)

			-- p2 cannot hijack active lockpick session within 25s
			TestAdapter.AdvanceTime(0.5)
			spy:Clear()
			TestAdapter.FireProximityPrompt(fdPrompt, p2)
			expect(spy:Count("BeginDoorMinigame", p2)).toBe(0)

			--Equip SoftSnowSlippers Lv.5 (0.15x door/chimney noise) on p1 and send DoorMinigameMiss
			profile1.OwnedPerks = { "SoftSnowSlippers" }
			profile1.EquippedPerks = { "SoftSnowSlippers" }
			profile1.PerkLevels.SoftSnowSlippers = 5
			spy:FireFromClient(p1, "DoorMinigameMiss", doorId)
			expect(#noiseEvents).toBe(1)
			expect(noiseEvents[1]).toBe(math.max(1, math.floor(GameConfig.Noise.DoorLockpickMissNoise * 0.15)))

			-- Complete lockpick -> unlocks & opens Front Door, disabling CanCollide while open
			spy:FireFromClient(p1, "DoorMinigameComplete", doorId, true)
			expect(fdModel:GetAttribute("IsUnlocked")).toBe(true)
			expect(fdModel:GetAttribute("IsOpen")).toBe(true)
			expect(fdPanel.CanCollide).toBe(false)

			-- Toggle Front Door closed -> restores CanCollide = true once 0.35s close tween completes!
			TestAdapter.AdvanceTime(0.5)
			TestAdapter.FireProximityPrompt(fdPrompt, p1)
			expect(fdModel:GetAttribute("IsOpen")).toBe(false)
			TestAdapter.AdvanceTime(0.45)
			expect(fdPanel.CanCollide).toBe(true)

			-- On houseB, opening locked FrontDoor from INSIDE (local Z > 0) unlatches deadbolt immediately!
			local frontDoorB: Model? = nil
			for _, d in ipairs(houseB.DoorModels) do
				if d:GetAttribute("IsFrontDoor") == true then
					frontDoorB = d
					break
				end
			end
			local fdB = frontDoorB :: Model
			local fdBPrompt = fdB:FindFirstChild("DoorPrompt", true) :: ProximityPrompt
			local insidePosB = fdB:GetPivot():PointToWorldSpace(Vector3.new(0, 0, 4))
			;(p2.Character :: any).HumanoidRootPart.CFrame = CFrame.new(insidePosB)
			TestAdapter.FireProximityPrompt(fdBPrompt, p2)
			expect(fdB:GetAttribute("IsUnlocked")).toBe(true)
			expect(fdB:GetAttribute("IsOpen")).toBe(true)

			container:Destroy()
		end)

		it("teleports via Chimney Drop & Fireplace Escape with 1.5s cooldown and cleans up all runtime state", function()
			if not TestAdapter.IsHeadlessLune() then
				return
			end

			local container = Instance.new("Model")
			container.Parent = Workspace
			local house = HouseBuilder.BuildHouse("CozyRanch", 1, CFrame.new(0, 20, 0), container)

			local actionsRecorded: { string } = {}
			HouseService:SetOnHouseActionCallback(function(_matchId, _plr, kind, _target)
				table.insert(actionsRecorded, kind)
			end)
			HouseService:RegisterMatchHouses("ChimneyMatch", { house })

			local plr = TestAdapter.CreatePlayer(6003, "ChimneyJumper")
			DataService:LoadProfile(plr)
			local hrp = (plr.Character :: any).HumanoidRootPart :: BasePart

			local chimneyPart = house.ChimneyEntryPart :: BasePart
			local chimneyPrompt = chimneyPart:FindFirstChild("ChimneyDropPrompt", true) :: ProximityPrompt
			local landingCF = house.FireplaceLandingCFrame :: CFrame

			-- Position player on roof beside chimney and trigger drop
			hrp.CFrame = chimneyPart.CFrame * CFrame.new(0, 2, 0)
			TestAdapter.FireProximityPrompt(chimneyPrompt, plr)
			expect((hrp.Position - landingCF.Position).Magnitude).toBeLessThan(0.1)
			expect(actionsRecorded).toEqual({ "ChimneyDropped" })

			-- Immediate FireplaceEscape within 1.5s chimney cooldown is ignored
			local escapePart = house.FireplaceEscapePart :: BasePart
			local escapePrompt = escapePart:FindFirstChild("FireplaceEscapePrompt", true) :: ProximityPrompt
			local exitCF = house.ChimneyExitCFrame :: CFrame
			hrp.CFrame = escapePart.CFrame * CFrame.new(0, 0, -2)
			TestAdapter.FireProximityPrompt(escapePrompt, plr)
			expect(#actionsRecorded).toBe(1)

			-- Advance past 1.5s cooldown -> FireplaceEscape launches player back to rooftop exit!
			TestAdapter.AdvanceTime(1.6)
			TestAdapter.FireProximityPrompt(escapePrompt, plr)
			expect((hrp.Position - exitCF.Position).Magnitude).toBeLessThan(0.1)
			expect(actionsRecorded).toEqual({ "ChimneyDropped", "FireplaceEscaped" })

			-- CleanupMatch removes runtime & destroys temporary CFrameValues
			expect(HouseService:_GetMatchRuntimeForTests("ChimneyMatch")).toBeDefined()
			HouseService:CleanupMatch("ChimneyMatch")
			expect(HouseService:_GetMatchRuntimeForTests("ChimneyMatch")).toBeNil()

			container:Destroy()
		end)
	end)
end
