local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Knit = require(ReplicatedStorage.Packages.knit)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)

local AIService = Knit.CreateService({ Name = "AIService" })

local _aiThiefKilledEvent = Instance.new("BindableEvent")
AIService._OnAIThiefKilled = _aiThiefKilledEvent.Event

-- Walk animations — 1 per thief model (row index = model number)
local WALK_ANIMS = {
	891636393,  -- Thief1
	910025107,  -- Thief2
	742638842,  -- Thief3
	845386501,  -- Thief4
	657564596,  -- Thief5
	616010382,  -- Thief6
	707861613,  -- Thief7
	656118852,  -- Thief8
	750783738,  -- Thief9
	616091570,  -- Thief10
	2510198475, -- Thief11
	616140816,  -- Thief12
	616117076,  -- Thief13
	782842708,  -- Thief14
	1083462077, -- Thief15
	1083216690, -- Thief16
	616163682,  -- Thief17
}

-- Idle animations — 3 per thief model (row index = model number)
local IDLE_ANIMS = {
	{891621366,  891633237,  1047759695}, -- Thief1
	{910004836,  910009958,  1018536639}, -- Thief2
	{742637544,  742638445,  885477856},  -- Thief3
	{845397899,  845400520,  901160519},  -- Thief4
	{657595757,  657568135,  885499184},  -- Thief5
	{616006778,  616008087,  886862142},  -- Thief6
	{707742142,  707855907,  885508740},  -- Thief7
	{656117400,  656118341,  886742569},  -- Thief8
	{750781874,  750782770,  885515365},  -- Thief9
	{616088211,  616089559,  885531463},  -- Thief10
	{2510197257, 2510196951, 3711062489}, -- Thief11
	{616136790,  616138447,  886888594},  -- Thief12
	{616111295,  616113536,  885535855},  -- Thief13
	{782841498,  782845736,  980952228},  -- Thief14
	{1083445855, 1083450166, 1088037547}, -- Thief15
	{1083195517, 1083214717, 1099492820}, -- Thief16
	{616158929,  616160636,  885545458},  -- Thief17
}

local aiNPCsFolder = nil
local thiefFolder  = nil
local spawnFolder  = nil

function AIService:KnitInit()
	local mapsFolder = Workspace:FindFirstChild("Maps")
	local ainpcs = mapsFolder and mapsFolder:FindFirstChild("AINPCs")
	aiNPCsFolder = ainpcs

	local models = ServerStorage:FindFirstChild("ModelsToCopyToGame")
	thiefFolder  = models and models:FindFirstChild("ThiefModel")
	spawnFolder  = ainpcs and ainpcs:FindFirstChild("AISpawnPoints")
end

function AIService:KnitStart()
	if not thiefFolder or not spawnFolder then
		warn("[AIService] Missing ThiefModel or AISpawnPoints — AI skipped")
		return
	end

	task.spawn(function()
		self:_spawnLoop()
	end)
end

-- ─────────────────────────────────────────────────────────────
-- Spawn loop: mỗi 5–20s, với mỗi player có creature → spawn 1–3 NPC
-- ─────────────────────────────────────────────────────────────
function AIService:_spawnLoop()
	while true do
		task.wait(math.random(GameConfig.AI_SpawnIntervalMin, GameConfig.AI_SpawnIntervalMax))

		local PlotService     = Knit.GetService("PlotService")
		local CreatureService = Knit.GetService("CreatureService")

		for _, player in Players:GetPlayers() do
			local plot = PlotService:GetPlayerPlot(player)
			if not plot then continue end
			if not CreatureService:HasCreature(player) then continue end

			-- Safe starting zone: do NOT spawn AI thieves while the player's
			-- creature is still Egg or Common tier. Uncommon+ → normal behaviour.
			local creature = CreatureService:GetCreature(player)
			if creature and (creature.Tier == "Egg" or creature.Tier == "Common") then
				continue
			end

			task.spawn(function()
				self:_spawnAndSteal(player, plot.Index, plot.Position)
			end)
		end
	end
end

-- ─────────────────────────────────────────────────────────────
-- Spawn 1 NPC tại spawn point [plotIndex], đi thẳng đến pedestal steal
-- ─────────────────────────────────────────────────────────────
function AIService:_spawnAndSteal(player: Player, plotIndex: number, plotPos: Vector3)
	local spawnPt = spawnFolder:FindFirstChild(tostring(plotIndex))
	if not spawnPt then
		warn("[AIService] No spawn point for index", plotIndex)
		return
	end

	local spawnPos = spawnPt:IsA("BasePart") and spawnPt.Position
		or (spawnPt:IsA("Model") and spawnPt.PrimaryPart and spawnPt.PrimaryPart.Position)
		or nil
	if not spawnPos then return end

	local templates = thiefFolder:GetChildren()
	if #templates == 0 then return end

	local template = templates[math.random(1, #templates)]
	-- Extract model number from name (e.g. "Thief5" → 5)
	local modelIndex = tonumber(template.Name:match("%d+")) or 1
	modelIndex = math.clamp(modelIndex, 1, #WALK_ANIMS)

	local npc = template:Clone()
	npc.Parent = aiNPCsFolder

	local root = npc:FindFirstChild("HumanoidRootPart")
	if root then
		root.CFrame = CFrame.new(spawnPos + Vector3.new(0, 3, 0))
	elseif npc.PrimaryPart then
		npc:PivotTo(CFrame.new(spawnPos + Vector3.new(0, 3, 0)))
	end

	local humanoid = npc:FindFirstChildOfClass("Humanoid")
	local killed = false
	if humanoid then
		humanoid.Died:Connect(function()
			killed = true
			_aiThiefKilledEvent:Fire(player)
			task.delay(2, function()
				if npc.Parent then npc:Destroy() end
			end)
		end)
	end

	-- Play walk animation khi vừa spawn
	local walkTrack = self:_loadAndPlay(humanoid, WALK_ANIMS[modelIndex])

	-- Đi thẳng đến pedestal và steal
	self:_doSteal(npc, humanoid, player, plotPos, killed, modelIndex, walkTrack)

	task.delay(1, function()
		if npc.Parent then npc:Destroy() end
	end)
end

-- ─────────────────────────────────────────────────────────────
-- Load và play 1 animation ID, trả về track (hoặc nil nếu lỗi)
-- ─────────────────────────────────────────────────────────────
function AIService:_loadAndPlay(humanoid: Humanoid?, animId: number): AnimationTrack?
	if not humanoid or humanoid.Health <= 0 then return nil end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. animId
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	anim:Destroy()
	if not ok or not track then return nil end
	track:Play()
	return track
end

-- ─────────────────────────────────────────────────────────────
-- Walk to pedestal → khi đến nơi chuyển sang idle → steal
-- ─────────────────────────────────────────────────────────────
function AIService:_doSteal(
	npc: Model,
	humanoid: Humanoid?,
	player: Player,
	plotPos: Vector3,
	killed: boolean,
	modelIndex: number,
	walkTrack: AnimationTrack?
)
	if not humanoid or humanoid.Health <= 0 then return end

	local CreatureService     = Knit.GetService("CreatureService")
	local DefenseService      = Knit.GetService("DefenseService")
	local StealService        = Knit.GetService("StealService")
	local NotificationService = Knit.GetService("NotificationService")

	humanoid:MoveTo(plotPos)

	local elapsed = 0
	local idleTrack: AnimationTrack? = nil
	local halfDuration = GameConfig.AI_StealDuration / 2

	while elapsed < GameConfig.AI_StealDuration do
		task.wait(0.5)
		elapsed += 0.5

		if killed or humanoid.Health <= 0 then return end
		if not player.Parent then return end
		if not CreatureService:HasCreature(player) then return end

		local rootPart = npc:FindFirstChild("HumanoidRootPart")
		local dist = rootPart and (rootPart.Position - plotPos).Magnitude or math.huge

		-- Khi đến gần pedestal: dừng walk, bắt đầu idle
		if not idleTrack and dist <= GameConfig.AI_StealRange then
			if walkTrack then walkTrack:Stop() end
			local idleIds = IDLE_ANIMS[modelIndex]
			local idleId = idleIds[math.random(1, #idleIds)]
			idleTrack = self:_loadAndPlay(humanoid, idleId)
		end

		-- Sau nửa thời gian mà vẫn quá xa → huỷ
		if elapsed >= halfDuration and dist > GameConfig.AI_StealRange * 2.5 then
			return
		end
	end

	-- Kiểm tra cuối
	if killed or humanoid.Health <= 0 then return end
	if not CreatureService:HasCreature(player) then return end
	if DefenseService:IsShielded(player) then return end
	if StealService:IsImmune(player) then return end

	local rootPart = npc:FindFirstChild("HumanoidRootPart")
	if rootPart and (rootPart.Position - plotPos).Magnitude > GameConfig.AI_StealRange then
		return
	end

	CreatureService:RemoveCreature(player)
	NotificationService:Notify(player, "AIThiefStole", {})
end

return AIService
