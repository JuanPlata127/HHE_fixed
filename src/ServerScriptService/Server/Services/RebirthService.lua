local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit      = require(ReplicatedStorage.Packages.knit)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local RebirthService = Knit.CreateService({
	Name = "RebirthService",
	Client = {
		RebirthUpdated = Knit.CreateSignal(), -- (rebirths: number, nextCost: number?)
	},
})

local MAX_REBIRTHS = #GameConfig.RebirthCosts

local function getProfile(player: Player)
	return Knit.GetService("DataService"):GetProfile(player)
end

local function getRebirths(player: Player): number
	local profile = getProfile(player)
	if not profile then return 0 end
	return profile.Data.Rebirths or 0
end

-- Tổng % giảm evolve time theo số rebirth
function RebirthService:GetEvoReduction(player: Player): number
	local rebirths = getRebirths(player)
	return math.min(rebirths * GameConfig.RebirthEvoReduction, 0.80) -- tối đa 80%
end

-- Client RPC: thực hiện rebirth
function RebirthService.Client:DoRebirth(player: Player)
	local NotificationService = Knit.GetService("NotificationService")
	local DataService         = Knit.GetService("DataService")
	local ProgressionService  = Knit.GetService("ProgressionService")

	local profile = getProfile(player)
	if not profile then return end

	local current = profile.Data.Rebirths or 0
	if current >= MAX_REBIRTHS then
		NotificationService:Notify(player, "RebirthMaxed", {})
		return
	end

	local cost = GameConfig.RebirthCosts[current + 1]
	local xp   = ProgressionService:GetXP(player)

	if xp < cost then
		NotificationService:Notify(player, "RebirthNotEnoughXP", { Cost = cost, Have = xp })
		return
	end

	-- Trừ XP và tăng rebirth
	ProgressionService:SpendXP(player, cost)
	profile.Data.Rebirths = current + 1

	local nextCost = GameConfig.RebirthCosts[profile.Data.Rebirths + 1]
	NotificationService:Notify(player, "RebirthSuccess", { Count = profile.Data.Rebirths })
	self.RebirthUpdated:Fire(player, profile.Data.Rebirths, nextCost)
end

-- Gửi state ban đầu khi player join
function RebirthService:SendInitial(player: Player)
	local rebirths = getRebirths(player)
	local nextCost = GameConfig.RebirthCosts[rebirths + 1]
	self.Client.RebirthUpdated:Fire(player, rebirths, nextCost)
end

function RebirthService:KnitInit() end

function RebirthService:KnitStart()
	local Players = game:GetService("Players")
	Players.PlayerAdded:Connect(function(player)
		task.delay(3, function()
			if player.Parent then
				self:SendInitial(player)
			end
		end)
	end)
end

return RebirthService
