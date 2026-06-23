local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local CreatureConfig = require(game:GetService("ReplicatedStorage").Shared.Config.CreatureConfig)

local StatusController = Knit.CreateController({ Name = "StatusController" })

local player = Players.LocalPlayer

-- ── Chip references (found from existing GameHUD) ────────────
local chipCreature = nil
local chipSafety   = nil
local chipSteal    = nil

local function getLabel(chip)
	return chip and chip:FindFirstChildOfClass("TextLabel")
end

local function setChip(chip, text: string, color: Color3, visible: boolean)
	if not chip then return end
	chip.Visible          = visible
	chip.BackgroundColor3 = color
	local label = getLabel(chip)
	if label then label.Text = text end
end

-- ── State ────────────────────────────────────────────────────
local myTier           = nil
local atRisk           = false
local stealCooldownEnd = 0
local stealConn        = nil

local function updateCreatureChip()
	if not myTier then
		setChip(chipCreature, "", Color3.new(), false)
		setChip(chipSafety,   "", Color3.new(), false)
		return
	end

	if myTier == "Egg" then
		setChip(chipCreature, "🌱  Growing", Color3.fromRGB(80, 160, 80), true)
	else
		setChip(chipCreature, "💰  Earning", Color3.fromRGB(40, 140, 40), true)
	end

	if atRisk then
		setChip(chipSafety, "⚠️  At Risk!", Color3.fromRGB(200, 50, 50), true)
	else
		setChip(chipSafety, "✅  Safe", Color3.fromRGB(30, 100, 160), true)
	end
end

local function updateStealChip()
	local remaining = stealCooldownEnd - tick()
	if remaining > 0 then
		setChip(chipSteal, "⏳  " .. math.ceil(remaining) .. "s", Color3.fromRGB(120, 80, 20), true)
	else
		if stealConn then stealConn:Disconnect(); stealConn = nil end
		if not myTier then
			setChip(chipSteal, "🎯  Can Steal", Color3.fromRGB(30, 80, 160), true)
		else
			setChip(chipSteal, "", Color3.new(), false)
		end
	end
end

-- ── Knit ─────────────────────────────────────────────────────

function StatusController:KnitInit()
end

function StatusController:KnitStart()
	local HUDController   = Knit.GetController("HUDController")
	local CreatureService = Knit.GetService("CreatureService")
	local StealService    = Knit.GetService("StealService")

	task.defer(function()
		local screenGui = HUDController:GetScreenGui()
		if not screenGui then return end

		local container = screenGui:WaitForChild("StatusChip", 10)
		chipCreature = container and container:WaitForChild("StatusChip_creature", 10)
		chipSafety   = container and container:WaitForChild("StatusChip_safety",   10)
		chipSteal    = container and container:WaitForChild("StatusChip_steal",     10)

		-- Hide all by default
		if chipCreature then chipCreature.Visible = false end
		if chipSafety   then chipSafety.Visible   = false end
		if chipSteal    then chipSteal.Visible     = false end

		-- ── Creature state ───────────────────────────────────
		CreatureService.CreatureSpawned:Connect(function(userId, data)
			if userId ~= player.UserId then return end
			myTier = data.Tier
			atRisk = false
			updateCreatureChip()
			updateStealChip()
		end)

		CreatureService.CreatureUpdated:Connect(function(userId, data)
			if userId ~= player.UserId then return end
			myTier = data.Tier
			updateCreatureChip()
		end)

		CreatureService.CreatureRemoved:Connect(function(userId)
			if userId ~= player.UserId then return end
			myTier = nil
			atRisk = false
			updateCreatureChip()
			updateStealChip()
		end)

		-- ── Safety ──────────────────────────────────────────
		StealService.StealAlertFired:Connect(function()
			atRisk = true
			updateCreatureChip()
		end)

		StealService.StealEnded:Connect(function()
			atRisk = false
			updateCreatureChip()
		end)

		-- ── Steal cooldown ───────────────────────────────────
		StealService.StealSucceeded:Connect(function()
			stealCooldownEnd = tick() + GameConfig.StealCooldown
			if stealConn then stealConn:Disconnect() end
			stealConn = RunService.Heartbeat:Connect(updateStealChip)
		end)
	end)
end

return StatusController
