local Players = game:GetService("Players")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local ProgressionService = Knit.CreateService({
	Name = "ProgressionService",
	Client = {
		XPUpdated = Knit.CreateSignal(), -- (xp, level, xpToNext, xpGained)
		LevelUp   = Knit.CreateSignal(), -- (newLevel)
	},
})

-- ── Helpers ──────────────────────────────────────────────────

local function getLevelFromXP(xp: number): number
	local thresholds = GameConfig.LevelThresholds
	local level = 1
	for i, threshold in thresholds do
		if xp >= threshold then
			level = i
		else
			break
		end
	end
	return math.min(level, #thresholds)
end

local function getXPToNext(xp: number, level: number): number
	local thresholds = GameConfig.LevelThresholds
	if level >= #thresholds then return 0 end
	return thresholds[level + 1] - xp
end

-- ── Public API ───────────────────────────────────────────────

function ProgressionService:KnitInit()
end

function ProgressionService:KnitStart()
	-- Sync initial state to each player once their data is loaded
	Players.PlayerAdded:Connect(function(player)
		-- Wait briefly for DataService to load the profile
		task.delay(2, function()
			if not player.Parent then return end
			local data = Knit.GetService("DataService"):GetData(player)
			if not data then return end
			local xp    = data.XP    or 0
			local level = data.Level or 1
			self.Client.XPUpdated:Fire(player, xp, level, getXPToNext(xp, level), 0)
		end)
	end)
end

-- Add XP to a player, level up if threshold crossed
function ProgressionService:AddXP(player: Player, amount: number, reason: string?)
	local DataService = Knit.GetService("DataService")
	local data = DataService:GetData(player)
	if not data then return end

	local oldXP   = data.XP    or 0
	local oldLevel = data.Level or 1

	local newXP   = oldXP + amount
	local newLevel = getLevelFromXP(newXP)

	data.XP    = newXP
	data.Level = newLevel

	local xpToNext = getXPToNext(newXP, newLevel)
	self.Client.XPUpdated:Fire(player, newXP, newLevel, xpToNext, amount, reason)

	if newLevel > oldLevel then
		self.Client.LevelUp:Fire(player, newLevel)
		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "LevelUp", { Level = newLevel })
	end
end

function ProgressionService:GetLevel(player: Player): number
	local data = Knit.GetService("DataService"):GetData(player)
	if not data then return 1 end
	return data.Level or 1
end

function ProgressionService:GetXP(player: Player): number
	local data = Knit.GetService("DataService"):GetData(player)
	if not data then return 0 end
	return data.XP or 0
end

function ProgressionService:SpendXP(player: Player, amount: number): boolean
	local DataService = Knit.GetService("DataService")
	local data = DataService:GetData(player)
	if not data or (data.XP or 0) < amount then return false end
	data.XP -= amount
	self.Client.XPUpdated:Fire(player, data.XP, data.Level or 1,
		GameConfig.LevelThresholds[(data.Level or 1) + 1] or data.XP, 0, nil)
	return true
end

-- Returns the benefit table for the player's current level
function ProgressionService:GetLevelBenefits(player: Player): { GrowthBonus: number, IncomeBonus: number }
	local level = self:GetLevel(player)
	return GameConfig.LevelBenefits[level] or { GrowthBonus = 0, IncomeBonus = 0 }
end

return ProgressionService
