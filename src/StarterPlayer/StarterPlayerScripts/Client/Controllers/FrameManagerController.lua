local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Knit = require(ReplicatedStorage.Packages.knit)

local FrameManagerController = Knit.CreateController({ Name = "FrameManagerController" })

local player = Players.LocalPlayer

local BUTTON_FRAME_MAP = {
	Shop    = "Gears",
	Reward  = "FreeRewards",
	Quest   = "Quest",
	Rebirth = "Rebirth",
}

local TWEEN_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

function FrameManagerController:KnitInit()
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("GUI")
	local buttons = gui:WaitForChild("HUD"):WaitForChild("Buttons")
	local frames  = gui:WaitForChild("Frames")

	local originalPos: { [string]: UDim2 } = {}
	local activeFrame: string? = nil

	for _, frameName in BUTTON_FRAME_MAP do
		local frame = frames:FindFirstChild(frameName)
		if frame then
			originalPos[frameName] = frame.Position
			frame.Visible = false
		end
	end

	local function closeAll()
		for _, frameName in BUTTON_FRAME_MAP do
			local frame = frames:FindFirstChild(frameName)
			if frame then frame.Visible = false end
		end
		activeFrame = nil
	end

	local function openFrame(frameName: string)
		local frame = frames:FindFirstChild(frameName)
		if not frame then
			warn("[FrameManager] Frame not found:", frameName)
			return
		end

		-- Cache lazily in case frame wasn't ready during init
		if not originalPos[frameName] then
			originalPos[frameName] = frame.Position
		end
		local orig = originalPos[frameName]

		frame.Position = UDim2.new(orig.X.Scale, orig.X.Offset, 1.5, 0)
		frame.Visible  = true
		TweenService:Create(frame, TWEEN_INFO, { Position = orig }):Play()
		activeFrame = frameName
	end

	for buttonName, frameName in BUTTON_FRAME_MAP do
		local btn = buttons:FindFirstChild(buttonName)
		if not btn then
			warn("[FrameManager] Button not found:", buttonName)
			continue
		end

		btn.MouseButton1Click:Connect(function()
			if activeFrame == frameName then
				closeAll()
			else
				closeAll()
				openFrame(frameName)
			end
		end)
	end
end

function FrameManagerController:KnitStart() end

return FrameManagerController
