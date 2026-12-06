--!strict
--[[
	ScoreService.luau
	Evaluates Naughty/Nice judgment accuracy, Order vs. Chaos multipliers,
	comedic reaction selection, and final round grades & payouts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local NPCConfig = require(Shared:WaitForChild("Config"):WaitForChild("NPCConfig"))
local ActionConfig = require(Shared:WaitForChild("Config"):WaitForChild("ActionConfig"))

local ScoreService = {}

local function pickRandomLine(lines: { string }, rng: Random?): string
	if #lines == 0 then
		return "Happy Holidays?!"
	end
	local index = if rng then rng:NextInteger(1, #lines) else math.random(1, #lines)
	return lines[index]
end

--[[
	Evaluates a player's decision (Gift or Punishment) against an NPC's Reputation profile.
]]
function ScoreService:EvaluateAction(
	npcData: Types.NPCData,
	category: Types.ActionCategory,
	itemId: Types.ActionItemId,
	rng: Random?,
	minigameQuality: Types.MinigameQuality?
): Types.ActionEvaluation
	local itemDef = ActionConfig.GetItem(category, itemId)
	local qualityMult = if minigameQuality == "Perfect"
		then 1.3
		elseif minigameQuality == "Great" then 1.15
		else 1.0
	local itemScoreBonus = math.floor((if itemDef then itemDef.BaseScoreBonus else 15) * qualityMult)
	local itemChaosBonus = math.floor((if itemDef then itemDef.BaseChaosBonus else 15) * qualityMult)

	local matchedReputation = false
	local scoreDelta = 0
	local chaosDelta = itemChaosBonus
	local dialogueKey = "Good_Gift"
	local animType: Types.ReactionAnimationType = "Cheer"

	if npcData.Reputation == "Good" and category == "Gift" then
		-- Order Honored: Delivering a Gift to a Nice NPC
		matchedReputation = true
		scoreDelta = GameConfig.Scoring.CorrectNiceGiftScore + itemScoreBonus
		dialogueKey = "Good_Gift"
		animType = "Cheer"
	elseif npcData.Reputation == "Bad" and category == "Punishment" then
		-- Holiday Justice: Dealing a Funny Punishment to a Naughty NPC
		matchedReputation = true
		scoreDelta = GameConfig.Scoring.CorrectNaughtyPunishScore + itemScoreBonus
		chaosDelta += GameConfig.Scoring.CorrectNaughtyPunishChaos
		dialogueKey = "Bad_Punishment"
		animType = "CartoonShock"
	elseif npcData.Reputation == "Good" and category == "Punishment" then
		-- Pure Chaos: Punishing an innocent Nice Kid/Adult!
		matchedReputation = false
		scoreDelta = GameConfig.Scoring.WrongPunishNiceKidScore
		chaosDelta += GameConfig.Scoring.WrongPunishNiceKidChaos
		dialogueKey = "Good_Punishment"
		animType = "Cry"
	else
		-- Mischief Rewarded: Giving an awesome present to a terrible Naughty NPC!
		matchedReputation = false
		scoreDelta = GameConfig.Scoring.WrongGiftNaughtyNPCScore
		chaosDelta += GameConfig.Scoring.WrongGiftNaughtyNPCChaos
		dialogueKey = "Bad_Gift"
		animType = "EvilLaugh"
	end

	local lines = (NPCConfig.ReactionDialogues :: any)[dialogueKey] :: { string }
	local dialogue = pickRandomLine(lines, rng)

	-- Use custom thankful dialogue for special gifts (e.g. PS5 Console, Toy Box, Saxophone, Giant Teddy) when gifting a Nice NPC
	if category == "Gift" and npcData.Reputation == "Good" and itemDef and itemDef.CustomThankfulDialogue then
		dialogue = itemDef.CustomThankfulDialogue
	end

	return {
		MatchedReputation = matchedReputation,
		ScoreDelta = scoreDelta,
		ChaosDelta = chaosDelta,
		ReactionDialogue = dialogue,
		ReactionAnimationType = animType,
		ActionCategory = category,
		ItemId = itemId,
	}
end

--[[
	Computes final round Grade (S, A, B, C, D, or CHAOS), Order vs. Chaos multiplier,
	Candy Canes currency, and XP rewards.
]]
function ScoreService:CalculateFinalRewards(
	state: Types.MatchState,
	config: Types.MatchConfig
): Types.RewardResult
	local diffDef = GameConfig.Difficulties[config.Difficulty] or GameConfig.Difficulties.Normal
	local levelDef = GameConfig.Levels[config.LevelId] or GameConfig.Levels.SuburbanSnowdrift
	local levelMult = if levelDef and levelDef.RewardMultiplier then levelDef.RewardMultiplier else 1.0
	local totalResolved = math.max(1, state.ResolvedNPCs)
	local correctCount = state.NiceDeedsHonored + state.NaughtyPunishmentsDealt
	local accuracyRatio = correctCount / math.max(1, state.TotalNPCs)
	local chaosRatio = state.WrongActionsCount / totalResolved

	-- Order Multiplier scales up to 1.50x for 100% accurate Naughty/Nice judgments
	local orderMultiplier = tonumber(string.format("%.2f", 1.0 + (accuracyRatio * 0.5))) or 1.0

	-- Chaos Multiplier scales up to 1.60x if the squad commits to pure Holiday Anarchy
	local chaosBonusFromPoints = math.clamp(state.ChaosPoints / 900, 0, 0.6)
	local chaosMultiplier = tonumber(string.format("%.2f", 1.0 + chaosBonusFromPoints)) or 1.0

	-- Determine Grade
	local grade: Types.Grade = "C"
	if state.Status == "Failed" then
		grade = "F"
	elseif state.WrongActionsCount >= math.ceil(state.TotalNPCs * 0.65) and state.ChaosPoints >= 350 then
		grade = "CHAOS"
	elseif accuracyRatio >= 0.95 and state.CurrentHouse >= state.TotalHouses then
		grade = "S"
	elseif accuracyRatio >= 0.80 and state.CurrentHouse >= state.TotalHouses then
		grade = "A"
	elseif accuracyRatio >= 0.60 then
		grade = "B"
	elseif accuracyRatio >= 0.35 or chaosRatio >= 0.4 then
		grade = "C"
	else
		grade = "D"
	end

	-- Time Bonus if all houses were cleared before the clock ran out
	local timeRemaining = math.max(0, config.TimeLimitSeconds - state.ElapsedTime)
	local speedBonusScore = if state.Status ~= "Failed" and state.CurrentHouse >= state.TotalHouses
		then math.floor(timeRemaining * GameConfig.Scoring.SpeedBonusPerSecondRemaining)
		else 0

	local effectiveMultiplier = math.max(orderMultiplier, chaosMultiplier) * diffDef.RewardMultiplier * levelMult
	local rawPositiveScore = math.max(100, state.Score + speedBonusScore + (state.ChaosPoints * 2))

	local earnedCoins = math.floor(
		(GameConfig.Scoring.BaseCompletionCandyCanes + (rawPositiveScore / GameConfig.Scoring.ScorePerCandyCane))
			* effectiveMultiplier
	)
	local earnedXP = math.floor(
		(GameConfig.Scoring.BaseCompletionXP + (rawPositiveScore / GameConfig.Scoring.ScorePerXP))
			* effectiveMultiplier
	)

	if state.Status == "Failed" then
		earnedCoins = math.max(10, math.floor(earnedCoins * GameConfig.Noise.FailedRewardMultiplier))
		earnedXP = math.max(20, math.floor(earnedXP * GameConfig.Noise.FailedRewardMultiplier))
	else
		earnedCoins = math.max(25, earnedCoins)
		earnedXP = math.max(50, earnedXP)
	end

	return {
		Coins = earnedCoins,
		XP = earnedXP,
		Grade = grade,
		ChaosMultiplier = chaosMultiplier,
		OrderMultiplier = orderMultiplier,
		UnlockedTitles = {},
		UnlockedSkins = {},
	}
end

function ScoreService:Init() end

function ScoreService:Start() end

return ScoreService
