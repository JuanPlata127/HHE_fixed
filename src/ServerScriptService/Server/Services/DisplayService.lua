local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Knit = require(ReplicatedStorage.Packages.knit)
local CreatureConfig = require(ReplicatedStorage.Shared.Config.CreatureConfig)
local GameConfig = require(ReplicatedStorage.Shared.Config.GameConfig)
local CreatureTier = require(ReplicatedStorage.Shared.Enums.CreatureTier)

-- Migrate old tier names to new ones
local TIER_MIGRATION = { Egg = "Egg", T1 = "Common", T2 = "Uncommon" }
local function migrateTier(tier: string): string
	return TIER_MIGRATION[tier] or tier
end

local DisplayService = Knit.CreateService({
	Name = "DisplayService",
	Client = {
		DisplayPlaced    = Knit.CreateSignal(), -- (userId, padIndex, {Tier,Value})
		DisplayRemoved   = Knit.CreateSignal(), -- (userId, padIndex)
		CarryStarted     = Knit.CreateSignal(), -- (tier) – fired to the carrying player
		CarryStopped     = Knit.CreateSignal(), -- ()    – fired to the carrying player
		DisplayValueTick = Knit.CreateSignal(), -- (padIndex, amount) – fired to pad owner
	},
})

--[[
	displaySlots[player][padIndex] = {
		Tier, Value, DNABonus, TierStartTime,
		Model: Part (visual on pad)
	}
	carrySlots[player] = {
		Tier, Value, DNABonus, TierStartTime,
		Model: Part (welded above player's head)
	}
]]
local displaySlots = {}
local carrySlots   = {}
local displayFolder = nil
local collectDebounce = {} -- [player] = true while on cooldown

local ROTATE_SPEED = math.pi / 2 -- radians/sec, same as pedestal

local function startPadRotation(model: Instance): RBXScriptConnection
	return RunService.Heartbeat:Connect(function(dt)
		if not model or not model.Parent then return end
		if model:IsA("BasePart") then
			model.CFrame = model.CFrame * CFrame.Angles(0, ROTATE_SPEED * dt, 0)
		elseif model:IsA("Model") then
			model:PivotTo(model:GetPivot() * CFrame.Angles(0, ROTATE_SPEED * dt, 0))
		end
	end)
end

-- ────────────────────────────────────────────────────────────
-- Helpers
-- ────────────────────────────────────────────────────────────

local function getSlots(player: Player)
	if not displaySlots[player] then
		displaySlots[player] = {}
	end
	return displaySlots[player]
end

local function countDisplayed(player: Player): number
	local count = 0
	for _, slot in getSlots(player) do
		if slot then count += 1 end
	end
	return count
end

local function getSpawnPad(plotModel: Model, padIndex: number): BasePart?
	local slot = plotModel:FindFirstChild("Slot" .. padIndex, true)
	return slot and slot:FindFirstChild("Spawn") :: BasePart
end

local function getCollectGUI(plotModel: Model, padIndex: number)
	local slot = plotModel:FindFirstChild("Slot" .. padIndex, true)
	if not slot then return nil end
	local collectButton = slot:FindFirstChild("CollectButton")
	if not collectButton then return nil end
	local touch = collectButton:FindFirstChild("Touch")
	if not touch then return nil end
	return touch:FindFirstChild("GUI")
end

local function updateCollectGUI(plotModel: Model, padIndex: number, slotData)
	local gui = getCollectGUI(plotModel, padIndex)
	if not gui then return end
	gui.Enabled = slotData ~= nil
	if slotData then
		local amount = gui:FindFirstChild("Amount")
		if amount then
			amount.Text = tostring(math.floor(slotData.Value))
		end
	end
end

local function setPromptOccupied(pad: Part, occupied: boolean)
	local prompt = pad:FindFirstChildWhichIsA("ProximityPrompt")
	if not prompt then return end
	if occupied then
		prompt.ActionText  = "Remove"
		prompt.ObjectText  = "Display Creature"
		prompt.HoldDuration = GameConfig.DisplayStealHoldDuration
	else
		prompt.ActionText  = "Display"
		prompt.ObjectText  = "Stolen Creature"
		prompt.HoldDuration = 0
	end
end

local function makePadModel(tier: string, pad: Part, modelName: string?): BasePart
	tier = migrateTier(tier)
	local tierConfig = CreatureConfig.Tiers[tier]
	if not tierConfig then
		warn("DisplayService: unknown tier:", tier)
		return nil :: any
	end
	local size = tierConfig.Size * 0.7
	local spawnPos = pad.Position + Vector3.new(0, pad.Size.Y / 2 + size.Y / 2, 0)

	local rootPart: BasePart

	if tier ~= CreatureTier.Egg and modelName and modelName ~= "" then
		local creaturesRoot = ReplicatedStorage:FindFirstChild("Creatures")
		local folder = creaturesRoot and creaturesRoot:FindFirstChild(tier)
		local template = folder and folder:FindFirstChild(modelName)

		if template then
			local cloned = template:Clone()
			cloned.Name = "DisplayCreature"

			-- Anchor all parts so it sits still on the pad
			local function anchorPart(p: BasePart)
				p.Anchored   = true
				p.CanCollide = false
			end
			if cloned:IsA("BasePart") then
				anchorPart(cloned)
				cloned.Position = spawnPos
				cloned.Parent   = displayFolder
				rootPart = cloned
			else
				if not cloned.PrimaryPart then
					cloned.PrimaryPart = cloned:FindFirstChildOfClass("BasePart")
				end
				for _, p in cloned:GetDescendants() do
					if p:IsA("BasePart") then anchorPart(p) end
				end
				if cloned.PrimaryPart then anchorPart(cloned.PrimaryPart) end
				cloned:PivotTo(CFrame.new(spawnPos))
				cloned.Parent = displayFolder
				rootPart = cloned.PrimaryPart or cloned:FindFirstChildOfClass("BasePart")
			end
		end
	end

	-- Fallback: clone Egg template (or ball if template missing)
	if not rootPart then
		local eggsFolder = ReplicatedStorage:FindFirstChild("Eggs")
		local eggTemplate = eggsFolder and eggsFolder:FindFirstChild("Egg")
		if eggTemplate then
			local cloned = eggTemplate:Clone()
			cloned.Name = "DisplayCreature"
			if cloned:IsA("BasePart") then
				cloned.Anchored   = true
				cloned.CanCollide = false
				cloned.Size       = size
				cloned.Position   = spawnPos
				cloned.Parent     = displayFolder
				rootPart = cloned
			else
				if not cloned.PrimaryPart then
					cloned.PrimaryPart = cloned:FindFirstChildOfClass("BasePart")
				end
				for _, p in cloned:GetDescendants() do
					if p:IsA("BasePart") then p.Anchored = true; p.CanCollide = false end
				end
				if cloned.PrimaryPart then cloned.PrimaryPart.Anchored = true end
				cloned:PivotTo(CFrame.new(spawnPos))
				cloned.Parent = displayFolder
				rootPart = cloned.PrimaryPart or cloned:FindFirstChildOfClass("BasePart")
			end
		else
			warn("DisplayService: ReplicatedStorage/Eggs/Egg not found, using fallback ball")
			local part = Instance.new("Part")
			part.Name       = "DisplayCreature"
			part.Shape      = Enum.PartType.Ball
			part.Size       = size
			part.Position   = spawnPos
			part.Anchored   = true
			part.CanCollide = false
			part.Material   = Enum.Material.SmoothPlastic
			part.Color      = tierConfig.Color
			part.Parent     = displayFolder
			rootPart = part
		end
	end

	local light = Instance.new("PointLight")
	light.Brightness = 0.6
	light.Range      = 6
	light.Color      = tierConfig.Color
	light.Parent     = rootPart

	local billboard = Instance.new("BillboardGui")
	billboard.Size           = UDim2.new(0, 120, 0, 28)
	billboard.StudsOffset    = Vector3.new(0, size.Y / 2 + 1, 0)
	billboard.Adornee        = rootPart
	billboard.AlwaysOnTop    = false
	billboard.LightInfluence = 0
	billboard.Parent         = rootPart

	local label = Instance.new("TextLabel")
	label.Size                   = UDim2.new(1, 0, 1, 0)
	label.BackgroundTransparency = 1
	label.Text                   = tierConfig.DisplayName or tier
	label.TextColor3             = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.TextScaled             = true
	label.Font                   = Enum.Font.GothamBold
	label.Parent                 = billboard

	return rootPart
end

-- ────────────────────────────────────────────────────────────
-- Carry system
-- ────────────────────────────────────────────────────────────

function DisplayService:IsCarrying(player: Player): boolean
	return carrySlots[player] ~= nil
end

function DisplayService:GetCarriedData(player: Player)
	return carrySlots[player]
end

-- Put stolen creature above the attacker's head
function DisplayService:StartCarrying(player: Player, data: table)
	self:StopCarrying(player) -- clear any leftover

	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart then return end

	local tierConfig = CreatureConfig.Tiers[data.Tier]
	local size = tierConfig.Size * 0.85
	local spawnCFrame = rootPart.CFrame * CFrame.new(0, 3.5 + size.Y / 2, 0)

	local model    -- the Instance parented to Workspace
	local weldPart -- the BasePart to weld to rootPart

	if data.Tier == CreatureTier.Egg then
		-- Egg: clone từ ReplicatedStorage/Eggs/Egg
		local eggsFolder = ReplicatedStorage:FindFirstChild("Eggs")
		local eggTemplate = eggsFolder and eggsFolder:FindFirstChild("Egg")
		if eggTemplate then
			local cloned = eggTemplate:Clone()
			cloned.Name = "CarriedCreature"
			local function unanchor(p: BasePart)
				p.CanCollide = false
				p.Anchored   = false
			end
			if cloned:IsA("BasePart") then
				unanchor(cloned)
				cloned.Size   = size
				cloned.CFrame = spawnCFrame
				cloned.Parent = Workspace
				model    = cloned
				weldPart = cloned
			else
				if not cloned.PrimaryPart then
					cloned.PrimaryPart = cloned:FindFirstChildOfClass("BasePart")
				end
				for _, p in cloned:GetDescendants() do
					if p:IsA("BasePart") then unanchor(p) end
				end
				if cloned.PrimaryPart then unanchor(cloned.PrimaryPart) end
				cloned:PivotTo(spawnCFrame)
				cloned.Parent = Workspace
				model    = cloned
				weldPart = cloned.PrimaryPart
			end
		else
			warn("DisplayService: ReplicatedStorage/Eggs/Egg not found, using fallback ball")
			local part = Instance.new("Part")
			part.Name        = "CarriedCreature"
			part.Shape       = Enum.PartType.Ball
			part.Size        = size
			part.CFrame      = spawnCFrame
			part.Color       = tierConfig.Color
			part.Material    = Enum.Material.SmoothPlastic
			part.CanCollide  = false
			part.Parent      = Workspace
			model    = part
			weldPart = part
		end
	else
		-- clone a random model from ReplicatedStorage/Creatures/[tier]
		local creaturesRoot = ReplicatedStorage:FindFirstChild("Creatures")
		local folder = creaturesRoot and creaturesRoot:FindFirstChild(data.Tier)
		local children = folder and folder:GetChildren()

		if not children or #children == 0 then
			-- Fallback to ball if folder missing
			local part = Instance.new("Part")
			part.Name       = "CarriedCreature"
			part.Shape      = Enum.PartType.Ball
			part.Size       = size
			part.CFrame     = spawnCFrame
			part.Color      = tierConfig.Color
			part.Material   = Enum.Material.SmoothPlastic
			part.CanCollide = false
			part.Parent     = Workspace
			model    = part
			weldPart = part
		else
			local template = (data.ModelName and data.ModelName ~= "")
				and folder:FindFirstChild(data.ModelName)
				or children[math.random(1, #children)]
			local cloned = template:Clone()
			cloned.Name = "CarriedCreature"

			-- Disable collision & physics on all parts so it floats with the weld
			local function unanchor(p: BasePart)
				p.CanCollide = false
				p.Anchored   = false
			end
			if cloned:IsA("BasePart") then
				unanchor(cloned)
			end
			for _, p in cloned:GetDescendants() do
				if p:IsA("BasePart") then unanchor(p) end
			end

			if cloned:IsA("BasePart") then
				cloned.CFrame  = spawnCFrame
				cloned.Parent  = Workspace
				weldPart = cloned
			else
				if not cloned.PrimaryPart then
					cloned.PrimaryPart = cloned:FindFirstChildOfClass("BasePart")
				end
				cloned:PivotTo(spawnCFrame)
				cloned.Parent = Workspace
				weldPart = cloned.PrimaryPart
			end
			model = cloned
		end
	end

	-- Weld to root so model follows player
	local weld = Instance.new("WeldConstraint")
	weld.Part0  = rootPart
	weld.Part1  = weldPart
	weld.Parent = weldPart

	local light = Instance.new("PointLight")
	light.Brightness = 0.8
	light.Range      = 8
	light.Color      = tierConfig.Color
	light.Parent     = weldPart

	carrySlots[player] = {
		Tier          = data.Tier,
		Value         = data.Value,
		DNABonus      = data.DNABonus,
		TierStartTime = data.TierStartTime,
		ModelName     = data.ModelName or "",
		Model         = model,
	}

	self.Client.CarryStarted:Fire(player, data.Tier)
end

-- Remove carry visual and clear state (data is lost)
function DisplayService:StopCarrying(player: Player)
	local slot = carrySlots[player]
	if not slot then return end
	if slot.RotationConn then slot.RotationConn:Disconnect() end
	if slot.Model and slot.Model.Parent then
		slot.Model:Destroy()
	end
	carrySlots[player] = nil
	self.Client.CarryStopped:Fire(player)
end

-- Place carried creature onto a display pad (owner only)
function DisplayService:PlaceCarriedCreature(player: Player, plotModel: Model, padIndex: number)
	if not self:IsCarrying(player) then return end

	local PlotService = Knit.GetService("PlotService")
	if PlotService:GetPlotOwner(plotModel) ~= player then return end

	local slots = getSlots(player)
	if slots[padIndex] then return end -- pad occupied

	-- Enforce display limit (respects Extra Slots gamepass)
	local ShopService = Knit.GetService("ShopService")
	if countDisplayed(player) >= ShopService:GetMaxDisplaySlots(player) then
		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "DisplayFull", { Max = ShopService:GetMaxDisplaySlots(player) })
		return
	end

	local pad = getSpawnPad(plotModel, padIndex)
	if not pad then return end

	local carried = carrySlots[player]

	-- Stop carrying (destroys carry model)
	self:StopCarrying(player)

	-- Place on pad
	local padModel = makePadModel(carried.Tier, pad, carried.ModelName)
	slots[padIndex] = {
		Tier          = carried.Tier,
		Value         = carried.Value,
		DNABonus      = carried.DNABonus,
		TierStartTime = carried.TierStartTime,
		ModelName     = carried.ModelName or "",
		Model         = padModel,
		RotationConn  = startPadRotation(padModel),
	}

	setPromptOccupied(pad, true)
	updateCollectGUI(plotModel, padIndex, slots[padIndex])

	for _, p in Players:GetPlayers() do
		self.Client.DisplayPlaced:Fire(p, player.UserId, padIndex, {
			Tier  = carried.Tier,
			Value = carried.Value,
		})
	end
end

-- ────────────────────────────────────────────────────────────
-- Display pad actions
-- ────────────────────────────────────────────────────────────

-- Owner places active creature onto an empty pad
function DisplayService:PlaceCreature(player: Player, plotModel: Model, padIndex: number)
	local PlotService     = Knit.GetService("PlotService")
	local CreatureService = Knit.GetService("CreatureService")

	if PlotService:GetPlotOwner(plotModel) ~= player then return end

	local slots = getSlots(player)
	if slots[padIndex] then return end -- pad occupied; use SellDisplayCreature instead

	if not CreatureService:HasCreature(player) then return end

	-- Enforce display limit (respects Extra Slots gamepass)
	local ShopService = Knit.GetService("ShopService")
	if countDisplayed(player) >= ShopService:GetMaxDisplaySlots(player) then
		local NotificationService = Knit.GetService("NotificationService")
		NotificationService:Notify(player, "DisplayFull", { Max = ShopService:GetMaxDisplaySlots(player) })
		return
	end

	local pad = getSpawnPad(plotModel, padIndex)
	if not pad then return end

	local creature = CreatureService:GetCreature(player)
	local padModel = makePadModel(creature.Tier, pad, creature.ModelName)
	local data = {
		Tier          = creature.Tier,
		Value         = creature.Value,
		DNABonus      = creature.DNABonus,
		TierStartTime = creature.TierStartTime,
		ModelName     = creature.ModelName or "",
		Model         = padModel,
		RotationConn  = startPadRotation(padModel),
	}
	slots[padIndex] = data

	CreatureService:RemoveCreature(player)
	setPromptOccupied(pad, true)
	updateCollectGUI(plotModel, padIndex, data)

	for _, p in Players:GetPlayers() do
		self.Client.DisplayPlaced:Fire(p, player.UserId, padIndex, {
			Tier  = data.Tier,
			Value = data.Value,
		})
	end
end

-- Owner removes a displayed creature from the pad (no sell reward)
function DisplayService:SellDisplayCreature(owner: Player, plotModel: Model, padIndex: number)
	local PlotService = Knit.GetService("PlotService")
	if PlotService:GetPlotOwner(plotModel) ~= owner then return end

	local slots = getSlots(owner)
	local slot = slots[padIndex]
	if not slot then return end

	if slot.RotationConn then slot.RotationConn:Disconnect() end
	if slot.Model and slot.Model.Parent then
		slot.Model:Destroy()
	end
	slots[padIndex] = nil

	local pad = getSpawnPad(plotModel, padIndex)
	if pad then setPromptOccupied(pad, false) end
	updateCollectGUI(plotModel, padIndex, nil)

	for _, p in Players:GetPlayers() do
		self.Client.DisplayRemoved:Fire(p, owner.UserId, padIndex)
	end
end

-- Non-owner steals a displayed creature
function DisplayService:StealFromDisplay(attacker: Player, owner: Player, plotModel: Model, padIndex: number)
	if not owner or attacker == owner then return end

	local CreatureService = Knit.GetService("CreatureService")
	if CreatureService:HasCreature(attacker) then return end
	if self:IsCarrying(attacker) then return end

	local StealService = Knit.GetService("StealService")
	if StealService:IsImmune(owner) then return end

	local slots = getSlots(owner)
	local slot = slots[padIndex]
	if not slot then return end

	if slot.RotationConn then slot.RotationConn:Disconnect() end
	if slot.Model and slot.Model.Parent then
		slot.Model:Destroy()
	end
	local data = {
		Tier          = slot.Tier,
		Value         = slot.Value,
		DNABonus      = slot.DNABonus,
		TierStartTime = slot.TierStartTime,
		ModelName     = slot.ModelName or "",
	}
	slots[padIndex] = nil

	local pad = getSpawnPad(plotModel, padIndex)
	if pad then setPromptOccupied(pad, false) end
	updateCollectGUI(plotModel, padIndex, nil)

	for _, p in Players:GetPlayers() do
		self.Client.DisplayRemoved:Fire(p, owner.UserId, padIndex)
	end

	-- Stolen from display → carry mode (same as stealing from pedestal)
	self:StartCarrying(attacker, data)

	local DataService = Knit.GetService("DataService")
	DataService:IncrementStat(attacker, "TotalStolen")
	DataService:IncrementStat(owner, "TotalLost")

	local NotificationService = Knit.GetService("NotificationService")
	NotificationService:Notify(attacker, "StealSuccess", { TargetName = owner.DisplayName })
	NotificationService:Notify(owner, "CreatureStolen", { AttackerName = attacker.DisplayName })
end

-- Called by ValueService each tick (0.5x rate)
function DisplayService:AddValue(player: Player, padIndex: number, amount: number)
	local slots = getSlots(player)
	if slots[padIndex] then
		slots[padIndex].Value += amount
		local PlotService = Knit.GetService("PlotService")
		local plotModel = PlotService:GetPlotModel(player)
		if plotModel then
			updateCollectGUI(plotModel, padIndex, slots[padIndex])
		end
	end
end

function DisplayService:GetDisplaySlots(player: Player)
	return getSlots(player)
end

function DisplayService:RestoreDisplaySlots(player: Player)
	local DataService = Knit.GetService("DataService")
	local PlotService = Knit.GetService("PlotService")

	local data = DataService:GetData(player)
	if not data or not data.DisplaySlots then return end

	local plotModel = PlotService:GetPlotModel(player)
	if not plotModel then return end

	local slots = getSlots(player)

	for padKey, slotData in data.DisplaySlots do
		local padIndex = tonumber(padKey)
		if not padIndex then continue end
		if slots[padIndex] then continue end -- already occupied

		local pad = getSpawnPad(plotModel, padIndex)
		if not pad then continue end

		local tier = migrateTier(slotData.Tier)
		local padModel = makePadModel(tier, pad, slotData.ModelName)
		slots[padIndex] = {
			Tier          = tier,
			Value         = slotData.Value,
			DNABonus      = slotData.DNABonus,
			TierStartTime = tick() - (slotData.TierElapsed or 0),
			ModelName     = slotData.ModelName or "",
			Model         = padModel,
			RotationConn  = startPadRotation(padModel),
		}

		setPromptOccupied(pad, true)
		updateCollectGUI(plotModel, padIndex, slots[padIndex])

		for _, p in Players:GetPlayers() do
			self.Client.DisplayPlaced:Fire(p, player.UserId, padIndex, {
				Tier  = slotData.Tier,
				Value = slotData.Value,
			})
		end
	end

	-- Clear saved slots so they don't double-restore
	data.DisplaySlots = {}
end

-- ────────────────────────────────────────────────────────────
-- Knit
-- ────────────────────────────────────────────────────────────

function DisplayService:KnitInit()
	displayFolder = Instance.new("Folder")
	displayFolder.Name   = "DisplayCreatures"
	displayFolder.Parent = Workspace
end

function DisplayService:KnitStart()
	local PlotService = Knit.GetService("PlotService")

	local function connectPlot(plotModel: Model)
		if not (plotModel:IsA("Model") or plotModel:IsA("Folder")) then return end
		for padIndex = 1, 4 do
			local pad = getSpawnPad(plotModel, padIndex)
			if not pad then continue end
			local prompt = pad:FindFirstChildWhichIsA("ProximityPrompt")
			if not prompt then continue end

			prompt.Triggered:Connect(function(triggerPlayer)
				local plotOwner = PlotService:GetPlotOwner(plotModel)
				if triggerPlayer == plotOwner then
					local padOccupied = getSlots(plotOwner)[padIndex] ~= nil
					if padOccupied then
						-- Pad has creature → sell
						self:SellDisplayCreature(plotOwner, plotModel, padIndex)
					elseif self:IsCarrying(triggerPlayer) then
						-- Pad empty + carrying stolen creature → place onto pad
						self:PlaceCarriedCreature(triggerPlayer, plotModel, padIndex)
					else
						-- Pad empty + not carrying → place active creature from pedestal
						self:PlaceCreature(triggerPlayer, plotModel, padIndex)
					end
				else
					self:StealFromDisplay(triggerPlayer, plotOwner, plotModel, padIndex)
				end
			end)

			-- CollectButton: chạm vào Touch để thu tiền tích lũy
			local slotFolder = plotModel:FindFirstChild("Slot" .. padIndex, true)
			local collectTouch = slotFolder
				and slotFolder:FindFirstChild("CollectButton")
				and slotFolder:FindFirstChild("CollectButton"):FindFirstChild("Touch")

			if collectTouch then
				collectTouch.Touched:Connect(function(hit)
					local character = hit.Parent
					local player = Players:GetPlayerFromCharacter(character)
					if not player then return end
					if collectDebounce[player] then return end

					local owner = PlotService:GetPlotOwner(plotModel)
					if player ~= owner then return end

					local slots = getSlots(player)
					local slotData = slots[padIndex]
					if not slotData or slotData.Value < 1 then return end

					collectDebounce[player] = true

					local amount = math.floor(slotData.Value)
					slotData.Value = 0
					updateCollectGUI(plotModel, padIndex, slotData)

					local DataService = Knit.GetService("DataService")
					DataService:AddCoins(player, amount)

					task.delay(1.5, function()
						collectDebounce[player] = nil
					end)
				end)
			end
		end
	end

	local plotsFolder = Workspace:WaitForChild("Maps"):WaitForChild("Plots", 10)
	if plotsFolder then
		for _, child in plotsFolder:GetChildren() do
			connectPlot(child)
		end
		plotsFolder.ChildAdded:Connect(connectPlot)
	end

	Players.PlayerRemoving:Connect(function(player)
		-- Destroy carry visual (data lost on disconnect)
		self:StopCarrying(player)
		-- Destroy display models
		local slots = getSlots(player)
		for _, slot in slots do
			if slot.Model and slot.Model.Parent then
				slot.Model:Destroy()
			end
		end
		displaySlots[player] = nil
		collectDebounce[player] = nil
	end)

	-- Drop carry if character dies/respawns
	Players.PlayerAdded:Connect(function(player)
		player.CharacterRemoving:Connect(function()
			self:StopCarrying(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterRemoving:Connect(function()
			self:StopCarrying(player)
		end)
	end
end

return DisplayService
