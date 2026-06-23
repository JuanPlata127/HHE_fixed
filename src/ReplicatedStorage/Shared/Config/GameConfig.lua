return {
	-- Plot
	MaxPlots = 6,
	PlotSize = 24,
	PlotSpacing = 6,
	PlotCircleRadius = 50,

	-- Evolution timing (seconds per tier, until ready to evolve)
	TierDurations = {
		Egg       = 30,
		Common    = 60,
		Uncommon  = 120,
		Rare      = 240,
		Epic      = 480,
		Legendary = 960,
		Mythical  = 1800,
		-- Secret = max tier, no duration needed
	},

	-- Display pads
	MaxDisplayCreatures = 2, -- MVP: limit displayed creatures per player

	-- Value
	BaseValuePerSecond = 1,
	DisplayValueMultiplier = 0.5, -- display pad earns half vs pedestal

	-- Stealing
	StealDuration = 5,
	StealRange = 15,
	StealCooldown = 5,
	StealProximityCheckInterval = 0.5,
	PostEvolveImmunity = 5,        -- giây miễn steal sau khi evolve
	DisplayStealHoldDuration = 3,  -- giây phải giữ nút để steal từ display pad

	-- Steal duration theo tier của creature bị steal
	StealDurationByTier = { Egg = 2.5, T1 = 3, T2 = 4 },

	-- Coin thưởng ngay khi evolve (nhận khi bước lên pad)
	EvolveReward = {
		Common    = 50,
		Uncommon  = 120,
		Rare      = 300,
		Epic      = 750,
		Legendary = 2000,
		Mythical  = 5000,
		Secret    = 15000,
	},

	-- Speed boost tạm thời khi evolve
	EvolveSpeedBoost = 28,         -- WalkSpeed trong lúc boost (mặc định Roblox = 16)
	EvolveSpeedBoostDuration = 5,  -- giây, hết 1 duration thì reset

	-- Defense (Q-button dome shield)
	ShieldDuration = 10,
	ShieldCooldown = 30,

	-- ShieldPad (physical wall shields, bought with coins)
	ShieldPrice = 100,       -- coin cost per activation
	ShieldPadDuration = 30,  -- seconds shields stay up
	ShieldPadCooldown = 10,  -- seconds before player can buy again

	-- DNA Recovery
	DNABonusPercent = 0.25,
	MaxDNABonus = 0.5,

	-- Bounty
	BountyCheckInterval = 5,

	-- AI Thieves
	AI_SpawnIntervalMin = 20,  -- giây chờ tối thiểu giữa mỗi wave spawn
	AI_SpawnIntervalMax = 40,  -- giây chờ tối đa giữa mỗi wave spawn
	AI_PerPlayerMin     = 1,   -- NPC tối thiểu mỗi player mỗi wave
	AI_PerPlayerMax     = 3,   -- NPC tối đa mỗi player mỗi wave
	AI_StealDuration    = 7,   -- giây đứng tại pedestal để steal thành công
	AI_StealRange       = 12,  -- khoảng cách tối đa tính là "đang ở gần pedestal"

	-- Rebirth (10 lần, chi phí XP tăng dần, mỗi lần giảm 5% thời gian evolve)
	RebirthCosts = { 1000, 2500, 5000, 10000, 20000, 40000, 75000, 150000, 300000, 500000 },
	RebirthEvoReduction = 0.05, -- giảm 5% mỗi rebirth (rebirth 10 = -50%)

	-- Timers
	EvolutionTickInterval = 1,
	ValueTickInterval = 1,

	-- Progression (XP / Levels)
	-- XP khi hoàn thành giai đoạn grow (key = tier đang grow)
	XP_Evolve = {
		Egg       = 20,
		Common    = 35,
		Uncommon  = 55,
		Rare      = 80,
		Epic      = 110,
		Legendary = 150,
		Mythical  = 200,
	},
	XP_StealSuccess  = 30,  -- attacker completes a steal
	XP_DefendSuccess = 10,  -- victim's steal attempt is cancelled

	-- Cumulative XP needed to reach each level (index = level number)
	LevelThresholds = { 0, 100, 250, 450, 700, 1000, 1400, 1900, 2500, 3200 },

	-- Benefits at each level (GrowthBonus = fraction off duration, IncomeBonus = additive multiplier)
	LevelBenefits = {
		[1]  = { GrowthBonus = 0.00, IncomeBonus = 0.00 },
		[2]  = { GrowthBonus = 0.02, IncomeBonus = 0.02 },
		[3]  = { GrowthBonus = 0.04, IncomeBonus = 0.04 },
		[4]  = { GrowthBonus = 0.06, IncomeBonus = 0.06 },
		[5]  = { GrowthBonus = 0.08, IncomeBonus = 0.08 },
		[6]  = { GrowthBonus = 0.10, IncomeBonus = 0.10 },
		[7]  = { GrowthBonus = 0.12, IncomeBonus = 0.12 },
		[8]  = { GrowthBonus = 0.14, IncomeBonus = 0.14 },
		[9]  = { GrowthBonus = 0.16, IncomeBonus = 0.16 },
		[10] = { GrowthBonus = 0.20, IncomeBonus = 0.20 },
	},
}
