local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

Knit.AddServicesDeep(script.Services)

Knit.Start():andThen(function()
	print("[Server] Knit started successfully")
end):catch(function(err)
	warn("[Server] Knit failed to start:", err)
end)
