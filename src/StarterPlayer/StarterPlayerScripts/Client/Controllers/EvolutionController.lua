local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local EvolutionController = Knit.CreateController({
	Name = "EvolutionController",
})

local evoSound = nil

function EvolutionController:KnitInit()
	-- Evolution fanfare sound (replace SoundId with preferred asset)
	evoSound = Instance.new("Sound")
	evoSound.Name = "EvoSound"
	evoSound.SoundId = "rbxassetid://88082652788485"
	evoSound.Volume = 0.8
	evoSound.Parent = SoundService
end

function EvolutionController:KnitStart()
	local CreatureService = Knit.GetService("CreatureService")
	local HUDController = Knit.GetController("HUDController")
	local localPlayer = Players.LocalPlayer

	CreatureService.CreatureUpdated:Connect(function(userId, creatureData)
		if userId ~= localPlayer.UserId then return end

		-- Show large evolution banner + play sound for local player
		HUDController:ShowEvolutionBanner(creatureData.Tier)
		if evoSound then evoSound:Play() end
	end)
end

return EvolutionController
