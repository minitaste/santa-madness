--!strict
--[[
	DataService.luau
	Manages persistent player profiles (Candy Canes, XP, Level, Unlocked Titles & Skins,
	Multi-Slot Perks, Consumables, GamePasses, and Processed Receipts) using DataStoreService
	with an automatic in-memory fallback for unpublished local Studio sessions.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local ConfigFolder = Shared:WaitForChild("Config")
local GameConfig = require(ConfigFolder:WaitForChild("GameConfig"))
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig"))
local MonetizationConfig = require(ConfigFolder:WaitForChild("MonetizationConfig"))
local UnlimitedAccessConfig = require(script.Parent.Parent:WaitForChild("Config"):WaitForChild("UnlimitedAccessConfig"))

local DATASTORE_NAME = "SantaSquad_Profiles_v1"
local MAX_PROCESSED_RECEIPTS = 50
local UNLIMITED_CANDY_CANES = 999999
local UNLIMITED_CONSUMABLE_STOCK = 999

local DataService = {}
local profiles: { [number]: Types.PlayerProfile } = {}
local baseProfiles: { [number]: Types.PlayerProfile } = {}
local loadingProfiles: { [number]: boolean } = {}
local pendingSaveThreads: { [number]: thread } = {}
local dataStore: DataStore? = nil
local useMemoryFallback = false
local onProfileLoadedCallback: ((player: Player, profile: Types.PlayerProfile) -> ())? = nil

function DataService:SetOnProfileLoadedCallback(callback: (player: Player, profile: Types.PlayerProfile) -> ())
	onProfileLoadedCallback = callback
end

local function createDefaultProfile(): Types.PlayerProfile
	return {
		CandyCanes = 100,
		XP = 0,
		Level = 1,
		RoundsPlayed = 0,
		TotalChaosPoints = 0,
		UnlockedTitles = { "Rookie Elf" },
		UnlockedSkins = { "Classic Red Coat" },
		EquippedTitle = "Rookie Elf",
		EquippedSkin = "Classic Red Coat",
		OwnedPerks = {},
		PerkLevels = {},
		EquippedPerk = "",
		EquippedPerks = {},
		OwnedToys = {},
		EquippedToy = "",
		Consumables = {},
		OwnedGamePasses = {},
		ProcessedReceipts = {},
		HasCompletedTutorial = false,
	}
end

local function reconcileConsumables(raw: any): { [string]: number }
	local result: { [string]: number } = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			if type(k) == "string" and type(v) == "number" and v > 0 then
				result[k] = math.floor(v)
			end
		end
	end
	return result
end

local function reconcileStringList(raw: any): { string }
	local result: { string } = {}
	if type(raw) == "table" then
		for _, v in ipairs(raw) do
			if type(v) == "string" and v ~= "" then
				table.insert(result, v)
			end
		end
	end
	return result
end

local function reconcileBoolMap(raw: any): { [string]: boolean }
	local result: { [string]: boolean } = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			if type(k) == "string" and v == true then
				result[k] = true
			end
		end
	end
	return result
end

local function reconcilePerkLevels(raw: any, ownedPerks: { string }): { [string]: number }
	local result: { [string]: number } = {}
	if type(raw) == "table" then
		for k, v in pairs(raw) do
			if type(k) == "string" and type(v) == "number" then
				local perkDef = ShopConfig.Perks[k]
				if perkDef and perkDef.Levels then
					local maxLv = perkDef.MaxLevel or #perkDef.Levels
					result[k] = math.clamp(math.floor(v), 1, maxLv)
				end
			end
		end
	end
	for _, perkId in ipairs(ownedPerks) do
		local perkDef = ShopConfig.Perks[perkId]
		if perkDef and perkDef.Levels and not result[perkId] then
			result[perkId] = 1
		end
	end
	return result
end

local function reconcileProfile(raw: any): Types.PlayerProfile
	local default = createDefaultProfile()
	if type(raw) ~= "table" then
		return default
	end

	local roundsPlayed = if type(raw.RoundsPlayed) == "number" then raw.RoundsPlayed else default.RoundsPlayed
	local hasCompletedTutorial = if type(raw.HasCompletedTutorial) == "boolean"
		then raw.HasCompletedTutorial
		else (roundsPlayed > 0)

	local legacyEquippedPerk = if type(raw.EquippedPerk) == "string" then raw.EquippedPerk else ""
	local equippedPerks = reconcileStringList(raw.EquippedPerks)
	if #equippedPerks == 0 and legacyEquippedPerk ~= "" then
		table.insert(equippedPerks, legacyEquippedPerk)
	end
	local primaryPerk = equippedPerks[1] or ""
	local ownedPerks = if type(raw.OwnedPerks) == "table" then reconcileStringList(raw.OwnedPerks) else default.OwnedPerks

	return {
		CandyCanes = if type(raw.CandyCanes) == "number" then raw.CandyCanes else default.CandyCanes,
		XP = if type(raw.XP) == "number" then raw.XP else default.XP,
		Level = if type(raw.Level) == "number" then raw.Level else default.Level,
		RoundsPlayed = roundsPlayed,
		TotalChaosPoints = if type(raw.TotalChaosPoints) == "number"
			then raw.TotalChaosPoints
			else default.TotalChaosPoints,
		UnlockedTitles = if type(raw.UnlockedTitles) == "table" then raw.UnlockedTitles else default.UnlockedTitles,
		UnlockedSkins = if type(raw.UnlockedSkins) == "table" then raw.UnlockedSkins else default.UnlockedSkins,
		EquippedTitle = if type(raw.EquippedTitle) == "string" then raw.EquippedTitle else default.EquippedTitle,
		EquippedSkin = if type(raw.EquippedSkin) == "string" then raw.EquippedSkin else default.EquippedSkin,
		OwnedPerks = ownedPerks,
		PerkLevels = reconcilePerkLevels(raw.PerkLevels, ownedPerks),
		EquippedPerk = primaryPerk,
		EquippedPerks = equippedPerks,
		OwnedToys = if type(raw.OwnedToys) == "table" then raw.OwnedToys else default.OwnedToys,
		EquippedToy = if type(raw.EquippedToy) == "string" then raw.EquippedToy else default.EquippedToy,
		Consumables = reconcileConsumables(raw.Consumables),
		OwnedGamePasses = reconcileBoolMap(raw.OwnedGamePasses),
		ProcessedReceipts = reconcileStringList(raw.ProcessedReceipts),
		HasCompletedTutorial = hasCompletedTutorial,
	}
end

local function hasEntry(list: { string }, value: string): boolean
	for _, item in ipairs(list) do
		if item == value then
			return true
		end
	end
	return false
end

local function ensureEntry(list: { string }, value: string)
	if not hasEntry(list, value) then
		table.insert(list, value)
	end
end

local function cloneProfile(src: Types.PlayerProfile): Types.PlayerProfile
	return {
		CandyCanes = src.CandyCanes,
		XP = src.XP,
		Level = src.Level,
		RoundsPlayed = src.RoundsPlayed,
		TotalChaosPoints = src.TotalChaosPoints,
		UnlockedTitles = table.clone(src.UnlockedTitles),
		UnlockedSkins = table.clone(src.UnlockedSkins),
		EquippedTitle = src.EquippedTitle,
		EquippedSkin = src.EquippedSkin,
		OwnedPerks = table.clone(src.OwnedPerks),
		PerkLevels = table.clone(src.PerkLevels),
		EquippedPerk = src.EquippedPerk,
		EquippedPerks = table.clone(src.EquippedPerks),
		OwnedToys = table.clone(src.OwnedToys),
		EquippedToy = src.EquippedToy,
		Consumables = table.clone(src.Consumables),
		OwnedGamePasses = table.clone(src.OwnedGamePasses),
		ProcessedReceipts = table.clone(src.ProcessedReceipts),
		HasCompletedTutorial = src.HasCompletedTutorial,
	}
end

local function applyUnlimitedOverlay(profile: Types.PlayerProfile)
	for _, passKey in ipairs(MonetizationConfig.GamePassOrder) do
		profile.OwnedGamePasses[passKey] = true
	end
	for _, skinId in ipairs(ShopConfig.SkinOrder) do
		ensureEntry(profile.UnlockedSkins, skinId)
	end
	for _, perkId in ipairs(ShopConfig.PerkOrder) do
		ensureEntry(profile.OwnedPerks, perkId)
		local perkDef = ShopConfig.Perks[perkId]
		if perkDef and perkDef.Levels and #perkDef.Levels > 0 then
			profile.PerkLevels[perkId] = math.max(profile.PerkLevels[perkId] or 1, #perkDef.Levels)
		end
	end
	for _, toyId in ipairs(ShopConfig.ToyOrder) do
		ensureEntry(profile.OwnedToys, toyId)
	end
	for _, milestone in ipairs(GameConfig.TitleMilestones) do
		ensureEntry(profile.UnlockedTitles, milestone.Title)
	end
	for _, milestone in ipairs(GameConfig.ChaosTitles) do
		ensureEntry(profile.UnlockedTitles, milestone.Title)
	end

	profile.CandyCanes = math.max(profile.CandyCanes, UNLIMITED_CANDY_CANES)
	profile.Consumables.PatrolBusPass = math.max(profile.Consumables.PatrolBusPass or 0, UNLIMITED_CONSUMABLE_STOCK)
	profile.Consumables.DogBiscuit = math.max(profile.Consumables.DogBiscuit or 0, UNLIMITED_CONSUMABLE_STOCK)
end

local function sanitizeEquippedLoadout(profile: Types.PlayerProfile)
	if profile.EquippedSkin ~= "" then
		local validSkin = ShopConfig.Skins[profile.EquippedSkin] ~= nil
			and hasEntry(profile.UnlockedSkins, profile.EquippedSkin)
		if not validSkin then
			if hasEntry(profile.UnlockedSkins, "Classic Red Coat") then
				profile.EquippedSkin = "Classic Red Coat"
			else
				profile.EquippedSkin = profile.UnlockedSkins[1] or ""
			end
		end
	end

	if profile.EquippedToy ~= "" then
		local validToy = ShopConfig.Toys[profile.EquippedToy] ~= nil
			and hasEntry(profile.OwnedToys, profile.EquippedToy)
		if not validToy then
			profile.EquippedToy = ""
		end
	end

	local maxSlots = if profile.OwnedGamePasses.DualPerkHarness then 2 else 1
	local validPerks: { string } = {}
	for _, perkId in ipairs(profile.EquippedPerks) do
		if
			ShopConfig.Perks[perkId] ~= nil
			and hasEntry(profile.OwnedPerks, perkId)
			and not hasEntry(validPerks, perkId)
		then
			table.insert(validPerks, perkId)
			if #validPerks >= maxSlots then
				break
			end
		end
	end
	profile.EquippedPerks = validPerks
	profile.EquippedPerk = validPerks[1] or ""

	if not hasEntry(profile.UnlockedTitles, profile.EquippedTitle) then
		profile.EquippedTitle = profile.UnlockedTitles[1] or "Rookie Elf"
	end
end

function DataService:IsUnlimitedPlayer(player: Player): boolean
	return UnlimitedAccessConfig.IsWhitelisted(player)
end

local function syncLeaderstats(player: Player, profile: Types.PlayerProfile)
	local existingStats = player:FindFirstChild("leaderstats")
	local leaderstats: Folder
	if existingStats and existingStats:IsA("Folder") then
		leaderstats = existingStats
	else
		local newStats = Instance.new("Folder")
		newStats.Name = "leaderstats"
		newStats.Parent = player
		leaderstats = newStats
	end

	local existingCanes = leaderstats:FindFirstChild("Candy Canes")
	local canesVal: IntValue
	if existingCanes and existingCanes:IsA("IntValue") then
		canesVal = existingCanes
	else
		local newCanes = Instance.new("IntValue")
		newCanes.Name = "Candy Canes"
		newCanes.Parent = leaderstats
		canesVal = newCanes
	end
	canesVal.Value = profile.CandyCanes

	local existingLevel = leaderstats:FindFirstChild("Squad Level")
	local levelVal: IntValue
	if existingLevel and existingLevel:IsA("IntValue") then
		levelVal = existingLevel
	else
		local newLevel = Instance.new("IntValue")
		newLevel.Name = "Squad Level"
		newLevel.Parent = leaderstats
		levelVal = newLevel
	end
	levelVal.Value = profile.Level

	-- Keep legacy EquippedPerk in sync with EquippedPerks[1]
	profile.EquippedPerk = profile.EquippedPerks[1] or ""

	player:SetAttribute("EquippedTitle", profile.EquippedTitle)
	player:SetAttribute("EquippedSkin", profile.EquippedSkin)
	player:SetAttribute("EquippedPerk", profile.EquippedPerk)
	player:SetAttribute("EquippedPerks", table.concat(profile.EquippedPerks, ","))
	player:SetAttribute("MaxPerkSlots", if profile.OwnedGamePasses.DualPerkHarness then 2 else 1)
	player:SetAttribute("IsVIP", profile.OwnedGamePasses.VIPNorthPolePass == true)
	player:SetAttribute("EquippedToy", profile.EquippedToy)
	player:SetAttribute("HasCompletedTutorial", profile.HasCompletedTutorial)
	player:SetAttribute("HasUnlimitedItems", UnlimitedAccessConfig.IsWhitelisted(player))
	player:SetAttribute("Consumable_PatrolBusPass", profile.Consumables.PatrolBusPass or 0)
	player:SetAttribute("Consumable_DogBiscuit", profile.Consumables.DogBiscuit or 0)

	for perkId, perkDef in pairs(ShopConfig.Perks) do
		if perkDef.Levels then
			local lv = if hasEntry(profile.OwnedPerks, perkId) then (profile.PerkLevels[perkId] or 1) else 0
			player:SetAttribute("PerkLevel_" .. perkId, lv)
		end
	end
end

function DataService:LoadProfile(player: Player): Types.PlayerProfile
	local userId = player.UserId
	if profiles[userId] then
		return profiles[userId]
	end
	if loadingProfiles[userId] then
		while loadingProfiles[userId] and not profiles[userId] and player.Parent do
			task.wait(0.05)
		end
		if profiles[userId] then
			return profiles[userId]
		end
	end

	loadingProfiles[userId] = true

	local loadedData: any = nil
	if not useMemoryFallback and dataStore then
		local ok, result = pcall(function()
			return (dataStore :: DataStore):GetAsync("Player_" .. tostring(userId))
		end)
		if ok then
			loadedData = result
		else
			warn(string.format("[DataService] DataStore read fallback to memory (%s)", tostring(result)))
			useMemoryFallback = true
		end
	end

	local profile = reconcileProfile(loadedData)
	profile.Level = GameConfig.GetLevelForXP(profile.XP)
	if self:IsUnlimitedPlayer(player) then
		baseProfiles[userId] = cloneProfile(profile)
		applyUnlimitedOverlay(profile)
	end
	sanitizeEquippedLoadout(profile)
	profiles[userId] = profile
	loadingProfiles[userId] = nil

	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)

	if onProfileLoadedCallback then
		task.defer(function()
			if player.Parent and onProfileLoadedCallback then
				onProfileLoadedCallback(player, profile)
			end
		end)
	end

	return profile
end

function DataService:MarkTutorialCompleted(player: Player, grantWelcomeBonus: boolean): boolean
	local profile: Types.PlayerProfile = self:GetProfile(player)
	local wasFirstCompletion = not profile.HasCompletedTutorial
	profile.HasCompletedTutorial = true

	local bonusGranted = false
	if wasFirstCompletion and grantWelcomeBonus then
		profile.CandyCanes += 50
		bonusGranted = true
	end

	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)
	task.spawn(function()
		self:SaveProfile(player)
	end)
	return bonusGranted
end

function DataService:ScheduleSave(player: Player, delaySeconds: number?)
	local userId = player.UserId
	local existing = pendingSaveThreads[userId]
	if existing then
		task.cancel(existing)
		pendingSaveThreads[userId] = nil
	end

	pendingSaveThreads[userId] = task.delay(delaySeconds or 1.5, function()
		pendingSaveThreads[userId] = nil
		if player.Parent and profiles[userId] then
			self:SaveProfile(player)
		end
	end)
end

function DataService:SaveProfile(player: Player): boolean
	local userId = player.UserId
	local pending = pendingSaveThreads[userId]
	if pending then
		task.cancel(pending)
		pendingSaveThreads[userId] = nil
	end

	local profile = profiles[userId]
	if not profile then
		return false
	end
	if useMemoryFallback or not dataStore then
		return true
	end

	-- Keep whitelisted players' persisted DataStore clean so removing them later restores normal progression,
	-- while still remembering their equipped loadout & tutorial state across sessions.
	local payloadToSave = profile
	if self:IsUnlimitedPlayer(player) and baseProfiles[userId] then
		local base = baseProfiles[userId]
		base.HasCompletedTutorial = profile.HasCompletedTutorial
		base.EquippedSkin = profile.EquippedSkin
		base.EquippedTitle = profile.EquippedTitle
		base.EquippedPerk = profile.EquippedPerks[1] or ""
		base.EquippedPerks = table.clone(profile.EquippedPerks)
		base.EquippedToy = profile.EquippedToy
		payloadToSave = base
	end

	local ok, err = pcall(function()
		(dataStore :: DataStore):SetAsync("Player_" .. tostring(userId), payloadToSave)
	end)
	if not ok then
		warn(string.format("[DataService] Failed to save profile for %s: %s", player.Name, tostring(err)))
	end
	return ok
end

function DataService:GetProfile(player: Player): Types.PlayerProfile
	return profiles[player.UserId] or self:LoadProfile(player)
end

function DataService:SyncProfile(player: Player)
	local profile = self:GetProfile(player)
	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)
end

function DataService:HasEquippedPerk(player: Player, perkId: string): boolean
	local profile = self:GetProfile(player)
	return hasEntry(profile.EquippedPerks, perkId)
end

function DataService:GetPerkLevel(player: Player, perkId: string): number
	local profile = self:GetProfile(player)
	if not hasEntry(profile.EquippedPerks, perkId) then
		return 0
	end
	return math.max(1, profile.PerkLevels[perkId] or 1)
end

function DataService:HasGamePass(player: Player, passKey: string): boolean
	local profile = self:GetProfile(player)
	return profile.OwnedGamePasses[passKey] == true
end

function DataService:GetMaxPerkSlots(player: Player): number
	return if self:HasGamePass(player, "DualPerkHarness") then 2 else 1
end

function DataService:GrantCandyCanes(player: Player, amount: number)
	if amount <= 0 then
		return
	end
	local profile: Types.PlayerProfile = self:GetProfile(player)
	profile.CandyCanes += math.floor(amount)
	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)
end

function DataService:GrantConsumable(player: Player, itemId: string, count: number)
	if count <= 0 then
		return
	end
	local profile: Types.PlayerProfile = self:GetProfile(player)
	profile.Consumables[itemId] = (profile.Consumables[itemId] or 0) + math.floor(count)
	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)
end

function DataService:HasProcessedReceipt(player: Player, purchaseId: string): boolean
	local profile: Types.PlayerProfile = self:GetProfile(player)
	return hasEntry(profile.ProcessedReceipts, purchaseId)
end

function DataService:MarkReceiptProcessed(player: Player, purchaseId: string)
	local profile: Types.PlayerProfile = self:GetProfile(player)
	if not hasEntry(profile.ProcessedReceipts, purchaseId) then
		table.insert(profile.ProcessedReceipts, purchaseId)
		while #profile.ProcessedReceipts > MAX_PROCESSED_RECEIPTS do
			table.remove(profile.ProcessedReceipts, 1)
		end
	end
end

function DataService:GetConsumableCount(player: Player, itemId: string): number
	local profile = self:GetProfile(player)
	return profile.Consumables[itemId] or 0
end

function DataService:ConsumeItem(player: Player, itemId: string): boolean
	if self:IsUnlimitedPlayer(player) then
		return true
	end
	local profile = self:GetProfile(player)
	local current = profile.Consumables[itemId] or 0
	if current <= 0 then
		return false
	end
	profile.Consumables[itemId] = current - 1
	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)
	return true
end

function DataService:ApplyRoundRewards(
	player: Player,
	baseReward: Types.RewardResult,
	roundChaos: number
): (Types.PlayerProfile, { string }, { string }, number, number)
	local profile: Types.PlayerProfile = self:GetProfile(player)
	local coinsEarned = baseReward.Coins
	local xpEarned = baseReward.XP

	-- VIP North Pole Commander: 2.0x Candy Canes & 1.5x XP
	if profile.OwnedGamePasses.VIPNorthPolePass then
		coinsEarned = math.floor(coinsEarned * 2.0)
		xpEarned = math.floor(xpEarned * 1.5)
	end

	-- Golden Peppermint Charm: level-scaled bonus Candy Canes (+10% to +35%, stacks multiplicatively with VIP)
	local magnetLevel = self:GetPerkLevel(player, "PeppermintMagnet")
	if magnetLevel > 0 then
		local levelData = ShopConfig.GetPerkLevelData("PeppermintMagnet", magnetLevel)
		local mult = if levelData and levelData.CandyCaneMultiplier then levelData.CandyCaneMultiplier else 1.10
		coinsEarned = math.floor(coinsEarned * mult)
	end

	profile.CandyCanes += coinsEarned
	profile.XP += xpEarned
	profile.RoundsPlayed += 1
	profile.TotalChaosPoints += roundChaos
	profile.Level = GameConfig.GetLevelForXP(profile.XP)

	local newTitles: { string } = {}
	local newSkins: { string } = {}

	-- Check XP Title Milestones (only auto-equip if player hasn't manually picked another title)
	for _, milestone in ipairs(GameConfig.TitleMilestones) do
		if profile.XP >= milestone.RequiredXP and not hasEntry(profile.UnlockedTitles, milestone.Title) then
			table.insert(profile.UnlockedTitles, milestone.Title)
			table.insert(newTitles, milestone.Title)
			if profile.EquippedTitle == "Rookie Elf" then
				profile.EquippedTitle = milestone.Title
			end
		end
	end

	-- Check Chaos Title Milestones
	for _, milestone in ipairs(GameConfig.ChaosTitles) do
		if
			profile.TotalChaosPoints >= milestone.RequiredChaos
			and not hasEntry(profile.UnlockedTitles, milestone.Title)
		then
			table.insert(profile.UnlockedTitles, milestone.Title)
			table.insert(newTitles, milestone.Title)
			if profile.EquippedTitle == "Rookie Elf" then
				profile.EquippedTitle = milestone.Title
			end
		end
	end

	syncLeaderstats(player, profile)
	Network.FireClient("ProfileUpdated", player, profile)
	return profile, newTitles, newSkins, coinsEarned, xpEarned
end

function DataService:Init()
	local ok, store = pcall(function()
		return DataStoreService:GetDataStore(DATASTORE_NAME)
	end)
	if ok and store then
		dataStore = store
	else
		useMemoryFallback = true
		warn("[DataService] Running with in-memory session storage (Studio unpublished place)")
	end
end

function DataService:Start()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(function()
			self:LoadProfile(player)
		end)
	end

	Players.PlayerAdded:Connect(function(player: Player)
		self:LoadProfile(player)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		self:SaveProfile(player)
		profiles[player.UserId] = nil
		baseProfiles[player.UserId] = nil
		loadingProfiles[player.UserId] = nil
		pendingSaveThreads[player.UserId] = nil
	end)

	game:BindToClose(function()
		for _, player in ipairs(Players:GetPlayers()) do
			self:SaveProfile(player)
		end
	end)
end

DataService._CreateDefaultProfile = createDefaultProfile
DataService._ReconcileProfile = reconcileProfile
DataService._SanitizeEquippedLoadout = sanitizeEquippedLoadout

function DataService:_ResetForTests(customDataStore: any?, forceMemoryFallback: boolean?, resetCallbacks: boolean?)
	for _, pending in pairs(pendingSaveThreads) do
		task.cancel(pending)
	end
	table.clear(pendingSaveThreads)
	table.clear(profiles)
	table.clear(baseProfiles)
	table.clear(loadingProfiles)
	dataStore = customDataStore
	useMemoryFallback = if forceMemoryFallback ~= nil then forceMemoryFallback else (customDataStore == nil)
	if resetCallbacks then
		onProfileLoadedCallback = nil
	end
end

return DataService
