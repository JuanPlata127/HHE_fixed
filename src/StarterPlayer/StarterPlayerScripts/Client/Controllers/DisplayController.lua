local Players       = game:GetService("Players")
local Workspace     = game:GetService("Workspace")
local TweenService  = game:GetService("TweenService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local player = Players.LocalPlayer

local DisplayController = Knit.CreateController({
	Name = "DisplayController",
})

-- Spawn a floating "+N" label above `adornee`
local function spawnFloatingNumber(adornee: BasePart, amount: number)
	-- Format: show one decimal only if fractional, else integer
	local text
	if math.floor(amount) == amount then
		text = "+" .. tostring(math.floor(amount))
	else
		text = string.format("+%.1f", amount)
	end

	-- Random drift + random size variation
	local offsetX  = (math.random() - 0.5) * 2
	local sizeW    = math.random(150, 220)
	local sizeH    = math.random(44, 64)

	local billboard = Instance.new("BillboardGui")
	billboard.Size          = UDim2.new(0, sizeW, 0, sizeH)
	billboard.StudsOffset   = Vector3.new(offsetX, 3.5, 0)
	billboard.AlwaysOnTop   = false
	billboard.LightInfluence = 0
	billboard.Adornee       = adornee
	billboard.Parent        = adornee

	local label = Instance.new("TextLabel")
	label.Size                   = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text                   = text
	label.TextColor3             = Color3.fromRGB(255, 215, 0)
	label.TextStrokeColor3       = Color3.fromRGB(80, 50, 0)
	label.TextStrokeTransparency = 0.2
	label.TextScaled             = true
	label.Font                   = Enum.Font.GothamBold
	label.Rotation               = math.random(-10, 10) -- random starting tilt
	label.Parent                 = billboard

	-- Float up
	TweenService:Create(billboard, TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		StudsOffset = Vector3.new(offsetX, 6.5, 0),
	}):Play()

	-- Wobble: chain rotation tweens left → right → left → settle
	local function wobble()
		if not label.Parent then return end
		local t1 = TweenService:Create(label, TweenInfo.new(0.12, Enum.EasingStyle.Sine), { Rotation = -14 })
		t1:Play()
		t1.Completed:Connect(function()
			if not label.Parent then return end
			local t2 = TweenService:Create(label, TweenInfo.new(0.12, Enum.EasingStyle.Sine), { Rotation = 12 })
			t2:Play()
			t2.Completed:Connect(function()
				if not label.Parent then return end
				local t3 = TweenService:Create(label, TweenInfo.new(0.10, Enum.EasingStyle.Sine), { Rotation = -8 })
				t3:Play()
				t3.Completed:Connect(function()
					if not label.Parent then return end
					TweenService:Create(label, TweenInfo.new(0.10, Enum.EasingStyle.Sine), { Rotation = 0 }):Play()
				end)
			end)
		end)
	end
	wobble()

	-- Fade out (starts after 0.4s)
	task.delay(0.4, function()
		if not billboard.Parent then return end
		TweenService:Create(label, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
			TextTransparency       = 1,
			TextStrokeTransparency = 1,
		}):Play()
	end)

	-- Cleanup
	task.delay(1.1, function()
		if billboard.Parent then
			billboard:Destroy()
		end
	end)
end

function DisplayController:KnitInit()
end

local function setupCollectButtons(plotModel: Model)
	local sounds     = Workspace:FindFirstChild("Sounds")
	local moneySound = sounds and sounds:FindFirstChild("Money")

	local function connectTouch(touch: BasePart, original: CFrame)
		local moneyFolder = touch:FindFirstChild("Money")
		local amountLabel = touch:FindFirstChild("GUI") and touch:FindFirstChild("GUI"):FindFirstChild("Amount")
		local db = false
		touch.Touched:Connect(function(hit)
			if db then return end
			local char = hit.Parent
			local hum  = char and char:FindFirstChild("Humanoid")
			if not hum or Players:GetPlayerFromCharacter(char) ~= player then return end
			db = true

			TweenService:Create(touch, TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				CFrame = original * CFrame.new(0, -0.25, 0),
			}):Play()

			local hasCoins = amountLabel and (tonumber(amountLabel.Text) or 0) > 0
			if hasCoins then
				if moneySound then moneySound:Play() end

				if moneyFolder then
					for _, emitter in moneyFolder:GetDescendants() do
						if emitter:IsA("ParticleEmitter") then
							emitter:Emit(emitter.Rate)
						end
					end
				end
			end

			task.delay(0.12, function()
				TweenService:Create(touch, TweenInfo.new(0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					CFrame = original,
				}):Play()
			end)

			task.wait(1.5)
			db = false
		end)
	end

	local function setupAmountAnimation(amountLabel: TextLabel)
		local uiScale = amountLabel:FindFirstChildOfClass("UIScale")
		if not uiScale then
			uiScale = Instance.new("UIScale")
			uiScale.Scale  = 1
			uiScale.Parent = amountLabel
		end

		local popTween  = TweenService:Create(uiScale, TweenInfo.new(0.12, Enum.EasingStyle.Back,  Enum.EasingDirection.Out), { Scale = 1.35 })
		local downTween = TweenService:Create(uiScale, TweenInfo.new(0.1,  Enum.EasingStyle.Quad,  Enum.EasingDirection.In),  { Scale = 1 })

		amountLabel:GetPropertyChangedSignal("Text"):Connect(function()
			popTween:Play()
			popTween.Completed:Connect(function(state)
				if state == Enum.PlaybackState.Completed then
					downTween:Play()
				end
			end)
		end)
	end

	for padIndex = 1, 4 do
		local slotFolder = plotModel:FindFirstChild("Slot" .. padIndex, true)
		if not slotFolder then continue end
		local collectButton = slotFolder:FindFirstChild("CollectButton")
		if not collectButton then continue end

		for _, part in collectButton:GetDescendants() do
			if part:IsA("BasePart") and part.CanTouch then
				connectTouch(part, part.CFrame)
			end
		end

		local touch  = collectButton:FindFirstChild("Touch")
		local gui    = touch and touch:FindFirstChild("GUI")
		local amount = gui and gui:FindFirstChild("Amount")
		if amount and amount:IsA("TextLabel") then
			setupAmountAnimation(amount)
		end
	end
end

function DisplayController:KnitStart()
	local DisplayService = Knit.GetService("DisplayService")
	local ValueService   = Knit.GetService("ValueService")
	local PlotController = Knit.GetController("PlotController")
	local PlotService    = Knit.GetService("PlotService")

	local function trySetupPlot(plotIndex: number)
		if not plotIndex then return end
		local mapsFolder  = Workspace:FindFirstChild("Maps")
		local plotsFolder = mapsFolder and mapsFolder:FindFirstChild("Plots")
		local plotModel   = plotsFolder and plotsFolder:FindFirstChild("Plot" .. plotIndex)
		if plotModel then
			setupCollectButtons(plotModel)
		end
	end

	-- Nếu plot đã assign trước khi KnitStart chạy (Player 2 hay join muộn)
	trySetupPlot(PlotController:GetMyPlotIndex())

	-- Lắng nghe assign mới
	PlotService.PlotAssigned:Connect(function(plotIndex)
		trySetupPlot(plotIndex)
	end)

	-- Floating coins on display pad creatures
	DisplayService.DisplayValueTick:Connect(function(padIndex, amount)
		local plotIndex = PlotController:GetMyPlotIndex()
		if not plotIndex then return end

		local mapsFolder = Workspace:FindFirstChild("Maps")
		local plotsFolder = mapsFolder and mapsFolder:FindFirstChild("Plots")
		if not plotsFolder then return end
		local plotModel = plotsFolder:FindFirstChild("Plot" .. plotIndex)
		if not plotModel then return end

		local slot = plotModel:FindFirstChild("Slot" .. padIndex, true)
		local pad = slot and slot:FindFirstChild("Spawn") :: BasePart
		if not pad then return end

		spawnFloatingNumber(pad, amount)
	end)
end

return DisplayController
