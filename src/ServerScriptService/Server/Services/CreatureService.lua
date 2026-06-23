local Workspace = game:GetService("Workspace")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.knit)
local Trove = require(ReplicatedStorage.Packages.trove)
local CreatureConfig = require(ReplicatedStorage.Shared.Config.CreatureConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CreatureTier = require(ReplicatedStorage.Shared.Enums.CreatureTier)
local FormatNumber = require(ReplicatedStorage.Shared.Util.FormatNumber)
local BatComponent = require(script.Parent.Parent.Components.BatComponent)

local TIER_MIGRATION = { T1 = "Common", T2 = "Uncommon" }
local function migrateTier(tier: string): string
	return TIER_MIGRATION[tier] or tier
end

local CreatureService = Knit.CreateService({
	Name = "CreatureService",
	Client = {
		CreatureSpawned = Knit.CreateSignal(),
		CreatureUpdated = Knit.CreateSignal(),
		CreatureRemoved = Knit.CreateSignal(),
		AllCreaturesSync = Knit.CreateSignal(),
		EvolveBoostStarted = Knit.CreateSignal(), -- fires (duration) đến player vừa evolve
		EvolveBoostEnded   = Knit.CreateSignal(), -- fires () đến player khi boost hết
	},
})

local _creatureEvolvedEvent = Instance.new("BindableEvent")
CreatureService._OnCreatureEvolved = _creatureEvolvedEvent.Event

--[[
	activeCreatures[player] = {
		Tier = "Egg" | "T1" | "T2",
		SpawnTime = number (tick),
		TierStartTime = number (tick),
		Value = number,
		DNABonus = number (0-0.5),
		Model = Part | Model,
	}
]]
local activeCreatures = {}
local creaturesFolder = nil
local evolveBatTroves = {} -- [player] = Trove (bat tool trong lúc speed boost)

function CreatureService:KnitInit()
	creaturesFolder = Instance.new("Folder")
	creaturesFolder.Name = "Creatures"
	creaturesFolder.Parent = Workspace
end

function CreatureService:KnitStart()
	local PlotService = Knit.GetService("PlotService")
	local DataService = Knit.GetService("DataService")

	Players.PlayerRemoving:Connect(function(player)
		self:RemoveCreature(player)
		if evolveBatTroves[player] then
			evolveBatTroves[player]:Destroy()
			evolveBatTroves[player] = nil
		end
	end)

	-- Connect ActionPad ProximityPrompt for hatch/evolve
	local plotsFolder = Workspace:WaitForChild("Maps"):WaitForChild("Plots")
	for _, plotModel in plotsFolder:GetChildren() do
		local actionPad = plotModel:FindFirstChild("ActionPad")
		if actionPad then
			-- Create PP if not already present (Studio pre-built plots)
			local actionPrompt = actionPad:FindFirstChild("ActionPrompt", true) -- search descendants
			if not actionPrompt then
				local actionAttach = Instance.new("Attachment")
				actionAttach.Name = "ActionPromptAttach"
				actionAttach.Position = Vector3.new(4, 0, 0)
				actionAttach.Parent = actionPad

				actionPrompt = Instance.new("ProximityPrompt")
				actionPrompt.Name = "ActionPrompt"
				actionPrompt.ActionText = "Hatch Egg"
				actionPrompt.ObjectText = ""
				actionPrompt.KeyboardKeyCode = Enum.KeyCode.E
				actionPrompt.HoldDuration = 0
				actionPrompt.MaxActivationDistance = 10
				actionPrompt.RequiresLineOfSight = false
				actionPrompt.Parent = actionAttach
			end

			actionPrompt.Triggered:Connect(function(player)
				local plotOwner = PlotService:GetPlotOwner(plotModel)
				if player ~= plotOwner then return end

				local EvolutionService = Knit.GetService("EvolutionService")
				if not self:HasCreature(player) then
					self:Hatch(player)
				elseif EvolutionService:IsEvoReady(player) then
					self:DoEvolve(player)
				end
			end)
		end
	end
end

function CreatureService.Client:Hatch(player: Player)
	local CreatureServiceInst = Knit.GetService("CreatureService")
	return CreatureServiceInst:Hatch(player)
end

-- ──────────────────────────────────────────────
-- Internal helpers
-- ──────────────────────────────────────────────

-- Anchor + disable collision on every BasePart inside a model or on the part itself
function CreatureService:_anchorAllParts(model: Instance)
	if model:IsA("BasePart") then
		model.Anchored = true
		model.CanCollide = false
		return
	end
	for _, desc in model:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
		end
	end
end

-- Returns the BasePart best suited for attaching prompts / BillboardGuis
function CreatureService:_getModelRootPart(model: Instance): BasePart?
	if model:IsA("BasePart") then
		return model
	end
	if model:IsA("Model") then
		if model.PrimaryPart then
			return model.PrimaryPart
		end
		return model:FindFirstChildOfClass("BasePart")
	end
	return nil
end

-- Start a continuous Y-axis rotation on a Part or Model. Returns the connection to disconnect later.
local ROTATE_SPEED = math.pi / 2 -- radians per second (90°/s)
function CreatureService:_startRotation(model: Instance): RBXScriptConnection
	return RunService.Heartbeat:Connect(function(dt)
		if not model or not model.Parent then return end
		if model:IsA("BasePart") then
			model.CFrame = model.CFrame * CFrame.Angles(0, ROTATE_SPEED * dt, 0)
		elseif model:IsA("Model") then
			model:PivotTo(model:GetPivot() * CFrame.Angles(0, ROTATE_SPEED * dt, 0))
		end
	end)
end

-- Position a Part or Model at a world position
function CreatureService:_setModelPosition(model: Instance, position: Vector3)
	if model:IsA("Model") then
		model:PivotTo(CFrame.new(position))
	elseif model:IsA("BasePart") then
		model.Position = position
	end
end

-- ──────────────────────────────────────────────
-- Prompt binding
-- ──────────────────────────────────────────────

-- Set OwnerUserId attribute and connect both prompts for a creature model
function CreatureService:_bindCreaturePrompts(player: Player, model: Instance)
	model:SetAttribute("OwnerUserId", player.UserId)

	-- SellPrompt = "Pick Up": nhấn E để carry creature, không xóa vĩnh viễn
	local removePrompt = model:FindFirstChild("SellPrompt", true)
	if removePrompt then
		removePrompt.Triggered:Connect(function(triggerPlayer)
			if triggerPlayer ~= player then return end
			local DisplayService = Knit.GetService("DisplayService")
			if DisplayService:IsCarrying(triggerPlayer) then return end
			local creature = activeCreatures[player]
			if not creature then return end
			local data = {
				Tier          = creature.Tier,
				Value         = creature.Value,
				DNABonus      = creature.DNABonus,
				TierStartTime = creature.TierStartTime,
				ModelName     = creature.ModelName or "",
			}
			CreatureService:RemoveCreature(player)
			DisplayService:StartCarrying(player, data)
		end)
	end

	local stealPrompt = model:FindFirstChild("StealPrompt", true)
	if stealPrompt then
		stealPrompt.Triggered:Connect(function(triggerPlayer)
			if triggerPlayer == player then return end
			local StealService = Knit.GetService("StealService")
			StealService:StartSteal(triggerPlayer, player.UserId)
		end)
	end
end

-- ──────────────────────────────────────────────
-- Model creation
-- ──────────────────────────────────────────────

-- Build and attach HUD + prompts onto a given rootPart (used for all tiers)
function CreatureService:_attachHUDAndPrompts(rootPart: BasePart, tier: string)
	local tierConfig = CreatureConfig.Tiers[tier]
	local displayName = tierConfig.DisplayName or tier

	-- Glow effect
	local light = Instance.new("PointLight")
	light.Brightness = 1
	light.Range = 10
	light.Color = tierConfig.Color
	light.Parent = rootPart

	-- Pick Up ProximityPrompt (owner only — nhấn E để carry creature lên đầu)
	local removePrompt = Instance.new("ProximityPrompt")
	removePrompt.Name = "SellPrompt"
	removePrompt.ActionText = "Pick Up"
	removePrompt.ObjectText = "Creature"
	removePrompt.HoldDuration = 0
	removePrompt.MaxActivationDistance = 10
	removePrompt.KeyboardKeyCode = Enum.KeyCode.E
	removePrompt.RequiresLineOfSight = false
	removePrompt.Parent = rootPart

	-- Steal ProximityPrompt (non-owners — client hides for owner)
	local stealPrompt = Instance.new("ProximityPrompt")
	stealPrompt.Name = "StealPrompt"
	stealPrompt.ActionText = "Steal"
	stealPrompt.ObjectText = "Creature"
	stealPrompt.HoldDuration = 0
	stealPrompt.MaxActivationDistance = 10
	stealPrompt.KeyboardKeyCode = Enum.KeyCode.R
	stealPrompt.RequiresLineOfSight = false
	stealPrompt.Parent = rootPart

	-- HUD Billboard (parented to rootPart so it follows automatically)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "CreatureHUD"
	billboard.Size = UDim2.new(0, 200, 0, 118)
	billboard.StudsOffset = Vector3.new(0, tierConfig.Size.Y / 2 + 2, 0)
	billboard.AlwaysOnTop = true
	billboard.Parent = rootPart

	-- 1. Tier / creature name
	local tierLabel = Instance.new("TextLabel")
	tierLabel.Name = "TierName"
	tierLabel.Size = UDim2.new(1, 0, 0, 24)
	tierLabel.Position = UDim2.new(0, 0, 0, 0)
	tierLabel.BackgroundTransparency = 1
	tierLabel.Text = displayName
	tierLabel.TextColor3 = Color3.new(1, 1, 1)
	tierLabel.TextStrokeTransparency = 0.3
	tierLabel.TextScaled = true
	tierLabel.Font = Enum.Font.GothamBold
	tierLabel.Parent = billboard

	-- 2. Evolution progress bar
	local evoFrame = Instance.new("Frame")
	evoFrame.Name = "EvoBar"
	evoFrame.Size = UDim2.new(0.9, 0, 0, 14)
	evoFrame.Position = UDim2.new(0.05, 0, 0, 28)
	evoFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	evoFrame.BackgroundTransparency = 0.3
	evoFrame.Parent = billboard

	local evoCorner = Instance.new("UICorner")
	evoCorner.CornerRadius = UDim.new(0, 4)
	evoCorner.Parent = evoFrame

	local evoFill = Instance.new("Frame")
	evoFill.Name = "Fill"
	evoFill.Size = UDim2.new(0, 0, 1, 0)
	evoFill.BackgroundColor3 = Color3.fromRGB(0, 200, 255)
	evoFill.Parent = evoFrame

	local evoFillCorner = Instance.new("UICorner")
	evoFillCorner.CornerRadius = UDim.new(0, 4)
	evoFillCorner.Parent = evoFill

	local evoLabel = Instance.new("TextLabel")
	evoLabel.Name = "Label"
	evoLabel.Size = UDim2.new(1, 0, 1, 0)
	evoLabel.BackgroundTransparency = 1
	evoLabel.Text = "Evo: 0%"
	evoLabel.TextColor3 = Color3.new(1, 1, 1)
	evoLabel.TextStrokeTransparency = 0.3
	evoLabel.TextScaled = true
	evoLabel.Font = Enum.Font.GothamBold
	evoLabel.ZIndex = 2
	evoLabel.Parent = evoFrame

	-- 3. Safety progress bar
	local safeFrame = Instance.new("Frame")
	safeFrame.Name = "SafetyBar"
	safeFrame.Size = UDim2.new(0.9, 0, 0, 14)
	safeFrame.Position = UDim2.new(0.05, 0, 0, 46)
	safeFrame.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
	safeFrame.BackgroundTransparency = 0.3
	safeFrame.Parent = billboard

	local safeCorner = Instance.new("UICorner")
	safeCorner.CornerRadius = UDim.new(0, 4)
	safeCorner.Parent = safeFrame

	local safeFill = Instance.new("Frame")
	safeFill.Name = "Fill"
	safeFill.Size = UDim2.new(1, 0, 1, 0)
	safeFill.BackgroundColor3 = Color3.fromRGB(0, 220, 80)
	safeFill.Parent = safeFrame

	local safeFillCorner = Instance.new("UICorner")
	safeFillCorner.CornerRadius = UDim.new(0, 4)
	safeFillCorner.Parent = safeFill

	local safeLabel = Instance.new("TextLabel")
	safeLabel.Name = "Label"
	safeLabel.Size = UDim2.new(1, 0, 1, 0)
	safeLabel.BackgroundTransparency = 1
	safeLabel.Text = "Safe: 100%"
	safeLabel.TextColor3 = Color3.new(1, 1, 1)
	safeLabel.TextStrokeTransparency = 0.3
	safeLabel.TextScaled = true
	safeLabel.Font = Enum.Font.GothamBold
	safeLabel.ZIndex = 2
	safeLabel.Parent = safeFrame

	-- 4. Value label
	local valueLabel = Instance.new("TextLabel")
	valueLabel.Name = "ValueLabel"
	valueLabel.Size = UDim2.new(0.9, 0, 0, 18)
	valueLabel.Position = UDim2.new(0.05, 0, 0, 66)
	valueLabel.BackgroundTransparency = 1
	valueLabel.Text = "+0/sec"
	valueLabel.TextColor3 = Color3.fromRGB(255, 215, 0)
	valueLabel.TextStrokeTransparency = 0.3
	valueLabel.TextScaled = true
	valueLabel.Font = Enum.Font.GothamBold
	valueLabel.Parent = billboard
end

-- Clone the Egg from ReplicatedStorage/Eggs/Egg
function CreatureService:_createEggModel(plotPosition: Vector3): Instance
	local tierConfig = CreatureConfig.Tiers[CreatureTier.Egg]
	local spawnPos = plotPosition + Vector3.new(0, 6 + tierConfig.Size.Y / 2, 0)

	local eggsFolder = ReplicatedStorage:FindFirstChild("Eggs")
	local eggTemplate = eggsFolder and eggsFolder:FindFirstChild("Egg")

	if eggTemplate then
		local cloned = eggTemplate:Clone()
		cloned.Name = "Creature"
		self:_anchorAllParts(cloned)

		if cloned:IsA("BasePart") then
			cloned.CFrame = CFrame.new(spawnPos)
			cloned.Parent = creaturesFolder
			self:_attachHUDAndPrompts(cloned, CreatureTier.Egg)
		else
			if not cloned.PrimaryPart then
				local root = cloned:FindFirstChild("RootPart") or cloned:FindFirstChildOfClass("BasePart")
				if root then cloned.PrimaryPart = root end
			end
			cloned:PivotTo(CFrame.new(spawnPos))
			cloned.Parent = creaturesFolder
			local rootPart = self:_getModelRootPart(cloned)
			if rootPart then
				self:_attachHUDAndPrompts(rootPart, CreatureTier.Egg)
			end
		end

		return cloned
	end

	-- Fallback: tạo quả bóng nếu không tìm thấy template
	warn("CreatureService: ReplicatedStorage/Eggs/Egg not found, using fallback ball")
	local part = Instance.new("Part")
	part.Name = "Creature"
	part.Shape = Enum.PartType.Ball
	part.Size = tierConfig.Size
	part.Position = spawnPos
	part.Anchored = true
	part.CanCollide = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = tierConfig.Color
	part.Parent = creaturesFolder

	self:_attachHUDAndPrompts(part, CreatureTier.Egg)

	return part
end

-- Clone a creature from ReplicatedStorage/Creatures/[tier]. Pass modelName to reuse a specific template.
-- Returns (model, templateName)
function CreatureService:_createCreatureModelFromRS(tier: string, plotPosition: Vector3, modelName: string?): (Model, string)
	local tierConfig = CreatureConfig.Tiers[tier]

	local creaturesRoot = ReplicatedStorage:FindFirstChild("Creatures")
	local folder = creaturesRoot and creaturesRoot:FindFirstChild(tier)
	if not folder then
		warn("CreatureService: Creatures folder not found for tier:", tier)
		return self:_createEggModel(plotPosition) :: any, ""
	end

	local template
	if modelName and modelName ~= "" then
		template = folder:FindFirstChild(modelName)
	end
	if not template then
		-- Random pick từ registry; fallback sang GetChildren nếu chưa có registry
		local registry = CreatureConfig.Models and CreatureConfig.Models[tier]
		if registry and #registry > 0 then
			local picked = registry[math.random(1, #registry)]
			template = folder:FindFirstChild(picked)
		end
		if not template then
			local children = folder:GetChildren()
			if #children == 0 then
				warn("CreatureService: No models in Creatures/" .. tier)
				return self:_createEggModel(plotPosition) :: any, ""
			end
			template = children[math.random(1, #children)]
		end
	end

	local cloned = template:Clone()
	local usedName = template.Name
	cloned.Name = "Creature"

	-- Anchor every mesh/part
	self:_anchorAllParts(cloned)

	-- Position above the plot pedestal
	local spawnPos = plotPosition + Vector3.new(0, 6 + tierConfig.Size.Y / 2, 0)

	local rootPart: BasePart

	if cloned:IsA("BasePart") then
		-- Template is a single MeshPart / Part — use it directly
		cloned.CFrame = CFrame.new(spawnPos)
		cloned.Parent = creaturesFolder
		rootPart = cloned
	else
		-- Template is a Model — ensure PrimaryPart is set (models use RootPart as PrimaryPart)
		if not cloned.PrimaryPart then
			local rootPart = cloned:FindFirstChild("RootPart") or cloned:FindFirstChildOfClass("BasePart")
			if rootPart then
				cloned.PrimaryPart = rootPart
			end
		end
		cloned:PivotTo(CFrame.new(spawnPos))
		cloned.Parent = creaturesFolder
		rootPart = self:_getModelRootPart(cloned)
	end

	-- Attach HUD + prompts to the root BasePart
	if rootPart then
		self:_attachHUDAndPrompts(rootPart, tier)
	end

	return cloned, usedName
end

-- Unified factory: dispatches to egg or RS model based on tier.
-- Returns (model, modelName) — modelName is "" for Egg.
function CreatureService:_createCreatureModel(tier: string, plotPosition: Vector3, modelName: string?): (Instance, string)
	if tier == CreatureTier.Egg then
		return self:_createEggModel(plotPosition), ""
	else
		return self:_createCreatureModelFromRS(tier, plotPosition, modelName)
	end
end

-- ──────────────────────────────────────────────
-- Public API
-- ──────────────────────────────────────────────

-- Place a previously-displayed (or stolen) creature directly into the player's active slot
function CreatureService:SpawnFromData(player: Player, data: table): boolean
	if activeCreatures[player] then
		return false
	end

	local PlotService = Knit.GetService("PlotService")
	local plot = PlotService:GetPlayerPlot(player)
	if not plot then
		return false
	end

	local model, modelName = self:_createCreatureModel(data.Tier, plot.Position, data.ModelName)

	activeCreatures[player] = {
		Tier          = data.Tier,
		SpawnTime     = tick(),
		TierStartTime = data.TierStartTime or tick(),
		Value         = data.Value or 0,
		DNABonus      = data.DNABonus or 0,
		ModelName     = modelName,
		Model         = model,
		RotationConn  = self:_startRotation(model),
	}

	self:_bindCreaturePrompts(player, model)
	self:_updatePedestalAction(player, data.Tier)

	local creatureData = self:_getCreatureDataForClient(player)
	for _, p in Players:GetPlayers() do
		self.Client.CreatureSpawned:Fire(p, player.UserId, creatureData)
	end

	return true
end

function CreatureService:Hatch(player: Player): boolean
	if activeCreatures[player] then
		return false
	end

	local PlotService = Knit.GetService("PlotService")
	local DataService = Knit.GetService("DataService")

	local plot = PlotService:GetPlayerPlot(player)
	if not plot then
		return false
	end

	if not DataService:IsLoaded(player) then
		return false
	end

	local dnaBonus = DataService:GetDNAProgress(player)

	local model = self:_createEggModel(plot.Position)

	activeCreatures[player] = {
		Tier = CreatureTier.Egg,
		SpawnTime = tick(),
		TierStartTime = tick(),
		Value = 0,
		DNABonus = dnaBonus,
		ModelName = "",
		Model = model,
		RotationConn = self:_startRotation(model),
	}

	self:_bindCreaturePrompts(player, model)

	-- Update pedestal action button to show tier
	self:_updatePedestalAction(player, CreatureTier.Egg)

	DataService:IncrementStat(player, "TotalHatched")

	-- Notify all clients
	local creatureData = self:_getCreatureDataForClient(player)
	for _, p in Players:GetPlayers() do
		self.Client.CreatureSpawned:Fire(p, player.UserId, creatureData)
	end

	return true
end

function CreatureService:_updatePedestalAction(player: Player, tier: string?)
	local PlotService = Knit.GetService("PlotService")
	local plotModel = PlotService:GetPlotModel(player)
	if not plotModel then
		return
	end

	-- Resolve display name for the tier
	local displayName = tier
	if tier and tier ~= "Evolve!" and CreatureConfig.Tiers[tier] then
		displayName = CreatureConfig.Tiers[tier].DisplayName or tier
	end

	-- Optional legacy pedestal GUI (skip silently if not present)
	local pedestal = plotModel:FindFirstChild("Pedestal")
	if pedestal then
		local actionGui = pedestal:FindFirstChild("ActionGui")
		if actionGui then
			local actionButton = actionGui:FindFirstChild("ActionButton")
			if actionButton then
				if tier == "Evolve!" then
					actionButton.Text = "EVOLVE!"
					actionButton.BackgroundColor3 = Color3.fromRGB(0, 255, 100)
					actionButton.BackgroundTransparency = 0.1
					actionButton.TextColor3 = Color3.new(1, 1, 1)
				elseif tier then
					actionButton.Text = displayName
					actionButton.BackgroundColor3 = Color3.fromRGB(100, 200, 255)
					actionButton.BackgroundTransparency = 0.3
					actionButton.TextColor3 = Color3.fromRGB(30, 30, 30)
				else
					actionButton.Text = "Hatch Egg"
					actionButton.BackgroundColor3 = Color3.fromRGB(255, 200, 50)
					actionButton.BackgroundTransparency = 0.2
					actionButton.TextColor3 = Color3.fromRGB(30, 30, 30)
				end
			end
		end
	end

	-- Update ActionPad color and ProximityPrompt text (always runs)
	local actionPad = plotModel:FindFirstChild("ActionPad")
	if actionPad then
		local prompt = actionPad:FindFirstChild("ActionPrompt", true)

		if tier == "Evolve!" then
			actionPad.Color = Color3.fromRGB(0, 255, 100)
			if prompt then
				prompt.ActionText = "Evolve!"
				prompt.Enabled = true
			end
		elseif tier then
			actionPad.Color = Color3.fromRGB(100, 200, 255)
			if prompt then
				prompt.ActionText = displayName
				prompt.Enabled = false -- creature growing, nothing to do
			end
		else
			actionPad.Color = Color3.fromRGB(255, 200, 50)
			if prompt then
				prompt.ActionText = "Hatch Egg"
				prompt.Enabled = true
			end
		end
	end
end

function CreatureService:DoEvolve(player: Player): boolean
	local creature = activeCreatures[player]
	if not creature then
		return false
	end

	local EvolutionService = Knit.GetService("EvolutionService")
	if not EvolutionService:IsEvoReady(player) then
		return false
	end

	local tierConfig = CreatureConfig.Tiers[creature.Tier]
	local nextTier = tierConfig.NextTier
	if not nextTier then
		return false
	end

	EvolutionService:ConsumeEvoReady(player)
	self:Evolve(player, nextTier)

	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(player, "CreatureEvolved", {
		NewTier = nextTier,
	})

	return true
end

function CreatureService:RemoveCreature(player: Player)
	local creature = activeCreatures[player]
	if not creature then
		return
	end

	if creature.RotationConn then
		creature.RotationConn:Disconnect()
	end

	if creature.Model and creature.Model.Parent then
		creature.Model:Destroy()
	end

	activeCreatures[player] = nil

	-- Clear evo ready state
	local EvolutionService = Knit.GetService("EvolutionService")
	EvolutionService:ClearEvoReady(player)

	-- Reset pedestal to "Hatch Egg"
	self:_updatePedestalAction(player, nil)

	for _, p in Players:GetPlayers() do
		self.Client.CreatureRemoved:Fire(p, player.UserId)
	end
end

function CreatureService:GetCreature(player: Player)
	return activeCreatures[player]
end

function CreatureService:HasCreature(player: Player): boolean
	return activeCreatures[player] ~= nil
end

function CreatureService:Evolve(player: Player, newTier: string)
	local creature = activeCreatures[player]
	if not creature then
		return
	end

	local PlotService = Knit.GetService("PlotService")
	local plot = PlotService:GetPlayerPlot(player)

	-- Stop old rotation and destroy old model
	if creature.RotationConn then
		creature.RotationConn:Disconnect()
		creature.RotationConn = nil
	end
	if creature.Model and creature.Model.Parent then
		creature.Model:Destroy()
	end

	-- Spawn the new creature model (random SmallCreature or BiggerCreature)
	local newModel, newModelName
	if plot then
		newModel, newModelName = self:_createCreatureModel(newTier, plot.Position)
	end

	-- Update creature state
	creature.Tier = newTier
	creature.TierStartTime = tick()

	-- Bảo vệ creature vừa evolve khỏi bị steal ngay lập tức
	local StealService = Knit.GetService("StealService")
	StealService:SetPostEvolveImmunity(player)

	_creatureEvolvedEvent:Fire(player, newTier)

	-- Burst coin reward khi evolve
	local evolveReward = GameConfig.EvolveReward[newTier]
	if evolveReward then
		local DataService = Knit.GetService("DataService")
		DataService:AddCoins(player, evolveReward)
	end

	-- Speed boost + bat tool tạm thời
	local character = player.Character
	if character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			-- Dọn bat cũ nếu còn từ lần evolve trước
			if evolveBatTroves[player] then
				evolveBatTroves[player]:Destroy()
				evolveBatTroves[player] = nil
			end

			local originalSpeed = humanoid.WalkSpeed
			humanoid.WalkSpeed = GameConfig.EvolveSpeedBoost

			-- Cấp bat tool qua Trove
			local batTemplate = ReplicatedStorage:FindFirstChild("Bat")
			if batTemplate then
				local trove = Trove.new()
				local bat = trove:Clone(batTemplate)
				bat.Parent = player.Backpack
				trove:Construct(BatComponent, bat, player)
				evolveBatTroves[player] = trove
			end

			-- Báo client để set up BatComponent phía client
			self.Client.EvolveBoostStarted:Fire(player, GameConfig.EvolveSpeedBoostDuration)

			task.delay(GameConfig.EvolveSpeedBoostDuration, function()
				-- Reset speed
				if humanoid and humanoid.Parent then
					humanoid.WalkSpeed = originalSpeed
				end
				-- Xóa bat
				if evolveBatTroves[player] then
					evolveBatTroves[player]:Destroy()
					evolveBatTroves[player] = nil
				end
				-- Báo client dọn dẹp
				if player.Parent then
					self.Client.EvolveBoostEnded:Fire(player)
				end
			end)
		end
	end

	creature.ModelName = newModelName or ""
	creature.Model = newModel
	creature.RotationConn = newModel and self:_startRotation(newModel) or nil

	if newModel then
		self:_bindCreaturePrompts(player, newModel)

		-- ForceField + countdown HUD trong thời gian miễn steal
		local tierConfig = CreatureConfig.Tiers[newTier]
		local rootPart = self:_getModelRootPart(newModel)
		if rootPart then
			local radius = math.max(tierConfig.Size.X, tierConfig.Size.Y, tierConfig.Size.Z) / 2 + 1.5

			-- ForceField sphere bao quanh creature
			local ff = Instance.new("Part")
			ff.Name = "EvolveForceField"
			ff.Shape = Enum.PartType.Ball
			ff.Size = Vector3.new(radius * 2, radius * 2, radius * 2)
			ff.Material = Enum.Material.ForceField
			ff.Color = Color3.fromRGB(0, 200, 255)
			ff.CanCollide = false
			ff.CastShadow = false
			ff.Anchored = false
			ff.CFrame = rootPart.CFrame
			ff.Parent = newModel
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = ff
			weld.Part1 = rootPart
			weld.Parent = ff

			-- Countdown HUD trên đầu creature
			local bb = Instance.new("BillboardGui")
			bb.Name = "ImmunityCountdown"
			bb.Size = UDim2.new(0, 90, 0, 28)
			bb.StudsOffset = Vector3.new(0, tierConfig.Size.Y / 2 + 2.5, 0)
			bb.AlwaysOnTop = false
			bb.LightInfluence = 0
			bb.Adornee = rootPart
			bb.Parent = rootPart

			local label = Instance.new("TextLabel")
			label.Size = UDim2.new(1, 0, 1, 0)
			label.BackgroundColor3 = Color3.fromRGB(0, 30, 60)
			label.BackgroundTransparency = 0.3
			label.TextColor3 = Color3.fromRGB(0, 220, 255)
			label.TextStrokeTransparency = 0.5
			label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			label.TextScaled = true
			label.Font = Enum.Font.GothamBold
			label.Parent = bb
			Instance.new("UICorner", label).CornerRadius = UDim.new(0, 6)

			-- Countdown loop: cập nhật mỗi 0.1s
			local endTime = tick() + GameConfig.PostEvolveImmunity
			task.spawn(function()
				while tick() < endTime do
					local remaining = math.ceil(endTime - tick())
					if label.Parent then
						label.Text = "🛡 " .. remaining .. "s"
					end
					task.wait(0.1)
				end
				if ff.Parent then ff:Destroy() end
				if bb.Parent then bb:Destroy() end
			end)
		end
	end

	self:_updatePedestalAction(player, newTier)

	-- "EVOLVED!" floating banner above the new creature
	if newModel then
		local tierConfig = CreatureConfig.Tiers[newTier]
		local rootPart = self:_getModelRootPart(newModel)

		if rootPart then
			local evoBoard = Instance.new("BillboardGui")
			evoBoard.Name = "EvolvedBanner"
			evoBoard.Size = UDim2.new(0, 200, 0, 50)
			evoBoard.StudsOffset = Vector3.new(0, tierConfig.Size.Y / 2 + 5, 0)
			evoBoard.Adornee = rootPart
			evoBoard.AlwaysOnTop = true
			evoBoard.LightInfluence = 0
			evoBoard.Parent = rootPart

			local evoText = Instance.new("TextLabel")
			evoText.Size = UDim2.new(1, 0, 1, 0)
			evoText.BackgroundTransparency = 1
			evoText.Text = "EVOLVED!"
			evoText.TextColor3 = Color3.fromRGB(255, 220, 0)
			evoText.TextStrokeTransparency = 0
			evoText.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
			evoText.TextScaled = true
			evoText.Font = Enum.Font.GothamBold
			evoText.Parent = evoBoard

			-- Light brightness flash
			local light = rootPart:FindFirstChildOfClass("PointLight")
			if light then
				light.Brightness = 6
				task.delay(0.5, function()
					if light and light.Parent then
						light.Brightness = 1
					end
				end)
			end

			task.delay(2.5, function()
				if evoBoard.Parent then
					evoBoard:Destroy()
				end
			end)
		end
	end

	local creatureData = self:_getCreatureDataForClient(player)
	for _, p in Players:GetPlayers() do
		self.Client.CreatureUpdated:Fire(p, player.UserId, creatureData)
	end
end

function CreatureService:SetValue(player: Player, value: number)
	local creature = activeCreatures[player]
	if creature then
		creature.Value = value
	end
end

function CreatureService:GetValue(player: Player): number
	local creature = activeCreatures[player]
	if creature then
		return creature.Value
	end
	return 0
end

function CreatureService:TransferCreature(fromPlayer: Player, toPlayer: Player): boolean
	local creature = activeCreatures[fromPlayer]
	if not creature then
		return false
	end

	local PlotService = Knit.GetService("PlotService")
	local toPlot = PlotService:GetPlayerPlot(toPlayer)
	if not toPlot then
		return false
	end

	-- Remove from original owner
	activeCreatures[fromPlayer] = nil

	-- Move creature to new plot
	local tierConfig = CreatureConfig.Tiers[creature.Tier]
	if creature.Model then
		local targetPos = toPlot.Position + Vector3.new(0, 6 + tierConfig.Size.Y / 2, 0)
		self:_setModelPosition(creature.Model, targetPos)
	end

	-- Assign to new owner
	activeCreatures[toPlayer] = creature

	-- Notify all clients
	for _, p in Players:GetPlayers() do
		self.Client.CreatureRemoved:Fire(p, fromPlayer.UserId)
		local creatureData = self:_getCreatureDataForClient(toPlayer)
		self.Client.CreatureSpawned:Fire(p, toPlayer.UserId, creatureData)
	end

	return true
end

function CreatureService:RestoreCreature(player: Player)
	local DataService = Knit.GetService("DataService")
	local data = DataService:GetData(player)
	if not data or not data.ActiveCreature then return end

	local saved = data.ActiveCreature
	-- Restore with TierStartTime rewound by how much time had elapsed
	self:SpawnFromData(player, {
		Tier          = migrateTier(saved.Tier),
		Value         = saved.Value,
		DNABonus      = saved.DNABonus,
		TierStartTime = tick() - (saved.TierElapsed or 0),
		ModelName     = saved.ModelName,
	})
	-- Clear so it doesn't restore again on respawn
	data.ActiveCreature = nil
end

function CreatureService:UpdateValueDisplay(player: Player, value: number)
	local creature = activeCreatures[player]
	if not creature or not creature.Model then return end
	local hud = creature.Model:FindFirstChild("CreatureHUD", true)
	if not hud then return end
	local label = hud:FindFirstChild("ValueLabel")
	if label then
		label.Text = "+" .. FormatNumber(math.floor(value)) .. "/sec"
	end
end

function CreatureService:GetAllCreatures()
	return activeCreatures
end

function CreatureService:UpdateEvoProgress(player: Player, progress: number)
	local creature = activeCreatures[player]
	if not creature or not creature.Model then
		return
	end
	-- Recursive search works for both Part (Egg) and Model (T1/T2)
	local hud = creature.Model:FindFirstChild("CreatureHUD", true)
	if not hud then
		return
	end
	local evoBar = hud:FindFirstChild("EvoBar")
	if evoBar then
		local fill = evoBar:FindFirstChild("Fill")
		if fill then
			fill.Size = UDim2.new(math.clamp(progress, 0, 1), 0, 1, 0)
		end
		local label = evoBar:FindFirstChild("Label")
		if label then
			label.Text = string.format("Evo: %d%%", math.floor(progress * 100))
		end
	end
end

function CreatureService:UpdateSafetyProgress(player: Player, progress: number)
	local creature = activeCreatures[player]
	if not creature or not creature.Model then
		return
	end
	-- Recursive search works for both Part (Egg) and Model (T1/T2)
	local hud = creature.Model:FindFirstChild("CreatureHUD", true)
	if not hud then
		return
	end
	local safeBar = hud:FindFirstChild("SafetyBar")
	if safeBar then
		local fill = safeBar:FindFirstChild("Fill")
		if fill then
			fill.Size = UDim2.new(math.clamp(progress, 0, 1), 0, 1, 0)
			-- Color: green when safe, red when danger
			if progress > 0.5 then
				fill.BackgroundColor3 = Color3.fromRGB(0, 220, 80)
			elseif progress > 0.25 then
				fill.BackgroundColor3 = Color3.fromRGB(255, 200, 0)
			else
				fill.BackgroundColor3 = Color3.fromRGB(255, 50, 50)
			end
		end
		local label = safeBar:FindFirstChild("Label")
		if label then
			label.Text = string.format("Safe: %d%%", math.floor(progress * 100))
		end
	end
end

function CreatureService:_getCreatureDataForClient(player: Player)
	local creature = activeCreatures[player]
	if not creature then
		return nil
	end

	return {
		Tier = creature.Tier,
		Value = creature.Value,
		SpawnTime = creature.SpawnTime,
		TierStartTime = creature.TierStartTime,
		DNABonus = creature.DNABonus,
	}
end

return CreatureService
