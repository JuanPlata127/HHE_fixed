
local Players = game:GetService("Players")

local tool = script.Parent
local handle = tool:WaitForChild("Handle")
local playSwingFX: RemoteEvent = tool:WaitForChild("PlaySwingFX")

local player = Players.LocalPlayer
local Mouse = player:GetMouse()

local SwingSound = handle:WaitForChild("SwingSound")
local SwingAnim = tool:WaitForChild("SwingAnimation")
local MOUSE_ICON = "rbxasset://textures/GunCursor.png"

local swingTrack: AnimationTrack? = nil

local function Cleanup()
	if swingTrack then
		swingTrack:Stop()
		swingTrack:Destroy()
		swingTrack = nil
	end

	if Mouse then
		Mouse.Icon = "" 
	end
end

tool.Equipped:Connect(function()
	local character = tool.Parent
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local animator = humanoid:WaitForChild("Animator")
	if not animator then return end

	if not swingTrack then
		swingTrack = animator:LoadAnimation(SwingAnim)
		swingTrack.Priority = Enum.AnimationPriority.Action
	end

	if Mouse then
		Mouse.Icon = MOUSE_ICON
	end
end)

playSwingFX.OnClientEvent:Connect(function()
	if SwingSound then
		SwingSound:Play()
	end

	if swingTrack then
		swingTrack:Play()
	end
end)

tool.Unequipped:Connect(Cleanup)
tool.Destroying:Connect(Cleanup)