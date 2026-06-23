local Tool = script.Parent
local Handle = Tool:WaitForChild("Handle")

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

local RemovalMonitor = script:WaitForChild("RemovalMonitor")

local CarpetPieces = {
	{MeshId = 223079795, Angle = 160},
	{MeshId = 223079835, Angle = 100},
	{MeshId = 223079888, Angle = 100},
	{MeshId = 223079981, Angle = 160},
}

local CarpetSize = Vector3.new(3, 0.5, 6.5)
local BaseUrl = "http://www.roblox.com/asset/?id="
local Rate = (1 / 10)

local BasePart = Instance.new("Part")
BasePart.Material = Enum.Material.Plastic
BasePart.Shape = Enum.PartType.Block
BasePart.TopSurface = Enum.SurfaceType.Smooth
BasePart.BottomSurface = Enum.SurfaceType.Smooth
BasePart.Size = Vector3.new(0.2, 0.2, 0.2)
BasePart.CanCollide = false
BasePart.Locked = true

local ColorPart = BasePart:Clone()
ColorPart.Name = "ColorPart"
ColorPart.Reflectance = 0.25
ColorPart.Transparency = 0.1
ColorPart.Material = Enum.Material.SmoothPlastic
ColorPart.FrontSurface = Enum.SurfaceType.SmoothNoOutlines
ColorPart.BackSurface = Enum.SurfaceType.SmoothNoOutlines
ColorPart.TopSurface = Enum.SurfaceType.SmoothNoOutlines
ColorPart.BottomSurface = Enum.SurfaceType.SmoothNoOutlines
ColorPart.LeftSurface = Enum.SurfaceType.SmoothNoOutlines
ColorPart.RightSurface = Enum.SurfaceType.SmoothNoOutlines
ColorPart.Size = Vector3.new(1, 1, 1)
ColorPart.Anchored = true
ColorPart.CanCollide = false

local ColorMesh = Instance.new("SpecialMesh")
ColorMesh.Name = "Mesh"
ColorMesh.MeshType = Enum.MeshType.FileMesh
ColorMesh.MeshId = BaseUrl .. "9856898"
ColorMesh.TextureId = BaseUrl .. "1361097"
ColorMesh.Scale = ColorPart.Size * 2
ColorMesh.Offset = Vector3.new(0, 0, 0)
ColorMesh.VertexColor = Vector3.new(1, 1, 1)
ColorMesh.Parent = ColorPart

local ColorLight = Instance.new("PointLight")
ColorLight.Name = "Light"
ColorLight.Brightness = 50
ColorLight.Range = 8
ColorLight.Shadows = false
ColorLight.Enabled = true
ColorLight.Parent = ColorPart

local RainbowColors = {
	Vector3.new(1, 0, 0),
	Vector3.new(1, 0.5, 0),
	Vector3.new(1, 1, 0),
	Vector3.new(0, 1, 0),
	Vector3.new(0, 1, 1),
	Vector3.new(0, 0, 1),
	Vector3.new(0.5, 0, 1),
}

local Animations = {
	Sit = {Animation = Tool:WaitForChild("Sit"), FadeTime = nil, Weight = nil, Speed = nil, Duration = nil},
}

local Grips = {
	Normal = CFrame.new(-1.5, 0, 0, 0, 0, -1, -1, 8.90154915e-005, 0, 8.90154915e-005, 1, 0),
	Flying = CFrame.new(-1.5, 0.5, -0.75, -1, 0, -8.99756625e-009, -8.99756625e-009, 8.10000031e-008, 1, 7.28802977e-016, 0.99999994, -8.10000103e-008),
}

local Flying = false
local ToolEquipped = false
local Character, Humanoid, Torso, Player
local FlightSpin, FlightPower, FlightHold

local ServerControl = Tool:FindFirstChild("ServerControl") or Instance.new("RemoteFunction")
ServerControl.Name = "ServerControl"
ServerControl.Parent = Tool

local ClientControl = Tool:FindFirstChild("ClientControl") or Instance.new("RemoteFunction")
ClientControl.Name = "ClientControl"
ClientControl.Parent = Tool

Handle.Transparency = 0
Tool.Grip = Grips.Normal
Tool.Enabled = true

local function TransformModel(Objects, Center, NewCFrame, Recurse)
	local objs = type(Objects) ~= "table" and {Objects} or Objects
	for _, v in pairs(objs) do
		if v:IsA("BasePart") then
			v.CFrame = NewCFrame * Center:Inverse() * v.CFrame
		end
		if Recurse then
			TransformModel(v:GetChildren(), Center, NewCFrame, true)
		end
	end
end

local function CleanUp()
	for _, v in pairs(Tool:GetChildren()) do
		if v:IsA("BasePart") and v ~= Handle then
			v:Destroy()
		end
	end
end

local function CreateRainbow(Length)
	local RainbowModel = Instance.new("Model")
	RainbowModel.Name = "RainbowPart"
	for i, v in pairs(RainbowColors) do
		local Part = ColorPart:Clone()
		Part.Name = "Part"
		Part.Size = Vector3.new(0.5, 0.5, Length)
		Part.CFrame = Part.CFrame * CFrame.new(Part.Size.X * (i - 1), 0, 0)
		Part.Mesh.Scale = Part.Size * 2
		Part.Mesh.VertexColor = v
		Part.Light.Color = Color3.new(v.X, v.Y, v.Z)
		Part.Parent = RainbowModel
	end
	local RainbowBoundingBox = BasePart:Clone()
	RainbowBoundingBox.Name = "BoundingBox"
	RainbowBoundingBox.Transparency = 1
	RainbowBoundingBox.Anchored = true
	RainbowBoundingBox.CanCollide = false
	local boundCF, boundSize = RainbowModel:GetBoundingBox()
	RainbowBoundingBox.Size = boundSize
	RainbowBoundingBox.CFrame = boundCF
	RainbowBoundingBox.Parent = RainbowModel
	return RainbowModel
end

local function GetRainbowModel()
	local ModelName = Player.Name .. "'s Rainbow"
	local Model = workspace:FindFirstChild(ModelName)
	if not Model then
		Model = Instance.new("Model")
		Model.Name = ModelName
		local clone = RemovalMonitor:Clone()
		clone.Disabled = false
		clone.Parent = Model
	end
	return Model
end

local function CheckIfAlive()
	return (Character and Character.Parent and Humanoid and Humanoid.Parent
		and Humanoid.Health > 0 and Torso and Torso.Parent and Player and Player.Parent) and true or false
end

local function InvokeClient(Mode, Value)
	pcall(function()
		ClientControl:InvokeClient(Player, Mode, Value)
	end)
end

local function Activated()
	if not Tool.Enabled then return end
	Tool.Enabled = false
	Flying = not Flying

	if Flying then
		Handle.Transparency = 1
		CleanUp()

		for i, v in pairs(CarpetPieces) do
			local CarpetPart = BasePart:Clone()
			CarpetPart.CanCollide = false
			CarpetPart.Size = Vector3.new(CarpetSize.X, CarpetSize.Y, CarpetSize.Z / #CarpetPieces)
			local Mesh = Instance.new("SpecialMesh")
			Mesh.MeshType = Enum.MeshType.FileMesh
			Mesh.MeshId = BaseUrl .. v.MeshId
			Mesh.TextureId = BaseUrl .. "223080038"
			Mesh.Scale = Vector3.new(1.125, 1.125, 1.125)
			Mesh.VertexColor = Vector3.new(1, 1, 1)
			Mesh.Offset = Vector3.new(0, 0, 0)
			Mesh.Parent = CarpetPart
			local Weld = Instance.new("Weld")
			Weld.Part0 = Handle
			Weld.Part1 = CarpetPart
			local XOffset = (i == 1 or i == #CarpetPieces) and -0.005 or 0
			local YOffset = (-((Handle.Size.Z / 2) - (CarpetPart.Size.Z / 2)))
				+ (CarpetPart.Size.Z * (i - 1))
				+ ((i == 2 and 0.245) or (i == 3 and 0.04) or (i == #CarpetPieces and 0.28) or 0)
			Weld.C1 = CFrame.new(0, XOffset, YOffset)
			Weld.Parent = CarpetPart
			CarpetPart.Parent = Tool
		end

		task.spawn(function()
			InvokeClient("PlayAnimation", Animations.Sit)
			Tool.Grip = Grips.Flying
		end)

		Torso.Anchored = true
		task.delay(0.2, function()
			Torso.Anchored = false
			Torso.AssemblyLinearVelocity = Vector3.zero
			Torso.AssemblyAngularVelocity = Vector3.zero
		end)

		FlightSpin = Instance.new("BodyGyro")
		FlightSpin.Name = "FlightSpin"
		FlightSpin.P = 10000
		FlightSpin.MaxTorque = Vector3.new(FlightSpin.P, FlightSpin.P, FlightSpin.P) * 100
		FlightSpin.CFrame = Torso.CFrame

		FlightPower = Instance.new("BodyVelocity")
		FlightPower.Name = "FlightPower"
		FlightPower.Velocity = Vector3.zero
		FlightPower.MaxForce = Vector3.zero
		FlightPower.P = 1000

		FlightHold = Instance.new("BodyPosition")
		FlightHold.Name = "FlightHold"
		FlightHold.P = 100000
		FlightHold.MaxForce = Vector3.zero
		FlightHold.Position = Torso.Position

		FlightSpin.Parent = Torso
		FlightPower.Parent = Torso
		FlightHold.Parent = Torso

		task.spawn(function()
			local LastPlace = nil
			while Flying and ToolEquipped and CheckIfAlive() do
				local CurrentPlace = Handle.Position
				local vel = Torso.AssemblyLinearVelocity
				local speed = Vector3.new(vel.X, 0, vel.Z).Magnitude

				if LastPlace and speed > 10 then
					task.spawn(function()
						local Model = GetRainbowModel()
						local Distance = (LastPlace - CurrentPlace).Magnitude
						local Length = Distance + 3.5
						local RainbowModel = CreateRainbow(Length)
						local midPoint = LastPlace + (CurrentPlace - LastPlace).Unit * (Distance / 2)
						local RainbowCFrame = CFrame.lookAt(midPoint, CurrentPlace)
						local modelCF, _ = RainbowModel:GetBoundingBox()
						TransformModel(RainbowModel, modelCF, RainbowCFrame, true)
						Debris:AddItem(RainbowModel, 1)
						RainbowModel.Parent = Model
						if not Model.Parent then
							Model.Parent = workspace
						end
						LastPlace = CurrentPlace
					end)
				elseif not LastPlace then
					LastPlace = CurrentPlace
				end

				task.wait(Rate)
			end
		end)
	else
		Torso.AssemblyLinearVelocity = Vector3.zero
		Torso.AssemblyAngularVelocity = Vector3.zero
		for _, v in pairs({FlightSpin, FlightPower, FlightHold}) do
			if v and v.Parent then v:Destroy() end
		end
		task.spawn(function()
			Tool.Grip = Grips.Normal
			InvokeClient("StopAnimation", Animations.Sit)
		end)
	end

	task.wait(2)
	Tool.Enabled = true
end

local function Equipped()
	Character = Tool.Parent
	Humanoid = Character:FindFirstChild("Humanoid")
	Torso = Character:FindFirstChild("HumanoidRootPart")
	Player = Players:GetPlayerFromCharacter(Character)
	if not CheckIfAlive() then return end
	if Humanoid then
		if Humanoid.RigType == Enum.HumanoidRigType.R15 then
			Animations = {
				Sit = {Animation = Tool:WaitForChild("SitR15"), FadeTime = nil, Weight = nil, Speed = nil, Duration = nil},
			}
		else
			Animations = {
				Sit = {Animation = Tool:WaitForChild("Sit"), FadeTime = nil, Weight = nil, Speed = nil, Duration = nil},
			}
		end
	end
	Tool.Grip = Grips.Normal
	ToolEquipped = true
end

local function Unequipped()
	Flying = false
	for _, v in pairs({FlightSpin, FlightPower, FlightHold}) do
		if v and v.Parent then v:Destroy() end
	end
	CleanUp()
	Handle.Transparency = 0
	ToolEquipped = false
end

ServerControl.OnServerInvoke = function(player, mode, value)
	if player ~= Player or not ToolEquipped or not value or not CheckIfAlive() then return end
end

CleanUp()
Tool.Activated:Connect(Activated)
Tool.Equipped:Connect(Equipped)
Tool.Unequipped:Connect(Unequipped)
