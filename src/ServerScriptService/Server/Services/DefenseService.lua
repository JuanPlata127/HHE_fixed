local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local Trove = require(ReplicatedStorage.Packages.trove)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local BatComponent = require(script.Parent.Parent.Components.BatComponent)

local DefenseService = Knit.CreateService({
	Name = "DefenseService",
	Client = {
		ShieldStateChanged = Knit.CreateSignal(),
		ShieldCooldownUpdated = Knit.CreateSignal(),
		ShieldsBought = Knit.CreateSignal(),      -- fires (ownerUserId, plotModelName)
		ShieldsDeactivated = Knit.CreateSignal(), -- fires (ownerUserId)
	},
})

local shieldActive = {} -- [player] = true  (Q-button dome)
local shieldCooldowns = {} -- [player] = expireTime  (Q-button dome)
local shieldPadActive = {} -- [player] = true  (ShieldPad wall shields)
local shieldPadCooldowns = {} -- [player] = expireTime  (ShieldPad wall shields)
local batTroves = {} -- [player] = Trove  (manages bat tool + BatComponent)

function DefenseService:KnitInit()
end

function DefenseService:KnitStart()
	-- Collision groups so shield walls never push the owner's character
	pcall(function() PhysicsService:RegisterCollisionGroup("Shields") end)
	pcall(function() PhysicsService:RegisterCollisionGroup("ShieldOwner") end)
	PhysicsService:CollisionGroupSetCollidable("Shields", "ShieldOwner", false)

	Players.PlayerRemoving:Connect(function(player)
		-- Reset character collision group if shields were active
		if shieldPadActive[player] then
			local character = player.Character
			if character then
				for _, part in character:GetDescendants() do
					if part:IsA("BasePart") then
						part.CollisionGroup = "Default"
					end
				end
			end
		end

		shieldActive[player] = nil
		shieldCooldowns[player] = nil
		shieldPadActive[player] = nil
		shieldPadCooldowns[player] = nil
		if batTroves[player] then
			batTroves[player]:Destroy()
			batTroves[player] = nil
		end
	end)
end

function DefenseService.Client:ActivateShield(player: Player)
	local DefenseServiceInst = Knit.GetService("DefenseService")
	return DefenseServiceInst:ActivateShield(player)
end

function DefenseService:ActivateShield(player: Player): (boolean, string?)
	-- Already active
	if shieldActive[player] then
		return false, "Shield already active"
	end

	-- Cooldown check
	if shieldCooldowns[player] and tick() < shieldCooldowns[player] then
		local remaining = math.ceil(shieldCooldowns[player] - tick())
		return false, "Shield on cooldown (" .. remaining .. "s)"
	end

	-- Activate shield
	shieldActive[player] = true

	-- Visual: show shields in Workspace/Maps/Plots/<plot>/Shields/
	local PlotService = Knit.GetService("PlotService")
	local plotModel = PlotService:GetPlotModel(player)
	if plotModel then
		local shieldsFolder = plotModel:FindFirstChild("Shields")
		if shieldsFolder then
			for _, part in shieldsFolder:GetChildren() do
				if part:IsA("BasePart") then
					part.Transparency = 0.5
				end
			end
		end
	end

	-- Notify all clients
	for _, p in Players:GetPlayers() do
		self.Client.ShieldStateChanged:Fire(p, player.UserId, true)
	end

	-- Notify player
	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(player, "ShieldActivated", {})

	-- Schedule deactivation
	task.delay(GameConfig.ShieldDuration, function()
		self:_deactivateShield(player)
	end)

	return true, nil
end

function DefenseService:_deactivateShield(player: Player)
	if not shieldActive[player] then
		return
	end

	shieldActive[player] = nil
	shieldCooldowns[player] = tick() + GameConfig.ShieldCooldown

	-- Visual: hide shields (only if ShieldPad is not also active)
	if not shieldPadActive[player] then
		local PlotService = Knit.GetService("PlotService")
		local plotModel = PlotService:GetPlotModel(player)
		if plotModel then
			local shieldsFolder = plotModel:FindFirstChild("Shields")
			if shieldsFolder then
				for _, part in shieldsFolder:GetChildren() do
					if part:IsA("BasePart") then
						part.Transparency = 1
					end
				end
			end
		end
	end

	-- Notify all clients
	if player.Parent then
		for _, p in Players:GetPlayers() do
			self.Client.ShieldStateChanged:Fire(p, player.UserId, false)
		end

		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "ShieldExpired", {})

		self.Client.ShieldCooldownUpdated:Fire(player, GameConfig.ShieldCooldown)
	end
end

-- ShieldPad purchase: deducts coins, activates wall shields for ShieldPadDuration, then cooldown
function DefenseService:BuyShields(player: Player, plotModel: Model): (boolean, string?)
	if shieldPadActive[player] then
		return false, "Shields already active"
	end

	if shieldPadCooldowns[player] and tick() < shieldPadCooldowns[player] then
		local remaining = math.ceil(shieldPadCooldowns[player] - tick())
		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "ShieldPadOnCooldown", { Remaining = remaining })
		return false, "Shield on cooldown"
	end

	local DataService = Knit.GetService("DataService")
	local success = DataService:RemoveCoins(player, GameConfig.ShieldPrice)
	if not success then
		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "NotEnoughCoins", {})
		return false, "Not enough coins"
	end

	shieldPadActive[player] = true

	-- Show Shield parts; assign to "Shields" collision group so they never push the owner
	local shieldsFolder = plotModel:FindFirstChild("Shields")
	if shieldsFolder then
		for _, part in shieldsFolder:GetChildren() do
			if part:IsA("BasePart") then
				part.CollisionGroup = "Shields"
				part.Transparency = 0.4
				part.CanCollide = true
			end
		end
	end

	-- Put owner's character in "ShieldOwner" group so it passes through their own walls
	local character = player.Character
	if character then
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") then
				part.CollisionGroup = "ShieldOwner"
			end
		end
	end

	-- Update ShieldPad ProximityPrompt
	local shieldPad = plotModel:FindFirstChild("ShieldPad")
	if shieldPad then
		local prompt = shieldPad:FindFirstChild("ShieldPrompt", true)
		if prompt then
			prompt.ActionText = "Shield Active!"
			prompt.Enabled = false
		end
	end

	-- Give player the Bat tool and start BatComponent, all tracked by a Trove
	local batTemplate = ReplicatedStorage:FindFirstChild("Bat")
	if batTemplate then
		local trove = Trove.new()
		local bat = trove:Clone(batTemplate)
		bat.Parent = player.Backpack
		trove:Construct(BatComponent, bat, player)
		batTroves[player] = trove
	end

	-- Notify buyer and all clients
	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(player, "ShieldPurchased", {})

	for _, p in Players:GetPlayers() do
		self.Client.ShieldsBought:Fire(p, player.UserId, plotModel.Name)
	end

	-- Schedule deactivation
	task.delay(GameConfig.ShieldPadDuration, function()
		self:_deactivateShieldPad(player, plotModel)
	end)

	return true, nil
end

function DefenseService:_deactivateShieldPad(player: Player, plotModel: Model)
	if not shieldPadActive[player] then return end

	shieldPadActive[player] = nil
	shieldPadCooldowns[player] = tick() + GameConfig.ShieldPadCooldown

	-- Hide Shield parts
	local shieldsFolder = plotModel:FindFirstChild("Shields")
	if shieldsFolder then
		for _, part in shieldsFolder:GetChildren() do
			if part:IsA("BasePart") then
				part.Transparency = 1
				part.CanCollide = false
			end
		end
	end

	-- Re-enable ShieldPad ProximityPrompt
	local shieldPad = plotModel:FindFirstChild("ShieldPad")
	if shieldPad then
		local prompt = shieldPad:FindFirstChild("ShieldPrompt", true)
		if prompt then
			prompt.ActionText = "Buy Shield"
			prompt.Enabled = true
		end
	end

	-- Destroy Bat tool + BatComponent via Trove
	if batTroves[player] then
		batTroves[player]:Destroy()
		batTroves[player] = nil
	end

	if player.Parent then
		-- Restore character collision group to default
		local character = player.Character
		if character then
			for _, part in character:GetDescendants() do
				if part:IsA("BasePart") then
					part.CollisionGroup = "Default"
				end
			end
		end

		-- Tell clients to clean up client BatComponent
		for _, p in Players:GetPlayers() do
			self.Client.ShieldsDeactivated:Fire(p, player.UserId)
		end

		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "ShieldPadExpired", {})
	end
end


function DefenseService:IsShielded(player: Player): boolean
	return shieldActive[player] == true
end

function DefenseService.Client:GetShieldState(player: Player): (boolean, number)
	local DefenseServiceInst = Knit.GetService("DefenseService")
	return DefenseServiceInst:IsShielded(player), DefenseServiceInst:GetCooldownRemaining(player)
end

function DefenseService:GetCooldownRemaining(player: Player): number
	if shieldCooldowns[player] then
		return math.max(0, shieldCooldowns[player] - tick())
	end
	return 0
end

--- Resets the Q-shield cooldown instantly (called by ShopService on InstantShield purchase)
function DefenseService:ResetShieldCooldown(player: Player)
	shieldCooldowns[player] = nil
	if player.Parent then
		self.Client.ShieldCooldownUpdated:Fire(player, 0)
	end
end

return DefenseService
