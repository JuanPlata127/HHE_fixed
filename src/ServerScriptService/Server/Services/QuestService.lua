local Players = game:GetService("Players")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local QuestConfig = require(game:GetService("ReplicatedStorage").Shared.Config.QuestConfig)

local QuestService = Knit.CreateService({
	Name = "QuestService",
	Client = {
		QuestsLoaded   = Knit.CreateSignal(), -- fires (questStateArray) on join
		QuestProgress  = Knit.CreateSignal(), -- fires (questId, progress, target)
		QuestCompleted = Knit.CreateSignal(), -- fires (questId) when progress >= target
		QuestClaimed   = Knit.CreateSignal(), -- fires (questId, rewards) on successful claim
	},
})

-- Build a lookup table: questId → config row
local questById = {}
for _, cfg in QuestConfig do
	questById[cfg.Id] = cfg
end

-- ── Helpers ──────────────────────────────────────────────────

local function getData(player: Player)
	local DataService = Knit.GetService("DataService")
	return DataService:GetData(player)
end

local function getQuestData(player: Player)
	local data = getData(player)
	if not data then return nil end
	return data.Quests
end

local function findQuestSlot(quests: { any }, questId: string)
	for _, slot in quests do
		if slot.Id == questId then
			return slot
		end
	end
	return nil
end

-- Trả về ngày UTC dạng "YYYYMMDD", dùng để so sánh ngày reset
local function utcDateKey(): string
	local t = os.date("!*t") :: any
	return string.format("%04d%02d%02d", t.year, t.month, t.day)
end

-- Unix timestamp của midnight UTC hôm nay + 1 ngày (để client đếm ngược)
local function nextMidnightUTC(): number
	local now = os.time()
	local t = os.date("!*t", now) :: any
	local elapsedToday = t.hour * 3600 + t.min * 60 + t.sec
	return now + (86400 - elapsedToday)
end

local function resetQuests(data: any)
	data.QuestsLastReset = utcDateKey() -- lưu dạng "20241128"
	for _, slot in data.Quests do
		slot.Progress = 0
		slot.Claimed  = false
	end
end

-- ── Tracking ─────────────────────────────────────────────────

function QuestService:_trackProgress(player: Player, questType: string, amount: number?)
	local quests = getQuestData(player)
	if not quests then return end

	for _, slot in quests do
		local cfg = questById[slot.Id]
		if not cfg or cfg.Type ~= questType then continue end
		if slot.Claimed then continue end
		if slot.Progress >= cfg.Target then continue end

		slot.Progress = math.min(math.floor(slot.Progress + (amount or 1)), cfg.Target)

		self.Client.QuestProgress:Fire(player, slot.Id, slot.Progress, cfg.Target)

		if slot.Progress >= cfg.Target then
			self.Client.QuestCompleted:Fire(player, slot.Id)
		end
	end
end

-- ── Client RPC ───────────────────────────────────────────────

function QuestService.Client:ClaimReward(player: Player, questId: string)
	local quests = getQuestData(player)
	if not quests then return end

	local slot = findQuestSlot(quests, questId)
	local cfg = questById[questId]
	if not slot or not cfg then return end

	-- Must be complete and not yet claimed
	if slot.Progress < cfg.Target then return end
	if slot.Claimed then return end

	-- Grant rewards
	local DataService = Knit.GetService("DataService")
	if cfg.Reward.Coins then
		DataService:AddCoins(player, cfg.Reward.Coins)
	end
	if cfg.Reward.XP then
		local ProgressionService = Knit.GetService("ProgressionService")
		ProgressionService:AddXP(player, cfg.Reward.XP, "Quest")
	end

	-- Mark claimed; progress stays until next daily reset
	slot.Claimed = true

	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(player, "QuestClaimed", cfg.Reward)

	QuestService.Client.QuestClaimed:Fire(player, questId, cfg.Reward)
end

-- ── Lifecycle ────────────────────────────────────────────────

function QuestService:KnitInit()
end

function QuestService:KnitStart()
	local DataService     = Knit.GetService("DataService")
	local CreatureService = Knit.GetService("CreatureService")
	local StealService    = Knit.GetService("StealService")
	local AIService       = Knit.GetService("AIService")

	-- Send initial quest state after profile loads
	Players.PlayerAdded:Connect(function(player)
		task.delay(2, function()
			if not player.Parent then return end
			local data = DataService:GetData(player)
			if not data or not data.Quests then return end

			-- Reset nếu sang ngày UTC mới
			local lastReset = tostring(data.QuestsLastReset or "")
			if lastReset ~= utcDateKey() then
				resetQuests(data)
			end

			-- Build state table: include target and claimed status from config
			local state = {}
			for _, slot in data.Quests do
				local cfg = questById[slot.Id]
				if cfg then
					table.insert(state, {
						Id       = slot.Id,
						Progress = slot.Progress,
						Target   = cfg.Target,
						Claimed  = slot.Claimed,
						Reward   = cfg.Reward,
						Stars    = cfg.Stars,
						Title    = cfg.Title,
					})
				end
			end
			self.Client.QuestsLoaded:Fire(player, state, nextMidnightUTC())
		end)
	end)

	-- Track coin earnings
	DataService._OnCoinsAdded:Connect(function(player, amount)
		self:_trackProgress(player, "EarnCoins", amount)
	end)

	-- Track evolutions
	CreatureService._OnCreatureEvolved:Connect(function(player, _newTier)
		self:_trackProgress(player, "EvolveCreature", 1)
	end)

	-- Track successful defenses (shield stopped a player steal)
	StealService._OnDefendSuccess:Connect(function(player)
		self:_trackProgress(player, "DefendCreature", 1)
	end)

	-- Track AI thief kills
	AIService._OnAIThiefKilled:Connect(function(player)
		self:_trackProgress(player, "DefendCreature", 1)
	end)
end

return QuestService
