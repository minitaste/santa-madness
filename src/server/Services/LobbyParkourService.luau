--!strict
--[[
	LobbyParkourService.luau
	Server-authoritative handler for the Grand Christmas Tree to Santa's Command Workshop
	rooftop parkour treasure chest ("SantaTreasurePrompt").
	- Validates lobby state, character proximity, and per-player claim cooldowns
	- Grants Candy Canes via DataService (250 first claim, 75 repeat claims every 5 minutes)
	- Triggers celebratory chest sparkle burst and sends LobbyFeedback notifications
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Network = require(Shared:WaitForChild("Network"))

local DataService = require(script.Parent.DataService)
local MatchService = require(script.Parent.MatchService)

local TREASURE_PROMPT_NAME = "SantaTreasurePrompt"
local FIRST_CLAIM_REWARD = 250
local REPEAT_CLAIM_REWARD = 75
local REPEAT_COOLDOWN_SECONDS = 300
local MAX_INTERACT_DISTANCE = 20

local LobbyParkourService = {}
local claimedOnce: { [number]: boolean } = {}
local lastClaimTime: { [number]: number } = {}
local initialized = false

local function onPromptTriggered(prompt: ProximityPrompt, player: Player)
	if prompt.Name ~= TREASURE_PROMPT_NAME then
		return
	end
	if not player or not player.Parent then
		return
	end
	if MatchService:IsPlayerInMatch(player) then
		return
	end

	local promptParent = prompt.Parent
	if not promptParent or not promptParent:IsA("BasePart") then
		return
	end

	local character = player.Character
	if not character then
		return
	end
	local hrp = character:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return
	end

	local distance = (hrp.Position - promptParent.Position).Magnitude
	if distance > MAX_INTERACT_DISTANCE then
		return
	end

	local userId = player.UserId
	local now = os.clock()
	local previousClaim = lastClaimTime[userId]
	if previousClaim then
		local elapsed = now - previousClaim
		if elapsed < REPEAT_COOLDOWN_SECONDS then
			local remaining = math.max(1, math.ceil(REPEAT_COOLDOWN_SECONDS - elapsed))
			Network.FireClient(
				"LobbyFeedback",
				player,
				string.format("⏳ Santa's Treasure refills in %ds!", remaining),
				"Warn"
			)
			return
		end
	end

	-- Mutate state before any yielding/saving calls to prevent double-trigger race conditions
	local isFirstClaim = not claimedOnce[userId]
	claimedOnce[userId] = true
	lastClaimTime[userId] = now

	local reward = if isFirstClaim then FIRST_CLAIM_REWARD else REPEAT_CLAIM_REWARD
	DataService:GrantCandyCanes(player, reward)
	task.spawn(function()
		if player.Parent then
			DataService:SaveProfile(player)
		end
	end)

	-- Celebratory particle burst on the chest
	if promptParent.Parent then
		local emitter = promptParent:FindFirstChildWhichIsA("ParticleEmitter")
		if emitter then
			emitter:Emit(30)
		end
	end

	local message = if isFirstClaim
		then string.format("🏆 Santa's Treasure Found! +%d 🍬 Candy Canes!", reward)
		else string.format("✨ Santa's Treasure Refilled! +%d 🍬 Candy Canes!", reward)
	Network.FireClient("LobbyFeedback", player, message, "Success")
end

function LobbyParkourService:Init()
	if initialized then
		return
	end
	initialized = true

	ProximityPromptService.PromptTriggered:Connect(onPromptTriggered)
end

function LobbyParkourService:Start()
	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		claimedOnce[userId] = nil
		lastClaimTime[userId] = nil
	end)
end

function LobbyParkourService:_TriggerPromptForTests(prompt: ProximityPrompt, player: Player)
	onPromptTriggered(prompt, player)
end

function LobbyParkourService:_ResetForTests()
	table.clear(claimedOnce)
	table.clear(lastClaimTime)
end

return LobbyParkourService
