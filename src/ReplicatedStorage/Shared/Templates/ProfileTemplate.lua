return {
	Coins = 0,
	DNAProgress = 0,
	TutorialDone = false,
	XP    = 0,
	Level = 1,
	-- Saved per-session creature state (nil = no creature)
	ActiveCreature = nil,  -- {Tier, Value, DNABonus, TierElapsed}
	DisplaySlots   = {},   -- {["1"..="4"] = {Tier, Value, DNABonus, TierElapsed}}
	Stats = {
		TotalStolen = 0,
		TotalLost = 0,
		TotalHatched = 0,
		TotalSold = 0,
	},
	SlotLevel = 0,
	Rebirths = 0,
	PlayTime = 0,
	ClaimedTimeRewards = {},
	OwnedGears = {},
	QuestsLastReset = 0,
	Quests = {
		{ Id = "earn_coins",       Progress = 0, Claimed = false },
		{ Id = "evolve_creatures", Progress = 0, Claimed = false },
		{ Id = "defend_once",      Progress = 0, Claimed = false },
	},
}
