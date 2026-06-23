local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local SlotConfig = require(ReplicatedStorage.Shared.Config.SlotConfig)
local FormatNumber = require(ReplicatedStorage.Shared.Util.FormatNumber)

local SlotShopController = Knit.CreateController({ Name = "SlotShopController" })

local player = Players.LocalPlayer
local TWEEN_INFO = TweenInfo.new(0.35, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)

local SLOT_SHOP_NAMES = {
	"SlotShops1", "SlotShops2", "SlotShops3",
	"SlotShops4", "SlotShops5", "SlotShops6",
}

local isOpen = false
local addSlotFrame = nil
local scrollingFrame = nil
local originalPos: UDim2 = nil
local addSlotTemplate = nil
local currentSlotLevel = 0

local function getPrompt(model: Model): ProximityPrompt?
	return model:FindFirstChildWhichIsA("ProximityPrompt", true)
end

local function closeFrame()
	if not addSlotFrame or not isOpen then return end
	isOpen = false
	local offscreen = UDim2.new(originalPos.X.Scale, originalPos.X.Offset, 1.5, 0)
	local tween = TweenService:Create(addSlotFrame, TWEEN_INFO, { Position = offscreen })
	tween.Completed:Connect(function()
		addSlotFrame.Visible = false
	end)
	tween:Play()
end

local function populateScrolling()
	if not scrollingFrame or not addSlotTemplate then return end

	for _, child in scrollingFrame:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end

	local upgrade = SlotConfig.Upgrades[currentSlotLevel + 1]
	local currentSlots = SlotConfig.Upgrades[currentSlotLevel] and SlotConfig.Upgrades[currentSlotLevel].Slots or SlotConfig.DefaultSlots

	local clone = addSlotTemplate:Clone()

	if upgrade then
		clone.Buttons.Money:FindFirstChild("Text").Text = FormatNumber(upgrade.Price)
		clone.Stats.Before:FindFirstChild("Text").Text  = tostring(currentSlots)
		clone.Stats.After:FindFirstChild("Text").Text   = tostring(upgrade.Slots)

		-- Buy button — Knit returns a Promise, use :andThen()
		local moneyBtn = clone.Buttons.Money
		moneyBtn.Activated:Connect(function()
			moneyBtn.Active = false
			local SlotService = Knit.GetService("SlotService")
			local HUDController = Knit.GetController("HUDController")
			SlotService:BuySlot():andThen(function(success, msg)
				if success then
					currentSlotLevel += 1
					HUDController:ShowNotification("Slot purchased! You now have " .. tostring(upgrade.Slots) .. " display pads.", Color3.fromRGB(50, 200, 100))
					local isMax = SlotConfig.Upgrades[currentSlotLevel + 1] == nil
					if isMax then
						moneyBtn:FindFirstChild("Text").Text = "Max"
						moneyBtn.Active = false
					end
					task.wait(0.6)
					closeFrame()
				else
					local errorMsg = if msg == "Not enough coins"
						then "Not enough coins to buy this slot!"
						else if msg == "Max slots reached"
							then "You already have the maximum number of slots!"
							else "Purchase failed. Please try again."
					HUDController:ShowNotification(errorMsg, Color3.fromRGB(220, 60, 60))
					moneyBtn.Active = true
				end
			end)
		end)
	else
		-- Max slots reached — disable button and update label
		clone.Buttons.Money:FindFirstChild("Text").Text = "MAX"
		clone.Buttons.Money.Active = false
		clone.Stats.Before:FindFirstChild("Text").Text = tostring(currentSlots)
		clone.Stats.After:FindFirstChild("Text").Text  = tostring(currentSlots)
	end

	clone.Parent = scrollingFrame
end

local function openFrame()
	if not addSlotFrame then return end
	if isOpen then
		closeFrame()
		return
	end
	populateScrolling()
	isOpen = true
	addSlotFrame.Position = UDim2.new(originalPos.X.Scale, originalPos.X.Offset, 1.5, 0)
	addSlotFrame.Visible = true
	TweenService:Create(addSlotFrame, TWEEN_INFO, { Position = originalPos }):Play()
end

function SlotShopController:KnitStart()
	local DataService = Knit.GetService("DataService")

	DataService.DataLoaded:Connect(function(data)
		currentSlotLevel = data.SlotLevel or 0
	end)

	local gui = player:WaitForChild("PlayerGui"):WaitForChild("GUI")
	local frames = gui:WaitForChild("Frames")
	addSlotFrame = frames:WaitForChild("AddSlot")
	scrollingFrame = addSlotFrame:WaitForChild("Scrolling")
	originalPos = addSlotFrame.Position
	addSlotFrame.Visible = false

	addSlotTemplate = ReplicatedStorage:WaitForChild("Templates"):WaitForChild("AddSlotTemplate")

	local closeBtn = addSlotFrame:FindFirstChild("Close", true)
	if closeBtn and closeBtn:IsA("GuiButton") then
		closeBtn.MouseButton1Click:Connect(closeFrame)
	end

	local mapsFolder = workspace:WaitForChild("Maps", 10)
	if not mapsFolder then
		warn("[SlotShopController] Workspace.Maps not found")
		return
	end

	local slotShopsFolder = mapsFolder:WaitForChild("SlotShop", 10)
	if not slotShopsFolder then
		warn("[SlotShopController] Workspace.Maps.SlotShop not found")
		return
	end

	local function connectShop(model: Instance)
		local prompt = getPrompt(model)
		if not prompt then
			warn("[SlotShopController] ProximityPrompt not found in", model.Name)
			return
		end

		prompt.ActionText           = "Buy More Slots"
		prompt.ObjectText           = "Slot Shop"
		prompt.HoldDuration         = 0
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight  = false

		prompt.Triggered:Connect(function(triggeringPlayer)
			if triggeringPlayer ~= player then return end
			openFrame()
		end)
	end

	for _, name in SLOT_SHOP_NAMES do
		local model = slotShopsFolder:FindFirstChild(name)
		if model then
			connectShop(model)
		else
			warn("[SlotShopController] Model not found:", name)
		end
	end
end

function SlotShopController:KnitInit() end

return SlotShopController
