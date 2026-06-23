local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local CreatureController = Knit.CreateController({
	Name = "CreatureController",
})

-- Track all creatures by userId
local creatures = {}
local player = Players.LocalPlayer

-- Show SellPrompt only to owner, StealPrompt only to non-owners
-- Works for both single Parts/MeshParts and multi-part Models
local function updatePromptVisibility(creatureObj: Instance)
	local ownerId = creatureObj:GetAttribute("OwnerUserId")
	local isOwner = (ownerId ~= nil) and (ownerId == player.UserId)

	-- Recursive search so prompts inside Models or on MeshParts are found
	local sellPrompt  = creatureObj:FindFirstChild("SellPrompt",  true)
	local stealPrompt = creatureObj:FindFirstChild("StealPrompt", true)
	if sellPrompt  then sellPrompt.Enabled  = isOwner     end
	if stealPrompt then stealPrompt.Enabled = not isOwner end
end

function CreatureController:KnitInit()
	-- Watch the Creatures folder for new creature parts/models
	local creaturesFolder = Workspace:WaitForChild("Creatures", 10)
	if not creaturesFolder then return end

	local function onChildAdded(child)
		-- Accept BasePart (Part, MeshPart, etc.) and Model
		if not (child:IsA("BasePart") or child:IsA("Model")) then return end
		-- Attribute may arrive a frame later
		task.defer(function()
			updatePromptVisibility(child)
		end)
		child:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
			updatePromptVisibility(child)
		end)
	end

	for _, child in creaturesFolder:GetChildren() do
		onChildAdded(child)
	end
	creaturesFolder.ChildAdded:Connect(onChildAdded)
end

function CreatureController:KnitStart()
	local CreatureService = Knit.GetService("CreatureService")
	local DisplayService  = Knit.GetService("DisplayService")
	local HUDController   = Knit.GetController("HUDController")

	-- CarryStarted: creature rời pedestal → đổi message thành hướng dẫn đặt lên pad
	DisplayService.CarryStarted:Connect(function()
		HUDController:UpdateCreatureInfo("Place on a display pad!")
	end)

	-- CarryStopped: đã đặt hoặc mất creature → nếu pedestal trống thì nhắc hatch
	DisplayService.CarryStopped:Connect(function()
		if not creatures[player.UserId] then
			HUDController:UpdateCreatureInfo("Step on the pad to hatch!")
			HUDController:SetHasCreature(false)
		end
	end)

	CreatureService.CreatureSpawned:Connect(function(userId, creatureData)
		creatures[userId] = creatureData

		if userId == player.UserId then
			HUDController:SetHasCreature(true)  -- ẩn hatch message
		end
	end)

	CreatureService.CreatureUpdated:Connect(function(userId, creatureData)
		creatures[userId] = creatureData

		if userId == player.UserId then
		end
	end)

	CreatureService.CreatureRemoved:Connect(function(userId)
		creatures[userId] = nil

		if userId == player.UserId then
			HUDController:UpdateCreatureInfo("Step on the pad to hatch!")
			HUDController:SetHasCreature(false)
		end
	end)
end

function CreatureController:GetCreature(userId: number)
	return creatures[userId]
end

function CreatureController:GetMyCreature()
	return creatures[player.UserId]
end

function CreatureController:HasCreature(userId: number): boolean
	return creatures[userId] ~= nil
end

return CreatureController
