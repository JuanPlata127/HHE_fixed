local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local QuestController = Knit.CreateController({ Name = "QuestController" })

local player = Players.LocalPlayer

-- Map quest IDs to the frame names in Studio
-- StarterGui > GUI > Frames > Quest > ScrollingFrame > [frameName]
local FRAME_NAMES = {
	earn_coins       = "Earn 300 coins",
	evolve_creatures = "Evolve 3 creatures",
	defend_once      = "Successfully defend once",
}

local scrollingFrame = nil
local questFrames = {} -- [questId] = { bar, progressLabel, claimButton }
local questPanel = nil -- the Quest frame (Frames/Quest)
local notificationDot = nil -- ImageLabel inside the Quest HUD button
local completedUnclaimedCount = 0 -- số quest đã xong nhưng chưa claim
local nextResetTime = 0 -- Unix timestamp khi quests reset
local claimedQuestIds = {} -- set: questId → true nếu đang hiển thị countdown

-- ── UI helpers ────────────────────────────────────────────────

local function findProgressLabel(frame: Frame): TextLabel?
	local barContainer = frame:FindFirstChild("BarContainer")
	if barContainer then
		local label = barContainer:FindFirstChildOfClass("TextLabel")
		if label then return label end
	end
	return nil
end

local function bindFrame(questId: string)
	if not scrollingFrame then return end
	local frameName = FRAME_NAMES[questId]
	if not frameName then return end

	local frame = scrollingFrame:WaitForChild(frameName, 10)
	if not frame then
		warn("[QuestController] Frame not found:", frameName)
		return
	end

	local barContainer = frame:WaitForChild("BarContainer", 5)
	local bar = barContainer and barContainer:WaitForChild("Bar", 5)
	local progressLabel = findProgressLabel(frame)
	local claimButton = frame:FindFirstChildOfClass("TextButton", true) -- recursive

	if not bar then
		warn("[QuestController] Bar not found in", frameName)
	end
	if not claimButton then
		warn("[QuestController] Claim button not found in", frameName)
	end

	local claimLabel = claimButton and claimButton:FindFirstChildOfClass("TextLabel")

	questFrames[questId] = {
		frame         = frame,
		bar           = bar,
		progressLabel = progressLabel,
		claimButton   = claimButton,
		claimLabel    = claimLabel,
	}

	-- Wire up claim button
	if claimButton then
		claimButton.Activated:Connect(function()
			local QuestService = Knit.GetService("QuestService")
			QuestService:ClaimReward(questId)
		end)
	end
end

local function updateUI(questId: string, progress: number, target: number)
	local ui = questFrames[questId]
	if not ui then return end

	local fraction = math.clamp(progress / math.max(target, 1), 0, 1)

	-- Animate progress bar
	if ui.bar then
		TweenService:Create(
			ui.bar,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.new(fraction, 0, 1, 0) }
		):Play()
	end

	-- Update progress text
	if ui.progressLabel then
		ui.progressLabel.Text = math.floor(progress) .. "/" .. target
	end

	-- Show/hide claim button
	if ui.claimButton then
		local complete = progress >= target
		ui.claimButton.Visible = complete
		ui.claimButton.Active  = complete
	end
end

local function formatCountdown(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local h = math.floor(seconds / 3600)
	local m = math.floor((seconds % 3600) / 60)
	local s = seconds % 60
	return string.format("%02d:%02d:%02d", h, m, s)
end

local function setClaimedButton(questId: string)
	claimedQuestIds[questId] = true
	local ui = questFrames[questId]
	if not ui or not ui.claimButton then return end
	ui.claimButton.Visible = true
	ui.claimButton.Active  = false
	if ui.claimLabel then
		ui.claimLabel.Text = formatCountdown(nextResetTime - os.time())
	end
end

local function setNotificationDot(visible: boolean)
	if notificationDot then
		notificationDot.Visible = visible
	end
end

local function onQuestClaimed(questId: string)
	setClaimedButton(questId)
end

-- ── Knit lifecycle ────────────────────────────────────────────

function QuestController:KnitInit()
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("GUI")
	local frames = gui:WaitForChild("Frames")
	questPanel = frames:WaitForChild("Quest")
	scrollingFrame = questPanel:WaitForChild("ScrollingFrame")

	-- Notification dot on Quest HUD button
	local questButton = gui:WaitForChild("HUD"):WaitForChild("Buttons"):WaitForChild("Quest")
	notificationDot = questButton:FindFirstChild("Notification")
	if notificationDot then notificationDot.Visible = false end

	local closeButton = questPanel:FindFirstChild("Close")
	if closeButton then
		closeButton.Activated:Connect(function()
			questPanel.Visible = false
		end)
	end
end

function QuestController:KnitStart()
	-- Bind each quest frame from Studio
	for questId in FRAME_NAMES do
		bindFrame(questId)
	end

	-- Hide all claim buttons initially
	for _, ui in questFrames do
		if ui.claimButton then
			ui.claimButton.Visible = false
			ui.claimButton.Active  = false
		end
	end

	local QuestService = Knit.GetService("QuestService")

	-- Initial state from server
	QuestService.QuestsLoaded:Connect(function(questState, serverNextReset)
		nextResetTime = serverNextReset or 0
		for _, slot in questState do
			updateUI(slot.Id, slot.Progress, slot.Target)
			if slot.Claimed then
				setClaimedButton(slot.Id)
			elseif slot.Progress >= slot.Target then
				completedUnclaimedCount += 1
			end
		end
		setNotificationDot(completedUnclaimedCount > 0)
	end)

	-- Live progress updates
	QuestService.QuestProgress:Connect(function(questId, progress, target)
		updateUI(questId, progress, target)
	end)

	-- Quest completed → show dot
	QuestService.QuestCompleted:Connect(function(questId)
		local ui = questFrames[questId]
		if ui and ui.claimButton then
			ui.claimButton.Visible = true
			ui.claimButton.Active  = true
		end
		completedUnclaimedCount += 1
		setNotificationDot(true)
	end)

	-- Quest claimed → ẩn dot nếu không còn quest nào chờ claim
	QuestService.QuestClaimed:Connect(function(questId, _rewards)
		onQuestClaimed(questId)
		completedUnclaimedCount = math.max(0, completedUnclaimedCount - 1)
		setNotificationDot(completedUnclaimedCount > 0)
	end)

	-- Cập nhật countdown mỗi giây cho các nút đã claimed
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 then return end
		elapsed = 0

		local remaining = nextResetTime - os.time()
		for questId in claimedQuestIds do
			local ui = questFrames[questId]
			if ui and ui.claimLabel then
				ui.claimLabel.Text = formatCountdown(remaining)
			end
		end
	end)
end

return QuestController
