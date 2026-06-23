local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local NumberFormatter = require(ReplicatedStorage.Modules.NumberFormatter)

local REFRESH_INTERVAL = 60
local SAVE_INTERVAL    = 60
local TOP_N_PLAYERS    = 50

local LEADERBOARDS_CONFIG = {
	Money = {
		StoreName      = "GlobalMoney_v2",
		ModelName      = "MoneyLeaderboard",
		DataKey        = "Coins",
		ScoreFormatter = function(score) return "$" .. NumberFormatter.Format(score) end,
	},
	Time = {
		StoreName      = "GlobalTime_v2",
		ModelName      = "TimeLeaderboard",
		DataKey        = "PlayTime",
		ScoreFormatter = function(score)
			local hours   = math.floor(score / 3600)
			local minutes = math.floor((score % 3600) / 60)
			return string.format("%dh %dm", hours, minutes)
		end,
	},
	Rebirth = {
		StoreName      = "GlobalRebirth_v1",
		ModelName      = "RebirthLeaderboard",
		DataKey        = "Rebirths",
		ScoreFormatter = function(score) return tostring(score) .. " rbh" end,
	},
}

local LeaderboardService = Knit.CreateService({ Name = "LeaderboardService" })

local orderedDataStores: { [string]: OrderedDataStore } = {}

local function getODS(storeName: string): OrderedDataStore?
	if orderedDataStores[storeName] then return orderedDataStores[storeName] end
	local ok, ods = pcall(function() return DataStoreService:GetOrderedDataStore(storeName) end)
	if ok then
		orderedDataStores[storeName] = ods
		return ods
	end
	warn("[LeaderboardService] Failed to get ODS:", storeName)
	return nil
end

local function getLeaderboardSurfaceGui(modelName: string): (SurfaceGui?, ScrollingFrame?)
	local maps   = Workspace:FindFirstChild("Maps")
	local folder = maps and maps:FindFirstChild("Leaderboards")
	if not folder then
		warn("[LeaderboardService] Workspace.Maps.Leaderboards not found")
		return nil, nil
	end

	local model = folder:FindFirstChild(modelName)
	if not model then
		warn("[LeaderboardService] Model not found:", modelName)
		return nil, nil
	end

	local surfaceGui = model:FindFirstChildWhichIsA("SurfaceGui", true)
	if not surfaceGui then
		warn("[LeaderboardService] SurfaceGui not found in", modelName)
		return nil, nil
	end

	local scrollingFrame = surfaceGui:FindFirstChildWhichIsA("ScrollingFrame", true)
	if not scrollingFrame then
		warn("[LeaderboardService] ScrollingFrame not found in", modelName)
		return nil, nil
	end

	return surfaceGui, scrollingFrame
end

local function getEntryTemplate(scrollingFrame: ScrollingFrame)
	local t = scrollingFrame:FindFirstChild("Template")
	if t then return t end
	local templates = ReplicatedStorage:FindFirstChild("Templates")
	local entry = templates and templates:FindFirstChild("LeaderboardEntry")
	if not entry then
		warn("[LeaderboardService] LeaderboardEntry template not found in ReplicatedStorage.Templates")
	end
	return entry
end

local function clearDisplay(scrollingFrame: ScrollingFrame, template)
	for _, child in scrollingFrame:GetChildren() do
		if not child:IsA("UILayout") and child ~= template then
			child:Destroy()
		end
	end
end

function LeaderboardService:UpdateDisplay(config: { StoreName: string, ModelName: string, DataKey: string, ScoreFormatter: (number) -> string })
	local _, scrollingFrame = getLeaderboardSurfaceGui(config.ModelName)
	if not scrollingFrame then return end

	local template = getEntryTemplate(scrollingFrame)
	if not template then
		warn("[LeaderboardService] Template not found for", config.ModelName)
		return
	end
	clearDisplay(scrollingFrame, template)
	if template.Parent == scrollingFrame then template.Visible = false end

	local ods = getODS(config.StoreName)
	if not ods then return end

	local ok, result = pcall(function() return ods:GetSortedAsync(false, TOP_N_PLAYERS) end)
	if not ok then
		warn("[LeaderboardService] GetSortedAsync error:", result)
		return
	end

	local dataPage = result:GetCurrentPage()
	if not dataPage or #dataPage == 0 then return end

	for rank, entry in ipairs(dataPage) do
		local userId = tonumber(entry.key)
		local score  = entry.value
		if not userId then continue end

		local newEntry = template:Clone()
		newEntry.Name        = string.format("Entry_%03d", rank)
		newEntry.LayoutOrder = rank
		newEntry.Visible     = true
		newEntry.Parent      = scrollingFrame

		local rankLabel  = newEntry:FindFirstChild("RankLabel")
		local scoreLabel = newEntry:FindFirstChild("ScoreLabel")
		local nameLabel  = newEntry:FindFirstChild("NameLabel")
		local imageLabel = newEntry:FindFirstChild("ImageLabel")

		if rankLabel  and rankLabel:IsA("TextLabel")  then rankLabel.Text  = "#" .. rank end
		if scoreLabel and scoreLabel:IsA("TextLabel") then scoreLabel.Text = config.ScoreFormatter(score) end
		if imageLabel and imageLabel:IsA("ImageLabel") then
			imageLabel.Image = string.format("rbxthumb://type=AvatarHeadShot&id=%d&w=150&h=150", userId)
		end

		task.spawn(function()
			local nameOk, name = pcall(function() return Players:GetNameFromUserIdAsync(userId) end)
			if nameLabel and nameLabel:IsA("TextLabel") and newEntry.Parent then
				nameLabel.Text = nameOk and name or "Unknown"
			end
		end)
	end
end

function LeaderboardService:SavePlayerScore(player: Player)
	local DataService = Knit.GetService("DataService")
	local data = DataService:GetData(player)
	if not data then
		warn("[LeaderboardService] SavePlayerScore: no data for", player.Name)
		return
	end

	for name, config in LEADERBOARDS_CONFIG do
		local score = data[config.DataKey]
		print("[LeaderboardService] Save", player.Name, "→", name, "| key:", config.DataKey, "| value:", score)
		if score and score > 0 then
			local ods = getODS(config.StoreName)
			if ods then
				local ok, err = pcall(function() ods:SetAsync(tostring(player.UserId), math.floor(score)) end)
				if ok then
					print("[LeaderboardService] ✓ Saved", player.Name, "to", config.StoreName, "=", math.floor(score))
				else
					warn("[LeaderboardService] ✗ SetAsync failed:", err)
				end
			end
		else
			print("[LeaderboardService] Skip", name, "- score is 0 or nil")
		end
	end
end

function LeaderboardService:KnitInit() end

function LeaderboardService:KnitStart()
	local DataService = Knit.GetService("DataService")

	-- Save score ngay khi data của player load xong
	local function onPlayerReady(player: Player)
		local retries = 0
		while retries < 20 and player.Parent do
			if DataService:GetData(player) then break end
			task.wait(0.5)
			retries += 1
		end
		if player.Parent then
			self:SavePlayerScore(player)
		end
	end

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerReady, player)
	end
	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerReady, player)
	end)

	-- Refresh hiển thị định kỳ
	task.spawn(function()
		task.wait(8) -- đợi player đầu tiên save xong rồi mới display
		for _, config in LEADERBOARDS_CONFIG do self:UpdateDisplay(config) end

		while true do
			task.wait(REFRESH_INTERVAL)
			for _, config in LEADERBOARDS_CONFIG do self:UpdateDisplay(config) end
		end
	end)

	-- Lưu score định kỳ
	task.spawn(function()
		while true do
			task.wait(SAVE_INTERVAL)
			for _, player in Players:GetPlayers() do
				self:SavePlayerScore(player)
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:SavePlayerScore(player)
	end)

	game:BindToClose(function()
		for _, player in Players:GetPlayers() do
			self:SavePlayerScore(player)
		end
		task.wait(2)
	end)
end

return LeaderboardService
