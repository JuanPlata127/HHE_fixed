local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local GearConfigurations = require(ReplicatedStorage.Modules.GearConfigurations)

local GearService = Knit.CreateService({ Name = "GearService", Client = {} })

local gearAction: RemoteEvent
local toolsFolder: Folder

-- ── Helpers ──────────────────────────────────────────────────

local function getProfile(player: Player)
	return Knit.GetService("DataService"):GetProfile(player)
end

local function isOwned(player: Player, gearName: string): boolean
	local folder = player:FindFirstChild("Gears")
	return folder ~= nil and folder:FindFirstChild(gearName) ~= nil
end

local function giveTool(player: Player, gearName: string)
	local template = toolsFolder:FindFirstChild(gearName)
	if not template then
		warn("[GearService] Tool not found:", gearName)
		return
	end
	-- Tránh cấp trùng
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack and backpack:FindFirstChild(gearName) then return end
	local char = player.Character
	if char and char:FindFirstChild(gearName) then return end

	local clone = template:Clone()
	clone.Parent = backpack or player
end

local function grantGear(player: Player, gearName: string): boolean
	if isOwned(player, gearName) then return false end

	local profile = getProfile(player)
	if not profile then return false end

	-- Lưu vào profile
	if not profile.Data.OwnedGears then
		profile.Data.OwnedGears = {}
	end
	table.insert(profile.Data.OwnedGears, gearName)

	-- Tag để client check
	local folder = player:FindFirstChild("Gears")
	if folder then
		local tag = Instance.new("BoolValue")
		tag.Name = gearName
		tag.Parent = folder
	end

	-- Cấp tool ngay
	giveTool(player, gearName)

	return true
end

local function loadGears(player: Player)
	local profile = getProfile(player)
	if not profile then return end

	local folder = Instance.new("Folder")
	folder.Name = "Gears"
	folder.Parent = player

	local owned = profile.Data.OwnedGears or {}
	for _, gearName in owned do
		-- Tag
		local tag = Instance.new("BoolValue")
		tag.Name = gearName
		tag.Parent = folder

		-- Cấp tool vào backpack
		giveTool(player, gearName)
	end
end

-- Cấp lại tool sau khi character respawn
local function onCharacterAdded(player: Player, character: Model)
	local folder = player:FindFirstChild("Gears")
	if not folder then return end
	for _, tag in folder:GetChildren() do
		if tag:IsA("BoolValue") then
			task.defer(giveTool, player, tag.Name)
		end
	end
end

-- ── Purchase handlers ─────────────────────────────────────────

local function handleBuyCash(player: Player, gearName: string)
	local NotificationService = Knit.GetService("NotificationService")

	if isOwned(player, gearName) then
		NotificationService:Notify(player, "GearAlreadyOwned", {})
		return
	end

	local gearInfo = GearConfigurations.GetGear(gearName)
	if not gearInfo then return end

	if not (gearInfo.Price and gearInfo.Price > 0) then
		NotificationService:Notify(player, "GearNoCashPrice", {})
		return
	end

	local DataService = Knit.GetService("DataService")
	if not DataService:RemoveCoins(player, gearInfo.Price) then
		NotificationService:Notify(player, "NotEnoughCoins", {})
		return
	end

	grantGear(player, gearName)
	NotificationService:Notify(player, "GearPurchased", { Name = gearName })
end

function GearService:ProcessGearReceipt(player: Player, productId: number): boolean
	local gearName = GearConfigurations.GetGearByProductId(productId)
	if not gearName then return false end

	grantGear(player, gearName)
	Knit.GetService("NotificationService"):Notify(player, "GearPurchased", { Name = gearName })
	return true
end

-- ── Lifecycle ─────────────────────────────────────────────────

function GearService:KnitInit()
	local events = ReplicatedStorage:WaitForChild("Events")
	gearAction = events:WaitForChild("GearAction")
	toolsFolder = ReplicatedStorage:WaitForChild("Tools")
end

function GearService:KnitStart()
	gearAction.OnServerEvent:Connect(function(player, action, arg)
		if action == "BuyCash" then
			handleBuyCash(player, tostring(arg))
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function(char)
			onCharacterAdded(player, char)
		end)
		task.delay(2, function()
			if player.Parent then
				loadGears(player)
			end
		end)
	end)

	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function(char)
			onCharacterAdded(player, char)
		end)
		task.spawn(loadGears, player)
	end
end

return GearService
