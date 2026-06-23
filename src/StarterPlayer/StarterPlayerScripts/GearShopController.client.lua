local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")

local GearConfigurations = require(ReplicatedStorage.Modules.GearConfigurations)
local NumberFormatter = require(ReplicatedStorage.Modules.NumberFormatter)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local gui = playerGui:WaitForChild("GUI")

local framesFolder = gui:WaitForChild("Frames")
local shopFrame = framesFolder:WaitForChild("Gears", 10)

-- Close button
if shopFrame then
	local titleFrame = shopFrame:WaitForChild("Title", 5)
	if titleFrame then
		local closeBtn = titleFrame:WaitForChild("Close", 5)
		if closeBtn then
			closeBtn.MouseButton1Click:Connect(function()
				shopFrame.Visible = false
			end)
		end
	end
end

-- Shop population
task.spawn(function()
	if not shopFrame then warn("[GearShop] Gears frame not found") return end

	local scrolling     = shopFrame:WaitForChild("Scrolling", 10)
	local templates     = ReplicatedStorage:WaitForChild("Templates", 10)
	local gearTemplate  = templates and templates:WaitForChild("GearTemplate", 10)
	local eventsFolder  = ReplicatedStorage:WaitForChild("Events", 10)
	local gearEvent     = eventsFolder and eventsFolder:WaitForChild("GearAction", 10)

	if not scrolling or not gearTemplate then
		warn("[GearShop] Missing scrolling or gearTemplate")
		return
	end
	-- gearEvent có thể nil nếu chưa tạo RemoteEvent, chỉ ảnh hưởng nút Buy

	local priceCache = {}
	local isReady = true

	local function refreshShop()
		if not shopFrame.Visible then return end

		-- Xóa cards cũ
		for _, child in ipairs(scrolling:GetChildren()) do
			if child:IsA("GuiObject") then child:Destroy() end
		end

		local ownedFolder = player:FindFirstChild("Gears")
		local sortedGears = GearConfigurations.GetSortedList()

		for _, gear in ipairs(sortedGears) do
			local card = gearTemplate:Clone()
			card.Name = gear.Name
			card.Visible = true
			card.Parent = scrolling

			local nameLabel = card:FindFirstChild("Name")    :: TextLabel
			local descLabel = card:FindFirstChild("Description") :: TextLabel
			local img       = card:FindFirstChild("Image")   :: ImageLabel

			if nameLabel then nameLabel.Text = gear.Name end
			if descLabel then descLabel.Text = gear.Description or "" end
			if img       then img.Image      = gear.Image or "" end

			local buttonsFrame = card:FindFirstChild("Buttons")
			if not buttonsFrame then continue end

			local buyBtn   = buttonsFrame:FindFirstChild("Buy")   :: TextButton
			local robuxBtn = buttonsFrame:FindFirstChild("Robux") :: TextButton
			local isOwned  = ownedFolder and ownedFolder:FindFirstChild(gear.Name)

			if isOwned then
				if robuxBtn then robuxBtn.Visible = false end
				if buyBtn then
					buyBtn.Active = false
					buyBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 100)
					local txt = buyBtn:FindFirstChild("Text") :: TextLabel
					if txt then txt.Text = "Owned" end
				end
			else
				-- Buy với Coins
				if buyBtn then
					if gear.Price and gear.Price > 0 then
						buyBtn.Active = true
						buyBtn.BackgroundColor3 = Color3.fromRGB(0, 170, 0)
						local txt = buyBtn:FindFirstChild("Text") :: TextLabel
						if txt then txt.Text = "$" .. NumberFormatter.Format(gear.Price) end
						buyBtn.MouseButton1Click:Connect(function()
							gearEvent:FireServer("BuyCash", gear.Name)
						end)
					else
						buyBtn.Visible = false
					end
				end

				-- Buy với Robux
				if robuxBtn then
					if gear.ProductId and gear.ProductId > 0 then
						local txt = robuxBtn:FindFirstChild("Text") :: TextLabel
						if priceCache[gear.ProductId] then
							if txt then txt.Text = "R$ " .. priceCache[gear.ProductId] end
						else
							if txt then txt.Text = "..." end
							task.spawn(function()
								local ok, info = pcall(MarketplaceService.GetProductInfo,
									MarketplaceService, gear.ProductId, Enum.InfoType.Product)
								if ok and info and info.PriceInRobux then
									priceCache[gear.ProductId] = info.PriceInRobux
									if txt then txt.Text = "R$ " .. info.PriceInRobux end
								end
							end)
						end
						robuxBtn.MouseButton1Click:Connect(function()
							MarketplaceService:PromptProductPurchase(player, gear.ProductId)
						end)
					else
						robuxBtn.Visible = false
					end
				end
			end
		end
	end

	-- Gọi ngay nếu shop đang mở (tránh miss event)
	if shopFrame.Visible then refreshShop() end

	shopFrame:GetPropertyChangedSignal("Visible"):Connect(function()
		if shopFrame.Visible then refreshShop() end
	end)

	-- Refresh khi mua gear mới
	local gearsFolder = player:WaitForChild("Gears", 15)
	if gearsFolder then
		gearsFolder.ChildAdded:Connect(function()
			if shopFrame.Visible then refreshShop() end
		end)
	end
end)
