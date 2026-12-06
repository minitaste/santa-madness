--!strict
--[[
	LobbyAndSocialServices.spec.luau
	Tests LobbyMatchmaker, TutorialService, EmoteService, LobbyParkourService,
	and ServerTransferService (Combined, Lobby, and Reserved Match Server modes).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TestService = game:GetService("TestService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local EmoteConfig = require(Shared:WaitForChild("Config"):WaitForChild("EmoteConfig"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local DataService = require(Services:WaitForChild("DataService"))
local NPCService = require(Services:WaitForChild("NPCService"))
local MatchService = require(Services:WaitForChild("MatchService"))
local LobbyMatchmaker = require(Services:WaitForChild("LobbyMatchmaker"))
local TutorialService = require(Services:WaitForChild("TutorialService"))
local EmoteService = require(Services:WaitForChild("EmoteService"))
local LobbyParkourService = require(Services:WaitForChild("LobbyParkourService"))
local ServerTransferService = require(Services:WaitForChild("ServerTransferService"))

local TestsRoot = TestService:WaitForChild("SantaMadnessTests")
local SpecRunner = require(TestsRoot:WaitForChild("Framework"):WaitForChild("SpecRunner"))
local TestAdapter = require(TestsRoot:WaitForChild("Helpers"):WaitForChild("TestAdapter"))

return function(ctx: SpecRunner.SpecContext)
	local describe = ctx.describe
	local it = ctx.it
	local beforeEach = ctx.beforeEach
	local afterEach = ctx.afterEach
	local expect = ctx.expect

	local spy: TestAdapter.NetworkSpyHandle

	beforeEach(function()
		spy = TestAdapter.BootCoreServices()
		LobbyParkourService:Init()
	end)

	afterEach(function()
		GameConfig.Places.LobbyPlaceId = 0
		GameConfig.Places.MatchPlaceId = 0
		TestAdapter.SetServerContext(true, true)
		TestAdapter.SetPlaceInfo(0, 999001, Enum.CreatorType.User)
	end)

	describe("LobbyMatchmaker Stations, FriendsOnly, Leader Permissions & Countdowns", function()
		it("enforces MaxPartySize (4), promotes leader on leave, and restricts config/FriendsOnly to leader", function()
			local p1 = TestAdapter.CreatePlayer(8001, "Leader")
			local p2 = TestAdapter.CreatePlayer(8002, "Friend")
			local p3 = TestAdapter.CreatePlayer(8003, "Third")
			local p4 = TestAdapter.CreatePlayer(8004, "Fourth")
			local p5 = TestAdapter.CreatePlayer(8005, "Stranger")

			LobbyMatchmaker:JoinStation(p1, "Station_1")
			local party = LobbyMatchmaker:_GetStationPartyForTests("Station_1")
			expect(party).toBeDefined()
			local pState = party :: any
			expect(pState.LeaderUserId).toBe(p1.UserId)

			-- Non-leader cannot change difficulty or FriendsOnly
			LobbyMatchmaker:JoinStation(p2, "Station_1")
			LobbyMatchmaker:SetConfig(p2, "SuburbanSnowdrift", "Hard")
			expect(pState.Difficulty).toBe("Normal")

			-- Leader changes difficulty & enables FriendsOnly
			LobbyMatchmaker:SetConfig(p1, "SuburbanSnowdrift", "Hard")
			LobbyMatchmaker:SetFriendsOnly(p1, true)
			expect(pState.Difficulty).toBe("Hard")
			expect(pState.FriendsOnly).toBe(true)

			-- Non-friend (p5) is rejected from FriendsOnly squad with LobbyFeedback warning
			LobbyMatchmaker:JoinStation(p5, "Station_1")
			expect(#pState.Members).toBe(2)
			expect(spy:Count("LobbyFeedback", p5)).toBe(1)

			-- Disable FriendsOnly -> fill to 4 players -> 5th player rejected at cap
			LobbyMatchmaker:SetFriendsOnly(p1, false)
			LobbyMatchmaker:JoinStation(p3, "Station_1")
			LobbyMatchmaker:JoinStation(p4, "Station_1")
			LobbyMatchmaker:JoinStation(p5, "Station_1")
			expect(#pState.Members).toBe(4)

			-- Leader (p1) leaves -> p2 is promoted to Leader!
			LobbyMatchmaker:LeaveStation(p1)
			expect(pState.LeaderUserId).toBe(p2.UserId)
		end)

		it("starts 12s partial countdown, shortens to 5s when all ready, cancels at 0 ready, and launches at 0s", function()
			local p1 = TestAdapter.CreatePlayer(8011, "SquadOne")
			local p2 = TestAdapter.CreatePlayer(8012, "SquadTwo")
			DataService:LoadProfile(p1)
			DataService:LoadProfile(p2)

			LobbyMatchmaker:JoinStation(p1, "Station_1")
			LobbyMatchmaker:JoinStation(p2, "Station_1")
			local pState = LobbyMatchmaker:_GetStationPartyForTests("Station_1") :: any

			-- 1 of 2 ready -> PartialReadyCountdownSeconds (12s)
			LobbyMatchmaker:ToggleReady(p1)
			expect(pState.CountdownRemaining).toBe(GameConfig.PartialReadyCountdownSeconds)

			-- Unready -> cancels countdown immediately
			LobbyMatchmaker:ToggleReady(p1)
			expect(pState.CountdownRemaining).toBeNil()

			-- 1 ready (12s), then 2nd ready -> shortens to PartyCountdownSeconds (5s)
			LobbyMatchmaker:ToggleReady(p1)
			expect(pState.CountdownRemaining).toBe(12)
			LobbyMatchmaker:ToggleReady(p2)
			expect(pState.CountdownRemaining).toBe(GameConfig.PartyCountdownSeconds)

			-- Advance 5.5s -> party launches into MatchService and station resets!
			TestAdapter.AdvanceTime(5.5)
			expect(MatchService:IsPlayerInMatch(p1)).toBe(true)
			expect(MatchService:IsPlayerInMatch(p2)).toBe(true)
			expect(#pState.Members).toBe(0)
		end)
	end)

	describe("TutorialService 6-Step Guided Progression, Skip & Welcome Bonus", function()
		it("completes all 6 steps cleanly and grants +50 Candy Canes only on first completion (never on Skip)", function()
			if not TestAdapter.IsHeadlessLune() then
				return
			end

			-- Player A skips tutorial -> HasCompletedTutorial = true, NO +50 bonus
			local skipper = TestAdapter.CreatePlayer(8021, "Skipper")
			local skipProfile = DataService:LoadProfile(skipper)
			expect(TutorialService:StartTutorial(skipper)).toBe(true)
			spy:FireFromClient(skipper, "TutorialAction", "Skip")
			expect(skipProfile.HasCompletedTutorial).toBe(true)
			expect(skipProfile.CandyCanes).toBe(100)
			expect(MatchService:IsPlayerInMatch(skipper)).toBe(false)

			-- Player B completes full 6-step guided mission
			local learner = TestAdapter.CreatePlayer(8022, "Learner")
			local learnProfile = DataService:LoadProfile(learner)
			expect(TutorialService:StartTutorial(learner)).toBe(true)

			local session = TutorialService:_GetSessionForTests(learner.UserId)
			expect(session).toBeDefined()
			expect(session.StepId).toBe("ClimbLadder")

			local hrp = (learner.Character :: any).HumanoidRootPart :: BasePart
			-- Step 1 -> 2: Climb above roof threshold (BaseOriginY + 12)
			hrp.CFrame = CFrame.new(hrp.Position.X, session.BaseOriginY + 14, hrp.Position.Z)
			TutorialService:_StepSpatialMonitorForTests(learner.UserId)
			expect(session.StepId).toBe("DropChimney")

			-- Step 2 -> 3: Drop down Chimney
			local chimneyPart = session.House.ChimneyEntryPart :: BasePart
			local chimneyPrompt = chimneyPart:FindFirstChild("ChimneyDropPrompt", true) :: ProximityPrompt
			hrp.CFrame = chimneyPart.CFrame * CFrame.new(0, 1, 0)
			TestAdapter.FireProximityPrompt(chimneyPrompt, learner)
			expect(session.StepId).toBe("LearnNoise")

			-- Step 3 -> 4: Click 'Got It!' (AcknowledgeStep)
			spy:FireFromClient(learner, "TutorialAction", "AcknowledgeStep")
			expect(session.StepId).toBe("JudgeNiceNPC")

			-- Step 4 -> 5: Deliver Gift to Timmy Starlight
			local niceRoot = (session.NiceNPCModel :: Model).PrimaryPart :: BasePart
			hrp.CFrame = niceRoot.CFrame * CFrame.new(0, 0, 3)
			spy:FireFromClient(learner, "ExecuteNPCAction", session.NiceNPCId, "Gift", "ClassicToyBox", "Perfect")
			expect(session.StepId).toBe("OpenInteriorDoor")

			-- Step 5 -> 6: Open BedroomDoor
			local bedDoor = session.BedroomDoorModel :: Model
			local bedPrompt = bedDoor:FindFirstChild("DoorPrompt", true) :: ProximityPrompt
			hrp.CFrame = bedDoor:GetPivot() * CFrame.new(0, 0, -3)
			TestAdapter.FireProximityPrompt(bedPrompt, learner)
			expect(session.StepId).toBe("JudgeNaughtyNPC")

			-- Step 6 -> Completed: Punish Grinchy Greg -> +50 Welcome Bonus!
			local naughtyRoot = (session.NaughtyNPCModel :: Model).PrimaryPart :: BasePart
			hrp.CFrame = naughtyRoot.CFrame * CFrame.new(0, 0, 3)
			spy:FireFromClient(learner, "ExecuteNPCAction", session.NaughtyNPCId, "Punishment", "CoalLauncher", "Great")
			expect(session.StepId).toBe("Completed")
			expect(learnProfile.HasCompletedTutorial).toBe(true)
			expect(learnProfile.CandyCanes).toBe(150)

			-- After 2.8s completion banner, tutorial cleans up and returns player to Lobby
			TestAdapter.AdvanceTime(3.0)
			expect(TutorialService:_GetSessionForTests(learner.UserId)).toBeNil()
			expect(MatchService:IsPlayerInMatch(learner)).toBe(false)
		end)

		it("auto-starts the solo tutorial 0.8s after a brand-new player profile loads", function()
			TutorialService:_SetAutoStartEnabledForTests(true)
			local firstTimer = TestAdapter.CreatePlayer(8025, "BrandNewElf")
			local prof = DataService:LoadProfile(firstTimer)
			expect(prof.HasCompletedTutorial).toBe(false)

			TestAdapter.AdvanceTime(1.0)
			expect(TutorialService:_GetSessionForTests(firstTimer.UserId)).toBeDefined()
			expect(MatchService:IsPlayerInMatch(firstTimer)).toBe(true)

			TutorialService:SkipTutorial(firstTimer)
		end)
	end)

	describe("EmoteService, LobbyParkourService & ServerTransferService", function()
		it("enforces Emote cooldowns, monotonic sequence numbers, and one-shot auto-stop", function()
			local plr = TestAdapter.CreatePlayer(8031, "Dancer")
			EmoteService:Start()

			-- Valid one-shot Wave emote (DurationSeconds = 2.4)
			spy:FireFromClient(plr, "PlayEmote", "Wave")
			local active = EmoteService:_GetActiveEmoteForTests(plr.UserId)
			expect(active).toBeDefined()
			expect(active.EmoteId).toBe("Wave")
			expect(active.Sequence).toBe(1)

			-- Spam within 0.35s cooldown is ignored
			spy:FireFromClient(plr, "PlayEmote", "Laugh")
			expect((EmoteService:_GetActiveEmoteForTests(plr.UserId) :: any).EmoteId).toBe("Wave")

			-- Auto-stops after DurationSeconds
			local waveDef = EmoteConfig.GetEmote("Wave")
			TestAdapter.AdvanceTime((if waveDef then waveDef.DurationSeconds else 2.4) + 0.1)
			expect(EmoteService:_GetActiveEmoteForTests(plr.UserId)).toBeNil()

			-- Looping emote stays active until StopEmote
			TestAdapter.AdvanceTime(0.5)
			spy:FireFromClient(plr, "PlayEmote", "SantaDance")
			expect((EmoteService:_GetActiveEmoteForTests(plr.UserId) :: any).Sequence).toBe(3)
			TestAdapter.AdvanceTime(10.0)
			expect((EmoteService:_GetActiveEmoteForTests(plr.UserId) :: any).EmoteId).toBe("SantaDance")

			spy:FireFromClient(plr, "StopEmote")
			expect(EmoteService:_GetActiveEmoteForTests(plr.UserId)).toBeNil()
		end)

		it("grants 250 Candy Canes on first Parkour Chest claim, blocks during 300s cooldown, and grants 75 on repeat", function()
			local chestPart = Instance.new("Part")
			chestPart.Name = "TreasureChest"
			chestPart.CFrame = CFrame.new(0, 40, -60)
			chestPart.Parent = Workspace

			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "SantaTreasurePrompt"
			prompt.Parent = chestPart

			local plr = TestAdapter.CreatePlayer(8041, "Climber")
			local profile = DataService:LoadProfile(plr)
			local hrp = (plr.Character :: any).HumanoidRootPart :: BasePart

			-- Out of range (> 20 studs) -> rejected
			hrp.CFrame = CFrame.new(0, 40, 0)
			LobbyParkourService:_TriggerPromptForTests(prompt, plr)
			expect(profile.CandyCanes).toBe(100)

			-- Within range -> +250 first-claim reward (100 -> 350)
			hrp.CFrame = CFrame.new(0, 40, -55)
			LobbyParkourService:_TriggerPromptForTests(prompt, plr)
			expect(profile.CandyCanes).toBe(350)

			-- Trigger again after 60s -> blocked by 300s refill cooldown
			TestAdapter.AdvanceTime(60)
			LobbyParkourService:_TriggerPromptForTests(prompt, plr)
			expect(profile.CandyCanes).toBe(350)

			-- Trigger after 301s -> +75 repeat reward (350 -> 425)
			TestAdapter.AdvanceTime(245)
			LobbyParkourService:_TriggerPromptForTests(prompt, plr)
			expect(profile.CandyCanes).toBe(425)

			chestPart:Destroy()
		end)

		it("handles Lobby -> Reserved Match Server retries, rollback on ReserveServer failure, and Match arrival boot", function()
			if not TestAdapter.IsHeadlessLune() then
				return
			end

			local tp = TestAdapter.GetTeleportMock()
			GameConfig.Places.LobbyPlaceId = 111000
			GameConfig.Places.MatchPlaceId = 222000

			-- 1. Non-Studio Lobby server role detection & TeleportAsync retry resilience
			TestAdapter.SetServerContext(true, false)
			TestAdapter.SetPlaceInfo(111000)
			ServerTransferService:_ResetForTests(nil, false)
			expect(ServerTransferService:GetServerRole()).toBe("Lobby")

			local p1 = TestAdapter.CreatePlayer(8051, "Teleporter1")
			DataService:LoadProfile(p1)

			-- Fail ReserveServer -> rolls back transferring state & notifies player with Error
			tp.FailReserveServer = true
			ServerTransferService:LaunchParty({ p1 }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Easy",
				MaxPlayers = 4,
				HouseCount = 4,
				TimeLimitSeconds = 300,
				Seed = 1,
			})
			TestAdapter.AdvanceTime(0.2)
			expect(ServerTransferService:IsPlayerTransferring(p1)).toBe(false)
			local errFb = spy:FindLast("LobbyFeedback", p1)
			expect(errFb and errFb.Args[2]).toBe("Error")

			-- Succeed ReserveServer, fail 1st TeleportAsync attempt, succeed on retry #2!
			tp.FailReserveServer = false
			tp.FailTeleportRemainingAttempts = 1
			ServerTransferService:LaunchParty({ p1 }, {
				LevelId = "SuburbanSnowdrift",
				Difficulty = "Normal",
				MaxPlayers = 4,
				HouseCount = 6,
				TimeLimitSeconds = 270,
				Seed = 2,
			})
			TestAdapter.AdvanceTime(2.0)
			expect(#tp.ReservedCalls).toBe(1)
			expect(#tp.TeleportCalls).toBe(1)
			expect(tp.TeleportCalls[1].PlaceId).toBe(222000)
			expect(tp.TeleportCalls[1].TeleportData.ExpectedUserIds).toEqual({ p1.UserId })

			-- 2. Dedicated Match Server role: kicks direct joiners without TeleportData, boots match when squad arrives
			tp:_Reset()
			TestAdapter.SetPlaceInfo(222000)
			ServerTransferService:_ResetForTests(nil, false)
			expect(ServerTransferService:GetServerRole()).toBe("Match")

			local uninvited = TestAdapter.CreatePlayer(8052, "DirectJoiner")
			DataService:LoadProfile(uninvited)
			ServerTransferService:_HandleMatchPlayerJoinedForTests(uninvited)
			TestAdapter.AdvanceTime(0.2)
			expect(#tp.TeleportCalls).toBe(1)
			expect(tp.TeleportCalls[1].PlaceId).toBe(111000) -- Sent back to Lobby!
			TestAdapter.DisconnectPlayer(uninvited)

			local squadMember = TestAdapter.CreatePlayer(8053, "ArrivedElf")
			DataService:LoadProfile(squadMember)
			;(squadMember :: any)._props._joinData = {
				TeleportData = {
					MatchConfig = {
						LevelId = "SuburbanSnowdrift",
						Difficulty = "Easy",
						MaxPlayers = 4,
						HouseCount = 1,
						TimeLimitSeconds = 300,
						Seed = 99,
						ForcedArchetypes = { "CozyRanch" },
					},
					ExpectedUserIds = { squadMember.UserId },
					LobbyPlaceId = 111000,
				},
			}
			ServerTransferService:_HandleMatchPlayerJoinedForTests(squadMember)
			TestAdapter.AdvanceTime(0.2)
			expect(MatchService:IsPlayerInMatch(squadMember)).toBe(true)
			expect(NPCService:GetMatchNPCs(MatchService:GetPlayerMatchId(squadMember) :: string)).toBeDefined()
		end)
	end)
end
