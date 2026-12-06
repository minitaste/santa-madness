--!strict
--[[
	ResponsiveUI.luau
	Centralized responsive viewport & touch-mode utility for "SANTA MADNESS":
	- Detects compact screens (phones & Studio Device Emulator) and touch-primary input
	- Computes safe UIScale multipliers for HUD elements and Modals so nothing clips off-screen
	- Watches Workspace.CurrentCamera.ViewportSize and notifies listeners on resize/rotation
]]

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ResponsiveUI = {}

local DESIGN_WIDTH = 1280
local DESIGN_HEIGHT = 720

local listeners: { [() -> ()]: boolean } = {}
local cameraViewportConn: RBXScriptConnection? = nil
local cameraChangedConn: RBXScriptConnection? = nil

local function notifyListeners()
	for cb in pairs(listeners) do
		task.spawn(cb)
	end
end

local function hookCamera(camera: Camera?)
	if cameraViewportConn then
		cameraViewportConn:Disconnect()
		cameraViewportConn = nil
	end
	if camera then
		cameraViewportConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(notifyListeners)
	end
end

local function ensureInitialized()
	if cameraChangedConn then
		return
	end
	hookCamera(Workspace.CurrentCamera)
	cameraChangedConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		hookCamera(Workspace.CurrentCamera)
		notifyListeners()
	end)
end

function ResponsiveUI.GetViewportSize(): Vector2
	local cam = Workspace.CurrentCamera
	if cam and cam.ViewportSize.X > 0 and cam.ViewportSize.Y > 0 then
		return cam.ViewportSize
	end
	return Vector2.new(DESIGN_WIDTH, DESIGN_HEIGHT)
end

function ResponsiveUI.GetTopInset(): number
	local insetTopLeft = GuiService:GetGuiInset()
	return math.max(36, insetTopLeft.Y)
end

--[[
	Returns true on phones, small tablets, and Roblox Studio Mobile Device Emulator viewports.
]]
function ResponsiveUI.IsCompactScreen(): boolean
	local vp = ResponsiveUI.GetViewportSize()
	return vp.X <= 960 or vp.Y <= 540
end

--[[
	Returns true when touch controls should be shown (real phones/tablets, or Studio Device Emulator).
]]
function ResponsiveUI.IsTouchMode(): boolean
	if not UserInputService.TouchEnabled then
		return false
	end
	if not UserInputService.KeyboardEnabled then
		return true
	end
	-- Studio Device Emulator keeps KeyboardEnabled = true while emulating touch + phone viewport
	return ResponsiveUI.IsCompactScreen()
end

function ResponsiveUI.HideKeyHints(): boolean
	return ResponsiveUI.IsTouchMode()
end

--[[
	Returns a proportional UIScale factor for HUD panels based on viewport size.
]]
function ResponsiveUI.GetHudScale(minScale: number?, maxScale: number?): number
	local vp = ResponsiveUI.GetViewportSize()
	local raw = math.min(vp.X / DESIGN_WIDTH, vp.Y / DESIGN_HEIGHT)
	return math.clamp(raw, minScale or 0.62, maxScale or 1.0)
end

--[[
	Returns a UIScale factor guaranteeing a fixed-offset modal/overlay fits inside the viewport.
]]
function ResponsiveUI.GetModalScale(
	designWidth: number,
	designHeight: number,
	marginX: number?,
	marginY: number?
): number
	local vp = ResponsiveUI.GetViewportSize()
	local padX = marginX or 28
	local padY = marginY or 36
	local availW = math.max(220, vp.X - padX)
	local availH = math.max(200, vp.Y - padY)
	local scaleX = availW / math.max(1, designWidth)
	local scaleY = availH / math.max(1, designHeight)
	return math.clamp(math.min(scaleX, scaleY), 0.45, 1.0)
end

--[[
	Subscribes a callback to viewport size / camera changes and returns a disconnect function.
]]
function ResponsiveUI.OnViewportChanged(callback: () -> ()): () -> ()
	ensureInitialized()
	listeners[callback] = true
	return function()
		listeners[callback] = nil
	end
end

--[[
	Attaches (or reuses) a UIScale on target and keeps it updated using computeScale().
]]
function ResponsiveUI.BindScale(target: GuiObject, computeScale: () -> number): UIScale
	local existing = target:FindFirstChildOfClass("UIScale")
	local uiScale = existing or Instance.new("UIScale")
	uiScale.Parent = target

	local function apply()
		if not target.Parent then
			return
		end
		uiScale.Scale = computeScale()
	end

	apply()
	ResponsiveUI.OnViewportChanged(apply)
	return uiScale
end

return ResponsiveUI
