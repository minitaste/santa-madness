--!strict
--[[
	UIComponents.luau
	Reusable chunky, tactile Roblox game UI builders using UITheme tokens:
	- Corner, Stroke, TextStroke, and Gloss helpers
	- Tactile 3D-lip Buttons with hover/press bounce and optional KeyCap badge
	- Festive Modals with dimmed backdrop, crimson ribbon header, X button, and spring UIScale open/close
	- Compact HUD Pills and Progress Bars
]]

local TweenService = game:GetService("TweenService")

local UITheme = require(script.Parent:WaitForChild("UITheme"))
local ResponsiveUI = require(script.Parent:WaitForChild("ResponsiveUI"))

local UIComponents = {}

export type UISoundCue = "UIHover" | "UIClick" | "ModalOpen" | "ModalClose"
local uiSoundCallback: ((cue: UISoundCue) -> ())? = nil

function UIComponents.SetSoundCallback(callback: (cue: UISoundCue) -> ())
	uiSoundCallback = callback
end

local function emitUISound(cue: UISoundCue)
	if uiSoundCallback then
		uiSoundCallback(cue)
	end
end

export type ButtonOptions = {
	Name: string?,
	Text: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	Style: UITheme.ButtonStyleName?,
	CustomTopColor: Color3?,
	CustomBottomColor: Color3?,
	TextSize: number?,
	TextColor: Color3?,
	CornerRadius: number?,
	LipHeight: number?,
	KeyHint: string?,
	LayoutOrder: number?,
	ZIndex: number?,
	Parent: Instance,
}

export type TactileButton = {
	Container: Frame,
	Shadow: Frame,
	Button: TextButton,
	Stroke: UIStroke,
	KeyCap: TextLabel?,
	SetStyle: (self: TactileButton, style: UITheme.ButtonStyleName) -> (),
	SetCustomColors: (self: TactileButton, top: Color3, bottom: Color3, textColor: Color3?) -> (),
	SetText: (self: TactileButton, text: string) -> (),
}

export type ModalOptions = {
	Name: string,
	Title: string,
	Size: UDim2,
	Position: UDim2?,
	HeaderStyle: ("Red" | "Green" | "Gold")?,
	ShowBackdrop: boolean?,
	ShowCloseButton: boolean?,
	CloseOnBackdropClick: boolean?,
	Parent: Instance,
}

export type ModalHandle = {
	Backdrop: TextButton,
	Window: Frame,
	HeaderBanner: Frame,
	HeaderTitle: TextLabel,
	Content: Frame,
	CloseButton: TextButton?,
	WindowStroke: UIStroke,
	Scale: UIScale,
	SetHeaderStyle: (self: ModalHandle, style: "Red" | "Green" | "Gold") -> (),
	Open: (self: ModalHandle) -> (),
	Close: (self: ModalHandle) -> (),
	IsOpen: (self: ModalHandle) -> boolean,
}

export type PillOptions = {
	Name: string?,
	Text: string,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	BgColor: Color3?,
	StrokeColor: Color3?,
	TextColor: Color3?,
	TextSize: number?,
	CornerRadius: number?,
	LayoutOrder: number?,
	Parent: Instance,
}

export type PillHandle = {
	Frame: Frame,
	Label: TextLabel,
	Stroke: UIStroke,
}

export type ProgressBarOptions = {
	Name: string?,
	Size: UDim2,
	Position: UDim2?,
	AnchorPoint: Vector2?,
	FillColor: Color3?,
	BgColor: Color3?,
	Text: string?,
	TextSize: number?,
	Parent: Instance,
}

export type ProgressBarHandle = {
	Container: Frame,
	Fill: Frame,
	Label: TextLabel,
	Stroke: UIStroke,
}

export type ConfirmShowOptions = {
	Title: string,
	Message: string,
	DetailText: string?,
	HeaderStyle: ("Red" | "Green" | "Gold")?,
	ConfirmText: string?,
	CancelText: string?,
	ConfirmStyle: UITheme.ButtonStyleName?,
	CancelStyle: UITheme.ButtonStyleName?,
	OnConfirm: () -> (),
	OnCancel: (() -> ())?,
}

export type ConfirmDialogHandle = {
	Modal: ModalHandle,
	Open: (self: ConfirmDialogHandle, opts: ConfirmShowOptions) -> (),
	Close: (self: ConfirmDialogHandle, triggerCancel: boolean?) -> (),
	IsOpen: (self: ConfirmDialogHandle) -> boolean,
}

export type CandyTopUpPackOption = {
	Key: string,
	Icon: string,
	DisplayName: string,
	CandyAmount: number,
	PriceRobux: number,
	BadgeText: string?,
	AccentColor: Color3,
	IsRecommended: boolean,
}

export type CandyTopUpShowOptions = {
	ItemIcon: string,
	ItemName: string,
	ActionVerb: string?,
	RequiredCandies: number,
	CurrentCandies: number,
	Packs: { CandyTopUpPackOption },
	OnSelectPack: (packKey: string) -> (),
	OnCancel: (() -> ())?,
}

export type CandyTopUpDialogHandle = {
	Modal: ModalHandle,
	Open: (self: CandyTopUpDialogHandle, opts: CandyTopUpShowOptions) -> (),
	Close: (self: CandyTopUpDialogHandle, triggerCancel: boolean?) -> (),
	IsOpen: (self: CandyTopUpDialogHandle) -> boolean,
	RefreshPrices: (self: CandyTopUpDialogHandle, priceResolver: (packKey: string) -> number) -> (),
}

local function darkenColor(color: Color3, factor: number): Color3
	return Color3.new(
		math.clamp(color.R * factor, 0, 1),
		math.clamp(color.G * factor, 0, 1),
		math.clamp(color.B * factor, 0, 1)
	)
end

local function lightenColor(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), math.clamp(amount, 0, 1))
end

function UIComponents.ApplyCorner(parent: GuiObject, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

function UIComponents.ApplyStroke(
	parent: GuiObject,
	color: Color3?,
	thickness: number?,
	mode: Enum.ApplyStrokeMode?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or UITheme.Colors.Outline
	stroke.Thickness = thickness or UITheme.Strokes.Medium
	stroke.ApplyStrokeMode = mode or Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function UIComponents.ApplyTextStroke(
	label: TextLabel | TextButton,
	thickness: number?,
	color: Color3?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or UITheme.Colors.Outline
	stroke.Thickness = thickness or UITheme.Strokes.Text
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = label
	return stroke
end

function UIComponents.ApplyGloss(parent: GuiObject, baseColor: Color3): UIGradient
	local existing = parent:FindFirstChildOfClass("UIGradient")
	if existing then
		existing:Destroy()
	end
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, lightenColor(baseColor, 0.16)),
		ColorSequenceKeypoint.new(0.45, baseColor),
		ColorSequenceKeypoint.new(1, darkenColor(baseColor, 0.88)),
	})
	grad.Parent = parent
	return grad
end

function UIComponents.CreateKeyCap(
	parent: GuiObject,
	keyText: string,
	position: UDim2?,
	anchorPoint: Vector2?
): TextLabel
	local cap = Instance.new("TextLabel")
	cap.Name = "KeyCap"
	cap.AutomaticSize = Enum.AutomaticSize.X
	cap.Size = UDim2.fromOffset(22, 20)
	cap.AnchorPoint = anchorPoint or Vector2.new(0, 0.5)
	cap.Position = position or UDim2.new(0, 8, 0.5, 0)
	cap.BackgroundColor3 = UITheme.Colors.CardCream
	cap.Font = UITheme.Fonts.Display
	cap.TextColor3 = UITheme.Colors.TextDark
	cap.TextSize = 12
	cap.Text = keyText
	cap.ZIndex = (parent.ZIndex or 1) + 2
	cap.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 5)
	pad.PaddingRight = UDim.new(0, 5)
	pad.Parent = cap

	UIComponents.ApplyCorner(cap, 6)
	UIComponents.ApplyStroke(cap, UITheme.Colors.Outline, 1.8)

	local function refreshCapVisibility()
		if cap.Parent then
			cap.Visible = not ResponsiveUI.HideKeyHints()
		end
	end
	refreshCapVisibility()
	ResponsiveUI.OnViewportChanged(refreshCapVisibility)
	return cap
end

function UIComponents.CreateButton(opts: ButtonOptions): TactileButton
	local styleName: UITheme.ButtonStyleName = opts.Style or "Green"
	local stylesMap = UITheme.ButtonStyles :: any
	local palette: UITheme.ButtonColorPair = stylesMap[styleName] or stylesMap.Green
	local topColor = opts.CustomTopColor or palette.Top
	local bottomColor = opts.CustomBottomColor or palette.Bottom
	local textColor = opts.TextColor or palette.TextColor or UITheme.Colors.TextLight
	local cornerRadius = opts.CornerRadius or UITheme.Radii.Button
	local lip = opts.LipHeight or 4

	local container = Instance.new("Frame")
	container.Name = opts.Name or "TactileButton"
	container.Size = opts.Size
	container.Position = opts.Position or UDim2.new()
	container.AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0)
	container.BackgroundTransparency = 1
	container.LayoutOrder = opts.LayoutOrder or 0
	if opts.ZIndex then
		container.ZIndex = opts.ZIndex
	end
	container.Parent = opts.Parent

	local shadow = Instance.new("Frame")
	shadow.Name = "Lip"
	shadow.Size = UDim2.new(1, 0, 1, -lip)
	shadow.Position = UDim2.fromOffset(0, lip)
	shadow.BackgroundColor3 = bottomColor
	shadow.ZIndex = container.ZIndex
	shadow.Parent = container
	UIComponents.ApplyCorner(shadow, cornerRadius)
	UIComponents.ApplyStroke(shadow, UITheme.Colors.Outline, UITheme.Strokes.Medium)

	local btn = Instance.new("TextButton")
	btn.Name = "Face"
	btn.Size = UDim2.new(1, 0, 1, -lip)
	btn.Position = UDim2.fromOffset(0, 0)
	btn.BackgroundColor3 = topColor
	btn.AutoButtonColor = false
	btn.Font = UITheme.Fonts.Display
	btn.TextColor3 = textColor
	btn.TextSize = opts.TextSize or 16
	btn.Text = opts.Text
	btn.ZIndex = container.ZIndex + 1
	btn.Parent = container
	UIComponents.ApplyCorner(btn, cornerRadius)
	local stroke = UIComponents.ApplyStroke(btn, UITheme.Colors.Outline, UITheme.Strokes.Medium)
	UIComponents.ApplyGloss(btn, Color3.fromRGB(255, 255, 255))

	local textStroke: UIStroke? = nil
	if styleName ~= "Cream" then
		textStroke = UIComponents.ApplyTextStroke(btn, 1.6, UITheme.Colors.Outline)
	end

	local keyCap: TextLabel? = nil
	if opts.KeyHint and opts.KeyHint ~= "" then
		keyCap = UIComponents.CreateKeyCap(btn, opts.KeyHint)
	end

	-- Tactile hover & press feedback
	local isPressed = false
	btn.MouseEnter:Connect(function()
		if not isPressed and not ResponsiveUI.IsTouchMode() then
			emitUISound("UIHover")
			TweenService:Create(btn, UITheme.Tweens.Quick, { Position = UDim2.fromOffset(0, -1) }):Play()
		end
	end)
	btn.MouseLeave:Connect(function()
		isPressed = false
		TweenService:Create(btn, UITheme.Tweens.Quick, { Position = UDim2.fromOffset(0, 0) }):Play()
	end)
	btn.MouseButton1Down:Connect(function()
		isPressed = true
		emitUISound("UIClick")
		TweenService:Create(btn, UITheme.Tweens.Press, { Position = UDim2.fromOffset(0, math.max(1, lip - 1)) }):Play()
	end)
	btn.MouseButton1Up:Connect(function()
		isPressed = false
		TweenService:Create(btn, UITheme.Tweens.Quick, { Position = UDim2.fromOffset(0, 0) }):Play()
	end)

	local handle: TactileButton = {
		Container = container,
		Shadow = shadow,
		Button = btn,
		Stroke = stroke,
		KeyCap = keyCap,
		SetStyle = function(_self: TactileButton, newStyle: UITheme.ButtonStyleName)
			local p: UITheme.ButtonColorPair = stylesMap[newStyle] or stylesMap.Green
			btn.BackgroundColor3 = p.Top
			shadow.BackgroundColor3 = p.Bottom
			btn.TextColor3 = p.TextColor or UITheme.Colors.TextLight
			if textStroke then
				textStroke.Enabled = (newStyle ~= "Cream")
			end
		end,
		SetCustomColors = function(_self: TactileButton, top: Color3, bottom: Color3, customText: Color3?)
			btn.BackgroundColor3 = top
			shadow.BackgroundColor3 = bottom
			if customText then
				btn.TextColor3 = customText
			end
		end,
		SetText = function(_self: TactileButton, text: string)
			btn.Text = text
		end,
	}

	return handle
end

function UIComponents.CreateModal(opts: ModalOptions): ModalHandle
	local showBackdrop = if opts.ShowBackdrop == nil then true else opts.ShowBackdrop
	local showClose = if opts.ShowCloseButton == nil then true else opts.ShowCloseButton
	local headerStyle: "Red" | "Green" | "Gold" = opts.HeaderStyle or "Red"

	local backdrop = Instance.new("TextButton")
	backdrop.Name = opts.Name .. "_Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = UITheme.Colors.Backdrop
	backdrop.BackgroundTransparency = if showBackdrop then 0.48 else 1
	backdrop.BorderSizePixel = 0
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Visible = false
	backdrop.Active = showBackdrop
	backdrop.Parent = opts.Parent

	local window = Instance.new("Frame")
	window.Name = opts.Name
	window.Size = opts.Size
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = opts.Position or UDim2.fromScale(0.5, 0.5)
	window.BackgroundColor3 = UITheme.Colors.PanelBg
	window.Parent = backdrop
	UIComponents.ApplyCorner(window, UITheme.Radii.Modal)
	local windowStroke = UIComponents.ApplyStroke(window, UITheme.Colors.Gold, 3.5)

	-- Outer dark cocoa rim around the gold border via a subtle backing frame
	local outerRim = Instance.new("Frame")
	outerRim.Name = "OuterRim"
	outerRim.Size = UDim2.new(1, 10, 1, 10)
	outerRim.AnchorPoint = Vector2.new(0.5, 0.5)
	outerRim.Position = UDim2.fromScale(0.5, 0.5)
	outerRim.BackgroundTransparency = 1
	outerRim.ZIndex = 0
	outerRim.Parent = window
	UIComponents.ApplyCorner(outerRim, UITheme.Radii.Modal + 3)
	UIComponents.ApplyStroke(outerRim, UITheme.Colors.Outline, 3)

	local function computeModalBaseScale(): number
		local designW = opts.Size.X.Offset
		local designH = opts.Size.Y.Offset
		if designW <= 0 or designH <= 0 then
			return 1
		end
		-- Account for overhanging header ribbon (-16 top) and close X button (+10 right, -20 top)
		return ResponsiveUI.GetModalScale(designW + 28, designH + 44, 20, 24)
	end

	local scale = Instance.new("UIScale")
	scale.Scale = computeModalBaseScale()
	scale.Parent = window

	-- Raised Festive Header Ribbon
	local headerBanner = Instance.new("Frame")
	headerBanner.Name = "HeaderRibbon"
	headerBanner.Size = UDim2.new(1, -28, 0, 48)
	headerBanner.AnchorPoint = Vector2.new(0.5, 0)
	headerBanner.Position = UDim2.new(0.5, 0, 0, -16)
	headerBanner.BackgroundColor3 = UITheme.Colors.HeaderRed
	headerBanner.ZIndex = 4
	headerBanner.Parent = window
	UIComponents.ApplyCorner(headerBanner, 14)
	UIComponents.ApplyStroke(headerBanner, UITheme.Colors.Outline, 3)
	UIComponents.ApplyGloss(headerBanner, Color3.fromRGB(255, 255, 255))

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.Size = UDim2.new(1, -48, 1, 0)
	headerTitle.Position = UDim2.fromOffset(16, 0)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = UITheme.Fonts.Display
	headerTitle.TextColor3 = UITheme.Colors.TextLight
	headerTitle.TextSize = 24
	headerTitle.Text = opts.Title
	headerTitle.ZIndex = 5
	headerTitle.Parent = headerBanner
	UIComponents.ApplyTextStroke(headerTitle, 2.2, UITheme.Colors.Outline)

	-- Inner Content Region
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.new(1, -24, 1, -48)
	content.Position = UDim2.fromOffset(12, 38)
	content.BackgroundTransparency = 1
	content.ZIndex = 2
	content.Parent = window

	-- Optional circular red X button tucked on top-right corner
	local closeButton: TextButton? = nil
	if showClose then
		local xBtn = UIComponents.CreateButton({
			Name = "CloseButton",
			Text = "✕",
			Size = UDim2.fromOffset(40, 42),
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, 10, 0, -20),
			Style = "Red",
			TextSize = 20,
			CornerRadius = 14,
			LipHeight = 4,
			ZIndex = 8,
			Parent = window,
		})
		closeButton = xBtn.Button
	end

	local function applyHeaderStyle(style: "Red" | "Green" | "Gold")
		if style == "Green" then
			headerBanner.BackgroundColor3 = UITheme.Colors.HeaderGreen
			windowStroke.Color = UITheme.Colors.NiceGreen
		elseif style == "Gold" then
			headerBanner.BackgroundColor3 = UITheme.Colors.Gold
			windowStroke.Color = UITheme.Colors.Gold
		else
			headerBanner.BackgroundColor3 = UITheme.Colors.HeaderRed
			windowStroke.Color = UITheme.Colors.Gold
		end
	end
	applyHeaderStyle(headerStyle)

	local isOpenState = false

	ResponsiveUI.OnViewportChanged(function()
		if window.Parent and isOpenState then
			scale.Scale = computeModalBaseScale()
		end
	end)

	local handle: ModalHandle = {
		Backdrop = backdrop,
		Window = window,
		HeaderBanner = headerBanner,
		HeaderTitle = headerTitle,
		Content = content,
		CloseButton = closeButton,
		WindowStroke = windowStroke,
		Scale = scale,
		SetHeaderStyle = function(_self: ModalHandle, style: "Red" | "Green" | "Gold")
			applyHeaderStyle(style)
		end,
		Open = function(_self: ModalHandle)
			if not isOpenState then
				emitUISound("ModalOpen")
			end
			isOpenState = true
			backdrop.Visible = true
			local targetScale = computeModalBaseScale()
			scale.Scale = targetScale * 0.86
			TweenService:Create(scale, UITheme.Tweens.PopIn, { Scale = targetScale }):Play()
		end,
		Close = function(_self: ModalHandle)
			if not isOpenState and not backdrop.Visible then
				return
			end
			emitUISound("ModalClose")
			isOpenState = false
			local targetScale = computeModalBaseScale()
			local tween = TweenService:Create(scale, UITheme.Tweens.PopOut, { Scale = targetScale * 0.90 })
			tween:Play()
			task.delay(0.14, function()
				if not isOpenState and backdrop.Parent then
					backdrop.Visible = false
				end
			end)
		end,
		IsOpen = function(_self: ModalHandle): boolean
			return isOpenState
		end,
	}

	if opts.CloseOnBackdropClick then
		backdrop.Activated:Connect(function()
			handle:Close()
		end)
	end

	return handle
end

function UIComponents.CreatePill(opts: PillOptions): PillHandle
	local frame = Instance.new("Frame")
	frame.Name = opts.Name or "HudPill"
	frame.Size = opts.Size
	frame.Position = opts.Position or UDim2.new()
	frame.AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0)
	frame.BackgroundColor3 = opts.BgColor or UITheme.Colors.PanelBg
	frame.LayoutOrder = opts.LayoutOrder or 0
	frame.Parent = opts.Parent
	UIComponents.ApplyCorner(frame, opts.CornerRadius or 12)
	local stroke = UIComponents.ApplyStroke(frame, opts.StrokeColor or UITheme.Colors.Outline, 2.5)
	UIComponents.ApplyGloss(frame, Color3.fromRGB(255, 255, 255))

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.new(1, -16, 1, 0)
	label.Position = UDim2.fromOffset(8, 0)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Fonts.Display
	label.TextColor3 = opts.TextColor or UITheme.Colors.TextLight
	label.TextSize = opts.TextSize or 17
	label.Text = opts.Text
	label.Parent = frame
	UIComponents.ApplyTextStroke(label, 1.6, UITheme.Colors.Outline)

	return {
		Frame = frame,
		Label = label,
		Stroke = stroke,
	}
end

function UIComponents.CreateProgressBar(opts: ProgressBarOptions): ProgressBarHandle
	local container = Instance.new("Frame")
	container.Name = opts.Name or "ProgressBar"
	container.Size = opts.Size
	container.Position = opts.Position or UDim2.new()
	container.AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0)
	container.BackgroundColor3 = opts.BgColor or UITheme.Colors.PanelDark
	container.ClipsDescendants = true
	container.Parent = opts.Parent
	UIComponents.ApplyCorner(container, 10)
	local stroke = UIComponents.ApplyStroke(container, UITheme.Colors.Outline, 2.5)

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = opts.FillColor or UITheme.Colors.NiceGreen
	fill.BorderSizePixel = 0
	fill.Parent = container
	UIComponents.ApplyCorner(fill, 8)
	UIComponents.ApplyGloss(fill, Color3.fromRGB(255, 255, 255))

	local label = Instance.new("TextLabel")
	label.Name = "ValueLabel"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Fonts.Display
	label.TextColor3 = UITheme.Colors.TextLight
	label.TextSize = opts.TextSize or 13
	label.Text = opts.Text or ""
	label.ZIndex = 2
	label.Parent = container
	UIComponents.ApplyTextStroke(label, 1.5, UITheme.Colors.Outline)

	return {
		Container = container,
		Fill = fill,
		Label = label,
		Stroke = stroke,
	}
end

function UIComponents.CreateConfirmDialog(parent: Instance): ConfirmDialogHandle
	local modal = UIComponents.CreateModal({
		Name = "ConfirmActionModal",
		Title = "⚠️ CONFIRM ACTION",
		Size = UDim2.fromOffset(436, 256),
		HeaderStyle = "Gold",
		ShowBackdrop = true,
		ShowCloseButton = true,
		CloseOnBackdropClick = false,
		Parent = parent,
	})

	local messageLabel = Instance.new("TextLabel")
	messageLabel.Name = "MessageLabel"
	messageLabel.Size = UDim2.new(1, -16, 0, 74)
	messageLabel.Position = UDim2.fromOffset(8, 6)
	messageLabel.BackgroundTransparency = 1
	messageLabel.Font = UITheme.Fonts.Body
	messageLabel.TextColor3 = UITheme.Colors.TextCream
	messageLabel.TextSize = 15
	messageLabel.TextWrapped = true
	messageLabel.TextYAlignment = Enum.TextYAlignment.Center
	messageLabel.Text = ""
	messageLabel.Parent = modal.Content

	local detailFrame = Instance.new("Frame")
	detailFrame.Name = "DetailPill"
	detailFrame.Size = UDim2.new(1, -16, 0, 46)
	detailFrame.Position = UDim2.fromOffset(8, 86)
	detailFrame.BackgroundColor3 = UITheme.Colors.PanelDark
	detailFrame.Visible = false
	detailFrame.Parent = modal.Content
	UIComponents.ApplyCorner(detailFrame, 12)
	UIComponents.ApplyStroke(detailFrame, UITheme.Colors.Gold, 2)

	local detailLabel = Instance.new("TextLabel")
	detailLabel.Name = "DetailLabel"
	detailLabel.Size = UDim2.new(1, -16, 1, -6)
	detailLabel.Position = UDim2.fromOffset(8, 3)
	detailLabel.BackgroundTransparency = 1
	detailLabel.Font = UITheme.Fonts.Display
	detailLabel.TextColor3 = UITheme.Colors.GoldLight
	detailLabel.TextSize = 14
	detailLabel.TextWrapped = true
	detailLabel.Text = ""
	detailLabel.Parent = detailFrame
	UIComponents.ApplyTextStroke(detailLabel, 1.4, UITheme.Colors.Outline)

	local cancelBtn = UIComponents.CreateButton({
		Name = "CancelConfirmBtn",
		Text = "Cancel",
		Size = UDim2.new(0.47, 0, 0, 46),
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -6),
		Style = "Slate",
		TextSize = 16,
		LipHeight = 4,
		Parent = modal.Content,
	})

	local confirmBtn = UIComponents.CreateButton({
		Name = "ConfirmActionBtn",
		Text = "Confirm",
		Size = UDim2.new(0.47, 0, 0, 46),
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -8, 1, -6),
		Style = "Green",
		TextSize = 16,
		LipHeight = 4,
		Parent = modal.Content,
	})

	local activeOnConfirm: (() -> ())? = nil
	local activeOnCancel: (() -> ())? = nil

	local handle: ConfirmDialogHandle

	local function dismiss(triggerCancel: boolean?)
		local cancelCb = activeOnCancel
		activeOnConfirm = nil
		activeOnCancel = nil
		modal:Close()
		if triggerCancel and cancelCb then
			cancelCb()
		end
	end

	cancelBtn.Button.Activated:Connect(function()
		dismiss(true)
	end)

	if modal.CloseButton then
		modal.CloseButton.Activated:Connect(function()
			dismiss(true)
		end)
	end

	modal.Backdrop.Activated:Connect(function()
		dismiss(true)
	end)

	confirmBtn.Button.Activated:Connect(function()
		local confirmCb = activeOnConfirm
		activeOnConfirm = nil
		activeOnCancel = nil
		modal:Close()
		if confirmCb then
			confirmCb()
		end
	end)

	handle = {
		Modal = modal,
		Open = function(_self: ConfirmDialogHandle, opts: ConfirmShowOptions)
			activeOnConfirm = opts.OnConfirm
			activeOnCancel = opts.OnCancel

			modal:SetHeaderStyle(opts.HeaderStyle or "Gold")
			modal.HeaderTitle.Text = opts.Title
			messageLabel.Text = opts.Message

			local hasDetail = (opts.DetailText ~= nil and opts.DetailText ~= "")
			detailFrame.Visible = hasDetail
			if hasDetail then
				detailLabel.Text = opts.DetailText :: string
				messageLabel.Size = UDim2.new(1, -16, 0, 74)
			else
				detailLabel.Text = ""
				messageLabel.Size = UDim2.new(1, -16, 0, 122)
			end

			confirmBtn:SetText(opts.ConfirmText or "Confirm")
			confirmBtn:SetStyle(opts.ConfirmStyle or "Green")
			cancelBtn:SetText(opts.CancelText or "Cancel")
			cancelBtn:SetStyle(opts.CancelStyle or "Slate")

			modal:Open()
		end,
		Close = function(_self: ConfirmDialogHandle, triggerCancel: boolean?)
			dismiss(triggerCancel)
		end,
		IsOpen = function(_self: ConfirmDialogHandle): boolean
			return modal:IsOpen()
		end,
	}

	return handle
end

local function formatWithCommas(value: number): string
	local rounded = math.floor(math.max(0, value))
	local formatted = tostring(rounded)
	while true do
		local nextStr, count = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
		formatted = nextStr
		if count == 0 then
			break
		end
	end
	return formatted
end

function UIComponents.CreateCandyTopUpDialog(parent: Instance): CandyTopUpDialogHandle
	local modal = UIComponents.CreateModal({
		Name = "CandyTopUpModal",
		Title = "🍬 NOT ENOUGH CANDIES!",
		Size = UDim2.fromOffset(530, 412),
		HeaderStyle = "Red",
		ShowBackdrop = true,
		ShowCloseButton = true,
		CloseOnBackdropClick = false,
		Parent = parent,
	})

	local summaryLabel = Instance.new("TextLabel")
	summaryLabel.Name = "SummaryLabel"
	summaryLabel.Size = UDim2.new(1, -16, 0, 36)
	summaryLabel.Position = UDim2.fromOffset(8, 4)
	summaryLabel.BackgroundTransparency = 1
	summaryLabel.Font = UITheme.Fonts.Body
	summaryLabel.TextColor3 = UITheme.Colors.TextCream
	summaryLabel.TextSize = 14
	summaryLabel.TextWrapped = true
	summaryLabel.TextYAlignment = Enum.TextYAlignment.Center
	summaryLabel.Text = ""
	summaryLabel.Parent = modal.Content

	local detailFrame = Instance.new("Frame")
	detailFrame.Name = "BalanceDetailPill"
	detailFrame.Size = UDim2.new(1, -16, 0, 32)
	detailFrame.Position = UDim2.fromOffset(8, 44)
	detailFrame.BackgroundColor3 = UITheme.Colors.PanelDark
	detailFrame.Parent = modal.Content
	UIComponents.ApplyCorner(detailFrame, 10)
	UIComponents.ApplyStroke(detailFrame, UITheme.Colors.Gold, 2)

	local detailLabel = Instance.new("TextLabel")
	detailLabel.Name = "DetailLabel"
	detailLabel.Size = UDim2.new(1, -16, 1, 0)
	detailLabel.Position = UDim2.fromOffset(8, 0)
	detailLabel.BackgroundTransparency = 1
	detailLabel.Font = UITheme.Fonts.Display
	detailLabel.TextColor3 = UITheme.Colors.GoldLight
	detailLabel.TextSize = 13
	detailLabel.Text = ""
	detailLabel.Parent = detailFrame
	UIComponents.ApplyTextStroke(detailLabel, 1.4, UITheme.Colors.Outline)

	local subheading = Instance.new("TextLabel")
	subheading.Name = "Subheading"
	subheading.Size = UDim2.new(1, -16, 0, 20)
	subheading.Position = UDim2.fromOffset(8, 82)
	subheading.BackgroundTransparency = 1
	subheading.Font = UITheme.Fonts.Display
	subheading.TextColor3 = UITheme.Colors.NiceGreen
	subheading.TextSize = 13
	subheading.TextXAlignment = Enum.TextXAlignment.Left
	subheading.Text = "💎 Top up Candy Canes with Robux:"
	subheading.Parent = modal.Content
	UIComponents.ApplyTextStroke(subheading, 1.2, UITheme.Colors.Outline)

	local packsGrid = Instance.new("Frame")
	packsGrid.Name = "PacksGrid"
	packsGrid.Size = UDim2.new(1, -16, 0, 202)
	packsGrid.Position = UDim2.fromOffset(8, 108)
	packsGrid.BackgroundTransparency = 1
	packsGrid.ClipsDescendants = false
	packsGrid.Parent = modal.Content

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -5, 0, 95)
	gridLayout.CellPadding = UDim2.fromOffset(10, 12)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = packsGrid

	local cancelBtn = UIComponents.CreateButton({
		Name = "CancelTopUpBtn",
		Text = "Not Now",
		Size = UDim2.fromOffset(172, 38),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Style = "Slate",
		TextSize = 15,
		LipHeight = 3,
		Parent = modal.Content,
	})

	local activeOnSelectPack: ((packKey: string) -> ())? = nil
	local activeOnCancel: (() -> ())? = nil
	local packButtons: { [string]: TactileButton } = {}

	local function clearPackCards()
		table.clear(packButtons)
		for _, child in ipairs(packsGrid:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function dismiss(triggerCancel: boolean?)
		local cancelCb = activeOnCancel
		activeOnSelectPack = nil
		activeOnCancel = nil
		modal:Close()
		if triggerCancel and cancelCb then
			cancelCb()
		end
	end

	cancelBtn.Button.Activated:Connect(function()
		dismiss(true)
	end)

	if modal.CloseButton then
		modal.CloseButton.Activated:Connect(function()
			dismiss(true)
		end)
	end

	modal.Backdrop.Activated:Connect(function()
		dismiss(true)
	end)

	local handle: CandyTopUpDialogHandle = {
		Modal = modal,
		Open = function(_self: CandyTopUpDialogHandle, opts: CandyTopUpShowOptions)
			activeOnSelectPack = opts.OnSelectPack
			activeOnCancel = opts.OnCancel

			local shortfall = math.max(1, opts.RequiredCandies - opts.CurrentCandies)
			local verb = opts.ActionVerb or "buy"
			summaryLabel.Text = string.format(
				"You need %s more 🍬 to %s %s %s!",
				formatWithCommas(shortfall),
				verb,
				opts.ItemIcon,
				opts.ItemName
			)
			detailLabel.Text = string.format(
				"🍬 Have: %s   •   Cost: %s   •   Short: %s",
				formatWithCommas(opts.CurrentCandies),
				formatWithCommas(opts.RequiredCandies),
				formatWithCommas(shortfall)
			)

			clearPackCards()

			for index, pack in ipairs(opts.Packs) do
				local card = Instance.new("Frame")
				card.Name = "CandyPackCard_" .. pack.Key
				card.LayoutOrder = index
				card.BackgroundColor3 = if pack.IsRecommended
					then Color3.fromRGB(255, 250, 224)
					else UITheme.Colors.CardCream
				card.ZIndex = 3
				card.Parent = packsGrid
				UIComponents.ApplyCorner(card, 12)
				UIComponents.ApplyStroke(
					card,
					if pack.IsRecommended then UITheme.Colors.Gold else UITheme.Colors.Outline,
					if pack.IsRecommended then 3 else 2
				)

				local iconBox = Instance.new("Frame")
				iconBox.Size = UDim2.fromOffset(38, 38)
				iconBox.Position = UDim2.fromOffset(8, 8)
				iconBox.BackgroundColor3 = UITheme.Colors.PanelBg
				iconBox.ZIndex = 4
				iconBox.Parent = card
				UIComponents.ApplyCorner(iconBox, 9)
				UIComponents.ApplyStroke(iconBox, pack.AccentColor, 2)

				local iconLbl = Instance.new("TextLabel")
				iconLbl.Size = UDim2.fromScale(1, 1)
				iconLbl.BackgroundTransparency = 1
				iconLbl.Font = UITheme.Fonts.Display
				iconLbl.TextSize = 22
				iconLbl.Text = pack.Icon
				iconLbl.ZIndex = 5
				iconLbl.Parent = iconBox

				local amountLbl = Instance.new("TextLabel")
				amountLbl.Size = UDim2.new(1, -58, 0, 22)
				amountLbl.Position = UDim2.fromOffset(52, 7)
				amountLbl.BackgroundTransparency = 1
				amountLbl.Font = UITheme.Fonts.Display
				amountLbl.TextColor3 = UITheme.Colors.TextDark
				amountLbl.TextSize = 17
				amountLbl.TextXAlignment = Enum.TextXAlignment.Left
				amountLbl.TextTruncate = Enum.TextTruncate.AtEnd
				amountLbl.Text = string.format("+%s 🍬", formatWithCommas(pack.CandyAmount))
				amountLbl.ZIndex = 4
				amountLbl.Parent = card

				local subLbl = Instance.new("TextLabel")
				subLbl.Size = UDim2.new(1, -58, 0, 16)
				subLbl.Position = UDim2.fromOffset(52, 29)
				subLbl.BackgroundTransparency = 1
				subLbl.Font = UITheme.Fonts.Body
				subLbl.TextColor3 = UITheme.Colors.TextMutedDark
				subLbl.TextSize = 11
				subLbl.TextXAlignment = Enum.TextXAlignment.Left
				subLbl.TextTruncate = Enum.TextTruncate.AtEnd
				subLbl.Text = if pack.IsRecommended and pack.BadgeText
					then pack.BadgeText
					else pack.DisplayName
				subLbl.ZIndex = 4
				subLbl.Parent = card

				local cornerBadgeText = if pack.IsRecommended then "⭐ BEST FIT" else pack.BadgeText
				if cornerBadgeText and cornerBadgeText ~= "" then
					local badge = Instance.new("TextLabel")
					badge.Name = "CornerBadge"
					badge.AutomaticSize = Enum.AutomaticSize.X
					badge.Size = UDim2.fromOffset(20, 18)
					badge.AnchorPoint = Vector2.new(1, 0)
					badge.Position = UDim2.new(1, -6, 0, -8)
					badge.BackgroundColor3 = if pack.IsRecommended then UITheme.Colors.HeaderGreen else UITheme.Colors.Gold
					badge.Font = UITheme.Fonts.Display
					badge.TextColor3 = if pack.IsRecommended then UITheme.Colors.TextLight else UITheme.Colors.TextDark
					badge.TextSize = 10
					badge.Text = cornerBadgeText
					badge.ZIndex = 7
					badge.Parent = card
					UIComponents.ApplyCorner(badge, 6)
					UIComponents.ApplyStroke(badge, UITheme.Colors.Outline, 1.5)
					local bPad = Instance.new("UIPadding")
					bPad.PaddingLeft = UDim.new(0, 6)
					bPad.PaddingRight = UDim.new(0, 6)
					bPad.Parent = badge
				end

				local packKey = pack.Key
				local buyBtn = UIComponents.CreateButton({
					Name = "BuyPackBtn",
					Text = string.format("💎 %d R$", pack.PriceRobux),
					Size = UDim2.new(1, -16, 0, 34),
					AnchorPoint = Vector2.new(0.5, 1),
					Position = UDim2.new(0.5, 0, 1, -6),
					Style = if pack.IsRecommended then "Green" else "Gold",
					TextSize = 14,
					LipHeight = 3,
					ZIndex = 5,
					Parent = card,
				})
				packButtons[packKey] = buyBtn
				buyBtn.Button.Activated:Connect(function()
					if activeOnSelectPack then
						activeOnSelectPack(packKey)
					end
				end)
			end

			if not modal:IsOpen() then
				modal:Open()
			end
		end,
		Close = function(_self: CandyTopUpDialogHandle, triggerCancel: boolean?)
			dismiss(triggerCancel)
		end,
		IsOpen = function(_self: CandyTopUpDialogHandle): boolean
			return modal:IsOpen()
		end,
		RefreshPrices = function(_self: CandyTopUpDialogHandle, priceResolver: (packKey: string) -> number)
			for packKey, btn in pairs(packButtons) do
				if btn and btn.Button.Parent then
					btn:SetText(string.format("💎 %d R$", priceResolver(packKey)))
				end
			end
		end,
	}

	return handle
end

return UIComponents
