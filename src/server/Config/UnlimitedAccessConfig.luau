--!strict
--[[
	UnlimitedAccessConfig.luau
	Server-only whitelist granting unlimited access to all Candy Cane items,
	Robux-exclusive GamePasses, consumables, and in-match Squad Boosts.
	Lives under ServerScriptService.Server.Config so it is never replicated to clients.
]]

local UnlimitedAccessConfig = {}

-- Master switch to enable/disable unlimited access globally
UnlimitedAccessConfig.Enabled = false

-- Automatically grant unlimited access to the Roblox user who owns this place
UnlimitedAccessConfig.AllowGameCreator = true

-- Add friend Roblox UserIds here: [UserId] = true
-- Tip: Find a user's ID in their Roblox profile URL: roblox.com/users/<USER_ID>/profile
UnlimitedAccessConfig.WhitelistedUserIds = {
	[3705755331] = true, -- mertvec9
	[2350296284] = true,
} :: { [number]: boolean }

function UnlimitedAccessConfig.IsWhitelisted(player: Player): boolean
	if not UnlimitedAccessConfig.Enabled then
		return false
	end
	if UnlimitedAccessConfig.AllowGameCreator and game.CreatorType == Enum.CreatorType.User and game.CreatorId > 0 then
		if player.UserId == game.CreatorId then
			return true
		end
	end
	return UnlimitedAccessConfig.WhitelistedUserIds[player.UserId] == true
end

return UnlimitedAccessConfig
