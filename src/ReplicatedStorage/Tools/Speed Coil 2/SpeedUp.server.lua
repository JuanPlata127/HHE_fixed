
local BOOST = 20

local tool = script.Parent
local sound = tool.Handle.CoilSound
local oldSpeed 
local humanoid 

function onEquip()
	humanoid = tool.Parent:FindFirstChild("Humanoid")
	if (humanoid ~= nil) then
		oldSpeed = humanoid.WalkSpeed
		humanoid.WalkSpeed = oldSpeed + BOOST
		sound:play()
	end
end

function onUnequip()
	humanoid.WalkSpeed = oldSpeed
end

tool.Equipped:Connect(onEquip)
tool.Unequipped:Connect(onUnequip)