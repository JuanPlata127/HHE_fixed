local Players = game:GetService("Players")
local Tool = script.Parent

local GravityAccelerationConstant = 9.81 * 20
local PercentGravity = 0.25

local function WaitForChild(Parent, Name, TimeLimit)
	assert(Parent ~= nil, "Parent is nil")
	assert(type(Name) == "string", "Name is not a string.")

	local Child = Parent:FindFirstChild(Name)
	local StartTime = tick()
	local Warned = false

	while not Child and Parent do
		wait(0)
		Child = Parent:FindFirstChild(Name)
		if not Warned and StartTime + (TimeLimit or 5) <= tick() then
			Warned = true
			warn("Infinite yield possible for WaitForChild(" .. Parent:GetFullName() .. ", " .. Name .. ")")
			if TimeLimit then
				return Parent:FindFirstChild(Name)
			end
		end
	end

	if not Parent then
		warn("Parent became nil.")
	end

	return Child
end

local function CallOnChildren(Instance, FunctionToCall)
	FunctionToCall(Instance)

	for _, Child in next, Instance:GetChildren() do
		CallOnChildren(Child, FunctionToCall)
	end
end

local function GetBricks(StartInstance)
	local List = {}

	CallOnChildren(StartInstance, function(Item)
		if Item:IsA("BasePart") then
			List[#List+1] = Item
		end
	end)

	return List
end

local MakeMaid do
	local index = {
		GiveTask = function(self, task)
			local n = #self.Tasks+1
			self.Tasks[n] = task
			return n
		end,
		DoCleaning = function(self)
			local tasks = self.Tasks
			for name,task in pairs(tasks) do
				if type(task) == 'function' then
					task()
				else
					task:disconnect()
				end
				tasks[name] = nil
			end
		end,
	}

	local mt = {
		__index = function(self, k)
			if index[k] then
				return index[k]
			else
				return self.Tasks[k]
			end
		end,
		__newindex = function(self, k, v)
			local tasks = self.Tasks
			if v == nil then
				if type(tasks[k]) ~= 'function' and tasks[k] then
					tasks[k]:disconnect()
				end
			elseif tasks[k] then
				self[k] = nil
			end
			tasks[k] = v
		end,
	}

	function MakeMaid()
		return setmetatable({Tasks={},Instances={}},mt)
	end
end

local function GetCharacter(Descendant)
	local Charater = Descendant
	local Player = Players:GetPlayerFromCharacter(Charater)

	while not Player do
		if Charater.Parent then
			Charater = Charater.Parent
			Player = Players:GetPlayerFromCharacter(Charater)
		else
			return nil
		end
	end

	return Charater, Player
end

local AntiGravityForce = Instance.new("BodyForce")
AntiGravityForce.Name = "GravityCoilEffect"
AntiGravityForce.Archivable = false

local Handle = WaitForChild(Tool, "Handle")
local CoilSound = WaitForChild(Handle, "CoilSound")
local GravityMaid = MakeMaid()

local function UpdateGravityEffect(Character)
	local Bricks
	if Character:IsDescendantOf(game) and Character:FindFirstChild("HumanoidRootPart") and Character.HumanoidRootPart:IsA("BasePart") then
		local BasePart = Character.HumanoidRootPart
		Bricks = BasePart:GetConnectedParts(true)
	else
		warn("[UpdateGravityEffect] - Character failed to have a HumanoidRootPart or something")
		Bricks = GetBricks(Character)
	end

	local TotalMass = 0

	for _, Part in pairs(Bricks) do
		TotalMass = TotalMass + Part:GetMass()
	end

	local ForceOnCharacter = GravityAccelerationConstant * TotalMass
	local CounteringForceMagnitude = (1 - 0.25) * ForceOnCharacter

	AntiGravityForce.force = Vector3.new(0, CounteringForceMagnitude, 0)
end

Tool.Equipped:connect(function()
	local Character, Player = GetCharacter(Tool)

	if Character then
		GravityMaid.DescendantAddedConnection = Character.DescendantAdded:connect(function()
			UpdateGravityEffect(Character)
		end)

		GravityMaid.DecendantRemovingConnection = Character.DescendantRemoving:connect(function()
			UpdateGravityEffect(Character)
		end)

		UpdateGravityEffect(Character)
		AntiGravityForce.Parent = Handle
	else
		warn("[GravityCoil] - Somehow inexplicity failed to retrieve character")
	end
end)

Tool.Unequipped:connect(function()
	AntiGravityForce.Parent = nil
	GravityMaid:DoCleaning()
end)