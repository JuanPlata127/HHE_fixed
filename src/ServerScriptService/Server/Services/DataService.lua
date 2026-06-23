local Players = game:GetService("Players")
local ServerScriptService = game:GetService("ServerScriptService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local ProfileStore = require(ServerScriptService.Packages.profilestore)
local Trove = require(game:GetService("ReplicatedStorage").Packages.trove)
local ProfileTemplate = require(game:GetService("ReplicatedStorage").Shared.Templates.ProfileTemplate)

local DataService = Knit.CreateService({
	Name = "DataService",
	Client = {
		DataLoaded = Knit.CreateSignal(),
		CoinsUpdated = Knit.CreateSignal(),
		TutorialStatus = Knit.CreateSignal(), -- fires (isDone) on load
	},
})

local store = nil
local profiles = {}
local playerTroves = {}

local _coinsAddedEvent = Instance.new("BindableEvent")
DataService._OnCoinsAdded = _coinsAddedEvent.Event

function DataService:KnitInit()
	store = ProfileStore.New("PlayerData_v8", ProfileTemplate)
end

function DataService:KnitStart()
	Players.PlayerAdded:Connect(function(player)
		self:_loadProfile(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:_releaseProfile(player)
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			self:_releaseProfile(player)
		end
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:_loadProfile(player)
		end)
	end
end

function DataService:_loadProfile(player: Player)
	local profile = store:StartSessionAsync(`{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if profile == nil then
		player:Kick("Failed to load data. Please rejoin.")
		return
	end

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	profile:Reconcile()

	local trove = Trove.new()
	playerTroves[player] = trove

	trove:Add(profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		if playerTroves[player] then
			playerTroves[player]:Destroy()
			playerTroves[player] = nil
		end
		if player.Parent == Players then
			player:Kick("Session ended. Please rejoin.")
		end
	end))

	profiles[player] = profile

	self.Client.DataLoaded:Fire(player, profile.Data)
	self.Client.CoinsUpdated:Fire(player, profile.Data.Coins)
	self.Client.TutorialStatus:Fire(player, profile.Data.TutorialDone == true)
end

function DataService:_releaseProfile(player: Player)
	local profile = profiles[player]
	if profile then
		-- Save creature + display state before ending session
		local ok, err = pcall(function()
			local CreatureService = Knit.GetService("CreatureService")
			local DisplayService  = Knit.GetService("DisplayService")

			-- Pedestal creature
			local creature = CreatureService:GetCreature(player)
			if creature then
				profile.Data.ActiveCreature = {
					Tier        = creature.Tier,
					Value       = creature.Value,
					DNABonus    = creature.DNABonus,
					TierElapsed = tick() - creature.TierStartTime,
					ModelName   = creature.ModelName or "",
				}
			else
				profile.Data.ActiveCreature = nil
			end

			-- Display pad creatures
			local slotsData = {}
			local slots = DisplayService:GetDisplaySlots(player)
			for padIndex, slot in slots do
				slotsData[tostring(padIndex)] = {
					Tier        = slot.Tier,
					Value       = slot.Value,
					DNABonus    = slot.DNABonus,
					TierElapsed = tick() - (slot.TierStartTime or tick()),
					ModelName   = slot.ModelName or "",
				}
			end
			profile.Data.DisplaySlots = slotsData
		end)
		if not ok then
			warn("[DataService] Failed to save creature state for", player.Name, ":", err)
		end

		profile:EndSession()
	end
	profiles[player] = nil

	if playerTroves[player] then
		playerTroves[player]:Destroy()
		playerTroves[player] = nil
	end
end

function DataService:GetProfile(player: Player)
	return profiles[player]
end

function DataService:GetData(player: Player)
	local profile = profiles[player]
	if profile then
		return profile.Data
	end
	return nil
end

function DataService:IsLoaded(player: Player): boolean
	return profiles[player] ~= nil
end

function DataService:AddCoins(player: Player, amount: number)
	local profile = profiles[player]
	if not profile then
		return
	end
	profile.Data.Coins += amount
	self.Client.CoinsUpdated:Fire(player, profile.Data.Coins)
	_coinsAddedEvent:Fire(player, amount)
end

function DataService:RemoveCoins(player: Player, amount: number): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	if profile.Data.Coins < amount then
		return false
	end
	profile.Data.Coins -= amount
	self.Client.CoinsUpdated:Fire(player, profile.Data.Coins)
	return true
end

function DataService:GetCoins(player: Player): number
	local profile = profiles[player]
	if profile then
		return profile.Data.Coins
	end
	return 0
end

function DataService:SetDNAProgress(player: Player, value: number)
	local profile = profiles[player]
	if profile then
		profile.Data.DNAProgress = value
	end
end

function DataService:GetDNAProgress(player: Player): number
	local profile = profiles[player]
	if profile then
		return profile.Data.DNAProgress or 0
	end
	return 0
end

function DataService.Client:MarkTutorialDone(player: Player)
	local profile = profiles[player]
	if profile then
		profile.Data.TutorialDone = true
	end
end

function DataService:IncrementStat(player: Player, statName: string, amount: number?)
	local profile = profiles[player]
	if profile and profile.Data.Stats[statName] ~= nil then
		profile.Data.Stats[statName] += (amount or 1)
	end
end

return DataService
