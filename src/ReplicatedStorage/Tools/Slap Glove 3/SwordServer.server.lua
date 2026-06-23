local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

local tool = script.Parent
local handle = tool:WaitForChild("Handle")
local playSwingFX = tool:WaitForChild("PlaySwingFX")

local RAGDOLL_DURATION = 3
local SWING_COOLDOWN = 0.8 
local HIT_DELAY = 0.1
local HITBOX_SIZE = Vector3.new(5, 5, 5) 
local KNOCKBACK_FORCE = 90
local UPWARD_FORCE = 40

local isSwinging = false

local function SetupToolPhysics()
	for _, part in ipairs(tool:GetDescendants()) do
		if part:IsA("BasePart") then
			if part ~= handle then
				local weld = part:FindFirstChild("ToolWeld")
				if not weld then
					weld = Instance.new("WeldConstraint")
					weld.Name = "ToolWeld"
					weld.Part0 = handle
					weld.Part1 = part
					weld.Parent = part
				end
				part.Anchored = false 
			end

			part.Massless = true
			part.CanCollide = false
			part.CanQuery = false 
			part.CanTouch = false 
		end
	end
end

SetupToolPhysics()

local function checkAndDropStolenItems(victimPlayer: Player, character: Model)
	local itemsToDrop = {}

	local equipped = character:FindFirstChildWhichIsA("Tool")
	if equipped and equipped:GetAttribute("IsTemporary") == true then
		table.insert(itemsToDrop, equipped)
	end

	local backpack = victimPlayer:FindFirstChild("Backpack")
	if backpack then
		for _, invTool in ipairs(backpack:GetChildren()) do
			if invTool:IsA("Tool") and invTool:GetAttribute("IsTemporary") == true then
				table.insert(itemsToDrop, invTool)
			end
		end
	end

	for _, stolenTool in ipairs(itemsToDrop) do
		stolenTool:Destroy()
	end

	if #itemsToDrop > 0 then
		local notif = ReplicatedStorage.Events:FindFirstChild("ShowNotification")
		if notif then notif:FireClient(victimPlayer, "You dropped stolen items!", "Error") end
	end
end

local function performSlap()
	local attackerChar = tool.Parent
	local attackerRoot = attackerChar:FindFirstChild("HumanoidRootPart")
	if not attackerRoot then return end

	local hitboxCFrame = attackerRoot.CFrame * CFrame.new(0, 0, -3) 

	local overlapParams = OverlapParams.new()
	overlapParams.FilterDescendantsInstances = {attackerChar, tool} 
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude

	local parts = workspace:GetPartBoundsInBox(hitboxCFrame, HITBOX_SIZE, overlapParams)
	local hitHumanoids = {} 

	for _, part in ipairs(parts) do
		local victimChar = part.Parent
		if victimChar and victimChar:IsA("Model") and victimChar ~= attackerChar then
			local victimHum = victimChar:FindFirstChild("Humanoid")
			local victimRoot = victimChar:FindFirstChild("HumanoidRootPart")

			if victimHum and victimRoot and victimHum.Health > 0 and not hitHumanoids[victimHum] then
				hitHumanoids[victimHum] = true 

				local victimPlayer = Players:GetPlayerFromCharacter(victimChar)

				if victimPlayer then
					checkAndDropStolenItems(victimPlayer, victimChar)
				end

				local diff = (victimRoot.Position - attackerRoot.Position)
				local direction = Vector3.new(diff.X, 0, diff.Z).Unit 
				if direction.Magnitude == 0 then direction = attackerRoot.CFrame.LookVector end

				local forceVector = (direction * KNOCKBACK_FORCE) + Vector3.new(0, UPWARD_FORCE, 0)

				victimHum.PlatformStand = true

				victimRoot.AssemblyLinearVelocity = forceVector

				victimRoot.AssemblyAngularVelocity = Vector3.new(
					math.random(-20, 20), 
					math.random(-10, 10), 
					math.random(-20, 20)
				)

				local hitSound = handle:FindFirstChild("HitSound")
				if not hitSound then 
					hitSound = workspace.Sounds:FindFirstChild("Punch") 
				end

				if hitSound then 
					local s = hitSound:Clone()
					s.Parent = victimRoot 
					s:Play()
					Debris:AddItem(s, 1)
				end

				task.delay(RAGDOLL_DURATION, function()
					if victimHum and victimHum.Health > 0 then
						victimHum.PlatformStand = false
						victimHum:ChangeState(Enum.HumanoidStateType.GettingUp)
					end
				end)
			end
		end
	end
end

local function onActivated()
	local character = tool.Parent
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then return end

	if isSwinging then return end
	isSwinging = true

	local player = Players:GetPlayerFromCharacter(character)
	if player then
		playSwingFX:FireClient(player)
	end

	task.wait(HIT_DELAY)
	performSlap()

	task.wait(SWING_COOLDOWN - HIT_DELAY)
	isSwinging = false
end

tool.Equipped:Connect(SetupToolPhysics)
tool.Activated:Connect(onActivated)

tool.Unequipped:Connect(function()
	isSwinging = false
end)