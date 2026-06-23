local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local CurrencyService = Knit.CreateService({
	Name = "CurrencyService",
	Client = {},
})

function CurrencyService:KnitInit()
end

function CurrencyService:KnitStart()
end

function CurrencyService.Client:SellCreature(player: Player): boolean
	local CurrencyServiceInst = Knit.GetService("CurrencyService")
	return CurrencyServiceInst:SellCreature(player)
end

function CurrencyService:SellCreature(player: Player): boolean
	local CreatureService = Knit.GetService("CreatureService")
	local DataService = Knit.GetService("DataService")
	local NotificationService = Knit.GetService("NotificationService")

	local creature = CreatureService:GetCreature(player)
	if not creature then
		return false
	end

	local value = math.floor(creature.Value)
	if value <= 0 then
		value = 1
	end

	DataService:AddCoins(player, value)
	DataService:IncrementStat(player, "TotalSold")

	CreatureService:RemoveCreature(player)

	NotificationService:Notify(player, "CreatureSold", {
		Value = value,
	})

	return true
end

return CurrencyService
