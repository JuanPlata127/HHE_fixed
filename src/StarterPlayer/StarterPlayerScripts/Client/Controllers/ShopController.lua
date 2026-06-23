local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local ShopConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ShopConfig)

local ShopController = Knit.CreateController({ Name = "ShopController" })

local LocalPlayer = Players.LocalPlayer

-- GUI references (populated from pre-built StarterGui/ShopGui)
local screenGui = nil
local overlay   = nil
local panel     = nil
local isOpen    = false

-- ─────────────────────────────────────────────────────────────
-- Theme constants
-- ─────────────────────────────────────────────────────────────

local COLORS = {
	BG          = Color3.fromRGB(15, 15, 25),
	PANEL       = Color3.fromRGB(22, 22, 38),
	HEADER      = Color3.fromRGB(18, 18, 30),
	CARD        = Color3.fromRGB(30, 30, 50),
	CARD_HOVER  = Color3.fromRGB(38, 38, 62),
	DIVIDER     = Color3.fromRGB(45, 45, 70),
	TEXT_MAIN   = Color3.fromRGB(240, 240, 255),
	TEXT_SUB    = Color3.fromRGB(160, 160, 185),
	TEXT_MUTED  = Color3.fromRGB(100, 100, 130),
	ROBUX       = Color3.fromRGB(255, 215, 0),
	GAMEPASS    = Color3.fromRGB(80, 140, 255),
	BTN_BUY     = Color3.fromRGB(50, 200, 100),
	BTN_OWNED   = Color3.fromRGB(60, 60, 90),
	BTN_DISABLE = Color3.fromRGB(60, 60, 90),
	SECTION     = Color3.fromRGB(120, 120, 160),
}

local FONT = Enum.Font.GothamBold
local FONT_REG = Enum.Font.Gotham

-- ─────────────────────────────────────────────────────────────
-- GUI builders (item cards only — panel/header pre-built in Studio)
-- ─────────────────────────────────────────────────────────────

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = parent
	return c
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color or COLORS.DIVIDER
	s.Thickness = thickness or 1.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

-- Creates the item card for a shop entry
-- Returns the card Frame and the buy button
local function createItemCard(parent, item, isGamePass)
	local card = Instance.new("Frame")
	card.Name = item.Name
	card.Size = UDim2.new(1, 0, 0, 105)
	card.BackgroundColor3 = COLORS.CARD
	card.BorderSizePixel = 0
	card.Parent = parent
	corner(card, 12)
	stroke(card, COLORS.DIVIDER, 1)

	-- Left accent bar
	local accent = Instance.new("Frame")
	accent.Name = "Accent"
	accent.Size = UDim2.new(0, 4, 1, -16)
	accent.Position = UDim2.new(0, 0, 0, 8)
	accent.BackgroundColor3 = item.Color
	accent.BorderSizePixel = 0
	accent.Parent = card
	corner(accent, 2)

	-- Content area
	local content = Instance.new("Frame")
	content.Size = UDim2.new(1, -200, 1, 0)
	content.Position = UDim2.new(0, 18, 0, 0)
	content.BackgroundTransparency = 1
	content.Parent = card

	-- Item name
	local nameLabel = Instance.new("TextLabel")
	nameLabel.Size = UDim2.new(1, 0, 0, 30)
	nameLabel.Position = UDim2.new(0, 0, 0, 16)
	nameLabel.BackgroundTransparency = 1
	nameLabel.Text = item.Name
	nameLabel.TextSize = 30
	nameLabel.TextColor3 = COLORS.TEXT_MAIN
	nameLabel.Font = FONT
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.Parent = content

	-- Description
	local descLabel = Instance.new("TextLabel")
	descLabel.Size = UDim2.new(1, 0, 0, 40)
	descLabel.Position = UDim2.new(0, 0, 0, 50)
	descLabel.BackgroundTransparency = 1
	descLabel.Text = item.Description
	descLabel.TextSize = 22
	descLabel.TextColor3 = COLORS.TEXT_SUB
	descLabel.Font = FONT_REG
	descLabel.TextXAlignment = Enum.TextXAlignment.Left
	descLabel.TextWrapped = true
	descLabel.Parent = content

	-- Right side: price + button
	local rightPanel = Instance.new("Frame")
	rightPanel.Size = UDim2.new(0, 160, 1, 0)
	rightPanel.Position = UDim2.new(1, -168, 0, 0)
	rightPanel.BackgroundTransparency = 1
	rightPanel.Parent = card

	-- Price row
	local priceRow = Instance.new("Frame")
	priceRow.Size = UDim2.new(1, 0, 0, 26)
	priceRow.Position = UDim2.new(0, 0, 0, 20)
	priceRow.BackgroundTransparency = 1
	priceRow.Parent = rightPanel

	local robuxIcon = Instance.new("TextLabel")
	robuxIcon.Size = UDim2.new(0, 24, 1, 0)
	robuxIcon.BackgroundTransparency = 1
	robuxIcon.Text = "R$"
	robuxIcon.TextSize = 24
	robuxIcon.TextColor3 = COLORS.ROBUX
	robuxIcon.Font = FONT
	robuxIcon.TextXAlignment = Enum.TextXAlignment.Left
	robuxIcon.Parent = priceRow

	local priceLabel = Instance.new("TextLabel")
	priceLabel.Size = UDim2.new(1, -26, 1, 0)
	priceLabel.Position = UDim2.new(0, 26, 0, 0)
	priceLabel.BackgroundTransparency = 1
	priceLabel.Text = tostring(item.Robux)
	priceLabel.TextSize = 27
	priceLabel.TextColor3 = COLORS.TEXT_MAIN
	priceLabel.Font = FONT
	priceLabel.TextXAlignment = Enum.TextXAlignment.Left
	priceLabel.Parent = priceRow

	-- Buy button
	local buyBtn = Instance.new("TextButton")
	buyBtn.Name = "BuyButton"
	buyBtn.Size = UDim2.new(1, 0, 0, 34)
	buyBtn.Position = UDim2.new(0, 0, 1, -42)
	buyBtn.BackgroundColor3 = COLORS.BTN_BUY
	buyBtn.Text = isGamePass and "Buy Pass" or "Purchase"
	buyBtn.TextSize = 24
	buyBtn.TextScaled = true
	buyBtn.TextColor3 = Color3.new(1, 1, 1)
	buyBtn.Font = FONT
	buyBtn.AutoButtonColor = false
	buyBtn.BorderSizePixel = 0
	buyBtn.Parent = rightPanel
	corner(buyBtn, 10)

	-- Hover effect on buy button
	buyBtn.MouseEnter:Connect(function()
		if buyBtn.Active then
			TweenService:Create(buyBtn, TweenInfo.new(0.1), {
				BackgroundColor3 = Color3.fromRGB(60, 220, 110),
			}):Play()
		end
	end)
	buyBtn.MouseLeave:Connect(function()
		if buyBtn.Active then
			TweenService:Create(buyBtn, TweenInfo.new(0.1), {
				BackgroundColor3 = COLORS.BTN_BUY,
			}):Play()
		end
	end)

	return card, buyBtn
end

-- ─────────────────────────────────────────────────────────────
-- Populate scroll with section headers + item cards
-- ─────────────────────────────────────────────────────────────

local function sectionHeader(scroll, text, layoutOrder)
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 28)
	row.BackgroundTransparency = 1
	row.LayoutOrder = layoutOrder
	row.Parent = scroll

	local line1 = Instance.new("Frame")
	line1.Size = UDim2.new(0, 12, 0, 1)
	line1.Position = UDim2.new(0, 0, 0.5, 0)
	line1.BackgroundColor3 = COLORS.DIVIDER
	line1.BorderSizePixel = 0
	line1.Parent = row

	local sectionLabel = Instance.new("TextLabel")
	sectionLabel.Size = UDim2.new(1, -32, 1, 0)
	sectionLabel.Position = UDim2.new(0, 16, 0, 0)
	sectionLabel.BackgroundTransparency = 1
	sectionLabel.Text = text
	sectionLabel.TextSize = 21
	sectionLabel.TextColor3 = COLORS.SECTION
	sectionLabel.Font = FONT
	sectionLabel.TextXAlignment = Enum.TextXAlignment.Left
	sectionLabel.Parent = row
end

function ShopController:_populateCards(scroll)
	-- Clear any previously created dynamic children (keep UIListLayout / UIPadding)
	for _, child in scroll:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end

	-- Ensure UIListLayout exists (pre-built GUI may already have one)
	if not scroll:FindFirstChildOfClass("UIListLayout") then
		local listLayout = Instance.new("UIListLayout")
		listLayout.SortOrder = Enum.SortOrder.LayoutOrder
		listLayout.Padding = UDim.new(0, 8)
		listLayout.Parent = scroll
	end

	if not scroll:FindFirstChildOfClass("UIPadding") then
		local padding = Instance.new("UIPadding")
		padding.PaddingTop    = UDim.new(0, 6)
		padding.PaddingBottom = UDim.new(0, 12)
		padding.PaddingLeft   = UDim.new(0, 2)
		padding.PaddingRight  = UDim.new(0, 6)
		padding.Parent = scroll
	end

	-- GAME PASSES section
	sectionHeader(scroll, "GAME PASSES", 1)

	local gpConfig = ShopConfig.GamePasses.ExtraSlots
	local gpCard, gpBtn = createItemCard(scroll, gpConfig, true)
	gpCard.LayoutOrder = 2
	self._gpCard = gpCard
	self._gpBtn  = gpBtn

	-- DEVELOPER PRODUCTS section
	sectionHeader(scroll, "DEVELOPER PRODUCTS", 3)

	local devOrder = 4
	self._devBtns = {}
	for key, devConfig in ShopConfig.DevProducts do
		local card, btn = createItemCard(scroll, devConfig, false)
		card.LayoutOrder = devOrder
		self._devBtns[key] = btn
		devOrder += 1
	end
end

-- ─────────────────────────────────────────────────────────────
-- Reference pre-built GUI from PlayerGui (cloned from StarterGui)
-- ─────────────────────────────────────────────────────────────

function ShopController:_findGui()
	local playerGui = LocalPlayer:WaitForChild("PlayerGui")
	screenGui = playerGui:WaitForChild("ShopGui")
	panel     = screenGui:WaitForChild("ShopPanel")
	overlay   = screenGui:WaitForChild("Overlay")

	-- Wire overlay click-to-close
	overlay.Activated:Connect(function()
		self:_closeShop()
	end)

	-- Wire close button inside Header (if present in pre-built GUI)
	local header = panel:FindFirstChild("Header")
	if header then
		local closeBtn = header:FindFirstChild("CloseBtn")
		if closeBtn then
			closeBtn.Activated:Connect(function()
				self:_closeShop()
			end)
			closeBtn.MouseEnter:Connect(function()
				TweenService:Create(closeBtn, TweenInfo.new(0.1), {
					BackgroundColor3 = Color3.fromRGB(180, 50, 50),
					TextColor3 = Color3.new(1, 1, 1),
				}):Play()
			end)
			closeBtn.MouseLeave:Connect(function()
				TweenService:Create(closeBtn, TweenInfo.new(0.1), {
					BackgroundColor3 = Color3.fromRGB(60, 40, 60),
					TextColor3 = Color3.fromRGB(220, 150, 150),
				}):Play()
			end)
		end
	end

	local scroll = panel:WaitForChild("ScrollContent")
	self:_populateCards(scroll)
end

-- ─────────────────────────────────────────────────────────────
-- UIScale: CollectionService-based responsive scaling
-- Reference resolution: 1920×1080
-- ─────────────────────────────────────────────────────────────

function ShopController:_setupUIScale()
	local camera = workspace.CurrentCamera

	local function updateScale()
		local vp = camera.ViewportSize
		local s = math.min(vp.X / 1920, vp.Y / 1080) * 1.5
		for _, obj in CollectionService:GetTagged("UIScale") do
			if obj:IsA("UIScale") then
				obj.Scale = s
			end
		end
	end

	-- Update whenever viewport resizes (orientation change, window resize)
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)

	-- Handle UIScale objects that replicate after this runs
	CollectionService:GetInstanceAddedSignal("UIScale"):Connect(function(obj)
		if obj:IsA("UIScale") then
			local vp = camera.ViewportSize
			obj.Scale = math.min(vp.X / 1920, vp.Y / 1080) * 1.5
		end
	end)

	updateScale()
end

-- ─────────────────────────────────────────────────────────────
-- Open / Close with animation
-- ─────────────────────────────────────────────────────────────

function ShopController:_openShop()
	if isOpen then return end
	isOpen = true

	screenGui.Enabled = true

	panel.Position = UDim2.new(0.5, 0, 0.6, 0)
	panel.BackgroundTransparency = 1
	overlay.BackgroundTransparency = 1

	TweenService:Create(overlay, TweenInfo.new(0.2), {
		BackgroundTransparency = 0.45,
	}):Play()
	TweenService:Create(panel, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 0.5, 0),
		BackgroundTransparency = 0,
	}):Play()

	local ShopService = Knit.GetService("ShopService")
	ShopService:GetShopState():andThen(function(state)
		if isOpen then
			self:_applyState(state)
		end
	end):catch(function(err)
		warn("[ShopController] GetShopState failed:", err)
	end)
end

function ShopController:_closeShop()
	if not isOpen then return end
	isOpen = false

	TweenService:Create(overlay, TweenInfo.new(0.2), {
		BackgroundTransparency = 1,
	}):Play()
	local closeTween = TweenService:Create(panel, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		Position = UDim2.new(0.5, 0, 0.6, 0),
		BackgroundTransparency = 1,
	})
	closeTween:Play()
	closeTween.Completed:Connect(function()
		screenGui.Enabled = false
	end)
end

-- ─────────────────────────────────────────────────────────────
-- Apply server state to GUI buttons
-- ─────────────────────────────────────────────────────────────

function ShopController:_applyState(state)
	local gpBtn = self._gpBtn
	if state.OwnsExtraSlots then
		gpBtn.Text = "Owned ✓"
		gpBtn.BackgroundColor3 = COLORS.BTN_OWNED
		gpBtn.Active = false
		gpBtn.AutoButtonColor = false
	else
		gpBtn.Text = "Buy Pass"
		gpBtn.BackgroundColor3 = COLORS.BTN_BUY
		gpBtn.Active = true
	end

	local devBtns = self._devBtns

	if devBtns.InstantShield then
		devBtns.InstantShield.Text = "Purchase"
		devBtns.InstantShield.BackgroundColor3 = COLORS.BTN_BUY
		devBtns.InstantShield.Active = true
	end

	if devBtns.IncomeBoost then
		if state.BoostRemaining > 0 then
			local mins = math.ceil(state.BoostRemaining / 60)
			devBtns.IncomeBoost.Text = mins .. "m left"
			devBtns.IncomeBoost.BackgroundColor3 = Color3.fromRGB(255, 140, 0)
		else
			devBtns.IncomeBoost.Text = "Purchase"
			devBtns.IncomeBoost.BackgroundColor3 = COLORS.BTN_BUY
		end
		devBtns.IncomeBoost.Active = true
	end

	if devBtns.RestoreCreature then
		if state.CanRestoreCreature then
			devBtns.RestoreCreature.Text = "Restore!"
			devBtns.RestoreCreature.BackgroundColor3 = ShopConfig.DevProducts.RestoreCreature.Color
			devBtns.RestoreCreature.Active = true
		else
			devBtns.RestoreCreature.Text = "Nothing to restore"
			devBtns.RestoreCreature.BackgroundColor3 = COLORS.BTN_DISABLE
			devBtns.RestoreCreature.Active = false
		end
	end
end

-- ─────────────────────────────────────────────────────────────
-- Purchase handlers
-- ─────────────────────────────────────────────────────────────

function ShopController:_connectPurchase()
	self._gpBtn.Activated:Connect(function()
		if not self._gpBtn.Active then return end
		MarketplaceService:PromptGamePassPurchase(LocalPlayer, ShopConfig.GamePasses.ExtraSlots.Id)
	end)

	for key, btn in self._devBtns do
		local productId = ShopConfig.DevProducts[key].Id
		btn.Activated:Connect(function()
			if not btn.Active then return end
			MarketplaceService:PromptProductPurchase(LocalPlayer, productId)
		end)
	end

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(_player, passId, wasPurchased)
		if passId == ShopConfig.GamePasses.ExtraSlots.Id and wasPurchased and isOpen then
			local ShopService = Knit.GetService("ShopService")
			local state = ShopService:GetShopState()
			self:_applyState(state)
		end
	end)

	MarketplaceService.PromptProductPurchaseFinished:Connect(function(_userId, productId, wasPurchased)
		if wasPurchased and isOpen then
			task.delay(1.5, function()
				if isOpen then
					local ShopService = Knit.GetService("ShopService")
					local state = ShopService:GetShopState()
					self:_applyState(state)
				end
			end)
		end
	end)
end

-- ─────────────────────────────────────────────────────────────
-- Knit lifecycle
-- ─────────────────────────────────────────────────────────────

function ShopController:KnitInit()
	self:_findGui()
	self:_setupUIScale()
end

function ShopController:KnitStart()
	self:_connectPurchase()

	local ShopService = Knit.GetService("ShopService")
	ShopService.PurchaseResult:Connect(function(_key, _success, _message)
		if isOpen then
			ShopService:GetShopState():andThen(function(state)
				if isOpen then self:_applyState(state) end
			end)
		end
	end)

	-- Connect ProximityPrompts on all ShopParts
	local shopsFolder = workspace:WaitForChild("Shops", 10)
	if not shopsFolder then
		warn("[ShopController] Workspace.Shops not found")
		return
	end

	local connected = {}

	local function connectPrompt(prompt)
		if connected[prompt] then return end
		local parent = prompt.Parent
		local shopPart = parent and (parent.Name == "ShopPart" and parent or parent.Parent)
		if not shopPart or shopPart.Name ~= "ShopPart" then return end
		if not shopPart:IsDescendantOf(shopsFolder) then return end

		connected[prompt] = true
		prompt.ActionText = "Open Shop"
		prompt.ObjectText = "Robux Shop"
		prompt.HoldDuration = 0
		prompt.Triggered:Connect(function()
			self:_openShop()
		end)
	end

	for _, desc in shopsFolder:GetDescendants() do
		if desc:IsA("ProximityPrompt") then
			connectPrompt(desc)
		end
	end

	shopsFolder.DescendantAdded:Connect(function(desc)
		if desc:IsA("ProximityPrompt") then
			connectPrompt(desc)
		end
	end)
end

return ShopController
