--!strict
--[[
	EmoteService.luau
	Server-authoritative manager for free player emotions/emotes.
	- Zero-trust validation of EmoteId, character alive state, and anti-spam cooldown
	- Mirrors ActiveEmoteId & ActiveEmoteSeq on Character attributes for late-joiners
	- Broadcasts EmoteStateChanged to all clients and cleans up on death/respawn/leave
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))
local Network = require(Shared:WaitForChild("Network"))
local EmoteConfig = require(Shared:WaitForChild("Config"):WaitForChild("EmoteConfig"))

local EmoteService = {}

type ActivePlayerEmote = {
	EmoteId: Types.EmoteId,
	Sequence: number,
	AutoStopThread: thread?,
}

local activeEmotes: { [number]: ActivePlayerEmote } = {}
local lastEmoteClock: { [number]: number } = {}
local sequenceByUser: { [number]: number } = {}
local isServiceStarted = false

local function clearCharacterEmoteAttributes(character: Model?)
	if character and character.Parent then
		character:SetAttribute("ActiveEmoteId", nil)
		character:SetAttribute("ActiveEmoteSeq", nil)
		character:SetAttribute("ActiveEmoteStartedAt", nil)
	end
end

function EmoteService:StopPlayerEmote(player: Player, silentIfNone: boolean?)
	local userId = player.UserId
	local existing = activeEmotes[userId]
	if existing then
		if existing.AutoStopThread then
			task.cancel(existing.AutoStopThread)
		end
		activeEmotes[userId] = nil
	elseif silentIfNone then
		return
	end

	clearCharacterEmoteAttributes(player.Character)

	local seq = (sequenceByUser[userId] or 0) + 1
	sequenceByUser[userId] = seq

	local payload: Types.EmoteStatePayload = {
		UserId = userId,
		EmoteId = nil,
		Sequence = seq,
	}
	Network.FireAllClients("EmoteStateChanged", payload)
end

function EmoteService:HandlePlayEmote(player: Player, rawEmoteId: any)
	if type(rawEmoteId) ~= "string" then
		return
	end

	local emoteDef = EmoteConfig.GetEmote(rawEmoteId)
	if not emoteDef then
		return
	end

	local userId = player.UserId
	local now = os.clock()
	local lastUse = lastEmoteClock[userId]
	if lastUse and (now - lastUse) < EmoteConfig.CooldownSeconds then
		return
	end

	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") :: BasePart? else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not character or not hrp or not humanoid or humanoid.Health <= 0 then
		return
	end

	lastEmoteClock[userId] = now

	-- Cancel any existing auto-stop timer
	local prev = activeEmotes[userId]
	if prev and prev.AutoStopThread then
		task.cancel(prev.AutoStopThread)
	end

	local seq = (sequenceByUser[userId] or 0) + 1
	sequenceByUser[userId] = seq

	local record: ActivePlayerEmote = {
		EmoteId = emoteDef.Id,
		Sequence = seq,
		AutoStopThread = nil,
	}
	activeEmotes[userId] = record

	-- Mirror onto Character attributes so newly joined / streamed players see active emotes
	character:SetAttribute("ActiveEmoteId", emoteDef.Id)
	character:SetAttribute("ActiveEmoteSeq", seq)
	character:SetAttribute("ActiveEmoteStartedAt", workspace:GetServerTimeNow())

	local payload: Types.EmoteStatePayload = {
		UserId = userId,
		EmoteId = emoteDef.Id,
		Sequence = seq,
	}
	Network.FireAllClients("EmoteStateChanged", payload)

	-- Auto-clear one-shot emotes after their duration completes
	if not emoteDef.IsLooping and emoteDef.DurationSeconds > 0 then
		record.AutoStopThread = task.delay(emoteDef.DurationSeconds, function()
			local current = activeEmotes[userId]
			if current and current.Sequence == seq then
				current.AutoStopThread = nil
				self:StopPlayerEmote(player, false)
			end
		end)
	end
end

local function bindPlayerLifecycle(player: Player)
	local function onCharacterAdded(character: Model)
		EmoteService:StopPlayerEmote(player, true)
		local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
		if humanoid then
			humanoid.Died:Connect(function()
				EmoteService:StopPlayerEmote(player, true)
			end)
		end
	end

	player.CharacterAdded:Connect(onCharacterAdded)
	player.CharacterRemoving:Connect(function(character: Model)
		clearCharacterEmoteAttributes(character)
		EmoteService:StopPlayerEmote(player, true)
	end)

	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
end

function EmoteService:Init()
	Network.OnServerEvent("PlayEmote", function(player: Player, emoteId: any)
		self:HandlePlayEmote(player, emoteId)
	end)

	Network.OnServerEvent("StopEmote", function(player: Player)
		self:StopPlayerEmote(player, true)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		local userId = player.UserId
		local existing = activeEmotes[userId]
		if existing and existing.AutoStopThread then
			task.cancel(existing.AutoStopThread)
		end
		activeEmotes[userId] = nil
		lastEmoteClock[userId] = nil
		sequenceByUser[userId] = nil
	end)
end

function EmoteService:Start()
	if isServiceStarted then
		return
	end
	isServiceStarted = true

	Players.PlayerAdded:Connect(bindPlayerLifecycle)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(bindPlayerLifecycle, player)
	end
end

function EmoteService:_GetActiveEmoteForTests(userId: number): any
	return activeEmotes[userId]
end

function EmoteService:_ResetForTests()
	for _, existing in pairs(activeEmotes) do
		if existing.AutoStopThread then
			task.cancel(existing.AutoStopThread)
		end
	end
	table.clear(activeEmotes)
	table.clear(lastEmoteClock)
	table.clear(sequenceByUser)
end

return EmoteService
