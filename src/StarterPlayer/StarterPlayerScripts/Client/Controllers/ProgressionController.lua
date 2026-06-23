local TweenService = game:GetService("TweenService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local ProgressionController = Knit.CreateController({ Name = "ProgressionController" })

local screenGui     = nil
local levelLabel    = nil
local xpFill        = nil
local xpLabel       = nil
local hudXpLabel    = nil  -- GUI/HUD/Labels/Xp
local popupReady    = false  -- ignore popups until UI fully loaded

-- ── XP popup (screen-space, floats up from XP bar area) ──────

local function showXPPopup(amount: number, reason: string?)
	if not screenGui or not popupReady then return end

	local text = "+" .. amount .. " XP" .. (reason and (" (" .. reason .. ")") or "")

	local label = Instance.new("TextLabel")
	label.Size                   = UDim2.new(0, 300, 0, 60)
	label.AnchorPoint            = Vector2.new(0.5, 0.5)
	label.Position               = UDim2.new(0.5, 0, 0.5, 0)
	label.BackgroundColor3       = Color3.fromRGB(0, 0, 0)
	label.BackgroundTransparency = 0.4
	label.Text                   = text
	label.TextColor3             = Color3.fromRGB(255, 220, 50)
	label.TextStrokeTransparency = 0.3
	label.TextStrokeColor3       = Color3.fromRGB(0, 0, 0)
	label.TextScaled             = true
	label.Font                   = Enum.Font.GothamBold
	label.ZIndex                 = 50
	label.Parent                 = screenGui
	Instance.new("UICorner", label).CornerRadius = UDim.new(0, 8)

	print("[XP] Label created, parent=", label.Parent, "text=", label.Text, "ZIndex=", label.ZIndex)

	-- Float up + fade out
	TweenService:Create(label, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Position             = UDim2.new(0.5, 0, 0.38, 0),
		TextTransparency     = 1,
		TextStrokeTransparency = 1,
		BackgroundTransparency = 1,
	}):Play()

	task.delay(1.45, function()
		if label.Parent then label:Destroy() end
	end)
end

-- ── Update bar fill & labels ──────────────────────────────────

local MAX_LEVEL = #GameConfig.LevelThresholds

local function updateBar(xp: number, level: number, xpToNext: number)
	if not xpFill then return end

	levelLabel.Text = "Lv." .. level

	if level >= MAX_LEVEL then
		-- Max level: full bar, no XP text needed
		TweenService:Create(xpFill, TweenInfo.new(0.3, Enum.EasingStyle.Quad), { Size = UDim2.new(1, 0, 1, 0) }):Play()
		xpLabel.Text = "MAX"
		return
	end

	local thresholds = GameConfig.LevelThresholds
	local levelStart  = thresholds[level]
	local levelEnd    = thresholds[level + 1]
	local fraction    = (xp - levelStart) / (levelEnd - levelStart)

	TweenService:Create(
		xpFill,
		TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = UDim2.new(math.clamp(fraction, 0, 1), 0, 1, 0) }
	):Play()

	xpLabel.Text = xp - levelStart .. " / " .. levelEnd - levelStart .. " XP"
end

-- ── Level-up banner ───────────────────────────────────────────

local function showLevelUpBanner(level: number)
	if not screenGui then return end

	local banner = Instance.new("TextLabel")
	banner.Name                   = "LevelUpBanner"
	banner.Size                   = UDim2.new(0, 340, 0, 72)
	banner.Position               = UDim2.new(0.5, -170, 0.28, 0)
	banner.AnchorPoint            = Vector2.new(0, 0)
	banner.BackgroundColor3       = Color3.fromRGB(80, 160, 255)
	banner.BackgroundTransparency = 0.1
	banner.Text                   = "LEVEL UP!  Lv." .. level
	banner.TextColor3             = Color3.new(1, 1, 1)
	banner.TextScaled             = true
	banner.Font                   = Enum.Font.GothamBold
	banner.ZIndex                 = 10
	banner.Parent                 = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = banner

	-- Benefit hint
	local benefits = GameConfig.LevelBenefits[level]
	if benefits then
		local hint = Instance.new("TextLabel")
		hint.Size                   = UDim2.new(1, 0, 0, 22)
		hint.Position               = UDim2.new(0, 0, 1, 2)
		hint.BackgroundTransparency = 1
		hint.Text                   = string.format("+%d%% growth speed  •  +%d%% income",
			math.round(benefits.GrowthBonus * 100),
			math.round(benefits.IncomeBonus * 100))
		hint.TextColor3             = Color3.fromRGB(180, 220, 255)
		hint.TextScaled             = true
		hint.Font                   = Enum.Font.Gotham
		hint.ZIndex                 = 10
		hint.Parent                 = banner
	end

	task.delay(1.8, function()
		if not banner.Parent then return end
		TweenService:Create(
			banner,
			TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1, TextTransparency = 1 }
		):Play()
		task.delay(0.55, function()
			if banner.Parent then banner:Destroy() end
		end)
	end)
end

-- ── Knit ──────────────────────────────────────────────────────

function ProgressionController:KnitInit()
	local Players = game:GetService("Players")
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui"):WaitForChild("GUI")
	hudXpLabel = gui:WaitForChild("HUD"):WaitForChild("Labels"):WaitForChild("Xp")
end

function ProgressionController:KnitStart()
	local HUDController      = Knit.GetController("HUDController")
	local ProgressionService = Knit.GetService("ProgressionService")

	task.defer(function()
		screenGui = HUDController:GetScreenGui()
		if not screenGui then return end

		-- Find or create XPFrame under PlayerStatus
		local playerStatus = screenGui:WaitForChild("PlayerStatus", 10)
		if not playerStatus then return end
		local xpFrame = playerStatus:FindFirstChild("XPFrame")

		if not xpFrame then
			xpFrame = Instance.new("Frame")
			xpFrame.Name                  = "XPFrame"
			xpFrame.Size                  = UDim2.new(0, 220, 0, 28)
			xpFrame.Position              = UDim2.new(0, 0, 1, 4)
			xpFrame.BackgroundColor3      = Color3.fromRGB(30, 30, 30)
			xpFrame.BackgroundTransparency = 0.3
			xpFrame.BorderSizePixel       = 0
			xpFrame.Parent                = playerStatus
			Instance.new("UICorner", xpFrame).CornerRadius = UDim.new(0, 6)

			local lv = Instance.new("TextLabel")
			lv.Name                  = "LevelLabel"
			lv.Size                  = UDim2.new(0, 50, 1, 0)
			lv.BackgroundTransparency = 1
			lv.TextColor3            = Color3.new(1, 1, 1)
			lv.TextScaled            = true
			lv.Font                  = Enum.Font.GothamBold
			lv.Parent                = xpFrame

			local bar = Instance.new("Frame")
			bar.Name             = "XPBar"
			bar.Size             = UDim2.new(1, -110, 0.5, 0)
			bar.Position         = UDim2.new(0, 54, 0.25, 0)
			bar.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
			bar.BorderSizePixel  = 0
			bar.Parent           = xpFrame
			Instance.new("UICorner", bar).CornerRadius = UDim.new(0, 4)

			local fill = Instance.new("Frame")
			fill.Name             = "XPFill"
			fill.Size             = UDim2.new(0, 0, 1, 0)
			fill.BackgroundColor3 = Color3.fromRGB(80, 180, 255)
			fill.BorderSizePixel  = 0
			fill.Parent           = bar
			Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

			local xl = Instance.new("TextLabel")
			xl.Name                  = "XPLabel"
			xl.Size                  = UDim2.new(0, 54, 1, 0)
			xl.Position              = UDim2.new(1, -54, 0, 0)
			xl.BackgroundTransparency = 1
			xl.TextColor3            = Color3.fromRGB(180, 220, 255)
			xl.TextScaled            = true
			xl.Font                  = Enum.Font.Gotham
			xl.Parent                = xpFrame
		end

		levelLabel = xpFrame:FindFirstChild("LevelLabel")
		xpLabel    = xpFrame:FindFirstChild("XPLabel")
		local xpBar = xpFrame:FindFirstChild("XPBar")
		xpFill = xpBar and xpBar:FindFirstChild("XPFill")

		-- Initialize bar to defaults until server syncs
		updateBar(0, 1, 100)

		-- Delay popup display until loading screen is gone
		task.delay(5, function() popupReady = true end)

		-- Live updates (server fires XPUpdated on join + every XP change)
		print("[XP] ProgressionController: signal connected, screenGui =", screenGui)
		ProgressionService.XPUpdated:Connect(function(xp, level, xpToNext, xpGained, reason)
			print("[XP] XPUpdated fired: xp=", xp, "xpGained=", xpGained, "reason=", reason, "screenGui=", screenGui)
			updateBar(xp, level, xpToNext)
			if hudXpLabel then hudXpLabel.Text = "XP " .. xp end
			if xpGained and xpGained > 0 then
				print("[XP] Showing popup:", xpGained, reason)
				showXPPopup(xpGained, reason)
			end
		end)

		ProgressionService.LevelUp:Connect(function(newLevel)
			showLevelUpBanner(newLevel)
		end)
	end)
end

return ProgressionController
