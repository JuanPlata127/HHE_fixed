local Tool = script.Parent
local Handle = Tool:WaitForChild("Handle")

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Camera = workspace.CurrentCamera

local Animations = {}
local ServerControl = Tool:WaitForChild("ServerControl")
local ClientControl = Tool:WaitForChild("ClientControl")

local Rate = (1 / 60)
local SpeedMultiplier = 1.5
local CameraSpeed = {
	X = 40 * SpeedMultiplier,
	Z = 60 * SpeedMultiplier,
}

local Controls = {
	Forward  = {Mode = false, KeyCode = Enum.KeyCode.W},
	Backward = {Mode = false, KeyCode = Enum.KeyCode.S},
	Left     = {Mode = false, KeyCode = Enum.KeyCode.A},
	Right    = {Mode = false, KeyCode = Enum.KeyCode.D},
}

local ToolEquipped = false
local Flying = false
local Character, Humanoid, Torso, Player
local FightMonitor, PreventJump
local InputBeganConn, InputEndedConn
local SitTrack

local function GetMaxSpeed()
	local leaderstats = Player and Player:FindFirstChild("leaderstats")
	local speedStat = leaderstats and leaderstats:FindFirstChild("Speed")
	return speedStat and speedStat.Value or 16
end

local function CheckIfAlive()
	return (Character and Character.Parent and Humanoid and Humanoid.Parent
		and Humanoid.Health > 0 and Torso and Torso.Parent and Player and Player.Parent) and true or false
end

local function DisableJump(enabled)
	if PreventJump then
		PreventJump:Disconnect()
		PreventJump = nil
	end
	if enabled then
		PreventJump = Humanoid.Changed:Connect(function(prop)
			if prop == "Jump" then Humanoid.Jump = false end
		end)
	end
end

local function SetAnimation(mode, value)
	if mode == "PlayAnimation" and value and ToolEquipped and Humanoid then
		for i, v in pairs(Animations) do
			if v.Animation == value.Animation then
				v.AnimationTrack:Stop()
				table.remove(Animations, i)
			end
		end
		local animator = Humanoid:FindFirstChildOfClass("Animator")
		if animator then
			local track = animator:LoadAnimation(value.Animation)
			table.insert(Animations, {Animation = value.Animation, AnimationTrack = track})
			track:Play(value.FadeTime, value.Weight, value.Speed)
		end
	elseif mode == "StopAnimation" and value then
		for i, v in pairs(Animations) do
			if v.Animation == value.Animation then
				v.AnimationTrack:Stop()
				table.remove(Animations, i)
			end
		end
	end
end

local function HandleFlightControl()
	if not CheckIfAlive() then return end
	if FightMonitor then FightMonitor:Disconnect() end

	FightMonitor = Torso.ChildAdded:Connect(function(Child)
		if Flying then return end
		if Child.Name ~= "FlightHold" then return end

		local FlightHold = Child
		local FlightSpin = Torso:WaitForChild("FlightSpin", 5)
		local FlightPower = Torso:WaitForChild("FlightPower", 5)
		if not FlightSpin or not FlightPower then return end
		Flying = true
		Humanoid.WalkSpeed = 0
		Humanoid.AutoRotate = false
		DisableJump(true)
		Torso.AssemblyLinearVelocity = Vector3.zero
		Torso.AssemblyAngularVelocity = Vector3.zero

		-- Play sit animation
		local animator = Humanoid:FindFirstChildOfClass("Animator")
		if animator then
			local animObj = Instance.new("Animation")
			animObj.AnimationId = "rbxassetid://120845412268354"
			SitTrack = animator:LoadAnimation(animObj)
			SitTrack.Looped = true
			SitTrack:Play()
		end

		while Flying and FlightSpin.Parent and FlightPower.Parent and FlightHold.Parent and CheckIfAlive() do
			local CamCF = Camera.CFrame
			local ForwardVector = CamCF:VectorToWorldSpace(Vector3.new(0, 0, -1))
			local SideVector = CamCF:VectorToWorldSpace(Vector3.new(-1, 0, 0))
			local lookDir = CamCF.LookVector * Vector3.new(1, 0, 1)
			local localControlVector = CFrame.lookAt(Vector3.zero, lookDir):VectorToObjectSpace(Humanoid.MoveDirection)

			local NewPush = Vector3.zero
			NewPush = NewPush + ForwardVector * CameraSpeed.Z * -localControlVector.Z
			NewPush = NewPush + SideVector * CameraSpeed.X * -localControlVector.X

			FlightSpin.CFrame = CFrame.lookAt(Vector3.zero, ForwardVector)

			if NewPush.Magnitude < 1 then
				FlightHold.MaxForce = Vector3.new(FlightHold.P, FlightHold.P, FlightHold.P)
				FlightPower.MaxForce = Vector3.zero
				FlightHold.Position = Torso.Position
			else
				FlightHold.MaxForce = Vector3.zero
				FlightPower.MaxForce = Vector3.new(FlightPower.P * 100, FlightPower.P * 100, FlightPower.P * 100)
			end
			FlightPower.Velocity = NewPush

			task.wait(Rate)
		end

		if SitTrack then SitTrack:Stop() SitTrack = nil end
		Flying = false
		if CheckIfAlive() then
			Torso.AssemblyLinearVelocity = Vector3.zero
			Torso.AssemblyAngularVelocity = Vector3.zero
			Humanoid.PlatformStand = false
			Humanoid.WalkSpeed = GetMaxSpeed()
			Humanoid.AutoRotate = true
			DisableJump(false)
			Humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
		end
	end)
end

local function Equipped()
	Character = Tool.Parent
	Player = Players:GetPlayerFromCharacter(Character)
	Humanoid = Character:FindFirstChild("Humanoid")
	Torso = Character:FindFirstChild("HumanoidRootPart")
	ToolEquipped = true
	if not CheckIfAlive() then return end

	local keyMap = {}
	for name, ctrl in pairs(Controls) do
		keyMap[ctrl.KeyCode] = name
	end

	InputBeganConn = UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		local name = keyMap[input.KeyCode]
		if name then Controls[name].Mode = true end
	end)

	InputEndedConn = UserInputService.InputEnded:Connect(function(input)
		local name = keyMap[input.KeyCode]
		if name then Controls[name].Mode = false end
	end)

	task.spawn(HandleFlightControl)
end

local function Unequipped()
	Flying = false
	if SitTrack then SitTrack:Stop() SitTrack = nil end
	if Humanoid then Humanoid.PlatformStand = false end
	for _, v in pairs(Animations) do
		if v and v.AnimationTrack then v.AnimationTrack:Stop() end
	end
	if FightMonitor then FightMonitor:Disconnect() FightMonitor = nil end
	if PreventJump then PreventJump:Disconnect() PreventJump = nil end
	if InputBeganConn then InputBeganConn:Disconnect() InputBeganConn = nil end
	if InputEndedConn then InputEndedConn:Disconnect() InputEndedConn = nil end
	for _, ctrl in pairs(Controls) do ctrl.Mode = false end
	Animations = {}
	ToolEquipped = false
end

ClientControl.OnClientInvoke = function(mode, value)
	if mode == "PlayAnimation" and value and ToolEquipped and Humanoid then
		SetAnimation("PlayAnimation", value)
	elseif mode == "StopAnimation" and value then
		SetAnimation("StopAnimation", value)
	elseif mode == "PlaySound" and value then
		value:Play()
	elseif mode == "StopSound" and value then
		value:Stop()
	end
end

Tool.Equipped:Connect(Equipped)
Tool.Unequipped:Connect(Unequipped)
