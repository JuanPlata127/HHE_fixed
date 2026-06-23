local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

-- ────────────────────────────────────────────────────────────
-- Config
-- ────────────────────────────────────────────────────────────

local DISPLAY_TIME = 5   -- seconds each hint stays visible
local FADE_TIME    = 0.4 -- seconds to fade in/out

-- ────────────────────────────────────────────────────────────
-- Popup helpers
-- ────────────────────────────────────────────────────────────

local function buildFrame(screenGui, step)
	local frame = Instance.new("Frame")
	frame.Name              = "TutorialPopup"
	frame.Size              = UDim2.new(0, 360, 0, 80)
	frame.Position          = UDim2.new(0.5, -180, 0.72, 0)
	frame.BackgroundColor3  = Color3.fromRGB(20, 20, 20)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel   = 0
	frame.ZIndex            = 20
	frame.Parent            = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = frame

	local label = Instance.new("TextLabel")
	label.Size                   = UDim2.new(1, -16, 1, 0)
	label.Position               = UDim2.new(0, 8, 0, 0)
	label.BackgroundTransparency = 1
	label.Text                   = step.icon .. "  " .. step.text
	label.TextColor3             = Color3.new(1, 1, 1)
	label.TextTransparency       = 1
	label.TextScaled             = true
	label.Font                   = Enum.Font.GothamBold
	label.TextXAlignment         = Enum.TextXAlignment.Left
	label.ZIndex                 = 21
	label.Parent                 = frame

	return frame, label
end

-- Show one hint, block until fade-out completes
local function showHint(screenGui, step)
	local frame, label = buildFrame(screenGui, step)

	TweenService:Create(frame, TweenInfo.new(FADE_TIME), { BackgroundTransparency = 0.25 }):Play()
	TweenService:Create(label, TweenInfo.new(FADE_TIME), { TextTransparency = 0 }):Play()

	task.wait(DISPLAY_TIME)

	TweenService:Create(frame, TweenInfo.new(FADE_TIME), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(label, TweenInfo.new(FADE_TIME), { TextTransparency = 1 }):Play()
	task.wait(FADE_TIME)

	frame:Destroy()
end

-- Phase 1: persistent hatch hint (no auto-dismiss)
local hatchFrame = nil
local hatchLabel = nil

local function showHatchHint(screenGui)
	if hatchFrame then return end
	hatchFrame, hatchLabel = buildFrame(screenGui, { icon = "🥚", text = "Stand on the pad to hatch your egg!" })

	TweenService:Create(hatchFrame, TweenInfo.new(FADE_TIME), { BackgroundTransparency = 0.25 }):Play()
	TweenService:Create(hatchLabel, TweenInfo.new(FADE_TIME), { TextTransparency = 0 }):Play()

	-- Safety timeout: remove after 45s regardless
	task.delay(45, function()
		if hatchFrame and hatchFrame.Parent then
			TweenService:Create(hatchFrame, TweenInfo.new(FADE_TIME), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(hatchLabel, TweenInfo.new(FADE_TIME), { TextTransparency = 1 }):Play()
			task.delay(FADE_TIME, function()
				if hatchFrame and hatchFrame.Parent then hatchFrame:Destroy() end
				hatchFrame = nil; hatchLabel = nil
			end)
		end
	end)
end

local function clearHatchHint()
	if not hatchFrame then return end
	local f, l = hatchFrame, hatchLabel
	hatchFrame = nil; hatchLabel = nil
	TweenService:Create(f, TweenInfo.new(FADE_TIME), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(l, TweenInfo.new(FADE_TIME), { TextTransparency = 1 }):Play()
	task.delay(FADE_TIME, function()
		if f.Parent then f:Destroy() end
	end)
end

-- ────────────────────────────────────────────────────────────
-- Tutorial visual (arrow + beam) — unchanged
-- ────────────────────────────────────────────────────────────

local TutorialController = Knit.CreateController({
	Name = "TutorialController",
})

local player = Players.LocalPlayer

local BEAM_TEXTURE = "rbxassetid://6026748357"
local ARROW_Y_LOW  = 4
local ARROW_Y_HIGH = 5.8

local highlight      = nil
local arrowGui       = nil
local bounceTween    = nil
local beam           = nil
local padAttachment  = nil
local playerAttachment = nil
local myActionPad    = nil
local tutorialActive = false

local function destroyBeam()
	if beam             then beam:Destroy();             beam             = nil end
	if playerAttachment then playerAttachment:Destroy(); playerAttachment = nil end
	padAttachment = nil
end

local function buildBeam(actionPad)
	destroyBeam()
	local character = player.Character
	if not character then return end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then return end

	padAttachment = actionPad:FindFirstChild("TutorialTarget")
	if not padAttachment then
		padAttachment = Instance.new("Attachment")
		padAttachment.Name     = "TutorialTarget"
		padAttachment.Position = Vector3.new(0, 0.3, 0)
		padAttachment.Parent   = actionPad
	end

	playerAttachment = Instance.new("Attachment")
	playerAttachment.Name   = "TutorialSource"
	playerAttachment.Parent = rootPart

	beam = Instance.new("Beam")
	beam.Attachment0    = playerAttachment
	beam.Attachment1    = padAttachment
	beam.Texture        = BEAM_TEXTURE
	beam.TextureMode    = Enum.TextureMode.Wrap
	beam.TextureSpeed   = 2
	beam.TextureLength  = 2.5
	beam.Width0         = 1.2
	beam.Width1         = 2.2
	beam.FaceCamera     = true
	beam.LightEmission  = 0.8
	beam.LightInfluence = 0
	beam.CurveSize0     = 0
	beam.CurveSize1     = 0
	beam.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0,   Color3.fromRGB(255, 255, 100)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 200, 0)),
		ColorSequenceKeypoint.new(1,   Color3.fromRGB(255, 120, 0)),
	})
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0,   0.9),
		NumberSequenceKeypoint.new(0.2, 0.2),
		NumberSequenceKeypoint.new(0.8, 0),
		NumberSequenceKeypoint.new(1,   0),
	})
	beam.Parent = Workspace
end

local function stopAll()
	tutorialActive = false
	if bounceTween then bounceTween:Cancel(); bounceTween = nil end
	if arrowGui and arrowGui.Parent then
		arrowGui.Enabled     = false
		arrowGui.StudsOffset = Vector3.new(0, ARROW_Y_LOW, 0)
	end
	if highlight and highlight.Parent then
		highlight.Enabled = false
	end
	destroyBeam()
end

local function showTutorial(actionPad)
	stopAll()
	tutorialActive = true
	myActionPad = actionPad

	highlight = actionPad:FindFirstChildOfClass("Highlight")
	if highlight then
		highlight.Enabled = true
	else
		highlight = Instance.new("Highlight")
		highlight.FillColor           = Color3.fromRGB(255, 220, 30)
		highlight.OutlineColor        = Color3.fromRGB(255, 255, 255)
		highlight.FillTransparency    = 0.6
		highlight.OutlineTransparency = 0
		highlight.Adornee = actionPad
		highlight.Parent  = actionPad
	end

	arrowGui = actionPad:FindFirstChild("TutorialArrowGui")
	if arrowGui then
		arrowGui.Enabled     = true
		arrowGui.StudsOffset = Vector3.new(0, ARROW_Y_LOW, 0)
	else
		arrowGui = Instance.new("BillboardGui")
		arrowGui.Name             = "TutorialArrowGui"
		arrowGui.Size             = UDim2.new(0, 70, 0, 90)
		arrowGui.StudsOffset      = Vector3.new(0, ARROW_Y_LOW, 0)
		arrowGui.Adornee          = actionPad
		arrowGui.AlwaysOnTop      = false
		arrowGui.LightInfluence   = 0
		arrowGui.ClipsDescendants = false
		arrowGui.Parent           = actionPad

		local shadow = Instance.new("TextLabel")
		shadow.Size                   = UDim2.new(1, 2, 1, 2)
		shadow.Position               = UDim2.new(0, 2, 0, 2)
		shadow.BackgroundTransparency = 1
		shadow.Text                   = "▼"
		shadow.TextColor3             = Color3.fromRGB(0, 0, 0)
		shadow.TextTransparency       = 0.5
		shadow.TextScaled             = true
		shadow.Font                   = Enum.Font.GothamBold
		shadow.ZIndex                 = 1
		shadow.Parent                 = arrowGui

		local arrowLabel = Instance.new("TextLabel")
		arrowLabel.Size                   = UDim2.new(1, 0, 1, 0)
		arrowLabel.BackgroundTransparency = 1
		arrowLabel.Text                   = "▼"
		arrowLabel.TextColor3             = Color3.fromRGB(255, 230, 0)
		arrowLabel.TextStrokeTransparency = 0
		arrowLabel.TextStrokeColor3       = Color3.fromRGB(180, 100, 0)
		arrowLabel.TextScaled             = true
		arrowLabel.Font                   = Enum.Font.GothamBold
		arrowLabel.ZIndex                 = 2
		arrowLabel.Parent                 = arrowGui
	end

	local tweenInfo = TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	bounceTween = TweenService:Create(arrowGui, tweenInfo, {
		StudsOffset = Vector3.new(0, ARROW_Y_HIGH, 0),
	})
	bounceTween:Play()

	buildBeam(actionPad)

	player.CharacterAdded:Connect(function(character)
		if not tutorialActive or not myActionPad then return end
		character:WaitForChild("HumanoidRootPart", 10)
		buildBeam(myActionPad)
	end)
end

-- ────────────────────────────────────────────────────────────
-- Knit
-- ────────────────────────────────────────────────────────────

local function findActionPad(plotIndex)
	local mapsFolder = Workspace:FindFirstChild("Maps")
	local plotsFolder = mapsFolder and mapsFolder:FindFirstChild("Plots")
	if not plotsFolder then return nil end
	local plotModel = plotsFolder:FindFirstChild("Plot" .. plotIndex)
	if not plotModel then return nil end
	return plotModel:FindFirstChild("ActionPad")
end

function TutorialController:KnitStart()
	local PlotService        = Knit.GetService("PlotService")
	local CreatureService    = Knit.GetService("CreatureService")
	local DataService        = Knit.GetService("DataService")
	local ProgressionService = Knit.GetService("ProgressionService")
	local HUDController      = Knit.GetController("HUDController")

	-- ── Phase 1 + 2: new-player tutorial ────────────────────────
	DataService.TutorialStatus:Connect(function(isDone)
		if isDone then return end
		local screenGui = HUDController:GetScreenGui()
		if not screenGui then return end

		task.spawn(function()
			task.wait(2) -- wait for HUD to fully load

			-- Phase 1: show hatch hint (persistent, no auto-dismiss)
			showHatchHint(screenGui)

			-- Phase 2: triggered when player hatches
			local spawnConn
			spawnConn = CreatureService.CreatureSpawned:Connect(function(userId)
				if userId ~= player.UserId then return end
				spawnConn:Disconnect()
				clearHatchHint()

				task.spawn(function()
					task.wait(1)
					showHint(screenGui, { icon = "💰", text = "Your creature earns coins every second!" })
					showHint(screenGui, { icon = "🦹", text = "Other players can steal your creature!" })
					showHint(screenGui, { icon = "🛡️", text = "Buy shields from your plot to protect it!" })
					DataService:MarkTutorialDone()
				end)
			end)
		end)
	end)

	-- ── Phase 3: XP hints on first evolve (per-session) ─────────
	local xpHintShown = false
	local xpScreenGui = nil
	task.defer(function()
		xpScreenGui = HUDController:GetScreenGui()
	end)

	ProgressionService.XPUpdated:Connect(function(_xp, _level, _xpToNext, xpGained, reason)
		if xpHintShown or reason ~= "Evolve" then return end
		if not xpScreenGui then return end
		xpHintShown = true
		task.spawn(function()
			task.wait(1)
			showHint(xpScreenGui, { icon = "⬆️", text = "Evolve earns XP — level up for bonuses!" })
			showHint(xpScreenGui, { icon = "🎯", text = "Steal from others for bonus XP!" })
			showHint(xpScreenGui, { icon = "🛡️", text = "Defend your creature to earn XP too!" })
		end)
	end)

	-- ── Visual guide: arrow + beam ───────────────────────────────
	PlotService.PlotAssigned:Connect(function(plotIndex, _plotPosition)
		local plotsFolder = Workspace:WaitForChild("Maps"):WaitForChild("Plots", 10)
		local plotModel   = plotsFolder and plotsFolder:WaitForChild("Plot" .. plotIndex, 10)
		local actionPad   = plotModel   and plotModel:WaitForChild("ActionPad", 10)
		if actionPad then
			showTutorial(actionPad)
		end
	end)

	CreatureService.CreatureSpawned:Connect(function(userId)
		if userId == player.UserId then
			stopAll()
		end
	end)

	CreatureService.CreatureRemoved:Connect(function(userId)
		if userId == player.UserId then
			local PlotController = Knit.GetController("PlotController")
			local plotIndex = PlotController:GetMyPlotIndex()
			if plotIndex then
				local actionPad = findActionPad(plotIndex)
				if actionPad then
					showTutorial(actionPad)
				end
			end
		end
	end)
end

return TutorialController
