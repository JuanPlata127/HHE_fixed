local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.knit)
local Config = require(ReplicatedStorage.Modules.PlaytimeRewardConfig)

local TimeFrameController = Knit.CreateController({ Name = "TimeFrameController" })

local player = Players.LocalPlayer

local freeRewardFrame = nil
local buttonsList = {} -- [index] = button frame
local notificationDot = nil

-- [index] = { state: string, remaining: number } — local countdown state
local slotStates: { [number]: { state: string, remaining: number } } = {}

-- ── Helpers ──────────────────────────────────────────────────

local function formatTime(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
	end
	return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function setVisible(obj: Instance?, visible: boolean)
	if not obj then return end
	if obj:IsA("GuiObject") then
		(obj :: GuiObject).Visible = visible
	end
end

local function setButtonState(btn: Instance, state: string, remaining: number?)
	local claimed = btn:FindFirstChild("Claimed")
	local yes     = btn:FindFirstChild("Yes")
	local no      = btn:FindFirstChild("No")
	local check   = btn:FindFirstChild("Check")
	local timer   = btn:FindFirstChild("Timer") :: TextLabel

	if state == "claimed" then
		setVisible(claimed, true)
		setVisible(yes, false)
		setVisible(no, false)
		if check then (check :: GuiObject).Visible = true end
		if timer then timer.Text = "CLAIMED!" end

	elseif state == "ready" then
		setVisible(claimed, false)
		setVisible(yes, true)
		setVisible(no, false)
		if check then (check :: GuiObject).Visible = false end
		if timer then timer.Text = "CLAIM!" end

	else -- locked
		setVisible(claimed, false)
		setVisible(yes, false)
		setVisible(no, true)
		if check then (check :: GuiObject).Visible = false end
		if timer then timer.Text = formatTime(remaining or 0) end
	end
end

local function updateNotificationDot()
	if not notificationDot then return end
	for _, s in slotStates do
		if s.state == "ready" then
			notificationDot.Visible = true
			return
		end
	end
	notificationDot.Visible = false
end

local function applyStatus(statusArray: { any })
	for i, slot in ipairs(statusArray) do
		local btn = buttonsList[i]
		if not btn or not slot then continue end

		if slot.Claimed then
			slotStates[i] = { state = "claimed", remaining = 0 }
			setButtonState(btn, "claimed")
		elseif slot.CanClaim then
			slotStates[i] = { state = "ready", remaining = 0 }
			setButtonState(btn, "ready")
		else
			slotStates[i] = { state = "locked", remaining = slot.Remaining }
			setButtonState(btn, "locked", slot.Remaining)
		end
	end
	updateNotificationDot()
end

-- ── Knit lifecycle ────────────────────────────────────────────

function TimeFrameController:KnitInit()
	local gui = player:WaitForChild("PlayerGui"):WaitForChild("GUI")
	freeRewardFrame = gui:WaitForChild("Frames"):WaitForChild("FreeRewards")

	local rewardBtn = gui:WaitForChild("HUD"):WaitForChild("Buttons"):WaitForChild("Reward")
	notificationDot = rewardBtn:FindFirstChild("Notification")
	if notificationDot then notificationDot.Visible = false end

	local top = freeRewardFrame:FindFirstChild("Top")
	local closeBtn = top and top:FindFirstChild("Close")
	if closeBtn then
		closeBtn.MouseButton1Click:Connect(function()
			freeRewardFrame.Visible = false
		end)
	end
end

function TimeFrameController:KnitStart()
	local TimeRewardService = Knit.GetService("TimeRewardService")
	local container = freeRewardFrame:WaitForChild("Frame")

	-- Dùng trực tiếp Reward_1 → Reward_8
	for i, reward in ipairs(Config) do
		local btn = container:FindFirstChild("Reward_" .. i)
		if not btn then
			warn("[TimeFrame] Reward_" .. i .. " not found")
			continue
		end

		-- Điền reward amount
		local rewardLabel = btn:FindFirstChild("Reward") :: TextLabel
		local npcLabel    = btn:FindFirstChild("NpcName") :: TextLabel
		if rewardLabel then rewardLabel.Text = "+" .. reward.Amount .. " Cash" end
		if npcLabel    then npcLabel.Text    = "" end

		setButtonState(btn, "locked", reward.Minutes * 60)

		buttonsList[i] = btn

		-- Click handler
		local finalI = i
		btn.MouseButton1Click:Connect(function()
			TimeRewardService:ClaimReward(finalI)
		end)
	end

	-- Nhận status update từ server
	TimeRewardService.StatusUpdated:Connect(applyStatus)

	-- Lấy status ban đầu
	task.spawn(function()
		local status = TimeRewardService:GetStatus()
		if status then applyStatus(status) end
	end)

	-- Client-side countdown: giảm remaining mỗi giây
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator < 1 then return end
		accumulator -= 1

		for i, s in slotStates do
			if s.state ~= "locked" then continue end
			s.remaining = math.max(0, s.remaining - 1)
			local btn = buttonsList[i]
			if btn then
				setButtonState(btn, "locked", s.remaining)
			end
		end
	end)
end

return TimeFrameController
