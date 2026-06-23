-- Slot upgrade tiers purchasable with coins.
-- Index = upgrade level (1 = first upgrade, 2 = second upgrade, etc.)
-- Players start with 2 slots by default (GameConfig.MaxDisplayCreatures).
return {
	DefaultSlots = 2,

	Upgrades = {
		{ Slots = 3, Price = 50000  },
		{ Slots = 4, Price = 100000 },
	},
}
