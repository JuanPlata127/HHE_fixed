-- TEST ONLY: remove before shipping
local Knit = require(game:GetService("ReplicatedStorage").Packages.knit)

local TestService = Knit.CreateService({ Name = "TestService" })

function TestService:KnitInit() end
function TestService:KnitStart() end

return TestService
