local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local PlotController = Knit.CreateController({
	Name = "PlotController",
})

local myPlotIndex = nil
local myPlotPosition = nil

function PlotController:KnitInit()
end

function PlotController:KnitStart()
	local PlotService = Knit.GetService("PlotService")

	PlotService.PlotAssigned:Connect(function(plotIndex, plotPosition)
		myPlotIndex = plotIndex
		myPlotPosition = plotPosition
		print("[Client] Assigned to plot", plotIndex)
	end)
end

function PlotController:GetMyPlotIndex()
	return myPlotIndex
end

function PlotController:GetMyPlotPosition()
	return myPlotPosition
end

return PlotController
