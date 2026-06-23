local Players = game:GetService("Players")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local Timer = require(game:GetService("ReplicatedStorage").Packages.timer)

local StealService = Knit.CreateService({
	Name = "StealService",
	Client = {
		StealStarted = Knit.CreateSignal(),
		StealCancelled = Knit.CreateSignal(),
		StealSucceeded = Knit.CreateSignal(),
		StealFailed = Knit.CreateSignal(),
		StealProgress = Knit.CreateSignal(),
		StealAlertFired = Knit.CreateSignal(), -- fired to the victim when steal begins
		StealEnded = Knit.CreateSignal(),      -- fired to the victim when steal ends (cancelled or succeeded)
	},
})

local _defendSuccessEvent = Instance.new("BindableEvent")
StealService._OnDefendSuccess = _defendSuccessEvent.Event

local activeAttempts = {} -- [attacker] = { target, startTime }
local stealLocks = {} -- [target] = attacker (mutex)
local cooldowns = {} -- [player] = expireTime
local lastStolenCreature = {} -- [victim] = stolenData (for RestoreCreature product)
local postEvolveImmunity = {} -- [player] = expireTime
local proximityTimer = nil

function StealService:KnitInit()
end

function StealService:KnitStart()
	proximityTimer = Timer.simple(GameConfig.StealProximityCheckInterval, function()
		self:_checkProximityAndProgress()
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:_cancelAttempt(player)
		cooldowns[player] = nil
		lastStolenCreature[player] = nil
		postEvolveImmunity[player] = nil
		-- Release any lock this player had as a target
		if stealLocks[player] then
			stealLocks[player] = nil
		end
	end)

	-- Cancel active steal as soon as attacker starts dying/resetting.
	-- Humanoid.Died fires earliest (before CharacterRemoving), so we hook it on
	-- every new character to close the race window with the proximity timer.
	local function watchAttackerReset(player: Player)
		player.CharacterRemoving:Connect(function()
			if activeAttempts[player] then
				self:_cancelAttempt(player)
			end
		end)
		player.CharacterAdded:Connect(function(character)
			local humanoid = character:WaitForChild("Humanoid", 5)
			if not humanoid then return end
			humanoid.Died:Connect(function()
				if activeAttempts[player] then
					self:_cancelAttempt(player)
				end
			end)
		end)
	end

	Players.PlayerAdded:Connect(watchAttackerReset)
	for _, player in Players:GetPlayers() do
		watchAttackerReset(player)
	end
end

function StealService.Client:StartSteal(player: Player, targetUserId: number)
	local StealServiceInst = Knit.GetService("StealService")
	StealServiceInst:StartSteal(player, targetUserId)
end

function StealService.Client:CancelSteal(player: Player)
	local StealServiceInst = Knit.GetService("StealService")
	StealServiceInst:CancelSteal(player)
end

function StealService:StartSteal(attacker: Player, targetUserId: number)
	-- Find target player
	local target = nil
	for _, p in Players:GetPlayers() do
		if p.UserId == targetUserId then
			target = p
			break
		end
	end

	if not target or target == attacker then
		self.Client.StealFailed:Fire(attacker, "Invalid target")
		return
	end

	-- Already attempting
	if activeAttempts[attacker] then
		self.Client.StealFailed:Fire(attacker, "Already stealing")
		return
	end

	-- Cooldown check
	if cooldowns[attacker] and tick() < cooldowns[attacker] then
		self.Client.StealFailed:Fire(attacker, "On cooldown")
		return
	end

	-- Target has creature?
	local CreatureService = Knit.GetService("CreatureService")
	if not CreatureService:HasCreature(target) then
		self.Client.StealFailed:Fire(attacker, "No creature to steal")
		return
	end

	-- Attacker already carrying something?
	local DisplayService = Knit.GetService("DisplayService")
	if DisplayService:IsCarrying(attacker) then
		self.Client.StealFailed:Fire(attacker, "Already carrying a creature")
		return
	end

	-- Shield check
	local DefenseService = Knit.GetService("DefenseService")
	if DefenseService:IsShielded(target) then
		self.Client.StealFailed:Fire(attacker, "Target is shielded")
		return
	end

	-- Post-evolve immunity check
	if postEvolveImmunity[target] and tick() < postEvolveImmunity[target] then
		self.Client.StealFailed:Fire(attacker, "Target just evolved")
		return
	end

	-- Mutex lock check
	if stealLocks[target] then
		self.Client.StealFailed:Fire(attacker, "Someone else is stealing")
		return
	end

	-- Proximity check
	if not self:_isInRange(attacker, target) then
		self.Client.StealFailed:Fire(attacker, "Too far away")
		return
	end

	-- Tính steal duration theo tier của creature
	local creature = CreatureService:GetCreature(target)
	local tierDurations = GameConfig.StealDurationByTier
	local stealDuration = (creature and tierDurations[creature.Tier]) or GameConfig.StealDuration

	-- Lock and start
	stealLocks[target] = attacker
	activeAttempts[attacker] = {
		target = target,
		startTime = tick(),
		duration = stealDuration,
	}

	self.Client.StealStarted:Fire(attacker, targetUserId, stealDuration)

	-- Alert target: notification + dedicated signal for screen flash + sound
	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(target, "StealAttempt", {
		AttackerName = attacker.DisplayName,
	})
	self.Client.StealAlertFired:Fire(target)
end

function StealService:CancelSteal(attacker: Player)
	self:_cancelAttempt(attacker)
end

function StealService:_cancelAttempt(attacker: Player)
	local attempt = activeAttempts[attacker]
	if not attempt then
		return
	end

	-- Reset safety bar on target creature
	local CreatureService = Knit.GetService("CreatureService")
	CreatureService:UpdateSafetyProgress(attempt.target, 1)

	-- Release lock
	if stealLocks[attempt.target] == attacker then
		stealLocks[attempt.target] = nil
	end

	-- XP for defender (kept their creature)
	local ProgressionService = Knit.GetService("ProgressionService")
	ProgressionService:AddXP(attempt.target, GameConfig.XP_DefendSuccess, "Defend")

	self.Client.StealEnded:Fire(attempt.target)
	activeAttempts[attacker] = nil
	self.Client.StealCancelled:Fire(attacker)
end

function StealService:_checkProximityAndProgress()
	local now = tick()

	for attacker, attempt in activeAttempts do
		if not attacker.Parent or not attacker.Character then
			self:_cancelAttempt(attacker)
			continue
		end

		-- Cancel if attacker's humanoid is dead or missing (reset mid-steal)
		local humanoid = attacker.Character:FindFirstChildOfClass("Humanoid")
		if not humanoid or humanoid.Health <= 0 then
			self:_cancelAttempt(attacker)
			continue
		end

		if not attempt.target.Parent then
			self:_cancelAttempt(attacker)
			continue
		end

		-- Shield check (could activate during steal)
		local DefenseService = Knit.GetService("DefenseService")
		if DefenseService:IsShielded(attempt.target) then
			self.Client.StealFailed:Fire(attacker, "Target activated shield")
			local NotificationService = Knit.GetService("NotificationService")
			NotificationService:Notify(attacker, "StealInterrupted", { Reason = "target activated shield" })
			_defendSuccessEvent:Fire(attempt.target)
			self:_cancelAttempt(attacker)
			continue
		end

		-- Proximity check
		if not self:_isInRange(attacker, attempt.target) then
			self.Client.StealFailed:Fire(attacker, "Moved too far")
			local NotificationService = Knit.GetService("NotificationService")
			NotificationService:Notify(attacker, "StealInterrupted", { Reason = "moved too far away" })
			self:_cancelAttempt(attacker)
			continue
		end

		-- Update safety bar on target creature
		local elapsed = now - attempt.startTime
		local stealProgress = math.clamp(elapsed / attempt.duration, 0, 1)
		local safetyRemaining = 1 - stealProgress

		local CreatureService = Knit.GetService("CreatureService")
		CreatureService:UpdateSafetyProgress(attempt.target, safetyRemaining)

		-- Check completion
		if elapsed >= attempt.duration then
			self:_resolveSteal(attacker, attempt.target)
		end
	end
end

function StealService:_resolveSteal(attacker: Player, target: Player)
	-- Guard: attempt may have already been cancelled (e.g. attacker reset mid-tick)
	if not activeAttempts[attacker] then
		return
	end

	local CreatureService = Knit.GetService("CreatureService")
	local DataService = Knit.GetService("DataService")
	local DNARecoveryService = Knit.GetService("DNARecoveryService")
	local NotificationService = Knit.GetService("NotificationService")

	-- Verify creature still exists
	if not CreatureService:HasCreature(target) then
		self.Client.StealFailed:Fire(attacker, "Creature gone")
		self:_cancelAttempt(attacker)
		return
	end

	-- Attacker must have a loaded character to receive the creature
	if not attacker.Character or not attacker.Character:FindFirstChild("HumanoidRootPart") then
		self.Client.StealFailed:Fire(attacker, "Character not ready")
		self:_cancelAttempt(attacker)
		return
	end

	-- Save creature data, remove from victim, put above attacker's head
	local creature = CreatureService:GetCreature(target)
	local stolenData = {
		Tier          = creature.Tier,
		Value         = creature.Value,
		DNABonus      = creature.DNABonus,
		TierStartTime = creature.TierStartTime,
		ModelName     = creature.ModelName or "",
	}
	-- Track for RestoreCreature product
	lastStolenCreature[target] = stolenData
	CreatureService:RemoveCreature(target)

	local DisplayService = Knit.GetService("DisplayService")
	DisplayService:StartCarrying(attacker, stolenData)

	-- DNA Recovery for victim
	DNARecoveryService:RecordTheft(target)

	-- Bounty bonus
	local BountyService = Knit.GetService("BountyService")
	if BountyService:IsTargetBounty(target) then
		local bonus = BountyService:GetBountyBonus()
		DataService:AddCoins(attacker, bonus)
		NotificationService:Notify(attacker, "BountyStealBonus", { Bonus = bonus })
	end

	-- Stats
	DataService:IncrementStat(attacker, "TotalStolen")
	DataService:IncrementStat(target, "TotalLost")

	-- XP for attacker
	local ProgressionService = Knit.GetService("ProgressionService")
	ProgressionService:AddXP(attacker, GameConfig.XP_StealSuccess, "Steal")

	-- Cleanup
	if stealLocks[target] == attacker then
		stealLocks[target] = nil
	end
	self.Client.StealEnded:Fire(target)
	activeAttempts[attacker] = nil

	-- Set cooldown
	cooldowns[attacker] = tick() + GameConfig.StealCooldown

	-- Notify
	self.Client.StealSucceeded:Fire(attacker, target.DisplayName)

	NotificationService:Notify(target, "CreatureStolen", {
		AttackerName = attacker.DisplayName,
	})

	NotificationService:Notify(attacker, "StealSuccess", {
		TargetName = target.DisplayName,
	})
end

function StealService:_isInRange(attacker: Player, target: Player): boolean
	local PlotService = Knit.GetService("PlotService")
	local targetPlotPos = PlotService:GetPlotPosition(target)
	if not targetPlotPos then
		return false
	end

	local character = attacker.Character
	if not character then
		return false
	end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		return false
	end

	local distance = (rootPart.Position - targetPlotPos).Magnitude
	return distance <= GameConfig.StealRange
end

function StealService:IsBeingStolen(target: Player): boolean
	return stealLocks[target] ~= nil
end

--- Returns the last creature stolen from this player, or nil
function StealService:GetLastStolenCreature(player: Player)
	return lastStolenCreature[player]
end

--- Clears the restore record (called after successful RestoreCreature purchase)
function StealService:ClearLastStolenCreature(player: Player)
	lastStolenCreature[player] = nil
end

function StealService:SetPostEvolveImmunity(player: Player)
	postEvolveImmunity[player] = tick() + GameConfig.PostEvolveImmunity
end

function StealService:IsImmune(player: Player): boolean
	return postEvolveImmunity[player] ~= nil and tick() < postEvolveImmunity[player]
end

return StealService
