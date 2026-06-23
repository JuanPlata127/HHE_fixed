local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local Trove = require(ReplicatedStorage.Packages.trove)
local FormatNumber = require(ReplicatedStorage.Shared.Util.FormatNumber)

local NOTIF_DURATION = 4 -- giây hiển thị mỗi notification

local HUDController = Knit.CreateController({
	Name = "HUDController",
})

local player = Players.LocalPlayer
local screenGui = nil
local coinsLabel = nil
local moneyLabel = nil
local creatureInfoLabel = nil
local notificationFrame = nil
local notifTemplate = nil
local stealAlertOverlay = nil
local stealAlertSound = nil

function HUDController:KnitInit()
	self:_findHUD()
end

function HUDController:KnitStart()
	local DataService = Knit.GetService("DataService")
	local NotificationService = Knit.GetService("NotificationService")
	local BountyService = Knit.GetService("BountyService")
	local ValueService = Knit.GetService("ValueService")

	DataService.CoinsUpdated:Connect(function(coins)
		self:_updateCoins(coins)
	end)

	NotificationService.OnNotification:Connect(function(message, colorData)
		local color = Color3.new(colorData[1], colorData[2], colorData[3])
		self:ShowNotification(message, color)
	end)

	-- Visual indicator on bounty creature
	local bountyHighlight = nil
	local bountyCrown     = nil

	local function clearBountyVisuals()
		if bountyHighlight and bountyHighlight.Parent then bountyHighlight:Destroy() end
		if bountyCrown     and bountyCrown.Parent     then bountyCrown:Destroy()     end
		bountyHighlight = nil
		bountyCrown     = nil
	end

	local function applyBountyVisuals(model: Instance)
		clearBountyVisuals()

		local h = Instance.new("Highlight")
		h.FillColor           = Color3.fromRGB(255, 215, 0)
		h.OutlineColor        = Color3.fromRGB(255, 180, 0)
		h.FillTransparency    = 0.6
		h.OutlineTransparency = 0
		h.Adornee             = model
		h.Parent              = model
		bountyHighlight       = h

		local rootPart = model:IsA("BasePart") and model
			or model:FindFirstChildOfClass("BasePart")
		if rootPart then
			local bb = Instance.new("BillboardGui")
			bb.Size        = UDim2.new(0, 40, 0, 40)
			bb.StudsOffset = Vector3.new(0, 6, 0)
			bb.AlwaysOnTop = false
			bb.Adornee     = rootPart
			bb.Parent      = rootPart

			local crown = Instance.new("TextLabel")
			crown.Size                   = UDim2.new(1, 0, 1, 0)
			crown.BackgroundTransparency = 1
			crown.Text                   = "👑"
			crown.TextScaled             = true
			crown.Parent                 = bb
			bountyCrown = bb
		end
	end

	BountyService.BountyChanged:Connect(function(bountyUserId)
		clearBountyVisuals()
		if not bountyUserId then return end

		-- Find the bounty creature in Workspace
		local creaturesFolder = game:GetService("Workspace"):FindFirstChild("Creatures")
		if not creaturesFolder then return end
		for _, model in creaturesFolder:GetChildren() do
			local ownerId = model:GetAttribute("OwnerUserId")
			if ownerId == bountyUserId then
				applyBountyVisuals(model)
				break
			end
		end

		-- Also watch for creature spawning later (bounty target hatches after signal)
		creaturesFolder.ChildAdded:Connect(function(model)
			if bountyHighlight then return end -- already applied
			task.defer(function()
				if model:GetAttribute("OwnerUserId") == bountyUserId then
					applyBountyVisuals(model)
				end
			end)
		end)
	end)

	local StealService = Knit.GetService("StealService")
	StealService.StealAlertFired:Connect(function()
		self:_flashStealAlert()
	end)
	StealService.StealEnded:Connect(function()
		if stealAlertSound then stealAlertSound:Stop() end
	end)

	ValueService.ValueUpdated:Connect(function(_value)
		-- CreatureInfo label is hidden; no update needed
	end)
end

function HUDController:_findHUD()
	local playerGui = player:WaitForChild("PlayerGui")
	screenGui = playerGui:WaitForChild("GameHUD")

	local playerStatus = screenGui:WaitForChild("PlayerStatus")
	local coinsFrame = playerStatus:WaitForChild("CoinsFrame")
	coinsLabel = coinsFrame:WaitForChild("CoinsLabel")

	creatureInfoLabel = screenGui:FindFirstChild("CreatureInfo")
	if creatureInfoLabel then
		creatureInfoLabel.Visible = false
	end

	local gui = playerGui:WaitForChild("GUI")
	local labelsFrame = gui:WaitForChild("HUD"):WaitForChild("Labels")
	moneyLabel = labelsFrame:WaitForChild("Money")

	local buttons = gui:WaitForChild("HUD"):WaitForChild("Buttons")
	local frames  = gui:WaitForChild("Frames")

	notificationFrame = frames:WaitForChild("Notifications")
	notifTemplate = ReplicatedStorage:WaitForChild("Templates"):WaitForChild("NotificationTemplate")
	stealAlertOverlay = screenGui:WaitForChild("StealAlertOverlay")

	-- Sound may or may not be in the pre-built GUI
	stealAlertSound = screenGui:FindFirstChild("StealAlertSound")
	if not stealAlertSound then
		stealAlertSound = Instance.new("Sound")
		stealAlertSound.Name = "StealAlertSound"
		stealAlertSound.SoundId = "rbxassetid://84539167165388"
		stealAlertSound.Volume = 0.6
		stealAlertSound.PlaybackSpeed = 2
		stealAlertSound.Looped = true
		stealAlertSound.Parent = screenGui
	end
end

function HUDController:_updateCoins(coins: number)
	local formatted = FormatNumber(coins)
	if coinsLabel then coinsLabel.Text = formatted end
	if moneyLabel then moneyLabel.Text = "$" .. formatted end
end

function HUDController:UpdateCreatureInfo(text: string)
	if creatureInfoLabel then
		creatureInfoLabel.Text = text
		creatureInfoLabel.Visible = true
	end
end

function HUDController:ShowNotification(message: string, color: Color3?)
	if not notificationFrame or not notifTemplate then return end

	local notif = notifTemplate:Clone()
	notif.Text = message
	notif.BackgroundColor3 = color or Color3.fromRGB(50, 50, 50)
	notif.Parent = notificationFrame

	local t = Trove.new()
	t:Add(notif)
	task.delay(NOTIF_DURATION, function()
		t:Destroy()
	end)
end

-- Flash a red overlay when the local player is being stolen from
function HUDController:_flashStealAlert()
	if not stealAlertOverlay then return end
	if stealAlertSound then stealAlertSound:Play() end

	-- Snap to visible then fade out
	stealAlertOverlay.BackgroundTransparency = 0.45
	TweenService:Create(
		stealAlertOverlay,
		TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

-- Large centered banner that fades after ~2s — used for evolution
function HUDController:ShowEvolutionBanner(tier: string)
	if not screenGui then return end

	local banner = Instance.new("TextLabel")
	banner.Name = "EvoBanner"
	banner.Size = UDim2.new(0, 420, 0, 80)
	banner.Position = UDim2.new(0.5, -210, 0.33, 0)
	banner.AnchorPoint = Vector2.new(0, 0)
	banner.BackgroundColor3 = Color3.fromRGB(0, 180, 255)
	banner.BackgroundTransparency = 0.15
	banner.Text = "EVOLVED to " .. tier .. "!"
	banner.TextColor3 = Color3.new(1, 1, 1)
	banner.TextScaled = true
	banner.Font = Enum.Font.GothamBold
	banner.ZIndex = 8
	banner.Parent = screenGui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = banner

	-- Hold for 1.5s then fade out
	task.delay(1.5, function()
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

function HUDController:SetHasCreature(_hasCreature: boolean)
	if creatureInfoLabel then
		creatureInfoLabel.Visible = not _hasCreature
	end
end

function HUDController:GetScreenGui()
	return screenGui
end

return HUDController
