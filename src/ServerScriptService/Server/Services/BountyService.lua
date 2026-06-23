local Players = game:GetService("Players")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local Timer = require(game:GetService("ReplicatedStorage").Packages.timer)

local BountyService = Knit.CreateService({
	Name = "BountyService",
	Client = {
		BountyChanged = Knit.CreateSignal(),
	},
})

local BOUNTY_BONUS = 50 -- flat coin bonus for stealing the bounty target

local currentBountyUserId = nil
local bountyTimer = nil

function BountyService:KnitInit()
end

function BountyService:KnitStart()
	bountyTimer = Timer.simple(GameConfig.BountyCheckInterval, function()
		self:_checkBounty()
	end)
end

function BountyService:_checkBounty()
	local CreatureService = Knit.GetService("CreatureService")
	local NotificationService = Knit.GetService("NotificationService")
	local allCreatures = CreatureService:GetAllCreatures()

	local highestValue = 0
	local highestPlayer = nil

	for player, creature in allCreatures do
		if player.Parent and creature.Value > highestValue then
			highestValue = creature.Value
			highestPlayer = player
		end
	end

	local newBountyUserId = nil
	if highestPlayer and highestValue > 0 then
		newBountyUserId = highestPlayer.UserId
	end

	if newBountyUserId ~= currentBountyUserId then
		currentBountyUserId = newBountyUserId

		-- Notify all clients (for visual indicator)
		for _, p in Players:GetPlayers() do
			self.Client.BountyChanged:Fire(p, currentBountyUserId)
		end

		if highestPlayer then
			-- Notify target
			NotificationService:Notify(highestPlayer, "BountyTarget", {})
			-- Broadcast to everyone else
			for _, p in Players:GetPlayers() do
				if p ~= highestPlayer then
					NotificationService:Notify(p, "BountyAppeared", { Name = highestPlayer.DisplayName })
				end
			end
		end
	end
end

function BountyService:GetBountyPlayer(): Player?
	if currentBountyUserId then
		for _, p in Players:GetPlayers() do
			if p.UserId == currentBountyUserId then
				return p
			end
		end
	end
	return nil
end

function BountyService:GetBountyUserId(): number?
	return currentBountyUserId
end

function BountyService:GetBountyBonus(): number
	return BOUNTY_BONUS
end

function BountyService:IsTargetBounty(player: Player): boolean
	return currentBountyUserId ~= nil and player.UserId == currentBountyUserId
end

return BountyService
