--!strict
--[[
	MatchService.spec.luau
	Tests the core Neighborhood match state machine:
	- Noise clamping, StrikeGraceSeconds, SilentNightCloak -50%, 3rd-Strike Failed vs Tutorial safety net
	- Unanimous CutsceneSkip & mid-cutscene disconnect activation
	- 1-second timer tick: indoor running noise, SoftSnowSlippers Lv4+ silent footsteps, passive decay,
	  out-of-bounds void rescue, and timer expiration failure
	- VIP 1-free-Bus-Pass vs PatrolBusPass consumable & DogBiscuit sleep prompt
	- Arena index recycling on cleanup
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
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

	beforeEach(function()
		spy = TestAdapter.BootCoreServices()
		MatchService:Start()
	end)

	describe("MatchService Noise, Strikes, SilentNightCloak & Tutorial Safety Net", function()
		it("enforces StrikeGraceSeconds, halves noise with SilentNightCloak, and fails on Strike 3/3", function()
			local p1 = TestAdapter.CreatePlayer(7001, "NoisyElf")
			local p2 = TestAdapter.CreatePlayer(7002, "StealthElf")
			DataService:LoadProfile(p1)
			local prof2 = DataService:LoadProfile(p2)
			prof2.OwnedPerks = { "SilentNightCloak" }
			prof2.EquippedPerks = { "SilentNightCloak" }

			local matchId = MatchService:StartMatch({ p1, p2 }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 1,
				TimeLimitSeconds = 300,
				Seed = 55,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)
			local match = MatchService:_GetActiveMatchForTests(matchId)

			-- SilentNightCloak cuts 40 noise down to 20
			MatchService:AddNoise(matchId, p2, 40, "Cloaked action")
			expect(match.State.NoiseLevel).toBe(20)

			-- Trigger Strike 1/3 at 100 noise -> resets NoiseLevel = 0 and starts 3s grace window
			MatchService:AddNoise(matchId, p1, 85, "Loud crash 1")
			expect(match.State.NoiseStrikes).toBe(1)
			expect(match.State.NoiseLevel).toBe(0)

			-- Noise added during StrikeGraceSeconds (3.0s) is ignored!
			MatchService:AddNoise(matchId, p1, 90, "During grace")
			expect(match.State.NoiseLevel).toBe(0)

			-- Advance past 3.0s grace window -> Strike 2/3, then Strike 3/3 -> Status == "Failed"
			TestAdapter.AdvanceTime(GameConfig.Noise.StrikeGraceSeconds + 0.2)
			MatchService:AddNoise(matchId, p1, 100, "Loud crash 2")
			expect(match.State.NoiseStrikes).toBe(2)

			TestAdapter.AdvanceTime(GameConfig.Noise.StrikeGraceSeconds + 0.2)
			MatchService:AddNoise(matchId, p1, 100, "Loud crash 3")
			expect(match.State.Status).toBe("Failed")
			expect(spy:Count("MatchEnded", p1)).toBe(1)
		end)

		it("resets strikes to 0 instead of failing when hitting 3/3 strikes inside IsTutorial", function()
			local plr = TestAdapter.CreatePlayer(7003, "Trainee")
			DataService:LoadProfile(plr)

			local matchId = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 1,
				HouseCount = 1,
				TimeLimitSeconds = 900,
				Seed = 1225,
				IsTutorial = true,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			local match = MatchService:_GetActiveMatchForTests(matchId)
			expect(match.State.Status).toBe("Active")

			for _ = 1, 3 do
				TestAdapter.AdvanceTime(GameConfig.Noise.StrikeGraceSeconds + 0.2)
				MatchService:AddNoise(matchId, plr, 100, "Tutorial boom")
			end
			expect(match.State.Status).toBe("Active")
			expect(match.State.NoiseStrikes).toBe(0)
		end)
	end)

	describe("MatchService Cutscene Skip, 1s Tick, Hazards & Arena Recycling", function()
		it("waits for unanimous CutsceneSkip or activates immediately if non-skipper disconnects", function()
			local p1 = TestAdapter.CreatePlayer(7004, "Skipper")
			local p2 = TestAdapter.CreatePlayer(7005, "Watcher")
			DataService:LoadProfile(p1)
			DataService:LoadProfile(p2)

			local matchId = MatchService:StartMatch({ p1, p2 }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 1,
				TimeLimitSeconds = 300,
				Seed = 88,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			local match = MatchService:_GetActiveMatchForTests(matchId)
			expect(match.State.Status).toBe("IntroCutscene")

			-- Only p1 skips -> still in IntroCutscene
			spy:FireFromClient(p1, "CutsceneSkip", matchId)
			expect(match.State.Status).toBe("IntroCutscene")

			-- p2 disconnects -> remaining member (p1) has already skipped, so match activates immediately!
			TestAdapter.DisconnectPlayer(p2)
			if TestAdapter.IsHeadlessLune() then
				expect(match.State.Status).toBe("Active")
			end
		end)

		it("handles indoor running footsteps, passive decay, void rescue, timeout fail, and ArenaIndex reuse", function()
			local plr = TestAdapter.CreatePlayer(7006, "Runner")
			local profile = DataService:LoadProfile(plr)

			local m1 = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 1,
				HouseCount = 1,
				TimeLimitSeconds = 20,
				Seed = 11,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			MatchService:_ActivateMatchGameplayForTests(m1)
			local match = MatchService:_GetActiveMatchForTests(m1)
			expect(match.ArenaIndex).toBe(1)

			local house = match.Neighborhood.Houses[1]
			local hrp = (plr.Character :: any).HumanoidRootPart :: BasePart

			-- Place player inside house sprinting at speed 20 -> adds IndoorRunningNoisePerSecond (6)
			TestAdapter.AdvanceTime(3.2) -- Clear StrikeGraceSeconds from clock=0
			match.State.NoiseLevel = 0
			match.State.ElapsedTime = 3
			local insidePos = house.SpawnSlots[1].CFrame.Position
			hrp.CFrame = CFrame.new(insidePos)
			hrp.AssemblyLinearVelocity = Vector3.new(20, 0, 0)
			plr:SetAttribute("IsSprinting", true)
			MatchService:_StepOneSecondTick()
			expect(match.State.NoiseLevel).toBe(GameConfig.Noise.IndoorRunningNoisePerSecond)

			-- Stand still -> passive noise decay reduces NoiseLevel back to 0
			hrp.AssemblyLinearVelocity = Vector3.zero
			plr:SetAttribute("IsSprinting", false)
			MatchService:_StepOneSecondTick()
			expect(match.State.NoiseLevel).toBe(0)

			-- SoftSnowSlippers Lv.4 makes indoor sprinting completely silent!
			match.Config.TimeLimitSeconds = 10
			profile.OwnedPerks = { "SoftSnowSlippers" }
			profile.EquippedPerks = { "SoftSnowSlippers" }
			profile.PerkLevels.SoftSnowSlippers = 4
			hrp.AssemblyLinearVelocity = Vector3.new(22, 0, 0)
			plr:SetAttribute("IsSprinting", true)
			MatchService:_StepOneSecondTick()
			expect(match.State.NoiseLevel).toBe(0)

			-- Void fall (Y < origin.Y - 25) rescues player back to SpawnCFrame
			hrp.CFrame = CFrame.new(match.Neighborhood.BaseOrigin - Vector3.new(0, 60, 0))
			hrp.AssemblyLinearVelocity = Vector3.zero
			MatchService:_StepOneSecondTick()
			expect((hrp.Position - match.Neighborhood.SpawnCFrame.Position).Magnitude).toBeLessThan(1)

			-- Next tick hits TimeLimitSeconds -> fails match!
			match.State.ElapsedTime = match.Config.TimeLimitSeconds - 1
			MatchService:_StepOneSecondTick()
			expect(match.State.Status).toBe("Failed")

			-- Advance past outro return delay -> arena cleans up and recycles ArenaIndex = 1 for next match!
			TestAdapter.AdvanceTime(GameConfig.Cutscenes.OutroDurationSeconds + 5.0)
			expect(MatchService:_GetActiveMatchForTests(m1)).toBeNil()

			local m2 = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 1,
				HouseCount = 1,
				TimeLimitSeconds = 100,
				Seed = 12,
				ForcedArchetypes = { "CozyRanch" } :: any,
			})
			expect(MatchService:_GetActiveMatchForTests(m2).ArenaIndex).toBe(1)
		end)

		it("supports VIP 1-free-Bus-Pass per match and DogBiscuit sleep prompts on hazards", function()
			if not TestAdapter.IsHeadlessLune() then
				return
			end

			local plr = TestAdapter.CreatePlayer(7007, "HazardTamer")
			local profile = DataService:LoadProfile(plr)
			profile.OwnedGamePasses.VIPNorthPolePass = true
			profile.Consumables.DogBiscuit = 1

			local matchId = MatchService:StartMatch({ plr }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Normal",
				MaxPlayers = 1,
				HouseCount = 4,
				TimeLimitSeconds = 270,
				Seed = 33,
				ForcedArchetypes = { "CozyRanch", "GingerbreadCottage", "WorkshopGarage", "SnowyColonial" } :: any,
			})
			MatchService:_ActivateMatchGameplayForTests(matchId)
			local match = MatchService:_GetActiveMatchForTests(matchId)
			local hrp = (plr.Character :: any).HumanoidRootPart :: BasePart

			-- Find RoamingParent_1 and trigger PatrolRemovePrompt using VIP free pass (0 PatrolBusPass tickets owned)
			local parentRig = match.Neighborhood.Model:FindFirstChild("RoamingParent_1") :: Model
			expect(parentRig).toBeDefined()
			local parentRoot = parentRig.PrimaryPart :: BasePart
			local busPrompt = parentRoot:FindFirstChild("PatrolRemovePrompt") :: ProximityPrompt
			hrp.CFrame = parentRoot.CFrame * CFrame.new(0, 0, 4)
			TestAdapter.FireProximityPrompt(busPrompt, plr)
			expect(busPrompt.Enabled).toBe(false)
			expect(match.VIPFreeBusPassUsedBy[plr.UserId]).toBe(true)

			-- Second RoamingParent requires a paid PatrolBusPass ticket since VIP free pass was spent
			local parentRig2 = match.Neighborhood.Model:FindFirstChild("RoamingParent_2") :: Model
			expect(parentRig2).toBeDefined()
			local parentRoot2 = parentRig2.PrimaryPart :: BasePart
			local busPrompt2 = parentRoot2:FindFirstChild("PatrolRemovePrompt") :: ProximityPrompt
			hrp.CFrame = parentRoot2.CFrame * CFrame.new(0, 0, 4)
			TestAdapter.FireProximityPrompt(busPrompt2, plr)
			expect(busPrompt2.Enabled).toBe(true) -- Rejected: no PatrolBusPass ticket left!

			-- Trigger DogBiscuitPrompt on BarkingGuardDog -> consumes 1 DogBiscuit and puts dog to sleep
			local dogPromptInst = match.Neighborhood.Model:FindFirstChild("DogBiscuitPrompt", true) :: ProximityPrompt?
			expect(dogPromptInst).toBeDefined()
			if dogPromptInst then
				local dogRoot = dogPromptInst.Parent :: BasePart
				hrp.CFrame = dogRoot.CFrame * CFrame.new(0, 0, 3)
				TestAdapter.FireProximityPrompt(dogPromptInst, plr)
				expect(dogPromptInst.Enabled).toBe(false)
				expect(DataService:GetConsumableCount(plr, "DogBiscuit")).toBe(0)
			end
		end)
	end)
end
