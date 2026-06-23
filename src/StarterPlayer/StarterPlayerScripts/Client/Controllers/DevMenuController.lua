local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService     = game:GetService("TweenService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local DevMenuController = Knit.CreateController({ Name = "DevMenuController" })

local player     = Players.LocalPlayer
local isOpen     = false
local panel      = nil
local resetState = "idle"

local BG          = Color3.fromRGB(8,   8,  16)
local HEADER_BG   = Color3.fromRGB(16, 16,  32)
local BORDER      = Color3.fromRGB(100, 60, 220)
local TEXT        = Color3.fromRGB(220, 220, 255)
local MUTED       = Color3.fromRGB(120, 120, 160)
local BTN_NORMAL  = Color3.fromRGB(32,  32,  58)
local BTN_RED     = Color3.fromRGB(140, 28,  28)
local BTN_RED2    = Color3.fromRGB(210, 45,  45)
local BTN_GREEN   = Color3.fromRGB(22,  130, 65)
local BTN_GREEN2  = Color3.fromRGB(32,  170, 85)
local BTN_BLUE    = Color3.fromRGB(25,  85,  175)
local BTN_BLUE2   = Color3.fromRGB(35,  110, 215)
local DIV         = Color3.fromRGB(40,  40,  70)

local function addCorner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 8)
	c.Parent = parent
end

local function makeLabel(parent, text, color, size, pos, alignLeft)
	local lbl = Instance.new("TextLabel")
	lbl.Size                   = size
	lbl.Position               = pos
	lbl.BackgroundTransparency = 1
	lbl.Text                   = text
	lbl.TextColor3             = color
	lbl.TextScaled             = true
	lbl.Font                   = Enum.Font.GothamBold
	if alignLeft then
		lbl.TextXAlignment = Enum.TextXAlignment.Left
	end
	lbl.Parent = parent
	return lbl
end

local function makeButton(parent, text, color, hoverColor, size, pos)
	local btn = Instance.new("TextButton")
	btn.Size              = size
	btn.Position          = pos
	btn.BackgroundColor3  = color
	btn.Text              = text
	btn.TextColor3        = TEXT
	btn.TextScaled        = true
	btn.Font              = Enum.Font.GothamBold
	btn.BorderSizePixel   = 0
	btn.AutoButtonColor   = false
	btn.Parent            = parent
	addCorner(btn, 7)

	btn.MouseEnter:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.12, Enum.EasingStyle.Quad), {
			BackgroundColor3 = hoverColor,
		}):Play()
	end)
	btn.MouseLeave:Connect(function()
		TweenService:Create(btn, TweenInfo.new(0.18, Enum.EasingStyle.Quad), {
			BackgroundColor3 = color,
		}):Play()
	end)

	return btn
end

local function makeDivider(parent, yPos)
	local line = Instance.new("Frame")
	line.Size             = UDim2.new(1, 0, 0, 1)
	line.Position         = UDim2.new(0, 0, 0, yPos)
	line.BackgroundColor3 = DIV
	line.BorderSizePixel  = 0
	line.Parent           = parent
end

local function buildPanel(DevService)
	local gui = Instance.new("ScreenGui")
	gui.Name           = "DevMenuGui"
	gui.ResetOnSpawn   = false
	gui.DisplayOrder   = 999
	gui.IgnoreGuiInset = true
	gui.Parent         = player.PlayerGui

	local frame = Instance.new("Frame")
	frame.Name                  = "DevPanel"
	frame.Size                  = UDim2.new(0, 290, 0, 10)
	frame.Position              = UDim2.new(1, -306, 0, 18)
	frame.BackgroundColor3      = BG
	frame.BackgroundTransparency = 0.08
	frame.BorderSizePixel       = 0
	frame.Visible               = false
	frame.Parent                = gui
	addCorner(frame, 12)

	local stroke = Instance.new("UIStroke")
	stroke.Color     = BORDER
	stroke.Thickness = 1.5
	stroke.Parent    = frame

	local header = Instance.new("Frame")
	header.Size             = UDim2.new(1, 0, 0, 42)
	header.BackgroundColor3 = HEADER_BG
	header.BorderSizePixel  = 0
	header.Parent           = frame
	addCorner(header, 12)

	local hFix = Instance.new("Frame")
	hFix.Size             = UDim2.new(1, 0, 0.5, 0)
	hFix.Position         = UDim2.new(0, 0, 0.5, 0)
	hFix.BackgroundColor3 = HEADER_BG
	hFix.BorderSizePixel  = 0
	hFix.Parent           = header

	makeLabel(header, "🛠️  DEV MENU",
		BORDER,
		UDim2.new(1, -48, 1, 0),
		UDim2.new(0, 14, 0, 0),
		true)

	local closeBtn = makeButton(header, "✕",
		Color3.fromRGB(90, 28, 28), Color3.fromRGB(140, 40, 40),
		UDim2.new(0, 26, 0, 26),
		UDim2.new(1, -34, 0.5, -13))
	closeBtn.MouseButton1Click:Connect(function()
		frame.Visible = false
		isOpen = false
		resetState = "idle"
	end)

	local content = Instance.new("Frame")
	content.Size                  = UDim2.new(1, -20, 0, 0)
	content.Position              = UDim2.new(0, 10, 0, 50)
	content.BackgroundTransparency = 1
	content.Parent                = frame

	local Y = 0

	local resetBtn = makeButton(content, "🗑️   RESET DATA",
		BTN_RED, Color3.fromRGB(175, 35, 35),
		UDim2.new(1, 0, 0, 36),
		UDim2.new(0, 0, 0, Y))

	local resetTimer = nil

	resetBtn.MouseButton1Click:Connect(function()
		if resetState == "idle" then
			resetState = "confirming"
			resetBtn.Text            = "⚠️  CONFIRM RESET?"
			resetBtn.BackgroundColor3 = BTN_RED2
			if resetTimer then task.cancel(resetTimer) end
			resetTimer = task.delay(3, function()
				if resetState == "confirming" then
					resetState = "idle"
					resetBtn.Text             = "🗑️   RESET DATA"
					resetBtn.BackgroundColor3 = BTN_RED
				end
			end)
		else
			resetState = "idle"
			if resetTimer then task.cancel(resetTimer); resetTimer = nil end
			resetBtn.Text             = "⏳  Resetting..."
			resetBtn.BackgroundColor3 = BTN_NORMAL

			DevService:ResetData():andThen(function(ok)
				if ok then
					resetBtn.Text = "✅  Done! Rejoin to fully refresh"
				else
					resetBtn.Text = "❌  Failed (see Output)"
				end
				resetBtn.BackgroundColor3 = BTN_NORMAL
				task.delay(2.5, function()
					resetBtn.Text             = "🗑️   RESET DATA"
					resetBtn.BackgroundColor3 = BTN_RED
				end)
			end):catch(function(err)
				warn("[DevMenu] ResetData error:", err)
				resetBtn.Text             = "❌  Error"
				resetBtn.BackgroundColor3 = BTN_RED
				task.delay(2, function()
					resetBtn.Text = "🗑️   RESET DATA"
				end)
			end)
		end
	end)

	Y = Y + 42
	makeDivider(content, Y)
	Y = Y + 8

	makeLabel(content, "💰  COINS",
		MUTED,
		UDim2.new(1, 0, 0, 16),
		UDim2.new(0, 0, 0, Y),
		true)
	Y = Y + 20

	local coins500 = makeButton(content, "+500",
		BTN_GREEN, BTN_GREEN2,
		UDim2.new(0.475, 0, 0, 34),
		UDim2.new(0, 0, 0, Y))
	coins500.MouseButton1Click:Connect(function()
		DevService:AddCoins(500)
	end)

	local coins5000 = makeButton(content, "+5,000",
		BTN_GREEN, BTN_GREEN2,
		UDim2.new(0.475, 0, 0, 34),
		UDim2.new(0.525, 0, 0, Y))
	coins5000.MouseButton1Click:Connect(function()
		DevService:AddCoins(5000)
	end)

	Y = Y + 40
	makeDivider(content, Y)
	Y = Y + 8

	makeLabel(content, "⬆️  EXPERIENCE",
		MUTED,
		UDim2.new(1, 0, 0, 16),
		UDim2.new(0, 0, 0, Y),
		true)
	Y = Y + 20

	local xp100 = makeButton(content, "+100 XP",
		BTN_BLUE, BTN_BLUE2,
		UDim2.new(0.475, 0, 0, 34),
		UDim2.new(0, 0, 0, Y))
	xp100.MouseButton1Click:Connect(function()
		DevService:AddXP(100)
	end)

	local xp1000 = makeButton(content, "+1,000 XP",
		BTN_BLUE, BTN_BLUE2,
		UDim2.new(0.475, 0, 0, 34),
		UDim2.new(0.525, 0, 0, Y))
	xp1000.MouseButton1Click:Connect(function()
		DevService:AddXP(1000)
	end)

	Y = Y + 40

	content.Size = UDim2.new(1, -20, 0, Y)
	frame.Size   = UDim2.new(0, 290, 0, Y + 58)

	return frame
end

function DevMenuController:KnitInit()
end

function DevMenuController:KnitStart()
	local DevService = Knit.GetService("DevService")

	DevService:IsAuthorized():andThen(function(authorized)
		if not authorized then return end

		panel = buildPanel(DevService)

		UserInputService.InputBegan:Connect(function(input, gameProcessed)
			if gameProcessed then return end
			if input.KeyCode ~= Enum.KeyCode.KeypadZero then return end
			if not panel then return end

			isOpen = not isOpen
			panel.Visible = isOpen

			if not isOpen then
				resetState = "idle"
			end
		end)

		print("[DevMenu] Loaded. Numpad 0 to toggle.")
	end):catch(function(err)
		warn("[DevMenu] Auth check failed:", err)
	end)
end

return DevMenuController
