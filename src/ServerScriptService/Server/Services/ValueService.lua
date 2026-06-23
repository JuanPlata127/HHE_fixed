local Players    = game:GetService("Players")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local CreatureConfig = require(game:GetService("ReplicatedStorage").Shared.Config.CreatureConfig)
local Timer = require(game:GetService("ReplicatedStorage").Packages.timer)

local ValueService = Knit.CreateService({
	Name = "ValueService",
	Client = {
		ValueUpdated = Knit.CreateSignal(),
		CoinEarned   = Knit.CreateSignal(), -- (amount) fired to pedestal owner each tick
	},
})

local valueTimer = nil

function ValueService:KnitInit()
end

function ValueService:KnitStart()
	valueTimer = Timer.simple(GameConfig.ValueTickInterval, function()
		self:_tick()
	end)
end

function ValueService:_tick()
	local CreatureService = Knit.GetService("CreatureService")
	local DisplayService  = Knit.GetService("DisplayService")
	local ShopService     = Knit.GetService("ShopService")

	local DataService        = Knit.GetService("DataService")
	local ProgressionService = Knit.GetService("ProgressionService")

	-- Pedestal creatures: full value (1x), boosted by income multiplier + level bonus
	local allCreatures = CreatureService:GetAllCreatures()
	for player, creature in allCreatures do
		if not player.Parent then continue end

		local tierConfig  = CreatureConfig.Tiers[creature.Tier]
		local boostMult   = ShopService:GetIncomeMultiplier(player)
		local levelBonus  = ProgressionService:GetLevelBenefits(player).IncomeBonus
		local increment   = GameConfig.BaseValuePerSecond
			* tierConfig.ValueMultiplier
			* GameConfig.ValueTickInterval
			* (boostMult + levelBonus)
		local newValue    = creature.Value + increment

		CreatureService:SetValue(player, newValue)
		DataService:AddCoins(player, increment)
		CreatureService:UpdateValueDisplay(player, increment)
		self.Client.ValueUpdated:Fire(player, newValue)
		self.Client.CoinEarned:Fire(player, increment)
	end

	-- Display pad creatures: half value (DisplayValueMultiplier = 0.5), also boosted
	for _, player in Players:GetPlayers() do
		if not player.Parent then continue end
		local boostMult  = ShopService:GetIncomeMultiplier(player)
		local levelBonus = ProgressionService:GetLevelBenefits(player).IncomeBonus
		local slots = DisplayService:GetDisplaySlots(player)
		for padIndex, slot in slots do
			local tierConfig = CreatureConfig.Tiers[slot.Tier]
			local increment  = GameConfig.BaseValuePerSecond
				* tierConfig.ValueMultiplier
				* GameConfig.ValueTickInterval
				* GameConfig.DisplayValueMultiplier
				* (boostMult + levelBonus)
			DisplayService:AddValue(player, padIndex, increment)
			DisplayService.Client.DisplayValueTick:Fire(player, padIndex, increment)
		end
	end
end

return ValueService
