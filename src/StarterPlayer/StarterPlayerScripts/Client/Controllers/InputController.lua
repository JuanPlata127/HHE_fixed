local UserInputService = game:GetService("UserInputService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local InputController = Knit.CreateController({
	Name = "InputController",
})

function InputController:KnitInit()
end

function InputController:KnitStart()
	local DefenseController = Knit.GetController("DefenseController")

	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end

		if input.KeyCode == Enum.KeyCode.Q then
			DefenseController:ActivateShield()
		end
	end)
end

return InputController
