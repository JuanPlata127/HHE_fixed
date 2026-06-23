local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

Knit.AddControllersDeep(script.Controllers)

Knit.Start():andThen(function()
	print("[Client] Knit started successfully")
end):catch(function(err)
	warn("[Client] Knit failed to start:", err)
end)
