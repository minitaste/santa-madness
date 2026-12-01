--!strict
--[[
	ShopService.luau
	Authoritative server service for the North Pole Candy Cane Shop:
	- Validates purchases & equips across Skins, Match Perks, and Hub Toys
	- Attaches 3D Character Skin cosmetics (Coat, Trim, Festive Hat, Particle Aura, Overhead Badge)
	- Applies passive Match Perks (Turbo Elf Boots WalkSpeed, Truth Goggles Attribute, Peppermint Charm)
	- Provisions interactive Hub Fun Toy Tools (Snowball Blaster, Steaming Hot Cocoa, Sleigh Bell Sparkler)
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))

local DataService = require(script.Parent.DataService)

local ShopService = {}
local toyCooldowns: { [number]: number } = {}
local dashCooldowns: { [number]: number } = {}
local sprintingPlayers: { [number]: boolean } = {}
local sugarRushUntil: { [number]: number } = {}
local HYPER_DASH_COOLDOWN_SECONDS = 6.0

local function hasEntry(list: { string }, value: string): boolean
	for _, entry in ipairs(list) do
		if entry == value then
			return true
		end
	end
	return false
end

local function removeEntry(list: { string }, value: string): boolean
	for i, entry in ipairs(list) do
		if entry == value then
			table.remove(list, i)
			return true
		end
	end
	return false
end

local function weldCosmetic(root: BasePart, part: BasePart, offset: CFrame)
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.CFrame = root.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
end

local function getBaseWalkSpeed(profile: Types.PlayerProfile): number
	local bonus = 0
	if hasEntry(profile.EquippedPerks, "HyperSleighDash") then
		bonus += 6
	end
	if hasEntry(profile.EquippedPerks, "TurboElfBoots") then
		local bootsLevel = math.max(1, profile.PerkLevels.TurboElfBoots or 1)
		local levelData = ShopConfig.GetPerkLevelData("TurboElfBoots", bootsLevel)
		bonus += if levelData and levelData.WalkSpeedBonus then levelData.WalkSpeedBonus else 2
	end
	return math.min(GameConfig.Movement.MaxWalkSpeed, GameConfig.Movement.BaseWalkSpeed + bonus)
end

local function getEffectiveWalkSpeed(player: Player, profile: Types.PlayerProfile): number
	local speed = getBaseWalkSpeed(profile)
	if sprintingPlayers[player.UserId] then
		speed += GameConfig.Movement.SprintSpeedBonus
	end
	local rushEnd = sugarRushUntil[player.UserId]
	if rushEnd and os.clock() < rushEnd then
		speed += 6
	end
	return math.min(GameConfig.Movement.MaxWalkSpeed, speed)
end

local function applyMovementSpeed(player: Player)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not humanoid or humanoid.Health <= 0 then
		return
	end
	-- Do not overwrite WalkSpeed while a cutscene, NPC action, or door lockpick has movement locked
	if humanoid.WalkSpeed <= 0 then
		return
	end
	local profile = DataService:GetProfile(player)
	humanoid.WalkSpeed = getEffectiveWalkSpeed(player, profile)
end

--[[
	Builds and equips the selected Hub Fun Toy Tool into the player's Backpack.
]]
local function provisionHubToyTool(player: Player, character: Model, profile: Types.PlayerProfile)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		for _, child in ipairs(backpack:GetChildren()) do
			if child:IsA("Tool") and child:GetAttribute("SantaSquadHubToy") == true then
				child:Destroy()
			end
		end
	end
	for _, child in ipairs(character:GetChildren()) do
		if child:IsA("Tool") and child:GetAttribute("SantaSquadHubToy") == true then
			child:Destroy()
		end
	end

	local toyId = profile.EquippedToy
	if toyId == "" then
		return
	end
	local toyDef = ShopConfig.Toys[toyId]
	if not toyDef or not backpack then
		return
	end

	local tool = Instance.new("Tool")
	tool.Name = toyDef.DisplayName
	tool.ToolTip = toyDef.Description
	tool.RequiresHandle = true
	tool:SetAttribute("SantaSquadHubToy", true)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.CanCollide = false
	handle.Massless = true

	if toyId == "SnowballLauncher" then
		handle.Size = Vector3.new(0.9, 1.1, 2.2)
		handle.Color = Color3.fromRGB(85, 195, 255)
		handle.Material = Enum.Material.Metal
	elseif toyId == "HotCocoaMug" then
		handle.Size = Vector3.new(1.1, 1.3, 1.1)
		handle.Color = Color3.fromRGB(185, 75, 55)
		handle.Material = Enum.Material.SmoothPlastic
	else
		handle.Size = Vector3.new(0.4, 2.4, 0.4)
		handle.Color = Color3.fromRGB(255, 215, 70)
		handle.Material = Enum.Material.Neon
	end
	handle.Parent = tool

	tool.Activated:Connect(function()
		local now = os.clock()
		if toyCooldowns[player.UserId] and now - toyCooldowns[player.UserId] < 0.75 then
			return
		end
		toyCooldowns[player.UserId] = now

		local char = player.Character
		local hrp = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		local humanoid = if char then char:FindFirstChildOfClass("Humanoid") else nil
		if not char or not hrp or not humanoid then
			return
		end

		if toyId == "SnowballLauncher" then
			local snowball = Instance.new("Part")
			snowball.Name = "FestiveSnowball"
			snowball.Shape = Enum.PartType.Ball
			snowball.Size = Vector3.new(1.5, 1.5, 1.5)
			snowball.Color = Color3.fromRGB(245, 250, 255)
			snowball.Material = Enum.Material.Snow
			snowball.CanCollide = false
			snowball.CFrame = hrp.CFrame * CFrame.new(0, 1.2, -3.5)
			snowball.Parent = Workspace

			local trail = Instance.new("ParticleEmitter")
			trail.Color = ColorSequence.new(Color3.fromRGB(215, 245, 255))
			trail.Size = NumberSequence.new(0.5, 0)
			trail.Lifetime = NumberRange.new(0.3, 0.5)
			trail.Rate = 45
			trail.Speed = NumberRange.new(2, 5)
			trail.Parent = snowball

			snowball.AssemblyLinearVelocity = hrp.CFrame.LookVector * 78 + Vector3.new(0, 14, 0)
			Debris:AddItem(snowball, 2.5)

			snowball.Touched:Connect(function(hit: BasePart)
				if hit:IsDescendantOf(char) then
					return
				end
				trail:Emit(25)
			end)

		elseif toyId == "HotCocoaMug" then
			local burst = Instance.new("ParticleEmitter")
			burst.Color = ColorSequence.new(Color3.fromRGB(255, 230, 140))
			burst.Size = NumberSequence.new(0.6, 0)
			burst.Lifetime = NumberRange.new(0.6, 1.1)
			burst.Speed = NumberRange.new(5, 10)
			burst.SpreadAngle = Vector2.new(180, 180)
			burst.Rate = 0
			burst.Parent = hrp
			burst:Emit(30)
			Debris:AddItem(burst, 1.5)

			sugarRushUntil[player.UserId] = os.clock() + 6
			applyMovementSpeed(player)
			Network.FireClient("ShopFeedback", player, true, "☕ Peppermint Sugar Rush! (+6 Speed for 6s)")

			task.delay(6.05, function()
				if player.Parent then
					applyMovementSpeed(player)
				end
			end)

		elseif toyId == "SleighBellSparkler" then
			local sparks = Instance.new("ParticleEmitter")
			sparks.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 235, 90)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(95, 240, 255)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 95, 130)),
			})
			sparks.Size = NumberSequence.new(0.7, 0)
			sparks.Lifetime = NumberRange.new(0.8, 1.4)
			sparks.Speed = NumberRange.new(12, 24)
			sparks.SpreadAngle = Vector2.new(180, 180)
			sparks.Rate = 0
			sparks.Parent = handle
			sparks:Emit(55)
			Debris:AddItem(sparks, 1.8)
		end
	end)

	tool.Parent = backpack
end

--[[
	Applies the player's equipped 3D Skin Outfit, overhead Title badge, Passive Perk, and Hub Toy
	to their active character rig.
]]
function ShopService:ApplyLoadoutToCharacter(player: Player, character: Model)
	local profile = DataService:GetProfile(player)
	local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
	local hrp = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local head = character:WaitForChild("Head", 5) :: BasePart?
	if not humanoid or not hrp or not head or not character.Parent then
		return
	end

	-- 1. Apply WalkSpeed Perk + Sprint state
	humanoid.WalkSpeed = getEffectiveWalkSpeed(player, profile)
	player:SetAttribute("BaseWalkSpeed", getBaseWalkSpeed(profile))
	player:SetAttribute("IsSprinting", sprintingPlayers[player.UserId] == true)

	-- 2. Apply 3D Skin Outfit & Overhead Title/Skin Badge
	local existingCosmetics = character:FindFirstChild("SantaSquadCosmetics")
	if existingCosmetics then
		existingCosmetics:Destroy()
	end

	local cosmeticsFolder = Instance.new("Folder")
	cosmeticsFolder.Name = "SantaSquadCosmetics"
	cosmeticsFolder.Parent = character

	local skinDef = ShopConfig.Skins[profile.EquippedSkin] or ShopConfig.Skins["Classic Red Coat"]
	local torsoTarget = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or hrp) :: BasePart

	-- 3D Festive Coat / Tunic
	local coat = Instance.new("Part")
	coat.Name = "FestiveCoatOverlay"
	coat.Size = Vector3.new(2.15, 2.05, 1.18)
	coat.Color = skinDef.TorsoColor or Color3.fromRGB(200, 35, 45)
	coat.Material = Enum.Material.SmoothPlastic
	coat.Parent = cosmeticsFolder
	weldCosmetic(torsoTarget, coat, CFrame.new(0, 0, 0))

	-- Fur / Gold Trim Belt
	local belt = Instance.new("Part")
	belt.Name = "CoatTrimBelt"
	belt.Size = Vector3.new(2.22, 0.36, 1.24)
	belt.Color = skinDef.TrimColor or Color3.fromRGB(245, 248, 255)
	belt.Material = Enum.Material.SmoothPlastic
	belt.Parent = cosmeticsFolder
	weldCosmetic(torsoTarget, belt, CFrame.new(0, -0.55, 0))

	-- Festive Santa / Elf Cap on Head
	local hatBrim = Instance.new("Part")
	hatBrim.Name = "FestiveHatBrim"
	hatBrim.Size = Vector3.new(1.95, 0.35, 1.95)
	hatBrim.Color = skinDef.TrimColor or Color3.fromRGB(245, 248, 255)
	hatBrim.Material = Enum.Material.SmoothPlastic
	hatBrim.Parent = cosmeticsFolder
	weldCosmetic(head, hatBrim, CFrame.new(0, 0.65, 0))

	local hatCrown = Instance.new("Part")
	hatCrown.Name = "FestiveHatCrown"
	hatCrown.Size = Vector3.new(1.65, 1.0, 1.65)
	hatCrown.Color = skinDef.HatColor or Color3.fromRGB(210, 35, 45)
	hatCrown.Material = Enum.Material.SmoothPlastic
	hatCrown.Parent = cosmeticsFolder
	weldCosmetic(head, hatCrown, CFrame.new(0, 1.25, 0))

	local pomPom = Instance.new("Part")
	pomPom.Name = "HatPomPom"
	pomPom.Shape = Enum.PartType.Ball
	pomPom.Size = Vector3.new(0.6, 0.6, 0.6)
	pomPom.Color = skinDef.TrimColor or Color3.fromRGB(255, 255, 255)
	pomPom.Material = Enum.Material.Neon
	pomPom.Parent = cosmeticsFolder
	weldCosmetic(head, pomPom, CFrame.new(0, 1.85, 0.25))

	-- Optional High-Tier Particle Aura
	if skinDef.HasAura then
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "SkinAuraEmitter"
		if skinDef.IsPrismaticAura then
			aura.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, skinDef.AuraColor or Color3.fromRGB(115, 255, 225)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 220, 95)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(195, 130, 255)),
			})
			aura.LightEmission = 0.7
		else
			aura.Color = ColorSequence.new(skinDef.AuraColor or skinDef.AccentColor)
		end
		aura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(1, 0),
		})
		aura.Lifetime = NumberRange.new(1.0, 1.6)
		aura.Rate = 24
		aura.Speed = NumberRange.new(2, 4)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Parent = coat
	end

	-- Overhead Squad Title & Level Nameplate
	local nameplate = Instance.new("BillboardGui")
	nameplate.Name = "SquadNameplate"
	nameplate.Adornee = head
	nameplate.Size = UDim2.fromOffset(240, 50)
	nameplate.StudsOffset = Vector3.new(0, 2.8, 0)
	nameplate.MaxDistance = 75
	nameplate.Parent = cosmeticsFolder

	local isVIP = profile.OwnedGamePasses.VIPNorthPolePass == true
	local vipPrefix = if isVIP then "👑 [VIP] " else "🎖️ "

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Size = UDim2.fromScale(1, 0.5)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.FredokaOne
	titleLbl.TextColor3 = if isVIP then Color3.fromRGB(255, 225, 75) else skinDef.AccentColor
	titleLbl.TextStrokeTransparency = 0.2
	titleLbl.TextScaled = true
	titleLbl.Text = string.format("%s%s • Lv.%d", vipPrefix, profile.EquippedTitle, profile.Level)
	titleLbl.Parent = nameplate

	local nameLbl = Instance.new("TextLabel")
	nameLbl.Size = UDim2.fromScale(1, 0.5)
	nameLbl.Position = UDim2.fromScale(0, 0.5)
	nameLbl.BackgroundTransparency = 1
	nameLbl.Font = Enum.Font.GothamBold
	nameLbl.TextColor3 = Color3.fromRGB(240, 248, 255)
	nameLbl.TextStrokeTransparency = 0.25
	nameLbl.TextScaled = true
	nameLbl.Text = string.format("%s (%s)", player.DisplayName, skinDef.DisplayName)
	nameLbl.Parent = nameplate

	-- 3. Provision Hub Fun Toy Tool
	provisionHubToyTool(player, character, profile)
end

function ShopService:ApplyLoadoutToPlayer(player: Player)
	if player.Character then
		self:ApplyLoadoutToCharacter(player, player.Character)
	end
end

--[[
	Handles zero-trust validated Buy / Equip / Unequip requests from ShopController.
]]
function ShopService:HandleShopAction(player: Player, action: string, category: Types.ShopCategory, itemId: string)
	if type(action) ~= "string" or type(category) ~= "string" or type(itemId) ~= "string" then
		return
	end
	if category ~= "Skin" and category ~= "Perk" and category ~= "Toy" and category ~= "Consumable" then
		return
	end

	local profile = DataService:GetProfile(player)

	if action == "Unequip" then
		if category == "Perk" then
			removeEntry(profile.EquippedPerks, itemId)
			profile.EquippedPerk = profile.EquippedPerks[1] or ""
		elseif category == "Toy" then
			profile.EquippedToy = ""
		end
		DataService:SyncProfile(player)
		self:ApplyLoadoutToPlayer(player)
		Network.FireClient("ShopFeedback", player, true, "Item unequipped.")
		return
	end

	if action == "Upgrade" then
		if category ~= "Perk" then
			return
		end
		local itemDef = ShopConfig.GetItem("Perk", itemId)
		if not itemDef or itemDef.Currency == "Robux" or not itemDef.Levels then
			return
		end
		if not hasEntry(profile.OwnedPerks, itemId) then
			Network.FireClient("ShopFeedback", player, false, "Unlock this perk before upgrading it!")
			return
		end

		local maxLevel = itemDef.MaxLevel or #itemDef.Levels
		local currentLevel = math.max(1, profile.PerkLevels[itemId] or 1)
		if currentLevel >= maxLevel then
			Network.FireClient("ShopFeedback", player, false, "⭐ This perk is already at MAX level!")
			return
		end

		local nextLevel = currentLevel + 1
		local nextLevelDef = itemDef.Levels[nextLevel]
		if not nextLevelDef then
			return
		end

		if profile.Level < nextLevelDef.RequiredPlayerLevel then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				string.format("Requires Squad Level %d to upgrade to Lv.%d!", nextLevelDef.RequiredPlayerLevel, nextLevel)
			)
			return
		end
		if profile.CandyCanes < nextLevelDef.UpgradeCost then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				string.format("Need %d 🍬 Candy Canes to upgrade!", nextLevelDef.UpgradeCost)
			)
			return
		end

		profile.CandyCanes -= nextLevelDef.UpgradeCost
		profile.PerkLevels[itemId] = nextLevel
		DataService:SyncProfile(player)
		self:ApplyLoadoutToPlayer(player)

		Network.FireClient(
			"ShopFeedback",
			player,
			true,
			string.format("⬆️ Upgraded %s %s to Lv.%d/%d! (%s)", itemDef.Icon, itemDef.DisplayName, nextLevel, maxLevel, nextLevelDef.Summary)
		)
		return
	end

	if action ~= "BuyOrEquip" then
		return
	end

	local itemDef = ShopConfig.GetItem(category, itemId)
	if not itemDef then
		return
	end

	local isRobuxOnly = (itemDef.Currency == "Robux")

	-- Stackable Consumable purchase flow (can be bought repeatedly with Candy Canes unless Robux-only)
	if category == "Consumable" then
		if DataService:IsUnlimitedPlayer(player) then
			Network.FireClient(
				"ShopFeedback",
				player,
				true,
				string.format("∞ You already have unlimited %s %s!", itemDef.Icon, itemDef.DisplayName)
			)
			return
		end
		if isRobuxOnly then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				"💎 This item is Robux-exclusive! Use the Robux purchase button."
			)
			return
		end
		if profile.Level < itemDef.RequiredLevel then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				string.format("Requires Squad Level %d!", itemDef.RequiredLevel)
			)
			return
		end
		if profile.CandyCanes < itemDef.PriceCandyCanes then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				string.format("Need %d 🍬 Candy Canes!", itemDef.PriceCandyCanes)
			)
			return
		end

		profile.CandyCanes -= itemDef.PriceCandyCanes
		local newCount = (profile.Consumables[itemId] or 0) + 1
		profile.Consumables[itemId] = newCount
		DataService:SyncProfile(player)

		Network.FireClient(
			"ShopFeedback",
			player,
			true,
			string.format("Purchased %s %s! (Owned: %d)", itemDef.Icon, itemDef.DisplayName, newCount)
		)
		return
	end

	local ownedList: { string } = if category == "Skin"
		then profile.UnlockedSkins
		elseif category == "Perk" then profile.OwnedPerks
		else profile.OwnedToys

	local isOwned = hasEntry(ownedList, itemId)

	if not isOwned then
		if isRobuxOnly then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				"💎 This item is Robux-exclusive! Unlock it with Robux."
			)
			return
		end
		if profile.Level < itemDef.RequiredLevel then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				string.format("Requires Squad Level %d!", itemDef.RequiredLevel)
			)
			return
		end
		if profile.CandyCanes < itemDef.PriceCandyCanes then
			Network.FireClient(
				"ShopFeedback",
				player,
				false,
				string.format("Need %d 🍬 Candy Canes!", itemDef.PriceCandyCanes)
			)
			return
		end

		profile.CandyCanes -= itemDef.PriceCandyCanes
		table.insert(ownedList, itemId)
		if category == "Perk" and itemDef.Levels then
			profile.PerkLevels[itemId] = math.max(1, profile.PerkLevels[itemId] or 1)
		end
	end

	if category == "Skin" then
		profile.EquippedSkin = itemId
	elseif category == "Perk" then
		if not hasEntry(profile.EquippedPerks, itemId) then
			local maxSlots = DataService:GetMaxPerkSlots(player)
			while #profile.EquippedPerks >= maxSlots do
				table.remove(profile.EquippedPerks, 1)
			end
			table.insert(profile.EquippedPerks, itemId)
		end
		profile.EquippedPerk = profile.EquippedPerks[1] or ""
	elseif category == "Toy" then
		profile.EquippedToy = itemId
	end

	DataService:SyncProfile(player)
	self:ApplyLoadoutToPlayer(player)

	local feedbackMsg = if isOwned
		then string.format("Equipped %s %s!", itemDef.Icon, itemDef.DisplayName)
		else string.format("Purchased & Equipped %s %s!", itemDef.Icon, itemDef.DisplayName)
	Network.FireClient("ShopFeedback", player, true, feedbackMsg)
end

--[[
	Executes active Robux Perk skills (e.g., [F] Hyper Sleigh Dash) with server-side validation & cooldown.
]]
function ShopService:HandleTriggerPerkSkill(player: Player, skillId: any)
	if skillId ~= "HyperSleighDash" then
		return
	end
	if not DataService:HasEquippedPerk(player, "HyperSleighDash") then
		return
	end

	local now = os.clock()
	local lastUse = dashCooldowns[player.UserId]
	if lastUse and (now - lastUse) < HYPER_DASH_COOLDOWN_SECONDS then
		return
	end
	dashCooldowns[player.UserId] = now

	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not hrp or not humanoid or humanoid.Health <= 0 then
		return
	end

	local look = hrp.CFrame.LookVector
	local flatDir = Vector3.new(look.X, 0, look.Z)
	if flatDir.Magnitude < 0.01 then
		flatDir = Vector3.new(0, 0, -1)
	else
		flatDir = flatDir.Unit
	end

	local att = Instance.new("Attachment")
	att.Name = "HyperDashAttachment"
	att.Parent = hrp

	local lv = Instance.new("LinearVelocity")
	lv.Name = "HyperDashVelocity"
	lv.Attachment0 = att
	lv.MaxForce = 55000
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Line
	lv.LineDirection = flatDir
	lv.LineVelocity = 68
	lv.Parent = hrp

	local burst = Instance.new("ParticleEmitter")
	burst.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(95, 240, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
	})
	burst.LightEmission = 0.8
	burst.Size = NumberSequence.new(0.7, 0)
	burst.Lifetime = NumberRange.new(0.3, 0.6)
	burst.Speed = NumberRange.new(6, 14)
	burst.SpreadAngle = Vector2.new(120, 120)
	burst.Rate = 90
	burst.Parent = hrp

	Debris:AddItem(lv, 0.22)
	Debris:AddItem(att, 0.25)
	task.delay(0.24, function()
		if burst and burst.Parent then
			burst.Enabled = false
		end
	end)
	Debris:AddItem(burst, 0.9)
end

function ShopService:HandleSetSprinting(player: Player, isSprinting: any)
	if type(isSprinting) ~= "boolean" then
		return
	end
	sprintingPlayers[player.UserId] = isSprinting
	player:SetAttribute("IsSprinting", isSprinting)
	applyMovementSpeed(player)
end

function ShopService:Init()
	Network.OnServerEvent("ShopAction", function(player: Player, action: any, category: any, itemId: any)
		self:HandleShopAction(player, action, category, itemId)
	end)
	Network.OnServerEvent("TriggerPerkSkill", function(player: Player, skillId: any)
		self:HandleTriggerPerkSkill(player, skillId)
	end)
	Network.OnServerEvent("SetSprinting", function(player: Player, isSprinting: any)
		self:HandleSetSprinting(player, isSprinting)
	end)
end

function ShopService:Start()
	local function setupPlayer(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			task.defer(function()
				self:ApplyLoadoutToCharacter(player, character)
			end)
		end)
		if player.Character then
			task.spawn(function()
				self:ApplyLoadoutToCharacter(player, player.Character)
			end)
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		setupPlayer(player)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	Players.PlayerRemoving:Connect(function(player: Player)
		sprintingPlayers[player.UserId] = nil
		sugarRushUntil[player.UserId] = nil
		toyCooldowns[player.UserId] = nil
		dashCooldowns[player.UserId] = nil
	end)
end

return ShopService
