--!strict
--[[
	ScreenTransition.luau
	Shared client-side full-screen transition curtain (DisplayOrder = 45) used for
	smooth crossfades between gameplay, end-of-game cutscenes, the End-of-Round Tally Modal,
	and returning to the North Pole Lobby.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UITheme = require(script.Parent:WaitForChild("UITheme"))

export type CrossFadeOptions = {
	Color: Color3?,
	FadeInDuration: number?,
	HoldDuration: number?,
	FadeOutDuration: number?,
	Subtitle: string?,
	OnCovered: (() -> ())?,
}

local ScreenTransition = {}

local DEFAULT_CURTAIN_COLOR = Color3.fromRGB(10, 14, 22)

local screenGui: ScreenGui? = nil
local curtainFrame: Frame? = nil
local subtitleLabel: TextLabel? = nil
local subtitleStroke: UIStroke? = nil

local transitionSeq = 0
local activeTweens: { Tween } = {}
local activeThreads: { thread } = {}

local function ensureUI(): (ScreenGui, Frame, TextLabel, UIStroke)
	if screenGui and screenGui.Parent and curtainFrame and subtitleLabel and subtitleStroke then
		return screenGui, curtainFrame, subtitleLabel, subtitleStroke
	end

	local localPlayer = Players.LocalPlayer
	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui

	local gui = Instance.new("ScreenGui")
	gui.Name = "SantaSquadScreenTransition"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 45
	gui.Enabled = false
	gui.Parent = playerGui

	local frame = Instance.new("Frame")
	frame.Name = "TransitionCurtain"
	frame.Size = UDim2.fromScale(1, 1)
	frame.Position = UDim2.fromScale(0, 0)
	frame.BackgroundColor3 = DEFAULT_CURTAIN_COLOR
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.ZIndex = 1
	frame.Parent = gui

	local label = Instance.new("TextLabel")
	label.Name = "TransitionSubtitle"
	label.Size = UDim2.new(1, -48, 0, 44)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.BackgroundTransparency = 1
	label.Font = UITheme.Fonts.Display
	label.TextColor3 = UITheme.Colors.GoldLight
	label.TextSize = 24
	label.Text = ""
	label.TextTransparency = 1
	label.ZIndex = 2
	label.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = UITheme.Colors.Outline
	stroke.Thickness = 2
	stroke.Transparency = 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = label

	screenGui = gui
	curtainFrame = frame
	subtitleLabel = label
	subtitleStroke = stroke

	return gui, frame, label, stroke
end

local function cancelPending(skipCurrentThread: boolean)
	for _, tween in ipairs(activeTweens) do
		tween:Cancel()
	end
	table.clear(activeTweens)

	local running = if skipCurrentThread then coroutine.running() else nil
	for _, thread in ipairs(activeThreads) do
		if thread ~= running then
			task.cancel(thread)
		end
	end
	table.clear(activeThreads)
end

local function trackTween(tween: Tween)
	table.insert(activeTweens, tween)
	tween:Play()
end

function ScreenTransition.FadeTo(color: Color3?, duration: number?, subtitle: string?): number
	local gui, frame, label, stroke = ensureUI()
	transitionSeq += 1
	local mySeq = transitionSeq

	cancelPending(true)

	local dur = math.max(0.05, duration or 0.25)
	frame.BackgroundColor3 = color or DEFAULT_CURTAIN_COLOR
	gui.Enabled = true

	local hasSubtitle = (subtitle ~= nil and subtitle ~= "")
	label.Text = if hasSubtitle then (subtitle :: string) else ""
	label.Visible = hasSubtitle

	local info = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	trackTween(TweenService:Create(frame, info, { BackgroundTransparency = 0 }))
	if hasSubtitle then
		trackTween(TweenService:Create(label, info, { TextTransparency = 0 }))
		trackTween(TweenService:Create(stroke, info, { Transparency = 0 }))
	else
		label.TextTransparency = 1
		stroke.Transparency = 1
	end

	return mySeq
end

function ScreenTransition.FadeOut(duration: number?, expectedSeq: number?)
	if expectedSeq ~= nil and expectedSeq ~= transitionSeq then
		return
	end
	if not screenGui or not screenGui.Parent or not curtainFrame or not subtitleLabel or not subtitleStroke then
		return
	end

	local mySeq = transitionSeq
	cancelPending(true)

	local dur = math.max(0.05, duration or 0.35)
	local info = TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	trackTween(TweenService:Create(curtainFrame, info, { BackgroundTransparency = 1 }))
	trackTween(TweenService:Create(subtitleLabel, info, { TextTransparency = 1 }))
	trackTween(TweenService:Create(subtitleStroke, info, { Transparency = 1 }))

	local hideThread = task.delay(dur + 0.03, function()
		if transitionSeq == mySeq and screenGui and screenGui.Parent then
			screenGui.Enabled = false
			if subtitleLabel then
				subtitleLabel.Text = ""
				subtitleLabel.Visible = false
			end
		end
	end)
	table.insert(activeThreads, hideThread)
end

function ScreenTransition.CrossFade(opts: CrossFadeOptions): number
	local fadeInDur = math.max(0.05, opts.FadeInDuration or 0.24)
	local holdDur = math.max(0, opts.HoldDuration or 0.12)
	local fadeOutDur = math.max(0.05, opts.FadeOutDuration or 0.35)

	local mySeq = ScreenTransition.FadeTo(opts.Color, fadeInDur, opts.Subtitle)

	local seqThread = task.spawn(function()
		task.wait(fadeInDur)
		if transitionSeq ~= mySeq then
			return
		end

		if opts.OnCovered then
			opts.OnCovered()
		end

		if holdDur > 0 then
			task.wait(holdDur)
			if transitionSeq ~= mySeq then
				return
			end
		end

		ScreenTransition.FadeOut(fadeOutDur, mySeq)
	end)
	table.insert(activeThreads, seqThread)

	return mySeq
end

function ScreenTransition.Cancel()
	transitionSeq += 1
	cancelPending(true)

	if curtainFrame then
		curtainFrame.BackgroundTransparency = 1
	end
	if subtitleLabel then
		subtitleLabel.Text = ""
		subtitleLabel.TextTransparency = 1
		subtitleLabel.Visible = false
	end
	if subtitleStroke then
		subtitleStroke.Transparency = 1
	end
	if screenGui then
		screenGui.Enabled = false
	end
end

return ScreenTransition
