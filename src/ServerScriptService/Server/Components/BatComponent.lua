local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")

local Trove = require(game:GetService("ReplicatedStorage").Packages.trove)

local BASE_URL = "rbxassetid://"

local DAMAGE = {
	Base = 5,
	Slash = 10,
	Lunge = 30,
}

-- Cooldown between swings (seconds). Lunge has an extra 0.8 s of animation
-- built in via task.wait inside _lunge(), so its total lockout is longer.
local SWING_COOLDOWN = 0.6

local GRIPS = {
	Up  = CFrame.new(0, 0, -1.70000005, 0, 0, 1, 1, 0, 0, 0, 1, 0),
	Out = CFrame.new(0, 0, -1.70000005, 0, 1, 0, 1, -0, 0, 0, 0, -1),
}

local ANIM_IDS = {
	R15Slash = 522635514,
	R15Lunge = 522638767,
}

local BatComponent = {}
BatComponent.__index = BatComponent

function BatComponent.new(tool: Tool, player: Player)
	local self = setmetatable({}, BatComponent)
	self._trove    = Trove.new()
	self._tool     = tool
	self._player   = player
	self._damage   = DAMAGE.Base
	self._lastSwing = 0
	self._equipped = false
	self._char     = nil
	self._humanoid = nil
	self._torso    = nil

	local handle = tool:WaitForChild("Handle")
	self._handle = handle

	self._sounds = {
		Slash    = handle:WaitForChild("SwordSlash"),
		Lunge    = handle:WaitForChild("SwordLunge"),
		Unsheath = handle:WaitForChild("Unsheath"),
	}

	for _, v in handle:GetChildren() do
		if v:IsA("ParticleEmitter") then
			v.Rate = 20
		end
	end

	tool.Grip    = GRIPS.Up
	tool.Enabled = true

	self._trove:Connect(tool.Activated,  function() self:_onActivated() end)
	self._trove:Connect(tool.Equipped,   function() self:_onEquipped() end)
	self._trove:Connect(tool.Unequipped, function() self:_onUnequipped() end)
	self._trove:Connect(handle.Touched,  function(hit) self:_blow(hit) end)

	return self
end

function BatComponent:_alive()
	return self._char and self._char.Parent
		and self._humanoid and self._humanoid.Parent
		and self._humanoid.Health > 0
		and self._torso and self._torso.Parent
end

function BatComponent:_tag(humanoid: Humanoid)
	local tag = Instance.new("ObjectValue")
	tag.Name  = "creator"
	tag.Value = self._player
	Debris:AddItem(tag, 2)
	tag.Parent = humanoid
end

function BatComponent:_untag(humanoid: Humanoid)
	for _, v in humanoid:GetChildren() do
		if v:IsA("ObjectValue") and v.Name == "creator" then
			v:Destroy()
		end
	end
end

function BatComponent:_blow(hit: BasePart)
	if not hit or not hit.Parent or not self:_alive() or not self._equipped then return end

	local rightArm = self._char:FindFirstChild("Right Arm") or self._char:FindFirstChild("RightHand")
	if not rightArm then return end

	local grip = rightArm:FindFirstChild("RightGrip")
	if not grip or (grip.Part0 ~= self._handle and grip.Part1 ~= self._handle) then return end

	local character = hit.Parent
	if character == self._char then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health == 0 then return end

	local victim = Players:GetPlayerFromCharacter(character)
	if victim and victim == self._player then return end

	self:_untag(humanoid)
	self:_tag(humanoid)
	humanoid:TakeDamage(self._damage)
end

function BatComponent:_ensureAnims()
	if not self._tool:FindFirstChild("R15Slash") then
		local a = Instance.new("Animation")
		a.Name        = "R15Slash"
		a.AnimationId = BASE_URL .. ANIM_IDS.R15Slash
		a.Parent      = self._tool
	end
	if not self._tool:FindFirstChild("R15Lunge") then
		local a = Instance.new("Animation")
		a.Name        = "R15Lunge"
		a.AnimationId = BASE_URL .. ANIM_IDS.R15Lunge
		a.Parent      = self._tool
	end
end

function BatComponent:_playAnim(name: string)
	if not self._humanoid then return end
	if self._humanoid.RigType == Enum.HumanoidRigType.R6 then
		local sv = Instance.new("StringValue")
		sv.Name   = "toolanim"
		sv.Value  = name
		sv.Parent = self._tool
	elseif self._humanoid.RigType == Enum.HumanoidRigType.R15 then
		local anim = self._tool:FindFirstChild(name == "Slash" and "R15Slash" or "R15Lunge")
		if anim then
			self._humanoid:LoadAnimation(anim):Play(0)
		end
	end
end

function BatComponent:_slash()
	self._damage = DAMAGE.Slash
	self._sounds.Slash:Play()
	self:_playAnim("Slash")
end

function BatComponent:_lunge()
	self._damage = DAMAGE.Lunge
	self._sounds.Lunge:Play()
	self:_playAnim("Lunge")

	task.wait(0.2)
	self._tool.Grip = GRIPS.Out
	task.wait(0.6)
	self._tool.Grip = GRIPS.Up
	self._damage = DAMAGE.Slash
end

function BatComponent:_onActivated()
	if not self._tool.Enabled or not self._equipped or not self:_alive() then return end
	self._tool.Enabled = false
	self:_ensureAnims()

	local t = RunService.Stepped:wait()
	if t - self._lastSwing < 0.2 then
		self:_lunge()
	else
		self:_slash()
	end
	self._lastSwing = t
	self._damage    = DAMAGE.Base

	task.wait(SWING_COOLDOWN)
	if self._equipped then
		self._tool.Enabled = true
	end
end

function BatComponent:_onEquipped()
	self._char     = self._tool.Parent
	self._humanoid = self._char:FindFirstChildOfClass("Humanoid")
	self._torso    = self._char:FindFirstChild("Torso") or self._char:FindFirstChild("HumanoidRootPart")
	if not self:_alive() then return end
	self._equipped = true
	self._sounds.Unsheath:Play()
end

function BatComponent:_onUnequipped()
	self._tool.Grip    = GRIPS.Up
	self._equipped     = false
	self._tool.Enabled = true  -- reset so cooldown doesn't carry over on re-equip
end

function BatComponent:Destroy()
	self._trove:Destroy()
end

return BatComponent
