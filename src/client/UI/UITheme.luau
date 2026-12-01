--!strict
--[[
	UITheme.luau
	Centralized Festive North Pole Roblox Game UI design tokens:
	colors, chunky button styles, fonts, corner radii, strokes, and tween presets.
]]

export type ButtonColorPair = {
	Top: Color3,
	Bottom: Color3,
	TextColor: Color3?,
}

export type ButtonStyleName = "Green" | "Red" | "Gold" | "Blue" | "Slate" | "Purple" | "Pine" | "Cream"

local UITheme = {}

UITheme.Colors = {
	-- Core festive surfaces
	PanelBg = Color3.fromRGB(24, 52, 42),
	PanelBgLight = Color3.fromRGB(34, 68, 56),
	PanelDark = Color3.fromRGB(15, 34, 28),
	CardCream = Color3.fromRGB(255, 246, 230),
	CardCreamAlt = Color3.fromRGB(244, 232, 208),
	CardCreamBorder = Color3.fromRGB(218, 194, 156),

	-- Festive accents
	HeaderRed = Color3.fromRGB(214, 46, 58),
	HeaderRedDark = Color3.fromRGB(152, 24, 36),
	HeaderGreen = Color3.fromRGB(46, 174, 96),
	HeaderGreenDark = Color3.fromRGB(26, 118, 62),
	Gold = Color3.fromRGB(255, 204, 68),
	GoldLight = Color3.fromRGB(255, 232, 138),
	GoldDark = Color3.fromRGB(194, 132, 20),

	-- Outlines & backdrops
	Outline = Color3.fromRGB(34, 18, 12),
	OutlineSoft = Color3.fromRGB(58, 36, 26),
	Backdrop = Color3.fromRGB(10, 16, 20),

	-- Text colors
	TextLight = Color3.fromRGB(255, 255, 255),
	TextCream = Color3.fromRGB(255, 245, 222),
	TextDark = Color3.fromRGB(44, 24, 16),
	TextMuted = Color3.fromRGB(186, 214, 200),
	TextMutedDark = Color3.fromRGB(116, 92, 74),

	-- Semantic status
	NiceGreen = Color3.fromRGB(72, 224, 126),
	NaughtyRed = Color3.fromRGB(245, 78, 86),
	WarnAmber = Color3.fromRGB(255, 184, 58),
	RobuxGreen = Color3.fromRGB(42, 188, 108),
	IceCyan = Color3.fromRGB(108, 228, 255),
}

UITheme.ButtonStyles = {
	Green = {
		Top = Color3.fromRGB(56, 196, 106),
		Bottom = Color3.fromRGB(32, 136, 70),
		TextColor = Color3.fromRGB(255, 255, 255),
	},
	Red = {
		Top = Color3.fromRGB(224, 58, 70),
		Bottom = Color3.fromRGB(154, 28, 38),
		TextColor = Color3.fromRGB(255, 255, 255),
	},
	Gold = {
		Top = Color3.fromRGB(248, 182, 42),
		Bottom = Color3.fromRGB(184, 120, 16),
		TextColor = Color3.fromRGB(255, 255, 255),
	},
	Blue = {
		Top = Color3.fromRGB(56, 152, 232),
		Bottom = Color3.fromRGB(30, 100, 172),
		TextColor = Color3.fromRGB(255, 255, 255),
	},
	Slate = {
		Top = Color3.fromRGB(84, 104, 114),
		Bottom = Color3.fromRGB(52, 66, 74),
		TextColor = Color3.fromRGB(240, 246, 250),
	},
	Purple = {
		Top = Color3.fromRGB(142, 86, 214),
		Bottom = Color3.fromRGB(94, 50, 156),
		TextColor = Color3.fromRGB(255, 255, 255),
	},
	Pine = {
		Top = Color3.fromRGB(38, 82, 66),
		Bottom = Color3.fromRGB(22, 50, 40),
		TextColor = Color3.fromRGB(235, 248, 240),
	},
	Cream = {
		Top = Color3.fromRGB(255, 246, 230),
		Bottom = Color3.fromRGB(224, 204, 174),
		TextColor = Color3.fromRGB(44, 24, 16),
	},
} :: { [ButtonStyleName]: ButtonColorPair }

UITheme.Fonts = {
	Display = Enum.Font.FredokaOne,
	Body = Enum.Font.GothamBold,
	BodyMedium = Enum.Font.GothamMedium,
}

UITheme.Radii = {
	Modal = 18,
	Card = 12,
	Button = 10,
	Small = 8,
	Pill = 999,
}

UITheme.Strokes = {
	Thick = 3,
	Medium = 2,
	Thin = 1.5,
	Text = 1.8,
}

UITheme.Tweens = {
	PopIn = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
	PopOut = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
	Quick = TweenInfo.new(0.10, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Press = TweenInfo.new(0.06, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	FadeFast = TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	FadeMedium = TweenInfo.new(0.38, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
	TallyPop = TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
}

return UITheme
