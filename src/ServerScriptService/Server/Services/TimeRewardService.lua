local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local Config = require(ReplicatedStorage.Modules.PlaytimeRewardConfig)

local TimeRewardService = Knit.CreateService({
	Name = "TimeRewardService",
	Client = {
		StatusUpdated = Knit.CreateSignal(), -- fires (statusArray) khi playtime thay đổi
	},
})

-- ── Helpers ──────────────────────────────────────────────────

local function getData(player: Player)
	return Knit.GetService("DataService"):GetData(player)
end

local function buildStatus(data): { any }
	local playTime     = data.PlayTime or 0
	local claimed      = data.ClaimedTimeRewards or {}
	local status = {}
	for i, reward in ipairs(Config) do
		local isClaimed   = table.find(claimed, i) ~= nil
		local timeNeeded  = reward.Minutes * 60
		status[i] = {
			Index     = i,
			Minutes   = reward.Minutes,
			Amount    = reward.Amount,
			Claimed   = isClaimed,
			CanClaim  = not isClaimed and playTime >= timeNeeded,
			Remaining = math.max(0, timeNeeded - playTime),
		}
	end
	return status
end

-- ── Client RPC ───────────────────────────────────────────────

function TimeRewardService.Client:GetStatus(player: Player)
	local data = getData(player)
	if not data then return {} end
	return buildStatus(data)
end

function TimeRewardService.Client:ClaimReward(player: Player, index: number): boolean
	local data = getData(player)
	if not data then return false end

	local reward = Config[index]
	if not reward then return false end

	if not data.ClaimedTimeRewards then data.ClaimedTimeRewards = {} end
	if table.find(data.ClaimedTimeRewards, index) then
		Knit.GetService("NotificationService"):Notify(player, "TimeRewardAlreadyClaimed")
		return false
	end

	local playTime = data.PlayTime or 0
	local timeNeeded = reward.Minutes * 60
	if playTime < timeNeeded then
		Knit.GetService("NotificationService"):Notify(player, "TimeRewardNotReady", {
			Remaining = timeNeeded - playTime,
		})
		return false
	end

	-- Cấp coins
	Knit.GetService("DataService"):AddCoins(player, reward.Amount)
	table.insert(data.ClaimedTimeRewards, index)

	Knit.GetService("NotificationService"):Notify(player, "TimeRewardClaimed", {
		Amount = reward.Amount,
	})

	-- Gửi status mới về client
	local status = buildStatus(data)
	self.StatusUpdated:Fire(player, status)

	return true
end

-- ── Lifecycle ─────────────────────────────────────────────────

function TimeRewardService:KnitInit() end

function TimeRewardService:KnitStart()
	local function startTracking(player: Player)
		-- Tạo IntValue để client theo dõi PlayTime
		local playTimeVal = Instance.new("IntValue")
		playTimeVal.Name = "PlayTime"
		playTimeVal.Parent = player

		-- Tick mỗi giây
		task.spawn(function()
			-- Đợi data load xong trước khi bắt đầu đếm
			local data
			while player.Parent do
				data = getData(player)
				if data then break end
				task.wait(0.5)
			end
			if not player.Parent then return end

			while player.Parent do
				task.wait(1)
				data.PlayTime = (data.PlayTime or 0) + 1
				playTimeVal.Value = data.PlayTime

				-- Fire status update mỗi 15 giây để update countdown
				if data.PlayTime % 15 == 0 then
					self.Client.StatusUpdated:Fire(player, buildStatus(data))
				end
			end
		end)

		-- Gửi status ban đầu sau khi data load
		task.delay(2, function()
			if player.Parent then
				local data = getData(player)
				if data then
					playTimeVal.Value = data.PlayTime or 0
					self.Client.StatusUpdated:Fire(player, buildStatus(data))
				end
			end
		end)
	end

	Players.PlayerAdded:Connect(startTracking)
	for _, player in Players:GetPlayers() do
		task.spawn(startTracking, player)
	end
end

return TimeRewardService
