local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Trove = require(game:GetService("ReplicatedStorage").Packages.trove)

local ICON_NORMAL    = "rbxasset://textures/GunCursor.png"
local ICON_DISABLED  = "rbxasset://textures/GunWaitCursor.png"
local SWING_COOLDOWN = 0.6   -- must match server BatComponent SWING_COOLDOWN
local INDICATOR_SIZE = 44    -- pixels, diameter of the cooldown ring

-- True when the device has a touch screen and no physical keyboard (mobile/tablet)
local isMobile = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local BatComponent = {}
BatComponent.__index = BatComponent

function BatComponent.new(tool: Tool, mouse: Mouse)
	local self = setmetatable({}, BatComponent)
	self._trove        = Trove.new()
	self._tool         = tool
	self._mouse        = mouse
	self._overlay      = nil
	self._label        = nil
	self._cooldownConn = nil

	self:_updateIcon()
	self:_buildOverlay()

	self._trove:Connect(tool.Changed, function(prop)
		if prop == "Enabled" then
			self:_updateIcon()
			if not tool.Enabled then
				self:_showCooldown()
			else
				self:_hideCooldown()
			end
		end
	end)

	return self
end

function BatComponent:_updateIcon()
	self._mouse.Icon = self._tool.Enabled and ICON_NORMAL or ICON_DISABLED
end

function BatComponent:_buildOverlay()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name           = "BatCooldownGui"
	gui.ResetOnSpawn   = false
	gui.DisplayOrder   = 200
	gui.IgnoreGuiInset = true   -- (0,0) = true screen top-left, matches Mouse.X/Y
	gui.Parent         = playerGui
	self._trove:Add(gui)

	local frame = Instance.new("Frame")
	frame.AnchorPoint           = Vector2.new(0.5, 0.5)
	frame.Size                  = UDim2.new(0, INDICATOR_SIZE, 0, INDICATOR_SIZE)
	frame.BackgroundColor3      = Color3.fromRGB(0, 0, 0)
	frame.BackgroundTransparency = 0.4
	frame.BorderSizePixel       = 0
	frame.Visible               = false
	frame.Parent                = gui
	self._overlay               = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent       = frame

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size                   = UDim2.new(1, 0, 1, 0)
	label.Font                   = Enum.Font.GothamBold
	label.TextColor3             = Color3.fromRGB(255, 255, 255)
	label.TextStrokeTransparency = 0.4
	label.TextScaled             = true
	label.ZIndex                 = 2
	label.Parent                 = frame
	self._label                  = label
end

-- Returns the screen position where the indicator should be centred.
function BatComponent:_indicatorPos(): (number, number)
	if isMobile then
		-- No cursor on mobile: show at screen centre
		local vp = workspace.CurrentCamera.ViewportSize
		return vp.X / 2, vp.Y / 2
	else
		-- Follow the mouse cursor exactly
		return self._mouse.X, self._mouse.Y
	end
end

function BatComponent:_hideCooldown()
	if self._cooldownConn then
		self._cooldownConn:Disconnect()
		self._cooldownConn = nil
	end
	if self._overlay then
		self._overlay.Visible = false
		self._label.Text      = ""
	end
end

function BatComponent:_showCooldown()
	self:_hideCooldown()

	self._overlay.Visible = true
	local startTime = tick()

	self._cooldownConn = RunService.Heartbeat:Connect(function()
		if self._tool.Enabled then
			self:_hideCooldown()
			return
		end

		local remaining = SWING_COOLDOWN - (tick() - startTime)
		if remaining <= 0 then
			self:_hideCooldown()
			return
		end

		-- Keep the indicator centred on the cursor (or screen centre on mobile)
		local x, y = self:_indicatorPos()
		self._overlay.Position = UDim2.new(0, x, 0, y)
		self._label.Text = string.format("%.1f", remaining)
	end)
end

function BatComponent:Destroy()
	self:_hideCooldown()
	self._mouse.Icon = ""
	self._trove:Destroy()
end

return BatComponent
