local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local CreatureConfig = require(game:GetService("ReplicatedStorage").Shared.Config.CreatureConfig)
local CreatureTier = require(game:GetService("ReplicatedStorage").Shared.Enums.CreatureTier)
local Timer = require(game:GetService("ReplicatedStorage").Packages.timer)

local EvolutionService = Knit.CreateService({
	Name = "EvolutionService",
})

local evolutionTimer = nil
local evoReady = {} -- [player] = true when evolution is ready

function EvolutionService:KnitInit()
end

function EvolutionService:KnitStart()
	evolutionTimer = Timer.simple(GameConfig.EvolutionTickInterval, function()
		self:_tick()
	end)
end

function EvolutionService:_tick()
	local CreatureService = Knit.GetService("CreatureService")
	local NotificationService = Knit.GetService("NotificationService")
	local allCreatures = CreatureService:GetAllCreatures()

	local now = tick()

	for player, creature in allCreatures do
		if not player.Parent then
			continue
		end

		local tier = creature.Tier
		local tierConfig = CreatureConfig.Tiers[tier]
		local nextTier = tierConfig.NextTier

		if nextTier == nil then
			continue
		end

		local duration = self:_getEffectiveDuration(tier, creature.DNABonus, player)
		local elapsed = now - creature.TierStartTime
		local progress = math.clamp(elapsed / duration, 0, 1)

		-- Update evo bar on creature HUD
		CreatureService:UpdateEvoProgress(player, progress)

		if progress >= 1 and not evoReady[player] then
			-- Mark as ready, don't auto-evolve
			evoReady[player] = true
			-- Update pedestal to show "Evolve!"
			CreatureService:_updatePedestalAction(player, "Evolve!")
			NotificationService:Notify(player, "CreatureEvolved", {
				NewTier = "Ready to evolve! Step on the pad!",
			})

			-- Grant XP for finishing the growth phase
			local ProgressionService = Knit.GetService("ProgressionService")
			local xpAmount = GameConfig.XP_Evolve[tier] or 20
			ProgressionService:AddXP(player, xpAmount, "Evolve")
		end
	end
end

function EvolutionService:_getEffectiveDuration(tier: string, dnaBonus: number, player: Player?): number
	local baseDuration = GameConfig.TierDurations[tier]
	if not baseDuration then
		return math.huge
	end

	local duration = baseDuration * (1 - dnaBonus)

	-- Quick Boost: reduce evo duration by 25%
	if player then
		local ShopService = Knit.GetService("ShopService")
		if ShopService:GetQuickBoostActive(player) then
			local ShopConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ShopConfig)
			duration = duration * (1 - ShopConfig.QuickBoostEvoReduction)
		end

		-- Level growth bonus: each level shaves a % off the remaining duration
		local ProgressionService = Knit.GetService("ProgressionService")
		local benefits = ProgressionService:GetLevelBenefits(player)
		if benefits.GrowthBonus > 0 then
			duration = duration * (1 - benefits.GrowthBonus)
		end

		-- Rebirth bonus: mỗi rebirth giảm thêm RebirthEvoReduction%
		local RebirthService = Knit.GetService("RebirthService")
		local rebirthReduction = RebirthService:GetEvoReduction(player)
		if rebirthReduction > 0 then
			duration = duration * (1 - rebirthReduction)
		end
	end

	return duration
end

function EvolutionService:IsEvoReady(player): boolean
	return evoReady[player] == true
end

function EvolutionService:ConsumeEvoReady(player)
	evoReady[player] = nil
end

function EvolutionService:ClearEvoReady(player)
	evoReady[player] = nil
end

function EvolutionService:GetTimeToNextEvolution(player): number?
	local CreatureService = Knit.GetService("CreatureService")
	local creature = CreatureService:GetCreature(player)
	if not creature then
		return nil
	end

	local tierConfig = CreatureConfig.Tiers[creature.Tier]
	if not tierConfig.NextTier then
		return nil
	end

	local duration = self:_getEffectiveDuration(creature.Tier, creature.DNABonus, player)
	local elapsed = tick() - creature.TierStartTime
	return math.max(0, duration - elapsed)
end

return EvolutionService
