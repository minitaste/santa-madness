--!strict
--[[
	SoundController.luau
	Client-side festive soundscape & SFX controller for "SANTA MADNESS":
	- Manages UI, SFX, and Ambience SoundGroups in SoundService with instant Mute toggle
	- Plays zero-dependency built-in Roblox sounds (SoundConfig) for UI clicks, modals,
	  lockpicking, chimney drops, cookies/snowmen, hazards, strikes, and round endings
	- Listens reactively to Network events so all co-op actions have crisp audio feedback
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local SoundConfig = require(Shared:WaitForChild("Config"):WaitForChild("SoundConfig"))

local UIFolder = script.Parent.Parent:WaitForChild("UI")
local UIComponents = require(UIFolder:WaitForChild("UIComponents"))

local SoundController = {}

local uiGroup: SoundGroup
local sfxGroup: SoundGroup
local ambienceGroup: SoundGroup
local isMuted = false
local lastHoverClock = 0
local muteChangedCallbacks: { (muted: boolean) -> () } = {}

local function getGroup(kind: SoundConfig.SoundGroupKind): SoundGroup
	if kind == "UI" then
		return uiGroup
	elseif kind == "Ambience" then
		return ambienceGroup
	end
	return sfxGroup
end

function SoundController:IsMuted(): boolean
	return isMuted
end

function SoundController:SetMuted(muted: boolean)
	isMuted = muted
	local mult = if muted then 0 else 1
	if uiGroup then
		uiGroup.Volume = mult
	end
	if sfxGroup then
		sfxGroup.Volume = mult
	end
	if ambienceGroup then
		ambienceGroup.Volume = mult
	end
	for _, cb in ipairs(muteChangedCallbacks) do
		cb(muted)
	end
end

function SoundController:Play2D(cueName: SoundConfig.SoundCueName, pitchMultiplier: number?, volumeMultiplier: number?)
	if isMuted then
		return
	end
	if cueName == "UIHover" then
		local now = os.clock()
		if (now - lastHoverClock) < 0.045 then
			return
		end
		lastHoverClock = now
	end

	local def = SoundConfig.GetCue(cueName)
	if not def or not uiGroup then
		return
	end

	pcall(function()
		local sound = Instance.new("Sound")
		sound.Name = "Cue_" .. cueName
		sound.SoundId = def.SoundId
		sound.Volume = def.Volume * (volumeMultiplier or 1)
		sound.PlaybackSpeed = def.PlaybackSpeed * (pitchMultiplier or 1)
		sound.SoundGroup = getGroup(def.Group)
		if def.EchoWetLevel and def.EchoWetLevel > 0 then
			local reverb = Instance.new("ReverbSoundEffect")
			reverb.WetLevel = -12 + def.EchoWetLevel * 12
			reverb.DecayTime = 1.1
			reverb.Parent = sound
		end
		sound.Parent = SoundService
		sound:Play()
		Debris:AddItem(sound, 4.0)
	end)
end

function SoundController:ToggleMuted(): boolean
	SoundController:SetMuted(not isMuted)
	if not isMuted then
		SoundController:Play2D("UIClick", 1.25)
	end
	return isMuted
end

function SoundController:OnMuteChanged(callback: (muted: boolean) -> ())
	table.insert(muteChangedCallbacks, callback)
end

function SoundController:Play3D(cueName: SoundConfig.SoundCueName, worldPos: Vector3, pitchMultiplier: number?)
	if isMuted then
		return
	end
	local def = SoundConfig.GetCue(cueName)
	if not def or not sfxGroup then
		return
	end

	pcall(function()
		local att = Instance.new("Attachment")
		att.Name = "SFXAtt_" .. cueName
		att.WorldPosition = worldPos
		att.Parent = Workspace.Terrain

		local sound = Instance.new("Sound")
		sound.Name = "Cue3D_" .. cueName
		sound.SoundId = def.SoundId
		sound.Volume = def.Volume
		sound.PlaybackSpeed = def.PlaybackSpeed * (pitchMultiplier or 1)
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = def.RollOffMinDistance or 10
		sound.RollOffMaxDistance = def.RollOffMaxDistance or 65
		sound.SoundGroup = getGroup(def.Group)
		sound.Parent = att
		sound:Play()
		Debris:AddItem(att, 4.0)
	end)
end

function SoundController:PlayActionPayoff(itemId: Types.ActionItemId, quality: Types.MinigameQuality?)
	local pitch = if quality == "Perfect" then 1.12 elseif quality == "Great" then 1.05 else 1.0
	if itemId == "ExplosiveFruitcake" then
		task.delay(0.24, function()
			SoundController:Play2D("FruitcakeBoom", 1.0)
		end)
	elseif itemId == "CoalLauncher" then
		SoundController:Play2D("CoalBlast", pitch)
	elseif itemId == "CandyPunch" then
		task.delay(0.08, function()
			SoundController:Play2D("CandyPunchKO", pitch)
		end)
	elseif itemId == "CakeFaceThrow" then
		task.delay(0.14, function()
			SoundController:Play2D("CakeSplat", pitch)
		end)
	elseif itemId == "GiftMummyWrap" then
		SoundController:Play2D("MummySpin", pitch)
	elseif itemId == "NoisySaxophone" then
		SoundController:Play2D("JazzNote", 1.0)
		task.delay(0.14, function()
			SoundController:Play2D("JazzNote", 1.25)
		end)
		task.delay(0.28, function()
			SoundController:Play2D("JazzNote", 1.5)
		end)
	else
		SoundController:Play2D("GiftDeliver", pitch)
	end
end

function SoundController:Init()
	uiGroup = Instance.new("SoundGroup")
	uiGroup.Name = "SantaSquadUI"
	uiGroup.Volume = 1
	uiGroup.Parent = SoundService

	sfxGroup = Instance.new("SoundGroup")
	sfxGroup.Name = "SantaSquadSFX"
	sfxGroup.Volume = 1
	sfxGroup.Parent = SoundService

	ambienceGroup = Instance.new("SoundGroup")
	ambienceGroup.Name = "SantaSquadAmbience"
	ambienceGroup.Volume = 1
	ambienceGroup.Parent = SoundService

	-- Wire tactile UI sounds into UIComponents globally
	UIComponents.SetSoundCallback(function(cue: "UIHover" | "UIClick" | "ModalOpen" | "ModalClose")
		SoundController:Play2D(cue)
	end)

	Network.OnClientEvent("ShopFeedback", function(success: boolean)
		if success then
			SoundController:Play2D("PurchaseSuccess")
		else
			SoundController:Play2D("ToastWarn")
		end
	end)

	Network.OnClientEvent("MonetizationFeedback", function(success: boolean)
		if success then
			SoundController:Play2D("PurchaseSuccess")
		else
			SoundController:Play2D("ToastWarn")
		end
	end)

	Network.OnClientEvent("HazardAlert", function(alertText: string)
		if type(alertText) == "string" then
			if string.find(alertText, "Cookie", 1, true) then
				SoundController:Play2D("CookieCrunch")
			elseif string.find(alertText, "Snowman", 1, true) then
				SoundController:Play2D("SnowmanHide")
			elseif string.find(alertText, "KRAMPUS FEVER", 1, true) then
				SoundController:Play2D("KrampusFever")
			else
				SoundController:Play2D("HazardAlert")
			end
		end
	end)

	Network.OnClientEvent("NoiseAlert", function(payload: Types.NoiseAlertPayload)
		if type(payload) ~= "table" then
			return
		end
		if payload.StrikeTriggered then
			SoundController:Play2D("StrikeAlarm")
		elseif type(payload.Reason) == "string" then
			if string.find(payload.Reason, "chimney", 1, true) then
				SoundController:Play2D("ChimneyWhoosh")
			elseif string.find(payload.Reason, "door", 1, true) then
				SoundController:Play2D("DoorCreak")
			end
		end
	end)

	Network.OnClientEvent("PlayCutscene", function()
		SoundController:Play2D("SleighWhoosh")
	end)

	Network.OnClientEvent("MatchEnded", function(state: Types.MatchState)
		if type(state) == "table" and state.Status == "Failed" then
			SoundController:Play2D("RoundFailed")
		else
			SoundController:Play2D("RoundVictory")
		end
	end)

	Network.OnClientEvent("NPCReaction", function(payload: Types.ReactionPayload)
		if type(payload) ~= "table" or not payload.Evaluation then
			return
		end
		-- Remote squadmates' actions still play crisp 3D spatial sound at the NPC!
		if payload.ActorName ~= LocalPlayer.DisplayName then
			local hrp = if LocalPlayer.Character then LocalPlayer.Character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
			if hrp then
				SoundController:Play2D("GiftDeliver", if payload.Evaluation.MatchedReputation then 1.15 else 0.85, 0.55)
			end
		end
	end)
end

function SoundController:Start() end

return SoundController
