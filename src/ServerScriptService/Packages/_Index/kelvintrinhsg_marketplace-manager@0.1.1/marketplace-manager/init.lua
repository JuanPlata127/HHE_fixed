--[[
	MarketplaceManager — Standalone Reusable Package
	Quản lý GamePass cache + idempotent ProcessReceipt.
	Không phụ thuộc framework (Knit, Rodux, ProfileStore…).
	Chỉ dùng Roblox API thuần.

	== SETUP ==
	local MarketplaceManager = require(path.to.MarketplaceManager)

	MarketplaceManager.Configure({
		gamepasses = {
			{ name = "Double Pieces", id = 12345678 },
			{ name = "Double Teddy",  id = 87654321 },
		},
		products = {
			[111111] = function(player) player:SetAttribute("Coins", ...) end,
		},
		getProcessedReceipts = function(player) return profileData.processedReceipts end,
		markReceiptProcessed = function(player, purchaseId) ... end,
		getSavedGamepasses  = function(player) return profileData.gamepasses end,
		saveGamepass         = function(player, name, owned) ... end,
	})

	-- Khi player data loaded:
	MarketplaceManager.LoadPlayer(player)

	-- Khi player rời:
	MarketplaceManager.UnloadPlayer(player)

	-- Check gamepass (từ cache, KHÔNG gọi API):
	local has = MarketplaceManager.HasGamePass(player, "Double Pieces")

	== API ==
	Configure(config)                  — setup 1 lần
	LoadPlayer(player)                 — cache gamepasses, gọi sau khi profile loaded
	UnloadPlayer(player)               — cleanup
	HasGamePass(player, name) -> bool  — đọc từ cache
	GetCache(player) -> table|nil      — trả toàn bộ cache của player
	RefreshGamepasses(player)          — reload cache từ API
]]

local Players = game:GetService("Players")
local MarketplaceService = game:GetService("MarketplaceService")

local MarketplaceManager = {}

---------------------------------------------------------------------------
-- Internal state
---------------------------------------------------------------------------

local _configured = false
local _config = {
	gamepasses = {},
	products = {},
	getProcessedReceipts = nil,
	markReceiptProcessed = nil,
	getSavedGamepasses = nil,
	saveGamepass = nil,
}

-- Memory cache: { [Player] = { ["passName"] = true/false } }
local _cache = {}

---------------------------------------------------------------------------
-- GamePass Cache
---------------------------------------------------------------------------

local function loadGamepassesForPlayer(player)
	-- Read persisted data via callback
	local saved = {}
	if _config.getSavedGamepasses then
		local ok, result = pcall(_config.getSavedGamepasses, player)
		if ok and type(result) == "table" then
			saved = result
		end
	end

	local playerCache = {}

	for _, passInfo in ipairs(_config.gamepasses) do
		local name = passInfo.name
		local id = passInfo.id

		-- Nếu đã lưu trong profile → dùng luôn, không gọi API
		if saved[name] ~= nil then
			playerCache[name] = saved[name]
		else
			-- Chưa có → gọi UserOwnsGamePassAsync 1 lần duy nhất
			local success, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, id)
			end)

			if success then
				playerCache[name] = owns
				-- Persist vào profile
				if _config.saveGamepass then
					pcall(_config.saveGamepass, player, name, owns)
				end
			else
				-- API lỗi → default false, sẽ thử lại lần sau
				playerCache[name] = false
				warn("[MarketplaceManager] Failed to check gamepass '" .. name .. "' for " .. player.Name)
			end
		end
	end

	-- Guard: player có thể đã rời game trong lúc yield async
	if not player.Parent then
		return
	end

	_cache[player] = playerCache
end

---------------------------------------------------------------------------
-- Receipt Validator (idempotent)
---------------------------------------------------------------------------

local function processReceipt(receiptInfo)
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local purchaseId = tostring(receiptInfo.PurchaseId)

	-- Check đã xử lý chưa (idempotent)
	if _config.getProcessedReceipts then
		local ok, receipts = pcall(_config.getProcessedReceipts, player)
		if ok and type(receipts) == "table" and receipts[purchaseId] then
			-- Đã xử lý rồi → trả PurchaseGranted để Roblox không gọi lại
			return Enum.ProductPurchaseDecision.PurchaseGranted
		elseif not ok then
			-- Không đọc được data → retry sau
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end

	-- Tìm handler
	local handler = _config.products[receiptInfo.ProductId]
	if not handler then
		warn("[MarketplaceManager] No handler for ProductId: " .. tostring(receiptInfo.ProductId))
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Thực thi reward
	local success, err = pcall(handler, player, receiptInfo)
	if not success then
		warn(
			"[MarketplaceManager] Handler error for ProductId "
				.. tostring(receiptInfo.ProductId)
				.. ": "
				.. tostring(err)
		)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- Đánh dấu đã xử lý
	if _config.markReceiptProcessed then
		local markOk, markErr = pcall(_config.markReceiptProcessed, player, purchaseId)
		if not markOk then
			warn("[MarketplaceManager] Failed to mark receipt " .. purchaseId .. ": " .. tostring(markErr))
		end
	end

	return Enum.ProductPurchaseDecision.PurchaseGranted
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function MarketplaceManager.Configure(config)
	assert(not _configured, "[MarketplaceManager] Already configured!")
	assert(type(config) == "table", "[MarketplaceManager] Config must be a table")

	-- Validate required callbacks
	assert(type(config.getProcessedReceipts) == "function", "getProcessedReceipts callback required")
	assert(type(config.markReceiptProcessed) == "function", "markReceiptProcessed callback required")
	assert(type(config.getSavedGamepasses) == "function", "getSavedGamepasses callback required")
	assert(type(config.saveGamepass) == "function", "saveGamepass callback required")

	_config.gamepasses = config.gamepasses or {}
	_config.products = config.products or {}
	_config.getProcessedReceipts = config.getProcessedReceipts
	_config.markReceiptProcessed = config.markReceiptProcessed
	_config.getSavedGamepasses = config.getSavedGamepasses
	_config.saveGamepass = config.saveGamepass

	-- Register ProcessReceipt
	MarketplaceService.ProcessReceipt = processReceipt

	-- Listen for mid-session gamepass purchases
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, wasPurchased)
		if not wasPurchased then
			return
		end
		if not _cache[player] then
			return
		end

		-- Tìm tên gamepass từ id
		for _, passInfo in ipairs(_config.gamepasses) do
			if passInfo.id == gamePassId then
				_cache[player][passInfo.name] = true
				-- Persist
				if _config.saveGamepass then
					pcall(_config.saveGamepass, player, passInfo.name, true)
				end
				break
			end
		end
	end)

	_configured = true
end

function MarketplaceManager.LoadPlayer(player)
	assert(_configured, "[MarketplaceManager] Call Configure() first!")
	loadGamepassesForPlayer(player)
end

function MarketplaceManager.UnloadPlayer(player)
	_cache[player] = nil
end

function MarketplaceManager.HasGamePass(player, name)
	local playerCache = _cache[player]
	if not playerCache then
		return false
	end
	return playerCache[name] == true
end

function MarketplaceManager.RefreshGamepasses(player)
	if not _cache[player] then
		return
	end
	loadGamepassesForPlayer(player)
end

function MarketplaceManager.GetCache(player)
	return _cache[player]
end

return MarketplaceManager
