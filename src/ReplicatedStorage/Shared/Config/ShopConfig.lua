return {
	GamePasses = {
		ExtraSlots = {
			Id          = 1791268691,
			Name        = "Extra Display Slots",
			Description = "Unlock 2 additional display slots\n(4 total instead of 2)",
			Robux       = 149,
			Color       = Color3.fromRGB(80, 140, 255),
		},
	},

	DevProducts = {
		QuickBoost = {
			Id          = 3572832983,
			Name        = "Quick Boost",
			Description = "1.5x income + 25% faster evolution\nfor 3 minutes",
			Robux       = 19,
			Color       = Color3.fromRGB(255, 120, 30),
		},
		IncomeBoost = {
			Id          = 3572825025,
			Name        = "Double Earnings",
			Description = "2x income for 10 minutes",
			Robux       = 49,
			Color       = Color3.fromRGB(255, 180, 0),
		},
		RestoreCreature = {
			Id          = 3572832091,
			Name        = "Restore Stolen Creature",
			Description = "Instantly restore the last creature\nthat was stolen from you",
			Robux       = 39,
			Color       = Color3.fromRGB(220, 60, 60),
		},
		InstantShield = {
			Id          = 3572830817,
			Name        = "Instant Shield Reset",
			Description = "Remove your shield cooldown\nand reuse it immediately",
			Robux       = 29,
			Color       = Color3.fromRGB(0, 200, 120),
		},
	},

	-- Gameplay values
	ExtraSlotCount             = 2,    -- bonus slots from gamepass (base 2 + 2 = 4 total)

	IncomeBoostDuration        = 600,  -- seconds (10 minutes)
	IncomeBoostMultiplier      = 2,

	QuickBoostDuration         = 180,  -- seconds (3 minutes)
	QuickBoostIncomeMultiplier = 1.5,
	QuickBoostEvoReduction     = 0.25, -- reduces evo duration by 25% (multiply by 0.75)
}
