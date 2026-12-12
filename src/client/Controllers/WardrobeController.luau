--!strict
--[[
	WardrobeController.luau
	GTA-style 3D Skin Wardrobe & Showcase for "SANTA MADNESS":
	- Opens via the 3D Fitting Booth ProximityPrompt ("WardrobeOpenPrompt"), Top-Right "🧥 SKINS [C]" button, or KeyCode.C
	- Teleports the local player onto the 3D Skin Wardrobe pedestal and frames them with a fixed studio camera angle
	- Renders instant zero-latency local 3D skin previews via OutfitBuilder.BuildOutfit (including auras, trails, glow)
	- Sleek GTA-style left-side vertical list with ALL / OWNED / CANDY / ROBUX filters and direct Equip / Buy / Unlock actions
]]

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local ShopConfig = require(Shared:WaitForChild("Config"):WaitForChild("ShopConfig"))
local OutfitBuilder = require(Shared:WaitForChild("Util"):WaitForChild("OutfitBuilder"))

local ClientFolder = script.Parent.Parent
local UIFolder = ClientFolder:WaitForChild("UI")
local UtilFolder = ClientFolder:WaitForChild("Util")
local UITheme = require(UIFolder:WaitForChild("UITheme"))
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))
local ResponsiveUI = require(UIFolder:WaitForChild("ResponsiveUI"))
local PriceCache = require(UtilFolder:WaitForChild("PriceCache"))
local UIController = require(script.Parent.UIController)
local CutsceneController = require(script.Parent.CutsceneController)

export type WardrobeFilter = "ALL" | "OWNED" | "CANDY" | "ROBUX"

type WardrobeEntry = {
	Id: string, -- "" for Default Avatar
	DisplayName: string,
	Icon: string,
	Description: string,
	Def: Types.ShopItemDefinition?,
}

type ZoomPreset = {
	Name: string,
	Distance: number,
	HeightOffset: number,
}

local ZOOM_PRESETS: { ZoomPreset } = {
	{ Name = "FULL", Distance = 9.6, HeightOffset = 0.35 },
	{ Name = "UPPER", Distance = 6.5, HeightOffset = 1.25 },
	{ Name = "FACE", Distance = 4.9, HeightOffset = 1.90 },
}

local WardrobeController = {}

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

local isOpen = false
local isInMatch = false
local activeFilter: WardrobeFilter = "ALL"
local filteredEntries: { WardrobeEntry } = {}
local selectedIndex = 1
local previewedSkinId: string? = nil

-- Camera & movement state
local renderConn: RBXScriptConnection? = nil
local characterChildConn: RBXScriptConnection? = nil
local humanoidDiedConn: RBXScriptConnection? = nil
local savedWalkSpeed: number? = nil
local savedJumpPower: number? = nil
local savedAutoRotate: boolean? = nil
local savedReturnCFrame: CFrame? = nil
local savedAnchored: boolean? = nil

local currentDistance = ZOOM_PRESETS[1].Distance
local targetDistance = ZOOM_PRESETS[1].Distance
local currentHeightOffset = ZOOM_PRESETS[1].HeightOffset
local targetHeightOffset = ZOOM_PRESETS[1].HeightOffset
local zoomPresetIndex = 1

-- Suppressed server cosmetics tracking
local suppressedParts: { [BasePart]: number } = {}
local suppressedVFX: { [Instance]: boolean } = {}
local studioLight: PointLight? = nil

-- Callbacks for interop with ShopController
local onBeforeOpenCallback: (() -> ())? = nil

-- UI references
local wardrobeGui: ScreenGui
local openWardrobeTopBtn: UIComponents.TactileButton
local overlayRoot: Frame
local leftPanel: Frame
local balanceLabel: TextLabel
local counterLabel: TextLabel
local filterButtons: { [WardrobeFilter]: TextButton } = {}
local listScroll: ScrollingFrame
local rowWidgets: { { Frame: TextButton, Entry: WardrobeEntry } } = {}
local infoTitleLabel: TextLabel
local infoTraitsLabel: TextLabel
local infoDescLabel: TextLabel
local swatchFrames: { Frame } = {}
local primaryActionBtn: UIComponents.TactileButton
local zoomBtnLabel: TextButton

function WardrobeController:SetOnBeforeOpenCallback(callback: () -> ())
	onBeforeOpenCallback = callback
end

function WardrobeController:IsOpen(): boolean
	return isOpen
end

local function hasEntry(list: { string }, value: string): boolean
	for _, item in ipairs(list) do
		if item == value then
			return true
		end
	end
	return false
end

local function setWardrobeWorldVisible(visible: boolean)
	local billboard = Workspace:FindFirstChild("WardrobeBillboard", true)
	if billboard and billboard:IsA("BillboardGui") then
		billboard.Enabled = visible
	end
	local prompt = Workspace:FindFirstChild("WardrobeOpenPrompt", true)
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = visible
	end
end

--============================================================================
-- Local 3D Cosmetic Suppression & Preview Engine
--============================================================================

local function suppressCosmeticsFolder(folder: Instance)
	for _, desc in ipairs(folder:GetDescendants()) do
		if desc:IsA("BasePart") then
			if suppressedParts[desc] == nil then
				suppressedParts[desc] = desc.LocalTransparencyModifier
			end
			desc.LocalTransparencyModifier = 1
		elseif
			desc:IsA("ParticleEmitter")
			or desc:IsA("Trail")
			or desc:IsA("Beam")
			or desc:IsA("PointLight")
			or desc:IsA("SpotLight")
			or desc:IsA("SurfaceLight")
			or desc:IsA("BillboardGui")
			or desc:IsA("SurfaceGui")
		then
			if suppressedVFX[desc] == nil then
				suppressedVFX[desc] = (desc :: any).Enabled
			end
			(desc :: any).Enabled = false
		end
	end
end

local function restoreServerCosmetics()
	for part, origTrans in pairs(suppressedParts) do
		if part and part.Parent then
			part.LocalTransparencyModifier = origTrans
		end
	end
	table.clear(suppressedParts)

	for inst, origEnabled in pairs(suppressedVFX) do
		if inst and inst.Parent then
			(inst :: any).Enabled = origEnabled
		end
	end
	table.clear(suppressedVFX)
end

local function clearPreviewCosmetics()
	local character = LocalPlayer.Character
	if character then
		local previewFolder = character:FindFirstChild("WardrobePreviewCosmetics")
		if previewFolder then
			previewFolder:Destroy()
		end
	end
	previewedSkinId = nil
end

local function applyPreviewSkin(skinId: string)
	if not isOpen then
		return
	end
	if previewedSkinId == skinId then
		return
	end

	local character = LocalPlayer.Character
	if not character or not character.Parent then
		return
	end

	local existing = character:FindFirstChild("WardrobePreviewCosmetics")
	if existing then
		existing:Destroy()
	end

	previewedSkinId = skinId

	-- Ensure server cosmetics stay hidden while previewing
	local serverCosmetics = character:FindFirstChild("SantaSquadCosmetics")
	if serverCosmetics then
		suppressCosmeticsFolder(serverCosmetics)
	end

	if skinId == "" then
		return
	end

	local skinDef = ShopConfig.Skins[skinId]
	if not skinDef then
		return
	end

	local previewFolder = Instance.new("Folder")
	previewFolder.Name = "WardrobePreviewCosmetics"
	previewFolder.Parent = character

	OutfitBuilder.BuildOutfit(character, previewFolder, skinDef)
end

--============================================================================
-- Character Lock & GTA Showcase Camera
--============================================================================

local function lockCharacter()
	local character = LocalPlayer.Character
	if not character then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		if savedWalkSpeed == nil then
			savedWalkSpeed = humanoid.WalkSpeed
		end
		if savedJumpPower == nil then
			savedJumpPower = humanoid.JumpPower
		end
		if savedAutoRotate == nil then
			savedAutoRotate = humanoid.AutoRotate
		end
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.AutoRotate = false
	end

	local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hrp then
		if savedAnchored == nil then
			savedAnchored = hrp.Anchored
		end
		hrp.Anchored = true

		if studioLight then
			studioLight:Destroy()
			studioLight = nil
		end
		local light = Instance.new("PointLight")
		light.Name = "WardrobeStudioFillLight"
		light.Color = Color3.fromRGB(255, 246, 226)
		light.Brightness = 1.15
		light.Range = 16
		light.Shadows = false
		light.Parent = hrp
		studioLight = light
	end
end

local function unlockCharacter()
	if studioLight then
		studioLight:Destroy()
		studioLight = nil
	end

	local character = LocalPlayer.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	if hrp then
		hrp.Anchored = if savedAnchored ~= nil then savedAnchored else false
	end
	savedAnchored = nil

	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		local fallbackSpeed = (LocalPlayer:GetAttribute("BaseWalkSpeed") :: number?) or 16
		local restoreSpeed = if savedWalkSpeed and savedWalkSpeed > 0 then savedWalkSpeed else fallbackSpeed
		humanoid.WalkSpeed = restoreSpeed
		humanoid.JumpPower = savedJumpPower or 50
		humanoid.AutoRotate = if savedAutoRotate ~= nil then savedAutoRotate else true
	end
	savedWalkSpeed = nil
	savedJumpPower = nil
	savedAutoRotate = nil
end

local function startCameraLoop()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end

	local character = LocalPlayer.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local camera = Workspace.CurrentCamera
	if not hrp or not camera then
		return
	end

	-- Use the 3D Wardrobe stand point as the fixed studio reference frame (fallback to HRP if missing)
	local standPoint = Workspace:FindFirstChild("WardrobeStandPoint", true)
	local refCF = if standPoint and standPoint:IsA("BasePart") then standPoint.CFrame else hrp.CFrame
	local lookVec = Vector3.new(refCF.LookVector.X, 0, refCF.LookVector.Z)
	local forwardDir = if lookVec.Magnitude > 0.001 then lookVec.Unit else Vector3.new(0, 0, -1)

	zoomPresetIndex = 1
	currentDistance = ZOOM_PRESETS[1].Distance
	targetDistance = ZOOM_PRESETS[1].Distance
	currentHeightOffset = ZOOM_PRESETS[1].HeightOffset
	targetHeightOffset = ZOOM_PRESETS[1].HeightOffset
	if zoomBtnLabel then
		zoomBtnLabel.Text = "🔍 " .. ZOOM_PRESETS[1].Name
	end

	camera.CameraType = Enum.CameraType.Scriptable

	renderConn = RunService.RenderStepped:Connect(function(dt: number)
		if not isOpen then
			return
		end
		local char = LocalPlayer.Character
		local root = if char then char:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
		local cam = Workspace.CurrentCamera
		if not root or not cam then
			WardrobeController:SetOpen(false)
			return
		end

		local alpha = 1 - math.exp(-11 * dt)
		currentDistance += (targetDistance - currentDistance) * alpha
		currentHeightOffset += (targetHeightOffset - currentHeightOffset) * alpha

		local rootPos = root.Position
		local focusCenter = rootPos + Vector3.new(0, currentHeightOffset, 0)

		-- Fixed studio angle straight in front of the player at the wardrobe booth
		local camElev = 0.55 + (currentDistance - 5) * 0.14
		local camPos = focusCenter + forwardDir * currentDistance + Vector3.new(0, camElev, 0)

		-- Frame character slightly to the right so the left GTA menu never overlaps the avatar
		local baseCF = CFrame.lookAt(camPos, focusCenter)
		local rightOffset = baseCF.RightVector * (-currentDistance * 0.17)
		cam.CFrame = CFrame.lookAt(camPos + rightOffset, focusCenter + rightOffset)
	end)
end

local function stopCameraLoop()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	local camera = Workspace.CurrentCamera
	if camera and not CutsceneController:IsPlaying() then
		camera.CameraType = Enum.CameraType.Custom
	end
end

--============================================================================
-- Filtering, Selection & Action Logic
--============================================================================

local function buildFilteredEntries(): { WardrobeEntry }
	local entries: { WardrobeEntry } = {}

	if activeFilter == "ALL" or activeFilter == "OWNED" then
		table.insert(entries, {
			Id = "",
			DisplayName = "Default Avatar",
			Icon = "👤",
			Description = "Wear your own Roblox avatar cleanly with no 3D North Pole outfit overlay.",
			Def = nil,
		})
	end

	for _, skinId in ipairs(ShopConfig.SkinOrder) do
		local def = ShopConfig.Skins[skinId]
		if def then
			local isOwned = hasEntry(latestProfile.UnlockedSkins, skinId)
			local isRobux = (def.Currency == "Robux")
			local include = (activeFilter == "ALL")
				or (activeFilter == "OWNED" and isOwned)
				or (activeFilter == "CANDY" and not isRobux)
				or (activeFilter == "ROBUX" and isRobux)

			if include then
				table.insert(entries, {
					Id = skinId,
					DisplayName = def.DisplayName,
					Icon = def.Icon,
					Description = def.Description,
					Def = def,
				})
			end
		end
	end

	return entries
end

local function getSelectedEntry(): WardrobeEntry?
	return filteredEntries[selectedIndex]
end

local function updateInfoAndActionPanel()
	local entry = getSelectedEntry()
	if not entry then
		infoTitleLabel.Text = "No Skins Found"
		infoTraitsLabel.Text = ""
		infoDescLabel.Text = "Switch filter tabs to browse available skins."
		counterLabel.Text = "0 / 0"
		primaryActionBtn.Container.Visible = false
		return
	end

	primaryActionBtn.Container.Visible = true
	counterLabel.Text = string.format("%d / %d", selectedIndex, #filteredEntries)
	infoTitleLabel.Text = string.format("%s  %s", entry.Icon, entry.DisplayName)
	infoDescLabel.Text = entry.Description

	local def = entry.Def
	if def and def.TorsoColor then
		local palette = {
			def.TorsoColor,
			def.SecondaryColor or def.AccentColor,
			def.TrimColor or Color3.fromRGB(245, 248, 255),
		}
		for i, sw in ipairs(swatchFrames) do
			sw.Visible = true
			sw.BackgroundColor3 = palette[i] or UITheme.Colors.Gold
		end
	else
		for _, sw in ipairs(swatchFrames) do
			sw.Visible = false
		end
	end

	local traits: { string } = {}
	if def then
		if def.Currency == "Robux" then
			table.insert(traits, "💎 EXCLUSIVE")
		end
		if def.HasAura then
			table.insert(traits, "✨ AURA")
		end
		if def.HasTrail then
			table.insert(traits, "🌈 TRAIL")
		end
		if def.LightColor then
			table.insert(traits, "💡 GLOW")
		end
	else
		table.insert(traits, "NO OVERLAY")
	end
	infoTraitsLabel.Text = table.concat(traits, "  •  ")

	-- Configure primary action button state
	local enterSuffix = if ResponsiveUI.HideKeyHints() then "" else " [ENTER]"
	if entry.Id == "" then
		local isActive = (latestProfile.EquippedSkin == "")
		primaryActionBtn.Button.Text = if isActive then "✅ ACTIVE" else "WEAR DEFAULT" .. enterSuffix
		primaryActionBtn:SetStyle(if isActive then "Slate" else "Blue")
		return
	end

	local isOwned = hasEntry(latestProfile.UnlockedSkins, entry.Id)
	local isEquipped = (latestProfile.EquippedSkin == entry.Id)
	local isRobux = (def ~= nil and def.Currency == "Robux")

	if isEquipped then
		primaryActionBtn.Button.Text = "✅ EQUIPPED (UNEQUIP)"
		primaryActionBtn:SetStyle("Slate")
	elseif isOwned then
		primaryActionBtn.Button.Text = "EQUIP SKIN" .. enterSuffix
		primaryActionBtn:SetStyle("Green")
	elseif isRobux and def then
		local livePrice = PriceCache.GetGamePassPrice(def.GamePassKey, def.PriceRobux or 0)
		primaryActionBtn.Button.Text = string.format("💎 UNLOCK (%d R$)", livePrice)
		primaryActionBtn:SetStyle("Green")
	elseif def and latestProfile.Level < def.RequiredLevel then
		primaryActionBtn.Button.Text = string.format("🔒 REQUIRES LV.%d", def.RequiredLevel)
		primaryActionBtn:SetStyle("Slate")
	elseif def and latestProfile.CandyCanes < def.PriceCandyCanes then
		primaryActionBtn.Button.Text = string.format("🍬 NEED %d CANDY", def.PriceCandyCanes)
		primaryActionBtn:SetStyle("Red")
	elseif def then
		primaryActionBtn.Button.Text = string.format("🍬 BUY & EQUIP (%d)", def.PriceCandyCanes)
		primaryActionBtn:SetStyle("Gold")
	end
end

local function executePrimaryAction()
	local entry = getSelectedEntry()
	if not entry then
		return
	end

	if entry.Id == "" then
		if latestProfile.EquippedSkin ~= "" then
			Network.FireServer("ShopAction", "Unequip", "Skin", "")
		end
		return
	end

	local def = entry.Def
	if not def then
		return
	end

	local isOwned = hasEntry(latestProfile.UnlockedSkins, entry.Id)
	local isEquipped = (latestProfile.EquippedSkin == entry.Id)

	if isEquipped then
		Network.FireServer("ShopAction", "Unequip", "Skin", "")
		return
	end

	if isOwned then
		Network.FireServer("ShopAction", "BuyOrEquip", "Skin", entry.Id)
		return
	end

	if def.Currency == "Robux" and def.GamePassKey then
		Network.FireServer("MonetizationAction", "GamePass", def.GamePassKey)
		return
	end

	if latestProfile.Level < def.RequiredLevel then
		UIController:ShowToast(string.format("🔒 Reach Squad Level %d to unlock %s!", def.RequiredLevel, def.DisplayName), UITheme.Colors.WarnAmber)
		return
	end

	local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
	if not isUnlimited and latestProfile.CandyCanes < def.PriceCandyCanes then
		UIController:ShowNotEnoughCandiesPrompt({
			ItemIcon = def.Icon,
			ItemName = def.DisplayName,
			ActionVerb = "buy",
			RequiredCandies = def.PriceCandyCanes,
			CurrentCandies = latestProfile.CandyCanes,
		})
		return
	end

	UIController:ShowConfirmDialog({
		Title = "Buy & Equip Skin?",
		Message = string.format("Unlock %s %s for %d 🍬 Candy Canes?", def.Icon, def.DisplayName, def.PriceCandyCanes),
		HeaderStyle = "Gold",
		ConfirmText = string.format("BUY (%d 🍬)", def.PriceCandyCanes),
		ConfirmStyle = "Gold",
		OnConfirm = function()
			Network.FireServer("ShopAction", "BuyOrEquip", "Skin", entry.Id)
		end,
	})
end

local function scrollSelectedIntoView()
	if not listScroll or #filteredEntries == 0 then
		return
	end
	local rowH = 44
	local pad = 4
	local step = rowH + pad
	local topY = (selectedIndex - 1) * step
	local bottomY = topY + rowH
	local viewH = listScroll.AbsoluteWindowSize.Y
	local curY = listScroll.CanvasPosition.Y

	if topY < curY then
		listScroll.CanvasPosition = Vector2.new(0, topY)
	elseif bottomY > curY + viewH then
		listScroll.CanvasPosition = Vector2.new(0, math.max(0, bottomY - viewH))
	end
end

local function refreshRowStyles()
	for idx, widget in ipairs(rowWidgets) do
		local isSel = (idx == selectedIndex)
		local row = widget.Frame
		local accentBar = row:FindFirstChild("AccentBar") :: Frame?
		local nameLbl = row:FindFirstChild("NameLabel") :: TextLabel?

		if isSel then
			row.BackgroundColor3 = Color3.fromRGB(252, 246, 232)
			row.BackgroundTransparency = 0.02
			if accentBar then
				accentBar.Visible = true
			end
			if nameLbl then
				nameLbl.TextColor3 = Color3.fromRGB(24, 20, 18)
			end
		else
			row.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
			row.BackgroundTransparency = 0.22
			if accentBar then
				accentBar.Visible = false
			end
			if nameLbl then
				nameLbl.TextColor3 = Color3.fromRGB(238, 244, 252)
			end
		end
	end
end

local function selectIndex(newIdx: number, shouldScroll: boolean?)
	if #filteredEntries == 0 then
		selectedIndex = 1
		updateInfoAndActionPanel()
		return
	end

	-- Wrap-around GTA-style scrolling
	if newIdx < 1 then
		newIdx = #filteredEntries
	elseif newIdx > #filteredEntries then
		newIdx = 1
	end

	selectedIndex = newIdx
	refreshRowStyles()
	updateInfoAndActionPanel()

	if shouldScroll then
		scrollSelectedIntoView()
	end

	local entry = getSelectedEntry()
	if entry then
		applyPreviewSkin(entry.Id)
	end
end

local function rebuildList(preserveSkinId: string?)
	if not listScroll then
		return
	end

	local targetId = preserveSkinId
	if targetId == nil then
		local cur = getSelectedEntry()
		targetId = if cur then cur.Id else latestProfile.EquippedSkin
	end

	for _, child in ipairs(listScroll:GetChildren()) do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	table.clear(rowWidgets)

	-- Balance display
	local isUnlimited = LocalPlayer:GetAttribute("HasUnlimitedItems") == true
	balanceLabel.Text = if isUnlimited then "🍬 ∞" else string.format("🍬 %d", latestProfile.CandyCanes)

	-- Update filter pill colors
	for filterKey, btn in pairs(filterButtons) do
		local active = (filterKey == activeFilter)
		btn.BackgroundColor3 = if active then UITheme.Colors.Gold else Color3.fromRGB(26, 36, 52)
		btn.TextColor3 = if active then Color3.fromRGB(30, 20, 10) else Color3.fromRGB(196, 214, 232)
	end

	filteredEntries = buildFilteredEntries()
	local foundIdx = 1

	for idx, entry in ipairs(filteredEntries) do
		if entry.Id == targetId then
			foundIdx = idx
		end

		local isEquipped = (latestProfile.EquippedSkin == entry.Id)
		local isOwned = (entry.Id == "") or hasEntry(latestProfile.UnlockedSkins, entry.Id)
		local def = entry.Def
		local isRobux = (def ~= nil and def.Currency == "Robux")

		local row = Instance.new("TextButton")
		row.Name = "WardrobeRow_" .. tostring(idx)
		row.Size = UDim2.new(1, -6, 0, 44)
		row.BackgroundColor3 = Color3.fromRGB(16, 22, 34)
		row.BackgroundTransparency = 0.22
		row.BorderSizePixel = 0
		row.AutoButtonColor = false
		row.Text = ""
		row.LayoutOrder = idx
		row.Parent = listScroll
		UIComponents.ApplyCorner(row, 8)

		local accentBar = Instance.new("Frame")
		accentBar.Name = "AccentBar"
		accentBar.Size = UDim2.new(0, 4, 1, -8)
		accentBar.Position = UDim2.fromOffset(4, 4)
		accentBar.BackgroundColor3 = if def then def.AccentColor else UITheme.Colors.Gold
		accentBar.BorderSizePixel = 0
		accentBar.Visible = false
		accentBar.Parent = row
		UIComponents.ApplyCorner(accentBar, 4)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "NameLabel"
		nameLbl.Size = UDim2.new(1, -112, 1, 0)
		nameLbl.Position = UDim2.fromOffset(14, 0)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = UITheme.Fonts.Body
		nameLbl.TextSize = 13
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.TextColor3 = Color3.fromRGB(238, 244, 252)
		nameLbl.Text = string.format("%s  %s", entry.Icon, entry.DisplayName)
		nameLbl.Parent = row

		-- Right status badge
		local badgeText = ""
		local badgeBg = Color3.fromRGB(36, 48, 68)
		local badgeFg = Color3.fromRGB(220, 234, 248)

		if isEquipped then
			badgeText = "EQUIPPED"
			badgeBg = Color3.fromRGB(36, 154, 84)
			badgeFg = Color3.fromRGB(255, 255, 255)
		elseif isOwned then
			badgeText = "OWNED"
			badgeBg = Color3.fromRGB(34, 98, 138)
			badgeFg = Color3.fromRGB(228, 248, 255)
		elseif isRobux and def then
			local livePrice = PriceCache.GetGamePassPrice(def.GamePassKey, def.PriceRobux or 0)
			badgeText = string.format("💎 %d", livePrice)
			badgeBg = Color3.fromRGB(28, 138, 82)
			badgeFg = Color3.fromRGB(255, 255, 255)
		elseif def and latestProfile.Level < def.RequiredLevel then
			badgeText = string.format("🔒 Lv.%d", def.RequiredLevel)
			badgeBg = Color3.fromRGB(92, 42, 48)
			badgeFg = Color3.fromRGB(255, 210, 210)
		elseif def then
			badgeText = string.format("🍬 %d", def.PriceCandyCanes)
			badgeBg = Color3.fromRGB(168, 114, 22)
			badgeFg = Color3.fromRGB(255, 250, 232)
		end

		local badge = Instance.new("TextLabel")
		badge.Name = "StatusBadge"
		badge.Size = UDim2.fromOffset(88, 24)
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -8, 0.5, 0)
		badge.BackgroundColor3 = badgeBg
		badge.Font = UITheme.Fonts.Body
		badge.TextSize = 11
		badge.TextColor3 = badgeFg
		badge.Text = badgeText
		badge.Parent = row
		UIComponents.ApplyCorner(badge, 6)

		row.MouseEnter:Connect(function()
			if isOpen and selectedIndex ~= idx then
				selectIndex(idx, false)
			end
		end)

		row.Activated:Connect(function()
			if not isOpen then
				return
			end
			if selectedIndex == idx then
				executePrimaryAction()
			else
				selectIndex(idx, false)
			end
		end)

		table.insert(rowWidgets, { Frame = row, Entry = entry })
	end

	local totalH = #filteredEntries * 48 + 8
	listScroll.CanvasSize = UDim2.fromOffset(0, totalH)

	selectIndex(foundIdx, true)
end

--============================================================================
-- Open / Close Lifecycle
--============================================================================

function WardrobeController:SetOpen(open: boolean)
	if open == isOpen then
		return
	end

	if open then
		if isInMatch or CutsceneController:IsPlaying() then
			return
		end
		local character = LocalPlayer.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if not character or not humanoid or humanoid.Health <= 0 then
			return
		end

		if onBeforeOpenCallback then
			onBeforeOpenCallback()
		end

		isOpen = true
		overlayRoot.Visible = true
		openWardrobeTopBtn.Container.Visible = false
		setWardrobeWorldVisible(false)

		-- Teleport player onto the 3D Skin Wardrobe fitting pedestal
		local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if hrp then
			savedReturnCFrame = hrp.CFrame
			local standPoint = Workspace:FindFirstChild("WardrobeStandPoint", true)
			if standPoint and standPoint:IsA("BasePart") then
				local standHeightOffset = if humanoid.RigType == Enum.HumanoidRigType.R6
					then 3.0
					else math.max(2.2, humanoid.HipHeight + hrp.Size.Y * 0.5)
				local targetCF = standPoint.CFrame * CFrame.new(0, standHeightOffset, 0)
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				character:PivotTo(targetCF)
			end
		end

		ContextActionService:BindActionAtPriority(
			"WardrobeBlockMouseWheel",
			function()
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 50,
			Enum.UserInputType.MouseWheel
		)

		lockCharacter()

		-- Suppress server cosmetics and watch for server re-application while open
		local serverCosmetics = character:FindFirstChild("SantaSquadCosmetics")
		if serverCosmetics then
			suppressCosmeticsFolder(serverCosmetics)
		end
		if characterChildConn then
			characterChildConn:Disconnect()
		end
		characterChildConn = character.ChildAdded:Connect(function(child: Instance)
			if isOpen and child.Name == "SantaSquadCosmetics" then
				task.defer(function()
					if isOpen and child.Parent then
						suppressCosmeticsFolder(child)
					end
				end)
			end
		end)
		if humanoidDiedConn then
			humanoidDiedConn:Disconnect()
		end
		humanoidDiedConn = humanoid.Died:Connect(function()
			if isOpen then
				self:SetOpen(false)
			end
		end)

		startCameraLoop()
		activeFilter = "ALL"
		rebuildList(latestProfile.EquippedSkin)
	else
		isOpen = false
		UIController:CloseNotEnoughCandiesPrompt(false)
		overlayRoot.Visible = false
		openWardrobeTopBtn.Container.Visible = not isInMatch
		setWardrobeWorldVisible(not isInMatch)

		ContextActionService:UnbindAction("WardrobeBlockMouseWheel")

		if characterChildConn then
			characterChildConn:Disconnect()
			characterChildConn = nil
		end
		if humanoidDiedConn then
			humanoidDiedConn:Disconnect()
			humanoidDiedConn = nil
		end

		stopCameraLoop()
		clearPreviewCosmetics()
		restoreServerCosmetics()

		-- Return player to their previous lobby position if still alive and not in a match
		local returnCF = savedReturnCFrame
		savedReturnCFrame = nil
		if returnCF and not isInMatch then
			local character = LocalPlayer.Character
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			local hrp = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			if character and hrp and humanoid and humanoid.Health > 0 then
				hrp.AssemblyLinearVelocity = Vector3.zero
				hrp.AssemblyAngularVelocity = Vector3.zero
				character:PivotTo(returnCF)
			end
		end

		unlockCharacter()
	end
end

--============================================================================
-- UI Construction
--============================================================================

function WardrobeController:BuildUI()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")

	wardrobeGui = Instance.new("ScreenGui")
	wardrobeGui.Name = "SantaSquadWardrobeUI"
	wardrobeGui.ResetOnSpawn = false
	wardrobeGui.IgnoreGuiInset = true
	wardrobeGui.DisplayOrder = 15
	wardrobeGui.Parent = playerGui

	-- Compact Top-Right Wardrobe Button stacked below Profile Pills beside Shop
	openWardrobeTopBtn = UIComponents.CreateButton({
		Name = "OpenWardrobeTopButton",
		Text = "🧥 SKINS",
		Size = UDim2.fromOffset(128, 46),
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -144, 0, 62),
		Style = "Gold",
		TextSize = 16,
		KeyHint = "C",
		LipHeight = 4,
		Parent = wardrobeGui,
	})
	openWardrobeTopBtn.Button.TextXAlignment = Enum.TextXAlignment.Right
	local btnPad = Instance.new("UIPadding")
	btnPad.PaddingRight = UDim.new(0, 12)
	btnPad.Parent = openWardrobeTopBtn.Button

	openWardrobeTopBtn.Button.Activated:Connect(function()
		self:SetOpen(not isOpen)
	end)

	local wardrobeTopScale = Instance.new("UIScale")
	wardrobeTopScale.Parent = openWardrobeTopBtn.Container
	local function refreshWardrobeTopBtnLayout()
		if not openWardrobeTopBtn or not openWardrobeTopBtn.Container.Parent then
			return
		end
		local compact = ResponsiveUI.IsCompactScreen()
		local hudScale = ResponsiveUI.GetHudScale(0.64, 1.0)
		local hideHints = ResponsiveUI.HideKeyHints()
		openWardrobeTopBtn.Button.TextXAlignment = if hideHints then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right
		btnPad.PaddingRight = UDim.new(0, if hideHints then 0 else 12)
		if compact then
			local pScale = math.clamp(hudScale, 0.62, 0.76)
			wardrobeTopScale.Scale = pScale
			local shopW = math.ceil(124 * pScale)
			openWardrobeTopBtn.Container.Position =
				UDim2.new(1, -(6 + shopW + 8), 0, 6 + math.ceil(46 * pScale) + 6)
		else
			wardrobeTopScale.Scale = hudScale
			local shopW = math.ceil(124 * hudScale)
			local gapX = math.max(8, math.round(10 * hudScale))
			openWardrobeTopBtn.Container.Position =
				UDim2.new(1, -(10 + shopW + gapX), 0, 8 + math.ceil(46 * hudScale) + 8)
		end
	end
	refreshWardrobeTopBtnLayout()
	ResponsiveUI.OnViewportChanged(refreshWardrobeTopBtnLayout)

	-- Full-screen transparent root when Wardrobe is open
	overlayRoot = Instance.new("Frame")
	overlayRoot.Name = "WardrobeOverlay"
	overlayRoot.Size = UDim2.fromScale(1, 1)
	overlayRoot.BackgroundTransparency = 1
	overlayRoot.Visible = false
	overlayRoot.Parent = wardrobeGui

	-- GTA-Style Left-Side Vertical Menu Panel
	leftPanel = Instance.new("Frame")
	leftPanel.Name = "GTALeftMenu"
	leftPanel.Size = UDim2.new(0, 344, 1, -112)
	leftPanel.Position = UDim2.fromOffset(22, 82)
	leftPanel.BackgroundColor3 = Color3.fromRGB(12, 17, 26)
	leftPanel.BackgroundTransparency = 0.14
	leftPanel.Parent = overlayRoot
	UIComponents.ApplyCorner(leftPanel, 14)
	UIComponents.ApplyStroke(leftPanel, UITheme.Colors.Gold, 2.2)

	-- Header Banner
	local header = Instance.new("Frame")
	header.Name = "WardrobeHeader"
	header.Size = UDim2.new(1, 0, 0, 68)
	header.BackgroundColor3 = UITheme.Colors.HeaderRed
	header.BorderSizePixel = 0
	header.Parent = leftPanel
	UIComponents.ApplyCorner(header, 14)

	local headerFlatBottom = Instance.new("Frame")
	headerFlatBottom.Size = UDim2.new(1, 0, 0, 14)
	headerFlatBottom.AnchorPoint = Vector2.new(0, 1)
	headerFlatBottom.Position = UDim2.fromScale(0, 1)
	headerFlatBottom.BackgroundColor3 = UITheme.Colors.HeaderRed
	headerFlatBottom.BorderSizePixel = 0
	headerFlatBottom.Parent = header

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Size = UDim2.new(1, -115, 0, 32)
	headerTitle.Position = UDim2.fromOffset(14, 8)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = UITheme.Fonts.Display
	headerTitle.TextSize = 22
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	headerTitle.Text = "🧥 WARDROBE"
	headerTitle.Parent = header
	UIComponents.ApplyTextStroke(headerTitle, 1.8, UITheme.Colors.Outline)

	local headerSub = Instance.new("TextLabel")
	headerSub.Size = UDim2.new(1, -115, 0, 18)
	headerSub.Position = UDim2.fromOffset(16, 42)
	headerSub.BackgroundTransparency = 1
	headerSub.Font = UITheme.Fonts.Body
	headerSub.TextSize = 11
	headerSub.TextXAlignment = Enum.TextXAlignment.Left
	headerSub.TextColor3 = UITheme.Colors.GoldLight
	headerSub.Text = "LIVE 3D SKIN SHOWCASE"
	headerSub.Parent = header

	balanceLabel = Instance.new("TextLabel")
	balanceLabel.Size = UDim2.fromOffset(96, 24)
	balanceLabel.AnchorPoint = Vector2.new(1, 0)
	balanceLabel.Position = UDim2.new(1, -12, 0, 10)
	balanceLabel.BackgroundColor3 = Color3.fromRGB(22, 16, 20)
	balanceLabel.BackgroundTransparency = 0.25
	balanceLabel.Font = UITheme.Fonts.Body
	balanceLabel.TextSize = 12
	balanceLabel.TextColor3 = UITheme.Colors.Gold
	balanceLabel.Text = "🍬 100"
	balanceLabel.Parent = header
	UIComponents.ApplyCorner(balanceLabel, 8)

	counterLabel = Instance.new("TextLabel")
	counterLabel.Size = UDim2.fromOffset(96, 18)
	counterLabel.AnchorPoint = Vector2.new(1, 0)
	counterLabel.Position = UDim2.new(1, -12, 0, 40)
	counterLabel.BackgroundTransparency = 1
	counterLabel.Font = UITheme.Fonts.Body
	counterLabel.TextSize = 11
	counterLabel.TextXAlignment = Enum.TextXAlignment.Right
	counterLabel.TextColor3 = Color3.fromRGB(255, 240, 224)
	counterLabel.Text = "1 / 12"
	counterLabel.Parent = header

	-- Filter Bar (ALL / OWNED / CANDY / ROBUX)
	local filterBar = Instance.new("Frame")
	filterBar.Name = "FilterBar"
	filterBar.Size = UDim2.new(1, -16, 0, 32)
	filterBar.Position = UDim2.fromOffset(8, 76)
	filterBar.BackgroundTransparency = 1
	filterBar.Parent = leftPanel

	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.Padding = UDim.new(0, 6)
	filterLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	filterLayout.Parent = filterBar

	local filters: { WardrobeFilter } = { "ALL", "OWNED", "CANDY", "ROBUX" }
	local filterBtnsMap: any = filterButtons
	for _, rawKey in ipairs(filters) do
		local fKey: any = rawKey
		local fBtn = Instance.new("TextButton")
		fBtn.Name = "Filter_" .. tostring(fKey)
		fBtn.Size = UDim2.new(0.25, -5, 1, 0)
		fBtn.BackgroundColor3 = Color3.fromRGB(26, 36, 52)
		fBtn.Font = UITheme.Fonts.Body
		fBtn.TextSize = 11
		fBtn.TextColor3 = Color3.fromRGB(196, 214, 232)
		fBtn.Text = tostring(fKey)
		fBtn.AutoButtonColor = false
		fBtn.Parent = filterBar
		UIComponents.ApplyCorner(fBtn, 8)

		fBtn.Activated:Connect(function()
			if activeFilter ~= fKey then
				activeFilter = fKey
				rebuildList(nil)
			end
		end)
		filterBtnsMap[fKey] = fBtn
	end

	-- Scrollable GTA Vertical List
	listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "SkinsListScroll"
	listScroll.Size = UDim2.new(1, -16, 1, -284)
	listScroll.Position = UDim2.fromOffset(8, 114)
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.ScrollBarThickness = 5
	listScroll.ScrollBarImageColor3 = UITheme.Colors.Gold
	listScroll.Parent = leftPanel

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 4)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = listScroll

	-- Bottom Info & Action Panel
	local infoPanel = Instance.new("Frame")
	infoPanel.Name = "InfoActionPanel"
	infoPanel.Size = UDim2.new(1, -16, 0, 158)
	infoPanel.AnchorPoint = Vector2.new(0, 1)
	infoPanel.Position = UDim2.new(0, 8, 1, -8)
	infoPanel.BackgroundColor3 = Color3.fromRGB(18, 25, 38)
	infoPanel.BackgroundTransparency = 0.08
	infoPanel.Parent = leftPanel
	UIComponents.ApplyCorner(infoPanel, 10)
	UIComponents.ApplyStroke(infoPanel, Color3.fromRGB(52, 68, 94), 1.5)

	infoTitleLabel = Instance.new("TextLabel")
	infoTitleLabel.Size = UDim2.new(1, -74, 0, 24)
	infoTitleLabel.Position = UDim2.fromOffset(10, 8)
	infoTitleLabel.BackgroundTransparency = 1
	infoTitleLabel.Font = UITheme.Fonts.Display
	infoTitleLabel.TextSize = 16
	infoTitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	infoTitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	infoTitleLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	infoTitleLabel.Text = "🎅 Classic Red Coat"
	infoTitleLabel.Parent = infoPanel

	-- 3-color palette swatch dots
	table.clear(swatchFrames)
	for i = 1, 3 do
		local sw = Instance.new("Frame")
		sw.Size = UDim2.fromOffset(14, 14)
		sw.AnchorPoint = Vector2.new(1, 0)
		sw.Position = UDim2.new(1, -10 - (3 - i) * 18, 0, 13)
		sw.BackgroundColor3 = UITheme.Colors.Gold
		sw.Parent = infoPanel
		UIComponents.ApplyCorner(sw, 999)
		UIComponents.ApplyStroke(sw, Color3.fromRGB(255, 255, 255), 1.2)
		table.insert(swatchFrames, sw)
	end

	infoTraitsLabel = Instance.new("TextLabel")
	infoTraitsLabel.Size = UDim2.new(1, -20, 0, 16)
	infoTraitsLabel.Position = UDim2.fromOffset(10, 32)
	infoTraitsLabel.BackgroundTransparency = 1
	infoTraitsLabel.Font = UITheme.Fonts.Body
	infoTraitsLabel.TextSize = 10
	infoTraitsLabel.TextXAlignment = Enum.TextXAlignment.Left
	infoTraitsLabel.TextColor3 = UITheme.Colors.IceCyan
	infoTraitsLabel.Text = ""
	infoTraitsLabel.Parent = infoPanel

	infoDescLabel = Instance.new("TextLabel")
	infoDescLabel.Size = UDim2.new(1, -20, 0, 46)
	infoDescLabel.Position = UDim2.fromOffset(10, 50)
	infoDescLabel.BackgroundTransparency = 1
	infoDescLabel.Font = UITheme.Fonts.BodyMedium
	infoDescLabel.TextSize = 11
	infoDescLabel.TextWrapped = true
	infoDescLabel.TextXAlignment = Enum.TextXAlignment.Left
	infoDescLabel.TextYAlignment = Enum.TextYAlignment.Top
	infoDescLabel.TextColor3 = Color3.fromRGB(208, 222, 238)
	infoDescLabel.Text = ""
	infoDescLabel.Parent = infoPanel

	primaryActionBtn = UIComponents.CreateButton({
		Name = "WardrobePrimaryAction",
		Text = "EQUIP SKIN [ENTER]",
		Size = UDim2.new(1, -102, 0, 42),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10, 1, -10),
		Style = "Green",
		TextSize = 13,
		LipHeight = 4,
		Parent = infoPanel,
	})
	primaryActionBtn.Button.Activated:Connect(function()
		executePrimaryAction()
	end)

	local exitBtn = UIComponents.CreateButton({
		Name = "WardrobeExitBtn",
		Text = "EXIT",
		Size = UDim2.fromOffset(76, 42),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -10),
		Style = "Red",
		TextSize = 13,
		LipHeight = 4,
		Parent = infoPanel,
	})
	exitBtn.Button.Activated:Connect(function()
		self:SetOpen(false)
	end)

	-- Bottom-Right GTA Camera Zoom & Key Legend Bar
	local controlsBar = Instance.new("Frame")
	controlsBar.Name = "GTAControlsBar"
	controlsBar.Size = UDim2.fromOffset(424, 46)
	controlsBar.AnchorPoint = Vector2.new(1, 1)
	controlsBar.Position = UDim2.new(1, -22, 1, -24)
	controlsBar.BackgroundColor3 = Color3.fromRGB(12, 17, 26)
	controlsBar.BackgroundTransparency = 0.16
	controlsBar.Parent = overlayRoot
	UIComponents.ApplyCorner(controlsBar, 12)
	UIComponents.ApplyStroke(controlsBar, Color3.fromRGB(64, 84, 114), 1.6)

	local zoomBtn = Instance.new("TextButton")
	zoomBtn.Size = UDim2.fromOffset(82, 30)
	zoomBtn.Position = UDim2.fromOffset(8, 8)
	zoomBtn.BackgroundColor3 = Color3.fromRGB(34, 52, 78)
	zoomBtn.Font = UITheme.Fonts.Body
	zoomBtn.TextSize = 11
	zoomBtn.TextColor3 = UITheme.Colors.GoldLight
	zoomBtn.Text = "🔍 FULL"
	zoomBtn.Parent = controlsBar
	UIComponents.ApplyCorner(zoomBtn, 8)
	zoomBtnLabel = zoomBtn

	zoomBtn.Activated:Connect(function()
		zoomPresetIndex = (zoomPresetIndex % #ZOOM_PRESETS) + 1
		local preset = ZOOM_PRESETS[zoomPresetIndex]
		targetDistance = preset.Distance
		targetHeightOffset = preset.HeightOffset
		zoomBtnLabel.Text = "🔍 " .. preset.Name
	end)

	local legend = Instance.new("TextLabel")
	legend.Size = UDim2.new(1, -108, 1, 0)
	legend.Position = UDim2.fromOffset(100, 0)
	legend.BackgroundTransparency = 1
	legend.Font = UITheme.Fonts.Body
	legend.TextSize = 11
	legend.TextXAlignment = Enum.TextXAlignment.Left
	legend.TextColor3 = Color3.fromRGB(205, 220, 238)
	legend.Text = "↑↓ / W-S Browse • Enter Equip • Esc / C Exit"
	legend.Parent = controlsBar

	-- Responsive Wardrobe layout (prevents negative listScroll height & controls overlap on phones)
	local function applyResponsiveWardrobeLayout()
		if not leftPanel or not leftPanel.Parent then
			return
		end
		local vp = ResponsiveUI.GetViewportSize()
		local compact = ResponsiveUI.IsCompactScreen()
		local hideHints = ResponsiveUI.HideKeyHints()
		local topY = ResponsiveUI.GetTopInset()

		if compact then
			local panelW = math.clamp(math.floor(vp.X * 0.44), 224, 296)
			leftPanel.Size = UDim2.new(0, panelW, 1, -(topY + 12))
			leftPanel.Position = UDim2.fromOffset(10, topY + 4)

			header.Size = UDim2.new(1, 0, 0, 44)
			headerTitle.Size = UDim2.new(1, -96, 0, 28)
			headerTitle.Position = UDim2.fromOffset(10, 8)
			headerTitle.TextSize = 17
			headerSub.Visible = false
			balanceLabel.Position = UDim2.new(1, -8, 0, 4)
			balanceLabel.Size = UDim2.fromOffset(82, 20)
			counterLabel.Position = UDim2.new(1, -8, 0, 24)
			counterLabel.Size = UDim2.fromOffset(82, 16)

			filterBar.Size = UDim2.new(1, -12, 0, 26)
			filterBar.Position = UDim2.fromOffset(6, 48)

			infoPanel.Size = UDim2.new(1, -12, 0, 108)
			infoPanel.Position = UDim2.new(0, 6, 1, -6)
			infoTitleLabel.TextSize = 14
			infoTraitsLabel.Position = UDim2.fromOffset(10, 28)
			infoDescLabel.Size = UDim2.new(1, -20, 0, 22)
			infoDescLabel.Position = UDim2.fromOffset(10, 42)
			infoDescLabel.TextSize = 10
			infoDescLabel.TextTruncate = Enum.TextTruncate.AtEnd
			primaryActionBtn.Container.Size = UDim2.new(1, -88, 0, 34)
			primaryActionBtn.Container.Position = UDim2.new(0, 8, 1, -6)
			exitBtn.Container.Size = UDim2.fromOffset(66, 34)
			exitBtn.Container.Position = UDim2.new(1, -8, 1, -6)

			listScroll.Position = UDim2.fromOffset(6, 78)
			listScroll.Size = UDim2.new(1, -12, 1, -196)
		else
			leftPanel.Size = UDim2.new(0, 344, 1, -112)
			leftPanel.Position = UDim2.fromOffset(22, 82)

			header.Size = UDim2.new(1, 0, 0, 68)
			headerTitle.Size = UDim2.new(1, -115, 0, 32)
			headerTitle.Position = UDim2.fromOffset(14, 8)
			headerTitle.TextSize = 22
			headerSub.Visible = true
			balanceLabel.Position = UDim2.new(1, -12, 0, 10)
			balanceLabel.Size = UDim2.fromOffset(96, 24)
			counterLabel.Position = UDim2.new(1, -12, 0, 40)
			counterLabel.Size = UDim2.fromOffset(96, 18)

			filterBar.Size = UDim2.new(1, -16, 0, 32)
			filterBar.Position = UDim2.fromOffset(8, 76)

			infoPanel.Size = UDim2.new(1, -16, 0, 158)
			infoPanel.Position = UDim2.new(0, 8, 1, -8)
			infoTitleLabel.TextSize = 16
			infoTraitsLabel.Position = UDim2.fromOffset(10, 32)
			infoDescLabel.Size = UDim2.new(1, -20, 0, 46)
			infoDescLabel.Position = UDim2.fromOffset(10, 50)
			infoDescLabel.TextSize = 11
			primaryActionBtn.Container.Size = UDim2.new(1, -102, 0, 42)
			primaryActionBtn.Container.Position = UDim2.new(0, 10, 1, -10)
			exitBtn.Container.Size = UDim2.fromOffset(76, 42)
			exitBtn.Container.Position = UDim2.new(1, -10, 1, -10)

			listScroll.Position = UDim2.fromOffset(8, 114)
			listScroll.Size = UDim2.new(1, -16, 1, -284)
		end

		if hideHints or compact then
			legend.Visible = false
			controlsBar.Size = UDim2.fromOffset(98, 44)
			controlsBar.Position = UDim2.new(1, -14, 1, -14)
		else
			legend.Visible = true
			controlsBar.Size = UDim2.fromOffset(424, 46)
			controlsBar.Position = UDim2.new(1, -22, 1, -24)
		end
	end

	applyResponsiveWardrobeLayout()
	ResponsiveUI.OnViewportChanged(applyResponsiveWardrobeLayout)
end

--============================================================================
-- Lifecycle
--============================================================================

function WardrobeController:Init()
	self:BuildUI()

	Network.OnClientEvent("ProfileUpdated", function(profile: Types.PlayerProfile)
		latestProfile = profile
		if isOpen then
			local cur = getSelectedEntry()
			rebuildList(if cur then cur.Id else profile.EquippedSkin)
		end
	end)

	Network.OnClientEvent("MatchStateUpdated", function(state: Types.MatchState)
		local active = (state.Status == "Active")
		isInMatch = active
		if active and isOpen then
			self:SetOpen(false)
		end
		openWardrobeTopBtn.Container.Visible = (not active) and (not isOpen)
		setWardrobeWorldVisible(not active)
	end)

	Network.OnClientEvent("MatchEnded", function()
		isInMatch = false
		openWardrobeTopBtn.Container.Visible = not isOpen
		setWardrobeWorldVisible(true)
	end)

	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if player == LocalPlayer and prompt.Name == "WardrobeOpenPrompt" then
			self:SetOpen(true)
		end
	end)

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if input.KeyCode == Enum.KeyCode.C and not gameProcessed then
			self:SetOpen(not isOpen)
			return
		end

		if not isOpen then
			return
		end

		if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.Backspace then
			self:SetOpen(false)
		elseif input.KeyCode == Enum.KeyCode.Up or input.KeyCode == Enum.KeyCode.W then
			selectIndex(selectedIndex - 1, true)
		elseif input.KeyCode == Enum.KeyCode.Down or input.KeyCode == Enum.KeyCode.S then
			selectIndex(selectedIndex + 1, true)
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space then
			if not gameProcessed then
				executePrimaryAction()
			end
		end
	end)

	LocalPlayer.CharacterRemoving:Connect(function()
		if isOpen then
			self:SetOpen(false)
		end
	end)

	PriceCache.OnPricesUpdated(function()
		if isOpen then
			local cur = getSelectedEntry()
			rebuildList(if cur then cur.Id else latestProfile.EquippedSkin)
		end
	end)
end

function WardrobeController:Start()
	-- Initial state already synced by ShopController's ProfileUpdated sync
end

return WardrobeController
