local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local SlotConfig = require(ReplicatedStorage.Shared.Config.SlotConfig)

local SlotService = Knit.CreateService({
	Name = "SlotService",
	Client = {
		SlotLevelUpdated = Knit.CreateSignal(), -- (newLevel: number)
	},
})

-- Indices of pads unlocked at each SlotLevel (level = index into SlotConfig.Upgrades)
local PAD_UNLOCK = {
	[1] = 3, -- SlotLevel 1 → unlock Slot3
	[2] = 4, -- SlotLevel 2 → unlock Slot4
}

local function applyPadVisuals(plotModel: Model, slotLevel: number)
	local slotAdded = plotModel:FindFirstChild("SlotAdded")
	if not slotAdded then return end

	for level, padIndex in PAD_UNLOCK do
		if slotLevel >= level then
			local pad = slotAdded:FindFirstChild("Slot" .. padIndex)
			if pad then
				for _, part in pad:GetDescendants() do
					if part:IsA("BasePart") then
						part.Transparency = 0
						part.CanCollide   = true
					end
				end
				if pad:IsA("BasePart") then
					pad.Transparency = 0
					pad.CanCollide   = true
				end
				local spawnPart = pad:FindFirstChild("Spawn")
				local prompt = spawnPart and spawnPart:FindFirstChildWhichIsA("ProximityPrompt")
				if prompt then
					prompt.Enabled = true
				end
			end
		end
	end
end

function SlotService:GetSlotLevel(player: Player): number
	local DataService = Knit.GetService("DataService")
	local data = DataService:GetData(player)
	return (data and data.SlotLevel) or 0
end

function SlotService:GetMaxSlots(player: Player): number
	local level = self:GetSlotLevel(player)
	local upgrade = SlotConfig.Upgrades[level]
	return upgrade and upgrade.Slots or SlotConfig.DefaultSlots
end

function SlotService:BuySlot(player: Player): (boolean, string)
	local DataService = Knit.GetService("DataService")
	local data = DataService:GetData(player)
	if not data then return false, "Data not loaded" end

	local nextLevel = (data.SlotLevel or 0) + 1
	local upgrade = SlotConfig.Upgrades[nextLevel]
	if not upgrade then return false, "Max slots reached" end

	if not DataService:RemoveCoins(player, upgrade.Price) then
		return false, "Not enough coins"
	end

	data.SlotLevel = nextLevel

	local PlotService = Knit.GetService("PlotService")
	local plotModel = PlotService:GetPlotModel(player)
	if plotModel then
		applyPadVisuals(plotModel, nextLevel)
	end

	self.Client.SlotLevelUpdated:Fire(player, nextLevel)
	return true, ""
end

function SlotService.Client:BuySlot(player: Player): (boolean, string)
	return self.Server:BuySlot(player)
end

function SlotService:KnitInit() end

function SlotService:KnitStart()
	local DataService = Knit.GetService("DataService")
	local PlotService = Knit.GetService("PlotService")

	local function restoreForPlayer(player: Player)
		-- Wait for data to load
		while player.Parent and not DataService:IsLoaded(player) do
			task.wait(0.2)
		end
		if not player.Parent then return end

		local slotLevel = self:GetSlotLevel(player)
		if slotLevel == 0 then return end

		-- Wait for plot to be assigned
		while player.Parent and not PlotService:GetPlotModel(player) do
			task.wait(0.2)
		end
		if not player.Parent then return end

		applyPadVisuals(PlotService:GetPlotModel(player), slotLevel)
	end

	for _, player in Players:GetPlayers() do
		task.spawn(restoreForPlayer, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(restoreForPlayer, player)
	end)
end

return SlotService
