--!strict
--[[
	ShopController.luau
	Client controller for the North Pole Candy Cane Shop & Outfitter:
	- Opens via Quartermaster Barnaby's ProximityPrompt ("ShopOpenPrompt"), the Top-Left "🛒 Shop [B]" button, or KeyCode.B
	- Features 3 Category Tabs:
	  1. 🧥 3D Skins & Outfits
	  2. ⚡ In-Match Passive Perks
	  3. 🎉 Hub Fun Toys
	- Displays live Candy Cane balance, Squad Level requirements, Owned/Equipped badges, and sends ShopAction requests.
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

local UIController = require(script.Parent.UIController)

local ShopController = {}

local currentCategory: Types.ShopCategory = "Skin"
local latestProfile: Types.PlayerProfile = {
	CandyCanes = 250,
	XP = 0,
	Level = 1,
	RoundsPlayed = 0,
	TotalChaosPoints = 0,
	UnlockedTitles = { "Rookie Elf" },
	UnlockedSkins = { "Classic Red Coat" },
	EquippedTitle = "Rookie Elf",
	EquippedSkin = "Classic Red Coat",
	OwnedPerks = {},
	EquippedPerk = "",
	OwnedToys = {},
	EquippedToy = "",
	Consumables = {},
	HasCompletedTutorial = false,
}

local shopGui: ScreenGui
local openShopTopButton: TextButton
local shopModal: Frame
local balanceLabel: TextLabel
local tabButtons: { [Types.ShopCategory]: TextButton } = {}
local itemsScroll: ScrollingFrame

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Parent = parent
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

function ShopController:RenderShopItems()
	if not shopModal then
		return
	end

	balanceLabel.Text = string.format("🍬 %d Candy Canes   •   ⭐ Squad Lv. %d", latestProfile.CandyCanes, latestProfile.Level)

	for cat, btn in pairs(tabButtons) do
		local isSelected = (cat == currentCategory)
		btn.BackgroundColor3 = if isSelected
			then Color3.fromRGB(220, 155, 45)
			else Color3.fromRGB(32, 46, 72)
		btn.TextColor3 = if isSelected
			then Color3.fromRGB(255, 255, 255)
			else Color3.fromRGB(190, 215, 245)
	end

	for _, child in ipairs(itemsScroll:GetChildren()) do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end

	local items = getOrderedItems(currentCategory)
	local isConsumableTab = (currentCategory == "Consumable")
	local ownedList: { string } = if currentCategory == "Skin"
		then latestProfile.UnlockedSkins
		elseif currentCategory == "Perk" then latestProfile.OwnedPerks
		elseif currentCategory == "Toy" then latestProfile.OwnedToys
		else {}

	local equippedId: string = if currentCategory == "Skin"
		then latestProfile.EquippedSkin
		elseif currentCategory == "Perk" then latestProfile.EquippedPerk
		elseif currentCategory == "Toy" then latestProfile.EquippedToy
		else ""

	for index, item in ipairs(items) do
		local consumableCount = if isConsumableTab and latestProfile.Consumables
			then (latestProfile.Consumables[item.Id] or 0)
			else 0
		local isOwned = if isConsumableTab then (consumableCount > 0) else hasEntry(ownedList, item.Id)
		local isEquipped = (not isConsumableTab) and (equippedId == item.Id)
		local meetsLevel = (latestProfile.Level >= item.RequiredLevel)
		local canAfford = (latestProfile.CandyCanes >= item.PriceCandyCanes)

		local card = Instance.new("Frame")
		card.Name = "ShopCard_" .. item.Id
		card.Size = UDim2.new(1, -12, 0, 82)
		card.LayoutOrder = index
		card.BackgroundColor3 = if isEquipped or (isConsumableTab and consumableCount > 0)
			then Color3.fromRGB(28, 52, 48)
			else Color3.fromRGB(26, 36, 58)
		card.Parent = itemsScroll
		addCorner(card, 12)
		addStroke(card, item.AccentColor, if isEquipped then 2.5 else 1.5)

		local iconLabel = Instance.new("TextLabel")
		iconLabel.Size = UDim2.fromOffset(58, 58)
		iconLabel.Position = UDim2.fromOffset(12, 12)
		iconLabel.BackgroundColor3 = Color3.fromRGB(18, 25, 42)
		iconLabel.Font = Enum.Font.FredokaOne
		iconLabel.TextSize = 30
		iconLabel.Text = item.Icon
		iconLabel.Parent = card
		addCorner(iconLabel, 10)

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Size = UDim2.new(1, -245, 0, 26)
		titleLabel.Position = UDim2.fromOffset(82, 10)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.FredokaOne
		titleLabel.TextColor3 = item.AccentColor
		titleLabel.TextSize = 18
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.Text = if isConsumableTab
			then string.format("%s  •  Owned: %d", item.DisplayName, consumableCount)
			else string.format("%s  (Lv. %d+)", item.DisplayName, item.RequiredLevel)
		titleLabel.Parent = card

		local descLabel = Instance.new("TextLabel")
		descLabel.Size = UDim2.new(1, -245, 0, 40)
		descLabel.Position = UDim2.fromOffset(82, 34)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.GothamMedium
		descLabel.TextColor3 = Color3.fromRGB(215, 232, 250)
		descLabel.TextSize = 13
		descLabel.TextWrapped = true
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Text = item.Description
		descLabel.Parent = card

		local actionBtn = Instance.new("TextButton")
		actionBtn.Size = UDim2.fromOffset(142, 44)
		actionBtn.AnchorPoint = Vector2.new(1, 0.5)
		actionBtn.Position = UDim2.new(1, -14, 0.5, 0)
		actionBtn.Font = Enum.Font.FredokaOne
		actionBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
		actionBtn.TextSize = 15
		actionBtn.Parent = card
		addCorner(actionBtn, 10)

		if isConsumableTab then
			if not meetsLevel then
				actionBtn.Text = string.format("🔒 LV. %d REQ", item.RequiredLevel)
				actionBtn.BackgroundColor3 = Color3.fromRGB(85, 75, 95)
			else
				actionBtn.Text = string.format("🍬 BUY • %d", item.PriceCandyCanes)
				actionBtn.BackgroundColor3 = if canAfford
					then Color3.fromRGB(55, 185, 105)
					else Color3.fromRGB(145, 65, 75)
				actionBtn.Activated:Connect(function()
					Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
				end)
			end
		elseif isEquipped then
			if currentCategory == "Skin" then
				actionBtn.Text = "✅ EQUIPPED"
				actionBtn.BackgroundColor3 = Color3.fromRGB(45, 155, 95)
			else
				actionBtn.Text = "✅ UNEQUIP"
				actionBtn.BackgroundColor3 = Color3.fromRGB(65, 130, 105)
				actionBtn.Activated:Connect(function()
					Network.FireServer("ShopAction", "Unequip", currentCategory, item.Id)
				end)
			end
		elseif isOwned then
			actionBtn.Text = "EQUIP"
			actionBtn.BackgroundColor3 = Color3.fromRGB(55, 145, 225)
			actionBtn.Activated:Connect(function()
				Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
			end)
		elseif not meetsLevel then
			actionBtn.Text = string.format("🔒 LV. %d REQ", item.RequiredLevel)
			actionBtn.BackgroundColor3 = Color3.fromRGB(85, 75, 95)
		else
			actionBtn.Text = string.format("🍬 BUY • %d", item.PriceCandyCanes)
			actionBtn.BackgroundColor3 = if canAfford
				then Color3.fromRGB(55, 185, 105)
				else Color3.fromRGB(145, 65, 75)
			actionBtn.Activated:Connect(function()
				Network.FireServer("ShopAction", "BuyOrEquip", currentCategory, item.Id)
			end)
		end
	end

	itemsScroll.CanvasSize = UDim2.fromOffset(0, #items * 92 + 12)
end

function ShopController:SetOpen(isOpen: boolean)
	if UIController:IsPlayerInActiveMatch() then
		shopModal.Visible = false
		return
	end
	shopModal.Visible = isOpen
	if isOpen then
		self:RenderShopItems()
	end
end

function ShopController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui

	shopGui = Instance.new("ScreenGui")
	shopGui.Name = "SantaSquadShopUI"
	shopGui.ResetOnSpawn = false
	shopGui.IgnoreGuiInset = true
	shopGui.Parent = playerGui

	-- Quick-Open Shop Button right beside the Top-Left Profile Bar
	openShopTopButton = Instance.new("TextButton")
	openShopTopButton.Name = "OpenShopTopButton"
	openShopTopButton.Size = UDim2.fromOffset(138, 52)
	openShopTopButton.Position = UDim2.fromOffset(398, 52)
	openShopTopButton.BackgroundColor3 = Color3.fromRGB(205, 50, 65)
	openShopTopButton.Font = Enum.Font.FredokaOne
	openShopTopButton.TextColor3 = Color3.fromRGB(255, 245, 190)
	openShopTopButton.TextSize = 17
	openShopTopButton.Text = "🛒 SHOP [B]"
	openShopTopButton.Parent = shopGui
	addCorner(openShopTopButton, 12)
	addStroke(openShopTopButton, Color3.fromRGB(255, 215, 85), 2)

	openShopTopButton.Activated:Connect(function()
		self:SetOpen(not shopModal.Visible)
	end)

	-- Center Candy Cane Shop Modal
	shopModal = Instance.new("Frame")
	shopModal.Name = "CandyCaneShopModal"
	shopModal.Size = UDim2.fromOffset(650, 460)
	shopModal.AnchorPoint = Vector2.new(0.5, 0.5)
	shopModal.Position = UDim2.fromScale(0.5, 0.5)
	shopModal.BackgroundColor3 = Color3.fromRGB(18, 25, 42)
	shopModal.BackgroundTransparency = 0.04
	shopModal.Visible = false
	shopModal.Parent = shopGui
	addCorner(shopModal, 18)
	addStroke(shopModal, Color3.fromRGB(255, 215, 80), 3)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.new(1, -180, 0, 38)
	headerTitle.Position = UDim2.fromOffset(18, 12)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.FredokaOne
	headerTitle.TextColor3 = Color3.fromRGB(255, 225, 95)
	headerTitle.TextSize = 24
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Text = "🍬 NORTH POLE OUTFITTER & SHOP"
	headerTitle.Parent = shopModal

	balanceLabel = Instance.new("TextLabel")
	balanceLabel.Size = UDim2.new(1, -40, 0, 22)
	balanceLabel.Position = UDim2.fromOffset(20, 48)
	balanceLabel.BackgroundTransparency = 1
	balanceLabel.Font = Enum.Font.GothamBold
	balanceLabel.TextColor3 = Color3.fromRGB(255, 130, 150)
	balanceLabel.TextSize = 15
	balanceLabel.TextXAlignment = Enum.TextXAlignment.Left
	balanceLabel.Text = "🍬 250 Candy Canes   •   ⭐ Squad Lv. 1"
	balanceLabel.Parent = shopModal

	local closeBtn = Instance.new("TextButton")
	closeBtn.Size = UDim2.fromOffset(105, 36)
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.new(1, -16, 0, 14)
	closeBtn.BackgroundColor3 = Color3.fromRGB(185, 55, 65)
	closeBtn.Font = Enum.Font.FredokaOne
	closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	closeBtn.TextSize = 15
	closeBtn.Text = "✖ Close [B]"
	closeBtn.Parent = shopModal
	addCorner(closeBtn, 10)

	closeBtn.Activated:Connect(function()
		self:SetOpen(false)
	end)

	-- 4 Category Tabs
	local tabsBar = Instance.new("Frame")
	tabsBar.Size = UDim2.new(1, -36, 0, 40)
	tabsBar.Position = UDim2.fromOffset(18, 76)
	tabsBar.BackgroundTransparency = 1
	tabsBar.Parent = shopModal

	local tabConfigs: { { Category: Types.ShopCategory, Title: string } } = {
		{ Category = "Skin", Title = "🧥 3D Skins" },
		{ Category = "Perk", Title = "⚡ Perks" },
		{ Category = "Toy", Title = "🎉 Hub Toys" },
		{ Category = "Consumable", Title = "🎟️ Match Items" },
	}

	for idx, tc in ipairs(tabConfigs) do
		local tabBtn = Instance.new("TextButton")
		tabBtn.Size = UDim2.new(0.24, 0, 1, 0)
		tabBtn.Position = UDim2.new((idx - 1) * 0.253, 0, 0, 0)
		tabBtn.Font = Enum.Font.FredokaOne
		tabBtn.TextSize = 14
		tabBtn.Text = tc.Title
		tabBtn.Parent = tabsBar
		addCorner(tabBtn, 10)

		tabButtons[tc.Category] = tabBtn
		tabBtn.Activated:Connect(function()
			currentCategory = tc.Category
			self:RenderShopItems()
		end)
	end

	-- Scrollable Items List
	itemsScroll = Instance.new("ScrollingFrame")
	itemsScroll.Size = UDim2.new(1, -36, 1, -138)
	itemsScroll.Position = UDim2.fromOffset(18, 124)
	itemsScroll.BackgroundTransparency = 1
	itemsScroll.BorderSizePixel = 0
	itemsScroll.ScrollBarThickness = 6
	itemsScroll.ScrollBarImageColor3 = Color3.fromRGB(255, 215, 85)
	itemsScroll.Parent = shopModal

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 10)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = itemsScroll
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
		if shopModal.Visible then
			self:RenderShopItems()
		end
	end)

	Network.OnClientEvent("ShopFeedback", function(success: boolean, message: string)
		local color = if success then Color3.fromRGB(120, 255, 165) else Color3.fromRGB(255, 115, 115)
		UIController:ShowToast("🛒 " .. message, color)
	end)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState)
		local inMatch = (state.Status == "Active")
		openShopTopButton.Visible = not inMatch
		setShopSignVisible(not inMatch)
		if inMatch then
			shopModal.Visible = false
		end
	end)

	Network.OnClientEvent("MatchEnded", function()
		openShopTopButton.Visible = true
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
			self:SetOpen(not shopModal.Visible)
		end
	end)
end

function ShopController:Start()
	self:RenderShopItems()
end

return ShopController
