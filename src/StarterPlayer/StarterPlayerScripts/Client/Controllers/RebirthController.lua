local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local RebirthController = Knit.CreateController({ Name = "RebirthController" })

local player = Players.LocalPlayer
local MAX_REBIRTHS = #GameConfig.RebirthCosts

-- UI refs
local rebirthPanel   = nil
local barProgress    = nil
local barText        = nil
local beforeText     = nil   -- Stats/Before/Text
local beforeMoney    = nil   -- Stats/Before/Money/Text
local afterText      = nil   -- Stats/After/Text
local afterMoney     = nil   -- Stats/After/Money/Text
local rebirthBoost   = nil   -- RebirthBoost TextLabel
local rebirthButton  = nil
local skipButton     = nil
local closeButton    = nil

local currentRebirths = 0
local nextCost        = 0
local currentXP       = 0

-- ── Helpers ──────────────────────────────────────────────────

local function formatNum(n: number): string
	if n >= 1_000_000 then return string.format("%.1fM", n / 1_000_000) end
	if n >= 1_000    then return string.format("%.1fK", n / 1_000) end
	return tostring(math.floor(n))
end

local function evoBonus(rebirths: number): string
	local pct = math.min(rebirths * (GameConfig.RebirthEvoReduction * 100), 80)
	return "-" .. pct .. "% Evo Speed"
end

-- ── UI update ─────────────────────────────────────────────────

local function updateUI()
	local maxed = currentRebirths >= MAX_REBIRTHS

	-- XP bar
	local fraction = 0
	if not maxed and nextCost and nextCost > 0 then
		fraction = math.clamp(currentXP / nextCost, 0, 1)
	elseif maxed then
		fraction = 1
	end

	if barProgress then
		TweenService:Create(barProgress,
			TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.new(fraction, 0, 1, 0) }
		):Play()
	end
	if barText then
		if maxed then
			barText.Text = "MAX REBIRTH"
		else
			barText.Text = formatNum(currentXP) .. " / " .. formatNum(nextCost) .. " XP"
		end
	end

	-- Before stats (trạng thái hiện tại)
	if beforeText then
		beforeText.Text = "Rebirth " .. currentRebirths
	end
	if beforeMoney then
		beforeMoney.Text = evoBonus(currentRebirths)
	end

	-- After stats (sau khi rebirth)
	local nextRebirths = math.min(currentRebirths + 1, MAX_REBIRTHS)
	if afterText then
		afterText.Text = "Rebirth " .. nextRebirths
	end
	if afterMoney then
		afterMoney.Text = evoBonus(nextRebirths)
	end

	-- Rebirth boost label
	if rebirthBoost then
		if maxed then
			rebirthBoost.Text = "MAX REBIRTH REACHED — " .. evoBonus(MAX_REBIRTHS)
		else
			rebirthBoost.Text = "Rebirth " .. currentRebirths .. "  |  " .. evoBonus(currentRebirths)
		end
	end

	-- Rebirth button
	if rebirthButton then
		local canRebirth = not maxed and currentXP >= (nextCost or 0)
		rebirthButton.Active           = canRebirth
		rebirthButton.BackgroundColor3 = canRebirth
			and Color3.fromRGB(255, 180, 0)
			or  Color3.fromRGB(100, 100, 100)
		local btnLabel = rebirthButton:FindFirstChildOfClass("TextLabel")
		if btnLabel then
			btnLabel.Text = maxed and "MAXED" or "REBIRTH"
		end
	end
end

-- ── Knit lifecycle ────────────────────────────────────────────

function RebirthController:KnitInit()
	local gui     = player:WaitForChild("PlayerGui"):WaitForChild("GUI")
	rebirthPanel  = gui:WaitForChild("Frames"):WaitForChild("Rebirth")

	local bar     = rebirthPanel:WaitForChild("Bar")
	barProgress   = bar:WaitForChild("Progress")
	barText       = bar:FindFirstChildOfClass("TextLabel")

	local stats   = rebirthPanel:WaitForChild("Stats")
	local before  = stats:WaitForChild("Before")
	local after   = stats:WaitForChild("After")

	beforeText    = before:FindFirstChildOfClass("TextLabel")
	beforeMoney   = before:WaitForChild("Money"):FindFirstChildOfClass("TextLabel")
	afterText     = after:FindFirstChildOfClass("TextLabel")
	afterMoney    = after:WaitForChild("Money"):FindFirstChildOfClass("TextLabel")

	rebirthBoost  = rebirthPanel:FindFirstChild("RebirthBoost")
	rebirthButton = rebirthPanel:FindFirstChild("RebirthButton")
	skipButton    = rebirthPanel:FindFirstChild("SkipButton")
	closeButton   = rebirthPanel:FindFirstChild("Close")

	-- Close / Skip
	if closeButton then
		closeButton.MouseButton1Click:Connect(function()
			rebirthPanel.Visible = false
		end)
	end
	if skipButton then
		skipButton.MouseButton1Click:Connect(function()
			rebirthPanel.Visible = false
		end)
	end
end

function RebirthController:KnitStart()
	local RebirthService   = Knit.GetService("RebirthService")
	local ProgressionService = Knit.GetService("ProgressionService")

	-- Nhận state ban đầu và update từ server
	RebirthService.RebirthUpdated:Connect(function(rebirths, cost)
		currentRebirths = rebirths
		nextCost        = cost or 0
		updateUI()
	end)

	-- Sync XP từ server
	ProgressionService.XPUpdated:Connect(function(xp, _level, _xpToNext, _gained, _reason)
		currentXP = xp
		updateUI()
	end)

	-- Rebirth button
	if rebirthButton then
		rebirthButton.MouseButton1Click:Connect(function()
			RebirthService:DoRebirth()
		end)
	end
end

return RebirthController
