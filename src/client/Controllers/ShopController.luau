--!strict
--[[
	ShopController.luau
	Festive Roblox Tile-Grid Shop for the North Pole Outfitter & Robux Store:
	- Opens via Quartermaster Barnaby's ProximityPrompt ("ShopOpenPrompt"), Top-Left "🛒 SHOP [B]", or KeyCode.B
	- 5 Chunky Category Tabs: Skins, Perks, Toys, Items, Robux
	- 3-Column Item Tiles with hover Info Strip (2-Column Featured Cards for Robux Store)
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local MonetizationConfig = require(Shared:WaitForChild("Config"):WaitForChild("MonetizationConfig"))

local ClientFolder = script.Parent.Parent
local UIFolder = ClientFolder:WaitForChild("UI")
local UtilFolder = ClientFolder:WaitForChild("Util")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))
local PriceCache = require(UtilFolder:WaitForChild("PriceCache"))
local UIController = require(script.Parent.UIController)

local ShopController = {}

local currentCategory: Types.ShopCategory = "Skin"
local latestProfile: Types.PlayerProfile = {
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

local shopGui: ScreenGui
local openShopTopBtn: UIComponents.TactileButton
local shopModal: UIComponents.ModalHandle
local balancePillLabel: TextLabel
local tabButtons: { [Types.ShopCategory]: UIComponents.TactileButton } = {}
local perkSlotBar: Frame
local perkSlotText: TextLabel
local perkUnlockBtn: UIComponents.TactileButton
local perkDualBadge: TextLabel
local skinWardrobeBar: Frame
local titleCyclerBtn: UIComponents.TactileButton
local itemsScroll: ScrollingFrame
local infoStripLabel: TextLabel
local onBeforeOpenCallback: (() -> ())? = nil
local onOpenWardrobeCallback: (() -> ())? = nil

function ShopController:SetOnBeforeOpenCallback(callback: () -> ())
	onBeforeOpenCallback = callback
end

function ShopController:SetOnOpenWardrobeCallback(callback: () -> ())
	onOpenWardrobeCallback = callback
end

local function hasEntry(list: { string }, value: string): boolean
	for _, item in ipairs(list) do
		if item == value then
			return true
		end
	end
	return false
end

local function getOrderedItems(category: Types.ShopCategory): { Types.ShopItemDefinition }
	local list: { Types.ShopItemDefinition } = {}
	if category == "Skin" then
		for _, id in ipairs(ShopConfig.SkinOrder) do
			local def = ShopConfig.Skins[id]
			if def then
				table.insert(list, def)
			end
		end
	elseif category == "Perk" then
		for _, id in ipairs(ShopConfig.PerkOrder) do
			local def = ShopConfig.Perks[id]
			if def then
				table.insert(list, def)
			end
		end
	elseif category == "Toy" then
		for _, id in ipairs(ShopConfig.ToyOrder) do
			local def = ShopConfig.Toys[id]
			if def then
				table.insert(list, def)
			end
		end
	elseif category == "Consumable" then
		for _, id in ipairs(ShopConfig.ConsumableOrder) do
			local def = ShopConfig.Consumables[id]
			if def then
				table.insert(list, def)
			end
		end
	end
	return list
end

local function setInfoText(text: string)
	if infoStripLabel then
		infoStripLabel.Text = text
	end
end

local function confirmCandyPurchase(
	title: string,
	message: string,
	cost: number,
	confirmText: string,
	confirmStyle: UITheme.ButtonStyleName,
	onConfirm: () -> ()
)
	local remaining = math.max(0, latestProfile.CandyCanes - cost)
	UIController:ShowConfirmDialog({
		Title = title,
		Message = message,
		DetailText = string.format("🍬 Cost: %d Canes  •  Balance After: 🍬 %d", cost, remaining),
		HeaderStyle = "Gold",
		ConfirmText = confirmText,
		CancelText = "Cancel",
		ConfirmStyle = confirmStyle,
		CancelStyle = "Slate",
		OnConfirm = onConfirm,
	})
end

local function confirmRobuxPurchase(
	icon: string,
	displayName: string,
	description: string,
	priceRobux: number,
	onConfirm: () -> ()
)
	local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
	local priceDetail = if isUnlimited
		then "✨ FREE (Unlimited Access)"
		else string.format("💎 Price: %d R$", priceRobux)
	UIController:ShowConfirmDialog({
		Title = "💎 CONFIRM PURCHASE",
		Message = string.format("%s %s\n%s", icon, displayName, description),
		DetailText = priceDetail,
		HeaderStyle = "Green",
		ConfirmText = if isUnlimited then "Claim Free" else "Continue",
		CancelText = "Cancel",
		ConfirmStyle = "Green",
		CancelStyle = "Slate",
		OnConfirm = onConfirm,
	})
end

local function clearScrollItems()
	for _, child in ipairs(itemsScroll:GetChildren()) do
		if child:IsA("GuiObject") or child:IsA("UILayout") then
			child:Destroy()
		end
	end
end

local function renderRobuxStoreGrid()
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.5, -8, 0, 126)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = itemsScroll

	local layoutOrder = 0

	-- 1. Permanent GamePasses
	for _, passKey in ipairs(MonetizationConfig.GamePassOrder) do
		local passDef = MonetizationConfig.GamePasses[passKey]
		if passDef then
			layoutOrder += 1
			local isOwned = latestProfile.OwnedGamePasses[passKey] == true

			local card = Instance.new("Frame")
			card.Name = "PassTile_" .. passKey
			card.LayoutOrder = layoutOrder
			card.BackgroundColor3 = if isOwned then Color3.fromRGB(224, 248, 232) else UITheme.Colors.CardCream
			card.Parent = itemsScroll
			UIComponents.ApplyCorner(card, 14)
			UIComponents.ApplyStroke(card, if isOwned then UITheme.Colors.HeaderGreen else UITheme.Colors.Outline, 2.5)

			-- Icon Stage
			local iconBg = Instance.new("Frame")
			iconBg.Size = UDim2.fromOffset(58, 58)
			iconBg.Position = UDim2.fromOffset(10, 10)
			iconBg.BackgroundColor3 = UITheme.Colors.PanelBg
			iconBg.Parent = card
			UIComponents.ApplyCorner(iconBg, 12)
			UIComponents.ApplyStroke(iconBg, passDef.AccentColor, 2.5)

			local iconLbl = Instance.new("TextLabel")
			iconLbl.Size = UDim2.fromScale(1, 1)
			iconLbl.BackgroundTransparency = 1
			iconLbl.Font = UITheme.Fonts.Display
			iconLbl.TextSize = 30
			iconLbl.Text = passDef.Icon
			iconLbl.Parent = iconBg

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -82, 0, 24)
			nameLbl.Position = UDim2.fromOffset(76, 10)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = UITheme.Fonts.Display
			nameLbl.TextColor3 = UITheme.Colors.TextDark
			nameLbl.TextSize = 16
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Text = passDef.DisplayName
			nameLbl.Parent = card

			local badgeLbl = Instance.new("TextLabel")
			badgeLbl.Size = UDim2.new(1, -82, 0, 32)
			badgeLbl.Position = UDim2.fromOffset(76, 34)
			badgeLbl.BackgroundTransparency = 1
			badgeLbl.Font = UITheme.Fonts.Body
			badgeLbl.TextColor3 = UITheme.Colors.TextMutedDark
			badgeLbl.TextSize = 11
			badgeLbl.TextWrapped = true
			badgeLbl.TextXAlignment = Enum.TextXAlignment.Left
			badgeLbl.TextYAlignment = Enum.TextYAlignment.Top
			badgeLbl.Text = passDef.BadgeText or "Permanent Pass"
			badgeLbl.Parent = card

			local passPrice = PriceCache.GetGamePassPrice(passKey, passDef.PriceRobux)
			local buyBtn = UIComponents.CreateButton({
				Name = "BuyPassBtn",
				Text = if isOwned then "✅ OWNED" else string.format("💎 %d R$", passPrice),
				Size = UDim2.new(1, -20, 0, 38),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -8),
				Style = if isOwned then "Slate" else "Green",
				TextSize = 15,
				LipHeight = 4,
				Parent = card,
			})
			if not isOwned then
				buyBtn.Button.Activated:Connect(function()
					confirmRobuxPurchase(
						passDef.Icon,
						passDef.DisplayName,
						passDef.Description,
						PriceCache.GetGamePassPrice(passKey, passDef.PriceRobux),
						function()
							Network.FireServer("MonetizationAction", "GamePass", passKey)
						end
					)
				end)
			end

			local function inspectPass()
				setInfoText(string.format("%s %s — %s", passDef.Icon, passDef.DisplayName, passDef.Description))
			end
			card.MouseEnter:Connect(inspectPass)
			card.InputBegan:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					inspectPass()
				end
			end)
		end
	end

	-- 2. DevProducts (Candy Packs & Bundles)
	for _, prodKey in ipairs(MonetizationConfig.DevProductOrder) do
		local prodDef = MonetizationConfig.DevProducts[prodKey]
		if prodDef then
			layoutOrder += 1

			local card = Instance.new("Frame")
			card.Name = "ProdTile_" .. prodKey
			card.LayoutOrder = layoutOrder
			card.BackgroundColor3 = UITheme.Colors.CardCream
			card.Parent = itemsScroll
			UIComponents.ApplyCorner(card, 14)
			UIComponents.ApplyStroke(card, UITheme.Colors.Outline, 2.5)

			local iconBg = Instance.new("Frame")
			iconBg.Size = UDim2.fromOffset(58, 58)
			iconBg.Position = UDim2.fromOffset(10, 10)
			iconBg.BackgroundColor3 = UITheme.Colors.PanelBg
			iconBg.Parent = card
			UIComponents.ApplyCorner(iconBg, 12)
			UIComponents.ApplyStroke(iconBg, prodDef.AccentColor, 2.5)

			local iconLbl = Instance.new("TextLabel")
			iconLbl.Size = UDim2.fromScale(1, 1)
			iconLbl.BackgroundTransparency = 1
			iconLbl.Font = UITheme.Fonts.Display
			iconLbl.TextSize = 28
			iconLbl.Text = prodDef.Icon
			iconLbl.Parent = iconBg

			local nameLbl = Instance.new("TextLabel")
			nameLbl.Size = UDim2.new(1, -82, 0, 24)
			nameLbl.Position = UDim2.fromOffset(76, 10)
			nameLbl.BackgroundTransparency = 1
			nameLbl.Font = UITheme.Fonts.Display
			nameLbl.TextColor3 = UITheme.Colors.TextDark
			nameLbl.TextSize = 16
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Text = prodDef.DisplayName
			nameLbl.Parent = card

			local badgeLbl = Instance.new("TextLabel")
			badgeLbl.Size = UDim2.new(1, -82, 0, 32)
			badgeLbl.Position = UDim2.fromOffset(76, 34)
			badgeLbl.BackgroundTransparency = 1
			badgeLbl.Font = UITheme.Fonts.Body
			badgeLbl.TextColor3 = UITheme.Colors.TextMutedDark
			badgeLbl.TextSize = 11
			badgeLbl.TextWrapped = true
			badgeLbl.TextXAlignment = Enum.TextXAlignment.Left
			badgeLbl.TextYAlignment = Enum.TextYAlignment.Top
			badgeLbl.Text = prodDef.BadgeText or "Consumable Pack"
			badgeLbl.Parent = card

			local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
			local prodPrice = PriceCache.GetDevProductPrice(prodKey, prodDef.PriceRobux)
			local buyBtn = UIComponents.CreateButton({
				Name = "BuyProdBtn",
				Text = if isUnlimited then "✨ FREE" else string.format("💎 %d R$", prodPrice),
				Size = UDim2.new(1, -20, 0, 38),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -8),
				Style = if isUnlimited then "Green" else "Gold",
				TextSize = 15,
				LipHeight = 4,
				Parent = card,
			})
			buyBtn.Button.Activated:Connect(function()
				confirmRobuxPurchase(
					prodDef.Icon,
					prodDef.DisplayName,
					prodDef.Description,
					PriceCache.GetDevProductPrice(prodKey, prodDef.PriceRobux),
					function()
						Network.FireServer("MonetizationAction", "DevProduct", prodKey)
					end
				)
			end)

			local function inspectProd()
				setInfoText(string.format("%s %s — %s", prodDef.Icon, prodDef.DisplayName, prodDef.Description))
			end
			card.MouseEnter:Connect(inspectProd)
			card.InputBegan:Connect(function(input: InputObject)
				if
					input.UserInputType == Enum.UserInputType.Touch
					or input.UserInputType == Enum.UserInputType.MouseButton1
				then
					inspectProd()
				end
			end)
		end
	end

	local rows = math.ceil(layoutOrder / 2)
	itemsScroll.CanvasSize = UDim2.fromOffset(0, rows * 136 + 12)
end

function ShopController:RenderShopItems()
	if not shopModal then
		return
	end

	local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
	local vipTag = if latestProfile.OwnedGamePasses.VIPNorthPolePass then " 👑" else ""
	balancePillLabel.Text = if isUnlimited
		then string.format("🍬 ∞%s", vipTag)
		else string.format("🍬 %d%s", latestProfile.CandyCanes, vipTag)

	for cat, tBtn in pairs(tabButtons) do
		local isSelected = (cat == currentCategory)
		if cat == "RobuxStore" then
			tBtn:SetStyle(if isSelected then "Green" else "Pine")
		else
			tBtn:SetStyle(if isSelected then "Gold" else "Pine")
		end
	end

	-- Perk Slot Header Strip (only visible on Perk tab) & 3D Wardrobe Shortcut Strip (only visible on Skin tab)
	local showPerkBar = (currentCategory == "Perk")
	local showSkinBar = (currentCategory == "Skin")
	perkSlotBar.Visible = showPerkBar
	skinWardrobeBar.Visible = showSkinBar
	if showPerkBar then
		local maxSlots = if latestProfile.OwnedGamePasses.DualPerkHarness then 2 else 1
		local equippedCount = #latestProfile.EquippedPerks
		perkSlotText.Text = string.format("⚡ Perk Slots: %d / %d", equippedCount, maxSlots)
		perkUnlockBtn.Container.Visible = (maxSlots < 2)
		perkDualBadge.Visible = (maxSlots >= 2)
		itemsScroll.Position = UDim2.fromOffset(4, 96)
		itemsScroll.Size = UDim2.new(1, -8, 1, -138)
	elseif showSkinBar then
		if titleCyclerBtn then
			local unlocked = latestProfile.UnlockedTitles or { "Rookie Elf" }
			local curTitle = latestProfile.EquippedTitle or "Rookie Elf"
			titleCyclerBtn:SetText(string.format("🎖️ %s (%d)", curTitle, #unlocked))
		end
		itemsScroll.Position = UDim2.fromOffset(4, 96)
		itemsScroll.Size = UDim2.new(1, -8, 1, -138)
	else
		itemsScroll.Position = UDim2.fromOffset(4, 52)
		itemsScroll.Size = UDim2.new(1, -8, 1, -94)
	end

	clearScrollItems()
	setInfoText(
		if ResponsiveUI.IsTouchMode()
			then "Tap an item to inspect its effect!"
			else "Hover an item to inspect its effect!"
	)

	if currentCategory == "RobuxStore" then
		renderRobuxStoreGrid()
		return
	end

	-- 3-Column Festive Tile Grid
	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(0.333, -8, 0, 152)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = itemsScroll

	local items = getOrderedItems(currentCategory)
	local isConsumableTab = (currentCategory == "Consumable")
	local ownedList: { string } = if currentCategory == "Skin"
		then latestProfile.UnlockedSkins
		elseif currentCategory == "Perk" then latestProfile.OwnedPerks
		elseif currentCategory == "Toy" then latestProfile.OwnedToys
		else {}

	-- Optional "Default Avatar (No Skin)" tile at the start of the Skins tab
	local extraTileCount = 0
	if currentCategory == "Skin" then
		extraTileCount = 1
		local noSkinActive = (latestProfile.EquippedSkin == "")

		local defaultTile = Instance.new("Frame")
		defaultTile.Name = "ShopTile_DefaultAvatar"
		defaultTile.LayoutOrder = 0
		defaultTile.BackgroundColor3 = if noSkinActive then Color3.fromRGB(224, 248, 232) else UITheme.Colors.CardCream
		defaultTile.Parent = itemsScroll
		UIComponents.ApplyCorner(defaultTile, 14)
		UIComponents.ApplyStroke(
			defaultTile,
			if noSkinActive then UITheme.Colors.HeaderGreen else UITheme.Colors.Outline,
			if noSkinActive then 3 else 2.5
		)

		local defStage = Instance.new("Frame")
		defStage.Size = UDim2.new(1, -16, 0, 58)
		defStage.Position = UDim2.fromOffset(8, 8)
		defStage.BackgroundColor3 = UITheme.Colors.PanelBg
		defStage.Parent = defaultTile
		UIComponents.ApplyCorner(defStage, 10)
		UIComponents.ApplyStroke(defStage, UITheme.Colors.Outline, 2)

		local defIcon = Instance.new("TextLabel")
		defIcon.Size = UDim2.fromScale(1, 1)
		defIcon.BackgroundTransparency = 1
		defIcon.Font = UITheme.Fonts.Display
		defIcon.TextSize = 34
		defIcon.Text = "👤"
		defIcon.Parent = defStage

		local defName = Instance.new("TextLabel")
		defName.Size = UDim2.new(1, -12, 0, 32)
		defName.Position = UDim2.fromOffset(6, 70)
		defName.BackgroundTransparency = 1
		defName.Font = UITheme.Fonts.Display
		defName.TextColor3 = UITheme.Colors.TextDark
		defName.TextSize = 14
		defName.TextWrapped = true
		defName.Text = "Default Avatar"
		defName.Parent = defaultTile

		local defBtn = UIComponents.CreateButton({
			Name = "ActionBtn",
			Text = if noSkinActive then "✅ ACTIVE" else "NO SKIN",
			Size = UDim2.new(1, -16, 0, 36),
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Style = if noSkinActive then "Slate" else "Blue",
			TextSize = 14,
			LipHeight = 4,
			Parent = defaultTile,
		})
		if not noSkinActive then
			defBtn.Button.Activated:Connect(function()
				Network.FireServer("ShopAction", "Unequip", "Skin", "")
			end)
		end

		local function inspectDefault()
			setInfoText("👤 Default Avatar — Wear your own Roblox avatar with no 3D outfit overlay.")
		end
		defaultTile.MouseEnter:Connect(inspectDefault)
		defaultTile.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				inspectDefault()
			end
		end)
	end

	for index, item in ipairs(items) do
		local isRobuxOnly = (item.Currency == "Robux")
		local consumableCount = if isConsumableTab and latestProfile.Consumables
			then (latestProfile.Consumables[item.Id] or 0)
			else 0
		local isOwned = if isConsumableTab then (consumableCount > 0) else hasEntry(ownedList, item.Id)
		local isEquipped = false
		if currentCategory == "Skin" then
			isEquipped = (latestProfile.EquippedSkin == item.Id)
		elseif currentCategory == "Perk" then
			isEquipped = hasEntry(latestProfile.EquippedPerks, item.Id)
		elseif currentCategory == "Toy" then
			isEquipped = (latestProfile.EquippedToy == item.Id)
		end

		local meetsLevel = (latestProfile.Level >= item.RequiredLevel)
		local canAfford = (latestProfile.CandyCanes >= item.PriceCandyCanes)

		local tile = Instance.new("Frame")
		tile.Name = "ShopTile_" .. item.Id
		tile.LayoutOrder = index
		tile.BackgroundColor3 = if isEquipped then Color3.fromRGB(224, 248, 232) else UITheme.Colors.CardCream
		tile.Parent = itemsScroll
		UIComponents.ApplyCorner(tile, 14)
		UIComponents.ApplyStroke(
			tile,
			if isEquipped
				then UITheme.Colors.HeaderGreen
				elseif isRobuxOnly and currentCategory == "Skin" then UITheme.Colors.RobuxGreen
				else UITheme.Colors.Outline,
			if isEquipped then 3 else 2.5
		)

		-- Top Icon Stage
		local iconStage = Instance.new("Frame")
		iconStage.Size = UDim2.new(1, -16, 0, 58)
		iconStage.Position = UDim2.fromOffset(8, 8)
		iconStage.BackgroundColor3 = UITheme.Colors.PanelBg
		iconStage.Parent = tile
		UIComponents.ApplyCorner(iconStage, 10)
		UIComponents.ApplyStroke(iconStage, item.AccentColor, 2)

		local iconLbl = Instance.new("TextLabel")
		iconLbl.Size = UDim2.fromScale(1, 1)
		iconLbl.BackgroundTransparency = 1
		iconLbl.Font = UITheme.Fonts.Display
		iconLbl.TextSize = 34
		iconLbl.Text = item.Icon
		iconLbl.Parent = iconStage

		-- 3-Color Outfit Palette Swatches for Skins
		if currentCategory == "Skin" and item.TorsoColor then
			local swatchColors = {
				item.TorsoColor,
				item.TrimColor or item.AccentColor,
				item.SecondaryColor or item.HatColor or item.AccentColor,
			}
			for sIdx, sColor in ipairs(swatchColors) do
				local dot = Instance.new("Frame")
				dot.Name = "Swatch_" .. tostring(sIdx)
				dot.Size = UDim2.fromOffset(10, 10)
				dot.Position = UDim2.new(0, 5 + (sIdx - 1) * 13, 1, -15)
				dot.BackgroundColor3 = sColor
				dot.ZIndex = 3
				dot.Parent = iconStage
				UIComponents.ApplyCorner(dot, 5)
				UIComponents.ApplyStroke(dot, UITheme.Colors.Outline, 1)
			end
		end

		local isUpgradeablePerk = (currentCategory == "Perk" and not isRobuxOnly and item.Levels ~= nil and #item.Levels > 0)
		local perkMaxLevel = if isUpgradeablePerk and item.Levels then (item.MaxLevel or #item.Levels) else 1
		local perkCurrentLevel = if isUpgradeablePerk and isOwned
			then math.clamp((latestProfile.PerkLevels and latestProfile.PerkLevels[item.Id]) or 1, 1, perkMaxLevel)
			else 0
		local isPerkMaxed = (isUpgradeablePerk and isOwned and perkCurrentLevel >= perkMaxLevel)

		-- Small Corner Tag (Owned count / Perk Level / Required Level / Robux)
		local tagText = if isConsumableTab
			then (if isUnlimited then "x∞" else string.format("x%d", consumableCount))
			elseif isRobuxOnly then (if currentCategory == "Skin" then "💎 ROBUX" else "💎")
			elseif isUpgradeablePerk and isOwned then (if isPerkMaxed then "★ MAX" else string.format("Lv.%d/%d", perkCurrentLevel, perkMaxLevel))
			elseif item.RequiredLevel > 1 then string.format("Lv.%d", item.RequiredLevel)
			else ""

		if tagText ~= "" then
			local tag = Instance.new("TextLabel")
			tag.AutomaticSize = Enum.AutomaticSize.X
			tag.Size = UDim2.fromOffset(26, 20)
			tag.AnchorPoint = Vector2.new(1, 0)
			tag.Position = UDim2.new(1, -4, 0, 4)
			tag.BackgroundColor3 = if isRobuxOnly
				then UITheme.Colors.RobuxGreen
				elseif isPerkMaxed then UITheme.Colors.HeaderGreen
				else UITheme.Colors.Gold
			tag.Font = UITheme.Fonts.Display
			tag.TextColor3 = if (isRobuxOnly or isPerkMaxed) then UITheme.Colors.TextLight else UITheme.Colors.TextDark
			tag.TextSize = 11
			tag.Text = tagText
			tag.ZIndex = 3
			tag.Parent = iconStage
			UIComponents.ApplyCorner(tag, 6)
			UIComponents.ApplyStroke(tag, UITheme.Colors.Outline, 1.5)
			local tPad = Instance.new("UIPadding")
			tPad.PaddingLeft = UDim.new(0, 5)
			tPad.PaddingRight = UDim.new(0, 5)
			tPad.Parent = tag
		end

		-- Item Name
		local nameLbl = Instance.new("TextLabel")
		nameLbl.Size = UDim2.new(1, -12, 0, 32)
		nameLbl.Position = UDim2.fromOffset(6, 70)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = UITheme.Fonts.Display
		nameLbl.TextColor3 = UITheme.Colors.TextDark
		nameLbl.TextSize = 14
		nameLbl.TextWrapped = true
		nameLbl.Text = item.DisplayName
		nameLbl.Parent = tile

		-- Bottom Chunky Action Button(s)
		if isUpgradeablePerk and isOwned then
			-- Split bottom bar: Left = Equip/Unequip, Right = Upgrade / Level Lock / MAX
			local equipText = if isEquipped then "OFF" else "EQUIP"
			local equipStyle: UITheme.ButtonStyleName = if isEquipped then "Slate" else "Blue"
			local equipBtn = UIComponents.CreateButton({
				Name = "EquipBtn",
				Text = equipText,
				Size = UDim2.new(0.46, -6, 0, 36),
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 8, 1, -8),
				Style = equipStyle,
				TextSize = 13,
				LipHeight = 4,
				Parent = tile,
			})
			equipBtn.Button.Activated:Connect(function()
				if isEquipped then
					Network.FireServer("ShopAction", "Unequip", currentCategory, item.Id)
				else
					Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
				end
			end)

			local nextLevelDef = if item.Levels and not isPerkMaxed then item.Levels[perkCurrentLevel + 1] else nil
			local upgText = "★ MAX"
			local upgStyle: UITheme.ButtonStyleName = "Slate"
			local onUpgrade: (() -> ())? = nil
			if nextLevelDef then
				if latestProfile.Level < nextLevelDef.RequiredPlayerLevel then
					upgText = string.format("🔒 Lv.%d", nextLevelDef.RequiredPlayerLevel)
					upgStyle = "Slate"
				else
					local canAffordUpgrade = latestProfile.CandyCanes >= nextLevelDef.UpgradeCost
					upgText = string.format("⬆ 🍬%d", nextLevelDef.UpgradeCost)
					upgStyle = if canAffordUpgrade then "Gold" else "Red"
					onUpgrade = function()
						if isUnlimited then
							Network.FireServer("ShopAction", "Upgrade", "Perk", item.Id)
						elseif not canAffordUpgrade then
							UIController:ShowNotEnoughCandiesPrompt({
								ItemIcon = item.Icon,
								ItemName = string.format("%s (Lv.%d)", item.DisplayName, nextLevelDef.Level),
								ActionVerb = "upgrade",
								RequiredCandies = nextLevelDef.UpgradeCost,
								CurrentCandies = latestProfile.CandyCanes,
							})
						else
							confirmCandyPurchase(
								"⬆ UPGRADE PERK?",
								string.format(
									"%s %s → Lv.%d\n%s",
									item.Icon,
									item.DisplayName,
									nextLevelDef.Level,
									nextLevelDef.Summary
								),
								nextLevelDef.UpgradeCost,
								"Upgrade",
								"Gold",
								function()
									Network.FireServer("ShopAction", "Upgrade", "Perk", item.Id)
								end
							)
						end
					end
				end
			end

			local upgradeBtn = UIComponents.CreateButton({
				Name = "UpgradeBtn",
				Text = upgText,
				Size = UDim2.new(0.54, -10, 0, 36),
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -8, 1, -8),
				Style = upgStyle,
				TextSize = 12,
				LipHeight = 4,
				Parent = tile,
			})
			if onUpgrade then
				upgradeBtn.Button.Activated:Connect(onUpgrade)
			end
		else
			local btnText = ""
			local btnStyle: UITheme.ButtonStyleName = "Green"
			local onActivate: (() -> ())? = nil

			if isConsumableTab then
				if isUnlimited then
					btnText = "∞ UNLIMITED"
					btnStyle = "Green"
					onActivate = function()
						Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
					end
				elseif isRobuxOnly and item.DevProductKey then
					local devProdKey = item.DevProductKey
					local robuxPrice = PriceCache.GetDevProductPrice(devProdKey, item.PriceRobux or 39)
					btnText = string.format("💎 %d R$", robuxPrice)
					btnStyle = "Green"
					onActivate = function()
						confirmRobuxPurchase(
							item.Icon,
							item.DisplayName,
							item.Description,
							robuxPrice,
							function()
								Network.FireServer("MonetizationAction", "DevProduct", devProdKey)
							end
						)
					end
				elseif not meetsLevel then
					btnText = string.format("🔒 Lv.%d", item.RequiredLevel)
					btnStyle = "Slate"
				else
					btnText = string.format("🍬 %d", item.PriceCandyCanes)
					btnStyle = if canAfford then "Green" else "Red"
					onActivate = function()
						if not canAfford then
							UIController:ShowNotEnoughCandiesPrompt({
								ItemIcon = item.Icon,
								ItemName = item.DisplayName,
								ActionVerb = "buy",
								RequiredCandies = item.PriceCandyCanes,
								CurrentCandies = latestProfile.CandyCanes,
							})
						else
							local cat = currentCategory
							confirmCandyPurchase(
								"🛒 CONFIRM PURCHASE",
								string.format("Buy %s %s?\n%s", item.Icon, item.DisplayName, item.Description),
								item.PriceCandyCanes,
								"Buy Now",
								"Green",
								function()
									Network.FireServer("ShopAction", "BuyOrEquip", cat, item.Id)
								end
							)
						end
					end
				end
			elseif isEquipped then
				btnText = "✅ UNEQUIP"
				btnStyle = "Slate"
				onActivate = function()
					Network.FireServer("ShopAction", "Unequip", currentCategory, item.Id)
				end
			elseif isOwned then
				btnText = "EQUIP"
				btnStyle = "Blue"
				onActivate = function()
					Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
				end
			elseif isRobuxOnly and item.GamePassKey then
				local gamePassKey = item.GamePassKey
				local robuxPrice = PriceCache.GetGamePassPrice(gamePassKey, item.PriceRobux or 199)
				btnText = string.format("💎 %d R$", robuxPrice)
				btnStyle = "Green"
				onActivate = function()
					confirmRobuxPurchase(
						item.Icon,
						item.DisplayName,
						item.Description,
						robuxPrice,
						function()
							Network.FireServer("MonetizationAction", "GamePass", gamePassKey)
						end
					)
				end
			elseif not meetsLevel then
				btnText = string.format("🔒 Lv.%d", item.RequiredLevel)
				btnStyle = "Slate"
			else
				btnText = string.format("🍬 %d", item.PriceCandyCanes)
				btnStyle = if canAfford then "Green" else "Red"
				onActivate = function()
					if isUnlimited then
						Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
					elseif not canAfford then
						UIController:ShowNotEnoughCandiesPrompt({
							ItemIcon = item.Icon,
							ItemName = item.DisplayName,
							ActionVerb = "buy",
							RequiredCandies = item.PriceCandyCanes,
							CurrentCandies = latestProfile.CandyCanes,
						})
					else
						local cat = currentCategory
						confirmCandyPurchase(
							"🛒 CONFIRM PURCHASE",
							string.format("Buy %s %s?\n%s", item.Icon, item.DisplayName, item.Description),
							item.PriceCandyCanes,
							"Buy Now",
							"Green",
							function()
								Network.FireServer("ShopAction", "BuyOrEquip", cat, item.Id)
							end
						)
					end
				end
			end

			local actionBtn = UIComponents.CreateButton({
				Name = "ActionBtn",
				Text = btnText,
				Size = UDim2.new(1, -16, 0, 36),
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -8),
				Style = btnStyle,
				TextSize = 14,
				LipHeight = 4,
				Parent = tile,
			})
			if onActivate then
				actionBtn.Button.Activated:Connect(onActivate)
			end
		end

		local function inspectTile()
			if isUpgradeablePerk and item.Levels then
				if isOwned then
					local curDef = item.Levels[perkCurrentLevel]
					local nextDef = if not isPerkMaxed then item.Levels[perkCurrentLevel + 1] else nil
					if curDef and nextDef then
						setInfoText(
							string.format(
								"%s %s (Lv.%d/%d: %s) → Next Lv.%d: %s (%d 🍬, Req Lv.%d)",
								item.Icon,
								item.DisplayName,
								perkCurrentLevel,
								perkMaxLevel,
								curDef.Summary,
								nextDef.Level,
								nextDef.Summary,
								nextDef.UpgradeCost,
								nextDef.RequiredPlayerLevel
							)
						)
						return
					elseif curDef then
						setInfoText(
							string.format(
								"%s %s (MAX Lv.%d: %s) — %s",
								item.Icon,
								item.DisplayName,
								perkMaxLevel,
								curDef.Summary,
								item.Description
							)
						)
						return
					end
				else
					local lv1 = item.Levels[1]
					if lv1 then
						setInfoText(
							string.format(
								"%s %s (Lv.1: %s) — %s",
								item.Icon,
								item.DisplayName,
								lv1.Summary,
								item.Description
							)
						)
						return
					end
				end
			end
			setInfoText(string.format("%s %s — %s", item.Icon, item.DisplayName, item.Description))
		end
		tile.MouseEnter:Connect(inspectTile)
		tile.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				inspectTile()
			end
		end)
	end

	local rows = math.ceil((#items + extraTileCount) / 3)
	itemsScroll.CanvasSize = UDim2.fromOffset(0, rows * 162 + 12)
end

function ShopController:SetOpen(isOpen: boolean)
	if UIController:IsPlayerInActiveMatch() then
		UIController:CloseConfirmDialog(false)
		UIController:CloseNotEnoughCandiesPrompt(false)
		shopModal:Close()
		return
	end
	if isOpen then
		if onBeforeOpenCallback then
			onBeforeOpenCallback()
		end
		self:RenderShopItems()
		shopModal:Open()
	else
		UIController:CloseConfirmDialog(false)
		UIController:CloseNotEnoughCandiesPrompt(false)
		shopModal:Close()
	end
end

function ShopController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	shopGui = Instance.new("ScreenGui")
	shopGui.Name = "SantaSquadShopUI"
	shopGui.ResetOnSpawn = false
	shopGui.IgnoreGuiInset = true
	shopGui.Parent = playerGui

	-- Compact Top-Right Shop Button aligned beside Profile Pills
	openShopTopBtn = UIComponents.CreateButton({
		Name = "OpenShopTopButton",
		Text = "🛒 SHOP",
		Size = UDim2.fromOffset(124, 46),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -284, 0, 51),
		Style = "Red",
		TextSize = 16,
		KeyHint = "B",
		LipHeight = 4,
		Parent = shopGui,
	})
	openShopTopBtn.Button.TextXAlignment = Enum.TextXAlignment.Right
	local shopBtnPad = Instance.new("UIPadding")
	shopBtnPad.PaddingRight = UDim.new(0, 12)
	shopBtnPad.Parent = openShopTopBtn.Button

	openShopTopBtn.Button.Activated:Connect(function()
		self:SetOpen(not shopModal:IsOpen())
	end)

	local shopTopScale = Instance.new("UIScale")
	shopTopScale.Parent = openShopTopBtn.Container
	local function refreshShopTopBtnLayout()
		if not openShopTopBtn or not openShopTopBtn.Container.Parent then
			return
		end
		local compact = ResponsiveUI.IsCompactScreen()
		local hudScale = ResponsiveUI.GetHudScale(0.64, 1.0)
		local hideHints = ResponsiveUI.HideKeyHints()
		openShopTopBtn.Button.TextXAlignment = if hideHints then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right
		shopBtnPad.PaddingRight = UDim.new(0, if hideHints then 0 else 12)
		if compact then
			local pScale = math.clamp(hudScale, 0.62, 0.76)
			shopTopScale.Scale = pScale
			openShopTopBtn.Container.Position = UDim2.new(1, -6, 0, 6 + math.ceil(46 * pScale) + 4)
		else
			shopTopScale.Scale = hudScale
			openShopTopBtn.Container.Position = UDim2.new(1, -(10 + math.round(266 * hudScale)), 0, 8)
		end
	end
	refreshShopTopBtnLayout()
	ResponsiveUI.OnViewportChanged(refreshShopTopBtnLayout)

	-- Center Festive Shop Modal
	shopModal = UIComponents.CreateModal({
		Name = "CandyCaneShopModal",
		Title = "🎁 NORTH POLE SHOP",
		Size = UDim2.fromOffset(670, 478),
		HeaderStyle = "Red",
		ShowBackdrop = true,
		ShowCloseButton = true,
		CloseOnBackdropClick = true,
		Parent = shopGui,
	})

	if shopModal.CloseButton then
		shopModal.CloseButton.Activated:Connect(function()
			self:SetOpen(false)
		end)
	end

	-- Candy Cane Balance Pill tucked inside the header ribbon (right side)
	local balPill = UIComponents.CreatePill({
		Name = "ShopBalancePill",
		Text = "🍬 250",
		Size = UDim2.fromOffset(120, 32),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -44, 0.5, 0),
		BgColor = UITheme.Colors.PanelDark,
		StrokeColor = UITheme.Colors.Gold,
		TextColor = UITheme.Colors.GoldLight,
		TextSize = 15,
		CornerRadius = 10,
		Parent = shopModal.HeaderBanner,
	})
	balPill.Frame.ZIndex = 6
	balPill.Label.ZIndex = 7
	balancePillLabel = balPill.Label

	-- 5 Chunky Category Tabs
	local tabsBar = Instance.new("Frame")
	tabsBar.Name = "TabsBar"
	tabsBar.Size = UDim2.new(1, -8, 0, 42)
	tabsBar.Position = UDim2.fromOffset(4, 4)
	tabsBar.BackgroundTransparency = 1
	tabsBar.Parent = shopModal.Content

	local tabConfigs: { { Category: Types.ShopCategory, Title: string } } = {
		{ Category = "Skin", Title = "🧥 Skins" },
		{ Category = "Perk", Title = "⚡ Perks" },
		{ Category = "Toy", Title = "🎉 Toys" },
		{ Category = "Consumable", Title = "🎟️ Items" },
		{ Category = "RobuxStore", Title = "💎 Robux" },
	}

	for idx, tc in ipairs(tabConfigs) do
		local tBtn = UIComponents.CreateButton({
			Name = "Tab_" .. tc.Category,
			Text = tc.Title,
			Size = UDim2.new(0.19, 0, 1, 0),
			Position = UDim2.new((idx - 1) * 0.2025, 0, 0, 0),
			Style = "Pine",
			TextSize = 14,
			LipHeight = 3,
			Parent = tabsBar,
		})
		tabButtons[tc.Category] = tBtn
		tBtn.Button.Activated:Connect(function()
			currentCategory = tc.Category
			self:RenderShopItems()
		end)
	end

	-- Perk Slot Bar (only shown on Perks tab)
	perkSlotBar = Instance.new("Frame")
	perkSlotBar.Name = "PerkSlotBar"
	perkSlotBar.Size = UDim2.new(1, -8, 0, 38)
	perkSlotBar.Position = UDim2.fromOffset(4, 52)
	perkSlotBar.BackgroundColor3 = UITheme.Colors.PanelDark
	perkSlotBar.Visible = false
	perkSlotBar.Parent = shopModal.Content
	UIComponents.ApplyCorner(perkSlotBar, 10)
	UIComponents.ApplyStroke(perkSlotBar, UITheme.Colors.Outline, 2)

	perkSlotText = Instance.new("TextLabel")
	perkSlotText.Size = UDim2.new(1, -180, 1, 0)
	perkSlotText.Position = UDim2.fromOffset(12, 0)
	perkSlotText.BackgroundTransparency = 1
	perkSlotText.Font = UITheme.Fonts.Display
	perkSlotText.TextColor3 = UITheme.Colors.GoldLight
	perkSlotText.TextSize = 15
	perkSlotText.TextXAlignment = Enum.TextXAlignment.Left
	perkSlotText.Text = "⚡ Perk Slots: 0 / 1"
	perkSlotText.Parent = perkSlotBar

	perkUnlockBtn = UIComponents.CreateButton({
		Name = "Unlock2ndSlotBtn",
		Text = string.format("🎒 +2nd Slot • %d R$", PriceCache.GetGamePassPrice("DualPerkHarness", 149)),
		Size = UDim2.fromOffset(168, 30),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Style = "Green",
		TextSize = 13,
		LipHeight = 3,
		Parent = perkSlotBar,
	})
	perkUnlockBtn.Button.Activated:Connect(function()
		local passDef = MonetizationConfig.GamePasses.DualPerkHarness
		confirmRobuxPurchase(
			if passDef then passDef.Icon else "🎒",
			if passDef then passDef.DisplayName else "Dual Perk Harness (2nd Slot)",
			if passDef
				then passDef.Description
				else "Unlocks a 2nd active Perk slot! Combine any two Candy or Robux Perks simultaneously.",
			PriceCache.GetGamePassPrice("DualPerkHarness", if passDef then passDef.PriceRobux else 149),
			function()
				Network.FireServer("MonetizationAction", "GamePass", "DualPerkHarness")
			end
		)
	end)

	perkDualBadge = Instance.new("TextLabel")
	perkDualBadge.Size = UDim2.fromOffset(160, 28)
	perkDualBadge.AnchorPoint = Vector2.new(1, 0.5)
	perkDualBadge.Position = UDim2.new(1, -10, 0.5, 0)
	perkDualBadge.BackgroundTransparency = 1
	perkDualBadge.Font = UITheme.Fonts.Display
	perkDualBadge.TextColor3 = UITheme.Colors.NiceGreen
	perkDualBadge.TextSize = 14
	perkDualBadge.TextXAlignment = Enum.TextXAlignment.Right
	perkDualBadge.Text = "✅ Dual Active"
	perkDualBadge.Visible = false
	perkDualBadge.Parent = perkSlotBar

	-- Slim 3D Wardrobe Shortcut Bar (visible only on Skin tab)
	skinWardrobeBar = Instance.new("Frame")
	skinWardrobeBar.Name = "SkinWardrobeBar"
	skinWardrobeBar.Size = UDim2.new(1, -8, 0, 38)
	skinWardrobeBar.Position = UDim2.fromOffset(4, 52)
	skinWardrobeBar.BackgroundColor3 = UITheme.Colors.PanelDark
	skinWardrobeBar.Visible = false
	skinWardrobeBar.Parent = shopModal.Content
	UIComponents.ApplyCorner(skinWardrobeBar, 10)
	UIComponents.ApplyStroke(skinWardrobeBar, UITheme.Colors.Gold, 2)

	local wardrobeBarText = Instance.new("TextLabel")
	wardrobeBarText.Size = UDim2.new(1, -410, 1, 0)
	wardrobeBarText.Position = UDim2.fromOffset(12, 0)
	wardrobeBarText.BackgroundTransparency = 1
	wardrobeBarText.Font = UITheme.Fonts.Body
	wardrobeBarText.TextColor3 = UITheme.Colors.TextCream
	wardrobeBarText.TextSize = 12
	wardrobeBarText.TextTruncate = Enum.TextTruncate.AtEnd
	wardrobeBarText.TextXAlignment = Enum.TextXAlignment.Left
	wardrobeBarText.Text = "🧥 Preview skins & equip titles!"
	wardrobeBarText.Parent = skinWardrobeBar

	titleCyclerBtn = UIComponents.CreateButton({
		Name = "CycleTitleBtn",
		Text = "🎖️ Rookie Elf (1)",
		Size = UDim2.fromOffset(212, 30),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -188, 0.5, 0),
		Style = "Blue",
		TextSize = 12,
		LipHeight = 3,
		Parent = skinWardrobeBar,
	})
	titleCyclerBtn.Button.TextTruncate = Enum.TextTruncate.AtEnd
	titleCyclerBtn.Button.Activated:Connect(function()
		local titles = latestProfile.UnlockedTitles or { "Rookie Elf" }
		if #titles <= 1 then
			setInfoText("🎖️ Earn XP & Chaos Points in matches to unlock new Squad & Krampus Titles!")
			return
		end
		local curIdx = 1
		for idx, t in ipairs(titles) do
			if t == latestProfile.EquippedTitle then
				curIdx = idx
				break
			end
		end
		local nextTitle = titles[(curIdx % #titles) + 1]
		Network.FireServer("ShopAction", "EquipTitle", "Skin", nextTitle)
	end)
	titleCyclerBtn.Button.MouseEnter:Connect(function()
		local titles = latestProfile.UnlockedTitles or { "Rookie Elf" }
		setInfoText(
			string.format(
				"🎖️ Click to cycle your overhead Squad Title! Unlocked (%d): %s",
				#titles,
				table.concat(titles, ", ")
			)
		)
	end)

	local openWardrobeBarBtn = UIComponents.CreateButton({
		Name = "Open3DWardrobeBtn",
		Text = if ResponsiveUI.HideKeyHints() then "🧥 3D WARDROBE" else "🧥 3D WARDROBE [C]",
		Size = UDim2.fromOffset(176, 30),
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Style = "Gold",
		TextSize = 12,
		LipHeight = 3,
		Parent = skinWardrobeBar,
	})
	openWardrobeBarBtn.Button.Activated:Connect(function()
		self:SetOpen(false)
		if onOpenWardrobeCallback then
			onOpenWardrobeCallback()
		end
	end)

	-- Scrollable Tile Grid
	itemsScroll = Instance.new("ScrollingFrame")
	itemsScroll.Name = "ItemsGridScroll"
	itemsScroll.Size = UDim2.new(1, -8, 1, -94)
	itemsScroll.Position = UDim2.fromOffset(4, 52)
	itemsScroll.BackgroundTransparency = 1
	itemsScroll.BorderSizePixel = 0
	itemsScroll.ScrollBarThickness = 6
	itemsScroll.ScrollBarImageColor3 = UITheme.Colors.Gold
	itemsScroll.Parent = shopModal.Content

	-- Slim Bottom Hover Info Strip
	local infoStrip = Instance.new("Frame")
	infoStrip.Name = "InfoStrip"
	infoStrip.Size = UDim2.new(1, -8, 0, 34)
	infoStrip.AnchorPoint = Vector2.new(0, 1)
	infoStrip.Position = UDim2.new(0, 4, 1, -2)
	infoStrip.BackgroundColor3 = UITheme.Colors.PanelDark
	infoStrip.Parent = shopModal.Content
	UIComponents.ApplyCorner(infoStrip, 10)
	UIComponents.ApplyStroke(infoStrip, UITheme.Colors.Outline, 2)

	infoStripLabel = Instance.new("TextLabel")
	infoStripLabel.Size = UDim2.new(1, -18, 1, 0)
	infoStripLabel.Position = UDim2.fromOffset(9, 0)
	infoStripLabel.BackgroundTransparency = 1
	infoStripLabel.Font = UITheme.Fonts.Body
	infoStripLabel.TextColor3 = UITheme.Colors.TextCream
	infoStripLabel.TextSize = 12
	infoStripLabel.TextXAlignment = Enum.TextXAlignment.Left
	infoStripLabel.TextTruncate = Enum.TextTruncate.AtEnd
	infoStripLabel.Text = "Hover an item to inspect its effect!"
	infoStripLabel.Parent = infoStrip
end

local function setShopSignVisible(visible: boolean)
	local shopBillboard = Workspace:FindFirstChild("ShopKeeperBillboard", true)
	if shopBillboard and shopBillboard:IsA("BillboardGui") then
		shopBillboard.Enabled = visible
	end
end

function ShopController:Init()
	self:BuildUI()

	Network.OnClientEvent("ProfileUpdated", function(profile: Types.PlayerProfile)
		latestProfile = profile
		if shopModal:IsOpen() then
			self:RenderShopItems()
		end
	end)

	Network.OnClientEvent("ShopFeedback", function(success: boolean, message: string)
		local color = if success then UITheme.Colors.NiceGreen else UITheme.Colors.NaughtyRed
		UIController:ShowToast("🛒 " .. message, color)
	end)

	Network.OnClientEvent("MonetizationFeedback", function(success: boolean, message: string)
		local color = if success then UITheme.Colors.NiceGreen else UITheme.Colors.NaughtyRed
		UIController:ShowToast(message, color)
		if shopModal:IsOpen() then
			self:RenderShopItems()
		end
	end)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState)
		local inMatch = (state.Status == "Active")
		openShopTopBtn.Container.Visible = not inMatch
		setShopSignVisible(not inMatch)
		if inMatch then
			shopModal:Close()
		end
	end)

	Network.OnClientEvent("MatchEnded", function()
		openShopTopBtn.Container.Visible = true
		setShopSignVisible(true)
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if player == LocalPlayer and prompt.Name == "ShopOpenPrompt" then
			self:SetOpen(true)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.B then
			self:SetOpen(not shopModal:IsOpen())
		end
	end)
	PriceCache.OnPricesUpdated(function()
		if perkUnlockBtn and perkUnlockBtn.Button.Parent then
			perkUnlockBtn.Button.Text =
				string.format("🎒 +2nd Slot • %d R$", PriceCache.GetGamePassPrice("DualPerkHarness", 149))
		end
		if shopModal and shopModal:IsOpen() then
			self:RenderShopItems()
		end
	end)
end

function ShopController:Start()
	PriceCache.StartFetch()
	self:RenderShopItems()
	Network.FireServer("ShopAction", "Sync", "Skin", "")
end

return ShopController
