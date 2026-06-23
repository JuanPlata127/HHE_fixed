local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local DNARecoveryService = Knit.CreateService({
	Name = "DNARecoveryService",
	Client = {
		DNAUpdated = Knit.CreateSignal(),
	},
})

function DNARecoveryService:KnitInit()
end

function DNARecoveryService:KnitStart()
end

function DNARecoveryService:RecordTheft(victim: Player)
	local DataService = Knit.GetService("DataService")

	local currentDNA = DataService:GetDNAProgress(victim)
	local newDNA = math.min(currentDNA + GameConfig.DNABonusPercent, GameConfig.MaxDNABonus)

	DataService:SetDNAProgress(victim, newDNA)

	self.Client.DNAUpdated:Fire(victim, newDNA)

	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(victim, "DNARecovered", {
		Bonus = math.floor(newDNA * 100),
	})
end

function DNARecoveryService:GetDNABonus(player: Player): number
	local DataService = Knit.GetService("DataService")
	return DataService:GetDNAProgress(player)
end

return DNARecoveryService
