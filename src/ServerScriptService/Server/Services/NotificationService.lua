local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local NotificationService = Knit.CreateService({
	Name = "NotificationService",
	Client = {
		OnNotification = Knit.CreateSignal(),
	},
})

local MESSAGES = {
	CreatureStolen = function(data)
		return data.AttackerName .. " stole your creature!", Color3.fromRGB(255, 50, 50)
	end,
	CreatureEvolved = function(data)
		return "Creature evolved to " .. data.NewTier .. "!", Color3.fromRGB(0, 200, 255)
	end,
	ShieldActivated = function()
		return "Shield activated!", Color3.fromRGB(0, 150, 255)
	end,
	ShieldExpired = function()
		return "Shield expired!", Color3.fromRGB(150, 150, 150)
	end,
	StealSuccess = function(data)
		return "Stole creature from " .. data.TargetName .. "!", Color3.fromRGB(0, 255, 100)
	end,
	StealAttempt = function(data)
		return data.AttackerName .. " is trying to steal your creature!", Color3.fromRGB(255, 150, 0)
	end,
	CreatureHatched = function()
		return "Egg hatched!", Color3.fromRGB(255, 230, 100)
	end,
	CreatureSold = function(data)
		return "Creature sold for " .. data.Value .. " Coins!", Color3.fromRGB(0, 255, 100)
	end,
	DNARecovered = function(data)
		return "DNA recovered! +" .. data.Bonus .. "% evolution speed!", Color3.fromRGB(180, 100, 255)
	end,
	BountyTarget = function()
		return "👑 You are the BOUNTY TARGET! Others get bonus for stealing you.", Color3.fromRGB(255, 215, 0)
	end,
	BountyAppeared = function(data)
		return "👑 " .. data.Name .. " has a bounty! Steal for bonus coins!", Color3.fromRGB(255, 215, 0)
	end,
	BountyStealBonus = function(data)
		return "👑 Bounty bonus! +" .. data.Bonus .. " coins!", Color3.fromRGB(255, 215, 0)
	end,
	StealInterrupted = function(data)
		return "Steal interrupted: " .. (data.Reason or "unknown") .. "!", Color3.fromRGB(255, 100, 50)
	end,
	DisplayFull = function(data)
		local max = data and data.Max or 2
		return "Display full! (max " .. max .. " slots)", Color3.fromRGB(180, 180, 180)
	end,
	ShieldPurchased = function()
		return "Shields activated!", Color3.fromRGB(0, 200, 100)
	end,
	ShieldPadExpired = function()
		return "Shields expired!", Color3.fromRGB(150, 150, 150)
	end,
	ShieldPadOnCooldown = function(data)
		return "Shield on cooldown (" .. data.Remaining .. "s)", Color3.fromRGB(200, 150, 50)
	end,
	NotEnoughCoins = function()
		return "Not enough coins!", Color3.fromRGB(255, 80, 80)
	end,
	GearPurchased = function(data)
		return "Purchased: " .. (data.Name or "Gear") .. "!", Color3.fromRGB(0, 200, 100)
	end,
	GearAlreadyOwned = function()
		return "You already own this gear!", Color3.fromRGB(200, 150, 50)
	end,
	GearNoCashPrice = function()
		return "This gear requires Robux.", Color3.fromRGB(150, 150, 150)
	end,
	-- Shop notifications
	ShieldCooldownReset = function()
		return "Shield cooldown reset! Ready to use.", Color3.fromRGB(0, 200, 120)
	end,
	IncomeBoostActivated = function(data)
		local mins = math.floor((data.Duration or 300) / 60)
		return "2x Income Boost active for " .. mins .. " minutes!", Color3.fromRGB(255, 180, 0)
	end,
	CreatureRestored = function()
		return "Your creature has been restored!", Color3.fromRGB(0, 220, 255)
	end,
	RestoreNotAvailable = function()
		return "No creature to restore right now.", Color3.fromRGB(180, 180, 180)
	end,
	LevelUp = function(data)
		return "⬆ Level Up! You are now Level " .. data.Level .. "!", Color3.fromRGB(80, 180, 255)
	end,
	AIThiefStole = function()
		return "An AI thief stole your creature!", Color3.fromRGB(255, 80, 80)
	end,
	TimeRewardClaimed = function(data)
		return "+" .. (data.Amount or 0) .. " Cash! Free reward claimed!", Color3.fromRGB(100, 220, 80)
	end,
	TimeRewardNotReady = function(data)
		local mins = math.ceil((data.Remaining or 0) / 60)
		return "Not ready yet! " .. mins .. " min remaining.", Color3.fromRGB(255, 120, 50)
	end,
	TimeRewardAlreadyClaimed = function()
		return "Already claimed this reward!", Color3.fromRGB(200, 150, 50)
	end,
	RebirthSuccess = function(data)
		return "🔁 Rebirth #" .. (data.Count or 1) .. "! Evolve speed increased!", Color3.fromRGB(255, 180, 0)
	end,
	RebirthMaxed = function()
		return "You have reached max Rebirth (10)!", Color3.fromRGB(200, 150, 50)
	end,
	RebirthNotEnoughXP = function(data)
		return "Need " .. (data.Cost or 0) .. " XP (have " .. (data.Have or 0) .. ")", Color3.fromRGB(255, 80, 80)
	end,
	QuestClaimed = function(data)
		local msg = "✔ Quest complete!"
		if data.Coins and data.Coins > 0 then
			msg = msg .. " +" .. data.Coins .. " coins"
		end
		if data.XP and data.XP > 0 then
			msg = msg .. " +" .. data.XP .. " XP"
		end
		return msg, Color3.fromRGB(100, 220, 80)
	end,
}

function NotificationService:KnitInit()
end

function NotificationService:KnitStart()
end

function NotificationService:Notify(player: Player, notifType: string, data: any?)
	local messageFunc = MESSAGES[notifType]
	if not messageFunc then
		warn("[NotificationService] Unknown notification type:", notifType)
		return
	end

	local message, color = messageFunc(data or {})
	self.Client.OnNotification:Fire(player, message, { color.R, color.G, color.B })
end

return NotificationService
