local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local MarketplaceService = game:GetService("MarketplaceService")

local GearConfigurations = require(ReplicatedStorage.Modules.GearConfigurations)
local PlayerController = require(ServerScriptService.Controllers.PlayerController)

local GearController = {}

local eventsFolder = ReplicatedStorage:WaitForChild("Events")
local gearEvent = eventsFolder:WaitForChild("GearAction")
local notificationEvent = eventsFolder:WaitForChild("ShowNotification")

gearEvent.OnServerEvent:Connect(function(player, action, arg)
	if action == "BuyCash" then
		local gearName = arg
		local gearInfo = GearConfigurations.GetGear(gearName)
		local profile = PlayerController:GetProfile(player)

		if gearInfo and profile then
			local gears = player:FindFirstChild("Gears")
			if gears and gears:FindFirstChild(gearName) then
				notificationEvent:FireClient(player, "You already own this!", "Error")
				return
			end

			if gearInfo.Price and gearInfo.Price > 0 then
				if PlayerController:DeductMoney(player, gearInfo.Price) then
					if PlayerController:ClaimGear(player, gearName) then
						notificationEvent:FireClient(player, "Gear Purchased!", "Success")
					end
				else
					notificationEvent:FireClient(player, "Not enough Cash!", "Error")
				end
			else
				notificationEvent:FireClient(player, "This item cannot be bought with Cash.", "Error")
			end
		end
	end
end)

function GearController.ProcessReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then return Enum.ProductPurchaseDecision.NotProcessedYet end

	local gearName = GearConfigurations.GetGearByProductId(receiptInfo.ProductId)

	if gearName then
		local success = PlayerController:ClaimGear(player, gearName)
		if success then
			notificationEvent:FireClient(player, "Gear Purchased with Robux!", "Success")
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
	end

	return Enum.ProductPurchaseDecision.NotProcessedYet
end

MarketplaceService.ProcessReceipt = GearController.ProcessReceipt

function GearController:Init() end

function GearController:Start() end

return GearController