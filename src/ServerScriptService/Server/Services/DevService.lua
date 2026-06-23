local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Knit = require(ReplicatedStorage.Packages.knit)

local DevService = Knit.CreateService({
	Name   = "DevService",
	Client = {},
})

local AUTHORIZED_IDS = {
	141633828, -- juanpatin (Platuti_09)
}

local function isAuthorized(player)
	for _, id in pairs(AUTHORIZED_IDS) do
		if player.UserId == id then return true end
	end
	return false
end

function DevService.Client:IsAuthorized(player)
	return isAuthorized(player)
end

function DevService.Client:ResetData(player)
	if not isAuthorized(player) then return false end

	local DataService        = Knit.GetService("DataService")
	local CreatureService    = Knit.GetService("CreatureService")
	local DisplayService     = Knit.GetService("DisplayService")
	local PlotService        = Knit.GetService("PlotService")
	local ProgressionService = Knit.GetService("ProgressionService")
	local RebirthService     = Knit.GetService("RebirthService")

	pcall(function() DisplayService:StopCarrying(player) end)

	pcall(function()
		local plotModel = PlotService:GetPlotModel(player)
		if plotModel then
			for padIndex = 1, 4 do
				local slots = DisplayService:GetDisplaySlots(player)
				if slots[padIndex] then
					DisplayService:SellDisplayCreature(player, plotModel, padIndex)
				end
			end
		end
	end)

	pcall(function()
		if CreatureService:HasCreature(player) then
			CreatureService:RemoveCreature(player)
		end
	end)

	pcall(function()
		local gearsFolder = player:FindFirstChild("Gears")
		if gearsFolder then
			for _, tag in pairs(gearsFolder:GetChildren()) do
				tag:Destroy()
			end
		end
		local backpack = player:FindFirstChild("Backpack")
		if backpack then
			for _, tool in pairs(backpack:GetChildren()) do
				if tool:IsA("Tool") then tool:Destroy() end
			end
		end
	end)

	local profile = DataService:GetProfile(player)
	if not profile then return false end

	local data = profile.Data
	data.Coins              = 0
	data.DNAProgress        = 0
	data.TutorialDone       = false
	data.XP                 = 0
	data.Level              = 1
	data.ActiveCreature     = nil
	data.DisplaySlots       = {}
	data.SlotLevel          = 0
	data.Rebirths           = 0
	data.PlayTime           = 0
	data.ClaimedTimeRewards = {}
	data.OwnedGears         = {}
	data.QuestsLastReset    = 0
	data.Stats              = { TotalStolen = 0, TotalLost = 0, TotalHatched = 0, TotalSold = 0 }
	data.Quests             = {
		{ Id = "earn_coins",       Progress = 0, Claimed = false },
		{ Id = "evolve_creatures", Progress = 0, Claimed = false },
		{ Id = "defend_once",      Progress = 0, Claimed = false },
	}

	DataService.Client.DataLoaded:Fire(player, data)
	DataService.Client.CoinsUpdated:Fire(player, 0)
	DataService.Client.TutorialStatus:Fire(player, false)

	ProgressionService:AddXP(player, 0, "Reset")
	RebirthService:SendInitial(player)

	print(string.format("[DevService] Data reset for %s (%d)", player.Name, player.UserId))
	return true
end

function DevService.Client:AddCoins(player, amount)
	if not isAuthorized(player) then return false end
	if type(amount) ~= "number" or amount <= 0 or amount > 1000000 then return false end
	local DataService = Knit.GetService("DataService")
	DataService:AddCoins(player, math.floor(amount))
	print(string.format("[DevService] +%d coins for %s", amount, player.Name))
	return true
end

function DevService.Client:AddXP(player, amount)
	if not isAuthorized(player) then return false end
	if type(amount) ~= "number" or amount <= 0 or amount > 1000000 then return false end
	local ProgressionService = Knit.GetService("ProgressionService")
	ProgressionService:AddXP(player, math.floor(amount), "Dev")
	print(string.format("[DevService] +%d XP for %s", amount, player.Name))
	return true
end

function DevService:KnitInit() end
function DevService:KnitStart() end

return DevService
