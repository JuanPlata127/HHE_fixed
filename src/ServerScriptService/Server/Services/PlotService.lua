local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)
local GameConfig = require(game:GetService("ReplicatedStorage").Shared.Config.GameConfig)
local Trove = require(game:GetService("ReplicatedStorage").Packages.trove)

local PlotService = Knit.CreateService({
	Name = "PlotService",
	Client = {
		PlotAssigned = Knit.CreateSignal(),
	},
})

local plots = {}
local plotAssignments = {}
local plotOwners = {}
local plotsFolder = nil

function PlotService:KnitInit()
	-- Use existing Maps/Plots folder from Workspace if already built in Studio
	local mapsFolder = Workspace:FindFirstChild("Maps")
	if not mapsFolder then
		mapsFolder = Instance.new("Folder")
		mapsFolder.Name = "Maps"
		mapsFolder.Parent = Workspace
	end
	plotsFolder = mapsFolder:FindFirstChild("Plots")
	if not plotsFolder then
		plotsFolder = Instance.new("Folder")
		plotsFolder.Name = "Plots"
		plotsFolder.Parent = mapsFolder
	end

	self:_createPlots()
end

function PlotService:KnitStart()
	Players.PlayerAdded:Connect(function(player)
		self:_assignPlot(player)
	end)

	Players.PlayerRemoving:Connect(function(player)
		self:_freePlot(player)
	end)

	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:_assignPlot(player)
		end)
	end
end

function PlotService:_createPlots()
	local maxPlots = GameConfig.MaxPlots
	local radius = GameConfig.PlotCircleRadius
	local plotSize = GameConfig.PlotSize

	for i = 1, maxPlots do
		local angle = (i - 1) * (2 * math.pi / maxPlots)
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius

		-- If plot already exists in workspace (built in Studio), register and skip creation
		local existing = plotsFolder:FindFirstChild("Plot" .. i)
		if existing then
			local anchor = existing:FindFirstChild("Pedestal")
				or existing:FindFirstChild("Base")
				or existing:FindFirstChildWhichIsA("BasePart", true)
			local plotPos = anchor
				and Vector3.new(anchor.Position.X, 0, anchor.Position.Z)
				or Vector3.new(x, 0, z)
			table.insert(plots, {
				Model = existing,
				Index = i,
				Position = plotPos,
				Owner = nil,
			})
			self:_setupStealBase(existing)
			self:_setupShieldPad(existing)
			continue
		end

		local plotModel = Instance.new("Model")
		plotModel.Name = "Plot" .. i

		-- Base platform
		local base = Instance.new("Part")
		base.Name = "Base"
		base.Size = Vector3.new(plotSize, 1, plotSize)
		base.Position = Vector3.new(x, 0.5, z)
		base.Anchored = true
		base.Material = Enum.Material.SmoothPlastic
		base.Color = Color3.fromRGB(80, 160, 80)
		base.Parent = plotModel

		-- Pedestal (đế vuông cobblestone nâu đất)
		local pedestal = Instance.new("Part")
		pedestal.Name = "Pedestal"
		pedestal.Size = Vector3.new(6, 2.4, 6)
		pedestal.Position = Vector3.new(x, 2, z)
		pedestal.Anchored = true
		pedestal.Material = Enum.Material.Cobblestone
		pedestal.Color = Color3.fromRGB(101, 67, 33)
		pedestal.Parent = plotModel

		-- Action Pad (circular button in front of pedestal - step on to Hatch / Evolve)
		local actionPad = Instance.new("Part")
		actionPad.Name = "ActionPad"
		actionPad.Shape = Enum.PartType.Cylinder
		-- Rotate 90 degrees around Z so flat faces point up/down
		actionPad.CFrame = CFrame.new(x, 1.2, z - 7) * CFrame.Angles(0, 0, math.pi / 2)
		actionPad.Size = Vector3.new(0.4, 4, 4)
		actionPad.Anchored = true
		actionPad.CanCollide = true
		actionPad.Material = Enum.Material.Neon
		actionPad.Color = Color3.fromRGB(255, 200, 50)
		actionPad.Parent = plotModel

		local highlight = Instance.new("Highlight")
		highlight.Adornee = actionPad
		highlight.FillColor = Color3.fromRGB(255, 220, 30)
		highlight.FillTransparency = 0.6
		highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.OutlineTransparency = 0
		highlight.Parent = actionPad

		local arrowGui = Instance.new("BillboardGui")
		arrowGui.Name = "TutorialArrowGui"
		arrowGui.Size = UDim2.new(0, 70, 0, 90)
		arrowGui.StudsOffset = Vector3.new(0, 4.16, 0)
		arrowGui.AlwaysOnTop = false
		arrowGui.Parent = actionPad

		local arrowLabel = Instance.new("TextLabel")
		arrowLabel.Name = "ArrowLabel"
		arrowLabel.Size = UDim2.new(1, 0, 1, 0)
		arrowLabel.BackgroundTransparency = 1
		arrowLabel.Text = "▼"
		arrowLabel.TextScaled = true
		arrowLabel.TextTransparency = 0.5
		arrowLabel.TextColor3 = Color3.fromRGB(0, 0, 0)
		arrowLabel.Font = Enum.Font.GothamBold
		arrowLabel.Parent = arrowGui

		-- ProximityPrompt for hatch / evolve (raised 4 studs via Attachment)
		local actionAttach = Instance.new("Attachment")
		actionAttach.Name = "ActionPromptAttach"
		actionAttach.Position = Vector3.new(4, 0, 0)
		actionAttach.Parent = actionPad

		local actionPrompt = Instance.new("ProximityPrompt")
		actionPrompt.Name = "ActionPrompt"
		actionPrompt.ActionText = "Hatch Egg"
		actionPrompt.ObjectText = ""
		actionPrompt.KeyboardKeyCode = Enum.KeyCode.E
		actionPrompt.HoldDuration = 0
		actionPrompt.MaxActivationDistance = 10
		actionPrompt.RequiresLineOfSight = false
		actionPrompt.Parent = actionAttach

		-- Spawn point on plot (disabled until assigned)
		local spawnPt = Instance.new("SpawnLocation")
		spawnPt.Name = "SpawnPoint"
		spawnPt.Size = Vector3.new(4, 1, 4)
		spawnPt.Position = Vector3.new(x + 5, 1.5, z + 5)
		spawnPt.Anchored = true
		spawnPt.Transparency = 1
		spawnPt.CanCollide = false
		spawnPt.Enabled = false
		spawnPt.Neutral = false
		spawnPt.Parent = plotModel

		-- Owner sign (biển tên ở rìa trước plot)
		-- Sign post
		local signPost = Instance.new("Part")
		signPost.Name = "SignPost"
		signPost.Size = Vector3.new(0.4, 4, 0.4)
		signPost.Position = Vector3.new(x, 3, z - plotSize / 2 + 0.5)
		signPost.Anchored = true
		signPost.Material = Enum.Material.Wood
		signPost.Color = Color3.fromRGB(120, 80, 40)
		signPost.Parent = plotModel

		-- Sign board
		local signBoard = Instance.new("Part")
		signBoard.Name = "SignBoard"
		signBoard.Size = Vector3.new(6, 2.5, 0.3)
		signBoard.Position = Vector3.new(x, 5.5, z - plotSize / 2 + 0.5)
		signBoard.Anchored = true
		signBoard.Material = Enum.Material.Wood
		signBoard.Color = Color3.fromRGB(90, 60, 30)
		signBoard.Parent = plotModel

		-- SurfaceGui on front face
		local surfaceGui = Instance.new("SurfaceGui")
		surfaceGui.Name = "OwnerLabel"
		surfaceGui.Face = Enum.NormalId.Front
		surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surfaceGui.PixelsPerStud = 50
		surfaceGui.Parent = signBoard

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.new(1, 0, 1, 0)
		label.BackgroundTransparency = 1
		label.TextColor3 = Color3.fromRGB(255, 230, 150)
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.Text = "Empty Plot"
		label.Parent = surfaceGui

		-- SurfaceGui on back face too
		local surfaceGuiBack = Instance.new("SurfaceGui")
		surfaceGuiBack.Name = "OwnerLabelBack"
		surfaceGuiBack.Face = Enum.NormalId.Back
		surfaceGuiBack.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		surfaceGuiBack.PixelsPerStud = 50
		surfaceGuiBack.Parent = signBoard

		local labelBack = Instance.new("TextLabel")
		labelBack.Name = "Label"
		labelBack.Size = UDim2.new(1, 0, 1, 0)
		labelBack.BackgroundTransparency = 1
		labelBack.TextColor3 = Color3.fromRGB(255, 230, 150)
		labelBack.TextScaled = true
		labelBack.Font = Enum.Font.GothamBold
		labelBack.Text = "Empty Plot"
		labelBack.Parent = surfaceGuiBack

		plotModel.PrimaryPart = base
		plotModel.Parent = plotsFolder

		table.insert(plots, {
			Model = plotModel,
			Index = i,
			Position = Vector3.new(x, 0, z),
			Owner = nil,
		})

		self:_setupStealBase(plotModel)
		self:_setupShieldPad(plotModel)
	end
end

-- 4 display pads evenly spread (inside StealBase if present, else relative to plot Base/Pedestal)
function PlotService:_setupStealBase(plotModel: Model)
	local stealBase = plotModel:FindFirstChild("StealBase")

	-- New structure: DisplayPads model already built in Studio — no work needed here.
	-- DisplayService uses recursive FindFirstChild to locate them.
	if not stealBase and plotModel:FindFirstChild("DisplayPads") then
		return
	end

	local baseX, baseZ, topY
	local padParent: Instance

	if stealBase then
		topY   = stealBase.Position.Y + stealBase.Size.Y / 2
		baseX  = stealBase.Position.X
		baseZ  = stealBase.Position.Z
		padParent = plotModel
	else
		-- Fallback for procedurally-generated plots: position pads around the Base
		local anchor = plotModel:FindFirstChild("Base") or plotModel:FindFirstChild("Pedestal")
		if not anchor then return end
		topY   = anchor.Position.Y + anchor.Size.Y / 2
		baseX  = anchor.Position.X
		baseZ  = anchor.Position.Z

		local dpModel = Instance.new("Model")
		dpModel.Name   = "DisplayPads"
		dpModel.Parent = plotModel
		padParent      = dpModel
	end

	-- 2×2 grid offsets relative to base center (X, Z)
	local offsets = {
		Vector3.new(-7.5, 0, -7.5),
		Vector3.new(-7.5, 0,  7.5),
		Vector3.new( 7.5, 0, -7.5),
		Vector3.new( 7.5, 0,  7.5),
	}

	for i, offset in ipairs(offsets) do
		-- Skip if already built (search recursively for new nested structure)
		if plotModel:FindFirstChild("Slot" .. i, true) then
			continue
		end

		local slotFolder = Instance.new("Folder")
		slotFolder.Name   = "Slot" .. i
		slotFolder.Parent = padParent

		local pad = Instance.new("Part")
		pad.Name     = "Spawn"
		pad.Size     = Vector3.new(6, 2.4, 6)
		pad.Position = Vector3.new(
			baseX + offset.X,
			topY + 1.2,
			baseZ + offset.Z
		)
		pad.Anchored  = true
		pad.Material  = Enum.Material.Cobblestone
		pad.Color     = Color3.fromRGB(101, 67, 33)
		pad.Parent    = slotFolder

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText             = "Display"
		prompt.ObjectText             = "Stolen Creature"
		prompt.HoldDuration           = 0.5
		prompt.MaxActivationDistance  = 9.6
		prompt.RequiresLineOfSight    = false
		prompt.KeyboardKeyCode        = Enum.KeyCode.E
		prompt.Parent                 = pad
	end
end

function PlotService:_setupShieldPad(plotModel: Model)
	local shieldPad = plotModel:FindFirstChild("ShieldPad")
	if not shieldPad then return end

	-- Hide all Shield parts by default (no collision)
	local shieldsFolder = plotModel:FindFirstChild("Shields")
	if shieldsFolder then
		for _, part in shieldsFolder:GetChildren() do
			if part:IsA("BasePart") then
				part.Transparency = 1
				part.CanCollide = false
			end
		end
	end

	-- Add ProximityPrompt if not already present (Studio pre-built plots may already have one)
	local shieldPrompt = shieldPad:FindFirstChild("ShieldPrompt")
	if not shieldPrompt then
		local shieldAttach = Instance.new("Attachment")
		shieldAttach.Name = "ShieldPromptAttach"
		shieldAttach.Position = Vector3.new(4, 0, 0)
		shieldAttach.Parent = shieldPad

		shieldPrompt = Instance.new("ProximityPrompt")
		shieldPrompt.Name = "ShieldPrompt"
		shieldPrompt.ActionText = "Buy Shield"
		shieldPrompt.ObjectText = "💰 " .. GameConfig.ShieldPrice
		shieldPrompt.KeyboardKeyCode = Enum.KeyCode.E
		shieldPrompt.HoldDuration = 0
		shieldPrompt.MaxActivationDistance = 10
		shieldPrompt.RequiresLineOfSight = false
		shieldPrompt.Parent = shieldAttach
	end

	shieldPrompt.Triggered:Connect(function(player)
		if player ~= self:GetPlotOwner(plotModel) then return end
		local DefenseService = Knit.GetService("DefenseService")
		DefenseService:BuyShields(player, plotModel)
	end)

end

function PlotService:_assignPlot(player: Player)
	for _, plot in plots do
		if plot.Owner == nil then
			plot.Owner = player
			plotAssignments[player] = plot
			plotOwners[plot.Model] = player

			-- Update sign labels
			self:_updateSignText(plot.Model, player.DisplayName)

			local spawnPt = plot.Model:FindFirstChild("SpawnPoint")

			-- Teleport on every character load (first spawn + respawn)
			player.CharacterAdded:Connect(function(character)
				local rootPart = character:WaitForChild("HumanoidRootPart", 5)
				if rootPart and spawnPt then
					task.wait(0.1)
					rootPart.CFrame = spawnPt.CFrame + Vector3.new(0, 3, 0)
				end
			end)

			-- Teleport immediately if character already exists
			if player.Character then
				self:_teleportToPlot(player, plot)
			end

			self.Client.PlotAssigned:Fire(player, plot.Index, plot.Position)

			-- Restore saved creature + display pads once data is loaded
			task.spawn(function()
				local DataService = Knit.GetService("DataService")
				local waited = 0
				while not DataService:IsLoaded(player) and player.Parent do
					task.wait(0.25)
					waited += 0.25
					if waited > 15 then return end
				end
				if not player.Parent then return end

				local CreatureService = Knit.GetService("CreatureService")
				local DisplayService  = Knit.GetService("DisplayService")
				CreatureService:RestoreCreature(player)
				DisplayService:RestoreDisplaySlots(player)
			end)

			return
		end
	end

	player:Kick("Server is full. No available plots.")
end

function PlotService:_teleportToPlot(player: Player, plot)
	local character = player.Character
	if not character then return end

	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not rootPart then
		rootPart = character:WaitForChild("HumanoidRootPart", 10)
	end
	if not rootPart then return end

	local spawnPt = plot.Model:FindFirstChild("SpawnPoint")
	if spawnPt then
		rootPart.CFrame = spawnPt.CFrame + Vector3.new(0, 3, 0)
	else
		rootPart.CFrame = CFrame.new(plot.Position + Vector3.new(0, 5, 0))
	end
end

function PlotService:_freePlot(player: Player)
	local plot = plotAssignments[player]
	if plot then
		-- Reset all Shields (Q-shield + ShieldPad) so freed plot is clean
		local shieldsFolder = plot.Model:FindFirstChild("Shields")
		if shieldsFolder then
			for _, part in shieldsFolder:GetChildren() do
				if part:IsA("BasePart") then
					part.Transparency = 1
					part.CanCollide = false
				end
			end
		end

		-- Reset ShieldPad prompt
		local shieldPad = plot.Model:FindFirstChild("ShieldPad")
		if shieldPad then
			local prompt = shieldPad:FindFirstChild("ShieldPrompt", true)
			if prompt then
				prompt.ActionText = "Buy Shield"
				prompt.Enabled = true
			end
		end

		plot.Owner = nil
		plotAssignments[player] = nil
		plotOwners[plot.Model] = nil

		self:_updateSignText(plot.Model, "Empty Plot")

		local spawnPt = plot.Model:FindFirstChild("SpawnPoint")
		if spawnPt then
			local prompt = spawnPt:FindFirstChildWhichIsA("ProximityPrompt")
			if prompt then prompt.Enabled = false end
		end
	end
end

function PlotService:_updateSignText(plotModel: Model, text: string)
	local signBoard = plotModel:FindFirstChild("SignBoard", true)
	if not signBoard then
		return
	end
	local front = signBoard:FindFirstChild("OwnerLabel")
	if front then
		local label = front:FindFirstChild("Label")
		if label then
			label.Text = text
		end
	end
	local back = signBoard:FindFirstChild("OwnerLabelBack")
	if back then
		local label = back:FindFirstChild("Label")
		if label then
			label.Text = text
		end
	end
end

function PlotService:GetPlayerPlot(player: Player)
	return plotAssignments[player]
end

function PlotService:GetPlotOwner(plotModel: Model): Player?
	return plotOwners[plotModel]
end

function PlotService:GetPlotPosition(player: Player): Vector3?
	local plot = plotAssignments[player]
	if plot then
		return plot.Position
	end
	return nil
end

function PlotService:GetPlotModel(player: Player): Model?
	local plot = plotAssignments[player]
	if plot then
		return plot.Model
	end
	return nil
end

function PlotService:GetAllPlots()
	return plots
end

return PlotService
