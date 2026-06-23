local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local ShopConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ShopConfig)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local SlotConfig = require(game:GetService("ReplicatedStorage").Shared.Config.SlotConfig)

local ShopService = Knit.CreateService({
	Name = "ShopService",
	Client = {
		PurchaseResult = Knit.CreateSignal(), -- fired to buyer: (productKey, success, message)
		BoostUpdated   = Knit.CreateSignal(), -- fired when boost activates: (timeRemaining)
	},
})

-- In-memory only — not persisted (intentional: temporary effects, gamepass re-checked on join)
local gamePassOwners  = {} -- [player] = { ExtraSlots = bool }
local activeBoosts    = {} -- [player] = expireTime (os.clock())  — Double Earnings
local activeQuickBoosts = {} -- [player] = expireTime (os.clock()) — Quick Boost

-- ─────────────────────────────────────────────────────────────
-- Internal
-- ─────────────────────────────────────────────────────────────

local function checkGamePass(player: Player, passId: number): boolean
	if passId == 0 or passId == 1 or passId == 2 or passId == 3 or passId == 4 then
		-- Placeholder ID — skip network call in Studio to avoid errors
		return false
	end
	local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
	return ok and owns or false
end

local function loadPlayerPasses(player: Player)
	gamePassOwners[player] = {
		ExtraSlots = checkGamePass(player, ShopConfig.GamePasses.ExtraSlots.Id),
	}
end

-- ─────────────────────────────────────────────────────────────
-- Knit lifecycle
-- ─────────────────────────────────────────────────────────────

function ShopService:KnitInit()
end

function ShopService:KnitStart()
	for _, player in Players:GetPlayers() do
		task.spawn(loadPlayerPasses, player)
	end

	Players.PlayerAdded:Connect(function(player)
		task.spawn(loadPlayerPasses, player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		gamePassOwners[player]    = nil
		activeBoosts[player]      = nil
		activeQuickBoosts[player] = nil
	end)

	-- Only one ProcessReceipt handler may exist; claim it here
	MarketplaceService.ProcessReceipt = function(receiptInfo)
		return self:_processReceipt(receiptInfo)
	end
end

-- ─────────────────────────────────────────────────────────────
-- ProcessReceipt
-- ─────────────────────────────────────────────────────────────

function ShopService:_processReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		-- Player left — retry later
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local productId = receiptInfo.ProductId
	local NotificationService = Knit.GetService("NotificationService")

	-- Quick Boost (1.5x income + 25% faster evo, 3 min)
	if productId == ShopConfig.DevProducts.QuickBoost.Id then
		activeQuickBoosts[player] = os.clock() + ShopConfig.QuickBoostDuration
		self.Client.BoostUpdated:Fire(player, ShopConfig.QuickBoostDuration)
		NotificationService:Notify(player, "QuickBoostActivated", {
			Duration = ShopConfig.QuickBoostDuration,
		})
		self.Client.PurchaseResult:Fire(player, "QuickBoost", true, "Quick Boost active for 3 minutes!")
		return Enum.ProductPurchaseDecision.PurchaseGranted

	-- Instant Shield Reset
	elseif productId == ShopConfig.DevProducts.InstantShield.Id then
		local DefenseService = Knit.GetService("DefenseService")
		DefenseService:ResetShieldCooldown(player)
		NotificationService:Notify(player, "ShieldCooldownReset", {})
		self.Client.PurchaseResult:Fire(player, "InstantShield", true, "Shield cooldown reset!")
		return Enum.ProductPurchaseDecision.PurchaseGranted

	-- 2x Income Boost
	elseif productId == ShopConfig.DevProducts.IncomeBoost.Id then
		activeBoosts[player] = os.clock() + ShopConfig.IncomeBoostDuration
		self.Client.BoostUpdated:Fire(player, ShopConfig.IncomeBoostDuration)
		NotificationService:Notify(player, "IncomeBoostActivated", {
			Duration = ShopConfig.IncomeBoostDuration,
		})
		self.Client.PurchaseResult:Fire(player, "IncomeBoost", true, "2x boost active for 5 minutes!")
		return Enum.ProductPurchaseDecision.PurchaseGranted

	-- Restore Stolen Creature
	elseif productId == ShopConfig.DevProducts.RestoreCreature.Id then
		local StealService    = Knit.GetService("StealService")
		local CreatureService = Knit.GetService("CreatureService")
		local stolenData = StealService:GetLastStolenCreature(player)

		if stolenData and not CreatureService:HasCreature(player) then
			CreatureService:SpawnFromData(player, {
				Tier          = stolenData.Tier,
				Value         = stolenData.Value,
				DNABonus      = stolenData.DNABonus,
				TierStartTime = stolenData.TierStartTime,
			})
			StealService:ClearLastStolenCreature(player)
			NotificationService:Notify(player, "CreatureRestored", {})
			self.Client.PurchaseResult:Fire(player, "RestoreCreature", true, "Creature restored!")
		else
			-- Can't restore right now — still consume purchase (Roblox policy)
			NotificationService:Notify(player, "RestoreNotAvailable", {})
			self.Client.PurchaseResult:Fire(player, "RestoreCreature", false, "Nothing to restore right now.")
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	-- Gear Robux purchase
	local GearService = Knit.GetService("GearService")
	if GearService:ProcessGearReceipt(player, productId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	-- Unknown product — do not consume
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- ─────────────────────────────────────────────────────────────
-- Public API (called by other services)
-- ─────────────────────────────────────────────────────────────

--- Returns the current income multiplier for a player
--- Double Earnings = 2x, Quick Boost = 1.5x, both active = 2x (take highest)
function ShopService:GetIncomeMultiplier(player: Player): number
	local now = os.clock()
	local hasIncome = activeBoosts[player] and now < activeBoosts[player]
	local hasQuick  = activeQuickBoosts[player] and now < activeQuickBoosts[player]

	if hasIncome then
		return ShopConfig.IncomeBoostMultiplier        -- 2x wins
	elseif hasQuick then
		return ShopConfig.QuickBoostIncomeMultiplier   -- 1.5x
	end
	return 1
end

--- Returns true if Quick Boost is currently active for the player
function ShopService:GetQuickBoostActive(player: Player): boolean
	local expiry = activeQuickBoosts[player]
	return expiry ~= nil and os.clock() < expiry
end

--- Returns true if the player owns the Extra Slots gamepass
function ShopService:HasExtraSlots(player: Player): boolean
	local passes = gamePassOwners[player]
	return passes ~= nil and passes.ExtraSlots == true
end

--- Returns the maximum number of display slots this player may use
function ShopService:GetMaxDisplaySlots(player: Player): number
	local SlotService = Knit.GetService("SlotService")
	local base = SlotService:GetMaxSlots(player)
	if self:HasExtraSlots(player) then
		return base + ShopConfig.ExtraSlotCount
	end
	return base
end

-- ─────────────────────────────────────────────────────────────
-- Client remotes
-- ─────────────────────────────────────────────────────────────

--- Returns the player's current shop state for the GUI to render correctly
function ShopService.Client:GetShopState(player: Player)
	local StealService    = Knit.GetService("StealService")
	local CreatureService = Knit.GetService("CreatureService")

	local boostExpiry = activeBoosts[player]
	local boostRemaining = 0
	if boostExpiry then
		boostRemaining = math.max(0, boostExpiry - os.clock())
	end

	local passes = gamePassOwners[player] or {}
	local stolenData = StealService:GetLastStolenCreature(player)
	local hasCreature = CreatureService:HasCreature(player)

	return {
		OwnsExtraSlots     = passes.ExtraSlots == true,
		BoostRemaining     = boostRemaining,
		CanRestoreCreature = stolenData ~= nil and not hasCreature,
	}
end

return ShopService
