local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local StealController = Knit.CreateController({
	Name = "StealController",
})

local player = Players.LocalPlayer
local isStealing = false
local stealStartTime = 0
local stealDuration = 0
local targetUserId = nil

-- UI elements
local progressFrame = nil
local progressBar = nil
local progressLabel = nil

function StealController:KnitInit()
	self:_findStealUI()
end

function StealController:KnitStart()
	local StealService = Knit.GetService("StealService")

	StealService.StealStarted:Connect(function(tUserId, duration)
		isStealing = true
		stealStartTime = tick()
		stealDuration = duration
		targetUserId = tUserId
		self:_showProgress(true)
	end)

	StealService.StealCancelled:Connect(function()
		isStealing = false
		targetUserId = nil
		self:_showProgress(false)
	end)

	StealService.StealSucceeded:Connect(function(targetName)
		isStealing = false
		targetUserId = nil
		self:_showProgress(false)

		local HUDController = Knit.GetController("HUDController")
		HUDController:ShowNotification("Stole creature from " .. targetName .. "!", Color3.fromRGB(255, 50, 50))
	end)

	StealService.StealFailed:Connect(function(reason)
		isStealing = false
		targetUserId = nil
		self:_showProgress(false)

		local HUDController = Knit.GetController("HUDController")
		HUDController:ShowNotification("Steal failed: " .. reason, Color3.fromRGB(200, 100, 100))
	end)

	-- Update progress bar
	RunService.Heartbeat:Connect(function()
		if isStealing and progressFrame.Visible then
			local elapsed = tick() - stealStartTime
			local progress = math.clamp(elapsed / stealDuration, 0, 1)
			progressBar.Size = UDim2.new(progress, 0, 1, 0)
			progressLabel.Text = string.format("Stealing... %.0f%%", progress * 100)
		end
	end)

end

function StealController:_findStealUI()
	local playerGui = player:WaitForChild("PlayerGui")
	local screenGui = playerGui:WaitForChild("StealUI")
	progressFrame = screenGui:WaitForChild("StealProgress")
	progressBar = progressFrame:WaitForChild("Bar")
	progressLabel = progressFrame:WaitForChild("Label")
end

function StealController:_showProgress(visible: boolean)
	if progressFrame then
		progressFrame.Visible = visible
		if not visible then
			progressBar.Size = UDim2.new(0, 0, 1, 0)
		end
	end
end


function StealController:IsStealing(): boolean
	return isStealing
end

return StealController
