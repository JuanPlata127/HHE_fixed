local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace  = game:GetService("Workspace")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local Trove = require(game:GetService("ReplicatedStorage").Packages.trove)
local BatComponent = require(script.Parent.Parent.Components.BatComponent)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)

local DefenseController = Knit.CreateController({
	Name = "DefenseController",
})

local player = Players.LocalPlayer
local clientBatTrove = nil
local currentBatComp = nil
local evolveClientBatTrove = nil   -- riêng cho evolve boost bat
local evolveCurrentBatComp = nil
local padHUD = nil      -- BillboardGui instance
local padFill = nil     -- Fill frame
local hudConn = nil     -- Heartbeat connection for countdown

local function destroyPadHUD()
	if hudConn then hudConn:Disconnect(); hudConn = nil end
	if padHUD and padHUD.Parent then padHUD:Destroy() end
	padHUD = nil
	padFill = nil
end

local function createPadHUD(shieldPad: BasePart, duration: number)
	destroyPadHUD()

	local bb = Instance.new("BillboardGui")
	bb.Name           = "ShieldPadHUD"
	bb.Size           = UDim2.new(0, 120, 0, 10)
	bb.StudsOffset    = Vector3.new(0, 8, 0)
	bb.AlwaysOnTop    = false
	bb.LightInfluence = 0
	bb.Parent         = shieldPad

	local barBg = Instance.new("Frame")
	barBg.Size             = UDim2.new(1, 0, 1, 0)
	barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	barBg.BorderSizePixel  = 0
	barBg.Parent           = bb
	Instance.new("UICorner", barBg).CornerRadius = UDim.new(0, 4)

	local fill = Instance.new("Frame")
	fill.Size             = UDim2.new(1, 0, 1, 0)
	fill.BackgroundColor3 = Color3.fromRGB(0, 180, 255)
	fill.BorderSizePixel  = 0
	fill.Parent           = barBg
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 4)

	padHUD  = bb
	padFill = fill

	-- Deplete bar over duration
	local startTime = tick()
	hudConn = RunService.Heartbeat:Connect(function()
		if not padFill or not padFill.Parent then
			destroyPadHUD()
			return
		end
		local elapsed = tick() - startTime
		local frac = math.clamp(1 - elapsed / duration, 0, 1)
		padFill.Size = UDim2.new(frac, 0, 1, 0)
	end)
end

function DefenseController:KnitInit()
end

function DefenseController:KnitStart()
	local DefenseService = Knit.GetService("DefenseService")

	-- When shields are bought: show pad HUD for owner only
	DefenseService.ShieldsBought:Connect(function(ownerUserId, plotModelName)
		if player.UserId == ownerUserId then
			local mapsFolder = Workspace:FindFirstChild("Maps")
			local plotModel = mapsFolder and mapsFolder:FindFirstChild("Plots") and mapsFolder.Plots:FindFirstChild(plotModelName)
			local shieldPad = plotModel and plotModel:FindFirstChild("ShieldPad")
			if shieldPad then
				createPadHUD(shieldPad, GameConfig.ShieldPadDuration)
			end
		end
	end)

	-- When shields are bought: disable CanCollide locally for owner + start client BatComponent
	DefenseService.ShieldsBought:Connect(function(ownerUserId, plotModelName)
		if player.UserId ~= ownerUserId then return end

		-- Clean up any leftover bat trove from a previous session
		if clientBatTrove then
			clientBatTrove:Destroy()
			clientBatTrove = nil
		end

		-- Wait a frame so the bat tool arrives in Backpack before we look for it
		task.defer(function()
			local backpack = player:FindFirstChild("Backpack")
			local bat = backpack and backpack:FindFirstChild("Bat")
			if not bat then return end

			clientBatTrove = Trove.new()

			-- Create client BatComponent when the bat is equipped (gives us Mouse)
			clientBatTrove:Connect(bat.Equipped, function(mouse)
				if currentBatComp then
					currentBatComp:Destroy()
				end
				currentBatComp = BatComponent.new(bat, mouse)
			end)

			-- Clean up component when bat is unequipped
			clientBatTrove:Connect(bat.Unequipped, function()
				if currentBatComp then
					currentBatComp:Destroy()
					currentBatComp = nil
				end
			end)
		end)
	end)

	-- When shields expire: remove pad HUD + clean up client BatComponent
	DefenseService.ShieldsDeactivated:Connect(function(ownerUserId)
		if player.UserId ~= ownerUserId then return end
		destroyPadHUD()
		if currentBatComp then
			currentBatComp:Destroy()
			currentBatComp = nil
		end
		if clientBatTrove then
			clientBatTrove:Destroy()
			clientBatTrove = nil
		end
	end)

	-- Evolve boost: cấp bat client khi server báo boost bắt đầu
	local CreatureService = Knit.GetService("CreatureService")
	CreatureService.EvolveBoostStarted:Connect(function()
		if evolveClientBatTrove then
			evolveClientBatTrove:Destroy()
			evolveClientBatTrove = nil
		end
		task.defer(function()
			local backpack = player:FindFirstChild("Backpack")
			local bat = backpack and backpack:FindFirstChild("Bat")
			if not bat then return end

			evolveClientBatTrove = Trove.new()
			evolveClientBatTrove:Connect(bat.Equipped, function(mouse)
				if evolveCurrentBatComp then
					evolveCurrentBatComp:Destroy()
				end
				evolveCurrentBatComp = BatComponent.new(bat, mouse)
			end)
			evolveClientBatTrove:Connect(bat.Unequipped, function()
				if evolveCurrentBatComp then
					evolveCurrentBatComp:Destroy()
					evolveCurrentBatComp = nil
				end
			end)
		end)
	end)

	-- Evolve boost: dọn bat client khi boost hết
	CreatureService.EvolveBoostEnded:Connect(function()
		if evolveCurrentBatComp then
			evolveCurrentBatComp:Destroy()
			evolveCurrentBatComp = nil
		end
		if evolveClientBatTrove then
			evolveClientBatTrove:Destroy()
			evolveClientBatTrove = nil
		end
	end)
end

return DefenseController
